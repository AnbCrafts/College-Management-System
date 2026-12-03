using CMS.Models.Core;

namespace CMS.Models.Students;

public class Students : AuditableDto
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string? RollNo { get; set; }
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public DateTime DOB { get; set; }
    public string Gender { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public string Address { get; set; } = string.Empty;
    public string? PhotoPath { get; set; }
    public byte[]? NationalIdEncrypted { get; set; }
    public int ProgramId { get; set; }
    public int BatchId { get; set; }
    public int? SectionId { get; set; }
    public byte CurrentSemesterNo { get; set; }
    public string Status { get; set; } = string.Empty;
    public int? ApplicationId { get; set; }
    public DateTime AdmissionDate { get; set; }
    public DateTime ConsentGivenOn { get; set; }
}

public class Guardians : AuditableDto
{
    public int GuardianId { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Relation { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public string? Email { get; set; }
    public string? Occupation { get; set; }
    public int? UserId { get; set; }
}

public class StudentGuardians : AuditableDto
{
    public int StudentId { get; set; }
    public int GuardianId { get; set; }
    public bool IsPrimary { get; set; }
}

public class StudentDocuments : AuditableDto
{
    public int StudentDocumentId { get; set; }
    public int StudentId { get; set; }
    public string DocType { get; set; } = string.Empty;
    public string FileName { get; set; } = string.Empty;
    public string StoredPath { get; set; } = string.Empty;
    public string MimeType { get; set; } = string.Empty;
    public int SizeBytes { get; set; }
}

public class StudentAcademicHistory : AuditableDto
{
    public int HistoryId { get; set; }
    public int StudentId { get; set; }
    public string Institution { get; set; } = string.Empty;
    public string Qualification { get; set; } = string.Empty;
    public short YearOfPassing { get; set; }
    public decimal MarksPercent { get; set; }
}

public class StudentEnrollments : AuditableDto
{
    public int EnrollmentId { get; set; }
    public int StudentId { get; set; }
    public int AcademicYearId { get; set; }
    public byte SemesterNo { get; set; }
    public int SectionId { get; set; }
    public string Status { get; set; } = string.Empty;
}

public class Promotions : AuditableDto
{
    public int PromotionId { get; set; }
    public int StudentId { get; set; }
    public byte FromSemesterNo { get; set; }
    public byte ToSemesterNo { get; set; }
    public int AcademicYearId { get; set; }
    public string Outcome { get; set; } = string.Empty;
    public string? Remarks { get; set; }
}

public class ProfileUpdateRequests : AuditableDto
{
    public int RequestId { get; set; }
    public int StudentId { get; set; }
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
}
