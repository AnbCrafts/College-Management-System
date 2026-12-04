using System.Data;
using CMS.DataAccess.Core;
using CMS.Models.Core;
using CMS.Models.Library;

namespace CMS.DataAccess.Repositories;

public interface ILibraryRepository
{
    Task<PagedResult<LibraryBookOpacDto>> SearchOpacAsync(string? search, string? category, bool availableOnly, PagedRequest paging, CancellationToken ct = default);
    Task<LibraryBookDetailDto?> GetBookDetailAsync(int bookId, CancellationToken ct = default);
    Task<int> UpsertBookAsync(BookUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteBookAsync(int bookId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> UpsertCopyAsync(BookCopyUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteCopyAsync(int copyId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<BookIssueCreatedDto> IssueBookAsync(BookIssueRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<BookReturnResultDto> ReturnBookAsync(int issueId, BookReturnRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<LibraryIssueDto> RenewIssueAsync(int issueId, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<LibraryIssueDto>> ListMemberIssuesAsync(int? memberId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<LibraryFineDto>> ListFinesAsync(int? memberId, string? statusFilter, int userId, string roleCode, CancellationToken ct = default);
    Task UpdateFineStatusAsync(int fineId, string newStatus, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<LibraryAvailableCopyDto>> ListAvailableCopiesAsync(int? bookId, string? search, CancellationToken ct = default);
    Task<List<LibraryMemberDto>> ListMembersAsync(string? memberType, string? search, CancellationToken ct = default);
    Task<List<LibraryMemberCandidateDto>> ListMemberCandidatesAsync(string? search, CancellationToken ct = default);
    Task<LibraryMemberDto?> GetOrEnsureMyMemberAsync(int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> EnrollMemberAsync(EnrollLibraryMemberRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<LibraryReservationDto>> ListReservationsAsync(int? bookId, int? memberId, int userId = 1, string roleCode = "LIB", CancellationToken ct = default);
    Task<int> CreateReservationAsync(CreateReservationRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task CancelReservationAsync(int reservationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class LibraryRepository : ILibraryRepository
{
    private readonly SqlHelper _sql;

    public LibraryRepository(SqlHelper sql) => _sql = sql;

    public async Task<PagedResult<LibraryBookOpacDto>> SearchOpacAsync(string? search, string? category, bool availableOnly, PagedRequest paging, CancellationToken ct = default)
    {
        var items = new List<LibraryBookOpacDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibCatalogManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "SearchOpac"),
                SqlHelper.Param("@Search", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(search) ? null : search.Trim()),
                SqlHelper.Param("@Category", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(category) ? null : category.Trim()),
                SqlHelper.Param("@AvailableOnly", SqlDbType.Bit, availableOnly),
                SqlHelper.Param("@PageNo", SqlDbType.Int, paging.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, paging.PageSize),
                total
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    items.Add(new LibraryBookOpacDto
                    {
                        BookId = r.GetInt32("BookId"),
                        Isbn = r.GetStringOrNull("Isbn"),
                        Title = r.GetString("Title"),
                        Author = r.GetString("Author"),
                        Publisher = r.GetStringOrNull("Publisher"),
                        Category = r.GetString("Category"),
                        Edition = r.GetStringOrNull("Edition"),
                        Type = r.GetString("Type"),
                        TotalCopies = r.GetInt32("TotalCopies"),
                        AvailableCopies = r.GetInt32("AvailableCopies")
                    });
                }
            },
            ct);

        return new PagedResult<LibraryBookOpacDto>
        {
            Items = items,
            Page = paging.Page,
            PageSize = paging.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<LibraryBookDetailDto?> GetBookDetailAsync(int bookId, CancellationToken ct = default)
    {
        LibraryBookDetailDto? dto = null;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibCatalogManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetBookDetail"),
                SqlHelper.Param("@BookId", SqlDbType.Int, bookId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto = new LibraryBookDetailDto
                    {
                        Book = new Books
                        {
                            BookId = r.GetInt32("BookId"),
                            Isbn = r.GetStringOrNull("Isbn"),
                            Title = r.GetString("Title"),
                            Author = r.GetString("Author"),
                            Publisher = r.GetStringOrNull("Publisher"),
                            Category = r.GetString("Category"),
                            Edition = r.GetStringOrNull("Edition")
                        }
                    };
                }
                if (dto is not null && await r.NextResultAsync(token))
                {
                    while (await r.ReadAsync(token))
                    {
                        dto.Copies.Add(new LibraryBookCopyDto
                        {
                            CopyId = r.GetInt32("CopyId"),
                            BookId = r.GetInt32("BookId"),
                            Barcode = r.GetString("Barcode"),
                            RackLocation = r.GetString("RackLocation"),
                            Status = r.GetString("Status"),
                            RowVersion = r.GetBytesOrNull("rowVersion")
                        });
                    }
                }
            },
            ct);
        return dto;
    }

    public async Task<int> UpsertBookAsync(BookUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outBookId = SqlHelper.InOutParam("@BookId", SqlDbType.Int, request.BookId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.LibCatalogManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertBook"),
                outBookId,
                SqlHelper.Param("@Isbn", SqlDbType.NVarChar, request.Isbn),
                SqlHelper.Param("@Title", SqlDbType.NVarChar, request.Title),
                SqlHelper.Param("@Author", SqlDbType.NVarChar, request.Author),
                SqlHelper.Param("@Publisher", SqlDbType.NVarChar, request.Publisher),
                SqlHelper.Param("@Category", SqlDbType.NVarChar, request.Category),
                SqlHelper.Param("@Edition", SqlDbType.NVarChar, request.Edition),
                SqlHelper.Param("@Type", SqlDbType.VarChar, request.Type),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outBookId.Value ?? 0);
    }

    public Task DeleteBookAsync(int bookId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.LibCatalogManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteBook"),
                SqlHelper.Param("@BookId", SqlDbType.Int, bookId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<int> UpsertCopyAsync(BookCopyUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outCopyId = SqlHelper.InOutParam("@CopyId", SqlDbType.Int, request.CopyId);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.LibCatalogManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpsertCopy"),
                SqlHelper.Param("@BookId", SqlDbType.Int, request.BookId),
                outCopyId,
                SqlHelper.Param("@Barcode", SqlDbType.NVarChar, request.Barcode),
                SqlHelper.Param("@RackLocation", SqlDbType.NVarChar, request.RackLocation),
                SqlHelper.Param("@CopyStatus", SqlDbType.VarChar, request.CopyStatus),
                SqlHelper.Param("@RowVer", SqlDbType.Binary, request.RowVersion),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)(outCopyId.Value ?? 0);
    }

    public Task DeleteCopyAsync(int copyId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.LibCatalogManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "DeleteCopy"),
                SqlHelper.Param("@CopyId", SqlDbType.Int, copyId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<BookIssueCreatedDto> IssueBookAsync(BookIssueRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outIssueId = SqlHelper.OutputParam("@IssueId", SqlDbType.Int);
        var dto = new BookIssueCreatedDto { DueDate = request.DueDate.Date };
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibBookIssue,
            [
                SqlHelper.Param("@CopyId", SqlDbType.Int, request.CopyId),
                SqlHelper.Param("@MemberId", SqlDbType.Int, request.MemberId),
                SqlHelper.Param("@DueDate", SqlDbType.Date, request.DueDate.Date),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outIssueId
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto.IssueId = r.GetInt32("IssueId");
                    dto.DueDate = r.GetDateTime("DueDate");
                }
            },
            ct);
        if (dto.IssueId == 0 && outIssueId.Value is int id) dto.IssueId = id;
        return dto;
    }

    public async Task<BookReturnResultDto> ReturnBookAsync(int issueId, BookReturnRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outFine = SqlHelper.OutputParam("@FineAmount", SqlDbType.Decimal);
        outFine.Precision = 12;
        outFine.Scale = 2;
        var res = new BookReturnResultDto { IssueId = issueId };

        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibBookReturn,
            [
                SqlHelper.Param("@IssueId", SqlDbType.Int, issueId),
                SqlHelper.Param("@ReturnDate", SqlDbType.Date, request.ReturnDate?.Date),
                SqlHelper.Param("@IsLost", SqlDbType.Bit, request.IsLost),
                SqlHelper.Param("@IsDamaged", SqlDbType.Bit, request.IsDamaged),
                SqlHelper.Param("@DailyFineRate", SqlDbType.Decimal, request.DailyFineRate),
                SqlHelper.Param("@PenaltyAmount", SqlDbType.Decimal, request.PenaltyAmount),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outFine
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    res.FineAmount = r.GetDecimal("FineAmount");
                    res.DemandId = r.GetInt64OrNull("DemandId");
                }
            },
            ct);
        return res;
    }

    public async Task<LibraryIssueDto> RenewIssueAsync(int issueId, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var dto = new LibraryIssueDto { IssueId = issueId };
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibIssueRenewAndQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Renew"),
                SqlHelper.Param("@IssueId", SqlDbType.Int, issueId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                {
                    dto.DueDate = r.GetDateTime("DueDate");
                    dto.RenewCount = r.GetByte("RenewCount");
                }
            },
            ct);
        return dto;
    }

    public async Task<List<LibraryIssueDto>> ListMemberIssuesAsync(int? memberId, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<LibraryIssueDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibIssueRenewAndQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListMemberIssues"),
                SqlHelper.Param("@MemberId", SqlDbType.Int, memberId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new LibraryIssueDto
                    {
                        IssueId = r.GetInt32("IssueId"),
                        CopyId = r.GetInt32("CopyId"),
                        Barcode = r.GetString("Barcode"),
                        BookId = r.GetInt32("BookId"),
                        Title = r.GetString("Title"),
                        Author = r.GetString("Author"),
                        MemberId = r.GetInt32("MemberId"),
                        MemberType = r.GetString("MemberType"),
                        MemberName = r.GetString("MemberName"),
                        MemberCode = r.GetString("MemberCode"),
                        IssueDate = r.GetDateTime("IssueDate"),
                        DueDate = r.GetDateTime("DueDate"),
                        ReturnDate = r.GetDateTimeOrNull("ReturnDate"),
                        RenewCount = r.GetByte("RenewCount")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<LibraryFineDto>> ListFinesAsync(int? memberId, string? statusFilter, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<LibraryFineDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibIssueRenewAndQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListFines"),
                SqlHelper.Param("@MemberId", SqlDbType.Int, memberId),
                SqlHelper.Param("@StatusFilter", SqlDbType.VarChar, statusFilter),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new LibraryFineDto
                    {
                        FineId = r.GetInt32("FineId"),
                        IssueId = r.GetInt32("IssueId"),
                        BookTitle = r.GetString("BookTitle"),
                        MemberId = r.GetInt32("MemberId"),
                        MemberType = r.GetString("MemberType"),
                        MemberName = r.GetString("MemberName"),
                        MemberCode = r.GetString("MemberCode"),
                        StudentId = r.GetInt32OrNull("StudentId"),
                        Reason = r.GetString("Reason"),
                        Amount = r.GetDecimal("Amount"),
                        DemandId = r.GetInt64OrNull("DemandId"),
                        Status = r.GetString("Status"),
                        CreatedAt = r.GetDateTime("createdAt")
                    });
                }
            },
            ct);
        return list;
    }

    public Task UpdateFineStatusAsync(int fineId, string newStatus, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.LibIssueRenewAndQuery,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "UpdateFineStatus"),
                SqlHelper.Param("@FineId", SqlDbType.Int, fineId),
                SqlHelper.Param("@NewFineStatus", SqlDbType.VarChar, newStatus),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<LibraryAvailableCopyDto>> ListAvailableCopiesAsync(int? bookId, string? search, CancellationToken ct = default)
    {
        var list = new List<LibraryAvailableCopyDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibCatalogManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListAvailableCopies"),
                SqlHelper.Param("@BookId", SqlDbType.Int, bookId),
                SqlHelper.Param("@Search", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(search) ? null : search.Trim())
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new LibraryAvailableCopyDto
                    {
                        CopyId = r.GetInt32("CopyId"),
                        BookId = r.GetInt32("BookId"),
                        Title = r.GetString("Title"),
                        Author = r.GetString("Author"),
                        Isbn = r.GetStringOrNull("Isbn"),
                        Barcode = r.GetString("Barcode"),
                        RackLocation = r.GetString("RackLocation"),
                        Status = r.GetString("Status"),
                        ReservedForMemberId = r.GetInt32OrNull("ReservedForMemberId")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<LibraryMemberDto>> ListMembersAsync(string? memberType, string? search, CancellationToken ct = default)
    {
        var list = new List<LibraryMemberDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibMemberManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListMembers"),
                SqlHelper.Param("@MemberType", SqlDbType.VarChar, string.IsNullOrWhiteSpace(memberType) ? null : memberType.Trim()),
                SqlHelper.Param("@Search", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(search) ? null : search.Trim())
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                    list.Add(ReadMemberDto(r));
            },
            ct);
        return list;
    }

    public async Task<List<LibraryMemberCandidateDto>> ListMemberCandidatesAsync(string? search, CancellationToken ct = default)
    {
        var list = new List<LibraryMemberCandidateDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibMemberManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListCandidates"),
                SqlHelper.Param("@Search", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(search) ? null : search.Trim())
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new LibraryMemberCandidateDto
                    {
                        MemberType = r.GetString("MemberType"),
                        StudentId = r.GetInt32OrNull("StudentId"),
                        EmployeeId = r.GetInt32OrNull("EmployeeId"),
                        FullName = r.GetString("FullName"),
                        Code = r.GetString("Code"),
                        Email = r.GetString("Email")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<LibraryMemberDto?> GetOrEnsureMyMemberAsync(int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        LibraryMemberDto? dto = null;
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibMemberManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "GetOrEnsureMyMember"),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            async (r, token) =>
            {
                if (await r.ReadAsync(token))
                    dto = ReadMemberDto(r);
            },
            ct);
        return dto;
    }

    public async Task<int> EnrollMemberAsync(EnrollLibraryMemberRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outMemberId = SqlHelper.OutputParam("@MemberId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.LibMemberManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "EnrollMember"),
                outMemberId,
                SqlHelper.Param("@MemberType", SqlDbType.VarChar, request.MemberType),
                SqlHelper.Param("@StudentId", SqlDbType.Int, request.StudentId),
                SqlHelper.Param("@EmployeeId", SqlDbType.Int, request.EmployeeId),
                SqlHelper.Param("@BorrowLimit", SqlDbType.Int, request.BorrowLimit),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return outMemberId.Value is null or DBNull ? 0 : (int)outMemberId.Value;
    }

    private static LibraryMemberDto ReadMemberDto(Microsoft.Data.SqlClient.SqlDataReader r) => new()
    {
        MemberId = r.GetInt32("MemberId"),
        MemberType = r.GetString("MemberType"),
        StudentId = r.GetInt32OrNull("StudentId"),
        EmployeeId = r.GetInt32OrNull("EmployeeId"),
        MemberName = r.GetString("MemberName"),
        MemberCode = r.GetString("MemberCode"),
        Email = r.GetString("Email"),
        BorrowLimit = r.GetInt32("BorrowLimit"),
        OpenIssuesCount = r.GetInt32("OpenIssuesCount"),
        PendingFinesTotal = r.GetDecimal("PendingFinesTotal"),
        IsActive = r.GetBoolean("IsActive")
    };

    public async Task<List<LibraryReservationDto>> ListReservationsAsync(int? bookId, int? memberId, int userId = 1, string roleCode = "LIB", CancellationToken ct = default)
    {
        var list = new List<LibraryReservationDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.LibReservationManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@BookId", SqlDbType.Int, bookId),
                SqlHelper.Param("@MemberId", SqlDbType.Int, memberId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (r, token) =>
            {
                while (await r.ReadAsync(token))
                {
                    list.Add(new LibraryReservationDto
                    {
                        ReservationId = r.GetInt32("ReservationId"),
                        BookId = r.GetInt32("BookId"),
                        Title = r.GetString("Title"),
                        Author = r.GetString("Author"),
                        MemberId = r.GetInt32("MemberId"),
                        MemberType = r.GetString("MemberType"),
                        MemberName = r.GetString("MemberName"),
                        MemberCode = r.GetString("MemberCode"),
                        AvailableCopies = r.GetInt32("AvailableCopies"),
                        ReservedOn = r.GetDateTime("ReservedOn"),
                        Status = r.GetString("Status")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> CreateReservationAsync(CreateReservationRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@ReservationId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.LibReservationManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Create"),
                outId,
                SqlHelper.Param("@BookId", SqlDbType.Int, request.BookId),
                SqlHelper.Param("@MemberId", SqlDbType.Int, request.MemberId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return outId.Value is null or DBNull ? 0 : (int)outId.Value;
    }

    public Task CancelReservationAsync(int reservationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.LibReservationManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Cancel"),
                SqlHelper.Param("@ReservationId", SqlDbType.Int, reservationId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
}
