using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;

namespace WebApp.Api.Controllers;

[ApiController]
public abstract class ApiControllerBase : ControllerBase
{
    protected string MemberId => User.FindFirstValue(ClaimTypes.NameIdentifier)
        ?? throw new UnauthorizedAccessException("Missing member identifier.");
}
