using CMS.Models.Core;
using CMS.Models.Exams;
using CMS.Models.Masters;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Exam.Controllers;

[Area("Exam")]
[Authorize(Roles = "SA,EXC,HOD,FAC")]
public sealed class MarksController : Controller
{
    private readonly ICmsApiClient _api;

    public MarksController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? examId = null, int? courseId = null, int? examTypeId = null, int? sectionId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Marks Entry, Faculty Lock & HOD Approval";
        var exams = await _api.GetAsync<List<ExamDto>>("exams", ct);
        var types = await _api.GetAsync<List<ExamTypeDto>>("exams/types", ct);
        var courses = await _api.GetAsync<PagedResult<CourseDto>>("masters/courses?pageSize=100", ct);
        var sections = await _api.GetAsync<PagedResult<SectionDto>>("masters/sections?pageSize=50", ct);

        var selExam = examId ?? exams.FirstOrDefault()?.ExamId;
        var selCourse = courseId ?? courses.Items.FirstOrDefault()?.CourseId;
        var selType = examTypeId ?? types.FirstOrDefault()?.ExamTypeId;

        var grid = selExam.HasValue && selCourse.HasValue && selType.HasValue
            ? await _api.GetAsync<List<MarksGridRowDto>>($"exams/{selExam.Value}/marks/grid?courseId={selCourse.Value}&examTypeId={selType.Value}&sectionId={sectionId}", ct)
            : [];

        var canStatus = User.IsInRole("SA") || User.IsInRole("EXC") || User.IsInRole("HOD") || User.IsInRole("MG");
        var statusMatrix = selExam.HasValue && canStatus
            ? await _api.GetAsync<List<MarksCompletionStatusDto>>($"exams/{selExam.Value}/marks/status", ct)
            : [];

        ViewBag.Exams = exams;
        ViewBag.Types = types;
        ViewBag.Courses = courses.Items;
        ViewBag.Sections = sections.Items;
        ViewBag.SelectedExamId = selExam;
        ViewBag.SelectedCourseId = selCourse;
        ViewBag.SelectedExamTypeId = selType;
        ViewBag.SelectedSectionId = sectionId;
        ViewBag.Grid = grid;
        ViewBag.StatusMatrix = statusMatrix;
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveBulk(MarksSaveBulkRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<MarksSaveBulkRequest, Dictionary<string, int>>("exams/marks", model, null, ct);
            TempData["ToastSuccess"] = $"Saved marks for {res.GetValueOrDefault("rowsSaved")} student(s).";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId = model.ExamId, courseId = model.CourseId, examTypeId = model.ExamTypeId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Lock(MarksLockActionRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("exams/marks/lock", model, null, ct);
            TempData["ToastSuccess"] = "Marks locked by faculty.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId = model.ExamId, courseId = model.CourseId, examTypeId = model.ExamTypeId, sectionId = model.SectionId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Approve(MarksLockActionRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("exams/marks/approve", model, null, ct);
            TempData["ToastSuccess"] = "Marks approved by HOD.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId = model.ExamId, courseId = model.CourseId, examTypeId = model.ExamTypeId, sectionId = model.SectionId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Unlock(MarksLockActionRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync("exams/marks/unlock", model, null, ct);
            TempData["ToastSuccess"] = "Marks unlocked for correction.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId = model.ExamId, courseId = model.CourseId, examTypeId = model.ExamTypeId, sectionId = model.SectionId });
    }
}
