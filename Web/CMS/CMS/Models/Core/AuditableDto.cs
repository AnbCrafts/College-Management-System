namespace CMS.Models.Core;

/// <summary>
/// Standard lifecycle, audit, and optimistic concurrency columns shared by all CMS tables.
/// </summary>
public abstract class AuditableDto
{
    public string CreatedBy { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; }
    public string? UpdatedBy { get; set; }
    public DateTime? UpdatedAt { get; set; }
    public bool Active { get; set; } = true;
    public bool IsDeleted { get; set; }
    public string? Logs { get; set; }
    public Guid? CorrelationId { get; set; }
    public byte[]? RowVersion { get; set; }
}
