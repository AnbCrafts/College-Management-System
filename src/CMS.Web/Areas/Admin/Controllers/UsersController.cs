using CMS.Models.Auth;
using CMS.Models.Core;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admin.Controllers;

[Area("Admin")]
[Authorize(Roles = "SA")]
public sealed class UsersController : Controller
{
    private readonly ICmsApiClient _api;
    public UsersController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(string? search, int page = 1, CancellationToken ct = default)
    {
        var q = $"users?page={page}&pageSize=20";
        if (!string.IsNullOrWhiteSpace(search)) q += $"&search={Uri.EscapeDataString(search)}";

        PagedResult<UserListItemDto>? res = null;
        try { res = await _api.GetAsync<PagedResult<UserListItemDto>>(q, ct); }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }

        ViewBag.Search = search ?? "";
        return View(res ?? new PagedResult<UserListItemDto>());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Action(int id, string op, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync<object?>($"users/{id}/action", new { action = op }, ct);
            TempData["ToastSuccess"] = $"User #{id}: {op} succeeded.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(string userName, string email, string password, int roleId = 3, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("users", new { userName, email, password, roleIds = new[] { roleId } }, ct);
            TempData["ToastSuccess"] = $"User '{userName}' created.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }
}
