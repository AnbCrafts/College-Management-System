using System.Globalization;
using System.Net.Mail;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Common;
using CMS.Business.Security;
using CMS.DataAccess.Core;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Faculty;

namespace CMS.Business.Modules.Faculty;

public interface IFacultyService
{
    Task<PagedResult<EmployeeListItemDto>> ListEmployeesAsync(int? departmentId, string? search, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default);
    Task<int> CreateEmployeeAsync(EmployeeCreateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<EmployeeCreateResult> CreateEmployeeWithCredentialsAsync(EmployeeCreateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<SubjectAllocationViewDto>> ListAllocationsAsync(int? academicYearId, int? departmentId, int userId, string roleCode, CancellationToken ct = default);
    Task<int> AssignAllocationAsync(SubjectAllocationRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteAllocationAsync(int allocationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<(byte[] Content, string ContentType, string FileName)> BuildBulkTemplateAsync(string entity, string format, int userId, string roleCode, CancellationToken ct = default);
    Task<EntityBulkImportResult> BulkImportAsync(string entity, string fileName, Stream fileStream, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<LeaveTypes>> ListLeaveTypesAsync(CancellationToken ct = default);
    Task<List<LeaveApplicationViewDto>> ListLeavesAsync(string? status, int userId, string roleCode, CancellationToken ct = default);
    Task<int> ApplyLeaveAsync(LeaveApplyRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideLeaveAsync(int leaveId, LeaveDecideRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class FacultyService : IFacultyService
{
    private static readonly string[] EmployeeColumns =
    [
        "EmployeeCode", "FirstName", "LastName", "Email", "Mobile", "DOB", "Gender",
        "DepartmentCode", "Designation", "JoiningDate", "ExperienceYears", "EmployeeType",
        "PortalRoleCode", "PortalUserName", "TempPassword"
    ];

    private static readonly string[] AllocationColumns =
    [
        "AcademicYearName", "EmployeeCode", "ProgramCode", "SemesterNo", "CourseCode", "SectionName", "WeeklyHours"
    ];

    private readonly IFacultyRepository _repo;
    private readonly IMastersRepository? _mastersRepo;
    private readonly IPasswordHasher? _hasher;
    private readonly IMalwareScanner? _scanner;

    public FacultyService(
        IFacultyRepository repo,
        IMastersRepository? mastersRepo = null,
        IPasswordHasher? hasher = null,
        IMalwareScanner? scanner = null)
    {
        _repo = repo;
        _mastersRepo = mastersRepo;
        _hasher = hasher;
        _scanner = scanner;
    }

    public Task<PagedResult<EmployeeListItemDto>> ListEmployeesAsync(
        int? departmentId, string? search, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListEmployeesAsync(departmentId, search, paging, userId, roleCode, ct);

    public async Task<int> CreateEmployeeAsync(
        EmployeeCreateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        (await CreateEmployeeWithCredentialsAsync(request, userId, actingUserName, correlationId, ct)).EmployeeId;

    public async Task<EmployeeCreateResult> CreateEmployeeWithCredentialsAsync(
        EmployeeCreateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        ValidateEmployeeRequest(request);

        string? plainPwd = null;
        string? pwdHash = null;
        if (request.CreatePortalLogin)
        {
            plainPwd = string.IsNullOrWhiteSpace(request.TempPassword)
                ? TabularSpreadsheetHelper.GenerateTempPassword()
                : request.TempPassword.Trim();
            TabularSpreadsheetHelper.ValidatePasswordStrength(plainPwd);
            request.TempPassword = plainPwd;
            pwdHash = _hasher?.HashPassword(plainPwd)
                ?? throw new InvalidOperationException("IPasswordHasher is not configured.");
        }

        var empId = await _repo.CreateEmployeeAsync(request, userId, actingUserName, correlationId, pwdHash, ct);
        var deptCode = string.Empty;
        if (_mastersRepo != null)
        {
            var depts = (await _mastersRepo.ListCatalogAsync("Departments", null, new PagedRequest { PageSize = 100 },
                r => (Id: r.GetInt32("DepartmentId"), Code: r.GetString("Code")), ct)).Items;
            deptCode = depts.FirstOrDefault(d => d.Id == request.DepartmentId).Code ?? string.Empty;
        }

        var empCode = request.EmployeeCode.Trim().ToUpperInvariant();
        var portalUser = request.CreatePortalLogin
            ? (string.IsNullOrWhiteSpace(request.PortalUserName) ? empCode : request.PortalUserName.Trim())
            : null;

        return new EmployeeCreateResult
        {
            EmployeeId = empId,
            EmployeeCode = empCode,
            FullName = $"{request.FirstName.Trim()} {request.LastName.Trim()}".Trim(),
            Email = request.Email.Trim(),
            DepartmentCode = deptCode,
            Designation = request.Designation.Trim(),
            EmployeeType = request.EmployeeType,
            LoginCreated = request.CreatePortalLogin,
            PortalRoleCode = request.CreatePortalLogin ? request.PortalRoleCode : null,
            PortalUserName = portalUser,
            TempPassword = plainPwd
        };
    }

    public Task<List<SubjectAllocationViewDto>> ListAllocationsAsync(
        int? academicYearId, int? departmentId, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListAllocationsAsync(academicYearId, departmentId, userId, roleCode, ct);

    public Task<int> AssignAllocationAsync(
        SubjectAllocationRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.AssignAllocationAsync(request, userId, actingUserName, correlationId, ct);

    public Task DeleteAllocationAsync(int allocationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteAllocationAsync(allocationId, userId, actingUserName, correlationId, ct);

    public async Task<(byte[] Content, string ContentType, string FileName)> BuildBulkTemplateAsync(
        string entity, string format, int userId, string roleCode, CancellationToken ct = default)
    {
        var normalized = NormalizeEntity(entity);
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);

        if (normalized == "employees")
        {
            var deptCode = "CSE";
            if (_mastersRepo != null)
            {
                var depts = (await _mastersRepo.ListCatalogAsync("Departments", null, new PagedRequest { PageSize = 1 },
                    r => r.GetString("Code"), ct)).Items;
                if (depts.Count > 0) deptCode = depts[0];
            }

            List<string[]> sample =
            [
                [
                    "FAC-001", "Meera", "Nair", "meera.nair@college.edu", "9876501234",
                    "1988-08-20", "Female", deptCode, "Assistant Professor", DateTime.UtcNow.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
                    "6.5", "Teaching", "FAC", "", "Faculty@123"
                ]
            ];
            List<string[]> guide =
            [
                ["Column", "Required", "Format / Constraints", "Example"],
                ["EmployeeCode", "Yes", "Unique employee code (max 30 chars, uppercased)", "FAC-001"],
                ["FirstName", "Yes", "First name (max 100 chars)", "Meera"],
                ["LastName", "Yes", "Last name (max 100 chars)", "Nair"],
                ["Email", "Yes", "Unique valid email in college", "meera.nair@college.edu"],
                ["Mobile", "Yes", "Phone number (max 20 chars)", "9876501234"],
                ["DOB", "Yes", "YYYY-MM-DD (or Excel date)", "1988-08-20"],
                ["Gender", "Yes", "Male / Female / Other", "Female"],
                ["DepartmentCode", "Yes", "Existing Department Code in this college", deptCode],
                ["Designation", "Yes", "e.g. Assistant Professor, Professor, Lab Assistant", "Assistant Professor"],
                ["JoiningDate", "Optional", "YYYY-MM-DD (defaults to today; >= DOB)", DateTime.UtcNow.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)],
                ["ExperienceYears", "Optional", "Decimal >= 0 (defaults to 0)", "6.5"],
                ["EmployeeType", "Optional", "Teaching or NonTeaching (defaults to Teaching)", "Teaching"],
                ["PortalRoleCode", "Optional", "FAC | HOD | LIB | WRD | EXC | ACC | RG | MG (defaults to FAC)", "FAC"],
                ["PortalUserName", "Optional", "Blank uses EmployeeCode as login username", ""],
                ["TempPassword", "Optional", ">=8 chars with upper+lower+digit (auto-generated if blank)", "Faculty@123"]
            ];

            var bytes = isXlsx
                ? TabularSpreadsheetHelper.BuildSampleXlsx("Faculty", EmployeeColumns, sample, guide)
                : TabularSpreadsheetHelper.BuildSampleCsv(EmployeeColumns, sample);
            return (bytes, isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv", $"CMS_Faculty_Template.{(isXlsx ? "xlsx" : "csv")}");
        }

        // allocations
        var ayName = $"{DateTime.UtcNow.Year}-{(DateTime.UtcNow.Year + 1) % 100:00}";
        var empCode = "FAC-001";
        var progCode = "BTECH-CSE";
        var courseCode = "CS101";
        var secName = "A";
        byte semNo = 1;

        if (_mastersRepo != null)
        {
            var years = (await _mastersRepo.ListCatalogAsync("AcademicYears", null, new PagedRequest { PageSize = 10 },
                r => (Name: r.GetString("Name"), IsActive: r.GetBoolean("IsActive")), ct)).Items;
            if (years.Count > 0)
                ayName = years.FirstOrDefault(y => y.IsActive).Name ?? years[0].Name;

            var courses = (await _mastersRepo.ListCatalogAsync("Courses", null, new PagedRequest { PageSize = 1 },
                r => (ProgCode: r.GetString("ProgramCode"), Sem: r.GetByte("SemesterNo"), Code: r.GetString("Code")), ct)).Items;
            if (courses.Count > 0)
            {
                progCode = courses[0].ProgCode;
                semNo = courses[0].Sem;
                courseCode = courses[0].Code;
            }

            var secs = (await _mastersRepo.ListCatalogAsync("Sections", null, new PagedRequest { PageSize = 1 },
                r => r.GetString("Name"), ct)).Items;
            if (secs.Count > 0) secName = secs[0];
        }

        var emps = (await _repo.ListEmployeesAsync(null, null, new PagedRequest { PageSize = 1 }, userId, roleCode, ct)).Items;
        if (emps.Count > 0) empCode = emps[0].EmployeeCode;

        List<string[]> allocSample = [[ayName, empCode, progCode, semNo.ToString(CultureInfo.InvariantCulture), courseCode, secName, "4"]];
        List<string[]> allocGuide =
        [
            ["Column", "Required", "Format / Constraints", "Example"],
            ["AcademicYearName", "Optional", "Existing Academic Year (defaults to active year)", ayName],
            ["EmployeeCode", "Yes", "Existing active Faculty EmployeeCode", empCode],
            ["ProgramCode", "Optional", "Cross-checked with Course & Section Program", progCode],
            ["SemesterNo", "Optional", "Cross-checked with Course & Section Semester (1..12)", semNo.ToString(CultureInfo.InvariantCulture)],
            ["CourseCode", "Yes", "Existing Course Code", courseCode],
            ["SectionName", "Yes", "Section under matching Program, Year & Semester", secName],
            ["WeeklyHours", "Optional", "1..40 (defaults to 4)", "4"]
        ];

        var allocBytes = isXlsx
            ? TabularSpreadsheetHelper.BuildSampleXlsx("Allocations", AllocationColumns, allocSample, allocGuide)
            : TabularSpreadsheetHelper.BuildSampleCsv(AllocationColumns, allocSample);
        return (allocBytes, isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv", $"CMS_Allocations_Template.{(isXlsx ? "xlsx" : "csv")}");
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
        if (_mastersRepo == null)
            throw new InvalidOperationException("FacultyService requires IMastersRepository for bulk import.");

        var normalized = NormalizeEntity(entity);
        return normalized == "employees"
            ? await BulkImportEmployeesAsync(fileName, fileStream, userId, actingUserName, correlationId, ct)
            : await BulkImportAllocationsAsync(fileName, fileStream, userId, roleCode, actingUserName, correlationId, ct);
    }

    private async Task<EntityBulkImportResult> BulkImportEmployeesAsync(
        string fileName, Stream fileStream, int userId, string actingUserName, Guid? correlationId, CancellationToken ct)
    {
        if (_hasher == null)
            throw new InvalidOperationException("IPasswordHasher is required for faculty bulk import.");

        var rows = await TabularSpreadsheetHelper.ScanAndParseAsync(
            _scanner, fileName, fileStream, ["EmployeeCode", "FirstName", "Email", "DepartmentCode"], ct);

        var depts = (await _mastersRepo!.ListCatalogAsync("Departments", null, new PagedRequest { PageSize = 100 },
            r => (Id: r.GetInt32("DepartmentId"), Code: r.GetString("Code")), ct)).Items;

        var result = new EntityBulkImportResult { Entity = "employees", FileName = Path.GetFileName(fileName), TotalRows = rows.Count };

        foreach (var row in rows)
        {
            var rawMap = row.ToColumnMap(EmployeeColumns);
            var empCode = row.Get("EmployeeCode").ToUpperInvariant();
            var fullName = $"{row.Get("FirstName")} {row.Get("LastName")}".Trim();

            try
            {
                var deptCode = row.Get("DepartmentCode");
                var dept = depts.FirstOrDefault(d => string.Equals(d.Code, deptCode, StringComparison.OrdinalIgnoreCase));
                if (dept.Id <= 0)
                    throw DomainException.Validation($"Unknown DepartmentCode '{deptCode}'.", "INVALID_DEPARTMENT");

                if (!TabularSpreadsheetHelper.TryParseDate(row.Get("DOB"), out var dob))
                    throw DomainException.Validation("Invalid DOB (expected YYYY-MM-DD).", "INVALID_DOB");

                var joining = DateTime.UtcNow.Date;
                if (!string.IsNullOrWhiteSpace(row.Get("JoiningDate")) && !TabularSpreadsheetHelper.TryParseDate(row.Get("JoiningDate"), out joining))
                    throw DomainException.Validation("Invalid JoiningDate (expected YYYY-MM-DD).", "INVALID_JOINING_DATE");

                decimal exp = 0;
                if (!string.IsNullOrWhiteSpace(row.Get("ExperienceYears")) && !decimal.TryParse(row.Get("ExperienceYears"), NumberStyles.Float, CultureInfo.InvariantCulture, out exp))
                    throw DomainException.Validation("ExperienceYears must be numeric >= 0.", "INVALID_EXPERIENCE");

                var empTypeRaw = string.IsNullOrWhiteSpace(row.Get("EmployeeType")) ? "Teaching" : row.Get("EmployeeType");
                var empType = string.Equals(empTypeRaw, "NonTeaching", StringComparison.OrdinalIgnoreCase)
                    ? "NonTeaching"
                    : string.Equals(empTypeRaw, "Teaching", StringComparison.OrdinalIgnoreCase)
                        ? "Teaching"
                        : throw DomainException.Validation($"EmployeeType '{empTypeRaw}' must be Teaching or NonTeaching.", "INVALID_EMPLOYEE_TYPE");

                var portalRole = string.IsNullOrWhiteSpace(row.Get("PortalRoleCode")) ? "FAC" : row.Get("PortalRoleCode").ToUpperInvariant();
                if (portalRole is not ("FAC" or "HOD" or "LIB" or "WRD" or "EXC" or "RG" or "ACC" or "MG"))
                    throw DomainException.Validation($"PortalRoleCode '{portalRole}' must be FAC, HOD, LIB, WRD, EXC, RG, ACC, or MG.", "INVALID_ROLE");

                var genderRaw = row.Get("Gender");
                var gender = string.IsNullOrWhiteSpace(genderRaw) ? "Other" : CultureInfo.InvariantCulture.TextInfo.ToTitleCase(genderRaw.ToLowerInvariant());

                var created = await CreateEmployeeWithCredentialsAsync(new EmployeeCreateRequest
                {
                    EmployeeCode = empCode,
                    FirstName = row.Get("FirstName"),
                    LastName = row.Get("LastName"),
                    Email = row.Get("Email"),
                    Mobile = row.Get("Mobile"),
                    DOB = dob,
                    Gender = gender,
                    DepartmentId = dept.Id,
                    Designation = string.IsNullOrWhiteSpace(row.Get("Designation")) ? "Assistant Professor" : row.Get("Designation"),
                    JoiningDate = joining,
                    ExperienceYears = exp,
                    EmployeeType = empType,
                    CreatePortalLogin = true,
                    PortalRoleCode = portalRole,
                    PortalUserName = string.IsNullOrWhiteSpace(row.Get("PortalUserName")) ? null : row.Get("PortalUserName"),
                    TempPassword = string.IsNullOrWhiteSpace(row.Get("TempPassword")) ? null : row.Get("TempPassword")
                }, userId, actingUserName, correlationId, ct);

                result.AddedItems.Add(new EntityBulkCreatedItem
                {
                    RecordId = created.EmployeeId,
                    Code = created.EmployeeCode,
                    Name = created.FullName,
                    Detail = $"{dept.Code} · {created.Designation} ({created.PortalRoleCode})",
                    PortalUserName = created.PortalUserName,
                    TempPassword = created.TempPassword
                });
            }
            catch (DomainException ex)
            {
                result.FailedRows.Add(new EntityBulkRowError
                {
                    RowNumber = row.RowNumber,
                    Identifier = empCode,
                    Summary = fullName,
                    ErrorReason = ex.Message,
                    Values = rawMap
                });
            }
        }

        result.AddedCount = result.AddedItems.Count;
        result.SkippedCount = result.FailedRows.Count;
        return result;
    }

    private async Task<EntityBulkImportResult> BulkImportAllocationsAsync(
        string fileName, Stream fileStream, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct)
    {
        var rows = await TabularSpreadsheetHelper.ScanAndParseAsync(
            _scanner, fileName, fileStream, ["EmployeeCode", "CourseCode", "SectionName"], ct);

        var mastersRepo = _mastersRepo ?? throw new InvalidOperationException("MastersRepository is required for allocation bulk import.");
        var years = await TabularSpreadsheetHelper.LoadAllPagesAsync(p => mastersRepo.ListCatalogAsync("AcademicYears", null, new PagedRequest { Page = p, PageSize = 100 },
            r => (Id: r.GetInt32("AcademicYearId"), Name: r.GetString("Name"), IsActive: r.GetBoolean("IsActive")), ct), ct: ct);
        var courses = await TabularSpreadsheetHelper.LoadAllPagesAsync(p => mastersRepo.ListCatalogAsync("Courses", null, new PagedRequest { Page = p, PageSize = 100 },
            r => (Id: r.GetInt32("CourseId"), ProgId: r.GetInt32("ProgramId"), ProgCode: r.GetString("ProgramCode"), Sem: r.GetByte("SemesterNo"), Code: r.GetString("Code"), Name: r.GetString("Name")), ct), ct: ct);
        var sections = await TabularSpreadsheetHelper.LoadAllPagesAsync(p => mastersRepo.ListCatalogAsync("Sections", null, new PagedRequest { Page = p, PageSize = 100 },
            r => (Id: r.GetInt32("SectionId"), ProgId: r.GetInt32("ProgramId"), AyId: r.GetInt32("AcademicYearId"), Sem: r.GetByte("SemesterNo"), Name: r.GetString("Name")), ct), ct: ct);
        var emps = await TabularSpreadsheetHelper.LoadAllPagesAsync(p => _repo.ListEmployeesAsync(null, null, new PagedRequest { Page = p, PageSize = 100 }, userId, roleCode, ct), ct: ct);

        var result = new EntityBulkImportResult { Entity = "allocations", FileName = Path.GetFileName(fileName), TotalRows = rows.Count };

        foreach (var row in rows)
        {
            var rawMap = row.ToColumnMap(AllocationColumns);
            var empCode = row.Get("EmployeeCode").ToUpperInvariant();
            var courseCode = row.Get("CourseCode").ToUpperInvariant();
            var secName = row.Get("SectionName").ToUpperInvariant();

            try
            {
                var ayRaw = row.Get("AcademicYearName");
                var ay = !string.IsNullOrWhiteSpace(ayRaw)
                    ? years.FirstOrDefault(y => string.Equals(y.Name, ayRaw, StringComparison.OrdinalIgnoreCase))
                    : years.FirstOrDefault(y => y.IsActive);
                if (ay.Id <= 0 && string.IsNullOrWhiteSpace(ayRaw) && years.Count > 0)
                    ay = years[0];
                if (ay.Id <= 0)
                    throw DomainException.Validation(string.IsNullOrWhiteSpace(ayRaw) ? "No AcademicYear configured." : $"Unknown AcademicYear '{ayRaw}'.", "INVALID_ACADEMIC_YEAR");

                var emp = emps.FirstOrDefault(e => string.Equals(e.EmployeeCode, empCode, StringComparison.OrdinalIgnoreCase))
                    ?? throw DomainException.Validation($"Unknown EmployeeCode '{empCode}'.", "INVALID_EMPLOYEE");

                var course = courses.FirstOrDefault(c => string.Equals(c.Code, courseCode, StringComparison.OrdinalIgnoreCase));
                if (course.Id <= 0)
                    throw DomainException.Validation($"Unknown CourseCode '{courseCode}'.", "INVALID_COURSE");

                var progFilter = row.Get("ProgramCode");
                if (!string.IsNullOrWhiteSpace(progFilter) && !string.Equals(course.ProgCode, progFilter, StringComparison.OrdinalIgnoreCase))
                    throw DomainException.Validation($"Course '{course.Code}' belongs to Program '{course.ProgCode}', not '{progFilter}'.", "PROGRAM_MISMATCH");

                if (!string.IsNullOrWhiteSpace(row.Get("SemesterNo")) && (!byte.TryParse(row.Get("SemesterNo"), out var semFilter) || semFilter != course.Sem))
                    throw DomainException.Validation($"Course '{course.Code}' is Semester {course.Sem}, does not match SemesterNo '{row.Get("SemesterNo")}'.", "SEMESTER_MISMATCH");

                var sec = sections.FirstOrDefault(s =>
                    s.ProgId == course.ProgId &&
                    s.AyId == ay.Id &&
                    s.Sem == course.Sem &&
                    string.Equals(s.Name, secName, StringComparison.OrdinalIgnoreCase));
                if (sec.Id <= 0)
                    throw DomainException.Validation($"Section '{secName}' not found for {course.ProgCode} Sem {course.Sem} in {ay.Name}.", "INVALID_SECTION");

                byte hrs = 4;
                if (!string.IsNullOrWhiteSpace(row.Get("WeeklyHours")) && (!byte.TryParse(row.Get("WeeklyHours"), out hrs) || hrs is < 1 or > 40))
                    throw DomainException.Validation("WeeklyHours must be between 1 and 40.", "INVALID_WEEKLY_HOURS");

                var id = await _repo.AssignAllocationAsync(new SubjectAllocationRequest
                {
                    AcademicYearId = ay.Id,
                    EmployeeId = emp.EmployeeId,
                    CourseId = course.Id,
                    SectionId = sec.Id,
                    WeeklyHours = hrs
                }, userId, actingUserName, correlationId, ct);

                result.AddedItems.Add(new EntityBulkCreatedItem
                {
                    RecordId = id,
                    Code = $"{course.Code} · {emp.EmployeeCode}",
                    Name = $"{course.Name} → {emp.FirstName} {emp.LastName}",
                    Detail = $"{course.ProgCode} Sem {course.Sem} Sec {sec.Name} ({hrs} h/w)"
                });
            }
            catch (DomainException ex)
            {
                result.FailedRows.Add(new EntityBulkRowError
                {
                    RowNumber = row.RowNumber,
                    Identifier = $"{empCode} / {courseCode}",
                    Summary = secName,
                    ErrorReason = ex.Message,
                    Values = rawMap
                });
            }
        }

        result.AddedCount = result.AddedItems.Count;
        result.SkippedCount = result.FailedRows.Count;
        return result;
    }

    private static string NormalizeEntity(string entity)
    {
        if (string.Equals(entity, "allocations", StringComparison.OrdinalIgnoreCase) || string.Equals(entity, "subjectallocations", StringComparison.OrdinalIgnoreCase))
            return "allocations";
        if (string.Equals(entity, "employees", StringComparison.OrdinalIgnoreCase) || string.Equals(entity, "faculty", StringComparison.OrdinalIgnoreCase))
            return "employees";
        throw DomainException.Validation($"Unsupported faculty bulk entity '{entity}'.", "INVALID_ENTITY");
    }

    private static void ValidateEmployeeRequest(EmployeeCreateRequest r)
    {
        if (string.IsNullOrWhiteSpace(r.EmployeeCode) || r.EmployeeCode.Trim().Length > 30)
            throw DomainException.Validation("EmployeeCode is required (max 30 chars).", "INVALID_EMPLOYEE_CODE");
        if (string.IsNullOrWhiteSpace(r.FirstName) || string.IsNullOrWhiteSpace(r.LastName))
            throw DomainException.Validation("FirstName and LastName are required.", "INVALID_NAME");
        if (string.IsNullOrWhiteSpace(r.Email) || !MailAddress.TryCreate(r.Email.Trim(), out _))
            throw DomainException.Validation("Valid Email is required.", "INVALID_EMAIL");
        if (string.IsNullOrWhiteSpace(r.Mobile))
            throw DomainException.Validation("Mobile is required.", "INVALID_MOBILE");
        if (r.DepartmentId <= 0)
            throw DomainException.Validation("Department is required.", "INVALID_DEPARTMENT");
        if (string.IsNullOrWhiteSpace(r.Designation))
            throw DomainException.Validation("Designation is required.", "INVALID_DESIGNATION");
        if (r.DOB == default || r.DOB > DateTime.UtcNow.Date)
            throw DomainException.Validation("DOB must be a valid past date.", "INVALID_DOB");
        if (r.JoiningDate < r.DOB)
            throw DomainException.Validation("JoiningDate cannot be earlier than DOB.", "INVALID_JOINING_DATE");
        if (r.ExperienceYears < 0)
            throw DomainException.Validation("ExperienceYears cannot be negative.", "INVALID_EXPERIENCE");
        if (r.EmployeeType is not ("Teaching" or "NonTeaching"))
            throw DomainException.Validation("EmployeeType must be Teaching or NonTeaching.", "INVALID_EMPLOYEE_TYPE");
    }

    public Task<List<LeaveTypes>> ListLeaveTypesAsync(CancellationToken ct = default) =>
        _repo.ListLeaveTypesAsync(ct);

    public Task<List<LeaveApplicationViewDto>> ListLeavesAsync(string? status, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.ListLeavesAsync(status, userId, roleCode, ct);

    public Task<int> ApplyLeaveAsync(
        LeaveApplyRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.ApplyLeaveAsync(request, userId, actingUserName, correlationId, ct);

    public Task DecideLeaveAsync(
        int leaveId, LeaveDecideRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DecideLeaveAsync(leaveId, request, userId, roleCode, actingUserName, correlationId, ct);
}
