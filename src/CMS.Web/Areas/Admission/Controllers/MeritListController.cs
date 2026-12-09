using CMS.Models.Masters;
using CMS.Models.Admissions;
using CMS.Models.Core;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admission.Controllers;

[Area("Admission")]
[Authorize(Roles = "SA,MG,RG")]
public sealed class MeritListController : Controller
{
    private readonly ICmsApiClient _api;
    public MeritListController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int? meritListId, CancellationToken ct)
    {
        try
        {
            var years = (await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct))?.Items ?? [];
            var progs = ((await _api.GetAsync<PagedResult<ProgramDto>>("masters/programs?pageSize=100", ct))?.Items ?? [])
                .OrderBy(p => p.ProgramId)
                .ToList();
            var meritLists = await _api.GetAsync<List<MeritListHeaderDto>>("admissions/merit-lists", ct) ?? [];

            ViewBag.Years = years;
            ViewBag.Programs = progs;
            ViewBag.MeritLists = meritLists;

            var activeYearId = years.FirstOrDefault(y => y.IsActive)?.AcademicYearId
                ?? years.FirstOrDefault()?.AcademicYearId;

            int? effectiveId = meritListId
                ?? meritLists.FirstOrDefault(m => m.AcademicYearId == activeYearId)?.MeritListId
                ?? meritLists.FirstOrDefault()?.MeritListId;

            MeritListDetailDto? detail = null;
            if (effectiveId.HasValue)
            {
                detail = await _api.GetAsync<MeritListDetailDto>($"admissions/merit-lists/{effectiveId.Value}", ct);
                ViewBag.MeritDetail = detail;
            }

            ViewBag.SelectedYearId = detail?.Header.AcademicYearId ?? activeYearId;
            ViewBag.SelectedProgramId = detail?.Header.ProgramId ?? progs.FirstOrDefault()?.ProgramId;
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Generate(int academicYearId, int programId, decimal prevWeight = 0.4m, decimal entranceWeight = 0.6m, CancellationToken ct = default)
    {
        try
        {
            var res = await _api.PostAsync<System.Text.Json.JsonElement>("admissions/merit-lists/generate", new
            {
                academicYearId,
                programId,
                marksWeight = prevWeight,
                entranceWeight
            }, ct);
            int? generatedId = res.TryGetProperty("meritListId", out var prop) && prop.TryGetInt32(out var id) ? id : null;
            TempData["ToastSuccess"] = "Merit list generated.";
            return RedirectToAction(nameof(Index), new { meritListId = generatedId });
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Index));
        }
    }
}
