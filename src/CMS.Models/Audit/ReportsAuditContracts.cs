namespace CMS.Models.ReportsAudit;

public sealed class AdminKpiDto
{
    public int ActiveStudents { get; set; }
    public int ActiveEmployees { get; set; }
    public int TotalApplications { get; set; }
    public int AdmittedApplications { get; set; }
    public decimal TotalFeeDemanded { get; set; }
    public decimal TotalFeeCollected { get; set; }
    public decimal TotalFeePending { get; set; }
    public decimal? OverallAttendancePercent { get; set; }
    public int PublishedExams { get; set; }
    public int OpenGrievances { get; set; }
    public int AvailableBookCopies { get; set; }
    public int HostelOccupiedBeds { get; set; }
    public int TransportActiveRiders { get; set; }
}

public sealed class ProgramEnrolmentFinanceRow
{
    public int ProgramId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public int ActiveStudents { get; set; }
    public decimal FeeCollected { get; set; }
    public decimal FeePending { get; set; }
}

public sealed class MonthlyCollectionTrendRow
{
    public string YearMonth { get; set; } = string.Empty;
    public int ReceiptCount { get; set; }
    public decimal TotalCollected { get; set; }
}

public sealed class AdmissionsFunnelRow
{
    public string Status { get; set; } = string.Empty;
    public int ApplicationCount { get; set; }
}

public sealed class AdminDashboardDto
{
    public AdminKpiDto Kpis { get; set; } = new();
    public List<ProgramEnrolmentFinanceRow> ProgramStats { get; set; } = [];
    public List<MonthlyCollectionTrendRow> MonthlyCollectionTrend { get; set; } = [];
    public List<AdmissionsFunnelRow> AdmissionsFunnel { get; set; } = [];
}

public sealed class StudentStrengthReportRow
{
    public string DepartmentCode { get; set; } = string.Empty;
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public byte CurrentSemesterNo { get; set; }
    public int TotalActive { get; set; }
    public int MaleCount { get; set; }
    public int FemaleCount { get; set; }
    public int GenCount { get; set; }
    public int ObcCount { get; set; }
    public int ScCount { get; set; }
    public int StCount { get; set; }
}

public sealed class AttendanceComplianceRow
{
    public string ProgramCode { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public string SectionName { get; set; } = string.Empty;
    public int SessionsHeld { get; set; }
    public decimal? AverageAttendancePercent { get; set; }
}

public sealed class ExamPerformanceReportRow
{
    public int ExamId { get; set; }
    public string ExamName { get; set; } = string.Empty;
    public string ProgramCode { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public string Status { get; set; } = string.Empty;
    public int TotalResults { get; set; }
    public int PassedCount { get; set; }
    public int FailedCount { get; set; }
    public decimal? PassPercent { get; set; }
    public decimal? AverageSgpa { get; set; }
}

public sealed class PayrollExportRow
{
    public string EmployeeCode { get; set; } = string.Empty;
    public string EmployeeName { get; set; } = string.Empty;
    public string DepartmentCode { get; set; } = string.Empty;
    public string Designation { get; set; } = string.Empty;
    public string EmployeeType { get; set; } = string.Empty;
    public string Month { get; set; } = string.Empty;
    public int TotalCalendarDays { get; set; }
    public int WorkingDays { get; set; }
    public int Holidays { get; set; }
    public decimal PresentDays { get; set; }
    public decimal PaidLeaveDays { get; set; }
    public decimal UnpaidLopDays { get; set; }
    public decimal PayableDays { get; set; }
}

public sealed class AuditLogItemDto
{
    public long AuditId { get; set; }
    public string Entity { get; set; } = string.Empty;
    public string EntityId { get; set; } = string.Empty;
    public string Action { get; set; } = string.Empty;
    public string? OldValue { get; set; }
    public string? NewValue { get; set; }
    public int? UserId { get; set; }
    public string? ActorUserName { get; set; }
    public Guid? CorrelationId { get; set; }
    public string? IpAddress { get; set; }
    public DateTime Timestamp { get; set; }
    public string? CreatedBy { get; set; }
    public string? Logs { get; set; }
}
