using CMS.Business.Abstractions;
using CMS.Business.Security;
using CMS.DataAccess.Repositories;
using CMS.Models.Auth;
using CMS.Models.Core;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;

namespace CMS.Business.Modules.Auth;

public interface IAuthService
{
    Task<AuthLoginResult> LoginAsync(LoginRequest request, string? ipAddress, string? userAgent, Guid? correlationId, CancellationToken ct = default);
    Task<AuthLoginResult> VerifyOtpAsync(OtpVerifyRequest request, string? ipAddress, Guid? correlationId, CancellationToken ct = default);
    Task<AuthLoginResult> ResendOtpAsync(OtpResendRequest request, Guid? correlationId, CancellationToken ct = default);
    Task<TokenPairDto> RefreshAsync(RefreshTokenRequest request, string? ipAddress, Guid? correlationId, CancellationToken ct = default);
    Task LogoutAsync(int userId, string roleCode, string actingUserName, LogoutRequest request, Guid? correlationId, CancellationToken ct = default);
    Task<AuthenticatedUserDto> GetMeAsync(int userId, CancellationToken ct = default);
    Task<bool> ValidateSecurityStampAsync(int userId, Guid securityStamp, CancellationToken ct = default);
    Task<PagedResult<ActiveSessionDto>> ListSessionsAsync(int targetUserId, int requestingUserId, string requestingRole, int pageNo, int pageSize, CancellationToken ct = default);
    Task<PagedResult<LoginHistoryItemDto>> ListLoginHistoryAsync(int targetUserId, int requestingUserId, string requestingRole, int pageNo, int pageSize, CancellationToken ct = default);
    Task<string?> ForgotPasswordAsync(ForgotPasswordRequest request, Guid? correlationId, CancellationToken ct = default);
    Task ResetPasswordAsync(ResetPasswordRequest request, Guid? correlationId, CancellationToken ct = default);
    Task ChangePasswordAsync(int userId, string actingUserName, ChangePasswordRequest request, Guid? correlationId, CancellationToken ct = default);
    Task<PagedResult<UserListItemDto>> SearchUsersAsync(UserSearchFilter filter, CancellationToken ct = default);
    Task<int> UpsertUserAsync(UserUpsertRequest request, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task AdminActionAsync(int targetUserId, UserAdminActionRequest request, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<RoleMatrixDto> GetRolePermissionMatrixAsync(CancellationToken ct = default);
    Task UpdateRolePermissionsAsync(int roleId, UpdateRolePermissionsRequest request, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class AuthService : IAuthService
{
    private readonly IAuthRepository _authRepo;
    private readonly IPasswordHasher _hasher;
    private readonly IJwtTokenService _jwt;
    private readonly INotificationSender _notifications;
    private readonly ITenantContext? _tenantContext;
    private readonly IPlatformRepository? _platformRepo;
    private readonly IMemoryCache? _cache;
    private readonly int _refreshTokenDays;
    private readonly bool _isDevelopment;
    private static readonly TimeSpan StampCacheTtl = TimeSpan.FromSeconds(20);

    public AuthService(
        IAuthRepository authRepo,
        IPasswordHasher hasher,
        IJwtTokenService jwt,
        INotificationSender notifications,
        IConfiguration configuration,
        ITenantContext? tenantContext = null,
        IPlatformRepository? platformRepo = null,
        IMemoryCache? cache = null)
    {
        _authRepo = authRepo;
        _hasher = hasher;
        _jwt = jwt;
        _notifications = notifications;
        _tenantContext = tenantContext;
        _platformRepo = platformRepo;
        _cache = cache;
        _refreshTokenDays = int.TryParse(configuration["Jwt:RefreshTokenDays"], out var days) && days is >= 1 and <= 30 ? days : 7;
        _isDevelopment = string.Equals(configuration["ASPNETCORE_ENVIRONMENT"], "Development", StringComparison.OrdinalIgnoreCase);
    }

    private static string StampCacheKey(int userId) => $"cms:secstamp:u:{userId}";

    private void InvalidateUserStampCache(int userId) => _cache?.Remove(StampCacheKey(userId));

    public async Task<AuthLoginResult> LoginAsync(
        LoginRequest request, string? ipAddress, string? userAgent, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.UserName) || string.IsNullOrEmpty(request.Password))
            throw DomainException.Validation("Username and password are required.", "INVALID_INPUT");

        int? resolvedTenantId = _tenantContext is { TenantId: > 0 } ? _tenantContext.TenantId : null;
        if (!string.IsNullOrWhiteSpace(request.CollegeCode) && _platformRepo is not null)
        {
            var lookup = request.CollegeCode.Trim();
            var tenant = await _platformRepo.ResolveTenantAsync(null, lookup, null, ct)
                ?? await _platformRepo.ResolveTenantAsync(lookup, null, null, ct)
                ?? throw DomainException.NotFound($"College code '{lookup}' was not found.");

            if (!string.Equals(tenant.Status, "Active", StringComparison.OrdinalIgnoreCase))
                throw DomainException.Forbidden($"College '{tenant.Name}' is currently {tenant.Status}.", "TENANT_INACTIVE");

            if (tenant.SubscriptionEndsOn.Date < DateTime.UtcNow.Date)
                throw DomainException.Forbidden($"College subscription for '{tenant.Name}' has expired.", "SUBSCRIPTION_EXPIRED");

            resolvedTenantId = tenant.TenantId;
            _tenantContext?.SetTenant(
                tenant.TenantId,
                tenant.Slug,
                tenant.CollegeCode,
                tenant.MaxStudents,
                tenant.MaxStaff,
                tenant.MaxStorageMb,
                ParseModules(tenant.EnabledModulesJson));
        }

        var userName = request.UserName.Trim();
        var record = resolvedTenantId.HasValue
            ? await _authRepo.ValidateLoginAsync(userName, resolvedTenantId.Value, ct)
            : await _authRepo.ValidateLoginAsync(userName, ct);
        if (record is null)
        {
            await _authRepo.RecordLoginAttemptAsync(null, userName, false, "UnknownUser", ipAddress, userAgent, correlationId, ct);
            throw DomainException.Unauthorized("Invalid username or password.", "INVALID_CREDENTIALS");
        }

        var user = record.User;
        if (_tenantContext is not null && _tenantContext.TenantId <= 0 && user.TenantId > 0)
            _tenantContext.SetTenant(user.TenantId);
        if (!user.IsActive || !user.Active)
        {
            await _authRepo.RecordLoginAttemptAsync(user.UserId, user.UserName, false, "Inactive", ipAddress, userAgent, correlationId, ct);
            throw DomainException.Forbidden("Account is deactivated. Contact Super Admin.", "ACCOUNT_INACTIVE");
        }

        if (user.LockoutUntil.HasValue && user.LockoutUntil.Value > DateTime.UtcNow)
        {
            await _authRepo.RecordLoginAttemptAsync(user.UserId, user.UserName, false, "Locked", ipAddress, userAgent, correlationId, ct);
            throw DomainException.Locked("Account is temporarily locked due to multiple failed attempts.", "ACCOUNT_LOCKED");
        }

        if (!_hasher.VerifyPassword(request.Password, user.PasswordHash))
        {
            await _authRepo.RecordLoginAttemptAsync(user.UserId, user.UserName, false, "BadPassword", ipAddress, userAgent, correlationId, ct);
            if (user.FailedAttempts + 1 >= 5)
                throw DomainException.Locked("Account locked after 5 failed login attempts.", "ACCOUNT_LOCKED");
            throw DomainException.Unauthorized("Invalid username or password.", "INVALID_CREDENTIALS");
        }

        if (user.TwoFactorEnabled)
        {
            var otp = _hasher.GenerateNumericOtp(6);
            var challenge = _hasher.GenerateOpaqueToken(32);
            await _authRepo.CreateOtpAsync(
                user.UserId,
                "TwoFactor",
                "Email",
                _hasher.HashOpaqueToken(otp),
                _hasher.HashOpaqueToken(challenge),
                DateTime.UtcNow.AddMinutes(5),
                ipAddress,
                correlationId,
                ct);

            if (!string.IsNullOrWhiteSpace(user.Email))
            {
                await _notifications.SendEmailAsync(
                    user.Email,
                    "AcademixOne Login Verification Code",
                    $"Your one-time verification code is <strong>{otp}</strong>. It expires in 5 minutes.",
                    ct);
            }

            return new AuthLoginResult
            {
                RequiresTwoFactor = true,
                ChallengeToken = challenge,
                MaskedDestination = MaskEmail(user.Email),
                DevOtpPreview = _isDevelopment ? otp : null
            };
        }

        await _authRepo.RecordLoginAttemptAsync(user.UserId, user.UserName, true, null, ipAddress, userAgent, correlationId, ct);
        return await IssueSessionAsync(user.UserId, ipAddress, correlationId, ct);
    }

    public async Task<AuthLoginResult> VerifyOtpAsync(
        OtpVerifyRequest request, string? ipAddress, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.ChallengeToken) || string.IsNullOrWhiteSpace(request.Otp))
            throw DomainException.Validation("Challenge token and OTP are required.", "INVALID_OTP");

        var (userId, isValid, remaining, failureCode) = await _authRepo.VerifyOtpAsync(
            _hasher.HashOpaqueToken(request.ChallengeToken),
            _hasher.HashOpaqueToken(request.Otp.Trim()),
            "TwoFactor",
            correlationId,
            ct);

        if (!isValid || userId is null)
        {
            if (string.Equals(failureCode, "OTP_EXPIRED", StringComparison.Ordinal))
                throw new DomainException(410, "OTP_EXPIRED", "Verification code has expired. Please request a new code.");

            throw DomainException.Unauthorized(
                remaining > 0 ? $"Invalid verification code. {remaining} attempts remaining." : "Verification code exceeded maximum attempts.",
                failureCode ?? "OTP_INVALID");
        }

        var profile = await _authRepo.GetProfileAsync(userId.Value, ct)
            ?? throw DomainException.Unauthorized("Account not found.", "INVALID_CREDENTIALS");

        if (_tenantContext is not null && _tenantContext.TenantId <= 0 && profile.TenantId > 0)
            _tenantContext.SetTenant(profile.TenantId, profile.TenantSlug);

        await _authRepo.RecordLoginAttemptAsync(profile.UserId, profile.UserName, true, null, ipAddress, "2FA-OTP", correlationId, ct);
        return await IssueSessionAsync(profile.UserId, ipAddress, correlationId, ct);
    }

    public async Task<AuthLoginResult> ResendOtpAsync(OtpResendRequest request, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.ChallengeToken))
            throw DomainException.Validation("Challenge token is required.", "INVALID_INPUT");

        var otp = _hasher.GenerateNumericOtp(6);
        var (userId, allowed, _) = await _authRepo.ResendOtpAsync(
            _hasher.HashOpaqueToken(request.ChallengeToken),
            _hasher.HashOpaqueToken(otp),
            DateTime.UtcNow.AddMinutes(5),
            correlationId,
            ct);

        if (!allowed || userId is null)
            throw DomainException.Conflict("OTP resend limit reached or challenge expired.", "OTP_RESEND_BLOCKED");

        var profile = await _authRepo.GetProfileAsync(userId.Value, ct);
        if (profile is not null && !string.IsNullOrWhiteSpace(profile.Email))
        {
            await _notifications.SendEmailAsync(
                profile.Email,
                "AcademixOne Login Verification Code (Resent)",
                $"Your one-time verification code is <strong>{otp}</strong>. It expires in 5 minutes.",
                ct);
        }

        return new AuthLoginResult
        {
            RequiresTwoFactor = true,
            ChallengeToken = request.ChallengeToken,
            MaskedDestination = MaskEmail(profile?.Email),
            DevOtpPreview = _isDevelopment ? otp : null
        };
    }

    public async Task<TokenPairDto> RefreshAsync(
        RefreshTokenRequest request, string? ipAddress, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.RefreshToken))
            throw DomainException.Unauthorized("Refresh token is required.", "INVALID_REFRESH_TOKEN");

        var rawNew = _hasher.GenerateOpaqueToken(48);
        var newHash = _hasher.HashOpaqueToken(rawNew);
        var oldHash = _hasher.HashOpaqueToken(request.RefreshToken);
        var familyId = Guid.NewGuid();

        var (isReuse, userId) = await _authRepo.RotateRefreshTokenAsync(
            oldHash,
            newHash,
            familyId,
            DateTime.UtcNow.AddDays(_refreshTokenDays),
            ipAddress,
            null,
            correlationId,
            "SYSTEM",
            ct);

        if (isReuse || userId is null)
            throw DomainException.Unauthorized("Refresh token is invalid, expired, or has been revoked.", "REFRESH_TOKEN_INVALID");

        var profile = await _authRepo.GetProfileAsync(userId.Value, ct)
            ?? throw DomainException.Unauthorized("User account is no longer available.", "INVALID_CREDENTIALS");

        await EnrichTenantFieldsAsync(profile, ct);

        if (!profile.IsActive)
            throw DomainException.Forbidden("Account is deactivated.", "ACCOUNT_INACTIVE");

        var (accessToken, expiresAt) = profile.TenantId <= 1 && string.IsNullOrWhiteSpace(profile.TenantSlug)
            ? _jwt.GenerateAccessToken(profile.UserId, profile.UserName, profile.SecurityStamp, familyId, profile.Roles)
            : _jwt.GenerateAccessToken(profile.UserId, profile.UserName, profile.SecurityStamp, familyId, profile.Roles, profile.TenantId, profile.TenantSlug, "tenant");

        return new TokenPairDto
        {
            AccessToken = accessToken,
            RefreshToken = rawNew,
            ExpiresAtUtc = expiresAt,
            TokenFamilyId = familyId
        };
    }

    public async Task LogoutAsync(
        int userId, string roleCode, string actingUserName, LogoutRequest request,
        Guid? correlationId, CancellationToken ct = default)
    {
        var tokenHash = string.IsNullOrWhiteSpace(request.RefreshToken)
            ? null
            : _hasher.HashOpaqueToken(request.RefreshToken);

        await _authRepo.RevokeSessionAsync(
            userId,
            tokenHash,
            null,
            request.AllDevices,
            request.AllDevices ? "LogoutAll" : "Logout",
            userId,
            roleCode,
            correlationId,
            actingUserName,
            ct);

        if (request.AllDevices)
            InvalidateUserStampCache(userId);
    }

    public async Task<AuthenticatedUserDto> GetMeAsync(int userId, CancellationToken ct = default)
    {
        var profile = await _authRepo.GetProfileAsync(userId, ct)
            ?? throw DomainException.NotFound("Authenticated user profile not found.");
        await EnrichTenantFieldsAsync(profile, ct);
        return profile;
    }

    public async Task<bool> ValidateSecurityStampAsync(int userId, Guid securityStamp, CancellationToken ct = default)
    {
        var key = StampCacheKey(userId);
        if (_cache is not null && _cache.TryGetValue(key, out (bool IsActive, Guid Stamp) cached))
            return cached.IsActive && cached.Stamp == securityStamp;

        var profile = await _authRepo.GetProfileAsync(userId, ct);
        var entryVal = (IsActive: profile is not null && profile.IsActive, Stamp: profile?.SecurityStamp ?? Guid.Empty);
        _cache?.Set(key, entryVal, StampCacheTtl);
        return entryVal.IsActive && entryVal.Stamp == securityStamp;
    }

    public Task<PagedResult<ActiveSessionDto>> ListSessionsAsync(
        int targetUserId, int requestingUserId, string requestingRole, int pageNo, int pageSize, CancellationToken ct = default) =>
        _authRepo.ListSessionsAsync(targetUserId, requestingUserId, requestingRole, pageNo, pageSize, ct);

    public Task<PagedResult<LoginHistoryItemDto>> ListLoginHistoryAsync(
        int targetUserId, int requestingUserId, string requestingRole, int pageNo, int pageSize, CancellationToken ct = default) =>
        _authRepo.ListLoginHistoryAsync(targetUserId, requestingUserId, requestingRole, pageNo, pageSize, ct);

    public async Task<string?> ForgotPasswordAsync(ForgotPasswordRequest request, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.EmailOrUserName))
            throw DomainException.Validation("Username or email is required.", "INVALID_INPUT");

        var rawToken = _hasher.GenerateOpaqueToken(32);
        var (userId, isSuccess) = await _authRepo.PasswordResetOrChangeAsync(
            "ForgotInit",
            null,
            request.EmailOrUserName.Trim(),
            _hasher.HashOpaqueToken(rawToken),
            DateTime.UtcNow.AddMinutes(30),
            null,
            correlationId,
            "SYSTEM",
            ct);

        if (isSuccess && userId is not null)
        {
            var profile = await _authRepo.GetProfileAsync(userId.Value, ct);
            if (profile is not null && !string.IsNullOrWhiteSpace(profile.Email))
            {
                await _notifications.SendEmailAsync(
                    profile.Email,
                    "AcademixOne Password Reset",
                    $"Use this single-use token to reset your password within 30 minutes: <code>{rawToken}</code>",
                    ct);
            }
            return _isDevelopment ? rawToken : null;
        }

        return null;
    }

    public async Task ResetPasswordAsync(ResetPasswordRequest request, Guid? correlationId, CancellationToken ct = default)
    {
        ValidatePasswordComplexity(request.NewPassword);
        var (resetUserId, isSuccess) = await _authRepo.PasswordResetOrChangeAsync(
            "ResetByToken",
            null,
            null,
            _hasher.HashOpaqueToken(request.Token),
            null,
            _hasher.HashPassword(request.NewPassword),
            correlationId,
            "SYSTEM",
            ct);

        if (!isSuccess)
            throw DomainException.Validation("Password reset token is invalid or expired.", "RESET_TOKEN_INVALID");

        if (resetUserId.HasValue)
            InvalidateUserStampCache(resetUserId.Value);
    }

    public async Task ChangePasswordAsync(
        int userId, string actingUserName, ChangePasswordRequest request, Guid? correlationId, CancellationToken ct = default)
    {
        var scopedTenantId = _tenantContext is { TenantId: > 0 } ? _tenantContext.TenantId : (int?)null;
        var loginRecord = await _authRepo.ValidateLoginAsync(actingUserName, scopedTenantId, ct)
            ?? throw DomainException.NotFound("User not found.");

        if (!_hasher.VerifyPassword(request.CurrentPassword, loginRecord.User.PasswordHash))
            throw DomainException.Validation("Current password is incorrect.", "INVALID_CURRENT_PASSWORD", nameof(request.CurrentPassword));

        ValidatePasswordComplexity(request.NewPassword);

        var (_, isSuccess) = await _authRepo.PasswordResetOrChangeAsync(
            "ChangeOwn",
            userId,
            null,
            null,
            null,
            _hasher.HashPassword(request.NewPassword),
            correlationId,
            actingUserName,
            ct);

        if (!isSuccess)
            throw DomainException.Validation("Unable to change password.", "PASSWORD_CHANGE_FAILED");

        InvalidateUserStampCache(userId);
    }

    public Task<PagedResult<UserListItemDto>> SearchUsersAsync(UserSearchFilter filter, CancellationToken ct = default) =>
        _authRepo.SearchUsersAsync(filter, ct);

    public async Task<int> UpsertUserAsync(
        UserUpsertRequest request, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        string? passwordHash = null;
        if (!request.UserId.HasValue)
        {
            var tempPwd = string.IsNullOrWhiteSpace(request.TemporaryPassword) ? "Cms@12345" : request.TemporaryPassword;
            ValidatePasswordComplexity(tempPwd);
            request.TemporaryPassword = tempPwd;
            passwordHash = _hasher.HashPassword(tempPwd);
        }
        else if (!string.IsNullOrWhiteSpace(request.TemporaryPassword))
        {
            ValidatePasswordComplexity(request.TemporaryPassword);
            passwordHash = _hasher.HashPassword(request.TemporaryPassword);
        }

        var id = await _authRepo.UpsertUserAsync(request, passwordHash, requestingUserId, actingUserName, correlationId, ct);
        if (request.UserId.HasValue)
            InvalidateUserStampCache(request.UserId.Value);
        return id;
    }

    public async Task AdminActionAsync(
        int targetUserId, UserAdminActionRequest request, int requestingUserId,
        string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        string? tempHash = null;
        string? tempPwd = null;
        if (string.Equals(request.Action, "ForceReset", StringComparison.OrdinalIgnoreCase)
            || string.Equals(request.Action, "ResetTempPassword", StringComparison.OrdinalIgnoreCase))
        {
            tempPwd = string.IsNullOrWhiteSpace(request.NewTemporaryPassword) ? "Cms@12345" : request.NewTemporaryPassword.Trim();
            ValidatePasswordComplexity(tempPwd);
            tempHash = _hasher.HashPassword(tempPwd);
        }

        await _authRepo.AdminActionAsync(targetUserId, request.Action, tempHash, request.RowVersion, requestingUserId, actingUserName, correlationId, tempPwd, ct);
        InvalidateUserStampCache(targetUserId);
    }

    public Task<RoleMatrixDto> GetRolePermissionMatrixAsync(CancellationToken ct = default) =>
        _authRepo.GetRolePermissionMatrixAsync(ct);

    public Task UpdateRolePermissionsAsync(
        int roleId, UpdateRolePermissionsRequest request, int requestingUserId,
        string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _authRepo.UpdateRolePermissionsAsync(roleId, request.PermissionIds, requestingUserId, actingUserName, correlationId, ct);

    private async Task<AuthLoginResult> IssueSessionAsync(int userId, string? ipAddress, Guid? correlationId, CancellationToken ct)
    {
        var profile = await _authRepo.GetProfileAsync(userId, ct)
            ?? throw DomainException.Unauthorized("Unable to load user profile.", "PROFILE_LOAD_FAILED");

        await EnrichTenantFieldsAsync(profile, ct);

        var familyId = Guid.NewGuid();
        var rawRefresh = _hasher.GenerateOpaqueToken(48);
        var refreshHash = _hasher.HashOpaqueToken(rawRefresh);

        await _authRepo.RotateRefreshTokenAsync(
            null,
            refreshHash,
            familyId,
            DateTime.UtcNow.AddDays(_refreshTokenDays),
            ipAddress,
            profile.UserId,
            correlationId,
            profile.UserName,
            ct);

        var (accessToken, expiresAt) = profile.TenantId <= 1 && string.IsNullOrWhiteSpace(profile.TenantSlug)
            ? _jwt.GenerateAccessToken(profile.UserId, profile.UserName, profile.SecurityStamp, familyId, profile.Roles)
            : _jwt.GenerateAccessToken(profile.UserId, profile.UserName, profile.SecurityStamp, familyId, profile.Roles, profile.TenantId, profile.TenantSlug, "tenant");

        return new AuthLoginResult
        {
            RequiresTwoFactor = false,
            User = profile,
            Tokens = new TokenPairDto
            {
                AccessToken = accessToken,
                RefreshToken = rawRefresh,
                ExpiresAtUtc = expiresAt,
                TokenFamilyId = familyId
            }
        };
    }

    private static void ValidatePasswordComplexity(string password)
    {
        if (string.IsNullOrWhiteSpace(password) || password.Length < 8 ||
            !password.Any(char.IsUpper) || !password.Any(char.IsLower) || !password.Any(char.IsDigit))
        {
            throw DomainException.Validation(
                "Password must be at least 8 characters and include uppercase, lowercase, and numeric characters.",
                "WEAK_PASSWORD",
                "newPassword");
        }
    }

    private async Task EnrichTenantFieldsAsync(AuthenticatedUserDto profile, CancellationToken ct)
    {
        if (_tenantContext is { TenantId: > 0 })
        {
            if (profile.TenantId <= 0)
                profile.TenantId = _tenantContext.TenantId;
            profile.TenantSlug ??= _tenantContext.TenantSlug;
            if (profile.EnabledModules.Count == 0 && _tenantContext.EnabledModules.Count > 0)
                profile.EnabledModules.AddRange(_tenantContext.EnabledModules);
        }

        if (_platformRepo is not null && profile.TenantId > 0 && (string.IsNullOrWhiteSpace(profile.TenantSlug) || profile.EnabledModules.Count == 0))
        {
            var resolved = await _platformRepo.ResolveTenantAsync(null, null, profile.TenantId, ct);
            profile.TenantSlug ??= resolved?.Slug;
            if (profile.EnabledModules.Count == 0)
            {
                var parsed = ParseModules(resolved?.EnabledModulesJson);
                if (parsed is { Length: > 0 })
                    profile.EnabledModules.AddRange(parsed);
            }
        }
    }

    private static string[]? ParseModules(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return null;
        try
        {
            return System.Text.Json.JsonSerializer.Deserialize<string[]>(json);
        }
        catch
        {
            return null;
        }
    }

    private static string? MaskEmail(string? email)
    {
        if (string.IsNullOrWhiteSpace(email)) return null;
        var at = email.IndexOf('@');
        if (at <= 1) return "***";
        return $"{email[0]}***{email[(at - 1)..]}";
    }
}
