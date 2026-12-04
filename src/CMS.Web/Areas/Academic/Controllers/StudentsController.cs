using CMS.Models.Core;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,MG,RG,HOD")]
public sealed class StudentsController : Controller
{
    private readonly ICmsApiClient _api;
    public StudentsController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(string? search, int page = 1, CancellationToken ct = default)
    {
        var q = $"students?page={page}&pageSize=20";
        if (!string.IsNullOrWhiteSpace(search)) q += $"&search={Uri.EscapeDataString(search)}";

        PagedResult<StudentListItemDto>? res = null;
        try { res = await _api.GetAsync<PagedResult<StudentListItemDto>>(q, ct); }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }

        ViewBag.Search = search ?? "";
        return View(res ?? new PagedResult<StudentListItemDto>());
    }

    public async Task<IActionResult> Detail(int id, CancellationToken ct)
    {
        Student360Dto? dto = null;
        try { dto = await _api.GetAsync<Student360Dto>($"students/{id}", ct); }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(dto);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> UpdateStatus(int id, string status, string? remarks, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object?>($"students/{id}/status", new { status, remarks }, ct);
            TempData["ToastSuccess"] = $"Student status updated to {status}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Detail), new { id });
    }
}
