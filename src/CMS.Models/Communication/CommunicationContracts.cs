namespace CMS.Models.Communication;

public sealed class NoticeTargetRequest
{
    public string TargetType { get; set; } = "All";
    public int? TargetId { get; set; }
}

public sealed class NoticeDto
{
    public int NoticeId { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Body { get; set; } = string.Empty;
    public DateTime PublishOn { get; set; }
    public DateTime? ExpiresOn { get; set; }
    public string? AttachmentPath { get; set; }
    public string Status { get; set; } = "Published";
    public string? CreatedBy { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class NoticeUpsertRequest
{
    public int? NoticeId { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Body { get; set; } = string.Empty;
    public DateTime? PublishOn { get; set; }
    public DateTime? ExpiresOn { get; set; }
    public string? AttachmentPath { get; set; }
    public string Status { get; set; } = "Published";
    public List<NoticeTargetRequest> Targets { get; set; } = [new NoticeTargetRequest { TargetType = "All" }];
    public List<string> Channels { get; set; } = ["InApp"];
}

public sealed class NoticeUpsertResultDto
{
    public int NoticeId { get; set; }
    public int NotificationsQueued { get; set; }
}

public sealed class InAppNotificationDto
{
    public long NotificationId { get; set; }
    public string Channel { get; set; } = string.Empty;
    public string Title { get; set; } = string.Empty;
    public string Message { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public DateTime? ReadOn { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class MessageTemplateDto
{
    public int TemplateId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Channel { get; set; } = string.Empty;
    public string? Subject { get; set; }
    public string Body { get; set; } = string.Empty;
    public string? DltTemplateId { get; set; }
    public bool Active { get; set; }
}

public sealed class MessageTemplateUpsertRequest
{
    public int? TemplateId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Channel { get; set; } = "Email";
    public string? Subject { get; set; }
    public string Body { get; set; } = string.Empty;
    public string? DltTemplateId { get; set; }
}

public sealed class CampusEventDto
{
    public int EventId { get; set; }
    public string Title { get; set; } = string.Empty;
    public string? Description { get; set; }
    public DateTime StartOn { get; set; }
    public DateTime EndOn { get; set; }
    public string Audience { get; set; } = "All";
    public bool Active { get; set; }
}

public sealed class CampusEventUpsertRequest
{
    public int? EventId { get; set; }
    public string Title { get; set; } = string.Empty;
    public string? Description { get; set; }
    public DateTime StartOn { get; set; } = DateTime.UtcNow.Date.AddDays(7);
    public DateTime EndOn { get; set; } = DateTime.UtcNow.Date.AddDays(7).AddHours(3);
    public string Audience { get; set; } = "All";
}

public sealed class GrievanceDto
{
    public int TicketId { get; set; }
    public string TicketNo { get; set; } = string.Empty;
    public int RaisedByUserId { get; set; }
    public string RaisedByUserName { get; set; } = string.Empty;
    public int? StudentId { get; set; }
    public string Category { get; set; } = string.Empty;
    public string Subject { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string Priority { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int? AssignedToUserId { get; set; }
    public string? AssignedToUserName { get; set; }
    public string? ResolutionRemarks { get; set; }
    public DateTime? ResolvedOn { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class GrievanceCommentDto
{
    public long CommentId { get; set; }
    public int TicketId { get; set; }
    public int AuthorUserId { get; set; }
    public string AuthorUserName { get; set; } = string.Empty;
    public string CommentText { get; set; } = string.Empty;
    public bool IsInternalNote { get; set; }
    public string? AttachmentPath { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class GrievanceDetailDto
{
    public GrievanceDto Ticket { get; set; } = new();
    public List<GrievanceCommentDto> Comments { get; set; } = [];
}

public sealed class RaiseGrievanceRequest
{
    public int? StudentId { get; set; }
    public string Category { get; set; } = "Academic";
    public string Subject { get; set; } = string.Empty;
    public string Description { get; set; } = string.Empty;
    public string Priority { get; set; } = "Medium";
}

public sealed class AddGrievanceCommentRequest
{
    public string CommentText { get; set; } = string.Empty;
    public bool IsInternalNote { get; set; }
}

public sealed class UpdateGrievanceStatusRequest
{
    public string Status { get; set; } = "InProgress";
    public int? AssignedToUserId { get; set; }
    public string? ResolutionRemarks { get; set; }
}
