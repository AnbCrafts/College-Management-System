using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.HostelTransport;

namespace CMS.Business.Modules.HostelTransport;

public interface IHostelTransportService
{
    Task<List<HostelDto>> ListHostelsAsync(CancellationToken ct = default);
    Task<int> UpsertHostelAsync(HostelUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteHostelAsync(int hostelId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<HostelRoomDto>> ListRoomsAsync(int? hostelId, CancellationToken ct = default);
    Task<int> UpsertRoomAsync(HostelRoomUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<HostelOccupancySummaryDto>> GetOccupancySummaryAsync(int? hostelId, CancellationToken ct = default);
    Task<int> AllocateHostelRoomAsync(HostelAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<HostelAllocationDto>> ListHostelAllocationsAsync(int? studentId, int? hostelId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default);
    Task VacateHostelAsync(int allocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> GenerateMessChargesAsync(GenerateMessChargesRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<TransportRouteDto>> ListRoutesAsync(CancellationToken ct = default);
    Task<int> UpsertRouteAsync(TransportRouteUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TransportStopDto>> ListStopsAsync(int? routeId, CancellationToken ct = default);
    Task<int> UpsertStopAsync(TransportStopUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TransportVehicleDto>> ListVehiclesAsync(CancellationToken ct = default);
    Task<int> UpsertVehicleAsync(TransportVehicleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> AllocateTransportRouteAsync(TransportAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TransportAllocationDto>> ListTransportAllocationsAsync(int? routeId, int? studentId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default);
    Task VacateTransportAsync(int transportAllocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class HostelTransportService : IHostelTransportService
{
    private readonly IHostelTransportRepository _repo;

    public HostelTransportService(IHostelTransportRepository repo) => _repo = repo;

    public Task<List<HostelDto>> ListHostelsAsync(CancellationToken ct = default) => _repo.ListHostelsAsync(ct);

    public Task<int> UpsertHostelAsync(HostelUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Name))
            throw DomainException.Validation("Hostel name is required.", "HOSTEL_NAME_REQUIRED");
        return _repo.UpsertHostelAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteHostelAsync(int hostelId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteHostelAsync(hostelId, userId, actingUserName, correlationId, ct);

    public Task<List<HostelRoomDto>> ListRoomsAsync(int? hostelId, CancellationToken ct = default) =>
        _repo.ListRoomsAsync(hostelId, ct);

    public Task<int> UpsertRoomAsync(HostelRoomUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.HostelId <= 0 || string.IsNullOrWhiteSpace(request.RoomNo) || request.BedCapacity == 0)
            throw DomainException.Validation("Hostel, RoomNo, and positive BedCapacity are required.", "HOSTEL_ROOM_INVALID");
        return _repo.UpsertRoomAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<HostelOccupancySummaryDto>> GetOccupancySummaryAsync(int? hostelId, CancellationToken ct = default) =>
        _repo.GetOccupancySummaryAsync(hostelId, ct);

    public Task<int> AllocateHostelRoomAsync(HostelAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.StudentId <= 0 || request.RoomId <= 0 || request.MessCharge < 0)
            throw DomainException.Validation("Valid StudentId, RoomId, and non-negative MessCharge are required.", "HOSTEL_ALLOC_INVALID");
        return _repo.AllocateHostelRoomAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<HostelAllocationDto>> ListHostelAllocationsAsync(int? studentId, int? hostelId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListHostelAllocationsAsync(studentId, hostelId, activeOnly, userId, roleCode, ct);

    public Task VacateHostelAsync(int allocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.VacateHostelAsync(allocationId, vacateDate, userId, actingUserName, correlationId, ct);

    public Task<int> GenerateMessChargesAsync(GenerateMessChargesRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.GenerateMessChargesAsync(request, userId, actingUserName, correlationId, ct);

    public Task<List<TransportRouteDto>> ListRoutesAsync(CancellationToken ct = default) =>
        _repo.ListRoutesAsync(ct);

    public Task<int> UpsertRouteAsync(TransportRouteUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Name) || request.Fare < 0)
            throw DomainException.Validation("Route Name and non-negative Fare are required.", "ROUTE_INVALID");
        return _repo.UpsertRouteAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<TransportStopDto>> ListStopsAsync(int? routeId, CancellationToken ct = default) =>
        _repo.ListStopsAsync(routeId, ct);

    public Task<int> UpsertStopAsync(TransportStopUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.RouteId <= 0 || string.IsNullOrWhiteSpace(request.Name) || request.Fare < 0)
            throw DomainException.Validation("RouteId, Stop Name, and non-negative Fare are required.", "STOP_INVALID");
        return _repo.UpsertStopAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<TransportVehicleDto>> ListVehiclesAsync(CancellationToken ct = default) =>
        _repo.ListVehiclesAsync(ct);

    public Task<int> UpsertVehicleAsync(TransportVehicleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.RegNo) || request.Capacity <= 0)
            throw DomainException.Validation("Vehicle RegNo and positive Capacity are required.", "VEHICLE_INVALID");
        return _repo.UpsertVehicleAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<int> AllocateTransportRouteAsync(TransportAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.StudentId <= 0 || request.RouteId <= 0 || request.StopId <= 0)
            throw DomainException.Validation("Valid StudentId, RouteId, and StopId are required.", "TRANSPORT_ALLOC_INVALID");
        return _repo.AllocateTransportRouteAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<TransportAllocationDto>> ListTransportAllocationsAsync(int? routeId, int? studentId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListTransportAllocationsAsync(routeId, studentId, activeOnly, userId, roleCode, ct);

    public Task VacateTransportAsync(int transportAllocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.VacateTransportAsync(transportAllocationId, vacateDate, userId, actingUserName, correlationId, ct);
}
