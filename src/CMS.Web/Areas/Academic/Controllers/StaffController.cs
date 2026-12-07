using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,RG,HOD")]
public sealed class StaffController : Controller
{
    private readonly ICmsApiClient _api;
    public StaffController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int page = 1, CancellationToken ct = default)
    {
        PagedResult<EmployeeListItemDto>? res = null;
        try
        {
            res = await _api.GetAsync<PagedResult<EmployeeListItemDto>>($"faculty/employees?page={page}&pageSize=20", ct);
            ViewBag.Allocations = await _api.GetAsync<List<SubjectAllocationViewDto>>("faculty/allocations", ct) ?? [];
            ViewBag.Courses = (await _api.GetAsync<PagedResult<Courses>>("masters/courses?pageSize=50", ct))?.Items ?? [];
            ViewBag.Sections = (await _api.GetAsync<PagedResult<SectionDto>>("masters/sections?pageSize=50", ct))?.Items ?? [];
            ViewBag.Years = (await _api.GetAsync<PagedResult<AcademicYears>>("masters/academic-years?pageSize=20", ct))?.Items ?? [];
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(res ?? new PagedResult<EmployeeListItemDto>());
    }

    [HttpPost]
    [Authorize(Roles = "SA,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> AssignAllocation(int academicYearId, int employeeId, int courseId, int sectionId, byte weeklyHours = 4, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("faculty/allocations", new { academicYearId, employeeId, courseId, sectionId, weeklyHours }, ct);
            TempData["ToastSuccess"] = "Subject allocation assigned.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteAllocation(int id, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync<object?>($"faculty/allocations/{id}", ct);
            TempData["ToastSuccess"] = "Allocation removed.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
