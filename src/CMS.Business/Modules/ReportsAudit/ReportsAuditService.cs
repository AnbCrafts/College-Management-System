using System.Text;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.ReportsAudit;

namespace CMS.Business.Modules.ReportsAudit;

public interface IReportsAuditService
{
    Task<AdminDashboardDto> GetAdminDashboardAsync(int? academicYearId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<StudentStrengthReportRow>> GetStudentStrengthReportAsync(int? academicYearId, int? departmentId, int? programId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<AttendanceComplianceRow>> GetAttendanceComplianceAsync(int? academicYearId, int? departmentId, int? programId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<ExamPerformanceReportRow>> GetExamPerformanceAsync(int? academicYearId, int? departmentId, int? programId, int? examId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<PayrollExportRow>> GetPayrollExportAsync(int? academicYearId, int? departmentId, DateTime? monthStart, int userId, string roleCode, CancellationToken ct = default);
    Task<string> ExportPayrollCsvAsync(int? academicYearId, int? departmentId, DateTime? monthStart, int userId, string roleCode, string actingUserName, Guid? correlationId, string? ipAddress, CancellationToken ct = default);
    Task<PagedResult<AuditLogItemDto>> SearchAuditLogAsync(string? entity, string? entityId, int? userId, string? action, DateTime? fromDate, DateTime? toDate, PagedRequest paging, CancellationToken ct = default);
}

public sealed class ReportsAuditService : IReportsAuditService
{
    private readonly IReportsAuditRepository _repo;

    public ReportsAuditService(IReportsAuditRepository repo) => _repo = repo;

    public Task<AdminDashboardDto> GetAdminDashboardAsync(int? academicYearId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetAdminDashboardAsync(academicYearId, userId, roleCode, ct);

    public Task<List<StudentStrengthReportRow>> GetStudentStrengthReportAsync(int? academicYearId, int? departmentId, int? programId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetStudentStrengthReportAsync(academicYearId, departmentId, programId, userId, roleCode, ct);

    public Task<List<AttendanceComplianceRow>> GetAttendanceComplianceAsync(int? academicYearId, int? departmentId, int? programId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetAttendanceComplianceAsync(academicYearId, departmentId, programId, userId, roleCode, ct);

    public Task<List<ExamPerformanceReportRow>> GetExamPerformanceAsync(int? academicYearId, int? departmentId, int? programId, int? examId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetExamPerformanceAsync(academicYearId, departmentId, programId, examId, userId, roleCode, ct);

    public Task<List<PayrollExportRow>> GetPayrollExportAsync(int? academicYearId, int? departmentId, DateTime? monthStart, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetPayrollExportAsync(academicYearId, departmentId, monthStart, userId, roleCode, ct);

    public async Task<string> ExportPayrollCsvAsync(
        int? academicYearId, int? departmentId, DateTime? monthStart, int userId, string roleCode,
        string actingUserName, Guid? correlationId, string? ipAddress, CancellationToken ct = default)
    {
        var rows = await _repo.GetPayrollExportAsync(academicYearId, departmentId, monthStart, userId, roleCode, ct);
        await _repo.InsertAuditEventAsync("PayrollExport", (monthStart ?? DateTime.UtcNow).ToString("yyyy-MM"), "Export",
            $"Exported payroll CSV ({rows.Count} employee rows)", userId, correlationId, ipAddress, actingUserName, ct);

        var sb = new StringBuilder();
        sb.AppendLine("EmployeeCode,EmployeeName,DepartmentCode,Designation,EmployeeType,Month,TotalCalendarDays,WorkingDays,Holidays,PresentDays,PaidLeaveDays,UnpaidLopDays,PayableDays");
        foreach (var r in rows)
        {
            sb.AppendLine($"\"{Csv(r.EmployeeCode)}\",\"{Csv(r.EmployeeName)}\",\"{Csv(r.DepartmentCode)}\",\"{Csv(r.Designation)}\",\"{Csv(r.EmployeeType)}\",\"{r.Month}\",{r.TotalCalendarDays},{r.WorkingDays},{r.Holidays},{r.PresentDays},{r.PaidLeaveDays},{r.UnpaidLopDays},{r.PayableDays}");
        }
        return sb.ToString();
    }

    public Task<PagedResult<AuditLogItemDto>> SearchAuditLogAsync(
        string? entity, string? entityId, int? userId, string? action, DateTime? fromDate, DateTime? toDate, PagedRequest paging, CancellationToken ct = default) =>
        _repo.SearchAuditLogAsync(entity, entityId, userId, action, fromDate, toDate, paging, ct);

    private static string Csv(string? val)
    {
        if (string.IsNullOrEmpty(val))
            return string.Empty;

        var trimmed = val.TrimStart();
        var neutralized = trimmed.Length > 0 && trimmed[0] is '=' or '+' or '-' or '@' or '\t' or '\r'
            ? "'" + val
            : val;

        return neutralized.Replace("\"", "\"\"");
    }
}
