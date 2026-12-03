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

    Task<BookIssueCreatedDto> IssueBookAsync(BookIssueRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<BookReturnResultDto> ReturnBookAsync(int issueId, BookReturnRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<LibraryIssueDto> RenewIssueAsync(int issueId, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<LibraryIssueDto>> ListMemberIssuesAsync(int? memberId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<LibraryFineDto>> ListFinesAsync(int? memberId, string? statusFilter, int userId, string roleCode, CancellationToken ct = default);

    Task<List<LibraryReservationDto>> ListReservationsAsync(int? bookId, int? memberId, CancellationToken ct = default);
    Task<int> CreateReservationAsync(CreateReservationRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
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

    public Task<List<LibraryReservationDto>> ListReservationsAsync(int? bookId, int? memberId, CancellationToken ct = default) =>
        _repo.ListReservationsAsync(bookId, memberId, ct);

    public Task<int> CreateReservationAsync(CreateReservationRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.BookId <= 0 || request.MemberId <= 0)
            throw DomainException.Validation("BookId and MemberId are required.", "RESERVATION_INVALID");
        return _repo.CreateReservationAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task CancelReservationAsync(int reservationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.CancelReservationAsync(reservationId, userId, actingUserName, correlationId, ct);
}
