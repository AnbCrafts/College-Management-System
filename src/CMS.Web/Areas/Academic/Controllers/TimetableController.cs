using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Models.Masters;
using CMS.Models.Timetable;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,RG,HOD,FAC")]
public sealed class TimetableController : Controller
{
    private readonly ICmsApiClient _api;
    public TimetableController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int? sectionId, int? employeeId, int? roomId, CancellationToken ct = default)
    {
        try
        {
            var periods = await _api.GetAsync<List<Periods>>("timetable/periods", ct) ?? [];
            var rooms = await _api.GetAsync<List<Rooms>>("timetable/rooms", ct) ?? [];
            var sections = await _api.GetAllPagesAsync<SectionDto>("masters/sections", ct: ct);
            var courses = await _api.GetAllPagesAsync<CourseDto>("masters/courses", ct: ct);
            var staff = await _api.GetAllPagesAsync<EmployeeListItemDto>("faculty/employees", ct: ct);
            var years = await _api.GetAllPagesAsync<AcademicYearDto>("masters/academic-years", ct: ct);

            var targetSection = sectionId ?? sections.FirstOrDefault()?.SectionId;
            ViewBag.Periods = periods;
            ViewBag.Rooms = rooms;
            ViewBag.Sections = sections;
            ViewBag.Courses = courses;
            ViewBag.Staff = staff;
            ViewBag.ActiveAcademicYearId = years.FirstOrDefault(y => y.IsActive)?.AcademicYearId ?? years.FirstOrDefault()?.AcademicYearId;
            ViewBag.SectionId = targetSection;

            List<TimetableSlotDto> entries = [];
            if (sectionId.HasValue)
                entries = await _api.GetAsync<List<TimetableSlotDto>>($"timetable?sectionId={sectionId.Value}", ct) ?? [];
            else if (employeeId.HasValue)
                entries = await _api.GetAsync<List<TimetableSlotDto>>($"timetable?employeeId={employeeId.Value}", ct) ?? [];
            else if (roomId.HasValue)
                entries = await _api.GetAsync<List<TimetableSlotDto>>($"timetable?roomId={roomId.Value}", ct) ?? [];
            else if (targetSection.HasValue)
                entries = await _api.GetAsync<List<TimetableSlotDto>>($"timetable?sectionId={targetSection.Value}", ct) ?? [];

            return View(entries);
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Periods = new List<Periods>();
            ViewBag.Rooms = new List<Rooms>();
            ViewBag.Sections = new List<SectionDto>();
            ViewBag.Courses = new List<CourseDto>();
            ViewBag.Staff = new List<EmployeeListItemDto>();
            return View(new List<TimetableSlotDto>());
        }
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveSlot(int academicYearId, int sectionId, byte dayOfWeek, int periodId, int courseId, int employeeId, int roomId, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("timetable", new { academicYearId, sectionId, dayOfWeek, periodId, courseId, employeeId, roomId }, ct);
            TempData["ToastSuccess"] = "Timetable slot saved.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { sectionId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SavePeriod(byte periodNo, TimeSpan startTime, TimeSpan endTime, bool isBreak = false, int? sectionId = null, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("timetable/periods", new PeriodUpsertRequest { PeriodNo = periodNo, StartTime = startTime, EndTime = endTime, IsBreak = isBreak }, ct);
            TempData["ToastSuccess"] = $"Period P{periodNo} saved.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { sectionId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveRoom(string code, string name, int capacity = 60, string roomType = "Class", int? sectionId = null, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("timetable/rooms", new RoomUpsertRequest { Code = code, Name = name, Capacity = capacity, RoomType = roomType }, ct);
            TempData["ToastSuccess"] = $"Room '{code}' saved.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { sectionId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteSlot(int id, int? sectionId, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync<object?>($"timetable/{id}", ct);
            TempData["ToastSuccess"] = "Timetable slot removed.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { sectionId });
    }
}
