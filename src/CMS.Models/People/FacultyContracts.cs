namespace CMS.Models.Faculty;

public sealed class EmployeeListItemDto
{
    public int EmployeeId { get; set; }
    public string EmployeeCode { get; set; } = string.Empty;
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public int DepartmentId { get; set; }
    public string DepartmentCode { get; set; } = string.Empty;
    public string DepartmentName { get; set; } = string.Empty;
    public string Designation { get; set; } = string.Empty;
    public DateTime JoiningDate { get; set; }
    public decimal ExperienceYears { get; set; }
    public string EmployeeType { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
}

public sealed class EmployeeCreateRequest
{
    public string EmployeeCode { get; set; } = string.Empty;
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public DateTime DOB { get; set; } = new(1990, 1, 1);
    public string Gender { get; set; } = "Male";
    public int DepartmentId { get; set; }
    public string Designation { get; set; } = "Assistant Professor";
    public DateTime JoiningDate { get; set; } = DateTime.Today;
    public decimal ExperienceYears { get; set; } = 1;
    public string EmployeeType { get; set; } = "Teaching";
    public bool CreatePortalLogin { get; set; } = true;
    public string PortalRoleCode { get; set; } = "FAC";
    public string? PortalUserName { get; set; }
    public string? TempPassword { get; set; }
}

public sealed class EmployeeCreateResult
{
    public int EmployeeId { get; set; }
    public string EmployeeCode { get; set; } = string.Empty;
    public string FullName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string DepartmentCode { get; set; } = string.Empty;
    public string Designation { get; set; } = string.Empty;
    public string EmployeeType { get; set; } = string.Empty;
    public bool LoginCreated { get; set; }
    public string? PortalRoleCode { get; set; }
    public string? PortalUserName { get; set; }
    public string? TempPassword { get; set; }
}

public sealed class SubjectAllocationViewDto
{
    public int AllocationId { get; set; }
    public int AcademicYearId { get; set; }
    public int EmployeeId { get; set; }
    public string EmployeeCode { get; set; } = string.Empty;
    public string FacultyName { get; set; } = string.Empty;
    public int CourseId { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public int SectionId { get; set; }
    public string SectionName { get; set; } = string.Empty;
    public string ProgramCode { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public byte WeeklyHours { get; set; }
}

public sealed class SubjectAllocationRequest
{
    public int AcademicYearId { get; set; }
    public int EmployeeId { get; set; }
    public int CourseId { get; set; }
    public int SectionId { get; set; }
    public byte WeeklyHours { get; set; } = 4;
}

public sealed class LeaveApplicationViewDto
{
    public int LeaveId { get; set; }
    public int EmployeeId { get; set; }
    public string EmployeeCode { get; set; } = string.Empty;
    public string EmployeeName { get; set; } = string.Empty;
    public string DepartmentCode { get; set; } = string.Empty;
    public int LeaveTypeId { get; set; }
    public string LeaveTypeCode { get; set; } = string.Empty;
    public string LeaveTypeName { get; set; } = string.Empty;
    public DateTime FromDate { get; set; }
    public DateTime ToDate { get; set; }
    public decimal Days { get; set; }
    public string Reason { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public DateTime? DecisionOn { get; set; }
}

public sealed class LeaveApplyRequest
{
    public int EmployeeId { get; set; }
    public int LeaveTypeId { get; set; }
    public DateTime FromDate { get; set; } = DateTime.Today.AddDays(1);
    public DateTime ToDate { get; set; } = DateTime.Today.AddDays(1);
    public decimal Days { get; set; } = 1;
    public string Reason { get; set; } = string.Empty;
}

public sealed class LeaveDecideRequest
{
    public string Decision { get; set; } = string.Empty; // Approved | Rejected | Cancelled
    public string? Remarks { get; set; }
}
