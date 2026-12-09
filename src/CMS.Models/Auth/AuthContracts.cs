namespace CMS.Models.Auth;

public sealed class LoginRequest
{
    public string UserName { get; set; } = string.Empty;
    public string Password { get; set; } = string.Empty;
    public string? CollegeCode { get; set; }
}

public sealed class OtpVerifyRequest
{
    public string ChallengeToken { get; set; } = string.Empty;
    public string Otp { get; set; } = string.Empty;
}

public sealed class OtpResendRequest
{
    public string ChallengeToken { get; set; } = string.Empty;
}

public sealed class RefreshTokenRequest
{
    public string RefreshToken { get; set; } = string.Empty;
}

public sealed class LogoutRequest
{
    public string? RefreshToken { get; set; }
    public bool AllDevices { get; set; }
}

public sealed class ForgotPasswordRequest
{
    public string EmailOrUserName { get; set; } = string.Empty;
}

public sealed class ResetPasswordRequest
{
    public string Token { get; set; } = string.Empty;
    public string NewPassword { get; set; } = string.Empty;
}

public sealed class ChangePasswordRequest
{
    public string CurrentPassword { get; set; } = string.Empty;
    public string NewPassword { get; set; } = string.Empty;
}

public sealed class AuthLoginResult
{
    public bool RequiresTwoFactor { get; set; }
    public string? ChallengeToken { get; set; }
    public string? MaskedDestination { get; set; }
    public string? DevOtpPreview { get; set; }
    public TokenPairDto? Tokens { get; set; }
    public AuthenticatedUserDto? User { get; set; }
}

public sealed class TokenPairDto
{
    public string AccessToken { get; set; } = string.Empty;
    public string RefreshToken { get; set; } = string.Empty;
    public DateTime ExpiresAtUtc { get; set; }
    public Guid TokenFamilyId { get; set; }
}

public sealed class RoleSummaryDto
{
    public int RoleId { get; set; }
    public string RoleCode { get; set; } = string.Empty;
    public string RoleName { get; set; } = string.Empty;
}

public sealed class PermissionSummaryDto
{
    public int PermissionId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Module { get; set; } = string.Empty;
}

public sealed class LinkedWardDto
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public byte CurrentSemesterNo { get; set; }
    public bool IsPrimary { get; set; }
}

public sealed class AuthenticatedUserDto
{
    public int UserId { get; set; }
    public int TenantId { get; set; } = 1;
    public string? TenantSlug { get; set; }
    public bool IsPlatformAdmin { get; set; }
    public string UserName { get; set; } = string.Empty;
    public string? Email { get; set; }
    public string DisplayName { get; set; } = string.Empty;
    public bool MustChangePassword { get; set; }
    public bool TwoFactorEnabled { get; set; }
    public bool IsActive { get; set; }
    public Guid SecurityStamp { get; set; }
    public string? LinkedEntityType { get; set; }
    public int? LinkedEntityId { get; set; }
    public DateTime? LastLoginOn { get; set; }
    public List<RoleSummaryDto> Roles { get; set; } = [];
    public List<string> Permissions { get; set; } = [];
    public List<string> EnabledModules { get; set; } = [];
    public List<LinkedWardDto> Wards { get; set; } = [];
}

public sealed class UserListItemDto
{
    public int UserId { get; set; }
    public string UserName { get; set; } = string.Empty;
    public string? Email { get; set; }
    public string? FullName { get; set; }
    public string? IssuedTempPassword { get; set; }
    public bool IsActive { get; set; }
    public bool TwoFactorEnabled { get; set; }
    public bool MustChangePassword { get; set; }
    public int FailedAttempts { get; set; }
    public DateTime? LockoutUntil { get; set; }
    public string? LinkedEntityType { get; set; }
    public int? LinkedEntityId { get; set; }
    public DateTime? LastLoginOn { get; set; }
    public string RolesSummary { get; set; } = string.Empty;
    public byte[]? RowVersion { get; set; }
}

public sealed class UserSearchFilter : Core.PagedRequest
{
    public int? RoleId { get; set; }
    public string? RoleCode { get; set; }
    public bool? IsActive { get; set; }
    public bool? IsLocked { get; set; }
}

public sealed class UserUpsertRequest
{
    public int? UserId { get; set; }
    public string UserName { get; set; } = string.Empty;
    public string? Email { get; set; }
    public string? TemporaryPassword { get; set; }
    public bool TwoFactorEnabled { get; set; }
    public string? LinkedEntityType { get; set; }
    public int? LinkedEntityId { get; set; }
    public List<int> RoleIds { get; set; } = [];
    public byte[]? RowVersion { get; set; }
}

public sealed class UserAdminActionRequest
{
    public string Action { get; set; } = string.Empty; // Activate | Deactivate | Unlock | ForceReset | ResetTempPassword
    public string? NewTemporaryPassword { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class ActiveSessionDto
{
    public long RefreshTokenId { get; set; }
    public Guid TokenFamilyId { get; set; }
    public string? CreatedByIp { get; set; }
    public DateTime IssuedOn { get; set; }
    public DateTime ExpiresOn { get; set; }
}

public sealed class LoginHistoryItemDto
{
    public long LoginAuditId { get; set; }
    public string UserNameTried { get; set; } = string.Empty;
    public bool Success { get; set; }
    public string? FailureReason { get; set; }
    public string? IpAddress { get; set; }
    public string? UserAgent { get; set; }
    public DateTime AttemptedOn { get; set; }
}

public sealed class RoleMatrixDto
{
    public List<Roles> Roles { get; set; } = [];
    public List<Permissions> Permissions { get; set; } = [];
    public Dictionary<int, List<int>> RolePermissionMap { get; set; } = [];
}

public sealed class UpdateRolePermissionsRequest
{
    public List<int> PermissionIds { get; set; } = [];
}
