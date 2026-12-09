using CMS.DataAccess.Repositories;
using CMS.Models.Attendance;
using CMS.Models.Core;

namespace CMS.Business.Modules.Attendance;

public interface IAttendanceService
{
    Task<SaveBulkAttendanceResult> SaveBulkAsync(SaveBulkAttendanceRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<AttendanceShortageRowDto>> GetShortageReportAsync(int sectionId, int? courseId, decimal threshold, DateTime? fromDate, DateTime? toDate, CancellationToken ct = default);
    Task<List<AttendanceEditRequestViewDto>> ListEditRequestsAsync(string? status, int userId, string roleCode, CancellationToken ct = default);
    Task<int> SubmitEditRequestAsync(SubmitEditRequestDto request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideEditRequestAsync(int requestId, DecideEditRequestDto request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<BiometricSyncLogDto> SyncBiometricBatchAsync(BiometricSyncBatchRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<BiometricSyncLogDto>> ListBiometricSyncLogsAsync(int userId, string roleCode, CancellationToken ct = default);
    Task<PagedResult<AttendanceSessionListItemDto>> ListSessionsAsync(int? sectionId, int? courseId, DateTime? sessionDate, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default);
    Task<AttendanceSessionGridDto?> GetSessionGridAsync(long sessionId, int userId, string roleCode, CancellationToken ct = default);
}

public sealed class AttendanceService : IAttendanceService
{
    private static readonly HashSet<string> AllowedStatuses = ["P", "A", "L", "OD"];
    private readonly IAttendanceRepository _repo;

    public AttendanceService(IAttendanceRepository repo) => _repo = repo;

    public Task<SaveBulkAttendanceResult> SaveBulkAsync(
        SaveBulkAttendanceRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.Details.Count == 0)
            throw DomainException.Validation("At least one student attendance entry is required.", "EMPTY_ATTENDANCE_DETAILS");

        foreach (var row in request.Details)
        {
            if (!AllowedStatuses.Contains(row.Status))
                throw DomainException.Validation($"Invalid attendance status '{row.Status}'. Allowed: P, A, L, OD.", "INVALID_ATTENDANCE_STATUS");
        }

        return _repo.SaveBulkAsync(request, userId, roleCode, actingUserName, correlationId, ct);
    }

    public Task<List<AttendanceShortageRowDto>> GetShortageReportAsync(
        int sectionId, int? courseId, decimal threshold, DateTime? fromDate, DateTime? toDate, CancellationToken ct = default) =>
        _repo.GetShortageReportAsync(sectionId, courseId, threshold, fromDate, toDate, ct);

    public Task<List<AttendanceEditRequestViewDto>> ListEditRequestsAsync(string? status, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListEditRequestsAsync(status, userId, roleCode, ct);

    public Task<int> SubmitEditRequestAsync(
        SubmitEditRequestDto request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.SubmitEditRequestAsync(request.SessionId, request.Reason, userId, roleCode, actingUserName, correlationId, ct);

    public Task DecideEditRequestAsync(
        int requestId, DecideEditRequestDto request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DecideEditRequestAsync(requestId, request.Decision, userId, roleCode, actingUserName, correlationId, ct);

    public Task<BiometricSyncLogDto> SyncBiometricBatchAsync(
        BiometricSyncBatchRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.DeviceId) || string.IsNullOrWhiteSpace(request.BatchRef) || request.Punches.Count == 0)
            throw DomainException.Validation("DeviceId, BatchRef, and at least one biometric punch are required.", "INVALID_BIOMETRIC_BATCH");
        return _repo.SyncBiometricBatchAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<BiometricSyncLogDto>> ListBiometricSyncLogsAsync(
        int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListBiometricSyncLogsAsync(userId, roleCode, ct);

    public Task<PagedResult<AttendanceSessionListItemDto>> ListSessionsAsync(
        int? sectionId, int? courseId, DateTime? sessionDate, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListSessionsAsync(sectionId, courseId, sessionDate, paging, userId, roleCode, ct);

    public Task<AttendanceSessionGridDto?> GetSessionGridAsync(
        long sessionId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetSessionGridAsync(sessionId, userId, roleCode, ct);
}
