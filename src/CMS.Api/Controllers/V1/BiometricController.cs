using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Attendance;
using CMS.Models.Attendance;
using CMS.Models.Core;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/biometric")]
[Authorize]
[RequiresModule("BIO")]
public sealed class BiometricController : CmsApiControllerBase
{
    private readonly IAttendanceService _attendance;

    public BiometricController(IAttendanceService attendance) => _attendance = attendance;

    [HttpPost("sync")]
    [Authorize(Roles = "SA,RG,HOD")]
    public async Task<ActionResult<ApiResponse<BiometricSyncLogDto>>> SyncBatch(
        [FromBody] BiometricSyncBatchRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var result = await _attendance.SyncBiometricBatchAsync(
                request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<BiometricSyncLogDto>.Ok(result, "Biometric batch processed.", HttpContext.GetTraceId()));
        });

    [HttpGet("logs")]
    [Authorize(Roles = "SA,MG,RG,HOD")]
    public async Task<ActionResult<ApiResponse<List<BiometricSyncLogDto>>>> ListLogs(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<BiometricSyncLogDto>>.Ok(
            await _attendance.ListBiometricSyncLogsAsync(User.GetUserId(), User.GetPrimaryRole(), ct),
            "Biometric sync logs loaded.",
            HttpContext.GetTraceId())));
}
