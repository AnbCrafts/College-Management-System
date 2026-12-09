namespace CMS.Models.Exams;

public sealed class ExamTypeDto
{
    public int ExamTypeId { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Category { get; set; } = "SemesterEnd";
    public decimal WeightagePercent { get; set; }
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class ExamTypeUpsertRequest
{
    public int? ExamTypeId { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Category { get; set; } = "SemesterEnd";
    public decimal WeightagePercent { get; set; } = 100m;
    public byte[]? RowVersion { get; set; }
}

public sealed class ExamDto
{
    public int ExamId { get; set; }
    public int AcademicYearId { get; set; }
    public string AcademicYearName { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public int ProgramId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Status { get; set; } = "Draft";
    public byte[]? RowVersion { get; set; }
}

public sealed class ExamUpsertRequest
{
    public int? ExamId { get; set; }
    public int AcademicYearId { get; set; }
    public byte SemesterNo { get; set; } = 1;
    public int ProgramId { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Status { get; set; } = "Draft";
    public byte[]? RowVersion { get; set; }
}

public sealed class ExamScheduleDto
{
    public int ScheduleId { get; set; }
    public int ExamId { get; set; }
    public int CourseId { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public int ExamTypeId { get; set; }
    public string ExamTypeName { get; set; } = string.Empty;
    public string Category { get; set; } = string.Empty;
    public DateTime ExamDate { get; set; }
    public TimeSpan StartTime { get; set; }
    public TimeSpan EndTime { get; set; }
    public decimal MaxMarks { get; set; }
    public int? RoomId { get; set; }
    public string? RoomCode { get; set; }
    public int? InvigilatorEmployeeId { get; set; }
    public string? InvigilatorName { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class ExamScheduleUpsertRequest
{
    public int? ScheduleId { get; set; }
    public int ExamId { get; set; }
    public int CourseId { get; set; }
    public int ExamTypeId { get; set; }
    public DateTime ExamDate { get; set; } = DateTime.UtcNow.Date.AddDays(14);
    public TimeSpan StartTime { get; set; } = new(10, 0, 0);
    public TimeSpan EndTime { get; set; } = new(13, 0, 0);
    public decimal MaxMarks { get; set; } = 100m;
    public int? RoomId { get; set; }
    public int? InvigilatorEmployeeId { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class HallTicketGenerateRequest
{
    public int? ProgramId { get; set; }
    public bool RequireClearDues { get; set; } = true;
    public bool RequireMinAttendance { get; set; } = true;
    public decimal MinAttendancePercent { get; set; } = 75.00m;
}

public sealed class HallTicketExceptionDto
{
    public int HallTicketId { get; set; }
    public int? ExamId { get; set; }
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string? RollNo { get; set; }
    public string StudentName { get; set; } = string.Empty;
    public string? ProgramCode { get; set; }
    public bool IsEligible { get; set; }
    public string? WithheldReason { get; set; }
    public DateTime? GeneratedOn { get; set; }
}

public sealed class HallTicketGenerateResponse
{
    public int TotalCandidates { get; set; }
    public int EligibleCount { get; set; }
    public int WithheldCount { get; set; }
    public List<HallTicketExceptionDto> Exceptions { get; set; } = [];
}

public sealed class StudentHallTicketHeaderDto
{
    public int HallTicketId { get; set; }
    public string HallTicketNo { get; set; } = string.Empty;
    public bool IsEligible { get; set; }
    public string? WithheldReason { get; set; }
    public DateTime GeneratedOn { get; set; }
    public int ExamId { get; set; }
    public string ExamName { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string? RollNo { get; set; }
    public string StudentName { get; set; } = string.Empty;
    public string? PhotoPath { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
}

public sealed class HallTicketScheduleLineDto
{
    public int ScheduleId { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public DateTime ExamDate { get; set; }
    public TimeSpan StartTime { get; set; }
    public TimeSpan EndTime { get; set; }
    public string? RoomCode { get; set; }
}

public sealed class StudentHallTicketDto
{
    public StudentHallTicketHeaderDto? Header { get; set; }
    public List<HallTicketScheduleLineDto> Schedules { get; set; } = [];
}

public sealed class MarksGridRowDto
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string? RollNo { get; set; }
    public string StudentName { get; set; } = string.Empty;
    public decimal? MaxMarks { get; set; }
    public long? MarkId { get; set; }
    public decimal? MarksObtained { get; set; }
    public bool IsAbsent { get; set; }
    public bool IsMalpractice { get; set; }
    public bool IsLocked { get; set; }
    public int? ApprovedBy { get; set; }
    public DateTime? ApprovedOn { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class MarksCompletionStatusDto
{
    public int CourseId { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public int ExamTypeId { get; set; }
    public string ExamTypeName { get; set; } = string.Empty;
    public int EnteredCount { get; set; }
    public int LockedCount { get; set; }
    public int ApprovedCount { get; set; }
}

public sealed class MarkEntryRowRequest
{
    public int StudentId { get; set; }
    public decimal? MarksObtained { get; set; }
    public bool IsAbsent { get; set; }
    public bool IsMalpractice { get; set; }
}

public sealed class MarksSaveBulkRequest
{
    public int ExamId { get; set; }
    public int CourseId { get; set; }
    public int ExamTypeId { get; set; }
    public decimal? MaxMarks { get; set; }
    public List<MarkEntryRowRequest> Entries { get; set; } = [];
}

public sealed class MarksLockActionRequest
{
    public int ExamId { get; set; }
    public int CourseId { get; set; }
    public int ExamTypeId { get; set; }
    public int? SectionId { get; set; }
}

public sealed class ResultProcessRequest
{
    public int? ProgramId { get; set; }
    public byte? Semester { get; set; }
}

public sealed class StudentResultHeaderDto
{
    public int ResultId { get; set; }
    public int ExamId { get; set; }
    public string ExamName { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string? RollNo { get; set; }
    public string StudentName { get; set; } = string.Empty;
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public decimal TotalMarks { get; set; }
    public decimal Percentage { get; set; }
    public decimal Sgpa { get; set; }
    public decimal Cgpa { get; set; }
    public string ResultStatus { get; set; } = string.Empty;
    public byte BacklogCount { get; set; }
    public DateTime? PublishedOn { get; set; }
}

public sealed class StudentResultDetailDto
{
    public long ResultDetailId { get; set; }
    public int CourseId { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public decimal Credits { get; set; }
    public decimal InternalMarks { get; set; }
    public decimal ExternalMarks { get; set; }
    public decimal TotalMarks { get; set; }
    public string Grade { get; set; } = string.Empty;
    public decimal GradePoint { get; set; }
    public bool IsPass { get; set; }
}

public sealed class StudentResultViewDto
{
    public List<StudentResultHeaderDto> Results { get; set; } = [];
    public List<StudentResultDetailDto> Details { get; set; } = [];
}

public sealed class ExamAnalyticsOverviewDto
{
    public int TotalStudents { get; set; }
    public int PassedCount { get; set; }
    public int FailedCount { get; set; }
    public int WithheldCount { get; set; }
    public decimal PassPercent { get; set; }
    public decimal? AverageSgpa { get; set; }
}

public sealed class ExamGradeBucketDto
{
    public string Grade { get; set; } = string.Empty;
    public int SubjectGradeCount { get; set; }
}

public sealed class ExamSubjectPerformanceDto
{
    public int CourseId { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public int AppearedCount { get; set; }
    public int PassedCount { get; set; }
    public decimal PassPercent { get; set; }
    public decimal AverageMarks { get; set; }
}

public sealed class ExamTopperDto
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string StudentName { get; set; } = string.Empty;
    public decimal TotalMarks { get; set; }
    public decimal Percentage { get; set; }
    public decimal Sgpa { get; set; }
    public decimal Cgpa { get; set; }
}

public sealed class ExamAnalyticsDto
{
    public ExamAnalyticsOverviewDto Overview { get; set; } = new();
    public List<ExamGradeBucketDto> GradeDistribution { get; set; } = [];
    public List<ExamSubjectPerformanceDto> SubjectPerformance { get; set; } = [];
    public List<ExamTopperDto> Toppers { get; set; } = [];
}

public sealed class RevaluationDto
{
    public int RevaluationId { get; set; }
    public long MarkId { get; set; }
    public int ExamId { get; set; }
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string StudentName { get; set; } = string.Empty;
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public decimal OldMarks { get; set; }
    public decimal? NewMarks { get; set; }
    public string Status { get; set; } = string.Empty;
    public string? Remarks { get; set; }
    public int? DecisionBy { get; set; }
    public DateTime? DecisionOn { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class RevaluationSubmitRequest
{
    public long MarkId { get; set; }
    public string? Remarks { get; set; }
}

public sealed class RevaluationDecideRequest
{
    public string Decision { get; set; } = "Approved";
    public decimal? NewMarks { get; set; }
    public string? Remarks { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class StudentBacklogDto
{
    public long BacklogId { get; set; }
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string StudentName { get; set; } = string.Empty;
    public byte CurrentSemesterNo { get; set; }
    public string StudentStatus { get; set; } = string.Empty;
    public int ProgramId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public byte DurationSemesters { get; set; }
    public int CourseId { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public int OriginExamId { get; set; }
    public string OriginExamName { get; set; } = string.Empty;
    public byte FailedSemesterNo { get; set; }
    public byte EligibleFromSemesterNo { get; set; }
    public int AttemptCount { get; set; }
    public string Status { get; set; } = "Open";
    public int? RegisteredExamId { get; set; }
    public string? RegisteredExamName { get; set; }
    public int? ClearedExamId { get; set; }
    public string? ClearedExamName { get; set; }
    public DateTime? ClearedOn { get; set; }
    public bool IsOneTimeClearance { get; set; }
    public bool IsEligibleForTarget { get; set; }
    public string EligibilityNote { get; set; } = string.Empty;
}

public sealed class BacklogRegisterRequest
{
    public int TargetExamId { get; set; }
    public bool AllowOneTimeClearance { get; set; }
    public List<long> BacklogIds { get; set; } = [];
}

public sealed class BacklogActionResult
{
    public int AffectedCount { get; set; }
}
