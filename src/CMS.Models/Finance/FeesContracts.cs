namespace CMS.Models.Fees;

public sealed class FeeHeadDto
{
    public int FeeHeadId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string HeadType { get; set; } = "Tuition";
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class FeeHeadUpsertRequest
{
    public int? FeeHeadId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string HeadType { get; set; } = "Tuition";
    public byte[]? RowVersion { get; set; }
}

public sealed class FeeStructureDto
{
    public int FeeStructureId { get; set; }
    public int ProgramId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public int AcademicYearId { get; set; }
    public string AcademicYearName { get; set; } = string.Empty;
    public byte YearNo { get; set; }
    public string Category { get; set; } = "GEN";
    public string Name { get; set; } = string.Empty;
    public byte[]? RowVersion { get; set; }
}

public sealed class FeeStructureDetailLineDto
{
    public int FeeStructureDetailId { get; set; }
    public int FeeStructureId { get; set; }
    public int FeeHeadId { get; set; }
    public string FeeHeadCode { get; set; } = string.Empty;
    public string FeeHeadName { get; set; } = string.Empty;
    public byte Term { get; set; }
    public decimal Amount { get; set; }
    public DateTime DueDate { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class FeeStructureWithDetailsDto
{
    public FeeStructureDto Header { get; set; } = new();
    public List<FeeStructureDetailLineDto> Details { get; set; } = [];
}

public sealed class FeeStructureUpsertRequest
{
    public int? FeeStructureId { get; set; }
    public int ProgramId { get; set; }
    public int AcademicYearId { get; set; }
    public byte YearNo { get; set; } = 1;
    public string Category { get; set; } = "GEN";
    public string Name { get; set; } = string.Empty;
    public byte[]? RowVersion { get; set; }
}

public sealed class FeeStructureDetailUpsertRequest
{
    public int? FeeStructureDetailId { get; set; }
    public int FeeStructureId { get; set; }
    public int FeeHeadId { get; set; }
    public byte Term { get; set; } = 1;
    public decimal Amount { get; set; }
    public DateTime DueDate { get; set; } = DateTime.UtcNow.Date.AddDays(30);
}

public sealed class GenerateFeeDemandsRequest
{
    public int AcademicYearId { get; set; }
    public int ProgramId { get; set; }
    public byte Term { get; set; } = 1;
}

public sealed class CreateManualFeeDemandRequest
{
    public int StudentId { get; set; }
    public int FeeHeadId { get; set; }
    public int AcademicYearId { get; set; }
    public byte Term { get; set; } = 1;
    public decimal Amount { get; set; }
    public DateTime DueDate { get; set; } = DateTime.UtcNow.Date.AddDays(30);
    public string SourceType { get; set; } = "Misc";
    public string? Remarks { get; set; }
}

public sealed class StudentDuesTotalsDto
{
    public decimal TotalGross { get; set; }
    public decimal TotalConcession { get; set; }
    public decimal TotalLateFee { get; set; }
    public decimal TotalPaid { get; set; }
    public decimal TotalBalanceDue { get; set; }
}

public sealed class StudentFeeDemandItemDto
{
    public long DemandId { get; set; }
    public int? StudentId { get; set; }
    public string? EnrolmentNo { get; set; }
    public string? StudentName { get; set; }
    public string? ProgramCode { get; set; }
    public int AcademicYearId { get; set; }
    public string? AcademicYearName { get; set; }
    public byte Term { get; set; }
    public string FeeHeadCode { get; set; } = string.Empty;
    public string FeeHeadName { get; set; } = string.Empty;
    public string SourceType { get; set; } = string.Empty;
    public decimal Amount { get; set; }
    public decimal ConcessionAmount { get; set; }
    public decimal LateFee { get; set; }
    public decimal PaidAmount { get; set; }
    public decimal BalanceDue { get; set; }
    public DateTime DueDate { get; set; }
    public string Status { get; set; } = string.Empty;
    public byte[]? RowVersion { get; set; }
}

public sealed class StudentDuesSummaryDto
{
    public StudentDuesTotalsDto Totals { get; set; } = new();
    public List<StudentFeeDemandItemDto> Items { get; set; } = [];
}

public sealed class PaymentAllocationItem
{
    public long DemandId { get; set; }
    public decimal Amount { get; set; }
}

public sealed class CollectCounterPaymentRequest
{
    public int StudentId { get; set; }
    public decimal Amount { get; set; }
    public string Mode { get; set; } = "Cash";
    public string? IdempotencyKey { get; set; }
    public List<PaymentAllocationItem> Allocations { get; set; } = [];
}

public sealed class OnlinePaymentInitiateRequest
{
    public int? StudentId { get; set; }
    public int? ApplicationId { get; set; }
    public decimal Amount { get; set; }
    public string? IdempotencyKey { get; set; }
    public string ReturnUrl { get; set; } = "/Fees/OnlinePayment/Callback";
    public string? CustomerName { get; set; }
    public string? CustomerEmail { get; set; }
    public string? CustomerPhone { get; set; }
    public List<PaymentAllocationItem> Allocations { get; set; } = [];
}

public sealed class OnlinePaymentInitiateResponse
{
    public long PaymentId { get; set; }
    public string ReceiptNo { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public string GatewayOrderId { get; set; } = string.Empty;
    public string CheckoutUrl { get; set; } = string.Empty;
    public string Provider { get; set; } = string.Empty;
    public decimal TotalAmount { get; set; }
}

public sealed class PaymentCreatedDto
{
    public long PaymentId { get; set; }
    public string ReceiptNo { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public string? GatewayOrderId { get; set; }
    public decimal TotalAmount { get; set; }
}

public sealed class PaymentWebhookPayload
{
    public string EventId { get; set; } = string.Empty;
    public string OrderId { get; set; } = string.Empty;
    public string? TransactionId { get; set; }
    public string CaptureStatus { get; set; } = "Captured";
}

public sealed class WebhookProcessResultDto
{
    public long EventId { get; set; }
    public string Outcome { get; set; } = string.Empty;
    public long? PaymentId { get; set; }
    public string? ReceiptNo { get; set; }
}

public sealed class PaymentRegisterItemDto
{
    public long PaymentId { get; set; }
    public string ReceiptNo { get; set; } = string.Empty;
    public int? StudentId { get; set; }
    public string? EnrolmentNo { get; set; }
    public string PayerName { get; set; } = string.Empty;
    public int? ApplicationId { get; set; }
    public string Mode { get; set; } = string.Empty;
    public decimal TotalAmount { get; set; }
    public DateTime PaymentDate { get; set; }
    public string? GatewayOrderId { get; set; }
    public string? GatewayTxnId { get; set; }
    public string Status { get; set; } = string.Empty;
}

public sealed class PaymentReceiptLineDto
{
    public long PaymentDetailId { get; set; }
    public long DemandId { get; set; }
    public string FeeHeadCode { get; set; } = string.Empty;
    public string FeeHeadName { get; set; } = string.Empty;
    public byte Term { get; set; }
    public decimal Amount { get; set; }
}

public sealed class PaymentReceiptDto
{
    public long PaymentId { get; set; }
    public string ReceiptNo { get; set; } = string.Empty;
    public string Mode { get; set; } = string.Empty;
    public decimal TotalAmount { get; set; }
    public DateTime PaymentDate { get; set; }
    public string? GatewayOrderId { get; set; }
    public string? GatewayTxnId { get; set; }
    public string Status { get; set; } = string.Empty;
    public int? StudentId { get; set; }
    public string? EnrolmentNo { get; set; }
    public string? StudentName { get; set; }
    public string? ProgramCode { get; set; }
    public string? ProgramName { get; set; }
    public string? ApplicationNo { get; set; }
    public List<PaymentReceiptLineDto> Lines { get; set; } = [];
}

public sealed class ConcessionDto
{
    public int ConcessionId { get; set; }
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string StudentName { get; set; } = string.Empty;
    public int FeeHeadId { get; set; }
    public string FeeHeadCode { get; set; } = string.Empty;
    public string FeeHeadName { get; set; } = string.Empty;
    public int AcademicYearId { get; set; }
    public string Type { get; set; } = string.Empty;
    public decimal AmountOrPercent { get; set; }
    public bool IsPercent { get; set; }
    public string? Reason { get; set; }
    public string Status { get; set; } = string.Empty;
    public int? ApprovedBy { get; set; }
    public DateTime? DecisionOn { get; set; }
    public string? Remarks { get; set; }
}

public sealed class ConcessionRequestCreate
{
    public int StudentId { get; set; }
    public int FeeHeadId { get; set; }
    public int AcademicYearId { get; set; }
    public string Type { get; set; } = "Scholarship";
    public decimal AmountOrPercent { get; set; }
    public bool IsPercent { get; set; }
    public string Reason { get; set; } = string.Empty;
}

public sealed class ConcessionDecideRequest
{
    public string Decision { get; set; } = "Approved";
    public string? Remarks { get; set; }
}

public sealed class LateFeeRuleDto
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
    public byte[]? RowVersion { get; set; }
}

public sealed class LateFeeRuleUpsertRequest
{
    public int? LateFeeRuleId { get; set; }
    public int AcademicYearId { get; set; }
    public int? ProgramId { get; set; }
    public int? FeeHeadId { get; set; }
    public byte GraceDays { get; set; }
    public string CalculationType { get; set; } = "FixedPerDay";
    public decimal RateValue { get; set; }
    public decimal? MaxCapAmount { get; set; }
    public bool IsActive { get; set; } = true;
}

public sealed class RefundDto
{
    public int RefundId { get; set; }
    public long PaymentId { get; set; }
    public string ReceiptNo { get; set; } = string.Empty;
    public int? StudentId { get; set; }
    public string? EnrolmentNo { get; set; }
    public string? StudentName { get; set; }
    public decimal Amount { get; set; }
    public string? Reason { get; set; }
    public string Status { get; set; } = string.Empty;
    public int? ApprovedBy { get; set; }
    public DateTime? RefundedOn { get; set; }
    public string? GatewayRefundId { get; set; }
    public DateTime CreatedAt { get; set; }
}

public sealed class RefundSubmitRequest
{
    public long PaymentId { get; set; }
    public decimal Amount { get; set; }
    public string Reason { get; set; } = string.Empty;
}

public sealed class RefundDecideRequest
{
    public string Decision { get; set; } = "Approved";
    public string? GatewayRefundId { get; set; }
}

public sealed class DailyCollectionReportRow
{
    public DateTime CollectionDate { get; set; }
    public string Mode { get; set; } = string.Empty;
    public int ReceiptCount { get; set; }
    public decimal TotalCollected { get; set; }
}

public sealed class HeadWiseReportRow
{
    public int FeeHeadId { get; set; }
    public string FeeHeadCode { get; set; } = string.Empty;
    public string FeeHeadName { get; set; } = string.Empty;
    public string HeadType { get; set; } = string.Empty;
    public int ReceiptCount { get; set; }
    public decimal TotalCollected { get; set; }
}

public sealed class DefaulterReportRow
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string StudentName { get; set; } = string.Empty;
    public string ProgramCode { get; set; } = string.Empty;
    public byte CurrentSemesterNo { get; set; }
    public string? Mobile { get; set; }
    public decimal TotalOutstanding { get; set; }
    public DateTime EarliestDueDate { get; set; }
}

public sealed class TallyExportRequest
{
    public DateTime FromDate { get; set; } = DateTime.UtcNow.Date.AddDays(-30);
    public DateTime ToDate { get; set; } = DateTime.UtcNow.Date;
    public string ExportType { get; set; } = "TallyXml";
    public bool IsReExport { get; set; }
    public string? ReExportReason { get; set; }
}

public sealed class TallyExportResultDto
{
    public int ExportBatchId { get; set; }
    public int RecordCount { get; set; }
    public decimal TotalAmount { get; set; }
    public string PayloadHash { get; set; } = string.Empty;
    public string FileName { get; set; } = string.Empty;
    public string XmlContent { get; set; } = string.Empty;
}

public sealed class IdempotencyBeginResult
{
    public string Outcome { get; set; } = string.Empty;
    public short? ResponseStatusCode { get; set; }
    public string? ResponseBody { get; set; }
}
