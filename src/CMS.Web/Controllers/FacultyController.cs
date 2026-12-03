using CMS.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public class FacultyController : Controller
{
    private readonly Day2DemoStore _store;

    public FacultyController(Day2DemoStore store)
    {
        _store = store;
    }

    public IActionResult Index()
    {
        lock (_store.Sync)
        {
            ViewBag.Faculty = _store.Faculty.ToList();
            ViewBag.Allocations = _store.Allocations.ToList();
            ViewBag.Leaves = _store.Leaves.OrderByDescending(l => l.LeaveId).ToList();
        }
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult AllocateSubject(int employeeId, string courseCode, string courseName, string section, byte weeklyHours)
    {
        lock (_store.Sync)
        {
            var fac = _store.Faculty.FirstOrDefault(f => f.EmployeeId == employeeId);
            if (fac != null)
            {
                var nextId = (_store.Allocations.Max(a => (int?)a.AllocationId) ?? 0) + 1;
                _store.Allocations.Add(new SubjectAllocationVm
                {
                    AllocationId = nextId,
                    EmployeeId = employeeId,
                    FacultyName = fac.FullName,
                    CourseCode = courseCode.Trim().ToUpperInvariant(),
                    CourseName = courseName.Trim(),
                    Section = section,
                    WeeklyHours = weeklyHours
                });
                TempData["ToastSuccess"] = $"Allocated {courseCode} ({section}) to {fac.FullName}.";
            }
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult ApplyLeave(int employeeId, string leaveType, DateTime fromDate, DateTime toDate, string reason)
    {
        var days = Math.Max(1, (decimal)(toDate.Date - fromDate.Date).TotalDays + 1);
        lock (_store.Sync)
        {
            var fac = _store.Faculty.FirstOrDefault(f => f.EmployeeId == employeeId);
            if (fac != null)
            {
                var nextId = (_store.Leaves.Max(l => (int?)l.LeaveId) ?? 0) + 1;
                _store.Leaves.Add(new LeaveRequestVm
                {
                    LeaveId = nextId,
                    EmployeeId = employeeId,
                    FacultyName = fac.FullName,
                    LeaveType = leaveType,
                    FromDate = fromDate,
                    ToDate = toDate,
                    Days = days,
                    Reason = reason.Trim(),
                    Status = "Pending"
                });
                TempData["ToastSuccess"] = $"Leave application submitted for {fac.FullName} ({days} day(s)).";
            }
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult DecideLeave(int leaveId, string decision)
    {
        lock (_store.Sync)
        {
            var leave = _store.Leaves.FirstOrDefault(l => l.LeaveId == leaveId);
            if (leave != null && leave.Status == "Pending")
            {
                leave.Status = decision;
                if (decision == "Approved")
                {
                    var fac = _store.Faculty.FirstOrDefault(f => f.EmployeeId == leave.EmployeeId);
                    if (fac != null)
                    {
                        if (leave.LeaveType == "CL") fac.CasualLeaveBalance = Math.Max(0, fac.CasualLeaveBalance - leave.Days);
                        else fac.EarnedLeaveBalance = Math.Max(0, fac.EarnedLeaveBalance - leave.Days);
                    }
                }
                TempData["ToastSuccess"] = $"Leave #{leave.LeaveId} ({leave.FacultyName}) marked {decision}.";
            }
        }
        return RedirectToAction(nameof(Index));
    }
}
