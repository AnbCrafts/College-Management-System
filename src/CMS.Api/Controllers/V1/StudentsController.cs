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
public sealed class StudentsController : ControllerBase
{
    private readonly IStudentsService _students;

    public StudentsController(IStudentsService students) => _students = students;

    [HttpGet]
    public async Task<ActionResult<ApiResponse<PagedResult<StudentListItemDto>>>> Search([FromQuery] StudentSearchFilter filter, CancellationToken ct)
    {
        var result = await _students.SearchStudentsAsync(filter, User.GetUserId(), User.GetPrimaryRole(), ct);
        return Ok(ApiResponse<PagedResult<StudentListItemDto>>.Ok(result, "Students loaded.", HttpContext.GetTraceId()));
    }

    [HttpGet("{id:int}")]
    public async Task<ActionResult<ApiResponse<Student360Dto>>> Get360(int id, CancellationToken ct)
    {
        var profile = await _students.GetStudent360Async(id, User.GetUserId(), User.GetPrimaryRole(), ct);
        return Ok(ApiResponse<Student360Dto>.Ok(profile, "Student 360 loaded.", HttpContext.GetTraceId()));
    }

    [HttpPost("promotions")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<List<PromotionEvaluationRowDto>>>> Promote([FromBody] PromotionExecuteRequest request, CancellationToken ct)
    {
        var rows = await _students.ExecutePromotionAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Ok(ApiResponse<List<PromotionEvaluationRowDto>>.Ok(rows, request.PreviewOnly ? "Promotion eligibility previewed." : "Promotion executed.", HttpContext.GetTraceId()));
    }

    [HttpPatch("{id:int}/status")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> UpdateStatus(int id, [FromBody] StudentStatusUpdateRequest request, CancellationToken ct)
    {
        await _students.UpdateStatusAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
        return Ok(ApiResponse.Ok($"Student status updated to {request.Status}.", HttpContext.GetTraceId()));
    }
}
