using Dapper;
using System.Data;
using System.Security.Cryptography;
using System.Text;
using WebApp.Api.Models;
using WebApp.Api.Services;

namespace WebApp.Api.Repositories;

public sealed class AuthRepository(SqlConnectionFactory factory)
{
    public async Task<bool> EmailExistsAsync(string email)
    {
        await using var connection = factory.Create();
        return await connection.ExecuteScalarAsync<int>("SELECT COUNT(1) FROM Member WHERE Email = @Email", new { Email = email.Trim().ToLowerInvariant() }) > 0;
    }

    public async Task<Member?> FindByEmailAsync(string email)
    {
        await using var connection = factory.Create();
        return await connection.QuerySingleOrDefaultAsync<Member>("""
            SELECT MemberId, Email, PasswordHash, DisplayName, RoleId AS Role, IsActive, CreatedAt
            FROM Member WHERE Email = @Email
            """, new { Email = email.Trim().ToLowerInvariant() });
    }

    public async Task<Member?> FindByIdAsync(string memberId)
    {
        await using var connection = factory.Create();
        return await connection.QuerySingleOrDefaultAsync<Member>("""
            SELECT MemberId, Email, PasswordHash, DisplayName, RoleId AS Role, IsActive, CreatedAt
            FROM Member WHERE MemberId = @MemberId
            """, new { MemberId = memberId });
    }

    public async Task<Member> RegisterAsync(RegisterRequest request)
    {
        var member = new Member
        {
            MemberId = Guid.NewGuid().ToString("N"),
            Email = request.Email.Trim().ToLowerInvariant(),
            PasswordHash = BCrypt.Net.BCrypt.HashPassword(request.Password),
            DisplayName = request.DisplayName.Trim(),
            Role = UserRole.Member,
            IsActive = true,
            CreatedAt = DateTime.UtcNow
        };
        await using var connection = factory.Create();
        await connection.ExecuteAsync("""
            INSERT INTO Member(MemberId, Email, PasswordHash, DisplayName, RoleId, IsActive, CreatedAt)
            VALUES (@MemberId, @Email, @PasswordHash, @DisplayName, @Role, @IsActive, @CreatedAt)
            """, member);
        return member;
    }

    public async Task<bool> ChangePasswordAsync(string memberId, string currentPassword, string newPassword)
    {
        var member = await FindByIdAsync(memberId);
        if (member is null || !BCrypt.Net.BCrypt.Verify(currentPassword, member.PasswordHash)) return false;
        await using var connection = factory.Create();
        return await connection.ExecuteAsync("UPDATE Member SET PasswordHash = @Hash WHERE MemberId = @MemberId",
            new { Hash = BCrypt.Net.BCrypt.HashPassword(newPassword), MemberId = memberId }) == 1;
    }

    public async Task<bool> UpdateProfileAsync(string memberId, string displayName)
    {
        await using var connection = factory.Create();
        return await connection.ExecuteAsync(
            "UPDATE Member SET DisplayName = @DisplayName WHERE MemberId = @MemberId",
            new { DisplayName = displayName.Trim(), MemberId = memberId }) == 1;
    }

    public async Task<Member> FindOrCreateGoogleAsync(string email, string displayName)
    {
        var existing = await FindByEmailAsync(email);
        if (existing is not null) return existing;
        return await RegisterAsync(new RegisterRequest(
            email.Trim().ToLowerInvariant(),
            Guid.NewGuid().ToString("N"),
            string.IsNullOrWhiteSpace(displayName) ? email.Split('@')[0] : displayName.Trim()));
    }

    public async Task<string?> GeneratePasswordResetOtpAsync(string email)
    {
        var member = await FindByEmailAsync(email);
        if (member is null) return null;
        var otp = Random.Shared.Next(100000, 999999).ToString();
        var expiry = DateTime.UtcNow.AddMinutes(10);
        await using var connection = factory.Create();
        await connection.ExecuteAsync(
            "UPDATE Member SET ResetOtp = @Otp, ResetOtpExpiry = @Expiry WHERE MemberId = @MemberId",
            new { Otp = otp, Expiry = expiry, member.MemberId });
        return otp;
    }

    public async Task<bool> ResetPasswordWithOtpAsync(string email, string otp, string newPassword)
    {
        await using var connection = factory.Create();
        var record = await connection.QuerySingleOrDefaultAsync<(string MemberId, string? ResetOtp, DateTime? ResetOtpExpiry)>(
            "SELECT MemberId, ResetOtp, ResetOtpExpiry FROM Member WHERE Email = @Email",
            new { Email = email.Trim().ToLowerInvariant() });
        if (string.IsNullOrEmpty(record.MemberId) ||
            string.IsNullOrWhiteSpace(record.ResetOtp) ||
            !string.Equals(record.ResetOtp.Trim(), otp.Trim(), StringComparison.Ordinal) ||
            record.ResetOtpExpiry is null ||
            record.ResetOtpExpiry.Value < DateTime.UtcNow)
        {
            return false;
        }
        return await connection.ExecuteAsync(
            "UPDATE Member SET PasswordHash = @Hash, ResetOtp = NULL, ResetOtpExpiry = NULL WHERE MemberId = @MemberId",
            new { Hash = BCrypt.Net.BCrypt.HashPassword(newPassword), record.MemberId }) == 1;
    }
}
