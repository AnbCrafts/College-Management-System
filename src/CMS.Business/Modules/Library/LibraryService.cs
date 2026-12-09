using System.Globalization;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Common;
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

    (byte[] Content, string ContentType, string FileName) BuildBulkTemplate(string entity, string format);
    Task<EntityBulkImportResult> BulkImportAsync(string entity, string fileName, Stream fileStream, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class LibraryService : ILibraryService
{
    private static readonly string[] BookColumns =
    [
        "Isbn", "Title", "Author", "Publisher", "Category", "Edition", "Type", "Barcode", "RackLocation", "CopyStatus"
    ];

    private static readonly string[] CopyColumns =
    [
        "BookIsbnOrTitle", "Barcode", "RackLocation", "CopyStatus"
    ];

    private static readonly string[] MemberColumns =
    [
        "MemberType", "CodeOrEmail", "BorrowLimit"
    ];

    private readonly ILibraryRepository _repo;
    private readonly IMalwareScanner? _scanner;

    public LibraryService(ILibraryRepository repo, IMalwareScanner? scanner = null)
    {
        _repo = repo;
        _scanner = scanner;
    }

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

    private sealed record LibraryBulkSpec(string Sheet, string Prefix, string[] Columns, string[] Sample, IReadOnlyList<string[]> Guide);

    public (byte[] Content, string ContentType, string FileName) BuildBulkTemplate(string entity, string format)
    {
        var canonical = NormalizeEntity(entity);
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);

        LibraryBulkSpec spec = canonical switch
        {
            "copies" => new(
                "BookCopies",
                "CMS_Library_Copies_Template",
                CopyColumns,
                ["978-0262046305", "LIB-ALGO-001", "RACK-CS-01", "Available"],
                [
                    ["Column", "Required", "Format / Constraints", "Example"],
                    ["BookIsbnOrTitle", "Yes", "Exact ISBN or exact Book Title in Library Catalogue", "978-0262046305"],
                    ["Barcode", "Yes", "Unique shelf barcode across college", "LIB-ALGO-001"],
                    ["RackLocation", "Yes", "Shelf / rack code", "RACK-CS-01"],
                    ["CopyStatus", "Optional", "Available | Damaged | Lost (defaults to Available)", "Available"]
                ]
            ),
            "members" => new(
                "LibraryMembers",
                "CMS_Library_Members_Template",
                MemberColumns,
                ["Student", "aarav.sharma@apex-stu.edu.in", "4"],
                [
                    ["Column", "Required", "Format / Constraints", "Example"],
                    ["MemberType", "Yes", "Student | Faculty", "Student"],
                    ["CodeOrEmail", "Yes", "Student EnrolmentNo/Email or Faculty EmployeeCode/Email", "aarav.sharma@apex-stu.edu.in"],
                    ["BorrowLimit", "Optional", "1..20 books (defaults to 4 for Student, 8 for Faculty)", "4"]
                ]
            ),
            _ => new(
                "LibraryBooks",
                "CMS_Library_Books_Template",
                BookColumns,
                ["978-0262046305", "Introduction to Algorithms", "Thomas H. Cormen", "MIT Press", "Computer Science", "4th", "Book", "LIB-ALGO-001", "RACK-CS-01", "Available"],
                [
                    ["Column", "Required", "Format / Constraints", "Example"],
                    ["Isbn", "Optional", "ISBN-10 or ISBN-13 (recommended for deduplication)", "978-0262046305"],
                    ["Title", "Yes", "Book or Journal title", "Introduction to Algorithms"],
                    ["Author", "Yes", "Primary author(s)", "Thomas H. Cormen"],
                    ["Publisher", "Optional", "Publisher name", "MIT Press"],
                    ["Category", "Optional", "Subject category (defaults to General)", "Computer Science"],
                    ["Edition", "Optional", "Edition string", "4th"],
                    ["Type", "Optional", "Book or Journal (defaults to Book)", "Book"],
                    ["Barcode", "Optional", "If provided, also registers physical shelf copy (multiple rows can reuse same ISBN/Title with unique barcodes)", "LIB-ALGO-001"],
                    ["RackLocation", "Optional", "Shelf location when Barcode is provided (defaults to MAIN-STACK)", "RACK-CS-01"],
                    ["CopyStatus", "Optional", "Available | Damaged | Lost (defaults to Available)", "Available"]
                ]
            )
        };

        var bytes = isXlsx
            ? TabularSpreadsheetHelper.BuildSampleXlsx(spec.Sheet, spec.Columns, [spec.Sample], spec.Guide)
            : TabularSpreadsheetHelper.BuildSampleCsv(spec.Columns, [spec.Sample]);

        return (bytes,
            isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv",
            $"{spec.Prefix}.{(isXlsx ? "xlsx" : "csv")}");
    }

    public async Task<EntityBulkImportResult> BulkImportAsync(
        string entity,
        string fileName,
        Stream fileStream,
        int userId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        var canonical = NormalizeEntity(entity);
        var required = canonical switch
        {
            "copies" => new[] { "BookIsbnOrTitle", "Barcode", "RackLocation" },
            "members" => new[] { "MemberType", "CodeOrEmail" },
            _ => new[] { "Title", "Author" }
        };
        var displayCols = canonical switch
        {
            "copies" => CopyColumns,
            "members" => MemberColumns,
            _ => BookColumns
        };

        var rows = await TabularSpreadsheetHelper.ScanAndParseAsync(_scanner, fileName, fileStream, required, ct);
        var candidates = canonical == "members" ? await _repo.ListMemberCandidatesAsync(null, ct) : [];
        var existingMembers = canonical == "members" ? await _repo.ListMembersAsync(null, null, ct) : [];
        var existingBooks = canonical is "books" or "copies"
            ? (await _repo.SearchOpacAsync(null, null, false, new PagedRequest { Page = 1, PageSize = 100 }, ct)).Items.ToList()
            : [];
        if (canonical is "books" or "copies" && existingBooks.Count == 100)
        {
            for (var p = 2; p <= 20; p++)
            {
                var next = await _repo.SearchOpacAsync(null, null, false, new PagedRequest { Page = p, PageSize = 100 }, ct);
                existingBooks.AddRange(next.Items);
                if (next.Items.Count < 100) break;
            }
        }

        var result = new EntityBulkImportResult
        {
            Entity = canonical,
            FileName = Path.GetFileName(fileName),
            TotalRows = rows.Count
        };

        foreach (var row in rows)
        {
            var rawMap = row.ToColumnMap(displayCols);
            var idLabel = canonical switch
            {
                "copies" => row.Get("Barcode"),
                "members" => row.Get("CodeOrEmail"),
                _ => string.IsNullOrWhiteSpace(row.Get("Barcode")) ? (string.IsNullOrWhiteSpace(row.Get("Isbn")) ? row.Get("Title") : row.Get("Isbn")) : row.Get("Barcode")
            };
            var summaryLabel = canonical switch
            {
                "copies" => row.Get("BookIsbnOrTitle"),
                "members" => row.Get("MemberType"),
                _ => row.Get("Title")
            };

            try
            {
                if (canonical == "members")
                {
                    var typeRaw = row.Get("MemberType");
                    var memberType = string.Equals(typeRaw, "Student", StringComparison.OrdinalIgnoreCase)
                        ? "Student"
                        : string.Equals(typeRaw, "Faculty", StringComparison.OrdinalIgnoreCase)
                            ? "Faculty"
                            : throw DomainException.Validation("MemberType must be Student or Faculty.", "MEMBER_INVALID");

                    var key = row.Get("CodeOrEmail");
                    var limit = memberType == "Faculty" ? 8 : 4;
                    if (!string.IsNullOrWhiteSpace(row.Get("BorrowLimit")))
                    {
                        if (!int.TryParse(row.Get("BorrowLimit"), NumberStyles.Integer, CultureInfo.InvariantCulture, out limit) || limit < 1 || limit > 20)
                            throw DomainException.Validation("BorrowLimit must be between 1 and 20.", "INVALID_LIMIT");
                    }

                    var matchedCand = candidates.FirstOrDefault(c =>
                        string.Equals(c.MemberType, memberType, StringComparison.OrdinalIgnoreCase) &&
                        (string.Equals(c.Code, key, StringComparison.OrdinalIgnoreCase) ||
                         string.Equals(c.Email, key, StringComparison.OrdinalIgnoreCase)));

                    int? stuId = matchedCand?.StudentId;
                    int? empId = matchedCand?.EmployeeId;
                    var displayName = matchedCand?.FullName ?? key;
                    var displayCode = matchedCand?.Code ?? key;

                    if (matchedCand is null)
                    {
                        var existingMem = existingMembers.FirstOrDefault(m =>
                            string.Equals(m.MemberType, memberType, StringComparison.OrdinalIgnoreCase) &&
                            (string.Equals(m.MemberCode, key, StringComparison.OrdinalIgnoreCase) ||
                             string.Equals(m.Email, key, StringComparison.OrdinalIgnoreCase)));
                        if (existingMem is null)
                            throw DomainException.NotFound($"No {memberType} matching Code or Email '{key}'.");

                        stuId = existingMem.StudentId;
                        empId = existingMem.EmployeeId;
                        displayName = existingMem.MemberName;
                        displayCode = existingMem.MemberCode ?? key;
                    }

                    var memberId = await EnrollMemberAsync(new EnrollLibraryMemberRequest
                    {
                        MemberType = memberType,
                        StudentId = stuId,
                        EmployeeId = empId,
                        BorrowLimit = limit
                    }, userId, actingUserName, correlationId, ct);

                    result.AddedItems.Add(new EntityBulkCreatedItem
                    {
                        RecordId = memberId,
                        Code = displayCode,
                        Name = displayName,
                        Detail = $"{memberType} · Limit {limit}"
                    });
                    continue;
                }
                if (canonical == "copies")
                {
                    var key = row.Get("BookIsbnOrTitle");
                    var barcode = row.Get("Barcode");
                    var rack = row.Get("RackLocation");
                    var copyStatus = string.IsNullOrWhiteSpace(row.Get("CopyStatus")) ? "Available" : row.Get("CopyStatus");
                    if (copyStatus is not ("Available" or "Damaged" or "Lost"))
                        throw DomainException.Validation("CopyStatus must be Available, Damaged, or Lost.", "INVALID_COPY_STATUS");

                    var matched = existingBooks.FirstOrDefault(b =>
                        (!string.IsNullOrWhiteSpace(b.Isbn) && string.Equals(b.Isbn.Trim(), key, StringComparison.OrdinalIgnoreCase)) ||
                        string.Equals(b.Title.Trim(), key, StringComparison.OrdinalIgnoreCase));
                    if (matched is null)
                        throw DomainException.NotFound($"No book matching ISBN or Title '{key}'.");

                    var copyId = await UpsertCopyAsync(new BookCopyUpsertRequest
                    {
                        BookId = matched.BookId,
                        Barcode = barcode,
                        RackLocation = rack,
                        CopyStatus = copyStatus
                    }, userId, actingUserName, correlationId, ct);

                    result.AddedItems.Add(new EntityBulkCreatedItem
                    {
                        RecordId = copyId,
                        Code = barcode,
                        Name = matched.Title,
                        Detail = $"Rack {rack} ({copyStatus})"
                    });
                }
                else
                {
                    var isbn = row.Get("Isbn");
                    var title = row.Get("Title");
                    var author = row.Get("Author");
                    var publisher = row.Get("Publisher");
                    var category = string.IsNullOrWhiteSpace(row.Get("Category")) ? "General" : row.Get("Category");
                    var edition = row.Get("Edition");
                    var type = string.IsNullOrWhiteSpace(row.Get("Type")) ? "Book" : row.Get("Type");
                    var barcode = row.Get("Barcode");
                    var rack = string.IsNullOrWhiteSpace(row.Get("RackLocation")) ? "MAIN-STACK" : row.Get("RackLocation");
                    var copyStatus = string.IsNullOrWhiteSpace(row.Get("CopyStatus")) ? "Available" : row.Get("CopyStatus");

                    if (type is not ("Book" or "Journal"))
                        throw DomainException.Validation("Type must be Book or Journal.", "INVALID_BOOK_TYPE");
                    if (!string.IsNullOrWhiteSpace(barcode) && copyStatus is not ("Available" or "Damaged" or "Lost"))
                        throw DomainException.Validation("CopyStatus must be Available, Damaged, or Lost.", "INVALID_COPY_STATUS");

                    var existing = existingBooks.FirstOrDefault(b =>
                        (!string.IsNullOrWhiteSpace(isbn) && !string.IsNullOrWhiteSpace(b.Isbn) && string.Equals(b.Isbn.Trim(), isbn, StringComparison.OrdinalIgnoreCase)) ||
                        (string.Equals(b.Title.Trim(), title, StringComparison.OrdinalIgnoreCase) && string.Equals(b.Author.Trim(), author, StringComparison.OrdinalIgnoreCase)));

                    int bookId;
                    string actionNote;
                    if (existing is null)
                    {
                        bookId = await UpsertBookAsync(new BookUpsertRequest
                        {
                            Isbn = string.IsNullOrWhiteSpace(isbn) ? null : isbn,
                            Title = title,
                            Author = author,
                            Publisher = string.IsNullOrWhiteSpace(publisher) ? null : publisher,
                            Category = category,
                            Edition = string.IsNullOrWhiteSpace(edition) ? null : edition,
                            Type = type
                        }, userId, actingUserName, correlationId, ct);

                        existingBooks.Add(new LibraryBookOpacDto
                        {
                            BookId = bookId,
                            Isbn = string.IsNullOrWhiteSpace(isbn) ? null : isbn,
                            Title = title,
                            Author = author,
                            Category = category,
                            Type = type
                        });
                        actionNote = "Book cataloged";
                    }
                    else if (!string.IsNullOrWhiteSpace(barcode))
                    {
                        bookId = existing.BookId;
                        actionNote = "Copy added to existing title";
                    }
                    else
                    {
                        throw DomainException.Conflict("Duplicate book (ISBN or Title + Author already exists).", "DUPLICATE_BOOK");
                    }

                    if (!string.IsNullOrWhiteSpace(barcode))
                    {
                        await UpsertCopyAsync(new BookCopyUpsertRequest
                        {
                            BookId = bookId,
                            Barcode = barcode,
                            RackLocation = rack,
                            CopyStatus = copyStatus
                        }, userId, actingUserName, correlationId, ct);
                        actionNote = $"{actionNote} · Copy {barcode} ({rack})";
                    }

                    result.AddedItems.Add(new EntityBulkCreatedItem
                    {
                        RecordId = bookId,
                        Code = string.IsNullOrWhiteSpace(barcode) ? (string.IsNullOrWhiteSpace(isbn) ? $"BK-{bookId}" : isbn) : barcode,
                        Name = title,
                        Detail = $"{author} · {actionNote}"
                    });
                }
            }
            catch (DomainException ex)
            {
                result.FailedRows.Add(new EntityBulkRowError
                {
                    RowNumber = row.RowNumber,
                    Identifier = idLabel,
                    Summary = summaryLabel,
                    ErrorReason = ex.Message,
                    Values = rawMap
                });
            }
        }

        result.AddedCount = result.AddedItems.Count;
        result.SkippedCount = result.FailedRows.Count;
        return result;
    }

    private static string NormalizeEntity(string? entity)
    {
        return (entity ?? "books").Trim().ToLowerInvariant() switch
        {
            "book" or "books" or "catalog" or "catalogue" => "books",
            "copy" or "copies" or "bookcopies" => "copies",
            "member" or "members" or "librarymembers" => "members",
            _ => throw DomainException.Validation($"Unsupported library bulk-import entity '{entity}'. Use 'books', 'copies', or 'members'.", "INVALID_ENTITY")
        };
    }
}
