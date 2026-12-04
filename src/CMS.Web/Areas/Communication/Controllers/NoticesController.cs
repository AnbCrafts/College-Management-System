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
            ViewBag.Notices = new PagedResult<NoticeDto> { Items = list, Page = 1, PageSize = Math.Max(1, list.Count), TotalCount = list.Count };
            ViewBag.Events = events ?? [];
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View();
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
