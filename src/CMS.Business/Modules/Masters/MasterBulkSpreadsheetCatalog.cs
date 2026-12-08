using CMS.Business.Modules.Common;
using CMS.Models.Core;

namespace CMS.Business.Modules.Masters;

/// <summary>
/// Uniform schema definitions, sample rows, and format guides for bulk CSV/XLSX import
/// across all Academic Masters entities.
/// </summary>
public static class MasterBulkSpreadsheetCatalog
{
    public sealed record EntitySpec(
        string CanonicalKey,
        string SheetName,
        string FilePrefix,
        string[] Columns,
        string[] RequiredHeaders,
        IReadOnlyList<string[]> GuideRows);

    private static readonly Dictionary<string, EntitySpec> Specs = new(StringComparer.OrdinalIgnoreCase)
    {
        ["academicyears"] = new(
            "AcademicYears",
            "AcademicYears",
            "CMS_AcademicYears_Template",
            ["Name", "StartDate", "EndDate", "IsActive"],
            ["Name", "StartDate", "EndDate"],
            [
                ["Column", "Required", "Format / Constraints", "Example"],
                ["Name", "Yes", "Unique year label (max 20 chars)", "2027-28"],
                ["StartDate", "Yes", "YYYY-MM-DD", "2027-07-01"],
                ["EndDate", "Yes", "YYYY-MM-DD (must be strictly after StartDate)", "2028-06-30"],
                ["IsActive", "Optional", "true / false (sets this as college active year)", "false"]
            ]),

        ["departments"] = new(
            "Departments",
            "Departments",
            "CMS_Departments_Template",
            ["Code", "Name"],
            ["Code", "Name"],
            [
                ["Column", "Required", "Format / Constraints", "Example"],
                ["Code", "Yes", "Unique department code (max 20 chars, uppercased)", "IT"],
                ["Name", "Yes", "Department full name (max 120 chars)", "Information Technology"]
            ]),

        ["programs"] = new(
            "Programs",
            "Programs",
            "CMS_Programs_Template",
            ["DepartmentCode", "Code", "Name", "Level", "DurationSemesters", "GradeSchemeCode"],
            ["DepartmentCode", "Code", "Name"],
            [
                ["Column", "Required", "Format / Constraints", "Example"],
                ["DepartmentCode", "Yes", "Existing Department Code in this college", "CSE"],
                ["Code", "Yes", "Unique program code (max 20 chars, uppercased)", "BTECH-CSE"],
                ["Name", "Yes", "Program name (max 150 chars)", "B.Tech Computer Science"],
                ["Level", "Optional", "UG or PG (defaults to UG)", "UG"],
                ["DurationSemesters", "Optional", "1..12 (defaults to 6)", "8"],
                ["GradeSchemeCode", "Optional", "Existing GradeScheme Code (defaults to college default)", "CBCS-10PT"]
            ]),

        ["courses"] = new(
            "Courses",
            "Courses",
            "CMS_Courses_Template",
            ["ProgramCode", "SemesterNo", "Code", "Name", "Credits", "CourseType", "MaxInternalMarks", "MaxExternalMarks", "PassMarksPercent", "IsElective"],
            ["ProgramCode", "Code", "Name"],
            [
                ["Column", "Required", "Format / Constraints", "Example"],
                ["ProgramCode", "Yes", "Existing Program Code in this college", "BTECH-CSE"],
                ["SemesterNo", "Yes", "1..Program.DurationSemesters (defaults to 1)", "1"],
                ["Code", "Yes", "Unique course code (max 20 chars, uppercased)", "CS101"],
                ["Name", "Yes", "Subject name (max 150 chars)", "Data Structures and Algorithms"],
                ["Credits", "Optional", "Decimal >= 0 (defaults to 4)", "4"],
                ["CourseType", "Optional", "Theory | Lab | Practical | Project | Elective", "Theory"],
                ["MaxInternalMarks", "Optional", ">= 0 (defaults to 30)", "30"],
                ["MaxExternalMarks", "Optional", ">= 0 (defaults to 70)", "70"],
                ["PassMarksPercent", "Optional", "0..100 (defaults to 40)", "40"],
                ["IsElective", "Optional", "true / false (defaults to false)", "false"]
            ]),

        ["sections"] = new(
            "Sections",
            "Sections",
            "CMS_Sections_Template",
            ["ProgramCode", "AcademicYearName", "SemesterNo", "Name", "Capacity"],
            ["ProgramCode", "Name"],
            [
                ["Column", "Required", "Format / Constraints", "Example"],
                ["ProgramCode", "Yes", "Existing Program Code in this college", "BTECH-CSE"],
                ["AcademicYearName", "Optional", "Existing Academic Year (defaults to active year)", "2026-27"],
                ["SemesterNo", "Optional", "1..Program.DurationSemesters (defaults to 1)", "1"],
                ["Name", "Yes", "Unique per Program/Year/Sem (max 20 chars, e.g. A, B)", "A"],
                ["Capacity", "Optional", "Positive integer > 0 (defaults to 60)", "60"]
            ]),

        ["batches"] = new(
            "Batches",
            "Batches",
            "CMS_Batches_Template",
            ["ProgramCode", "AdmissionYear", "Name"],
            ["ProgramCode", "AdmissionYear", "Name"],
            [
                ["Column", "Required", "Format / Constraints", "Example"],
                ["ProgramCode", "Yes", "Existing Program Code in this college", "BTECH-CSE"],
                ["AdmissionYear", "Yes", "Year 1990..2100", "2026"],
                ["Name", "Yes", "Unique per Program/Year (max 50 chars)", "2026-2030"]
            ]),

        ["gradeschemes"] = new(
            "GradeSchemes",
            "GradeSchemes",
            "CMS_GradeSchemes_Template",
            ["Code", "Name", "Regulation", "PassMarksPercent", "MinSubjectInternalPercent", "MinSubjectExternalPercent", "IsDefault"],
            ["Code", "Name", "Regulation"],
            [
                ["Column", "Required", "Format / Constraints", "Example"],
                ["Code", "Yes", "Unique scheme code (max 30 chars, uppercased)", "CBCS-10PT"],
                ["Name", "Yes", "Scheme name (max 100 chars)", "CBCS 10-Point Scale"],
                ["Regulation", "Yes", "University regulation (max 100 chars)", "NEP 2020"],
                ["PassMarksPercent", "Optional", "0..100 (defaults to 40)", "40"],
                ["MinSubjectInternalPercent", "Optional", "0..100 or blank", "35"],
                ["MinSubjectExternalPercent", "Optional", "0..100 or blank", "35"],
                ["IsDefault", "Optional", "true / false", "false"]
            ])
    };

    private static readonly Dictionary<string, string> Aliases = new(StringComparer.OrdinalIgnoreCase)
    {
        ["years"] = "academicyears",
        ["academicyears"] = "academicyears",
        ["academic-years"] = "academicyears",
        ["depts"] = "departments",
        ["departments"] = "departments",
        ["programs"] = "programs",
        ["courses"] = "courses",
        ["subjects"] = "courses",
        ["sections"] = "sections",
        ["batches"] = "batches",
        ["schemes"] = "gradeschemes",
        ["gradeschemes"] = "gradeschemes",
        ["grade-schemes"] = "gradeschemes"
    };

    public static EntitySpec Resolve(string entity)
    {
        if (string.IsNullOrWhiteSpace(entity) || !Aliases.TryGetValue(entity.Trim(), out var canonical) || !Specs.TryGetValue(canonical, out var spec))
            throw DomainException.Validation($"Unsupported master bulk-import entity '{entity}'.", "INVALID_ENTITY");
        return spec;
    }

    public static byte[] BuildSampleFile(EntitySpec spec, string format, string[] sampleRow)
    {
        if (string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase))
            return TabularSpreadsheetHelper.BuildSampleXlsx(spec.SheetName, spec.Columns, [sampleRow], spec.GuideRows);
        return TabularSpreadsheetHelper.BuildSampleCsv(spec.Columns, [sampleRow]);
    }
}
