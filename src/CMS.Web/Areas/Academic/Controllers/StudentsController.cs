using System.Collections.Concurrent;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,MG,RG,HOD")]
public sealed class StudentsController : Controller
{
    private static readonly ConcurrentDictionary<string, (StudentBulkImportResult Result, DateTime CachedAtUtc)> BulkImportResults = new(StringComparer.Ordinal);
    private static readonly JsonSerializerOptions WebJson = new(JsonSerializerDefaults.Web);

    private readonly ICmsApiClient _api;
    private readonly ITenantContextAccessor _tenant;

    public StudentsController(ICmsApiClient api, ITenantContextAccessor tenant)
    {
        _api = api;
        _tenant = tenant;
    }

    public async Task<IActionResult> Index(string? search, int? programId, string? panel, int page = 1, CancellationToken ct = default)
    {
        var q = $"students?page={page}&pageSize=20";
        if (!string.IsNullOrWhiteSpace(search)) q += $"&search={Uri.EscapeDataString(search)}";
        if (programId.HasValue) q += $"&programId={programId.Value}";

        PagedResult<StudentListItemDto>? res = null;
        try
        {
            res = await _api.GetAsync<PagedResult<StudentListItemDto>>(q, ct);
            var inst = await _api.GetAsync<InstitutionProfile>("institution-profile", ct);
            ViewBag.CollegeName = inst?.Name ?? (_tenant.CurrentSlug?.ToUpperInvariant() ?? "College");
            ViewBag.CollegeSlug = _tenant.CurrentSlug ?? "";
            ViewBag.AcademicYears = await _api.GetAllPagesAsync<AcademicYearDto>("masters/academic-years", ct: ct);
            ViewBag.Departments = await _api.GetAllPagesAsync<DepartmentDto>("masters/departments", ct: ct);
            ViewBag.Programs = await _api.GetAllPagesAsync<ProgramDto>("masters/programs", ct: ct);
            ViewBag.Courses = await _api.GetAllPagesAsync<CourseDto>("masters/courses", ct: ct);
            ViewBag.Batches = await _api.GetAllPagesAsync<BatchDto>("masters/batches", ct: ct);
            ViewBag.Sections = await _api.GetAllPagesAsync<SectionDto>("masters/sections", ct: ct);
            ViewBag.GradeSchemes = await _api.GetAsync<List<GradeSchemes>>("masters/grade-schemes", ct) ?? [];
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
        }

        if (TempData["LastCreatedStudentJson"] is string createdJson && !string.IsNullOrWhiteSpace(createdJson))
            ViewBag.LastCreatedStudent = JsonSerializer.Deserialize<CreateStudentResult>(createdJson, WebJson);

        if (TempData["BulkImportToken"] is string tok && BulkImportResults.TryGetValue(tok, out var entry))
        {
            ViewBag.BulkImportResult = entry.Result;
            ViewBag.BulkImportToken = tok;
        }

        ViewBag.Search = search ?? "";
        ViewBag.ProgramId = programId;
        ViewBag.OpenPanel = panel ?? "";
        return View(res ?? new PagedResult<StudentListItemDto>());
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(CreateStudentRequest request, CancellationToken ct)
    {
        try
        {
            var created = await _api.PostAsync<CreateStudentResult>("students", request, ct);
            if (created != null)
            {
                TempData["LastCreatedStudentJson"] = JsonSerializer.Serialize(created, WebJson);
                TempData["ToastSuccess"] = $"Student {created.FullName} ({created.EnrolmentNo}) created.";
            }
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Index), new { panel = "add" });
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    [Authorize(Roles = "SA,RG")]
    public async Task<IActionResult> DownloadSampleSheet(string format = "csv", CancellationToken ct = default)
    {
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);
        var bytes = await _api.GetBytesAsync($"students/bulk-template?format={(isXlsx ? "xlsx" : "csv")}", ct);
        return File(
            bytes,
            isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv",
            isXlsx ? "CMS_Student_Import_Template.xlsx" : "CMS_Student_Import_Template.csv");
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    [RequestSizeLimit(5_242_880)]
    public async Task<IActionResult> BulkImport(
        IFormFile? sheetFile,
        int? defaultProgramId,
        int? defaultBatchId,
        int? defaultSectionId,
        byte? defaultSemesterNo,
        CancellationToken ct)
    {
        if (sheetFile is not { Length: > 0 })
        {
            TempData["ToastError"] = "Please select a .csv or .xlsx file.";
            return RedirectToAction(nameof(Index), new { panel = "bulk" });
        }

        try
        {
            var res = await _api.PostMultipartAsync<StudentBulkImportResult>("students/bulk-import", () =>
            {
                var form = new MultipartFormDataContent();
                var fileContent = new StreamContent(sheetFile.OpenReadStream());
                if (!string.IsNullOrWhiteSpace(sheetFile.ContentType))
                    fileContent.Headers.ContentType = new MediaTypeHeaderValue(sheetFile.ContentType);
                form.Add(fileContent, "file", sheetFile.FileName);
                if (defaultProgramId.HasValue) form.Add(new StringContent(defaultProgramId.Value.ToString()), "defaultProgramId");
                if (defaultBatchId.HasValue) form.Add(new StringContent(defaultBatchId.Value.ToString()), "defaultBatchId");
                if (defaultSectionId.HasValue) form.Add(new StringContent(defaultSectionId.Value.ToString()), "defaultSectionId");
                if (defaultSemesterNo.HasValue) form.Add(new StringContent(defaultSemesterNo.Value.ToString()), "defaultSemesterNo");
                return form;
            }, ct);

            if (res != null)
            {
                PruneBulkCache();
                var tok = Guid.NewGuid().ToString("N");
                BulkImportResults[tok] = (res, DateTime.UtcNow);
                TempData["BulkImportToken"] = tok;
                TempData["ToastSuccess"] = $"Bulk import complete: {res.AddedCount} added, {res.SkippedCount} skipped.";
            }
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Index), new { panel = "bulk" });
        }

        return RedirectToAction(nameof(Index), new { panel = "bulk" });
    }

    [HttpGet]
    [Authorize(Roles = "SA,RG")]
    public IActionResult DownloadFailedImportCsv(string token)
    {
        if (string.IsNullOrWhiteSpace(token) || !BulkImportResults.TryGetValue(token, out var entry) || entry.Result.FailedRows.Count == 0)
            return NotFound("No failed import rows available for this session.");

        var sb = new StringBuilder();
        sb.AppendLine("RowNumber,ErrorReason,FirstName,LastName,Email,Mobile,DOB,Gender,Address,ProgramCode,BatchName,SectionName,SemesterNo,RollNo,PortalUserName");
        foreach (var r in entry.Result.FailedRows)
        {
            sb.AppendLine(string.Join(",", new[]
            {
                r.RowNumber.ToString(),
                r.ErrorReason, r.FirstName, r.LastName, r.Email, r.Mobile, r.DOB, r.Gender, r.Address,
                r.ProgramCode, r.BatchName, r.SectionName, r.SemesterNo, r.RollNo, r.PortalUserName
            }.Select(CsvEscape)));
        }

        var bytes = new UTF8Encoding(true).GetBytes(sb.ToString());
        return File(bytes, "text/csv", "CMS_Student_Import_FailedRows.csv");
    }

    private async Task<IActionResult> QuickCreateJsonAsync(Func<Task<object>> create)
    {
        try
        {
            return Json(await create());
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            return StatusCode((int)ex.StatusCode, ex.Message);
        }
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> QuickCreateDepartment(string code, string name, CancellationToken ct) =>
        QuickCreateJsonAsync(async () =>
        {
            var created = await _api.PostAsync<JsonElement>("masters/departments", new { code, name }, ct);
            var id = created.TryGetProperty("departmentId", out var p) ? p.GetInt32() : 0;
            return new { id, code = code.Trim().ToUpperInvariant(), name = name.Trim() };
        });

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> QuickCreateProgram(int departmentId, string code, string name, string level = "UG", byte durationSemesters = 6, int gradeSchemeId = 1, CancellationToken ct = default) =>
        QuickCreateJsonAsync(async () =>
        {
            var created = await _api.PostAsync<JsonElement>("masters/programs", new { departmentId, code, name, level, durationSemesters, gradeSchemeId }, ct);
            var id = created.TryGetProperty("programId", out var p) ? p.GetInt32() : 0;
            return new { id, departmentId, code = code.Trim().ToUpperInvariant(), name = name.Trim(), level, durationSemesters, gradeSchemeId };
        });

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> QuickCreateCourse(int programId, byte semesterNo, string code, string name, decimal credits = 4, string courseType = "Theory", CancellationToken ct = default) =>
        QuickCreateJsonAsync(async () =>
        {
            var created = await _api.PostAsync<JsonElement>("masters/courses", new { programId, semesterNo, code, name, credits, courseType }, ct);
            var id = created.TryGetProperty("courseId", out var p) ? p.GetInt32() : 0;
            return new { id, programId, semesterNo, code = code.Trim().ToUpperInvariant(), name = name.Trim(), credits, courseType };
        });

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> QuickCreateBatch(int programId, short admissionYear, string name, CancellationToken ct) =>
        QuickCreateJsonAsync(async () =>
        {
            var created = await _api.PostAsync<JsonElement>("masters/batches", new { programId, admissionYear, name }, ct);
            var id = created.TryGetProperty("batchId", out var p) ? p.GetInt32() : 0;
            return new { id, programId, admissionYear, name = name.Trim() };
        });

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> QuickCreateSection(int programId, int academicYearId, byte semesterNo, string name, int capacity = 60, CancellationToken ct = default) =>
        QuickCreateJsonAsync(async () =>
        {
            var created = await _api.PostAsync<JsonElement>("masters/sections", new { programId, academicYearId, semesterNo, name, capacity }, ct);
            var id = created.TryGetProperty("sectionId", out var p) ? p.GetInt32() : 0;
            return new { id, programId, academicYearId, semesterNo, name = name.Trim().ToUpperInvariant(), capacity, enrolledStudents = 0 };
        });

    public async Task<IActionResult> Detail(int id, CancellationToken ct)
    {
        Student360Dto? dto = null;
        try { dto = await _api.GetAsync<Student360Dto>($"students/{id}", ct); }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(dto);
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> UpdateStatus(int id, string status, string? remarks, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object?>($"students/{id}/status", new { status, remarks }, ct);
            TempData["ToastSuccess"] = $"Student status updated to {status}.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Detail), new { id });
    }

    private static string CsvEscape(string? val)
    {
        var s = val ?? string.Empty;
        if (s.Length > 0 && s[0] is '=' or '+' or '-' or '@') s = "'" + s;
        return s.Contains(',') || s.Contains('"') || s.Contains('\n') || s.Contains('\r')
            ? $"\"{s.Replace("\"", "\"\"")}\""
            : s;
    }

    private static void PruneBulkCache()
    {
        var cutoff = DateTime.UtcNow.AddMinutes(-15);
        foreach (var kv in BulkImportResults)
        {
            if (kv.Value.CachedAtUtc < cutoff)
                BulkImportResults.TryRemove(kv.Key, out _);
        }
    }
}
