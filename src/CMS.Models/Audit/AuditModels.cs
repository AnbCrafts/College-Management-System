using CMS.Models.Core;

namespace CMS.Models.Audit;

public class AuditLog : AuditableDto
{
    public long AuditId { get; set; }
    public string Entity { get; set; } = string.Empty;
    public string EntityId { get; set; } = string.Empty;
    public string? OldValue { get; set; }
    public string? NewValue { get; set; }
    public int? UserId { get; set; }
    public string? IpAddress { get; set; }
}
