using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admin.Controllers;

[Area("Admin")]
[Authorize(Roles = "SA")]
public sealed class InstitutionController : Controller
{
    private readonly ICmsApiClient _api;

    public InstitutionController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(CancellationToken ct)
    {
        ViewData["Title"] = "Institution Profile & Theme";
        var profile = await _api.GetAsync<InstitutionProfile?>("institution-profile", ct) ?? new InstitutionProfile();
        return View(new InstitutionProfileUpdateRequest
        {
            Name = profile.Name,
            Address = profile.Address,
            LogoPath = profile.LogoPath,
            Email = profile.Email,
            Phone = profile.Phone,
            Website = profile.Website,
            PrimaryColorHex = string.IsNullOrWhiteSpace(profile.PrimaryColorHex) ? "#3730A3" : profile.PrimaryColorHex,
            Settings = string.IsNullOrWhiteSpace(profile.Settings) ? "{}" : profile.Settings,
            RowVersion = profile.RowVersion
        });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Index(InstitutionProfileUpdateRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PutAsync<InstitutionProfileUpdateRequest, InstitutionProfile?>("institution-profile", model, ct);
            TempData["ToastSuccess"] = "Institution profile updated.";
            return RedirectToAction(nameof(Index));
        }
        catch (ApiClientException ex)
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            return View(model);
        }
    }
}
