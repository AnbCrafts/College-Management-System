using CMS.Models.Core;

namespace CMS.Models.Platform;

public sealed class PlatformUserDto : AuditableDto
{
    public int PlatformUserId { get; set; }
    public string UserName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string PasswordHash { get; set; } = string.Empty;
    public string RoleCode { get; set; } = "PSA";
    public bool IsActive { get; set; }
    public bool TwoFactorEnabled { get; set; }
    public int FailedAttempts { get; set; }
    public DateTime? LockoutUntil { get; set; }
    public Guid SecurityStamp { get; set; }
    public DateTime? LastLoginOn { get; set; }
}

public sealed class SubscriptionPlanDto
{
    public int PlanId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public decimal MonthlyPriceInr { get; set; }
    public decimal AnnualPriceInr { get; set; }
    public int MaxStudents { get; set; }
    public int MaxStaff { get; set; }
    public int MaxStorageMb { get; set; }
    public string EnabledModulesJson { get; set; } = "[]";
    public bool IsPublic { get; set; }
    public bool Active { get; set; }
    public DateTime CreatedAt { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class TenantResolutionDto
{
    public int TenantId { get; set; }
    public string Slug { get; set; } = string.Empty;
    public string CollegeCode { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int PlanId { get; set; }
    public string PlanCode { get; set; } = string.Empty;
    public int MaxStudents { get; set; }
    public int MaxStaff { get; set; }
    public int MaxStorageMb { get; set; }
    public string EnabledModulesJson { get; set; } = "[]";
    public DateTime SubscriptionStartsOn { get; set; }
    public DateTime SubscriptionEndsOn { get; set; }
}

public sealed class TenantSummaryDto
{
    public int TenantId { get; set; }
    public string Slug { get; set; } = string.Empty;
    public string CollegeCode { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int PlanId { get; set; }
    public string PlanCode { get; set; } = string.Empty;
    public string PlanName { get; set; } = string.Empty;
    public int MaxStudents { get; set; }
    public int MaxStaff { get; set; }
    public DateTime SubscriptionStartsOn { get; set; }
    public DateTime SubscriptionEndsOn { get; set; }
    public int ActiveStudents { get; set; }
    public int ActiveStaff { get; set; }
    public int ActiveUsers { get; set; }
    public decimal CollegeFeeCollectedInr { get; set; }
    public DateTime? LastUserActivityUtc { get; set; }
    public string? AdminUserName { get; set; }
    public string? AdminTempPassword { get; set; }
    public bool AdminMustChangePassword { get; set; }
    public DateTime CreatedAt { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class OnboardingRequestDto
{
    public long OnboardingRequestId { get; set; }
    public string RequestNo { get; set; } = string.Empty;
    public string CollegeName { get; set; } = string.Empty;
    public string DesiredSlug { get; set; } = string.Empty;
    public string DesiredCollegeCode { get; set; } = string.Empty;
    public string OfficialEmail { get; set; } = string.Empty;
    public string ContactName { get; set; } = string.Empty;
    public string ContactPhone { get; set; } = string.Empty;
    public string? Address { get; set; }
    public int PlanId { get; set; }
    public string PlanCode { get; set; } = string.Empty;
    public string PlanName { get; set; } = string.Empty;
    public string BillingCycle { get; set; } = string.Empty;
    public decimal QuotedAmountInr { get; set; }
    public string? PaymentReference { get; set; }
    public string? PaymentProofPath { get; set; }
    public string? StripeSessionId { get; set; }
    public string? PaymentCheckoutUrl { get; set; }
    public DateTime? PaidOn { get; set; }
    public string Status { get; set; } = string.Empty;
    public int? ReviewedByPlatformUserId { get; set; }
    public DateTime? ReviewedOn { get; set; }
    public string? ReviewRemarks { get; set; }
    public int? ProvisionedTenantId { get; set; }
    public string? ProvisionedSlug { get; set; }
    public string? AdminUserName { get; set; }
    public string? AdminTempPassword { get; set; }
    public DateTime CreatedAt { get; set; }
    public byte[]? RowVersion { get; set; }
}
