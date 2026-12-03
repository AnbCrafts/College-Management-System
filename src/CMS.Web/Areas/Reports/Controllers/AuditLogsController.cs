using CMS.Models.Core;
using CMS.Models.ReportsAudit;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Reports.Controllers;

[Area("Reports")]
[Authorize(Roles = "SA,MG")]
public sealed class AuditLogsController : Controller
{
    private readonly ICmsApiClient _api;

    public AuditLogsController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(string? entity = null, string? actionFilter = null, int page = 1, CancellationToken ct = default)
    {
        ViewData["Title"] = "Immutable Audit Trail";
        var res = await _api.GetAsync<PagedResult<AuditLogItemDto>>(
            $"audit-logs?entity={Uri.EscapeDataString(entity ?? "")}&action={Uri.EscapeDataString(actionFilter ?? "")}&page={page}&pageSize=30",
            ct);
        ViewBag.Entity = entity;
        ViewBag.ActionFilter = actionFilter;
        return View(res);
    }
}
