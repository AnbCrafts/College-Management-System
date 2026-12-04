using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Faculty;
using CMS.Models.Core;
using CMS.Models.Faculty;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/faculty")]
[Authorize]
[RequiresModule("FAC")]
public sealed class FacultyController : ControllerBase
{
    private readonly IFacultyService _faculty;

    public FacultyController(IFacultyService faculty) => _faculty = faculty;

    [HttpGet("employees")]
    [Authorize(Roles = "SA,RG,MG,HOD,FAC,WRD,EXC")]
    public async Task<ActionResult<ApiResponse<PagedResult<EmployeeListItemDto>>>> ListEmployees(
        [FromQuery] int? departmentId, [FromQuery] PagedRequest paging, CancellationToken ct) =>
        Ok(ApiResponse<PagedResult<EmployeeListItemDto>>.Ok(
            await _faculty.ListEmployeesAsync(departmentId, paging.Search, paging, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Employees loaded.",
            HttpContext.GetTraceId()));

    [HttpPost("employees")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> CreateEmployee([FromBody] EmployeeCreateRequest request, CancellationToken ct)
    {
        var id = await _faculty.CreateEmployeeAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Created($"/api/v1/faculty/employees/{id}", ApiResponse<object>.Ok(new { employeeId = id }, "Employee created.", HttpContext.GetTraceId()));
    }

    [HttpGet("allocations")]
    [Authorize(Roles = "SA,RG,MG,HOD,FAC")]
    public async Task<ActionResult<ApiResponse<List<SubjectAllocationViewDto>>>> ListAllocations(
        [FromQuery] int? academicYearId, [FromQuery] int? departmentId, CancellationToken ct) =>
        Ok(ApiResponse<List<SubjectAllocationViewDto>>.Ok(
            await _faculty.ListAllocationsAsync(academicYearId, departmentId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Subject allocations loaded.",
            HttpContext.GetTraceId()));

    [HttpPost("allocations")]
    [Authorize(Roles = "SA,HOD")]
    public async Task<ActionResult<ApiResponse<object>>> AssignAllocation([FromBody] SubjectAllocationRequest request, CancellationToken ct)
    {
        var id = await _faculty.AssignAllocationAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Created($"/api/v1/faculty/allocations/{id}", ApiResponse<object>.Ok(new { allocationId = id }, "Subject allocated.", HttpContext.GetTraceId()));
    }

    [HttpDelete("allocations/{id:int}")]
    [Authorize(Roles = "SA,HOD")]
    public async Task<ActionResult<ApiResponse>> DeleteAllocation(int id, CancellationToken ct)
    {
        await _faculty.DeleteAllocationAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Ok(ApiResponse.Ok("Allocation removed.", HttpContext.GetTraceId()));
    }

    [HttpGet("leave-types")]
    public async Task<ActionResult<ApiResponse<List<LeaveTypes>>>> ListLeaveTypes(CancellationToken ct) =>
        Ok(ApiResponse<List<LeaveTypes>>.Ok(await _faculty.ListLeaveTypesAsync(ct), "Leave types loaded.", HttpContext.GetTraceId()));

    [HttpGet("leaves")]
    [Authorize(Roles = "SA,RG,MG,HOD,FAC")]
    public async Task<ActionResult<ApiResponse<List<LeaveApplicationViewDto>>>> ListLeaves([FromQuery] string? status, CancellationToken ct) =>
        Ok(ApiResponse<List<LeaveApplicationViewDto>>.Ok(
            await _faculty.ListLeavesAsync(status, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Leaves loaded.",
            HttpContext.GetTraceId()));

    [HttpPost("leaves")]
    [Authorize(Roles = "SA,HOD,FAC")]
    public async Task<ActionResult<ApiResponse<object>>> ApplyLeave([FromBody] LeaveApplyRequest request, CancellationToken ct)
    {
        var id = await _faculty.ApplyLeaveAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Created($"/api/v1/faculty/leaves/{id}", ApiResponse<object>.Ok(new { leaveId = id }, "Leave application submitted.", HttpContext.GetTraceId()));
    }

    [HttpPatch("leaves/{id:int}/decision")]
    [Authorize(Roles = "SA,MG,HOD")]
    public async Task<ActionResult<ApiResponse>> DecideLeave(int id, [FromBody] LeaveDecideRequest request, CancellationToken ct)
    {
        await _faculty.DecideLeaveAsync(id, request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Ok(ApiResponse.Ok($"Leave application {request.Decision}.", HttpContext.GetTraceId()));
    }
}
