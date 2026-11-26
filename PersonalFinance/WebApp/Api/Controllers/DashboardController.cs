using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApp.Api.Models;
using WebApp.Api.Repositories;

namespace WebApp.Api.Controllers;

[Authorize, Route("api/dashboard")]
public sealed class DashboardController(FinanceRepository repository) : ApiControllerBase
{
    [HttpGet] public async Task<DashboardSummary> Get([FromQuery] DateTime? month) => await repository.GetDashboardAsync(MemberId, month ?? DateTime.Today);
}
