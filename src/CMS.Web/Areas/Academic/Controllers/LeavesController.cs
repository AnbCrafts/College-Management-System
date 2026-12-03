using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,RG,MG,HOD,FAC")]
public sealed class LeavesController : Controller
{
    private readonly ICmsApiClient _api;

    public LeavesController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(string? status = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Faculty Leave Management";
        var leaves = await _api.GetAsync<List<LeaveApplicationViewDto>>($"faculty/leaves?status={Uri.EscapeDataString(status ?? "")}", ct);
        var types = await _api.GetAsync<List<LeaveTypes>>("faculty/leave-types", ct);
        var employees = await _api.GetAsync<PagedResult<EmployeeListItemDto>>("faculty/employees?pageSize=100", ct);

        ViewBag.LeaveTypes = types;
        ViewBag.Employees = employees.Items;
        ViewBag.Status = status;
        return View(leaves);
    }

    [HttpPost]
    [Authorize(Roles = "SA,HOD,FAC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Apply(LeaveApplyRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("faculty/leaves", model, null, ct);
            TempData["ToastSuccess"] = "Leave application submitted.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,MG,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Decide(int id, string decision, string? remarks, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"faculty/leaves/{id}/decision", new LeaveDecideRequest { Decision = decision, Remarks = remarks }, ct);
            TempData["ToastSuccess"] = $"Leave {decision}.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }
}
