using CMS.Models.Core;
using CMS.Models.HostelTransport;
using CMS.Models.Students;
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

    public async Task<IActionResult> Index(CancellationToken ct)
    {
        try
        {
            var routes = await _api.GetAsync<List<TransportRouteDto>>("transport/routes", ct) ?? [];
            ViewBag.Stops = await _api.GetAsync<List<TransportStopDto>>("transport/stops", ct) ?? [];
            ViewBag.Vehicles = await _api.GetAsync<List<TransportVehicleDto>>("transport/vehicles", ct) ?? [];
            ViewBag.Allocations = await _api.GetAsync<List<TransportAllocationDto>>("transport/allocations?activeOnly=true", ct) ?? [];
            ViewBag.Students = (await _api.GetAsync<PagedResult<StudentListItemDto>>("students?pageSize=100", ct))?.Items ?? [];
            return View(routes);
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; return View(new List<TransportRouteDto>()); }
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveRoute(string name, decimal fare, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>("transport/routes", new { name, fare }, ct); TempData["ToastSuccess"] = $"Route '{name}' saved."; }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveStop(int routeId, string name, byte sequence, decimal fare, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>("transport/stops", new { routeId, name, sequence, fare }, ct); TempData["ToastSuccess"] = $"Stop '{name}' saved."; }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveVehicle(string regNo, short capacity, string driverName, string driverMobile, int? routeId, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>("transport/vehicles", new { regNo, capacity, driverName, driverMobile, routeId }, ct); TempData["ToastSuccess"] = $"Vehicle '{regNo}' saved."; }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Allocate(int studentId, int routeId, int stopId, DateTime fromDate, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>("transport/allocations", new { studentId, routeId, stopId, fromDate }, ct); TempData["ToastSuccess"] = "Transport pass allocated."; }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Vacate(int id, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>($"transport/allocations/{id}/vacate", new { }, ct); TempData["ToastSuccess"] = "Transport pass vacated."; }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
