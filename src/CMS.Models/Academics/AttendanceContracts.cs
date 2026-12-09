namespace CMS.Models.Attendance;

public sealed class AttendanceMarkRow
{
    public int StudentId { get; set; }
    public string Status { get; set; } = "P"; // P | A | L | OD
    public string? Remarks { get; set; }
}

public sealed class SaveBulkAttendanceRequest
{
    public int AcademicYearId { get; set; }
    public int SectionId { get; set; }
    public int CourseId { get; set; }
    public int? EmployeeId { get; set; }
    public int PeriodId { get; set; }
    public DateTime SessionDate { get; set; } = DateTime.Today;
    public int? TimetableEntryId { get; set; }
    public decimal ThresholdPercent { get; set; } = 75.00m;
    public List<AttendanceMarkRow> Details { get; set; } = [];
}

public sealed class SaveBulkAttendanceResult
{
    public long SessionId { get; set; }
    public int AlertsQueued { get; set; }
}

public sealed class AttendanceShortageRowDto
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string? RollNo { get; set; }
    public string StudentName { get; set; } = string.Empty;
    public int TotalClasses { get; set; }
    public int AttendedClasses { get; set; }
    public decimal ActualPercent { get; set; }
    public decimal? CondonedPercent { get; set; }
    public decimal EffectivePercent { get; set; }
    public bool IsCondoned { get; set; }
}

public sealed class AttendanceEditRequestViewDto
{
    public int RequestId { get; set; }
    public long SessionId { get; set; }
    public DateTime SessionDate { get; set; }
    public int SectionId { get; set; }
    public string SectionName { get; set; } = string.Empty;
    public string CourseCode { get; set; } = string.Empty;
    public string RequestedByUserName { get; set; } = string.Empty;
    public string Reason { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; }
}

public sealed class SubmitEditRequestDto
{
    public long SessionId { get; set; }
    public string Reason { get; set; } = string.Empty;
}

public sealed class DecideEditRequestDto
{
    public string Decision { get; set; } = string.Empty; // Approved | Rejected
}

public sealed class OutboxNotificationItem
{
    public long NotificationId { get; set; }
    public int TenantId { get; set; } = 1;
    public int UserId { get; set; }
    public string Channel { get; set; } = string.Empty;
    public string Title { get; set; } = string.Empty;
    public string Message { get; set; } = string.Empty;
    public string? RecipientEmail { get; set; }
    public string? RecipientMobile { get; set; }
}

public sealed class BiometricPunchRowRequest
{
    public string EmployeeCode { get; set; } = string.Empty;
    public DateTime PunchTime { get; set; }
}

public sealed class BiometricSyncBatchRequest
{
    public string DeviceId { get; set; } = string.Empty;
    public string SourceType { get; set; } = "PushApi";
    public string BatchRef { get; set; } = string.Empty;
    public List<BiometricPunchRowRequest> Punches { get; set; } = [];
}

public sealed class BiometricSyncLogDto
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

public sealed class AttendanceSessionListItemDto
{
    public long SessionId { get; set; }
    public DateTime SessionDate { get; set; }
    public int SectionId { get; set; }
    public string SectionName { get; set; } = string.Empty;
    public string ProgramCode { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public int CourseId { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public int PeriodId { get; set; }
    public int PeriodNo { get; set; }
    public string StartTime { get; set; } = string.Empty;
    public string EndTime { get; set; } = string.Empty;
    public bool IsLocked { get; set; }
    public string MarkedByName { get; set; } = string.Empty;
    public int PresentCount { get; set; }
    public int AbsentCount { get; set; }
    public int LateCount { get; set; }
    public int OdCount { get; set; }
    public int TotalMarked { get; set; }
}

public sealed class AttendanceSessionDetailRowDto
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string? RollNo { get; set; }
    public string StudentName { get; set; } = string.Empty;
    public string Status { get; set; } = "P";
    public string? Remarks { get; set; }
}

public sealed class AttendanceSessionGridDto
{
    public long SessionId { get; set; }
    public DateTime SessionDate { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public string SectionName { get; set; } = string.Empty;
    public int PeriodNo { get; set; }
    public bool IsLocked { get; set; }
    public List<AttendanceSessionDetailRowDto> Details { get; set; } = [];
}
