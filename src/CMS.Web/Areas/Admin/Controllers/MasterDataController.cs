using CMS.Models.Masters;
using CMS.Models.Core;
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

    public async Task<IActionResult> Index(string tab = "years", CancellationToken ct = default)
    {
        ViewBag.Tab = tab;
        try
        {
            ViewBag.Years = (await _api.GetAsync<PagedResult<AcademicYears>>("masters/academic-years?pageSize=50", ct))?.Items ?? [];
            ViewBag.Depts = (await _api.GetAsync<PagedResult<Departments>>("masters/departments?pageSize=50", ct))?.Items ?? [];
            ViewBag.Programs = (await _api.GetAsync<PagedResult<Programs>>("masters/programs?pageSize=50", ct))?.Items ?? [];
            ViewBag.Courses = (await _api.GetAsync<PagedResult<Courses>>("masters/courses?pageSize=50", ct))?.Items ?? [];
            ViewBag.Sections = (await _api.GetAsync<PagedResult<SectionDto>>("masters/sections?pageSize=50", ct))?.Items ?? [];
            ViewBag.Batches = (await _api.GetAsync<PagedResult<BatchDto>>("masters/batches?pageSize=50", ct))?.Items ?? [];
            ViewBag.GradeSchemes = await _api.GetAsync<List<GradeSchemes>>("masters/grade-schemes", ct) ?? [];
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ActivateYear(int id, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object?>($"masters/academic-years/{id}/activate", new { }, ct);
            TempData["ToastSuccess"] = "Active academic year updated.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "years" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateYear(string name, DateTime startDate, DateTime endDate, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("masters/academic-years", new { name, startDate, endDate }, ct);
            TempData["ToastSuccess"] = $"Academic year '{name}' created.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "years" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveDepartment(int? id, string code, string name, CancellationToken ct)
    {
        try
        {
            if (id.HasValue && id.Value > 0)
                await _api.PutAsync<object?>($"masters/departments/{id.Value}", new { code, name }, ct);
            else
                await _api.PostAsync<object?>("masters/departments", new { code, name }, ct);
            TempData["ToastSuccess"] = $"Department '{code}' saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "depts" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteDepartment(int id, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync<object?>($"masters/departments/{id}", ct);
            TempData["ToastSuccess"] = "Department deleted.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "depts" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateProgram(int departmentId, string code, string name, string level = "UG", int durationSemesters = 6, int gradeSchemeId = 1, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("masters/programs", new { departmentId, code, name, level, durationSemesters, gradeSchemeId }, ct);
            TempData["ToastSuccess"] = $"Program '{code}' created.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "programs" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateCourse(int programId, byte semesterNo, string code, string name, decimal credits = 4, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("masters/courses", new { programId, semesterNo, code, name, credits }, ct);
            TempData["ToastSuccess"] = $"Course '{code}' created.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "courses" });
    }
}
