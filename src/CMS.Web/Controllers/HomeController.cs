using CMS.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public class HomeController : Controller
{
    private readonly Day2DemoStore _store;

    public HomeController(Day2DemoStore store)
    {
        _store = store;
    }

    public IActionResult Index()
    {
        lock (_store.Sync)
        {
            ViewBag.TotalApplications = _store.Applications.Count;
            ViewBag.AdmittedCount = _store.Applications.Count(a => a.Status == "Admitted");
            ViewBag.TotalStudents = _store.Students.Count;
            ViewBag.ShortageStudents = _store.Students.Count(s => s.AttendancePercent < 75m);
            ViewBag.PendingLeaves = _store.Leaves.Count(l => l.Status == "Pending");
            ViewBag.TimetableEntries = _store.Timetable.Count;
            ViewBag.SessionsSaved = _store.AttendanceSessions.Count;
            ViewBag.PendingEdits = _store.EditRequests.Count(e => e.Status == "Pending");
        }
        return View();
    }

    public IActionResult Error()
    {
        return View();
    }
}
