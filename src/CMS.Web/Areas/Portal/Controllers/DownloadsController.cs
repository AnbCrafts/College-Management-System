using CMS.Models.Portal;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Portal.Controllers;

[Area("Portal")]
[Authorize(Roles = "SA,RG,MG,STU,PAR")]
public sealed class DownloadsController : Controller
{
    private readonly ICmsApiClient _api;

    public DownloadsController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? studentId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Downloads Hub — Receipts, Hall Tickets & Grade Cards";
        var wards = (User.IsInRole("PAR") || User.IsInRole("STU"))
            ? await _api.GetAsync<List<PortalWardDto>>("portal/wards", ct)
            : [];
        var targetId = studentId ?? wards.FirstOrDefault()?.StudentId;
        var url = targetId.HasValue ? $"portal/downloads?studentId={targetId.Value}" : "portal/downloads";
        var downloads = await _api.GetAsync<PortalDownloadsDto>(url, ct);

        ViewBag.Wards = wards;
        ViewBag.SelectedStudentId = targetId;
        return View(downloads);
    }
}
