using CMS.Api.Extensions;
using CMS.Api.Filters;
using CMS.Business.Modules.Library;
using CMS.Models.Core;
using CMS.Models.Library;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/library")]
[Authorize]
[RequiresModule("LIB")]
public sealed class LibraryController : CmsApiControllerBase
{
    private readonly ILibraryService _lib;

    public LibraryController(ILibraryService lib) => _lib = lib;

    [HttpGet("opac")]
    public async Task<ActionResult<ApiResponse<PagedResult<LibraryBookOpacDto>>>> SearchOpac(
        [FromQuery] string? search, [FromQuery] string? category, [FromQuery] bool availableOnly = false, [FromQuery] PagedRequest? paging = null, CancellationToken ct = default) => await ExecuteAsync(async () => Ok(ApiResponse<PagedResult<LibraryBookOpacDto>>.Ok(
            await _lib.SearchOpacAsync(search, category, availableOnly, paging ?? new PagedRequest(), ct),
            "OPAC search loaded.",
            HttpContext.GetTraceId())));

    [HttpGet("books/{id:int}")]
    public async Task<ActionResult<ApiResponse<LibraryBookDetailDto>>> GetBookDetail(int id, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<LibraryBookDetailDto>.Ok(await _lib.GetBookDetailAsync(id, ct), "Book detail loaded.", HttpContext.GetTraceId())));

    [HttpPost("books")]
    [Authorize(Roles = "SA,LIB")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertBook([FromBody] BookUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _lib.UpsertBookAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { bookId = id }, "Book saved.", HttpContext.GetTraceId()));
        });

    [HttpDelete("books/{id:int}")]
    [Authorize(Roles = "SA,LIB")]
    public async Task<ActionResult<ApiResponse>> DeleteBook(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _lib.DeleteBookAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Book deleted.", HttpContext.GetTraceId()));
        });

    [HttpPost("copies")]
    [Authorize(Roles = "SA,LIB")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertCopy([FromBody] BookCopyUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _lib.UpsertCopyAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { copyId = id }, "Book copy saved.", HttpContext.GetTraceId()));
        });

    [HttpDelete("copies/{id:int}")]
    [Authorize(Roles = "SA,LIB")]
    public async Task<ActionResult<ApiResponse>> DeleteCopy(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _lib.DeleteCopyAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Book copy deleted.", HttpContext.GetTraceId()));
        });

    [HttpGet("copies/available")]
    [Authorize(Roles = "SA,MG,LIB")]
    public async Task<ActionResult<ApiResponse<List<LibraryAvailableCopyDto>>>> ListAvailableCopies([FromQuery] int? bookId, [FromQuery] string? search, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<LibraryAvailableCopyDto>>.Ok(await _lib.ListAvailableCopiesAsync(bookId, search, ct), "Available copies loaded.", HttpContext.GetTraceId())));

    [HttpGet("members")]
    [Authorize(Roles = "SA,MG,LIB")]
    public async Task<ActionResult<ApiResponse<List<LibraryMemberDto>>>> ListMembers([FromQuery] string? memberType, [FromQuery] string? search, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<LibraryMemberDto>>.Ok(await _lib.ListMembersAsync(memberType, search, ct), "Library members loaded.", HttpContext.GetTraceId())));

    [HttpGet("members/eligible")]
    [Authorize(Roles = "SA,LIB")]
    public async Task<ActionResult<ApiResponse<List<LibraryMemberCandidateDto>>>> ListMemberCandidates([FromQuery] string? search, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<LibraryMemberCandidateDto>>.Ok(await _lib.ListMemberCandidatesAsync(search, ct), "Eligible library candidates loaded.", HttpContext.GetTraceId())));

    [HttpGet("members/me")]
    [Authorize(Roles = "SA,LIB,STU,FAC")]
    public async Task<ActionResult<ApiResponse<LibraryMemberDto?>>> GetMyMembership(CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<LibraryMemberDto?>.Ok(
            await _lib.GetOrEnsureMyMemberAsync(User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct),
            "Membership loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("members")]
    [Authorize(Roles = "SA,LIB")]
    public async Task<ActionResult<ApiResponse<object>>> EnrollMember([FromBody] EnrollLibraryMemberRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _lib.EnrollMemberAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { memberId = id }, "Library member saved.", HttpContext.GetTraceId()));
        });

    [HttpGet("issues")]
    [Authorize(Roles = "SA,MG,LIB,ACC,STU,FAC")]
    public async Task<ActionResult<ApiResponse<List<LibraryIssueDto>>>> ListIssues([FromQuery] int? memberId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<LibraryIssueDto>>.Ok(
            await _lib.ListMemberIssuesAsync(memberId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Library issues loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("issues")]
    [Authorize(Roles = "SA,LIB")]
    public async Task<ActionResult<ApiResponse<BookIssueCreatedDto>>> Issue([FromBody] BookIssueRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var res = await _lib.IssueBookAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/library/issues/{res.IssueId}", ApiResponse<BookIssueCreatedDto>.Ok(res, $"Book issued (#{res.IssueId}).", HttpContext.GetTraceId()));
        });

    [HttpPost("issues/{id:int}/return")]
    [Authorize(Roles = "SA,LIB")]
    public async Task<ActionResult<ApiResponse<BookReturnResultDto>>> Return(int id, [FromBody] BookReturnRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var res = await _lib.ReturnBookAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<BookReturnResultDto>.Ok(res, $"Book returned. Fine: INR {res.FineAmount:F2}", HttpContext.GetTraceId()));
        });

    [HttpPost("issues/{id:int}/renew")]
    [Authorize(Roles = "SA,LIB,STU,FAC")]
    public async Task<ActionResult<ApiResponse<LibraryIssueDto>>> Renew(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var res = await _lib.RenewIssueAsync(id, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<LibraryIssueDto>.Ok(res, $"Book renewed until {res.DueDate:yyyy-MM-dd}.", HttpContext.GetTraceId()));
        });

    [HttpGet("fines")]
    [Authorize(Roles = "SA,MG,ACC,LIB,STU,PAR")]
    public async Task<ActionResult<ApiResponse<List<LibraryFineDto>>>> ListFines([FromQuery] int? memberId, [FromQuery] string? status, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<LibraryFineDto>>.Ok(
            await _lib.ListFinesAsync(memberId, status, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Library fines loaded.",
            HttpContext.GetTraceId())));

    [HttpPatch("fines/{id:int}/status")]
    [Authorize(Roles = "SA,LIB,ACC")]
    public async Task<ActionResult<ApiResponse>> UpdateFineStatus(int id, [FromBody] UpdateFineStatusRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _lib.UpdateFineStatusAsync(id, request.Status, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok($"Fine marked {request.Status}.", HttpContext.GetTraceId()));
        });

    [HttpGet("reservations")]
    [Authorize(Roles = "SA,MG,LIB,STU,FAC")]
    public async Task<ActionResult<ApiResponse<List<LibraryReservationDto>>>> ListReservations([FromQuery] int? bookId, [FromQuery] int? memberId, CancellationToken ct) => await ExecuteAsync(async () => Ok(ApiResponse<List<LibraryReservationDto>>.Ok(
            await _lib.ListReservationsAsync(bookId, memberId, User.GetUserId(), User.GetPrimaryRole(), ct),
            "Reservations loaded.",
            HttpContext.GetTraceId())));

    [HttpPost("reservations")]
    [Authorize(Roles = "SA,LIB,STU,FAC")]
    public async Task<ActionResult<ApiResponse<object>>> CreateReservation([FromBody] CreateReservationRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var id = await _lib.CreateReservationAsync(request, User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/library/reservations/{id}", ApiResponse<object>.Ok(new { reservationId = id }, "Reservation created.", HttpContext.GetTraceId()));
        });

    [HttpDelete("reservations/{id:int}")]
    [Authorize(Roles = "SA,LIB,STU,FAC")]
    public async Task<ActionResult<ApiResponse>> CancelReservation(int id, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _lib.CancelReservationAsync(id, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Reservation cancelled.", HttpContext.GetTraceId()));
        });

    [HttpGet("bulk-template")]
    [Authorize(Roles = "SA,LIB")]
    public IActionResult DownloadBulkTemplate([FromQuery] string entity = "books", [FromQuery] string format = "csv")
    {
        var (bytes, contentType, fileName) = _lib.BuildBulkTemplate(entity, format);
        Response.Headers["X-Content-Type-Options"] = "nosniff";
        return File(bytes, contentType, fileName);
    }

    [HttpPost("bulk-import")]
    [Authorize(Roles = "SA,LIB")]
    [RequestSizeLimit(5_242_880)]
    public async Task<ActionResult<ApiResponse<EntityBulkImportResult>>> BulkImport(
        IFormFile file,
        [FromQuery] string entity = "books",
        CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            if (file is null || file.Length <= 0)
                throw DomainException.Validation("A non-empty CSV or Excel (.xlsx) file is required.", "FILE_EMPTY");

            await using var stream = file.OpenReadStream();
            var res = await _lib.BulkImportAsync(entity, file.FileName, stream, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<EntityBulkImportResult>.Ok(
                res,
                $"Library bulk import finished for {res.Entity}: {res.AddedCount} added, {res.SkippedCount} skipped.",
                HttpContext.GetTraceId()));
        });
}
