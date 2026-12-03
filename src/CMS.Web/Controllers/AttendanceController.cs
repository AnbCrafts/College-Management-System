using CMS.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public class AttendanceController : Controller
{
    private readonly Day2DemoStore _store;

    public AttendanceController(Day2DemoStore store)
    {
        _store = store;
    }

    [HttpGet]
    public IActionResult Mark(string section = "CSE-A", string courseCode = "CS301", int periodId = 1, string? date = null)
    {
        var dateKey = string.IsNullOrWhiteSpace(date) ? DateTime.Today.ToString("yyyy-MM-dd") : date;
        List<StudentVm> students;
        List<PeriodVm> periods;
        AttendanceSessionRecordVm? existingSession;

        lock (_store.Sync)
        {
            students = _store.Students.Where(s => s.Section == section).OrderBy(s => s.RollNo).ToList();
            periods = _store.Periods.Where(p => !p.IsBreak).OrderBy(p => p.PeriodNo).ToList();
            existingSession = _store.AttendanceSessions.FirstOrDefault(x =>
                x.Section == section && x.PeriodId == periodId && x.DateKey == dateKey);
        }

        ViewBag.Section = section;
        ViewBag.CourseCode = courseCode;
        ViewBag.PeriodId = periodId;
        ViewBag.DateKey = dateKey;
        ViewBag.Periods = periods;
        ViewBag.ExistingSession = existingSession;
        return View(students);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult SaveBulk(string section, string courseCode, int periodId, string dateKey, Dictionary<int, string> statuses)
    {
        lock (_store.Sync)
        {
            var duplicate = _store.AttendanceSessions.Any(x =>
                x.Section == section && x.PeriodId == periodId && x.DateKey == dateKey);

            if (duplicate)
            {
                TempData["ToastError"] = $"409 Conflict: Attendance already saved for {section} · Period {periodId} on {dateKey}.";
                TempData["Att409"] = $"409 Conflict (Duplicate Session Guard): A locked session already exists for {section}, Period {periodId}, {dateKey}. Submit an Edit Request instead.";
                return RedirectToAction(nameof(Mark), new { section, courseCode, periodId, date = dateKey });
            }

            int p = statuses.Values.Count(v => v == "P");
            int a = statuses.Values.Count(v => v == "A");
            int l = statuses.Values.Count(v => v == "L");
            int od = statuses.Values.Count(v => v == "OD");

            var nextId = (_store.AttendanceSessions.Max(x => (long?)x.SessionId) ?? 0) + 1;
            _store.AttendanceSessions.Add(new AttendanceSessionRecordVm
            {
                SessionId = nextId,
                Section = section,
                CourseCode = courseCode,
                PeriodId = periodId,
                DateKey = dateKey,
                PresentCount = p,
                AbsentCount = a,
                LateCount = l,
                OdCount = od,
                IsLocked = true
            });

            // Simulate < 75% shortage outbox alert for absent students
            foreach (var kv in statuses.Where(kv => kv.Value == "A"))
            {
                var st = _store.Students.FirstOrDefault(s => s.StudentId == kv.Key);
                if (st != null)
                {
                    st.AttendancePercent = Math.Max(0, Math.Round(st.AttendancePercent - 1.5m, 1));
                    if (st.AttendancePercent < 75m)
                    {
                        var alertId = (_store.AlertLogs.Max(x => (long?)x.AlertId) ?? 0) + 1;
                        _store.AlertLogs.Insert(0, new AttendanceAlertLogVm
                        {
                            AlertId = alertId,
                            EnrolmentNo = st.EnrolmentNo,
                            StudentName = st.FullName,
                            CourseCode = courseCode,
                            RecordedPercent = st.AttendancePercent,
                            NotifiedOn = DateTime.Now
                        });
                    }
                }
            }

            TempData["ToastSuccess"] = $"TVP SaveBulk succeeded! Session #{nextId} locked ({p} P, {a} A, {l} L, {od} OD).";
        }

        return RedirectToAction(nameof(Mark), new { section, courseCode, periodId, date = dateKey });
    }

    public IActionResult Reports()
    {
        lock (_store.Sync)
        {
            ViewBag.ShortageStudents = _store.Students.Where(s => s.AttendancePercent < 75m).OrderBy(s => s.AttendancePercent).ToList();
            ViewBag.EditRequests = _store.EditRequests.OrderByDescending(e => e.RequestId).ToList();
            ViewBag.AlertLogs = _store.AlertLogs.OrderByDescending(a => a.NotifiedOn).ToList();
            ViewBag.SavedSessions = _store.AttendanceSessions.OrderByDescending(s => s.SessionId).ToList();
        }
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult DecideEditRequest(int requestId, string decision)
    {
        lock (_store.Sync)
        {
            var req = _store.EditRequests.FirstOrDefault(e => e.RequestId == requestId);
            if (req != null)
            {
                req.Status = decision;
                TempData["ToastSuccess"] = $"Attendance Edit Request #{req.RequestId} marked {decision}.";
            }
        }
        return RedirectToAction(nameof(Reports));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult Condone(int studentId, decimal condonedPercent, string reason)
    {
        lock (_store.Sync)
        {
            var st = _store.Students.FirstOrDefault(s => s.StudentId == studentId);
            if (st != null)
            {
                st.AttendancePercent = Math.Max(st.AttendancePercent, condonedPercent);
                TempData["ToastSuccess"] = $"Condonation applied for {st.FullName}: updated to {st.AttendancePercent:0.0}% ({reason}).";
            }
        }
        return RedirectToAction(nameof(Reports));
    }
}
