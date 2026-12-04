using System.Security.Claims;
using CMS.Models.Portal;
using CMS.Models.ReportsAudit;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Dashboard.Controllers;

[Area("Dashboard")]
[Authorize]
public sealed class HomeController : Controller
{
    private readonly ICmsApiClient _api;
    private readonly IAuthSessionStore _session;

    public HomeController(ICmsApiClient api, IAuthSessionStore session)
    {
        _api = api;
        _session = session;
    }

    public async Task<IActionResult> Index(CancellationToken ct)
    {
        var roles = User.Claims.Where(c => c.Type == ClaimTypes.Role).Select(c => c.Value).ToHashSet(StringComparer.OrdinalIgnoreCase);
        ViewBag.Roles = roles;

        if (roles.Contains("STU") || roles.Contains("PAR"))
        {
            var wardId = _session.GetSelectedWardId();
            var q = wardId.HasValue ? $"portal/dashboard?studentId={wardId.Value}" : "portal/dashboard";
            try
            {
                var portal = await _api.GetAsync<PortalDashboardDto>(q, ct);
                ViewBag.PortalDashboard = portal;
            }
            catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
            {
                ViewBag.ErrorMsg = ex.Message;
                ViewBag.TraceId = ex.TraceId;
            }
            return View();
        }

        if (roles.Contains("SA") || roles.Contains("MG") || roles.Contains("ACC") || roles.Contains("RG"))
        {
            try
            {
                var admin = await _api.GetAsync<AdminDashboardDto>("reports/admin-dashboard", ct);
                ViewBag.AdminDashboard = admin;
            }
            catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
            {
                ViewBag.ErrorMsg = ex.Message;
                ViewBag.TraceId = ex.TraceId;
            }
        }

        return View();
    }
}
