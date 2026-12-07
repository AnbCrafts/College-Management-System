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
    public async Task<IActionResult> Index(OnboardingSubmitRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<OnboardingSubmitResult>("public/onboarding-requests", model, ct);
            if (res != null)
            {
                TempData["ToastSuccess"] = $"Onboarding request submitted ({res.RequestNo})! Check verification & payment status using your College Name and Code.";
                return RedirectToAction(nameof(Track), new { collegeName = model.CollegeName, collegeCode = model.DesiredCollegeCode });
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
    public async Task<IActionResult> Track(string? collegeName, string? collegeCode, string? requestNo, CancellationToken ct)
    {
        OnboardingRequestDto? dto = null;
        if (!string.IsNullOrWhiteSpace(collegeName) && !string.IsNullOrWhiteSpace(collegeCode))
        {
            try
            {
                var qName = Uri.EscapeDataString(collegeName.Trim());
                var qCode = Uri.EscapeDataString(collegeCode.Trim());
                dto = await _api.GetAsync<OnboardingRequestDto>($"public/onboarding-requests/lookup?collegeName={qName}&collegeCode={qCode}", ct);
            }
            catch (ApiClientException ex)
            {
                ViewBag.ErrorMsg = ex.Message;
                ViewBag.TraceId = ex.TraceId;
            }
        }
        else if (!string.IsNullOrWhiteSpace(requestNo))
        {
            try
            {
                dto = await _api.GetAsync<OnboardingRequestDto>($"public/onboarding-requests/{Uri.EscapeDataString(requestNo.Trim())}", ct);
                collegeName ??= dto?.CollegeName;
                collegeCode ??= dto?.DesiredCollegeCode;
            }
            catch (ApiClientException ex)
            {
                ViewBag.ErrorMsg = ex.Message;
                ViewBag.TraceId = ex.TraceId;
            }
        }

        ViewBag.QueryCollegeName = collegeName ?? "";
        ViewBag.QueryCollegeCode = collegeCode ?? "";
        return View(dto);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ProceedToPay(long onboardingRequestId, string? collegeName, string? collegeCode, CancellationToken ct)
    {
        try
        {
            var webBase = $"{Request.Scheme}://{Request.Host}";
            var res = await _api.PostAsync<OnboardingVerifyResult>(
                $"public/onboarding-requests/{onboardingRequestId}/refresh-checkout?webBaseUrl={Uri.EscapeDataString(webBase)}",
                null,
                ct);
            if (!string.IsNullOrWhiteSpace(res?.PaymentCheckoutUrl))
                return Redirect(res.PaymentCheckoutUrl);

            TempData["ToastError"] = "Could not initialize Stripe checkout session.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }

        return RedirectToAction(nameof(Track), new { collegeName, collegeCode });
    }

    [HttpGet]
    public async Task<IActionResult> PaymentSuccess(string? session_id, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(session_id))
        {
            ViewBag.ErrorMsg = "Missing Stripe checkout session identifier.";
            return View((OnboardingPaymentReceiptDto?)null);
        }

        try
        {
            var receipt = await _api.PostAsync<OnboardingPaymentReceiptDto>(
                "public/onboarding-requests/stripe/complete",
                new OnboardingStripeCompleteRequest { SessionId = session_id },
                ct);
            if (receipt != null && !string.IsNullOrWhiteSpace(receipt.Slug))
                _tenant.SetSlugCookie(receipt.Slug);

            return View(receipt);
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            return View((OnboardingPaymentReceiptDto?)null);
        }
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
