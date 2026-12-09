using System.Data;
using CMS.DataAccess.Core;
using CMS.Models.Admissions;
using CMS.Models.Core;
using Microsoft.Data.SqlClient;

namespace CMS.DataAccess.Repositories;

public interface IAdmissionsRepository
{
    Task<(int ApplicationId, string ApplicationNo)> InsertApplicationAsync(PublicApplicationRequest req, string? trackingTokenHash, Guid? correlationId, CancellationToken ct = default);
    Task<PagedResult<ApplicationListItemDto>> SearchApplicationsAsync(ApplicationSearchFilter filter, CancellationToken ct = default);
    Task<ApplicationDetailDto?> GetApplicationDetailAsync(int applicationId, CancellationToken ct = default);
    Task<PublicTrackDto?> TrackPublicApplicationAsync(string applicationNo, DateTime dob, CancellationToken ct = default);
    Task TransitionStatusAsync(int applicationId, string toStatus, string? remarks, byte[]? rowVersion, int? userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> GenerateMeritListAsync(int programId, int academicYearId, string criteriaJson, string status, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<MeritListHeaderDto>> ListMeritListsAsync(int? programId, int? academicYearId, CancellationToken ct = default);
    Task<MeritListDetailDto?> GetMeritListDetailAsync(int meritListId, CancellationToken ct = default);
    Task<ConfirmAdmissionResponse> ConfirmToStudentAsync(int applicationId, int batchId, int sectionId, string? tempPwdHash, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<ConfirmAdmissionResponse> ConfirmToStudentAsync(int applicationId, int batchId, int sectionId, string? tempPwdHash, string? tempPwdPlain, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        ConfirmToStudentAsync(applicationId, batchId, sectionId, tempPwdHash, userId, actingUserName, correlationId, ct);
}

public sealed class AdmissionsRepository : IAdmissionsRepository
{
    private readonly SqlHelper _sql;

    public AdmissionsRepository(SqlHelper sql) => _sql = sql;

    public async Task<(int ApplicationId, string ApplicationNo)> InsertApplicationAsync(
        PublicApplicationRequest req, string? trackingTokenHash, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@ApplicationId", SqlDbType.Int);
        var outNo = SqlHelper.OutputParam("@ApplicationNo", SqlDbType.NVarChar, 30);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AdmApplicationInsert,
            [
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, req.AcademicYearId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, req.ProgramId),
                SqlHelper.Param("@FirstName", SqlDbType.NVarChar, req.FirstName.Trim()),
                SqlHelper.Param("@LastName", SqlDbType.NVarChar, req.LastName.Trim()),
                SqlHelper.Param("@DOB", SqlDbType.Date, req.DOB.Date),
                SqlHelper.Param("@Gender", SqlDbType.VarChar, req.Gender),
                SqlHelper.Param("@Email", SqlDbType.NVarChar, req.Email.Trim()),
                SqlHelper.Param("@Mobile", SqlDbType.NVarChar, req.Mobile.Trim()),
                SqlHelper.Param("@Category", SqlDbType.VarChar, req.Category),
                SqlHelper.Param("@GuardianName", SqlDbType.NVarChar, req.GuardianName.Trim()),
                SqlHelper.Param("@GuardianMobile", SqlDbType.NVarChar, req.GuardianMobile.Trim()),
                SqlHelper.Param("@Address", SqlDbType.NVarChar, req.Address.Trim()),
                SqlHelper.Param("@PreviousMarksPercent", SqlDbType.Decimal, req.PreviousMarksPercent),
                SqlHelper.Param("@EntranceScore", SqlDbType.Decimal, req.EntranceScore),
                SqlHelper.Param("@SourceChannel", SqlDbType.VarChar, "PublicWeb"),
                SqlHelper.Param("@InitialStatus", SqlDbType.VarChar, "PaymentPending"),
                SqlHelper.Param("@ConsentGivenOn", SqlDbType.DateTime2, DateTime.UtcNow),
                SqlHelper.Param("@TrackingTokenHash", SqlDbType.NVarChar, trackingTokenHash),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outId,
                outNo
            ],
            ct);

        return ((int)outId.Value, (string)outNo.Value);
    }

    public async Task<PagedResult<ApplicationListItemDto>> SearchApplicationsAsync(ApplicationSearchFilter filter, CancellationToken ct = default)
    {
        var items = new List<ApplicationListItemDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteReaderAsync(
            StoredProcedures.AdmApplicationSearch,
            [
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, filter.AcademicYearId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, filter.ProgramId),
                SqlHelper.Param("@Status", SqlDbType.VarChar, filter.Status),
                SqlHelper.Param("@Category", SqlDbType.VarChar, filter.Category),
                SqlHelper.Param("@Search", SqlDbType.NVarChar, filter.Search),
                SqlHelper.Param("@PageNo", SqlDbType.Int, filter.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, filter.PageSize),
                SqlHelper.Param("@SortBy", SqlDbType.NVarChar, filter.SortBy ?? "ApplicationId"),
                SqlHelper.Param("@SortDir", SqlDbType.VarChar, filter.SortDir),
                total
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    items.Add(new ApplicationListItemDto
                    {
                        ApplicationId = reader.GetInt32("ApplicationId"),
                        ApplicationNo = reader.GetString("ApplicationNo"),
                        AcademicYearId = reader.GetInt32("AcademicYearId"),
                        AcademicYearName = reader.GetString("AcademicYearName"),
                        ProgramId = reader.GetInt32("ProgramId"),
                        ProgramCode = reader.GetString("ProgramCode"),
                        ProgramName = reader.GetString("ProgramName"),
                        FirstName = reader.GetString("FirstName"),
                        LastName = reader.GetString("LastName"),
                        Email = reader.GetString("Email"),
                        Mobile = reader.GetString("Mobile"),
                        Category = reader.GetString("Category"),
                        PreviousMarksPercent = reader.GetDecimal("PreviousMarksPercent"),
                        EntranceScore = reader.IsDBNull(reader.GetOrdinal("EntranceScore")) ? null : reader.GetDecimal("EntranceScore"),
                        Status = reader.GetString("Status"),
                        SubmittedOn = reader.GetNullableDateTime("SubmittedOn"),
                        ConvertedStudentId = reader.GetNullableInt32("ConvertedStudentId"),
                        RowVersion = reader.GetNullableBytes("rowVersion")
                    });
                }
            },
            ct);

        return new PagedResult<ApplicationListItemDto>
        {
            Items = items,
            Page = filter.Page,
            PageSize = filter.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<ApplicationDetailDto?> GetApplicationDetailAsync(int applicationId, CancellationToken ct = default)
    {
        ApplicationDetailDto? dto = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.AdmApplicationGetDetail,
            [SqlHelper.Param("@ApplicationId", SqlDbType.Int, applicationId)],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    dto = new ApplicationDetailDto
                    {
                        ProgramCode = reader.GetString("ProgramCode"),
                        ProgramName = reader.GetString("ProgramName"),
                        AcademicYearName = reader.GetString("AcademicYearName"),
                        Application = new Applications
                        {
                            ApplicationId = reader.GetInt32("ApplicationId"),
                            ApplicationNo = reader.GetString("ApplicationNo"),
                            AcademicYearId = reader.GetInt32("AcademicYearId"),
                            ProgramId = reader.GetInt32("ProgramId"),
                            FirstName = reader.GetString("FirstName"),
                            LastName = reader.GetString("LastName"),
                            DOB = reader.GetDateTime("DOB"),
                            Gender = reader.GetString("Gender"),
                            Email = reader.GetString("Email"),
                            Mobile = reader.GetString("Mobile"),
                            Category = reader.GetString("Category"),
                            GuardianName = reader.GetString("GuardianName"),
                            GuardianMobile = reader.GetString("GuardianMobile"),
                            Address = reader.GetString("Address"),
                            PreviousMarksPercent = reader.GetDecimal("PreviousMarksPercent"),
                            EntranceScore = reader.IsDBNull(reader.GetOrdinal("EntranceScore")) ? null : reader.GetDecimal("EntranceScore"),
                            Status = reader.GetString("Status"),
                            SubmittedOn = reader.GetNullableDateTime("SubmittedOn"),
                            ConvertedStudentId = reader.GetNullableInt32("ConvertedStudentId"),
                            RowVersion = reader.GetNullableBytes("rowVersion")
                        }
                    };
                }

                if (dto is null) return;

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.Documents.Add(new ApplicationDocuments
                        {
                            DocumentId = reader.GetInt32("DocumentId"),
                            ApplicationId = reader.GetInt32("ApplicationId"),
                            DocType = reader.GetString("DocType"),
                            FileName = reader.GetString("FileName"),
                            StoredPath = reader.GetString("StoredPath"),
                            MimeType = reader.GetString("MimeType"),
                            SizeBytes = reader.GetInt32("SizeBytes")
                        });
                    }
                }

                // Skip Resultset 3 (Payment) -> Resultset 4 (History)
                await reader.NextResultAsync(token);

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.History.Add(new ApplicationStatusHistory
                        {
                            HistoryId = reader.GetInt64("HistoryId"),
                            FromStatus = reader.GetNullableString("FromStatus"),
                            ToStatus = reader.GetString("ToStatus"),
                            Remarks = reader.GetNullableString("Remarks"),
                            ChangedBy = reader.GetNullableInt32("ChangedBy"),
                            ChangedOn = reader.GetDateTime("ChangedOn")
                        });
                    }
                }
            },
            ct);

        return dto;
    }

    public async Task<PublicTrackDto?> TrackPublicApplicationAsync(string applicationNo, DateTime dob, CancellationToken ct = default)
    {
        PublicTrackDto? dto = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.AdmApplicationGetDetail,
            [
                SqlHelper.Param("@ApplicationNo", SqlDbType.NVarChar, applicationNo.Trim()),
                SqlHelper.Param("@DOB", SqlDbType.Date, dob.Date)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    dto = new PublicTrackDto
                    {
                        ApplicationId = reader.GetInt32("ApplicationId"),
                        ApplicationNo = reader.GetString("ApplicationNo"),
                        MaskedName = reader.GetString("MaskedName"),
                        ProgramCode = reader.GetString("ProgramCode"),
                        ProgramName = reader.GetString("ProgramName"),
                        AcademicYearName = reader.GetString("AcademicYearName"),
                        Status = reader.GetString("Status"),
                        SubmittedOn = reader.GetNullableDateTime("SubmittedOn")
                    };
                }

                if (dto is not null && await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.History.Add(new ApplicationStatusHistory
                        {
                            FromStatus = reader.GetNullableString("FromStatus"),
                            ToStatus = reader.GetString("ToStatus"),
                            Remarks = reader.GetNullableString("Remarks"),
                            ChangedOn = reader.GetDateTime("ChangedOn")
                        });
                    }
                }
            },
            ct);

        return dto;
    }

    public Task TransitionStatusAsync(
        int applicationId, string toStatus, string? remarks, byte[]? rowVersion,
        int? userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        return _sql.ExecuteNonQueryAsync(
            StoredProcedures.AdmApplicationTransitionStatus,
            [
                SqlHelper.Param("@ApplicationId", SqlDbType.Int, applicationId),
                SqlHelper.Param("@ToStatus", SqlDbType.VarChar, toStatus),
                SqlHelper.Param("@Remarks", SqlDbType.NVarChar, remarks),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, rowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
    }

    public async Task<int> GenerateMeritListAsync(
        int programId, int academicYearId, string criteriaJson, string status,
        int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@MeritListId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AdmMeritListGenerate,
            [
                SqlHelper.Param("@ProgramId", SqlDbType.Int, programId),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@CriteriaJson", SqlDbType.NVarChar, criteriaJson),
                SqlHelper.Param("@Status", SqlDbType.VarChar, status),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outId
            ],
            ct);
        return (int)outId.Value;
    }

    public async Task<List<MeritListHeaderDto>> ListMeritListsAsync(int? programId, int? academicYearId, CancellationToken ct = default)
    {
        var list = new List<MeritListHeaderDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.AdmMeritListGet,
            [
                SqlHelper.Param("@ProgramId", SqlDbType.Int, programId),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId)
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new MeritListHeaderDto
                    {
                        MeritListId = reader.GetInt32("MeritListId"),
                        ProgramId = reader.GetInt32("ProgramId"),
                        ProgramCode = reader.GetString("ProgramCode"),
                        ProgramName = reader.GetString("ProgramName"),
                        AcademicYearId = reader.GetInt32("AcademicYearId"),
                        AcademicYearName = reader.GetString("AcademicYearName"),
                        GeneratedOn = reader.GetDateTime("GeneratedOn"),
                        Status = reader.GetString("Status")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<MeritListDetailDto?> GetMeritListDetailAsync(int meritListId, CancellationToken ct = default)
    {
        MeritListDetailDto? dto = null;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.AdmMeritListGet,
            [SqlHelper.Param("@MeritListId", SqlDbType.Int, meritListId)],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    dto = new MeritListDetailDto
                    {
                        Header = new MeritListHeaderDto
                        {
                            MeritListId = reader.GetInt32("MeritListId"),
                            ProgramId = reader.GetInt32("ProgramId"),
                            ProgramCode = reader.GetString("ProgramCode"),
                            ProgramName = reader.GetString("ProgramName"),
                            AcademicYearId = reader.GetInt32("AcademicYearId"),
                            AcademicYearName = reader.GetString("AcademicYearName"),
                            GeneratedOn = reader.GetDateTime("GeneratedOn"),
                            Status = reader.GetString("Status")
                        }
                    };
                }

                if (dto is not null && await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.Items.Add(new MeritListRankItemDto
                        {
                            MeritListItemId = reader.GetInt32("MeritListItemId"),
                            Rank = reader.GetInt32("Rank"),
                            Score = reader.GetDecimal("Score"),
                            Category = reader.GetString("Category"),
                            QuotaType = reader.GetString("QuotaType"),
                            ApplicationId = reader.GetInt32("ApplicationId"),
                            ApplicationNo = reader.GetString("ApplicationNo"),
                            FirstName = reader.GetString("FirstName"),
                            LastName = reader.GetString("LastName"),
                            PreviousMarksPercent = reader.GetDecimal("PreviousMarksPercent"),
                            EntranceScore = reader.IsDBNull(reader.GetOrdinal("EntranceScore")) ? null : reader.GetDecimal("EntranceScore"),
                            ApplicationStatus = reader.GetString("ApplicationStatus")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public Task<ConfirmAdmissionResponse> ConfirmToStudentAsync(
        int applicationId, int batchId, int sectionId, string? tempPwdHash,
        int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        ConfirmToStudentAsync(applicationId, batchId, sectionId, tempPwdHash, null, userId, actingUserName, correlationId, ct);

    public async Task<ConfirmAdmissionResponse> ConfirmToStudentAsync(
        int applicationId, int batchId, int sectionId, string? tempPwdHash, string? tempPwdPlain,
        int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outStudentId = SqlHelper.OutputParam("@StudentId", SqlDbType.Int);
        var outEnrolmentNo = SqlHelper.OutputParam("@EnrolmentNo", SqlDbType.NVarChar, 30);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AdmApplicationConfirmToStudent,
            [
                SqlHelper.Param("@ApplicationId", SqlDbType.Int, applicationId),
                SqlHelper.Param("@BatchId", SqlDbType.Int, batchId),
                SqlHelper.Param("@SectionId", SqlDbType.Int, sectionId),
                SqlHelper.Param("@StudentTempPasswordHash", SqlDbType.NVarChar, tempPwdHash),
                SqlHelper.Param("@TempPasswordPlain", SqlDbType.NVarChar, tempPwdPlain),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outStudentId,
                outEnrolmentNo
            ],
            ct);

        return new ConfirmAdmissionResponse
        {
            StudentId = (int)outStudentId.Value,
            EnrolmentNo = (string)outEnrolmentNo.Value
        };
    }
}
