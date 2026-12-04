using CMS.Models.Core;
using CMS.Models.HostelTransport;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Campus.Controllers;

[Area("Campus")]
[Authorize(Roles = "SA,WRD,ACC")]
public sealed class HostelController : Controller
{
    private readonly ICmsApiClient _api;
    public HostelController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(CancellationToken ct)
    {
        try
        {
            var hostels = await _api.GetAsync<List<HostelDto>>("hostels", ct) ?? [];
            return View(hostels);
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; return View(new List<HostelDto>()); }
    }
}
