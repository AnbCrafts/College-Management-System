using System.Collections.Concurrent;
using System.Security.Cryptography;
using System.Text.Json;
using CMS.Business.Abstractions;
using CMS.Business.Security;
using CMS.DataAccess.Repositories;
using CMS.Models.Auth;
using CMS.Models.Core;
using CMS.Models.Platform;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Primitives;

namespace CMS.Business.Modules.Platform;

public interface IPlatformService
{
    Task<PlatformAuthResult> LoginPlatformAsync(PlatformLoginRequest request, CancellationToken ct = default);
    Task<bool> ValidatePlatformSecurityStampAsync(string userName, Guid securityStamp, CancellationToken ct = default);
    Task<List<SubscriptionPlanDto>> ListPlansAsync(bool publicOnly, CancellationToken ct = default);
    Task<SubscriptionPlanDto> UpsertPlanAsync(PlanUpsertRequest request, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeletePlanAsync(int planId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<OnboardingSubmitResult> SubmitOnboardingAsync(OnboardingSubmitRequest request, Guid? correlationId, CancellationToken ct = default);
    Task<PagedResult<OnboardingRequestDto>> QueryOnboardingAsync(string? status, string? search, int pageNo, int pageSize, CancellationToken ct = default);
    Task<OnboardingRequestDto> GetOnboardingByNoAsync(string requestNo, CancellationToken ct = default);
    Task<OnboardingRequestDto> LookupOnboardingAsync(string collegeName, string collegeCode, CancellationToken ct = default);
    Task<OnboardingRequestDto> GetOnboardingByIdAsync(long onboardingRequestId, CancellationToken ct = default);
    Task<OnboardingVerifyResult> VerifyOnboardingForPaymentAsync(long onboardingRequestId, OnboardingVerifyRequest request, int platformUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<OnboardingVerifyResult> RefreshPublicCheckoutAsync(long onboardingRequestId, string? webBaseUrl, CancellationToken ct = default);
    Task<OnboardingPaymentReceiptDto> CompleteStripePaymentAsync(string sessionId, bool consumeCredentialsForDisplay, Guid? correlationId, CancellationToken ct = default);
    Task HandleStripeWebhookAsync(string rawPayload, string? stripeSignatureHeader, Guid? correlationId, CancellationToken ct = default);
    Task<OnboardingApproveResult> ApproveAndProvisionAsync(long onboardingRequestId, OnboardingApproveRequest request, int platformUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task RejectOnboardingAsync(long onboardingRequestId, OnboardingRejectRequest request, int platformUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<PagedResult<TenantSummaryDto>> ListTenantsAsync(string? search, string? status, int? planId, int pageNo, int pageSize, CancellationToken ct = default);
    Task UpdateTenantStatusAsync(int tenantId, TenantUpdateStatusRequest request, int platformUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<TenantResolutionDto?> ResolveTenantAsync(string? slug, string? collegeCode, int? tenantId, CancellationToken ct = default);
    Task<TenantPlanUsageDto> GetCurrentTenantUsageAsync(CancellationToken ct = default);
    Task<PlatformDashboardDto> GetDashboardAsync(CancellationToken ct = default);
}

public sealed class PlatformService : IPlatformService
{
    private readonly IPlatformRepository _repo;
    private readonly IPasswordHasher _hasher;
    private readonly IJwtTokenService _jwt;
    private readonly ITenantContext _tenantContext;
    private readonly IFileStorage? _fileStorage;
    private readonly IMemoryCache? _cache;
    private readonly IStripeOnboardingGateway? _stripe;
    private readonly INotificationSender? _notifications;
    private readonly IConfiguration? _config;
    private static readonly TimeSpan CacheTtl = TimeSpan.FromSeconds(20);
    private static readonly ConcurrentDictionary<string, SemaphoreSlim> StripeSessionLocks = new(StringComparer.OrdinalIgnoreCase);

    public PlatformService(
        IPlatformRepository repo,
        IPasswordHasher hasher,
        IJwtTokenService jwt,
        ITenantContext tenantContext,
        IMemoryCache? cache = null,
        IFileStorage? fileStorage = null,
        IStripeOnboardingGateway? stripe = null,
        INotificationSender? notifications = null,
        IConfiguration? config = null)
    {
        _repo = repo;
        _hasher = hasher;
        _jwt = jwt;
        _tenantContext = tenantContext;
        _cache = cache;
        _fileStorage = fileStorage;
        _stripe = stripe;
        _notifications = notifications;
        _config = config;
    }

    public async Task<PlatformAuthResult> LoginPlatformAsync(PlatformLoginRequest request, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.UserName) || string.IsNullOrEmpty(request.Password))
            throw DomainException.Validation("Username and password are required.", "INVALID_INPUT");

        _tenantContext.SetPlatformMode();

        var userName = request.UserName.Trim();
        var user = await _repo.ValidatePlatformLoginAsync(userName, ct);
        if (user is null)
        {
            await _repo.RecordPlatformLoginAttemptAsync(null, false, ct: ct);
            throw DomainException.Unauthorized("Invalid platform administrator credentials.", "INVALID_CREDENTIALS");
        }

        if (!user.IsActive || !user.Active)
            throw DomainException.Forbidden("Platform administrator account is inactive.", "ACCOUNT_INACTIVE");

        if (user.LockoutUntil.HasValue && user.LockoutUntil.Value > DateTime.UtcNow)
            throw DomainException.Locked("Platform administrator account is temporarily locked.", "ACCOUNT_LOCKED");

        if (!_hasher.VerifyPassword(request.Password, user.PasswordHash))
        {
            await _repo.RecordPlatformLoginAttemptAsync(user.PlatformUserId, false, ct: ct);
            if (user.FailedAttempts + 1 >= 5)
                throw DomainException.Locked("Account locked after 5 failed login attempts.", "ACCOUNT_LOCKED");
            throw DomainException.Unauthorized("Invalid platform administrator credentials.", "INVALID_CREDENTIALS");
        }

        await _repo.RecordPlatformLoginAttemptAsync(user.PlatformUserId, true, ct: ct);

        var (token, expiresAt) = _jwt.GeneratePlatformAccessToken(
            user.PlatformUserId,
            user.UserName,
            user.SecurityStamp,
            user.RoleCode);

        return new PlatformAuthResult
        {
            Tokens = new TokenPairDto
            {
                AccessToken = token,
                RefreshToken = string.Empty,
                ExpiresAtUtc = expiresAt,
                TokenFamilyId = Guid.Empty
            },
            User = new PlatformAuthenticatedUserDto
            {
                PlatformUserId = user.PlatformUserId,
                UserName = user.UserName,
                Email = user.Email,
                RoleCode = user.RoleCode
            }
        };
    }

    public async Task<bool> ValidatePlatformSecurityStampAsync(string userName, Guid securityStamp, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(userName))
            return false;

        var key = $"cms:pltstamp:{userName.Trim().ToLowerInvariant()}";
        if (_cache is not null && _cache.TryGetValue(key, out (bool IsActive, Guid Stamp) cached))
            return cached.IsActive && cached.Stamp == securityStamp;

        _tenantContext.SetPlatformMode();
        var user = await _repo.ValidatePlatformLoginAsync(userName, ct);
        var entryVal = (IsActive: user is not null && user.IsActive && user.Active, Stamp: user?.SecurityStamp ?? Guid.Empty);
        _cache?.Set(key, entryVal, CacheTtl);
        return entryVal.IsActive && entryVal.Stamp == securityStamp;
    }

    public Task<List<SubscriptionPlanDto>> ListPlansAsync(bool publicOnly, CancellationToken ct = default)
    {
        _tenantContext.SetPlatformMode();
        return _repo.ListPlansAsync(publicOnly, ct);
    }

    public async Task<SubscriptionPlanDto> UpsertPlanAsync(
        PlanUpsertRequest request, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Code) || string.IsNullOrWhiteSpace(request.Name))
            throw DomainException.Validation("Plan code and name are required.", "INVALID_INPUT");
        if (request.MonthlyPriceInr < 0 || request.AnnualPriceInr < 0)
            throw DomainException.Validation("Plan pricing cannot be negative.", "INVALID_INPUT");
        if (request.MaxStudents <= 0 || request.MaxStaff <= 0)
            throw DomainException.Validation("Plan student and staff quotas must be greater than zero.", "INVALID_INPUT");

        _tenantContext.SetPlatformMode();
        var saved = await _repo.UpsertPlanAsync(request, actingUserName, correlationId, ct);
        InvalidateAllTenantCaches();
        return saved;
    }

    public Task DeletePlanAsync(int planId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        _tenantContext.SetPlatformMode();
        return _repo.DeletePlanAsync(planId, actingUserName, correlationId, ct);
    }

    public Task<OnboardingSubmitResult> SubmitOnboardingAsync(
        OnboardingSubmitRequest request, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.CollegeName) ||
            string.IsNullOrWhiteSpace(request.DesiredSlug) ||
            string.IsNullOrWhiteSpace(request.DesiredCollegeCode) ||
            string.IsNullOrWhiteSpace(request.OfficialEmail) ||
            string.IsNullOrWhiteSpace(request.ContactName) ||
            string.IsNullOrWhiteSpace(request.ContactPhone) ||
            string.IsNullOrWhiteSpace(request.Address) ||
            request.PlanId <= 0)
        {
            throw DomainException.Validation("All college onboarding details and subscription plan are required.", "INVALID_INPUT");
        }

        if (!string.Equals(request.BillingCycle, "Monthly", StringComparison.OrdinalIgnoreCase) &&
            !string.Equals(request.BillingCycle, "Annual", StringComparison.OrdinalIgnoreCase))
        {
            throw DomainException.Validation("BillingCycle must be 'Monthly' or 'Annual'.", "INVALID_INPUT");
        }

        _tenantContext.SetPlatformMode();
        return _repo.SubmitOnboardingAsync(request, correlationId, ct);
    }

    public Task<PagedResult<OnboardingRequestDto>> QueryOnboardingAsync(
        string? status, string? search, int pageNo, int pageSize, CancellationToken ct = default)
    {
        _tenantContext.SetPlatformMode();
        return _repo.QueryOnboardingAsync(status, search, pageNo, pageSize, ct);
    }

    public async Task<OnboardingRequestDto> GetOnboardingByNoAsync(string requestNo, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(requestNo))
            throw DomainException.Validation("Request number is required.", "INVALID_INPUT");

        _tenantContext.SetPlatformMode();
        return await _repo.GetOnboardingByNoAsync(requestNo.Trim(), ct)
            ?? throw DomainException.NotFound($"Onboarding request '{requestNo}' not found.");
    }

    public async Task<OnboardingRequestDto> LookupOnboardingAsync(string collegeName, string collegeCode, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(collegeName) || string.IsNullOrWhiteSpace(collegeCode))
            throw DomainException.Validation("College name and college code are required.", "INVALID_INPUT");

        _tenantContext.SetPlatformMode();
        return await _repo.LookupOnboardingAsync(collegeName.Trim(), collegeCode.Trim().ToUpperInvariant(), ct)
            ?? throw DomainException.NotFound($"No onboarding request found for '{collegeName}' ({collegeCode.ToUpperInvariant()}).");
    }

    public async Task<OnboardingRequestDto> GetOnboardingByIdAsync(long onboardingRequestId, CancellationToken ct = default)
    {
        _tenantContext.SetPlatformMode();
        return await _repo.GetOnboardingByIdAsync(onboardingRequestId, ct)
            ?? throw DomainException.NotFound($"Onboarding request {onboardingRequestId} not found.");
    }

    public async Task<OnboardingVerifyResult> VerifyOnboardingForPaymentAsync(
        long onboardingRequestId,
        OnboardingVerifyRequest request,
        int platformUserId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        _tenantContext.SetPlatformMode();
        var dto = await _repo.GetOnboardingByIdAsync(onboardingRequestId, ct)
            ?? throw DomainException.NotFound($"Onboarding request {onboardingRequestId} not found.");

        if (!string.Equals(dto.Status, "PendingApproval", StringComparison.OrdinalIgnoreCase) &&
            !string.Equals(dto.Status, "PaymentPending", StringComparison.OrdinalIgnoreCase))
        {
            throw DomainException.Conflict("Only pending onboarding requests can be verified for payment.");
        }

        if (_stripe is null)
            throw new InvalidOperationException("Stripe onboarding gateway is not registered.");

        var webBase = (string.IsNullOrWhiteSpace(request.WebBaseUrl)
            ? (_config?["CMS:SaaS:WebBaseUrl"] ?? "https://localhost:7011")
            : request.WebBaseUrl).TrimEnd('/');
        var successUrl = $"{webBase}/Onboarding/PaymentSuccess?session_id={{CHECKOUT_SESSION_ID}}";
        var cancelUrl = $"{webBase}/Onboarding/Track?collegeName={Uri.EscapeDataString(dto.CollegeName)}&collegeCode={Uri.EscapeDataString(dto.DesiredCollegeCode)}";

        var session = await _stripe.CreateCheckoutSessionAsync(
            dto.OnboardingRequestId,
            dto.RequestNo,
            dto.CollegeName,
            dto.DesiredCollegeCode,
            dto.DesiredSlug,
            dto.OfficialEmail,
            dto.PlanName,
            dto.BillingCycle,
            dto.QuotedAmountInr,
            successUrl,
            cancelUrl,
            ct);

        await _repo.VerifyOnboardingForPaymentAsync(
            onboardingRequestId,
            session.SessionId,
            session.CheckoutUrl,
            request.ReviewRemarks,
            request.RowVersion,
            platformUserId,
            actingUserName,
            correlationId,
            ct);

        await TrySendEmailSafeAsync(
            dto.OfficialEmail,
            $"AcademixOne — {dto.CollegeName} Verified: Complete Plan Payment",
            $"<p>Dear {System.Net.WebUtility.HtmlEncode(dto.ContactName)},</p>" +
            $"<p>Your onboarding request <strong>{dto.RequestNo}</strong> for <strong>{System.Net.WebUtility.HtmlEncode(dto.CollegeName)}</strong> ({dto.DesiredCollegeCode}) has been verified.</p>" +
            $"<p>Please complete your subscription payment of <strong>&#8377;{dto.QuotedAmountInr:N2}</strong> ({dto.PlanName} · {dto.BillingCycle}) using the link below:</p>" +
            $"<p><a href=\"{session.CheckoutUrl}\">Pay Now via Stripe Checkout</a></p>" +
            $"<p>Or visit Track Request and enter your College Name &amp; College Code.</p>",
            ct);

        return new OnboardingVerifyResult
        {
            OnboardingRequestId = onboardingRequestId,
            Status = "PaymentPending",
            StripeSessionId = session.SessionId,
            PaymentCheckoutUrl = session.CheckoutUrl
        };
    }

    public async Task<OnboardingVerifyResult> RefreshPublicCheckoutAsync(
        long onboardingRequestId, string? webBaseUrl, CancellationToken ct = default)
    {
        _tenantContext.SetPlatformMode();
        var dto = await _repo.GetOnboardingByIdAsync(onboardingRequestId, ct)
            ?? throw DomainException.NotFound($"Onboarding request {onboardingRequestId} not found.");

        if (!string.Equals(dto.Status, "PaymentPending", StringComparison.OrdinalIgnoreCase))
            throw DomainException.Validation("Checkout link can only be generated once SuperAdmin verifies the request.", "INVALID_STATUS");

        if (_stripe is null)
            throw new InvalidOperationException("Stripe onboarding gateway is not registered.");

        var webBase = (string.IsNullOrWhiteSpace(webBaseUrl)
            ? (_config?["CMS:SaaS:WebBaseUrl"] ?? "https://localhost:7011")
            : webBaseUrl).TrimEnd('/');
        var successUrl = $"{webBase}/Onboarding/PaymentSuccess?session_id={{CHECKOUT_SESSION_ID}}";
        var cancelUrl = $"{webBase}/Onboarding/Track?collegeName={Uri.EscapeDataString(dto.CollegeName)}&collegeCode={Uri.EscapeDataString(dto.DesiredCollegeCode)}";

        var session = await _stripe.CreateCheckoutSessionAsync(
            dto.OnboardingRequestId,
            dto.RequestNo,
            dto.CollegeName,
            dto.DesiredCollegeCode,
            dto.DesiredSlug,
            dto.OfficialEmail,
            dto.PlanName,
            dto.BillingCycle,
            dto.QuotedAmountInr,
            successUrl,
            cancelUrl,
            ct);

        await _repo.VerifyOnboardingForPaymentAsync(
            onboardingRequestId,
            session.SessionId,
            session.CheckoutUrl,
            dto.ReviewRemarks,
            null,
            dto.ReviewedByPlatformUserId ?? 1,
            "STRIPE_CHECKOUT",
            null,
            ct);

        return new OnboardingVerifyResult
        {
            OnboardingRequestId = onboardingRequestId,
            Status = "PaymentPending",
            StripeSessionId = session.SessionId,
            PaymentCheckoutUrl = session.CheckoutUrl
        };
    }

    public async Task<OnboardingPaymentReceiptDto> CompleteStripePaymentAsync(
        string sessionId, bool consumeCredentialsForDisplay, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(sessionId))
            throw DomainException.Validation("Stripe checkout sessionId is required.", "INVALID_INPUT");

        if (_stripe is null)
            throw new InvalidOperationException("Stripe onboarding gateway is not registered.");

        var trimmedSession = sessionId.Trim();
        var sessionLock = StripeSessionLocks.GetOrAdd(trimmedSession, _ => new SemaphoreSlim(1, 1));
        await sessionLock.WaitAsync(ct);
        try
        {
            _tenantContext.SetPlatformMode();
            var verified = await _stripe.VerifyCheckoutSessionAsync(trimmedSession, ct);
            if (!verified.IsPaid || verified.OnboardingRequestId <= 0)
                throw DomainException.Validation("Payment has not been completed in Stripe yet.", "PAYMENT_NOT_COMPLETED");

            var req = await _repo.GetOnboardingByIdAsync(verified.OnboardingRequestId, ct)
                ?? throw DomainException.NotFound($"Onboarding request {verified.OnboardingRequestId} not found.");

            const string adminUserName = "admin";
            var generatedPassword = GenerateStrongTempPassword();
            var passwordHash = _hasher.HashPassword(generatedPassword);

            var (tenantId, invoiceNo, alreadyProvisioned) = await _repo.CompletePaymentAndProvisionAsync(
                req.OnboardingRequestId,
                verified.SessionId,
                verified.PaymentRef,
                adminUserName,
                req.OfficialEmail,
                passwordHash,
                generatedPassword,
                correlationId,
                ct);

            var pwdCacheKey = $"cms:onb:pwd:{verified.SessionId}";
            string? passwordToReturn = null;

            if (!alreadyProvisioned)
            {
                _cache?.Set(pwdCacheKey, generatedPassword, TimeSpan.FromMinutes(15));
                await SendProvisioningInvoiceEmailsAsync(req, invoiceNo, verified.PaymentRef, adminUserName, generatedPassword, ct);
            }

            if (consumeCredentialsForDisplay)
            {
                if (!alreadyProvisioned)
                {
                    passwordToReturn = generatedPassword;
                    _cache?.Remove(pwdCacheKey);
                }
                else if (_cache is not null && _cache.TryGetValue(pwdCacheKey, out string? cachedPwd) && !string.IsNullOrEmpty(cachedPwd))
                {
                    passwordToReturn = cachedPwd;
                    _cache.Remove(pwdCacheKey);
                }
            }

            var webBase = (_config?["CMS:SaaS:WebBaseUrl"] ?? "https://localhost:7011").TrimEnd('/');
            return new OnboardingPaymentReceiptDto
            {
                OnboardingRequestId = req.OnboardingRequestId,
                ProvisionedTenantId = tenantId,
                CollegeName = req.CollegeName,
                Slug = req.DesiredSlug,
                CollegeCode = req.DesiredCollegeCode,
                PlanName = req.PlanName,
                BillingCycle = req.BillingCycle,
                AmountInr = verified.AmountPaidInr > 0 ? verified.AmountPaidInr : req.QuotedAmountInr,
                InvoiceNo = invoiceNo,
                PaymentRef = verified.PaymentRef,
                PaidOnUtc = req.PaidOn ?? DateTime.UtcNow,
                AdminUserName = adminUserName,
                TempPassword = passwordToReturn,
                PortalUrl = $"{webBase}/Account/Login?tenantSlug={Uri.EscapeDataString(req.DesiredSlug)}",
                AlreadyProvisioned = alreadyProvisioned
            };
        }
        finally
        {
            sessionLock.Release();
        }
    }

    public async Task HandleStripeWebhookAsync(
        string rawPayload, string? stripeSignatureHeader, Guid? correlationId, CancellationToken ct = default)
    {
        if (_stripe is null)
            throw new InvalidOperationException("Stripe onboarding gateway is not registered.");

        if (!_stripe.VerifyWebhookSignature(rawPayload, stripeSignatureHeader))
            throw DomainException.Forbidden("Invalid Stripe webhook signature.", "INVALID_WEBHOOK_SIGNATURE");

        using var doc = JsonDocument.Parse(rawPayload);
        var root = doc.RootElement;
        var eventType = root.TryGetProperty("type", out var tp) ? tp.GetString() : null;
        if (!string.Equals(eventType, "checkout.session.completed", StringComparison.Ordinal) &&
            !string.Equals(eventType, "checkout.session.async_payment_succeeded", StringComparison.Ordinal))
        {
            return;
        }

        if (!root.TryGetProperty("data", out var data) || !data.TryGetProperty("object", out var sessionObj))
            return;

        var sessionId = sessionObj.TryGetProperty("id", out var sid) ? sid.GetString() : null;
        var paymentStatus = sessionObj.TryGetProperty("payment_status", out var ps) ? ps.GetString() : null;
        if (string.IsNullOrWhiteSpace(sessionId) ||
            (!string.Equals(paymentStatus, "paid", StringComparison.OrdinalIgnoreCase) &&
             !string.Equals(eventType, "checkout.session.async_payment_succeeded", StringComparison.Ordinal)))
        {
            return;
        }

        await CompleteStripePaymentAsync(sessionId, consumeCredentialsForDisplay: false, correlationId, ct);
    }

    public async Task<OnboardingApproveResult> ApproveAndProvisionAsync(
        long onboardingRequestId,
        OnboardingApproveRequest request,
        int platformUserId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.AdminUserName) || string.IsNullOrWhiteSpace(request.AdminEmail))
            throw DomainException.Validation("Initial college administrator username and email are required.", "INVALID_INPUT");

        ValidatePasswordComplexity(request.AdminTempPassword);

        _tenantContext.SetPlatformMode();
        var passwordHash = _hasher.HashPassword(request.AdminTempPassword);
        var tenantId = await _repo.ApproveAndProvisionOnboardingAsync(
            onboardingRequestId,
            request,
            passwordHash,
            platformUserId,
            actingUserName,
            correlationId,
            ct);

        return new OnboardingApproveResult
        {
            OnboardingRequestId = onboardingRequestId,
            ProvisionedTenantId = tenantId,
            AdminUserName = request.AdminUserName.Trim(),
            ReviewRemarks = request.ReviewRemarks
        };
    }

    public Task RejectOnboardingAsync(
        long onboardingRequestId,
        OnboardingRejectRequest request,
        int platformUserId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.ReviewRemarks))
            throw DomainException.Validation("Rejection remarks are required.", "INVALID_INPUT");

        _tenantContext.SetPlatformMode();
        return _repo.RejectOnboardingAsync(onboardingRequestId, request, platformUserId, actingUserName, correlationId, ct);
    }

    public Task<PagedResult<TenantSummaryDto>> ListTenantsAsync(
        string? search, string? status, int? planId, int pageNo, int pageSize, CancellationToken ct = default)
    {
        _tenantContext.SetPlatformMode();
        return _repo.ListTenantsAsync(search, status, planId, pageNo, pageSize, ct);
    }

    public async Task UpdateTenantStatusAsync(
        int tenantId,
        TenantUpdateStatusRequest request,
        int platformUserId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        _tenantContext.SetPlatformMode();
        await _repo.UpdateTenantStatusAsync(tenantId, request, platformUserId, actingUserName, correlationId, ct);
        InvalidateTenantCache(tenantId);
    }

    public async Task<TenantResolutionDto?> ResolveTenantAsync(
        string? slug, string? collegeCode, int? tenantId, CancellationToken ct = default)
    {
        var cacheKey = BuildTenantCacheKey(slug, collegeCode, tenantId);
        if (_cache is not null && cacheKey is not null && _cache.TryGetValue(cacheKey, out TenantResolutionDto? cached))
            return cached;

        var resolved = await _repo.ResolveTenantAsync(slug, collegeCode, tenantId, ct);
        if (_cache is not null && cacheKey is not null && resolved is not null)
        {
            var opts = new MemoryCacheEntryOptions { AbsoluteExpirationRelativeToNow = CacheTtl }
                .AddExpirationToken(new CancellationChangeToken(GetOrCreateTenantToken(resolved.TenantId).Token))
                .AddExpirationToken(new CancellationChangeToken(GetOrCreateGlobalPlanToken().Token));
            _cache.Set(cacheKey, resolved, opts);
        }
        return resolved;
    }

    private static string? BuildTenantCacheKey(string? slug, string? collegeCode, int? tenantId)
    {
        if (tenantId.HasValue && string.IsNullOrWhiteSpace(slug) && string.IsNullOrWhiteSpace(collegeCode))
            return $"cms:tenant:id:{tenantId.Value}";
        if (!string.IsNullOrWhiteSpace(slug))
            return $"cms:tenant:slug:{slug.Trim().ToLowerInvariant()}";
        if (!string.IsNullOrWhiteSpace(collegeCode))
            return $"cms:tenant:code:{collegeCode.Trim().ToLowerInvariant()}";
        return null;
    }

    private CancellationTokenSource GetOrCreateTenantToken(int tenantId) =>
        _cache!.GetOrCreate($"cms:tenant:tok:{tenantId}", entry =>
        {
            entry.Priority = CacheItemPriority.NeverRemove;
            return new CancellationTokenSource();
        })!;

    private CancellationTokenSource GetOrCreateGlobalPlanToken() =>
        _cache!.GetOrCreate("cms:plan:tok", entry =>
        {
            entry.Priority = CacheItemPriority.NeverRemove;
            return new CancellationTokenSource();
        })!;

    private void InvalidateTenantCache(int tenantId)
    {
        if (_cache is null) return;
        if (_cache.TryGetValue($"cms:tenant:tok:{tenantId}", out CancellationTokenSource? cts) && cts is not null)
        {
            _cache.Remove($"cms:tenant:tok:{tenantId}");
            cts.Cancel();
            cts.Dispose();
        }
    }

    private void InvalidateAllTenantCaches()
    {
        if (_cache is null) return;
        if (_cache.TryGetValue("cms:plan:tok", out CancellationTokenSource? cts) && cts is not null)
        {
            _cache.Remove("cms:plan:tok");
            cts.Cancel();
            cts.Dispose();
        }
    }

    public async Task<TenantPlanUsageDto> GetCurrentTenantUsageAsync(CancellationToken ct = default)
    {
        var tenantId = _tenantContext.TenantId;
        if (tenantId <= 0)
            throw DomainException.Forbidden("Active college tenant context is required.", "TENANT_REQUIRED");

        var usage = await _repo.GetTenantUsageAsync(tenantId, ct)
            ?? throw DomainException.NotFound($"College tenant #{tenantId} was not found.");

        usage.UsedStorageBytes = _fileStorage?.GetTenantUsedBytes(tenantId) ?? 0;
        return usage;
    }

    public Task<PlatformDashboardDto> GetDashboardAsync(CancellationToken ct = default)
    {
        _tenantContext.SetPlatformMode();
        return _repo.GetDashboardAsync(ct);
    }

    private static void ValidatePasswordComplexity(string password)
    {
        if (string.IsNullOrWhiteSpace(password) || password.Length < 8 ||
            !password.Any(char.IsUpper) || !password.Any(char.IsLower) || !password.Any(char.IsDigit))
        {
            throw DomainException.Validation(
                "Password must be at least 8 characters and include uppercase, lowercase, and numeric characters.",
                "WEAK_PASSWORD",
                "adminTempPassword");
        }
    }

    private static string GenerateStrongTempPassword()
    {
        const string upper = "ABCDEFGHJKLMNPQRSTUVWXYZ";
        const string lower = "abcdefghijkmnopqrstuvwxyz";
        const string digits = "23456789";
        const string symbols = "@#$%&*!";
        var all = upper + lower + digits + symbols;

        var chars = new char[12];
        chars[0] = upper[RandomNumberGenerator.GetInt32(upper.Length)];
        chars[1] = lower[RandomNumberGenerator.GetInt32(lower.Length)];
        chars[2] = digits[RandomNumberGenerator.GetInt32(digits.Length)];
        chars[3] = symbols[RandomNumberGenerator.GetInt32(symbols.Length)];
        for (var i = 4; i < chars.Length; i++)
            chars[i] = all[RandomNumberGenerator.GetInt32(all.Length)];

        for (var i = chars.Length - 1; i > 0; i--)
        {
            var j = RandomNumberGenerator.GetInt32(i + 1);
            (chars[i], chars[j]) = (chars[j], chars[i]);
        }

        return new string(chars);
    }

    private async Task SendProvisioningInvoiceEmailsAsync(
        OnboardingRequestDto req,
        string invoiceNo,
        string paymentRef,
        string adminUserName,
        string tempPassword,
        CancellationToken ct)
    {
        var invoiceHtml =
            $"<h2>AcademixOne Subscription Payment Invoice</h2>" +
            $"<p><strong>Invoice No:</strong> {System.Net.WebUtility.HtmlEncode(invoiceNo)}<br/>" +
            $"<strong>College:</strong> {System.Net.WebUtility.HtmlEncode(req.CollegeName)} ({req.DesiredCollegeCode})<br/>" +
            $"<strong>Plan:</strong> {System.Net.WebUtility.HtmlEncode(req.PlanName)} ({req.BillingCycle})<br/>" +
            $"<strong>Amount Paid:</strong> &#8377;{req.QuotedAmountInr:N2}<br/>" +
            $"<strong>Stripe Payment Ref:</strong> {System.Net.WebUtility.HtmlEncode(paymentRef)}<br/>" +
            $"<strong>Portal Slug:</strong> {req.DesiredSlug}.academixone.com</p>";

        await TrySendEmailSafeAsync(
            req.OfficialEmail,
            $"AcademixOne Invoice {invoiceNo} & Portal Credentials — {req.CollegeName}",
            invoiceHtml +
            $"<hr/><h3>College Super Admin Credentials</h3>" +
            $"<p><strong>College Code:</strong> {req.DesiredCollegeCode} (or slug: {req.DesiredSlug})<br/>" +
            $"<strong>Username:</strong> {adminUserName}<br/>" +
            $"<strong>Temporary Password:</strong> {System.Net.WebUtility.HtmlEncode(tempPassword)}<br/>" +
            $"<em>You will be prompted to set a permanent password on your first sign-in.</em></p>",
            ct);

        var superAdminEmail = _config?["Notifications:SuperAdminEmail"] ?? _config?["Notifications:Smtp:FromEmail"];
        if (!string.IsNullOrWhiteSpace(superAdminEmail))
        {
            await TrySendEmailSafeAsync(
                superAdminEmail,
                $"[SuperAdmin] Payment Received: {invoiceNo} — {req.CollegeName}",
                invoiceHtml + "<p>Tenant has been automatically provisioned and welcome credentials dispatched.</p>",
                ct);
        }
    }

    private async Task TrySendEmailSafeAsync(string toEmail, string subject, string htmlBody, CancellationToken ct)
    {
        if (_notifications is null || string.IsNullOrWhiteSpace(toEmail))
            return;

        try
        {
            await _notifications.SendEmailAsync(toEmail, subject, htmlBody, ct);
        }
        catch
        {
            // Keep provisioning non-blocking when local SMTP is not configured
        }
    }
}
