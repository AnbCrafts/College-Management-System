using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Admissions;
using CMS.Models.Admissions;
using CMS.Models.Core;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/admissions")]
[RequiresModule("ADM")]
public sealed class AdmissionsController : CmsApiControllerBase
{
    private readonly IAdmissionsService _admissions;

    public AdmissionsController(IAdmissionsService admissions) => _admissions = admissions;

    [HttpPost("applications")]
    [AllowAnonymous]
    [EnableRateLimiting("public-submit")]
    public async Task<ActionResult<ApiResponse<ApplicationCreatedResponse>>> SubmitPublic([FromBody] PublicApplicationRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var created = await _admissions.SubmitPublicApplicationAsync(request, HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/admissions/applications/{created.ApplicationId}", ApiResponse<ApplicationCreatedResponse>.Ok(created, "Application submitted in PaymentPending state.", HttpContext.GetTraceId()));
        });

    [HttpPost("applications/{id:int}/payment")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<ApplicationDetailDto>>> PayFee(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var updated = await _admissions.SimulateApplicationFeePaymentAsync(id, HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<ApplicationDetailDto>.Ok(updated, "Application fee recorded; status moved to Submitted.", HttpContext.GetTraceId()));
        });

    [HttpGet("track")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<PublicTrackDto>>> Track([FromQuery] string applicationNo, [FromQuery] DateTime dob, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var tracked = await _admissions.TrackPublicApplicationAsync(applicationNo, dob, ct);
            return Ok(ApiResponse<PublicTrackDto>.Ok(tracked, "Application status retrieved.", HttpContext.GetTraceId()));
        });

    [HttpGet("applications")]
    [Authorize(Roles = "SA,RG,MG")]
    public async Task<ActionResult<ApiResponse<PagedResult<ApplicationListItemDto>>>> Search([FromQuery] ApplicationSearchFilter filter, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<ApplicationListItemDto>>.Ok(await _admissions.SearchApplicationsAsync(filter, ct), "Applications loaded.", HttpContext.GetTraceId())));

    [HttpGet("applications/{id:int}")]
    [Authorize(Roles = "SA,RG,MG")]
    public async Task<ActionResult<ApiResponse<ApplicationDetailDto>>> GetDetail(int id, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<ApplicationDetailDto>.Ok(await _admissions.GetApplicationDetailAsync(id, ct), "Application detail loaded.", HttpContext.GetTraceId())));

    [HttpPatch("applications/{id:int}/status")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse>> Transition(int id, [FromBody] ApplicationTransitionRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _admissions.TransitionStatusAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok($"Application transitioned to {request.ToStatus}.", HttpContext.GetTraceId()));
        });

    [HttpPost("merit-lists/generate")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> GenerateMeritList([FromBody] MeritListGenerateRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _admissions.GenerateMeritListAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/admissions/merit-lists/{id}", ApiResponse<object>.Ok(new { meritListId = id }, "Merit list generated.", HttpContext.GetTraceId()));
        });

    [HttpGet("merit-lists")]
    [Authorize(Roles = "SA,RG,MG")]
    public async Task<ActionResult<ApiResponse<List<MeritListHeaderDto>>>> ListMeritLists([FromQuery] int? programId, [FromQuery] int? academicYearId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<MeritListHeaderDto>>.Ok(await _admissions.ListMeritListsAsync(programId, academicYearId, ct), "Merit lists loaded.", HttpContext.GetTraceId())));

    [HttpGet("merit-lists/{id:int}")]
    [Authorize(Roles = "SA,RG,MG")]
    public async Task<ActionResult<ApiResponse<MeritListDetailDto>>> GetMeritList(int id, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<MeritListDetailDto>.Ok(await _admissions.GetMeritListDetailAsync(id, ct), "Merit list detail loaded.", HttpContext.GetTraceId())));

    [HttpPost("applications/{id:int}/confirm")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<ConfirmAdmissionResponse>>> Confirm(int id, [FromBody] ConfirmAdmissionRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var result = await _admissions.ConfirmToStudentAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<ConfirmAdmissionResponse>.Ok(result, $"Admission confirmed. Student EnrolmentNo: {result.EnrolmentNo}.", HttpContext.GetTraceId()));
        });
}
