using Dapper;
using WebApp.Api.Models;
using WebApp.Api.Services;

namespace WebApp.Api.Repositories;

public sealed class FinanceRepository(SqlConnectionFactory factory)
{
    public async Task<IEnumerable<TransactionCategory>> GetCategoriesAsync(string memberId, TransactionType? type)
    {
        await using var connection = factory.Create();
        return await connection.QueryAsync<TransactionCategory>("""
            SELECT CategoryId, MemberId, CategoryName, Type, Icon, ColorHex, IsSystem, ImageUrl
            FROM TransactionCategory
            WHERE (MemberId IS NULL OR MemberId=@MemberId) AND (@Type IS NULL OR Type=@Type)
            ORDER BY Type, CategoryName
            """, new { MemberId = memberId, Type = type });
    }

    public async Task<int> AddCategoryAsync(string memberId, TransactionCategory category, bool system = false)
    {
        await using var connection = factory.Create();
        return await connection.ExecuteScalarAsync<int>("""
            INSERT INTO TransactionCategory(MemberId, CategoryName, Type, Icon, ColorHex, IsSystem, ImageUrl)
            OUTPUT INSERTED.CategoryId VALUES (@OwnerId, @CategoryName, @Type, @Icon, @ColorHex, @IsSystem, @ImageUrl)
            """, new { OwnerId = system ? null : memberId, category.CategoryName, category.Type, category.Icon, category.ColorHex, IsSystem = system, category.ImageUrl });
    }

    public async Task<(bool Updated, string? OldImageUrl)> UpdateCategoryAsync(string memberId, int id, TransactionCategory category, bool admin)
    {
        await using var connection = factory.Create();
        var ownerClause = admin ? "" : " AND MemberId=@MemberId AND IsSystem=0";
        var oldImageUrl = await connection.QuerySingleOrDefaultAsync<string?>(
            $"SELECT ImageUrl FROM TransactionCategory WHERE CategoryId=@Id{ownerClause}",
            new { Id = id, MemberId = memberId });
        var updated = await connection.ExecuteAsync($"""
            UPDATE TransactionCategory SET CategoryName=@CategoryName, Type=@Type, Icon=@Icon, ColorHex=@ColorHex, ImageUrl=@ImageUrl
            WHERE CategoryId=@Id{ownerClause}
            """, new { Id = id, MemberId = memberId, category.CategoryName, category.Type, category.Icon, category.ColorHex, category.ImageUrl }) == 1;
        return (updated, oldImageUrl);
    }

    public async Task<(bool Deleted, string? Error, string? ImageUrl)> DeleteCategoryAsync(string memberId, int id, bool admin)
    {
        await using var connection = factory.Create();
        if (await connection.ExecuteScalarAsync<int>("SELECT COUNT(1) FROM FinanceTransaction WHERE CategoryId=@Id", new { Id = id }) > 0)
            return (false, "Không thể xóa danh mục đã có giao dịch.", null);
        var ownerClause = admin ? "" : " AND MemberId=@MemberId AND IsSystem=0";
        var oldImageUrl = await connection.QuerySingleOrDefaultAsync<string?>(
            $"SELECT ImageUrl FROM TransactionCategory WHERE CategoryId=@Id{ownerClause}",
            new { Id = id, MemberId = memberId });
        var sql = $"DELETE FROM TransactionCategory WHERE CategoryId=@Id{ownerClause}";
        var rows = await connection.ExecuteAsync(sql, new { Id = id, MemberId = memberId });
        return (rows == 1, rows == 1 ? null : "Không tìm thấy danh mục hoặc không có quyền xóa.", rows == 1 ? oldImageUrl : null);
    }

    public async Task<PagedResult<FinanceTransaction>> GetTransactionsAsync(string memberId, TransactionQuery query)
    {
        query.Page = Math.Max(1, query.Page);
        query.PageSize = Math.Clamp(query.PageSize, 1, 100);
        var where = " WHERE t.MemberId=@MemberId";
        if (!string.IsNullOrWhiteSpace(query.Search)) where += " AND (t.Note LIKE N'%' + @Search + N'%' OR c.CategoryName LIKE N'%' + @Search + N'%')";
        if (query.CategoryId.HasValue) where += " AND t.CategoryId=@CategoryId";
        if (query.ExcludeId.HasValue) where += " AND t.TransactionId<>@ExcludeId";
        if (query.Type.HasValue) where += " AND t.Type=@Type";
        if (query.From.HasValue) where += " AND t.TransactionDate>=@From";
        if (query.To.HasValue) where += " AND t.TransactionDate<DATEADD(day,1,@To)";
        var parameters = new DynamicParameters(query);
        parameters.Add("MemberId", memberId);
        parameters.Add("Offset", (query.Page - 1) * query.PageSize);
        await using var connection = factory.Create();
        using var multiple = await connection.QueryMultipleAsync($"""
            SELECT COUNT(1) FROM FinanceTransaction t JOIN TransactionCategory c ON c.CategoryId=t.CategoryId {where};
            SELECT t.TransactionId, t.ClientId, t.MemberId, t.CategoryId, c.CategoryName,
                   t.Type, t.Amount, t.Note, t.TransactionDate, t.ReceiptUrl, t.Status, t.UpdatedAt
            FROM FinanceTransaction t JOIN TransactionCategory c ON c.CategoryId=t.CategoryId
            {where} ORDER BY t.TransactionDate DESC, t.TransactionId DESC
            OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
            """, parameters);
        return new PagedResult<FinanceTransaction>
        {
            TotalItems = await multiple.ReadSingleAsync<int>(),
            Items = await multiple.ReadAsync<FinanceTransaction>(),
            Page = query.Page,
            PageSize = query.PageSize
        };
    }

    public async Task<(long TransactionId, string? ReplacedReceiptUrl)> AddTransactionAsync(string memberId, FinanceTransaction item)
    {
        if (item.ClientId == Guid.Empty) item.ClientId = Guid.NewGuid();
        var updatedAt = item.UpdatedAt == default ? DateTime.UtcNow : item.UpdatedAt.ToUniversalTime();
        var transactionDate = item.TransactionDate == default ? DateTime.UtcNow : item.TransactionDate;
        var note = string.IsNullOrWhiteSpace(item.Note) ? null : item.Note.Trim();
        var receiptUrl = string.IsNullOrWhiteSpace(item.ReceiptUrl) ? null : item.ReceiptUrl.Trim();

        await using var connection = factory.Create();
        await connection.OpenAsync();
        await using var dbTx = await connection.BeginTransactionAsync();

        try
        {
            var oldReceipt = await connection.QuerySingleOrDefaultAsync<string?>(
                "SELECT ReceiptUrl FROM FinanceTransaction WHERE ClientId=@ClientId AND MemberId=@MemberId",
                new { item.ClientId, MemberId = memberId },
                dbTx);

            var txId = await connection.ExecuteScalarAsync<long>("""
                IF NOT EXISTS(SELECT 1 FROM Member WHERE MemberId=@MemberId AND IsActive=1)
                    THROW 50001, N'Tài khoản người dùng không hợp lệ hoặc đã bị khóa.', 1;
                IF NOT EXISTS(SELECT 1 FROM TransactionCategory WHERE CategoryId=@CategoryId AND Type=@Type AND (MemberId IS NULL OR MemberId=@MemberId))
                    THROW 50002, N'Danh mục không hợp lệ hoặc không khớp với loại giao dịch.', 1;
                IF EXISTS(SELECT 1 FROM FinanceTransaction WHERE ClientId=@ClientId AND MemberId=@MemberId)
                BEGIN
                    UPDATE FinanceTransaction
                    SET CategoryId=@CategoryId, Type=@Type, Amount=@Amount, Note=@Note,
                        TransactionDate=@TransactionDate, ReceiptUrl=@ReceiptUrl, UpdatedAt=@UpdatedAt
                    WHERE ClientId=@ClientId AND MemberId=@MemberId AND UpdatedAt <= @UpdatedAt;
                    SELECT TransactionId FROM FinanceTransaction WHERE ClientId=@ClientId AND MemberId=@MemberId;
                END
                ELSE
                BEGIN
                    INSERT INTO FinanceTransaction(ClientId, MemberId, CategoryId, Type, Amount, Note, TransactionDate, ReceiptUrl, UpdatedAt)
                    OUTPUT INSERTED.TransactionId VALUES(@ClientId,@MemberId,@CategoryId,@Type,@Amount,@Note,@TransactionDate,@ReceiptUrl,@UpdatedAt);
                END
                """,
                new
                {
                    MemberId = memberId,
                    item.ClientId,
                    item.CategoryId,
                    item.Type,
                    item.Amount,
                    Note = note,
                    TransactionDate = transactionDate,
                    ReceiptUrl = receiptUrl,
                    UpdatedAt = updatedAt
                },
                dbTx);

            await dbTx.CommitAsync();
            return (txId, oldReceipt);
        }
        catch
        {
            await dbTx.RollbackAsync();
            throw;
        }
    }

    public async Task<bool> IsReceiptInUseAsync(string receiptUrl)
    {
        if (string.IsNullOrWhiteSpace(receiptUrl)) return false;
        await using var connection = factory.Create();
        var count = await connection.ExecuteScalarAsync<int>(
            "SELECT COUNT(1) FROM FinanceTransaction WHERE ReceiptUrl = @ReceiptUrl",
            new { ReceiptUrl = receiptUrl.Trim() });
        return count > 0;
    }

    public async Task<(bool Updated, string? OldReceiptUrl, string? Error)> UpdateTransactionAsync(string memberId, long id, FinanceTransaction item, bool isAdmin = false)
    {
        await using var connection = factory.Create();
        await connection.OpenAsync();
        await using var dbTx = await connection.BeginTransactionAsync();

        try
        {
            var existing = await connection.QuerySingleOrDefaultAsync<(long TransactionId, string? ReceiptUrl, string? Status, DateTime UpdatedAt)>(
                "SELECT TransactionId, ReceiptUrl, Status, UpdatedAt FROM FinanceTransaction WHERE TransactionId=@Id AND MemberId=@MemberId",
                new { Id = id, MemberId = memberId },
                dbTx);
            if (existing.TransactionId == 0)
            {
                await dbTx.RollbackAsync();
                return (false, null, null);
            }
            if (!isAdmin && string.Equals(existing.Status, "Approved", StringComparison.OrdinalIgnoreCase))
            {
                await dbTx.RollbackAsync();
                return (false, null, "Giao dịch đã được duyệt, không thể chỉnh sửa.");
            }

            var categoryValid = await connection.ExecuteScalarAsync<int>(
                "SELECT COUNT(1) FROM TransactionCategory WHERE CategoryId=@CategoryId AND Type=@Type AND (MemberId IS NULL OR MemberId=@MemberId)",
                new { item.CategoryId, item.Type, MemberId = memberId },
                dbTx) > 0;
            if (!categoryValid)
            {
                await dbTx.RollbackAsync();
                return (false, null, "Danh mục không hợp lệ hoặc không khớp với loại giao dịch.");
            }

            var incomingUpdatedAt = item.UpdatedAt == default ? DateTime.UtcNow : item.UpdatedAt.ToUniversalTime();
            var finalUpdatedAt = incomingUpdatedAt > existing.UpdatedAt ? incomingUpdatedAt : DateTime.UtcNow;
            var note = string.IsNullOrWhiteSpace(item.Note) ? null : item.Note.Trim();
            var receiptUrl = string.IsNullOrWhiteSpace(item.ReceiptUrl) ? null : item.ReceiptUrl.Trim();
            var transactionDate = item.TransactionDate == default ? DateTime.UtcNow : item.TransactionDate;

            var updated = await connection.ExecuteAsync("""
                UPDATE t SET CategoryId=@CategoryId, Type=@Type, Amount=@Amount, Note=@Note,
                    TransactionDate=@TransactionDate, ReceiptUrl=@ReceiptUrl, UpdatedAt=@UpdatedAt
                FROM FinanceTransaction t
                WHERE TransactionId=@Id AND MemberId=@MemberId
                """,
                new
                {
                    Id = id,
                    MemberId = memberId,
                    item.CategoryId,
                    item.Type,
                    item.Amount,
                    Note = note,
                    TransactionDate = transactionDate,
                    ReceiptUrl = receiptUrl,
                    UpdatedAt = finalUpdatedAt
                },
                dbTx) == 1;

            await dbTx.CommitAsync();
            return (updated, existing.ReceiptUrl, null);
        }
        catch
        {
            await dbTx.RollbackAsync();
            throw;
        }
    }

    public async Task<(DeletedTransaction? Deleted, string? Error)> DeleteTransactionAsync(string memberId, long id)
    {
        await using var connection = factory.Create();
        var status = await connection.QuerySingleOrDefaultAsync<string?>(
            "SELECT Status FROM FinanceTransaction WHERE TransactionId=@Id AND MemberId=@MemberId",
            new { Id = id, MemberId = memberId });
        if (status is null) return (null, null);
        if (string.Equals(status, "Approved", StringComparison.OrdinalIgnoreCase))
        {
            return (null, "Giao dịch đã được duyệt, không thể xóa");
        }
        var deleted = await connection.QuerySingleOrDefaultAsync<DeletedTransaction>("""
            DELETE FROM FinanceTransaction OUTPUT DELETED.TransactionId, DELETED.ReceiptUrl WHERE TransactionId=@Id AND MemberId=@MemberId
            """, new { Id = id, MemberId = memberId });
        return (deleted, null);
    }

    public async Task<IEnumerable<Budget>> GetBudgetsAsync(string memberId, DateTime month)
    {
        var monthStart = new DateTime(month.Year, month.Month, 1);
        await using var connection = factory.Create();
        return await connection.QueryAsync<Budget>("""
            SELECT b.BudgetId, b.MemberId, b.CategoryId,
                   COALESCE(c.CategoryName, N'Tổng ngân sách tháng') AS CategoryName,
                   b.MonthStart, b.LimitAmount,
                   COALESCE((
                       SELECT SUM(t.Amount)
                       FROM FinanceTransaction t
                       WHERE t.MemberId = b.MemberId
                         AND t.Type = 2
                         AND (b.CategoryId IS NULL OR t.CategoryId = b.CategoryId)
                         AND t.TransactionDate >= b.MonthStart
                         AND t.TransactionDate < DATEADD(month, 1, b.MonthStart)
                   ), 0) AS SpentAmount
            FROM Budget b
            LEFT JOIN TransactionCategory c ON c.CategoryId = b.CategoryId
            WHERE b.MemberId = @MemberId AND b.MonthStart = @MonthStart
            ORDER BY CASE WHEN b.CategoryId IS NULL THEN 0 ELSE 1 END, c.CategoryName
            """, new { MemberId = memberId, MonthStart = monthStart });
    }

    public async Task<int> UpsertBudgetAsync(string memberId, Budget budget)
    {
        var monthStart = new DateTime(budget.MonthStart.Year, budget.MonthStart.Month, 1);
        int? categoryId = budget.CategoryId is null or <= 0 ? null : budget.CategoryId;
        await using var connection = factory.Create();
        return await connection.ExecuteScalarAsync<int>("""
            MERGE Budget AS target
            USING (SELECT @MemberId MemberId, @CategoryId CategoryId, @MonthStart MonthStart) AS source
            ON target.MemberId = source.MemberId
               AND ((target.CategoryId IS NULL AND source.CategoryId IS NULL) OR target.CategoryId = source.CategoryId)
               AND target.MonthStart = source.MonthStart
            WHEN MATCHED THEN UPDATE SET LimitAmount = @LimitAmount
            WHEN NOT MATCHED THEN INSERT(MemberId, CategoryId, MonthStart, LimitAmount) VALUES(@MemberId, @CategoryId, @MonthStart, @LimitAmount)
            OUTPUT INSERTED.BudgetId;
            """, new { MemberId = memberId, CategoryId = categoryId, MonthStart = monthStart, budget.LimitAmount });
    }

    public async Task<bool> DeleteBudgetAsync(string memberId, int id)
    {
        await using var connection = factory.Create();
        return await connection.ExecuteAsync("DELETE FROM Budget WHERE BudgetId=@Id AND MemberId=@MemberId", new { Id = id, MemberId = memberId }) == 1;
    }

    private static async Task EnsureSavingHistoryTableAsync(System.Data.IDbConnection connection, System.Data.IDbTransaction? tx = null)
    {
        await connection.ExecuteAsync("""
            IF OBJECT_ID(N'dbo.SavingGoalHistory', N'U') IS NULL
            BEGIN
                CREATE TABLE dbo.SavingGoalHistory(
                    HistoryId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_SavingGoalHistory PRIMARY KEY,
                    GoalId INT NOT NULL,
                    MemberId CHAR(32) NOT NULL,
                    Amount DECIMAL(18,2) NOT NULL,
                    TotalAfter DECIMAL(18,2) NOT NULL,
                    Note NVARCHAR(300) NULL,
                    CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_SavingGoalHistory_Created DEFAULT SYSUTCDATETIME(),
                    CONSTRAINT FK_SavingGoalHistory_Goal FOREIGN KEY(GoalId) REFERENCES dbo.SavingGoal(GoalId) ON DELETE CASCADE,
                    CONSTRAINT FK_SavingGoalHistory_Member FOREIGN KEY(MemberId) REFERENCES dbo.Member(MemberId)
                );
                CREATE INDEX IX_SavingGoalHistory_Goal_Date ON dbo.SavingGoalHistory(GoalId, CreatedAt DESC, HistoryId DESC);
                CREATE INDEX IX_SavingGoalHistory_Member_Date ON dbo.SavingGoalHistory(MemberId, CreatedAt DESC, HistoryId DESC);
            END;

            INSERT INTO dbo.SavingGoalHistory(GoalId, MemberId, Amount, TotalAfter, Note, CreatedAt)
            SELECT g.GoalId, g.MemberId, g.SavedAmount, g.SavedAmount, N'Số tiền tích lũy đã ghi nhận', g.CreatedAt
            FROM dbo.SavingGoal g
            WHERE g.SavedAmount > 0
              AND NOT EXISTS (SELECT 1 FROM dbo.SavingGoalHistory h WHERE h.GoalId = g.GoalId);
            """, transaction: tx);
    }

    public async Task<IEnumerable<SavingGoal>> GetSavingGoalsAsync(string memberId)
    {
        await using var connection = factory.Create();
        await EnsureSavingHistoryTableAsync(connection);
        return await connection.QueryAsync<SavingGoal>("""
            SELECT GoalId, MemberId, GoalName, TargetAmount, SavedAmount, Deadline, CreatedAt
            FROM SavingGoal
            WHERE MemberId = @MemberId
            ORDER BY CreatedAt DESC
            """, new { MemberId = memberId });
    }

    public async Task<IEnumerable<SavingGoalHistoryItem>> GetSavingGoalHistoryAsync(string memberId, int? goalId = null)
    {
        await using var connection = factory.Create();
        await EnsureSavingHistoryTableAsync(connection);
        return await connection.QueryAsync<SavingGoalHistoryItem>("""
            SELECT h.HistoryId, h.GoalId, g.GoalName, h.Amount, h.TotalAfter, h.Note, h.CreatedAt
            FROM SavingGoalHistory h
            JOIN SavingGoal g ON g.GoalId = h.GoalId
            WHERE h.MemberId = @MemberId
              AND (@GoalId IS NULL OR h.GoalId = @GoalId)
            ORDER BY h.CreatedAt DESC, h.HistoryId DESC
            """, new { MemberId = memberId, GoalId = goalId });
    }

    public async Task<int> AddSavingGoalAsync(string memberId, SavingGoal goal)
    {
        await using var connection = factory.Create();
        await connection.OpenAsync();
        await using var tx = await connection.BeginTransactionAsync();
        await EnsureSavingHistoryTableAsync(connection, tx);

        var exists = await connection.ExecuteScalarAsync<bool>("""
            SELECT CASE WHEN COUNT(1) > 0 THEN 1 ELSE 0 END
            FROM SavingGoal
            WHERE MemberId = @MemberId AND LOWER(LTRIM(RTRIM(GoalName))) = LOWER(@GoalName)
            """,
            new { MemberId = memberId, GoalName = goal.GoalName.Trim() },
            tx);
        if (exists)
        {
            await tx.RollbackAsync();
            throw new InvalidOperationException($"Tên mục tiêu \"{goal.GoalName.Trim()}\" đã tồn tại.");
        }

        var goalId = await connection.ExecuteScalarAsync<int>("""
            INSERT INTO SavingGoal(MemberId, GoalName, TargetAmount, SavedAmount, Deadline)
            OUTPUT INSERTED.GoalId
            VALUES(@MemberId, @GoalName, @TargetAmount, @SavedAmount, @Deadline)
            """,
            new { MemberId = memberId, goal.GoalName, goal.TargetAmount, goal.SavedAmount, goal.Deadline },
            tx);

        if (goal.SavedAmount > 0)
        {
            var note = string.IsNullOrWhiteSpace(goal.Note)
                ? "Số tiền tích lũy ban đầu khi tạo mục tiêu"
                : goal.Note.Trim();
            await connection.ExecuteAsync("""
                INSERT INTO SavingGoalHistory(GoalId, MemberId, Amount, TotalAfter, Note)
                VALUES(@GoalId, @MemberId, @Amount, @TotalAfter, @Note)
                """,
                new { GoalId = goalId, MemberId = memberId, Amount = goal.SavedAmount, TotalAfter = goal.SavedAmount, Note = note },
                tx);
        }

        await tx.CommitAsync();
        return goalId;
    }

    public async Task<bool> UpdateSavingGoalAsync(string memberId, int id, SavingGoal goal)
    {
        await using var connection = factory.Create();
        await connection.OpenAsync();
        await using var tx = await connection.BeginTransactionAsync();
        await EnsureSavingHistoryTableAsync(connection, tx);

        var exists = await connection.ExecuteScalarAsync<bool>("""
            SELECT CASE WHEN COUNT(1) > 0 THEN 1 ELSE 0 END
            FROM SavingGoal
            WHERE MemberId = @MemberId AND GoalId <> @Id AND LOWER(LTRIM(RTRIM(GoalName))) = LOWER(@GoalName)
            """,
            new { MemberId = memberId, Id = id, GoalName = goal.GoalName.Trim() },
            tx);
        if (exists)
        {
            await tx.RollbackAsync();
            throw new InvalidOperationException($"Tên mục tiêu \"{goal.GoalName.Trim()}\" đã tồn tại.");
        }

        var oldSaved = await connection.QuerySingleOrDefaultAsync<decimal?>(
            "SELECT SavedAmount FROM SavingGoal WHERE GoalId = @Id AND MemberId = @MemberId",
            new { Id = id, MemberId = memberId },
            tx);

        if (oldSaved is null)
        {
            await tx.RollbackAsync();
            return false;
        }

        var updated = await connection.ExecuteAsync("""
            UPDATE SavingGoal
            SET GoalName = @GoalName, TargetAmount = @TargetAmount, SavedAmount = @SavedAmount, Deadline = @Deadline
            WHERE GoalId = @Id AND MemberId = @MemberId
            """,
            new { Id = id, MemberId = memberId, goal.GoalName, goal.TargetAmount, goal.SavedAmount, goal.Deadline },
            tx) == 1;

        if (updated)
        {
            var delta = goal.SavedAmount - oldSaved.Value;
            if (delta != 0)
            {
                var note = string.IsNullOrWhiteSpace(goal.Note)
                    ? (delta > 0 ? "Nạp thêm tiền tiết kiệm" : "Điều chỉnh số tiền tiết kiệm")
                    : goal.Note.Trim();
                await connection.ExecuteAsync("""
                    INSERT INTO SavingGoalHistory(GoalId, MemberId, Amount, TotalAfter, Note)
                    VALUES(@GoalId, @MemberId, @Amount, @TotalAfter, @Note)
                    """,
                    new { GoalId = id, MemberId = memberId, Amount = delta, TotalAfter = goal.SavedAmount, Note = note },
                    tx);
            }
        }

        await tx.CommitAsync();
        return updated;
    }

    public async Task<bool> DeleteSavingGoalAsync(string memberId, int id)
    {
        await using var connection = factory.Create();
        await EnsureSavingHistoryTableAsync(connection);
        await connection.ExecuteAsync(
            "DELETE FROM SavingGoalHistory WHERE GoalId = @Id AND MemberId = @MemberId",
            new { Id = id, MemberId = memberId });
        return await connection.ExecuteAsync(
            "DELETE FROM SavingGoal WHERE GoalId = @Id AND MemberId = @MemberId",
            new { Id = id, MemberId = memberId }) == 1;
    }

    public async Task<DashboardSummary> GetDashboardAsync(string memberId, DateTime month)
    {
        var start = new DateTime(month.Year, month.Month, 1);
        await using var connection = factory.Create();
        using var multiple = await connection.QueryMultipleAsync("""
            SELECT COALESCE(SUM(CASE WHEN Type=1 THEN Amount ELSE -Amount END),0)
            FROM FinanceTransaction WHERE MemberId=@MemberId;
            SELECT COALESCE(SUM(CASE WHEN Type=1 THEN Amount ELSE 0 END),0) IncomeThisMonth,
                   COALESCE(SUM(CASE WHEN Type=2 THEN Amount ELSE 0 END),0) ExpenseThisMonth
            FROM FinanceTransaction WHERE MemberId=@MemberId AND TransactionDate>=@Start AND TransactionDate<DATEADD(month,1,@Start);
            SELECT c.CategoryId, c.CategoryName, SUM(t.Amount) Amount FROM FinanceTransaction t
            JOIN TransactionCategory c ON c.CategoryId=t.CategoryId
            WHERE t.MemberId=@MemberId AND t.Type=2 AND t.TransactionDate>=@Start AND t.TransactionDate<DATEADD(month,1,@Start)
            GROUP BY c.CategoryId, c.CategoryName ORDER BY Amount DESC;
            """, new { MemberId = memberId, Start = start });
        var result = new DashboardSummary { TotalBalance = await multiple.ReadSingleAsync<decimal>() };
        var monthTotals = await multiple.ReadSingleAsync<MonthTotals>();
        result.IncomeThisMonth = monthTotals.IncomeThisMonth;
        result.ExpenseThisMonth = monthTotals.ExpenseThisMonth;
        result.SpendingByCategory = await multiple.ReadAsync<CategorySpending>();
        return result;
    }

    public async Task<MonthlyReportData> GetMonthlyReportAsync(string memberId, DateTime month, string? period = null)
    {
        DateTime start;
        DateTime end;
        var mode = period?.Trim().ToLowerInvariant();
        if (mode == "day")
        {
            start = month.Date;
            end = start.AddDays(1);
        }
        else if (mode == "year")
        {
            start = new DateTime(month.Year, 1, 1);
            end = start.AddYears(1);
        }
        else
        {
            start = new DateTime(month.Year, month.Month, 1);
            end = start.AddMonths(1);
        }
        await using var connection = factory.Create();
        using var multiple = await connection.QueryMultipleAsync("""
            SELECT c.CategoryName, SUM(t.Amount) Amount FROM FinanceTransaction t
            JOIN TransactionCategory c ON c.CategoryId=t.CategoryId
            WHERE t.MemberId=@MemberId AND t.Type=1 AND t.TransactionDate>=@Start AND t.TransactionDate<@End
            GROUP BY c.CategoryName ORDER BY Amount DESC;

            SELECT c.CategoryId, c.CategoryName, SUM(t.Amount) Amount FROM FinanceTransaction t
            JOIN TransactionCategory c ON c.CategoryId=t.CategoryId
            WHERE t.MemberId=@MemberId AND t.Type=2 AND t.TransactionDate>=@Start AND t.TransactionDate<@End
            GROUP BY c.CategoryId, c.CategoryName ORDER BY Amount DESC;

            SELECT CAST(t.TransactionDate AS DATE) [Date],
                   SUM(CASE WHEN t.Type=1 THEN t.Amount ELSE 0 END) Income,
                   SUM(CASE WHEN t.Type=2 THEN t.Amount ELSE 0 END) Expense
            FROM FinanceTransaction t WHERE t.MemberId=@MemberId AND t.TransactionDate>=@Start AND t.TransactionDate<@End
            GROUP BY CAST(t.TransactionDate AS DATE) ORDER BY [Date];

            SELECT COALESCE(SUM(CASE WHEN Type=1 THEN Amount ELSE 0 END),0) IncomeThisMonth,
                   COALESCE(SUM(CASE WHEN Type=2 THEN Amount ELSE 0 END),0) ExpenseThisMonth
            FROM FinanceTransaction WHERE MemberId=@MemberId AND TransactionDate>=@Start AND TransactionDate<@End;
            """, new { MemberId = memberId, Start = start, End = end });

        var incomeByCategory = await multiple.ReadAsync<CategorySpending>();
        var expenseByCategory = await multiple.ReadAsync<CategorySpending>();
        var dailyBreakdown = await multiple.ReadAsync<DailyAmount>();
        var totals = await multiple.ReadSingleAsync<MonthTotals>();

        return new MonthlyReportData
        {
            TotalIncome = totals.IncomeThisMonth,
            TotalExpense = totals.ExpenseThisMonth,
            IncomeByCategory = incomeByCategory,
            ExpenseByCategory = expenseByCategory,
            DailyBreakdown = dailyBreakdown
        };
    }

    public async Task<IEnumerable<MonthlyTrend>> GetTrendAsync(string memberId, int months = 6)
    {
        await using var connection = factory.Create();
        return await connection.QueryAsync<MonthlyTrend>("""
            SELECT DATEFROMPARTS(YEAR(TransactionDate),MONTH(TransactionDate),1) [Month],
                   SUM(CASE WHEN Type=1 THEN Amount ELSE 0 END) Income,
                   SUM(CASE WHEN Type=2 THEN Amount ELSE 0 END) Expense
            FROM FinanceTransaction WHERE MemberId=@MemberId
                AND TransactionDate>=DATEADD(month,-@Months,DATEFROMPARTS(YEAR(GETUTCDATE()),MONTH(GETUTCDATE()),1))
            GROUP BY DATEFROMPARTS(YEAR(TransactionDate),MONTH(TransactionDate),1) ORDER BY [Month]
            """, new { MemberId = memberId, Months = months });
    }

    public async Task<UserBackupData> ExportBackupAsync(string memberId)
    {
        await using var connection = factory.Create();
        using var multiple = await connection.QueryMultipleAsync("""
            SELECT CategoryId, MemberId, CategoryName, Type, Icon, ColorHex, IsSystem, ImageUrl
            FROM TransactionCategory WHERE MemberId = @MemberId AND IsSystem = 0;

            SELECT t.TransactionId, t.ClientId, t.MemberId, t.CategoryId, c.CategoryName,
                   t.Type, t.Amount, t.Note, t.TransactionDate, t.ReceiptUrl, t.Status, t.UpdatedAt
            FROM FinanceTransaction t
            JOIN TransactionCategory c ON c.CategoryId = t.CategoryId
            WHERE t.MemberId = @MemberId
            ORDER BY t.TransactionDate DESC;

            SELECT BudgetId, MemberId, CategoryId, MonthStart, LimitAmount
            FROM Budget WHERE MemberId = @MemberId;

            SELECT GoalId, MemberId, GoalName, TargetAmount, SavedAmount, Deadline, CreatedAt
            FROM SavingGoal WHERE MemberId = @MemberId;
            """, new { MemberId = memberId });

        return new UserBackupData
        {
            ExportedAt = DateTime.UtcNow,
            CustomCategories = await multiple.ReadAsync<TransactionCategory>(),
            Transactions = await multiple.ReadAsync<FinanceTransaction>(),
            Budgets = await multiple.ReadAsync<Budget>(),
            SavingGoals = await multiple.ReadAsync<SavingGoal>()
        };
    }

    public async Task<int> RestoreBackupAsync(string memberId, UserBackupData data)
    {
        await using var connection = factory.Create();
        var existingCategories = (await GetCategoriesAsync(memberId, null)).ToList();
        foreach (var cat in data.CustomCategories ?? [])
        {
            if (string.IsNullOrWhiteSpace(cat.CategoryName)) continue;
            if (!existingCategories.Any(c => string.Equals(c.CategoryName, cat.CategoryName, StringComparison.OrdinalIgnoreCase) && c.Type == cat.Type))
            {
                var newId = await AddCategoryAsync(memberId, cat, false);
                cat.CategoryId = newId;
                existingCategories.Add(cat);
            }
        }

        var restoredTx = 0;
        foreach (var tx in data.Transactions ?? [])
        {
            if (tx.Amount <= 0) continue;
            var matchCat = existingCategories.FirstOrDefault(c => c.CategoryId == tx.CategoryId)
                ?? existingCategories.FirstOrDefault(c => string.Equals(c.CategoryName, tx.CategoryName, StringComparison.OrdinalIgnoreCase) && c.Type == tx.Type)
                ?? existingCategories.FirstOrDefault(c => c.Type == tx.Type);
            if (matchCat is null) continue;
            tx.CategoryId = matchCat.CategoryId;
            await AddTransactionAsync(memberId, tx);
            restoredTx++;
        }

        foreach (var b in data.Budgets ?? [])
        {
            if (b.LimitAmount <= 0) continue;
            if (b.CategoryId.HasValue && !existingCategories.Any(c => c.CategoryId == b.CategoryId.Value))
            {
                continue;
            }
            await UpsertBudgetAsync(memberId, b);
        }

        var existingGoals = (await GetSavingGoalsAsync(memberId)).ToList();
        foreach (var g in data.SavingGoals ?? [])
        {
            if (string.IsNullOrWhiteSpace(g.GoalName) || g.TargetAmount <= 0) continue;
            if (!existingGoals.Any(eg => string.Equals(eg.GoalName, g.GoalName, StringComparison.OrdinalIgnoreCase)))
            {
                await AddSavingGoalAsync(memberId, g);
            }
        }

        return restoredTx;
    }
}
