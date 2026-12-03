using CMS.Models.Core;

namespace CMS.Models.Fees;

public class FeeHeads : AuditableDto
{
    public int FeeHeadId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string HeadType { get; set; } = string.Empty;
}

public class FeeStructures : AuditableDto
{
    public int FeeStructureId { get; set; }
    public int ProgramId { get; set; }
    public int AcademicYearId { get; set; }
    public byte YearNo { get; set; }
    public string Category { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
}

public class FeeStructureDetails : AuditableDto
{
    public int FeeStructureDetailId { get; set; }
    public int FeeStructureId { get; set; }
    public int FeeHeadId { get; set; }
    public byte Term { get; set; }
    public decimal Amount { get; set; }
    public DateTime DueDate { get; set; }
}

public class StudentFeeDemands : AuditableDto
{
    public long DemandId { get; set; }
    public int StudentId { get; set; }
    public int? FeeStructureDetailId { get; set; }
    public int FeeHeadId { get; set; }
    public int AcademicYearId { get; set; }
    public byte Term { get; set; }
    public string SourceType { get; set; } = string.Empty;
    public long? SourceEntityId { get; set; }
    public decimal Amount { get; set; }
    public decimal ConcessionAmount { get; set; }
    public decimal LateFee { get; set; }
    public decimal PaidAmount { get; set; }
    public DateTime DueDate { get; set; }
    public string Status { get; set; } = string.Empty;
}

public class Payments : AuditableDto
{
    public long PaymentId { get; set; }
    public string ReceiptNo { get; set; } = string.Empty;
    public int? StudentId { get; set; }
    public int? ApplicationId { get; set; }
    public string Mode { get; set; } = string.Empty;
    public decimal TotalAmount { get; set; }
    public DateTime PaymentDate { get; set; }
    public string? GatewayOrderId { get; set; }
    public string? GatewayTxnId { get; set; }
    public string? IdempotencyKey { get; set; }
    public string Status { get; set; } = string.Empty;
    public int? CollectedBy { get; set; }
    public byte[]? RefundBankAccountEncrypted { get; set; }
}

public class PaymentDetails : AuditableDto
{
    public long PaymentDetailId { get; set; }
    public long PaymentId { get; set; }
    public long DemandId { get; set; }
    public decimal Amount { get; set; }
}

public class Concessions : AuditableDto
{
    public int ConcessionId { get; set; }
    public int StudentId { get; set; }
    public int FeeHeadId { get; set; }
    public int AcademicYearId { get; set; }
    public decimal AmountOrPercent { get; set; }
    public bool IsPercent { get; set; }
    public string Reason { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int? ApprovedBy { get; set; }
    public DateTime? DecisionOn { get; set; }
    public string? Remarks { get; set; }
}

public class Refunds : AuditableDto
{
    public int RefundId { get; set; }
    public long PaymentId { get; set; }
    public decimal Amount { get; set; }
    public string Reason { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int? ApprovedBy { get; set; }
    public DateTime? RefundedOn { get; set; }
    public string? GatewayRefundId { get; set; }
}

public class PaymentWebhookEvents : AuditableDto
{
    public long EventId { get; set; }
    public string Provider { get; set; } = string.Empty;
    public string EventKey { get; set; } = string.Empty;
    public string Payload { get; set; } = string.Empty;
    public bool SignatureValid { get; set; }
    public string ProcessingStatus { get; set; } = string.Empty;
    public DateTime? ProcessedOn { get; set; }
    public DateTime CreatedOn { get; set; }
}

public class LateFeeRules : AuditableDto
{
    public int LateFeeRuleId { get; set; }
    public int AcademicYearId { get; set; }
    public int? ProgramId { get; set; }
    public int? FeeHeadId { get; set; }
    public byte GraceDays { get; set; }
    public string CalculationType { get; set; } = string.Empty;
    public decimal RateValue { get; set; }
    public decimal? MaxCapAmount { get; set; }
    public bool IsActive { get; set; }
}

public class FeeReminders : AuditableDto
{
    public long ReminderId { get; set; }
    public long DemandId { get; set; }
    public int StudentId { get; set; }
    public string ReminderType { get; set; } = string.Empty;
    public string Channel { get; set; } = string.Empty;
    public long? NotificationId { get; set; }
    public DateTime SentOn { get; set; }
}

public class AccountingExports : AuditableDto
{
    public int ExportBatchId { get; set; }
    public string ExportType { get; set; } = string.Empty;
    public DateTime FromDate { get; set; }
    public DateTime ToDate { get; set; }
    public int RecordCount { get; set; }
    public decimal? TotalAmount { get; set; }
    public string PayloadHash { get; set; } = string.Empty;
    public string FilePath { get; set; } = string.Empty;
    public bool IsReExport { get; set; }
    public string? ReExportReason { get; set; }
    public int ExportedBy { get; set; }
    public DateTime ExportedOn { get; set; }
}

public class IdempotencyKeys : AuditableDto
{
    public long IdempotencyKeyId { get; set; }
    public string IdempotencyKey { get; set; } = string.Empty;
    public string Scope { get; set; } = string.Empty;
    public int? RequestUserId { get; set; }
    public string RequestHash { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public short? ResponseStatusCode { get; set; }
    public string? ResponseBody { get; set; }
    public DateTime LockedUntil { get; set; }
    public DateTime ExpiresOn { get; set; }
    public DateTime CreatedOn { get; set; }
}
