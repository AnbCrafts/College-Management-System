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
}
