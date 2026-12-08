using CMS.Models.Core;
using CMS.Models.Exams;
using CMS.Models.Faculty;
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

    private static byte[]? DecodeRowVersion(string? rowVersionBase64)
    {
        if (string.IsNullOrWhiteSpace(rowVersionBase64)) return null;
        try { return Convert.FromBase64String(rowVersionBase64); }
        catch (FormatException) { return null; }
    }

    public async Task<IActionResult> Index(int? examId = null, int? courseId = null, int? examTypeId = null, int? sectionId = null, int page = 1, CancellationToken ct = default)
    {
        PagedResult<ExamDto>? exams = null;
        try
        {
            var examList = await _api.GetAsync<List<ExamDto>>("exams", ct) ?? [];
            exams = new PagedResult<ExamDto> { Items = examList, Page = 1, PageSize = Math.Max(1, examList.Count), TotalCount = examList.Count };
            ViewBag.Revaluations = (User.IsInRole("SA") || User.IsInRole("EXC") || User.IsInRole("HOD") || User.IsInRole("STU"))
                ? await _api.GetAsync<List<RevaluationDto>>("exams/revaluations", ct) ?? []
                : [];
            ViewBag.ExamTypes = await _api.GetAsync<List<ExamTypeDto>>("exams/types", ct) ?? [];
            ViewBag.Courses = (await _api.GetAsync<PagedResult<CourseDto>>("masters/courses?pageSize=200", ct))?.Items ?? [];
            ViewBag.Programs = (await _api.GetAsync<PagedResult<ProgramDto>>("masters/programs?pageSize=100", ct))?.Items ?? [];
            ViewBag.Years = (await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct))?.Items ?? [];
            try { ViewBag.Sections = (await _api.GetAsync<PagedResult<SectionDto>>("masters/sections?pageSize=200", ct))?.Items ?? []; }
            catch { ViewBag.Sections = new List<SectionDto>(); }
            try { ViewBag.Employees = (await _api.GetAsync<PagedResult<EmployeeListItemDto>>("faculty/employees?pageSize=200", ct))?.Items ?? []; }
            catch { ViewBag.Employees = new List<EmployeeListItemDto>(); }
            try { ViewBag.Rooms = await _api.GetAsync<List<CMS.Models.Timetable.Rooms>>("timetable/rooms", ct) ?? []; }
            catch { ViewBag.Rooms = new List<CMS.Models.Timetable.Rooms>(); }

            var targetExamId = (examId.HasValue && examList.Any(x => x.ExamId == examId.Value))
                ? examId
                : examList.FirstOrDefault()?.ExamId;
            ViewBag.SelectedExamId = targetExamId;
            ViewBag.SelectedCourseId = courseId;
            ViewBag.SelectedExamTypeId = examTypeId;
            ViewBag.SelectedSectionId = sectionId;

            if (targetExamId.HasValue)
            {
                ViewBag.Schedules = await _api.GetAsync<List<ExamScheduleDto>>($"exams/{targetExamId.Value}/schedules", ct) ?? [];
                if (User.IsInRole("SA") || User.IsInRole("EXC") || User.IsInRole("HOD") || User.IsInRole("MG"))
                    ViewBag.MarksStatus = await _api.GetAsync<List<MarksCompletionStatusDto>>($"exams/{targetExamId.Value}/marks/status", ct) ?? [];
                if (User.IsInRole("SA") || User.IsInRole("EXC") || User.IsInRole("HOD") || User.IsInRole("MG") || User.IsInRole("RG"))
                {
                    ViewBag.HallTicketExceptions = await _api.GetAsync<List<HallTicketExceptionDto>>($"exams/{targetExamId.Value}/hall-tickets/exceptions", ct) ?? [];
                    ViewBag.Analytics = await _api.GetAsync<ExamAnalyticsDto>($"exams/{targetExamId.Value}/analytics", ct);
                }
            }

            if (targetExamId.HasValue && courseId.HasValue && examTypeId.HasValue)
            {
                var gridUrl = $"exams/{targetExamId.Value}/marks/grid?courseId={courseId.Value}&examTypeId={examTypeId.Value}"
                    + (sectionId.HasValue ? $"&sectionId={sectionId.Value}" : "");
                ViewBag.MarksGrid = await _api.GetAsync<List<MarksGridRowDto>>(gridUrl, ct) ?? [];
            }
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Revaluations ??= new List<RevaluationDto>();
            ViewBag.ExamTypes ??= new List<ExamTypeDto>();
            ViewBag.Courses ??= new List<CourseDto>();
            ViewBag.Programs ??= new List<ProgramDto>();
            ViewBag.Years ??= new List<AcademicYearDto>();
            ViewBag.Sections ??= new List<SectionDto>();
            ViewBag.Employees ??= new List<EmployeeListItemDto>();
            ViewBag.Rooms ??= new List<CMS.Models.Timetable.Rooms>();
        }
        return View(exams ?? new PagedResult<ExamDto>());
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateExam(
        int? examId,
        int academicYearId,
        int programId,
        byte semesterNo,
        string name,
        string status = "Scheduled",
        string? rowVersionBase64 = null,
        CancellationToken ct = default)
    {
        try
        {
            var created = await _api.PostAsync<System.Text.Json.JsonElement>("exams", new ExamUpsertRequest
            {
                ExamId = examId,
                AcademicYearId = academicYearId,
                ProgramId = programId,
                SemesterNo = semesterNo,
                Name = name,
                Status = status,
                RowVersion = DecodeRowVersion(rowVersionBase64)
            }, ct);
            int? savedExamId = created.TryGetProperty("examId", out var p) && p.TryGetInt32(out var id) ? id : examId;
            TempData["ToastSuccess"] = examId.HasValue ? $"Exam '{name}' updated." : $"Exam '{name}' created.";
            return RedirectToAction(nameof(Index), new { examId = savedExamId });
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Index), new { examId });
        }
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteExam(int id, CancellationToken ct = default)
    {
        try
        {
            await _api.DeleteAsync<object?>($"exams/{id}", ct);
            TempData["ToastSuccess"] = "Exam deleted.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateExamType(
        int? examTypeId,
        string name,
        string category = "Internal",
        decimal weightagePercent = 30,
        string? rowVersionBase64 = null,
        CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("exams/types", new ExamTypeUpsertRequest
            {
                ExamTypeId = examTypeId,
                Name = name,
                Category = category,
                WeightagePercent = weightagePercent,
                RowVersion = DecodeRowVersion(rowVersionBase64)
            }, ct);
            TempData["ToastSuccess"] = examTypeId.HasValue ? $"Exam type '{name}' updated." : $"Exam type '{name}' saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveMark(
        int examId,
        int courseId,
        int examTypeId,
        int studentId,
        decimal? marksObtained,
        bool isAbsent = false,
        bool isMalpractice = false,
        decimal? maxMarks = null,
        int? sectionId = null,
        CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("exams/marks", new MarksSaveBulkRequest
            {
                ExamId = examId,
                CourseId = courseId,
                ExamTypeId = examTypeId,
                MaxMarks = maxMarks,
                Entries =
                [
                    new MarkEntryRowRequest
                    {
                        StudentId = studentId,
                        MarksObtained = (isAbsent || isMalpractice) ? null : marksObtained,
                        IsAbsent = isAbsent,
                        IsMalpractice = isMalpractice
                    }
                ]
            }, ct);
            TempData["ToastSuccess"] = $"Marks saved for Student #{studentId}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId, courseId, examTypeId, sectionId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveMarksBulk(
        int examId,
        int courseId,
        int examTypeId,
        int? sectionId = null,
        decimal? maxMarks = null,
        int[]? studentIds = null,
        decimal?[]? marksObtained = null,
        int[]? absentStudentIds = null,
        int[]? malpracticeStudentIds = null,
        CancellationToken ct = default)
    {
        try
        {
            if (studentIds is null || studentIds.Length == 0)
            {
                TempData["ToastError"] = "No unlocked student rows selected to save.";
                return RedirectToAction(nameof(Index), new { examId, courseId, examTypeId, sectionId });
            }

            var absentSet = absentStudentIds is not null ? new HashSet<int>(absentStudentIds) : [];
            var malSet = malpracticeStudentIds is not null ? new HashSet<int>(malpracticeStudentIds) : [];
            var entries = new List<MarkEntryRowRequest>(studentIds.Length);
            for (var i = 0; i < studentIds.Length; i++)
            {
                var sid = studentIds[i];
                var isAbs = absentSet.Contains(sid);
                var isMal = malSet.Contains(sid);
                var rawMark = (marksObtained is not null && i < marksObtained.Length) ? marksObtained[i] : null;
                if (!isAbs && !isMal && !rawMark.HasValue) continue;
                entries.Add(new MarkEntryRowRequest
                {
                    StudentId = sid,
                    MarksObtained = (isAbs || isMal) ? null : rawMark,
                    IsAbsent = isAbs,
                    IsMalpractice = isMal
                });
            }

            if (entries.Count == 0)
            {
                TempData["ToastError"] = "Enter marks or mark Absent/Malpractice for at least one student.";
                return RedirectToAction(nameof(Index), new { examId, courseId, examTypeId, sectionId });
            }

            await _api.PostAsync<object?>("exams/marks", new MarksSaveBulkRequest
            {
                ExamId = examId,
                CourseId = courseId,
                ExamTypeId = examTypeId,
                MaxMarks = maxMarks,
                Entries = entries
            }, ct);
            TempData["ToastSuccess"] = $"Saved marks for {entries.Count} student(s).";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId, courseId, examTypeId, sectionId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> LockMarks(int examId, int courseId, int examTypeId, int? sectionId = null, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("exams/marks/lock", new MarksLockActionRequest { ExamId = examId, CourseId = courseId, ExamTypeId = examTypeId, SectionId = sectionId }, ct);
            TempData["ToastSuccess"] = "Marks locked.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId, courseId, examTypeId, sectionId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ApproveMarks(int examId, int courseId, int examTypeId, int? sectionId = null, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("exams/marks/approve", new MarksLockActionRequest { ExamId = examId, CourseId = courseId, ExamTypeId = examTypeId, SectionId = sectionId }, ct);
            TempData["ToastSuccess"] = "Marks approved for result processing.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId, courseId, examTypeId, sectionId });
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

    [HttpPost]
    [Authorize(Roles = "SA,EXC,HOD")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> UnlockMarks(int examId, int courseId, int examTypeId, int? sectionId = null, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("exams/marks/unlock", new MarksLockActionRequest { ExamId = examId, CourseId = courseId, ExamTypeId = examTypeId, SectionId = sectionId }, ct);
            TempData["ToastSuccess"] = "Marks unlocked.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId, courseId, examTypeId, sectionId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> GenerateHallTickets(int examId, int programId, bool requireClearDues = true, bool requireMinAttendance = true, CancellationToken ct = default)
    {
        try
        {
            var res = await _api.PostAsync<HallTicketGenerateResponse>($"exams/{examId}/hall-tickets/generate",
                new HallTicketGenerateRequest { ProgramId = programId, RequireClearDues = requireClearDues, RequireMinAttendance = requireMinAttendance }, ct);
            TempData["ToastSuccess"] = $"Hall tickets generated: {res?.EligibleCount ?? 0} eligible, {res?.WithheldCount ?? 0} withheld.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveSchedule(
        int? scheduleId,
        int examId,
        int courseId,
        int examTypeId,
        DateTime examDate,
        TimeSpan startTime,
        TimeSpan endTime,
        decimal maxMarks = 100,
        int? roomId = null,
        int? invigilatorEmployeeId = null,
        string? rowVersionBase64 = null,
        CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>($"exams/{examId}/schedules", new ExamScheduleUpsertRequest
            {
                ScheduleId = scheduleId,
                ExamId = examId,
                CourseId = courseId,
                ExamTypeId = examTypeId,
                ExamDate = examDate,
                StartTime = startTime,
                EndTime = endTime,
                MaxMarks = maxMarks,
                RoomId = roomId,
                InvigilatorEmployeeId = invigilatorEmployeeId,
                RowVersion = DecodeRowVersion(rowVersionBase64)
            }, ct);
            TempData["ToastSuccess"] = scheduleId.HasValue ? "Exam schedule updated." : "Exam schedule saved.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteSchedule(int scheduleId, int examId, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync<object?>($"exams/schedules/{scheduleId}", ct);
            TempData["ToastSuccess"] = "Exam schedule deleted.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteExamType(int id, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync<object?>($"exams/types/{id}", ct);
            TempData["ToastSuccess"] = "Exam type deleted.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideRevaluation(
        int id,
        string decision,
        decimal? newMarks,
        string? remarks,
        int? examId = null,
        string? rowVersionBase64 = null,
        CancellationToken ct = default)
    {
        try
        {
            await _api.PatchAsync<object?>($"exams/revaluations/{id}/decision", new RevaluationDecideRequest
            {
                Decision = decision,
                NewMarks = newMarks,
                Remarks = remarks,
                RowVersion = DecodeRowVersion(rowVersionBase64)
            }, ct);
            TempData["ToastSuccess"] = $"Revaluation #{id} {decision}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { examId });
    }
}
