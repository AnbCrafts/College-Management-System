using CMS.Models.Admissions;
using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admission.Controllers;

[Area("Admission")]
[AllowAnonymous]
public sealed class PublicApplyController : Controller
{
    private readonly ICmsApiClient _api;

    public PublicApplyController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(CancellationToken ct)
    {
        ViewData["Title"] = "Online Admission Application";
        await LoadDropdownsAsync(ct);
        return View(new PublicApplicationRequest());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Index(PublicApplicationRequest model, CancellationToken ct)
    {
        try
        {
            var created = await _api.PostAsync<PublicApplicationRequest, ApplicationCreatedResponse>("admissions/applications", model, null, ct);
            TempData["ToastSuccess"] = $"Application {created.ApplicationNo} created (Status: {created.Status}). Complete fee payment to submit.";
            return RedirectToAction(nameof(Payment), new { id = created.ApplicationId, applicationNo = created.ApplicationNo });
        }
        catch (ApiClientException ex)
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            await LoadDropdownsAsync(ct);
            return View(model);
        }
    }

    [HttpGet]
    public IActionResult Payment(int id, string applicationNo)
    {
        ViewData["Title"] = "Application Fee Payment";
        ViewBag.ApplicationId = id;
        ViewBag.ApplicationNo = applicationNo;
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ConfirmPayment(int id, CancellationToken ct)
    {
        try
        {
            var detail = await _api.PostAsync<object, ApplicationDetailDto>($"admissions/applications/{id}/payment", new { }, null, ct);
            TempData["ToastSuccess"] = $"Payment confirmed for {detail.Application.ApplicationNo}. Application status: {detail.Application.Status}.";
            return RedirectToAction(nameof(Track), new { applicationNo = detail.Application.ApplicationNo, dob = detail.Application.DOB.ToString("yyyy-MM-dd") });
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Payment), new { id, applicationNo = "" });
        }
    }

    [HttpGet]
    public async Task<IActionResult> Track(string? applicationNo = null, DateTime? dob = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Track Application Status";
        ViewBag.ApplicationNo = applicationNo;
        ViewBag.Dob = dob?.ToString("yyyy-MM-dd");

        if (string.IsNullOrWhiteSpace(applicationNo) || !dob.HasValue)
            return View((PublicTrackDto?)null);

        try
        {
            var result = await _api.GetAsync<PublicTrackDto>(
                $"admissions/track?applicationNo={Uri.EscapeDataString(applicationNo)}&dob={dob.Value:yyyy-MM-dd}", ct);
            return View(result);
        }
        catch (ApiClientException ex)
        {
            ViewBag.LookupError = ex.Message;
            return View((PublicTrackDto?)null);
        }
    }

    private async Task LoadDropdownsAsync(CancellationToken ct)
    {
        var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct);
        var programs = await _api.GetAsync<PagedResult<ProgramDto>>("masters/programs?pageSize=50", ct);
        ViewBag.AcademicYears = years.Items;
        ViewBag.Programs = programs.Items;
    }
}
