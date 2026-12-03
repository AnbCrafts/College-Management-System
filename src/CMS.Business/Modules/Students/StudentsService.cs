using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Students;

namespace CMS.Business.Modules.Students;

public interface IStudentsService
{
    Task<PagedResult<StudentListItemDto>> SearchStudentsAsync(StudentSearchFilter filter, int userId, string roleCode, CancellationToken ct = default);
    Task<Student360Dto> GetStudent360Async(int studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<PromotionEvaluationRowDto>> ExecutePromotionAsync(PromotionExecuteRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateStatusAsync(int studentId, StudentStatusUpdateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class StudentsService : IStudentsService
{
    private readonly IStudentsRepository _repo;

    public StudentsService(IStudentsRepository repo) => _repo = repo;

    public Task<PagedResult<StudentListItemDto>> SearchStudentsAsync(
        StudentSearchFilter filter, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.SearchStudentsAsync(filter, userId, roleCode, ct);

    public async Task<Student360Dto> GetStudent360Async(
        int studentId, int userId, string roleCode, CancellationToken ct = default) =>
        await _repo.GetStudent360Async(studentId, userId, roleCode, ct)
        ?? throw DomainException.NotFound("Student not found.");

    public Task<List<PromotionEvaluationRowDto>> ExecutePromotionAsync(
        PromotionExecuteRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.StudentIds.Count == 0)
            throw DomainException.Validation("Select at least one student for promotion evaluation.", "NO_STUDENTS_SELECTED");

        return _repo.ExecutePromotionAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task UpdateStatusAsync(
        int studentId, StudentStatusUpdateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.UpdateStatusAsync(studentId, request.Status, request.Remarks, userId, actingUserName, correlationId, ct);
}
