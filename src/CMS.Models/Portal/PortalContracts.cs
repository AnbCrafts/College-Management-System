namespace CMS.Models.Portal;

public sealed class PortalWardDto
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string StudentName { get; set; } = string.Empty;
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public byte CurrentSemesterNo { get; set; }
    public string? SectionName { get; set; }
    public bool IsPrimary { get; set; }
}

public sealed class PortalStudentSummaryDto
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string? RollNo { get; set; }
    public string StudentName { get; set; } = string.Empty;
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public byte CurrentSemesterNo { get; set; }
    public string? SectionName { get; set; }
    public string Status { get; set; } = string.Empty;
}

public sealed class PortalTodaySlotDto
{
    public byte PeriodNo { get; set; }
    public TimeSpan StartTime { get; set; }
    public TimeSpan EndTime { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public string? FacultyName { get; set; }
    public string RoomCode { get; set; } = string.Empty;
}

public sealed class PortalCourseAttendanceDto
{
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public int TotalClasses { get; set; }
    public int AttendedClasses { get; set; }
    public decimal AttendancePercent { get; set; }
}

public sealed class PortalLatestResultDto
{
    public int ResultId { get; set; }
    public string ExamName { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public decimal Sgpa { get; set; }
    public decimal Cgpa { get; set; }
    public string ResultStatus { get; set; } = string.Empty;
    public byte BacklogCount { get; set; }
    public DateTime? PublishedOn { get; set; }
}

public sealed class PortalFeeDueOverviewDto
{
    public decimal TotalBalanceDue { get; set; }
    public DateTime? NextDueDate { get; set; }
}

public sealed class PortalNoticeItemDto
{
    public int NoticeId { get; set; }
    public string Title { get; set; } = string.Empty;
    public DateTime PublishOn { get; set; }
    public string? AttachmentPath { get; set; }
}

public sealed class PortalDashboardDto
{
    public PortalStudentSummaryDto? Student { get; set; }
    public List<PortalTodaySlotDto> TodayTimetable { get; set; } = [];
    public List<PortalCourseAttendanceDto> CourseAttendance { get; set; } = [];
    public List<PortalLatestResultDto> LatestResults { get; set; } = [];
    public PortalFeeDueOverviewDto FeeSummary { get; set; } = new();
    public List<PortalNoticeItemDto> RecentNotices { get; set; } = [];

    public decimal OverallAttendancePercent => CourseAttendance.Sum(c => c.TotalClasses) == 0
        ? 0m
        : Math.Round(100m * CourseAttendance.Sum(c => c.AttendedClasses) / CourseAttendance.Sum(c => c.TotalClasses), 2);
}

public sealed class PortalReceiptDownloadDto
{
    public long PaymentId { get; set; }
    public string ReceiptNo { get; set; } = string.Empty;
    public decimal TotalAmount { get; set; }
    public DateTime PaymentDate { get; set; }
    public string Mode { get; set; } = string.Empty;
}

public sealed class PortalHallTicketDownloadDto
{
    public int HallTicketId { get; set; }
    public int ExamId { get; set; }
    public string ExamName { get; set; } = string.Empty;
    public string HallTicketNo { get; set; } = string.Empty;
    public DateTime GeneratedOn { get; set; }
}

public sealed class PortalGradeCardDownloadDto
{
    public int ResultId { get; set; }
    public int ExamId { get; set; }
    public string ExamName { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public decimal Sgpa { get; set; }
    public decimal Cgpa { get; set; }
    public string ResultStatus { get; set; } = string.Empty;
    public DateTime? PublishedOn { get; set; }
}

public sealed class PortalDownloadsDto
{
    public List<PortalReceiptDownloadDto> Receipts { get; set; } = [];
    public List<PortalHallTicketDownloadDto> HallTickets { get; set; } = [];
    public List<PortalGradeCardDownloadDto> GradeCards { get; set; } = [];
}

public sealed class ProfileUpdateRequestDto
{
    public int RequestId { get; set; }
    public int StudentId { get; set; }
    public string? EnrolmentNo { get; set; }
    public string? StudentName { get; set; }
    public int RequestedByUserId { get; set; }
    public string FieldName { get; set; } = string.Empty;
    public string? OldValue { get; set; }
    public string NewValue { get; set; } = string.Empty;
    public string? SupportingDocPath { get; set; }
    public string? Reason { get; set; }
    public string Status { get; set; } = string.Empty;
    public int? ReviewedBy { get; set; }
    public DateTime? ReviewedOn { get; set; }
    public string? ReviewRemarks { get; set; }
    public DateTime CreatedAt { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class SubmitProfileUpdateRequestDto
{
    public int? StudentId { get; set; }
    public string FieldName { get; set; } = string.Empty;
    public string NewValue { get; set; } = string.Empty;
    public string? SupportingDocPath { get; set; }
    public string? Reason { get; set; }
}

public sealed class DecideProfileUpdateRequestDto
{
    public string Decision { get; set; } = "Approved";
    public string? ReviewRemarks { get; set; }
    public byte[]? RowVersion { get; set; }
}
