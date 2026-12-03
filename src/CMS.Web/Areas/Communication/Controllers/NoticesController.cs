using CMS.Models.Communication;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Communication.Controllers;

[Area("Communication")]
[Authorize]
public sealed class NoticesController : Controller
{
    private readonly ICmsApiClient _api;

    public NoticesController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(CancellationToken ct = default)
    {
        ViewData["Title"] = "Notices, Alerts & Campus Events";
        var notices = await _api.GetAsync<List<NoticeDto>>("communication/notices", ct);
        var notifications = await _api.GetAsync<List<InAppNotificationDto>>("communication/notifications", ct);
        var events = await _api.GetAsync<List<CampusEventDto>>("communication/events", ct);

        ViewBag.Notices = notices;
        ViewBag.Notifications = notifications;
        ViewBag.Events = events;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,MG,HOD,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> PublishNotice(string Title, string Body, string TargetType, string Status, List<string>? Channels, CancellationToken ct)
    {
        try
        {
            var req = new NoticeUpsertRequest
            {
                Title = Title,
                Body = Body,
                Status = string.IsNullOrWhiteSpace(Status) ? "Published" : Status,
                Targets = [new NoticeTargetRequest { TargetType = string.IsNullOrWhiteSpace(TargetType) ? "All" : TargetType }],
                Channels = Channels is { Count: > 0 } ? Channels : ["InApp"]
            };
            var res = await _api.PostAsync<NoticeUpsertRequest, NoticeUpsertResultDto>("communication/notices", req, null, ct);
            TempData["ToastSuccess"] = $"Notice saved (#{res.NoticeId}) and {res.NotificationsQueued} notification(s) queued.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> MarkRead(long id, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"communication/notifications/{id}/read", new { }, ct);
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    public async Task<IActionResult> NotificationsJson(CancellationToken ct = default)
    {
        var notifications = await _api.GetAsync<List<InAppNotificationDto>>("communication/notifications", ct);
        return Json(notifications);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> MarkReadJson(long id, CancellationToken ct = default)
    {
        await _api.PatchAsync($"communication/notifications/{id}/read", new { }, ct);
        return Json(new { success = true, id });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> MarkAllRead(CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("communication/notifications/read-all", new { }, null, ct);
            TempData["ToastSuccess"] = "All notifications marked as read.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,MG,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveEvent(CampusEventUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<CampusEventUpsertRequest, object>("communication/events", model, null, ct);
            TempData["ToastSuccess"] = $"Event '{model.Title}' added.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
