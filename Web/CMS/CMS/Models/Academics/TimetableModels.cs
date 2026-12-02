using CMS.Models.Core;

namespace CMS.Models.Timetable;

public class Periods : AuditableDto
{
    public int PeriodId { get; set; }
    public byte PeriodNo { get; set; }
    public TimeSpan StartTime { get; set; }
    public TimeSpan EndTime { get; set; }
    public bool IsBreak { get; set; }
}

public class Rooms : AuditableDto
{
    public int RoomId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public int Capacity { get; set; }
    public string RoomType { get; set; } = string.Empty;
}

public class TimetableEntries : AuditableDto
{
    public int EntryId { get; set; }
    public int AcademicYearId { get; set; }
    public int SectionId { get; set; }
    public int PeriodId { get; set; }
    public int CourseId { get; set; }
    public int EmployeeId { get; set; }
    public int RoomId { get; set; }
}

public class Substitutions : AuditableDto
{
    public int SubstitutionId { get; set; }
    public int EntryId { get; set; }
    public DateTime SubstitutionDate { get; set; }
    public int SubstituteEmployeeId { get; set; }
    public string Reason { get; set; } = string.Empty;
}
