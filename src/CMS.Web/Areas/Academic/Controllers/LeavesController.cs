using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,MG,HOD,FAC")]
public sealed class LeavesController : Controller
{
    private readonly ICmsApiClient _api;
    public LeavesController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int page = 1, CancellationToken ct = default)
    {
        PagedResult<LeaveApplicationViewDto>? res = null;
        try
        {
            var list = await _api.GetAsync<List<LeaveApplicationViewDto>>("faculty/leaves", ct) ?? [];
            res = new PagedResult<LeaveApplicationViewDto> { Items = list, Page = 1, PageSize = Math.Max(1, list.Count), TotalCount = list.Count };
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(res ?? new PagedResult<LeaveApplicationViewDto>());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Decide(int id, string status, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object?>($"faculty/leaves/{id}/decision", new { decision = status }, ct);
            TempData["ToastSuccess"] = $"Leave #{id} marked {status}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
