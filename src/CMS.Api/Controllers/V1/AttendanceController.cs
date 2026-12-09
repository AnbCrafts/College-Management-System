using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Attendance;
using CMS.Business.Modules.Common;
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

    [HttpGet("sessions")]
    [Authorize(Roles = "SA,MG,RG,HOD,FAC")]
    public async Task<ActionResult<ApiResponse<PagedResult<AttendanceSessionListItemDto>>>> ListSessions(
        [FromQuery] int? sectionId, [FromQuery] int? courseId, [FromQuery] DateTime? sessionDate, [FromQuery] PagedRequest paging, CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<AttendanceSessionListItemDto>>.Ok(
            await _attendance.ListSessionsAsync(sectionId, courseId, sessionDate, paging, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Attendance sessions loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("sessions/{sessionId:long}/grid")]
    [Authorize(Roles = "SA,MG,RG,HOD,FAC")]
    public async Task<ActionResult<ApiResponse<AttendanceSessionGridDto?>>> GetSessionGrid(long sessionId, CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<AttendanceSessionGridDto?>.Ok(
            await _attendance.GetSessionGridAsync(sessionId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Session attendance grid loaded.",
            HttpContext.GetTraceId())));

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

    [HttpGet("export")]
    [Authorize(Roles = "SA,MG,RG,HOD,FAC")]
    public async Task<IActionResult> ExportAttendance(
        [FromQuery] int? sectionId,
        [FromQuery] int? courseId,
        [FromQuery] long? sessionId,
        [FromQuery] string format = "xlsx",
        CancellationToken ct = default)
    {
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);
        var mime = isXlsx
            ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
            : "text/csv";
        var ext = isXlsx ? "xlsx" : "csv";

        if (sessionId.HasValue)
        {
            var grid = await _attendance.GetSessionGridAsync(sessionId.Value, User.GetUserId(), User.GetPrimaryRole(), ct);
            if (grid is null)
                return NotFound();

            string[] cols = ["SessionDate", "Period", "CourseCode", "CourseName", "Section", "EnrolmentNo", "RollNo", "StudentName", "Status", "StatusLabel", "Remarks"];
            var rows = grid.Details.Select(d =>
            {
                var st = (d.Status ?? "P").Trim().ToUpperInvariant();
                var label = st switch { "P" => "Present", "A" => "Absent", "L" => "Leave", "OD" => "On Duty", _ => st };
                return new[]
                {
                    grid.SessionDate.ToString("yyyy-MM-dd"),
                    $"P{grid.PeriodNo}",
                    grid.CourseCode,
                    grid.CourseName,
                    grid.SectionName,
                    d.EnrolmentNo,
                    d.RollNo ?? "",
                    d.StudentName,
                    st,
                    label,
                    d.Remarks ?? ""
                };
            }).ToList();

            var bytes = isXlsx
                ? TabularSpreadsheetHelper.BuildSampleXlsx("SessionAttendance", cols, rows, [["Column", "Notes"], ["Status", "P=Present, A=Absent, L=Leave, OD=On Duty"]])
                : TabularSpreadsheetHelper.BuildSampleCsv(cols, rows);
            return File(bytes, mime, $"Attendance_Sheet_{grid.CourseCode}_{grid.SectionName}_{grid.SessionDate:yyyyMMdd}.{ext}");
        }

        if (!sectionId.HasValue)
            return BadRequest("SectionId or SessionId is required.");

        var summary = await _attendance.GetShortageReportAsync(sectionId.Value, courseId, 101m, null, null, ct);
        string[] sumCols = ["EnrolmentNo", "RollNo", "StudentName", "AttendedClasses", "TotalClasses", "ActualPercent", "CondonedPercent", "EffectivePercent", "EligibilityStatus"];
        var sumRows = summary.Select(r => new[]
        {
            r.EnrolmentNo,
            r.RollNo ?? "",
            r.StudentName,
            r.AttendedClasses.ToString(),
            r.TotalClasses.ToString(),
            r.ActualPercent.ToString("0.00"),
            r.CondonedPercent?.ToString("0.00") ?? "",
            r.EffectivePercent.ToString("0.00"),
            r.EffectivePercent >= 75m ? "Eligible (>=75%)" : "Shortage (<75%)"
        }).ToList();

        var sumBytes = isXlsx
            ? TabularSpreadsheetHelper.BuildSampleXlsx("AttendanceSummary", sumCols, sumRows, [["Policy", "Description"], ["Attended", "Present (P) and On-Duty (OD) count as attended; Absent (A) and Leave (L) do not."]])
            : TabularSpreadsheetHelper.BuildSampleCsv(sumCols, sumRows);
        return File(sumBytes, mime, $"Attendance_Summary_Sec{sectionId.Value}.{ext}");
    }
}
