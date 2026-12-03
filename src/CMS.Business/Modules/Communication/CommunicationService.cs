using CMS.DataAccess.Repositories;
using CMS.Models.Communication;
using CMS.Models.Core;

namespace CMS.Business.Modules.Communication;

public interface ICommunicationService
{
    Task<List<NoticeDto>> ListNoticesAsync(int userId, string roleCode, CancellationToken ct = default);
    Task<NoticeUpsertResultDto> UpsertNoticeAsync(NoticeUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteNoticeAsync(int noticeId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<InAppNotificationDto>> ListOwnNotificationsAsync(int userId, bool unreadOnly, CancellationToken ct = default);
    Task MarkNotificationReadAsync(long notificationId, int userId, string actingUserName, CancellationToken ct = default);
    Task MarkAllNotificationsReadAsync(int userId, string actingUserName, CancellationToken ct = default);

    Task<List<MessageTemplateDto>> ListTemplatesAsync(CancellationToken ct = default);
    Task<int> UpsertTemplateAsync(MessageTemplateUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<CampusEventDto>> ListEventsAsync(CancellationToken ct = default);
    Task<int> UpsertEventAsync(CampusEventUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<GrievanceDto>> ListGrievancesAsync(string? status, string? category, int userId, string roleCode, CancellationToken ct = default);
    Task<GrievanceDetailDto> GetGrievanceDetailAsync(int ticketId, int userId, string roleCode, CancellationToken ct = default);
    Task<GrievanceDto> RaiseGrievanceAsync(RaiseGrievanceRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task AddGrievanceCommentAsync(int ticketId, AddGrievanceCommentRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateGrievanceStatusAsync(int ticketId, UpdateGrievanceStatusRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class CommunicationService : ICommunicationService
{
    private readonly ICommunicationRepository _repo;

    public CommunicationService(ICommunicationRepository repo) => _repo = repo;

    public Task<List<NoticeDto>> ListNoticesAsync(int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListNoticesAsync(userId, roleCode, ct);

    public Task<NoticeUpsertResultDto> UpsertNoticeAsync(NoticeUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Title) || string.IsNullOrWhiteSpace(request.Body))
            throw DomainException.Validation("Notice Title and Body are required.", "NOTICE_INVALID");
        if (request.Targets.Count == 0)
            request.Targets = [new NoticeTargetRequest { TargetType = "All" }];
        return _repo.UpsertNoticeAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteNoticeAsync(int noticeId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteNoticeAsync(noticeId, userId, actingUserName, correlationId, ct);

    public Task<List<InAppNotificationDto>> ListOwnNotificationsAsync(int userId, bool unreadOnly, CancellationToken ct = default) =>
        _repo.ListOwnNotificationsAsync(userId, unreadOnly, ct);

    public Task MarkNotificationReadAsync(long notificationId, int userId, string actingUserName, CancellationToken ct = default) =>
        _repo.MarkNotificationReadAsync(notificationId, userId, actingUserName, ct);

    public Task MarkAllNotificationsReadAsync(int userId, string actingUserName, CancellationToken ct = default) =>
        _repo.MarkAllNotificationsReadAsync(userId, actingUserName, ct);

    public Task<List<MessageTemplateDto>> ListTemplatesAsync(CancellationToken ct = default) =>
        _repo.ListTemplatesAsync(ct);

    public Task<int> UpsertTemplateAsync(MessageTemplateUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Code) || string.IsNullOrWhiteSpace(request.Body))
            throw DomainException.Validation("Template Code and Body are required.", "TEMPLATE_INVALID");
        return _repo.UpsertTemplateAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<CampusEventDto>> ListEventsAsync(CancellationToken ct = default) =>
        _repo.ListEventsAsync(ct);

    public Task<int> UpsertEventAsync(CampusEventUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Title))
            throw DomainException.Validation("Event Title is required.", "EVENT_TITLE_REQUIRED");
        if (request.EndOn < request.StartOn)
            throw DomainException.Validation("Event EndOn cannot be earlier than StartOn.", "EVENT_DATE_INVALID");
        return _repo.UpsertEventAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<GrievanceDto>> ListGrievancesAsync(string? status, string? category, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListGrievancesAsync(status, category, userId, roleCode, ct);

    public async Task<GrievanceDetailDto> GetGrievanceDetailAsync(int ticketId, int userId, string roleCode, CancellationToken ct = default) =>
        await _repo.GetGrievanceDetailAsync(ticketId, userId, roleCode, ct)
        ?? throw DomainException.NotFound("Grievance ticket not found.");

    public Task<GrievanceDto> RaiseGrievanceAsync(RaiseGrievanceRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Subject) || string.IsNullOrWhiteSpace(request.Description))
            throw DomainException.Validation("Grievance Subject and Description are required.", "GRIEVANCE_INVALID");
        return _repo.RaiseGrievanceAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task AddGrievanceCommentAsync(int ticketId, AddGrievanceCommentRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.CommentText))
            throw DomainException.Validation("Comment text cannot be empty.", "COMMENT_EMPTY");
        return _repo.AddGrievanceCommentAsync(ticketId, request, userId, roleCode, actingUserName, correlationId, ct);
    }

    public Task UpdateGrievanceStatusAsync(int ticketId, UpdateGrievanceStatusRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.UpdateGrievanceStatusAsync(ticketId, request, userId, roleCode, actingUserName, correlationId, ct);
}
