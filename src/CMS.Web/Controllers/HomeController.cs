using System.Diagnostics;
using CMS.Web.Models;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public class HomeController : Controller
{
    private readonly ICmsApiClient _api;

    public HomeController(ICmsApiClient api) => _api = api;

    [AllowAnonymous]
    public async Task<IActionResult> Index(CancellationToken ct)
    {
        ViewData["Title"] = "Dashboard";
        try
        {
            var ready = await _api.GetAsync<object>("health/ready", ct);
            ViewBag.ApiStatus = ready is not null ? "Connected" : "Degraded";
        }
        catch
        {
            ViewBag.ApiStatus = "Offline";
        }
        return View();
    }

    [ResponseCache(Duration = 0, Location = ResponseCacheLocation.None, NoStore = true)]
    public IActionResult Error()
    {
        return View(new ErrorViewModel { RequestId = Activity.Current?.Id ?? HttpContext.TraceIdentifier });
    }
}
