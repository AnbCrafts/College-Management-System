using CMS.Models.Core;

namespace CMS.Models.Admissions;

public class Applications : AuditableDto
{
    public int ApplicationId { get; set; }
    public string ApplicationNo { get; set; } = string.Empty;
    public int AcademicYearId { get; set; }
    public int ProgramId { get; set; }
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public DateTime DOB { get; set; }
    public string Gender { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public string Category { get; set; } = string.Empty;
    public string GuardianName { get; set; } = string.Empty;
    public string GuardianMobile { get; set; } = string.Empty;
    public string Address { get; set; } = string.Empty;
    public decimal PreviousMarksPercent { get; set; }
    public decimal? EntranceScore { get; set; }
    public string? SourceChannel { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime ConsentGivenOn { get; set; }
    public string? TrackingTokenHash { get; set; }
    public DateTime? SubmittedOn { get; set; }
    public long? ApplicationFeePaymentId { get; set; }
    public int? ConvertedStudentId { get; set; }
}

public class ApplicationDocuments : AuditableDto
{
    public int DocumentId { get; set; }
    public int ApplicationId { get; set; }
    public string DocType { get; set; } = string.Empty;
    public string FileName { get; set; } = string.Empty;
    public string StoredPath { get; set; } = string.Empty;
    public string MimeType { get; set; } = string.Empty;
    public int SizeBytes { get; set; }
}

public class ApplicationStatusHistory : AuditableDto
{
    public long HistoryId { get; set; }
    public int ApplicationId { get; set; }
    public string? FromStatus { get; set; }
    public string ToStatus { get; set; } = string.Empty;
    public string? Remarks { get; set; }
    public int? ChangedBy { get; set; }
    public DateTime ChangedOn { get; set; }
}

public class Quotas : AuditableDto
{
    public int QuotaId { get; set; }
    public int ProgramId { get; set; }
    public int AcademicYearId { get; set; }
    public string Category { get; set; } = string.Empty;
    public int Seats { get; set; }
}

public class MeritLists : AuditableDto
{
    public int MeritListId { get; set; }
    public int ProgramId { get; set; }
    public int AcademicYearId { get; set; }
    public string CriteriaJson { get; set; } = string.Empty;
    public DateTime GeneratedOn { get; set; }
    public string Status { get; set; } = string.Empty;
}

public class MeritListItems : AuditableDto
{
    public int MeritListItemId { get; set; }
    public int MeritListId { get; set; }
    public int ApplicationId { get; set; }
    public decimal Score { get; set; }
    public string Category { get; set; } = string.Empty;
    public string QuotaType { get; set; } = string.Empty;
}
