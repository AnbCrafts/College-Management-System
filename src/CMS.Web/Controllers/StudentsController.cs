using CMS.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public class StudentsController : Controller
{
    private readonly Day2DemoStore _store;

    public StudentsController(Day2DemoStore store)
    {
        _store = store;
    }

    public IActionResult Index(string? search, string? program, byte? semester, int pageNo = 1)
    {
        const int pageSize = 5;
        List<StudentVm> paged;
        int totalCount;

        lock (_store.Sync)
        {
            var q = _store.Students.AsEnumerable();
            if (!string.IsNullOrWhiteSpace(search))
            {
                var term = search.Trim();
                q = q.Where(s =>
                    s.FullName.Contains(term, StringComparison.OrdinalIgnoreCase) ||
                    s.EnrolmentNo.Contains(term, StringComparison.OrdinalIgnoreCase) ||
                    s.RollNo.Contains(term, StringComparison.OrdinalIgnoreCase));
            }
            if (!string.IsNullOrWhiteSpace(program) && program != "All")
                q = q.Where(s => s.Program.Equals(program, StringComparison.OrdinalIgnoreCase));
            if (semester.HasValue && semester.Value > 0)
                q = q.Where(s => s.SemesterNo == semester.Value);

            var list = q.OrderBy(s => s.StudentId).ToList();
            totalCount = list.Count;
            paged = list.Skip((Math.Max(1, pageNo) - 1) * pageSize).Take(pageSize).ToList();
        }

        ViewBag.Search = search ?? "";
        ViewBag.Program = program ?? "All";
        ViewBag.Semester = semester ?? 0;
        ViewBag.PageNo = Math.Max(1, pageNo);
        ViewBag.PageSize = pageSize;
        ViewBag.TotalCount = totalCount;
        return View(paged);
    }

    public IActionResult Details(int id)
    {
        StudentVm? student;
        lock (_store.Sync)
        {
            student = _store.Students.FirstOrDefault(s => s.StudentId == id) ?? _store.Students.FirstOrDefault();
        }
        if (student == null) return RedirectToAction(nameof(Index));
        return View(student);
    }

    [HttpGet]
    public IActionResult Promote(string program = "B.Tech CSE", byte fromSemester = 3)
    {
        List<StudentVm> candidates;
        lock (_store.Sync)
        {
            candidates = _store.Students
                .Where(s => s.Program == program && s.SemesterNo == fromSemester)
                .OrderBy(s => s.RollNo)
                .ToList();
        }
        ViewBag.Program = program;
        ViewBag.FromSemester = fromSemester;
        return View(candidates);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult ExecutePromotion(string program, byte fromSemester)
    {
        int promoted = 0;
        int held = 0;
        lock (_store.Sync)
        {
            var targets = _store.Students.Where(s => s.Program == program && s.SemesterNo == fromSemester).ToList();
            foreach (var s in targets)
            {
                var eligible = s.AttendancePercent >= 75m && s.FeeDue <= 0m && s.Backlogs == 0;
                if (eligible)
                {
                    s.SemesterNo = (byte)(fromSemester + 1);
                    promoted++;
                }
                else
                {
                    held++;
                }
            }
        }

        TempData["ToastSuccess"] = $"Bulk Promotion complete: {promoted} student(s) promoted to Sem {fromSemester + 1}; {held} held in Exception List.";
        return RedirectToAction(nameof(Promote), new { program, fromSemester });
    }
}
