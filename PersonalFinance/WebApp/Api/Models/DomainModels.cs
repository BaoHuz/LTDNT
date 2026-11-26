using System.ComponentModel.DataAnnotations;

namespace WebApp.Api.Models;

public enum UserRole : byte { Member = 1, Admin = 2 }
public enum TransactionType : byte { Income = 1, Expense = 2 }

public sealed class Member
{
    public string MemberId { get; set; } = null!;
    public string Email { get; set; } = null!;
    public string PasswordHash { get; set; } = null!;
    public string DisplayName { get; set; } = null!;
    public UserRole Role { get; set; }
    public bool IsActive { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class TransactionCategory
{
    public int CategoryId { get; set; }
    public string? MemberId { get; set; }
    public string CategoryName { get; set; } = "";
    public TransactionType Type { get; set; }
    public string Icon { get; set; } = "category";
    public string ColorHex { get; set; } = "#607D8B";
    public bool IsSystem { get; set; }
    public string? ImageUrl { get; set; }
}

public sealed class FinanceTransaction
{
    public long TransactionId { get; set; }
    public Guid ClientId { get; set; }
    public string? MemberId { get; set; }
    public int CategoryId { get; set; }
    public string? CategoryName { get; set; }
    public TransactionType Type { get; set; }
    public decimal Amount { get; set; }
    public string? Note { get; set; }
    public DateTime TransactionDate { get; set; }
    public string? ReceiptUrl { get; set; }
    public string Status { get; set; } = "Pending";
    public DateTime UpdatedAt { get; set; }
}

public sealed class Budget
{
    public int BudgetId { get; set; }
    public string? MemberId { get; set; }
    public int? CategoryId { get; set; }
    public string? CategoryName { get; set; }
    public DateTime MonthStart { get; set; }
    public decimal LimitAmount { get; set; }
    public decimal SpentAmount { get; set; }
    public decimal RemainingAmount => LimitAmount - SpentAmount;
    public decimal UsedPercent => LimitAmount <= 0 ? 0 : Math.Round(SpentAmount / LimitAmount * 100, 2);
}

public sealed class SavingGoal
{
    public int GoalId { get; set; }
    public string? MemberId { get; set; }
    public string GoalName { get; set; } = "";
    public decimal TargetAmount { get; set; }
    public decimal SavedAmount { get; set; }
    public DateTime? Deadline { get; set; }
    public string? Note { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class SavingGoalHistoryItem
{
    public long HistoryId { get; set; }
    public int GoalId { get; set; }
    public string GoalName { get; set; } = "";
    public decimal Amount { get; set; }
    public decimal TotalAfter { get; set; }
    public string? Note { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class DashboardSummary
{
    public decimal TotalBalance { get; set; }
    public decimal IncomeThisMonth { get; set; }
    public decimal ExpenseThisMonth { get; set; }
    public decimal NetThisMonth => IncomeThisMonth - ExpenseThisMonth;
    public IEnumerable<CategorySpending> SpendingByCategory { get; set; } = [];
}

public sealed class CategorySpending
{
    public int CategoryId { get; set; }
    public string CategoryName { get; set; } = null!;
    public decimal Amount { get; set; }
}

public sealed class MonthTotals
{
    public decimal IncomeThisMonth { get; set; }
    public decimal ExpenseThisMonth { get; set; }
}

public sealed class DeletedTransaction
{
    public long TransactionId { get; set; }
    public string? ReceiptUrl { get; set; }
}

public sealed record RegisterRequest(
    [param: Required, EmailAddress] string Email,
    [param: Required, MinLength(6)] string Password,
    [param: Required, MaxLength(80)] string DisplayName);
public sealed record LoginRequest([param: Required, EmailAddress] string Email, [param: Required] string Password);
public sealed record GoogleLoginRequest(
    string? IdToken = null,
    string? AccessToken = null);
public sealed record ForgotPasswordRequest([param: Required, EmailAddress] string Email);
public sealed record ResetPasswordRequest(
    [param: Required, EmailAddress] string Email,
    [param: Required] string Otp,
    [param: Required, MinLength(6)] string NewPassword);
public sealed record UpdateProfileRequest([param: Required, MaxLength(80)] string DisplayName);
public sealed record ChangePasswordRequest([param: Required] string CurrentPassword, [param: Required, MinLength(6)] string NewPassword);
public sealed record AdminSetPasswordRequest([param: Required, MinLength(6)] string NewPassword);
public sealed record LoginResponse(bool Success, string Message, string? Token, string? Email, string? DisplayName, UserRole? Role);

public sealed class TransactionQuery
{
    public int Page { get; set; } = 1;
    public int PageSize { get; set; } = 20;
    public string? Search { get; set; }
    public int? CategoryId { get; set; }
    public long? ExcludeId { get; set; }
    public TransactionType? Type { get; set; }
    public DateTime? From { get; set; }
    public DateTime? To { get; set; }
}

public sealed class PagedResult<T>
{
    public IEnumerable<T> Items { get; set; } = [];
    public int Page { get; set; }
    public int PageSize { get; set; }
    public int TotalItems { get; set; }
    public int TotalPages => PageSize == 0 ? 0 : (int)Math.Ceiling((double)TotalItems / PageSize);
}

public sealed class MonthlyReportData
{
    public decimal TotalIncome { get; set; }
    public decimal TotalExpense { get; set; }
    public decimal NetAmount => TotalIncome - TotalExpense;
    public IEnumerable<CategorySpending> IncomeByCategory { get; set; } = [];
    public IEnumerable<CategorySpending> ExpenseByCategory { get; set; } = [];
    public IEnumerable<DailyAmount> DailyBreakdown { get; set; } = [];
}

public sealed class DailyAmount
{
    public DateTime Date { get; set; }
    public decimal Income { get; set; }
    public decimal Expense { get; set; }
}

public sealed class MonthlyTrend
{
    public DateTime Month { get; set; }
    public decimal Income { get; set; }
    public decimal Expense { get; set; }
}

public sealed class AdminDashboardData
{
    public int TotalMembers { get; set; }
    public int ActiveMembers { get; set; }
    public int TotalTransactions { get; set; }
    public decimal TotalSystemIncome { get; set; }
    public decimal TotalSystemExpense { get; set; }
    public IEnumerable<MonthlyTrend> SystemTrend { get; set; } = [];
}

public sealed class AdminTransaction
{
    public long TransactionId { get; set; }
    public string MemberId { get; set; } = null!;
    public string MemberName { get; set; } = null!;
    public string MemberEmail { get; set; } = null!;
    public int CategoryId { get; set; }
    public string CategoryName { get; set; } = null!;
    public TransactionType Type { get; set; }
    public decimal Amount { get; set; }
    public string? Note { get; set; }
    public DateTime TransactionDate { get; set; }
    public string? ReceiptUrl { get; set; }
    public string Status { get; set; } = "Pending";
}

public sealed class AdminTransactionQuery
{
    public int Page { get; set; } = 1;
    public int PageSize { get; set; } = 20;
    public string? Search { get; set; }
    public string? Status { get; set; }
    public DateTime? From { get; set; }
    public DateTime? To { get; set; }
}

public sealed record UpdateTransactionStatusRequest([param: Required] string Status);

public sealed class UserBackupData
{
    public DateTime ExportedAt { get; set; } = DateTime.UtcNow;
    public IEnumerable<TransactionCategory> CustomCategories { get; set; } = [];
    public IEnumerable<FinanceTransaction> Transactions { get; set; } = [];
    public IEnumerable<Budget> Budgets { get; set; } = [];
    public IEnumerable<SavingGoal> SavingGoals { get; set; } = [];
}
