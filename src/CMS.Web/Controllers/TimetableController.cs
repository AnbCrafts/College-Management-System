using CMS.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public class TimetableController : Controller
{
    private readonly Day2DemoStore _store;

    public TimetableController(Day2DemoStore store)
    {
        _store = store;
    }

    public IActionResult Index(string viewMode = "Section", string? filterValue = null)
    {
        lock (_store.Sync)
        {
            var periods = _store.Periods.OrderBy(p => p.PeriodNo).ToList();
            var rooms = _store.Rooms.ToList();
            var faculty = _store.Faculty.ToList();
            var allSlots = _store.Timetable.ToList();

            filterValue ??= viewMode switch
            {
                "Faculty" => faculty.FirstOrDefault()?.EmployeeId.ToString() ?? "1",
                "Room" => rooms.FirstOrDefault()?.RoomId.ToString() ?? "1",
                _ => "CSE-A"
            };

            var filteredSlots = viewMode switch
            {
                "Faculty" when int.TryParse(filterValue, out var empId) => allSlots.Where(s => s.EmployeeId == empId).ToList(),
                "Room" when int.TryParse(filterValue, out var roomId) => allSlots.Where(s => s.RoomId == roomId).ToList(),
                _ => allSlots.Where(s => s.Section.Equals(filterValue, StringComparison.OrdinalIgnoreCase)).ToList()
            };

            ViewBag.ViewMode = viewMode;
            ViewBag.FilterValue = filterValue;
            ViewBag.Periods = periods;
            ViewBag.Rooms = rooms;
            ViewBag.Faculty = faculty;
            ViewBag.Slots = filteredSlots;
        }

        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult AssignSlot(string day, int periodId, string section, string courseCode, string courseName, int employeeId, int roomId)
    {
        lock (_store.Sync)
        {
            var faculty = _store.Faculty.FirstOrDefault(f => f.EmployeeId == employeeId);
            var room = _store.Rooms.FirstOrDefault(r => r.RoomId == roomId);
            var period = _store.Periods.FirstOrDefault(p => p.PeriodId == periodId);

            if (period?.IsBreak == true)
            {
                TempData["ToastError"] = "409 Conflict: Cannot schedule a class during Break period.";
                return RedirectToAction(nameof(Index), new { viewMode = "Section", filterValue = section });
            }

            // 3-Way Clash Check: Section, Faculty, Room
            var secClash = _store.Timetable.FirstOrDefault(t => t.Day == day && t.PeriodId == periodId && t.Section == section);
            if (secClash != null)
            {
                TempData["ToastError"] = $"409 Conflict (Section Clash): {section} already has {secClash.CourseCode} on {day} {period?.Label}.";
                TempData["ClashBanner"] = $"409 Conflict: Section {section} is already booked on {day} {period?.Label} ({secClash.CourseCode} with {secClash.FacultyName}).";
                return RedirectToAction(nameof(Index), new { viewMode = "Section", filterValue = section });
            }

            var facClash = _store.Timetable.FirstOrDefault(t => t.Day == day && t.PeriodId == periodId && t.EmployeeId == employeeId);
            if (facClash != null)
            {
                TempData["ToastError"] = $"409 Conflict (Faculty Clash): {faculty?.FullName} is already teaching {facClash.Section} on {day} {period?.Label}.";
                TempData["ClashBanner"] = $"409 Conflict: {faculty?.FullName} is already teaching {facClash.CourseCode} ({facClash.Section}) in {facClash.RoomCode} on {day} {period?.Label}.";
                return RedirectToAction(nameof(Index), new { viewMode = "Section", filterValue = section });
            }

            var roomClash = _store.Timetable.FirstOrDefault(t => t.Day == day && t.PeriodId == periodId && t.RoomId == roomId);
            if (roomClash != null)
            {
                TempData["ToastError"] = $"409 Conflict (Room Clash): {room?.Code} is already occupied by {roomClash.Section} on {day} {period?.Label}.";
                TempData["ClashBanner"] = $"409 Conflict: Room {room?.Code} is already booked on {day} {period?.Label} by {roomClash.Section} ({roomClash.CourseCode}).";
                return RedirectToAction(nameof(Index), new { viewMode = "Section", filterValue = section });
            }

            var nextId = (_store.Timetable.Max(t => (int?)t.EntryId) ?? 0) + 1;
            _store.Timetable.Add(new TimetableSlotVm
            {
                EntryId = nextId,
                Day = day,
                PeriodId = periodId,
                Section = section,
                CourseCode = courseCode.Trim().ToUpperInvariant(),
                CourseName = courseName.Trim(),
                EmployeeId = employeeId,
                FacultyName = faculty?.FullName ?? "Faculty",
                RoomId = roomId,
                RoomCode = room?.Code ?? "Room"
            });

            TempData["ToastSuccess"] = $"Scheduled {courseCode} for {section} on {day} {period?.Label} in {room?.Code}.";
        }

        return RedirectToAction(nameof(Index), new { viewMode = "Section", filterValue = section });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult DeleteSlot(int entryId, string viewMode = "Section", string filterValue = "CSE-A")
    {
        lock (_store.Sync)
        {
            var item = _store.Timetable.FirstOrDefault(t => t.EntryId == entryId);
            if (item != null)
            {
                _store.Timetable.Remove(item);
                TempData["ToastSuccess"] = $"Removed {item.CourseCode} ({item.Day}) from timetable.";
            }
        }
        return RedirectToAction(nameof(Index), new { viewMode, filterValue });
    }
}
