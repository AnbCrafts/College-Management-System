using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Models.ReportsAudit;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Reports.Controllers;

[Area("Reports")]
[Authorize(Roles = "SA,RG,MG,HOD,ACC,EXC")]
public sealed class ExecutiveController : Controller
{
    private readonly ICmsApiClient _api;

    public ExecutiveController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? academicYearId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Executive MIS, Regulatory & Payroll Reports";
        var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=10", ct);
        var dashboard = await _api.GetAsync<AdminDashboardDto>($"reports/admin-dashboard?academicYearId={academicYearId}", ct);

        List<StudentStrengthReportRow> strength = (User.IsInRole("SA") || User.IsInRole("RG") || User.IsInRole("MG") || User.IsInRole("HOD"))
            ? await _api.GetAsync<List<StudentStrengthReportRow>>($"reports/student-strength?academicYearId={academicYearId}", ct)
            : [];
        List<AttendanceComplianceRow> att = (User.IsInRole("SA") || User.IsInRole("RG") || User.IsInRole("MG") || User.IsInRole("HOD"))
            ? await _api.GetAsync<List<AttendanceComplianceRow>>($"reports/attendance-compliance?academicYearId={academicYearId}", ct)
            : [];
        List<ExamPerformanceReportRow> examPerf = (User.IsInRole("SA") || User.IsInRole("RG") || User.IsInRole("MG") || User.IsInRole("HOD") || User.IsInRole("EXC"))
            ? await _api.GetAsync<List<ExamPerformanceReportRow>>($"reports/exam-performance?academicYearId={academicYearId}", ct)
            : [];
        List<PayrollExportRow> payroll = (User.IsInRole("SA") || User.IsInRole("RG") || User.IsInRole("MG") || User.IsInRole("ACC"))
            ? await _api.GetAsync<List<PayrollExportRow>>($"reports/payroll-export?academicYearId={academicYearId}", ct)
            : [];

        ViewBag.AcademicYears = years.Items;
        ViewBag.SelectedYearId = academicYearId;
        ViewBag.Strength = strength;
        ViewBag.Attendance = att;
        ViewBag.ExamPerf = examPerf;
        ViewBag.Payroll = payroll;
        return View(dashboard);
    }
}
