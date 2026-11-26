using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApp.Api.Models;
using WebApp.Api.Repositories;

namespace WebApp.Api.Controllers;

[Authorize, Route("api/budgets")]
public sealed class BudgetsController(FinanceRepository repository) : ApiControllerBase
{
    [HttpGet] public async Task<IEnumerable<Budget>> Get([FromQuery] DateTime? month) => await repository.GetBudgetsAsync(MemberId, month ?? DateTime.Today);

    [HttpPost]
    public async Task<IActionResult> Save(Budget budget)
    {
        if (budget.LimitAmount <= 0) return BadRequest(new { message = "Hạn mức phải lớn hơn 0." });
        return Ok(new { budgetId = await repository.UpsertBudgetAsync(MemberId, budget) });
    }

    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int id) => await repository.DeleteBudgetAsync(MemberId, id) ? NoContent() : NotFound();
}
