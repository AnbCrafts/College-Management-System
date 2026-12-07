using CMS.Models.Platform;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public sealed class OnboardingController : Controller
{
    private readonly ICmsApiClient _api;
    private readonly ITenantContextAccessor _tenant;

    public OnboardingController(ICmsApiClient api, ITenantContextAccessor tenant)
    {
        _api = api;
        _tenant = tenant;
    }

    [HttpGet]
    public async Task<IActionResult> Index(int? planId, string? cycle, CancellationToken ct)
    {
        List<SubscriptionPlanDto> plans = [];
        try
        {
            plans = await _api.GetAsync<List<SubscriptionPlanDto>>("public/plans", ct) ?? [];
        }
        catch (Exception ex)
        {
            ViewBag.ErrorMsg = ex.Message;
        }

        ViewBag.Plans = plans;
        ViewBag.SelectedPlanId = planId ?? plans.FirstOrDefault()?.PlanId ?? 1;
        ViewBag.SelectedCycle = string.IsNullOrWhiteSpace(cycle) ? "Annual" : cycle;
        return View(new OnboardingSubmitRequest { PlanId = (int)ViewBag.SelectedPlanId, BillingCycle = (string)ViewBag.SelectedCycle });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Index(OnboardingSubmitRequest model, IFormFile? supportingDoc, CancellationToken ct)
    {
        try
        {
            string? docNote = null;
            if (supportingDoc is { Length: > 0 })
            {
                var uploaded = await _api.PostFileAsync<UploadedFileDto>("files/public-upload?category=onboarding", supportingDoc, ct, allowAnonymous: true);
                if (uploaded != null) docNote = $" Supporting doc scanned ({uploaded.OriginalFileName}).";
            }

            var res = await _api.PostAsync<OnboardingSubmitResult>("public/onboarding-requests", model, ct);
            if (res != null)
            {
                TempData["ToastSuccess"] = $"Onboarding request submitted! Request No: {res.RequestNo}.{docNote}";
                return RedirectToAction(nameof(Track), new { requestNo = res.RequestNo });
            }
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
        }

        ViewBag.Plans = await SafePlansAsync(ct);
        ViewBag.SelectedPlanId = model.PlanId;
        ViewBag.SelectedCycle = model.BillingCycle;
        return View(model);
    }

    [HttpGet]
    public async Task<IActionResult> Track(string? requestNo, CancellationToken ct)
    {
        OnboardingRequestDto? dto = null;
        if (!string.IsNullOrWhiteSpace(requestNo))
        {
            try
            {
                dto = await _api.GetAsync<OnboardingRequestDto>($"public/onboarding-requests/{Uri.EscapeDataString(requestNo.Trim())}", ct);
            }
            catch (ApiClientException ex)
            {
                ViewBag.ErrorMsg = ex.Message;
                ViewBag.TraceId = ex.TraceId;
            }
        }

        ViewBag.QueryRequestNo = requestNo ?? "";
        return View(dto);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult EnterProvisionedCollege(string slug)
    {
        if (!string.IsNullOrWhiteSpace(slug))
            _tenant.SetSlugCookie(slug);
        return RedirectToAction("CollegeHome", "Home");
    }

    private async Task<List<SubscriptionPlanDto>> SafePlansAsync(CancellationToken ct)
    {
        try { return await _api.GetAsync<List<SubscriptionPlanDto>>("public/plans", ct) ?? []; }
        catch { return []; }
    }
}
