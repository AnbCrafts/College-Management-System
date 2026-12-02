using CMS.Models.Core;

namespace CMS.Models.Exams;

public class ExamTypes : AuditableDto
{
    public int ExamTypeId { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Category { get; set; } = string.Empty;
    public decimal WeightagePercent { get; set; }
}

public class Exams : AuditableDto
{
    public int ExamId { get; set; }
    public int AcademicYearId { get; set; }
    public byte SemesterNo { get; set; }
    public int ProgramId { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
}

public class ExamSchedules : AuditableDto
{
    public int ScheduleId { get; set; }
    public int ExamId { get; set; }
    public int CourseId { get; set; }
    public int ExamTypeId { get; set; }
    public DateTime ExamDate { get; set; }
    public TimeSpan StartTime { get; set; }
    public TimeSpan EndTime { get; set; }
    public decimal MaxMarks { get; set; }
    public int? RoomId { get; set; }
    public int? InvigilatorEmployeeId { get; set; }
}

public class HallTickets : AuditableDto
{
    public int HallTicketId { get; set; }
    public int ExamId { get; set; }
    public int StudentId { get; set; }
    public string HallTicketNo { get; set; } = string.Empty;
    public bool IsEligible { get; set; }
    public string? WithheldReason { get; set; }
    public DateTime GeneratedOn { get; set; }
}

public class Marks : AuditableDto
{
    public long MarkId { get; set; }
    public int ExamId { get; set; }
    public int CourseId { get; set; }
    public int ExamTypeId { get; set; }
    public int? ExamScheduleId { get; set; }
    public int StudentId { get; set; }
    public decimal? MarksObtained { get; set; }
    public bool IsAbsent { get; set; }
    public bool IsMalpractice { get; set; }
    public bool IsLocked { get; set; }
    public int? EnteredBy { get; set; }
    public DateTime? EnteredOn { get; set; }
    public int? ApprovedBy { get; set; }
    public DateTime? ApprovedOn { get; set; }
}

public class Results : AuditableDto
{
    public int ResultId { get; set; }
    public int ExamId { get; set; }
    public int StudentId { get; set; }
    public decimal TotalMarks { get; set; }
    public decimal Sgpa { get; set; }
    public decimal Cgpa { get; set; }
    public string ResultStatus { get; set; } = string.Empty;
    public int BacklogCount { get; set; }
    public DateTime? PublishedOn { get; set; }
}

public class ResultDetails : AuditableDto
{
    public int ResultDetailId { get; set; }
    public int ResultId { get; set; }
    public int CourseId { get; set; }
    public decimal Credits { get; set; }
    public decimal InternalMarks { get; set; }
    public decimal ExternalMarks { get; set; }
    public decimal TotalMarks { get; set; }
    public string Grade { get; set; } = string.Empty;
    public decimal GradePoint { get; set; }
    public bool IsPass { get; set; }
}

public class Revaluations : AuditableDto
{
    public int RevaluationId { get; set; }
    public long MarkId { get; set; }
    public int RequestedBy { get; set; }
    public decimal OldMarks { get; set; }
    public decimal? NewMarks { get; set; }
    public string Status { get; set; } = string.Empty;
    public string? Remarks { get; set; }
    public int? DecisionBy { get; set; }
    public DateTime? DecisionOn { get; set; }
}
