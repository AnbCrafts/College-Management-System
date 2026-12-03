using CMS.Models.Core;
using CMS.Models.Exams;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Exam.Controllers;

[Area("Exam")]
[Authorize]
public sealed class HallTicketsController : Controller
{
    private readonly ICmsApiClient _api;

    public HallTicketsController(ICmsApiClient api) => _api = api;

    [HttpGet]
    [Authorize(Roles = "SA,EXC,HOD,MG,RG")]
    public async Task<IActionResult> Index(int? examId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Hall Ticket Generation & Eligibility";
        var exams = await _api.GetAsync<List<ExamDto>>("exams", ct);
        var selectedExamId = examId ?? exams.FirstOrDefault()?.ExamId;

        var exceptions = selectedExamId.HasValue
            ? await _api.GetAsync<List<HallTicketExceptionDto>>($"exams/{selectedExamId.Value}/hall-tickets/exceptions", ct)
            : [];

        var students = await _api.GetAsync<PagedResult<StudentListItemDto>>("students?pageSize=40", ct);

        ViewBag.Exams = exams;
        ViewBag.SelectedExamId = selectedExamId;
        ViewBag.Exceptions = exceptions;
        ViewBag.Students = students.Items;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Generate(int examId, HallTicketGenerateRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<HallTicketGenerateRequest, HallTicketGenerateResponse>($"exams/{examId}/hall-tickets/generate", model, null, ct);
            TempData["ToastSuccess"] = $"Hall tickets evaluated: {res.EligibleCount} eligible, {res.WithheldCount} withheld.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }

    [HttpGet]
    [Authorize(Roles = "SA,RG,EXC,MG,STU,PAR")]
    public async Task<IActionResult> Print(int examId, int? studentId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Printable Hall Ticket";
        var url = studentId.HasValue
            ? $"exams/{examId}/hall-tickets/student?studentId={studentId.Value}"
            : $"exams/{examId}/hall-tickets/student";
        var ticket = await _api.GetAsync<StudentHallTicketDto>(url, ct);
        return View(ticket);
    }
}
