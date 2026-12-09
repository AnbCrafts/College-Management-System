using System.Security.Claims;
using CMS.Models.Communication;
using CMS.Models.Core;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Communication.Controllers;

[Area("Communication")]
[Authorize]
public sealed class GrievancesController : Controller
{
    private readonly ICmsApiClient _api;
    public GrievancesController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(string? search = null, string? status = null, string? category = null, int page = 1, CancellationToken ct = default)
    {
        var roles = User.Claims.Where(c => c.Type == ClaimTypes.Role)
            .Select(c => c.Value)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);

        ViewBag.AllowedCategories = GetAllowedRaiseCategories(roles);
        ViewBag.HandlerRoles = roles;
        ViewBag.CanHandleCategory = new Func<string, bool>(cat => CanRoleHandleCategory(roles, cat));

        PagedResult<GrievanceDto>? res = null;
        try
        {
            var list = await _api.GetAsync<List<GrievanceDto>>("communication/grievances", ct) ?? [];
            if (!string.IsNullOrWhiteSpace(status))
                list = list.Where(g => string.Equals(g.Status, status.Trim(), StringComparison.OrdinalIgnoreCase)).ToList();
            if (!string.IsNullOrWhiteSpace(category))
                list = list.Where(g => string.Equals(g.Category, category.Trim(), StringComparison.OrdinalIgnoreCase)).ToList();
            if (!string.IsNullOrWhiteSpace(search))
            {
                var s = search.Trim();
                list = list.Where(g =>
                    (g.TicketNo ?? "").Contains(s, StringComparison.OrdinalIgnoreCase)
                    || (g.Subject ?? "").Contains(s, StringComparison.OrdinalIgnoreCase)
                    || (g.Description ?? "").Contains(s, StringComparison.OrdinalIgnoreCase)
                    || (g.Category ?? "").Contains(s, StringComparison.OrdinalIgnoreCase)).ToList();
            }
            const int pageSize = 20;
            var curPage = Math.Max(1, page);
            var slice = list.Skip((curPage - 1) * pageSize).Take(pageSize).ToList();
            res = new PagedResult<GrievanceDto> { Items = slice, Page = curPage, PageSize = pageSize, TotalCount = list.Count };
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        ViewBag.Search = search ?? "";
        ViewBag.Status = status ?? "";
        ViewBag.Category = category ?? "";
        return View(res ?? new PagedResult<GrievanceDto>());
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Raise(string category, string subject, string description, string priority = "Medium", CancellationToken ct = default)
    {
        var roles = User.Claims.Where(c => c.Type == ClaimTypes.Role)
            .Select(c => c.Value)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
        var allowed = GetAllowedRaiseCategories(roles);
        if (!allowed.Contains(category, StringComparer.OrdinalIgnoreCase))
            category = allowed[0];

        try
        {
            await _api.PostAsync<object?>("communication/grievances", new RaiseGrievanceRequest
            {
                Category = category,
                Subject = subject,
                Description = description,
                Priority = priority
            }, ct);
            TempData["ToastSuccess"] = "Grievance ticket submitted.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> AddComment(int id, string commentText, bool isInternalNote = false, CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>($"communication/grievances/{id}/comments", new { commentText, isInternalNote }, ct);
            TempData["ToastSuccess"] = "Comment added.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    public async Task<IActionResult> DetailJson(int id, CancellationToken ct)
    {
        var detail = await _api.GetAsync<GrievanceDetailDto>($"communication/grievances/{id}", ct);
        return Json(detail);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> UpdateStatus(int id, string status, string? resolutionRemarks, CancellationToken ct = default)
    {
        try
        {
            await _api.PatchAsync<object?>($"communication/grievances/{id}/status", new UpdateGrievanceStatusRequest
            {
                Status = status,
                ResolutionRemarks = resolutionRemarks
            }, ct);
            TempData["ToastSuccess"] = $"Ticket #{id} marked {status}.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    private static string[] GetAllowedRaiseCategories(HashSet<string> roles)
    {
        if (roles.Contains("SA") || roles.Contains("MG") || roles.Contains("RG") ||
            roles.Contains("STU") || roles.Contains("PAR") || roles.Contains("FAC"))
        {
            return ["Academic", "Examination", "Fees", "Hostel", "Transport", "Library", "Infrastructure", "Other"];
        }

        var list = new List<string>();
        if (roles.Contains("HOD")) list.Add("Academic");
        if (roles.Contains("EXC")) list.Add("Examination");
        if (roles.Contains("ACC")) list.Add("Fees");
        if (roles.Contains("WRD")) { list.Add("Hostel"); list.Add("Transport"); }
        if (roles.Contains("LIB")) list.Add("Library");
        return list.Count > 0 ? [.. list.Distinct()] : ["Other"];
    }

    private static bool CanRoleHandleCategory(HashSet<string> roles, string? category)
    {
        if (roles.Contains("SA") || roles.Contains("MG") || roles.Contains("RG")) return true;
        return (category ?? string.Empty).Trim().ToLowerInvariant() switch
        {
            "hostel" or "transport" => roles.Contains("WRD"),
            "library" => roles.Contains("LIB"),
            "fees" or "fee" => roles.Contains("ACC"),
            "examination" or "exams" => roles.Contains("EXC"),
            "academic" => roles.Contains("HOD"),
            _ => false
        };
    }
}
