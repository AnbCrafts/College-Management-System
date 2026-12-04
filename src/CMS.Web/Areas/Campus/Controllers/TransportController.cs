using CMS.Models.Core;
using CMS.Models.HostelTransport;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Campus.Controllers;

[Area("Campus")]
[Authorize(Roles = "SA,WRD")]
public sealed class TransportController : Controller
{
    private readonly ICmsApiClient _api;
    public TransportController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(CancellationToken ct)
    {
        try
        {
            var routes = await _api.GetAsync<List<TransportRouteDto>>("transport/routes", ct) ?? [];
            return View(routes);
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; return View(new List<TransportRouteDto>()); }
    }
}
