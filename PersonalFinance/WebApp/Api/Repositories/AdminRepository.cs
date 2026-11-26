using Dapper;
using WebApp.Api.Models;
using WebApp.Api.Services;

namespace WebApp.Api.Repositories;

public sealed class AdminRepository(SqlConnectionFactory factory)
{
    public async Task<IEnumerable<Member>> GetMembersAsync(string? search)
    {
        await using var connection = factory.Create();
        return await connection.QueryAsync<Member>("""
            SELECT MemberId, Email, DisplayName, RoleId AS Role, IsActive, CreatedAt
            FROM Member
            WHERE @Search IS NULL OR Email LIKE '%' + @Search + '%' OR DisplayName LIKE N'%' + @Search + N'%'
            ORDER BY CreatedAt DESC
            """, new { Search = string.IsNullOrWhiteSpace(search) ? null : search.Trim() });
    }

    public async Task<bool> SetRoleAsync(string memberId, UserRole role)
    {
        await using var connection = factory.Create();
        return await connection.ExecuteAsync("UPDATE Member SET RoleId = @Role WHERE MemberId = @MemberId", new { MemberId = memberId, Role = role }) == 1;
    }

    public async Task<bool> SetActiveAsync(string memberId, bool active)
    {
        await using var connection = factory.Create();
        return await connection.ExecuteAsync("UPDATE Member SET IsActive = @Active WHERE MemberId = @MemberId", new { MemberId = memberId, Active = active }) == 1;
    }

    public async Task<bool> SetPasswordAsync(string memberId, string newPassword)
    {
        await using var connection = factory.Create();
        return await connection.ExecuteAsync(
            "UPDATE Member SET PasswordHash = @Hash WHERE MemberId = @MemberId",
            new { MemberId = memberId, Hash = BCrypt.Net.BCrypt.HashPassword(newPassword) }) == 1;
    }

    public async Task<bool> DeleteMemberAsync(string memberId)
    {
        await using var connection = factory.Create();
        await connection.OpenAsync();
        await using var tx = await connection.BeginTransactionAsync();
        try
        {
            await connection.ExecuteAsync("DELETE FROM SavingGoalHistory WHERE MemberId = @MemberId", new { MemberId = memberId }, tx);
            await connection.ExecuteAsync("DELETE FROM SavingGoal WHERE MemberId = @MemberId", new { MemberId = memberId }, tx);
            await connection.ExecuteAsync("DELETE FROM Budget WHERE MemberId = @MemberId", new { MemberId = memberId }, tx);
            await connection.ExecuteAsync("DELETE FROM FinanceTransaction WHERE MemberId = @MemberId", new { MemberId = memberId }, tx);
            await connection.ExecuteAsync("DELETE FROM Category WHERE MemberId = @MemberId", new { MemberId = memberId }, tx);
            var affected = await connection.ExecuteAsync("DELETE FROM Member WHERE MemberId = @MemberId", new { MemberId = memberId }, tx);
            await tx.CommitAsync();
            return affected > 0;
        }
        catch
        {
            await tx.RollbackAsync();
            throw;
        }
    }

    public async Task<AdminDashboardData> GetDashboardAsync()
    {
        await using var connection = factory.Create();
        using var multiple = await connection.QueryMultipleAsync("""
            SELECT COUNT(1) FROM Member;
            SELECT COUNT(1) FROM Member WHERE IsActive=1;
            SELECT COUNT(1) FROM FinanceTransaction;
            SELECT COALESCE(SUM(CASE WHEN Type=1 THEN Amount ELSE 0 END),0) AS IncomeThisMonth,
                   COALESCE(SUM(CASE WHEN Type=2 THEN Amount ELSE 0 END),0) AS ExpenseThisMonth
            FROM FinanceTransaction;
            SELECT DATEFROMPARTS(YEAR(TransactionDate),MONTH(TransactionDate),1) [Month],
                   SUM(CASE WHEN Type=1 THEN Amount ELSE 0 END) Income,
                   SUM(CASE WHEN Type=2 THEN Amount ELSE 0 END) Expense
            FROM FinanceTransaction
            WHERE TransactionDate>=DATEADD(month,-6,DATEFROMPARTS(YEAR(GETUTCDATE()),MONTH(GETUTCDATE()),1))
            GROUP BY DATEFROMPARTS(YEAR(TransactionDate),MONTH(TransactionDate),1) ORDER BY [Month];
            """);
        var data = new AdminDashboardData
        {
            TotalMembers = await multiple.ReadSingleAsync<int>(),
            ActiveMembers = await multiple.ReadSingleAsync<int>(),
            TotalTransactions = await multiple.ReadSingleAsync<int>()
        };
        var totals = await multiple.ReadSingleAsync<MonthTotals>();
        data.TotalSystemIncome = totals.IncomeThisMonth;
        data.TotalSystemExpense = totals.ExpenseThisMonth;
        data.SystemTrend = await multiple.ReadAsync<MonthlyTrend>();
        return data;
    }

    public async Task<PagedResult<AdminTransaction>> GetTransactionsAsync(AdminTransactionQuery query)
    {
        query.Page = Math.Max(1, query.Page);
        query.PageSize = Math.Clamp(query.PageSize, 1, 100);
        var where = " WHERE 1=1";
        if (!string.IsNullOrWhiteSpace(query.Search))
        {
            where += " AND (t.Note LIKE N'%' + @Search + N'%' OR c.CategoryName LIKE N'%' + @Search + N'%' OR m.DisplayName LIKE N'%' + @Search + N'%' OR m.Email LIKE '%' + @Search + '%')";
        }
        if (!string.IsNullOrWhiteSpace(query.Status))
        {
            where += " AND t.Status = @Status";
        }
        if (query.From.HasValue)
        {
            where += " AND t.TransactionDate >= @From";
        }
        if (query.To.HasValue)
        {
            where += " AND t.TransactionDate < DATEADD(day, 1, @To)";
        }

        var parameters = new DynamicParameters();
        parameters.Add("Search", query.Search?.Trim());
        parameters.Add("Status", query.Status?.Trim());
        parameters.Add("From", query.From);
        parameters.Add("To", query.To);
        parameters.Add("Offset", (query.Page - 1) * query.PageSize);
        parameters.Add("PageSize", query.PageSize);

        await using var connection = factory.Create();
        using var multiple = await connection.QueryMultipleAsync($"""
            SELECT COUNT(1)
            FROM FinanceTransaction t
            JOIN Member m ON m.MemberId = t.MemberId
            JOIN TransactionCategory c ON c.CategoryId = t.CategoryId
            {where};

            SELECT t.TransactionId, t.MemberId, m.DisplayName AS MemberName, m.Email AS MemberEmail,
                   t.CategoryId, c.CategoryName,
                   t.Type, t.Amount, t.Note, t.TransactionDate, t.ReceiptUrl, t.Status
            FROM FinanceTransaction t
            JOIN Member m ON m.MemberId = t.MemberId
            JOIN TransactionCategory c ON c.CategoryId = t.CategoryId
            {where}
            ORDER BY t.TransactionDate DESC, t.TransactionId DESC
            OFFSET @Offset ROWS FETCH NEXT @PageSize ROWS ONLY;
            """, parameters);

        return new PagedResult<AdminTransaction>
        {
            TotalItems = await multiple.ReadSingleAsync<int>(),
            Items = await multiple.ReadAsync<AdminTransaction>(),
            Page = query.Page,
            PageSize = query.PageSize
        };
    }

    public async Task<bool> UpdateTransactionStatusAsync(long transactionId, string status)
    {
        await using var connection = factory.Create();
        return await connection.ExecuteAsync(
            "UPDATE FinanceTransaction SET Status = @Status, UpdatedAt = SYSUTCDATETIME() WHERE TransactionId = @TransactionId",
            new { TransactionId = transactionId, Status = status }) == 1;
    }
}
