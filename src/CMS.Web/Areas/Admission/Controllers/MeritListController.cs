using CMS.Models.Admissions;
using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admission.Controllers;

[Area("Admission")]
[Authorize(Roles = "SA,RG,MG")]
public sealed class MeritListController : Controller
{
    private readonly ICmsApiClient _api;

    public MeritListController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? selectedId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Merit Lists";
        var lists = await _api.GetAsync<List<MeritListHeaderDto>>("admissions/merit-lists", ct);
        var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct);
        var programs = await _api.GetAsync<PagedResult<ProgramDto>>("masters/programs?pageSize=50", ct);

        ViewBag.AcademicYears = years.Items;
        ViewBag.Programs = programs.Items;
        ViewBag.Lists = lists;

        MeritListDetailDto? detail = null;
        var targetId = selectedId ?? lists.FirstOrDefault()?.MeritListId;
        if (targetId.HasValue)
            detail = await _api.GetAsync<MeritListDetailDto>($"admissions/merit-lists/{targetId.Value}", ct);

        return View(detail);
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Generate(MeritListGenerateRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("admissions/merit-lists/generate", model, null, ct);
            TempData["ToastSuccess"] = "Merit list generated.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }
}
