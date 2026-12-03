using CMS.Models.Attendance;
using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Models.Students;
using CMS.Models.Timetable;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,MG,RG,HOD,FAC")]
public sealed class AttendanceController : Controller
{
    private readonly ICmsApiClient _api;

    public AttendanceController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? sectionId = null, int? courseId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Attendance Marking & Shortage";
        var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct);
        var sections = await _api.GetAsync<PagedResult<SectionDto>>("masters/sections?pageSize=50", ct);
        var courses = await _api.GetAsync<PagedResult<CourseDto>>("masters/courses?pageSize=50", ct);
        var periods = await _api.GetAsync<List<Periods>>("timetable/periods", ct);
        var canEditReq = User.IsInRole("SA") || User.IsInRole("MG") || User.IsInRole("HOD") || User.IsInRole("FAC");
        var editRequests = canEditReq
            ? await _api.GetAsync<List<AttendanceEditRequestViewDto>>("attendance/edit-requests?status=Pending", ct)
            : [];

        var targetSectionId = sectionId ?? sections.Items.FirstOrDefault()?.SectionId;
        var students = targetSectionId.HasValue
            ? (await _api.GetAsync<PagedResult<StudentListItemDto>>($"students?sectionId={targetSectionId.Value}&pageSize=100", ct)).Items
            : [];
        var shortage = targetSectionId.HasValue
            ? await _api.GetAsync<List<AttendanceShortageRowDto>>($"attendance/shortage?sectionId={targetSectionId.Value}&courseId={courseId}", ct)
            : [];

        ViewBag.AcademicYears = years.Items;
        ViewBag.Sections = sections.Items;
        ViewBag.Courses = courses.Items;
        ViewBag.Periods = periods.Where(p => !p.IsBreak).ToList();
        ViewBag.SelectedSectionId = targetSectionId;
        ViewBag.SelectedCourseId = courseId ?? courses.Items.FirstOrDefault()?.CourseId;
        ViewBag.Students = students;
        ViewBag.Shortage = shortage;
        ViewBag.EditRequests = editRequests;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,HOD,FAC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveBulk(SaveBulkAttendanceRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<SaveBulkAttendanceRequest, SaveBulkAttendanceResult>("attendance/sessions", model, null, ct);
            TempData["ToastSuccess"] = $"Attendance session #{res.SessionId} saved ({res.AlertsQueued} <75% alert(s) queued).";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index), new { sectionId = model.SectionId, courseId = model.CourseId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,MG,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideEdit(int id, string decision, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"attendance/edit-requests/{id}/decision", new DecideEditRequestDto { Decision = decision }, ct);
            TempData["ToastSuccess"] = $"Edit request {decision}.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }
}
