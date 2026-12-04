using CMS.Models.Platform;
using CMS.SuperAdmin.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.SuperAdmin.Controllers;

[Authorize(Roles = "PSA")]
public sealed class PlansController : Controller
{
    private readonly IPlatformApiClient _api;
    public PlansController(IPlatformApiClient api) => _api = api;

    public async Task<IActionResult> Index(CancellationToken ct)
    {
        List<SubscriptionPlanDto> plans = [];
        try { plans = await _api.GetAsync<List<SubscriptionPlanDto>>("platform/plans", ct) ?? []; }
        catch (PlatformApiException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(plans);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Upsert(PlanUpsertRequest model, string? rowVersionBase64, CancellationToken ct)
    {
        try
        {
            model.RowVersion = string.IsNullOrWhiteSpace(rowVersionBase64) ? null : Convert.FromBase64String(rowVersionBase64);
            if (model.PlanId is > 0)
            {
                await _api.PutAsync<SubscriptionPlanDto>($"platform/plans/{model.PlanId.Value}", model, ct);
                TempData["ToastSuccess"] = $"Plan '{model.Code}' updated.";
            }
            else
            {
                await _api.PostAsync<SubscriptionPlanDto>("platform/plans", model, ct);
                TempData["ToastSuccess"] = $"Plan '{model.Code}' created.";
            }
        }
        catch (PlatformApiException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Delete(int planId, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync<object?>($"platform/plans/{planId}", ct);
            TempData["ToastSuccess"] = $"Plan #{planId} deleted.";
        }
        catch (PlatformApiException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
