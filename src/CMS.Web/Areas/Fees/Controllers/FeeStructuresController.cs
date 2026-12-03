using CMS.Models.Core;
using CMS.Models.Fees;
using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Fees.Controllers;

[Area("Fees")]
[Authorize(Roles = "SA,RG,MG,ACC")]
public sealed class FeeStructuresController : Controller
{
    private readonly ICmsApiClient _api;

    public FeeStructuresController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? programId = null, int? academicYearId = null, int? structureId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Fee Heads, Structures & Demands";
        var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct);
        var programs = await _api.GetAsync<PagedResult<ProgramDto>>("masters/programs?pageSize=50", ct);
        var heads = await _api.GetAsync<PagedResult<FeeHeadDto>>("fees/heads?pageSize=50", ct);
        var structures = await _api.GetAsync<List<FeeStructureDto>>($"fees/structures?programId={programId}&academicYearId={academicYearId}", ct);
        var canLateRules = User.IsInRole("SA") || User.IsInRole("MG") || User.IsInRole("ACC");
        var lateRules = canLateRules ? await _api.GetAsync<List<LateFeeRuleDto>>($"fees/late-fee-rules?academicYearId={academicYearId}", ct) : [];

        var selectedStructureId = structureId ?? structures.FirstOrDefault()?.FeeStructureId;
        var selectedDetail = selectedStructureId.HasValue
            ? await _api.GetAsync<FeeStructureWithDetailsDto?>($"fees/structures/{selectedStructureId.Value}", ct)
            : null;

        ViewBag.AcademicYears = years.Items;
        ViewBag.Programs = programs.Items;
        ViewBag.FeeHeads = heads.Items;
        ViewBag.Structures = structures;
        ViewBag.SelectedStructure = selectedDetail;
        ViewBag.LateRules = lateRules;
        ViewBag.FilterProgramId = programId;
        ViewBag.FilterYearId = academicYearId;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveHead(FeeHeadUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<FeeHeadUpsertRequest, object>("fees/heads", model, null, ct);
            TempData["ToastSuccess"] = $"Fee head '{model.Code}' saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveStructure(FeeStructureUpsertRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<FeeStructureUpsertRequest, Dictionary<string, int>>("fees/structures", model, null, ct);
            TempData["ToastSuccess"] = $"Fee structure '{model.Name}' saved.";
            return RedirectToAction(nameof(Index), new { structureId = res.GetValueOrDefault("feeStructureId") });
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> AddDetail(FeeStructureDetailUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<FeeStructureDetailUpsertRequest, object>("fees/structures/details", model, null, ct);
            TempData["ToastSuccess"] = "Fee structure line added.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { structureId = model.FeeStructureId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteDetail(int detailId, int structureId, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync($"fees/structures/details/{detailId}", ct);
            TempData["ToastSuccess"] = "Line item removed.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { structureId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> GenerateDemands(GenerateFeeDemandsRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<GenerateFeeDemandsRequest, Dictionary<string, int>>("fees/demands/generate", model, null, ct);
            TempData["ToastSuccess"] = $"Generated {res.GetValueOrDefault("demandsCreated")} student fee demand(s).";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveLateFeeRule(LateFeeRuleUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<LateFeeRuleUpsertRequest, object>("fees/late-fee-rules", model, null, ct);
            TempData["ToastSuccess"] = "Late fee rule saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ApplyOverdueLateFees(int? academicYearId, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<object, Dictionary<string, int>>($"fees/late-fee-rules/apply?academicYearId={academicYearId}", new { }, null, ct);
            TempData["ToastSuccess"] = $"Updated late fees on {res.GetValueOrDefault("demandsUpdated")} overdue demand(s).";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
