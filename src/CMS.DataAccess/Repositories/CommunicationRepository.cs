using System.Data;
using System.Text.Json;
using CMS.DataAccess.Core;
using CMS.Models.Communication;

namespace CMS.DataAccess.Repositories;

public interface ICommunicationRepository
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
    Task<GrievanceDetailDto?> GetGrievanceDetailAsync(int ticketId, int userId, string roleCode, CancellationToken ct = default);
    Task<GrievanceDto> RaiseGrievanceAsync(RaiseGrievanceRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task AddGrievanceCommentAsync(int ticketId, AddGrievanceCommentRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateGrievanceStatusAsync(int ticketId, UpdateGrievanceStatusRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class CommunicationRepository : ICommunicationRepository
{
    private readonly SqlHelper _sql;

    public CommunicationRepository(SqlHelper sql) => _sql = sql;

    public async Task<List<NoticeDto>> ListNoticesAsync(int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<NoticeDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ComNoticeManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new NoticeDto
                    {
                        NoticeId = r.GetInt32("NoticeId"),
                        Title = r.GetString("Title"),
                        Body = r.GetString("Body"),
                        PublishOn = r.GetDateTime("PublishOn"),
                        ExpiresOn = r.GetDateTimeOrNull("ExpiresOn"),
                        AttachmentPath = r.GetStringOrNull("AttachmentPath"),
                        Status = r.GetString("Status"),
                        CreatedBy = r.GetStringOrNull("createdBy"),
                        CreatedAt = r.GetDateTime("createdAt")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<NoticeUpsertResultDto> UpsertNoticeAsync(NoticeUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@NoticeId", SqlDbType.Int, request.NoticeId);
        var targetsJson = JsonSerializer.Serialize(request.Targets.Select(t => new { targetType = t.TargetType, targetId = t.TargetId }));
        var channelsJson = JsonSerializer.Serialize(request.Channels);
        var result = new NoticeUpsertResultDto();

        await _sql.ExecuteReaderAsync(
            StoredProcedures.ComNoticeManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Upsert"),
                outId,
                SqlHelper.Param("@Title", SqlDbType.NVarChar, request.Title),
                SqlHelper.Param("@Body", SqlDbType.NVarChar, request.Body),
                SqlHelper.Param("@PublishOn", SqlDbType.DateTime2, request.PublishOn),
                SqlHelper.Param("@ExpiresOn", SqlDbType.DateTime2, request.ExpiresOn),
                SqlHelper.Param("@AttachmentPath", SqlDbType.NVarChar, request.AttachmentPath),
                SqlHelper.Param("@Status", SqlDbType.VarChar, request.Status),
                SqlHelper.Param("@TargetsJson", SqlDbType.NVarChar, targetsJson),
                SqlHelper.Param("@ChannelsJson", SqlDbType.NVarChar, channelsJson),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    result.NoticeId = r.GetInt32("NoticeId");
                    result.NotificationsQueued = r.GetInt32("NotificationsQueued");
                }
            },
            ct);
        return result;
    }

    public Task DeleteNoticeAsync(int noticeId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ComNoticeManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Delete"),
                SqlHelper.Param("@NoticeId", SqlDbType.Int, noticeId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<InAppNotificationDto>> ListOwnNotificationsAsync(int userId, bool unreadOnly, CancellationToken ct = default)
    {
        var list = new List<InAppNotificationDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ComNotificationQueryAndRead,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListOwn"),
                SqlHelper.Param("@UnreadOnly", SqlDbType.Bit, unreadOnly),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new InAppNotificationDto
                    {
                        NotificationId = r.GetInt64("NotificationId"),
                        Channel = r.GetString("Channel"),
                        Title = r.GetString("Title"),
                        Message = r.GetString("Message"),
                        Status = r.GetString("Status"),
                        ReadOn = r.GetDateTimeOrNull("ReadOn"),
                        CreatedAt = r.GetDateTime("createdAt")
                    });
                }
            },
            ct);
        return list;
    }

    public Task MarkNotificationReadAsync(long notificationId, int userId, string actingUserName, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ComNotificationQueryAndRead,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "MarkRead"),
                SqlHelper.Param("@NotificationId", SqlDbType.BigInt, notificationId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName)
            ],
            ct);

    public Task MarkAllNotificationsReadAsync(int userId, string actingUserName, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ComNotificationQueryAndRead,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "MarkAllRead"),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName)
            ],
            ct);

    public async Task<List<MessageTemplateDto>> ListTemplatesAsync(CancellationToken ct = default)
    {
        var list = new List<MessageTemplateDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ComTemplateAndEventManage,
            [SqlHelper.Param("@Action", SqlDbType.VarChar, "ListTemplates")],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new MessageTemplateDto
                    {
                        TemplateId = r.GetInt32("TemplateId"),
                        Code = r.GetString("Code"),
                        Channel = r.GetString("Channel"),
                        Subject = r.GetStringOrNull("Subject"),
                        Body = r.GetString("Body"),
                        DltTemplateId = r.GetStringOrNull("DltTemplateId"),
                        Active = r.GetBoolean("active")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertTemplateAsync(MessageTemplateUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@TemplateId", SqlDbType.Int, request.TemplateId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.ComTemplateAndEventManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertTemplate"),
                outId,
                SqlHelper.Param("@Code", SqlDbType.NVarChar, request.Code),
                SqlHelper.Param("@Channel", SqlDbType.VarChar, request.Channel),
                SqlHelper.Param("@Subject", SqlDbType.NVarChar, request.Subject),
                SqlHelper.Param("@Body", SqlDbType.NVarChar, request.Body),
                SqlHelper.Param("@DltTemplateId", SqlDbType.NVarChar, request.DltTemplateId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public async Task<List<CampusEventDto>> ListEventsAsync(CancellationToken ct = default)
    {
        var list = new List<CampusEventDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ComTemplateAndEventManage,
            [SqlHelper.Param("@Action", SqlDbType.VarChar, "ListEvents")],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new CampusEventDto
                    {
                        EventId = r.GetInt32("EventId"),
                        Title = r.GetString("Title"),
                        Description = r.GetStringOrNull("Description"),
                        StartOn = r.GetDateTime("StartOn"),
                        EndOn = r.GetDateTime("EndOn"),
                        Audience = r.GetString("Audience"),
                        Active = r.GetBoolean("active")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertEventAsync(CampusEventUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@EventId", SqlDbType.Int, request.EventId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.ComTemplateAndEventManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertEvent"),
                outId,
                SqlHelper.Param("@Title", SqlDbType.NVarChar, request.Title),
                SqlHelper.Param("@Description", SqlDbType.NVarChar, request.Description),
                SqlHelper.Param("@StartOn", SqlDbType.DateTime2, request.StartOn),
                SqlHelper.Param("@EndOn", SqlDbType.DateTime2, request.EndOn),
                SqlHelper.Param("@Audience", SqlDbType.VarChar, request.Audience),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public async Task<List<GrievanceDto>> ListGrievancesAsync(string? status, string? category, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<GrievanceDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ComGrievanceManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@Status", SqlDbType.VarChar, string.IsNullOrWhiteSpace(status) ? null : status),
                SqlHelper.Param("@Category", SqlDbType.VarChar, string.IsNullOrWhiteSpace(category) ? null : category),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new GrievanceDto
                    {
                        TicketId = r.GetInt32("TicketId"),
                        TicketNo = r.GetString("TicketNo"),
                        RaisedByUserId = r.GetInt32("RaisedByUserId"),
                        RaisedByUserName = r.GetString("RaisedByUserName"),
                        StudentId = r.GetInt32OrNull("StudentId"),
                        Category = r.GetString("Category"),
                        Subject = r.GetString("Subject"),
                        Priority = r.GetString("Priority"),
                        Status = r.GetString("Status"),
                        AssignedToUserId = r.GetInt32OrNull("AssignedToUserId"),
                        AssignedToUserName = r.GetStringOrNull("AssignedToUserName"),
                        ResolvedOn = r.GetDateTimeOrNull("ResolvedOn"),
                        CreatedAt = r.GetDateTime("createdAt")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<GrievanceDetailDto?> GetGrievanceDetailAsync(int ticketId, int userId, string roleCode, CancellationToken ct = default)
    {
        GrievanceDetailDto? dto = null;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ComGrievanceManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetDetail"),
                SqlHelper.Param("@TicketId", SqlDbType.Int, ticketId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto = new GrievanceDetailDto
                    {
                        Ticket = new GrievanceDto
                        {
                            TicketId = r.GetInt32("TicketId"),
                            TicketNo = r.GetString("TicketNo"),
                            RaisedByUserId = r.GetInt32("RaisedByUserId"),
                            RaisedByUserName = r.GetString("RaisedByUserName"),
                            StudentId = r.GetInt32OrNull("StudentId"),
                            Category = r.GetString("Category"),
                            Subject = r.GetString("Subject"),
                            Description = r.GetStringOrNull("Description"),
                            Priority = r.GetString("Priority"),
                            Status = r.GetString("Status"),
                            AssignedToUserId = r.GetInt32OrNull("AssignedToUserId"),
                            AssignedToUserName = r.GetStringOrNull("AssignedToUserName"),
                            ResolutionRemarks = r.GetStringOrNull("ResolutionRemarks"),
                            ResolvedOn = r.GetDateTimeOrNull("ResolvedOn"),
                            CreatedAt = r.GetDateTime("createdAt")
                        }
                    };
                }
                if (dto is not null && await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.Comments.Add(new GrievanceCommentDto
                        {
                            CommentId = r.GetInt64("CommentId"),
                            TicketId = r.GetInt32("TicketId"),
                            AuthorUserId = r.GetInt32("AuthorUserId"),
                            AuthorUserName = r.GetString("AuthorUserName"),
                            CommentText = r.GetString("CommentText"),
                            IsInternalNote = r.GetBoolean("IsInternalNote"),
                            AttachmentPath = r.GetStringOrNull("AttachmentPath"),
                            CreatedAt = r.GetDateTime("createdAt")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public async Task<GrievanceDto> RaiseGrievanceAsync(RaiseGrievanceRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@TicketId", SqlDbType.Int);
        var dto = new GrievanceDto { Subject = request.Subject, Category = request.Category, Priority = request.Priority, Status = "Open" };
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ComGrievanceManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Raise"),
                outId,
                SqlHelper.Param("@StudentId", SqlDbType.Int, request.StudentId),
                SqlHelper.Param("@Category", SqlDbType.VarChar, request.Category),
                SqlHelper.Param("@Subject", SqlDbType.NVarChar, request.Subject),
                SqlHelper.Param("@Description", SqlDbType.NVarChar, request.Description),
                SqlHelper.Param("@Priority", SqlDbType.VarChar, request.Priority),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto.TicketId = r.GetInt32("TicketId");
                    dto.TicketNo = r.GetString("TicketNo");
                }
            },
            ct);
        return dto;
    }

    public Task AddGrievanceCommentAsync(int ticketId, AddGrievanceCommentRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ComGrievanceManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "AddComment"),
                SqlHelper.Param("@TicketId", SqlDbType.Int, ticketId),
                SqlHelper.Param("@CommentText", SqlDbType.NVarChar, request.CommentText),
                SqlHelper.Param("@IsInternalNote", SqlDbType.Bit, request.IsInternalNote),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public Task UpdateGrievanceStatusAsync(int ticketId, UpdateGrievanceStatusRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ComGrievanceManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpdateStatus"),
                SqlHelper.Param("@TicketId", SqlDbType.Int, ticketId),
                SqlHelper.Param("@Status", SqlDbType.VarChar, request.Status),
                SqlHelper.Param("@AssignedToUserId", SqlDbType.Int, request.AssignedToUserId),
                SqlHelper.Param("@ResolutionRemarks", SqlDbType.NVarChar, request.ResolutionRemarks),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
}
