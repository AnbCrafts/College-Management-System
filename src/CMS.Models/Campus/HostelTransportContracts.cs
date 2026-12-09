namespace CMS.Models.HostelTransport;

public sealed class HostelDto
{
    public int HostelId { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Gender { get; set; } = "Male";
    public int? WardenEmployeeId { get; set; }
    public string? WardenName { get; set; }
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class HostelUpsertRequest
{
    public int? HostelId { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Gender { get; set; } = "Male";
    public int? WardenEmployeeId { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class HostelRoomDto
{
    public int RoomId { get; set; }
    public int HostelId { get; set; }
    public string HostelName { get; set; } = string.Empty;
    public string Block { get; set; } = string.Empty;
    public string RoomNo { get; set; } = string.Empty;
    public byte BedCapacity { get; set; }
    public decimal MonthlyFee { get; set; }
    public int OccupiedBeds { get; set; }
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class HostelRoomUpsertRequest
{
    public int? RoomId { get; set; }
    public int HostelId { get; set; }
    public string Block { get; set; } = "A";
    public string RoomNo { get; set; } = string.Empty;
    public byte BedCapacity { get; set; } = 2;
    public decimal MonthlyFee { get; set; } = 4000m;
    public byte[]? RowVersion { get; set; }
}

public sealed class HostelOccupancySummaryDto
{
    public int HostelId { get; set; }
    public string HostelName { get; set; } = string.Empty;
    public string Gender { get; set; } = string.Empty;
    public int TotalRooms { get; set; }
    public int TotalBeds { get; set; }
    public int OccupiedBeds { get; set; }
    public int VacantBeds { get; set; }
}

public sealed class HostelAllocationDto
{
    public int AllocationId { get; set; }
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string StudentName { get; set; } = string.Empty;
    public int HostelId { get; set; }
    public string HostelName { get; set; } = string.Empty;
    public int RoomId { get; set; }
    public string Block { get; set; } = string.Empty;
    public string RoomNo { get; set; } = string.Empty;
    public decimal MonthlyFee { get; set; }
    public decimal MessCharge { get; set; }
    public DateTime FromDate { get; set; }
    public DateTime? ToDate { get; set; }
}

public sealed class HostelAllocateRequest
{
    public int StudentId { get; set; }
    public int RoomId { get; set; }
    public DateTime FromDate { get; set; } = DateTime.UtcNow.Date;
    public decimal MessCharge { get; set; } = 2500m;
    public int? AcademicYearId { get; set; }
}

public sealed class GenerateMessChargesRequest
{
    public int? HostelId { get; set; }
    public DateTime BillingMonth { get; set; } = new(DateTime.UtcNow.Year, DateTime.UtcNow.Month, 1);
    public DateTime? DueDate { get; set; }
    public int? AcademicYearId { get; set; }
}

public sealed class MessMenuDto
{
    public int MessMenuId { get; set; }
    public int? HostelId { get; set; }
    public string HostelName { get; set; } = string.Empty;
    public string MealPlanName { get; set; } = string.Empty;
    public string DayOfWeek { get; set; } = "Daily";
    public string MealType { get; set; } = "Breakfast";
    public string MenuItems { get; set; } = string.Empty;
    public decimal MonthlyFee { get; set; }
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class MessMenuUpsertRequest
{
    public int? MessMenuId { get; set; }
    public int? HostelId { get; set; }
    public string MealPlanName { get; set; } = "Standard Veg";
    public string DayOfWeek { get; set; } = "Daily";
    public string MealType { get; set; } = "Breakfast";
    public string MenuItems { get; set; } = string.Empty;
    public decimal MonthlyFee { get; set; } = 2500m;
    public byte[]? RowVersion { get; set; }
}

public sealed class TransportRouteDto
{
    public int RouteId { get; set; }
    public string Name { get; set; } = string.Empty;
    public decimal Fare { get; set; }
    public bool Active { get; set; }
    public int StopCount { get; set; }
    public int TotalCapacity { get; set; }
    public int ActiveRiders { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class TransportRouteUpsertRequest
{
    public int? RouteId { get; set; }
    public string Name { get; set; } = string.Empty;
    public decimal Fare { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class TransportStopDto
{
    public int StopId { get; set; }
    public int RouteId { get; set; }
    public string Name { get; set; } = string.Empty;
    public short Sequence { get; set; }
    public decimal Fare { get; set; }
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class TransportStopUpsertRequest
{
    public int? StopId { get; set; }
    public int RouteId { get; set; }
    public string Name { get; set; } = string.Empty;
    public short Sequence { get; set; } = 1;
    public decimal Fare { get; set; } = 1500m;
    public byte[]? RowVersion { get; set; }
}

public sealed class TransportVehicleDto
{
    public int VehicleId { get; set; }
    public string RegNo { get; set; } = string.Empty;
    public short Capacity { get; set; }
    public string DriverName { get; set; } = string.Empty;
    public string DriverMobile { get; set; } = string.Empty;
    public int? RouteId { get; set; }
    public string? RouteName { get; set; }
    public bool Active { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class TransportVehicleUpsertRequest
{
    public int? VehicleId { get; set; }
    public string RegNo { get; set; } = string.Empty;
    public short Capacity { get; set; } = 40;
    public string DriverName { get; set; } = string.Empty;
    public string DriverMobile { get; set; } = string.Empty;
    public int? RouteId { get; set; }
    public byte[]? RowVersion { get; set; }
}

public sealed class TransportAllocationDto
{
    public int TransportAllocationId { get; set; }
    public int StudentId { get; set; }
    public string EnrolmentNo { get; set; } = string.Empty;
    public string StudentName { get; set; } = string.Empty;
    public int RouteId { get; set; }
    public string RouteName { get; set; } = string.Empty;
    public int StopId { get; set; }
    public string StopName { get; set; } = string.Empty;
    public decimal Fare { get; set; }
    public DateTime FromDate { get; set; }
    public DateTime? ToDate { get; set; }
}

public sealed class TransportAllocateRequest
{
    public int StudentId { get; set; }
    public int RouteId { get; set; }
    public int StopId { get; set; }
    public DateTime FromDate { get; set; } = DateTime.UtcNow.Date;
    public int? AcademicYearId { get; set; }
}
