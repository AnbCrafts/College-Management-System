using System.Data;
using System.Text.Json;
using CMS.DataAccess.Core;
using CMS.Models.Core;
using CMS.Models.Fees;

namespace CMS.DataAccess.Repositories;

public interface IFeesRepository
{
    Task<List<FeeStructureDto>> ListStructuresAsync(int? programId, int? academicYearId, CancellationToken ct = default);
    Task<FeeStructureWithDetailsDto?> GetStructureDetailAsync(int feeStructureId, CancellationToken ct = default);
    Task<int> UpsertStructureAsync(FeeStructureUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteStructureAsync(int feeStructureId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> UpsertStructureDetailAsync(FeeStructureDetailUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteStructureDetailAsync(int feeStructureDetailId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<int> GenerateDemandsAsync(GenerateFeeDemandsRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<long> CreateManualDemandAsync(CreateManualFeeDemandRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        Task.FromResult(0L);
    Task<StudentDuesSummaryDto> GetStudentDuesAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<PagedResult<StudentFeeDemandItemDto>> SearchDemandsAsync(int? academicYearId, int? programId, int? studentId, string? status, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default);

    Task<List<ConcessionDto>> ListConcessionsAsync(int? studentId, string? statusFilter, CancellationToken ct = default);
    Task<int> RequestConcessionAsync(ConcessionRequestCreate request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideConcessionAsync(int concessionId, ConcessionDecideRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<IdempotencyBeginResult> BeginIdempotencyAsync(string idempotencyKey, string scope, int? userId, string requestHash, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task CompleteIdempotencyAsync(string idempotencyKey, string scope, string status, short statusCode, string? responseBody, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<PaymentCreatedDto> InsertPaymentAsync(
        int? studentId, int? applicationId, decimal amount, string mode,
        string? gatewayOrderId, string? gatewayTxnId, string? idempotencyKey,
        IEnumerable<PaymentAllocationItem>? allocations, int? userId, string roleCode,
        string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<WebhookProcessResultDto> ProcessWebhookAsync(
        string provider, string eventKey, string rawPayload, bool signatureValid,
        string? gatewayOrderId, string? gatewayTxnId, string captureStatus,
        string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<PaymentReceiptDto?> GetReceiptAsync(long paymentId, int userId, string roleCode, CancellationToken ct = default);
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
    Task<int> RecordTallyExportAsync(TallyExportRequest request, int recordCount, decimal totalAmount, string payloadHash, string filePath, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class FeesRepository : IFeesRepository
{
    private readonly SqlHelper _sql;

    public FeesRepository(SqlHelper sql) => _sql = sql;

    public async Task<List<FeeStructureDto>> ListStructuresAsync(int? programId, int? academicYearId, CancellationToken ct = default)
    {
        var list = new List<FeeStructureDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeStructureManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, programId),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new FeeStructureDto
                    {
                        FeeStructureId = r.GetInt32("FeeStructureId"),
                        ProgramId = r.GetInt32("ProgramId"),
                        ProgramCode = r.GetString("ProgramCode"),
                        ProgramName = r.GetString("ProgramName"),
                        AcademicYearId = r.GetInt32("AcademicYearId"),
                        AcademicYearName = r.GetString("AcademicYearName"),
                        YearNo = r.GetByte("YearNo"),
                        Category = r.GetString("Category"),
                        Name = r.GetString("Name"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<FeeStructureWithDetailsDto?> GetStructureDetailAsync(int feeStructureId, CancellationToken ct = default)
    {
        FeeStructureWithDetailsDto? dto = null;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeStructureManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetDetail"),
                SqlHelper.Param("@FeeStructureId", SqlDbType.Int, feeStructureId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto = new FeeStructureWithDetailsDto
                    {
                        Header = new FeeStructureDto
                        {
                            FeeStructureId = r.GetInt32("FeeStructureId"),
                            ProgramId = r.GetInt32("ProgramId"),
                            AcademicYearId = r.GetInt32("AcademicYearId"),
                            YearNo = r.GetByte("YearNo"),
                            Category = r.GetString("Category"),
                            Name = r.GetString("Name"),
                            RowVersion = r.GetBytesOrNull("rowVersion")
                        }
                    };
                }
                if (dto is not null && await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.Details.Add(new FeeStructureDetailLineDto
                        {
                            FeeStructureDetailId = r.GetInt32("FeeStructureDetailId"),
                            FeeStructureId = r.GetInt32("FeeStructureId"),
                            FeeHeadId = r.GetInt32("FeeHeadId"),
                            FeeHeadCode = r.GetString("FeeHeadCode"),
                            FeeHeadName = r.GetString("FeeHeadName"),
                            Term = r.GetByte("Term"),
                            Amount = r.GetDecimal("Amount"),
                            DueDate = r.GetDateTime("DueDate"),
                            RowVersion = r.GetBytesOrNull("rowVersion")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public async Task<int> UpsertStructureAsync(FeeStructureUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@FeeStructureId", SqlDbType.Int, request.FeeStructureId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeStructureManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertStructure"),
                outId,
                SqlHelper.Param("@ProgramId", SqlDbType.Int, request.ProgramId),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, request.AcademicYearId),
                SqlHelper.Param("@YearNo", SqlDbType.TinyInt, request.YearNo),
                SqlHelper.Param("@Category", SqlDbType.NVarChar, request.Category),
                SqlHelper.Param("@Name", SqlDbType.NVarChar, request.Name),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DeleteStructureAsync(int feeStructureId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeStructureManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteStructure"),
                SqlHelper.Param("@FeeStructureId", SqlDbType.Int, feeStructureId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<int> UpsertStructureDetailAsync(FeeStructureDetailUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outDetailId = SqlHelper.InOutParam("@FeeStructureDetailId", SqlDbType.Int, request.FeeStructureDetailId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeStructureManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertDetail"),
                SqlHelper.Param("@FeeStructureId", SqlDbType.Int, request.FeeStructureId),
                outDetailId,
                SqlHelper.Param("@FeeHeadId", SqlDbType.Int, request.FeeHeadId),
                SqlHelper.Param("@Term", SqlDbType.TinyInt, request.Term),
                SqlHelper.Param("@Amount", SqlDbType.Decimal, request.Amount),
                SqlHelper.Param("@DueDate", SqlDbType.Date, request.DueDate.Date),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outDetailId.Value ?? 0);
    }

    public Task DeleteStructureDetailAsync(int feeStructureDetailId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeStructureManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteDetail"),
                SqlHelper.Param("@FeeStructureDetailId", SqlDbType.Int, feeStructureDetailId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<int> GenerateDemandsAsync(GenerateFeeDemandsRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outCount = SqlHelper.OutputParam("@DemandsCreated", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeDemandGenerate,
            [
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, request.AcademicYearId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, request.ProgramId),
                SqlHelper.Param("@Term", SqlDbType.TinyInt, request.Term),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outCount
            ],
            ct);
        return outCount.Value is null or DBNull ? 0 : (int)outCount.Value;
    }

    public async Task<long> CreateManualDemandAsync(CreateManualFeeDemandRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outDemandId = SqlHelper.OutputParam("@DemandId", SqlDbType.BigInt);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeDemandCreateManual,
            [
                SqlHelper.Param("@StudentId", SqlDbType.Int, request.StudentId),
                SqlHelper.Param("@FeeHeadId", SqlDbType.Int, request.FeeHeadId),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, request.AcademicYearId),
                SqlHelper.Param("@Term", SqlDbType.TinyInt, request.Term),
                SqlHelper.Param("@Amount", SqlDbType.Decimal, request.Amount),
                SqlHelper.Param("@DueDate", SqlDbType.Date, request.DueDate.Date),
                SqlHelper.Param("@SourceType", SqlDbType.VarChar, request.SourceType),
                SqlHelper.Param("@Remarks", SqlDbType.NVarChar, request.Remarks),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outDemandId
            ],
            ct);
        return outDemandId.Value is null or DBNull ? 0L : (long)outDemandId.Value;
    }

    public async Task<StudentDuesSummaryDto> GetStudentDuesAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default)
    {
        var dto = new StudentDuesSummaryDto();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeDemandAndDuesQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetStudentDues"),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto.Totals = new StudentDuesTotalsDto
                    {
                        TotalGross = r.GetDecimal("TotalGross"),
                        TotalConcession = r.GetDecimal("TotalConcession"),
                        TotalLateFee = r.GetDecimal("TotalLateFee"),
                        TotalPaid = r.GetDecimal("TotalPaid"),
                        TotalBalanceDue = r.GetDecimal("TotalBalanceDue")
                    };
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.Items.Add(new StudentFeeDemandItemDto
                        {
                            DemandId = r.GetInt64("DemandId"),
                            AcademicYearId = r.GetInt32("AcademicYearId"),
                            AcademicYearName = r.GetStringOrNull("AcademicYearName"),
                            Term = r.GetByte("Term"),
                            FeeHeadCode = r.GetString("FeeHeadCode"),
                            FeeHeadName = r.GetString("FeeHeadName"),
                            SourceType = r.GetString("SourceType"),
                            Amount = r.GetDecimal("Amount"),
                            ConcessionAmount = r.GetDecimal("ConcessionAmount"),
                            LateFee = r.GetDecimal("LateFee"),
                            PaidAmount = r.GetDecimal("PaidAmount"),
                            BalanceDue = r.GetDecimal("BalanceDue"),
                            DueDate = r.GetDateTime("DueDate"),
                            Status = r.GetString("Status"),
                            RowVersion = r.GetBytesOrNull("rowVersion")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public async Task<PagedResult<StudentFeeDemandItemDto>> SearchDemandsAsync(
        int? academicYearId, int? programId, int? studentId, string? status, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<StudentFeeDemandItemDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeDemandAndDuesQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "SearchDemands"),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, programId),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@Status", SqlDbType.VarChar, status),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@PageNo", SqlDbType.Int, paging.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, paging.PageSize),
                total
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new StudentFeeDemandItemDto
                    {
                        DemandId = r.GetInt64("DemandId"),
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetStringOrNull("EnrolmentNo"),
                        StudentName = r.GetStringOrNull("StudentName"),
                        ProgramCode = r.GetStringOrNull("ProgramCode"),
                        AcademicYearId = r.GetInt32("AcademicYearId"),
                        Term = r.GetByte("Term"),
                        FeeHeadCode = r.GetString("FeeHeadCode"),
                        FeeHeadName = r.GetString("FeeHeadName"),
                        SourceType = r.GetString("SourceType"),
                        Amount = r.GetDecimal("Amount"),
                        ConcessionAmount = r.GetDecimal("ConcessionAmount"),
                        LateFee = r.GetDecimal("LateFee"),
                        PaidAmount = r.GetDecimal("PaidAmount"),
                        BalanceDue = r.GetDecimal("BalanceDue"),
                        DueDate = r.GetDateTime("DueDate"),
                        Status = r.GetString("Status"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);

        return new PagedResult<StudentFeeDemandItemDto>
        {
            Items = list,
            Page = paging.Page,
            PageSize = paging.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<List<ConcessionDto>> ListConcessionsAsync(int? studentId, string? statusFilter, CancellationToken ct = default)
    {
        var list = new List<ConcessionDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeConcessionManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@StatusFilter", SqlDbType.VarChar, statusFilter)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new ConcessionDto
                    {
                        ConcessionId = r.GetInt32("ConcessionId"),
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        StudentName = r.GetString("StudentName"),
                        FeeHeadId = r.GetInt32("FeeHeadId"),
                        FeeHeadCode = r.GetString("FeeHeadCode"),
                        FeeHeadName = r.GetString("FeeHeadName"),
                        AcademicYearId = r.GetInt32("AcademicYearId"),
                        Type = r.GetString("Type"),
                        AmountOrPercent = r.GetDecimal("AmountOrPercent"),
                        IsPercent = r.GetBoolean("IsPercent"),
                        Reason = r.GetStringOrNull("Reason"),
                        Status = r.GetString("Status"),
                        ApprovedBy = r.GetInt32OrNull("ApprovedBy"),
                        DecisionOn = r.GetDateTimeOrNull("DecisionOn"),
                        Remarks = r.GetStringOrNull("Remarks")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> RequestConcessionAsync(ConcessionRequestCreate request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@ConcessionId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeConcessionManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Request"),
                outId,
                SqlHelper.Param("@StudentId", SqlDbType.Int, request.StudentId),
                SqlHelper.Param("@FeeHeadId", SqlDbType.Int, request.FeeHeadId),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, request.AcademicYearId),
                SqlHelper.Param("@Type", SqlDbType.VarChar, request.Type),
                SqlHelper.Param("@AmountOrPercent", SqlDbType.Decimal, request.AmountOrPercent),
                SqlHelper.Param("@IsPercent", SqlDbType.Bit, request.IsPercent),
                SqlHelper.Param("@Reason", SqlDbType.NVarChar, request.Reason),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DecideConcessionAsync(int concessionId, ConcessionDecideRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeConcessionManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Decide"),
                SqlHelper.Param("@ConcessionId", SqlDbType.Int, concessionId),
                SqlHelper.Param("@Decision", SqlDbType.VarChar, request.Decision),
                SqlHelper.Param("@Remarks", SqlDbType.NVarChar, request.Remarks),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<IdempotencyBeginResult> BeginIdempotencyAsync(
        string idempotencyKey, string scope, int? userId, string requestHash, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var result = new IdempotencyBeginResult();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.SysIdempotencyKeyCheckAndSave,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Begin"),
                SqlHelper.Param("@IdempotencyKey", SqlDbType.NVarChar, idempotencyKey),
                SqlHelper.Param("@Scope", SqlDbType.VarChar, scope),
                SqlHelper.Param("@RequestUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestHash", SqlDbType.Char, requestHash),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    result = new IdempotencyBeginResult
                    {
                        Outcome = r.GetString("Outcome"),
                        ResponseStatusCode = r.GetInt16OrNull("ResponseStatusCode"),
                        ResponseBody = r.GetStringOrNull("ResponseBody")
                    };
                }
            },
            ct);
        return result;
    }

    public Task CompleteIdempotencyAsync(
        string idempotencyKey, string scope, string status, short statusCode, string? responseBody,
        string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.SysIdempotencyKeyCheckAndSave,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Complete"),
                SqlHelper.Param("@IdempotencyKey", SqlDbType.NVarChar, idempotencyKey),
                SqlHelper.Param("@Scope", SqlDbType.VarChar, scope),
                SqlHelper.Param("@RequestHash", SqlDbType.Char, new string('0', 64)),
                SqlHelper.Param("@Status", SqlDbType.VarChar, status),
                SqlHelper.Param("@ResponseStatusCode", SqlDbType.SmallInt, statusCode),
                SqlHelper.Param("@ResponseBody", SqlDbType.NVarChar, responseBody),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<PaymentCreatedDto> InsertPaymentAsync(
        int? studentId, int? applicationId, decimal amount, string mode,
        string? gatewayOrderId, string? gatewayTxnId, string? idempotencyKey,
        IEnumerable<PaymentAllocationItem>? allocations, int? userId, string roleCode,
        string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var allocJson = allocations is null
            ? null
            : JsonSerializer.Serialize(allocations.Select(a => new { demandId = a.DemandId, amount = a.Amount }));

        var outPayId = SqlHelper.OutputParam("@PaymentId", SqlDbType.BigInt);
        var outReceipt = SqlHelper.OutputParam("@ReceiptNo", SqlDbType.NVarChar, size: 30);
        PaymentCreatedDto? created = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeePaymentInsert,
            [
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@ApplicationId", SqlDbType.Int, applicationId),
                SqlHelper.Param("@Amount", SqlDbType.Decimal, amount),
                SqlHelper.Param("@Mode", SqlDbType.VarChar, mode),
                SqlHelper.Param("@GatewayOrderId", SqlDbType.NVarChar, gatewayOrderId),
                SqlHelper.Param("@GatewayTxnId", SqlDbType.NVarChar, gatewayTxnId),
                SqlHelper.Param("@IdempotencyKey", SqlDbType.NVarChar, idempotencyKey),
                SqlHelper.Param("@AllocationsJson", SqlDbType.NVarChar, allocJson),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outPayId,
                outReceipt
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    created = new PaymentCreatedDto
                    {
                        PaymentId = r.GetInt64("PaymentId"),
                        ReceiptNo = r.GetString("ReceiptNo"),
                        Status = r.GetString("Status"),
                        GatewayOrderId = r.GetStringOrNull("GatewayOrderId"),
                        TotalAmount = r.GetDecimal("TotalAmount")
                    };
                }
            },
            ct);

        return created ?? new PaymentCreatedDto
        {
            PaymentId = outPayId.Value is null or DBNull ? 0 : (long)outPayId.Value,
            ReceiptNo = outReceipt.Value?.ToString() ?? string.Empty,
            Status = mode == "Online" ? "Pending" : "Success",
            GatewayOrderId = gatewayOrderId,
            TotalAmount = amount
        };
    }

    public async Task<WebhookProcessResultDto> ProcessWebhookAsync(
        string provider, string eventKey, string rawPayload, bool signatureValid,
        string? gatewayOrderId, string? gatewayTxnId, string captureStatus,
        string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var result = new WebhookProcessResultDto();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeWebhookProcess,
            [
                SqlHelper.Param("@Provider", SqlDbType.VarChar, provider),
                SqlHelper.Param("@EventKey", SqlDbType.NVarChar, eventKey),
                SqlHelper.Param("@Payload", SqlDbType.NVarChar, rawPayload),
                SqlHelper.Param("@SignatureValid", SqlDbType.Bit, signatureValid),
                SqlHelper.Param("@GatewayOrderId", SqlDbType.NVarChar, gatewayOrderId),
                SqlHelper.Param("@GatewayTxnId", SqlDbType.NVarChar, gatewayTxnId),
                SqlHelper.Param("@CaptureStatus", SqlDbType.VarChar, captureStatus),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    result = new WebhookProcessResultDto
                    {
                        EventId = r.GetInt64("EventId"),
                        Outcome = r.GetString("Outcome"),
                        PaymentId = r.GetInt64OrNull("PaymentId"),
                        ReceiptNo = r.HasColumn("ReceiptNo") ? r.GetStringOrNull("ReceiptNo") : null
                    };
                }
            },
            ct);
        return result;
    }

    public async Task<PaymentReceiptDto?> GetReceiptAsync(long paymentId, int userId, string roleCode, CancellationToken ct = default)
    {
        PaymentReceiptDto? dto = null;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeePaymentQueryAndReceipt,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetReceipt"),
                SqlHelper.Param("@PaymentId", SqlDbType.BigInt, paymentId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto = new PaymentReceiptDto
                    {
                        PaymentId = r.GetInt64("PaymentId"),
                        ReceiptNo = r.GetString("ReceiptNo"),
                        Mode = r.GetString("Mode"),
                        TotalAmount = r.GetDecimal("TotalAmount"),
                        PaymentDate = r.GetDateTime("PaymentDate"),
                        GatewayOrderId = r.GetStringOrNull("GatewayOrderId"),
                        GatewayTxnId = r.GetStringOrNull("GatewayTxnId"),
                        Status = r.GetString("Status"),
                        StudentId = r.GetInt32OrNull("StudentId"),
                        EnrolmentNo = r.GetStringOrNull("EnrolmentNo"),
                        StudentName = r.GetStringOrNull("StudentName"),
                        ProgramCode = r.GetStringOrNull("ProgramCode"),
                        ProgramName = r.GetStringOrNull("ProgramName"),
                        ApplicationNo = r.GetStringOrNull("ApplicationNo")
                    };
                }
                if (dto is not null && await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.Lines.Add(new PaymentReceiptLineDto
                        {
                            PaymentDetailId = r.GetInt64("PaymentDetailId"),
                            DemandId = r.GetInt64("DemandId"),
                            FeeHeadCode = r.GetString("FeeHeadCode"),
                            FeeHeadName = r.GetString("FeeHeadName"),
                            Term = r.GetByte("Term"),
                            Amount = r.GetDecimal("Amount")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public async Task<PagedResult<PaymentRegisterItemDto>> SearchPaymentsAsync(
        int? studentId, string? mode, string? status, DateTime? fromDate, DateTime? toDate,
        PagedRequest paging, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<PaymentRegisterItemDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeePaymentQueryAndReceipt,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "SearchPayments"),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@Mode", SqlDbType.VarChar, mode),
                SqlHelper.Param("@Status", SqlDbType.VarChar, status),
                SqlHelper.Param("@FromDate", SqlDbType.Date, fromDate?.Date),
                SqlHelper.Param("@ToDate", SqlDbType.Date, toDate?.Date),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@PageNo", SqlDbType.Int, paging.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, paging.PageSize),
                total
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new PaymentRegisterItemDto
                    {
                        PaymentId = r.GetInt64("PaymentId"),
                        ReceiptNo = r.GetString("ReceiptNo"),
                        StudentId = r.GetInt32OrNull("StudentId"),
                        EnrolmentNo = r.GetStringOrNull("EnrolmentNo"),
                        PayerName = r.GetStringOrNull("PayerName") ?? "-",
                        ApplicationId = r.GetInt32OrNull("ApplicationId"),
                        Mode = r.GetString("Mode"),
                        TotalAmount = r.GetDecimal("TotalAmount"),
                        PaymentDate = r.GetDateTime("PaymentDate"),
                        GatewayOrderId = r.GetStringOrNull("GatewayOrderId"),
                        GatewayTxnId = r.GetStringOrNull("GatewayTxnId"),
                        Status = r.GetString("Status")
                    });
                }
            },
            ct);

        return new PagedResult<PaymentRegisterItemDto>
        {
            Items = list,
            Page = paging.Page,
            PageSize = paging.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<List<LateFeeRuleDto>> ListLateFeeRulesAsync(int? academicYearId, CancellationToken ct = default)
    {
        var list = new List<LateFeeRuleDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeLateFeeManageAndApply,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListRules"),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new LateFeeRuleDto
                    {
                        LateFeeRuleId = r.GetInt32("LateFeeRuleId"),
                        AcademicYearId = r.GetInt32("AcademicYearId"),
                        ProgramId = r.GetInt32OrNull("ProgramId"),
                        FeeHeadId = r.GetInt32OrNull("FeeHeadId"),
                        GraceDays = r.GetByte("GraceDays"),
                        CalculationType = r.GetString("CalculationType"),
                        RateValue = r.GetDecimal("RateValue"),
                        MaxCapAmount = r.GetDecimalOrNull("MaxCapAmount"),
                        IsActive = r.GetBoolean("IsActive"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertLateFeeRuleAsync(LateFeeRuleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@LateFeeRuleId", SqlDbType.Int, request.LateFeeRuleId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeLateFeeManageAndApply,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertRule"),
                outId,
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, request.AcademicYearId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, request.ProgramId),
                SqlHelper.Param("@FeeHeadId", SqlDbType.Int, request.FeeHeadId),
                SqlHelper.Param("@GraceDays", SqlDbType.TinyInt, request.GraceDays),
                SqlHelper.Param("@CalculationType", SqlDbType.VarChar, request.CalculationType),
                SqlHelper.Param("@RateValue", SqlDbType.Decimal, request.RateValue),
                SqlHelper.Param("@MaxCapAmount", SqlDbType.Decimal, request.MaxCapAmount),
                SqlHelper.Param("@IsActive", SqlDbType.Bit, request.IsActive),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DeleteLateFeeRuleAsync(int ruleId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeLateFeeManageAndApply,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteRule"),
                SqlHelper.Param("@LateFeeRuleId", SqlDbType.Int, ruleId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<int> ApplyOverdueLateFeesAsync(int? academicYearId, DateTime? asOfDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var updated = 0;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeLateFeeManageAndApply,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ApplyOverdue"),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@AsOfDate", SqlDbType.Date, asOfDate?.Date),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                    updated = r.GetInt32("DemandsUpdated");
            },
            ct);
        return updated;
    }

    public async Task<List<RefundDto>> ListRefundsAsync(int? studentId, string? statusFilter, CancellationToken ct = default)
    {
        var list = new List<RefundDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeRefundManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@StatusFilter", SqlDbType.VarChar, statusFilter)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new RefundDto
                    {
                        RefundId = r.GetInt32("RefundId"),
                        PaymentId = r.GetInt64("PaymentId"),
                        ReceiptNo = r.GetString("ReceiptNo"),
                        StudentId = r.GetInt32OrNull("StudentId"),
                        EnrolmentNo = r.GetStringOrNull("EnrolmentNo"),
                        StudentName = r.GetStringOrNull("StudentName"),
                        Amount = r.GetDecimal("Amount"),
                        Reason = r.GetStringOrNull("Reason"),
                        Status = r.GetString("Status"),
                        ApprovedBy = r.GetInt32OrNull("ApprovedBy"),
                        RefundedOn = r.GetDateTimeOrNull("RefundedOn"),
                        GatewayRefundId = r.GetStringOrNull("GatewayRefundId"),
                        CreatedAt = r.GetDateTime("createdAt")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> SubmitRefundAsync(RefundSubmitRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@RefundId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeRefundManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Submit"),
                outId,
                SqlHelper.Param("@PaymentId", SqlDbType.BigInt, request.PaymentId),
                SqlHelper.Param("@Amount", SqlDbType.Decimal, request.Amount),
                SqlHelper.Param("@Reason", SqlDbType.NVarChar, request.Reason),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DecideRefundAsync(int refundId, RefundDecideRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.FeeRefundManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Decide"),
                SqlHelper.Param("@RefundId", SqlDbType.Int, refundId),
                SqlHelper.Param("@Decision", SqlDbType.VarChar, request.Decision),
                SqlHelper.Param("@GatewayRefundId", SqlDbType.NVarChar, request.GatewayRefundId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<DailyCollectionReportRow>> GetDailyCollectionReportAsync(DateTime? fromDate, DateTime? toDate, CancellationToken ct = default)
    {
        var list = new List<DailyCollectionReportRow>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeReportsAndTallyExport,
            [
                SqlHelper.Param("@ReportType", SqlDbType.VarChar, "DailyCollection"),
                SqlHelper.Param("@FromDate", SqlDbType.Date, fromDate?.Date),
                SqlHelper.Param("@ToDate", SqlDbType.Date, toDate?.Date)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new DailyCollectionReportRow
                    {
                        CollectionDate = r.GetDateTime("CollectionDate"),
                        Mode = r.GetString("Mode"),
                        ReceiptCount = r.GetInt32("ReceiptCount"),
                        TotalCollected = r.GetDecimal("TotalCollected")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<HeadWiseReportRow>> GetHeadWiseReportAsync(DateTime? fromDate, DateTime? toDate, CancellationToken ct = default)
    {
        var list = new List<HeadWiseReportRow>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeReportsAndTallyExport,
            [
                SqlHelper.Param("@ReportType", SqlDbType.VarChar, "HeadWise"),
                SqlHelper.Param("@FromDate", SqlDbType.Date, fromDate?.Date),
                SqlHelper.Param("@ToDate", SqlDbType.Date, toDate?.Date)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new HeadWiseReportRow
                    {
                        FeeHeadId = r.GetInt32("FeeHeadId"),
                        FeeHeadCode = r.GetString("FeeHeadCode"),
                        FeeHeadName = r.GetString("FeeHeadName"),
                        HeadType = r.GetString("HeadType"),
                        ReceiptCount = r.GetInt32("ReceiptCount"),
                        TotalCollected = r.GetDecimal("TotalCollected")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<DefaulterReportRow>> GetDefaultersReportAsync(int? academicYearId, bool overdueOnly, CancellationToken ct = default)
    {
        var list = new List<DefaulterReportRow>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeReportsAndTallyExport,
            [
                SqlHelper.Param("@ReportType", SqlDbType.VarChar, overdueOnly ? "Defaulters" : "Outstanding"),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new DefaulterReportRow
                    {
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        StudentName = r.GetString("StudentName"),
                        ProgramCode = r.GetString("ProgramCode"),
                        CurrentSemesterNo = r.GetByte("CurrentSemesterNo"),
                        Mobile = r.GetStringOrNull("Mobile"),
                        TotalOutstanding = r.GetDecimal("TotalOutstanding"),
                        EarliestDueDate = r.GetDateTime("EarliestDueDate")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> RecordTallyExportAsync(
        TallyExportRequest request, int recordCount, decimal totalAmount, string payloadHash, string filePath,
        int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var batchId = 0;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FeeReportsAndTallyExport,
            [
                SqlHelper.Param("@ReportType", SqlDbType.VarChar, "RecordTallyExport"),
                SqlHelper.Param("@FromDate", SqlDbType.Date, request.FromDate.Date),
                SqlHelper.Param("@ToDate", SqlDbType.Date, request.ToDate.Date),
                SqlHelper.Param("@ExportType", SqlDbType.VarChar, request.ExportType),
                SqlHelper.Param("@RecordCount", SqlDbType.Int, recordCount),
                SqlHelper.Param("@TotalAmount", SqlDbType.Decimal, totalAmount),
                SqlHelper.Param("@PayloadHash", SqlDbType.Char, payloadHash),
                SqlHelper.Param("@FilePath", SqlDbType.NVarChar, filePath),
                SqlHelper.Param("@IsReExport", SqlDbType.Bit, request.IsReExport),
                SqlHelper.Param("@ReExportReason", SqlDbType.NVarChar, request.ReExportReason),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                    batchId = r.GetInt32("ExportBatchId");
            },
            ct);
        return batchId;
    }
}
