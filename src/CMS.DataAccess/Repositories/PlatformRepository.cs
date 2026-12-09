using System.Data;
using CMS.DataAccess.Core;
using CMS.Models.Core;
using CMS.Models.Platform;
using Microsoft.Data.SqlClient;

namespace CMS.DataAccess.Repositories;

public interface IPlatformRepository
{
    Task<PlatformUserDto?> ValidatePlatformLoginAsync(string userName, CancellationToken ct = default);
    Task RecordPlatformLoginAttemptAsync(int? platformUserId, bool success, int maxFailedAttempts = 5, int lockoutMinutes = 15, CancellationToken ct = default);
    Task<List<SubscriptionPlanDto>> ListPlansAsync(bool publicOnly, CancellationToken ct = default);
    Task<SubscriptionPlanDto?> GetPlanByIdAsync(int planId, CancellationToken ct = default);
    Task<SubscriptionPlanDto> UpsertPlanAsync(PlanUpsertRequest request, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeletePlanAsync(int planId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<OnboardingSubmitResult> SubmitOnboardingAsync(OnboardingSubmitRequest request, Guid? correlationId, CancellationToken ct = default);
    Task<PagedResult<OnboardingRequestDto>> QueryOnboardingAsync(string? status, string? search, int pageNo, int pageSize, CancellationToken ct = default);
    Task<OnboardingRequestDto?> GetOnboardingByNoAsync(string requestNo, CancellationToken ct = default);
    Task<OnboardingRequestDto?> LookupOnboardingAsync(string collegeName, string collegeCode, CancellationToken ct = default);
    Task<OnboardingRequestDto?> GetOnboardingByIdAsync(long onboardingRequestId, CancellationToken ct = default);
    Task VerifyOnboardingForPaymentAsync(long onboardingRequestId, string stripeSessionId, string checkoutUrl, string? reviewRemarks, byte[]? rowVersion, int platformUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<(int TenantId, string InvoiceNo, bool AlreadyProvisioned)> CompletePaymentAndProvisionAsync(long onboardingRequestId, string stripeSessionId, string paymentRef, string adminUserName, string adminEmail, string adminPasswordHash, Guid? correlationId, CancellationToken ct = default);
    Task<(int TenantId, string InvoiceNo, bool AlreadyProvisioned)> CompletePaymentAndProvisionAsync(long onboardingRequestId, string stripeSessionId, string paymentRef, string adminUserName, string adminEmail, string adminPasswordHash, string? adminTempPassword, Guid? correlationId, CancellationToken ct = default) =>
        CompletePaymentAndProvisionAsync(onboardingRequestId, stripeSessionId, paymentRef, adminUserName, adminEmail, adminPasswordHash, correlationId, ct);
    Task<int> ApproveAndProvisionOnboardingAsync(long onboardingRequestId, OnboardingApproveRequest request, string adminPasswordHash, int platformUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task RejectOnboardingAsync(long onboardingRequestId, OnboardingRejectRequest request, int platformUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<PagedResult<TenantSummaryDto>> ListTenantsAsync(string? search, string? status, int? planId, int pageNo, int pageSize, CancellationToken ct = default);
    Task UpdateTenantStatusAsync(int tenantId, TenantUpdateStatusRequest request, int platformUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<TenantResolutionDto?> ResolveTenantAsync(string? slug, string? collegeCode, int? tenantId, CancellationToken ct = default);
    Task<TenantPlanUsageDto?> GetTenantUsageAsync(int tenantId, CancellationToken ct = default);
    Task<List<(long PaymentId, int TenantId, string GatewayOrderId, decimal TotalAmount)>> ListPendingPaymentsForReconcileAsync(int maxRows = 20, CancellationToken ct = default);
    Task<PlatformDashboardDto> GetDashboardAsync(CancellationToken ct = default);
    Task<(bool LockedByAnotherInstance, int AffectedCount)> RunScheduledMaintenanceAsync(string action, string workerId, CancellationToken ct = default);
}

public sealed class PlatformRepository : IPlatformRepository
{
    private readonly SqlHelper _sql;

    public PlatformRepository(SqlHelper sql) => _sql = sql;

    public async Task<PlatformUserDto?> ValidatePlatformLoginAsync(string userName, CancellationToken ct = default)
    {
        PlatformUserDto? user = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltUserValidateLogin,
            [SqlHelper.Param("@UserName", SqlDbType.NVarChar, userName)],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    user = new PlatformUserDto
                    {
                        PlatformUserId = reader.GetInt32("PlatformUserId"),
                        UserName = reader.GetString("UserName"),
                        Email = reader.GetString("Email"),
                        PasswordHash = reader.GetString("PasswordHash"),
                        RoleCode = reader.GetString("RoleCode"),
                        IsActive = reader.GetBoolean("IsActive"),
                        Active = reader.GetBoolean("active"),
                        TwoFactorEnabled = reader.GetBoolean("TwoFactorEnabled"),
                        FailedAttempts = reader.GetInt32("FailedAttempts"),
                        LockoutUntil = reader.GetNullableDateTime("LockoutUntil"),
                        SecurityStamp = reader.GetGuid("SecurityStamp"),
                        LastLoginOn = reader.GetNullableDateTime("LastLoginOn"),
                        RowVersion = reader.GetNullableBytes("rowVersion")
                    };
                }
            },
            ct);

        return user;
    }

    public Task RecordPlatformLoginAttemptAsync(
        int? platformUserId,
        bool success,
        int maxFailedAttempts = 5,
        int lockoutMinutes = 15,
        CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.PltUserRecordLoginAttempt,
            [
                SqlHelper.Param("@PlatformUserId", SqlDbType.Int, platformUserId),
                SqlHelper.Param("@Success", SqlDbType.Bit, success),
                SqlHelper.Param("@MaxFailedAttempts", SqlDbType.Int, maxFailedAttempts),
                SqlHelper.Param("@LockoutMinutes", SqlDbType.Int, lockoutMinutes)
            ],
            ct);

    public async Task<List<SubscriptionPlanDto>> ListPlansAsync(bool publicOnly, CancellationToken ct = default)
    {
        var plans = new List<SubscriptionPlanDto>();

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltPlanCrud,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@PublicOnly", SqlDbType.Bit, publicOnly)
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                    plans.Add(MapPlan(reader));
            },
            ct);

        return plans;
    }

    public async Task<SubscriptionPlanDto?> GetPlanByIdAsync(int planId, CancellationToken ct = default)
    {
        SubscriptionPlanDto? plan = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltPlanCrud,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetById"),
                SqlHelper.Param("@PlanId", SqlDbType.Int, planId)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                    plan = MapPlan(reader);
            },
            ct);

        return plan;
    }

    public async Task<SubscriptionPlanDto> UpsertPlanAsync(
        PlanUpsertRequest request,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        SubscriptionPlanDto? saved = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltPlanCrud,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Upsert"),
                SqlHelper.Param("@PlanId", SqlDbType.Int, request.PlanId),
                SqlHelper.Param("@Code", SqlDbType.NVarChar, request.Code),
                SqlHelper.Param("@Name", SqlDbType.NVarChar, request.Name),
                SqlHelper.Param("@Description", SqlDbType.NVarChar, request.Description),
                SqlHelper.Param("@MonthlyPriceInr", SqlDbType.Decimal, request.MonthlyPriceInr),
                SqlHelper.Param("@AnnualPriceInr", SqlDbType.Decimal, request.AnnualPriceInr),
                SqlHelper.Param("@MaxStudents", SqlDbType.Int, request.MaxStudents),
                SqlHelper.Param("@MaxStaff", SqlDbType.Int, request.MaxStaff),
                SqlHelper.Param("@MaxStorageMb", SqlDbType.Int, request.MaxStorageMb),
                SqlHelper.Param("@EnabledModulesJson", SqlDbType.NVarChar, request.EnabledModulesJson),
                SqlHelper.Param("@IsPublic", SqlDbType.Bit, request.IsPublic),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                    saved = MapPlan(reader);
            },
            ct);

        return saved ?? throw new InvalidOperationException("Plan upsert did not return saved record.");
    }

    public Task DeletePlanAsync(int planId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.PltPlanCrud,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Delete"),
                SqlHelper.Param("@PlanId", SqlDbType.Int, planId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<OnboardingSubmitResult> SubmitOnboardingAsync(
        OnboardingSubmitRequest request,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@OnboardingRequestId", SqlDbType.BigInt);
        var outReqNo = SqlHelper.OutputParam("@RequestNo", SqlDbType.NVarChar, 30);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.PltOnboardingSubmit,
            [
                SqlHelper.Param("@CollegeName", SqlDbType.NVarChar, request.CollegeName),
                SqlHelper.Param("@DesiredSlug", SqlDbType.NVarChar, request.DesiredSlug),
                SqlHelper.Param("@DesiredCollegeCode", SqlDbType.NVarChar, request.DesiredCollegeCode),
                SqlHelper.Param("@OfficialEmail", SqlDbType.NVarChar, request.OfficialEmail),
                SqlHelper.Param("@ContactName", SqlDbType.NVarChar, request.ContactName),
                SqlHelper.Param("@ContactPhone", SqlDbType.NVarChar, request.ContactPhone),
                SqlHelper.Param("@Address", SqlDbType.NVarChar, request.Address),
                SqlHelper.Param("@PlanId", SqlDbType.Int, request.PlanId),
                SqlHelper.Param("@BillingCycle", SqlDbType.VarChar, request.BillingCycle),
                SqlHelper.Param("@PaymentReference", SqlDbType.NVarChar, request.PaymentReference),
                SqlHelper.Param("@PaymentProofPath", SqlDbType.NVarChar, request.PaymentProofPath),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outId,
                outReqNo
            ],
            ct);

        return new OnboardingSubmitResult
        {
            OnboardingRequestId = outId.Value is null or DBNull ? 0 : (long)outId.Value,
            RequestNo = outReqNo.Value is null or DBNull ? string.Empty : (string)outReqNo.Value
        };
    }

    public async Task<PagedResult<OnboardingRequestDto>> QueryOnboardingAsync(
        string? status,
        string? search,
        int pageNo,
        int pageSize,
        CancellationToken ct = default)
    {
        var items = new List<OnboardingRequestDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltOnboardingQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@Status", SqlDbType.VarChar, status),
                SqlHelper.Param("@Search", SqlDbType.NVarChar, search),
                SqlHelper.Param("@PageNo", SqlDbType.Int, pageNo),
                SqlHelper.Param("@PageSize", SqlDbType.Int, pageSize),
                total
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                    items.Add(MapOnboardingRequest(reader));
            },
            ct);

        return new PagedResult<OnboardingRequestDto>
        {
            Items = items,
            Page = pageNo,
            PageSize = pageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<OnboardingRequestDto?> GetOnboardingByNoAsync(string requestNo, CancellationToken ct = default)
    {
        OnboardingRequestDto? item = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltOnboardingQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetByNo"),
                SqlHelper.Param("@RequestNo", SqlDbType.NVarChar, requestNo)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                    item = MapOnboardingRequest(reader);
            },
            ct);

        return item;
    }

    public async Task<OnboardingRequestDto?> LookupOnboardingAsync(string collegeName, string collegeCode, CancellationToken ct = default)
    {
        OnboardingRequestDto? item = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltOnboardingQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Lookup"),
                SqlHelper.Param("@CollegeName", SqlDbType.NVarChar, collegeName),
                SqlHelper.Param("@CollegeCode", SqlDbType.NVarChar, collegeCode)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                    item = MapOnboardingRequest(reader);
            },
            ct);

        return item;
    }

    public async Task<OnboardingRequestDto?> GetOnboardingByIdAsync(long onboardingRequestId, CancellationToken ct = default)
    {
        OnboardingRequestDto? item = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltOnboardingQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetById"),
                SqlHelper.Param("@OnboardingRequestId", SqlDbType.BigInt, onboardingRequestId)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                    item = MapOnboardingRequest(reader);
            },
            ct);

        return item;
    }

    public Task VerifyOnboardingForPaymentAsync(
        long onboardingRequestId,
        string stripeSessionId,
        string checkoutUrl,
        string? reviewRemarks,
        byte[]? rowVersion,
        int platformUserId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.PltOnboardingVerifyForPayment,
            [
                SqlHelper.Param("@OnboardingRequestId", SqlDbType.BigInt, onboardingRequestId),
                SqlHelper.Param("@StripeSessionId", SqlDbType.NVarChar, stripeSessionId),
                SqlHelper.Param("@PaymentCheckoutUrl", SqlDbType.NVarChar, checkoutUrl),
                SqlHelper.Param("@ReviewRemarks", SqlDbType.NVarChar, reviewRemarks),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, rowVersion),
                SqlHelper.Param("@PlatformUserId", SqlDbType.Int, platformUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public Task<(int TenantId, string InvoiceNo, bool AlreadyProvisioned)> CompletePaymentAndProvisionAsync(
        long onboardingRequestId,
        string stripeSessionId,
        string paymentRef,
        string adminUserName,
        string adminEmail,
        string adminPasswordHash,
        Guid? correlationId,
        CancellationToken ct = default) =>
        CompletePaymentAndProvisionAsync(onboardingRequestId, stripeSessionId, paymentRef, adminUserName, adminEmail, adminPasswordHash, null, correlationId, ct);

    public async Task<(int TenantId, string InvoiceNo, bool AlreadyProvisioned)> CompletePaymentAndProvisionAsync(
        long onboardingRequestId,
        string stripeSessionId,
        string paymentRef,
        string adminUserName,
        string adminEmail,
        string adminPasswordHash,
        string? adminTempPassword,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        var outTenantId = SqlHelper.OutputParam("@ProvisionedTenantId", SqlDbType.Int);
        var outInvoiceNo = SqlHelper.OutputParam("@InvoiceNo", SqlDbType.NVarChar, 40);
        var outAlready = SqlHelper.OutputParam("@AlreadyProvisioned", SqlDbType.Bit);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.PltOnboardingCompletePaymentAndProvision,
            [
                SqlHelper.Param("@OnboardingRequestId", SqlDbType.BigInt, onboardingRequestId),
                SqlHelper.Param("@StripeSessionId", SqlDbType.NVarChar, stripeSessionId),
                SqlHelper.Param("@PaymentRef", SqlDbType.NVarChar, paymentRef),
                SqlHelper.Param("@AdminUserName", SqlDbType.NVarChar, adminUserName),
                SqlHelper.Param("@AdminEmail", SqlDbType.NVarChar, adminEmail),
                SqlHelper.Param("@AdminPasswordHash", SqlDbType.NVarChar, adminPasswordHash),
                SqlHelper.Param("@AdminTempPassword", SqlDbType.NVarChar, adminTempPassword),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outTenantId,
                outInvoiceNo,
                outAlready
            ],
            ct);

        return (
            outTenantId.Value is null or DBNull ? 0 : (int)outTenantId.Value,
            outInvoiceNo.Value is null or DBNull ? string.Empty : (string)outInvoiceNo.Value,
            outAlready.Value is bool b && b
        );
    }

    public async Task<int> ApproveAndProvisionOnboardingAsync(
        long onboardingRequestId,
        OnboardingApproveRequest request,
        string adminPasswordHash,
        int platformUserId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        var outTenantId = SqlHelper.OutputParam("@ProvisionedTenantId", SqlDbType.Int);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.PltOnboardingApproveAndProvision,
            [
                SqlHelper.Param("@OnboardingRequestId", SqlDbType.BigInt, onboardingRequestId),
                SqlHelper.Param("@AdminUserName", SqlDbType.NVarChar, request.AdminUserName),
                SqlHelper.Param("@AdminEmail", SqlDbType.NVarChar, request.AdminEmail),
                SqlHelper.Param("@AdminPasswordHash", SqlDbType.NVarChar, adminPasswordHash),
                SqlHelper.Param("@AdminTempPassword", SqlDbType.NVarChar, request.AdminTempPassword),
                SqlHelper.Param("@ReviewRemarks", SqlDbType.NVarChar, request.ReviewRemarks),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@PlatformUserId", SqlDbType.Int, platformUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outTenantId
            ],
            ct);

        return outTenantId.Value is null or DBNull ? 0 : (int)outTenantId.Value;
    }

    public Task RejectOnboardingAsync(
        long onboardingRequestId,
        OnboardingRejectRequest request,
        int platformUserId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.PltOnboardingReject,
            [
                SqlHelper.Param("@OnboardingRequestId", SqlDbType.BigInt, onboardingRequestId),
                SqlHelper.Param("@ReviewRemarks", SqlDbType.NVarChar, request.ReviewRemarks),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@PlatformUserId", SqlDbType.Int, platformUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<PagedResult<TenantSummaryDto>> ListTenantsAsync(
        string? search,
        string? status,
        int? planId,
        int pageNo,
        int pageSize,
        CancellationToken ct = default)
    {
        var items = new List<TenantSummaryDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltTenantListAndActivity,
            [
                SqlHelper.Param("@Search", SqlDbType.NVarChar, search),
                SqlHelper.Param("@Status", SqlDbType.VarChar, status),
                SqlHelper.Param("@PlanId", SqlDbType.Int, planId),
                SqlHelper.Param("@PageNo", SqlDbType.Int, pageNo),
                SqlHelper.Param("@PageSize", SqlDbType.Int, pageSize),
                total
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    items.Add(new TenantSummaryDto
                    {
                        TenantId = reader.GetInt32("TenantId"),
                        Slug = reader.GetString("Slug"),
                        CollegeCode = reader.GetString("CollegeCode"),
                        Name = reader.GetString("Name"),
                        Status = reader.GetString("Status"),
                        PlanId = reader.GetInt32("PlanId"),
                        PlanCode = reader.GetString("PlanCode"),
                        PlanName = reader.GetString("PlanName"),
                        MaxStudents = reader.GetInt32("MaxStudents"),
                        MaxStaff = reader.GetInt32("MaxStaff"),
                        SubscriptionStartsOn = reader.GetDateTime("SubscriptionStartsOn"),
                        SubscriptionEndsOn = reader.GetDateTime("SubscriptionEndsOn"),
                        ActiveStudents = reader.GetInt32("ActiveStudents"),
                        ActiveStaff = reader.GetInt32("ActiveStaff"),
                        ActiveUsers = reader.GetInt32("ActiveUsers"),
                        CollegeFeeCollectedInr = reader.GetDecimal("CollegeFeeCollectedInr"),
                        LastUserActivityUtc = reader.GetNullableDateTime("LastUserActivityUtc"),
                        AdminUserName = reader.HasColumn("AdminUserName") ? reader.GetNullableString("AdminUserName") : null,
                        AdminTempPassword = reader.HasColumn("AdminTempPassword") ? reader.GetNullableString("AdminTempPassword") : null,
                        AdminMustChangePassword = reader.HasColumn("AdminMustChangePassword") && reader.GetBoolean("AdminMustChangePassword"),
                        CreatedAt = reader.GetDateTime("createdAt"),
                        RowVersion = reader.GetNullableBytes("rowVersion")
                    });
                }
            },
            ct);

        return new PagedResult<TenantSummaryDto>
        {
            Items = items,
            Page = pageNo,
            PageSize = pageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public Task UpdateTenantStatusAsync(
        int tenantId,
        TenantUpdateStatusRequest request,
        int platformUserId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.PltTenantUpdateStatus,
            [
                SqlHelper.Param("@TenantId", SqlDbType.Int, tenantId),
                SqlHelper.Param("@NewStatus", SqlDbType.VarChar, request.NewStatus),
                SqlHelper.Param("@NewPlanId", SqlDbType.Int, request.NewPlanId),
                SqlHelper.Param("@SubscriptionEndsOn", SqlDbType.Date, request.SubscriptionEndsOn),
                SqlHelper.Param("@Reason", SqlDbType.NVarChar, request.Reason),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@PlatformUserId", SqlDbType.Int, platformUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<TenantResolutionDto?> ResolveTenantAsync(
        string? slug,
        string? collegeCode,
        int? tenantId,
        CancellationToken ct = default)
    {
        TenantResolutionDto? tenant = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltTenantResolve,
            [
                SqlHelper.Param("@Slug", SqlDbType.NVarChar, slug),
                SqlHelper.Param("@CollegeCode", SqlDbType.NVarChar, collegeCode),
                SqlHelper.Param("@TenantId", SqlDbType.Int, tenantId)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    tenant = new TenantResolutionDto
                    {
                        TenantId = reader.GetInt32("TenantId"),
                        Slug = reader.GetString("Slug"),
                        CollegeCode = reader.GetString("CollegeCode"),
                        Name = reader.GetString("Name"),
                        Status = reader.GetString("Status"),
                        PlanId = reader.GetInt32("PlanId"),
                        PlanCode = reader.GetString("PlanCode"),
                        MaxStudents = reader.GetInt32("MaxStudents"),
                        MaxStaff = reader.GetInt32("MaxStaff"),
                        MaxStorageMb = reader.GetInt32("MaxStorageMb"),
                        EnabledModulesJson = reader.GetString("EnabledModulesJson"),
                        SubscriptionStartsOn = reader.GetDateTime("SubscriptionStartsOn"),
                        SubscriptionEndsOn = reader.GetDateTime("SubscriptionEndsOn")
                    };
                }
            },
            ct);

        return tenant;
    }

    public async Task<PlatformDashboardDto> GetDashboardAsync(CancellationToken ct = default)
    {
        var dashboard = new PlatformDashboardDto();

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltDashboardOverview,
            null,
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    dashboard.ActiveColleges = reader.GetInt32("ActiveColleges");
                    dashboard.SuspendedColleges = reader.GetInt32("SuspendedColleges");
                    dashboard.PendingOnboardingApprovals = reader.GetInt32("PendingOnboardingApprovals");
                    dashboard.TotalPlatformRevenueInr = reader.GetDecimal("TotalPlatformRevenueInr");
                    dashboard.TotalStudentsAcrossColleges = reader.GetInt32("TotalStudentsAcrossColleges");
                    dashboard.TotalStaffAcrossColleges = reader.GetInt32("TotalStaffAcrossColleges");
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dashboard.TenantsByPlan.Add(new PlanDistributionDto
                        {
                            PlanId = reader.GetInt32("PlanId"),
                            PlanCode = reader.GetString("PlanCode"),
                            PlanName = reader.GetString("PlanName"),
                            TenantCount = reader.GetInt32("TenantCount")
                        });
                    }
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dashboard.RecentActivity.Add(new PlatformAuditActivityDto
                        {
                            AuditId = reader.GetInt64("AuditId"),
                            TenantId = reader.GetInt32("TenantId"),
                            CollegeName = reader.GetString("CollegeName"),
                            Slug = reader.GetString("Slug"),
                            Entity = reader.GetString("Entity"),
                            EntityId = reader.GetString("EntityId"),
                            Action = reader.GetString("Action"),
                            CreatedBy = reader.GetString("createdBy"),
                            Timestamp = reader.GetDateTime("Timestamp")
                        });
                    }
                }
            },
            ct);

        return dashboard;
    }

    private static SubscriptionPlanDto MapPlan(SqlDataReader reader) => new()
    {
        PlanId = reader.GetInt32("PlanId"),
        Code = reader.GetString("Code"),
        Name = reader.GetString("Name"),
        Description = reader.GetNullableString("Description"),
        MonthlyPriceInr = reader.GetDecimal("MonthlyPriceInr"),
        AnnualPriceInr = reader.GetDecimal("AnnualPriceInr"),
        MaxStudents = reader.GetInt32("MaxStudents"),
        MaxStaff = reader.GetInt32("MaxStaff"),
        MaxStorageMb = reader.GetInt32("MaxStorageMb"),
        EnabledModulesJson = reader.GetString("EnabledModulesJson"),
        IsPublic = reader.GetBoolean("IsPublic"),
        Active = reader.GetBoolean("active"),
        CreatedAt = reader.GetDateTime("createdAt"),
        RowVersion = reader.GetNullableBytes("rowVersion")
    };

    private static OnboardingRequestDto MapOnboardingRequest(SqlDataReader reader) => new()
    {
        OnboardingRequestId = reader.GetInt64("OnboardingRequestId"),
        RequestNo = reader.GetString("RequestNo"),
        CollegeName = reader.GetString("CollegeName"),
        DesiredSlug = reader.GetString("DesiredSlug"),
        DesiredCollegeCode = reader.GetString("DesiredCollegeCode"),
        OfficialEmail = reader.GetString("OfficialEmail"),
        ContactName = reader.GetString("ContactName"),
        ContactPhone = reader.GetString("ContactPhone"),
        Address = reader.HasColumn("Address") ? reader.GetNullableString("Address") : null,
        PlanId = reader.GetInt32("PlanId"),
        PlanCode = reader.GetString("PlanCode"),
        PlanName = reader.GetString("PlanName"),
        BillingCycle = reader.GetString("BillingCycle"),
        QuotedAmountInr = reader.GetDecimal("QuotedAmountInr"),
        PaymentReference = reader.GetNullableString("PaymentReference"),
        PaymentProofPath = reader.HasColumn("PaymentProofPath") ? reader.GetNullableString("PaymentProofPath") : null,
        StripeSessionId = reader.HasColumn("StripeSessionId") ? reader.GetNullableString("StripeSessionId") : null,
        PaymentCheckoutUrl = reader.HasColumn("PaymentCheckoutUrl") ? reader.GetNullableString("PaymentCheckoutUrl") : null,
        PaidOn = reader.HasColumn("PaidOn") ? reader.GetNullableDateTime("PaidOn") : null,
        Status = reader.GetString("Status"),
        ReviewedByPlatformUserId = reader.HasColumn("ReviewedByPlatformUserId") ? reader.GetNullableInt32("ReviewedByPlatformUserId") : null,
        ReviewedOn = reader.GetNullableDateTime("ReviewedOn"),
        ReviewRemarks = reader.HasColumn("ReviewRemarks") ? reader.GetNullableString("ReviewRemarks") : null,
        ProvisionedTenantId = reader.GetNullableInt32("ProvisionedTenantId"),
        ProvisionedSlug = reader.HasColumn("ProvisionedSlug") ? reader.GetNullableString("ProvisionedSlug") : null,
        AdminUserName = reader.HasColumn("AdminUserName") ? reader.GetNullableString("AdminUserName") : null,
        AdminTempPassword = reader.HasColumn("AdminTempPassword") ? reader.GetNullableString("AdminTempPassword") : null,
        CreatedAt = reader.GetDateTime("createdAt"),
        RowVersion = reader.GetNullableBytes("rowVersion")
    };

    public async Task<(bool LockedByAnotherInstance, int AffectedCount)> RunScheduledMaintenanceAsync(
        string action, string workerId, CancellationToken ct = default)
    {
        var locked = false;
        var affected = 0;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltWorkerRunScheduledJob,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, action),
                SqlHelper.Param("@WorkerId", SqlDbType.NVarChar, workerId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    locked = r.GetBoolean("LockedByAnotherInstance");
                    affected = r.GetInt32("AffectedCount");
                }
            },
            ct);

        return (locked, affected);
    }

    public async Task<TenantPlanUsageDto?> GetTenantUsageAsync(int tenantId, CancellationToken ct = default)
    {
        TenantPlanUsageDto? usage = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltTenantGetUsage,
            [SqlHelper.Param("@TenantId", SqlDbType.Int, tenantId)],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    var modulesJson = r.GetNullableString("EnabledModulesJson");
                    List<string> modules = [];
                    if (!string.IsNullOrWhiteSpace(modulesJson))
                    {
                        try
                        {
                            modules = System.Text.Json.JsonSerializer.Deserialize<List<string>>(modulesJson) ?? [];
                        }
                        catch
                        {
                            modules = [];
                        }
                    }

                    usage = new TenantPlanUsageDto
                    {
                        TenantId = r.GetInt32("TenantId"),
                        Slug = r.GetString("Slug"),
                        CollegeCode = r.GetString("CollegeCode"),
                        CollegeName = r.GetString("CollegeName"),
                        TenantStatus = r.GetString("TenantStatus"),
                        PlanId = r.GetInt32("PlanId"),
                        PlanCode = r.GetString("PlanCode"),
                        PlanName = r.GetString("PlanName"),
                        SubscriptionStartsOn = r.GetDateTime("SubscriptionStartsOn"),
                        SubscriptionEndsOn = r.GetDateTime("SubscriptionEndsOn"),
                        EnabledModules = modules,
                        ActiveStudents = r.GetInt32("ActiveStudents"),
                        MaxStudents = r.GetInt32("MaxStudents"),
                        ActiveStaff = r.GetInt32("ActiveStaff"),
                        MaxStaff = r.GetInt32("MaxStaff"),
                        MaxStorageMb = r.GetInt32("MaxStorageMb")
                    };
                }
            },
            ct);

        return usage;
    }

    public async Task<List<(long PaymentId, int TenantId, string GatewayOrderId, decimal TotalAmount)>> ListPendingPaymentsForReconcileAsync(
        int maxRows = 20, CancellationToken ct = default)
    {
        var items = new List<(long PaymentId, int TenantId, string GatewayOrderId, decimal TotalAmount)>();

        await _sql.ExecuteReaderAsync(
            StoredProcedures.PltPaymentListPendingForReconcile,
            [SqlHelper.Param("@MaxRows", SqlDbType.Int, maxRows)],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    items.Add((
                        r.GetInt64("PaymentId"),
                        r.GetInt32("TenantId"),
                        r.GetString("GatewayOrderId"),
                        r.GetDecimal("TotalAmount")));
                }
            },
            ct);

        return items;
    }
}
