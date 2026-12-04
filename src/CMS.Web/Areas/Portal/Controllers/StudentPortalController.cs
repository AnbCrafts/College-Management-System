using CMS.Models.Portal;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Portal.Controllers;

[Area("Portal")]
[Authorize(Roles = "STU,PAR")]
public sealed class StudentPortalController : Controller
{
    private readonly ICmsApiClient _api;
    private readonly IAuthSessionStore _session;

    public StudentPortalController(ICmsApiClient api, IAuthSessionStore session)
    {
        _api = api;
        _session = session;
    }

    public async Task<IActionResult> Index(CancellationToken ct)
    {
        var wardId = _session.GetSelectedWardId();
        var q = wardId.HasValue ? $"portal/dashboard?studentId={wardId.Value}" : "portal/dashboard";
        PortalDashboardDto? dto = null;
        try { dto = await _api.GetAsync<PortalDashboardDto>(q, ct); }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(dto);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult SwitchWard(int studentId)
    {
        _session.SetSelectedWardId(studentId);
        return RedirectToAction(nameof(Index));
    }
}
