using CMS.Models.Exams;
using CMS.Models.Portal;
using CMS.Models.Timetable;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Portal.Controllers;

[Area("Portal")]
[Authorize(Roles = "SA,MG,RG,STU,PAR")]
public sealed class StudentPortalController : Controller
{
    private readonly ICmsApiClient _api;
    private readonly IAuthSessionStore _session;

    public StudentPortalController(ICmsApiClient api, IAuthSessionStore session)
    {
        _api = api;
        _session = session;
    }

    public async Task<IActionResult> Index(int? examId = null, int? studentId = null, CancellationToken ct = default)
    {
        var wardId = studentId ?? _session.GetSelectedWardId();
        var isStudentOrParent = User.IsInRole("STU") || User.IsInRole("PAR");
        PortalDashboardDto? dto = null;
        try
        {
            if (isStudentOrParent)
            {
                ViewBag.Wards = await _api.GetAsync<List<PortalWardDto>>("portal/wards", ct) ?? [];
                if (!wardId.HasValue && ViewBag.Wards is List<PortalWardDto> ws && ws.Count > 0)
                    wardId = ws[0].StudentId;
            }

            if (isStudentOrParent || wardId.HasValue)
            {
                var q = wardId.HasValue ? $"portal/dashboard?studentId={wardId.Value}" : "portal/dashboard";
                dto = await _api.GetAsync<PortalDashboardDto>(q, ct);
                ViewBag.StudentDashboard = dto;
                try { ViewBag.Downloads = await _api.GetAsync<PortalDownloadsDto>(wardId.HasValue ? $"portal/downloads?studentId={wardId.Value}" : "portal/downloads", ct); } catch { }
                try { ViewBag.ProfileUpdates = await _api.GetAsync<List<ProfileUpdateRequestDto>>(wardId.HasValue ? $"portal/profile-updates?studentId={wardId.Value}" : "portal/profile-updates", ct) ?? []; } catch { }
                try
                {
                    var resBase = wardId.HasValue ? $"exams/results/student?studentId={wardId.Value}" : "exams/results/student";
                    var resView = await _api.GetAsync<StudentResultViewDto>(examId.HasValue ? (wardId.HasValue ? $"exams/results/student?examId={examId.Value}&studentId={wardId.Value}" : $"exams/results/student?examId={examId.Value}") : resBase, ct);
                    var targetResultExamId = examId ?? resView?.Results.FirstOrDefault()?.ExamId;
                    if (targetResultExamId.HasValue && (resView?.Details.Count ?? 0) == 0)
                    {
                        var detailUrl = $"exams/results/student?examId={targetResultExamId.Value}" + (wardId.HasValue ? $"&studentId={wardId.Value}" : "");
                        var detailView = await _api.GetAsync<StudentResultViewDto>(detailUrl, ct);
                        if (detailView is not null) resView = detailView;
                    }
                    ViewBag.StudentResults = resView;
                    ViewBag.SelectedResultExamId = targetResultExamId;
                }
                catch { }
                var targetExamId = examId ?? (ViewBag.Downloads as PortalDownloadsDto)?.HallTickets.FirstOrDefault()?.ExamId;
                if (targetExamId.HasValue)
                {
                    try { ViewBag.HallTicket = await _api.GetAsync<StudentHallTicketDto>($"exams/{targetExamId.Value}/hall-tickets/student" + (wardId.HasValue ? $"?studentId={wardId.Value}" : ""), ct); } catch { }
                }
            }

            if (User.IsInRole("SA") || User.IsInRole("RG") || User.IsInRole("MG"))
                ViewBag.ProfileQueue = (await _api.GetAsync<CMS.Models.Core.PagedResult<ProfileUpdateRequestDto>>("portal/profile-updates/queue?status=Pending&pageSize=20", ct))?.Items ?? [];
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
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

    [HttpGet]
    public async Task<IActionResult> Academics(int? examId = null, CancellationToken ct = default)
    {
        await Index(examId, null, ct);
        return View(ViewBag.StudentDashboard as PortalDashboardDto ?? (await LoadDashboardSafeAsync(ct)));
    }

    private async Task<PortalDashboardDto?> LoadDashboardSafeAsync(CancellationToken ct)
    {
        var wardId = _session.GetSelectedWardId();
        try { return await _api.GetAsync<PortalDashboardDto>(wardId.HasValue ? $"portal/dashboard?studentId={wardId.Value}" : "portal/dashboard", ct); }
        catch { return null; }
    }

    [HttpGet]
    public async Task<IActionResult> HallTicket(int examId, int? studentId = null, CancellationToken ct = default)
    {
        var wardId = studentId ?? _session.GetSelectedWardId();
        try
        {
            var ticket = await _api.GetAsync<StudentHallTicketDto>(
                $"exams/{examId}/hall-tickets/student" + (wardId.HasValue ? $"?studentId={wardId.Value}" : ""), ct);
            return View(ticket);
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Index));
        }
    }

    [HttpGet]
    [Authorize]
    public async Task<IActionResult> Schedule(CancellationToken ct = default)
    {
        List<TimetableSlotDto> slots = [];
        try
        {
            slots = await _api.GetAsync<List<TimetableSlotDto>>("timetable", ct) ?? [];
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
        }
        return View(slots);
    }

    [HttpPost]
    [Authorize(Roles = "SA,STU,PAR")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SubmitProfileUpdate(int? studentId, string fieldName, string newValue, string? reason, string? returnUrl = null, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("portal/profile-updates", new { studentId = studentId ?? _session.GetSelectedWardId(), fieldName, newValue, reason }, ct);
            TempData["ToastSuccess"] = "Profile update request submitted.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        if (!string.IsNullOrWhiteSpace(returnUrl) && Url.IsLocalUrl(returnUrl))
            return Redirect(returnUrl);
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,MG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideProfileUpdate(int id, string decision, string? reviewRemarks, string? rowVersionBase64 = null, CancellationToken ct = default)
    {
        byte[]? rv = null;
        if (!string.IsNullOrWhiteSpace(rowVersionBase64))
        {
            try { rv = Convert.FromBase64String(rowVersionBase64); } catch { }
        }
        try
        {
            await _api.PatchAsync<object?>($"portal/profile-updates/{id}/decision", new { decision, reviewRemarks, rowVersion = rv }, ct);
            TempData["ToastSuccess"] = $"Profile update #{id} {decision}.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG,STU,PAR")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteProfileUpdate(int id, string? returnUrl = null, CancellationToken ct = default)
    {
        try
        {
            await _api.DeleteAsync<object?>($"portal/profile-updates/{id}", ct);
            TempData["ToastSuccess"] = "Request deleted and removed from admin queue.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        if (!string.IsNullOrWhiteSpace(returnUrl) && Url.IsLocalUrl(returnUrl))
            return Redirect(returnUrl);
        return RedirectToAction(nameof(Index));
    }
}
