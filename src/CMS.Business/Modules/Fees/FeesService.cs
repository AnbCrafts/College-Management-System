using System.Security;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using CMS.Business.Abstractions;
using CMS.DataAccess.Core;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Fees;

namespace CMS.Business.Modules.Fees;

public interface IFeesService
{
    Task<PagedResult<FeeHeadDto>> ListFeeHeadsAsync(PagedRequest paging, CancellationToken ct = default);
    Task<int> UpsertFeeHeadAsync(FeeHeadUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<FeeStructureDto>> ListStructuresAsync(int? programId, int? academicYearId, CancellationToken ct = default);
    Task<FeeStructureWithDetailsDto?> GetStructureDetailAsync(int feeStructureId, CancellationToken ct = default);
    Task<int> UpsertStructureAsync(FeeStructureUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteStructureAsync(int feeStructureId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> UpsertStructureDetailAsync(FeeStructureDetailUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteStructureDetailAsync(int feeStructureDetailId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<int> GenerateDemandsAsync(GenerateFeeDemandsRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<long> CreateManualDemandAsync(CreateManualFeeDemandRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<StudentDuesSummaryDto> GetStudentDuesAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<PagedResult<StudentFeeDemandItemDto>> SearchDemandsAsync(int? academicYearId, int? programId, int? studentId, string? status, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default);

    Task<List<ConcessionDto>> ListConcessionsAsync(int? studentId, string? statusFilter, CancellationToken ct = default);
    Task<int> RequestConcessionAsync(ConcessionRequestCreate request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideConcessionAsync(int concessionId, ConcessionDecideRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<PaymentCreatedDto> CollectCounterPaymentAsync(CollectCounterPaymentRequest request, string? headerIdempotencyKey, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<OnlinePaymentInitiateResponse> InitiateOnlinePaymentAsync(OnlinePaymentInitiateRequest request, string? headerIdempotencyKey, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<WebhookProcessResultDto> ProcessWebhookAsync(string provider, string rawPayload, string? signatureHeader, Guid? correlationId, CancellationToken ct = default);

    Task<PaymentReceiptDto> GetReceiptAsync(long paymentId, int userId, string roleCode, CancellationToken ct = default);
    Task<PagedResult<PaymentRegisterItemDto>> SearchPaymentsAsync(int? studentId, string? mode, string? status, DateTime? fromDate, DateTime? toDate, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default);

    Task<List<LateFeeRuleDto>> ListLateFeeRulesAsync(int? academicYearId, CancellationToken ct = default);
    Task<int> UpsertLateFeeRuleAsync(LateFeeRuleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteLateFeeRuleAsync(int ruleId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> ApplyOverdueLateFeesAsync(int? academicYearId, DateTime? asOfDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<RefundDto>> ListRefundsAsync(int? studentId, string? statusFilter, CancellationToken ct = default);
    Task<int> SubmitRefundAsync(RefundSubmitRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideRefundAsync(int refundId, RefundDecideRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<DailyCollectionReportRow>> GetDailyCollectionReportAsync(DateTime? fromDate, DateTime? toDate, CancellationToken ct = default);
    Task<List<HeadWiseReportRow>> GetHeadWiseReportAsync(DateTime? fromDate, DateTime? toDate, CancellationToken ct = default);
    Task<List<DefaulterReportRow>> GetDefaultersReportAsync(int? academicYearId, bool overdueOnly, CancellationToken ct = default);
    Task<TallyExportResultDto> ExportTallyXmlAsync(TallyExportRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class FeesService : IFeesService
{
    private readonly IFeesRepository _repo;
    private readonly IMastersRepository _masters;
    private readonly IPaymentGateway _gateway;

    public FeesService(IFeesRepository repo, IMastersRepository masters, IPaymentGateway gateway)
    {
        _repo = repo;
        _masters = masters;
        _gateway = gateway;
    }

    public Task<PagedResult<FeeHeadDto>> ListFeeHeadsAsync(PagedRequest paging, CancellationToken ct = default) =>
        _masters.ListCatalogAsync(
            "FeeHeads",
            null,
            paging,
            r => new FeeHeadDto
            {
                FeeHeadId = r.GetInt32("FeeHeadId"),
                Code = r.GetString("Code"),
                Name = r.GetString("Name"),
                HeadType = r.GetString("HeadType"),
                Active = r.GetBoolean("active"),
                RowVersion = r.GetBytesOrNull("rowVersion")
            },
            ct);

    public Task<int> UpsertFeeHeadAsync(FeeHeadUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Code) || string.IsNullOrWhiteSpace(request.Name))
            throw DomainException.Validation("Fee head Code and Name are required.", "FEE_HEAD_INVALID");

        var payload = JsonSerializer.Serialize(new
        {
            code = request.Code.Trim().ToUpperInvariant(),
            name = request.Name.Trim(),
            headType = request.HeadType
        });

        return _masters.ExecuteCatalogWriteAsync(
            "FeeHeads",
            request.FeeHeadId.HasValue ? "Update" : "Create",
            request.FeeHeadId,
            payload,
            request.RowVersion,
            userId,
            actingUserName,
            correlationId,
            ct);
    }

    public Task<List<FeeStructureDto>> ListStructuresAsync(int? programId, int? academicYearId, CancellationToken ct = default) =>
        _repo.ListStructuresAsync(programId, academicYearId, ct);

    public Task<FeeStructureWithDetailsDto?> GetStructureDetailAsync(int feeStructureId, CancellationToken ct = default) =>
        _repo.GetStructureDetailAsync(feeStructureId, ct);

    public Task<int> UpsertStructureAsync(FeeStructureUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.ProgramId <= 0 || request.AcademicYearId <= 0 || string.IsNullOrWhiteSpace(request.Name))
            throw DomainException.Validation("Program, Academic Year, and Structure Name are required.", "FEE_STRUCTURE_INVALID");
        return _repo.UpsertStructureAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteStructureAsync(int feeStructureId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteStructureAsync(feeStructureId, userId, actingUserName, correlationId, ct);

    public Task<int> UpsertStructureDetailAsync(FeeStructureDetailUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.FeeStructureId <= 0 || request.FeeHeadId <= 0 || request.Amount < 0)
            throw DomainException.Validation("Valid Fee Structure, Fee Head, and non-negative Amount are required.", "FEE_DETAIL_INVALID");
        return _repo.UpsertStructureDetailAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteStructureDetailAsync(int feeStructureDetailId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteStructureDetailAsync(feeStructureDetailId, userId, actingUserName, correlationId, ct);

    public Task<int> GenerateDemandsAsync(GenerateFeeDemandsRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.AcademicYearId <= 0 || request.ProgramId <= 0 || request.Term == 0)
            throw DomainException.Validation("Academic Year, Program, and Term are required.", "DEMAND_GEN_INVALID");
        return _repo.GenerateDemandsAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<long> CreateManualDemandAsync(CreateManualFeeDemandRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.StudentId <= 0 || request.FeeHeadId <= 0 || request.AcademicYearId <= 0 || request.Amount <= 0 || request.Term is < 1 or > 12)
            throw DomainException.Validation("Student, Fee Head, Academic Year, Term (1-12), and positive Amount are required.", "MANUAL_DEMAND_INVALID");
        return _repo.CreateManualDemandAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<StudentDuesSummaryDto> GetStudentDuesAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default)
    {
        if (roleCode == "PAR" && !studentId.HasValue)
            throw DomainException.Validation("StudentId (ward) is required for Parent dues query.", "WARD_REQUIRED", "studentId");
        return _repo.GetStudentDuesAsync(studentId, userId, roleCode, ct);
    }

    public Task<PagedResult<StudentFeeDemandItemDto>> SearchDemandsAsync(
        int? academicYearId, int? programId, int? studentId, string? status, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.SearchDemandsAsync(academicYearId, programId, studentId, status, paging, userId, roleCode, ct);

    public Task<List<ConcessionDto>> ListConcessionsAsync(int? studentId, string? statusFilter, CancellationToken ct = default) =>
        _repo.ListConcessionsAsync(studentId, statusFilter, ct);

    public Task<int> RequestConcessionAsync(ConcessionRequestCreate request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.StudentId <= 0 || request.FeeHeadId <= 0 || request.AcademicYearId <= 0 || request.AmountOrPercent <= 0)
            throw DomainException.Validation("Student, Fee Head, Academic Year, and positive Concession Amount/Percent are required.", "CONCESSION_INVALID");
        if (request.IsPercent && request.AmountOrPercent > 100m)
            throw DomainException.Validation("Percentage concession cannot exceed 100%.", "CONCESSION_PCT_EXCEEDED");
        return _repo.RequestConcessionAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DecideConcessionAsync(int concessionId, ConcessionDecideRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DecideConcessionAsync(concessionId, request, userId, actingUserName, correlationId, ct);

    public async Task<PaymentCreatedDto> CollectCounterPaymentAsync(
        CollectCounterPaymentRequest request, string? headerIdempotencyKey, int userId, string roleCode,
        string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.StudentId <= 0 || request.Amount <= 0)
            throw DomainException.Validation("StudentId and positive Amount are required.", "PAYMENT_AMOUNT_INVALID");
        if (request.Allocations.Count == 0)
            throw DomainException.Validation("At least one fee demand allocation is required.", "ALLOCATIONS_REQUIRED", nameof(request.Allocations));
        if (Math.Round(request.Allocations.Sum(a => a.Amount), 2) != Math.Round(request.Amount, 2))
            throw DomainException.Validation("Allocated line total must equal payment total amount.", "ALLOCATION_MISMATCH");

        var idemKey = !string.IsNullOrWhiteSpace(headerIdempotencyKey) ? headerIdempotencyKey.Trim() : request.IdempotencyKey?.Trim();
        var scope = "POST:/api/v1/fees/payments/collect";

        if (!string.IsNullOrEmpty(idemKey))
        {
            var reqHash = ComputeSha256Hex(JsonSerializer.Serialize(new { request.StudentId, request.Amount, request.Mode, request.Allocations }));
            var begin = await _repo.BeginIdempotencyAsync(idemKey, scope, userId, reqHash, actingUserName, correlationId, ct);

            if (begin.Outcome == "PayloadMismatch")
                throw DomainException.Conflict("Idempotency-Key reused with a different payment payload.", "IDEMPOTENCY_PAYLOAD_MISMATCH");
            if (begin.Outcome == "InProgress")
                throw DomainException.Conflict("Payment request with this Idempotency-Key is currently executing.", "IDEMPOTENCY_IN_PROGRESS");
            if (begin.Outcome == "Replay" && !string.IsNullOrWhiteSpace(begin.ResponseBody))
            {
                var replayed = JsonSerializer.Deserialize<PaymentCreatedDto>(begin.ResponseBody);
                if (replayed is not null)
                    return replayed;
            }
        }

        try
        {
            var created = await _repo.InsertPaymentAsync(
                request.StudentId,
                null,
                request.Amount,
                request.Mode,
                null,
                null,
                idemKey,
                request.Allocations,
                userId,
                roleCode,
                actingUserName,
                correlationId,
                ct);

            if (!string.IsNullOrEmpty(idemKey))
                await _repo.CompleteIdempotencyAsync(idemKey, scope, "Completed", 201, JsonSerializer.Serialize(created), actingUserName, correlationId, ct);

            return created;
        }
        catch when (!string.IsNullOrEmpty(idemKey))
        {
            await _repo.CompleteIdempotencyAsync(idemKey!, scope, "Failed", 400, null, actingUserName, correlationId, ct);
            throw;
        }
    }

    public async Task<OnlinePaymentInitiateResponse> InitiateOnlinePaymentAsync(
        OnlinePaymentInitiateRequest request, string? headerIdempotencyKey, int userId, string roleCode,
        string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (!request.StudentId.HasValue && !request.ApplicationId.HasValue)
            throw DomainException.Validation("StudentId or ApplicationId must be provided.", "PAYER_REQUIRED");
        if (request.Amount <= 0)
            throw DomainException.Validation("Payment amount must be greater than zero.", "PAYMENT_AMOUNT_INVALID");
        if (request.StudentId.HasValue && request.Allocations.Count == 0)
            throw DomainException.Validation("At least one fee demand allocation is required for student payment.", "ALLOCATIONS_REQUIRED");
        if (request.StudentId.HasValue && Math.Round(request.Allocations.Sum(a => a.Amount), 2) != Math.Round(request.Amount, 2))
            throw DomainException.Validation("Allocated line total must equal online payment total.", "ALLOCATION_MISMATCH");

        var idemKey = !string.IsNullOrWhiteSpace(headerIdempotencyKey) ? headerIdempotencyKey.Trim() : request.IdempotencyKey?.Trim();
        var scope = "POST:/api/v1/fees/payments/online/initiate";

        if (!string.IsNullOrEmpty(idemKey))
        {
            var reqHash = ComputeSha256Hex(JsonSerializer.Serialize(new { request.StudentId, request.ApplicationId, request.Amount, request.Allocations }));
            var begin = await _repo.BeginIdempotencyAsync(idemKey, scope, userId, reqHash, actingUserName, correlationId, ct);

            if (begin.Outcome == "PayloadMismatch")
                throw DomainException.Conflict("Idempotency-Key reused with a different checkout payload.", "IDEMPOTENCY_PAYLOAD_MISMATCH");
            if (begin.Outcome == "InProgress")
                throw DomainException.Conflict("Checkout initialization with this Idempotency-Key is currently executing.", "IDEMPOTENCY_IN_PROGRESS");
            if (begin.Outcome == "Replay" && !string.IsNullOrWhiteSpace(begin.ResponseBody))
            {
                var replayed = JsonSerializer.Deserialize<OnlinePaymentInitiateResponse>(begin.ResponseBody);
                if (replayed is not null)
                    return replayed;
            }
        }

        try
        {
            var refType = request.StudentId.HasValue ? "StudentFee" : "AdmissionFee";
            var refId = request.StudentId ?? request.ApplicationId ?? 0;

            var pg = await _gateway.CreateOrderAsync(
                new PaymentInitiationRequest(
                    refType,
                    refId,
                    request.Amount,
                    "INR",
                    request.ReturnUrl,
                    request.CustomerName ?? actingUserName,
                    request.CustomerEmail,
                    request.CustomerPhone),
                ct);

            var created = await _repo.InsertPaymentAsync(
                request.StudentId,
                request.ApplicationId,
                request.Amount,
                "Online",
                pg.GatewayOrderId,
                null,
                idemKey,
                request.StudentId.HasValue ? request.Allocations : null,
                userId,
                roleCode,
                actingUserName,
                correlationId,
                ct);

            var response = new OnlinePaymentInitiateResponse
            {
                PaymentId = created.PaymentId,
                ReceiptNo = created.ReceiptNo,
                Status = created.Status,
                GatewayOrderId = pg.GatewayOrderId,
                CheckoutUrl = pg.CheckoutUrl,
                Provider = pg.ProviderName,
                TotalAmount = created.TotalAmount
            };

            if (!string.IsNullOrEmpty(idemKey))
                await _repo.CompleteIdempotencyAsync(idemKey, scope, "Completed", 201, JsonSerializer.Serialize(response), actingUserName, correlationId, ct);

            return response;
        }
        catch when (!string.IsNullOrEmpty(idemKey))
        {
            await _repo.CompleteIdempotencyAsync(idemKey!, scope, "Failed", 400, null, actingUserName, correlationId, ct);
            throw;
        }
    }

    public async Task<WebhookProcessResultDto> ProcessWebhookAsync(
        string provider, string rawPayload, string? signatureHeader, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(rawPayload))
            throw DomainException.Validation("Webhook payload cannot be empty.", "WEBHOOK_EMPTY");

        PaymentWebhookPayload parsed;
        try
        {
            parsed = JsonSerializer.Deserialize<PaymentWebhookPayload>(rawPayload, new JsonSerializerOptions { PropertyNameCaseInsensitive = true })
                     ?? throw DomainException.Validation("Invalid webhook JSON body.", "WEBHOOK_INVALID_JSON");
        }
        catch (JsonException)
        {
            throw DomainException.Validation("Malformed webhook JSON body.", "WEBHOOK_INVALID_JSON");
        }

        var eventKey = string.IsNullOrWhiteSpace(parsed.EventId)
            ? $"EVT_{ComputeSha256Hex(rawPayload)[..24]}"
            : parsed.EventId.Trim();

        var isValidSig = !string.IsNullOrWhiteSpace(signatureHeader) && _gateway.VerifyWebhookSignature(rawPayload, signatureHeader);

        var res = await _repo.ProcessWebhookAsync(
            string.IsNullOrWhiteSpace(provider) ? _gateway.ProviderName : provider.Trim(),
            eventKey,
            rawPayload,
            isValidSig,
            parsed.OrderId,
            parsed.TransactionId,
            string.IsNullOrWhiteSpace(parsed.CaptureStatus) ? "Captured" : parsed.CaptureStatus,
            "WebhookHandler",
            correlationId,
            ct);

        if (!isValidSig || string.Equals(res.Outcome, "InvalidSignature", StringComparison.OrdinalIgnoreCase))
            throw DomainException.Unauthorized("Invalid payment gateway webhook signature.", "INVALID_WEBHOOK_SIGNATURE");

        return res;
    }

    public async Task<PaymentReceiptDto> GetReceiptAsync(long paymentId, int userId, string roleCode, CancellationToken ct = default) =>
        await _repo.GetReceiptAsync(paymentId, userId, roleCode, ct)
        ?? throw DomainException.NotFound("Payment receipt not found.");

    public Task<PagedResult<PaymentRegisterItemDto>> SearchPaymentsAsync(
        int? studentId, string? mode, string? status, DateTime? fromDate, DateTime? toDate,
        PagedRequest paging, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.SearchPaymentsAsync(studentId, mode, status, fromDate, toDate, paging, userId, roleCode, ct);

    public Task<List<LateFeeRuleDto>> ListLateFeeRulesAsync(int? academicYearId, CancellationToken ct = default) =>
        _repo.ListLateFeeRulesAsync(academicYearId, ct);

    public Task<int> UpsertLateFeeRuleAsync(LateFeeRuleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.AcademicYearId <= 0 || request.RateValue <= 0)
            throw DomainException.Validation("Academic Year and positive Rate Value are required.", "LATE_FEE_INVALID");
        return _repo.UpsertLateFeeRuleAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteLateFeeRuleAsync(int ruleId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteLateFeeRuleAsync(ruleId, userId, actingUserName, correlationId, ct);

    public Task<int> ApplyOverdueLateFeesAsync(int? academicYearId, DateTime? asOfDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.ApplyOverdueLateFeesAsync(academicYearId, asOfDate, userId, actingUserName, correlationId, ct);

    public Task<List<RefundDto>> ListRefundsAsync(int? studentId, string? statusFilter, CancellationToken ct = default) =>
        _repo.ListRefundsAsync(studentId, statusFilter, ct);

    public Task<int> SubmitRefundAsync(RefundSubmitRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.PaymentId <= 0 || request.Amount <= 0 || string.IsNullOrWhiteSpace(request.Reason))
            throw DomainException.Validation("PaymentId, positive Amount, and Reason are required for refund.", "REFUND_INVALID");
        return _repo.SubmitRefundAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DecideRefundAsync(int refundId, RefundDecideRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DecideRefundAsync(refundId, request, userId, actingUserName, correlationId, ct);

    public Task<List<DailyCollectionReportRow>> GetDailyCollectionReportAsync(DateTime? fromDate, DateTime? toDate, CancellationToken ct = default) =>
        _repo.GetDailyCollectionReportAsync(fromDate, toDate, ct);

    public Task<List<HeadWiseReportRow>> GetHeadWiseReportAsync(DateTime? fromDate, DateTime? toDate, CancellationToken ct = default) =>
        _repo.GetHeadWiseReportAsync(fromDate, toDate, ct);

    public Task<List<DefaulterReportRow>> GetDefaultersReportAsync(int? academicYearId, bool overdueOnly, CancellationToken ct = default) =>
        _repo.GetDefaultersReportAsync(academicYearId, overdueOnly, ct);

    public async Task<TallyExportResultDto> ExportTallyXmlAsync(
        TallyExportRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.FromDate > request.ToDate)
            throw DomainException.Validation("FromDate cannot exceed ToDate.", "DATE_RANGE_INVALID");
        if (request.IsReExport && string.IsNullOrWhiteSpace(request.ReExportReason))
            throw DomainException.Validation("Re-export reason is required when IsReExport is enabled.", "REEXPORT_REASON_REQUIRED", nameof(request.ReExportReason));

        var payments = await _repo.SearchPaymentsAsync(
            null,
            null,
            "Success",
            request.FromDate,
            request.ToDate,
            new PagedRequest { Page = 1, PageSize = 100 },
            userId,
            roleCode,
            ct);

        var xml = BuildTallyXml(payments.Items, request.FromDate, request.ToDate);
        var hash = ComputeSha256Hex(xml);
        var fileName = $"CMS_Tally_{request.FromDate:yyyyMMdd}_{request.ToDate:yyyyMMdd}.xml";
        var total = payments.Items.Sum(p => p.TotalAmount);

        var batchId = await _repo.RecordTallyExportAsync(
            request,
            payments.Items.Count,
            total,
            hash,
            fileName,
            userId,
            actingUserName,
            correlationId,
            ct);

        return new TallyExportResultDto
        {
            ExportBatchId = batchId,
            RecordCount = payments.Items.Count,
            TotalAmount = total,
            PayloadHash = hash,
            FileName = fileName,
            XmlContent = xml
        };
    }

    private static string BuildTallyXml(IEnumerable<PaymentRegisterItemDto> items, DateTime fromDate, DateTime toDate)
    {
        var sb = new StringBuilder();
        sb.AppendLine("<?xml version=\"1.0\" encoding=\"UTF-8\"?>");
        sb.AppendLine("<ENVELOPE>");
        sb.AppendLine("  <HEADER><TALLYREQUEST>Import Data</TALLYREQUEST></HEADER>");
        sb.AppendLine("  <BODY>");
        sb.AppendLine($"    <IMPORTDATA><REQUESTDESC><REPORTNAME>Vouchers</REPORTNAME><STATICVARIABLES><SVFROMDATE>{fromDate:yyyyMMdd}</SVFROMDATE><SVTODATE>{toDate:yyyyMMdd}</SVTODATE></STATICVARIABLES></REQUESTDESC>");
        sb.AppendLine("      <REQUESTDATA>");
        foreach (var p in items)
        {
            var ledger = p.Mode == "Cash" ? "Cash-in-Hand" : "Bank Collection Account";
            sb.AppendLine("        <TALLYMESSAGE xmlns:UDF=\"TallyUDF\">");
            sb.AppendLine($"          <VOUCHER VCHTYPE=\"Receipt\" ACTION=\"Create\">");
            sb.AppendLine($"            <DATE>{p.PaymentDate:yyyyMMdd}</DATE>");
            sb.AppendLine($"            <VOUCHERNUMBER>{SecurityElement.Escape(p.ReceiptNo)}</VOUCHERNUMBER>");
            sb.AppendLine($"            <PARTYLEDGERNAME>{SecurityElement.Escape(p.PayerName)}</PARTYLEDGERNAME>");
            sb.AppendLine($"            <NARRATION>{SecurityElement.Escape($"CMS Fee Receipt {p.ReceiptNo} ({p.Mode})")}</NARRATION>");
            sb.AppendLine($"            <ALLLEDGERENTRIES.LIST><LEDGERNAME>{SecurityElement.Escape(ledger)}</LEDGERNAME><ISDEEMEDPOSITIVE>Yes</ISDEEMEDPOSITIVE><AMOUNT>-{p.TotalAmount:F2}</AMOUNT></ALLLEDGERENTRIES.LIST>");
            sb.AppendLine($"            <ALLLEDGERENTRIES.LIST><LEDGERNAME>Student Fee Receivable</LEDGERNAME><ISDEEMEDPOSITIVE>No</ISDEEMEDPOSITIVE><AMOUNT>{p.TotalAmount:F2}</AMOUNT></ALLLEDGERENTRIES.LIST>");
            sb.AppendLine("          </VOUCHER>");
            sb.AppendLine("        </TALLYMESSAGE>");
        }
        sb.AppendLine("      </REQUESTDATA>");
        sb.AppendLine("    </IMPORTDATA>");
        sb.AppendLine("  </BODY>");
        sb.AppendLine("</ENVELOPE>");
        return sb.ToString();
    }

    private static string ComputeSha256Hex(string input)
    {
        var bytes = SHA256.HashData(Encoding.UTF8.GetBytes(input));
        return Convert.ToHexString(bytes).ToLowerInvariant();
    }
}
