using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,RG")]
public sealed class PromotionsController : Controller
{
    private readonly ICmsApiClient _api;
    public PromotionsController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(
        int? programId,
        byte? fromSemester = null,
        string actionMode = "auto",
        bool requireClearDues = true,
        int maxAllowedBacklogs = 4,
        int page = 1,
        CancellationToken ct = default)
    {
        try
        {
            var progs = await _api.GetAllPagesAsync<ProgramDto>("masters/programs", ct: ct);
            var years = (await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct))?.Items ?? [];
            ViewBag.Programs = progs;
            var pid = programId ?? progs.FirstOrDefault()?.ProgramId;
            var selectedProgram = pid.HasValue ? progs.FirstOrDefault(p => p.ProgramId == pid.Value) : null;
            var activeYearId = years.FirstOrDefault(y => y.IsActive)?.AcademicYearId ?? years.FirstOrDefault()?.AcademicYearId;
            var maxSem = selectedProgram?.DurationSemesters ?? (byte)8;
            var sem = fromSemester ?? 1;
            if (sem < 1) sem = 1;
            if (sem > maxSem) sem = maxSem;

            var forceComplete = string.Equals(actionMode, "complete", StringComparison.OrdinalIgnoreCase);
            var forcePromote = string.Equals(actionMode, "promote", StringComparison.OrdinalIgnoreCase);
            var isFinalSem = selectedProgram != null && sem >= maxSem;
            var isCompletionRun = forceComplete || (!forcePromote && isFinalSem);

            ViewBag.ProgramId = pid;
            ViewBag.SelectedProgram = selectedProgram;
            ViewBag.FromSemester = sem;
            ViewBag.ActionMode = actionMode;
            ViewBag.IsFinalSemester = isCompletionRun;
            ViewBag.IsNaturalFinalSem = isFinalSem;
            ViewBag.RequireClearDues = requireClearDues;
            ViewBag.MaxAllowedBacklogs = isCompletionRun ? 0 : maxAllowedBacklogs;
            ViewBag.ActiveYearId = activeYearId;
            ViewBag.Page = Math.Max(1, page);

            if (!pid.HasValue || !activeYearId.HasValue)
                return View(new List<PromotionEvaluationRowDto>());

            var students = await _api.GetAllPagesAsync<StudentListItemDto>($"students?programId={pid.Value}", ct: ct);
            var studentIds = students.Where(s => s.CurrentSemesterNo == sem && s.Status != "PassedOut").Select(s => s.StudentId).ToList();

            var preview = studentIds.Count > 0
                ? await _api.PostAsync<List<PromotionEvaluationRowDto>>("students/promotions", new PromotionExecuteRequest
                {
                    FromYearId = activeYearId.Value,
                    ToYearId = activeYearId.Value,
                    ToSemesterNo = isCompletionRun ? sem : (byte)(sem + 1),
                    Outcome = isCompletionRun ? "PassedOut" : "Promoted",
                    MaxAllowedBacklogs = isCompletionRun ? 0 : maxAllowedBacklogs,
                    RequireClearDues = requireClearDues,
                    AllowEarlyCompletion = forceComplete,
                    PreviewOnly = true,
                    StudentIds = studentIds
                }, ct) ?? []
                : [];
            return View(preview);
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Programs = new List<ProgramDto>();
            return View(new List<PromotionEvaluationRowDto>());
        }
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Execute(
        int programId,
        byte fromSemesterNo,
        int academicYearId,
        string actionMode = "auto",
        bool requireClearDues = true,
        int maxAllowedBacklogs = 4,
        CancellationToken ct = default)
    {
        try
        {
            if (academicYearId <= 0)
            {
                var years = (await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct))?.Items ?? [];
                academicYearId = years.FirstOrDefault(y => y.IsActive)?.AcademicYearId ?? years.FirstOrDefault()?.AcademicYearId ?? 0;
            }

            var progs = await _api.GetAllPagesAsync<ProgramDto>("masters/programs", ct: ct);
            var prog = progs.FirstOrDefault(p => p.ProgramId == programId);
            var forceComplete = string.Equals(actionMode, "complete", StringComparison.OrdinalIgnoreCase);
            var forcePromote = string.Equals(actionMode, "promote", StringComparison.OrdinalIgnoreCase);
            var isFinalSem = prog != null && fromSemesterNo >= prog.DurationSemesters;
            var isCompletionRun = forceComplete || (!forcePromote && isFinalSem);

            var students = await _api.GetAllPagesAsync<StudentListItemDto>($"students?programId={programId}", ct: ct);
            var studentIds = students.Where(s => s.CurrentSemesterNo == fromSemesterNo && s.Status != "PassedOut").Select(s => s.StudentId).ToList();
            if (studentIds.Count == 0)
            {
                TempData["ToastError"] = $"No active students found in Semester {fromSemesterNo}.";
                return RedirectToAction(nameof(Index), new { programId, fromSemester = fromSemesterNo, actionMode, requireClearDues, maxAllowedBacklogs });
            }

            var res = await _api.PostAsync<List<PromotionEvaluationRowDto>>("students/promotions", new PromotionExecuteRequest
            {
                FromYearId = academicYearId,
                ToYearId = academicYearId,
                ToSemesterNo = isCompletionRun ? fromSemesterNo : (byte)(fromSemesterNo + 1),
                Outcome = isCompletionRun ? "PassedOut" : "Promoted",
                MaxAllowedBacklogs = isCompletionRun ? 0 : maxAllowedBacklogs,
                RequireClearDues = requireClearDues,
                AllowEarlyCompletion = forceComplete,
                PreviewOnly = false,
                StudentIds = studentIds
            }, ct) ?? [];

            var processed = res.Count(r => r.IsEligible);
            var held = res.Count(r => !r.IsEligible);
            TempData["ToastSuccess"] = isCompletionRun
                ? $"Course completion / Graduation executed for Sem {fromSemesterNo}: {processed} graduated (PassedOut), {held} held."
                : $"Bulk promotion executed for Sem {fromSemesterNo} → Sem {fromSemesterNo + 1}: {processed} promoted, {held} held.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { programId, fromSemester = fromSemesterNo, actionMode, requireClearDues, maxAllowedBacklogs });
    }
}
