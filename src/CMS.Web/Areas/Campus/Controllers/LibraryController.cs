using CMS.Models.Core;
using CMS.Models.Library;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Campus.Controllers;

[Area("Campus")]
[Authorize]
public sealed class LibraryController : Controller
{
    private readonly ICmsApiClient _api;

    public LibraryController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(string? search = null, bool availableOnly = false, int? bookId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Library OPAC, Circulation & Reservations";
        var opac = await _api.GetAsync<PagedResult<LibraryBookOpacDto>>($"library/opac?search={Uri.EscapeDataString(search ?? "")}&availableOnly={availableOnly}&pageSize=30", ct);
        var selectedBookId = bookId ?? opac.Items.FirstOrDefault()?.BookId;
        var bookDetail = selectedBookId.HasValue
            ? await _api.GetAsync<LibraryBookDetailDto>($"library/books/{selectedBookId.Value}", ct)
            : null;
        var canIssues = User.IsInRole("SA") || User.IsInRole("MG") || User.IsInRole("LIB") || User.IsInRole("STU") || User.IsInRole("FAC");
        var canFines = User.IsInRole("SA") || User.IsInRole("MG") || User.IsInRole("ACC") || User.IsInRole("LIB") || User.IsInRole("STU") || User.IsInRole("PAR");
        var issues = canIssues ? await _api.GetAsync<List<LibraryIssueDto>>("library/issues", ct) : [];
        var fines = canFines ? await _api.GetAsync<List<LibraryFineDto>>("library/fines", ct) : [];
        var reservations = canIssues ? await _api.GetAsync<List<LibraryReservationDto>>("library/reservations", ct) : [];

        ViewBag.Opac = opac.Items;
        ViewBag.Search = search;
        ViewBag.AvailableOnly = availableOnly;
        ViewBag.SelectedBook = bookDetail;
        ViewBag.Issues = issues;
        ViewBag.Fines = fines;
        ViewBag.Reservations = reservations;
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,LIB")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveBook(BookUpsertRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<BookUpsertRequest, Dictionary<string, int>>("library/books", model, null, ct);
            TempData["ToastSuccess"] = $"Book '{model.Title}' saved.";
            return RedirectToAction(nameof(Index), new { bookId = res.GetValueOrDefault("bookId") });
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,LIB")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> AddCopy(BookCopyUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<BookCopyUpsertRequest, object>("library/copies", model, null, ct);
            TempData["ToastSuccess"] = $"Book copy '{model.Barcode}' added.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { bookId = model.BookId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,LIB")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Issue(BookIssueRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<BookIssueRequest, BookIssueCreatedDto>("library/issues", model, null, ct);
            TempData["ToastSuccess"] = $"Issued successfully (#{res.IssueId}). Due: {res.DueDate:yyyy-MM-dd}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,LIB")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Return(int id, BookReturnRequest model, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<BookReturnRequest, BookReturnResultDto>($"library/issues/{id}/return", model, null, ct);
            TempData["ToastSuccess"] = res.FineAmount > 0
                ? $"Book returned. Fine assessed & billed: INR {res.FineAmount:N2}"
                : "Book returned with no fine.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,LIB,STU,FAC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Renew(int id, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<object, LibraryIssueDto>($"library/issues/{id}/renew", new { }, null, ct);
            TempData["ToastSuccess"] = $"Renewed until {res.DueDate:yyyy-MM-dd} (Renewals: {res.RenewCount}).";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,LIB,STU,FAC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Reserve(CreateReservationRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<CreateReservationRequest, object>("library/reservations", model, null, ct);
            TempData["ToastSuccess"] = "Reservation created.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { bookId = model.BookId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,LIB,STU,FAC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CancelReservation(int id, CancellationToken ct)
    {
        try
        {
            await _api.DeleteAsync($"library/reservations/{id}", ct);
            TempData["ToastSuccess"] = "Reservation cancelled.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    public async Task<IActionResult> OpacJson(string? search = null, bool availableOnly = false, CancellationToken ct = default)
    {
        var opac = await _api.GetAsync<PagedResult<LibraryBookOpacDto>>(
            $"library/opac?search={Uri.EscapeDataString(search ?? "")}&availableOnly={availableOnly}&pageSize=30", ct);
        return Json(opac.Items);
    }
}
