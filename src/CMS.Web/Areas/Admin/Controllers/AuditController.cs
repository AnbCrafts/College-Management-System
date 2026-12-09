using CMS.Models.Audit;
using CMS.Models.Core;
using CMS.Models.ReportsAudit;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admin.Controllers;

[Area("Admin")]
[Authorize(Roles = "SA,MG")]
public sealed class AuditController : Controller
{
    private readonly ICmsApiClient _api;
    public AuditController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(string? entity, int page = 1, CancellationToken ct = default)
    {
        var q = $"audit-logs?page={page}&pageSize=25";
        if (!string.IsNullOrWhiteSpace(entity)) q += $"&entity={Uri.EscapeDataString(entity)}";

        PagedResult<AuditLogItemDto>? res = null;
        try
        {
            res = await _api.GetAsync<PagedResult<AuditLogItemDto>>(q, ct);
            ViewBag.StrengthReport = await _api.GetAsync<List<StudentStrengthReportRow>>("reports/student-strength", ct) ?? [];
            ViewBag.AttendanceCompliance = await _api.GetAsync<List<AttendanceComplianceRow>>("reports/attendance-compliance", ct) ?? [];
            ViewBag.ExamPerformance = await _api.GetAsync<List<ExamPerformanceReportRow>>("reports/exam-performance", ct) ?? [];
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }

        ViewBag.Entity = entity ?? "";
        return View(res ?? new PagedResult<AuditLogItemDto>());
    }
}
