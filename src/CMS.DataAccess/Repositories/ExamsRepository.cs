using System.Data;
using CMS.DataAccess.Core;
using CMS.Models.Exams;

namespace CMS.DataAccess.Repositories;

public interface IExamsRepository
{
    Task<List<ExamTypeDto>> ListExamTypesAsync(CancellationToken ct = default);
    Task<int> UpsertExamTypeAsync(ExamTypeUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteExamTypeAsync(int examTypeId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<ExamDto>> ListExamsAsync(int? academicYearId, int? programId, byte? semesterNo, CancellationToken ct = default);
    Task<int> UpsertExamAsync(ExamUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteExamAsync(int examId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<ExamScheduleDto>> ListSchedulesAsync(int examId, CancellationToken ct = default);
    Task<int> UpsertScheduleAsync(ExamScheduleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteScheduleAsync(int scheduleId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<HallTicketGenerateResponse> GenerateHallTicketsAsync(int examId, HallTicketGenerateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<HallTicketExceptionDto>> ListHallTicketExceptionsAsync(int examId, int userId, string roleCode, CancellationToken ct = default);
    Task<StudentHallTicketDto> GetStudentHallTicketAsync(int examId, int studentId, int userId, string roleCode, CancellationToken ct = default);

    Task<List<MarksGridRowDto>> GetMarksGridAsync(int examId, int courseId, int examTypeId, int? sectionId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<MarksCompletionStatusDto>> GetMarksStatusAsync(int examId, int? departmentId, int userId, string roleCode, CancellationToken ct = default);
    Task<int> SaveMarksBulkAsync(MarksSaveBulkRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateMarksLockAsync(string action, MarksLockActionRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<int> ProcessResultsAsync(int examId, ResultProcessRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> PublishResultsAsync(int examId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<StudentResultViewDto> GetStudentResultsAsync(int studentId, int? examId, int userId, string roleCode, CancellationToken ct = default);
    Task<ExamAnalyticsDto> GetExamAnalyticsAsync(int examId, CancellationToken ct = default);

    Task<List<RevaluationDto>> ListRevaluationsAsync(int? examId, string? statusFilter, int userId, string roleCode, CancellationToken ct = default);
    Task<int> SubmitRevaluationAsync(RevaluationSubmitRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideRevaluationAsync(int revaluationId, RevaluationDecideRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<StudentBacklogDto>> ListBacklogsAsync(int? programId, int? studentId, string? status, int? targetExamId, bool allowOneTimeClearance, int userId, CancellationToken ct = default) => Task.FromResult<List<StudentBacklogDto>>([]);
    Task<int> SeedBacklogsAsync(int? programId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) => Task.FromResult(0);
    Task<int> RegisterBacklogsAsync(BacklogRegisterRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) => Task.FromResult(0);
    Task<int> DropBacklogRegistrationAsync(List<long> backlogIds, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) => Task.FromResult(0);
}

public sealed class ExamsRepository : IExamsRepository
{
    private readonly SqlHelper _sql;

    public ExamsRepository(SqlHelper sql) => _sql = sql;

    public async Task<List<ExamTypeDto>> ListExamTypesAsync(CancellationToken ct = default)
    {
        var list = new List<ExamTypeDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmExamAndScheduleManage,
            [SqlHelper.Param("@Action", SqlDbType.VarChar, "ListTypes")],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new ExamTypeDto
                    {
                        ExamTypeId = r.GetInt32("ExamTypeId"),
                        Name = r.GetString("Name"),
                        Category = r.GetString("Category"),
                        WeightagePercent = r.GetDecimal("WeightagePercent"),
                        Active = r.GetBoolean("active"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertExamTypeAsync(ExamTypeUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@ExamTypeId", SqlDbType.Int, request.ExamTypeId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.ExmExamAndScheduleManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertType"),
                outId,
                SqlHelper.Param("@Name", SqlDbType.NVarChar, request.Name),
                SqlHelper.Param("@Category", SqlDbType.VarChar, request.Category),
                SqlHelper.Param("@WeightagePercent", SqlDbType.Decimal, request.WeightagePercent),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DeleteExamTypeAsync(int examTypeId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ExmExamAndScheduleManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteType"),
                SqlHelper.Param("@ExamTypeId", SqlDbType.Int, examTypeId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<ExamDto>> ListExamsAsync(int? academicYearId, int? programId, byte? semesterNo, CancellationToken ct = default)
    {
        var list = new List<ExamDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmExamAndScheduleManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListExams"),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, programId),
                SqlHelper.Param("@SemesterNo", SqlDbType.TinyInt, semesterNo)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new ExamDto
                    {
                        ExamId = r.GetInt32("ExamId"),
                        AcademicYearId = r.GetInt32("AcademicYearId"),
                        AcademicYearName = r.GetString("AcademicYearName"),
                        SemesterNo = r.GetByte("SemesterNo"),
                        ProgramId = r.GetInt32("ProgramId"),
                        ProgramCode = r.GetString("ProgramCode"),
                        ProgramName = r.GetString("ProgramName"),
                        Name = r.GetString("Name"),
                        Status = r.GetString("Status"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertExamAsync(ExamUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@ExamId", SqlDbType.Int, request.ExamId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.ExmExamAndScheduleManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertExam"),
                outId,
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, request.AcademicYearId),
                SqlHelper.Param("@SemesterNo", SqlDbType.TinyInt, request.SemesterNo),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, request.ProgramId),
                SqlHelper.Param("@Name", SqlDbType.NVarChar, request.Name),
                SqlHelper.Param("@Status", SqlDbType.VarChar, request.Status),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DeleteExamAsync(int examId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ExmExamAndScheduleManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteExam"),
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<ExamScheduleDto>> ListSchedulesAsync(int examId, CancellationToken ct = default)
    {
        var list = new List<ExamScheduleDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmExamAndScheduleManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListSchedules"),
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new ExamScheduleDto
                    {
                        ScheduleId = r.GetInt32("ScheduleId"),
                        ExamId = r.GetInt32("ExamId"),
                        CourseId = r.GetInt32("CourseId"),
                        CourseCode = r.GetString("CourseCode"),
                        CourseName = r.GetString("CourseName"),
                        ExamTypeId = r.GetInt32("ExamTypeId"),
                        ExamTypeName = r.GetString("ExamTypeName"),
                        Category = r.GetString("Category"),
                        ExamDate = r.GetDateTime("ExamDate"),
                        StartTime = r.GetTimeSpan(r.GetOrdinal("StartTime")),
                        EndTime = r.GetTimeSpan(r.GetOrdinal("EndTime")),
                        MaxMarks = r.GetDecimal("MaxMarks"),
                        RoomId = r.GetInt32OrNull("RoomId"),
                        RoomCode = r.GetStringOrNull("RoomCode"),
                        InvigilatorEmployeeId = r.GetInt32OrNull("InvigilatorEmployeeId"),
                        InvigilatorName = r.GetStringOrNull("InvigilatorName"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertScheduleAsync(ExamScheduleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@ScheduleId", SqlDbType.Int, request.ScheduleId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.ExmExamAndScheduleManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertSchedule"),
                SqlHelper.Param("@ExamId", SqlDbType.Int, request.ExamId),
                outId,
                SqlHelper.Param("@CourseId", SqlDbType.Int, request.CourseId),
                SqlHelper.Param("@ExamTypeId", SqlDbType.Int, request.ExamTypeId),
                SqlHelper.Param("@ExamDate", SqlDbType.Date, request.ExamDate.Date),
                SqlHelper.Param("@StartTime", SqlDbType.Time, request.StartTime),
                SqlHelper.Param("@EndTime", SqlDbType.Time, request.EndTime),
                SqlHelper.Param("@MaxMarks", SqlDbType.Decimal, request.MaxMarks),
                SqlHelper.Param("@RoomId", SqlDbType.Int, request.RoomId),
                SqlHelper.Param("@InvigilatorEmployeeId", SqlDbType.Int, request.InvigilatorEmployeeId),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DeleteScheduleAsync(int scheduleId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ExmExamAndScheduleManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteSchedule"),
                SqlHelper.Param("@ScheduleId", SqlDbType.Int, scheduleId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<HallTicketGenerateResponse> GenerateHallTicketsAsync(
        int examId, HallTicketGenerateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var resp = new HallTicketGenerateResponse();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmHallTicketGenerate,
            [
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, request.ProgramId),
                SqlHelper.Param("@RequireClearDues", SqlDbType.Bit, request.RequireClearDues),
                SqlHelper.Param("@RequireMinAttendance", SqlDbType.Bit, request.RequireMinAttendance),
                SqlHelper.Param("@MinAttendancePercent", SqlDbType.Decimal, request.MinAttendancePercent),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    resp.TotalCandidates = r.GetInt32("TotalCandidates");
                    resp.EligibleCount = r.GetInt32("EligibleCount");
                    resp.WithheldCount = r.GetInt32("WithheldCount");
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        resp.Exceptions.Add(new HallTicketExceptionDto
                        {
                            HallTicketId = r.GetInt32("HallTicketId"),
                            ExamId = examId,
                            StudentId = r.GetInt32("StudentId"),
                            EnrolmentNo = r.GetString("EnrolmentNo"),
                            StudentName = r.GetString("StudentName"),
                            IsEligible = false,
                            WithheldReason = r.GetStringOrNull("WithheldReason")
                        });
                    }
                }
            },
            ct);
        return resp;
    }

    public async Task<List<HallTicketExceptionDto>> ListHallTicketExceptionsAsync(int examId, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<HallTicketExceptionDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmHallTicketQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListExceptions"),
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new HallTicketExceptionDto
                    {
                        HallTicketId = r.GetInt32("HallTicketId"),
                        ExamId = r.GetInt32("ExamId"),
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        RollNo = r.GetStringOrNull("RollNo"),
                        StudentName = r.GetString("StudentName"),
                        ProgramCode = r.GetStringOrNull("ProgramCode"),
                        IsEligible = r.GetBoolean("IsEligible"),
                        WithheldReason = r.GetStringOrNull("WithheldReason"),
                        GeneratedOn = r.GetDateTimeOrNull("GeneratedOn")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<StudentHallTicketDto> GetStudentHallTicketAsync(int examId, int studentId, int userId, string roleCode, CancellationToken ct = default)
    {
        var dto = new StudentHallTicketDto();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmHallTicketQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetStudentHallTicket"),
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto.Header = new StudentHallTicketHeaderDto
                    {
                        HallTicketId = r.GetInt32("HallTicketId"),
                        HallTicketNo = r.GetString("HallTicketNo"),
                        IsEligible = r.GetBoolean("IsEligible"),
                        WithheldReason = r.GetStringOrNull("WithheldReason"),
                        GeneratedOn = r.GetDateTime("GeneratedOn"),
                        ExamId = r.GetInt32("ExamId"),
                        ExamName = r.GetString("ExamName"),
                        SemesterNo = r.GetByte("SemesterNo"),
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        RollNo = r.GetStringOrNull("RollNo"),
                        StudentName = r.GetString("StudentName"),
                        PhotoPath = r.GetStringOrNull("PhotoPath"),
                        ProgramCode = r.GetString("ProgramCode"),
                        ProgramName = r.GetString("ProgramName")
                    };
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.Schedules.Add(new HallTicketScheduleLineDto
                        {
                            ScheduleId = r.GetInt32("ScheduleId"),
                            CourseCode = r.GetString("CourseCode"),
                            CourseName = r.GetString("CourseName"),
                            ExamDate = r.GetDateTime("ExamDate"),
                            StartTime = r.GetTimeSpan(r.GetOrdinal("StartTime")),
                            EndTime = r.GetTimeSpan(r.GetOrdinal("EndTime")),
                            RoomCode = r.GetStringOrNull("RoomCode")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public async Task<List<MarksGridRowDto>> GetMarksGridAsync(
        int examId, int courseId, int examTypeId, int? sectionId, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<MarksGridRowDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmMarksQueryAndLock,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetGrid"),
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@CourseId", SqlDbType.Int, courseId),
                SqlHelper.Param("@SectionId", SqlDbType.Int, sectionId),
                SqlHelper.Param("@ExamTypeId", SqlDbType.Int, examTypeId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new MarksGridRowDto
                    {
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        RollNo = r.GetStringOrNull("RollNo"),
                        StudentName = r.GetString("StudentName"),
                        MaxMarks = r.GetDecimalOrNull("MaxMarks"),
                        MarkId = r.GetInt64OrNull("MarkId"),
                        MarksObtained = r.GetDecimalOrNull("MarksObtained"),
                        IsAbsent = Convert.ToBoolean(r.GetValue(r.GetOrdinal("IsAbsent"))),
                        IsMalpractice = Convert.ToBoolean(r.GetValue(r.GetOrdinal("IsMalpractice"))),
                        IsLocked = Convert.ToBoolean(r.GetValue(r.GetOrdinal("IsLocked"))),
                        ApprovedBy = r.GetInt32OrNull("ApprovedBy"),
                        ApprovedOn = r.GetDateTimeOrNull("ApprovedOn"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<MarksCompletionStatusDto>> GetMarksStatusAsync(
        int examId, int? departmentId, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<MarksCompletionStatusDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmMarksQueryAndLock,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetStatus"),
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@DepartmentId", SqlDbType.Int, departmentId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new MarksCompletionStatusDto
                    {
                        CourseId = r.GetInt32("CourseId"),
                        CourseCode = r.GetString("CourseCode"),
                        CourseName = r.GetString("CourseName"),
                        ExamTypeId = r.GetInt32("ExamTypeId"),
                        ExamTypeName = r.GetString("ExamTypeName"),
                        EnteredCount = r.GetInt32("EnteredCount"),
                        LockedCount = r.GetInt32("LockedCount"),
                        ApprovedCount = r.GetInt32("ApprovedCount")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> SaveMarksBulkAsync(
        MarksSaveBulkRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var tvp = TvpBuilder.CreateMarkEntries(request.Entries.Select(e => (e.StudentId, e.MarksObtained, e.IsAbsent, e.IsMalpractice)));
        var saved = 0;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmMarksSaveBulk,
            [
                SqlHelper.Param("@ExamId", SqlDbType.Int, request.ExamId),
                SqlHelper.Param("@CourseId", SqlDbType.Int, request.CourseId),
                SqlHelper.Param("@ExamTypeId", SqlDbType.Int, request.ExamTypeId),
                SqlHelper.TvpParam("@Marks", "CMS.MarkEntryType", tvp),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                    saved = r.GetInt32("RowsSaved");
            },
            ct);

        return saved;
    }

    public Task UpdateMarksLockAsync(
        string action, MarksLockActionRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ExmMarksQueryAndLock,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, action),
                SqlHelper.Param("@ExamId", SqlDbType.Int, request.ExamId),
                SqlHelper.Param("@CourseId", SqlDbType.Int, request.CourseId),
                SqlHelper.Param("@SectionId", SqlDbType.Int, request.SectionId),
                SqlHelper.Param("@ExamTypeId", SqlDbType.Int, request.ExamTypeId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<int> ProcessResultsAsync(
        int examId, ResultProcessRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outCount = SqlHelper.OutputParam("@ProcessedCount", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.ExmResultProcess,
            [
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, request.ProgramId),
                SqlHelper.Param("@Semester", SqlDbType.TinyInt, request.Semester),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outCount
            ],
            ct);
        return outCount.Value is null or DBNull ? 0 : (int)outCount.Value;
    }

    public async Task<int> PublishResultsAsync(int examId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var published = 0;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmResultPublish,
            [
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                    published = r.GetInt32("PublishedCount");
            },
            ct);
        return published;
    }

    public async Task<StudentResultViewDto> GetStudentResultsAsync(int studentId, int? examId, int userId, string roleCode, CancellationToken ct = default)
    {
        var dto = new StudentResultViewDto();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmResultGetStudent,
            [
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    dto.Results.Add(new StudentResultHeaderDto
                    {
                        ResultId = r.GetInt32("ResultId"),
                        ExamId = r.GetInt32("ExamId"),
                        ExamName = r.GetString("ExamName"),
                        SemesterNo = r.GetByte("SemesterNo"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        RollNo = r.GetStringOrNull("RollNo"),
                        StudentName = r.GetString("StudentName"),
                        ProgramCode = r.GetString("ProgramCode"),
                        ProgramName = r.GetString("ProgramName"),
                        TotalMarks = r.GetDecimal("TotalMarks"),
                        Percentage = r.GetDecimal("Percentage"),
                        Sgpa = r.GetDecimal("Sgpa"),
                        Cgpa = r.GetDecimal("Cgpa"),
                        ResultStatus = r.GetString("ResultStatus"),
                        BacklogCount = r.GetByte("BacklogCount"),
                        PublishedOn = r.GetDateTimeOrNull("PublishedOn")
                    });
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.Details.Add(new StudentResultDetailDto
                        {
                            ResultDetailId = r.GetInt64("ResultDetailId"),
                            CourseId = r.GetInt32("CourseId"),
                            CourseCode = r.GetString("CourseCode"),
                            CourseName = r.GetString("CourseName"),
                            Credits = r.GetDecimal("Credits"),
                            InternalMarks = r.GetDecimal("InternalMarks"),
                            ExternalMarks = r.GetDecimal("ExternalMarks"),
                            TotalMarks = r.GetDecimal("TotalMarks"),
                            Grade = r.GetString("Grade"),
                            GradePoint = r.GetDecimal("GradePoint"),
                            IsPass = r.GetBoolean("IsPass")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public async Task<ExamAnalyticsDto> GetExamAnalyticsAsync(int examId, CancellationToken ct = default)
    {
        var dto = new ExamAnalyticsDto();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmAnalyticsGet,
            [SqlHelper.Param("@ExamId", SqlDbType.Int, examId)],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto.Overview = new ExamAnalyticsOverviewDto
                    {
                        TotalStudents = r.GetInt32("TotalStudents"),
                        PassedCount = r.IsDBNull(r.GetOrdinal("PassedCount")) ? 0 : r.GetInt32("PassedCount"),
                        FailedCount = r.IsDBNull(r.GetOrdinal("FailedCount")) ? 0 : r.GetInt32("FailedCount"),
                        WithheldCount = r.IsDBNull(r.GetOrdinal("WithheldCount")) ? 0 : r.GetInt32("WithheldCount"),
                        PassPercent = r.IsDBNull(r.GetOrdinal("PassPercent")) ? 0m : r.GetDecimal("PassPercent"),
                        AverageSgpa = r.GetDecimalOrNull("AverageSgpa")
                    };
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.GradeDistribution.Add(new ExamGradeBucketDto
                        {
                            Grade = r.GetString("Grade"),
                            SubjectGradeCount = r.GetInt32("SubjectGradeCount")
                        });
                    }
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.SubjectPerformance.Add(new ExamSubjectPerformanceDto
                        {
                            CourseId = r.GetInt32("CourseId"),
                            CourseCode = r.GetString("CourseCode"),
                            CourseName = r.GetString("CourseName"),
                            AppearedCount = r.GetInt32("AppearedCount"),
                            PassedCount = r.GetInt32("PassedCount"),
                            PassPercent = r.IsDBNull(r.GetOrdinal("PassPercent")) ? 0m : r.GetDecimal("PassPercent"),
                            AverageMarks = r.IsDBNull(r.GetOrdinal("AverageMarks")) ? 0m : r.GetDecimal("AverageMarks")
                        });
                    }
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.Toppers.Add(new ExamTopperDto
                        {
                            StudentId = r.GetInt32("StudentId"),
                            EnrolmentNo = r.GetString("EnrolmentNo"),
                            StudentName = r.GetString("StudentName"),
                            TotalMarks = r.GetDecimal("TotalMarks"),
                            Percentage = r.GetDecimal("Percentage"),
                            Sgpa = r.GetDecimal("Sgpa"),
                            Cgpa = r.GetDecimal("Cgpa")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public async Task<List<RevaluationDto>> ListRevaluationsAsync(int? examId, string? statusFilter, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<RevaluationDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmRevaluationManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@StatusFilter", SqlDbType.VarChar, statusFilter),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new RevaluationDto
                    {
                        RevaluationId = r.GetInt32("RevaluationId"),
                        MarkId = r.GetInt64("MarkId"),
                        ExamId = r.GetInt32("ExamId"),
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        StudentName = r.GetString("StudentName"),
                        CourseCode = r.GetString("CourseCode"),
                        CourseName = r.GetString("CourseName"),
                        OldMarks = r.GetDecimal("OldMarks"),
                        NewMarks = r.GetDecimalOrNull("NewMarks"),
                        Status = r.GetString("Status"),
                        Remarks = r.GetStringOrNull("Remarks"),
                        DecisionBy = r.GetInt32OrNull("DecisionBy"),
                        DecisionOn = r.GetDateTimeOrNull("DecisionOn"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> SubmitRevaluationAsync(RevaluationSubmitRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@RevaluationId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.ExmRevaluationManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Submit"),
                outId,
                SqlHelper.Param("@MarkId", SqlDbType.BigInt, request.MarkId),
                SqlHelper.Param("@Remarks", SqlDbType.NVarChar, request.Remarks),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DecideRevaluationAsync(int revaluationId, RevaluationDecideRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ExmRevaluationManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Decide"),
                SqlHelper.Param("@RevaluationId", SqlDbType.Int, revaluationId),
                SqlHelper.Param("@Decision", SqlDbType.VarChar, request.Decision),
                SqlHelper.Param("@NewMarks", SqlDbType.Decimal, request.NewMarks),
                SqlHelper.Param("@Remarks", SqlDbType.NVarChar, request.Remarks),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<StudentBacklogDto>> ListBacklogsAsync(
        int? programId, int? studentId, string? status, int? targetExamId, bool allowOneTimeClearance, int userId, CancellationToken ct = default)
    {
        var list = new List<StudentBacklogDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmBacklogsManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, programId),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@StatusFilter", SqlDbType.VarChar, status),
                SqlHelper.Param("@TargetExamId", SqlDbType.Int, targetExamId),
                SqlHelper.Param("@AllowOneTimeClearance", SqlDbType.Bit, allowOneTimeClearance),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new StudentBacklogDto
                    {
                        BacklogId = r.GetInt64("BacklogId"),
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        StudentName = r.GetString("StudentName"),
                        CurrentSemesterNo = r.GetByte("CurrentSemesterNo"),
                        StudentStatus = r.GetString("StudentStatus"),
                        ProgramId = r.GetInt32("ProgramId"),
                        ProgramCode = r.GetString("ProgramCode"),
                        DurationSemesters = r.GetByte("DurationSemesters"),
                        CourseId = r.GetInt32("CourseId"),
                        CourseCode = r.GetString("CourseCode"),
                        CourseName = r.GetString("CourseName"),
                        OriginExamId = r.GetInt32("OriginExamId"),
                        OriginExamName = r.GetString("OriginExamName"),
                        FailedSemesterNo = r.GetByte("FailedSemesterNo"),
                        EligibleFromSemesterNo = r.GetByte("EligibleFromSemesterNo"),
                        AttemptCount = r.GetInt32("AttemptCount"),
                        Status = r.GetString("Status"),
                        RegisteredExamId = r.GetInt32OrNull("RegisteredExamId"),
                        RegisteredExamName = r.GetNullableString("RegisteredExamName"),
                        ClearedExamId = r.GetInt32OrNull("ClearedExamId"),
                        ClearedExamName = r.GetNullableString("ClearedExamName"),
                        ClearedOn = r.GetDateTimeOrNull("ClearedOn"),
                        IsOneTimeClearance = r.GetBoolean("IsOneTimeClearance"),
                        IsEligibleForTarget = r.GetBoolean("IsEligibleForTarget"),
                        EligibilityNote = r.GetNullableString("EligibilityNote") ?? string.Empty
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> SeedBacklogsAsync(int? programId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var affected = 0;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmBacklogsManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "SeedFromResults"),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, programId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                    affected = r.GetInt32("SeededCount");
            },
            ct);
        return affected;
    }

    public async Task<int> RegisterBacklogsAsync(BacklogRegisterRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var affected = 0;
        var json = System.Text.Json.JsonSerializer.Serialize(request.BacklogIds);
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmBacklogsManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Register"),
                SqlHelper.Param("@TargetExamId", SqlDbType.Int, request.TargetExamId),
                SqlHelper.Param("@AllowOneTimeClearance", SqlDbType.Bit, request.AllowOneTimeClearance),
                SqlHelper.Param("@BacklogIdsJson", SqlDbType.NVarChar, json),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                    affected = r.GetInt32("RegisteredCount");
            },
            ct);
        return affected;
    }

    public async Task<int> DropBacklogRegistrationAsync(List<long> backlogIds, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var affected = 0;
        var json = System.Text.Json.JsonSerializer.Serialize(backlogIds);
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ExmBacklogsManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DropRegistration"),
                SqlHelper.Param("@BacklogIdsJson", SqlDbType.NVarChar, json),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                    affected = r.GetInt32("DroppedCount");
            },
            ct);
        return affected;
    }
}
