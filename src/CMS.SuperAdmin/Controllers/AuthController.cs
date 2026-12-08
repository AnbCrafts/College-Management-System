using System.Net;
using CMS.Models.Platform;
using CMS.SuperAdmin.Services;
using Microsoft.AspNetCore.Mvc;

namespace CMS.SuperAdmin.Controllers;

public sealed class AuthController : Controller
{
    private const string DevPlatformUserName = "platform.admin";
    private const string DevPlatformPassword = "Cms@12345";

    private readonly IPlatformApiClient _api;
    private readonly IPlatformSessionStore _session;
    private readonly IWebHostEnvironment _env;

    public AuthController(IPlatformApiClient api, IPlatformSessionStore session, IWebHostEnvironment env)
    {
        _api = api;
        _session = session;
        _env = env;
    }

    [HttpGet]
    public IActionResult Login()
    {
        if (User.Identity?.IsAuthenticated == true)
            return RedirectToAction("Index", "Dashboard");
        ViewBag.IsDev = _env.IsDevelopment();
        return View(new PlatformLoginRequest());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Login(PlatformLoginRequest model, CancellationToken ct)
    {
        ViewBag.IsDev = _env.IsDevelopment();
        try
        {
            var res = await _api.PostAsync<PlatformAuthResult>("platform/auth/login", model, ct);
            if (res == null)
            {
                ViewBag.ErrorMsg = "Empty response from platform auth service.";
                return View(model);
            }

            await _session.SignInAsync(res);
            TempData["ToastSuccess"] = $"Signed in as {res.User.UserName} (PSA).";
            return RedirectToAction("Index", "Dashboard");
        }
        catch (PlatformApiException ex)
        {
            ViewBag.ErrorMsg = ex.StatusCode == HttpStatusCode.Locked ? $"Account Locked (423): {ex.Message}" : ex.Message;
            ViewBag.TraceId = ex.TraceId;
            return View(model);
        }
        catch (HttpRequestException)
        {
            ViewBag.ErrorMsg = "Unable to reach the AcademixOne API service. Please ensure CMS.Api is running.";
            return View(model);
        }
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DevQuickLogin(CancellationToken ct)
    {
        if (!_env.IsDevelopment())
            return NotFound();

        return await Login(new PlatformLoginRequest
        {
            UserName = DevPlatformUserName,
            Password = DevPlatformPassword
        }, ct);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Logout()
    {
        await _session.SignOutAsync();
        return RedirectToAction(nameof(Login));
    }

    [HttpGet]
    public IActionResult AccessDenied() => View();
}
