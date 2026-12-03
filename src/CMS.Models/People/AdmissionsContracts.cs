namespace CMS.Models.Admissions;

public sealed class PublicApplicationRequest
{
    public int AcademicYearId { get; set; }
    public int ProgramId { get; set; }
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public DateTime DOB { get; set; } = new(2007, 1, 1);
    public string Gender { get; set; } = "Female";
    public string Email { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public string Category { get; set; } = "General";
    public string GuardianName { get; set; } = string.Empty;
    public string GuardianMobile { get; set; } = string.Empty;
    public string Address { get; set; } = string.Empty;
    public decimal PreviousMarksPercent { get; set; }
    public decimal? EntranceScore { get; set; }
    public bool DpdpConsentGiven { get; set; }
}

public sealed class ApplicationCreatedResponse
{
    public int ApplicationId { get; set; }
    public string ApplicationNo { get; set; } = string.Empty;
    public string Status { get; set; } = "PaymentPending";
    public string ApplicationToken { get; set; } = string.Empty;
}

public sealed class ApplicationListItemDto
{
    public int ApplicationId { get; set; }
    public string ApplicationNo { get; set; } = string.Empty;
    public int AcademicYearId { get; set; }
    public string AcademicYearName { get; set; } = string.Empty;
    public int ProgramId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public string Category { get; set; } = string.Empty;
    public decimal PreviousMarksPercent { get; set; }
    public decimal? EntranceScore { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime? SubmittedOn { get; set; }
    public int? ConvertedStudentId { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class ApplicationSearchFilter : Core.PagedRequest
{
    public int? AcademicYearId { get; set; }
    public int? ProgramId { get; set; }
    public string? Status { get; set; }
    public string? Category { get; set; }
}

public sealed class ApplicationDetailDto
{
    public Applications Application { get; set; } = new();
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public string AcademicYearName { get; set; } = string.Empty;
    public List<ApplicationDocuments> Documents { get; set; } = [];
    public List<ApplicationStatusHistory> History { get; set; } = [];
}

public sealed class PublicTrackDto
{
    public int ApplicationId { get; set; }
    public string ApplicationNo { get; set; } = string.Empty;
    public string MaskedName { get; set; } = string.Empty;
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public string AcademicYearName { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public DateTime? SubmittedOn { get; set; }
    public List<ApplicationStatusHistory> History { get; set; } = [];
}

public sealed class ApplicationTransitionRequest
{
    public string ToStatus { get; set; } = string.Empty;
    public string? Remarks { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class MeritListGenerateRequest
{
    public int ProgramId { get; set; }
    public int AcademicYearId { get; set; }
    public decimal MarksWeight { get; set; } = 0.70m;
    public decimal EntranceWeight { get; set; } = 0.30m;
    public string Status { get; set; } = "Published";
}

public sealed class MeritListHeaderDto
{
    public int MeritListId { get; set; }
    public int ProgramId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public int AcademicYearId { get; set; }
    public string AcademicYearName { get; set; } = string.Empty;
    public DateTime GeneratedOn { get; set; }
    public string Status { get; set; } = string.Empty;
}

public sealed class MeritListRankItemDto
{
    public int MeritListItemId { get; set; }
    public int Rank { get; set; }
    public decimal Score { get; set; }
    public string Category { get; set; } = string.Empty;
    public string QuotaType { get; set; } = string.Empty;
    public int ApplicationId { get; set; }
    public string ApplicationNo { get; set; } = string.Empty;
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public decimal PreviousMarksPercent { get; set; }
    public decimal? EntranceScore { get; set; }
    public string ApplicationStatus { get; set; } = string.Empty;
}

public sealed class MeritListDetailDto
{
    public MeritListHeaderDto Header { get; set; } = new();
    public List<MeritListRankItemDto> Items { get; set; } = [];
}

public sealed class ConfirmAdmissionRequest
{
    public int BatchId { get; set; }
    public int SectionId { get; set; }
    public string? TemporaryPassword { get; set; }
}

public sealed class ConfirmAdmissionResponse
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
}
