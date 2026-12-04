using CMS.Models.Communication;
using CMS.Models.Core;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Communication.Controllers;

[Area("Communication")]
[Authorize]
public sealed class GrievancesController : Controller
{
    private readonly ICmsApiClient _api;
    public GrievancesController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int page = 1, CancellationToken ct = default)
    {
        PagedResult<GrievanceDto>? res = null;
        try
        {
            var list = await _api.GetAsync<List<GrievanceDto>>("communication/grievances", ct) ?? [];
            res = new PagedResult<GrievanceDto> { Items = list, Page = 1, PageSize = Math.Max(1, list.Count), TotalCount = list.Count };
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(res ?? new PagedResult<GrievanceDto>());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Raise(string category, string subject, string description, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("communication/grievances", new RaiseGrievanceRequest { Category = category, Subject = subject, Description = description }, ct);
            TempData["ToastSuccess"] = "Grievance ticket submitted.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
