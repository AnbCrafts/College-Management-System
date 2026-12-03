namespace CMS.Web.Services;

public record AdmissionAppVm
{
    public int ApplicationId { get; set; }
    public string ApplicationNo { get; set; } = string.Empty;
    public string ApplicationToken { get; set; } = string.Empty;
    public string ProgramName { get; set; } = string.Empty;
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public DateTime DOB { get; set; }
    public string Gender { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public string Category { get; set; } = "General";
    public string GuardianName { get; set; } = string.Empty;
    public string GuardianMobile { get; set; } = string.Empty;
    public string Address { get; set; } = string.Empty;
    public decimal PreviousMarksPercent { get; set; }
    public decimal EntranceScore { get; set; }
    public string DocumentName { get; set; } = "12th_Marksheet.pdf";
    public int DocumentSizeKb { get; set; } = 420;
    public string Status { get; set; } = "Submitted"; // PaymentPending, Submitted, Verified, Shortlisted, Admitted, Rejected
    public DateTime SubmittedOn { get; set; } = DateTime.Today;
    public string? Remarks { get; set; }
    public string? EnrolmentNo { get; set; }
}

public record StudentVm
{
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string RollNo { get; set; } = string.Empty;
    public string FullName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Mobile { get; set; } = string.Empty;
    public string Program { get; set; } = "B.Tech CSE";
    public string Batch { get; set; } = "2024–2028";
    public string Section { get; set; } = "CSE-A";
    public byte SemesterNo { get; set; } = 3;
    public string Status { get; set; } = "Active";
    public decimal AttendancePercent { get; set; } = 86.5m;
    public decimal Cgpa { get; set; } = 8.42m;
    public decimal FeeDue { get; set; } = 0m;
    public int Backlogs { get; set; } = 0;
    public string GuardianName { get; set; } = string.Empty;
    public string GuardianMobile { get; set; } = string.Empty;
    public DateTime DOB { get; set; }
    public string Address { get; set; } = string.Empty;
}

public record FacultyVm
{
    public int EmployeeId { get; set; }
    public string EmployeeCode { get; set; } = string.Empty;
    public string FullName { get; set; } = string.Empty;
    public string Department { get; set; } = "Computer Science";
    public string Designation { get; set; } = "Assistant Professor";
    public string Email { get; set; } = string.Empty;
    public decimal ExperienceYears { get; set; }
    public decimal CasualLeaveBalance { get; set; } = 8;
    public decimal EarnedLeaveBalance { get; set; } = 12;
}

public record SubjectAllocationVm
{
    public int AllocationId { get; set; }
    public int EmployeeId { get; set; }
    public string FacultyName { get; set; } = string.Empty;
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public string Section { get; set; } = "CSE-A";
    public byte WeeklyHours { get; set; }
}

public record LeaveRequestVm
{
    public int LeaveId { get; set; }
    public int EmployeeId { get; set; }
    public string FacultyName { get; set; } = string.Empty;
    public string LeaveType { get; set; } = "CL";
    public DateTime FromDate { get; set; }
    public DateTime ToDate { get; set; }
    public decimal Days { get; set; }
    public string Reason { get; set; } = string.Empty;
    public string Status { get; set; } = "Pending"; // Pending, Approved, Rejected
}

public record PeriodVm(int PeriodId, byte PeriodNo, string Label, string TimeRange, bool IsBreak);
public record RoomVm(int RoomId, string Code, string Name, int Capacity, string RoomType);

public record TimetableSlotVm
{
    public int EntryId { get; set; }
    public string Day { get; set; } = "Mon";
    public int PeriodId { get; set; }
    public string Section { get; set; } = "CSE-A";
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public int EmployeeId { get; set; }
    public string FacultyName { get; set; } = string.Empty;
    public int RoomId { get; set; }
    public string RoomCode { get; set; } = string.Empty;
}

public record AttendanceSessionRecordVm
{
    public long SessionId { get; set; }
    public string Section { get; set; } = string.Empty;
    public string CourseCode { get; set; } = string.Empty;
    public int PeriodId { get; set; }
    public string DateKey { get; set; } = string.Empty;
    public int PresentCount { get; set; }
    public int AbsentCount { get; set; }
    public int LateCount { get; set; }
    public int OdCount { get; set; }
    public bool IsLocked { get; set; } = true;
}

public record AttendanceEditRequestVm
{
    public int RequestId { get; set; }
    public string Section { get; set; } = string.Empty;
    public string CourseCode { get; set; } = string.Empty;
    public string SessionDate { get; set; } = string.Empty;
    public string PeriodLabel { get; set; } = string.Empty;
    public string RequestedBy { get; set; } = string.Empty;
    public string Reason { get; set; } = string.Empty;
    public string Status { get; set; } = "Pending";
}

public record AttendanceAlertLogVm
{
    public long AlertId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string StudentName { get; set; } = string.Empty;
    public string CourseCode { get; set; } = string.Empty;
    public decimal RecordedPercent { get; set; }
    public string Channel { get; set; } = "Outbox (Email + SMS)";
    public DateTime NotifiedOn { get; set; }
}

public class Day2DemoStore
{
    public readonly object Sync = new();

    public List<AdmissionAppVm> Applications { get; } = new();
    public List<StudentVm> Students { get; } = new();
    public List<FacultyVm> Faculty { get; } = new();
    public List<SubjectAllocationVm> Allocations { get; } = new();
    public List<LeaveRequestVm> Leaves { get; } = new();
    public List<PeriodVm> Periods { get; } = new();
    public List<RoomVm> Rooms { get; } = new();
    public List<TimetableSlotVm> Timetable { get; } = new();
    public List<AttendanceSessionRecordVm> AttendanceSessions { get; } = new();
    public List<AttendanceEditRequestVm> EditRequests { get; } = new();
    public List<AttendanceAlertLogVm> AlertLogs { get; } = new();

    public Day2DemoStore()
    {
        Seed();
    }

    private void Seed()
    {
        Applications.AddRange(
        [
            new AdmissionAppVm { ApplicationId = 101, ApplicationNo = "ADM-2026-0101", ApplicationToken = "TKN-89A1C", ProgramName = "B.Tech CSE", FirstName = "Aarav", LastName = "Sharma", DOB = new DateTime(2008, 4, 14), Gender = "Male", Email = "aarav.sharma@example.in", Mobile = "9876543210", Category = "General", GuardianName = "Rajesh Sharma", GuardianMobile = "9876543200", Address = "Salt Lake Sector V, Kolkata", PreviousMarksPercent = 94.2m, EntranceScore = 96.5m, Status = "Shortlisted", SubmittedOn = DateTime.Today.AddDays(-5) },
            new AdmissionAppVm { ApplicationId = 102, ApplicationNo = "ADM-2026-0102", ApplicationToken = "TKN-72B4F", ProgramName = "B.Tech CSE", FirstName = "Diya", LastName = "Sen", DOB = new DateTime(2008, 8, 22), Gender = "Female", Email = "diya.sen@example.in", Mobile = "9830112233", Category = "OBC-NCL", GuardianName = "Subhash Sen", GuardianMobile = "9830112200", Address = "Ballygunge, Kolkata", PreviousMarksPercent = 91.8m, EntranceScore = 93.0m, Status = "Verified", SubmittedOn = DateTime.Today.AddDays(-4) },
            new AdmissionAppVm { ApplicationId = 103, ApplicationNo = "ADM-2026-0103", ApplicationToken = "TKN-54D9E", ProgramName = "B.Tech ECE", FirstName = "Rohan", LastName = "Verma", DOB = new DateTime(2008, 1, 9), Gender = "Male", Email = "rohan.verma@example.in", Mobile = "9811223344", Category = "SC", GuardianName = "Anil Verma", GuardianMobile = "9811223300", Address = "Indiranagar, Bengaluru", PreviousMarksPercent = 87.4m, EntranceScore = 88.0m, Status = "Submitted", SubmittedOn = DateTime.Today.AddDays(-2) },
            new AdmissionAppVm { ApplicationId = 104, ApplicationNo = "ADM-2026-0104", ApplicationToken = "TKN-19K3P", ProgramName = "MBA", FirstName = "Meera", LastName = "Nair", DOB = new DateTime(2004, 11, 3), Gender = "Female", Email = "meera.nair@example.in", Mobile = "9845098765", Category = "General", GuardianName = "Suresh Nair", GuardianMobile = "9845098700", Address = "Kakkanad, Kochi", PreviousMarksPercent = 82.0m, EntranceScore = 91.2m, Status = "PaymentPending", SubmittedOn = DateTime.Today.AddDays(-1) },
            new AdmissionAppVm { ApplicationId = 105, ApplicationNo = "ADM-2026-0105", ApplicationToken = "TKN-66M2Q", ProgramName = "B.Tech CSE", FirstName = "Kabir", LastName = "Das", DOB = new DateTime(2008, 6, 18), Gender = "Male", Email = "kabir.das@example.in", Mobile = "9748001122", Category = "EWS", GuardianName = "Pradip Das", GuardianMobile = "9748001100", Address = "New Town, Kolkata", PreviousMarksPercent = 89.5m, EntranceScore = 90.4m, Status = "Submitted", SubmittedOn = DateTime.Today.AddDays(-3) }
        ]);

        Students.AddRange(
        [
            new StudentVm { StudentId = 1, EnrolmentNo = "CMS2024CSE001", RollNo = "CSE-01", FullName = "Ananya Chatterjee", Email = "ananya.c@cms.edu.in", Mobile = "9830011001", Program = "B.Tech CSE", Batch = "2024–2028", Section = "CSE-A", SemesterNo = 3, Status = "Active", AttendancePercent = 91.2m, Cgpa = 8.95m, FeeDue = 0m, Backlogs = 0, GuardianName = "Debashis Chatterjee", GuardianMobile = "9830011000", DOB = new DateTime(2006, 5, 12), Address = "Jadavpur, Kolkata" },
            new StudentVm { StudentId = 2, EnrolmentNo = "CMS2024CSE002", RollNo = "CSE-02", FullName = "Siddharth Roy", Email = "siddharth.r@cms.edu.in", Mobile = "9830011002", Program = "B.Tech CSE", Batch = "2024–2028", Section = "CSE-A", SemesterNo = 3, Status = "Active", AttendancePercent = 68.4m, Cgpa = 7.40m, FeeDue = 0m, Backlogs = 0, GuardianName = "Amitava Roy", GuardianMobile = "9830011009", DOB = new DateTime(2006, 9, 25), Address = "Howrah, West Bengal" },
            new StudentVm { StudentId = 3, EnrolmentNo = "CMS2024CSE003", RollNo = "CSE-03", FullName = "Priya Kulkarni", Email = "priya.k@cms.edu.in", Mobile = "9830011003", Program = "B.Tech CSE", Batch = "2024–2028", Section = "CSE-A", SemesterNo = 3, Status = "Active", AttendancePercent = 82.0m, Cgpa = 8.15m, FeeDue = 18500m, Backlogs = 0, GuardianName = "Nitin Kulkarni", GuardianMobile = "9830011010", DOB = new DateTime(2006, 2, 19), Address = "Kothrud, Pune" },
            new StudentVm { StudentId = 4, EnrolmentNo = "CMS2024CSE004", RollNo = "CSE-04", FullName = "Vikramaditya Singh", Email = "vikram.s@cms.edu.in", Mobile = "9830011004", Program = "B.Tech CSE", Batch = "2024–2028", Section = "CSE-A", SemesterNo = 3, Status = "Active", AttendancePercent = 79.5m, Cgpa = 6.85m, FeeDue = 0m, Backlogs = 1, GuardianName = "Harshvardhan Singh", GuardianMobile = "9830011011", DOB = new DateTime(2006, 12, 2), Address = "Gomti Nagar, Lucknow" },
            new StudentVm { StudentId = 5, EnrolmentNo = "CMS2024CSE005", RollNo = "CSE-05", FullName = "Ishita Mukherjee", Email = "ishita.m@cms.edu.in", Mobile = "9830011005", Program = "B.Tech CSE", Batch = "2024–2028", Section = "CSE-A", SemesterNo = 3, Status = "Active", AttendancePercent = 94.8m, Cgpa = 9.30m, FeeDue = 0m, Backlogs = 0, GuardianName = "Tapan Mukherjee", GuardianMobile = "9830011012", DOB = new DateTime(2006, 7, 8), Address = "Behala, Kolkata" },
            new StudentVm { StudentId = 6, EnrolmentNo = "CMS2024CSE006", RollNo = "CSE-06", FullName = "Arjun Menon", Email = "arjun.m@cms.edu.in", Mobile = "9830011006", Program = "B.Tech CSE", Batch = "2024–2028", Section = "CSE-A", SemesterNo = 3, Status = "Active", AttendancePercent = 71.0m, Cgpa = 7.80m, FeeDue = 0m, Backlogs = 0, GuardianName = "Ramesh Menon", GuardianMobile = "9830011013", DOB = new DateTime(2006, 3, 30), Address = "Edappally, Kochi" },
            new StudentVm { StudentId = 7, EnrolmentNo = "CMS2024ECE001", RollNo = "ECE-01", FullName = "Neha Gupta", Email = "neha.g@cms.edu.in", Mobile = "9830011007", Program = "B.Tech ECE", Batch = "2024–2028", Section = "ECE-A", SemesterNo = 3, Status = "Active", AttendancePercent = 88.0m, Cgpa = 8.60m, FeeDue = 0m, Backlogs = 0, GuardianName = "Sanjay Gupta", GuardianMobile = "9830011014", DOB = new DateTime(2006, 10, 15), Address = "Alipore, Kolkata" },
            new StudentVm { StudentId = 8, EnrolmentNo = "CMS2023CSE014", RollNo = "CSE-14", FullName = "Devansh Patel", Email = "devansh.p@cms.edu.in", Mobile = "9830011008", Program = "B.Tech CSE", Batch = "2023–2027", Section = "CSE-B", SemesterNo = 5, Status = "Active", AttendancePercent = 84.3m, Cgpa = 8.10m, FeeDue = 0m, Backlogs = 0, GuardianName = "Kiran Patel", GuardianMobile = "9830011015", DOB = new DateTime(2005, 1, 21), Address = "Navrangpura, Ahmedabad" }
        ]);

        Faculty.AddRange(
        [
            new FacultyVm { EmployeeId = 1, EmployeeCode = "FAC-101", FullName = "Dr. Soumya Banerjee", Department = "Computer Science", Designation = "Professor & HOD", Email = "soumya.b@cms.edu.in", ExperienceYears = 14.5m, CasualLeaveBalance = 7, EarnedLeaveBalance = 15 },
            new FacultyVm { EmployeeId = 2, EmployeeCode = "FAC-102", FullName = "Prof. Rituparna Ghosh", Department = "Computer Science", Designation = "Associate Professor", Email = "rituparna.g@cms.edu.in", ExperienceYears = 9.0m, CasualLeaveBalance = 6, EarnedLeaveBalance = 11 },
            new FacultyVm { EmployeeId = 3, EmployeeCode = "FAC-103", FullName = "Prof. Arvind Iyer", Department = "Computer Science", Designation = "Assistant Professor", Email = "arvind.i@cms.edu.in", ExperienceYears = 5.5m, CasualLeaveBalance = 8, EarnedLeaveBalance = 9 },
            new FacultyVm { EmployeeId = 4, EmployeeCode = "FAC-201", FullName = "Dr. Kavita Deshmukh", Department = "Electronics & Comm.", Designation = "Professor", Email = "kavita.d@cms.edu.in", ExperienceYears = 12.0m, CasualLeaveBalance = 5, EarnedLeaveBalance = 14 }
        ]);

        Allocations.AddRange(
        [
            new SubjectAllocationVm { AllocationId = 1, EmployeeId = 1, FacultyName = "Dr. Soumya Banerjee", CourseCode = "CS301", CourseName = "Data Structures & Algorithms", Section = "CSE-A", WeeklyHours = 4 },
            new SubjectAllocationVm { AllocationId = 2, EmployeeId = 2, FacultyName = "Prof. Rituparna Ghosh", CourseCode = "CS302", CourseName = "Database Management Systems", Section = "CSE-A", WeeklyHours = 4 },
            new SubjectAllocationVm { AllocationId = 3, EmployeeId = 3, FacultyName = "Prof. Arvind Iyer", CourseCode = "CS303", CourseName = "Operating Systems", Section = "CSE-A", WeeklyHours = 3 },
            new SubjectAllocationVm { AllocationId = 4, EmployeeId = 4, FacultyName = "Dr. Kavita Deshmukh", CourseCode = "EC301", CourseName = "Digital Signal Processing", Section = "ECE-A", WeeklyHours = 4 }
        ]);

        Leaves.AddRange(
        [
            new LeaveRequestVm { LeaveId = 1, EmployeeId = 2, FacultyName = "Prof. Rituparna Ghosh", LeaveType = "CL", FromDate = DateTime.Today.AddDays(3), ToDate = DateTime.Today.AddDays(4), Days = 2, Reason = "Family function in Durgapur", Status = "Pending" },
            new LeaveRequestVm { LeaveId = 2, EmployeeId = 3, FacultyName = "Prof. Arvind Iyer", LeaveType = "EL", FromDate = DateTime.Today.AddDays(10), ToDate = DateTime.Today.AddDays(12), Days = 3, Reason = "IEEE Conference Paper Presentation", Status = "Pending" }
        ]);

        Periods.AddRange(
        [
            new PeriodVm(1, 1, "P1", "09:30 – 10:25", false),
            new PeriodVm(2, 2, "P2", "10:25 – 11:20", false),
            new PeriodVm(3, 3, "Break", "11:20 – 11:35", true),
            new PeriodVm(4, 4, "P3", "11:35 – 12:30", false),
            new PeriodVm(5, 5, "P4", "12:30 – 13:25", false),
            new PeriodVm(6, 6, "P5", "14:15 – 15:10", false)
        ]);

        Rooms.AddRange(
        [
            new RoomVm(1, "LH-301", "Lecture Hall 301", 70, "Lecture"),
            new RoomVm(2, "LH-302", "Lecture Hall 302", 70, "Lecture"),
            new RoomVm(3, "LAB-1", "DBMS & Systems Lab", 35, "Lab")
        ]);

        Timetable.AddRange(
        [
            new TimetableSlotVm { EntryId = 1, Day = "Mon", PeriodId = 1, Section = "CSE-A", CourseCode = "CS301", CourseName = "Data Structures & Algorithms", EmployeeId = 1, FacultyName = "Dr. Soumya Banerjee", RoomId = 1, RoomCode = "LH-301" },
            new TimetableSlotVm { EntryId = 2, Day = "Mon", PeriodId = 2, Section = "CSE-A", CourseCode = "CS302", CourseName = "Database Management Systems", EmployeeId = 2, FacultyName = "Prof. Rituparna Ghosh", RoomId = 1, RoomCode = "LH-301" },
            new TimetableSlotVm { EntryId = 3, Day = "Tue", PeriodId = 1, Section = "CSE-A", CourseCode = "CS303", CourseName = "Operating Systems", EmployeeId = 3, FacultyName = "Prof. Arvind Iyer", RoomId = 2, RoomCode = "LH-302" },
            new TimetableSlotVm { EntryId = 4, Day = "Wed", PeriodId = 4, Section = "CSE-A", CourseCode = "CS302", CourseName = "DBMS Lab", EmployeeId = 2, FacultyName = "Prof. Rituparna Ghosh", RoomId = 3, RoomCode = "LAB-1" },
            new TimetableSlotVm { EntryId = 5, Day = "Thu", PeriodId = 2, Section = "ECE-A", CourseCode = "EC301", CourseName = "Digital Signal Processing", EmployeeId = 4, FacultyName = "Dr. Kavita Deshmukh", RoomId = 2, RoomCode = "LH-302" }
        ]);

        EditRequests.AddRange(
        [
            new AttendanceEditRequestVm { RequestId = 1, Section = "CSE-A", CourseCode = "CS301", SessionDate = DateTime.Today.AddDays(-1).ToString("dd-MMM-yyyy"), PeriodLabel = "P1 (09:30–10:25)", RequestedBy = "Dr. Soumya Banerjee", Reason = "Student Roll CSE-06 was on official hackathon OD", Status = "Pending" }
        ]);

        AlertLogs.AddRange(
        [
            new AttendanceAlertLogVm { AlertId = 1, EnrolmentNo = "CMS2024CSE002", StudentName = "Siddharth Roy", CourseCode = "CS301", RecordedPercent = 68.4m, NotifiedOn = DateTime.Now.AddHours(-2) },
            new AttendanceAlertLogVm { AlertId = 2, EnrolmentNo = "CMS2024CSE006", StudentName = "Arjun Menon", CourseCode = "CS302", RecordedPercent = 71.0m, NotifiedOn = DateTime.Now.AddHours(-1) }
        ]);
    }
}
