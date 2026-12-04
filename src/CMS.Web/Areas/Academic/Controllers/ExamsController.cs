using CMS.Models.Core;
using CMS.Models.Exams;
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

    public async Task<IActionResult> Index(int page = 1, CancellationToken ct = default)
    {
        PagedResult<ExamDto>? exams = null;
        try
        {
            var examList = await _api.GetAsync<List<ExamDto>>("exams", ct) ?? [];
            exams = new PagedResult<ExamDto> { Items = examList, Page = 1, PageSize = Math.Max(1, examList.Count), TotalCount = examList.Count };
            ViewBag.Revaluations = await _api.GetAsync<List<RevaluationDto>>("exams/revaluations", ct) ?? [];
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Revaluations = new List<RevaluationDto>();
        }
        return View(exams ?? new PagedResult<ExamDto>());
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
        return RedirectToAction(nameof(Index));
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
        return RedirectToAction(nameof(Index));
    }
}
