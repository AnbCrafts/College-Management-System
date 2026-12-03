using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Models.HostelTransport;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Campus.Controllers;

[Area("Campus")]
[Authorize(Roles = "SA,RG,MG,WRD,ACC")]
public sealed class HostelController : Controller
{
    private readonly ICmsApiClient _api;

    public HostelController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? hostelId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Hostel Management, Bed Allocation & Mess";
        var hostels = await _api.GetAsync<List<HostelDto>>("hostels", ct);
        var rooms = await _api.GetAsync<List<HostelRoomDto>>($"hostels/rooms?hostelId={hostelId}", ct);
        var occupancy = await _api.GetAsync<List<HostelOccupancySummaryDto>>($"hostels/occupancy?hostelId={hostelId}", ct);
        var allocations = await _api.GetAsync<List<HostelAllocationDto>>($"hostels/allocations?hostelId={hostelId}&activeOnly=true", ct);
        var students = await _api.GetAsync<PagedResult<StudentListItemDto>>("students?pageSize=50", ct);
        var staff = (User.IsInRole("SA") || User.IsInRole("WRD"))
            ? await _api.GetAsync<PagedResult<EmployeeListItemDto>>("faculty/employees?pageSize=40", ct)
            : new PagedResult<EmployeeListItemDto>();

        ViewBag.Hostels = hostels;
        ViewBag.Rooms = rooms;
        ViewBag.Occupancy = occupancy;
        ViewBag.Allocations = allocations;
        ViewBag.Students = students.Items;
        ViewBag.Staff = staff.Items;
        ViewBag.SelectedHostelId = hostelId;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveHostel(HostelUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<HostelUpsertRequest, object>("hostels", model, null, ct);
            TempData["ToastSuccess"] = $"Hostel '{model.Name}' saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveRoom(HostelRoomUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<HostelRoomUpsertRequest, object>("hostels/rooms", model, null, ct);
            TempData["ToastSuccess"] = $"Room '{model.Block}-{model.RoomNo}' saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { hostelId = model.HostelId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Allocate(HostelAllocateRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<HostelAllocateRequest, object>("hostels/allocations", model, null, ct);
            TempData["ToastSuccess"] = "Bed allocated and initial hostel/mess demand generated.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Vacate(int id, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync($"hostels/allocations/{id}/vacate", new { }, null, ct);
            TempData["ToastSuccess"] = "Resident vacated.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> GenerateMessCharges(GenerateMessChargesRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<GenerateMessChargesRequest, Dictionary<string, int>>("hostels/mess-charges", model, null, ct);
            TempData["ToastSuccess"] = $"Generated {res.GetValueOrDefault("demandsCreated")} monthly hostel/mess fee demand(s).";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
