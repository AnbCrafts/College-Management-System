using CMS.Models.Admissions;
using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admission.Controllers;

[Area("Admission")]
[Authorize(Roles = "SA,RG,MG")]
public sealed class ApplicationsController : Controller
{
    private readonly ICmsApiClient _api;

    public ApplicationsController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index([FromQuery] ApplicationSearchFilter filter, CancellationToken ct)
    {
        ViewData["Title"] = "Admission Applications";
        ViewBag.Filter = filter;
        var result = await _api.GetAsync<PagedResult<ApplicationListItemDto>>(
            $"admissions/applications?page={filter.Page}&pageSize={filter.PageSize}&status={Uri.EscapeDataString(filter.Status ?? "")}&search={Uri.EscapeDataString(filter.Search ?? "")}", ct);
        return View(result);
    }

    [HttpGet]
    public async Task<IActionResult> Detail(int id, CancellationToken ct)
    {
        ViewData["Title"] = "Application Detail";
        var detail = await _api.GetAsync<ApplicationDetailDto>($"admissions/applications/{id}", ct);
        var batches = await _api.GetAsync<PagedResult<BatchDto>>($"masters/batches?programId={detail.Application.ProgramId}&pageSize=50", ct);
        var sections = await _api.GetAsync<PagedResult<SectionDto>>($"masters/sections?programId={detail.Application.ProgramId}&pageSize=50", ct);
        ViewBag.Batches = batches.Items;
        ViewBag.Sections = sections.Items;
        return View(detail);
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Transition(int id, string toStatus, string? remarks, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"admissions/applications/{id}/status", new ApplicationTransitionRequest
            {
                ToStatus = toStatus,
                Remarks = remarks
            }, ct);
            TempData["ToastSuccess"] = $"Application status updated to {toStatus}.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Detail), new { id });
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Confirm(int id, ConfirmAdmissionRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<ConfirmAdmissionRequest, ConfirmAdmissionResponse>($"admissions/applications/{id}/confirm", model, null, ct);
            TempData["ToastSuccess"] = $"Admission confirmed! Student EnrolmentNo: {res.EnrolmentNo}";
            return RedirectToAction("Detail", "Students", new { area = "Academic", id = res.StudentId });
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Detail), new { id });
        }
    }
}
