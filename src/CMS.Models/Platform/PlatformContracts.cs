using CMS.Models.Auth;

namespace CMS.Models.Platform;

public sealed class PlatformLoginRequest
{
    public string UserName { get; set; } = string.Empty;
    public string Password { get; set; } = string.Empty;
}

public sealed class PlatformAuthenticatedUserDto
{
    public int PlatformUserId { get; set; }
    public string UserName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string RoleCode { get; set; } = "PSA";
}

public sealed class PlatformAuthResult
{
    public TokenPairDto Tokens { get; set; } = new();
    public PlatformAuthenticatedUserDto User { get; set; } = new();
}

public sealed class PlanUpsertRequest
{
    public int? PlanId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public decimal MonthlyPriceInr { get; set; }
    public decimal AnnualPriceInr { get; set; }
    public int MaxStudents { get; set; }
    public int MaxStaff { get; set; }
    public int MaxStorageMb { get; set; }
    public string EnabledModulesJson { get; set; } = "[]";
    public bool IsPublic { get; set; } = true;
    public byte[]? RowVersion { get; set; }
}

public sealed class OnboardingSubmitRequest
{
    public string CollegeName { get; set; } = string.Empty;
    public string DesiredSlug { get; set; } = string.Empty;
    public string DesiredCollegeCode { get; set; } = string.Empty;
    public string OfficialEmail { get; set; } = string.Empty;
    public string ContactName { get; set; } = string.Empty;
    public string ContactPhone { get; set; } = string.Empty;
    public string Address { get; set; } = string.Empty;
    public int PlanId { get; set; }
    public string BillingCycle { get; set; } = "Annual";
    public string? PaymentReference { get; set; }
    public string? PaymentProofPath { get; set; }
}

public sealed class OnboardingSubmitResult
{
    public long OnboardingRequestId { get; set; }
    public string RequestNo { get; set; } = string.Empty;
}

public sealed class OnboardingApproveRequest
{
    public string AdminUserName { get; set; } = string.Empty;
    public string AdminEmail { get; set; } = string.Empty;
    public string AdminTempPassword { get; set; } = string.Empty;
    public string? ReviewRemarks { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class OnboardingApproveResult
{
    public long OnboardingRequestId { get; set; }
    public int ProvisionedTenantId { get; set; }
    public string AdminUserName { get; set; } = string.Empty;
    public string? ReviewRemarks { get; set; }
}

public sealed class OnboardingRejectRequest
{
    public string ReviewRemarks { get; set; } = string.Empty;
    public byte[]? RowVersion { get; set; }
}

public sealed class OnboardingVerifyRequest
{
    public string? ReviewRemarks { get; set; }
    public string? WebBaseUrl { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class OnboardingVerifyResult
{
    public long OnboardingRequestId { get; set; }
    public string Status { get; set; } = "PaymentPending";
    public string StripeSessionId { get; set; } = string.Empty;
    public string PaymentCheckoutUrl { get; set; } = string.Empty;
}

public sealed class OnboardingStripeCompleteRequest
{
    public string SessionId { get; set; } = string.Empty;
}

public sealed class OnboardingPaymentReceiptDto
{
    public long OnboardingRequestId { get; set; }
    public int ProvisionedTenantId { get; set; }
    public string CollegeName { get; set; } = string.Empty;
    public string Slug { get; set; } = string.Empty;
    public string CollegeCode { get; set; } = string.Empty;
    public string PlanName { get; set; } = string.Empty;
    public string BillingCycle { get; set; } = string.Empty;
    public decimal AmountInr { get; set; }
    public string InvoiceNo { get; set; } = string.Empty;
    public string PaymentRef { get; set; } = string.Empty;
    public DateTime PaidOnUtc { get; set; }
    public string AdminUserName { get; set; } = string.Empty;
    public string? TempPassword { get; set; }
    public string PortalUrl { get; set; } = string.Empty;
    public bool AlreadyProvisioned { get; set; }
}

public sealed class TenantUpdateStatusRequest
{
    public string? NewStatus { get; set; }
    public int? NewPlanId { get; set; }
    public DateTime? SubscriptionEndsOn { get; set; }
    public string? Reason { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class PlanDistributionDto
{
    public int PlanId { get; set; }
    public string PlanCode { get; set; } = string.Empty;
    public string PlanName { get; set; } = string.Empty;
    public int TenantCount { get; set; }
}

public sealed class PlatformAuditActivityDto
{
    public long AuditId { get; set; }
    public int TenantId { get; set; }
    public string CollegeName { get; set; } = string.Empty;
    public string Slug { get; set; } = string.Empty;
    public string Entity { get; set; } = string.Empty;
    public string EntityId { get; set; } = string.Empty;
    public string Action { get; set; } = string.Empty;
    public string CreatedBy { get; set; } = string.Empty;
    public DateTime Timestamp { get; set; }
}

public sealed class PlatformDashboardDto
{
    public int ActiveColleges { get; set; }
    public int SuspendedColleges { get; set; }
    public int PendingOnboardingApprovals { get; set; }
    public decimal TotalPlatformRevenueInr { get; set; }
    public int TotalStudentsAcrossColleges { get; set; }
    public int TotalStaffAcrossColleges { get; set; }
    public List<PlanDistributionDto> TenantsByPlan { get; set; } = [];
    public List<PlatformAuditActivityDto> RecentActivity { get; set; } = [];
}

public sealed class TenantPlanUsageDto
{
    public int TenantId { get; set; }
    public string Slug { get; set; } = string.Empty;
    public string CollegeCode { get; set; } = string.Empty;
    public string CollegeName { get; set; } = string.Empty;
    public string TenantStatus { get; set; } = string.Empty;
    public int PlanId { get; set; }
    public string PlanCode { get; set; } = string.Empty;
    public string PlanName { get; set; } = string.Empty;
    public DateTime SubscriptionStartsOn { get; set; }
    public DateTime SubscriptionEndsOn { get; set; }
    public List<string> EnabledModules { get; set; } = [];
    public int ActiveStudents { get; set; }
    public int MaxStudents { get; set; }
    public int ActiveStaff { get; set; }
    public int MaxStaff { get; set; }
    public long UsedStorageBytes { get; set; }
    public int MaxStorageMb { get; set; }
}
