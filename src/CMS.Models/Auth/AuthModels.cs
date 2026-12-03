using CMS.Models.Core;

namespace CMS.Models.Auth;

public class Users : AuditableDto
{
    public int UserId { get; set; }
    public int TenantId { get; set; } = 1;
    public string UserName { get; set; } = string.Empty;
    public string? Email { get; set; }
    public string PasswordHash { get; set; } = string.Empty;
    public bool MustChangePassword { get; set; }
    public int FailedAttempts { get; set; }
    public DateTime? LockoutUntil { get; set; }
    public bool IsActive { get; set; }
    public bool TwoFactorEnabled { get; set; }
    public Guid SecurityStamp { get; set; }
    public string? LinkedEntityType { get; set; }
    public int? LinkedEntityId { get; set; }
    public DateTime? LastLoginOn { get; set; }
}

public class Roles : AuditableDto
{
    public int RoleId { get; set; }
    public string RoleCode { get; set; } = string.Empty;
    public string RoleName { get; set; } = string.Empty;
    public string? Description { get; set; }
}

public class Permissions : AuditableDto
{
    public int PermissionId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Module { get; set; } = string.Empty;
    public string? Description { get; set; }
}

public class UserRoles : AuditableDto
{
    public int UserId { get; set; }
    public int RoleId { get; set; }
}

public class RolePermissions : AuditableDto
{
    public int RoleId { get; set; }
    public int PermissionId { get; set; }
}

public class RefreshTokens : AuditableDto
{
    public long RefreshTokenId { get; set; }
    public int UserId { get; set; }
    public Guid TokenFamilyId { get; set; }
    public string TokenHash { get; set; } = string.Empty;
    public DateTime ExpiresOn { get; set; }
    public DateTime? RevokedOn { get; set; }
    public string? RevokedReason { get; set; }
    public string? ReplacedByTokenHash { get; set; }
    public string? CreatedByIp { get; set; }
}

public class LoginAudit : AuditableDto
{
    public long LoginAuditId { get; set; }
    public int? UserId { get; set; }
    public string UserNameTried { get; set; } = string.Empty;
    public bool Success { get; set; }
    public string? FailureReason { get; set; }
    public string? IpAddress { get; set; }
    public string? UserAgent { get; set; }
    public DateTime AttemptedOn { get; set; }
}

public class PasswordResetTokens : AuditableDto
{
    public long TokenId { get; set; }
    public int UserId { get; set; }
    public string TokenHash { get; set; } = string.Empty;
    public DateTime ExpiresOn { get; set; }
    public DateTime? UsedOn { get; set; }
}

public class UserOtps : AuditableDto
{
    public long OtpId { get; set; }
    public int UserId { get; set; }
    public string Purpose { get; set; } = string.Empty;
    public string Channel { get; set; } = string.Empty;
    public string OtpHash { get; set; } = string.Empty;
    public string ChallengeTokenHash { get; set; } = string.Empty;
    public byte Attempts { get; set; }
    public byte MaxAttempts { get; set; }
    public byte ResendCount { get; set; }
    public DateTime ExpiresOn { get; set; }
    public DateTime? VerifiedOn { get; set; }
    public string? CreatedByIp { get; set; }
}
