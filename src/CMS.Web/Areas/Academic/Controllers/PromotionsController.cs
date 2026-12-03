using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,RG")]
public sealed class PromotionsController : Controller
{
    private readonly ICmsApiClient _api;

    public PromotionsController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(CancellationToken ct)
    {
        ViewData["Title"] = "Semester Promotion";
        await LoadLookupsAsync(ct);
        return View(new PromotionExecuteRequest());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Index(PromotionExecuteRequest model, CancellationToken ct)
    {
        await LoadLookupsAsync(ct);
        try
        {
            var rows = await _api.PostAsync<PromotionExecuteRequest, List<PromotionEvaluationRowDto>>("students/promotions", model, null, ct);
            ViewBag.Results = rows;
            TempData["ToastSuccess"] = model.PreviewOnly
                ? $"Eligibility previewed for {rows.Count} student(s)."
                : $"Promotion processed ({rows.Count(r => r.IsEligible)} eligible).";
        }
        catch (ApiClientException ex)
        {
            ModelState.AddModelError(string.Empty, ex.Message);
        }
        return View(model);
    }

    private async Task LoadLookupsAsync(CancellationToken ct)
    {
        var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct);
        var sections = await _api.GetAsync<PagedResult<SectionDto>>("masters/sections?pageSize=50", ct);
        var students = await _api.GetAsync<PagedResult<StudentListItemDto>>("students?pageSize=100", ct);
        ViewBag.AcademicYears = years.Items;
        ViewBag.Sections = sections.Items;
        ViewBag.Students = students.Items;
    }
}
