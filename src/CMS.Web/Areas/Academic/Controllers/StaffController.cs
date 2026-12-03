using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,RG,MG,HOD,FAC")]
public sealed class StaffController : Controller
{
    private readonly ICmsApiClient _api;

    public StaffController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(string? search = null, int page = 1, CancellationToken ct = default)
    {
        ViewData["Title"] = "Faculty & Staff";
        ViewBag.Search = search;
        var employees = await _api.GetAsync<PagedResult<EmployeeListItemDto>>($"faculty/employees?page={page}&pageSize=20&search={Uri.EscapeDataString(search ?? "")}", ct);
        var allocations = await _api.GetAsync<List<SubjectAllocationViewDto>>("faculty/allocations", ct);
        var depts = await _api.GetAsync<PagedResult<DepartmentDto>>("masters/departments?pageSize=50", ct);
        var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct);
        var courses = await _api.GetAsync<PagedResult<CourseDto>>("masters/courses?pageSize=50", ct);
        var sections = await _api.GetAsync<PagedResult<SectionDto>>("masters/sections?pageSize=50", ct);

        ViewBag.Allocations = allocations;
        ViewBag.Departments = depts.Items;
        ViewBag.AcademicYears = years.Items;
        ViewBag.Courses = courses.Items;
        ViewBag.Sections = sections.Items;
        return View(employees);
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(EmployeeCreateRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("faculty/employees", model, null, ct);
            TempData["ToastSuccess"] = $"Employee '{model.EmployeeCode}' created.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> AssignAllocation(SubjectAllocationRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("faculty/allocations", model, null, ct);
            TempData["ToastSuccess"] = "Subject allocated to faculty.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }
}
