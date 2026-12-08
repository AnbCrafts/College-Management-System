using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Portal;
using CMS.Models.Core;
using CMS.Models.Portal;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/portal")]
[Authorize]
[RequiresModule("POR")]
public sealed class PortalController : CmsApiControllerBase
{
    private readonly IPortalService _portal;

    public PortalController(IPortalService portal) => _portal = portal;

    [HttpGet("wards")]
    [Authorize(Roles = "SA,STU,PAR")]
    public async Task<ActionResult<ApiResponse<List<PortalWardDto>>>> Wards(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<PortalWardDto>>.Ok(
            await _portal.GetWardsAsync(User.GetUserId(), User.GetPrimaryRole(), ct),
            "Wards loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("dashboard")]
    [Authorize(Roles = "SA,RG,MG,STU,PAR")]
    public async Task<ActionResult<ApiResponse<PortalDashboardDto>>> Dashboard([FromQuery] int? studentId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PortalDashboardDto>.Ok(
            await _portal.GetDashboardAsync(studentId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Portal dashboard loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("downloads")]
    [Authorize(Roles = "SA,RG,MG,STU,PAR")]
    public async Task<ActionResult<ApiResponse<PortalDownloadsDto>>> Downloads([FromQuery] int? studentId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PortalDownloadsDto>.Ok(
            await _portal.GetDownloadsAsync(studentId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Portal downloads loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("profile-updates")]
    [Authorize(Roles = "SA,RG,MG,STU,PAR")]
    public async Task<ActionResult<ApiResponse<List<ProfileUpdateRequestDto>>>> ListByStudent([FromQuery] int? studentId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<ProfileUpdateRequestDto>>.Ok(
            await _portal.ListProfileUpdatesByStudentAsync(studentId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Profile update requests loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("profile-updates")]
    [Authorize(Roles = "SA,STU,PAR")]
    public async Task<ActionResult<ApiResponse<object>>> SubmitProfileUpdate([FromBody] SubmitProfileUpdateRequestDto request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _portal.SubmitProfileUpdateAsync(request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/portal/profile-updates/{id}", ApiResponse<object>.Ok(new { requestId = id }, "Profile update request submitted for Registrar approval.", HttpContext.GetTraceId()));
        });

    [HttpGet("profile-updates/queue")]
    [Authorize(Roles = "SA,RG,MG")]
    public async Task<ActionResult<ApiResponse<PagedResult<ProfileUpdateRequestDto>>>> ListQueue([FromQuery] string? status = "Pending", [FromQuery] PagedRequest? paging = null, CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<ProfileUpdateRequestDto>>.Ok(
            await _portal.ListProfileUpdateQueueAsync(status, paging ?? new PagedRequest(), User.GetUserId(), User.GetPrimaryRole(), ct),
            "Profile update queue loaded.",
            HttpContext.GetTraceId())));

    [HttpPatch("profile-updates/{id:int}/decision")]
    [Authorize(Roles = "SA,RG,MG")]
    public async Task<ActionResult<ApiResponse>> DecideProfileUpdate(int id, [FromBody] DecideProfileUpdateRequestDto request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _portal.DecideProfileUpdateAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok($"Profile update request {request.Decision}.", HttpContext.GetTraceId()));
        });

    [HttpDelete("profile-updates/{id:int}")]
    public async Task<ActionResult<ApiResponse>> DeleteProfileUpdate(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _portal.DeleteProfileUpdateAsync(id, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), ct);
            return Ok(ApiResponse.Ok("Profile update request deleted.", HttpContext.GetTraceId()));
        });
}
