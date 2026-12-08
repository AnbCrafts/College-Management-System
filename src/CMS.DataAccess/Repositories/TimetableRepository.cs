using System.Data;
using CMS.DataAccess.Core;
using CMS.Models.Timetable;
using Microsoft.Data.SqlClient;

namespace CMS.DataAccess.Repositories;

public interface ITimetableRepository
{
    Task<List<Periods>> ListPeriodsAsync(CancellationToken ct = default);
    Task<List<Rooms>> ListRoomsAsync(CancellationToken ct = default);
    Task<int> UpsertPeriodAsync(PeriodUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> UpsertRoomAsync(RoomUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TimetableSlotDto>> GetTimetableAsync(int? academicYearId, int? sectionId, int? employeeId, int? roomId, int userId, string roleCode, CancellationToken ct = default);
    Task<int> UpsertEntryAsync(TimetableUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteEntryAsync(int entryId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class TimetableRepository : ITimetableRepository
{
    private readonly SqlHelper _sql;

    public TimetableRepository(SqlHelper sql) => _sql = sql;

    public async Task<List<Periods>> ListPeriodsAsync(CancellationToken ct = default)
    {
        var list = new List<Periods>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.TtReferenceCrud,
            [
                SqlHelper.Param("@Entity", SqlDbType.VarChar, "Periods"),
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List")
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new Periods
                    {
                        PeriodId = reader.GetInt32("PeriodId"),
                        PeriodNo = reader.GetByte("PeriodNo"),
                        StartTime = (TimeSpan)reader.GetValue(reader.GetOrdinal("StartTime")),
                        EndTime = (TimeSpan)reader.GetValue(reader.GetOrdinal("EndTime")),
                        IsBreak = reader.GetBoolean("IsBreak")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<Rooms>> ListRoomsAsync(CancellationToken ct = default)
    {
        var list = new List<Rooms>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.TtReferenceCrud,
            [
                SqlHelper.Param("@Entity", SqlDbType.VarChar, "Rooms"),
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List")
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new Rooms
                    {
                        RoomId = reader.GetInt32("RoomId"),
                        Code = reader.GetString("Code"),
                        Name = reader.GetString("Name"),
                        Capacity = reader.GetInt32("Capacity"),
                        RoomType = reader.GetString("RoomType")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertPeriodAsync(PeriodUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var recId = new SqlParameter("@RecordId", SqlDbType.Int)
        {
            Direction = ParameterDirection.InputOutput,
            Value = (object?)request.PeriodId ?? DBNull.Value
        };
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.TtReferenceCrud,
            [
                SqlHelper.Param("@Entity", SqlDbType.VarChar, "Periods"),
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Upsert"),
                recId,
                SqlHelper.Param("@PeriodNo", SqlDbType.TinyInt, request.PeriodNo),
                SqlHelper.Param("@StartTime", SqlDbType.Time, request.StartTime),
                SqlHelper.Param("@EndTime", SqlDbType.Time, request.EndTime),
                SqlHelper.Param("@IsBreak", SqlDbType.Bit, request.IsBreak),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)recId.Value;
    }

    public async Task<int> UpsertRoomAsync(RoomUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var recId = new SqlParameter("@RecordId", SqlDbType.Int)
        {
            Direction = ParameterDirection.InputOutput,
            Value = (object?)request.RoomId ?? DBNull.Value
        };
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.TtReferenceCrud,
            [
                SqlHelper.Param("@Entity", SqlDbType.VarChar, "Rooms"),
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Upsert"),
                recId,
                SqlHelper.Param("@Code", SqlDbType.NVarChar, request.Code.Trim().ToUpperInvariant()),
                SqlHelper.Param("@Name", SqlDbType.NVarChar, request.Name.Trim()),
                SqlHelper.Param("@Capacity", SqlDbType.Int, request.Capacity),
                SqlHelper.Param("@RoomType", SqlDbType.VarChar, request.RoomType),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)recId.Value;
    }

    public async Task<List<TimetableSlotDto>> GetTimetableAsync(
        int? academicYearId, int? sectionId, int? employeeId, int? roomId, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<TimetableSlotDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.TtTimetableGet,
            [
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@SectionId", SqlDbType.Int, sectionId),
                SqlHelper.Param("@EmployeeId", SqlDbType.Int, employeeId),
                SqlHelper.Param("@RoomId", SqlDbType.Int, roomId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new TimetableSlotDto
                    {
                        EntryId = reader.GetInt32("EntryId"),
                        AcademicYearId = reader.GetInt32("AcademicYearId"),
                        SectionId = reader.GetInt32("SectionId"),
                        ProgramCode = reader.GetString("ProgramCode"),
                        SemesterNo = reader.GetByte("SemesterNo"),
                        SectionName = reader.GetString("SectionName"),
                        DayOfWeek = reader.GetByte("DayOfWeek"),
                        PeriodId = reader.GetInt32("PeriodId"),
                        PeriodNo = reader.GetByte("PeriodNo"),
                        StartTime = (TimeSpan)reader.GetValue(reader.GetOrdinal("StartTime")),
                        EndTime = (TimeSpan)reader.GetValue(reader.GetOrdinal("EndTime")),
                        IsBreak = reader.GetBoolean("IsBreak"),
                        CourseId = reader.GetInt32("CourseId"),
                        CourseCode = reader.GetString("CourseCode"),
                        CourseName = reader.GetString("CourseName"),
                        EmployeeId = reader.GetInt32("EmployeeId"),
                        EmployeeCode = reader.GetString("EmployeeCode"),
                        FacultyName = reader.GetString("FacultyName"),
                        RoomId = reader.GetInt32("RoomId"),
                        RoomCode = reader.GetString("RoomCode"),
                        RoomName = reader.GetString("RoomName")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertEntryAsync(
        TimetableUpsertRequest req, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var entryIdParam = new SqlParameter("@EntryId", SqlDbType.Int)
        {
            Direction = ParameterDirection.InputOutput,
            Value = (object?)req.EntryId ?? DBNull.Value
        };
        var clashType = SqlHelper.OutputParam("@ClashType", SqlDbType.VarChar, 20);
        var conflictId = SqlHelper.OutputParam("@ConflictingEntryId", SqlDbType.Int);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.TtEntryUpsert,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Upsert"),
                entryIdParam,
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, req.AcademicYearId),
                SqlHelper.Param("@SectionId", SqlDbType.Int, req.SectionId),
                SqlHelper.Param("@DayOfWeek", SqlDbType.TinyInt, req.DayOfWeek),
                SqlHelper.Param("@PeriodId", SqlDbType.Int, req.PeriodId),
                SqlHelper.Param("@CourseId", SqlDbType.Int, req.CourseId),
                SqlHelper.Param("@EmployeeId", SqlDbType.Int, req.EmployeeId),
                SqlHelper.Param("@RoomId", SqlDbType.Int, req.RoomId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                clashType,
                conflictId
            ],
            ct);

        return (int)entryIdParam.Value;
    }

    public Task DeleteEntryAsync(int entryId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var clashType = SqlHelper.OutputParam("@ClashType", SqlDbType.VarChar, 20);
        var conflictId = SqlHelper.OutputParam("@ConflictingEntryId", SqlDbType.Int);
        var entryIdParam = new SqlParameter("@EntryId", SqlDbType.Int) { Direction = ParameterDirection.InputOutput, Value = entryId };

        return _sql.ExecuteNonQueryAsync(
            StoredProcedures.TtEntryUpsert,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Delete"),
                entryIdParam,
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                clashType,
                conflictId
            ],
            ct);
    }
}
