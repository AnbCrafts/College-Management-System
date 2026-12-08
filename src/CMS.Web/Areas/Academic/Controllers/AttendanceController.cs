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
[Authorize(Roles = "SA,MG,HOD,FAC")]
public sealed class AttendanceController : Controller
{
    private readonly ICmsApiClient _api;
    public AttendanceController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int? sectionId, int? courseId, int page = 1, CancellationToken ct = default)
    {
        try
        {
            var sections = (await _api.GetAsync<PagedResult<SectionDto>>("masters/sections?pageSize=100", ct))?.Items ?? [];
            var courses = (await _api.GetAsync<PagedResult<CourseDto>>("masters/courses?pageSize=100", ct))?.Items ?? [];
            var periods = await _api.GetAsync<List<Periods>>("timetable/periods", ct) ?? [];
            var years = (await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct))?.Items ?? [];

            var targetSection = sectionId ?? sections.FirstOrDefault()?.SectionId;
            var secObj = targetSection.HasValue ? sections.FirstOrDefault(s => s.SectionId == targetSection.Value) : null;
            var targetCourse = courseId
                ?? (secObj != null
                    ? courses.FirstOrDefault(c => c.ProgramId == secObj.ProgramId && c.SemesterNo == secObj.SemesterNo)?.CourseId
                    : null)
                ?? courses.FirstOrDefault()?.CourseId;

            var students = targetSection.HasValue
                ? (await _api.GetAsync<PagedResult<StudentListItemDto>>($"students?sectionId={targetSection.Value}&pageSize=100", ct))?.Items ?? []
                : [];
            var shortage = targetSection.HasValue
                ? await _api.GetAsync<List<AttendanceShortageRowDto>>($"attendance/shortage?sectionId={targetSection.Value}&threshold=75", ct) ?? []
                : [];
            var edits = await _api.GetAsync<List<AttendanceEditRequestViewDto>>("attendance/edit-requests", ct) ?? [];

            ViewBag.Sections = sections;
            ViewBag.Courses = courses;
            ViewBag.Periods = periods;
            ViewBag.ActiveYearId = years.FirstOrDefault(y => y.IsActive)?.AcademicYearId ?? years.FirstOrDefault()?.AcademicYearId;
            ViewBag.SelectedSectionId = targetSection;
            ViewBag.SelectedCourseId = targetCourse;
            ViewBag.Students = students;
            ViewBag.Shortage = shortage;
            ViewBag.EditRequests = edits;
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Sections = new List<SectionDto>();
            ViewBag.Courses = new List<CourseDto>();
            ViewBag.Periods = new List<Periods>();
            ViewBag.Students = new List<StudentListItemDto>();
            ViewBag.Shortage = new List<AttendanceShortageRowDto>();
            ViewBag.EditRequests = new List<AttendanceEditRequestViewDto>();
        }
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,HOD,FAC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> MarkBulk(int academicYearId, int sectionId, int courseId, int periodId, DateTime sessionDate, List<int> studentIds, List<string> statuses, CancellationToken ct)
    {
        try
        {
            var details = studentIds.Select((sid, idx) => new AttendanceMarkRow
            {
                StudentId = sid,
                Status = idx < statuses.Count ? statuses[idx] : "P"
            }).ToList();
            var res = await _api.PostAsync<SaveBulkAttendanceResult>("attendance/sessions", new SaveBulkAttendanceRequest
            {
                AcademicYearId = academicYearId,
                SectionId = sectionId,
                CourseId = courseId,
                PeriodId = periodId,
                SessionDate = sessionDate,
                Details = details
            }, ct);
            TempData["ToastSuccess"] = $"Attendance session #{res?.SessionId} saved ({res?.AlertsQueued ?? 0} shortage alert(s) queued).";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { sectionId, courseId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideEdit(int id, string status, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object?>($"attendance/edit-requests/{id}/decision", new { decision = status }, ct);
            TempData["ToastSuccess"] = $"Edit request #{id} marked {status}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
