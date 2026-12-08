using CMS.DataAccess.Repositories;
using CMS.Models.Timetable;

namespace CMS.Business.Modules.Timetable;

public interface ITimetableService
{
    Task<List<Periods>> ListPeriodsAsync(CancellationToken ct = default);
    Task<List<Rooms>> ListRoomsAsync(CancellationToken ct = default);
    Task<int> UpsertPeriodAsync(PeriodUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> UpsertRoomAsync(RoomUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TimetableSlotDto>> GetTimetableAsync(int? academicYearId, int? sectionId, int? employeeId, int? roomId, int userId, string roleCode, CancellationToken ct = default);
    Task<int> UpsertEntryAsync(TimetableUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteEntryAsync(int entryId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class TimetableService : ITimetableService
{
    private readonly ITimetableRepository _repo;

    public TimetableService(ITimetableRepository repo) => _repo = repo;

    public Task<List<Periods>> ListPeriodsAsync(CancellationToken ct = default) => _repo.ListPeriodsAsync(ct);
    public Task<List<Rooms>> ListRoomsAsync(CancellationToken ct = default) => _repo.ListRoomsAsync(ct);

    public Task<int> UpsertPeriodAsync(PeriodUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.UpsertPeriodAsync(request, userId, actingUserName, correlationId, ct);

    public Task<int> UpsertRoomAsync(RoomUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.UpsertRoomAsync(request, userId, actingUserName, correlationId, ct);

    public Task<List<TimetableSlotDto>> GetTimetableAsync(
        int? academicYearId, int? sectionId, int? employeeId, int? roomId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetTimetableAsync(academicYearId, sectionId, employeeId, roomId, userId, roleCode, ct);

    public Task<int> UpsertEntryAsync(
        TimetableUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.UpsertEntryAsync(request, userId, actingUserName, correlationId, ct);

    public Task DeleteEntryAsync(int entryId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteEntryAsync(entryId, userId, actingUserName, correlationId, ct);
}
