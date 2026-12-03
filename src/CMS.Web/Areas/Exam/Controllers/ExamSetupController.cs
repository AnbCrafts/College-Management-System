using CMS.Models.Core;
using CMS.Models.Exams;
using CMS.Models.Faculty;
using CMS.Models.Masters;
using CMS.Models.Timetable;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Exam.Controllers;

[Area("Exam")]
[Authorize(Roles = "SA,RG,MG,EXC,HOD,FAC")]
public sealed class ExamSetupController : Controller
{
    private readonly ICmsApiClient _api;

    public ExamSetupController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? examId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Exam Types, Exams & Date Sheets";
        var types = await _api.GetAsync<List<ExamTypeDto>>("exams/types", ct);
        var exams = await _api.GetAsync<List<ExamDto>>("exams", ct);
        var years = await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=10", ct);
        var programs = await _api.GetAsync<PagedResult<ProgramDto>>("masters/programs?pageSize=50", ct);
        var courses = await _api.GetAsync<PagedResult<CourseDto>>("masters/courses?pageSize=100", ct);
        var rooms = await _api.GetAsync<List<Rooms>>("timetable/rooms", ct);
        var staff = await _api.GetAsync<PagedResult<EmployeeListItemDto>>("faculty/employees?pageSize=50", ct);

        var selectedExamId = examId ?? exams.FirstOrDefault()?.ExamId;
        var schedules = selectedExamId.HasValue
            ? await _api.GetAsync<List<ExamScheduleDto>>($"exams/{selectedExamId.Value}/schedules", ct)
            : [];

        ViewBag.Types = types;
        ViewBag.Exams = exams;
        ViewBag.AcademicYears = years.Items;
        ViewBag.Programs = programs.Items;
        ViewBag.Courses = courses.Items;
        ViewBag.Rooms = rooms;
        ViewBag.Staff = staff.Items;
        ViewBag.SelectedExamId = selectedExamId;
        ViewBag.Schedules = schedules;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveExamType(ExamTypeUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<ExamTypeUpsertRequest, object>("exams/types", model, null, ct);
            TempData["ToastSuccess"] = $"Exam type '{model.Name}' saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveExam(ExamUpsertRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<ExamUpsertRequest, Dictionary<string, int>>("exams", model, null, ct);
            TempData["ToastSuccess"] = $"Exam '{model.Name}' saved.";
            return RedirectToAction(nameof(Index), new { examId = res.GetValueOrDefault("examId") });
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveSchedule(ExamScheduleUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<ExamScheduleUpsertRequest, object>($"exams/{model.ExamId}/schedules", model, null, ct);
            TempData["ToastSuccess"] = "Exam date-sheet schedule added.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId = model.ExamId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteSchedule(int scheduleId, int examId, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync($"exams/schedules/{scheduleId}", ct);
            TempData["ToastSuccess"] = "Schedule removed.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }
}
