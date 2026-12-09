using CMS.Models.Core;
using CMS.Models.Library;
using CMS.Web.Services;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Campus.Controllers;

[Area("Campus")]
[Authorize(Roles = "SA,MG,LIB,ACC,FAC,STU,PAR")]
public sealed class LibraryController : Controller
{
    private readonly ICmsApiClient _api;
    public LibraryController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(
        string? search,
        string? category,
        bool availableOnly = false,
        string tab = "opac",
        int? selectedBookId = null,
        int? issueCopyId = null,
        int? issueMemberId = null,
        string? fineStatus = null,
        int page = 1,
        CancellationToken ct = default)
    {
        var isManager = User.IsInRole("SA") || User.IsInRole("LIB");
        var isStaffViewer = isManager || User.IsInRole("MG");
        var canBorrow = User.IsInRole("STU") || User.IsInRole("FAC");
        var canViewIssues = isStaffViewer || User.IsInRole("ACC") || canBorrow;
        var canViewFines = isStaffViewer || User.IsInRole("ACC") || User.IsInRole("STU") || User.IsInRole("PAR");
        var canViewReservations = isStaffViewer || canBorrow;

        ViewBag.IsManager = isManager;
        ViewBag.CanManageFines = isManager || User.IsInRole("ACC");
        ViewBag.CanBorrow = canBorrow;
        ViewBag.CanViewIssues = canViewIssues;
        ViewBag.CanViewFines = canViewFines;
        ViewBag.CanViewReservations = canViewReservations;
        ViewBag.CanViewMembers = isStaffViewer;

        ViewBag.ActiveTab = tab;
        ViewBag.Search = search ?? "";
        ViewBag.Category = category ?? "";
        ViewBag.AvailableOnly = availableOnly;
        ViewBag.SelectedBookId = selectedBookId;
        ViewBag.IssueCopyId = issueCopyId;
        ViewBag.IssueMemberId = issueMemberId;
        ViewBag.AvailableCopies = availableOnly;
        ViewBag.FineStatus = fineStatus ?? "";
        ViewBag.Page = Math.Max(1, page);
        ViewBag.PageSize = 25;
        var bulkToken = TempData["LibraryBulkToken"] as string;
        ViewBag.LibraryBulkToken = bulkToken;
        ViewBag.LibraryBulkResult = BulkImportTempStore.TryGet(bulkToken);

        try
        {
            var q = $"library/opac?page={page}&pageSize=20&availableOnly={availableOnly.ToString().ToLowerInvariant()}";
            if (!string.IsNullOrWhiteSpace(search)) q += $"&search={Uri.EscapeDataString(search.Trim())}";
            if (!string.IsNullOrWhiteSpace(category)) q += $"&category={Uri.EscapeDataString(category.Trim())}";

            var booksTask = _api.GetAsync<PagedResult<LibraryBookOpacDto>>(q, ct);
            var issuesTask = canViewIssues
                ? _api.GetAsync<List<LibraryIssueDto>>("library/issues", ct)
                : Task.FromResult<List<LibraryIssueDto>?>([]);
            var finesQuery = string.IsNullOrWhiteSpace(fineStatus)
                ? "library/fines"
                : $"library/fines?status={Uri.EscapeDataString(fineStatus.Trim())}";
            var finesTask = canViewFines
                ? _api.GetAsync<List<LibraryFineDto>>(finesQuery, ct)
                : Task.FromResult<List<LibraryFineDto>?>([]);
            var reservationsTask = canViewReservations
                ? _api.GetAsync<List<LibraryReservationDto>>("library/reservations", ct)
                : Task.FromResult<List<LibraryReservationDto>?>([]);
            var bookDetailTask = selectedBookId.HasValue
                ? _api.GetAsync<LibraryBookDetailDto>($"library/books/{selectedBookId.Value}", ct)
                : Task.FromResult<LibraryBookDetailDto?>(null);
            var availableCopiesTask = isManager
                ? _api.GetAsync<List<LibraryAvailableCopyDto>>("library/copies/available", ct)
                : Task.FromResult<List<LibraryAvailableCopyDto>?>([]);
            var membersTask = isStaffViewer
                ? _api.GetAsync<List<LibraryMemberDto>>("library/members", ct)
                : Task.FromResult<List<LibraryMemberDto>?>([]);
            var candidatesTask = isManager
                ? _api.GetAsync<List<LibraryMemberCandidateDto>>("library/members/eligible", ct)
                : Task.FromResult<List<LibraryMemberCandidateDto>?>([]);
            var myMemberTask = canBorrow
                ? _api.GetAsync<LibraryMemberDto?>("library/members/me", ct)
                : Task.FromResult<LibraryMemberDto?>(null);

            await Task.WhenAll(
                booksTask, issuesTask, finesTask, reservationsTask,
                bookDetailTask, availableCopiesTask, membersTask, candidatesTask, myMemberTask);

            ViewBag.Books = await booksTask ?? new PagedResult<LibraryBookOpacDto>();
            ViewBag.Issues = await issuesTask ?? [];
            ViewBag.Fines = await finesTask ?? [];
            ViewBag.Reservations = await reservationsTask ?? [];
            ViewBag.BookDetail = await bookDetailTask;
            ViewBag.AvailableCopies = await availableCopiesTask ?? [];
            ViewBag.Members = await membersTask ?? [];
            ViewBag.Candidates = await candidatesTask ?? [];
            ViewBag.MyMember = await myMemberTask;
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
        }

        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB")]
    public async Task<IActionResult> IssueBook(int copyId, int memberId, DateTime dueDate, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<BookIssueCreatedDto>(
                "library/issues",
                new BookIssueRequest { CopyId = copyId, MemberId = memberId, DueDate = dueDate },
                ct);
            TempData["ToastSuccess"] = res != null
                ? $"Book issued (#{res.IssueId}). Due {res.DueDate:yyyy-MM-dd}."
                : "Book issued.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "issues" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB")]
    public async Task<IActionResult> ReturnBook(
        int issueId,
        DateTime? returnDate,
        bool isLost = false,
        bool isDamaged = false,
        decimal dailyFineRate = 5.00m,
        decimal penaltyAmount = 0.00m,
        CancellationToken ct = default)
    {
        try
        {
            var res = await _api.PostAsync<BookReturnResultDto>(
                $"library/issues/{issueId}/return",
                new BookReturnRequest
                {
                    ReturnDate = returnDate,
                    IsLost = isLost,
                    IsDamaged = isDamaged,
                    DailyFineRate = dailyFineRate,
                    PenaltyAmount = penaltyAmount
                },
                ct);
            TempData["ToastSuccess"] = res is { FineAmount: > 0 }
                ? $"Book returned (#{issueId}). Fine assessed: â‚¹{res.FineAmount:N2}{(res.DemandId.HasValue ? $" (Fee Demand #{res.DemandId})" : "")}."
                : $"Book returned cleanly (#{issueId}, no dues).";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "issues" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB,STU,FAC")]
    public async Task<IActionResult> RenewIssue(int issueId, string tab = "issues", CancellationToken ct = default)
    {
        try
        {
            var res = await _api.PostAsync<LibraryIssueDto>($"library/issues/{issueId}/renew", new { }, ct);
            TempData["ToastSuccess"] = res != null
                ? $"Borrowing renewed until {res.DueDate:yyyy-MM-dd} (Renewal #{res.RenewCount})."
                : "Borrowing renewed.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB,STU,FAC")]
    public async Task<IActionResult> ReserveBook(int bookId, int memberId = 0, string tab = "opac", CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object>("library/reservations", new CreateReservationRequest { BookId = bookId, MemberId = memberId }, ct);
            TempData["ToastSuccess"] = "Book reserved! Visit the circulation desk to collect when available.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB,STU,FAC")]
    public async Task<IActionResult> CancelReservation(int reservationId, string tab = "reservations", CancellationToken ct = default)
    {
        try
        {
            await _api.DeleteAsync<object>($"library/reservations/{reservationId}", ct);
            TempData["ToastSuccess"] = "Reservation cancelled.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB")]
    public async Task<IActionResult> SaveBook(
        int? bookId,
        string? isbn,
        string title,
        string author,
        string? publisher,
        string category = "Computer Science",
        string? edition = null,
        string type = "Book",
        CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object>("library/books", new BookUpsertRequest
            {
                BookId = bookId,
                Isbn = isbn,
                Title = title,
                Author = author,
                Publisher = publisher,
                Category = category,
                Edition = edition,
                Type = type
            }, ct);
            TempData["ToastSuccess"] = bookId.HasValue ? "Book updated." : "Book added to catalogue.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "opac" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB")]
    public async Task<IActionResult> DeleteBook(int bookId, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync<object>($"library/books/{bookId}", ct);
            TempData["ToastSuccess"] = "Book removed from catalogue.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "opac" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB")]
    public async Task<IActionResult> SaveCopy(
        int? copyId,
        int bookId,
        string barcode,
        string rackLocation,
        string copyStatus = "Available",
        string? rowVersionBase64 = null,
        CancellationToken ct = default)
    {
        try
        {
            byte[]? rv = null;
            if (!string.IsNullOrWhiteSpace(rowVersionBase64))
            {
                try { rv = Convert.FromBase64String(rowVersionBase64); } catch (FormatException) { rv = null; }
            }
            await _api.PostAsync<object>("library/copies", new BookCopyUpsertRequest
            {
                CopyId = copyId,
                BookId = bookId,
                Barcode = barcode,
                RackLocation = rackLocation,
                CopyStatus = copyStatus,
                RowVersion = rv
            }, ct);
            TempData["ToastSuccess"] = copyId.HasValue ? "Book copy updated." : "Book copy saved.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "opac", selectedBookId = bookId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB")]
    public async Task<IActionResult> DeleteCopy(int copyId, int bookId, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync<object>($"library/copies/{copyId}", ct);
            TempData["ToastSuccess"] = "Copy removed.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "opac", selectedBookId = bookId });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB,ACC")]
    public async Task<IActionResult> UpdateFineStatus(int fineId, string status, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object>($"library/fines/{fineId}/status", new UpdateFineStatusRequest { Status = status }, ct);
            TempData["ToastSuccess"] = $"Fine #{fineId} marked as {status}.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "fines" });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB")]
    public async Task<IActionResult> EnrollMember(string candidateKey, int borrowLimit = 4, CancellationToken ct = default)
    {
        try
        {
            if (string.IsNullOrWhiteSpace(candidateKey) || !candidateKey.Contains(':'))
            {
                TempData["ToastError"] = "Please select a Student or Faculty member to enroll.";
                return RedirectToAction(nameof(Index), new { tab = "members" });
            }

            var parts = candidateKey.Split(':', 2);
            var type = parts[0];
            var id = int.TryParse(parts[1], out var parsed) ? parsed : 0;

            await _api.PostAsync<object>("library/members", new EnrollLibraryMemberRequest
            {
                MemberType = type,
                StudentId = type == "Student" ? id : null,
                EmployeeId = type == "Faculty" ? id : null,
                BorrowLimit = borrowLimit
            }, ct);
            TempData["ToastSuccess"] = "Library member enrolled / limit updated.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { tab = "members" });
    }

    [HttpGet]
    [Authorize(Roles = "SA,LIB")]
    public async Task<IActionResult> DownloadBulkTemplate(string entity = "books", string format = "csv", CancellationToken ct = default)
    {
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);
        var bytes = await _api.GetBytesAsync($"library/bulk-template?entity={Uri.EscapeDataString(entity)}&format={(isXlsx ? "xlsx" : "csv")}", ct);
        return File(
            bytes,
            isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv",
            $"CMS_Library_{entity}_Template.{(isXlsx ? "xlsx" : "csv")}");
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    [Authorize(Roles = "SA,LIB")]
    [RequestSizeLimit(5_242_880)]
    public async Task<IActionResult> BulkImport(string entity, IFormFile? sheetFile, CancellationToken ct = default)
    {
        var targetTab = string.Equals(entity, "members", StringComparison.OrdinalIgnoreCase) ? "members" : "opac";
        if (sheetFile is not { Length: > 0 })
        {
            TempData["ToastError"] = "Please select a .csv or .xlsx file.";
            return RedirectToAction(nameof(Index), new { tab = targetTab });
        }

        try
        {
            var res = await _api.PostFileAsync<EntityBulkImportResult>($"library/bulk-import?entity={Uri.EscapeDataString(entity)}", sheetFile, ct);
            if (res != null)
            {
                TempData["LibraryBulkToken"] = BulkImportTempStore.Put(res);
                TempData["ToastSuccess"] = $"Library {res.Entity} import: {res.AddedCount} added, {res.SkippedCount} skipped.";
            }
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index), new { tab = targetTab });
    }

    [HttpGet]
    [Authorize(Roles = "SA,LIB")]
    public IActionResult DownloadFailedImportCsv(string token, string entity = "books")
    {
        var bytes = BulkImportTempStore.BuildFailedCsvBytes(token);
        if (bytes is null)
            return NotFound("No skipped import rows available for this session.");
        return File(bytes, "text/csv", $"CMS_Library_{entity}_FailedRows.csv");
    }
}
