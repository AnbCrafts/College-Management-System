using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,MG,HOD,FAC")]
public sealed class LeavesController : Controller
{
    private readonly ICmsApiClient _api;
    public LeavesController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(string? search = null, string? status = null, int page = 1, CancellationToken ct = default)
    {
        PagedResult<LeaveApplicationViewDto>? res = null;
        try
        {
            var list = await _api.GetAsync<List<LeaveApplicationViewDto>>("faculty/leaves", ct) ?? [];
            if (!string.IsNullOrWhiteSpace(status))
                list = list.Where(l => string.Equals(l.Status, status.Trim(), StringComparison.OrdinalIgnoreCase)).ToList();
            if (!string.IsNullOrWhiteSpace(search))
            {
                var s = search.Trim();
                list = list.Where(l =>
                    l.EmployeeName.Contains(s, StringComparison.OrdinalIgnoreCase)
                    || l.EmployeeCode.Contains(s, StringComparison.OrdinalIgnoreCase)
                    || l.Reason.Contains(s, StringComparison.OrdinalIgnoreCase)
                    || l.LeaveTypeName.Contains(s, StringComparison.OrdinalIgnoreCase)).ToList();
            }
            ViewBag.LeaveTypes = await _api.GetAsync<List<LeaveTypes>>("faculty/leave-types", ct) ?? [];
            ViewBag.Employees = await _api.GetAllPagesAsync<EmployeeListItemDto>("faculty/employees", ct: ct);
            const int pageSize = 20;
            var curPage = Math.Max(1, page);
            res = new PagedResult<LeaveApplicationViewDto>
            {
                Items = list.Skip((curPage - 1) * pageSize).Take(pageSize).ToList(),
                Page = curPage,
                PageSize = pageSize,
                TotalCount = list.Count
            };
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        ViewBag.Search = search ?? "";
        ViewBag.Status = status ?? "";
        return View(res ?? new PagedResult<LeaveApplicationViewDto>());
    }

    [HttpPost]
    [Authorize(Roles = "SA,HOD,FAC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Apply(int employeeId, int leaveTypeId, DateTime fromDate, DateTime toDate, decimal days, string reason, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("faculty/leaves", new { employeeId, leaveTypeId, fromDate, toDate, days, reason }, ct);
            TempData["ToastSuccess"] = "Leave application submitted.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,MG,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Decide(int id, string status, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object?>($"faculty/leaves/{id}/decision", new { decision = status }, ct);
            TempData["ToastSuccess"] = $"Leave #{id} marked {status}.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
