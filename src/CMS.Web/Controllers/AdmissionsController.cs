using CMS.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Controllers;

public class AdmissionsController : Controller
{
    private readonly Day2DemoStore _store;

    public AdmissionsController(Day2DemoStore store)
    {
        _store = store;
    }

    public IActionResult Index(string? status, string? program)
    {
        ViewData["Title"] = "Admissions Scrutiny & Merit List";
        ViewData["Breadcrumb"] = "Admissions / Scrutiny & Merit List";

        List<AdmissionAppVm> items;
        List<AdmissionAppVm> meritRanked;
        lock (_store.Sync)
        {
            var q = _store.Applications.AsEnumerable();
            if (!string.IsNullOrWhiteSpace(status) && status != "All")
                q = q.Where(a => a.Status.Equals(status, StringComparison.OrdinalIgnoreCase));
            if (!string.IsNullOrWhiteSpace(program) && program != "All")
                q = q.Where(a => a.ProgramName.Equals(program, StringComparison.OrdinalIgnoreCase));

            items = q.OrderByDescending(a => a.ApplicationId).ToList();
            meritRanked = _store.Applications
                .Where(a => a.Status is "Verified" or "Shortlisted" or "Admitted")
                .OrderByDescending(a => (a.PreviousMarksPercent * 0.4m) + (a.EntranceScore * 0.6m))
                .ToList();
        }

        ViewBag.SelectedStatus = status ?? "All";
        ViewBag.SelectedProgram = program ?? "All";
        ViewBag.MeritRanked = meritRanked;
        return View(items);
    }

    [HttpGet]
    public IActionResult Apply()
    {
        ViewData["Title"] = "Public Admission Application";
        ViewData["Breadcrumb"] = "Admissions / Public Application";
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult Apply(
        string programName, string firstName, string lastName, DateTime dob, string gender,
        string email, string mobile, string category, decimal previousMarksPercent, decimal entranceScore,
        string guardianName, string guardianMobile, string address,
        IFormFile? documentFile, bool payNow = true)
    {
        if (documentFile != null)
        {
            var ext = Path.GetExtension(documentFile.FileName).ToLowerInvariant();
            if (ext is not (".pdf" or ".jpg" or ".jpeg"))
            {
                TempData["ToastError"] = "Document must be PDF or JPG.";
                return RedirectToAction(nameof(Apply));
            }
            if (documentFile.Length > 2 * 1024 * 1024)
            {
                TempData["ToastError"] = "Document exceeds 2 MB limit.";
                return RedirectToAction(nameof(Apply));
            }
        }

        AdmissionAppVm created;
        lock (_store.Sync)
        {
            var nextId = (_store.Applications.Max(a => (int?)a.ApplicationId) ?? 100) + 1;
            var token = $"TKN-{Guid.NewGuid().ToString("N")[..5].ToUpperInvariant()}";
            created = new AdmissionAppVm
            {
                ApplicationId = nextId,
                ApplicationNo = $"ADM-2026-0{nextId}",
                ApplicationToken = token,
                ProgramName = string.IsNullOrWhiteSpace(programName) ? "B.Tech CSE" : programName,
                FirstName = firstName.Trim(),
                LastName = lastName.Trim(),
                DOB = dob == default ? new DateTime(2008, 1, 1) : dob,
                Gender = string.IsNullOrWhiteSpace(gender) ? "Male" : gender,
                Email = email.Trim(),
                Mobile = mobile.Trim(),
                Category = string.IsNullOrWhiteSpace(category) ? "General" : category,
                PreviousMarksPercent = previousMarksPercent,
                EntranceScore = entranceScore,
                GuardianName = guardianName.Trim(),
                GuardianMobile = guardianMobile.Trim(),
                Address = address.Trim(),
                DocumentName = documentFile?.FileName ?? "12th_Marksheet.pdf",
                DocumentSizeKb = documentFile != null ? Math.Max(1, (int)(documentFile.Length / 1024)) : 310,
                Status = payNow ? "Submitted" : "PaymentPending",
                SubmittedOn = DateTime.Today
            };
            _store.Applications.Add(created);
        }

        TempData["ToastSuccess"] = $"Application {created.ApplicationNo} ({created.ApplicationToken}) saved as {created.Status}.";
        return RedirectToAction(nameof(Track), new { applicationNo = created.ApplicationNo, dob = created.DOB.ToString("yyyy-MM-dd") });
    }

    [HttpGet]
    public IActionResult Track(string? applicationNo, DateTime? dob)
    {
        ViewData["Title"] = "Public Application Status Tracker";
        ViewData["Breadcrumb"] = "Admissions / Status Tracker";

        AdmissionAppVm? match = null;
        if (!string.IsNullOrWhiteSpace(applicationNo))
        {
            lock (_store.Sync)
            {
                match = _store.Applications.FirstOrDefault(a =>
                    a.ApplicationNo.Equals(applicationNo.Trim(), StringComparison.OrdinalIgnoreCase) &&
                    (!dob.HasValue || a.DOB.Date == dob.Value.Date));
            }
            if (match == null)
                ViewBag.NotFoundMsg = $"No application found matching '{applicationNo}'. Try ADM-2026-0101 or ADM-2026-0104.";
        }

        ViewBag.QueryAppNo = applicationNo ?? "ADM-2026-0101";
        ViewBag.QueryDob = dob?.ToString("yyyy-MM-dd") ?? "";
        return View(match);
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult PayStub(int id)
    {
        lock (_store.Sync)
        {
            var app = _store.Applications.FirstOrDefault(a => a.ApplicationId == id);
            if (app != null && app.Status == "PaymentPending")
            {
                app.Status = "Submitted";
                TempData["ToastSuccess"] = $"Payment stub verified! {app.ApplicationNo} moved from PaymentPending → Submitted.";
            }
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult UpdateStatus(int id, string toStatus, string? remarks)
    {
        lock (_store.Sync)
        {
            var app = _store.Applications.FirstOrDefault(a => a.ApplicationId == id);
            if (app != null)
            {
                app.Status = toStatus;
                app.Remarks = remarks;
                TempData["ToastSuccess"] = $"{app.ApplicationNo} updated to {toStatus}.";
            }
        }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult ConfirmAdmission(int id)
    {
        lock (_store.Sync)
        {
            var app = _store.Applications.FirstOrDefault(a => a.ApplicationId == id);
            if (app == null)
            {
                TempData["ToastError"] = "Application not found.";
                return RedirectToAction(nameof(Index));
            }
            if (app.Status == "Admitted")
            {
                TempData["ToastWarning"] = $"{app.ApplicationNo} is already admitted ({app.EnrolmentNo}).";
                return RedirectToAction(nameof(Index));
            }

            var nextStudentId = (_store.Students.Max(s => (int?)s.StudentId) ?? 0) + 1;
            var deptCode = app.ProgramName.Contains("ECE") ? "ECE" : app.ProgramName.Contains("MBA") ? "MBA" : "CSE";
            var enrolmentNo = $"CMS2026{deptCode}{nextStudentId:D3}";

            var student = new StudentVm
            {
                StudentId = nextStudentId,
                EnrolmentNo = enrolmentNo,
                RollNo = $"{deptCode}-{nextStudentId:D2}",
                FullName = $"{app.FirstName} {app.LastName}",
                Email = $"{app.FirstName.ToLowerInvariant()}.{app.LastName.ToLowerInvariant()}@cms.edu.in",
                Mobile = app.Mobile,
                Program = app.ProgramName,
                Batch = "2026–2030",
                Section = $"{deptCode}-A",
                SemesterNo = 1,
                Status = "Active",
                AttendancePercent = 100m,
                Cgpa = 0m,
                FeeDue = 0m,
                Backlogs = 0,
                GuardianName = app.GuardianName,
                GuardianMobile = app.GuardianMobile,
                DOB = app.DOB,
                Address = app.Address
            };

            _store.Students.Add(student);
            app.Status = "Admitted";
            app.EnrolmentNo = enrolmentNo;

            TempData["ToastSuccess"] = $"Admission confirmed! Auto-created Student {student.FullName} ({enrolmentNo}) + User account.";
        }
        return RedirectToAction(nameof(Index));
    }
}
