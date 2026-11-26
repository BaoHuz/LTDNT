using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApp.Api.Models;
using WebApp.Api.Repositories;

namespace WebApp.Api.Controllers;

[Authorize, Route("api/saving-goals")]
public sealed class SavingGoalsController(FinanceRepository repository) : ApiControllerBase
{
    [HttpGet]
    public async Task<IEnumerable<SavingGoal>> Get() =>
        await repository.GetSavingGoalsAsync(MemberId);

    [HttpGet("history")]
    public async Task<IEnumerable<SavingGoalHistoryItem>> GetHistory([FromQuery] int? goalId) =>
        await repository.GetSavingGoalHistoryAsync(MemberId, goalId);

    [HttpGet("{id:int}/history")]
    public async Task<IEnumerable<SavingGoalHistoryItem>> GetGoalHistory(int id) =>
        await repository.GetSavingGoalHistoryAsync(MemberId, id);

    [HttpPost]
    public async Task<IActionResult> Add(SavingGoal goal)
    {
        if (string.IsNullOrWhiteSpace(goal.GoalName))
            return BadRequest(new { message = "Tên mục tiêu tiết kiệm là bắt buộc." });
        if (goal.TargetAmount <= 0)
            return BadRequest(new { message = "Số tiền mục tiêu phải lớn hơn 0." });
        try
        {
            return Ok(new { goalId = await repository.AddSavingGoalAsync(MemberId, goal) });
        }
        catch (InvalidOperationException ex)
        {
            return Conflict(new { message = ex.Message });
        }
    }

    [HttpPut("{id:int}")]
    public async Task<IActionResult> Update(int id, SavingGoal goal)
    {
        if (string.IsNullOrWhiteSpace(goal.GoalName))
            return BadRequest(new { message = "Tên mục tiêu tiết kiệm là bắt buộc." });
        if (goal.TargetAmount <= 0)
            return BadRequest(new { message = "Số tiền mục tiêu phải lớn hơn 0." });
        try
        {
            return await repository.UpdateSavingGoalAsync(MemberId, id, goal) ? NoContent() : NotFound();
        }
        catch (InvalidOperationException ex)
        {
            return Conflict(new { message = ex.Message });
        }
    }

    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int id) =>
        await repository.DeleteSavingGoalAsync(MemberId, id) ? NoContent() : NotFound();
}
