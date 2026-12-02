using CMS.Models.Core;

namespace CMS.Models.Faculty;

public class Employees : AuditableDto
{
    public int EmployeeId { get; set; }
    public string EmployeeCode { get; set; } = string.Empty;
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public DateTime DOB { get; set; }
    public string Gender { get; set; } = string.Empty;
    public int DepartmentId { get; set; }
    public string Designation { get; set; } = string.Empty;
    public DateTime JoiningDate { get; set; }
    public decimal ExperienceYears { get; set; }
    public string EmployeeType { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
}

public class Qualifications : AuditableDto
{
    public int QualificationId { get; set; }
    public int EmployeeId { get; set; }
    public string Degree { get; set; } = string.Empty;
    public string University { get; set; } = string.Empty;
}

public class SubjectAllocations : AuditableDto
{
    public int AllocationId { get; set; }
    public int EmployeeId { get; set; }
    public int CourseId { get; set; }
    public int SectionId { get; set; }
    public int AcademicYearId { get; set; }
    public byte WeeklyHours { get; set; }
}

public class LeaveTypes : AuditableDto
{
    public int LeaveTypeId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public decimal AnnualQuota { get; set; }
}

public class LeaveApplications : AuditableDto
{
    public int LeaveId { get; set; }
    public int EmployeeId { get; set; }
    public int LeaveTypeId { get; set; }
    public DateTime FromDate { get; set; }
    public DateTime ToDate { get; set; }
    public decimal Days { get; set; }
    public string Reason { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int? ApprovedBy { get; set; }
    public DateTime? DecisionOn { get; set; }
}

public class LeaveBalances : AuditableDto
{
    public int LeaveBalanceId { get; set; }
    public int EmployeeId { get; set; }
    public int LeaveTypeId { get; set; }
    public int AcademicYearId { get; set; }
    public decimal Balance { get; set; }
}

public class FeedbackCycles : AuditableDto
{
    public int CycleId { get; set; }
    public int AcademicYearId { get; set; }
    public byte SemesterNo { get; set; }
    public string Name { get; set; } = string.Empty;
    public DateTime StartDate { get; set; }
    public DateTime EndDate { get; set; }
    public bool IsActive { get; set; }
    public string QuestionsJson { get; set; } = string.Empty;
}

public class FeedbackSubmissions : AuditableDto
{
    public long SubmissionId { get; set; }
    public int CycleId { get; set; }
    public int StudentId { get; set; }
    public int CourseId { get; set; }
    public int EmployeeId { get; set; }
    public DateTime SubmittedOn { get; set; }
}

public class FeedbackResponses : AuditableDto
{
    public long ResponseId { get; set; }
    public int CycleId { get; set; }
    public int CourseId { get; set; }
    public int EmployeeId { get; set; }
    public int? SectionId { get; set; }
    public string RatingsJson { get; set; } = string.Empty;
    public decimal OverallRating { get; set; }
    public string? Comments { get; set; }
    public DateTime SubmittedDate { get; set; }
}
