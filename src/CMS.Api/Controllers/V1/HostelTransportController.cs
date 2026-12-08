using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.HostelTransport;
using CMS.Models.Core;
using CMS.Models.HostelTransport;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1")]
[Authorize]
public sealed class HostelTransportController : CmsApiControllerBase
{
    private readonly IHostelTransportService _svc;

    public HostelTransportController(IHostelTransportService svc) => _svc = svc;

    // HOSTEL
    [HttpGet("hostels")]
    [Authorize(Roles = "SA,RG,MG,WRD,ACC")]
    [RequiresModule("HST")]
    public async Task<ActionResult<ApiResponse<List<HostelDto>>>> ListHostels(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<HostelDto>>.Ok(await _svc.ListHostelsAsync(ct), "Hostels loaded.", HttpContext.GetTraceId())));

    [HttpPost("hostels")]
    [Authorize(Roles = "SA,WRD")]
    [RequiresModule("HST")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertHostel([FromBody] HostelUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _svc.UpsertHostelAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { hostelId = id }, "Hostel saved.", HttpContext.GetTraceId()));
        });

    [HttpGet("hostels/rooms")]
    [Authorize(Roles = "SA,RG,MG,WRD,ACC")]
    [RequiresModule("HST")]
    public async Task<ActionResult<ApiResponse<List<HostelRoomDto>>>> ListRooms([FromQuery] int? hostelId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<HostelRoomDto>>.Ok(await _svc.ListRoomsAsync(hostelId, ct), "Hostel rooms loaded.", HttpContext.GetTraceId())));

    [HttpPost("hostels/rooms")]
    [Authorize(Roles = "SA,WRD")]
    [RequiresModule("HST")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertRoom([FromBody] HostelRoomUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _svc.UpsertRoomAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { roomId = id }, "Hostel room saved.", HttpContext.GetTraceId()));
        });

    [HttpGet("hostels/occupancy")]
    [Authorize(Roles = "SA,RG,MG,WRD,ACC")]
    [RequiresModule("HST")]
    public async Task<ActionResult<ApiResponse<List<HostelOccupancySummaryDto>>>> Occupancy([FromQuery] int? hostelId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<HostelOccupancySummaryDto>>.Ok(await _svc.GetOccupancySummaryAsync(hostelId, ct), "Occupancy summary loaded.", HttpContext.GetTraceId())));

    [HttpGet("hostels/allocations")]
    [Authorize(Roles = "SA,RG,MG,WRD,ACC,STU,PAR")]
    [RequiresModule("HST")]
    public async Task<ActionResult<ApiResponse<List<HostelAllocationDto>>>> ListHostelAllocations(
        [FromQuery] int? studentId, [FromQuery] int? hostelId, [FromQuery] bool activeOnly = true, CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<List<HostelAllocationDto>>.Ok(
            await _svc.ListHostelAllocationsAsync(studentId, hostelId, activeOnly, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Hostel allocations loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("hostels/allocations")]
    [Authorize(Roles = "SA,WRD")]
    [RequiresModule("HST")]
    public async Task<ActionResult<ApiResponse<object>>> AllocateHostelRoom([FromBody] HostelAllocateRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _svc.AllocateHostelRoomAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/hostels/allocations/{id}", ApiResponse<object>.Ok(new { allocationId = id }, "Hostel bed allocated & initial demand billed.", HttpContext.GetTraceId()));
        });

    [HttpPost("hostels/allocations/{id:int}/vacate")]
    [Authorize(Roles = "SA,WRD")]
    [RequiresModule("HST")]
    public async Task<ActionResult<ApiResponse>> VacateHostel(int id, [FromQuery] DateTime? vacateDate, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _svc.VacateHostelAsync(id, vacateDate, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Hostel allocation vacated.", HttpContext.GetTraceId()));
        });

    [HttpPost("hostels/mess-charges")]
    [Authorize(Roles = "SA,WRD,ACC")]
    [RequiresModule("HST")]
    public async Task<ActionResult<ApiResponse<object>>> GenerateMessCharges([FromBody] GenerateMessChargesRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var count = await _svc.GenerateMessChargesAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { demandsCreated = count }, $"Generated {count} monthly mess demand(s).", HttpContext.GetTraceId()));
        });

    // TRANSPORT
    [HttpGet("transport/routes")]
    [Authorize(Roles = "SA,RG,MG,WRD,ACC,STU,PAR")]
    [RequiresModule("TRN")]
    public async Task<ActionResult<ApiResponse<List<TransportRouteDto>>>> ListRoutes(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<TransportRouteDto>>.Ok(await _svc.ListRoutesAsync(ct), "Routes loaded.", HttpContext.GetTraceId())));

    [HttpPost("transport/routes")]
    [Authorize(Roles = "SA,WRD")]
    [RequiresModule("TRN")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertRoute([FromBody] TransportRouteUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _svc.UpsertRouteAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { routeId = id }, "Route saved.", HttpContext.GetTraceId()));
        });

    [HttpGet("transport/stops")]
    [Authorize(Roles = "SA,RG,MG,WRD,ACC,STU,PAR")]
    [RequiresModule("TRN")]
    public async Task<ActionResult<ApiResponse<List<TransportStopDto>>>> ListStops([FromQuery] int? routeId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<TransportStopDto>>.Ok(await _svc.ListStopsAsync(routeId, ct), "Stops loaded.", HttpContext.GetTraceId())));

    [HttpPost("transport/stops")]
    [Authorize(Roles = "SA,WRD")]
    [RequiresModule("TRN")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertStop([FromBody] TransportStopUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _svc.UpsertStopAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { stopId = id }, "Stop saved.", HttpContext.GetTraceId()));
        });

    [HttpGet("transport/vehicles")]
    [Authorize(Roles = "SA,RG,MG,WRD")]
    [RequiresModule("TRN")]
    public async Task<ActionResult<ApiResponse<List<TransportVehicleDto>>>> ListVehicles(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<TransportVehicleDto>>.Ok(await _svc.ListVehiclesAsync(ct), "Vehicles loaded.", HttpContext.GetTraceId())));

    [HttpPost("transport/vehicles")]
    [Authorize(Roles = "SA,WRD")]
    [RequiresModule("TRN")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertVehicle([FromBody] TransportVehicleUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _svc.UpsertVehicleAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { vehicleId = id }, "Vehicle saved.", HttpContext.GetTraceId()));
        });

    [HttpGet("transport/allocations")]
    [Authorize(Roles = "SA,RG,MG,WRD,ACC,STU,PAR")]
    [RequiresModule("TRN")]
    public async Task<ActionResult<ApiResponse<List<TransportAllocationDto>>>> ListTransportAllocations(
        [FromQuery] int? routeId, [FromQuery] int? studentId, [FromQuery] bool activeOnly = true, CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<List<TransportAllocationDto>>.Ok(
            await _svc.ListTransportAllocationsAsync(routeId, studentId, activeOnly, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Transport allocations loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("transport/allocations")]
    [Authorize(Roles = "SA,WRD")]
    [RequiresModule("TRN")]
    public async Task<ActionResult<ApiResponse<object>>> AllocateTransport([FromBody] TransportAllocateRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _svc.AllocateTransportRouteAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/transport/allocations/{id}", ApiResponse<object>.Ok(new { transportAllocationId = id }, "Transport pass allocated & fare billed.", HttpContext.GetTraceId()));
        });

    [HttpPost("transport/allocations/{id:int}/vacate")]
    [Authorize(Roles = "SA,WRD")]
    [RequiresModule("TRN")]
    public async Task<ActionResult<ApiResponse>> VacateTransport(int id, [FromQuery] DateTime? vacateDate, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _svc.VacateTransportAsync(id, vacateDate, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Transport allocation vacated.", HttpContext.GetTraceId()));
        });
}
