using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using WebApp.Api.Models;
using WebApp.Api.Repositories;
using WebApp.Api.Services;

namespace WebApp.Api.Controllers;

[Authorize, Route("api/transactions")]
public sealed class TransactionsController(FinanceRepository repository, FileStorageService files) : ApiControllerBase
{
    private const decimal MaxTransactionAmount = 999_999_999_999m;

    [HttpGet]
    public async Task<PagedResult<FinanceTransaction>> Get([FromQuery] TransactionQuery query) =>
        await repository.GetTransactionsAsync(MemberId, query);

    [HttpPost]
    public async Task<IActionResult> Add([FromBody] FinanceTransaction? item)
    {
        var validationError = ValidateTransactionInput(item);
        if (validationError is not null)
        {
            await CleanupOrphanReceiptIfNeededAsync(item?.ReceiptUrl);
            return BadRequest(new { message = validationError });
        }

        try
        {
            var result = await repository.AddTransactionAsync(MemberId, item!);
            if (!string.IsNullOrWhiteSpace(result.ReplacedReceiptUrl) &&
                !string.Equals(result.ReplacedReceiptUrl, item!.ReceiptUrl, StringComparison.OrdinalIgnoreCase))
            {
                files.DeleteLocalFile(result.ReplacedReceiptUrl);
            }
            return Ok(new { transactionId = result.TransactionId });
        }
        catch (SqlException ex) when (ex.Number is 50001 or 50002)
        {
            await CleanupOrphanReceiptIfNeededAsync(item?.ReceiptUrl);
            return BadRequest(new { message = ex.Message });
        }
        catch (SqlException)
        {
            await CleanupOrphanReceiptIfNeededAsync(item?.ReceiptUrl);
            return StatusCode(StatusCodes.Status503ServiceUnavailable, new
            {
                message = "Không thể lưu giao dịch vào cơ sở dữ liệu. Vui lòng thử lại sau."
            });
        }
        catch
        {
            await CleanupOrphanReceiptIfNeededAsync(item?.ReceiptUrl);
            throw;
        }
    }

    [HttpPut("{id:long}")]
    public async Task<IActionResult> Update(long id, [FromBody] FinanceTransaction? item)
    {
        if (id <= 0) return BadRequest(new { message = "Mã giao dịch không hợp lệ." });

        var validationError = ValidateTransactionInput(item);
        if (validationError is not null)
        {
            return BadRequest(new { message = validationError });
        }

        try
        {
            var result = await repository.UpdateTransactionAsync(
                MemberId,
                id,
                item!,
                User.IsInRole(UserRole.Admin.ToString()));

            if (result.Error is not null)
            {
                await CleanupOrphanReceiptIfNeededAsync(item!.ReceiptUrl);
                return Conflict(new { message = result.Error });
            }

            if (!result.Updated)
            {
                await CleanupOrphanReceiptIfNeededAsync(item!.ReceiptUrl);
                return NotFound(new { message = "Không tìm thấy giao dịch hoặc danh mục không hợp lệ." });
            }

            if (!string.IsNullOrWhiteSpace(result.OldReceiptUrl) &&
                !string.Equals(result.OldReceiptUrl, item!.ReceiptUrl, StringComparison.OrdinalIgnoreCase))
            {
                files.DeleteLocalFile(result.OldReceiptUrl);
            }

            return NoContent();
        }
        catch (SqlException ex) when (ex.Number is 50001 or 50002)
        {
            await CleanupOrphanReceiptIfNeededAsync(item?.ReceiptUrl);
            return BadRequest(new { message = ex.Message });
        }
        catch (SqlException)
        {
            await CleanupOrphanReceiptIfNeededAsync(item?.ReceiptUrl);
            return StatusCode(StatusCodes.Status503ServiceUnavailable, new
            {
                message = "Không thể cập nhật giao dịch vào cơ sở dữ liệu. Vui lòng thử lại sau."
            });
        }
    }

    [HttpDelete("{id:long}")]
    public async Task<IActionResult> Delete(long id)
    {
        if (id <= 0) return BadRequest(new { message = "Mã giao dịch không hợp lệ." });
        var result = await repository.DeleteTransactionAsync(MemberId, id);
        if (result.Error is not null) return Conflict(new { message = result.Error });
        if (result.Deleted is null) return NotFound(new { message = "Không tìm thấy giao dịch cần xóa." });
        files.DeleteLocalFile(result.Deleted.ReceiptUrl);
        return NoContent();
    }

    [HttpPost("receipt")]
    [RequestSizeLimit(FileStorageService.MaxFileSizeBytes)]
    public async Task<IActionResult> UploadReceipt(IFormFile? file, CancellationToken cancellationToken)
    {
        try
        {
            var url = await files.SaveReceiptAsync(file, cancellationToken);
            return Ok(new { url });
        }
        catch (ArgumentException ex)
        {
            return BadRequest(new { message = ex.Message });
        }
    }

    private static string? ValidateTransactionInput(FinanceTransaction? item)
    {
        if (item is null) return "Dữ liệu giao dịch không hợp lệ.";
        if (item.Amount <= 0) return "Số tiền phải lớn hơn 0.";
        if (item.Amount > MaxTransactionAmount) return "Số tiền vượt quá giới hạn cho phép.";
        if (item.CategoryId <= 0) return "Vui lòng chọn danh mục thu/chi hợp lệ.";
        if (!Enum.IsDefined(typeof(TransactionType), item.Type)) return "Loại giao dịch không hợp lệ.";

        if (item.TransactionDate == default)
        {
            item.TransactionDate = DateTime.UtcNow;
        }
        else if (item.TransactionDate.Year is < 1900 or > 2100)
        {
            return "Ngày giao dịch không hợp lệ (năm phải nằm trong khoảng 1900 - 2100).";
        }

        item.Note = string.IsNullOrWhiteSpace(item.Note) ? null : item.Note.Trim();
        if (item.Note is { Length: > 500 })
        {
            return "Ghi chú không được vượt quá 500 ký tự.";
        }

        item.ReceiptUrl = string.IsNullOrWhiteSpace(item.ReceiptUrl) ? null : item.ReceiptUrl.Trim();
        if (!FileStorageService.IsValidReceiptUrl(item.ReceiptUrl))
        {
            return "Đường dẫn ảnh hóa đơn không hợp lệ.";
        }

        return null;
    }

    private async Task CleanupOrphanReceiptIfNeededAsync(string? receiptUrl)
    {
        if (string.IsNullOrWhiteSpace(receiptUrl)) return;
        try
        {
            if (!await repository.IsReceiptInUseAsync(receiptUrl))
            {
                files.DeleteLocalFile(receiptUrl);
            }
        }
        catch
        {

            files.DeleteLocalFile(receiptUrl);
        }
    }
}
