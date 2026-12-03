using CMS.Models.Core;
using CMS.Models.Portal;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Portal.Controllers;

[Area("Portal")]
[Authorize]
public sealed class MyProfileController : Controller
{
    private readonly ICmsApiClient _api;

    public MyProfileController(ICmsApiClient api) => _api = api;

    [HttpGet]
    [Authorize(Roles = "SA,RG,MG,STU,PAR")]
    public async Task<IActionResult> Index(int? studentId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Profile Update Requests";
        var wards = (User.IsInRole("PAR") || User.IsInRole("STU"))
            ? await _api.GetAsync<List<PortalWardDto>>("portal/wards", ct)
            : [];
        var targetId = studentId ?? wards.FirstOrDefault()?.StudentId;
        var requests = (targetId.HasValue || User.IsInRole("STU") || User.IsInRole("PAR"))
            ? await _api.GetAsync<List<ProfileUpdateRequestDto>>(
                targetId.HasValue ? $"portal/profile-updates?studentId={targetId.Value}" : "portal/profile-updates",
                ct)
            : [];

        ViewBag.Wards = wards;
        ViewBag.SelectedStudentId = targetId;
        ViewBag.Requests = requests;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,STU,PAR")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Submit(SubmitProfileUpdateRequestDto model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<SubmitProfileUpdateRequestDto, object>("portal/profile-updates", model, null, ct);
            TempData["ToastSuccess"] = "Profile update request submitted for Registrar approval.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { studentId = model.StudentId });
    }

    [HttpGet]
    [Authorize(Roles = "SA,RG")]
    public async Task<IActionResult> Queue(string? status = "Pending", CancellationToken ct = default)
    {
        ViewData["Title"] = "Registrar Profile Update Approval Queue";
        var res = await _api.GetAsync<PagedResult<ProfileUpdateRequestDto>>($"portal/profile-updates/queue?status={Uri.EscapeDataString(status ?? "Pending")}&pageSize=50", ct);
        ViewBag.StatusFilter = status ?? "Pending";
        return View(res);
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Decide(int id, DecideProfileUpdateRequestDto model, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"portal/profile-updates/{id}/decision", model, ct);
            TempData["ToastSuccess"] = $"Profile update request {model.Decision}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Queue));
    }
}
