using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Exams;
using CMS.Models.Core;
using CMS.Models.Exams;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/exams")]
[Authorize]
[RequiresModule("EXM")]
public sealed class ExamsController : CmsApiControllerBase
{
    private readonly IExamsService _exams;

    public ExamsController(IExamsService exams) => _exams = exams;

    [HttpGet("types")]
    public async Task<ActionResult<ApiResponse<List<ExamTypeDto>>>> ListTypes(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<ExamTypeDto>>.Ok(await _exams.ListExamTypesAsync(ct), "Exam types loaded.", HttpContext.GetTraceId())));

    [HttpPost("types")]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertType([FromBody] ExamTypeUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _exams.UpsertExamTypeAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { examTypeId = id }, "Exam type saved.", HttpContext.GetTraceId()));
        });

    [HttpDelete("types/{id:int}")]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse>> DeleteType(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _exams.DeleteExamTypeAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Exam type deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet]
    public async Task<ActionResult<ApiResponse<List<ExamDto>>>> ListExams(
        [FromQuery] int? academicYearId, [FromQuery] int? programId, [FromQuery] byte? semesterNo, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<ExamDto>>.Ok(await _exams.ListExamsAsync(academicYearId, programId, semesterNo, ct), "Exams loaded.", HttpContext.GetTraceId())));

    [HttpPost]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertExam([FromBody] ExamUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _exams.UpsertExamAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { examId = id }, "Exam saved.", HttpContext.GetTraceId()));
        });

    [HttpDelete("{id:int}")]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse>> DeleteExam(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _exams.DeleteExamAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Exam deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet("{examId:int}/schedules")]
    public async Task<ActionResult<ApiResponse<List<ExamScheduleDto>>>> ListSchedules(int examId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<ExamScheduleDto>>.Ok(await _exams.ListSchedulesAsync(examId, ct), "Exam schedules loaded.", HttpContext.GetTraceId())));

    [HttpPost("{examId:int}/schedules")]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertSchedule(int examId, [FromBody] ExamScheduleUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            request.ExamId = examId;
            var id = await _exams.UpsertScheduleAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { scheduleId = id }, "Exam schedule saved.", HttpContext.GetTraceId()));
        });

    [HttpDelete("schedules/{scheduleId:int}")]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse>> DeleteSchedule(int scheduleId, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _exams.DeleteScheduleAsync(scheduleId, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Exam schedule deleted.", HttpContext.GetTraceId()));
        });

    [HttpPost("{examId:int}/hall-tickets/generate")]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse<HallTicketGenerateResponse>>> GenerateHallTickets(int examId, [FromBody] HallTicketGenerateRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var res = await _exams.GenerateHallTicketsAsync(examId, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<HallTicketGenerateResponse>.Ok(res, $"Generated hall tickets: {res.EligibleCount} eligible, {res.WithheldCount} withheld.", HttpContext.GetTraceId()));
        });

    [HttpGet("{examId:int}/hall-tickets/exceptions")]
    [Authorize(Roles = "SA,EXC,HOD,MG,RG")]
    public async Task<ActionResult<ApiResponse<List<HallTicketExceptionDto>>>> HallTicketExceptions(int examId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<HallTicketExceptionDto>>.Ok(
            await _exams.ListHallTicketExceptionsAsync(examId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Hall ticket exception report loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("{examId:int}/hall-tickets/student")]
    [Authorize(Roles = "SA,RG,EXC,MG,STU,PAR")]
    public async Task<ActionResult<ApiResponse<StudentHallTicketDto>>> GetStudentHallTicket(int examId, [FromQuery] int? studentId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<StudentHallTicketDto>.Ok(
            await _exams.GetStudentHallTicketAsync(examId, studentId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Hall ticket loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("{examId:int}/marks/grid")]
    [Authorize(Roles = "SA,EXC,HOD,FAC")]
    public async Task<ActionResult<ApiResponse<List<MarksGridRowDto>>>> GetMarksGrid(
        int examId, [FromQuery] int courseId, [FromQuery] int examTypeId, [FromQuery] int? sectionId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<MarksGridRowDto>>.Ok(
            await _exams.GetMarksGridAsync(examId, courseId, examTypeId, sectionId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Marks grid loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("{examId:int}/marks/status")]
    [Authorize(Roles = "SA,EXC,HOD,MG")]
    public async Task<ActionResult<ApiResponse<List<MarksCompletionStatusDto>>>> GetMarksStatus(int examId, [FromQuery] int? departmentId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<MarksCompletionStatusDto>>.Ok(
            await _exams.GetMarksStatusAsync(examId, departmentId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Marks completion matrix loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("marks")]
    [Authorize(Roles = "SA,EXC,HOD,FAC")]
    public async Task<ActionResult<ApiResponse<object>>> SaveMarksBulk([FromBody] MarksSaveBulkRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var count = await _exams.SaveMarksBulkAsync(request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { rowsSaved = count }, $"Saved {count} student mark row(s).", HttpContext.GetTraceId()));
        });

    [HttpPost("marks/lock")]
    [Authorize(Roles = "SA,EXC,HOD,FAC")]
    public async Task<ActionResult<ApiResponse>> LockMarks([FromBody] MarksLockActionRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _exams.FacultyLockMarksAsync(request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Marks locked successfully.", HttpContext.GetTraceId()));
        });

    [HttpPost("marks/approve")]
    [Authorize(Roles = "SA,EXC,HOD")]
    public async Task<ActionResult<ApiResponse>> ApproveMarks([FromBody] MarksLockActionRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _exams.HodApproveMarksAsync(request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Marks approved and locked.", HttpContext.GetTraceId()));
        });

    [HttpPost("marks/unlock")]
    [Authorize(Roles = "SA,EXC,HOD")]
    public async Task<ActionResult<ApiResponse>> UnlockMarks([FromBody] MarksLockActionRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _exams.HodUnlockMarksAsync(request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Marks unlocked for revision.", HttpContext.GetTraceId()));
        });

    [HttpPost("{examId:int}/results/process")]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse<object>>> ProcessResults(int examId, [FromBody] ResultProcessRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var count = await _exams.ProcessResultsAsync(examId, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { processedCount = count }, $"Processed results for {count} student(s).", HttpContext.GetTraceId()));
        });

    [HttpPost("{examId:int}/results/publish")]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse<object>>> PublishResults(int examId, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var count = await _exams.PublishResultsAsync(examId, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { publishedCount = count }, $"Published {count} student result(s) and queued notifications.", HttpContext.GetTraceId()));
        });

    [HttpGet("results/student")]
    [Authorize(Roles = "SA,RG,EXC,MG,HOD,STU,PAR")]
    public async Task<ActionResult<ApiResponse<StudentResultViewDto>>> StudentResults([FromQuery] int? studentId, [FromQuery] int? examId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<StudentResultViewDto>.Ok(
            await _exams.GetStudentResultsAsync(studentId, examId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Student results loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("{examId:int}/analytics")]
    [Authorize(Roles = "SA,RG,EXC,MG,HOD")]
    public async Task<ActionResult<ApiResponse<ExamAnalyticsDto>>> Analytics(int examId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<ExamAnalyticsDto>.Ok(await _exams.GetExamAnalyticsAsync(examId, ct), "Exam analytics loaded.", HttpContext.GetTraceId())));

    [HttpGet("revaluations")]
    [Authorize(Roles = "SA,EXC,HOD,STU")]
    public async Task<ActionResult<ApiResponse<List<RevaluationDto>>>> ListRevaluations([FromQuery] int? examId, [FromQuery] string? status, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<RevaluationDto>>.Ok(
            await _exams.ListRevaluationsAsync(examId, status, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Revaluation requests loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("revaluations")]
    [Authorize(Roles = "SA,STU")]
    public async Task<ActionResult<ApiResponse<object>>> SubmitRevaluation([FromBody] RevaluationSubmitRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _exams.SubmitRevaluationAsync(request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/exams/revaluations/{id}", ApiResponse<object>.Ok(new { revaluationId = id }, "Revaluation submitted.", HttpContext.GetTraceId()));
        });

    [HttpPatch("revaluations/{id:int}/decision")]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse>> DecideRevaluation(int id, [FromBody] RevaluationDecideRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _exams.DecideRevaluationAsync(id, request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok($"Revaluation {request.Decision}.", HttpContext.GetTraceId()));
        });

    [HttpGet("backlogs")]
    [Authorize(Roles = "SA,EXC,HOD,MG,RG,FAC")]
    public async Task<ActionResult<ApiResponse<List<StudentBacklogDto>>>> ListBacklogs(
        [FromQuery] int? programId,
        [FromQuery] int? studentId,
        [FromQuery] string? status,
        [FromQuery] int? targetExamId,
        [FromQuery] bool allowOneTimeClearance = false,
        CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<List<StudentBacklogDto>>.Ok(
            await _exams.ListBacklogsAsync(programId, studentId, status, targetExamId, allowOneTimeClearance, User.GetUserId(), ct),
            "Student backlogs loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("backlogs/seed")]
    [Authorize(Roles = "SA,EXC")]
    public async Task<ActionResult<ApiResponse<BacklogActionResult>>> SeedBacklogs([FromQuery] int? programId, CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            var cnt = await _exams.SeedBacklogsAsync(programId, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<BacklogActionResult>.Ok(new BacklogActionResult { AffectedCount = cnt }, $"Synced {cnt} backlog record(s) from historical results.", HttpContext.GetTraceId()));
        });

    [HttpPost("backlogs/register")]
    [Authorize(Roles = "SA,EXC,RG")]
    public async Task<ActionResult<ApiResponse<BacklogActionResult>>> RegisterBacklogs([FromBody] BacklogRegisterRequest request, CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            var cnt = await _exams.RegisterBacklogsAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<BacklogActionResult>.Ok(new BacklogActionResult { AffectedCount = cnt }, $"Registered {cnt} backlog paper(s) for examination.", HttpContext.GetTraceId()));
        });

    [HttpPost("backlogs/drop")]
    [Authorize(Roles = "SA,EXC,RG")]
    public async Task<ActionResult<ApiResponse<BacklogActionResult>>> DropBacklogs([FromBody] List<long> backlogIds, CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            var cnt = await _exams.DropBacklogRegistrationAsync(backlogIds, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<BacklogActionResult>.Ok(new BacklogActionResult { AffectedCount = cnt }, $"Dropped {cnt} backlog registration(s).", HttpContext.GetTraceId()));
        });
}
