using System.Text;
using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Fees;
using CMS.Models.Core;
using CMS.Models.Fees;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/fees")]
[Authorize]
[RequiresModule("FEE")]
public sealed class FeesController : CmsApiControllerBase
{
    private readonly IFeesService _fees;

    public FeesController(IFeesService fees) => _fees = fees;

    [HttpGet("heads")]
    [Authorize(Roles = "SA,RG,MG,ACC")]
    public async Task<ActionResult<ApiResponse<PagedResult<FeeHeadDto>>>> ListHeads([FromQuery] PagedRequest paging, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<FeeHeadDto>>.Ok(await _fees.ListFeeHeadsAsync(paging, ct), "Fee heads loaded.", HttpContext.GetTraceId())));

    [HttpPost("heads")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertHead([FromBody] FeeHeadUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _fees.UpsertFeeHeadAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { feeHeadId = id }, "Fee head saved.", HttpContext.GetTraceId()));
        });

    [HttpGet("structures")]
    [Authorize(Roles = "SA,RG,MG,ACC")]
    public async Task<ActionResult<ApiResponse<List<FeeStructureDto>>>> ListStructures([FromQuery] int? programId, [FromQuery] int? academicYearId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<FeeStructureDto>>.Ok(await _fees.ListStructuresAsync(programId, academicYearId, ct), "Fee structures loaded.", HttpContext.GetTraceId())));

    [HttpGet("structures/{id:int}")]
    [Authorize(Roles = "SA,RG,MG,ACC")]
    public async Task<ActionResult<ApiResponse<FeeStructureWithDetailsDto?>>> GetStructure(int id, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<FeeStructureWithDetailsDto?>.Ok(await _fees.GetStructureDetailAsync(id, ct), "Fee structure detail loaded.", HttpContext.GetTraceId())));

    [HttpPost("structures")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertStructure([FromBody] FeeStructureUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _fees.UpsertStructureAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { feeStructureId = id }, "Fee structure saved.", HttpContext.GetTraceId()));
        });

    [HttpDelete("structures/{id:int}")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse>> DeleteStructure(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _fees.DeleteStructureAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Fee structure deleted.", HttpContext.GetTraceId()));
        });

    [HttpPost("structures/details")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertDetail([FromBody] FeeStructureDetailUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _fees.UpsertStructureDetailAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { feeStructureDetailId = id }, "Fee structure line saved.", HttpContext.GetTraceId()));
        });

    [HttpDelete("structures/details/{detailId:int}")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse>> DeleteDetail(int detailId, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _fees.DeleteStructureDetailAsync(detailId, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Fee structure line deleted.", HttpContext.GetTraceId()));
        });

    [HttpPost("demands/generate")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<object>>> GenerateDemands([FromBody] GenerateFeeDemandsRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var count = await _fees.GenerateDemandsAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { demandsCreated = count }, $"{count} fee demand(s) generated.", HttpContext.GetTraceId()));
        });

    [HttpPost("demands/manual")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<object>>> CreateManualDemand([FromBody] CreateManualFeeDemandRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var demandId = await _fees.CreateManualDemandAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/fees/demands", ApiResponse<object>.Ok(new { demandId }, $"Fee demand #{demandId} added.", HttpContext.GetTraceId()));
        });

    [HttpGet("demands")]
    [Authorize(Roles = "SA,RG,MG,ACC")]
    public async Task<ActionResult<ApiResponse<PagedResult<StudentFeeDemandItemDto>>>> SearchDemands(
        [FromQuery] int? academicYearId, [FromQuery] int? programId, [FromQuery] int? studentId, [FromQuery] string? status, [FromQuery] PagedRequest paging, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<StudentFeeDemandItemDto>>.Ok(
            await _fees.SearchDemandsAsync(academicYearId, programId, studentId, status, paging, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Fee demands loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("dues")]
    [Authorize(Roles = "SA,RG,MG,ACC,STU,PAR")]
    public async Task<ActionResult<ApiResponse<StudentDuesSummaryDto>>> GetStudentDues([FromQuery] int? studentId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<StudentDuesSummaryDto>.Ok(
            await _fees.GetStudentDuesAsync(studentId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Student fee dues loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("concessions")]
    [Authorize(Roles = "SA,RG,MG,ACC")]
    public async Task<ActionResult<ApiResponse<List<ConcessionDto>>>> ListConcessions([FromQuery] int? studentId, [FromQuery] string? status, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<ConcessionDto>>.Ok(await _fees.ListConcessionsAsync(studentId, status, ct), "Concessions loaded.", HttpContext.GetTraceId())));

    [HttpPost("concessions")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<object>>> RequestConcession([FromBody] ConcessionRequestCreate request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _fees.RequestConcessionAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/fees/concessions/{id}", ApiResponse<object>.Ok(new { concessionId = id }, "Concession request submitted.", HttpContext.GetTraceId()));
        });

    [HttpPatch("concessions/{id:int}/decision")]
    [Authorize(Roles = "SA,MG,RG")]
    public async Task<ActionResult<ApiResponse>> DecideConcession(int id, [FromBody] ConcessionDecideRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _fees.DecideConcessionAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok($"Concession {request.Decision.ToLowerInvariant()}.", HttpContext.GetTraceId()));
        });

    [HttpPost("payments/collect")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<PaymentCreatedDto>>> CollectCounterPayment([FromBody] CollectCounterPaymentRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var idemKey = Request.Headers["Idempotency-Key"].FirstOrDefault();
            var created = await _fees.CollectCounterPaymentAsync(request, idemKey, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/fees/payments/{created.PaymentId}/receipt", ApiResponse<PaymentCreatedDto>.Ok(created, $"Payment recorded. Receipt: {created.ReceiptNo}", HttpContext.GetTraceId()));
        });

    [HttpPost("payments/online/initiate")]
    [Authorize(Roles = "SA,ACC,STU,PAR")]
    public async Task<ActionResult<ApiResponse<OnlinePaymentInitiateResponse>>> InitiateOnlinePayment([FromBody] OnlinePaymentInitiateRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var idemKey = Request.Headers["Idempotency-Key"].FirstOrDefault();
            var res = await _fees.InitiateOnlinePaymentAsync(request, idemKey, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/fees/payments/{res.PaymentId}/receipt", ApiResponse<OnlinePaymentInitiateResponse>.Ok(res, "Online payment order initialized.", HttpContext.GetTraceId()));
        });

    [HttpPost("payments/webhook/{provider?}")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<WebhookProcessResultDto>>> Webhook(string? provider, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            using var reader = new StreamReader(Request.Body, Encoding.UTF8);
            var rawBody = await reader.ReadToEndAsync(ct);
            var sigHeader = Request.Headers["X-Webhook-Signature"].FirstOrDefault()
                            ?? Request.Headers["X-Razorpay-Signature"].FirstOrDefault();

            var res = await _fees.ProcessWebhookAsync(provider ?? "FakeSandbox", rawBody, sigHeader, HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<WebhookProcessResultDto>.Ok(res, $"Webhook {res.Outcome}.", HttpContext.GetTraceId()));
        });

    [HttpGet("payments")]
    [Authorize(Roles = "SA,MG,ACC,STU,PAR")]
    public async Task<ActionResult<ApiResponse<PagedResult<PaymentRegisterItemDto>>>> SearchPayments(
        [FromQuery] int? studentId, [FromQuery] string? mode, [FromQuery] string? status,
        [FromQuery] DateTime? fromDate, [FromQuery] DateTime? toDate, [FromQuery] PagedRequest paging, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<PaymentRegisterItemDto>>.Ok(
            await _fees.SearchPaymentsAsync(studentId, mode, status, fromDate, toDate, paging, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Payments loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("payments/{id:long}/receipt")]
    [Authorize(Roles = "SA,MG,ACC,STU,PAR")]
    public async Task<ActionResult<ApiResponse<PaymentReceiptDto>>> GetReceipt(long id, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<PaymentReceiptDto>.Ok(
            await _fees.GetReceiptAsync(id, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Payment receipt loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("late-fee-rules")]
    [Authorize(Roles = "SA,MG,ACC")]
    public async Task<ActionResult<ApiResponse<List<LateFeeRuleDto>>>> ListLateFeeRules([FromQuery] int? academicYearId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<LateFeeRuleDto>>.Ok(await _fees.ListLateFeeRulesAsync(academicYearId, ct), "Late fee rules loaded.", HttpContext.GetTraceId())));

    [HttpPost("late-fee-rules")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertLateFeeRule([FromBody] LateFeeRuleUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _fees.UpsertLateFeeRuleAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { lateFeeRuleId = id }, "Late fee rule saved.", HttpContext.GetTraceId()));
        });

    [HttpPost("late-fee-rules/apply")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<object>>> ApplyLateFees([FromQuery] int? academicYearId, [FromQuery] DateTime? asOfDate, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var count = await _fees.ApplyOverdueLateFeesAsync(academicYearId, asOfDate, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { demandsUpdated = count }, $"Late fees applied to {count} overdue demand(s).", HttpContext.GetTraceId()));
        });

    [HttpGet("refunds")]
    [Authorize(Roles = "SA,MG,ACC")]
    public async Task<ActionResult<ApiResponse<List<RefundDto>>>> ListRefunds([FromQuery] int? studentId, [FromQuery] string? status, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<RefundDto>>.Ok(await _fees.ListRefundsAsync(studentId, status, ct), "Refunds loaded.", HttpContext.GetTraceId())));

    [HttpPost("refunds")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<object>>> SubmitRefund([FromBody] RefundSubmitRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _fees.SubmitRefundAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/fees/refunds/{id}", ApiResponse<object>.Ok(new { refundId = id }, "Refund request submitted.", HttpContext.GetTraceId()));
        });

    [HttpPatch("refunds/{id:int}/decision")]
    [Authorize(Roles = "SA,MG,ACC")]
    public async Task<ActionResult<ApiResponse>> DecideRefund(int id, [FromBody] RefundDecideRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _fees.DecideRefundAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok($"Refund marked {request.Decision}.", HttpContext.GetTraceId()));
        });

    [HttpGet("reports/daily-collection")]
    [Authorize(Roles = "SA,MG,ACC")]
    public async Task<ActionResult<ApiResponse<List<DailyCollectionReportRow>>>> DailyCollection([FromQuery] DateTime? fromDate, [FromQuery] DateTime? toDate, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<DailyCollectionReportRow>>.Ok(await _fees.GetDailyCollectionReportAsync(fromDate, toDate, ct), "Daily collection report loaded.", HttpContext.GetTraceId())));

    [HttpGet("reports/head-wise")]
    [Authorize(Roles = "SA,MG,ACC")]
    public async Task<ActionResult<ApiResponse<List<HeadWiseReportRow>>>> HeadWise([FromQuery] DateTime? fromDate, [FromQuery] DateTime? toDate, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<HeadWiseReportRow>>.Ok(await _fees.GetHeadWiseReportAsync(fromDate, toDate, ct), "Head-wise report loaded.", HttpContext.GetTraceId())));

    [HttpGet("reports/defaulters")]
    [Authorize(Roles = "SA,MG,ACC,EXC")]
    public async Task<ActionResult<ApiResponse<List<DefaulterReportRow>>>> Defaulters([FromQuery] int? academicYearId, [FromQuery] bool overdueOnly = true, CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<List<DefaulterReportRow>>.Ok(await _fees.GetDefaultersReportAsync(academicYearId, overdueOnly, ct), "Defaulters loaded.", HttpContext.GetTraceId())));

    [HttpPost("export/tally")]
    [Authorize(Roles = "SA,ACC")]
    public async Task<ActionResult<ApiResponse<TallyExportResultDto>>> ExportTally([FromBody] TallyExportRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var result = await _fees.ExportTallyXmlAsync(request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<TallyExportResultDto>.Ok(result, $"Tally export batch #{result.ExportBatchId} generated.", HttpContext.GetTraceId()));
        });
}
