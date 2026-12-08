using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Models.HostelTransport;
using CMS.Models.Students;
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

    public async Task<IActionResult> Index(CancellationToken ct)
    {
        try
        {
            var hostels = await _api.GetAsync<List<HostelDto>>("hostels", ct) ?? [];
            ViewBag.Rooms = await _api.GetAsync<List<HostelRoomDto>>("hostels/rooms", ct) ?? [];
            ViewBag.Occupancy = await _api.GetAsync<List<HostelOccupancySummaryDto>>("hostels/occupancy", ct) ?? [];
            ViewBag.Allocations = await _api.GetAsync<List<HostelAllocationDto>>("hostels/allocations?activeOnly=true", ct) ?? [];
            if (User.IsInRole("SA") || User.IsInRole("WRD"))
            {
                ViewBag.Students = (await _api.GetAsync<PagedResult<StudentListItemDto>>("students?pageSize=100", ct))?.Items ?? [];
                ViewBag.Staff = (await _api.GetAsync<PagedResult<EmployeeListItemDto>>("faculty/employees?pageSize=100", ct))?.Items ?? [];
            }
            return View(hostels);
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; return View(new List<HostelDto>()); }
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveHostel(string name, string gender = "Male", int? wardenEmployeeId = null, CancellationToken ct = default)
    {
        try { await _api.PostAsync<object?>("hostels", new { name, gender, wardenEmployeeId }, ct); TempData["ToastSuccess"] = $"Hostel '{name}' saved."; }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveRoom(int hostelId, string block, string roomNo, byte bedCapacity, decimal monthlyFee, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>("hostels/rooms", new { hostelId, block, roomNo, bedCapacity, monthlyFee }, ct); TempData["ToastSuccess"] = $"Room {block}-{roomNo} saved."; }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Allocate(int studentId, int roomId, DateTime fromDate, decimal messCharge = 2500, CancellationToken ct = default)
    {
        try { await _api.PostAsync<object?>("hostels/allocations", new { studentId, roomId, fromDate, messCharge }, ct); TempData["ToastSuccess"] = "Hostel bed allocated."; }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Vacate(int id, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>($"hostels/allocations/{id}/vacate", new { }, ct); TempData["ToastSuccess"] = "Hostel bed vacated."; }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,WRD,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> PostMessCharges(int? hostelId, string billingMonth, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>("hostels/mess-charges", new { hostelId, billingMonth }, ct); TempData["ToastSuccess"] = $"Mess charges posted for {billingMonth}."; }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
