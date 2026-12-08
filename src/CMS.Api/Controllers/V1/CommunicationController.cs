using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Communication;
using CMS.Models.Communication;
using CMS.Models.Core;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/communication")]
[Authorize]
[RequiresModule("COM")]
public sealed class CommunicationController : CmsApiControllerBase
{
    private readonly ICommunicationService _com;

    public CommunicationController(ICommunicationService com) => _com = com;

    [HttpGet("notices")]
    public async Task<ActionResult<ApiResponse<List<NoticeDto>>>> ListNotices(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<NoticeDto>>.Ok(
            await _com.ListNoticesAsync(User.GetUserId(), User.GetPrimaryRole(), ct),
            "Notices loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("notices")]
    [Authorize(Roles = "SA,RG,MG,HOD,EXC")]
    public async Task<ActionResult<ApiResponse<NoticeUpsertResultDto>>> UpsertNotice([FromBody] NoticeUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var res = await _com.UpsertNoticeAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<NoticeUpsertResultDto>.Ok(res, $"Notice saved & {res.NotificationsQueued} notification(s) queued.", HttpContext.GetTraceId()));
        });

    [HttpDelete("notices/{id:int}")]
    [Authorize(Roles = "SA,RG,MG")]
    public async Task<ActionResult<ApiResponse>> DeleteNotice(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _com.DeleteNoticeAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Notice deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet("notifications")]
    public async Task<ActionResult<ApiResponse<List<InAppNotificationDto>>>> ListNotifications([FromQuery] bool unreadOnly = false, CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<List<InAppNotificationDto>>.Ok(
            await _com.ListOwnNotificationsAsync(User.GetUserId(), unreadOnly, ct),
            "Notifications loaded.",
            HttpContext.GetTraceId())));

    [HttpPatch("notifications/{id:long}/read")]
    public async Task<ActionResult<ApiResponse>> MarkRead(long id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _com.MarkNotificationReadAsync(id, User.GetUserId(), User.GetUserName(), ct);
            return Ok(ApiResponse.Ok("Notification marked read.", HttpContext.GetTraceId()));
        });

    [HttpPost("notifications/read-all")]
    public async Task<ActionResult<ApiResponse>> MarkAllRead(CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _com.MarkAllNotificationsReadAsync(User.GetUserId(), User.GetUserName(), ct);
            return Ok(ApiResponse.Ok("All notifications marked read.", HttpContext.GetTraceId()));
        });

    [HttpGet("templates")]
    [Authorize(Roles = "SA,RG,MG")]
    public async Task<ActionResult<ApiResponse<List<MessageTemplateDto>>>> ListTemplates(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<MessageTemplateDto>>.Ok(await _com.ListTemplatesAsync(ct), "Message templates loaded.", HttpContext.GetTraceId())));

    [HttpPost("templates")]
    [Authorize(Roles = "SA,RG")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertTemplate([FromBody] MessageTemplateUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _com.UpsertTemplateAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { templateId = id }, "Message template saved.", HttpContext.GetTraceId()));
        });

    [HttpGet("events")]
    public async Task<ActionResult<ApiResponse<List<CampusEventDto>>>> ListEvents(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<CampusEventDto>>.Ok(await _com.ListEventsAsync(ct), "Events loaded.", HttpContext.GetTraceId())));

    [HttpPost("events")]
    [Authorize(Roles = "SA,RG,MG,HOD")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertEvent([FromBody] CampusEventUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _com.UpsertEventAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { eventId = id }, "Event saved.", HttpContext.GetTraceId()));
        });

    [HttpGet("grievances")]
    public async Task<ActionResult<ApiResponse<List<GrievanceDto>>>> ListGrievances([FromQuery] string? status, [FromQuery] string? category, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<GrievanceDto>>.Ok(
            await _com.ListGrievancesAsync(status, category, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Grievances loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("grievances/{id:int}")]
    public async Task<ActionResult<ApiResponse<GrievanceDetailDto>>> GetGrievance(int id, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<GrievanceDetailDto>.Ok(
            await _com.GetGrievanceDetailAsync(id, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Grievance loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("grievances")]
    public async Task<ActionResult<ApiResponse<GrievanceDto>>> RaiseGrievance([FromBody] RaiseGrievanceRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var created = await _com.RaiseGrievanceAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/communication/grievances/{created.TicketId}", ApiResponse<GrievanceDto>.Ok(created, $"Grievance ticket {created.TicketNo} raised.", HttpContext.GetTraceId()));
        });

    [HttpPost("grievances/{id:int}/comments")]
    public async Task<ActionResult<ApiResponse>> AddComment(int id, [FromBody] AddGrievanceCommentRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _com.AddGrievanceCommentAsync(id, request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Comment added.", HttpContext.GetTraceId()));
        });

    [HttpPatch("grievances/{id:int}/status")]
    [Authorize(Roles = "SA,RG,MG,HOD,ACC,EXC,LIB,WRD")]
    public async Task<ActionResult<ApiResponse>> UpdateStatus(int id, [FromBody] UpdateGrievanceStatusRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _com.UpdateGrievanceStatusAsync(id, request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Grievance status updated.", HttpContext.GetTraceId()));
        });
}
