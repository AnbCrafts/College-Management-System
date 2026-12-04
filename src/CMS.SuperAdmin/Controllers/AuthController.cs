using System.Net;
using CMS.Models.Platform;
using CMS.SuperAdmin.Services;
using Microsoft.AspNetCore.Mvc;

namespace CMS.SuperAdmin.Controllers;

public sealed class AuthController : Controller
{
    private readonly IPlatformApiClient _api;
    private readonly IPlatformSessionStore _session;

    public AuthController(IPlatformApiClient api, IPlatformSessionStore session)
    {
        _api = api;
        _session = session;
    }

    [HttpGet]
    public IActionResult Login()
    {
        if (User.Identity?.IsAuthenticated == true)
            return RedirectToAction("Index", "Dashboard");
        return View(new PlatformLoginRequest());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Login(PlatformLoginRequest model, CancellationToken ct)
    {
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
