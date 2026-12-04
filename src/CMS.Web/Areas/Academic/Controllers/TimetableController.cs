using CMS.Models.Timetable;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Academic.Controllers;

[Area("Academic")]
[Authorize(Roles = "SA,RG,HOD,FAC")]
public sealed class TimetableController : Controller
{
    private readonly ICmsApiClient _api;
    public TimetableController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int? sectionId, int? employeeId, int? roomId, CancellationToken ct = default)
    {
        try
        {
            var periods = await _api.GetAsync<List<Periods>>("timetable/periods", ct) ?? [];
            ViewBag.Periods = periods;

            var q = "timetable/entries?";
            if (sectionId.HasValue) q += $"sectionId={sectionId.Value}";
            else if (employeeId.HasValue) q += $"employeeId={employeeId.Value}";
            else if (roomId.HasValue) q += $"roomId={roomId.Value}";
            else q += "sectionId=1";

            var entries = await _api.GetAsync<List<TimetableSlotDto>>(q, ct) ?? [];
            return View(entries);
        }
        catch (ApiClientException ex)
        {
            ViewBag.ErrorMsg = ex.Message;
            ViewBag.TraceId = ex.TraceId;
            ViewBag.Periods = new List<Periods>();
            return View(new List<TimetableSlotDto>());
        }
    }
}
