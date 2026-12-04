using CMS.Models.Masters;
using CMS.Models.Core;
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

    public async Task<IActionResult> Index(int? programId, byte fromSemester = 1, CancellationToken ct = default)
    {
        try
        {
            var progs = (await _api.GetAsync<PagedResult<Programs>>("masters/programs?pageSize=50", ct))?.Items ?? [];
            var years = (await _api.GetAsync<PagedResult<AcademicYears>>("masters/academic-years?pageSize=10", ct))?.Items ?? [];
            ViewBag.Programs = progs;
            var pid = programId ?? progs.FirstOrDefault()?.ProgramId ?? 1;
            var activeYearId = years.FirstOrDefault(y => y.IsActive)?.AcademicYearId ?? years.FirstOrDefault()?.AcademicYearId ?? 1;
            ViewBag.ProgramId = pid;
            ViewBag.FromSemester = fromSemester;

            var students = (await _api.GetAsync<PagedResult<StudentListItemDto>>($"students?programId={pid}&pageSize=100", ct))?.Items ?? [];
            var studentIds = students.Where(s => s.CurrentSemesterNo == fromSemester).Select(s => s.StudentId).ToList();

            var preview = studentIds.Count > 0
                ? await _api.PostAsync<List<PromotionEvaluationRowDto>>("students/promotions", new PromotionExecuteRequest
                {
                    FromYearId = activeYearId,
                    ToYearId = activeYearId,
                    ToSemesterNo = (byte)(fromSemester + 1),
                    PreviewOnly = true,
                    RequireClearDues = true,
                    StudentIds = studentIds
                }, ct) ?? []
                : [];
            return View(preview);
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Programs = new List<Programs>();
            return View(new List<PromotionEvaluationRowDto>());
        }
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Execute(int programId, byte fromSemesterNo, int academicYearId = 1, CancellationToken ct = default)
    {
        try
        {
            var students = (await _api.GetAsync<PagedResult<StudentListItemDto>>($"students?programId={programId}&pageSize=100", ct))?.Items ?? [];
            var studentIds = students.Where(s => s.CurrentSemesterNo == fromSemesterNo).Select(s => s.StudentId).ToList();
            if (studentIds.Count == 0)
            {
                TempData["ToastError"] = $"No active students found in Semester {fromSemesterNo}.";
                return RedirectToAction(nameof(Index), new { programId, fromSemester = fromSemesterNo });
            }

            await _api.PostAsync<List<PromotionEvaluationRowDto>>("students/promotions", new PromotionExecuteRequest
            {
                FromYearId = academicYearId,
                ToYearId = academicYearId,
                ToSemesterNo = (byte)(fromSemesterNo + 1),
                PreviewOnly = false,
                RequireClearDues = true,
                StudentIds = studentIds
            }, ct);
            TempData["ToastSuccess"] = $"Bulk promotion executed for Sem {fromSemesterNo} → Sem {fromSemesterNo + 1}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { programId, fromSemester = fromSemesterNo });
    }
}
