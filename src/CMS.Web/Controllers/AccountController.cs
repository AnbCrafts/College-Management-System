using CMS.Models.Auth;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public sealed class AccountController : Controller
{
    private static readonly HashSet<string> DevSeedUserNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "admin", "principal", "registrar", "hod.cse", "fac.arjun",
        "exam.ctrl", "acc.neha", "lib.karan", "warden.ravi", "stu.ananya", "par.rajesh"
    };

    private readonly ICmsApiClient _api;
    private readonly IAuthSessionStore _session;
    private readonly IWebHostEnvironment _env;

    public AccountController(ICmsApiClient api, IAuthSessionStore session, IWebHostEnvironment env)
    {
        _api = api;
        _session = session;
        _env = env;
    }

    [HttpGet]
    [AllowAnonymous]
    public IActionResult Login(string? returnUrl = null)
    {
        if (User.Identity?.IsAuthenticated == true)
            return RedirectToAction("Index", "Home");

        ViewData["ReturnUrl"] = returnUrl;
        return View(new LoginRequest());
    }

    [HttpPost]
    [AllowAnonymous]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Login(LoginRequest model, string? returnUrl = null, CancellationToken ct = default)
    {
        ViewData["ReturnUrl"] = returnUrl;
        if (!ModelState.IsValid)
            return View(model);

        try
        {
            var result = await _api.PostAsync<LoginRequest, AuthLoginResult>("auth/login", model, null, ct);
            if (result.RequiresTwoFactor)
            {
                TempData["OtpChallenge"] = result.ChallengeToken;
                TempData["OtpDest"] = result.MaskedDestination;
                TempData["DevOtpPreview"] = result.DevOtpPreview;
                return RedirectToAction(nameof(VerifyOtp), new { returnUrl });
            }

            await _session.SignInAsync(result, ct);

            if (result.User?.MustChangePassword == true)
                return RedirectToAction(nameof(ChangePassword), new { firstLogin = true });

            if (!string.IsNullOrWhiteSpace(returnUrl) && Url.IsLocalUrl(returnUrl))
                return LocalRedirect(returnUrl);

            return RedirectToAction("Index", "Home");
        }
        catch (ApiClientException ex)
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            return View(model);
        }
    }

    // TODO(pre-prod-cleanup): Remove DevQuickLogin action and Login.cshtml test-role panel before final release.
    [HttpPost]
    [AllowAnonymous]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DevQuickLogin(string userName, string? returnUrl = null, CancellationToken ct = default)
    {
        if (!_env.IsDevelopment())
            return NotFound();

        if (string.IsNullOrWhiteSpace(userName) || !DevSeedUserNames.Contains(userName.Trim()))
            return BadRequest("Unsupported test user.");

        try
        {
            var result = await _api.PostAsync<LoginRequest, AuthLoginResult>(
                "auth/login",
                new LoginRequest { UserName = userName.Trim(), Password = "Cms@12345" },
                null,
                ct);

            if (result.RequiresTwoFactor)
            {
                if (string.IsNullOrWhiteSpace(result.ChallengeToken) || string.IsNullOrWhiteSpace(result.DevOtpPreview))
                {
                    TempData["OtpChallenge"] = result.ChallengeToken;
                    TempData["OtpDest"] = result.MaskedDestination;
                    return RedirectToAction(nameof(VerifyOtp), new { returnUrl });
                }

                result = await _api.PostAsync<OtpVerifyRequest, AuthLoginResult>(
                    "auth/verify-otp",
                    new OtpVerifyRequest { ChallengeToken = result.ChallengeToken, Otp = result.DevOtpPreview },
                    null,
                    ct);
            }

            await _session.SignInAsync(result, ct);
            TempData["ToastSuccess"] = $"Signed in as test user '{result.User?.UserName ?? userName}'.";

            if (!string.IsNullOrWhiteSpace(returnUrl) && Url.IsLocalUrl(returnUrl))
                return LocalRedirect(returnUrl);

            return RedirectToAction("Index", "Home");
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Login), new { returnUrl });
        }
    }

    [HttpGet]
    [AllowAnonymous]
    public IActionResult VerifyOtp(string? returnUrl = null)
    {
        var challenge = TempData.Peek("OtpChallenge")?.ToString();
        if (string.IsNullOrWhiteSpace(challenge))
            return RedirectToAction(nameof(Login));

        ViewData["ReturnUrl"] = returnUrl;
        ViewData["MaskedDest"] = TempData.Peek("OtpDest")?.ToString();
        ViewData["DevOtpPreview"] = TempData.Peek("DevOtpPreview")?.ToString();
        return View(new OtpVerifyRequest { ChallengeToken = challenge });
    }

    [HttpPost]
    [AllowAnonymous]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> VerifyOtp(OtpVerifyRequest model, string? returnUrl = null, CancellationToken ct = default)
    {
        ViewData["ReturnUrl"] = returnUrl;
        try
        {
            var result = await _api.PostAsync<OtpVerifyRequest, AuthLoginResult>("auth/verify-otp", model, null, ct);
            await _session.SignInAsync(result, ct);

            if (result.User?.MustChangePassword == true)
                return RedirectToAction(nameof(ChangePassword), new { firstLogin = true });

            if (!string.IsNullOrWhiteSpace(returnUrl) && Url.IsLocalUrl(returnUrl))
                return LocalRedirect(returnUrl);

            return RedirectToAction("Index", "Home");
        }
        catch (ApiClientException ex)
        {
            TempData["OtpChallenge"] = model.ChallengeToken;
            ModelState.AddModelError(string.Empty, ex.Message);
            return View(model);
        }
    }

    [HttpPost]
    [Authorize]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Logout(bool allDevices = false, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync("auth/logout", new LogoutRequest
            {
                RefreshToken = _session.GetRefreshToken(),
                AllDevices = allDevices
            }, null, ct);
        }
        catch (ApiClientException)
        {
            // Clear local cookies even if API session already expired
        }

        await _session.SignOutAsync();
        TempData["ToastSuccess"] = allDevices ? "Logged out from all devices." : "Signed out successfully.";
        return RedirectToAction(nameof(Login));
    }

    [HttpGet]
    [AllowAnonymous]
    public IActionResult ForgotPassword() => View(new ForgotPasswordRequest());

    [HttpPost]
    [AllowAnonymous]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ForgotPassword(ForgotPasswordRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("auth/forgot-password", model, null, ct);
            TempData["ToastSuccess"] = "If the account exists, a reset token has been sent.";
            return RedirectToAction(nameof(ResetPassword));
        }
        catch (ApiClientException ex)
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            return View(model);
        }
    }

    [HttpGet]
    [AllowAnonymous]
    public IActionResult ResetPassword() => View(new ResetPasswordRequest());

    [HttpPost]
    [AllowAnonymous]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ResetPassword(ResetPasswordRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("auth/reset-password", model, null, ct);
            TempData["ToastSuccess"] = "Password reset successfully. Sign in with your new password.";
            return RedirectToAction(nameof(Login));
        }
        catch (ApiClientException ex)
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            return View(model);
        }
    }

    [HttpGet]
    [Authorize]
    public IActionResult ChangePassword(bool firstLogin = false)
    {
        ViewData["FirstLogin"] = firstLogin;
        return View(new ChangePasswordRequest());
    }

    [HttpPost]
    [Authorize]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ChangePassword(ChangePasswordRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("auth/change-password", model, null, ct);
            TempData["ToastSuccess"] = "Password updated. Please sign in again.";
            await _session.SignOutAsync();
            return RedirectToAction(nameof(Login));
        }
        catch (ApiClientException ex)
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            return View(model);
        }
    }

    [HttpGet]
    [AllowAnonymous]
    public IActionResult AccessDenied() => View();
}
