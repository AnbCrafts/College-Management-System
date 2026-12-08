using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Timetable;
using CMS.Models.Core;
using CMS.Models.Timetable;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/timetable")]
[Authorize]
[RequiresModule("TT")]
public sealed class TimetableController : CmsApiControllerBase
{
    private readonly ITimetableService _tt;

    public TimetableController(ITimetableService tt) => _tt = tt;

    [HttpGet("periods")]
    public async Task<ActionResult<ApiResponse<List<Periods>>>> Periods(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<Periods>>.Ok(await _tt.ListPeriodsAsync(ct), "Periods loaded.", HttpContext.GetTraceId())));

    [HttpPost("periods")]
    [Authorize(Roles = "SA,RG,HOD")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertPeriod([FromBody] PeriodUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _tt.UpsertPeriodAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { periodId = id }, "Period saved.", HttpContext.GetTraceId()));
        });

    [HttpGet("rooms")]
    public async Task<ActionResult<ApiResponse<List<Rooms>>>> Rooms(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<Rooms>>.Ok(await _tt.ListRoomsAsync(ct), "Rooms loaded.", HttpContext.GetTraceId())));

    [HttpPost("rooms")]
    [Authorize(Roles = "SA,RG,HOD")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertRoom([FromBody] RoomUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _tt.UpsertRoomAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { roomId = id }, "Room saved.", HttpContext.GetTraceId()));
        });

    [HttpGet]
    public async Task<ActionResult<ApiResponse<List<TimetableSlotDto>>>> Get(
        [FromQuery] int? academicYearId, [FromQuery] int? sectionId, [FromQuery] int? employeeId, [FromQuery] int? roomId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<TimetableSlotDto>>.Ok(
            await _tt.GetTimetableAsync(academicYearId, sectionId, employeeId, roomId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Timetable loaded.",
            HttpContext.GetTraceId())));

    [HttpPost]
    [Authorize(Roles = "SA,RG,HOD")]
    public async Task<ActionResult<ApiResponse<object>>> Upsert([FromBody] TimetableUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _tt.UpsertEntryAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { entryId = id }, "Timetable slot saved.", HttpContext.GetTraceId()));
        });

    [HttpDelete("{id:int}")]
    [Authorize(Roles = "SA,RG,HOD")]
    public async Task<ActionResult<ApiResponse>> Delete(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _tt.DeleteEntryAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Timetable slot removed.", HttpContext.GetTraceId()));
        });
}
