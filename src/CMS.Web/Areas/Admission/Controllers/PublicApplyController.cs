using CMS.Models.Masters;
using CMS.Models.Admissions;
using CMS.Models.Core;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admission.Controllers;

[Area("Admission")]
public sealed class PublicApplyController : Controller
{
    private readonly ICmsApiClient _api;
    private readonly ITenantContextAccessor _tenant;

    public PublicApplyController(ICmsApiClient api, ITenantContextAccessor tenant)
    {
        _api = api;
        _tenant = tenant;
    }

    [HttpGet]
    public async Task<IActionResult> Index(CancellationToken ct)
    {
        if (_tenant.IsRootSaas)
            _tenant.SetSlugCookie("academixone");

        await LoadDropdownsAsync(ct);
        return View(new PublicApplicationRequest());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Index(PublicApplicationRequest model, IFormFile? documentFile, CancellationToken ct)
    {
        try
        {
            string? docNote = null;
            if (documentFile is { Length: > 0 })
            {
                var uploaded = await _api.PostFileAsync<UploadedFileDto>("files/public-upload?category=admission", documentFile, ct, allowAnonymous: true);
                if (uploaded != null) docNote = $" Document scanned ({uploaded.OriginalFileName}).";
            }

            var created = await _api.PostAsync<ApplicationCreatedResponse>("admissions/applications", model, ct);
            if (created != null)
            {
                TempData["ToastSuccess"] = $"Application {created.ApplicationNo} created (PaymentPending).{docNote}";
                return RedirectToAction(nameof(Payment), new { id = created.ApplicationId, applicationNo = created.ApplicationNo, token = created.ApplicationToken });
            }
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
        }

        await LoadDropdownsAsync(ct);
        return View(model);
    }

    [HttpGet]
    public IActionResult Payment(int id, string applicationNo, string? token)
    {
        ViewBag.ApplicationId = id;
        ViewBag.ApplicationNo = applicationNo;
        ViewBag.Token = token;
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ConfirmPayment(int id, string applicationNo, string? paymentRef, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>($"admissions/applications/{id}/payment", new { amount = 1200m, paymentReference = paymentRef ?? $"PAY-{DateTime.UtcNow:yyyyMMddHHmmss}" }, ct);
            TempData["ToastSuccess"] = $"Fee paid! Application {applicationNo} is now Submitted.";
            return RedirectToAction(nameof(Track), new { applicationNo });
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.ApplicationId = id;
            ViewBag.ApplicationNo = applicationNo;
            return View("Payment");
        }
    }

    [HttpGet]
    public async Task<IActionResult> Track(string? applicationNo, DateTime? dob, CancellationToken ct)
    {
        PublicTrackDto? result = null;
        if (!string.IsNullOrWhiteSpace(applicationNo))
        {
            try
            {
                var q = $"admissions/track?applicationNo={Uri.EscapeDataString(applicationNo.Trim())}";
                if (dob.HasValue) q += $"&dob={dob.Value:yyyy-MM-dd}";
                result = await _api.GetAsync<PublicTrackDto>(q, ct);
            }
            catch (ApiClientException ex)
            {
                ViewBag.ErrorMsg = ex.Message;
                ViewBag.TraceId = ex.TraceId;
            }
        }

        ViewBag.QueryAppNo = applicationNo ?? "";
        ViewBag.QueryDob = dob?.ToString("yyyy-MM-dd") ?? "";
        return View(result);
    }

    private async Task LoadDropdownsAsync(CancellationToken ct)
    {
        try
        {
            var years = await _api.GetAsync<PagedResult<AcademicYears>>("masters/academic-years?pageSize=20", ct);
            var progs = await _api.GetAsync<PagedResult<Programs>>("masters/programs?pageSize=50", ct);
            ViewBag.Years = years?.Items ?? [];
            ViewBag.Programs = progs?.Items ?? [];
        }
        catch (ApiClientException ex)
        {
            ViewBag.Years = new List<AcademicYears>();
            ViewBag.Programs = new List<Programs>();
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
        }
    }
}
