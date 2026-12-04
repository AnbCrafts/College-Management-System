using CMS.Models.Core;
using CMS.Models.Exams;
using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,MG,HOD,FAC,EXC")]
public sealed class ExamsController : Controller
{
    private readonly ICmsApiClient _api;
    public ExamsController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int? examId = null, int? courseId = null, int? examTypeId = null, int page = 1, CancellationToken ct = default)
    {
        PagedResult<ExamDto>? exams = null;
        try
        {
            var examList = await _api.GetAsync<List<ExamDto>>("exams", ct) ?? [];
            exams = new PagedResult<ExamDto> { Items = examList, Page = 1, PageSize = Math.Max(1, examList.Count), TotalCount = examList.Count };
            ViewBag.Revaluations = await _api.GetAsync<List<RevaluationDto>>("exams/revaluations", ct) ?? [];
            ViewBag.ExamTypes = await _api.GetAsync<List<ExamTypeDto>>("exams/types", ct) ?? [];
            ViewBag.Courses = (await _api.GetAsync<PagedResult<CourseDto>>("masters/courses?pageSize=50", ct))?.Items ?? [];

            var targetExamId = examId ?? examList.FirstOrDefault()?.ExamId;
            ViewBag.SelectedExamId = targetExamId;
            ViewBag.SelectedCourseId = courseId;
            ViewBag.SelectedExamTypeId = examTypeId;

            if (targetExamId.HasValue && courseId.HasValue && examTypeId.HasValue)
            {
                ViewBag.MarksGrid = await _api.GetAsync<List<MarksGridRowDto>>(
                    $"exams/{targetExamId.Value}/marks/grid?courseId={courseId.Value}&examTypeId={examTypeId.Value}", ct) ?? [];
            }
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Revaluations ??= new List<RevaluationDto>();
            ViewBag.ExamTypes ??= new List<ExamTypeDto>();
            ViewBag.Courses ??= new List<CourseDto>();
        }
        return View(exams ?? new PagedResult<ExamDto>());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveMark(int examId, int courseId, int examTypeId, int studentId, decimal? marksObtained, bool isAbsent = false, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("exams/marks", new MarksSaveBulkRequest
            {
                ExamId = examId,
                CourseId = courseId,
                ExamTypeId = examTypeId,
                Entries = [new MarkEntryRowRequest { StudentId = studentId, MarksObtained = isAbsent ? null : marksObtained, IsAbsent = isAbsent }]
            }, ct);
            TempData["ToastSuccess"] = $"Marks saved for Student #{studentId}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId, courseId, examTypeId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> LockMarks(int examId, int courseId, int examTypeId, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("exams/marks/lock", new MarksLockActionRequest { ExamId = examId, CourseId = courseId, ExamTypeId = examTypeId }, ct);
            TempData["ToastSuccess"] = "Marks locked.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId, courseId, examTypeId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ApproveMarks(int examId, int courseId, int examTypeId, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("exams/marks/approve", new MarksLockActionRequest { ExamId = examId, CourseId = courseId, ExamTypeId = examTypeId }, ct);
            TempData["ToastSuccess"] = "Marks approved for result processing.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId, courseId, examTypeId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ProcessResults(int examId, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>($"exams/{examId}/results/process", new { }, ct);
            TempData["ToastSuccess"] = $"Results processed for Exam #{examId}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> PublishResults(int examId, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<object?>($"exams/{examId}/results/publish", new { }, ct);
            TempData["ToastSuccess"] = $"Results published for Exam #{examId}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }
}
