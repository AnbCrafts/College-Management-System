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
        RoleMatrixDto? matrix = null;
        try
        {
            res = await _api.GetAsync<PagedResult<UserListItemDto>>(q, ct);
            matrix = await _api.GetAsync<RoleMatrixDto>("roles", ct);
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }

        ViewBag.Roles = matrix?.Roles ?? [];
        ViewBag.Search = search ?? "";
        return View(res ?? new PagedResult<UserListItemDto>());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Action(int id, string op, CancellationToken ct)
    {
        var normalized = (op ?? string.Empty).Trim().ToLowerInvariant() switch
        {
            "activate" => "Activate",
            "deactivate" => "Deactivate",
            "unlock" => "Unlock",
            "force-password-reset" or "forcereset" => "ForceReset",
            _ => op
        };
        try
        {
            await _api.PatchAsync<object?>($"users/{id}/action", new { action = normalized }, ct);
            TempData["ToastSuccess"] = $"User #{id}: {normalized} succeeded.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(string userName, string email, string password, int[]? roleIds, int? roleId, CancellationToken ct = default)
    {
        var selectedRoles = roleIds is { Length: > 0 } ? roleIds : (roleId.HasValue ? [roleId.Value] : Array.Empty<int>());
        try
        {
            await _api.PostAsync<object?>("users", new { userName, email, temporaryPassword = password, roleIds = selectedRoles }, ct);
            TempData["ToastSuccess"] = $"User '{userName}' created.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Update(int userId, string userName, string? email, int[]? roleIds, bool twoFactorEnabled = false, string? rowVersionBase64 = null, CancellationToken ct = default)
    {
        byte[]? rv = null;
        if (!string.IsNullOrWhiteSpace(rowVersionBase64))
        {
            try { rv = Convert.FromBase64String(rowVersionBase64); } catch { /* ignore invalid base64 */ }
        }
        try
        {
            await _api.PutAsync<object?>($"users/{userId}", new
            {
                userId,
                userName,
                email,
                twoFactorEnabled,
                roleIds = roleIds ?? [],
                rowVersion = rv
            }, ct);
            TempData["ToastSuccess"] = $"User '{userName}' updated.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    public async Task<IActionResult> SessionsJson(int id, CancellationToken ct)
    {
        var res = await _api.GetAsync<PagedResult<ActiveSessionDto>>($"users/{id}/sessions?page=1&pageSize=20", ct);
        return Json(res?.Items ?? []);
    }

    [HttpGet]
    public async Task<IActionResult> LoginHistoryJson(int id, CancellationToken ct)
    {
        var res = await _api.GetAsync<PagedResult<LoginHistoryItemDto>>($"users/{id}/login-history?page=1&pageSize=20", ct);
        return Json(res?.Items ?? []);
    }

    [HttpGet]
    public async Task<IActionResult> Roles(CancellationToken ct)
    {
        RoleMatrixDto? matrix = null;
        try { matrix = await _api.GetAsync<RoleMatrixDto>("roles", ct); }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(matrix ?? new RoleMatrixDto());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveRolePermissions(int roleId, int[]? permissionIds, CancellationToken ct)
    {
        try
        {
            await _api.PutAsync<object?>($"roles/{roleId}/permissions", new { permissionIds = permissionIds ?? [] }, ct);
            TempData["ToastSuccess"] = $"Permissions updated for Role #{roleId}.";
        }
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Roles));
    }
}
