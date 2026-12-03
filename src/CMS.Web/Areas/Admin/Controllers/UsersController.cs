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

    [HttpGet]
    public async Task<IActionResult> Index([FromQuery] UserSearchFilter filter, CancellationToken ct)
    {
        ViewData["Title"] = "User Management";
        ViewBag.Filter = filter;
        var users = await _api.GetAsync<PagedResult<UserListItemDto>>(
            $"users?page={filter.Page}&pageSize={filter.PageSize}&search={Uri.EscapeDataString(filter.Search ?? "")}", ct);
        return View(users);
    }

    [HttpGet]
    public async Task<IActionResult> Create(CancellationToken ct)
    {
        ViewData["Title"] = "Create User";
        var matrix = await _api.GetAsync<RoleMatrixDto>("roles", ct);
        ViewBag.Roles = matrix.Roles;
        return View(new UserUpsertRequest());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(UserUpsertRequest model, CancellationToken ct)
    {
        try
        {
            await _api.PostAsync<UserUpsertRequest, object>("users", model, null, ct);
            TempData["ToastSuccess"] = $"User '{model.UserName}' created.";
            return RedirectToAction(nameof(Index));
        }
        catch (ApiClientException ex)
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            var matrix = await _api.GetAsync<RoleMatrixDto>("roles", ct);
            ViewBag.Roles = matrix.Roles;
            return View(model);
        }
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Action(int id, string op, CancellationToken ct)
    {
        try
        {
            await _api.PatchAsync($"users/{id}/action", new UserAdminActionRequest { Action = op }, ct);
            TempData["ToastSuccess"] = $"User action '{op}' succeeded.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }
}
