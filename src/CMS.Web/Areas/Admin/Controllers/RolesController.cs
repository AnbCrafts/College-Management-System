using CMS.Models.Auth;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Admin.Controllers;

[Area("Admin")]
[Authorize(Roles = "SA")]
public sealed class RolesController : Controller
{
    private readonly ICmsApiClient _api;

    public RolesController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(CancellationToken ct)
    {
        ViewData["Title"] = "Role & Permission Matrix";
        var matrix = await _api.GetAsync<RoleMatrixDto>("roles", ct);
        return View(matrix);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> UpdatePermissions(int roleId, List<int> permissionIds, CancellationToken ct)
    {
        try
        {
            await _api.PutAsync($"roles/{roleId}/permissions", new UpdateRolePermissionsRequest { PermissionIds = permissionIds }, ct);
            TempData["ToastSuccess"] = "Role permissions updated.";
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
        }
        return RedirectToAction(nameof(Index));
    }
}
