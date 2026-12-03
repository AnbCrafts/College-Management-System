using CMS.Api.Extensions;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[AllowAnonymous]
public sealed class HealthController : ControllerBase
{
    private readonly ISystemRepository _sysRepo;

    public HealthController(ISystemRepository sysRepo) => _sysRepo = sysRepo;

    [HttpGet("/health/live")]
    [HttpGet("/api/v1/health/live")]
    public IActionResult Live() =>
        Ok(ApiResponse<object>.Ok(new { status = "Live", utcNow = DateTime.UtcNow }, "API process is live", HttpContext.GetTraceId()));

    [HttpGet("/health/ready")]
    [HttpGet("/api/v1/health/ready")]
    public async Task<IActionResult> Ready(CancellationToken ct)
    {
        var (isHealthy, utcNow) = await _sysRepo.PingAsync(ct);
        if (!isHealthy)
            return StatusCode(503, ApiResponse.Fail("Database readiness check failed.", "DB_UNAVAILABLE", null, HttpContext.GetTraceId()));

        return Ok(ApiResponse<object>.Ok(new { status = "Ready", dbUtcNow = utcNow }, "All dependencies ready", HttpContext.GetTraceId()));
    }
}
