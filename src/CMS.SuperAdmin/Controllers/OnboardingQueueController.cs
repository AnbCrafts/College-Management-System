using CMS.Models.Core;
using CMS.Models.Platform;
using CMS.SuperAdmin.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.SuperAdmin.Controllers;

[Authorize(Roles = "PSA")]
public sealed class OnboardingQueueController : Controller
{
    private readonly IPlatformApiClient _api;
    public OnboardingQueueController(IPlatformApiClient api) => _api = api;

    public async Task<IActionResult> Index(string? status, string? search, int page = 1, CancellationToken ct = default)
    {
        var q = $"platform/onboarding-requests?page={page}&pageSize=20";
        if (!string.IsNullOrWhiteSpace(status)) q += $"&status={Uri.EscapeDataString(status)}";
        if (!string.IsNullOrWhiteSpace(search)) q += $"&search={Uri.EscapeDataString(search)}";

        PagedResult<OnboardingRequestDto>? res = null;
        try { res = await _api.GetAsync<PagedResult<OnboardingRequestDto>>(q, ct); }
        catch (PlatformApiException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }

        ViewBag.Status = status ?? "";
        ViewBag.Search = search ?? "";
        return View(res ?? new PagedResult<OnboardingRequestDto>());
    }

    public async Task<IActionResult> Detail(long id, CancellationToken ct)
    {
        OnboardingRequestDto? dto = null;
        try { dto = await _api.GetAsync<OnboardingRequestDto>($"platform/onboarding-requests/{id}", ct); }
        catch (PlatformApiException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(dto);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Verify(long id, string? reviewRemarks, string? rowVersionBase64, CancellationToken ct)
    {
        try
        {
            byte[]? rv = string.IsNullOrWhiteSpace(rowVersionBase64) ? null : Convert.FromBase64String(rowVersionBase64);
            var res = await _api.PostAsync<OnboardingVerifyResult>($"platform/onboarding-requests/{id}/verify", new OnboardingVerifyRequest
            {
                ReviewRemarks = reviewRemarks,
                RowVersion = rv
            }, ct);
            TempData["ToastSuccess"] = $"Verified request #{id} and issued Stripe Checkout link.";
            TempData["VerifiedCheckoutUrl"] = res?.PaymentCheckoutUrl;
        }
        catch (PlatformApiException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Detail), new { id });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Approve(long id, string adminUserName, string adminEmail, string adminTempPassword, string? reviewRemarks, string? rowVersionBase64, CancellationToken ct)
    {
        try
        {
            byte[]? rv = string.IsNullOrWhiteSpace(rowVersionBase64) ? null : Convert.FromBase64String(rowVersionBase64);
            var res = await _api.PostAsync<OnboardingApproveResult>($"platform/onboarding-requests/{id}/approve", new OnboardingApproveRequest
            {
                AdminUserName = adminUserName,
                AdminEmail = adminEmail,
                AdminTempPassword = adminTempPassword,
                ReviewRemarks = reviewRemarks,
                RowVersion = rv
            }, ct);
            TempData["ProvisionedAdminUser"] = res?.AdminUserName ?? adminUserName;
            TempData["ProvisionedTempPassword"] = adminTempPassword;
            TempData["ToastSuccess"] = $"Provisioned Tenant #{res?.ProvisionedTenantId} with admin '{res?.AdminUserName}'.";
        }
        catch (PlatformApiException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Detail), new { id });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Reject(long id, string reviewRemarks, string? rowVersionBase64, CancellationToken ct)
    {
        try
        {
            byte[]? rv = string.IsNullOrWhiteSpace(rowVersionBase64) ? null : Convert.FromBase64String(rowVersionBase64);
            await _api.PostAsync<object?>($"platform/onboarding-requests/{id}/reject", new OnboardingRejectRequest
            {
                ReviewRemarks = reviewRemarks,
                RowVersion = rv
            }, ct);
            TempData["ToastSuccess"] = "Onboarding request rejected.";
        }
        catch (PlatformApiException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Detail), new { id });
    }
}
