using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Portal;

namespace CMS.Business.Modules.Portal;

public interface IPortalService
{
    Task<List<PortalWardDto>> GetWardsAsync(int userId, string roleCode, CancellationToken ct = default);
    Task<PortalDashboardDto> GetDashboardAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<PortalDownloadsDto> GetDownloadsAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<PagedResult<ProfileUpdateRequestDto>> ListProfileUpdateQueueAsync(string? statusFilter, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default);
    Task<List<ProfileUpdateRequestDto>> ListProfileUpdatesByStudentAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<int> SubmitProfileUpdateAsync(SubmitProfileUpdateRequestDto request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideProfileUpdateAsync(int requestId, DecideProfileUpdateRequestDto request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteProfileUpdateAsync(int requestId, int userId, string roleCode, string actingUserName, CancellationToken ct = default);
}

public sealed class PortalService : IPortalService
{
    private static readonly HashSet<string> AllowedFields = new(StringComparer.OrdinalIgnoreCase)
    {
        "Mobile", "Email", "Address", "PhotoPath", "GuardianMobile", "GuardianEmail"
    };

    private readonly IPortalRepository _repo;

    public PortalService(IPortalRepository repo) => _repo = repo;

    public async Task<List<PortalWardDto>> GetWardsAsync(int userId, string roleCode, CancellationToken ct = default)
    {
        if (roleCode == "PAR")
            return await _repo.GetWardsAsync(userId, roleCode, ct);

        if (roleCode == "STU")
        {
            var dash = await _repo.GetDashboardAsync(null, userId, roleCode, ct);
            if (dash.Student is null) return [];
            return
            [
                new PortalWardDto
                {
                    StudentId = dash.Student.StudentId,
                    EnrolmentNo = dash.Student.EnrolmentNo,
                    StudentName = dash.Student.StudentName,
                    ProgramCode = dash.Student.ProgramCode,
                    ProgramName = dash.Student.ProgramName,
                    CurrentSemesterNo = dash.Student.CurrentSemesterNo,
                    SectionName = dash.Student.SectionName,
                    IsPrimary = true
                }
            ];
        }

        return [];
    }

    public Task<PortalDashboardDto> GetDashboardAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetDashboardAsync(studentId, userId, roleCode, ct);

    public Task<PortalDownloadsDto> GetDownloadsAsync(int? studentId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.GetDownloadsAsync(studentId, userId, roleCode, ct);

    public Task<PagedResult<ProfileUpdateRequestDto>> ListProfileUpdateQueueAsync(
        string? statusFilter, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListProfileUpdateQueueAsync(statusFilter, paging, userId, roleCode, ct);

    public async Task<List<ProfileUpdateRequestDto>> ListProfileUpdatesByStudentAsync(
        int? studentId, int userId, string roleCode, CancellationToken ct = default)
    {
        var resolvedId = await ResolveStudentIdAsync(studentId, userId, roleCode, ct);
        return await _repo.ListProfileUpdatesByStudentAsync(resolvedId, userId, roleCode, ct);
    }

    public async Task<int> SubmitProfileUpdateAsync(
        SubmitProfileUpdateRequestDto request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.FieldName) || !AllowedFields.Contains(request.FieldName.Trim()))
            throw DomainException.Validation("FieldName must be Mobile, Email, Address, PhotoPath, GuardianMobile, or GuardianEmail.", "FIELD_NOT_ALLOWED", nameof(request.FieldName));
        if (string.IsNullOrWhiteSpace(request.NewValue))
            throw DomainException.Validation("NewValue is required.", "NEW_VALUE_REQUIRED", nameof(request.NewValue));

        var resolvedId = await ResolveStudentIdAsync(request.StudentId, userId, roleCode, ct);
        return await _repo.SubmitProfileUpdateAsync(resolvedId, request, userId, roleCode, actingUserName, correlationId, ct);
    }

    public Task DecideProfileUpdateAsync(
        int requestId, DecideProfileUpdateRequestDto request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.Decision is "Rejected" && string.IsNullOrWhiteSpace(request.ReviewRemarks))
            throw DomainException.Validation("ReviewRemarks is required when rejecting a profile update request.", "REVIEW_REMARKS_REQUIRED");
        return _repo.DecideProfileUpdateAsync(requestId, request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteProfileUpdateAsync(
        int requestId, int userId, string roleCode, string actingUserName, CancellationToken ct = default) =>
        _repo.DeleteProfileUpdateAsync(requestId, userId, roleCode, actingUserName, ct);

    private async Task<int> ResolveStudentIdAsync(int? studentId, int userId, string roleCode, CancellationToken ct)
    {
        if (roleCode == "PAR" || roleCode == "STU")
        {
            var dash = await _repo.GetDashboardAsync(studentId, userId, roleCode, ct);
            if (dash.Student is not null)
                return dash.Student.StudentId;
        }

        if (studentId is > 0)
            return studentId.Value;

        throw DomainException.Validation("StudentId could not be resolved for the caller.", "STUDENT_ID_REQUIRED");
    }
}
