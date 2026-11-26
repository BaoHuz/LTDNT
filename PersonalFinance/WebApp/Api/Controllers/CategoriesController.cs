using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApp.Api.Models;
using WebApp.Api.Repositories;
using WebApp.Api.Services;

namespace WebApp.Api.Controllers;

[Authorize, Route("api/categories")]
public sealed class CategoriesController(FinanceRepository repository, FileStorageService files) : ApiControllerBase
{
    [HttpGet] public async Task<IEnumerable<TransactionCategory>> Get([FromQuery] TransactionType? type) => await repository.GetCategoriesAsync(MemberId, type);

    [HttpPost]
    public async Task<IActionResult> Add(TransactionCategory category)
    {
        if (string.IsNullOrWhiteSpace(category.CategoryName)) return BadRequest(new { message = "Tên danh mục là bắt buộc." });
        return Ok(new { categoryId = await repository.AddCategoryAsync(MemberId, category) });
    }

    [HttpPut("{id:int}")]
    public async Task<IActionResult> Update(int id, TransactionCategory category)
    {
        var result = await repository.UpdateCategoryAsync(MemberId, id, category, User.IsInRole(UserRole.Admin.ToString()));
        if (!result.Updated) return NotFound();
        if (!string.IsNullOrWhiteSpace(result.OldImageUrl) &&
            !string.Equals(result.OldImageUrl, category.ImageUrl, StringComparison.OrdinalIgnoreCase))
        {
            files.DeleteLocalFile(result.OldImageUrl);
        }
        return NoContent();
    }

    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int id)
    {
        var result = await repository.DeleteCategoryAsync(MemberId, id, User.IsInRole(UserRole.Admin.ToString()));
        if (!result.Deleted) return Conflict(new { message = result.Error });
        files.DeleteLocalFile(result.ImageUrl);
        return NoContent();
    }

    [Authorize(Roles = nameof(UserRole.Admin)), HttpPost("system")]
    public async Task<IActionResult> AddSystem(TransactionCategory category)
    {
        if (string.IsNullOrWhiteSpace(category.CategoryName)) return BadRequest(new { message = "Tên danh mục là bắt buộc." });
        return Ok(new { categoryId = await repository.AddCategoryAsync(MemberId, category, true) });
    }

    [HttpPost("image")]
    [RequestSizeLimit(FileStorageService.MaxFileSizeBytes)]
    public async Task<IActionResult> UploadImage(IFormFile? file, CancellationToken cancellationToken)
    {
        try { return Ok(new { url = await files.SaveCategoryImageAsync(file, cancellationToken) }); }
        catch (ArgumentException ex) { return BadRequest(new { message = ex.Message }); }
    }
}
