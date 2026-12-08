using System.Data;
using CMS.DataAccess.Core;
using CMS.Models.Core;
using CMS.Models.Portal;

namespace CMS.DataAccess.Repositories;

public interface IPortalRepository
{
    Task<List<PortalWardDto>> GetWardsAsync(int userId, string roleCode, CancellationToken ct = default);
    Task<PortalDashboardDto> GetDashboardAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<PortalDownloadsDto> GetDownloadsAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<PagedResult<ProfileUpdateRequestDto>> ListProfileUpdateQueueAsync(string? statusFilter, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default);
    Task<List<ProfileUpdateRequestDto>> ListProfileUpdatesByStudentAsync(int studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<int> SubmitProfileUpdateAsync(int studentId, SubmitProfileUpdateRequestDto request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideProfileUpdateAsync(int requestId, DecideProfileUpdateRequestDto request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteProfileUpdateAsync(int requestId, int userId, string roleCode, string actingUserName, CancellationToken ct = default);
}

public sealed class PortalRepository : IPortalRepository
{
    private readonly SqlHelper _sql;

    public PortalRepository(SqlHelper sql) => _sql = sql;

    public async Task<List<PortalWardDto>> GetWardsAsync(int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<PortalWardDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.PorDashboardGet,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Wards"),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new PortalWardDto
                    {
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        StudentName = r.GetString("StudentName"),
                        ProgramCode = r.GetString("ProgramCode"),
                        ProgramName = r.GetString("ProgramName"),
                        CurrentSemesterNo = r.GetByte("CurrentSemesterNo"),
                        SectionName = r.GetStringOrNull("SectionName"),
                        IsPrimary = r.GetBoolean("IsPrimary")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<PortalDashboardDto> GetDashboardAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default)
    {
        var dto = new PortalDashboardDto();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.PorDashboardGet,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Dashboard"),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto.Student = new PortalStudentSummaryDto
                    {
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        RollNo = r.GetStringOrNull("RollNo"),
                        StudentName = r.GetString("StudentName"),
                        ProgramCode = r.GetString("ProgramCode"),
                        ProgramName = r.GetString("ProgramName"),
                        SectionName = r.GetStringOrNull("SectionName"),
                        CurrentSemesterNo = r.GetByte("CurrentSemesterNo"),
                        Status = r.GetString("Status")
                    };
                }

                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.TodayTimetable.Add(new PortalTodaySlotDto
                        {
                            PeriodNo = r.GetByte("PeriodNo"),
                            StartTime = r.GetTimeSpan(r.GetOrdinal("StartTime")),
                            EndTime = r.GetTimeSpan(r.GetOrdinal("EndTime")),
                            CourseCode = r.GetString("CourseCode"),
                            CourseName = r.GetString("CourseName"),
                            FacultyName = r.GetStringOrNull("FacultyName"),
                            RoomCode = r.GetString("RoomCode")
                        });
                    }
                }

                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.CourseAttendance.Add(new PortalCourseAttendanceDto
                        {
                            CourseCode = r.GetString("CourseCode"),
                            CourseName = r.GetString("CourseName"),
                            TotalClasses = r.GetInt32("TotalClasses"),
                            AttendedClasses = r.GetInt32("AttendedClasses"),
                            AttendancePercent = r.IsDBNull(r.GetOrdinal("AttendancePercent")) ? 0m : r.GetDecimal("AttendancePercent")
                        });
                    }
                }

                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.LatestResults.Add(new PortalLatestResultDto
                        {
                            ResultId = r.GetInt32("ResultId"),
                            ExamName = r.GetString("ExamName"),
                            SemesterNo = r.GetByte("SemesterNo"),
                            Sgpa = r.GetDecimal("Sgpa"),
                            Cgpa = r.GetDecimal("Cgpa"),
                            ResultStatus = r.GetString("ResultStatus"),
                            BacklogCount = r.GetByte("BacklogCount"),
                            PublishedOn = r.GetDateTimeOrNull("PublishedOn")
                        });
                    }
                }

                if (await r.NextResultAsync(token) && await r.ReadAsync(token))
                {
                    dto.FeeSummary = new PortalFeeDueOverviewDto
                    {
                        TotalBalanceDue = r.GetDecimal("TotalBalanceDue"),
                        NextDueDate = r.GetDateTimeOrNull("NextDueDate")
                    };
                }

                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.RecentNotices.Add(new PortalNoticeItemDto
                        {
                            NoticeId = r.GetInt32("NoticeId"),
                            Title = r.GetString("Title"),
                            PublishOn = r.GetDateTime("PublishOn"),
                            AttachmentPath = r.GetStringOrNull("AttachmentPath")
                        });
                    }
                }
            },
            ct);

        return dto;
    }

    public async Task<PortalDownloadsDto> GetDownloadsAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default)
    {
        var dto = new PortalDownloadsDto();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.PorDashboardGet,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Downloads"),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    dto.Receipts.Add(new PortalReceiptDownloadDto
                    {
                        PaymentId = r.GetInt64("PaymentId"),
                        ReceiptNo = r.GetString("ReceiptNo"),
                        TotalAmount = r.GetDecimal("TotalAmount"),
                        PaymentDate = r.GetDateTime("PaymentDate"),
                        Mode = r.GetString("Mode")
                    });
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.HallTickets.Add(new PortalHallTicketDownloadDto
                        {
                            HallTicketId = r.GetInt32("HallTicketId"),
                            ExamId = r.GetInt32("ExamId"),
                            ExamName = r.GetString("ExamName"),
                            HallTicketNo = r.GetString("HallTicketNo"),
                            GeneratedOn = r.GetDateTime("GeneratedOn")
                        });
                    }
                }
                if (await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.GradeCards.Add(new PortalGradeCardDownloadDto
                        {
                            ResultId = r.GetInt32("ResultId"),
                            ExamId = r.GetInt32("ExamId"),
                            ExamName = r.GetString("ExamName"),
                            SemesterNo = r.GetByte("SemesterNo"),
                            Sgpa = r.GetDecimal("Sgpa"),
                            Cgpa = r.GetDecimal("Cgpa"),
                            ResultStatus = r.GetString("ResultStatus"),
                            PublishedOn = r.GetDateTimeOrNull("PublishedOn")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public async Task<PagedResult<ProfileUpdateRequestDto>> ListProfileUpdateQueueAsync(
        string? statusFilter, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<ProfileUpdateRequestDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);
        await _sql.ExecuteReaderAsync(
            StoredProcedures.StuProfileUpdateRequestSubmitList,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListQueue"),
                SqlHelper.Param("@StatusFilter", SqlDbType.VarChar, statusFilter),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@PageNo", SqlDbType.Int, paging.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, paging.PageSize),
                total
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                    list.Add(MapProfileUpdateRow(r, includeStudentCols: true));
            },
            ct);

        return new PagedResult<ProfileUpdateRequestDto>
        {
            Items = list,
            Page = paging.Page,
            PageSize = paging.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<List<ProfileUpdateRequestDto>> ListProfileUpdatesByStudentAsync(
        int studentId, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<ProfileUpdateRequestDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);
        await _sql.ExecuteReaderAsync(
            StoredProcedures.StuProfileUpdateRequestSubmitList,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListByStudent"),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                total
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                    list.Add(MapProfileUpdateRow(r, includeStudentCols: false));
            },
            ct);
        return list;
    }

    public async Task<int> SubmitProfileUpdateAsync(
        int studentId, SubmitProfileUpdateRequestDto request, int userId, string roleCode,
        string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@RequestId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.StuProfileUpdateRequestSubmitList,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Submit"),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@FieldName", SqlDbType.NVarChar, request.FieldName),
                SqlHelper.Param("@NewValue", SqlDbType.NVarChar, request.NewValue),
                SqlHelper.Param("@SupportingDocPath", SqlDbType.NVarChar, request.SupportingDocPath),
                SqlHelper.Param("@Reason", SqlDbType.NVarChar, request.Reason),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outId
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DecideProfileUpdateAsync(
        int requestId, DecideProfileUpdateRequestDto request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.StuProfileUpdateRequestDecide,
            [
                SqlHelper.Param("@RequestId", SqlDbType.Int, requestId),
                SqlHelper.Param("@Decision", SqlDbType.VarChar, request.Decision),
                SqlHelper.Param("@ReviewRemarks", SqlDbType.NVarChar, request.ReviewRemarks),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public Task DeleteProfileUpdateAsync(
        int requestId, int userId, string roleCode, string actingUserName, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@RequestId", SqlDbType.Int);
        outId.Direction = ParameterDirection.InputOutput;
        outId.Value = requestId;
        return _sql.ExecuteNonQueryAsync(
            StoredProcedures.StuProfileUpdateRequestSubmitList,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Delete"),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                outId
            ],
            ct);
    }

    private static ProfileUpdateRequestDto MapProfileUpdateRow(Microsoft.Data.SqlClient.SqlDataReader r, bool includeStudentCols) => new()
    {
        RequestId = r.GetInt32("RequestId"),
        StudentId = r.GetInt32("StudentId"),
        EnrolmentNo = includeStudentCols ? r.GetStringOrNull("EnrolmentNo") : null,
        StudentName = includeStudentCols ? r.GetStringOrNull("StudentName") : null,
        RequestedByUserId = r.GetInt32("RequestedByUserId"),
        FieldName = r.GetString("FieldName"),
        OldValue = r.GetStringOrNull("OldValue"),
        NewValue = r.GetString("NewValue"),
        SupportingDocPath = r.GetStringOrNull("SupportingDocPath"),
        Reason = r.GetStringOrNull("Reason"),
        Status = r.GetString("Status"),
        ReviewedBy = r.GetInt32OrNull("ReviewedBy"),
        ReviewedOn = r.GetDateTimeOrNull("ReviewedOn"),
        ReviewRemarks = r.GetStringOrNull("ReviewRemarks"),
        CreatedAt = r.GetDateTime("createdAt"),
        RowVersion = r.GetBytesOrNull("rowVersion")
    };
}
