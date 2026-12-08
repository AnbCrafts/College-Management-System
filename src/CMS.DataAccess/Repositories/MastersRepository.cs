using System.Data;
using System.Text.Json;
using CMS.DataAccess.Core;
using CMS.Models.Core;
using CMS.Models.Masters;
using Microsoft.Data.SqlClient;

namespace CMS.DataAccess.Repositories;

public interface IMastersRepository
{
    Task<PagedResult<T>> ListCatalogAsync<T>(string entity, int? parentId, PagedRequest paging, Func<SqlDataReader, T> mapRow, CancellationToken ct = default);
    Task<int> ExecuteCatalogWriteAsync(string entity, string action, int? recordId, string? payloadJson, byte[]? rowVersion, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<AcademicYearDto?> ActivateAcademicYearAsync(int academicYearId, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<GradeSchemes>> ListGradeSchemesAsync(CancellationToken ct = default);
    Task<int> UpsertGradeSchemeAsync(int? gradeSchemeId, GradeSchemeUpsertRequest request, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteGradeSchemeAsync(int gradeSchemeId, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<InstitutionProfile?> GetInstitutionProfileAsync(CancellationToken ct = default);
    Task<InstitutionProfile?> UpdateInstitutionProfileAsync(InstitutionProfileUpdateRequest request, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class MastersRepository : IMastersRepository
{
    private readonly SqlHelper _sql;

    public MastersRepository(SqlHelper sql) => _sql = sql;

    public async Task<PagedResult<T>> ListCatalogAsync<T>(
        string entity, int? parentId, PagedRequest paging, Func<SqlDataReader, T> mapRow, CancellationToken ct = default)
    {
        var items = new List<T>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteReaderAsync(
            StoredProcedures.MstCatalogCrud,
            [
                SqlHelper.Param("@Entity", SqlDbType.NVarChar, entity),
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@ParentId", SqlDbType.Int, parentId),
                SqlHelper.Param("@Search", SqlDbType.NVarChar, paging.Search),
                SqlHelper.Param("@PageNo", SqlDbType.Int, paging.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, paging.PageSize),
                SqlHelper.Param("@SortBy", SqlDbType.NVarChar, paging.SortBy ?? "Id"),
                SqlHelper.Param("@SortDir", SqlDbType.VarChar, paging.SortDir),
                total
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                    items.Add(mapRow(reader));
            },
            ct);

        return new PagedResult<T>
        {
            Items = items,
            Page = paging.Page,
            PageSize = paging.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<int> ExecuteCatalogWriteAsync(
        string entity, string action, int? recordId, string? payloadJson, byte[]? rowVersion,
        int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var affectedId = 0;
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteReaderAsync(
            StoredProcedures.MstCatalogCrud,
            [
                SqlHelper.Param("@Entity", SqlDbType.NVarChar, entity),
                SqlHelper.Param("@Action", SqlDbType.VarChar, action),
                SqlHelper.Param("@RecordId", SqlDbType.Int, recordId),
                SqlHelper.Param("@PayloadJson", SqlDbType.NVarChar, payloadJson),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, rowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                total
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                    affectedId = reader.GetInt32(0);
            },
            ct);

        return affectedId;
    }

    public async Task<AcademicYearDto?> ActivateAcademicYearAsync(
        int academicYearId, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        AcademicYearDto? result = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.MstAcademicYearActivate,
            [
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    result = new AcademicYearDto
                    {
                        AcademicYearId = reader.GetInt32("AcademicYearId"),
                        Name = reader.GetString("Name"),
                        StartDate = reader.GetDateTime("StartDate"),
                        EndDate = reader.GetDateTime("EndDate"),
                        IsActive = reader.GetBoolean("IsActive"),
                        Active = true,
                        RowVersion = reader.GetNullableBytes("rowVersion")
                    };
                }
            },
            ct);

        return result;
    }

    public async Task<List<GradeSchemes>> ListGradeSchemesAsync(CancellationToken ct = default)
    {
        var list = new List<GradeSchemes>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.MstGradeSchemeManage,
            [SqlHelper.Param("@Action", SqlDbType.VarChar, "List")],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new GradeSchemes
                    {
                        GradeSchemeId = reader.GetInt32("GradeSchemeId"),
                        Code = reader.GetString("Code"),
                        Name = reader.GetString("Name"),
                        Regulation = reader.GetString("Regulation"),
                        PassMarksPercent = reader.GetDecimal("PassMarksPercent"),
                        MinSubjectInternalPercent = reader.GetDecimalOrNull("MinSubjectInternalPercent"),
                        MinSubjectExternalPercent = reader.GetDecimalOrNull("MinSubjectExternalPercent"),
                        IsDefault = reader.GetBoolean("IsDefault"),
                        EffectiveFromAcademicYearId = reader.GetNullableInt32("EffectiveFromAcademicYearId"),
                        Active = reader.GetBoolean("active"),
                        RowVersion = reader.GetNullableBytes("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertGradeSchemeAsync(
        int? gradeSchemeId, GradeSchemeUpsertRequest request, int requestingUserId, string actingUserName,
        Guid? correlationId, CancellationToken ct = default)
    {
        var savedId = gradeSchemeId ?? 0;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.MstGradeSchemeManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertScheme"),
                SqlHelper.Param("@GradeSchemeId", SqlDbType.Int, gradeSchemeId),
                SqlHelper.Param("@Code", SqlDbType.NVarChar, request.Code.Trim().ToUpperInvariant()),
                SqlHelper.Param("@Name", SqlDbType.NVarChar, request.Name.Trim()),
                SqlHelper.Param("@Regulation", SqlDbType.NVarChar, request.Regulation.Trim()),
                SqlHelper.Param("@PassMarksPercent", SqlDbType.Decimal, request.PassMarksPercent),
                SqlHelper.Param("@MinSubjectInternalPercent", SqlDbType.Decimal, request.MinSubjectInternalPercent),
                SqlHelper.Param("@MinSubjectExternalPercent", SqlDbType.Decimal, request.MinSubjectExternalPercent),
                SqlHelper.Param("@IsDefault", SqlDbType.Bit, request.IsDefault),
                SqlHelper.Param("@EffectiveFromAcademicYearId", SqlDbType.Int, request.EffectiveFromAcademicYearId),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                    savedId = reader.GetInt32(0);
            },
            ct);
        return savedId;
    }

    public Task DeleteGradeSchemeAsync(
        int gradeSchemeId, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.MstGradeSchemeManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteScheme"),
                SqlHelper.Param("@GradeSchemeId", SqlDbType.Int, gradeSchemeId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<InstitutionProfile?> GetInstitutionProfileAsync(CancellationToken ct = default)
    {
        InstitutionProfile? profile = null;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.MstInstitutionProfileGetUpdate,
            [SqlHelper.Param("@Action", SqlDbType.VarChar, "Get")],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    profile = MapInstitution(reader);
                }
            },
            ct);
        return profile;
    }

    public async Task<InstitutionProfile?> UpdateInstitutionProfileAsync(
        InstitutionProfileUpdateRequest request, int requestingUserId, string actingUserName,
        Guid? correlationId, CancellationToken ct = default)
    {
        InstitutionProfile? profile = null;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.MstInstitutionProfileGetUpdate,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Update"),
                SqlHelper.Param("@Name", SqlDbType.NVarChar, request.Name),
                SqlHelper.Param("@Address", SqlDbType.NVarChar, request.Address),
                SqlHelper.Param("@LogoPath", SqlDbType.NVarChar, request.LogoPath),
                SqlHelper.Param("@Email", SqlDbType.NVarChar, request.Email),
                SqlHelper.Param("@Phone", SqlDbType.NVarChar, request.Phone),
                SqlHelper.Param("@Website", SqlDbType.NVarChar, request.Website),
                SqlHelper.Param("@PrimaryColorHex", SqlDbType.Char, request.PrimaryColorHex),
                SqlHelper.Param("@Settings", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(request.Settings) ? "{}" : request.Settings),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                    profile = MapInstitution(reader);
            },
            ct);
        return profile;
    }

    private static InstitutionProfile MapInstitution(SqlDataReader r) => new()
    {
        InstitutionId = r.GetInt32("InstitutionId"),
        Name = r.GetString("Name"),
        Address = r.GetString("Address"),
        LogoPath = r.GetNullableString("LogoPath"),
        Email = r.GetString("Email"),
        Phone = r.GetString("Phone"),
        Website = r.GetNullableString("Website"),
        PrimaryColorHex = r.GetString("PrimaryColorHex"),
        Settings = r.GetString("Settings"),
        UpdatedBy = r.HasColumn("updatedBy") ? r.GetNullableString("updatedBy") : null,
        UpdatedAt = r.HasColumn("updatedAt") ? r.GetNullableDateTime("updatedAt") : null,
        RowVersion = r.GetNullableBytes("rowVersion")
    };

    public static string SerializeCamelCase<T>(T value) =>
        JsonSerializer.Serialize(value, new JsonSerializerOptions(JsonSerializerDefaults.Web));
}
