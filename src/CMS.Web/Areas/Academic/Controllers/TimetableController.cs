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
            var sections = (await _api.GetAsync<PagedResult<SectionDto>>("masters/sections?pageSize=50", ct))?.Items ?? [];
            var courses = (await _api.GetAsync<PagedResult<Courses>>("masters/courses?pageSize=50", ct))?.Items ?? [];
            var staff = (await _api.GetAsync<PagedResult<EmployeeListItemDto>>("faculty/employees?pageSize=50", ct))?.Items ?? [];
            var years = (await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct))?.Items ?? [];
            ViewBag.Periods = periods;
            ViewBag.Rooms = rooms;
            ViewBag.Sections = sections;
            ViewBag.Courses = courses;
            ViewBag.Staff = staff;
            ViewBag.ActiveAcademicYearId = years.FirstOrDefault(y => y.IsActive)?.AcademicYearId ?? years.FirstOrDefault()?.AcademicYearId ?? 1;
            ViewBag.SectionId = sectionId ?? sections.FirstOrDefault()?.SectionId ?? 1;

            var q = "timetable?";
            if (sectionId.HasValue) q += $"sectionId={sectionId.Value}";
            else if (employeeId.HasValue) q += $"employeeId={employeeId.Value}";
            else if (roomId.HasValue) q += $"roomId={roomId.Value}";
            else q += $"sectionId={ViewBag.SectionId}";

            var entries = await _api.GetAsync<List<TimetableSlotDto>>(q, ct) ?? [];
            return View(entries);
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Periods = new List<Periods>();
            ViewBag.Rooms = new List<Rooms>();
            ViewBag.Sections = new List<SectionDto>();
            ViewBag.Courses = new List<Courses>();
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
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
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
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { sectionId });
    }
}
