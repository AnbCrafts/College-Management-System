using System.Net;
using CMS.Models.Auth;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public sealed record DevQuickRoleOption(
    string RoleCode,
    string RoleName,
    string UserName,
    string Description,
    bool HasTwoFactor = false);

public sealed class AccountController : Controller
{
    public static readonly IReadOnlyList<DevQuickRoleOption> DevQuickRoles =
    [
        new("SA",  "Super Admin",     "admin",       "Full college control", true),
        new("MG",  "Principal / Mgmt","principal",   "Executive overview"),
        new("RG",  "Registrar",       "registrar",   "Admissions & records"),
        new("HOD", "Head of Dept",    "hod.cse",     "CSE dept & approvals"),
        new("FAC", "Faculty",         "fac.arjun",   "Attendance & marks"),
        new("EXC", "Exam Controller", "exam.ctrl",   "Exams & results", true),
        new("ACC", "Accountant",      "acc.neha",    "Fees & receipts", true),
        new("LIB", "Librarian",       "lib.karan",   "Catalogue & issues"),
        new("WRD", "Warden",          "warden.ravi", "Hostels & transport"),
        new("STU", "Student",         "stu.ananya",  "Student portal"),
        new("PAR", "Parent",          "par.rajesh",  "Parent ward portal")
    ];

    private const string DevSeedPassword = "Cms@12345";
    private const string DevDefaultCollegeCode = "anbcrafts";

    private readonly ICmsApiClient _api;
    private readonly IAuthSessionStore _session;
    private readonly ITenantContextAccessor _tenant;
    private readonly IWebHostEnvironment _env;

    public AccountController(
        ICmsApiClient api,
        IAuthSessionStore session,
        ITenantContextAccessor tenant,
        IWebHostEnvironment env)
    {
        _api = api;
        _session = session;
        _tenant = tenant;
        _env = env;
    }

    [HttpGet]
    public IActionResult Login(string? returnUrl = null)
    {
        if (User.Identity?.IsAuthenticated == true)
            return RedirectToAction("Index", "Home", new { area = "Dashboard" });

        ViewBag.ReturnUrl = returnUrl;
        ViewBag.DefaultCollegeCode = _tenant.CurrentSlug;
        ViewBag.IsDev = _env.IsDevelopment();
        return View(new LoginRequest { CollegeCode = _tenant.CurrentSlug });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Login(LoginRequest model, string? returnUrl = null, CancellationToken ct = default)
    {
        ViewBag.ReturnUrl = returnUrl;
        ViewBag.IsDev = _env.IsDevelopment();

        if (!string.IsNullOrWhiteSpace(model.CollegeCode))
            _tenant.SetSlugCookie(model.CollegeCode);

        try
        {
            var res = await _api.PostAsync<AuthLoginResult>("auth/login", model, ct);
            if (res == null)
            {
                ViewBag.ErrorMsg = "Empty response from authentication service.";
                return View(model);
            }

            if (res.RequiresTwoFactor)
            {
                TempData["OtpChallenge"] = res.ChallengeToken;
                TempData["OtpDest"] = res.MaskedDestination;
                TempData["OtpDevPreview"] = res.DevOtpPreview;
                return RedirectToAction(nameof(VerifyOtp));
            }

            return await CompleteSignInAsync(res, model.CollegeCode, returnUrl);
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.StatusCode == HttpStatusCode.Locked
                ? $"Account Locked (423): {ex.Message}"
                : ex.Message;
            ViewBag.TraceId = ex.TraceId;
            return View(model);
        }
    }

    /// <summary>
    /// Development/testing-only one-click login for all 11 seeded tenant roles.
    /// Always disabled (404) outside Development environment.
    /// </summary>
    [HttpPost]
    [AllowAnonymous]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DevQuickLogin(string userName, string? collegeCode = null, string? returnUrl = null, CancellationToken ct = default)
    {
        if (!_env.IsDevelopment())
            return NotFound();

        var roleOption = DevQuickRoles.FirstOrDefault(r =>
            r.UserName.Equals(userName?.Trim(), StringComparison.OrdinalIgnoreCase));

        if (roleOption == null)
        {
            TempData["ToastError"] = "Unknown test role selected.";
            return RedirectToAction(nameof(Login), new { returnUrl });
        }

        var effectiveCode = !string.IsNullOrWhiteSpace(collegeCode)
            ? collegeCode.Trim()
            : (_tenant.CurrentSlug ?? DevDefaultCollegeCode);

        _tenant.SetSlugCookie(effectiveCode);

        try
        {
            var res = await _api.PostAsync<AuthLoginResult>(
                "auth/login",
                new LoginRequest
                {
                    UserName = roleOption.UserName,
                    Password = DevSeedPassword,
                    CollegeCode = effectiveCode
                },
                ct);

            if (res == null)
            {
                ViewBag.ErrorMsg = "Empty response from authentication service.";
                ViewBag.ReturnUrl = returnUrl;
                ViewBag.IsDev = true;
                return View(nameof(Login), new LoginRequest { CollegeCode = effectiveCode, UserName = roleOption.UserName });
            }

            if (res.RequiresTwoFactor)
            {
                if (!string.IsNullOrWhiteSpace(res.ChallengeToken) && !string.IsNullOrWhiteSpace(res.DevOtpPreview))
                {
                    res = await _api.PostAsync<AuthLoginResult>(
                        "auth/verify-otp",
                        new OtpVerifyRequest
                        {
                            ChallengeToken = res.ChallengeToken,
                            Otp = res.DevOtpPreview
                        },
                        ct);

                    if (res == null)
                    {
                        ViewBag.ErrorMsg = "Quick-login 2FA verification returned an empty response.";
                        ViewBag.ReturnUrl = returnUrl;
                        ViewBag.IsDev = true;
                        return View(nameof(Login), new LoginRequest { CollegeCode = effectiveCode, UserName = roleOption.UserName });
                    }
                }
                else
                {
                    TempData["OtpChallenge"] = res.ChallengeToken;
                    TempData["OtpDest"] = res.MaskedDestination;
                    TempData["OtpDevPreview"] = res.DevOtpPreview;
                    return RedirectToAction(nameof(VerifyOtp));
                }
            }

            return await CompleteSignInAsync(res, effectiveCode, returnUrl);
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.StatusCode == HttpStatusCode.Locked
                ? $"Account Locked (423): {ex.Message}"
                : $"Quick-login failed for {roleOption.RoleCode} ({roleOption.UserName}): {ex.Message}";
            ViewBag.TraceId = ex.TraceId;
            ViewBag.ReturnUrl = returnUrl;
            ViewBag.IsDev = true;
            return View(nameof(Login), new LoginRequest { CollegeCode = effectiveCode, UserName = roleOption.UserName });
        }
    }

    private async Task<IActionResult> CompleteSignInAsync(AuthLoginResult res, string? collegeCode, string? returnUrl)
    {
        await _session.SignInAsync(res, collegeCode);
        if (res.User?.MustChangePassword == true)
        {
            TempData["ToastWarning"] = "First-login password change is required.";
            return RedirectToAction(nameof(ChangePassword));
        }

        if (!string.IsNullOrWhiteSpace(returnUrl) && Url.IsLocalUrl(returnUrl))
            return Redirect(returnUrl);

        return RedirectToAction("Index", "Home", new { area = "Dashboard" });
    }

    [HttpGet]
    public IActionResult VerifyOtp()
    {
        var token = TempData.Peek("OtpChallenge")?.ToString();
        if (string.IsNullOrWhiteSpace(token))
            return RedirectToAction(nameof(Login));

        ViewBag.Destination = TempData.Peek("OtpDest")?.ToString();
        ViewBag.DevOtp = TempData.Peek("OtpDevPreview")?.ToString();
        return View(new OtpVerifyRequest { ChallengeToken = token });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> VerifyOtp(OtpVerifyRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<AuthLoginResult>("auth/verify-otp", model, ct);
            if (res?.Tokens != null && res.User != null)
            {
                await _session.SignInAsync(res);
                if (res.User.MustChangePassword)
                    return RedirectToAction(nameof(ChangePassword));
                return RedirectToAction("Index", "Home", new { area = "Dashboard" });
            }
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
        }
        return View(model);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ResendOtp(string challengeToken, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<AuthLoginResult>("auth/resend-otp", new OtpResendRequest { ChallengeToken = challengeToken }, ct);
            if (res != null)
            {
                TempData["OtpChallenge"] = res.ChallengeToken;
                TempData["OtpDest"] = res.MaskedDestination;
                TempData["OtpDevPreview"] = res.DevOtpPreview;
                TempData["ToastSuccess"] = "A new OTP has been sent.";
            }
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(VerifyOtp));
    }

    [HttpGet]
    public IActionResult ForgotPassword() => View(new ForgotPasswordRequest());

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ForgotPassword(ForgotPasswordRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("auth/forgot-password", model, ct);
            TempData["ToastSuccess"] = "If the account exists, reset instructions have been dispatched.";
            return RedirectToAction(nameof(ResetPassword));
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            return View(model);
        }
    }

    [HttpGet]
    public IActionResult ResetPassword(string? token = null) => View(new ResetPasswordRequest { Token = token ?? "" });

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ResetPassword(ResetPasswordRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("auth/reset-password", model, ct);
            TempData["ToastSuccess"] = "Password reset successfully. Sign in with your new password.";
            return RedirectToAction(nameof(Login));
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            return View(model);
        }
    }

    [Authorize]
    [HttpGet]
    public IActionResult ChangePassword() => View(new ChangePasswordRequest());

    [Authorize]
    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ChangePassword(ChangePasswordRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("auth/change-password", model, ct);
            await _session.ClearMustChangePasswordClaimAsync();
            TempData["ToastSuccess"] = "Password updated successfully.";
            return RedirectToAction("Index", "Home", new { area = "Dashboard" });
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            return View(model);
        }
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Logout(CancellationToken ct)
    {
        try
        {
            var rt = _session.GetRefreshToken();
            await _api.PostAsync<object?>("auth/logout", new LogoutRequest { RefreshToken = rt, AllDevices = false }, ct);
        }
        catch { }
        await _session.SignOutAsync();
        return RedirectToAction(nameof(Login));
    }

    [HttpGet]
    public IActionResult AccessDenied() => View();

    [HttpGet]
    [Authorize]
    public async Task<IActionResult> MeJson(CancellationToken ct)
    {
        var me = await _api.GetAsync<AuthenticatedUserDto>("auth/me", ct);
        return Json(me);
    }
}
