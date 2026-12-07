using CMS.Business.Abstractions;
using CMS.Business.Security;
using CMS.DataAccess.Repositories;
using CMS.Models.Auth;
using CMS.Models.Core;
using CMS.Models.Platform;
using Microsoft.Extensions.Caching.Memory;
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
    Task<OnboardingRequestDto> GetOnboardingByIdAsync(long onboardingRequestId, CancellationToken ct = default);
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
    private static readonly TimeSpan CacheTtl = TimeSpan.FromSeconds(20);

    public PlatformService(
        IPlatformRepository repo,
        IPasswordHasher hasher,
        IJwtTokenService jwt,
        ITenantContext tenantContext,
        IMemoryCache? cache = null,
        IFileStorage? fileStorage = null)
    {
        _repo = repo;
        _hasher = hasher;
        _jwt = jwt;
        _tenantContext = tenantContext;
        _cache = cache;
        _fileStorage = fileStorage;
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

    public async Task<OnboardingRequestDto> GetOnboardingByIdAsync(long onboardingRequestId, CancellationToken ct = default)
    {
        _tenantContext.SetPlatformMode();
        return await _repo.GetOnboardingByIdAsync(onboardingRequestId, ct)
            ?? throw DomainException.NotFound($"Onboarding request {onboardingRequestId} not found.");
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
}
