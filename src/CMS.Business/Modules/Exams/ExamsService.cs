using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Exams;

namespace CMS.Business.Modules.Exams;

public interface IExamsService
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
    Task<StudentHallTicketDto> GetStudentHallTicketAsync(int examId, int? studentId, int userId, string roleCode, CancellationToken ct = default);

    Task<List<MarksGridRowDto>> GetMarksGridAsync(int examId, int courseId, int examTypeId, int? sectionId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<MarksCompletionStatusDto>> GetMarksStatusAsync(int examId, int? departmentId, int userId, string roleCode, CancellationToken ct = default);
    Task<int> SaveMarksBulkAsync(MarksSaveBulkRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task FacultyLockMarksAsync(MarksLockActionRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task HodApproveMarksAsync(MarksLockActionRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task HodUnlockMarksAsync(MarksLockActionRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<int> ProcessResultsAsync(int examId, ResultProcessRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> PublishResultsAsync(int examId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<StudentResultViewDto> GetStudentResultsAsync(int? studentId, int? examId, int userId, string roleCode, CancellationToken ct = default);
    Task<ExamAnalyticsDto> GetExamAnalyticsAsync(int examId, CancellationToken ct = default);

    Task<List<RevaluationDto>> ListRevaluationsAsync(int? examId, string? statusFilter, int userId, string roleCode, CancellationToken ct = default);
    Task<int> SubmitRevaluationAsync(RevaluationSubmitRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideRevaluationAsync(int revaluationId, RevaluationDecideRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<StudentBacklogDto>> ListBacklogsAsync(int? programId, int? studentId, string? status, int? targetExamId, bool allowOneTimeClearance, int userId, CancellationToken ct = default);
    Task<int> SeedBacklogsAsync(int? programId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> RegisterBacklogsAsync(BacklogRegisterRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> DropBacklogRegistrationAsync(List<long> backlogIds, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class ExamsService : IExamsService
{
    private readonly IExamsRepository _repo;
    private readonly IPortalRepository? _portal;

    public ExamsService(IExamsRepository repo, IPortalRepository? portal = null)
    {
        _repo = repo;
        _portal = portal;
    }

    public Task<List<ExamTypeDto>> ListExamTypesAsync(CancellationToken ct = default) =>
        _repo.ListExamTypesAsync(ct);

    public Task<int> UpsertExamTypeAsync(ExamTypeUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Name) || request.WeightagePercent <= 0 || request.WeightagePercent > 100)
            throw DomainException.Validation("ExamType Name and valid Weightage (1..100%) are required.", "EXAM_TYPE_INVALID");
        return _repo.UpsertExamTypeAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteExamTypeAsync(int examTypeId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteExamTypeAsync(examTypeId, userId, actingUserName, correlationId, ct);

    public Task<List<ExamDto>> ListExamsAsync(int? academicYearId, int? programId, byte? semesterNo, CancellationToken ct = default) =>
        _repo.ListExamsAsync(academicYearId, programId, semesterNo, ct);

    public Task<int> UpsertExamAsync(ExamUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.AcademicYearId <= 0 || request.ProgramId <= 0 || request.SemesterNo == 0 || string.IsNullOrWhiteSpace(request.Name))
            throw DomainException.Validation("Academic Year, Program, Semester, and Exam Name are required.", "EXAM_INVALID");
        return _repo.UpsertExamAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteExamAsync(int examId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteExamAsync(examId, userId, actingUserName, correlationId, ct);

    public Task<List<ExamScheduleDto>> ListSchedulesAsync(int examId, CancellationToken ct = default) =>
        _repo.ListSchedulesAsync(examId, ct);

    public Task<int> UpsertScheduleAsync(ExamScheduleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.ExamId <= 0 || request.CourseId <= 0 || request.ExamTypeId <= 0 || request.MaxMarks <= 0)
            throw DomainException.Validation("Exam, Course, ExamType, and positive MaxMarks are required.", "SCHEDULE_INVALID");
        if (request.EndTime <= request.StartTime)
            throw DomainException.Validation("Exam EndTime must be after StartTime.", "SCHEDULE_TIME_INVALID");
        return _repo.UpsertScheduleAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteScheduleAsync(int scheduleId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteScheduleAsync(scheduleId, userId, actingUserName, correlationId, ct);

    public Task<HallTicketGenerateResponse> GenerateHallTicketsAsync(int examId, HallTicketGenerateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.GenerateHallTicketsAsync(examId, request, userId, actingUserName, correlationId, ct);

    public Task<List<HallTicketExceptionDto>> ListHallTicketExceptionsAsync(int examId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListHallTicketExceptionsAsync(examId, userId, roleCode, ct);

    public async Task<StudentHallTicketDto> GetStudentHallTicketAsync(int examId, int? studentId, int userId, string roleCode, CancellationToken ct = default)
    {
        var targetId = await ResolveStudentIdAsync(studentId, userId, roleCode, ct);
        return await _repo.GetStudentHallTicketAsync(examId, targetId, userId, roleCode, ct);
    }

    public Task<List<MarksGridRowDto>> GetMarksGridAsync(int examId, int courseId, int examTypeId, int? sectionId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetMarksGridAsync(examId, courseId, examTypeId, sectionId, userId, roleCode, ct);

    public Task<List<MarksCompletionStatusDto>> GetMarksStatusAsync(int examId, int? departmentId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetMarksStatusAsync(examId, departmentId, userId, roleCode, ct);

    public Task<int> SaveMarksBulkAsync(MarksSaveBulkRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.Entries.Count == 0)
            throw DomainException.Validation("At least one student mark row is required.", "MARKS_ENTRIES_REQUIRED");

        foreach (var row in request.Entries)
        {
            if (row.IsAbsent && row.MarksObtained is > 0)
                throw DomainException.Validation($"Absent student #{row.StudentId} cannot have positive marks.", "ABSENT_NONZERO_MARKS");
            if (row.IsMalpractice && row.MarksObtained is > 0)
                throw DomainException.Validation($"Malpractice student #{row.StudentId} cannot be awarded positive marks.", "MALPRACTICE_ZERO_MARKS");
            if (!row.IsAbsent && !row.IsMalpractice)
            {
                if (!row.MarksObtained.HasValue || row.MarksObtained.Value < 0)
                    throw DomainException.Validation($"Student #{row.StudentId} marks must be >= 0 or marked Absent/Malpractice.", "MARKS_NEGATIVE_OR_MISSING");
                if (request.MaxMarks.HasValue && row.MarksObtained.Value > request.MaxMarks.Value)
                    throw DomainException.Validation($"Student #{row.StudentId} marks ({row.MarksObtained}) exceed MaxMarks ({request.MaxMarks}).", "MAX_EXCEEDED");
            }
        }

        return _repo.SaveMarksBulkAsync(request, userId, roleCode, actingUserName, correlationId, ct);
    }

    public Task FacultyLockMarksAsync(MarksLockActionRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.UpdateMarksLockAsync("FacultyLock", request, userId, roleCode, actingUserName, correlationId, ct);

    public Task HodApproveMarksAsync(MarksLockActionRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.UpdateMarksLockAsync("HodApprove", request, userId, roleCode, actingUserName, correlationId, ct);

    public Task HodUnlockMarksAsync(MarksLockActionRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.UpdateMarksLockAsync("HodUnlock", request, userId, roleCode, actingUserName, correlationId, ct);

    public Task<int> ProcessResultsAsync(int examId, ResultProcessRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.ProcessResultsAsync(examId, request, userId, actingUserName, correlationId, ct);

    public Task<int> PublishResultsAsync(int examId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.PublishResultsAsync(examId, userId, actingUserName, correlationId, ct);

    public async Task<StudentResultViewDto> GetStudentResultsAsync(int? studentId, int? examId, int userId, string roleCode, CancellationToken ct = default)
    {
        var targetId = await ResolveStudentIdAsync(studentId, userId, roleCode, ct);
        return await _repo.GetStudentResultsAsync(targetId, examId, userId, roleCode, ct);
    }

    private async Task<int> ResolveStudentIdAsync(int? studentId, int userId, string roleCode, CancellationToken ct)
    {
        if (roleCode is "STU" or "PAR" && _portal is not null)
        {
            var dash = await _portal.GetDashboardAsync(studentId, userId, roleCode, ct);
            if (dash.Student is not null)
                return dash.Student.StudentId;
        }
        if (studentId is > 0)
            return studentId.Value;

        throw DomainException.Validation("StudentId is required.", "STUDENT_ID_REQUIRED");
    }

    public Task<ExamAnalyticsDto> GetExamAnalyticsAsync(int examId, CancellationToken ct = default) =>
        _repo.GetExamAnalyticsAsync(examId, ct);

    public Task<List<RevaluationDto>> ListRevaluationsAsync(int? examId, string? statusFilter, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListRevaluationsAsync(examId, statusFilter, userId, roleCode, ct);

    public Task<int> SubmitRevaluationAsync(RevaluationSubmitRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.MarkId <= 0)
            throw DomainException.Validation("Valid MarkId is required for revaluation request.", "MARK_ID_REQUIRED");
        return _repo.SubmitRevaluationAsync(request, userId, roleCode, actingUserName, correlationId, ct);
    }

    public Task DecideRevaluationAsync(int revaluationId, RevaluationDecideRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DecideRevaluationAsync(revaluationId, request, userId, roleCode, actingUserName, correlationId, ct);

    public Task<List<StudentBacklogDto>> ListBacklogsAsync(
        int? programId, int? studentId, string? status, int? targetExamId, bool allowOneTimeClearance, int userId, CancellationToken ct = default) =>
        _repo.ListBacklogsAsync(programId, studentId, status, targetExamId, allowOneTimeClearance, userId, ct);

    public Task<int> SeedBacklogsAsync(int? programId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.SeedBacklogsAsync(programId, userId, actingUserName, correlationId, ct);

    public Task<int> RegisterBacklogsAsync(BacklogRegisterRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.TargetExamId <= 0 || request.BacklogIds.Count == 0)
            throw DomainException.Validation("Target exam and at least one backlog subject must be selected.", "BACKLOG_SELECTION_REQUIRED");
        return _repo.RegisterBacklogsAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<int> DropBacklogRegistrationAsync(List<long> backlogIds, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (backlogIds.Count == 0)
            throw DomainException.Validation("Select at least one registered backlog to drop.", "BACKLOG_IDS_REQUIRED");
        return _repo.DropBacklogRegistrationAsync(backlogIds, userId, actingUserName, correlationId, ct);
    }
}
