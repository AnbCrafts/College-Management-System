using CMS.Models.Attendance;
using CMS.Models.Core;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,MG,HOD,FAC")]
public sealed class AttendanceController : Controller
{
    private readonly ICmsApiClient _api;
    public AttendanceController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int? sectionId, int? courseId, int page = 1, CancellationToken ct = default)
    {
        try
        {
            var shortage = await _api.GetAsync<List<AttendanceShortageRowDto>>("attendance/shortage?threshold=75", ct) ?? [];
            var edits = await _api.GetAsync<List<AttendanceEditRequestViewDto>>("attendance/edit-requests", ct) ?? [];
            ViewBag.Shortage = shortage;
            ViewBag.EditRequests = edits;
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Shortage = new List<AttendanceShortageRowDto>();
            ViewBag.EditRequests = new List<AttendanceEditRequestViewDto>();
        }
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideEdit(int id, string status, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object?>($"attendance/edit-requests/{id}/decision", new { decision = status }, ct);
            TempData["ToastSuccess"] = $"Edit request #{id} marked {status}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
