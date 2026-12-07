using CMS.Models.Masters;
using CMS.Models.Platform;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public sealed class HomeController : Controller
{
    private readonly ICmsApiClient _api;
    private readonly ITenantContextAccessor _tenant;

    public HomeController(ICmsApiClient api, ITenantContextAccessor tenant)
    {
        _api = api;
        _tenant = tenant;
    }

    public async Task<IActionResult> Index(CancellationToken ct)
    {
        if (User.Identity?.IsAuthenticated == true)
            return RedirectToAction("Index", "Home", new { area = "Dashboard" });

        if (!_tenant.IsRootSaas)
            return RedirectToAction(nameof(CollegeHome));

        ViewData["IsLanding"] = true;
        List<SubscriptionPlanDto> plans = [];
        bool apiOnline = false;
        try
        {
            plans = await _api.GetAsync<List<SubscriptionPlanDto>>("public/plans", ct, allowAnonymous: true) ?? [];
            apiOnline = true;
        }
        catch (Exception ex)
        {
            ViewBag.ApiWarning = $"Could not reach CMS.Api ({ex.Message}). Start CMS.Api to load live plans.";
        }

        ViewBag.ApiOnline = apiOnline;
        return View(plans);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ResolveCollege(string query, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(query))
        {
            TempData["ToastWarning"] = "Enter a college slug (e.g. academixone) or college code.";
            return RedirectToAction(nameof(Index));
        }

        var q = Uri.EscapeDataString(query.Trim());
        try
        {
            var tenant = await _api.GetAsync<TenantResolutionDto>($"public/tenants/resolve?slug={q}&collegeCode={q}", ct);
            if (tenant == null)
            {
                TempData["ToastError"] = "College workspace not found.";
                return RedirectToAction(nameof(Index));
            }

            if (!string.Equals(tenant.Status, "Active", StringComparison.OrdinalIgnoreCase))
            {
                return RedirectToAction(nameof(TenantUnavailable), new
                {
                    message = $"College '{tenant.Name}' is currently {tenant.Status}.",
                    code = "TENANT_INACTIVE"
                });
            }

            _tenant.SetSlugCookie(tenant.Slug);
            TempData["ToastSuccess"] = $"Switched to {tenant.Name} ({tenant.Slug}).";
            return RedirectToAction(nameof(CollegeHome));
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Index));
        }
    }

    public async Task<IActionResult> CollegeHome(CancellationToken ct)
    {
        if (_tenant.IsRootSaas)
            return RedirectToAction(nameof(Index));

        InstitutionProfile? profile = null;
        try
        {
            profile = await _api.GetAsync<InstitutionProfile>("institution-profile", ct);
            if (profile != null)
            {
                if (string.Equals(profile.Name, "AcademixOne Institute of Technology", StringComparison.OrdinalIgnoreCase))
                {
                    profile.Name = "AcademixOne";
                }
                ViewData["TenantName"] = profile.Name;
                if (!string.IsNullOrWhiteSpace(profile.PrimaryColorHex))
                    ViewData["TenantPrimaryHex"] = profile.PrimaryColorHex;
            }
        }
        catch (ApiClientException ex) when (ex.ErrorCode is "TENANT_INACTIVE" or "SUBSCRIPTION_EXPIRED")
        {
            return RedirectToAction(nameof(TenantUnavailable), new { message = ex.Message, code = ex.ErrorCode });
        }
        catch (Exception ex)
        {
            ViewBag.ErrorMsg = ex.Message;
        }

        return View(profile);
    }

    public IActionResult SwitchToSaas()
    {
        _tenant.ClearSlugCookie();
        return RedirectToAction(nameof(Index));
    }

    public IActionResult TenantUnavailable(string? message, string? code)
    {
        ViewBag.Message = message ?? "This college workspace is currently suspended or its subscription has expired.";
        ViewBag.Code = code ?? "TENANT_INACTIVE";
        return View();
    }

    public IActionResult Error() => View();
}
