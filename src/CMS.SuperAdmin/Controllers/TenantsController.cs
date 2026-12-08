using CMS.Models.Core;
using CMS.Models.Platform;
using CMS.SuperAdmin.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.SuperAdmin.Controllers;

[Authorize(Roles = "PSA")]
public sealed class TenantsController : Controller
{
    private readonly IPlatformApiClient _api;
    public TenantsController(IPlatformApiClient api) => _api = api;

    public async Task<IActionResult> Index(string? search, string? status, int? planId, int page = 1, CancellationToken ct = default)
    {
        var q = $"platform/tenants?page={page}&pageSize=20";
        if (!string.IsNullOrWhiteSpace(search)) q += $"&search={Uri.EscapeDataString(search)}";
        if (!string.IsNullOrWhiteSpace(status)) q += $"&status={Uri.EscapeDataString(status)}";
        if (planId.HasValue) q += $"&planId={planId.Value}";

        PagedResult<TenantSummaryDto>? res = null;
        try
        {
            res = await _api.GetAsync<PagedResult<TenantSummaryDto>>(q, ct);
            ViewBag.Plans = await _api.GetAsync<List<SubscriptionPlanDto>>("platform/plans", ct) ?? [];
        }
        catch (PlatformApiException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Plans = new List<SubscriptionPlanDto>();
        }

        ViewBag.Search = search ?? "";
        ViewBag.Status = status ?? "";
        ViewBag.PlanId = planId;
        return View(res ?? new PagedResult<TenantSummaryDto>());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Update(int tenantId, string? newStatus, int? newPlanId, DateTime? subscriptionEndsOn, string? reason, string? rowVersionBase64, CancellationToken ct)
    {
        try
        {
            byte[]? rv = string.IsNullOrWhiteSpace(rowVersionBase64) ? null : Convert.FromBase64String(rowVersionBase64);
            await _api.PatchAsync<object?>($"platform/tenants/{tenantId}", new TenantUpdateStatusRequest
            {
                NewStatus = string.IsNullOrWhiteSpace(newStatus) ? null : newStatus,
                NewPlanId = newPlanId,
                SubscriptionEndsOn = subscriptionEndsOn,
                Reason = reason,
                RowVersion = rv
            }, ct);
            TempData["ToastSuccess"] = $"Tenant #{tenantId} updated.";
        }
        catch (PlatformApiException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
