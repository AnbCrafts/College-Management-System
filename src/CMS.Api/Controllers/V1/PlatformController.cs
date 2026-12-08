using CMS.Api.Extensions;
using CMS.Business.Modules.Platform;
using CMS.Models.Core;
using CMS.Models.Platform;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1")]
public sealed class PlatformController : CmsApiControllerBase
{
    private readonly IPlatformService _platform;

    public PlatformController(IPlatformService platform) => _platform = platform;

    // -------------------------------------------------------------------------
    // Public SaaS Plans, College Onboarding & Tenant Discovery (Landing Portal)
    // -------------------------------------------------------------------------

    [HttpGet("public/plans")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<List<SubscriptionPlanDto>>>> ListPublicPlans(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<SubscriptionPlanDto>>.Ok(
            await _platform.ListPlansAsync(publicOnly: true, ct),
            "Public subscription plans loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("public/onboarding-requests")]
    [AllowAnonymous]
    [EnableRateLimiting("public-submit")]
    public async Task<ActionResult<ApiResponse<OnboardingSubmitResult>>> SubmitOnboarding(
        [FromBody] OnboardingSubmitRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var result = await _platform.SubmitOnboardingAsync(request, HttpContext.GetCorrelationId(), ct);
            return Created(
                $"/api/v1/public/onboarding-requests/{result.RequestNo}",
                ApiResponse<OnboardingSubmitResult>.Ok(result, "College onboarding request submitted for verification.", HttpContext.GetTraceId()));
        });

    [HttpGet("public/onboarding-requests/lookup")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<OnboardingRequestDto>>> LookupOnboardingStatus(
        [FromQuery] string collegeName, [FromQuery] string collegeCode, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<OnboardingRequestDto>.Ok(
            await _platform.LookupOnboardingAsync(collegeName, collegeCode, ct),
            "Onboarding request status loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("public/onboarding-requests/{requestNo}")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<OnboardingRequestDto>>> GetOnboardingStatus(string requestNo, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<OnboardingRequestDto>.Ok(
            await _platform.GetOnboardingByNoAsync(requestNo, ct),
            "Onboarding request status loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("public/onboarding-requests/{id:long}/refresh-checkout")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<OnboardingVerifyResult>>> RefreshCheckout(
        long id, [FromQuery] string? webBaseUrl, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<OnboardingVerifyResult>.Ok(
            await _platform.RefreshPublicCheckoutAsync(id, webBaseUrl, ct),
            "Stripe checkout session refreshed.",
            HttpContext.GetTraceId())));

    [HttpPost("public/onboarding-requests/stripe/complete")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<OnboardingPaymentReceiptDto>>> CompleteStripePayment(
        [FromBody] OnboardingStripeCompleteRequest request, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<OnboardingPaymentReceiptDto>.Ok(
            await _platform.CompleteStripePaymentAsync(request.SessionId, consumeCredentialsForDisplay: true, HttpContext.GetCorrelationId(), ct),
            "Payment verified and college tenant provisioned.",
            HttpContext.GetTraceId())));

    [HttpPost("public/onboarding-requests/stripe-webhook")]
    [AllowAnonymous]
    public async Task<IActionResult> StripeWebhook(CancellationToken ct) => await ExecuteAsync(async () =>
        {
            using var reader = new StreamReader(Request.Body);
            var rawPayload = await reader.ReadToEndAsync(ct);
            var sigHeader = Request.Headers["Stripe-Signature"].FirstOrDefault();
            await _platform.HandleStripeWebhookAsync(rawPayload, sigHeader, HttpContext.GetCorrelationId(), ct);
            return Ok(new { received = true });
        });

    [HttpGet("public/tenants/resolve")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<TenantResolutionDto>>> ResolvePublicTenant(
        [FromQuery] string? slug, [FromQuery] string? collegeCode, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            if (string.IsNullOrWhiteSpace(slug) && string.IsNullOrWhiteSpace(collegeCode))
                throw DomainException.Validation("Either slug or collegeCode is required.", "INVALID_INPUT");

            var tenant = await _platform.ResolveTenantAsync(slug, collegeCode, null, ct)
                ?? throw DomainException.NotFound("College tenant not found.");

            return Ok(ApiResponse<TenantResolutionDto>.Ok(tenant, "College tenant resolved.", HttpContext.GetTraceId()));
        });

    // -------------------------------------------------------------------------
    // Platform SuperAdmin Authentication & Overview
    // -------------------------------------------------------------------------

    [HttpPost("platform/auth/login")]
    [AllowAnonymous]
    [EnableRateLimiting("auth")]
    public async Task<ActionResult<ApiResponse<PlatformAuthResult>>> PlatformLogin(
        [FromBody] PlatformLoginRequest request, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PlatformAuthResult>.Ok(
            await _platform.LoginPlatformAsync(request, ct),
            "Platform administrator authenticated.",
            HttpContext.GetTraceId())));

    [HttpGet("platform/dashboard")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse<PlatformDashboardDto>>> GetDashboard(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PlatformDashboardDto>.Ok(
            await _platform.GetDashboardAsync(ct),
            "Platform overview loaded.",
            HttpContext.GetTraceId())));

    // -------------------------------------------------------------------------
    // Platform Subscription Plan Management
    // -------------------------------------------------------------------------

    [HttpGet("platform/plans")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse<List<SubscriptionPlanDto>>>> ListAllPlans(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<SubscriptionPlanDto>>.Ok(
            await _platform.ListPlansAsync(publicOnly: false, ct),
            "All subscription plans loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("platform/plans")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse<SubscriptionPlanDto>>> CreatePlan(
        [FromBody] PlanUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            request.PlanId = null;
            var saved = await _platform.UpsertPlanAsync(request, User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/platform/plans/{saved.PlanId}", ApiResponse<SubscriptionPlanDto>.Ok(saved, "Plan created.", HttpContext.GetTraceId()));
        });

    [HttpPut("platform/plans/{planId:int}")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse<SubscriptionPlanDto>>> UpdatePlan(
        int planId, [FromBody] PlanUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            request.PlanId = planId;
            var saved = await _platform.UpsertPlanAsync(request, User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<SubscriptionPlanDto>.Ok(saved, "Plan updated.", HttpContext.GetTraceId()));
        });

    [HttpDelete("platform/plans/{planId:int}")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse>> DeletePlan(int planId, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _platform.DeletePlanAsync(planId, User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Plan deleted.", HttpContext.GetTraceId()));
        });

    // -------------------------------------------------------------------------
    // College Onboarding Verification & Tenant Provisioning
    // -------------------------------------------------------------------------

    [HttpGet("platform/onboarding-requests")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse<PagedResult<OnboardingRequestDto>>>> ListOnboardingRequests(
        [FromQuery] string? status,
        [FromQuery] string? search,
        [FromQuery] PagedRequest paging,
        CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<OnboardingRequestDto>>.Ok(
            await _platform.QueryOnboardingAsync(status, search, paging.Page, paging.PageSize, ct),
            "Onboarding requests loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("platform/onboarding-requests/{id:long}")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse<OnboardingRequestDto>>> GetOnboardingById(long id, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<OnboardingRequestDto>.Ok(
            await _platform.GetOnboardingByIdAsync(id, ct),
            "Onboarding request loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("platform/onboarding-requests/{id:long}/verify")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse<OnboardingVerifyResult>>> VerifyForPayment(
        long id, [FromBody] OnboardingVerifyRequest request, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<OnboardingVerifyResult>.Ok(
            await _platform.VerifyOnboardingForPaymentAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct),
            "Onboarding request verified and Stripe payment link issued.",
            HttpContext.GetTraceId())));

    [HttpPost("platform/onboarding-requests/{id:long}/approve")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse<OnboardingApproveResult>>> ApproveAndProvision(
        long id, [FromBody] OnboardingApproveRequest request, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<OnboardingApproveResult>.Ok(
            await _platform.ApproveAndProvisionAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct),
            "Onboarding approved and college tenant provisioned.",
            HttpContext.GetTraceId())));

    [HttpPost("platform/onboarding-requests/{id:long}/reject")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse>> RejectOnboarding(
        long id, [FromBody] OnboardingRejectRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _platform.RejectOnboardingAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Onboarding request rejected.", HttpContext.GetTraceId()));
        });

    // -------------------------------------------------------------------------
    // Multi-Tenant College Directory & Lifecycle Control
    // -------------------------------------------------------------------------

    [HttpGet("platform/tenants")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse<PagedResult<TenantSummaryDto>>>> ListTenants(
        [FromQuery] string? search,
        [FromQuery] string? status,
        [FromQuery] int? planId,
        [FromQuery] PagedRequest paging,
        CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<TenantSummaryDto>>.Ok(
            await _platform.ListTenantsAsync(search, status, planId, paging.Page, paging.PageSize, ct),
            "College tenants loaded.",
            HttpContext.GetTraceId())));

    [HttpPatch("platform/tenants/{tenantId:int}")]
    [Authorize(Policy = "PlatformAdmin")]
    public async Task<ActionResult<ApiResponse>> UpdateTenantStatus(
        int tenantId, [FromBody] TenantUpdateStatusRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _platform.UpdateTenantStatusAsync(tenantId, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("College tenant updated.", HttpContext.GetTraceId()));
        });

    // -------------------------------------------------------------------------
    // College-Scoped Plan & Quota Usage
    // -------------------------------------------------------------------------

    [HttpGet("institution-profile/usage")]
    [Authorize(Roles = "SA,MG,RG,HOD,ACC")]
    public async Task<ActionResult<ApiResponse<TenantPlanUsageDto>>> GetCurrentTenantUsage(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<TenantPlanUsageDto>.Ok(
            await _platform.GetCurrentTenantUsageAsync(ct),
            "College subscription usage loaded.",
            HttpContext.GetTraceId())));
}
