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
public sealed class MastersController : ControllerBase
{
    private readonly IMastersService _masters;

    public MastersController(IMastersService masters) => _masters = masters;

    [HttpGet("masters/academic-years")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<PagedResult<AcademicYearDto>>>> ListAcademicYears([FromQuery] PagedRequest paging, CancellationToken ct) =>
        Ok(ApiResponse<PagedResult<AcademicYearDto>>.Ok(await _masters.ListAcademicYearsAsync(paging, ct), "Academic years loaded.", HttpContext.GetTraceId()));

    [HttpPost("masters/academic-years")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateAcademicYear([FromBody] AcademicYearUpsertRequest request, CancellationToken ct)
    {
        var id = await _masters.CreateAcademicYearAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Created($"/api/v1/masters/academic-years/{id}", ApiResponse<object>.Ok(new { academicYearId = id }, "Academic year created.", HttpContext.GetTraceId()));
    }

    [HttpPut("masters/academic-years/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateAcademicYear(int id, [FromBody] AcademicYearUpsertRequest request, CancellationToken ct)
    {
        await _masters.UpdateAcademicYearAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Ok(ApiResponse.Ok("Academic year updated.", HttpContext.GetTraceId()));
    }

    [HttpPatch("masters/academic-years/{id:int}/activate")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<AcademicYearDto?>>> ActivateAcademicYear(int id, CancellationToken ct)
    {
        var updated = await _masters.ActivateAcademicYearAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Ok(ApiResponse<AcademicYearDto?>.Ok(updated, "Academic year activated.", HttpContext.GetTraceId()));
    }

    [HttpGet("masters/departments")]
    public async Task<ActionResult<ApiResponse<PagedResult<DepartmentDto>>>> ListDepartments([FromQuery] PagedRequest paging, CancellationToken ct) =>
        Ok(ApiResponse<PagedResult<DepartmentDto>>.Ok(await _masters.ListDepartmentsAsync(paging, ct), "Departments loaded.", HttpContext.GetTraceId()));

    [HttpPost("masters/departments")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateDepartment([FromBody] DepartmentUpsertRequest request, CancellationToken ct)
    {
        var id = await _masters.CreateDepartmentAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Created($"/api/v1/masters/departments/{id}", ApiResponse<object>.Ok(new { departmentId = id }, "Department created.", HttpContext.GetTraceId()));
    }

    [HttpPut("masters/departments/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateDepartment(int id, [FromBody] DepartmentUpsertRequest request, CancellationToken ct)
    {
        await _masters.UpdateDepartmentAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Ok(ApiResponse.Ok("Department updated.", HttpContext.GetTraceId()));
    }

    [HttpDelete("masters/departments/{id:int}")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> DeleteDepartment(int id, CancellationToken ct)
    {
        await _masters.DeleteCatalogItemAsync("Departments", id, null, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Ok(ApiResponse.Ok("Department deleted.", HttpContext.GetTraceId()));
    }

    [HttpGet("masters/programs")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<PagedResult<ProgramDto>>>> ListPrograms([FromQuery] int? departmentId, [FromQuery] PagedRequest paging, CancellationToken ct) =>
        Ok(ApiResponse<PagedResult<ProgramDto>>.Ok(await _masters.ListProgramsAsync(departmentId, paging, ct), "Programs loaded.", HttpContext.GetTraceId()));

    [HttpPost("masters/programs")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateProgram([FromBody] ProgramUpsertRequest request, CancellationToken ct)
    {
        var id = await _masters.CreateProgramAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Created($"/api/v1/masters/programs/{id}", ApiResponse<object>.Ok(new { programId = id }, "Program created.", HttpContext.GetTraceId()));
    }

    [HttpGet("masters/courses")]
    public async Task<ActionResult<ApiResponse<PagedResult<CourseDto>>>> ListCourses([FromQuery] int? programId, [FromQuery] PagedRequest paging, CancellationToken ct) =>
        Ok(ApiResponse<PagedResult<CourseDto>>.Ok(await _masters.ListCoursesAsync(programId, paging, ct), "Courses loaded.", HttpContext.GetTraceId()));

    [HttpPost("masters/courses")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateCourse([FromBody] CourseUpsertRequest request, CancellationToken ct)
    {
        var id = await _masters.CreateCourseAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Created($"/api/v1/masters/courses/{id}", ApiResponse<object>.Ok(new { courseId = id }, "Course created.", HttpContext.GetTraceId()));
    }

    [HttpGet("masters/sections")]
    public async Task<ActionResult<ApiResponse<PagedResult<SectionDto>>>> ListSections([FromQuery] int? programId, [FromQuery] PagedRequest paging, CancellationToken ct) =>
        Ok(ApiResponse<PagedResult<SectionDto>>.Ok(await _masters.ListSectionsAsync(programId, paging, ct), "Sections loaded.", HttpContext.GetTraceId()));

    [HttpGet("masters/batches")]
    public async Task<ActionResult<ApiResponse<PagedResult<BatchDto>>>> ListBatches([FromQuery] int? programId, [FromQuery] PagedRequest paging, CancellationToken ct) =>
        Ok(ApiResponse<PagedResult<BatchDto>>.Ok(await _masters.ListBatchesAsync(programId, paging, ct), "Batches loaded.", HttpContext.GetTraceId()));

    [HttpGet("masters/grade-schemes")]
    public async Task<ActionResult<ApiResponse<List<GradeSchemes>>>> ListGradeSchemes(CancellationToken ct) =>
        Ok(ApiResponse<List<GradeSchemes>>.Ok(await _masters.ListGradeSchemesAsync(ct), "Grade schemes loaded.", HttpContext.GetTraceId()));

    [HttpGet("institution-profile")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<InstitutionProfile?>>> GetInstitutionProfile(CancellationToken ct) =>
        Ok(ApiResponse<InstitutionProfile?>.Ok(await _masters.GetInstitutionProfileAsync(ct), "Institution profile loaded.", HttpContext.GetTraceId()));

    [HttpPut("institution-profile")]
    [Authorize(Roles = "SA")]
    public async Task<ActionResult<ApiResponse<InstitutionProfile?>>> UpdateInstitutionProfile([FromBody] InstitutionProfileUpdateRequest request, CancellationToken ct)
    {
        var updated = await _masters.UpdateInstitutionProfileAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Ok(ApiResponse<InstitutionProfile?>.Ok(updated, "Institution profile updated.", HttpContext.GetTraceId()));
    }
}
