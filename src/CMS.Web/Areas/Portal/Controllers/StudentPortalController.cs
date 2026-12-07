using CMS.Models.Exams;
using CMS.Models.Portal;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Portal.Controllers;

[Area("Portal")]
[Authorize(Roles = "SA,RG,STU,PAR")]
public sealed class StudentPortalController : Controller
{
    private readonly ICmsApiClient _api;
    private readonly IAuthSessionStore _session;

    public StudentPortalController(ICmsApiClient api, IAuthSessionStore session)
    {
        _api = api;
        _session = session;
    }

    public async Task<IActionResult> Index(int? examId = null, CancellationToken ct = default)
    {
        var wardId = _session.GetSelectedWardId();
        var isStudentOrParent = User.IsInRole("STU") || User.IsInRole("PAR");
        PortalDashboardDto? dto = null;
        try
        {
            if (isStudentOrParent || User.IsInRole("SA"))
            {
                ViewBag.Wards = await _api.GetAsync<List<PortalWardDto>>("portal/wards", ct) ?? [];
                if (!wardId.HasValue && ViewBag.Wards is List<PortalWardDto> ws && ws.Count > 0)
                    wardId = ws[0].StudentId;
            }
            var q = wardId.HasValue ? $"portal/dashboard?studentId={wardId.Value}" : "portal/dashboard";
            dto = await _api.GetAsync<PortalDashboardDto>(q, ct);
            ViewBag.Downloads = await _api.GetAsync<PortalDownloadsDto>(wardId.HasValue ? $"portal/downloads?studentId={wardId.Value}" : "portal/downloads", ct);
            ViewBag.ProfileUpdates = (wardId.HasValue || isStudentOrParent)
                ? await _api.GetAsync<List<ProfileUpdateRequestDto>>(wardId.HasValue ? $"portal/profile-updates?studentId={wardId.Value}" : "portal/profile-updates", ct) ?? []
                : [];
            ViewBag.StudentResults = await _api.GetAsync<StudentResultViewDto>(wardId.HasValue ? $"exams/results/student?studentId={wardId.Value}" : "exams/results/student", ct);
            var targetExamId = examId ?? (ViewBag.Downloads as PortalDownloadsDto)?.HallTickets.FirstOrDefault()?.ExamId;
            if (targetExamId.HasValue)
                ViewBag.HallTicket = await _api.GetAsync<StudentHallTicketDto>($"exams/{targetExamId.Value}/hall-tickets/student" + (wardId.HasValue ? $"?studentId={wardId.Value}" : ""), ct);
            if (User.IsInRole("SA") || User.IsInRole("RG"))
                ViewBag.ProfileQueue = (await _api.GetAsync<CMS.Models.Core.PagedResult<ProfileUpdateRequestDto>>("portal/profile-updates/queue?status=Pending&pageSize=20", ct))?.Items ?? [];
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        ViewBag.SelectedWardId = wardId;
        return View(dto);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult SwitchWard(int studentId)
    {
        _session.SetSelectedWardId(studentId);
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,STU,PAR")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SubmitProfileUpdate(int? studentId, string fieldName, string newValue, string? reason, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>("portal/profile-updates", new { studentId = studentId ?? _session.GetSelectedWardId(), fieldName, newValue, reason }, ct);
            TempData["ToastSuccess"] = "Profile update request submitted.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideProfileUpdate(int id, string decision, string? reviewRemarks, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object?>($"portal/profile-updates/{id}/decision", new { decision, reviewRemarks }, ct);
            TempData["ToastSuccess"] = $"Profile update #{id} {decision}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
