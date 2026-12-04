using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,RG,HOD")]
public sealed class StaffController : Controller
{
    private readonly ICmsApiClient _api;
    public StaffController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int page = 1, CancellationToken ct = default)
    {
        PagedResult<EmployeeListItemDto>? res = null;
        try { res = await _api.GetAsync<PagedResult<EmployeeListItemDto>>($"faculty/employees?page={page}&pageSize=20", ct); }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View(res ?? new PagedResult<EmployeeListItemDto>());
    }
}
