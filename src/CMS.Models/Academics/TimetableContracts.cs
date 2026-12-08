namespace CMS.Models.Timetable;

public sealed class TimetableSlotDto
{
    public int EntryId { get; set; }
    public int AcademicYearId { get; set; }
    public int SectionId { get; set; }
    public string ProgramCode { get; set; } = string.Empty;
    public byte SemesterNo { get; set; }
    public string SectionName { get; set; } = string.Empty;
    public byte DayOfWeek { get; set; }
    public int PeriodId { get; set; }
    public byte PeriodNo { get; set; }
    public TimeSpan StartTime { get; set; }
    public TimeSpan EndTime { get; set; }
    public bool IsBreak { get; set; }
    public int CourseId { get; set; }
    public string CourseCode { get; set; } = string.Empty;
    public string CourseName { get; set; } = string.Empty;
    public int EmployeeId { get; set; }
    public string EmployeeCode { get; set; } = string.Empty;
    public string FacultyName { get; set; } = string.Empty;
    public int RoomId { get; set; }
    public string RoomCode { get; set; } = string.Empty;
    public string RoomName { get; set; } = string.Empty;
}

public sealed class TimetableUpsertRequest
{
    public int? EntryId { get; set; }
    public int AcademicYearId { get; set; }
    public int SectionId { get; set; }
    public byte DayOfWeek { get; set; } = 1;
    public int PeriodId { get; set; }
    public int CourseId { get; set; }
    public int EmployeeId { get; set; }
    public int RoomId { get; set; }
}

public sealed class PeriodUpsertRequest
{
    public int? PeriodId { get; set; }
    public byte PeriodNo { get; set; }
    public TimeSpan StartTime { get; set; }
    public TimeSpan EndTime { get; set; }
    public bool IsBreak { get; set; }
}

public sealed class RoomUpsertRequest
{
    public int? RoomId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public int Capacity { get; set; } = 60;
    public string RoomType { get; set; } = "Class";
}
