using System.Globalization;
using System.Text;
using CMS.Business.Modules.Common;
using CMS.Models.Students;

namespace CMS.Business.Modules.Students;

/// <summary>
/// Parses and generates student bulk-import CSV and OpenXML (.xlsx) sheets via <see cref="TabularSpreadsheetHelper"/>.
/// </summary>
public static class StudentBulkSpreadsheetHelper
{
    public const long MaxSheetBytes = TabularSpreadsheetHelper.MaxSheetBytes;

    public static readonly string[] Columns =
    [
        "FirstName",
        "LastName",
        "Email",
        "Mobile",
        "DOB",
        "Gender",
        "Address",
        "ProgramCode",
        "BatchName",
        "SectionName",
        "SemesterNo",
        "RollNo",
        "PortalUserName",
        "TempPassword"
    ];

    public static async Task<List<TabularSpreadsheetHelper.ParsedSheetRow>> ParseAsync(
        string fileName,
        Stream stream,
        CancellationToken ct = default) =>
        await TabularSpreadsheetHelper.ParseAsync(fileName, stream, ["FirstName", "Email"], ct);

    public static byte[] BuildSampleCsv(string programCode, string batchName, string sectionName, byte semesterNo) =>
        TabularSpreadsheetHelper.BuildSampleCsv(
            Columns,
            [
                [
                    "Aarav",
                    "Sharma",
                    "aarav.sharma@student.edu.in",
                    "9876543210",
                    "2006-05-14",
                    "Male",
                    "12 MG Road, Pune",
                    programCode,
                    batchName,
                    sectionName,
                    semesterNo.ToString(CultureInfo.InvariantCulture),
                    "101",
                    "",
                    "Student@123"
                ]
            ]);

    public static byte[] BuildSampleXlsx(string programCode, string batchName, string sectionName, byte semesterNo)
    {
        List<string[]> sampleRows =
        [
            [
                "Aarav",
                "Sharma",
                "aarav.sharma@student.edu.in",
                "9876543210",
                "2006-05-14",
                "Male",
                "12 MG Road, Pune",
                programCode,
                batchName,
                sectionName,
                semesterNo.ToString(CultureInfo.InvariantCulture),
                "101",
                "(blank = EnrolmentNo)",
                "Student@123"
            ]
        ];

        List<string[]> guideRows =
        [
            ["Column", "Required", "Format / Notes", "Example"],
            ["FirstName", "Yes", "Student first name", "Aarav"],
            ["LastName", "Yes", "Student last name", "Sharma"],
            ["Email", "Yes", "Unique valid email address", "aarav.sharma@student.edu.in"],
            ["Mobile", "Yes", "10-15 digit phone number", "9876543210"],
            ["DOB", "Yes", "YYYY-MM-DD (or Excel date)", "2006-05-14"],
            ["Gender", "Yes", "Male / Female / Other", "Male"],
            ["Address", "Yes", "Postal address", "12 MG Road, Pune"],
            ["ProgramCode", "Yes*", "Existing Program Code (*or select default in upload panel)", programCode],
            ["BatchName", "Yes*", "Existing Batch Name under Program (*or select default)", batchName],
            ["SectionName", "Optional", "Existing Section Name (capacity checked)", sectionName],
            ["SemesterNo", "Optional", "1..12 (defaults to 1 or selected default)", semesterNo.ToString(CultureInfo.InvariantCulture)],
            ["RollNo", "Optional", "Class roll number", "101"],
            ["PortalUserName", "Optional", "Leave blank to use auto-generated EnrolmentNo", ""],
            ["TempPassword", "Optional", ">=8 chars with upper+lower+digit (auto-generated if blank)", "Student@123"]
        ];

        return TabularSpreadsheetHelper.BuildSampleXlsx("Students", Columns, sampleRows, guideRows);
    }

    public static byte[] BuildFailedRowsCsv(IEnumerable<StudentBulkImportRowError> rows)
    {
        var sb = new StringBuilder();
        sb.AppendLine("RowNumber,ErrorReason,FirstName,LastName,Email,Mobile,DOB,Gender,Address,ProgramCode,BatchName,SectionName,SemesterNo,RollNo,PortalUserName");
        foreach (var r in rows)
        {
            sb.AppendLine(string.Join(",", new[]
            {
                r.RowNumber.ToString(CultureInfo.InvariantCulture),
                r.ErrorReason,
                r.FirstName,
                r.LastName,
                r.Email,
                r.Mobile,
                r.DOB,
                r.Gender,
                r.Address,
                r.ProgramCode,
                r.BatchName,
                r.SectionName,
                r.SemesterNo,
                r.RollNo,
                r.PortalUserName
            }.Select(TabularSpreadsheetHelper.CsvEscape)));
        }
        return new UTF8Encoding(encoderShouldEmitUTF8Identifier: true).GetBytes(sb.ToString());
    }

    public static bool TryParseDate(string raw, out DateTime dob) =>
        TabularSpreadsheetHelper.TryParseDate(raw, out dob);
}
