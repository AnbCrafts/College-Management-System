using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Students;
using CMS.Models.Core;
using CMS.Models.Students;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/students")]
[Authorize]
[RequiresModule("STU")]
public sealed class StudentsController : CmsApiControllerBase
{
    private readonly IStudentsService _students;

    public StudentsController(IStudentsService students) => _students = students;

    [HttpGet]
    public async Task<ActionResult<ApiResponse<PagedResult<StudentListItemDto>>>> Search([FromQuery] StudentSearchFilter filter, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var result = await _students.SearchStudentsAsync(filter, User.GetUserId(), User.GetPrimaryRole(), ct);
            return Ok(ApiResponse<PagedResult<StudentListItemDto>>.Ok(result, "Students loaded.", HttpContext.GetTraceId()));
        });

    [HttpGet("{id:int}")]
    public async Task<ActionResult<ApiResponse<Student360Dto>>> Get360(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var profile = await _students.GetStudent360Async(id, User.GetUserId(), User.GetPrimaryRole(), ct);
            return Ok(ApiResponse<Student360Dto>.Ok(profile, "Student 360 loaded.", HttpContext.GetTraceId()));
        });

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<CreateStudentResult>>> Create([FromBody] CreateStudentRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var result = await _students.CreateStudentAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/students/{result.StudentId}", ApiResponse<CreateStudentResult>.Ok(result, $"Student {result.EnrolmentNo} created.", HttpContext.GetTraceId()));
        });

    [HttpGet("bulk-template")]
    [Authorize(Roles = "SA,RG")]
    public async Task<IActionResult> DownloadBulkTemplate([FromQuery] string format = "csv", CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            var (bytes, contentType, fileName) = await _students.BuildBulkTemplateAsync(format, ct);
            Response.Headers["X-Content-Type-Options"] = "nosniff";
            return File(bytes, contentType, fileName);
        });

    [HttpPost("bulk-import")]
    [Authorize(Roles = "SA,RG")]
    [RequestSizeLimit(5_242_880)]
    public async Task<ActionResult<ApiResponse<StudentBulkImportResult>>> BulkImport(
        IFormFile file,
        [FromForm] int? defaultProgramId,
        [FromForm] int? defaultBatchId,
        [FromForm] int? defaultSectionId,
        [FromForm] byte? defaultSemesterNo,
        [FromForm] int? defaultAcademicYearId,
        CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            if (file is null || file.Length <= 0)
                throw DomainException.Validation("A non-empty CSV or Excel (.xlsx) file is required.", "FILE_EMPTY");

            await using var stream = file.OpenReadStream();
            var res = await _students.BulkImportStudentsAsync(
                file.FileName, stream, defaultProgramId, defaultBatchId, defaultSectionId,
                defaultSemesterNo, defaultAcademicYearId, User.GetUserId(), User.GetUserName(),
                HttpContext.GetCorrelationId(), ct);

            return Ok(ApiResponse<StudentBulkImportResult>.Ok(
                res,
                $"Bulk import finished: {res.AddedCount} added, {res.SkippedCount} skipped.",
                HttpContext.GetTraceId()));
        });

    [HttpPost("promotions")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<List<PromotionEvaluationRowDto>>>> Promote([FromBody] PromotionExecuteRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var rows = await _students.ExecutePromotionAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<List<PromotionEvaluationRowDto>>.Ok(rows, request.PreviewOnly ? "Promotion eligibility previewed." : "Promotion executed.", HttpContext.GetTraceId()));
        });

    [HttpPatch("{id:int}/status")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateStatus(int id, [FromBody] StudentStatusUpdateRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _students.UpdateStatusAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok($"Student status updated to {request.Status}.", HttpContext.GetTraceId()));
        });
}
