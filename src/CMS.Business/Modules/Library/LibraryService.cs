using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Library;

namespace CMS.Business.Modules.Library;

public interface ILibraryService
{
    Task<PagedResult<LibraryBookOpacDto>> SearchOpacAsync(string? search, string? category, bool availableOnly, PagedRequest paging, CancellationToken ct = default);
    Task<LibraryBookDetailDto> GetBookDetailAsync(int bookId, CancellationToken ct = default);
    Task<int> UpsertBookAsync(BookUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteBookAsync(int bookId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> UpsertCopyAsync(BookCopyUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteCopyAsync(int copyId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<LibraryAvailableCopyDto>> ListAvailableCopiesAsync(int? bookId, string? search, CancellationToken ct = default);

    Task<BookIssueCreatedDto> IssueBookAsync(BookIssueRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<BookReturnResultDto> ReturnBookAsync(int issueId, BookReturnRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<LibraryIssueDto> RenewIssueAsync(int issueId, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<LibraryIssueDto>> ListMemberIssuesAsync(int? memberId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<LibraryFineDto>> ListFinesAsync(int? memberId, string? statusFilter, int userId, string roleCode, CancellationToken ct = default);
    Task UpdateFineStatusAsync(int fineId, string status, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<LibraryMemberDto>> ListMembersAsync(string? memberType, string? search, CancellationToken ct = default);
    Task<List<LibraryMemberCandidateDto>> ListMemberCandidatesAsync(string? search, CancellationToken ct = default);
    Task<LibraryMemberDto?> GetOrEnsureMyMemberAsync(int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> EnrollMemberAsync(EnrollLibraryMemberRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<LibraryReservationDto>> ListReservationsAsync(int? bookId, int? memberId, int userId = 1, string roleCode = "LIB", CancellationToken ct = default);
    Task<int> CreateReservationAsync(CreateReservationRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task CancelReservationAsync(int reservationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class LibraryService : ILibraryService
{
    private readonly ILibraryRepository _repo;

    public LibraryService(ILibraryRepository repo) => _repo = repo;

    public Task<PagedResult<LibraryBookOpacDto>> SearchOpacAsync(string? search, string? category, bool availableOnly, PagedRequest paging, CancellationToken ct = default) =>
        _repo.SearchOpacAsync(search, category, availableOnly, paging, ct);

    public async Task<LibraryBookDetailDto> GetBookDetailAsync(int bookId, CancellationToken ct = default) =>
        await _repo.GetBookDetailAsync(bookId, ct) ?? throw DomainException.NotFound("Book not found.");

    public Task<int> UpsertBookAsync(BookUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Title) || string.IsNullOrWhiteSpace(request.Author))
            throw DomainException.Validation("Book Title and Author are required.", "BOOK_INVALID");
        return _repo.UpsertBookAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteBookAsync(int bookId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteBookAsync(bookId, userId, actingUserName, correlationId, ct);

    public Task<int> UpsertCopyAsync(BookCopyUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.BookId <= 0 || string.IsNullOrWhiteSpace(request.Barcode) || string.IsNullOrWhiteSpace(request.RackLocation))
            throw DomainException.Validation("BookId, Barcode, and RackLocation are required.", "COPY_INVALID");
        return _repo.UpsertCopyAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteCopyAsync(int copyId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteCopyAsync(copyId, userId, actingUserName, correlationId, ct);

    public Task<List<LibraryAvailableCopyDto>> ListAvailableCopiesAsync(int? bookId, string? search, CancellationToken ct = default) =>
        _repo.ListAvailableCopiesAsync(bookId, search, ct);

    public Task<BookIssueCreatedDto> IssueBookAsync(BookIssueRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.CopyId <= 0 || request.MemberId <= 0)
            throw DomainException.Validation("CopyId and MemberId are required.", "ISSUE_INVALID");
        if (request.DueDate.Date < DateTime.UtcNow.Date)
            throw DomainException.Validation("DueDate cannot be in the past.", "INVALID_DUE_DATE");
        return _repo.IssueBookAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<BookReturnResultDto> ReturnBookAsync(int issueId, BookReturnRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.DailyFineRate < 0 || request.PenaltyAmount < 0)
            throw DomainException.Validation("Fine rate and penalty cannot be negative.", "FINE_NEGATIVE");
        return _repo.ReturnBookAsync(issueId, request, userId, actingUserName, correlationId, ct);
    }

    public Task<LibraryIssueDto> RenewIssueAsync(int issueId, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.RenewIssueAsync(issueId, userId, roleCode, actingUserName, correlationId, ct);

    public Task<List<LibraryIssueDto>> ListMemberIssuesAsync(int? memberId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListMemberIssuesAsync(memberId, userId, roleCode, ct);

    public Task<List<LibraryFineDto>> ListFinesAsync(int? memberId, string? statusFilter, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListFinesAsync(memberId, statusFilter, userId, roleCode, ct);

    public Task UpdateFineStatusAsync(int fineId, string status, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (fineId <= 0 || (status != "Paid" && status != "Waived"))
            throw DomainException.Validation("FineId and valid Status (Paid or Waived) are required.", "FINE_STATUS_INVALID");
        return _repo.UpdateFineStatusAsync(fineId, status, userId, actingUserName, correlationId, ct);
    }

    public Task<List<LibraryMemberDto>> ListMembersAsync(string? memberType, string? search, CancellationToken ct = default) =>
        _repo.ListMembersAsync(memberType, search, ct);

    public Task<List<LibraryMemberCandidateDto>> ListMemberCandidatesAsync(string? search, CancellationToken ct = default) =>
        _repo.ListMemberCandidatesAsync(search, ct);

    public Task<LibraryMemberDto?> GetOrEnsureMyMemberAsync(int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.GetOrEnsureMyMemberAsync(userId, roleCode, actingUserName, correlationId, ct);

    public Task<int> EnrollMemberAsync(EnrollLibraryMemberRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.MemberType != "Student" && request.MemberType != "Faculty")
            throw DomainException.Validation("MemberType must be Student or Faculty.", "MEMBER_INVALID");
        if (request.MemberType == "Student" && (request.StudentId ?? 0) <= 0)
            throw DomainException.Validation("StudentId is required for Student member.", "MEMBER_INVALID");
        if (request.MemberType == "Faculty" && (request.EmployeeId ?? 0) <= 0)
            throw DomainException.Validation("EmployeeId is required for Faculty member.", "MEMBER_INVALID");
        return _repo.EnrollMemberAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<LibraryReservationDto>> ListReservationsAsync(int? bookId, int? memberId, int userId = 1, string roleCode = "LIB", CancellationToken ct = default) =>
        _repo.ListReservationsAsync(bookId, memberId, userId, roleCode, ct);

    public async Task<int> CreateReservationAsync(CreateReservationRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.BookId <= 0)
            throw DomainException.Validation("BookId is required.", "RESERVATION_INVALID");

        var memberId = request.MemberId;
        if (memberId <= 0 && (roleCode == "STU" || roleCode == "FAC"))
        {
            var myMember = await _repo.GetOrEnsureMyMemberAsync(userId, roleCode, actingUserName, correlationId, ct);
            memberId = myMember?.MemberId ?? 0;
        }

        if (memberId <= 0)
            throw DomainException.Validation("MemberId is required (no active library membership found).", "RESERVATION_INVALID");

        return await _repo.CreateReservationAsync(new CreateReservationRequest { BookId = request.BookId, MemberId = memberId }, userId, actingUserName, correlationId, ct);
    }

    public Task CancelReservationAsync(int reservationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.CancelReservationAsync(reservationId, userId, actingUserName, correlationId, ct);
}
