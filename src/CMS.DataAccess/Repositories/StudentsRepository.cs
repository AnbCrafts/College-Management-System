using System.Data;
using Microsoft.Data.SqlClient;
using CMS.DataAccess.Core;
using CMS.Models.Core;
using CMS.Models.Students;

namespace CMS.DataAccess.Repositories;

public interface IStudentsRepository
{
    Task<PagedResult<StudentListItemDto>> SearchStudentsAsync(StudentSearchFilter filter, int userId, string roleCode, CancellationToken ct = default);
    Task<Student360Dto?> GetStudent360Async(int studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<PromotionEvaluationRowDto>> ExecutePromotionAsync(PromotionExecuteRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateStatusAsync(int studentId, string status, string? remarks, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<(int StudentId, string EnrolmentNo)> CreateStudentAsync(CreateStudentRequest request, string? tempPasswordHash, int requestingUserId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class StudentsRepository : IStudentsRepository
{
    private readonly SqlHelper _sql;

    public StudentsRepository(SqlHelper sql) => _sql = sql;

    public async Task<PagedResult<StudentListItemDto>> SearchStudentsAsync(
        StudentSearchFilter filter, int userId, string roleCode, CancellationToken ct = default)
    {
        var items = new List<StudentListItemDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteReaderAsync(
            StoredProcedures.StuStudentSearch,
            [
                SqlHelper.Param("@Search", SqlDbType.NVarChar, filter.Search),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, filter.ProgramId),
                SqlHelper.Param("@BatchId", SqlDbType.Int, filter.BatchId),
                SqlHelper.Param("@SectionId", SqlDbType.Int, filter.SectionId),
                SqlHelper.Param("@Status", SqlDbType.VarChar, filter.Status),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@PageNo", SqlDbType.Int, filter.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, filter.PageSize),
                SqlHelper.Param("@SortBy", SqlDbType.NVarChar, filter.SortBy ?? "EnrolmentNo"),
                SqlHelper.Param("@SortDir", SqlDbType.VarChar, filter.SortDir),
                total
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    items.Add(new StudentListItemDto
                    {
                        StudentId = reader.GetInt32("StudentId"),
                        EnrolmentNo = reader.GetString("EnrolmentNo"),
                        RollNo = reader.GetNullableString("RollNo"),
                        FirstName = reader.GetString("FirstName"),
                        LastName = reader.GetString("LastName"),
                        Email = reader.GetString("Email"),
                        Mobile = reader.GetString("Mobile"),
                        ProgramId = reader.GetInt32("ProgramId"),
                        ProgramCode = reader.GetString("ProgramCode"),
                        ProgramName = reader.GetString("ProgramName"),
                        DepartmentCode = reader.GetString("DepartmentCode"),
                        BatchId = reader.GetInt32("BatchId"),
                        BatchName = reader.GetString("BatchName"),
                        SectionId = reader.GetNullableInt32("SectionId"),
                        SectionName = reader.GetNullableString("SectionName"),
                        CurrentSemesterNo = reader.GetByte("CurrentSemesterNo"),
                        Status = reader.GetString("Status"),
                        AdmissionDate = reader.GetDateTime("AdmissionDate"),
                        RowVersion = reader.GetNullableBytes("rowVersion")
                    });
                }
            },
            ct);

        return new PagedResult<StudentListItemDto>
        {
            Items = items,
            Page = filter.Page,
            PageSize = filter.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<Student360Dto?> GetStudent360Async(int studentId, int userId, string roleCode, CancellationToken ct = default)
    {
        Student360Dto? dto = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.StuStudentGet360,
            [
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (reader, token) =>
            {
                if (await reader.ReadAsync(token))
                {
                    dto = new Student360Dto
                    {
                        DOB = reader.GetDateTime("DOB"),
                        Gender = reader.GetString("Gender"),
                        Address = reader.GetString("Address"),
                        DepartmentName = reader.GetString("DepartmentName"),
                        Profile = new StudentListItemDto
                        {
                            StudentId = reader.GetInt32("StudentId"),
                            EnrolmentNo = reader.GetString("EnrolmentNo"),
                            RollNo = reader.GetNullableString("RollNo"),
                            FirstName = reader.GetString("FirstName"),
                            LastName = reader.GetString("LastName"),
                            Email = reader.GetString("Email"),
                            Mobile = reader.GetString("Mobile"),
                            ProgramId = reader.GetInt32("ProgramId"),
                            ProgramCode = reader.GetString("ProgramCode"),
                            ProgramName = reader.GetString("ProgramName"),
                            DepartmentCode = reader.GetString("DepartmentCode"),
                            BatchId = reader.GetInt32("BatchId"),
                            BatchName = reader.GetString("BatchName"),
                            SectionId = reader.GetNullableInt32("SectionId"),
                            SectionName = reader.GetNullableString("SectionName"),
                            CurrentSemesterNo = reader.GetByte("CurrentSemesterNo"),
                            Status = reader.GetString("Status"),
                            AdmissionDate = reader.GetDateTime("AdmissionDate"),
                            RowVersion = reader.GetNullableBytes("rowVersion")
                        }
                    };
                }

                if (dto is null) return;

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.Guardians.Add(new Guardians
                        {
                            GuardianId = reader.GetInt32("GuardianId"),
                            Name = reader.GetString("Name"),
                            Relation = reader.GetString("Relation"),
                            Mobile = reader.GetString("Mobile"),
                            Email = reader.GetNullableString("Email"),
                            Occupation = reader.GetNullableString("Occupation")
                        });
                    }
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.AcademicHistory.Add(new StudentAcademicHistory
                        {
                            HistoryId = reader.GetInt32("HistoryId"),
                            Institution = reader.GetString("Institution"),
                            Qualification = reader.GetString("Qualification"),
                            YearOfPassing = reader.GetInt16("YearOfPassing"),
                            MarksPercent = reader.GetDecimal("MarksPercent")
                        });
                    }
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.Documents.Add(new StudentDocuments
                        {
                            StudentDocumentId = reader.GetInt32("StudentDocumentId"),
                            DocType = reader.GetString("DocType"),
                            FileName = reader.GetString("FileName"),
                            StoredPath = reader.GetString("StoredPath"),
                            MimeType = reader.GetString("MimeType"),
                            SizeBytes = reader.GetInt32("SizeBytes")
                        });
                    }
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.Attendance.Add(new StudentAttendanceSummaryDto
                        {
                            CourseId = reader.GetInt32("CourseId"),
                            CourseCode = reader.GetString("CourseCode"),
                            CourseName = reader.GetString("CourseName"),
                            TotalClasses = reader.GetInt32("TotalClasses"),
                            AttendedClasses = reader.GetInt32("AttendedClasses"),
                            AttendancePercent = reader.IsDBNull(reader.GetOrdinal("AttendancePercent")) ? 0 : reader.GetDecimal("AttendancePercent")
                        });
                    }
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.Results.Add(new StudentResultSummaryDto
                        {
                            ResultId = Convert.ToInt64(reader.GetValue(reader.GetOrdinal("ResultId"))),
                            ExamId = reader.GetInt32("ExamId"),
                            ExamName = reader.GetString("ExamName"),
                            SemesterNo = reader.GetByte("SemesterNo"),
                            TotalMarks = reader.GetDecimal("TotalMarks"),
                            Percentage = reader.GetDecimal("Percentage"),
                            Sgpa = reader.GetDecimal("Sgpa"),
                            Cgpa = reader.GetDecimal("Cgpa"),
                            ResultStatus = reader.GetString("ResultStatus"),
                            BacklogCount = Convert.ToInt32(reader.GetValue(reader.GetOrdinal("BacklogCount")))
                        });
                    }
                }

                if (await reader.NextResultAsync(token))
                {
                    while (await reader.ReadAsync(token))
                    {
                        dto.FeeDemands.Add(new StudentFeeSummaryDto
                        {
                            DemandId = Convert.ToInt64(reader.GetValue(reader.GetOrdinal("DemandId"))),
                            Term = Convert.ToString(reader.GetValue(reader.GetOrdinal("Term"))) ?? string.Empty,
                            FeeHeadCode = reader.GetString("FeeHeadCode"),
                            FeeHeadName = reader.GetString("FeeHeadName"),
                            Amount = reader.GetDecimal("Amount"),
                            BalanceDue = reader.GetDecimal("BalanceDue"),
                            DueDate = reader.GetDateTime("DueDate"),
                            Status = reader.GetString("Status")
                        });
                    }
                }
            },
            ct);

        return dto;
    }

    public async Task<List<PromotionEvaluationRowDto>> ExecutePromotionAsync(
        PromotionExecuteRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var rows = new List<PromotionEvaluationRowDto>();

        await _sql.ExecuteReaderAsync(
            StoredProcedures.StuPromotionExecute,
            [
                SqlHelper.Param("@FromYearId", SqlDbType.Int, request.FromYearId),
                SqlHelper.Param("@ToYearId", SqlDbType.Int, request.ToYearId),
                SqlHelper.Param("@ToSemesterNo", SqlDbType.TinyInt, request.ToSemesterNo),
                SqlHelper.Param("@ToSectionId", SqlDbType.Int, request.ToSectionId),
                SqlHelper.Param("@Outcome", SqlDbType.VarChar, request.Outcome),
                SqlHelper.Param("@MaxAllowedBacklogs", SqlDbType.Int, request.MaxAllowedBacklogs),
                SqlHelper.Param("@RequireClearDues", SqlDbType.Bit, request.RequireClearDues),
                SqlHelper.Param("@PreviewOnly", SqlDbType.Bit, request.PreviewOnly),
                SqlHelper.Param("@AllowEarlyCompletion", SqlDbType.Bit, request.AllowEarlyCompletion),
                SqlHelper.Param("@Remarks", SqlDbType.NVarChar, request.Remarks),
                SqlHelper.TvpParam("@StudentIds", "CMS.IdListType", TvpBuilder.CreateIdList(request.StudentIds)),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    rows.Add(new PromotionEvaluationRowDto
                    {
                        StudentId = reader.GetInt32("StudentId"),
                        EnrolmentNo = reader.GetString("EnrolmentNo"),
                        FullName = reader.GetString("FullName"),
                        FromSemesterNo = reader.GetByte("FromSemesterNo"),
                        OutstandingDues = reader.GetDecimal("OutstandingDues"),
                        LatestBacklogs = reader.GetInt32("LatestBacklogs"),
                        IsEligible = reader.GetBoolean("IsEligible"),
                        HoldReason = reader.GetNullableString("HoldReason")
                    });
                }
            },
            ct);

        return rows;
    }

    public Task UpdateStatusAsync(
        int studentId, string status, string? remarks, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        return _sql.ExecuteNonQueryAsync(
            StoredProcedures.StuStudentUpsertAndStatus,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpdateStatus"),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@Status", SqlDbType.VarChar, status),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                SqlHelper.Param("@Logs", SqlDbType.NVarChar, remarks)
            ],
            ct);
    }

    public async Task<(int StudentId, string EnrolmentNo)> CreateStudentAsync(
        CreateStudentRequest request,
        string? tempPasswordHash,
        int requestingUserId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        var outStudentId = new SqlParameter("@StudentId", SqlDbType.Int) { Direction = ParameterDirection.InputOutput, Value = DBNull.Value };
        var outEnrNo = SqlHelper.OutputParam("@EnrolmentNo", SqlDbType.NVarChar, 30);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.StuStudentUpsertAndStatus,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Create"),
                outStudentId,
                outEnrNo,
                SqlHelper.Param("@RollNo", SqlDbType.NVarChar, request.RollNo),
                SqlHelper.Param("@FirstName", SqlDbType.NVarChar, request.FirstName.Trim()),
                SqlHelper.Param("@LastName", SqlDbType.NVarChar, request.LastName.Trim()),
                SqlHelper.Param("@DOB", SqlDbType.Date, request.DOB.Date),
                SqlHelper.Param("@Gender", SqlDbType.VarChar, request.Gender.Trim()),
                SqlHelper.Param("@Email", SqlDbType.NVarChar, request.Email.Trim()),
                SqlHelper.Param("@Mobile", SqlDbType.NVarChar, request.Mobile.Trim()),
                SqlHelper.Param("@Address", SqlDbType.NVarChar, request.Address.Trim()),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, request.ProgramId),
                SqlHelper.Param("@BatchId", SqlDbType.Int, request.BatchId),
                SqlHelper.Param("@SectionId", SqlDbType.Int, request.SectionId),
                SqlHelper.Param("@CurrentSemesterNo", SqlDbType.TinyInt, request.CurrentSemesterNo),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, request.AcademicYearId),
                SqlHelper.Param("@AdmissionDate", SqlDbType.Date, request.AdmissionDate?.Date),
                SqlHelper.Param("@CreatePortalLogin", SqlDbType.Bit, request.CreatePortalLogin),
                SqlHelper.Param("@PortalUserName", SqlDbType.NVarChar, request.PortalUserName),
                SqlHelper.Param("@StudentTempPasswordHash", SqlDbType.NVarChar, tempPasswordHash),
                SqlHelper.Param("@TempPasswordPlain", SqlDbType.NVarChar, request.CreatePortalLogin ? request.TempPassword : null),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, requestingUserId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

        return (
            outStudentId.Value is null or DBNull ? 0 : (int)outStudentId.Value,
            outEnrNo.Value is null or DBNull ? string.Empty : (string)outEnrNo.Value
        );
    }
}
