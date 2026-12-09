using System.Data;
using CMS.DataAccess.Core;
using CMS.Models.HostelTransport;

namespace CMS.DataAccess.Repositories;

public interface IHostelTransportRepository
{
    Task<List<HostelDto>> ListHostelsAsync(CancellationToken ct = default);
    Task<int> UpsertHostelAsync(HostelUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteHostelAsync(int hostelId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<HostelRoomDto>> ListRoomsAsync(int? hostelId, CancellationToken ct = default);
    Task<int> UpsertRoomAsync(HostelRoomUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteRoomAsync(int roomId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<HostelOccupancySummaryDto>> GetOccupancySummaryAsync(int? hostelId, CancellationToken ct = default);
    Task<List<MessMenuDto>> ListMessMenusAsync(int? hostelId, CancellationToken ct = default);
    Task<int> UpsertMessMenuAsync(MessMenuUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteMessMenuAsync(int messMenuId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> AllocateHostelRoomAsync(HostelAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<HostelAllocationDto>> ListHostelAllocationsAsync(int? studentId, int? hostelId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default);
    Task VacateHostelAsync(int allocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> GenerateMessChargesAsync(GenerateMessChargesRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<TransportRouteDto>> ListRoutesAsync(CancellationToken ct = default);
    Task<int> UpsertRouteAsync(TransportRouteUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteRouteAsync(int routeId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TransportStopDto>> ListStopsAsync(int? routeId, CancellationToken ct = default);
    Task<int> UpsertStopAsync(TransportStopUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteStopAsync(int stopId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TransportVehicleDto>> ListVehiclesAsync(CancellationToken ct = default);
    Task<int> UpsertVehicleAsync(TransportVehicleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteVehicleAsync(int vehicleId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> AllocateTransportRouteAsync(TransportAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TransportAllocationDto>> ListTransportAllocationsAsync(int? routeId, int? studentId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default);
    Task VacateTransportAsync(int transportAllocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class HostelTransportRepository : IHostelTransportRepository
{
    private readonly SqlHelper _sql;

    public HostelTransportRepository(SqlHelper sql) => _sql = sql;

    public async Task<List<HostelDto>> ListHostelsAsync(CancellationToken ct = default)
    {
        var list = new List<HostelDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.HstHostelAndRoomManage,
            [SqlHelper.Param("@Action", SqlDbType.VarChar, "ListHostels")],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new HostelDto
                    {
                        HostelId = r.GetInt32("HostelId"),
                        Name = r.GetString("Name"),
                        Gender = r.GetString("Gender"),
                        WardenEmployeeId = r.GetInt32OrNull("WardenEmployeeId"),
                        WardenName = r.GetStringOrNull("WardenName"),
                        Active = r.GetBoolean("active"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertHostelAsync(HostelUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@HostelId", SqlDbType.Int, request.HostelId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.HstHostelAndRoomManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertHostel"),
                outId,
                SqlHelper.Param("@Name", SqlDbType.NVarChar, request.Name),
                SqlHelper.Param("@Gender", SqlDbType.VarChar, request.Gender),
                SqlHelper.Param("@WardenEmployeeId", SqlDbType.Int, request.WardenEmployeeId),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DeleteHostelAsync(int hostelId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.HstHostelAndRoomManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteHostel"),
                SqlHelper.Param("@HostelId", SqlDbType.Int, hostelId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<HostelRoomDto>> ListRoomsAsync(int? hostelId, CancellationToken ct = default)
    {
        var list = new List<HostelRoomDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.HstHostelAndRoomManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListRooms"),
                SqlHelper.Param("@HostelId", SqlDbType.Int, hostelId)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new HostelRoomDto
                    {
                        RoomId = r.GetInt32("RoomId"),
                        HostelId = r.GetInt32("HostelId"),
                        HostelName = r.GetString("HostelName"),
                        Block = r.GetString("Block"),
                        RoomNo = r.GetString("RoomNo"),
                        BedCapacity = r.GetByte("BedCapacity"),
                        MonthlyFee = r.GetDecimal("MonthlyFee"),
                        OccupiedBeds = r.GetInt32("OccupiedBeds"),
                        Active = r.GetBoolean("active"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertRoomAsync(HostelRoomUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outRoomId = SqlHelper.InOutParam("@RoomId", SqlDbType.Int, request.RoomId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.HstHostelAndRoomManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertRoom"),
                SqlHelper.Param("@HostelId", SqlDbType.Int, request.HostelId),
                outRoomId,
                SqlHelper.Param("@Block", SqlDbType.NVarChar, request.Block),
                SqlHelper.Param("@RoomNo", SqlDbType.NVarChar, request.RoomNo),
                SqlHelper.Param("@BedCapacity", SqlDbType.TinyInt, request.BedCapacity),
                SqlHelper.Param("@MonthlyFee", SqlDbType.Decimal, request.MonthlyFee),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outRoomId.Value ?? 0);
    }

    public Task DeleteRoomAsync(int roomId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.HstHostelAndRoomManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteRoom"),
                SqlHelper.Param("@RoomId", SqlDbType.Int, roomId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<MessMenuDto>> ListMessMenusAsync(int? hostelId, CancellationToken ct = default)
    {
        var list = new List<MessMenuDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.HstHostelAndRoomManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListMessMenus"),
                SqlHelper.Param("@HostelId", SqlDbType.Int, hostelId)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new MessMenuDto
                    {
                        MessMenuId = r.GetInt32("MessMenuId"),
                        HostelId = r.GetInt32OrNull("HostelId"),
                        HostelName = r.GetString("HostelName"),
                        MealPlanName = r.GetString("MealPlanName"),
                        DayOfWeek = r.GetString("DayOfWeek"),
                        MealType = r.GetString("MealType"),
                        MenuItems = r.GetString("MenuItems"),
                        MonthlyFee = r.GetDecimal("MonthlyFee"),
                        Active = r.GetBoolean("active"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertMessMenuAsync(MessMenuUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@MessMenuId", SqlDbType.Int, request.MessMenuId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.HstHostelAndRoomManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertMessMenu"),
                SqlHelper.Param("@HostelId", SqlDbType.Int, request.HostelId),
                outId,
                SqlHelper.Param("@MealPlanName", SqlDbType.NVarChar, request.MealPlanName),
                SqlHelper.Param("@DayOfWeek", SqlDbType.VarChar, request.DayOfWeek),
                SqlHelper.Param("@MealType", SqlDbType.VarChar, request.MealType),
                SqlHelper.Param("@MenuItems", SqlDbType.NVarChar, request.MenuItems),
                SqlHelper.Param("@MonthlyFee", SqlDbType.Decimal, request.MonthlyFee),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DeleteMessMenuAsync(int messMenuId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.HstHostelAndRoomManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteMessMenu"),
                SqlHelper.Param("@MessMenuId", SqlDbType.Int, messMenuId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<HostelOccupancySummaryDto>> GetOccupancySummaryAsync(int? hostelId, CancellationToken ct = default)
    {
        var list = new List<HostelOccupancySummaryDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.HstHostelAndRoomManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "OccupancySummary"),
                SqlHelper.Param("@HostelId", SqlDbType.Int, hostelId)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new HostelOccupancySummaryDto
                    {
                        HostelId = r.GetInt32("HostelId"),
                        HostelName = r.GetString("HostelName"),
                        Gender = r.GetString("Gender"),
                        TotalRooms = r.GetInt32("TotalRooms"),
                        TotalBeds = r.GetInt32("TotalBeds"),
                        OccupiedBeds = r.GetInt32("OccupiedBeds"),
                        VacantBeds = r.GetInt32("VacantBeds")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> AllocateHostelRoomAsync(HostelAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@AllocationId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.HstRoomAllocate,
            [
                SqlHelper.Param("@StudentId", SqlDbType.Int, request.StudentId),
                SqlHelper.Param("@RoomId", SqlDbType.Int, request.RoomId),
                SqlHelper.Param("@FromDate", SqlDbType.Date, request.FromDate.Date),
                SqlHelper.Param("@MessCharge", SqlDbType.Decimal, request.MessCharge),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, request.AcademicYearId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outId
            ],
            ct);
        return outId.Value is null or DBNull ? 0 : (int)outId.Value;
    }

    public async Task<List<HostelAllocationDto>> ListHostelAllocationsAsync(int? studentId, int? hostelId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<HostelAllocationDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.HstAllocationQueryVacateMess,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListAllocations"),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@HostelId", SqlDbType.Int, hostelId),
                SqlHelper.Param("@ActiveOnly", SqlDbType.Bit, activeOnly),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new HostelAllocationDto
                    {
                        AllocationId = r.GetInt32("AllocationId"),
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        StudentName = r.GetString("StudentName"),
                        HostelId = r.GetInt32("HostelId"),
                        HostelName = r.GetString("HostelName"),
                        RoomId = r.GetInt32("RoomId"),
                        Block = r.GetString("Block"),
                        RoomNo = r.GetString("RoomNo"),
                        MonthlyFee = r.GetDecimal("MonthlyFee"),
                        MessCharge = r.GetDecimal("MessCharge"),
                        FromDate = r.GetDateTime("FromDate"),
                        ToDate = r.GetDateTimeOrNull("ToDate")
                    });
                }
            },
            ct);
        return list;
    }

    public Task VacateHostelAsync(int allocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.HstAllocationQueryVacateMess,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Vacate"),
                SqlHelper.Param("@AllocationId", SqlDbType.Int, allocationId),
                SqlHelper.Param("@VacateDate", SqlDbType.Date, vacateDate?.Date),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<int> GenerateMessChargesAsync(GenerateMessChargesRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var count = 0;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.HstAllocationQueryVacateMess,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GenerateMessCharges"),
                SqlHelper.Param("@HostelId", SqlDbType.Int, request.HostelId),
                SqlHelper.Param("@BillingMonth", SqlDbType.Date, request.BillingMonth.Date),
                SqlHelper.Param("@DueDate", SqlDbType.Date, request.DueDate?.Date),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, request.AcademicYearId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                    count = r.GetInt32("DemandsCreated");
            },
            ct);
        return count;
    }

    public async Task<List<TransportRouteDto>> ListRoutesAsync(CancellationToken ct = default)
    {
        var list = new List<TransportRouteDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.TrnNetworkManage,
            [SqlHelper.Param("@Action", SqlDbType.VarChar, "ListRoutes")],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new TransportRouteDto
                    {
                        RouteId = r.GetInt32("RouteId"),
                        Name = r.GetString("Name"),
                        Fare = r.GetDecimal("Fare"),
                        Active = r.GetBoolean("active"),
                        StopCount = r.GetInt32("StopCount"),
                        TotalCapacity = r.GetInt32("TotalCapacity"),
                        ActiveRiders = r.GetInt32("ActiveRiders"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertRouteAsync(TransportRouteUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.InOutParam("@RouteId", SqlDbType.Int, request.RouteId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.TrnNetworkManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertRoute"),
                outId,
                SqlHelper.Param("@Name", SqlDbType.NVarChar, request.Name),
                SqlHelper.Param("@Fare", SqlDbType.Decimal, request.Fare),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outId.Value ?? 0);
    }

    public Task DeleteRouteAsync(int routeId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.TrnNetworkManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteRoute"),
                SqlHelper.Param("@RouteId", SqlDbType.Int, routeId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<TransportStopDto>> ListStopsAsync(int? routeId, CancellationToken ct = default)
    {
        var list = new List<TransportStopDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.TrnNetworkManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListStops"),
                SqlHelper.Param("@RouteId", SqlDbType.Int, routeId)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new TransportStopDto
                    {
                        StopId = r.GetInt32("StopId"),
                        RouteId = r.GetInt32("RouteId"),
                        Name = r.GetString("Name"),
                        Sequence = r.GetInt16("Sequence"),
                        Fare = r.GetDecimal("Fare"),
                        Active = r.GetBoolean("active"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertStopAsync(TransportStopUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outStopId = SqlHelper.InOutParam("@StopId", SqlDbType.Int, request.StopId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.TrnNetworkManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertStop"),
                SqlHelper.Param("@RouteId", SqlDbType.Int, request.RouteId),
                outStopId,
                SqlHelper.Param("@Name", SqlDbType.NVarChar, request.Name),
                SqlHelper.Param("@Sequence", SqlDbType.SmallInt, request.Sequence),
                SqlHelper.Param("@Fare", SqlDbType.Decimal, request.Fare),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outStopId.Value ?? 0);
    }

    public Task DeleteStopAsync(int stopId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.TrnNetworkManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteStop"),
                SqlHelper.Param("@StopId", SqlDbType.Int, stopId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<TransportVehicleDto>> ListVehiclesAsync(CancellationToken ct = default)
    {
        var list = new List<TransportVehicleDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.TrnNetworkManage,
            [SqlHelper.Param("@Action", SqlDbType.VarChar, "ListVehicles")],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new TransportVehicleDto
                    {
                        VehicleId = r.GetInt32("VehicleId"),
                        RegNo = r.GetString("RegNo"),
                        Capacity = r.GetInt16("Capacity"),
                        DriverName = r.GetString("DriverName"),
                        DriverMobile = r.GetString("DriverMobile"),
                        RouteId = r.GetInt32OrNull("RouteId"),
                        RouteName = r.GetStringOrNull("RouteName"),
                        Active = r.GetBoolean("active"),
                        RowVersion = r.GetBytesOrNull("rowVersion")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> UpsertVehicleAsync(TransportVehicleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outVehicleId = SqlHelper.InOutParam("@VehicleId", SqlDbType.Int, request.VehicleId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.TrnNetworkManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertVehicle"),
                SqlHelper.Param("@RouteId", SqlDbType.Int, request.RouteId),
                outVehicleId,
                SqlHelper.Param("@RegNo", SqlDbType.NVarChar, request.RegNo),
                SqlHelper.Param("@Capacity", SqlDbType.SmallInt, request.Capacity),
                SqlHelper.Param("@DriverName", SqlDbType.NVarChar, request.DriverName),
                SqlHelper.Param("@DriverMobile", SqlDbType.NVarChar, request.DriverMobile),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outVehicleId.Value ?? 0);
    }

    public Task DeleteVehicleAsync(int vehicleId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.TrnNetworkManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteVehicle"),
                SqlHelper.Param("@VehicleId", SqlDbType.Int, vehicleId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<int> AllocateTransportRouteAsync(TransportAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@TransportAllocationId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.TrnRouteAllocate,
            [
                SqlHelper.Param("@StudentId", SqlDbType.Int, request.StudentId),
                SqlHelper.Param("@RouteId", SqlDbType.Int, request.RouteId),
                SqlHelper.Param("@StopId", SqlDbType.Int, request.StopId),
                SqlHelper.Param("@FromDate", SqlDbType.Date, request.FromDate.Date),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, request.AcademicYearId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outId
            ],
            ct);
        return outId.Value is null or DBNull ? 0 : (int)outId.Value;
    }

    public async Task<List<TransportAllocationDto>> ListTransportAllocationsAsync(int? routeId, int? studentId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<TransportAllocationDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.TrnAllocationQueryAndVacate,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListAllocations"),
                SqlHelper.Param("@RouteId", SqlDbType.Int, routeId),
                SqlHelper.Param("@StudentId", SqlDbType.Int, studentId),
                SqlHelper.Param("@ActiveOnly", SqlDbType.Bit, activeOnly),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new TransportAllocationDto
                    {
                        TransportAllocationId = r.GetInt32("TransportAllocationId"),
                        StudentId = r.GetInt32("StudentId"),
                        EnrolmentNo = r.GetString("EnrolmentNo"),
                        StudentName = r.GetString("StudentName"),
                        RouteId = r.GetInt32("RouteId"),
                        RouteName = r.GetString("RouteName"),
                        StopId = r.GetInt32("StopId"),
                        StopName = r.GetString("StopName"),
                        Fare = r.GetDecimal("Fare"),
                        FromDate = r.GetDateTime("FromDate"),
                        ToDate = r.GetDateTimeOrNull("ToDate")
                    });
                }
            },
            ct);
        return list;
    }

    public Task VacateTransportAsync(int transportAllocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.TrnAllocationQueryAndVacate,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Vacate"),
                SqlHelper.Param("@TransportAllocationId", SqlDbType.Int, transportAllocationId),
                SqlHelper.Param("@VacateDate", SqlDbType.Date, vacateDate?.Date),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
}
