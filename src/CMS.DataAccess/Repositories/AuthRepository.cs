using System.Data;
using CMS.DataAccess.Core;
using CMS.Models.Auth;
using CMS.Models.Core;
using Microsoft.Data.SqlClient;

namespace CMS.DataAccess.Repositories;

public sealed record LoginValidationRecord(
    Users User,
    List<RoleSummaryDto> Roles,
    List<PermissionSummaryDto> Permissions);

public interface IAuthRepository
{
    Task<LoginValidationRecord?> ValidateLoginAsync(string userName, CancellationToken ct = default);
    Task<LoginValidationRecord?> ValidateLoginAsync(string userName, int? tenantId, CancellationToken ct = default) =>
        ValidateLoginAsync(userName, ct);
    Task RecordLoginAttemptAsync(int? userId, string userNameTried, bool success, string? failureReason, string? ipAddress, string? userAgent, Guid? correlationId, CancellationToken ct = default);
    Task<(bool IsReuseDetected, int? UserId)> RotateRefreshTokenAsync(string? oldTokenHash, string newTokenHash, Guid tokenFamilyId, DateTime expiresOn, string? ipAddress, int? inputUserId, Guid? correlationId, string actingUserName, CancellationToken ct = default);
    Task<long> CreateOtpAsync(int userId, string purpose, string channel, string otpHash, string challengeTokenHash, DateTime expiresOn, string? ipAddress, Guid? correlationId, CancellationToken ct = default);
    Task<(int? UserId, bool IsValid, byte RemainingAttempts, string? FailureCode)> VerifyOtpAsync(string challengeTokenHash, string otpHash, string purpose, Guid? correlationId, CancellationToken ct = default);
    Task<(int? UserId, bool Allowed, byte RemainingResends)> ResendOtpAsync(string challengeTokenHash, string newOtpHash, DateTime newExpiresOn, Guid? correlationId, CancellationToken ct = default);
    Task RevokeSessionAsync(int userId, string? tokenHash, long? refreshTokenId, bool revokeAll, string reason, int requestingUserId, string requestingRole, Guid? correlationId, string actingUserName, CancellationToken ct = default);
    Task<PagedResult<ActiveSessionDto>> ListSessionsAsync(int userId, int requestingUserId, string requestingRole, int pageNo, int pageSize, CancellationToken ct = default);
    Task<PagedResult<LoginHistoryItemDto>> ListLoginHistoryAsync(int userId, int requestingUserId, string requestingRole, int pageNo, int pageSize, CancellationToken ct = default);
    Task<AuthenticatedUserDto?> GetProfileAsync(int userId, CancellationToken ct = default);
    Task<(int? UserId, bool IsSuccess)> PasswordResetOrChangeAsync(string action, int? userId, string? emailOrUserName, string? tokenHash, DateTime? expiresOn, string? newPasswordHash, Guid? correlationId, string actingUserName, CancellationToken ct = default);
    Task<PagedResult<UserListItemDto>> SearchUsersAsync(UserSearchFilter filter, CancellationToken ct = default);
    Task<int> UpsertUserAsync(UserUpsertRequest request, string? passwordHash, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task AdminActionAsync(int targetUserId, string action, string? newTempPasswordHash, byte[]? rowVersion, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task AdminActionAsync(int targetUserId, string action, string? newTempPasswordHash, byte[]? rowVersion, int requestingUserId, string actingUserName, Guid? correlationId, string? tempPasswordPlain, CancellationToken ct = default) =>
        AdminActionAsync(targetUserId, action, newTempPasswordHash, rowVersion, requestingUserId, actingUserName, correlationId, ct);
    Task<RoleMatrixDto> GetRolePermissionMatrixAsync(CancellationToken ct = default);
    Task UpdateRolePermissionsAsync(int roleId, IEnumerable<int> permissionIds, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class AuthRepository : IAuthRepository
{
    private readonly SqlHelper _sql;

    public AuthRepository(SqlHelper sql) => _sql = sql;

    public Task<LoginValidationRecord?> ValidateLoginAsync(string userName, CancellationToken ct = default) =>
        ValidateLoginAsync(userName, null, ct);

    public async Task<LoginValidationRecord?> ValidateLoginAsync(string userName, int? tenantId, CancellationToken ct = default)
    {
        Users? user = null;
        var roles = new List<RoleSummaryDto>();
        var permissions = new List<PermissionSummaryDto>();

        var parameters = new List<SqlParameter>
        {
            SqlHelper.Param("@UserName", SqlDbType.NVarChar, userName)
        };
        if (tenantId.HasValue && tenantId.Value > 0)
            parameters.Add(SqlHelper.Param("@TenantId", SqlDbType.Int, tenantId.Value));

        await _sql.ExecuteReaderAsync(
            StoredProcedures.AuthValidateLogin,
            parameters,
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    user = new Users
                    {
                        UserId = reader.GetInt32("UserId"),
                        TenantId = reader.HasColumn("TenantId") ? reader.GetInt32("TenantId") : 0,
                        UserName = reader.GetString("UserName"),
                        Email = reader.GetNullableString("Email"),
                        PasswordHash = reader.GetString("PasswordHash"),
                        MustChangePassword = reader.GetBoolean("MustChangePassword"),
                        FailedAttempts = reader.GetInt32("FailedAttempts"),
                        LockoutUntil = reader.GetNullableDateTime("LockoutUntil"),
                        IsActive = reader.GetBoolean("IsActive"),
                        Active = reader.GetBoolean("active"),
                        TwoFactorEnabled = reader.GetBoolean("TwoFactorEnabled"),
                        SecurityStamp = reader.GetGuid("SecurityStamp"),
                        LinkedEntityType = reader.GetNullableString("LinkedEntityType"),
                        LinkedEntityId = reader.GetNullableInt32("LinkedEntityId"),
                        LastLoginOn = reader.GetNullableDateTime("LastLoginOn"),
                        RowVersion = reader.GetNullableBytes("rowVersion")
                    };
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        roles.Add(new RoleSummaryDto
                        {
                            RoleId = reader.GetInt32("RoleId"),
                            RoleCode = reader.GetString("RoleCode"),
                            RoleName = reader.GetString("RoleName")
                        });
                    }
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        permissions.Add(new PermissionSummaryDto
                        {
                            PermissionId = reader.GetInt32("PermissionId"),
                            Code = reader.GetString("Code"),
                            Module = reader.GetString("Module")
                        });
                    }
                }
            },
            ct);

        return user is null ? null : new LoginValidationRecord(user, roles, permissions);
    }

    public Task RecordLoginAttemptAsync(
        int? userId, string userNameTried, bool success, string? failureReason,
        string? ipAddress, string? userAgent, Guid? correlationId, CancellationToken ct = default)
    {
        return _sql.ExecuteNonQueryAsync(
            StoredProcedures.AuthRecordLoginAttempt,
            [
                SqlHelper.Param("@UserId", SqlDbType.Int, userId),
                SqlHelper.Param("@UserNameTried", SqlDbType.NVarChar, userNameTried),
                SqlHelper.Param("@Success", SqlDbType.Bit, success),
                SqlHelper.Param("@FailureReason", SqlDbType.VarChar, failureReason),
                SqlHelper.Param("@IpAddress", SqlDbType.NVarChar, ipAddress),
                SqlHelper.Param("@UserAgent", SqlDbType.NVarChar, userAgent),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
    }

    public async Task<(bool IsReuseDetected, int? UserId)> RotateRefreshTokenAsync(
        string? oldTokenHash, string newTokenHash, Guid tokenFamilyId, DateTime expiresOn,
        string? ipAddress, int? inputUserId, Guid? correlationId, string actingUserName, CancellationToken ct = default)
    {
        var isReuse = SqlHelper.OutputParam("@IsReuseDetected", SqlDbType.Bit);
        var outUserId = SqlHelper.OutputParam("@UserId", SqlDbType.Int);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AuthRefreshTokenRotate,
            [
                SqlHelper.Param("@OldTokenHash", SqlDbType.NVarChar, oldTokenHash),
                SqlHelper.Param("@NewTokenHash", SqlDbType.NVarChar, newTokenHash),
                SqlHelper.Param("@TokenFamilyId", SqlDbType.UniqueIdentifier, tokenFamilyId),
                SqlHelper.Param("@ExpiresOn", SqlDbType.DateTime2, expiresOn),
                SqlHelper.Param("@IpAddress", SqlDbType.NVarChar, ipAddress),
                SqlHelper.Param("@InputUserId", SqlDbType.Int, inputUserId),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                isReuse,
                outUserId
            ],
            ct);

        var reuseDetected = isReuse.Value is not null and not DBNull && (bool)isReuse.Value;
        var resolvedUserId = outUserId.Value is null or DBNull ? (int?)null : (int)outUserId.Value;
        return (reuseDetected, resolvedUserId);
    }

    public async Task<long> CreateOtpAsync(
        int userId, string purpose, string channel, string otpHash, string challengeTokenHash,
        DateTime expiresOn, string? ipAddress, Guid? correlationId, CancellationToken ct = default)
    {
        var outOtpId = SqlHelper.OutputParam("@OtpId", SqlDbType.BigInt);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AuthOtpCreate,
            [
                SqlHelper.Param("@UserId", SqlDbType.Int, userId),
                SqlHelper.Param("@Purpose", SqlDbType.VarChar, purpose),
                SqlHelper.Param("@Channel", SqlDbType.VarChar, channel),
                SqlHelper.Param("@OtpHash", SqlDbType.NVarChar, otpHash),
                SqlHelper.Param("@ChallengeTokenHash", SqlDbType.NVarChar, challengeTokenHash),
                SqlHelper.Param("@ExpiresOn", SqlDbType.DateTime2, expiresOn),
                SqlHelper.Param("@CreatedByIp", SqlDbType.NVarChar, ipAddress),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outOtpId
            ],
            ct);
        return (long)outOtpId.Value;
    }

    public async Task<(int? UserId, bool IsValid, byte RemainingAttempts, string? FailureCode)> VerifyOtpAsync(
        string challengeTokenHash, string otpHash, string purpose, Guid? correlationId, CancellationToken ct = default)
    {
        var outUserId = SqlHelper.OutputParam("@UserId", SqlDbType.Int);
        var outValid = SqlHelper.OutputParam("@IsValid", SqlDbType.Bit);
        var outRemaining = SqlHelper.OutputParam("@RemainingAttempts", SqlDbType.TinyInt);
        var outFailure = SqlHelper.OutputParam("@FailureCode", SqlDbType.VarChar, 30);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AuthOtpVerify,
            [
                SqlHelper.Param("@ChallengeTokenHash", SqlDbType.NVarChar, challengeTokenHash),
                SqlHelper.Param("@OtpHash", SqlDbType.NVarChar, otpHash),
                SqlHelper.Param("@Purpose", SqlDbType.VarChar, purpose),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outUserId, outValid, outRemaining, outFailure
            ],
            ct);

        return (
            outUserId.Value is null or DBNull ? null : (int)outUserId.Value,
            outValid.Value is not null and not DBNull && (bool)outValid.Value,
            outRemaining.Value is null or DBNull ? (byte)0 : (byte)outRemaining.Value,
            outFailure.Value is null or DBNull ? null : (string)outFailure.Value
        );
    }

    public async Task<(int? UserId, bool Allowed, byte RemainingResends)> ResendOtpAsync(
        string challengeTokenHash, string newOtpHash, DateTime newExpiresOn, Guid? correlationId, CancellationToken ct = default)
    {
        var outUserId = SqlHelper.OutputParam("@UserId", SqlDbType.Int);
        var outAllowed = SqlHelper.OutputParam("@Allowed", SqlDbType.Bit);
        var outResends = SqlHelper.OutputParam("@RemainingResends", SqlDbType.TinyInt);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AuthOtpResend,
            [
                SqlHelper.Param("@ChallengeTokenHash", SqlDbType.NVarChar, challengeTokenHash),
                SqlHelper.Param("@NewOtpHash", SqlDbType.NVarChar, newOtpHash),
                SqlHelper.Param("@NewExpiresOn", SqlDbType.DateTime2, newExpiresOn),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outUserId, outAllowed, outResends
            ],
            ct);

        return (
            outUserId.Value is null or DBNull ? null : (int)outUserId.Value,
            outAllowed.Value is not null and not DBNull && (bool)outAllowed.Value,
            outResends.Value is null or DBNull ? (byte)0 : (byte)outResends.Value
        );
    }

    public Task RevokeSessionAsync(
        int userId, string? tokenHash, long? refreshTokenId, bool revokeAll, string reason,
        int requestingUserId, string requestingRole, Guid? correlationId, string actingUserName, CancellationToken ct = default)
    {
        return _sql.ExecuteNonQueryAsync(
            StoredProcedures.AuthSessionRevoke,
            [
                SqlHelper.Param("@UserId", SqlDbType.Int, userId),
                SqlHelper.Param("@TokenHash", SqlDbType.NVarChar, tokenHash),
                SqlHelper.Param("@RefreshTokenId", SqlDbType.BigInt, refreshTokenId),
                SqlHelper.Param("@RevokeAll", SqlDbType.Bit, revokeAll),
                SqlHelper.Param("@RevokedReason", SqlDbType.VarChar, reason),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, requestingRole),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName)
            ],
            ct);
    }

    public async Task<PagedResult<ActiveSessionDto>> ListSessionsAsync(
        int userId, int requestingUserId, string requestingRole, int pageNo, int pageSize, CancellationToken ct = default)
    {
        var items = new List<ActiveSessionDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteReaderAsync(
            StoredProcedures.AuthSessionListByUser,
            [
                SqlHelper.Param("@UserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, requestingRole),
                SqlHelper.Param("@PageNo", SqlDbType.Int, pageNo),
                SqlHelper.Param("@PageSize", SqlDbType.Int, pageSize),
                total
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    items.Add(new ActiveSessionDto
                    {
                        RefreshTokenId = reader.GetInt64("RefreshTokenId"),
                        TokenFamilyId = reader.GetGuid("TokenFamilyId"),
                        CreatedByIp = reader.GetNullableString("CreatedByIp"),
                        IssuedOn = reader.GetDateTime("IssuedOn"),
                        ExpiresOn = reader.GetDateTime("ExpiresOn")
                    });
                }
            },
            ct);

        return new PagedResult<ActiveSessionDto>
        {
            Items = items,
            Page = pageNo,
            PageSize = pageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<PagedResult<LoginHistoryItemDto>> ListLoginHistoryAsync(
        int userId, int requestingUserId, string requestingRole, int pageNo, int pageSize, CancellationToken ct = default)
    {
        var items = new List<LoginHistoryItemDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteReaderAsync(
            StoredProcedures.AuthLoginHistoryListByUser,
            [
                SqlHelper.Param("@UserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, requestingRole),
                SqlHelper.Param("@PageNo", SqlDbType.Int, pageNo),
                SqlHelper.Param("@PageSize", SqlDbType.Int, pageSize),
                total
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    items.Add(new LoginHistoryItemDto
                    {
                        LoginAuditId = reader.GetInt64("LoginAuditId"),
                        UserNameTried = reader.GetString("UserNameTried"),
                        Success = reader.GetBoolean("Success"),
                        FailureReason = reader.GetNullableString("FailureReason"),
                        IpAddress = reader.GetNullableString("IpAddress"),
                        UserAgent = reader.GetNullableString("UserAgent"),
                        AttemptedOn = reader.GetDateTime("AttemptedOn")
                    });
                }
            },
            ct);

        return new PagedResult<LoginHistoryItemDto>
        {
            Items = items,
            Page = pageNo,
            PageSize = pageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<AuthenticatedUserDto?> GetProfileAsync(int userId, CancellationToken ct = default)
    {
        AuthenticatedUserDto? dto = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.AuthUserGetProfile,
            [SqlHelper.Param("@UserId", SqlDbType.Int, userId)],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    dto = new AuthenticatedUserDto
                    {
                        UserId = reader.GetInt32("UserId"),
                        TenantId = reader.HasColumn("TenantId") ? reader.GetInt32("TenantId") : 0,
                        TenantSlug = reader.HasColumn("TenantSlug") ? reader.GetNullableString("TenantSlug") : null,
                        UserName = reader.GetString("UserName"),
                        Email = reader.GetNullableString("Email"),
                        MustChangePassword = reader.GetBoolean("MustChangePassword"),
                        TwoFactorEnabled = reader.GetBoolean("TwoFactorEnabled"),
                        IsActive = reader.GetBoolean("IsActive"),
                        SecurityStamp = reader.GetGuid("SecurityStamp"),
                        LinkedEntityType = reader.GetNullableString("LinkedEntityType"),
                        LinkedEntityId = reader.GetNullableInt32("LinkedEntityId"),
                        LastLoginOn = reader.GetNullableDateTime("LastLoginOn"),
                        DisplayName = reader.GetString("DisplayName")
                    };
                }

                if (dto is null) return;

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.Roles.Add(new RoleSummaryDto
                        {
                            RoleId = reader.GetInt32("RoleId"),
                            RoleCode = reader.GetString("RoleCode"),
                            RoleName = reader.GetString("RoleName")
                        });
                    }
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                        dto.Permissions.Add(reader.GetString("Code"));
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.Wards.Add(new LinkedWardDto
                        {
                            StudentId = reader.GetInt32("StudentId"),
                            EnrolmentNo = reader.GetString("EnrolmentNo"),
                            FirstName = reader.GetString("FirstName"),
                            LastName = reader.GetString("LastName"),
                            ProgramCode = reader.GetString("ProgramCode"),
                            ProgramName = reader.GetString("ProgramName"),
                            CurrentSemesterNo = reader.GetByte("CurrentSemesterNo"),
                            IsPrimary = reader.GetBoolean("IsPrimary")
                        });
                    }
                }
            },
            ct);

        return dto;
    }

    public async Task<(int? UserId, bool IsSuccess)> PasswordResetOrChangeAsync(
        string action, int? userId, string? emailOrUserName, string? tokenHash,
        DateTime? expiresOn, string? newPasswordHash, Guid? correlationId, string actingUserName, CancellationToken ct = default)
    {
        var outUserId = SqlHelper.OutputParam("@OutUserId", SqlDbType.Int);
        var outSuccess = SqlHelper.OutputParam("@IsSuccess", SqlDbType.Bit);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AuthPasswordResetOrChange,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, action),
                SqlHelper.Param("@UserId", SqlDbType.Int, userId),
                SqlHelper.Param("@EmailOrUserName", SqlDbType.NVarChar, emailOrUserName),
                SqlHelper.Param("@TokenHash", SqlDbType.NVarChar, tokenHash),
                SqlHelper.Param("@ExpiresOn", SqlDbType.DateTime2, expiresOn),
                SqlHelper.Param("@NewPasswordHash", SqlDbType.NVarChar, newPasswordHash),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                outUserId,
                outSuccess
            ],
            ct);

        return (
            outUserId.Value is null or DBNull ? null : (int)outUserId.Value,
            outSuccess.Value is not null and not DBNull && (bool)outSuccess.Value
        );
    }

    public async Task<PagedResult<UserListItemDto>> SearchUsersAsync(UserSearchFilter filter, CancellationToken ct = default)
    {
        var items = new List<UserListItemDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteReaderAsync(
            StoredProcedures.AuthUserSearch,
            [
                SqlHelper.Param("@UserId", SqlDbType.Int, null),
                SqlHelper.Param("@Search", SqlDbType.NVarChar, filter.Search),
                SqlHelper.Param("@RoleId", SqlDbType.Int, filter.RoleId),
                SqlHelper.Param("@IsActive", SqlDbType.Bit, filter.IsActive),
                SqlHelper.Param("@IsLocked", SqlDbType.Bit, filter.IsLocked),
                SqlHelper.Param("@PageNo", SqlDbType.Int, filter.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, filter.PageSize),
                SqlHelper.Param("@SortBy", SqlDbType.NVarChar, filter.SortBy ?? "UserId"),
                SqlHelper.Param("@SortDir", SqlDbType.VarChar, filter.SortDir),
                SqlHelper.Param("@RoleCode", SqlDbType.VarChar, string.IsNullOrWhiteSpace(filter.RoleCode) ? null : filter.RoleCode.Trim().ToUpperInvariant()),
                total
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    items.Add(new UserListItemDto
                    {
                        UserId = reader.GetInt32("UserId"),
                        UserName = reader.GetString("UserName"),
                        Email = reader.GetNullableString("Email"),
                        IsActive = reader.GetBoolean("IsActive"),
                        TwoFactorEnabled = reader.GetBoolean("TwoFactorEnabled"),
                        MustChangePassword = reader.GetBoolean("MustChangePassword"),
                        FailedAttempts = reader.GetInt32("FailedAttempts"),
                        LockoutUntil = reader.GetNullableDateTime("LockoutUntil"),
                        LinkedEntityType = reader.GetNullableString("LinkedEntityType"),
                        LinkedEntityId = reader.GetNullableInt32("LinkedEntityId"),
                        LastLoginOn = reader.GetNullableDateTime("LastLoginOn"),
                        RolesSummary = reader.HasColumn("RolesSummary") ? reader.GetNullableString("RolesSummary") ?? string.Empty : string.Empty,
                        FullName = reader.HasColumn("FullName") ? reader.GetNullableString("FullName") : null,
                        IssuedTempPassword = reader.HasColumn("IssuedTempPassword") ? reader.GetNullableString("IssuedTempPassword") : null,
                        RowVersion = reader.GetNullableBytes("rowVersion")
                    });
                }
            },
            ct);

        return new PagedResult<UserListItemDto>
        {
            Items = items,
            Page = filter.Page,
            PageSize = filter.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<int> UpsertUserAsync(
        UserUpsertRequest request, string? passwordHash, int requestingUserId,
        string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var userIdParam = new SqlParameter("@UserId", SqlDbType.Int)
        {
            Direction = ParameterDirection.InputOutput,
            Value = (object?)request.UserId ?? DBNull.Value
        };

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AuthUserUpsert,
            [
                userIdParam,
                SqlHelper.Param("@UserName", SqlDbType.NVarChar, request.UserName),
                SqlHelper.Param("@Email", SqlDbType.NVarChar, request.Email),
                SqlHelper.Param("@PasswordHash", SqlDbType.NVarChar, passwordHash),
                SqlHelper.Param("@TwoFactorEnabled", SqlDbType.Bit, request.TwoFactorEnabled),
                SqlHelper.Param("@LinkedEntityType", SqlDbType.VarChar, request.LinkedEntityType),
                SqlHelper.Param("@LinkedEntityId", SqlDbType.Int, request.LinkedEntityId),
                SqlHelper.TvpParam("@RoleIds", "CMS.IdListType", TvpBuilder.CreateIdList(request.RoleIds)),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                SqlHelper.Param("@TempPasswordPlain", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(request.TemporaryPassword) ? null : request.TemporaryPassword),
                SqlHelper.Param("@MustChangePassword", SqlDbType.Bit, false)
            ],
            ct);

        return (int)userIdParam.Value;
    }

    public Task AdminActionAsync(
        int targetUserId, string action, string? newTempPasswordHash, byte[]? rowVersion,
        int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        AdminActionAsync(targetUserId, action, newTempPasswordHash, rowVersion, requestingUserId, actingUserName, correlationId, null, ct);

    public Task AdminActionAsync(
        int targetUserId, string action, string? newTempPasswordHash, byte[]? rowVersion,
        int requestingUserId, string actingUserName, Guid? correlationId, string? tempPasswordPlain, CancellationToken ct = default)
    {
        return _sql.ExecuteNonQueryAsync(
            StoredProcedures.AuthUserAdminAction,
            [
                SqlHelper.Param("@TargetUserId", SqlDbType.Int, targetUserId),
                SqlHelper.Param("@Action", SqlDbType.VarChar, action),
                SqlHelper.Param("@NewTempPasswordHash", SqlDbType.NVarChar, newTempPasswordHash),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, rowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                SqlHelper.Param("@TempPasswordPlain", SqlDbType.NVarChar, tempPasswordPlain)
            ],
            ct);
    }

    public async Task<RoleMatrixDto> GetRolePermissionMatrixAsync(CancellationToken ct = default)
    {
        var matrix = new RoleMatrixDto();

        await _sql.ExecuteReaderAsync(
            StoredProcedures.AuthRolePermissionsManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.TvpParam("@PermissionIds", "CMS.IdListType", TvpBuilder.CreateIdList(null))
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    matrix.Roles.Add(new Roles
                    {
                        RoleId = reader.GetInt32("RoleId"),
                        RoleCode = reader.GetString("RoleCode"),
                        RoleName = reader.GetString("RoleName"),
                        Description = reader.GetNullableString("Description"),
                        Active = reader.GetBoolean("active")
                    });
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        matrix.Permissions.Add(new Permissions
                        {
                            PermissionId = reader.GetInt32("PermissionId"),
                            Code = reader.GetString("Code"),
                            Module = reader.GetString("Module"),
                            Description = reader.GetNullableString("Description")
                        });
                    }
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        var roleId = reader.GetInt32("RoleId");
                        var permId = reader.GetInt32("PermissionId");
                        if (!matrix.RolePermissionMap.TryGetValue(roleId, out var list))
                        {
                            list = [];
                            matrix.RolePermissionMap[roleId] = list;
                        }
                        list.Add(permId);
                    }
                }
            },
            ct);

        return matrix;
    }

    public Task UpdateRolePermissionsAsync(
        int roleId, IEnumerable<int> permissionIds, int requestingUserId,
        string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        return _sql.ExecuteNonQueryAsync(
            StoredProcedures.AuthRolePermissionsManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpdateRolePerms"),
                SqlHelper.Param("@RoleId", SqlDbType.Int, roleId),
                SqlHelper.TvpParam("@PermissionIds", "CMS.IdListType", TvpBuilder.CreateIdList(permissionIds)),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
    }
}
