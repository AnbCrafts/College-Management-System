using System.Data;
using CMS.DataAccess.Core;
using CMS.Models.Core;
using CMS.Models.ReportsAudit;

namespace CMS.DataAccess.Repositories;

public interface IReportsAuditRepository
{
    Task<AdminDashboardDto> GetAdminDashboardAsync(int? academicYearId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<StudentStrengthReportRow>> GetStudentStrengthReportAsync(int? academicYearId, int? departmentId, int? programId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<AttendanceComplianceRow>> GetAttendanceComplianceAsync(int? academicYearId, int? departmentId, int? programId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<ExamPerformanceReportRow>> GetExamPerformanceAsync(int? academicYearId, int? departmentId, int? programId, int? examId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<PayrollExportRow>> GetPayrollExportAsync(int? academicYearId, int? departmentId, DateTime? monthStart, int userId, string roleCode, CancellationToken ct = default);
    Task<PagedResult<AuditLogItemDto>> SearchAuditLogAsync(string? entity, string? entityId, int? userId, string? action, DateTime? fromDate, DateTime? toDate, PagedRequest paging, CancellationToken ct = default);
    Task InsertAuditEventAsync(string entity, string entityId, string action, string? logs, int? userId, Guid? correlationId, string? ipAddress, string actingUserName, CancellationToken ct = default);
}

public sealed class ReportsAuditRepository : IReportsAuditRepository
{
    private readonly SqlHelper _sql;

    public ReportsAuditRepository(SqlHelper sql) => _sql = sql;

    public async Task<AdminDashboardDto> GetAdminDashboardAsync(int? academicYearId, int userId, string roleCode, CancellationToken ct = default)
    {
        var dto = new AdminDashboardDto();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.RptDashboardAdmin,
            [
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto.Kpis = new AdminKpiDto
                    {
                        ActiveStudents = r.GetInt32("ActiveStudents"),
                        ActiveEmployees = r.GetInt32("ActiveEmployees"),
                        TotalApplications = r.GetInt32("TotalApplications"),
                        AdmittedApplications = r.GetInt32("AdmittedApplications"),
                        TotalFeeDemanded = r.GetDecimal("TotalFeeDemanded"),
                        TotalFeeCollected = r.GetDecimal("TotalFeeCollected"),
                        TotalFeePending = r.GetDecimal("TotalFeePending"),
                        OverallAttendancePercent = r.GetDecimalOrNull("OverallAttendancePercent"),
                        PublishedExams = r.GetInt32("PublishedExams"),
                        OpenGrievances = r.GetInt32("OpenGrievances"),
                        AvailableBookCopies = r.GetInt32("AvailableBookCopies"),
                        HostelOccupiedBeds = r.GetInt32("HostelOccupiedBeds"),
                        TransportActiveRiders = r.GetInt32("TransportActiveRiders")
                    };
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.ProgramStats.Add(new ProgramEnrolmentFinanceRow
                        {
                            ProgramId = r.GetInt32("ProgramId"),
                            ProgramCode = r.GetString("ProgramCode"),
                            ProgramName = r.GetString("ProgramName"),
                            ActiveStudents = r.GetInt32("ActiveStudents"),
                            FeeCollected = r.GetDecimal("FeeCollected"),
                            FeePending = r.GetDecimal("FeePending")
                        });
                    }
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.MonthlyCollectionTrend.Add(new MonthlyCollectionTrendRow
                        {
                            YearMonth = r.GetString("YearMonth"),
                            ReceiptCount = r.GetInt32("ReceiptCount"),
                            TotalCollected = r.GetDecimal("TotalCollected")
                        });
                    }
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.AdmissionsFunnel.Add(new AdmissionsFunnelRow
                        {
                            Status = r.GetString("Status"),
                            ApplicationCount = r.GetInt32("ApplicationCount")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public async Task<List<StudentStrengthReportRow>> GetStudentStrengthReportAsync(int? academicYearId, int? departmentId, int? programId, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<StudentStrengthReportRow>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.RptStandardAndRegulatoryGet,
            [
                SqlHelper.Param("@ReportCode", SqlDbType.VarChar, "StudentStrength"),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@DepartmentId", SqlDbType.Int, departmentId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, programId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new StudentStrengthReportRow
                    {
                        DepartmentCode = r.GetString("DepartmentCode"),
                        ProgramCode = r.GetString("ProgramCode"),
                        ProgramName = r.GetString("ProgramName"),
                        CurrentSemesterNo = r.GetByte("CurrentSemesterNo"),
                        TotalActive = r.GetInt32("TotalActive"),
                        MaleCount = r.GetInt32("MaleCount"),
                        FemaleCount = r.GetInt32("FemaleCount"),
                        GenCount = r.GetInt32("GenCount"),
                        ObcCount = r.GetInt32("ObcCount"),
                        ScCount = r.GetInt32("ScCount"),
                        StCount = r.GetInt32("StCount")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<AttendanceComplianceRow>> GetAttendanceComplianceAsync(int? academicYearId, int? departmentId, int? programId, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<AttendanceComplianceRow>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.RptStandardAndRegulatoryGet,
            [
                SqlHelper.Param("@ReportCode", SqlDbType.VarChar, "AttendanceCompliance"),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@DepartmentId", SqlDbType.Int, departmentId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, programId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new AttendanceComplianceRow
                    {
                        ProgramCode = r.GetString("ProgramCode"),
                        SemesterNo = r.GetByte("SemesterNo"),
                        SectionName = r.GetString("SectionName"),
                        SessionsHeld = r.GetInt32("SessionsHeld"),
                        AverageAttendancePercent = r.GetDecimalOrNull("AverageAttendancePercent")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<ExamPerformanceReportRow>> GetExamPerformanceAsync(int? academicYearId, int? departmentId, int? programId, int? examId, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<ExamPerformanceReportRow>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.RptStandardAndRegulatoryGet,
            [
                SqlHelper.Param("@ReportCode", SqlDbType.VarChar, "ExamPerformance"),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@DepartmentId", SqlDbType.Int, departmentId),
                SqlHelper.Param("@ProgramId", SqlDbType.Int, programId),
                SqlHelper.Param("@ExamId", SqlDbType.Int, examId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new ExamPerformanceReportRow
                    {
                        ExamId = r.GetInt32("ExamId"),
                        ExamName = r.GetString("ExamName"),
                        ProgramCode = r.GetString("ProgramCode"),
                        SemesterNo = r.GetByte("SemesterNo"),
                        Status = r.GetString("Status"),
                        TotalResults = r.GetInt32("TotalResults"),
                        PassedCount = r.GetInt32("PassedCount"),
                        FailedCount = r.GetInt32("FailedCount"),
                        PassPercent = r.GetDecimalOrNull("PassPercent"),
                        AverageSgpa = r.GetDecimalOrNull("AverageSgpa")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<PayrollExportRow>> GetPayrollExportAsync(int? academicYearId, int? departmentId, DateTime? monthStart, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<PayrollExportRow>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.RptStandardAndRegulatoryGet,
            [
                SqlHelper.Param("@ReportCode", SqlDbType.VarChar, "PayrollExport"),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@DepartmentId", SqlDbType.Int, departmentId),
                SqlHelper.Param("@MonthStart", SqlDbType.Date, monthStart?.Date),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new PayrollExportRow
                    {
                        EmployeeCode = r.GetString("EmployeeCode"),
                        EmployeeName = r.GetString("EmployeeName"),
                        DepartmentCode = r.GetString("DepartmentCode"),
                        Designation = r.GetString("Designation"),
                        EmployeeType = r.GetString("EmployeeType"),
                        Month = r.GetString("Month"),
                        TotalCalendarDays = r.GetInt32("TotalCalendarDays"),
                        WorkingDays = r.GetInt32("WorkingDays"),
                        Holidays = r.GetInt32("Holidays"),
                        PresentDays = r.GetDecimal("PresentDays"),
                        PaidLeaveDays = r.GetDecimal("PaidLeaveDays"),
                        UnpaidLopDays = r.GetDecimal("UnpaidLopDays"),
                        PayableDays = r.GetDecimal("PayableDays")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<PagedResult<AuditLogItemDto>> SearchAuditLogAsync(
        string? entity, string? entityId, int? userId, string? action, DateTime? fromDate, DateTime? toDate, PagedRequest paging, CancellationToken ct = default)
    {
        var items = new List<AuditLogItemDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);
        await _sql.ExecuteReaderAsync(
            StoredProcedures.AudAuditLogSearch,
            [
                SqlHelper.Param("@Entity", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(entity) ? null : entity.Trim()),
                SqlHelper.Param("@EntityId", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(entityId) ? null : entityId.Trim()),
                SqlHelper.Param("@UserId", SqlDbType.Int, userId),
                SqlHelper.Param("@Action", SqlDbType.VarChar, string.IsNullOrWhiteSpace(action) ? null : action.Trim()),
                SqlHelper.Param("@FromDate", SqlDbType.DateTime2, fromDate),
                SqlHelper.Param("@ToDate", SqlDbType.DateTime2, toDate),
                SqlHelper.Param("@PageNo", SqlDbType.Int, paging.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, paging.PageSize),
                total
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    items.Add(new AuditLogItemDto
                    {
                        AuditId = r.GetInt64("AuditId"),
                        Entity = r.GetString("Entity"),
                        EntityId = r.GetString("EntityId"),
                        Action = r.GetString("Action"),
                        OldValue = r.GetStringOrNull("OldValue"),
                        NewValue = r.GetStringOrNull("NewValue"),
                        UserId = r.GetInt32OrNull("UserId"),
                        ActorUserName = r.GetStringOrNull("ActorUserName"),
                        CorrelationId = r.IsDBNull(r.GetOrdinal("correlationId")) ? null : r.GetGuid("correlationId"),
                        IpAddress = r.GetStringOrNull("IpAddress"),
                        Timestamp = r.GetDateTime("Timestamp"),
                        CreatedBy = r.GetStringOrNull("createdBy"),
                        Logs = r.GetStringOrNull("logs")
                    });
                }
            },
            ct);

        return new PagedResult<AuditLogItemDto>
        {
            Items = items,
            Page = paging.Page,
            PageSize = paging.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public Task InsertAuditEventAsync(string entity, string entityId, string action, string? logs, int? userId, Guid? correlationId, string? ipAddress, string actingUserName, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.AudAuditLogInsert,
            [
                SqlHelper.Param("@Entity", SqlDbType.NVarChar, entity),
                SqlHelper.Param("@EntityId", SqlDbType.NVarChar, entityId),
                SqlHelper.Param("@Action", SqlDbType.VarChar, action),
                SqlHelper.Param("@UserId", SqlDbType.Int, userId),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                SqlHelper.Param("@IpAddress", SqlDbType.NVarChar, ipAddress),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@Logs", SqlDbType.NVarChar, logs),
                SqlHelper.OutputParam("@AuditId", SqlDbType.BigInt)
            ],
            ct);
}
