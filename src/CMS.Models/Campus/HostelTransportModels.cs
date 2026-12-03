using CMS.Models.Core;

namespace CMS.Models.HostelTransport;

public class Hostels : AuditableDto
{
    public int HostelId { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Gender { get; set; } = string.Empty;
    public int? WardenEmployeeId { get; set; }
}

public class HostelRooms : AuditableDto
{
    public int RoomId { get; set; }
    public int HostelId { get; set; }
    public string Block { get; set; } = string.Empty;
    public string RoomNo { get; set; } = string.Empty;
    public byte BedCapacity { get; set; }
    public decimal MonthlyFee { get; set; }
}

public class HostelAllocations : AuditableDto
{
    public int AllocationId { get; set; }
    public int StudentId { get; set; }
    public int RoomId { get; set; }
    public DateTime FromDate { get; set; }
    public DateTime? ToDate { get; set; }
    public decimal MessCharge { get; set; }
}

public class Routes : AuditableDto
{
    public int RouteId { get; set; }
    public string Name { get; set; } = string.Empty;
    public decimal Fare { get; set; }
}

public class Stops : AuditableDto
{
    public int StopId { get; set; }
    public int RouteId { get; set; }
    public string Name { get; set; } = string.Empty;
    public decimal Fare { get; set; }
}

public class Vehicles : AuditableDto
{
    public int VehicleId { get; set; }
    public string RegNo { get; set; } = string.Empty;
    public short Capacity { get; set; }
    public string DriverName { get; set; } = string.Empty;
    public string DriverMobile { get; set; } = string.Empty;
    public int? RouteId { get; set; }
}

public class TransportAllocations : AuditableDto
{
    public int TransportAllocationId { get; set; }
    public int StudentId { get; set; }
    public int RouteId { get; set; }
    public int StopId { get; set; }
    public DateTime FromDate { get; set; }
    public DateTime? ToDate { get; set; }
}
