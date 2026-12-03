using CMS.Models.Core;

namespace CMS.Models.Masters;

public class AcademicYears : AuditableDto
{
    public int AcademicYearId { get; set; }
    public string Name { get; set; } = string.Empty;
    public DateTime StartDate { get; set; }
    public DateTime EndDate { get; set; }
    public bool IsActive { get; set; }
}

public class GradeSchemes : AuditableDto
{
    public int GradeSchemeId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Regulation { get; set; } = string.Empty;
    public decimal PassMarksPercent { get; set; }
    public decimal? MinSubjectInternalPercent { get; set; }
    public decimal? MinSubjectExternalPercent { get; set; }
    public bool IsDefault { get; set; }
    public int? EffectiveFromAcademicYearId { get; set; }
}

public class GradeSchemeDetails : AuditableDto
{
    public int GradeSchemeDetailId { get; set; }
    public int GradeSchemeId { get; set; }
    public string Grade { get; set; } = string.Empty;
    public decimal MinPercent { get; set; }
    public decimal MaxPercent { get; set; }
    public decimal GradePoint { get; set; }
    public bool IsPassGrade { get; set; }
    public string Description { get; set; } = string.Empty;
}

public class Semesters : AuditableDto
{
    public int SemesterId { get; set; }
    public int AcademicYearId { get; set; }
    public byte SemesterNo { get; set; }
    public string Name { get; set; } = string.Empty;
    public DateTime StartDate { get; set; }
    public DateTime EndDate { get; set; }
}

public class Departments : AuditableDto
{
    public int DepartmentId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public int? HodEmployeeId { get; set; }
}

public class Programs : AuditableDto
{
    public int ProgramId { get; set; }
    public int DepartmentId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Level { get; set; } = string.Empty;
    public byte DurationSemesters { get; set; }
    public int GradeSchemeId { get; set; }
}

public class Courses : AuditableDto
{
    public int CourseId { get; set; }
    public int ProgramId { get; set; }
    public byte SemesterNo { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public decimal Credits { get; set; }
    public string CourseType { get; set; } = string.Empty;
    public decimal MaxInternalMarks { get; set; }
    public decimal MaxExternalMarks { get; set; }
    public decimal PassMarksPercent { get; set; }
    public bool IsElective { get; set; }
}

public class Sections : AuditableDto
{
    public int SectionId { get; set; }
    public int ProgramId { get; set; }
    public int AcademicYearId { get; set; }
    public byte SemesterNo { get; set; }
    public string Name { get; set; } = string.Empty;
    public int Capacity { get; set; }
}

public class Batches : AuditableDto
{
    public int BatchId { get; set; }
    public int ProgramId { get; set; }
    public short AdmissionYear { get; set; }
    public string Name { get; set; } = string.Empty;
}

public class Holidays : AuditableDto
{
    public int HolidayId { get; set; }
    public int AcademicYearId { get; set; }
    public DateTime HolidayDate { get; set; }
    public string Title { get; set; } = string.Empty;
}

public class InstitutionProfile : AuditableDto
{
    public int InstitutionId { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Address { get; set; } = string.Empty;
    public string? LogoPath { get; set; }
    public string Email { get; set; } = string.Empty;
    public string Phone { get; set; } = string.Empty;
    public string? Website { get; set; }
    public string PrimaryColorHex { get; set; } = string.Empty;
    public string Settings { get; set; } = string.Empty;
}
