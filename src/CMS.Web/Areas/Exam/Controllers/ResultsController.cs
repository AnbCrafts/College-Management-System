using CMS.Models.Exams;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Exam.Controllers;

[Area("Exam")]
[Authorize]
public sealed class ResultsController : Controller
{
    private readonly ICmsApiClient _api;

    public ResultsController(ICmsApiClient api) => _api = api;

    [HttpGet]
    [Authorize(Roles = "SA,RG,EXC,MG,HOD")]
    public async Task<IActionResult> Index(int? examId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Result Processing, Publishing & Analytics";
        var exams = await _api.GetAsync<List<ExamDto>>("exams", ct);
        var selectedExamId = examId ?? exams.FirstOrDefault()?.ExamId;

        var analytics = selectedExamId.HasValue
            ? await _api.GetAsync<ExamAnalyticsDto>($"exams/{selectedExamId.Value}/analytics", ct)
            : new ExamAnalyticsDto();

        var revaluations = selectedExamId.HasValue
            ? await _api.GetAsync<List<RevaluationDto>>($"exams/revaluations?examId={selectedExamId.Value}", ct)
            : [];

        ViewBag.Exams = exams;
        ViewBag.SelectedExamId = selectedExamId;
        ViewBag.Analytics = analytics;
        ViewBag.Revaluations = revaluations;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Process(int examId, ResultProcessRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<ResultProcessRequest, Dictionary<string, int>>($"exams/{examId}/results/process", model, null, ct);
            TempData["ToastSuccess"] = $"Processed SGPA/CGPA results for {res.GetValueOrDefault("processedCount")} student(s).";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Publish(int examId, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<object, Dictionary<string, int>>($"exams/{examId}/results/publish", new { }, null, ct);
            TempData["ToastSuccess"] = $"Published {res.GetValueOrDefault("publishedCount")} result(s) and queued student notifications.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideRevaluation(int id, int examId, RevaluationDecideRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"exams/revaluations/{id}/decision", model, ct);
            TempData["ToastSuccess"] = $"Revaluation {model.Decision}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }

    [HttpGet]
    [Authorize(Roles = "SA,RG,EXC,MG,HOD,STU,PAR")]
    public async Task<IActionResult> GradeCard(int examId, int? studentId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Official Grade Card";
        var url = studentId.HasValue
            ? $"exams/results/student?studentId={studentId.Value}&examId={examId}"
            : $"exams/results/student?examId={examId}";
        var res = await _api.GetAsync<StudentResultViewDto>(url, ct);
        return View(res);
    }
}
