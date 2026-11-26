using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApp.Api.Models;
using WebApp.Api.Repositories;

namespace WebApp.Api.Controllers;

[Authorize, Route("api/reports")]
public sealed class ReportsController(FinanceRepository repository) : ApiControllerBase
{
    [HttpGet("monthly")]
    public async Task<MonthlyReportData> Monthly([FromQuery] DateTime? month, [FromQuery] string? period) =>
        await repository.GetMonthlyReportAsync(MemberId, month ?? DateTime.Today, period);

    [HttpGet("trend")]
    public async Task<IEnumerable<MonthlyTrend>> Trend([FromQuery] int months = 6) =>
        await repository.GetTrendAsync(MemberId, Math.Clamp(months, 1, 24));
}

