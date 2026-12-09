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

    public async Task<IActionResult> Index(
        int? sectionId,
        int? courseId,
        long? sessionId = null,
        int page = 1,
        int summaryPage = 1,
        CancellationToken ct = default)
    {
        try
        {
            var sections = await _api.GetAllPagesAsync<SectionDto>("masters/sections", ct: ct);
            var courses = await _api.GetAllPagesAsync<CourseDto>("masters/courses", ct: ct);
            var periods = await _api.GetAsync<List<Periods>>("timetable/periods", ct) ?? [];
            var years = (await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct))?.Items ?? [];

            var targetSection = sectionId;
            if (!targetSection.HasValue && (User.IsInRole("FAC") || User.IsInRole("HOD")))
            {
                try
                {
                    var allocs = await _api.GetAsync<List<CMS.Models.Faculty.SubjectAllocationViewDto>>("faculty/allocations", ct) ?? [];
                    if (allocs.Count > 0)
                        targetSection = allocs[0].SectionId;
                }
                catch { }
            }
            targetSection ??= sections.FirstOrDefault()?.SectionId;
            var secObj = targetSection.HasValue ? sections.FirstOrDefault(s => s.SectionId == targetSection.Value) : null;
            var targetCourse = courseId
                ?? (secObj != null
                    ? courses.FirstOrDefault(c => c.ProgramId == secObj.ProgramId && c.SemesterNo == secObj.SemesterNo)?.CourseId
                    : null)
                ?? courses.FirstOrDefault()?.CourseId;

            var students = targetSection.HasValue
                ? await _api.GetAllPagesAsync<StudentListItemDto>($"students?sectionId={targetSection.Value}", ct: ct)
                : [];
            var shortage = targetSection.HasValue
                ? await _api.GetAsync<List<AttendanceShortageRowDto>>($"attendance/shortage?sectionId={targetSection.Value}&threshold=75", ct) ?? []
                : [];
            var allAttendance = targetSection.HasValue
                ? await _api.GetAsync<List<AttendanceShortageRowDto>>(
                    targetCourse.HasValue
                        ? $"attendance/shortage?sectionId={targetSection.Value}&courseId={targetCourse.Value}&threshold=101"
                        : $"attendance/shortage?sectionId={targetSection.Value}&threshold=101",
                    ct) ?? []
                : [];

            PagedResult<AttendanceSessionListItemDto>? sessions = null;
            if (targetSection.HasValue)
            {
                var sq = $"attendance/sessions?sectionId={targetSection.Value}&page={Math.Max(1, page)}&pageSize=10";
                if (targetCourse.HasValue) sq += $"&courseId={targetCourse.Value}";
                sessions = await _api.GetAsync<PagedResult<AttendanceSessionListItemDto>>(sq, ct);
            }
            var markedSessions = sessions ?? new PagedResult<AttendanceSessionListItemDto> { Page = Math.Max(1, page), PageSize = 10 };
            var targetSessionId = sessionId;
            var sessionGrid = targetSessionId.HasValue
                ? await _api.GetAsync<AttendanceSessionGridDto>($"attendance/sessions/{targetSessionId.Value}/grid", ct)
                : null;

            var edits = await _api.GetAsync<List<AttendanceEditRequestViewDto>>("attendance/edit-requests", ct) ?? [];

            const int sumSize = 20;
            var curSumPage = Math.Max(1, summaryPage);
            var sumSlice = allAttendance.Skip((curSumPage - 1) * sumSize).Take(sumSize).ToList();

            ViewBag.Sections = sections;
            ViewBag.Courses = courses;
            ViewBag.Periods = periods;
            ViewBag.ActiveYearId = years.FirstOrDefault(y => y.IsActive)?.AcademicYearId ?? years.FirstOrDefault()?.AcademicYearId;
            ViewBag.SelectedSectionId = targetSection;
            ViewBag.SelectedCourseId = targetCourse;
            ViewBag.SelectedSessionId = targetSessionId;
            ViewBag.Students = students;
            ViewBag.Shortage = shortage;
            ViewBag.AllAttendance = new PagedResult<AttendanceShortageRowDto>
            {
                Items = sumSlice,
                Page = curSumPage,
                PageSize = sumSize,
                TotalCount = allAttendance.Count
            };
            ViewBag.MarkedSessions = markedSessions;
            ViewBag.SessionGrid = sessionGrid;
            ViewBag.EditRequests = edits;
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Sections = new List<SectionDto>();
            ViewBag.Courses = new List<CourseDto>();
            ViewBag.Periods = new List<Periods>();
            ViewBag.Students = new List<StudentListItemDto>();
            ViewBag.Shortage = new List<AttendanceShortageRowDto>();
            ViewBag.AllAttendance = new PagedResult<AttendanceShortageRowDto>();
            ViewBag.MarkedSessions = new PagedResult<AttendanceSessionListItemDto>();
            ViewBag.EditRequests = new List<AttendanceEditRequestViewDto>();
        }
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,HOD,FAC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> MarkBulk(int academicYearId, int sectionId, int courseId, int periodId, DateTime sessionDate, List<int> studentIds, List<string> statuses, CancellationToken ct)
    {
        long? savedSessionId = null;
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
            savedSessionId = res?.SessionId;
            TempData["ToastSuccess"] = $"Attendance saved ({res?.AlertsQueued ?? 0} shortage alert(s) queued).";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { sectionId, courseId });
    }

    [HttpGet]
    public async Task<IActionResult> Export(int? sectionId, int? courseId, long? sessionId, string format = "xlsx", CancellationToken ct = default)
    {
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);
        var parts = new List<string> { $"format={(isXlsx ? "xlsx" : "csv")}" };
        if (sessionId.HasValue) parts.Add($"sessionId={sessionId.Value}");
        if (sectionId.HasValue) parts.Add($"sectionId={sectionId.Value}");
        if (courseId.HasValue) parts.Add($"courseId={courseId.Value}");

        var bytes = await _api.GetBytesAsync($"attendance/export?{string.Join("&", parts)}", ct);
        var mime = isXlsx
            ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
            : "text/csv";
        var ext = isXlsx ? "xlsx" : "csv";
        var fileName = sessionId.HasValue
            ? $"Attendance_Session_{DateTime.Today:yyyyMMdd}.{ext}"
            : $"Attendance_Summary_Sec{sectionId}.{ext}";
        return File(bytes, mime, fileName);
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
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
