using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Faculty;

namespace CMS.Business.Modules.Faculty;

public interface IFacultyService
{
    Task<PagedResult<EmployeeListItemDto>> ListEmployeesAsync(int? departmentId, string? search, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default);
    Task<int> CreateEmployeeAsync(EmployeeCreateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<SubjectAllocationViewDto>> ListAllocationsAsync(int? academicYearId, int? departmentId, int userId, string roleCode, CancellationToken ct = default);
    Task<int> AssignAllocationAsync(SubjectAllocationRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteAllocationAsync(int allocationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<LeaveTypes>> ListLeaveTypesAsync(CancellationToken ct = default);
    Task<List<LeaveApplicationViewDto>> ListLeavesAsync(string? status, int userId, string roleCode, CancellationToken ct = default);
    Task<int> ApplyLeaveAsync(LeaveApplyRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideLeaveAsync(int leaveId, LeaveDecideRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class FacultyService : IFacultyService
{
    private readonly IFacultyRepository _repo;

    public FacultyService(IFacultyRepository repo) => _repo = repo;

    public Task<PagedResult<EmployeeListItemDto>> ListEmployeesAsync(
        int? departmentId, string? search, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListEmployeesAsync(departmentId, search, paging, userId, roleCode, ct);

    public Task<int> CreateEmployeeAsync(
        EmployeeCreateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.CreateEmployeeAsync(request, userId, actingUserName, correlationId, ct);

    public Task<List<SubjectAllocationViewDto>> ListAllocationsAsync(
        int? academicYearId, int? departmentId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListAllocationsAsync(academicYearId, departmentId, userId, roleCode, ct);

    public Task<int> AssignAllocationAsync(
        SubjectAllocationRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.AssignAllocationAsync(request, userId, actingUserName, correlationId, ct);

    public Task DeleteAllocationAsync(int allocationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteAllocationAsync(allocationId, userId, actingUserName, correlationId, ct);

    public Task<List<LeaveTypes>> ListLeaveTypesAsync(CancellationToken ct = default) =>
        _repo.ListLeaveTypesAsync(ct);

    public Task<List<LeaveApplicationViewDto>> ListLeavesAsync(string? status, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListLeavesAsync(status, userId, roleCode, ct);

    public Task<int> ApplyLeaveAsync(
        LeaveApplyRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.ApplyLeaveAsync(request, userId, actingUserName, correlationId, ct);

    public Task DecideLeaveAsync(
        int leaveId, LeaveDecideRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DecideLeaveAsync(leaveId, request, userId, roleCode, actingUserName, correlationId, ct);
}
