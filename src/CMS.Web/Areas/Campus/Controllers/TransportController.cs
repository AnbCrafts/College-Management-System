using CMS.Models.Core;
using CMS.Models.HostelTransport;
using CMS.Models.Students;
using CMS.Web.Services;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Campus.Controllers;

[Area("Campus")]
[Authorize(Roles = "SA,WRD")]
public sealed class TransportController : Controller
{
    private readonly ICmsApiClient _api;
    public TransportController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int? routeId = null, string tab = "routes", int page = 1, CancellationToken ct = default)
    {
        ViewBag.ActiveTab = tab;
        ViewBag.SelectedRouteId = routeId;
        ViewBag.Page = Math.Max(1, page);
        ViewBag.PageSize = 25;
        var bulkToken = TempData["TransportBulkToken"] as string;
        ViewBag.TransportBulkToken = bulkToken;
        ViewBag.TransportBulkResult = BulkImportTempStore.TryGet(bulkToken);

        try
        {
            var routes = await _api.GetAsync<List<TransportRouteDto>>("transport/routes", ct) ?? [];
            ViewBag.Stops = await _api.GetAsync<List<TransportStopDto>>(routeId.HasValue ? $"transport/stops?routeId={routeId.Value}" : "transport/stops", ct) ?? [];
            ViewBag.Vehicles = await _api.GetAsync<List<TransportVehicleDto>>("transport/vehicles", ct) ?? [];
            ViewBag.Allocations = await _api.GetAsync<List<TransportAllocationDto>>("transport/allocations?activeOnly=true", ct) ?? [];
            ViewBag.Students = await _api.GetAllPagesAsync<StudentListItemDto>("students", ct: ct);
            return View(routes);
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Stops ??= new List<TransportStopDto>();
            ViewBag.Vehicles ??= new List<TransportVehicleDto>();
            ViewBag.Allocations ??= new List<TransportAllocationDto>();
            ViewBag.Students ??= new List<StudentListItemDto>();
            return View(new List<TransportRouteDto>());
        }
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveRoute(int? routeId, string name, decimal fare, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("transport/routes", new TransportRouteUpsertRequest { RouteId = routeId, Name = name, Fare = fare }, ct);
            TempData["ToastSuccess"] = routeId.HasValue ? $"Route '{name}' updated." : $"Route '{name}' saved.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "routes" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteRoute(int id, CancellationToken ct)
    {
        try { await _api.DeleteAsync<object?>($"transport/routes/{id}", ct); TempData["ToastSuccess"] = "Route deleted."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "routes" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveStop(int? stopId, int routeId, string name, short sequence, decimal fare, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("transport/stops", new TransportStopUpsertRequest { StopId = stopId, RouteId = routeId, Name = name, Sequence = sequence, Fare = fare }, ct);
            TempData["ToastSuccess"] = stopId.HasValue ? $"Stop '{name}' updated." : $"Stop '{name}' saved.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "stops", routeId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteStop(int id, int? routeId = null, CancellationToken ct = default)
    {
        try { await _api.DeleteAsync<object?>($"transport/stops/{id}", ct); TempData["ToastSuccess"] = "Stop deleted."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "stops", routeId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveVehicle(int? vehicleId, string regNo, short capacity, string driverName, string driverMobile, int? routeId, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("transport/vehicles", new TransportVehicleUpsertRequest { VehicleId = vehicleId, RegNo = regNo, Capacity = capacity, DriverName = driverName, DriverMobile = driverMobile, RouteId = routeId }, ct);
            TempData["ToastSuccess"] = vehicleId.HasValue ? $"Vehicle '{regNo}' updated." : $"Vehicle '{regNo}' saved.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "vehicles" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteVehicle(int id, CancellationToken ct)
    {
        try { await _api.DeleteAsync<object?>($"transport/vehicles/{id}", ct); TempData["ToastSuccess"] = "Vehicle deleted."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "vehicles" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Allocate(int studentId, int routeId, int stopId, DateTime fromDate, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>("transport/allocations", new { studentId, routeId, stopId, fromDate }, ct); TempData["ToastSuccess"] = "Transport pass allocated."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "allocations" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Vacate(int id, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>($"transport/allocations/{id}/vacate", new { }, ct); TempData["ToastSuccess"] = "Transport pass vacated."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "allocations" });
    }

    [HttpGet]
    public async Task<IActionResult> DownloadBulkTemplate(string entity = "routes", string format = "csv", CancellationToken ct = default)
    {
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);
        var bytes = await _api.GetBytesAsync($"transport/bulk-template?entity={Uri.EscapeDataString(entity)}&format={(isXlsx ? "xlsx" : "csv")}", ct);
        return File(
            bytes,
            isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv",
            $"CMS_Transport_{entity}_Template.{(isXlsx ? "xlsx" : "csv")}");
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [RequestSizeLimit(5_242_880)]
    public async Task<IActionResult> BulkImport(string entity, string tab = "routes", IFormFile? sheetFile = null, CancellationToken ct = default)
    {
        if (sheetFile is not { Length: > 0 })
        {
            TempData["ToastError"] = "Please select a .csv or .xlsx file.";
            return RedirectToAction(nameof(Index), new { tab });
        }

        try
        {
            var res = await _api.PostFileAsync<EntityBulkImportResult>($"transport/bulk-import?entity={Uri.EscapeDataString(entity)}", sheetFile, ct);
            if (res != null)
            {
                TempData["TransportBulkToken"] = BulkImportTempStore.Put(res);
                TempData["ToastSuccess"] = $"Transport {res.Entity} import: {res.AddedCount} added, {res.SkippedCount} skipped.";
            }
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab });
    }

    [HttpGet]
    public IActionResult DownloadFailedImportCsv(string token, string entity = "transport")
    {
        var bytes = BulkImportTempStore.BuildFailedCsvBytes(token);
        if (bytes is null)
            return NotFound("No skipped import rows available for this session.");
        return File(bytes, "text/csv", $"CMS_Transport_{entity}_FailedRows.csv");
    }
}
