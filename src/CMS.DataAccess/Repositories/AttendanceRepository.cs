using System.Data;
using System.Text.Json;
using CMS.DataAccess.Core;
using CMS.Models.Attendance;
using CMS.Models.Core;

namespace CMS.DataAccess.Repositories;

public interface IAttendanceRepository
{
    Task<SaveBulkAttendanceResult> SaveBulkAsync(SaveBulkAttendanceRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<AttendanceShortageRowDto>> GetShortageReportAsync(int sectionId, int? courseId, decimal threshold, DateTime? fromDate, DateTime? toDate, CancellationToken ct = default);
    Task<List<AttendanceEditRequestViewDto>> ListEditRequestsAsync(string? status, int userId, string roleCode, CancellationToken ct = default);
    Task<int> SubmitEditRequestAsync(long sessionId, string reason, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideEditRequestAsync(int requestId, string decision, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<OutboxNotificationItem>> DequeueOutboxAsync(int batchSize, string workerId, CancellationToken ct = default);
    Task RecordNotificationDeliveryAsync(long notificationId, bool success, string? providerMessageId, string? error, string workerId, CancellationToken ct = default);
    Task<BiometricSyncLogDto> SyncBiometricBatchAsync(BiometricSyncBatchRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<BiometricSyncLogDto>> ListBiometricSyncLogsAsync(int userId, string roleCode, CancellationToken ct = default);
    Task<PagedResult<AttendanceSessionListItemDto>> ListSessionsAsync(int? sectionId, int? courseId, DateTime? sessionDate, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default) =>
        Task.FromResult(new PagedResult<AttendanceSessionListItemDto>());
    Task<AttendanceSessionGridDto?> GetSessionGridAsync(long sessionId, int userId, string roleCode, CancellationToken ct = default) =>
        Task.FromResult<AttendanceSessionGridDto?>(null);
}

public sealed class AttendanceRepository : IAttendanceRepository
{
    private readonly SqlHelper _sql;

    public AttendanceRepository(SqlHelper sql) => _sql = sql;

    public async Task<SaveBulkAttendanceResult> SaveBulkAsync(
        SaveBulkAttendanceRequest req, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var sessionJson = JsonSerializer.Serialize(new
        {
            academicYearId = req.AcademicYearId,
            sectionId = req.SectionId,
            courseId = req.CourseId,
            employeeId = req.EmployeeId,
            periodId = req.PeriodId,
            sessionDate = req.SessionDate.ToString("yyyy-MM-dd"),
            timetableEntryId = req.TimetableEntryId
        });

        var tvp = TvpBuilder.CreateAttendanceDetails(req.Details.Select(d => (d.StudentId, d.Status, d.Remarks)));
        var outSessionId = SqlHelper.OutputParam("@SessionId", SqlDbType.BigInt);
        var outAlerts = SqlHelper.OutputParam("@AlertsQueued", SqlDbType.Int);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AttAttendanceSaveBulk,
            [
                SqlHelper.Param("@SessionInfo", SqlDbType.NVarChar, sessionJson),
                SqlHelper.TvpParam("@Details", "CMS.AttendanceDetailType", tvp),
                SqlHelper.Param("@ThresholdPercent", SqlDbType.Decimal, req.ThresholdPercent),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outSessionId,
                outAlerts
            ],
            ct);

        return new SaveBulkAttendanceResult
        {
            SessionId = outSessionId.Value is null or DBNull ? 0 : (long)outSessionId.Value,
            AlertsQueued = outAlerts.Value is null or DBNull ? 0 : (int)outAlerts.Value
        };
    }

    public async Task<List<AttendanceShortageRowDto>> GetShortageReportAsync(
        int sectionId, int? courseId, decimal threshold, DateTime? fromDate, DateTime? toDate, CancellationToken ct = default)
    {
        var list = new List<AttendanceShortageRowDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.AttReportShortage,
            [
                SqlHelper.Param("@SectionId", SqlDbType.Int, sectionId),
                SqlHelper.Param("@CourseId", SqlDbType.Int, courseId),
                SqlHelper.Param("@Threshold", SqlDbType.Decimal, threshold),
                SqlHelper.Param("@FromDate", SqlDbType.Date, fromDate?.Date),
                SqlHelper.Param("@ToDate", SqlDbType.Date, toDate?.Date)
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new AttendanceShortageRowDto
                    {
                        StudentId = reader.GetInt32("StudentId"),
                        EnrolmentNo = reader.GetString("EnrolmentNo"),
                        RollNo = reader.GetNullableString("RollNo"),
                        StudentName = reader.GetString("StudentName"),
                        TotalClasses = reader.GetInt32("TotalClasses"),
                        AttendedClasses = reader.GetInt32("AttendedClasses"),
                        ActualPercent = reader.IsDBNull(reader.GetOrdinal("ActualPercent")) ? 0 : reader.GetDecimal("ActualPercent"),
                        CondonedPercent = reader.IsDBNull(reader.GetOrdinal("CondonedPercent")) ? null : reader.GetDecimal("CondonedPercent"),
                        EffectivePercent = reader.IsDBNull(reader.GetOrdinal("EffectivePercent")) ? 0 : reader.GetDecimal("EffectivePercent"),
                        IsCondoned = reader.GetInt32("IsCondoned") == 1
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<AttendanceEditRequestViewDto>> ListEditRequestsAsync(
        string? status, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<AttendanceEditRequestViewDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.AttEditRequestManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@StatusFilter", SqlDbType.VarChar, status),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new AttendanceEditRequestViewDto
                    {
                        RequestId = reader.GetInt32("RequestId"),
                        SessionId = reader.GetInt64("SessionId"),
                        SessionDate = reader.GetDateTime("SessionDate"),
                        SectionId = reader.GetInt32("SectionId"),
                        SectionName = reader.GetString("SectionName"),
                        CourseCode = reader.GetString("CourseCode"),
                        RequestedByUserName = reader.GetString("RequestedByUserName"),
                        Reason = reader.GetString("Reason"),
                        Status = reader.GetString("Status"),
                        CreatedAt = reader.GetDateTime("createdAt")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> SubmitEditRequestAsync(
        long sessionId, string reason, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@RequestId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.AttEditRequestManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Submit"),
                outId,
                SqlHelper.Param("@SessionId", SqlDbType.BigInt, sessionId),
                SqlHelper.Param("@Reason", SqlDbType.NVarChar, reason.Trim()),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)outId.Value;
    }

    public Task DecideEditRequestAsync(
        int requestId, string decision, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.AttEditRequestManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Decide"),
                SqlHelper.Param("@RequestId", SqlDbType.Int, requestId),
                SqlHelper.Param("@Decision", SqlDbType.VarChar, decision),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<OutboxNotificationItem>> DequeueOutboxAsync(int batchSize, string workerId, CancellationToken ct = default)
    {
        var list = new List<OutboxNotificationItem>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.ComNotificationsDequeueBatch,
            [
                SqlHelper.Param("@BatchSize", SqlDbType.Int, batchSize),
                SqlHelper.Param("@WorkerId", SqlDbType.NVarChar, workerId)
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new OutboxNotificationItem
                    {
                        NotificationId = reader.GetInt64("NotificationId"),
                        TenantId = reader.HasColumn("TenantId") ? reader.GetInt32("TenantId") : 1,
                        UserId = reader.GetInt32("UserId"),
                        Channel = reader.GetString("Channel"),
                        Title = reader.GetString("Title"),
                        Message = reader.GetString("Message"),
                        RecipientEmail = reader.GetNullableString("RecipientEmail"),
                        RecipientMobile = reader.GetNullableString("RecipientMobile")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<PagedResult<AttendanceSessionListItemDto>> ListSessionsAsync(
        int? sectionId, int? courseId, DateTime? sessionDate, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default)
    {
        var items = new List<AttendanceSessionListItemDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);
        await _sql.ExecuteReaderAsync(
            StoredProcedures.AttSessionGetAndEdit,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListSessions"),
                SqlHelper.Param("@SessionDate", SqlDbType.Date, sessionDate?.Date),
                SqlHelper.Param("@SectionId", SqlDbType.Int, sectionId),
                SqlHelper.Param("@CourseId", SqlDbType.Int, courseId),
                SqlHelper.Param("@PageNo", SqlDbType.Int, paging.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, paging.PageSize),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                total
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    var st = r.GetFieldValue<TimeSpan>(r.GetOrdinal("StartTime"));
                    var et = r.GetFieldValue<TimeSpan>(r.GetOrdinal("EndTime"));
                    items.Add(new AttendanceSessionListItemDto
                    {
                        SessionId = r.GetInt64("SessionId"),
                        SessionDate = r.GetDateTime("SessionDate"),
                        SectionId = r.GetInt32("SectionId"),
                        SectionName = r.GetString("SectionName"),
                        ProgramCode = r.GetString("ProgramCode"),
                        SemesterNo = r.GetByte("SemesterNo"),
                        CourseId = r.GetInt32("CourseId"),
                        CourseCode = r.GetString("CourseCode"),
                        CourseName = r.GetString("CourseName"),
                        PeriodId = r.GetInt32("PeriodId"),
                        PeriodNo = Convert.ToInt32(r["PeriodNo"]),
                        StartTime = st.ToString(@"hh\:mm"),
                        EndTime = et.ToString(@"hh\:mm"),
                        IsLocked = r.GetBoolean("IsLocked"),
                        MarkedByName = r.GetNullableString("MarkedByName")?.Trim() ?? string.Empty,
                        PresentCount = r.GetInt32("PresentCount"),
                        AbsentCount = r.GetInt32("AbsentCount"),
                        LateCount = r.GetInt32("LateCount"),
                        OdCount = r.GetInt32("OdCount"),
                        TotalMarked = r.GetInt32("TotalMarked")
                    });
                }
            },
            ct);

        return new PagedResult<AttendanceSessionListItemDto>
        {
            Items = items,
            Page = paging.Page,
            PageSize = paging.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<AttendanceSessionGridDto?> GetSessionGridAsync(
        long sessionId, int userId, string roleCode, CancellationToken ct = default)
    {
        AttendanceSessionGridDto? dto = null;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.AttSessionGetAndEdit,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetGrid"),
                SqlHelper.Param("@SessionId", SqlDbType.BigInt, sessionId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto = new AttendanceSessionGridDto
                    {
                        SessionId = r.GetInt64("SessionId"),
                        SessionDate = r.GetDateTime("SessionDate"),
                        CourseCode = r.GetString("CourseCode"),
                        CourseName = r.GetString("CourseName"),
                        SectionName = r.GetString("SectionName"),
                        PeriodNo = Convert.ToInt32(r["PeriodNo"]),
                        IsLocked = r.GetBoolean("IsLocked")
                    };
                }
                if (dto != null && await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.Details.Add(new AttendanceSessionDetailRowDto
                        {
                            StudentId = r.GetInt32("StudentId"),
                            EnrolmentNo = r.GetString("EnrolmentNo"),
                            RollNo = r.GetNullableString("RollNo"),
                            StudentName = r.GetString("StudentName"),
                            Status = (r.GetNullableString("Status") ?? "P").Trim().ToUpperInvariant(),
                            Remarks = r.GetNullableString("Remarks")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public Task RecordNotificationDeliveryAsync(
        long notificationId, bool success, string? providerMessageId, string? error, string workerId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.ComNotificationQueryAndRead,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "RecordDelivery"),
                SqlHelper.Param("@NotificationId", SqlDbType.BigInt, notificationId),
                SqlHelper.Param("@DeliverySuccess", SqlDbType.Bit, success),
                SqlHelper.Param("@ProviderMessageId", SqlDbType.NVarChar, providerMessageId),
                SqlHelper.Param("@Error", SqlDbType.NVarChar, error),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, workerId)
            ],
            ct);

    public async Task<BiometricSyncLogDto> SyncBiometricBatchAsync(
        BiometricSyncBatchRequest req, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var rowsJson = JsonSerializer.Serialize(req.Punches.Select(p => new
        {
            employeeCode = p.EmployeeCode.Trim(),
            punchTime = p.PunchTime.ToString("yyyy-MM-ddTHH:mm:ss")
        }));
        var outSyncId = SqlHelper.OutputParam("@SyncLogId", SqlDbType.BigInt);
        BiometricSyncLogDto? log = null;

        await _sql.ExecuteReaderAsync(
            StoredProcedures.AttBiometricSyncBatch,
            [
                SqlHelper.Param("@DeviceId", SqlDbType.NVarChar, req.DeviceId.Trim()),
                SqlHelper.Param("@SourceType", SqlDbType.VarChar, req.SourceType),
                SqlHelper.Param("@BatchRef", SqlDbType.NVarChar, req.BatchRef.Trim()),
                SqlHelper.Param("@RowsJson", SqlDbType.NVarChar, rowsJson),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outSyncId
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                    log = MapSyncLog(r);
            },
            ct);

        return log ?? new BiometricSyncLogDto
        {
            SyncLogId = outSyncId.Value is null or DBNull ? 0 : (long)outSyncId.Value,
            DeviceId = req.DeviceId,
            SourceType = req.SourceType,
            BatchRef = req.BatchRef,
            Status = "Completed"
        };
    }

    public async Task<List<BiometricSyncLogDto>> ListBiometricSyncLogsAsync(
        int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<BiometricSyncLogDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.AttReportsAndStaffQuery,
            [
                SqlHelper.Param("@ReportType", SqlDbType.VarChar, "BiometricSyncLogs"),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                    list.Add(MapSyncLog(r));
            },
            ct);
        return list;
    }

    private static BiometricSyncLogDto MapSyncLog(Microsoft.Data.SqlClient.SqlDataReader r) => new()
    {
        SyncLogId = r.GetInt64("SyncLogId"),
        DeviceId = r.GetString("DeviceId"),
        SourceType = r.GetString("SourceType"),
        BatchRef = r.GetString("BatchRef"),
        WatermarkTimestamp = r.GetNullableDateTime("WatermarkTimestamp"),
        RecordsRead = r.GetInt32("RecordsRead"),
        RecordsInserted = r.GetInt32("RecordsInserted"),
        RecordsSkippedDuplicate = r.GetInt32("RecordsSkippedDuplicate"),
        RecordsFailed = r.GetInt32("RecordsFailed"),
        Status = r.GetString("Status"),
        ErrorSummary = r.GetNullableString("ErrorSummary"),
        SyncedOn = r.GetDateTime("SyncedOn")
    };
}
