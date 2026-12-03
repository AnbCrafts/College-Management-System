using CMS.Models.Communication;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Communication.Controllers;

[Area("Communication")]
[Authorize]
public sealed class GrievancesController : Controller
{
    private readonly ICmsApiClient _api;

    public GrievancesController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(string? status = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Helpdesk & Grievance Tickets";
        var tickets = await _api.GetAsync<List<GrievanceDto>>($"communication/grievances?status={Uri.EscapeDataString(status ?? "")}", ct);
        ViewBag.StatusFilter = status;
        return View(tickets);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Raise(RaiseGrievanceRequest model, CancellationToken ct)
    {
        try
        {
            var created = await _api.PostAsync<RaiseGrievanceRequest, GrievanceDto>("communication/grievances", model, null, ct);
            TempData["ToastSuccess"] = $"Ticket {created.TicketNo} raised.";
            return RedirectToAction(nameof(Detail), new { id = created.TicketId });
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Index));
        }
    }

    [HttpGet]
    public async Task<IActionResult> Detail(int id, CancellationToken ct = default)
    {
        ViewData["Title"] = $"Grievance #{id}";
        var detail = await _api.GetAsync<GrievanceDetailDto>($"communication/grievances/{id}", ct);
        return View(detail);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> AddComment(int id, AddGrievanceCommentRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync($"communication/grievances/{id}/comments", model, null, ct);
            TempData["ToastSuccess"] = "Comment posted.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Detail), new { id });
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,MG,HOD,ACC,EXC,LIB,WRD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> UpdateStatus(int id, UpdateGrievanceStatusRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"communication/grievances/{id}/status", model, ct);
            TempData["ToastSuccess"] = $"Ticket status updated to {model.Status}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Detail), new { id });
    }
}
