using CMS.Models.Core;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize]
public sealed class StudentsController : Controller
{
    private readonly ICmsApiClient _api;

    public StudentsController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index([FromQuery] StudentSearchFilter filter, CancellationToken ct)
    {
        ViewData["Title"] = "Student Directory";
        ViewBag.Filter = filter;
        var result = await _api.GetAsync<PagedResult<StudentListItemDto>>(
            $"students?page={filter.Page}&pageSize={filter.PageSize}&search={Uri.EscapeDataString(filter.Search ?? "")}&status={Uri.EscapeDataString(filter.Status ?? "")}", ct);
        return View(result);
    }

    [HttpGet]
    public async Task<IActionResult> Detail(int id, CancellationToken ct)
    {
        ViewData["Title"] = "Student 360 Profile";
        try
        {
            var profile = await _api.GetAsync<Student360Dto>($"students/{id}", ct);
            return View(profile);
        }
        catch (ApiClientException ex) when (ex.StatusCode == System.Net.HttpStatusCode.Forbidden)
        {
            return RedirectToAction("AccessDenied", "Account", new { area = "" });
        }
    }

    [HttpPost]
    [Authorize(Roles = "SA,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> UpdateStatus(int id, string status, string? remarks, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"students/{id}/status", new StudentStatusUpdateRequest { Status = status, Remarks = remarks }, ct);
            TempData["ToastSuccess"] = $"Student status updated to {status}.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Detail), new { id });
    }
}
