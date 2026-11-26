using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApp.Api.Models;
using WebApp.Api.Repositories;

namespace WebApp.Api.Controllers;

[Authorize(Roles = nameof(UserRole.Admin)), Route("api/admin")]
public sealed class AdminController(AdminRepository repository) : ApiControllerBase
{
    [HttpGet("members")]
    public async Task<IEnumerable<Member>> GetMembers([FromQuery] string? search) =>
        await repository.GetMembersAsync(search);

    [HttpPut("members/{id}/role")]
    public async Task<IActionResult> SetRole(string id, [FromBody] UserRole role) =>
        await repository.SetRoleAsync(id, role) ? NoContent() : NotFound();

    [HttpPut("members/{id}/active")]
    public async Task<IActionResult> SetActive(string id, [FromBody] bool active) =>
        id == MemberId && !active ? BadRequest(new { message = "Không thể tự khóa tài khoản đang đăng nhập." }) :
        await repository.SetActiveAsync(id, active) ? NoContent() : NotFound();

    [HttpPut("members/{id}/password")]
    public async Task<IActionResult> SetPassword(string id, AdminSetPasswordRequest request) =>
        await repository.SetPasswordAsync(id, request.NewPassword)
            ? Ok(new { message = "Đổi mật khẩu thành công." })
            : NotFound(new { message = "Không tìm thấy tài khoản." });

    [HttpDelete("members/{id}")]
    public async Task<IActionResult> DeleteMember(string id)
    {
        if (id == MemberId)
        {
            return BadRequest(new { message = "Không thể tự xóa tài khoản đang đăng nhập." });
        }
        return await repository.DeleteMemberAsync(id)
            ? Ok(new { message = "Xóa tài khoản thành viên thành công." })
            : NotFound(new { message = "Không tìm thấy tài khoản cần xóa." });
    }

    [HttpGet("dashboard")]
    public async Task<AdminDashboardData> Dashboard() =>
        await repository.GetDashboardAsync();

    [HttpGet("transactions")]
    public async Task<PagedResult<AdminTransaction>> GetTransactions([FromQuery] AdminTransactionQuery query) =>
        await repository.GetTransactionsAsync(query);

    [HttpPut("transactions/{id:long}/status")]
    public async Task<IActionResult> UpdateTransactionStatus(long id, [FromBody] UpdateTransactionStatusRequest request)
    {
        var validStatuses = new[] { "Pending", "Approved", "Cancelled" };
        var matched = validStatuses.FirstOrDefault(s => string.Equals(s, request.Status?.Trim(), StringComparison.OrdinalIgnoreCase));
        if (matched is null)
        {
            return BadRequest(new { message = "Trạng thái không hợp lệ. Chỉ chấp nhận: Pending, Approved, Cancelled." });
        }
        return await repository.UpdateTransactionStatusAsync(id, matched)
            ? Ok(new { message = "Cập nhật trạng thái thành công.", status = matched })
            : NotFound(new { message = "Không tìm thấy giao dịch." });
    }
}
