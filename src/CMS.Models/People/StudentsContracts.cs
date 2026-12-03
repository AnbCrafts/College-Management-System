namespace CMS.Models.Students;

public sealed class StudentListItemDto
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string? RollNo { get; set; }
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public int ProgramId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public string DepartmentCode { get; set; } = string.Empty;
    public int BatchId { get; set; }
    public string BatchName { get; set; } = string.Empty;
    public int? SectionId { get; set; }
    public string? SectionName { get; set; }
    public byte CurrentSemesterNo { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime AdmissionDate { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class StudentSearchFilter : Core.PagedRequest
{
    public int? ProgramId { get; set; }
    public int? BatchId { get; set; }
    public int? SectionId { get; set; }
    public string? Status { get; set; }
}

public sealed class StudentAttendanceSummaryDto
{
    public int CourseId { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public int TotalClasses { get; set; }
    public int AttendedClasses { get; set; }
    public decimal AttendancePercent { get; set; }
}

public sealed class StudentFeeSummaryDto
{
    public long DemandId { get; set; }
    public string Term { get; set; } = string.Empty;
    public string FeeHeadCode { get; set; } = string.Empty;
    public string FeeHeadName { get; set; } = string.Empty;
    public decimal Amount { get; set; }
    public decimal BalanceDue { get; set; }
    public DateTime DueDate { get; set; }
    public string Status { get; set; } = string.Empty;
}

public sealed class StudentResultSummaryDto
{
    public long ResultId { get; set; }
    public int ExamId { get; set; }
    public string ExamName { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public decimal TotalMarks { get; set; }
    public decimal Percentage { get; set; }
    public decimal Sgpa { get; set; }
    public decimal Cgpa { get; set; }
    public string ResultStatus { get; set; } = string.Empty;
    public int BacklogCount { get; set; }
}

public sealed class Student360Dto
{
    public StudentListItemDto Profile { get; set; } = new();
    public DateTime DOB { get; set; }
    public string Gender { get; set; } = string.Empty;
    public string Address { get; set; } = string.Empty;
    public string DepartmentName { get; set; } = string.Empty;
    public List<Guardians> Guardians { get; set; } = [];
    public List<StudentAcademicHistory> AcademicHistory { get; set; } = [];
    public List<StudentDocuments> Documents { get; set; } = [];
    public List<StudentAttendanceSummaryDto> Attendance { get; set; } = [];
    public List<StudentResultSummaryDto> Results { get; set; } = [];
    public List<StudentFeeSummaryDto> FeeDemands { get; set; } = [];
}

public sealed class PromotionExecuteRequest
{
    public int FromYearId { get; set; }
    public int ToYearId { get; set; }
    public byte ToSemesterNo { get; set; }
    public int? ToSectionId { get; set; }
    public string Outcome { get; set; } = "Promoted";
    public int MaxAllowedBacklogs { get; set; } = 4;
    public bool RequireClearDues { get; set; } = true;
    public bool PreviewOnly { get; set; } = true;
    public string? Remarks { get; set; }
    public List<int> StudentIds { get; set; } = [];
}

public sealed class PromotionEvaluationRowDto
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string FullName { get; set; } = string.Empty;
    public byte FromSemesterNo { get; set; }
    public decimal OutstandingDues { get; set; }
    public int LatestBacklogs { get; set; }
    public bool IsEligible { get; set; }
    public string? HoldReason { get; set; }
}

public sealed class StudentStatusUpdateRequest
{
    public string Status { get; set; } = string.Empty;
    public string? Remarks { get; set; }
}
