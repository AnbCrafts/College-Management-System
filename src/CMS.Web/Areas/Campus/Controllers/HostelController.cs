using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Models.HostelTransport;
using CMS.Models.Students;
using CMS.Web.Services;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Campus.Controllers;

[Area("Campus")]
[Authorize(Roles = "SA,WRD,ACC")]
public sealed class HostelController : Controller
{
    private readonly ICmsApiClient _api;
    public HostelController(ICmsApiClient api) => _api = api;

    private static byte[]? DecodeRv(string? b64)
    {
        if (string.IsNullOrWhiteSpace(b64)) return null;
        try { return Convert.FromBase64String(b64); } catch (FormatException) { return null; }
    }

    public async Task<IActionResult> Index(int? hostelId = null, string tab = "hostels", int page = 1, CancellationToken ct = default)
    {
        ViewBag.ActiveTab = tab;
        ViewBag.SelectedHostelId = hostelId;
        ViewBag.Page = Math.Max(1, page);
        ViewBag.PageSize = 25;
        var bulkToken = TempData["HostelBulkToken"] as string;
        ViewBag.HostelBulkToken = bulkToken;
        ViewBag.HostelBulkResult = BulkImportTempStore.TryGet(bulkToken);

        try
        {
            var hostels = await _api.GetAsync<List<HostelDto>>("hostels", ct) ?? [];
            ViewBag.Rooms = await _api.GetAsync<List<HostelRoomDto>>(hostelId.HasValue ? $"hostels/rooms?hostelId={hostelId.Value}" : "hostels/rooms", ct) ?? [];
            ViewBag.Occupancy = await _api.GetAsync<List<HostelOccupancySummaryDto>>("hostels/occupancy", ct) ?? [];
            ViewBag.MessMenus = await _api.GetAsync<List<MessMenuDto>>(hostelId.HasValue ? $"hostels/mess-menus?hostelId={hostelId.Value}" : "hostels/mess-menus", ct) ?? [];
            ViewBag.Allocations = await _api.GetAsync<List<HostelAllocationDto>>("hostels/allocations?activeOnly=true", ct) ?? [];
            if (User.IsInRole("SA") || User.IsInRole("WRD"))
            {
                ViewBag.Students = await _api.GetAllPagesAsync<StudentListItemDto>("students", ct: ct);
                ViewBag.Staff = await _api.GetAllPagesAsync<EmployeeListItemDto>("faculty/employees", ct: ct);
            }
            return View(hostels);
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Rooms ??= new List<HostelRoomDto>();
            ViewBag.Occupancy ??= new List<HostelOccupancySummaryDto>();
            ViewBag.MessMenus ??= new List<MessMenuDto>();
            ViewBag.Allocations ??= new List<HostelAllocationDto>();
            return View(new List<HostelDto>());
        }
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveHostel(int? hostelId, string name, string gender = "Male", int? wardenEmployeeId = null, string? rowVersionBase64 = null, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("hostels", new HostelUpsertRequest
            {
                HostelId = hostelId,
                Name = name,
                Gender = gender,
                WardenEmployeeId = wardenEmployeeId,
                RowVersion = DecodeRv(rowVersionBase64)
            }, ct);
            TempData["ToastSuccess"] = hostelId.HasValue ? $"Hostel '{name}' updated." : $"Hostel '{name}' saved.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "hostels" });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteHostel(int id, CancellationToken ct = default)
    {
        try
        {
            await _api.DeleteAsync<object?>($"hostels/{id}", ct);
            TempData["ToastSuccess"] = "Hostel deleted.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "hostels" });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveRoom(int? roomId, int hostelId, string block, string roomNo, byte bedCapacity, decimal monthlyFee, string? rowVersionBase64 = null, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("hostels/rooms", new HostelRoomUpsertRequest
            {
                RoomId = roomId,
                HostelId = hostelId,
                Block = block,
                RoomNo = roomNo,
                BedCapacity = bedCapacity,
                MonthlyFee = monthlyFee,
                RowVersion = DecodeRv(rowVersionBase64)
            }, ct);
            TempData["ToastSuccess"] = roomId.HasValue ? $"Room {block}-{roomNo} updated." : $"Room {block}-{roomNo} saved.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "rooms", hostelId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteRoom(int id, int? hostelId = null, CancellationToken ct = default)
    {
        try
        {
            await _api.DeleteAsync<object?>($"hostels/rooms/{id}", ct);
            TempData["ToastSuccess"] = "Room deleted.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "rooms", hostelId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveMessMenu(
        int? messMenuId,
        int? hostelId,
        string mealPlanName,
        string dayOfWeek,
        string mealType,
        string menuItems,
        decimal monthlyFee = 2500,
        string? rowVersionBase64 = null,
        CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("hostels/mess-menus", new MessMenuUpsertRequest
            {
                MessMenuId = messMenuId,
                HostelId = hostelId,
                MealPlanName = mealPlanName,
                DayOfWeek = dayOfWeek,
                MealType = mealType,
                MenuItems = menuItems,
                MonthlyFee = monthlyFee,
                RowVersion = DecodeRv(rowVersionBase64)
            }, ct);
            TempData["ToastSuccess"] = messMenuId.HasValue ? "Mess food menu updated." : "Mess food menu saved.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "mess", hostelId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteMessMenu(int id, int? hostelId = null, CancellationToken ct = default)
    {
        try
        {
            await _api.DeleteAsync<object?>($"hostels/mess-menus/{id}", ct);
            TempData["ToastSuccess"] = "Mess menu item deleted.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "mess", hostelId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Allocate(int studentId, int roomId, DateTime fromDate, decimal messCharge = 2500, CancellationToken ct = default)
    {
        try { await _api.PostAsync<object?>("hostels/allocations", new { studentId, roomId, fromDate, messCharge }, ct); TempData["ToastSuccess"] = "Hostel bed allocated."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "allocations" });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Vacate(int id, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>($"hostels/allocations/{id}/vacate", new { }, ct); TempData["ToastSuccess"] = "Hostel bed vacated."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "allocations" });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> PostMessCharges(int? hostelId, string billingMonth, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>("hostels/mess-charges", new { hostelId, billingMonth }, ct); TempData["ToastSuccess"] = $"Mess charges posted for {billingMonth}."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "allocations" });
    }

    [HttpGet]
    [Authorize(Roles = "SA,WRD")]
    public async Task<IActionResult> DownloadBulkTemplate(string entity = "rooms", string format = "csv", CancellationToken ct = default)
    {
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);
        var bytes = await _api.GetBytesAsync($"hostels/bulk-template?entity={Uri.EscapeDataString(entity)}&format={(isXlsx ? "xlsx" : "csv")}", ct);
        return File(
            bytes,
            isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv",
            $"CMS_Hostel_{entity}_Template.{(isXlsx ? "xlsx" : "csv")}");
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    [RequestSizeLimit(5_242_880)]
    public async Task<IActionResult> BulkImport(string entity, string tab = "rooms", IFormFile? sheetFile = null, CancellationToken ct = default)
    {
        if (sheetFile is not { Length: > 0 })
        {
            TempData["ToastError"] = "Please select a .csv or .xlsx file.";
            return RedirectToAction(nameof(Index), new { tab });
        }

        try
        {
            var res = await _api.PostFileAsync<EntityBulkImportResult>($"hostels/bulk-import?entity={Uri.EscapeDataString(entity)}", sheetFile, ct);
            if (res != null)
            {
                TempData["HostelBulkToken"] = BulkImportTempStore.Put(res);
                TempData["ToastSuccess"] = $"Hostel {res.Entity} import: {res.AddedCount} added, {res.SkippedCount} skipped.";
            }
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab });
    }

    [HttpGet]
    [Authorize(Roles = "SA,WRD")]
    public IActionResult DownloadFailedImportCsv(string token, string entity = "hostel")
    {
        var bytes = BulkImportTempStore.BuildFailedCsvBytes(token);
        if (bytes is null)
            return NotFound("No skipped import rows available for this session.");
        return File(bytes, "text/csv", $"CMS_Hostel_{entity}_FailedRows.csv");
    }
}
