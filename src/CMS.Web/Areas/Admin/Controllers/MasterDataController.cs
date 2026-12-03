using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admin.Controllers;

[Area("Admin")]
[Authorize(Roles = "SA,RG")]
public sealed class MasterDataController : Controller
{
    private readonly ICmsApiClient _api;

    public MasterDataController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(CancellationToken ct)
    {
        ViewData["Title"] = "Master Data Configuration";
        var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=50", ct);
        var depts = await _api.GetAsync<PagedResult<DepartmentDto>>("masters/departments?pageSize=50", ct);
        var programs = await _api.GetAsync<PagedResult<ProgramDto>>("masters/programs?pageSize=50", ct);
        var courses = await _api.GetAsync<PagedResult<CourseDto>>("masters/courses?pageSize=50", ct);
        var schemes = await _api.GetAsync<List<GradeSchemes>>("masters/grade-schemes", ct);

        ViewBag.AcademicYears = years;
        ViewBag.Departments = depts;
        ViewBag.Programs = programs;
        ViewBag.Courses = courses;
        ViewBag.GradeSchemes = schemes;
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateAcademicYear(AcademicYearUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("masters/academic-years", model, null, ct);
            TempData["ToastSuccess"] = $"Academic Year '{model.Name}' created.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ActivateAcademicYear(int id, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"masters/academic-years/{id}/activate", new { }, ct);
            TempData["ToastSuccess"] = "Active academic year switched.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateDepartment(DepartmentUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("masters/departments", model, null, ct);
            TempData["ToastSuccess"] = $"Department '{model.Code}' created.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteDepartment(int id, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync($"masters/departments/{id}", ct);
            TempData["ToastSuccess"] = "Department deleted.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateProgram(ProgramUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("masters/programs", model, null, ct);
            TempData["ToastSuccess"] = $"Program '{model.Code}' created.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateCourse(CourseUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("masters/courses", model, null, ct);
            TempData["ToastSuccess"] = $"Course '{model.Code}' created.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }
}
