using System.Text;
using CMS.Models.Core;
using CMS.Models.Fees;
using CMS.Models.Masters;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Fees.Controllers;

[Area("Fees")]
[Authorize(Roles = "SA,RG,MG,ACC")]
public sealed class ConcessionsController : Controller
{
    private readonly ICmsApiClient _api;

    public ConcessionsController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(string? status = "Pending", CancellationToken ct = default)
    {
        ViewData["Title"] = "Concessions, Refunds & Tally MIS";
        var concessions = await _api.GetAsync<List<ConcessionDto>>($"fees/concessions?status={Uri.EscapeDataString(status ?? "")}", ct);
        var canFinance = User.IsInRole("SA") || User.IsInRole("MG") || User.IsInRole("ACC");
        var refunds = canFinance ? await _api.GetAsync<List<RefundDto>>("fees/refunds", ct) : [];
        var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=10", ct);
        var heads = await _api.GetAsync<PagedResult<FeeHeadDto>>("fees/heads?pageSize=30", ct);
        var students = await _api.GetAsync<PagedResult<StudentListItemDto>>("students?pageSize=40", ct);
        var daily = canFinance ? await _api.GetAsync<List<DailyCollectionReportRow>>($"fees/reports/daily-collection?fromDate={DateTime.Today.AddDays(-30):yyyy-MM-dd}&toDate={DateTime.Today:yyyy-MM-dd}", ct) : [];
        var defaulters = canFinance ? await _api.GetAsync<List<DefaulterReportRow>>("fees/reports/defaulters?overdueOnly=false", ct) : [];

        ViewBag.Concessions = concessions;
        ViewBag.Refunds = refunds;
        ViewBag.AcademicYears = years.Items;
        ViewBag.FeeHeads = heads.Items;
        ViewBag.Students = students.Items;
        ViewBag.Daily = daily;
        ViewBag.Defaulters = defaulters;
        ViewBag.StatusFilter = status;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> RequestConcession(ConcessionRequestCreate model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<ConcessionRequestCreate, object>("fees/concessions", model, null, ct);
            TempData["ToastSuccess"] = "Concession request submitted.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,MG,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideConcession(int id, string decision, string? remarks, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"fees/concessions/{id}/decision", new ConcessionDecideRequest { Decision = decision, Remarks = remarks }, ct);
            TempData["ToastSuccess"] = $"Concession {decision}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SubmitRefund(RefundSubmitRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<RefundSubmitRequest, object>("fees/refunds", model, null, ct);
            TempData["ToastSuccess"] = "Refund request submitted.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,MG,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideRefund(int id, string decision, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"fees/refunds/{id}/decision", new RefundDecideRequest { Decision = decision }, ct);
            TempData["ToastSuccess"] = $"Refund marked {decision}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ExportTally(TallyExportRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<TallyExportRequest, TallyExportResultDto>("fees/export/tally", model, null, ct);
            return File(Encoding.UTF8.GetBytes(res.XmlContent), "application/xml", res.FileName);
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Index));
        }
    }
}
