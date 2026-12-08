using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Attendance;
using CMS.Models.Attendance;
using CMS.Models.Core;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/attendance")]
[Authorize]
[RequiresModule("ATT")]
public sealed class AttendanceController : CmsApiControllerBase
{
    private readonly IAttendanceService _attendance;

    public AttendanceController(IAttendanceService attendance) => _attendance = attendance;

    [HttpPost("sessions")]
    [Authorize(Roles = "SA,HOD,FAC")]
    public async Task<ActionResult<ApiResponse<SaveBulkAttendanceResult>>> SaveBulk([FromBody] SaveBulkAttendanceRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var result = await _attendance.SaveBulkAsync(request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/attendance/sessions/{result.SessionId}", ApiResponse<SaveBulkAttendanceResult>.Ok(result, $"Attendance saved. {result.AlertsQueued} shortage alert(s) queued.", HttpContext.GetTraceId()));
        });

    [HttpGet("shortage")]
    [Authorize(Roles = "SA,MG,RG,HOD,FAC")]
    public async Task<ActionResult<ApiResponse<List<AttendanceShortageRowDto>>>> Shortage(
        [FromQuery] int sectionId, [FromQuery] int? courseId, [FromQuery] decimal threshold = 75.00m,
        [FromQuery] DateTime? fromDate = null, [FromQuery] DateTime? toDate = null, CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<List<AttendanceShortageRowDto>>.Ok(
            await _attendance.GetShortageReportAsync(sectionId, courseId, threshold, fromDate, toDate, ct),
            "Shortage report loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("edit-requests")]
    [Authorize(Roles = "SA,MG,HOD,FAC")]
    public async Task<ActionResult<ApiResponse<List<AttendanceEditRequestViewDto>>>> ListEditRequests([FromQuery] string? status = "Pending", CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<List<AttendanceEditRequestViewDto>>.Ok(
            await _attendance.ListEditRequestsAsync(status, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Edit requests loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("edit-requests")]
    [Authorize(Roles = "SA,FAC")]
    public async Task<ActionResult<ApiResponse<object>>> SubmitEditRequest([FromBody] SubmitEditRequestDto request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _attendance.SubmitEditRequestAsync(request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/attendance/edit-requests/{id}", ApiResponse<object>.Ok(new { requestId = id }, "Edit request submitted.", HttpContext.GetTraceId()));
        });

    [HttpPatch("edit-requests/{id:int}/decision")]
    [Authorize(Roles = "SA,MG,HOD")]
    public async Task<ActionResult<ApiResponse>> DecideEditRequest(int id, [FromBody] DecideEditRequestDto request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _attendance.DecideEditRequestAsync(id, request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok($"Edit request {request.Decision}.", HttpContext.GetTraceId()));
        });
}
