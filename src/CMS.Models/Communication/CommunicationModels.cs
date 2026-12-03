using CMS.Models.Core;

namespace CMS.Models.Communication;

public class Notices : AuditableDto
{
    public int NoticeId { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Body { get; set; } = string.Empty;
    public DateTime PublishOn { get; set; }
    public DateTime? ExpiresOn { get; set; }
    public string? AttachmentPath { get; set; }
    public string Status { get; set; } = string.Empty;
}

public class NoticeTargets : AuditableDto
{
    public int NoticeTargetId { get; set; }
    public int NoticeId { get; set; }
    public string TargetType { get; set; } = string.Empty;
    public int? TargetId { get; set; }
}

public class Notifications : AuditableDto
{
    public long NotificationId { get; set; }
    public int UserId { get; set; }
    public string Channel { get; set; } = string.Empty;
    public string Title { get; set; } = string.Empty;
    public string? DedupeKey { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime? ReadOn { get; set; }
    public DateTime? SentOn { get; set; }
    public byte Attempts { get; set; }
    public byte MaxAttempts { get; set; }
    public DateTime? NextRetryOn { get; set; }
    public string? ProviderMessageId { get; set; }
    public string? Error { get; set; }
}

public class MessageTemplates : AuditableDto
{
    public int TemplateId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Channel { get; set; } = string.Empty;
    public string? Subject { get; set; }
    public string Body { get; set; } = string.Empty;
    public string? DltTemplateId { get; set; }
}

public class Events : AuditableDto
{
    public int EventId { get; set; }
    public string Title { get; set; } = string.Empty;
    public string? Description { get; set; }
    public DateTime StartOn { get; set; }
    public DateTime EndOn { get; set; }
    public string Audience { get; set; } = string.Empty;
}

public class Grievances : AuditableDto
{
    public int TicketId { get; set; }
    public string TicketNo { get; set; } = string.Empty;
    public int RaisedByUserId { get; set; }
    public int? StudentId { get; set; }
    public string Category { get; set; } = string.Empty;
    public string Subject { get; set; } = string.Empty;
    public string Description { get; set; } = string.Empty;
    public string Priority { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int? AssignedToUserId { get; set; }
    public string? ResolutionRemarks { get; set; }
    public DateTime? ResolvedOn { get; set; }
}

public class GrievanceComments : AuditableDto
{
    public long CommentId { get; set; }
    public int TicketId { get; set; }
    public int AuthorUserId { get; set; }
    public string CommentText { get; set; } = string.Empty;
    public bool IsInternalNote { get; set; }
    public string? AttachmentPath { get; set; }
}
