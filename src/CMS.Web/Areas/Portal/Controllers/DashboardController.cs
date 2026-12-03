using CMS.Models.Portal;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Portal.Controllers;

[Area("Portal")]
[Authorize(Roles = "SA,RG,MG,STU,PAR")]
public sealed class DashboardController : Controller
{
    private readonly ICmsApiClient _api;

    public DashboardController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? studentId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = User.IsInRole("PAR") ? "Parent & Ward Portal" : "Student Self-Service Portal";
        var wards = (User.IsInRole("PAR") || User.IsInRole("STU"))
            ? await _api.GetAsync<List<PortalWardDto>>("portal/wards", ct)
            : [];

        var targetStudentId = studentId ?? wards.FirstOrDefault()?.StudentId;
        var url = targetStudentId.HasValue ? $"portal/dashboard?studentId={targetStudentId.Value}" : "portal/dashboard";
        var dash = await _api.GetAsync<PortalDashboardDto>(url, ct);

        ViewBag.Wards = wards;
        ViewBag.SelectedStudentId = dash.Student?.StudentId ?? targetStudentId;
        return View(dash);
    }
}
