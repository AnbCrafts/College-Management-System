using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Masters;
using CMS.Models.Core;
using CMS.Models.Masters;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1")]
[Authorize]
[RequiresModule("MST")]
public sealed class MastersController : CmsApiControllerBase
{
    private readonly IMastersService _masters;

    public MastersController(IMastersService masters) => _masters = masters;

    [HttpGet("masters/academic-years")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<PagedResult<AcademicYearDto>>>> ListAcademicYears([FromQuery] PagedRequest paging, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<AcademicYearDto>>.Ok(await _masters.ListAcademicYearsAsync(paging, ct), "Academic years loaded.", HttpContext.GetTraceId())));

    [HttpPost("masters/academic-years")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateAcademicYear([FromBody] AcademicYearUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _masters.CreateAcademicYearAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/masters/academic-years/{id}", ApiResponse<object>.Ok(new { academicYearId = id }, "Academic year created.", HttpContext.GetTraceId()));
        });

    [HttpPut("masters/academic-years/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateAcademicYear(int id, [FromBody] AcademicYearUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.UpdateAcademicYearAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Academic year updated.", HttpContext.GetTraceId()));
        });

    [HttpPatch("masters/academic-years/{id:int}/activate")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<AcademicYearDto?>>> ActivateAcademicYear(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var updated = await _masters.ActivateAcademicYearAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<AcademicYearDto?>.Ok(updated, "Academic year activated.", HttpContext.GetTraceId()));
        });

    [HttpDelete("masters/academic-years/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> DeleteAcademicYear(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.DeleteCatalogItemAsync("AcademicYears", id, null, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Academic year deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet("masters/departments")]
    public async Task<ActionResult<ApiResponse<PagedResult<DepartmentDto>>>> ListDepartments([FromQuery] PagedRequest paging, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<DepartmentDto>>.Ok(await _masters.ListDepartmentsAsync(paging, ct), "Departments loaded.", HttpContext.GetTraceId())));

    [HttpPost("masters/departments")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateDepartment([FromBody] DepartmentUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _masters.CreateDepartmentAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/masters/departments/{id}", ApiResponse<object>.Ok(new { departmentId = id }, "Department created.", HttpContext.GetTraceId()));
        });

    [HttpPut("masters/departments/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateDepartment(int id, [FromBody] DepartmentUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.UpdateDepartmentAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Department updated.", HttpContext.GetTraceId()));
        });

    [HttpDelete("masters/departments/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> DeleteDepartment(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.DeleteCatalogItemAsync("Departments", id, null, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Department deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet("masters/programs")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<PagedResult<ProgramDto>>>> ListPrograms([FromQuery] int? departmentId, [FromQuery] PagedRequest paging, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<ProgramDto>>.Ok(await _masters.ListProgramsAsync(departmentId, paging, ct), "Programs loaded.", HttpContext.GetTraceId())));

    [HttpPost("masters/programs")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateProgram([FromBody] ProgramUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _masters.CreateProgramAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/masters/programs/{id}", ApiResponse<object>.Ok(new { programId = id }, "Program created.", HttpContext.GetTraceId()));
        });

    [HttpPut("masters/programs/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateProgram(int id, [FromBody] ProgramUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.UpdateProgramAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Program updated.", HttpContext.GetTraceId()));
        });

    [HttpDelete("masters/programs/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> DeleteProgram(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.DeleteCatalogItemAsync("Programs", id, null, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Program deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet("masters/courses")]
    public async Task<ActionResult<ApiResponse<PagedResult<CourseDto>>>> ListCourses([FromQuery] int? programId, [FromQuery] PagedRequest paging, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<CourseDto>>.Ok(await _masters.ListCoursesAsync(programId, paging, ct), "Courses loaded.", HttpContext.GetTraceId())));

    [HttpPost("masters/courses")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateCourse([FromBody] CourseUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _masters.CreateCourseAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/masters/courses/{id}", ApiResponse<object>.Ok(new { courseId = id }, "Course created.", HttpContext.GetTraceId()));
        });

    [HttpPut("masters/courses/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateCourse(int id, [FromBody] CourseUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.UpdateCourseAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Course updated.", HttpContext.GetTraceId()));
        });

    [HttpDelete("masters/courses/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> DeleteCourse(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.DeleteCatalogItemAsync("Courses", id, null, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Course deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet("masters/sections")]
    public async Task<ActionResult<ApiResponse<PagedResult<SectionDto>>>> ListSections([FromQuery] int? programId, [FromQuery] PagedRequest paging, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<SectionDto>>.Ok(await _masters.ListSectionsAsync(programId, paging, ct), "Sections loaded.", HttpContext.GetTraceId())));

    [HttpPost("masters/sections")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateSection([FromBody] SectionUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _masters.CreateSectionAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/masters/sections/{id}", ApiResponse<object>.Ok(new { sectionId = id }, "Section created.", HttpContext.GetTraceId()));
        });

    [HttpPut("masters/sections/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateSection(int id, [FromBody] SectionUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.UpdateSectionAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Section updated.", HttpContext.GetTraceId()));
        });

    [HttpDelete("masters/sections/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> DeleteSection(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.DeleteCatalogItemAsync("Sections", id, null, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Section deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet("masters/batches")]
    public async Task<ActionResult<ApiResponse<PagedResult<BatchDto>>>> ListBatches([FromQuery] int? programId, [FromQuery] PagedRequest paging, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<BatchDto>>.Ok(await _masters.ListBatchesAsync(programId, paging, ct), "Batches loaded.", HttpContext.GetTraceId())));

    [HttpPost("masters/batches")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateBatch([FromBody] BatchUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _masters.CreateBatchAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/masters/batches/{id}", ApiResponse<object>.Ok(new { batchId = id }, "Batch created.", HttpContext.GetTraceId()));
        });

    [HttpPut("masters/batches/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateBatch(int id, [FromBody] BatchUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.UpdateBatchAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Batch updated.", HttpContext.GetTraceId()));
        });

    [HttpDelete("masters/batches/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> DeleteBatch(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.DeleteCatalogItemAsync("Batches", id, null, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Batch deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet("masters/grade-schemes")]
    public async Task<ActionResult<ApiResponse<List<GradeSchemes>>>> ListGradeSchemes(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<GradeSchemes>>.Ok(await _masters.ListGradeSchemesAsync(ct), "Grade schemes loaded.", HttpContext.GetTraceId())));

    [HttpPost("masters/grade-schemes")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateGradeScheme([FromBody] GradeSchemeUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _masters.CreateGradeSchemeAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/masters/grade-schemes/{id}", ApiResponse<object>.Ok(new { gradeSchemeId = id }, "Grade scheme created.", HttpContext.GetTraceId()));
        });

    [HttpPut("masters/grade-schemes/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateGradeScheme(int id, [FromBody] GradeSchemeUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.UpdateGradeSchemeAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Grade scheme updated.", HttpContext.GetTraceId()));
        });

    [HttpDelete("masters/grade-schemes/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> DeleteGradeScheme(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _masters.DeleteGradeSchemeAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Grade scheme deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet("masters/{entity}/bulk-template")]
    [Authorize(Roles = "SA,RG")]
    public async Task<IActionResult> DownloadBulkTemplate(string entity, [FromQuery] string format = "csv", CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            var (bytes, contentType, fileName) = await _masters.BuildBulkTemplateAsync(entity, format, ct);
            Response.Headers["X-Content-Type-Options"] = "nosniff";
            return File(bytes, contentType, fileName);
        });

    [HttpPost("masters/{entity}/bulk-import")]
    [Authorize(Roles = "SA,RG")]
    [RequestSizeLimit(5_242_880)]
    public async Task<ActionResult<ApiResponse<EntityBulkImportResult>>> BulkImport(
        string entity,
        IFormFile file,
        CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            if (file is null || file.Length <= 0)
                throw DomainException.Validation("A non-empty CSV or Excel (.xlsx) file is required.", "FILE_EMPTY");

            await using var stream = file.OpenReadStream();
            var res = await _masters.BulkImportAsync(entity, file.FileName, stream, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<EntityBulkImportResult>.Ok(
                res,
                $"Bulk import finished for {res.Entity}: {res.AddedCount} added, {res.SkippedCount} skipped.",
                HttpContext.GetTraceId()));
        });

    [HttpGet("institution-profile")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<InstitutionProfile?>>> GetInstitutionProfile(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<InstitutionProfile?>.Ok(await _masters.GetInstitutionProfileAsync(ct), "Institution profile loaded.", HttpContext.GetTraceId())));

    [HttpPut("institution-profile")]
    [Authorize(Roles = "SA")]
    public async Task<ActionResult<ApiResponse<InstitutionProfile?>>> UpdateInstitutionProfile([FromBody] InstitutionProfileUpdateRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var updated = await _masters.UpdateInstitutionProfileAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<InstitutionProfile?>.Ok(updated, "Institution profile updated.", HttpContext.GetTraceId()));
        });
}
