using System.Globalization;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Common;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Models.HostelTransport;

namespace CMS.Business.Modules.HostelTransport;

public interface IHostelTransportService
{
    Task<List<HostelDto>> ListHostelsAsync(CancellationToken ct = default);
    Task<int> UpsertHostelAsync(HostelUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteHostelAsync(int hostelId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<HostelRoomDto>> ListRoomsAsync(int? hostelId, CancellationToken ct = default);
    Task<int> UpsertRoomAsync(HostelRoomUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteRoomAsync(int roomId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<HostelOccupancySummaryDto>> GetOccupancySummaryAsync(int? hostelId, CancellationToken ct = default);
    Task<List<MessMenuDto>> ListMessMenusAsync(int? hostelId, CancellationToken ct = default);
    Task<int> UpsertMessMenuAsync(MessMenuUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteMessMenuAsync(int messMenuId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> AllocateHostelRoomAsync(HostelAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<HostelAllocationDto>> ListHostelAllocationsAsync(int? studentId, int? hostelId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default);
    Task VacateHostelAsync(int allocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> GenerateMessChargesAsync(GenerateMessChargesRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    Task<List<TransportRouteDto>> ListRoutesAsync(CancellationToken ct = default);
    Task<int> UpsertRouteAsync(TransportRouteUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteRouteAsync(int routeId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TransportStopDto>> ListStopsAsync(int? routeId, CancellationToken ct = default);
    Task<int> UpsertStopAsync(TransportStopUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteStopAsync(int stopId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TransportVehicleDto>> ListVehiclesAsync(CancellationToken ct = default);
    Task<int> UpsertVehicleAsync(TransportVehicleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteVehicleAsync(int vehicleId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> AllocateTransportRouteAsync(TransportAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<TransportAllocationDto>> ListTransportAllocationsAsync(int? routeId, int? studentId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default);
    Task VacateTransportAsync(int transportAllocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);

    (byte[] Content, string ContentType, string FileName) BuildBulkTemplate(string entity, string format);
    Task<EntityBulkImportResult> BulkImportAsync(string entity, string fileName, Stream fileStream, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class HostelTransportService : IHostelTransportService
{
    private static readonly string[] HostelColumns = ["Name", "Gender", "WardenEmployeeCode"];
    private static readonly string[] RoomColumns = ["HostelName", "Block", "RoomNo", "BedCapacity", "MonthlyFee"];
    private static readonly string[] MessMenuColumns = ["HostelName", "MealPlanName", "DayOfWeek", "MealType", "MenuItems", "MonthlyFee"];
    private static readonly string[] RouteColumns = ["Name", "Fare"];
    private static readonly string[] StopColumns = ["RouteName", "Name", "Sequence", "Fare"];
    private static readonly string[] VehicleColumns = ["RegNo", "Capacity", "DriverName", "DriverMobile", "RouteName"];

    private readonly IHostelTransportRepository _repo;
    private readonly IFacultyRepository? _facultyRepo;
    private readonly IMalwareScanner? _scanner;

    public HostelTransportService(
        IHostelTransportRepository repo,
        IFacultyRepository? facultyRepo = null,
        IMalwareScanner? scanner = null)
    {
        _repo = repo;
        _facultyRepo = facultyRepo;
        _scanner = scanner;
    }

    public Task<List<HostelDto>> ListHostelsAsync(CancellationToken ct = default) => _repo.ListHostelsAsync(ct);

    public Task<int> UpsertHostelAsync(HostelUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Name))
            throw DomainException.Validation("Hostel name is required.", "HOSTEL_NAME_REQUIRED");
        return _repo.UpsertHostelAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteHostelAsync(int hostelId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteHostelAsync(hostelId, userId, actingUserName, correlationId, ct);

    public Task<List<HostelRoomDto>> ListRoomsAsync(int? hostelId, CancellationToken ct = default) =>
        _repo.ListRoomsAsync(hostelId, ct);

    public Task<int> UpsertRoomAsync(HostelRoomUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.HostelId <= 0 || string.IsNullOrWhiteSpace(request.RoomNo) || request.BedCapacity == 0)
            throw DomainException.Validation("Hostel, RoomNo, and positive BedCapacity are required.", "HOSTEL_ROOM_INVALID");
        return _repo.UpsertRoomAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteRoomAsync(int roomId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteRoomAsync(roomId, userId, actingUserName, correlationId, ct);

    public Task<List<HostelOccupancySummaryDto>> GetOccupancySummaryAsync(int? hostelId, CancellationToken ct = default) =>
        _repo.GetOccupancySummaryAsync(hostelId, ct);

    public Task<List<MessMenuDto>> ListMessMenusAsync(int? hostelId, CancellationToken ct = default) =>
        _repo.ListMessMenusAsync(hostelId, ct);

    public Task<int> UpsertMessMenuAsync(MessMenuUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.MealPlanName) || string.IsNullOrWhiteSpace(request.MealType) || string.IsNullOrWhiteSpace(request.MenuItems))
            throw DomainException.Validation("MealPlanName, MealType, and MenuItems are required.", "MESS_MENU_INVALID");
        if (request.MonthlyFee < 0)
            throw DomainException.Validation("MonthlyFee cannot be negative.", "MESS_FEE_INVALID");
        return _repo.UpsertMessMenuAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteMessMenuAsync(int messMenuId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteMessMenuAsync(messMenuId, userId, actingUserName, correlationId, ct);

    public Task<int> AllocateHostelRoomAsync(HostelAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.StudentId <= 0 || request.RoomId <= 0 || request.MessCharge < 0)
            throw DomainException.Validation("Valid StudentId, RoomId, and non-negative MessCharge are required.", "HOSTEL_ALLOC_INVALID");
        return _repo.AllocateHostelRoomAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<HostelAllocationDto>> ListHostelAllocationsAsync(int? studentId, int? hostelId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListHostelAllocationsAsync(studentId, hostelId, activeOnly, userId, roleCode, ct);

    public Task VacateHostelAsync(int allocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.VacateHostelAsync(allocationId, vacateDate, userId, actingUserName, correlationId, ct);

    public Task<int> GenerateMessChargesAsync(GenerateMessChargesRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.GenerateMessChargesAsync(request, userId, actingUserName, correlationId, ct);

    public Task<List<TransportRouteDto>> ListRoutesAsync(CancellationToken ct = default) =>
        _repo.ListRoutesAsync(ct);

    public Task<int> UpsertRouteAsync(TransportRouteUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Name) || request.Fare < 0)
            throw DomainException.Validation("Route Name and non-negative Fare are required.", "ROUTE_INVALID");
        return _repo.UpsertRouteAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteRouteAsync(int routeId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteRouteAsync(routeId, userId, actingUserName, correlationId, ct);

    public Task<List<TransportStopDto>> ListStopsAsync(int? routeId, CancellationToken ct = default) =>
        _repo.ListStopsAsync(routeId, ct);

    public Task<int> UpsertStopAsync(TransportStopUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.RouteId <= 0 || string.IsNullOrWhiteSpace(request.Name) || request.Fare < 0)
            throw DomainException.Validation("RouteId, Stop Name, and non-negative Fare are required.", "STOP_INVALID");
        return _repo.UpsertStopAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteStopAsync(int stopId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteStopAsync(stopId, userId, actingUserName, correlationId, ct);

    public Task<List<TransportVehicleDto>> ListVehiclesAsync(CancellationToken ct = default) =>
        _repo.ListVehiclesAsync(ct);

    public Task<int> UpsertVehicleAsync(TransportVehicleUpsertRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.RegNo) || request.Capacity <= 0)
            throw DomainException.Validation("Vehicle RegNo and positive Capacity are required.", "VEHICLE_INVALID");
        return _repo.UpsertVehicleAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task DeleteVehicleAsync(int vehicleId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteVehicleAsync(vehicleId, userId, actingUserName, correlationId, ct);

    public Task<int> AllocateTransportRouteAsync(TransportAllocateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.StudentId <= 0 || request.RouteId <= 0 || request.StopId <= 0)
            throw DomainException.Validation("Valid StudentId, RouteId, and StopId are required.", "TRANSPORT_ALLOC_INVALID");
        return _repo.AllocateTransportRouteAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task<List<TransportAllocationDto>> ListTransportAllocationsAsync(int? routeId, int? studentId, bool activeOnly, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListTransportAllocationsAsync(routeId, studentId, activeOnly, userId, roleCode, ct);

    public Task VacateTransportAsync(int transportAllocationId, DateTime? vacateDate, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.VacateTransportAsync(transportAllocationId, vacateDate, userId, actingUserName, correlationId, ct);

    private sealed record CampusBulkSpec(string Sheet, string Prefix, string[] Columns, string[] Sample, IReadOnlyList<string[]> Guide);

    public (byte[] Content, string ContentType, string FileName) BuildBulkTemplate(string entity, string format)
    {
        var canonical = NormalizeEntity(entity);
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);

        CampusBulkSpec spec = canonical switch
        {
            "hostels" => new(
                "Hostels",
                "CMS_Hostels_Template",
                HostelColumns,
                ["Vishveshwarya Boys Hostel", "Male", ""],
                [
                    ["Column", "Required", "Format / Constraints", "Example"],
                    ["Name", "Yes", "Unique Hostel Name (max 100 chars)", "Vishveshwarya Boys Hostel"],
                    ["Gender", "Yes", "Male | Female | CoEd", "Male"],
                    ["WardenEmployeeCode", "Optional", "Existing Staff EmployeeCode or blank", "FAC-001"]
                ]
            ),
            "rooms" => new(
                "HostelRooms",
                "CMS_HostelRooms_Template",
                RoomColumns,
                ["Vishveshwarya Boys Hostel", "A", "A-101", "2", "4500"],
                [
                    ["Column", "Required", "Format / Constraints", "Example"],
                    ["HostelName", "Yes", "Existing Hostel Name in this college", "Vishveshwarya Boys Hostel"],
                    ["Block", "Optional", "Wing / Block name (defaults to A)", "A"],
                    ["RoomNo", "Yes", "Unique per Hostel + Block", "A-101"],
                    ["BedCapacity", "Yes", "Positive integer (1..20 beds)", "2"],
                    ["MonthlyFee", "Optional", "Monthly room tariff >= 0 (defaults to 0)", "4500"]
                ]
            ),
            "mess" => new(
                "MessMenus",
                "CMS_MessMenus_Template",
                MessMenuColumns,
                ["Vishveshwarya Boys Hostel", "Standard Veg", "Monday", "Breakfast", "Poha, Jalebi, Boiled Eggs / Sprouts, Tea & Coffee", "2800"],
                [
                    ["Column", "Required", "Format / Constraints", "Example"],
                    ["HostelName", "Optional", "Existing Hostel Name, or leave blank for College-wide Common Mess", "Vishveshwarya Boys Hostel"],
                    ["MealPlanName", "Yes", "Plan name (e.g. Standard Veg, Special Combo)", "Standard Veg"],
                    ["DayOfWeek", "Yes", "Daily | Monday | Tuesday | Wednesday | Thursday | Friday | Saturday | Sunday", "Monday"],
                    ["MealType", "Yes", "Breakfast | Lunch | Snacks | Dinner", "Breakfast"],
                    ["MenuItems", "Yes", "Dish list for this meal slot", "Poha, Sprouts, Tea & Coffee"],
                    ["MonthlyFee", "Optional", "Monthly mess tariff >= 0 (defaults to 2500)", "2800"]
                ]
            ),
            "routes" => new(
                "TransportRoutes",
                "CMS_TransportRoutes_Template",
                RouteColumns,
                ["Route 1 - City Center Express", "1800"],
                [
                    ["Column", "Required", "Format / Constraints", "Example"],
                    ["Name", "Yes", "Unique bus route name", "Route 1 - City Center Express"],
                    ["Fare", "Yes", "Default monthly route fare >= 0", "1800"]
                ]
            ),
            "stops" => new(
                "TransportStops",
                "CMS_TransportStops_Template",
                StopColumns,
                ["Route 1 - City Center Express", "Central Station Gate", "1", "1800"],
                [
                    ["Column", "Required", "Format / Constraints", "Example"],
                    ["RouteName", "Yes", "Existing Route Name in this college", "Route 1 - City Center Express"],
                    ["Name", "Yes", "Stop / landmark name", "Central Station Gate"],
                    ["Sequence", "Yes", "Stop order integer along route (1, 2, ...)", "1"],
                    ["Fare", "Yes", "Stop-specific monthly fare >= 0", "1800"]
                ]
            ),
            "vehicles" => new(
                "TransportVehicles",
                "CMS_TransportVehicles_Template",
                VehicleColumns,
                ["MH-12-TR-1001", "45", "Ramesh Patil", "9822098220", "Route 1 - City Center Express"],
                [
                    ["Column", "Required", "Format / Constraints", "Example"],
                    ["RegNo", "Yes", "Unique vehicle registration number", "MH-12-TR-1001"],
                    ["Capacity", "Yes", "Total seats > 0", "45"],
                    ["DriverName", "Yes", "Assigned driver full name", "Ramesh Patil"],
                    ["DriverMobile", "Yes", "Driver mobile number", "9822098220"],
                    ["RouteName", "Optional", "Existing Route Name to assign this vehicle", "Route 1 - City Center Express"]
                ]
            ),
            _ => throw DomainException.Validation($"Unsupported entity '{entity}'.")
        };

        var bytes = isXlsx
            ? TabularSpreadsheetHelper.BuildSampleXlsx(spec.Sheet, spec.Columns, [spec.Sample], spec.Guide)
            : TabularSpreadsheetHelper.BuildSampleCsv(spec.Columns, [spec.Sample]);

        return (bytes,
            isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv",
            $"{spec.Prefix}.{(isXlsx ? "xlsx" : "csv")}");
    }

    public async Task<EntityBulkImportResult> BulkImportAsync(
        string entity,
        string fileName,
        Stream fileStream,
        int userId,
        string roleCode,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        var canonical = NormalizeEntity(entity);
        (string[] displayCols, string[] required) = canonical switch
        {
            "hostels" => (HostelColumns, new[] { "Name", "Gender" }),
            "rooms" => (RoomColumns, new[] { "HostelName", "RoomNo", "BedCapacity" }),
            "mess" => (MessMenuColumns, new[] { "MealPlanName", "DayOfWeek", "MealType", "MenuItems" }),
            "routes" => (RouteColumns, new[] { "Name", "Fare" }),
            "stops" => (StopColumns, new[] { "RouteName", "Name", "Sequence", "Fare" }),
            "vehicles" => (VehicleColumns, new[] { "RegNo", "Capacity", "DriverName", "DriverMobile" }),
            _ => throw DomainException.Validation($"Unsupported entity '{entity}'.")
        };

        var rows = await TabularSpreadsheetHelper.ScanAndParseAsync(_scanner, fileName, fileStream, required, ct);
        var hostels = canonical is "hostels" or "rooms" or "mess" ? await ListHostelsAsync(ct) : [];
        var employees = (canonical == "hostels" && _facultyRepo is not null)
            ? (await _facultyRepo.ListEmployeesAsync(null, null, new PagedRequest { Page = 1, PageSize = 500 }, userId, roleCode, ct)).Items
            : new List<EmployeeListItemDto>();
        var routes = canonical is "routes" or "stops" or "vehicles" ? await ListRoutesAsync(ct) : [];

        var result = new EntityBulkImportResult
        {
            Entity = canonical,
            FileName = Path.GetFileName(fileName),
            TotalRows = rows.Count
        };

        foreach (var row in rows)
        {
            var rawMap = row.ToColumnMap(displayCols);
            var idLabel = string.Empty;
            var summaryLabel = string.Empty;

            try
            {
                EntityBulkCreatedItem created = canonical switch
                {
                    "hostels" => await ImportHostelRowAsync(row, hostels, employees, userId, actingUserName, correlationId, ct),
                    "rooms" => await ImportRoomRowAsync(row, hostels, userId, actingUserName, correlationId, ct),
                    "mess" => await ImportMessMenuRowAsync(row, hostels, userId, actingUserName, correlationId, ct),
                    "routes" => await ImportRouteRowAsync(row, routes, userId, actingUserName, correlationId, ct),
                    "stops" => await ImportStopRowAsync(row, routes, userId, actingUserName, correlationId, ct),
                    "vehicles" => await ImportVehicleRowAsync(row, routes, userId, actingUserName, correlationId, ct),
                    _ => throw DomainException.Validation($"Unsupported entity '{canonical}'.")
                };
                result.AddedItems.Add(created);
            }
            catch (DomainException ex)
            {
                idLabel = canonical switch
                {
                    "rooms" => $"{row.Get("HostelName")} {row.Get("Block")}-{row.Get("RoomNo")}".Trim(),
                    "mess" => $"{row.Get("MealPlanName")} {row.Get("DayOfWeek")} {row.Get("MealType")}".Trim(),
                    "stops" => $"{row.Get("RouteName")} - {row.Get("Name")}".Trim(),
                    "vehicles" => row.Get("RegNo"),
                    _ => row.Get("Name")
                };
                summaryLabel = canonical == "mess" ? row.Get("MenuItems") : row.Get("Name");
                result.FailedRows.Add(new EntityBulkRowError
                {
                    RowNumber = row.RowNumber,
                    Identifier = idLabel,
                    Summary = summaryLabel,
                    ErrorReason = ex.Message,
                    Values = rawMap
                });
            }
        }

        result.AddedCount = result.AddedItems.Count;
        result.SkippedCount = result.FailedRows.Count;
        return result;
    }

    private async Task<EntityBulkCreatedItem> ImportHostelRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<HostelDto> hostels, IReadOnlyList<EmployeeListItemDto> employees,
        int userId, string actingUserName, Guid? correlationId, CancellationToken ct)
    {
        var name = row.Get("Name");
        var gender = row.Get("Gender");
        var wardenCode = row.Get("WardenEmployeeCode");
        if (gender is not ("Male" or "Female" or "CoEd"))
            throw DomainException.Validation("Gender must be Male, Female, or CoEd.", "INVALID_GENDER");

        int? wardenId = null;
        if (!string.IsNullOrWhiteSpace(wardenCode))
        {
            var emp = employees.FirstOrDefault(e => string.Equals(e.EmployeeCode.Trim(), wardenCode, StringComparison.OrdinalIgnoreCase));
            if (emp is null)
                throw DomainException.NotFound($"No staff member found with EmployeeCode '{wardenCode}'.");
            wardenId = emp.EmployeeId;
        }

        var id = await UpsertHostelAsync(new HostelUpsertRequest { Name = name, Gender = gender, WardenEmployeeId = wardenId }, userId, actingUserName, correlationId, ct);
        hostels.Add(new HostelDto { HostelId = id, Name = name, Gender = gender, WardenEmployeeId = wardenId });
        return new EntityBulkCreatedItem { RecordId = id, Code = gender, Name = name, Detail = wardenId.HasValue ? $"Warden: {wardenCode}" : "Hostel added" };
    }

    private async Task<EntityBulkCreatedItem> ImportRoomRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<HostelDto> hostels,
        int userId, string actingUserName, Guid? correlationId, CancellationToken ct)
    {
        var hostelName = row.Get("HostelName");
        var block = string.IsNullOrWhiteSpace(row.Get("Block")) ? "A" : row.Get("Block");
        var roomNo = row.Get("RoomNo");
        if (!byte.TryParse(row.Get("BedCapacity"), NumberStyles.Integer, CultureInfo.InvariantCulture, out var beds) || beds == 0)
            throw DomainException.Validation("BedCapacity must be an integer between 1 and 255.", "INVALID_CAPACITY");
        var fee = 0m;
        if (!string.IsNullOrWhiteSpace(row.Get("MonthlyFee")) &&
            (!decimal.TryParse(row.Get("MonthlyFee"), NumberStyles.Any, CultureInfo.InvariantCulture, out fee) || fee < 0))
            throw DomainException.Validation("MonthlyFee must be a non-negative number.", "INVALID_FEE");

        var hostel = hostels.FirstOrDefault(h => string.Equals(h.Name.Trim(), hostelName, StringComparison.OrdinalIgnoreCase))
            ?? throw DomainException.NotFound($"Hostel '{hostelName}' not found.");

        var id = await UpsertRoomAsync(new HostelRoomUpsertRequest
        {
            HostelId = hostel.HostelId,
            Block = block,
            RoomNo = roomNo,
            BedCapacity = beds,
            MonthlyFee = fee
        }, userId, actingUserName, correlationId, ct);

        return new EntityBulkCreatedItem { RecordId = id, Code = $"{block}-{roomNo}", Name = hostel.Name, Detail = $"{beds} beds · INR {fee:0.##}/mo" };
    }

    private async Task<EntityBulkCreatedItem> ImportMessMenuRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<HostelDto> hostels,
        int userId, string actingUserName, Guid? correlationId, CancellationToken ct)
    {
        var hostelName = row.Get("HostelName");
        var planName = row.Get("MealPlanName");
        var day = string.IsNullOrWhiteSpace(row.Get("DayOfWeek")) ? "Daily" : row.Get("DayOfWeek");
        var meal = row.Get("MealType");
        var items = row.Get("MenuItems");
        var fee = 2500m;
        if (!string.IsNullOrWhiteSpace(row.Get("MonthlyFee")) &&
            (!decimal.TryParse(row.Get("MonthlyFee"), NumberStyles.Any, CultureInfo.InvariantCulture, out fee) || fee < 0))
            throw DomainException.Validation("MonthlyFee must be a non-negative number.", "INVALID_FEE");

        int? hostelId = null;
        if (!string.IsNullOrWhiteSpace(hostelName) && !string.Equals(hostelName, "All", StringComparison.OrdinalIgnoreCase))
        {
            var hostel = hostels.FirstOrDefault(h => string.Equals(h.Name.Trim(), hostelName, StringComparison.OrdinalIgnoreCase))
                ?? throw DomainException.NotFound($"Hostel '{hostelName}' not found.");
            hostelId = hostel.HostelId;
        }

        if (day is not ("Daily" or "Monday" or "Tuesday" or "Wednesday" or "Thursday" or "Friday" or "Saturday" or "Sunday"))
            throw DomainException.Validation("DayOfWeek must be Daily or Monday..Sunday.", "INVALID_DAY");
        if (meal is not ("Breakfast" or "Lunch" or "Snacks" or "Dinner"))
            throw DomainException.Validation("MealType must be Breakfast, Lunch, Snacks, or Dinner.", "INVALID_MEAL_TYPE");

        var id = await UpsertMessMenuAsync(new MessMenuUpsertRequest
        {
            HostelId = hostelId,
            MealPlanName = planName,
            DayOfWeek = day,
            MealType = meal,
            MenuItems = items,
            MonthlyFee = fee
        }, userId, actingUserName, correlationId, ct);

        return new EntityBulkCreatedItem { RecordId = id, Code = $"{day} · {meal}", Name = planName, Detail = items };
    }

    private async Task<EntityBulkCreatedItem> ImportRouteRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<TransportRouteDto> routes,
        int userId, string actingUserName, Guid? correlationId, CancellationToken ct)
    {
        var name = row.Get("Name");
        if (!decimal.TryParse(row.Get("Fare"), NumberStyles.Any, CultureInfo.InvariantCulture, out var fare) || fare < 0)
            throw DomainException.Validation("Fare must be a non-negative number.", "INVALID_FARE");

        var id = await UpsertRouteAsync(new TransportRouteUpsertRequest { Name = name, Fare = fare }, userId, actingUserName, correlationId, ct);
        routes.Add(new TransportRouteDto { RouteId = id, Name = name, Fare = fare });
        return new EntityBulkCreatedItem { RecordId = id, Code = $"RT-{id}", Name = name, Detail = $"INR {fare:0.##}/mo" };
    }

    private async Task<EntityBulkCreatedItem> ImportStopRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<TransportRouteDto> routes,
        int userId, string actingUserName, Guid? correlationId, CancellationToken ct)
    {
        var routeName = row.Get("RouteName");
        var name = row.Get("Name");
        if (!short.TryParse(row.Get("Sequence"), NumberStyles.Integer, CultureInfo.InvariantCulture, out var seq) || seq <= 0)
            throw DomainException.Validation("Sequence must be a positive integer.", "INVALID_SEQUENCE");
        if (!decimal.TryParse(row.Get("Fare"), NumberStyles.Any, CultureInfo.InvariantCulture, out var fare) || fare < 0)
            throw DomainException.Validation("Fare must be a non-negative number.", "INVALID_FARE");

        var route = routes.FirstOrDefault(r => string.Equals(r.Name.Trim(), routeName, StringComparison.OrdinalIgnoreCase))
            ?? throw DomainException.NotFound($"Transport Route '{routeName}' not found.");

        var id = await UpsertStopAsync(new TransportStopUpsertRequest { RouteId = route.RouteId, Name = name, Sequence = seq, Fare = fare }, userId, actingUserName, correlationId, ct);
        return new EntityBulkCreatedItem { RecordId = id, Code = $"#{seq}", Name = $"{route.Name} — {name}", Detail = $"INR {fare:0.##}/mo" };
    }

    private async Task<EntityBulkCreatedItem> ImportVehicleRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<TransportRouteDto> routes,
        int userId, string actingUserName, Guid? correlationId, CancellationToken ct)
    {
        var regNo = row.Get("RegNo").ToUpperInvariant();
        if (!short.TryParse(row.Get("Capacity"), NumberStyles.Integer, CultureInfo.InvariantCulture, out var cap) || cap <= 0)
            throw DomainException.Validation("Capacity must be a positive integer.", "INVALID_CAPACITY");
        var driver = row.Get("DriverName");
        var mobile = row.Get("DriverMobile");
        var routeName = row.Get("RouteName");
        if (string.IsNullOrWhiteSpace(driver) || string.IsNullOrWhiteSpace(mobile))
            throw DomainException.Validation("DriverName and DriverMobile are required.", "DRIVER_REQUIRED");

        int? routeId = null;
        if (!string.IsNullOrWhiteSpace(routeName))
        {
            var route = routes.FirstOrDefault(r => string.Equals(r.Name.Trim(), routeName, StringComparison.OrdinalIgnoreCase))
                ?? throw DomainException.NotFound($"Transport Route '{routeName}' not found.");
            routeId = route.RouteId;
        }

        var id = await UpsertVehicleAsync(new TransportVehicleUpsertRequest
        {
            RegNo = regNo,
            Capacity = cap,
            DriverName = driver,
            DriverMobile = mobile,
            RouteId = routeId
        }, userId, actingUserName, correlationId, ct);

        return new EntityBulkCreatedItem { RecordId = id, Code = regNo, Name = $"{driver} ({mobile})", Detail = $"{cap} seats" + (routeId.HasValue ? $" · {routeName}" : "") };
    }

    private static string NormalizeEntity(string? entity)
    {
        return (entity ?? "").Trim().ToLowerInvariant() switch
        {
            "hostel" or "hostels" => "hostels",
            "room" or "rooms" or "beds" or "hostelrooms" => "rooms",
            "mess" or "messmenu" or "messmenus" or "food" or "foods" => "mess",
            "route" or "routes" => "routes",
            "stop" or "stops" => "stops",
            "vehicle" or "vehicles" or "fleet" or "buses" => "vehicles",
            _ => throw DomainException.Validation($"Unsupported campus bulk-import entity '{entity}'.", "INVALID_ENTITY")
        };
    }
}
