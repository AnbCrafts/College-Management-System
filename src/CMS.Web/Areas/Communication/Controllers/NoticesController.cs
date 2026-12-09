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
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,MG,HOD,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateNotice(string title, string body, IFormFile? attachment, CancellationToken ct)
    {
        try
        {
            string? attachmentPath = null;
            if (attachment is { Length: > 0 })
            {
                var uploaded = await _api.PostFileAsync<UploadedFileDto>("files/upload?category=notice", attachment, ct);
                attachmentPath = uploaded?.StorageKey;
            }
            await _api.PostAsync<NoticeUpsertResultDto>("communication/notices", new NoticeUpsertRequest
            {
                Title = title,
                Body = body,
                AttachmentPath = attachmentPath,
                Status = "Published"
            }, ct);
            TempData["ToastSuccess"] = "Notice published.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> MarkRead(long id, string? redirectUrl = null, CancellationToken ct = default)
    {
        try
        {
            await _api.PatchAsync<object?>($"communication/notifications/{id}/read", new { }, ct);
            if (string.IsNullOrWhiteSpace(redirectUrl))
                TempData["ToastSuccess"] = "Notification marked as read.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        if (!string.IsNullOrWhiteSpace(redirectUrl) && Url.IsLocalUrl(redirectUrl))
            return Redirect(redirectUrl);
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
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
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
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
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
