namespace CMS.Models.Masters;

public sealed class MasterCatalogRequest
{
    public int? RecordId { get; set; }
    public string PayloadJson { get; set; } = "{}";
    public byte[]? RowVersion { get; set; }
}

public sealed class AcademicYearDto
{
    public int AcademicYearId { get; set; }
    public string Name { get; set; } = string.Empty;
    public DateTime StartDate { get; set; }
    public DateTime EndDate { get; set; }
    public bool IsActive { get; set; }
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class AcademicYearUpsertRequest
{
    public string Name { get; set; } = string.Empty;
    public DateTime StartDate { get; set; }
    public DateTime EndDate { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class DepartmentDto
{
    public int DepartmentId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public int? HodEmployeeId { get; set; }
    public string? HodName { get; set; }
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class DepartmentUpsertRequest
{
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public int? HodEmployeeId { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class ProgramDto
{
    public int ProgramId { get; set; }
    public int DepartmentId { get; set; }
    public string DepartmentCode { get; set; } = string.Empty;
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Level { get; set; } = string.Empty;
    public byte DurationSemesters { get; set; }
    public int GradeSchemeId { get; set; }
    public string GradeSchemeCode { get; set; } = string.Empty;
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class ProgramUpsertRequest
{
    public int DepartmentId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Level { get; set; } = "UG";
    public byte DurationSemesters { get; set; } = 6;
    public int GradeSchemeId { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class CourseDto
{
    public int CourseId { get; set; }
    public int ProgramId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public decimal Credits { get; set; }
    public string CourseType { get; set; } = "Theory";
    public decimal MaxInternalMarks { get; set; }
    public decimal MaxExternalMarks { get; set; }
    public decimal PassMarksPercent { get; set; }
    public bool IsElective { get; set; }
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class CourseUpsertRequest
{
    public int ProgramId { get; set; }
    public byte SemesterNo { get; set; } = 1;
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public decimal Credits { get; set; } = 4;
    public string CourseType { get; set; } = "Theory";
    public decimal MaxInternalMarks { get; set; } = 30;
    public decimal MaxExternalMarks { get; set; } = 70;
    public decimal PassMarksPercent { get; set; } = 40;
    public bool IsElective { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class InstitutionProfileUpdateRequest
{
    public string Name { get; set; } = string.Empty;
    public string Address { get; set; } = string.Empty;
    public string? LogoPath { get; set; }
    public string Email { get; set; } = string.Empty;
    public string Phone { get; set; } = string.Empty;
    public string? Website { get; set; }
    public string PrimaryColorHex { get; set; } = "#1F4E8C";
    public string Settings { get; set; } = "{}";
    public byte[]? RowVersion { get; set; }
}

public sealed class SectionDto
{
    public int SectionId { get; set; }
    public int ProgramId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public int AcademicYearId { get; set; }
    public string AcademicYearName { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public string Name { get; set; } = string.Empty;
    public int Capacity { get; set; }
    public int EnrolledStudents { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class SectionUpsertRequest
{
    public int ProgramId { get; set; }
    public int AcademicYearId { get; set; }
    public byte SemesterNo { get; set; } = 1;
    public string Name { get; set; } = string.Empty;
    public int Capacity { get; set; } = 60;
    public byte[]? RowVersion { get; set; }
}

public sealed class BatchDto
{
    public int BatchId { get; set; }
    public int ProgramId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public short AdmissionYear { get; set; }
    public string Name { get; set; } = string.Empty;
    public byte[]? RowVersion { get; set; }
}

public sealed class BatchUpsertRequest
{
    public int ProgramId { get; set; }
    public short AdmissionYear { get; set; }
    public string Name { get; set; } = string.Empty;
    public byte[]? RowVersion { get; set; }
}

public sealed class GradeSchemeUpsertRequest
{
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Regulation { get; set; } = "UGC-CBCS-2026";
    public decimal PassMarksPercent { get; set; } = 40;
    public decimal? MinSubjectInternalPercent { get; set; }
    public decimal? MinSubjectExternalPercent { get; set; }
    public bool IsDefault { get; set; }
    public int? EffectiveFromAcademicYearId { get; set; }
    public byte[]? RowVersion { get; set; }
}
