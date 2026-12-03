using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Models.Masters;
using CMS.Models.Timetable;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize]
public sealed class TimetableController : Controller
{
    private readonly ICmsApiClient _api;

    public TimetableController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? sectionId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Class Timetable";
        var slots = await _api.GetAsync<List<TimetableSlotDto>>($"timetable?sectionId={sectionId}", ct);

        var canEdit = User.IsInRole("SA") || User.IsInRole("RG") || User.IsInRole("HOD");
        if (canEdit)
        {
            var periods = await _api.GetAsync<List<Periods>>("timetable/periods", ct);
            var rooms = await _api.GetAsync<List<Rooms>>("timetable/rooms", ct);
            var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct);
            var sections = await _api.GetAsync<PagedResult<SectionDto>>("masters/sections?pageSize=50", ct);
            var courses = await _api.GetAsync<PagedResult<CourseDto>>("masters/courses?pageSize=50", ct);
            var employees = await _api.GetAsync<PagedResult<EmployeeListItemDto>>("faculty/employees?pageSize=50", ct);

            ViewBag.Periods = periods;
            ViewBag.Rooms = rooms;
            ViewBag.AcademicYears = years.Items;
            ViewBag.Sections = sections.Items;
            ViewBag.Courses = courses.Items;
            ViewBag.Employees = employees.Items;
        }
        else
        {
            ViewBag.Periods = new List<Periods>();
            ViewBag.Rooms = new List<Rooms>();
            ViewBag.AcademicYears = Array.Empty<AcademicYearDto>();
            ViewBag.Sections = Array.Empty<SectionDto>();
            ViewBag.Courses = Array.Empty<CourseDto>();
            ViewBag.Employees = Array.Empty<EmployeeListItemDto>();
        }

        ViewBag.SelectedSectionId = sectionId;
        return View(slots);
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Upsert(TimetableUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("timetable", model, null, ct);
            TempData["ToastSuccess"] = "Timetable slot saved cleanly (no clashes).";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index), new { sectionId = model.SectionId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Delete(int id, int? sectionId, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync($"timetable/{id}", ct);
            TempData["ToastSuccess"] = "Timetable slot removed.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index), new { sectionId });
    }
}
