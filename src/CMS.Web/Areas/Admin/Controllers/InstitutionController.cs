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
        InstitutionProfile? dto = null;
        try { dto = await _api.GetAsync<InstitutionProfile>("institution-profile", ct); }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(dto ?? new InstitutionProfile());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Index(InstitutionProfile model, IFormFile? logoFile, CancellationToken ct)
    {
        try
        {
            if (logoFile is { Length: > 0 })
            {
                var uploaded = await _api.PostFileAsync<UploadedFileDto>("files/upload?category=general", logoFile, ct);
                if (uploaded != null)
                    model.LogoPath = uploaded.StorageKey;
            }
            await _api.PutAsync<object?>("institution-profile", model, ct);
            TempData["ToastSuccess"] = "Institution branding & profile updated.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(model);
    }
}
