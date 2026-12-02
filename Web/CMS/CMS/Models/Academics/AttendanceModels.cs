using CMS.Models.Core;

namespace CMS.Models.Attendance;

public class AttendanceSessions : AuditableDto
{
    public long SessionId { get; set; }
    public int AcademicYearId { get; set; }
    public int SectionId { get; set; }
    public int CourseId { get; set; }
    public int EmployeeId { get; set; }
    public int PeriodId { get; set; }
    public DateTime SessionDate { get; set; }
    public int? TimetableEntryId { get; set; }
    public bool IsLocked { get; set; }
}

public class AttendanceDetails : AuditableDto
{
    public long SessionId { get; set; }
    public int StudentId { get; set; }
    public string Status { get; set; } = string.Empty;
    public string? Remarks { get; set; }
}

public class AttendanceEditRequests : AuditableDto
{
    public int RequestId { get; set; }
    public long SessionId { get; set; }
    public int RequestedBy { get; set; }
    public string Reason { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int? ApprovedBy { get; set; }
    public DateTime? DecisionOn { get; set; }
}

public class AttendanceAlerts : AuditableDto
{
    public long AlertId { get; set; }
    public int StudentId { get; set; }
    public int CourseId { get; set; }
    public decimal RecordedPercent { get; set; }
    public decimal ThresholdPercent { get; set; }
    public DateTime NotifiedOn { get; set; }
}

public class AttendanceCondonations : AuditableDto
{
    public int CondonationId { get; set; }
    public int StudentId { get; set; }
    public int AcademicYearId { get; set; }
    public byte SemesterNo { get; set; }
    public int? CourseId { get; set; }
    public decimal RecordedPercent { get; set; }
    public decimal CondonedPercent { get; set; }
    public string Reason { get; set; } = string.Empty;
    public string? SupportingDocPath { get; set; }
    public string Status { get; set; } = string.Empty;
    public int RequestedBy { get; set; }
    public int? ApprovedBy { get; set; }
    public DateTime? DecisionOn { get; set; }
    public string? Remarks { get; set; }
}

public class BiometricSyncLogs : AuditableDto
{
    public long SyncLogId { get; set; }
    public string DeviceId { get; set; } = string.Empty;
    public string SourceType { get; set; } = string.Empty;
    public string BatchRef { get; set; } = string.Empty;
    public DateTime? WatermarkTimestamp { get; set; }
    public int RecordsRead { get; set; }
    public int RecordsInserted { get; set; }
    public int RecordsSkippedDuplicate { get; set; }
    public int RecordsFailed { get; set; }
    public string Status { get; set; } = string.Empty;
    public string? ErrorSummary { get; set; }
    public DateTime SyncedOn { get; set; }
}

public class EmployeeAttendance : AuditableDto
{
    public long EmployeeAttendanceId { get; set; }
    public int EmployeeId { get; set; }
    public DateTime AttendanceDate { get; set; }
    public DateTime? InTime { get; set; }
    public DateTime? OutTime { get; set; }
    public string? WorkMinutes { get; set; }
    public string Status { get; set; } = string.Empty;
    public string? DeviceId { get; set; }
    public long? LastSyncLogId { get; set; }
}

public class BiometricRawPunches : AuditableDto
{
    public long PunchId { get; set; }
    public string DeviceId { get; set; } = string.Empty;
    public string DeviceEmployeeCode { get; set; } = string.Empty;
    public int? EmployeeId { get; set; }
    public DateTime PunchTime { get; set; }
    public long SyncLogId { get; set; }
}
