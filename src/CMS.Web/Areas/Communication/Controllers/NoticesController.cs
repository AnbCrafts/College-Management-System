using CMS.Models.Communication;
using CMS.Models.Core;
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

    public async Task<IActionResult> Index(int page = 1, CancellationToken ct = default)
    {
        try
        {
            var list = await _api.GetAsync<List<NoticeDto>>("communication/notices", ct) ?? [];
            var events = await _api.GetAsync<List<CampusEventDto>>("communication/events", ct);
            var notifications = await _api.GetAsync<List<InAppNotificationDto>>("communication/notifications", ct) ?? [];
            ViewBag.Notices = new PagedResult<NoticeDto> { Items = list, Page = 1, PageSize = Math.Max(1, list.Count), TotalCount = list.Count };
            ViewBag.Events = events ?? [];
            ViewBag.Notifications = notifications;
            if (User.IsInRole("SA") || User.IsInRole("RG") || User.IsInRole("MG"))
                ViewBag.Templates = await _api.GetAsync<List<MessageTemplateDto>>("communication/templates", ct) ?? [];
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> MarkRead(long id, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object?>($"communication/notifications/{id}/read", new { }, ct);
            TempData["ToastSuccess"] = "Notification marked as read.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ReadAll(CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("communication/notifications/read-all", new { }, ct);
            TempData["ToastSuccess"] = "All notifications marked as read.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveTemplate(string code, string channel, string? subject, string body, string? dltTemplateId, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("communication/templates", new { code, channel, subject, body, dltTemplateId }, ct);
            TempData["ToastSuccess"] = $"Template '{code}' saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    public async Task<IActionResult> UnreadCount(CancellationToken ct)
    {
        try
        {
            var items = await _api.GetAsync<List<InAppNotificationDto>>("communication/notifications?unreadOnly=true", ct) ?? [];
            return Json(new { count = items.Count });
        }
        catch
        {
            return Json(new { count = 0 });
        }
    }
}
