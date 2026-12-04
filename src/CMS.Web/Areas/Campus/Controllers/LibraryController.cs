using CMS.Models.Core;
using CMS.Models.Library;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Campus.Controllers;

[Area("Campus")]
[Authorize(Roles = "SA,LIB,FAC")]
public sealed class LibraryController : Controller
{
    private readonly ICmsApiClient _api;
    public LibraryController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(string? search, int page = 1, CancellationToken ct = default)
    {
        try
        {
            var q = $"library/opac?page={page}&pageSize=20" + (string.IsNullOrWhiteSpace(search) ? "" : $"&search={Uri.EscapeDataString(search)}");
            var books = await _api.GetAsync<PagedResult<LibraryBookOpacDto>>(q, ct);
            var issues = await _api.GetAsync<List<LibraryIssueDto>>("library/issues", ct) ?? [];
            ViewBag.Books = books ?? new PagedResult<LibraryBookOpacDto>();
            ViewBag.Issues = issues;
            ViewBag.Search = search ?? "";
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View();
    }
}
