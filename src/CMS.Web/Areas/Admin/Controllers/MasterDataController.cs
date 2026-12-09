using CMS.Models.Masters;
using CMS.Models.Core;
using CMS.Web.Services;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admin.Controllers;

[Area("Admin")]
[Authorize(Roles = "SA,RG")]
public sealed class MasterDataController : Controller
{
    private readonly ICmsApiClient _api;
    public MasterDataController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(string tab = "years", string? search = null, int page = 1, CancellationToken ct = default)
    {
        ViewBag.Tab = tab;
        ViewBag.Search = search ?? "";
        ViewBag.Page = Math.Max(1, page);
        ViewBag.PageSize = 25;
        var token = TempData["MasterBulkToken"] as string;
        ViewBag.MasterBulkToken = token;
        ViewBag.MasterBulkResult = BulkImportTempStore.TryGet(token);
        try
        {
            var years = await _api.GetAllPagesAsync<AcademicYearDto>("masters/academic-years", ct: ct);
            var depts = await _api.GetAllPagesAsync<DepartmentDto>("masters/departments", ct: ct);
            var progs = await _api.GetAllPagesAsync<ProgramDto>("masters/programs", ct: ct);
            var courses = await _api.GetAllPagesAsync<CourseDto>("masters/courses", ct: ct);
            var sections = await _api.GetAllPagesAsync<SectionDto>("masters/sections", ct: ct);
            var batches = await _api.GetAllPagesAsync<BatchDto>("masters/batches", ct: ct);
            var schemes = await _api.GetAsync<List<GradeSchemes>>("masters/grade-schemes", ct) ?? [];

            if (!string.IsNullOrWhiteSpace(search))
            {
                var s = search.Trim();
                years = years.Where(x => x.Name.Contains(s, StringComparison.OrdinalIgnoreCase)).ToList();
                depts = depts.Where(x => x.Code.Contains(s, StringComparison.OrdinalIgnoreCase) || x.Name.Contains(s, StringComparison.OrdinalIgnoreCase)).ToList();
                progs = progs.Where(x => x.Code.Contains(s, StringComparison.OrdinalIgnoreCase) || x.Name.Contains(s, StringComparison.OrdinalIgnoreCase) || x.DepartmentCode.Contains(s, StringComparison.OrdinalIgnoreCase)).ToList();
                courses = courses.Where(x => x.Code.Contains(s, StringComparison.OrdinalIgnoreCase) || x.Name.Contains(s, StringComparison.OrdinalIgnoreCase) || x.ProgramCode.Contains(s, StringComparison.OrdinalIgnoreCase)).ToList();
                sections = sections.Where(x => x.Name.Contains(s, StringComparison.OrdinalIgnoreCase) || x.ProgramCode.Contains(s, StringComparison.OrdinalIgnoreCase)).ToList();
                batches = batches.Where(x => x.Name.Contains(s, StringComparison.OrdinalIgnoreCase) || x.ProgramCode.Contains(s, StringComparison.OrdinalIgnoreCase)).ToList();
                schemes = schemes.Where(x => x.Code.Contains(s, StringComparison.OrdinalIgnoreCase) || x.Name.Contains(s, StringComparison.OrdinalIgnoreCase)).ToList();
            }

            ViewBag.Years = years;
            ViewBag.Depts = depts;
            ViewBag.Programs = progs;
            ViewBag.Courses = courses;
            ViewBag.Sections = sections;
            ViewBag.Batches = batches;
            ViewBag.GradeSchemes = schemes;
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View();
    }

    private static byte[]? ParseRowVersion(string? rowVersionBase64)
    {
        if (string.IsNullOrWhiteSpace(rowVersionBase64)) return null;
        try { return Convert.FromBase64String(rowVersionBase64); } catch { return null; }
    }

    private async Task<IActionResult> ExecuteAndRedirectAsync(Func<Task> op, string successMsg, string tab)
    {
        try
        {
            await op();
            TempData["ToastSuccess"] = successMsg;
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> SaveYear(int? id, string name, DateTime startDate, DateTime endDate, string? rowVersionBase64, CancellationToken ct) =>
        ExecuteAndRedirectAsync(async () =>
        {
            var payload = new { name, startDate, endDate, rowVersion = ParseRowVersion(rowVersionBase64) };
            if (id is > 0)
                await _api.PutAsync<object?>($"masters/academic-years/{id.Value}", payload, ct);
            else
                await _api.PostAsync<object?>("masters/academic-years", payload, ct);
        }, $"Academic year '{name}' saved.", "years");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> ActivateYear(int id, CancellationToken ct) =>
        ExecuteAndRedirectAsync(
            () => _api.PatchAsync<object?>($"masters/academic-years/{id}/activate", new { }, ct),
            "Active academic year updated.",
            "years");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> DeleteYear(int id, CancellationToken ct) =>
        ExecuteAndRedirectAsync(
            () => _api.DeleteAsync<object?>($"masters/academic-years/{id}", ct),
            "Academic year deleted.",
            "years");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> SaveDepartment(int? id, string code, string name, string? rowVersionBase64, CancellationToken ct) =>
        ExecuteAndRedirectAsync(async () =>
        {
            var payload = new { code, name, rowVersion = ParseRowVersion(rowVersionBase64) };
            if (id is > 0)
                await _api.PutAsync<object?>($"masters/departments/{id.Value}", payload, ct);
            else
                await _api.PostAsync<object?>("masters/departments", payload, ct);
        }, $"Department '{code}' saved.", "depts");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> DeleteDepartment(int id, CancellationToken ct) =>
        ExecuteAndRedirectAsync(
            () => _api.DeleteAsync<object?>($"masters/departments/{id}", ct),
            "Department deleted.",
            "depts");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> SaveProgram(int? id, int departmentId, string code, string name, string level = "UG", byte durationSemesters = 6, int gradeSchemeId = 1, string? rowVersionBase64 = null, CancellationToken ct = default) =>
        ExecuteAndRedirectAsync(async () =>
        {
            var payload = new { departmentId, code, name, level, durationSemesters, gradeSchemeId, rowVersion = ParseRowVersion(rowVersionBase64) };
            if (id is > 0)
                await _api.PutAsync<object?>($"masters/programs/{id.Value}", payload, ct);
            else
                await _api.PostAsync<object?>("masters/programs", payload, ct);
        }, $"Program '{code}' saved.", "programs");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> DeleteProgram(int id, CancellationToken ct) =>
        ExecuteAndRedirectAsync(
            () => _api.DeleteAsync<object?>($"masters/programs/{id}", ct),
            "Program deleted.",
            "programs");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> SaveCourse(int? id, int programId, byte semesterNo, string code, string name, decimal credits = 4, string courseType = "Theory", decimal maxInternalMarks = 30, decimal maxExternalMarks = 70, decimal passMarksPercent = 40, bool isElective = false, string? rowVersionBase64 = null, CancellationToken ct = default) =>
        ExecuteAndRedirectAsync(async () =>
        {
            var payload = new { programId, semesterNo, code, name, credits, courseType, maxInternalMarks, maxExternalMarks, passMarksPercent, isElective, rowVersion = ParseRowVersion(rowVersionBase64) };
            if (id is > 0)
                await _api.PutAsync<object?>($"masters/courses/{id.Value}", payload, ct);
            else
                await _api.PostAsync<object?>("masters/courses", payload, ct);
        }, $"Course '{code}' saved.", "courses");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> DeleteCourse(int id, CancellationToken ct) =>
        ExecuteAndRedirectAsync(
            () => _api.DeleteAsync<object?>($"masters/courses/{id}", ct),
            "Course deleted.",
            "courses");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> SaveSection(int? id, int programId, int academicYearId, byte semesterNo, string name, int capacity, string? rowVersionBase64 = null, CancellationToken ct = default) =>
        ExecuteAndRedirectAsync(async () =>
        {
            var payload = new { programId, academicYearId, semesterNo, name, capacity, rowVersion = ParseRowVersion(rowVersionBase64) };
            if (id is > 0)
                await _api.PutAsync<object?>($"masters/sections/{id.Value}", payload, ct);
            else
                await _api.PostAsync<object?>("masters/sections", payload, ct);
        }, $"Section '{name}' saved.", "sections");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> DeleteSection(int id, CancellationToken ct) =>
        ExecuteAndRedirectAsync(
            () => _api.DeleteAsync<object?>($"masters/sections/{id}", ct),
            "Section deleted.",
            "sections");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> SaveBatch(int? id, int programId, short admissionYear, string name, string? rowVersionBase64 = null, CancellationToken ct = default) =>
        ExecuteAndRedirectAsync(async () =>
        {
            var payload = new { programId, admissionYear, name, rowVersion = ParseRowVersion(rowVersionBase64) };
            if (id is > 0)
                await _api.PutAsync<object?>($"masters/batches/{id.Value}", payload, ct);
            else
                await _api.PostAsync<object?>("masters/batches", payload, ct);
        }, $"Batch '{name}' saved.", "batches");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> DeleteBatch(int id, CancellationToken ct) =>
        ExecuteAndRedirectAsync(
            () => _api.DeleteAsync<object?>($"masters/batches/{id}", ct),
            "Batch deleted.",
            "batches");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> SaveGradeScheme(int? id, string code, string name, string regulation, decimal passMarksPercent = 40, bool isDefault = false, string? rowVersionBase64 = null, CancellationToken ct = default) =>
        ExecuteAndRedirectAsync(async () =>
        {
            var payload = new { code, name, regulation, passMarksPercent, isDefault, rowVersion = ParseRowVersion(rowVersionBase64) };
            if (id is > 0)
                await _api.PutAsync<object?>($"masters/grade-schemes/{id.Value}", payload, ct);
            else
                await _api.PostAsync<object?>("masters/grade-schemes", payload, ct);
        }, $"Grade scheme '{code}' saved.", "schemes");

    [HttpPost]
    [ValidateAntiForgeryToken]
    public Task<IActionResult> DeleteGradeScheme(int id, CancellationToken ct) =>
        ExecuteAndRedirectAsync(
            () => _api.DeleteAsync<object?>($"masters/grade-schemes/{id}", ct),
            "Grade scheme deleted.",
            "schemes");

    [HttpGet]
    public async Task<IActionResult> DownloadBulkTemplate(string entity, string format = "csv", CancellationToken ct = default)
    {
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);
        var bytes = await _api.GetBytesAsync($"masters/{Uri.EscapeDataString(entity)}/bulk-template?format={(isXlsx ? "xlsx" : "csv")}", ct);
        return File(
            bytes,
            isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv",
            $"CMS_{entity}_Template.{(isXlsx ? "xlsx" : "csv")}");
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [RequestSizeLimit(5_242_880)]
    public async Task<IActionResult> BulkImport(string entity, string tab, IFormFile? sheetFile, CancellationToken ct = default)
    {
        if (sheetFile is not { Length: > 0 })
        {
            TempData["ToastError"] = "Please select a .csv or .xlsx file.";
            return RedirectToAction(nameof(Index), new { tab });
        }

        try
        {
            var res = await _api.PostFileAsync<EntityBulkImportResult>($"masters/{Uri.EscapeDataString(entity)}/bulk-import", sheetFile, ct);
            if (res != null)
            {
                TempData["MasterBulkToken"] = BulkImportTempStore.Put(res);
                TempData["ToastSuccess"] = $"{res.Entity} bulk import: {res.AddedCount} added, {res.SkippedCount} skipped.";
            }
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index), new { tab });
    }

    [HttpGet]
    public IActionResult DownloadFailedImportCsv(string token, string entity = "Masters")
    {
        var bytes = BulkImportTempStore.BuildFailedCsvBytes(token);
        if (bytes is null)
            return NotFound("No skipped import rows available for this session.");
        return File(bytes, "text/csv", $"CMS_{entity}_FailedRows.csv");
    }
}
