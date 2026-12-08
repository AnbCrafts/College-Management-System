using System.Text;
using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.ReportsAudit;
using CMS.Models.Core;
using CMS.Models.ReportsAudit;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1")]
[Authorize]
[RequiresModule("RPT")]
public sealed class ReportsAuditController : CmsApiControllerBase
{
    private readonly IReportsAuditService _svc;

    public ReportsAuditController(IReportsAuditService svc) => _svc = svc;

    [HttpGet("reports/admin-dashboard")]
    [Authorize(Roles = "SA,RG,MG,HOD,ACC,EXC")]
    public async Task<ActionResult<ApiResponse<AdminDashboardDto>>> AdminDashboard([FromQuery] int? academicYearId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<AdminDashboardDto>.Ok(
            await _svc.GetAdminDashboardAsync(academicYearId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Executive KPI dashboard loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("reports/student-strength")]
    [Authorize(Roles = "SA,RG,MG,HOD")]
    public async Task<ActionResult<ApiResponse<List<StudentStrengthReportRow>>>> StudentStrength(
        [FromQuery] int? academicYearId, [FromQuery] int? departmentId, [FromQuery] int? programId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<StudentStrengthReportRow>>.Ok(
            await _svc.GetStudentStrengthReportAsync(academicYearId, departmentId, programId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Student strength report loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("reports/attendance-compliance")]
    [Authorize(Roles = "SA,RG,MG,HOD")]
    public async Task<ActionResult<ApiResponse<List<AttendanceComplianceRow>>>> AttendanceCompliance(
        [FromQuery] int? academicYearId, [FromQuery] int? departmentId, [FromQuery] int? programId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<AttendanceComplianceRow>>.Ok(
            await _svc.GetAttendanceComplianceAsync(academicYearId, departmentId, programId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Attendance compliance loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("reports/exam-performance")]
    [Authorize(Roles = "SA,RG,MG,EXC,HOD")]
    public async Task<ActionResult<ApiResponse<List<ExamPerformanceReportRow>>>> ExamPerformance(
        [FromQuery] int? academicYearId, [FromQuery] int? departmentId, [FromQuery] int? programId, [FromQuery] int? examId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<ExamPerformanceReportRow>>.Ok(
            await _svc.GetExamPerformanceAsync(academicYearId, departmentId, programId, examId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Exam performance report loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("reports/payroll-export")]
    [Authorize(Roles = "SA,RG,MG,ACC")]
    public async Task<ActionResult<ApiResponse<List<PayrollExportRow>>>> PayrollExport(
        [FromQuery] int? academicYearId, [FromQuery] int? departmentId, [FromQuery] DateTime? monthStart, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<PayrollExportRow>>.Ok(
            await _svc.GetPayrollExportAsync(academicYearId, departmentId, monthStart, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Payroll export dataset loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("reports/payroll-export/csv")]
    [Authorize(Roles = "SA,RG,MG,ACC")]
    public async Task<IActionResult> PayrollExportCsv(
        [FromQuery] int? academicYearId, [FromQuery] int? departmentId, [FromQuery] DateTime? monthStart, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var csv = await _svc.ExportPayrollCsvAsync(
                academicYearId, departmentId, monthStart, User.GetUserId(), User.GetPrimaryRole(),
                User.GetUserName(), HttpContext.GetCorrelationId(), HttpContext.Connection.RemoteIpAddress?.ToString(), ct);
            return File(Encoding.UTF8.GetBytes(csv), "text/csv", $"CMS_Payroll_{(monthStart ?? DateTime.UtcNow):yyyy_MM}.csv");
        });

    [HttpGet("audit-logs")]
    [Authorize(Roles = "SA,MG")]
    public async Task<ActionResult<ApiResponse<PagedResult<AuditLogItemDto>>>> AuditLogs(
        [FromQuery] string? entity, [FromQuery] string? entityId, [FromQuery] int? userId, [FromQuery] string? action,
        [FromQuery] DateTime? fromDate, [FromQuery] DateTime? toDate, [FromQuery] PagedRequest? paging, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<AuditLogItemDto>>.Ok(
            await _svc.SearchAuditLogAsync(entity, entityId, userId, action, fromDate, toDate, paging ?? new PagedRequest(), ct),
            "Audit logs loaded.",
            HttpContext.GetTraceId())));
}
