using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApp.Api.Models;
using WebApp.Api.Repositories;

namespace WebApp.Api.Controllers;

[Authorize, Route("api/backup")]
public sealed class BackupController(FinanceRepository repository) : ApiControllerBase
{
    [HttpGet("export")]
    public async Task<UserBackupData> Export() =>
        await repository.ExportBackupAsync(MemberId);

    [HttpPost("restore")]
    public async Task<IActionResult> Restore([FromBody] UserBackupData data)
    {
        var count = await repository.RestoreBackupAsync(MemberId, data);
        return Ok(new
        {
            message = $"Khôi phục dữ liệu thành công ({count} giao dịch đã đồng bộ).",
            restoredTransactions = count
        });
    }
}
