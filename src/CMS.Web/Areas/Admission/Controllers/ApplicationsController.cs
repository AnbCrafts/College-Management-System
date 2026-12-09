using CMS.Models.Admissions;
using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admission.Controllers;

[Area("Admission")]
[Authorize(Roles = "SA,MG,RG")]
public sealed class ApplicationsController : Controller
{
    private readonly ICmsApiClient _api;
    public ApplicationsController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(string? status, string? search, int page = 1, CancellationToken ct = default)
    {
        var q = $"admissions/applications?page={page}&pageSize=20";
        if (!string.IsNullOrWhiteSpace(status)) q += $"&status={Uri.EscapeDataString(status)}";
        if (!string.IsNullOrWhiteSpace(search)) q += $"&search={Uri.EscapeDataString(search)}";

        PagedResult<ApplicationListItemDto>? res = null;
        try { res = await _api.GetAsync<PagedResult<ApplicationListItemDto>>(q, ct); }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }

        ViewBag.Status = status ?? "";
        ViewBag.Search = search ?? "";
        return View(res ?? new PagedResult<ApplicationListItemDto>());
    }

    public async Task<IActionResult> Detail(int id, CancellationToken ct)
    {
        ApplicationDetailDto? detail = null;
        try
        {
            detail = await _api.GetAsync<ApplicationDetailDto>($"admissions/applications/{id}", ct);
            if (detail != null)
            {
                ViewBag.Batches = (await _api.GetAsync<PagedResult<BatchDto>>($"masters/batches?programId={detail.Application.ProgramId}&pageSize=50", ct))?.Items ?? [];
                ViewBag.Sections = (await _api.GetAsync<PagedResult<SectionDto>>($"masters/sections?programId={detail.Application.ProgramId}&pageSize=50", ct))?.Items ?? [];
            }
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(detail);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Transition(int id, string toStatus, string? remarks, string? rowVersionBase64, CancellationToken ct)
    {
        try
        {
            byte[]? rv = string.IsNullOrWhiteSpace(rowVersionBase64) ? null : Convert.FromBase64String(rowVersionBase64);
            await _api.PatchAsync<object?>($"admissions/applications/{id}/status", new ApplicationTransitionRequest { ToStatus = toStatus, Remarks = remarks, RowVersion = rv }, ct);
            TempData["ToastSuccess"] = $"Application updated to {toStatus}.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Detail), new { id });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ConfirmAdmission(int id, int batchId, int sectionId, string? tempPassword, string? rowVersionBase64, CancellationToken ct)
    {
        try
        {
            byte[]? rv = string.IsNullOrWhiteSpace(rowVersionBase64) ? null : Convert.FromBase64String(rowVersionBase64);
            var res = await _api.PostAsync<ConfirmAdmissionResponse>($"admissions/applications/{id}/confirm", new ConfirmAdmissionRequest { BatchId = batchId, SectionId = sectionId, TemporaryPassword = tempPassword }, ct);
            TempData["ToastSuccess"] = $"Admission confirmed! EnrolmentNo: {res?.EnrolmentNo}";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Detail), new { id });
    }
}
