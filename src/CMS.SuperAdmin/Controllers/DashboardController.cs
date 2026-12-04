using CMS.Models.Platform;
using CMS.SuperAdmin.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.SuperAdmin.Controllers;

[Authorize(Roles = "PSA")]
public sealed class DashboardController : Controller
{
    private readonly IPlatformApiClient _api;
    public DashboardController(IPlatformApiClient api) => _api = api;

    public async Task<IActionResult> Index(CancellationToken ct)
    {
        PlatformDashboardDto? dto = null;
        try { dto = await _api.GetAsync<PlatformDashboardDto>("platform/dashboard", ct); }
        catch (PlatformApiException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(dto ?? new PlatformDashboardDto());
    }

    public IActionResult Error() => View("~/Views/Shared/_ErrorAlert.cshtml", ("An unexpected error occurred.", HttpContext.TraceIdentifier, "/"));
}
