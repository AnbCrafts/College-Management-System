using CMS.Models.Core;
using CMS.Models.HostelTransport;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Campus.Controllers;

[Area("Campus")]
[Authorize(Roles = "SA,RG,MG,WRD,ACC")]
public sealed class TransportController : Controller
{
    private readonly ICmsApiClient _api;

    public TransportController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? routeId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Transport Routes, Fleet & Pass Allocation";
        var routes = await _api.GetAsync<List<TransportRouteDto>>("transport/routes", ct);
        var selectedRouteId = routeId ?? routes.FirstOrDefault()?.RouteId;
        var stops = await _api.GetAsync<List<TransportStopDto>>($"transport/stops?routeId={selectedRouteId}", ct);
        var canVehicles = User.IsInRole("SA") || User.IsInRole("RG") || User.IsInRole("MG") || User.IsInRole("WRD");
        var vehicles = canVehicles ? await _api.GetAsync<List<TransportVehicleDto>>("transport/vehicles", ct) : [];
        var allocations = await _api.GetAsync<List<TransportAllocationDto>>($"transport/allocations?routeId={selectedRouteId}&activeOnly=true", ct);
        var students = await _api.GetAsync<PagedResult<StudentListItemDto>>("students?pageSize=50", ct);

        ViewBag.Routes = routes;
        ViewBag.SelectedRouteId = selectedRouteId;
        ViewBag.Stops = stops;
        ViewBag.Vehicles = vehicles;
        ViewBag.Allocations = allocations;
        ViewBag.Students = students.Items;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveRoute(TransportRouteUpsertRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<TransportRouteUpsertRequest, Dictionary<string, int>>("transport/routes", model, null, ct);
            TempData["ToastSuccess"] = $"Route '{model.Name}' saved.";
            return RedirectToAction(nameof(Index), new { routeId = res.GetValueOrDefault("routeId") });
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveStop(TransportStopUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<TransportStopUpsertRequest, object>("transport/stops", model, null, ct);
            TempData["ToastSuccess"] = $"Stop '{model.Name}' saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { routeId = model.RouteId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveVehicle(TransportVehicleUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<TransportVehicleUpsertRequest, object>("transport/vehicles", model, null, ct);
            TempData["ToastSuccess"] = $"Vehicle '{model.RegNo}' saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { routeId = model.RouteId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Allocate(TransportAllocateRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<TransportAllocateRequest, object>("transport/allocations", model, null, ct);
            TempData["ToastSuccess"] = "Transport pass allocated and fare billed.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { routeId = model.RouteId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Vacate(int id, int? routeId, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync($"transport/allocations/{id}/vacate", new { }, null, ct);
            TempData["ToastSuccess"] = "Transport pass vacated.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { routeId });
    }
}
