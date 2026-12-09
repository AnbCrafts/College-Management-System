using System.Text.Json;
using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Models.Masters;
using CMS.Web.Services;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,RG,HOD")]
public sealed class StaffController : Controller
{
    private static readonly JsonSerializerOptions WebJson = new(JsonSerializerDefaults.Web);
    private readonly ICmsApiClient _api;

    public StaffController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(string? search = null, int? departmentId = null, int page = 1, int allocPage = 1, CancellationToken ct = default)
    {
        PagedResult<EmployeeListItemDto>? res = null;
        var token = TempData["FacultyBulkToken"] as string;
        ViewBag.FacultyBulkToken = token;
        ViewBag.FacultyBulkResult = BulkImportTempStore.TryGet(token);
        if (TempData["LastCreatedEmployeeJson"] is string empJson && !string.IsNullOrWhiteSpace(empJson))
            ViewBag.LastCreatedEmployee = JsonSerializer.Deserialize<EmployeeCreateResult>(empJson, WebJson);

        try
        {
            var q = $"faculty/employees?page={page}&pageSize=20";
            if (!string.IsNullOrWhiteSpace(search)) q += $"&search={Uri.EscapeDataString(search.Trim())}";
            if (departmentId.HasValue) q += $"&departmentId={departmentId.Value}";
            res = await _api.GetAsync<PagedResult<EmployeeListItemDto>>(q, ct);
            if (res != null && (!string.IsNullOrWhiteSpace(search) || departmentId.HasValue))
            {
                var s = search?.Trim() ?? "";
                var filtered = res.Items.Where(e =>
                    (string.IsNullOrEmpty(s) || e.EmployeeCode.Contains(s, StringComparison.OrdinalIgnoreCase) || $"{e.FirstName} {e.LastName}".Contains(s, StringComparison.OrdinalIgnoreCase) || (e.Email ?? "").Contains(s, StringComparison.OrdinalIgnoreCase) || e.Designation.Contains(s, StringComparison.OrdinalIgnoreCase))
                    && (!departmentId.HasValue || e.DepartmentId == departmentId.Value)).ToList();
                res = new PagedResult<EmployeeListItemDto> { Items = filtered, Page = res.Page, PageSize = res.PageSize, TotalCount = filtered.Count };
            }
            ViewBag.AllEmployees = await _api.GetAllPagesAsync<EmployeeListItemDto>("faculty/employees", ct: ct);
            ViewBag.Departments = await _api.GetAllPagesAsync<DepartmentDto>("masters/departments", ct: ct);
            ViewBag.Allocations = await _api.GetAsync<List<SubjectAllocationViewDto>>("faculty/allocations", ct) ?? [];
            ViewBag.Courses = await _api.GetAllPagesAsync<CourseDto>("masters/courses", ct: ct);
            ViewBag.Sections = await _api.GetAllPagesAsync<SectionDto>("masters/sections", ct: ct);
            ViewBag.Years = await _api.GetAllPagesAsync<AcademicYearDto>("masters/academic-years", ct: ct);
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
        }
        ViewBag.Search = search ?? "";
        ViewBag.DepartmentId = departmentId;
        ViewBag.AllocPage = Math.Max(1, allocPage);
        ViewBag.AllocPageSize = 20;

        return View(res ?? new PagedResult<EmployeeListItemDto>());
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateEmployee(EmployeeCreateRequest request, CancellationToken ct)
    {
        try
        {
            var created = await _api.PostAsync<EmployeeCreateResult>("faculty/employees", request, ct);
            if (created != null)
            {
                TempData["LastCreatedEmployeeJson"] = JsonSerializer.Serialize(created, WebJson);
                TempData["ToastSuccess"] = $"Faculty/Staff {created.FullName} ({created.EmployeeCode}) added.";
            }
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> AssignAllocation(int academicYearId, int employeeId, int courseId, int sectionId, byte weeklyHours = 4, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("faculty/allocations", new { academicYearId, employeeId, courseId, sectionId, weeklyHours }, ct);
            TempData["ToastSuccess"] = "Subject allocation assigned.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteAllocation(int id, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync<object?>($"faculty/allocations/{id}", ct);
            TempData["ToastSuccess"] = "Allocation removed.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    [Authorize(Roles = "SA,RG,HOD")]
    public async Task<IActionResult> DownloadBulkTemplate(string entity = "employees", string format = "csv", CancellationToken ct = default)
    {
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);
        var bytes = await _api.GetBytesAsync($"faculty/bulk-template?entity={Uri.EscapeDataString(entity)}&format={(isXlsx ? "xlsx" : "csv")}", ct);
        var filePrefix = string.Equals(entity, "allocations", StringComparison.OrdinalIgnoreCase) ? "CMS_Allocations_Template" : "CMS_Faculty_Template";
        return File(
            bytes,
            isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv",
            $"{filePrefix}.{(isXlsx ? "xlsx" : "csv")}");
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,HOD")]
    [ValidateAntiForgeryToken]
    [RequestSizeLimit(5_242_880)]
    public async Task<IActionResult> BulkImport(string entity, IFormFile? sheetFile, CancellationToken ct = default)
    {
        if (sheetFile is not { Length: > 0 })
        {
            TempData["ToastError"] = "Please select a .csv or .xlsx file.";
            return RedirectToAction(nameof(Index));
        }

        try
        {
            var res = await _api.PostFileAsync<EntityBulkImportResult>($"faculty/bulk-import?entity={Uri.EscapeDataString(entity)}", sheetFile, ct);
            if (res != null)
            {
                TempData["FacultyBulkToken"] = BulkImportTempStore.Put(res);
                TempData["ToastSuccess"] = $"{res.Entity} import complete: {res.AddedCount} added, {res.SkippedCount} skipped.";
            }
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    [Authorize(Roles = "SA,RG,HOD")]
    public IActionResult DownloadFailedImportCsv(string token, string entity = "employees")
    {
        var bytes = BulkImportTempStore.BuildFailedCsvBytes(token);
        if (bytes is null)
            return NotFound("No skipped import rows available for this session.");
        return File(bytes, "text/csv", $"CMS_{entity}_FailedRows.csv");
    }
}
