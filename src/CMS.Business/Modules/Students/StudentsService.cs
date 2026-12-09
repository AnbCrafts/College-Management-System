using System.Net.Mail;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Common;
using CMS.Business.Security;
using CMS.DataAccess.Core;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Masters;
using CMS.Models.Students;

namespace CMS.Business.Modules.Students;

public interface IStudentsService
{
    Task<PagedResult<StudentListItemDto>> SearchStudentsAsync(StudentSearchFilter filter, int userId, string roleCode, CancellationToken ct = default);
    Task<Student360Dto> GetStudent360Async(int studentId, int userId, string roleCode, CancellationToken ct = default);
    Task<List<PromotionEvaluationRowDto>> ExecutePromotionAsync(PromotionExecuteRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateStatusAsync(int studentId, StudentStatusUpdateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<CreateStudentResult> CreateStudentAsync(CreateStudentRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<(byte[] Content, string ContentType, string FileName)> BuildBulkTemplateAsync(string format, CancellationToken ct = default);
    Task<StudentBulkImportResult> BulkImportStudentsAsync(
        string fileName,
        Stream fileStream,
        int? defaultProgramId,
        int? defaultBatchId,
        int? defaultSectionId,
        byte? defaultSemesterNo,
        int? defaultAcademicYearId,
        int userId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default);
}

public sealed class StudentsService : IStudentsService
{
    private readonly IStudentsRepository _repo;
    private readonly IMastersRepository? _mastersRepo;
    private readonly IPasswordHasher? _hasher;
    private readonly IMalwareScanner? _scanner;

    public StudentsService(
        IStudentsRepository repo,
        IMastersRepository? mastersRepo = null,
        IPasswordHasher? hasher = null,
        IMalwareScanner? scanner = null)
    {
        _repo = repo;
        _mastersRepo = mastersRepo;
        _hasher = hasher;
        _scanner = scanner;
    }

    public Task<PagedResult<StudentListItemDto>> SearchStudentsAsync(
        StudentSearchFilter filter, int userId, string roleCode, CancellationToken ct = default) =>
        _repo.SearchStudentsAsync(filter, userId, roleCode, ct);

    public async Task<Student360Dto> GetStudent360Async(
        int studentId, int userId, string roleCode, CancellationToken ct = default) =>
        await _repo.GetStudent360Async(studentId, userId, roleCode, ct)
        ?? throw DomainException.NotFound("Student not found.");

    public Task<List<PromotionEvaluationRowDto>> ExecutePromotionAsync(
        PromotionExecuteRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.StudentIds.Count == 0)
            throw DomainException.Validation("Select at least one student for promotion evaluation.", "NO_STUDENTS_SELECTED");

        return _repo.ExecutePromotionAsync(request, userId, actingUserName, correlationId, ct);
    }

    public Task UpdateStatusAsync(
        int studentId, StudentStatusUpdateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.UpdateStatusAsync(studentId, request.Status, request.Remarks, userId, actingUserName, correlationId, ct);

    public async Task<CreateStudentResult> CreateStudentAsync(
        CreateStudentRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        ValidateStudentRequest(request);

        string? plainTempPwd = null;
        string? tempPwdHash = null;
        if (request.CreatePortalLogin)
        {
            plainTempPwd = string.IsNullOrWhiteSpace(request.TempPassword)
                ? TabularSpreadsheetHelper.GenerateTempPassword()
                : request.TempPassword.Trim();
            TabularSpreadsheetHelper.ValidatePasswordStrength(plainTempPwd);
            request.TempPassword = plainTempPwd;
            tempPwdHash = _hasher?.HashPassword(plainTempPwd)
                ?? throw new InvalidOperationException("IPasswordHasher is not configured.");
        }

        var (studentId, enrolmentNo) = await _repo.CreateStudentAsync(request, tempPwdHash, userId, actingUserName, correlationId, ct);

        string programCode = string.Empty;
        string? sectionName = null;
        if (_mastersRepo != null)
        {
            var progs = await _mastersRepo.ListCatalogAsync("Programs", null, new PagedRequest { PageSize = 100 },
                r => (Id: r.GetInt32("ProgramId"), Code: r.GetString("Code")), ct);
            programCode = progs.Items.FirstOrDefault(p => p.Id == request.ProgramId).Code ?? string.Empty;

            if (request.SectionId.HasValue)
            {
                var secs = await _mastersRepo.ListCatalogAsync("Sections", request.ProgramId, new PagedRequest { PageSize = 100 },
                    r => (Id: r.GetInt32("SectionId"), Name: r.GetString("Name")), ct);
                sectionName = secs.Items.FirstOrDefault(s => s.Id == request.SectionId.Value).Name;
            }
        }

        var portalUser = request.CreatePortalLogin
            ? (string.IsNullOrWhiteSpace(request.PortalUserName) ? enrolmentNo : request.PortalUserName.Trim())
            : null;

        return new CreateStudentResult
        {
            StudentId = studentId,
            EnrolmentNo = enrolmentNo,
            FullName = $"{request.FirstName.Trim()} {request.LastName.Trim()}".Trim(),
            Email = request.Email.Trim(),
            ProgramCode = programCode,
            SectionName = sectionName,
            CurrentSemesterNo = request.CurrentSemesterNo,
            LoginCreated = request.CreatePortalLogin,
            PortalUserName = portalUser,
            TempPassword = plainTempPwd
        };
    }

    public async Task<(byte[] Content, string ContentType, string FileName)> BuildBulkTemplateAsync(string format, CancellationToken ct = default)
    {
        var progCode = "BTECH-CSE";
        var batchName = $"{DateTime.UtcNow.Year}-{DateTime.UtcNow.Year + 4}";
        var secName = "A";
        byte semNo = 1;

        if (_mastersRepo != null)
        {
            var progs = await _mastersRepo.ListCatalogAsync("Programs", null, new PagedRequest { PageSize = 1 },
                r => (Id: r.GetInt32("ProgramId"), Code: r.GetString("Code")), ct);
            if (progs.Items.Count > 0)
            {
                progCode = progs.Items[0].Code;
                var pid = progs.Items[0].Id;

                var batches = await _mastersRepo.ListCatalogAsync("Batches", pid, new PagedRequest { PageSize = 1 },
                    r => r.GetString("Name"), ct);
                if (batches.Items.Count > 0)
                    batchName = batches.Items[0];

                var secs = await _mastersRepo.ListCatalogAsync("Sections", pid, new PagedRequest { PageSize = 1 },
                    r => (Name: r.GetString("Name"), Sem: r.GetByte("SemesterNo")), ct);
                if (secs.Items.Count > 0)
                {
                    secName = secs.Items[0].Name;
                    semNo = secs.Items[0].Sem;
                }
            }
        }

        if (string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase))
        {
            return (
                StudentBulkSpreadsheetHelper.BuildSampleXlsx(progCode, batchName, secName, semNo),
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                "CMS_Student_Import_Template.xlsx"
            );
        }

        return (
            StudentBulkSpreadsheetHelper.BuildSampleCsv(progCode, batchName, secName, semNo),
            "text/csv",
            "CMS_Student_Import_Template.csv"
        );
    }

    public async Task<StudentBulkImportResult> BulkImportStudentsAsync(
        string fileName,
        Stream fileStream,
        int? defaultProgramId,
        int? defaultBatchId,
        int? defaultSectionId,
        byte? defaultSemesterNo,
        int? defaultAcademicYearId,
        int userId,
        string actingUserName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        if (_mastersRepo == null || _hasher == null)
            throw new InvalidOperationException("StudentsService requires MastersRepository and PasswordHasher for bulk import.");

        var rows = await TabularSpreadsheetHelper.ScanAndParseAsync(_scanner, fileName, fileStream, ["FirstName", "Email"], ct);

        var progs = await TabularSpreadsheetHelper.LoadAllPagesAsync(p => _mastersRepo.ListCatalogAsync("Programs", null, new PagedRequest { Page = p, PageSize = 100 },
            r => (Id: r.GetInt32("ProgramId"), Code: r.GetString("Code")), ct), ct: ct);
        var batches = await TabularSpreadsheetHelper.LoadAllPagesAsync(p => _mastersRepo.ListCatalogAsync("Batches", null, new PagedRequest { Page = p, PageSize = 100 },
            r => (Id: r.GetInt32("BatchId"), ProgramId: r.GetInt32("ProgramId"), Name: r.GetString("Name")), ct), ct: ct);
        var sections = await TabularSpreadsheetHelper.LoadAllPagesAsync(p => _mastersRepo.ListCatalogAsync("Sections", null, new PagedRequest { Page = p, PageSize = 100 },
            r => (Id: r.GetInt32("SectionId"), ProgramId: r.GetInt32("ProgramId"), Sem: r.GetByte("SemesterNo"), Name: r.GetString("Name")), ct), ct: ct);

        var result = new StudentBulkImportResult
        {
            TotalRows = rows.Count,
            FileName = Path.GetFileName(fileName)
        };

        foreach (var row in rows)
        {
            var firstName = row.Get("firstname");
            var lastName = row.Get("lastname");
            var email = row.Get("email");
            var mobile = row.Get("mobile");
            var dobRaw = row.Get("dob");
            var gender = row.Get("gender");
            var address = row.Get("address");
            var progCodeRaw = row.Get("programcode");
            var batchNameRaw = row.Get("batchname");
            var secNameRaw = row.Get("sectionname");
            var semRaw = row.Get("semesterno");
            var rollNo = row.Get("rollno");
            var portalUser = row.Get("portalusername");
            if (portalUser.StartsWith("(blank", StringComparison.OrdinalIgnoreCase))
                portalUser = string.Empty;
            var tempPwd = row.Get("temppassword");

            try
            {
                var matchedProg = !string.IsNullOrWhiteSpace(progCodeRaw)
                    ? progs.FirstOrDefault(p => string.Equals(p.Code, progCodeRaw, StringComparison.OrdinalIgnoreCase))
                    : (defaultProgramId.HasValue ? progs.FirstOrDefault(p => p.Id == defaultProgramId.Value) : default);

                if (matchedProg.Id <= 0)
                    throw DomainException.Validation(
                        string.IsNullOrWhiteSpace(progCodeRaw) ? "ProgramCode is required." : $"Unknown ProgramCode '{progCodeRaw}'.",
                        "INVALID_PROGRAM");

                byte semNo = defaultSemesterNo ?? 1;
                if (!string.IsNullOrWhiteSpace(semRaw))
                {
                    if (!byte.TryParse(semRaw, out semNo) || semNo < 1 || semNo > 12)
                        throw DomainException.Validation($"Invalid SemesterNo '{semRaw}' (must be 1..12).", "INVALID_SEMESTER");
                }

                var matchedBatch = !string.IsNullOrWhiteSpace(batchNameRaw)
                    ? batches.FirstOrDefault(b => b.ProgramId == matchedProg.Id && string.Equals(b.Name, batchNameRaw, StringComparison.OrdinalIgnoreCase))
                    : (defaultBatchId.HasValue ? batches.FirstOrDefault(b => b.Id == defaultBatchId.Value && b.ProgramId == matchedProg.Id) : default);

                if (matchedBatch.Id <= 0)
                    throw DomainException.Validation(
                        string.IsNullOrWhiteSpace(batchNameRaw) ? "BatchName is required." : $"Batch '{batchNameRaw}' not found for Program '{matchedProg.Code}'.",
                        "INVALID_BATCH");

                int? matchedSecId = null;
                string? matchedSecName = null;
                if (!string.IsNullOrWhiteSpace(secNameRaw))
                {
                    var sec = sections.FirstOrDefault(s =>
                        s.ProgramId == matchedProg.Id &&
                        s.Sem == semNo &&
                        string.Equals(s.Name, secNameRaw, StringComparison.OrdinalIgnoreCase));
                    if (sec.Id <= 0)
                        sec = sections.FirstOrDefault(s =>
                            s.ProgramId == matchedProg.Id &&
                            string.Equals(s.Name, secNameRaw, StringComparison.OrdinalIgnoreCase));
                    if (sec.Id <= 0)
                        throw DomainException.Validation($"Section '{secNameRaw}' not found for Program '{matchedProg.Code}' Sem {semNo}.", "INVALID_SECTION");
                    matchedSecId = sec.Id;
                    matchedSecName = sec.Name;
                }
                else if (defaultSectionId.HasValue)
                {
                    var sec = sections.FirstOrDefault(s => s.Id == defaultSectionId.Value && s.ProgramId == matchedProg.Id);
                    if (sec.Id > 0)
                    {
                        matchedSecId = sec.Id;
                        matchedSecName = sec.Name;
                    }
                }

                if (!StudentBulkSpreadsheetHelper.TryParseDate(dobRaw, out var dob))
                    throw DomainException.Validation($"Invalid DOB '{dobRaw}' (use YYYY-MM-DD).", "INVALID_DOB");

                var req = new CreateStudentRequest
                {
                    FirstName = firstName,
                    LastName = lastName,
                    Email = email,
                    Mobile = mobile,
                    DOB = dob,
                    Gender = string.IsNullOrWhiteSpace(gender) ? "Other" : gender,
                    Address = address,
                    ProgramId = matchedProg.Id,
                    BatchId = matchedBatch.Id,
                    SectionId = matchedSecId,
                    CurrentSemesterNo = semNo,
                    AcademicYearId = defaultAcademicYearId,
                    RollNo = string.IsNullOrWhiteSpace(rollNo) ? null : rollNo,
                    CreatePortalLogin = true,
                    PortalUserName = string.IsNullOrWhiteSpace(portalUser) ? null : portalUser,
                    TempPassword = string.IsNullOrWhiteSpace(tempPwd) ? null : tempPwd
                };

                ValidateStudentRequest(req);

                var plainPwd = string.IsNullOrWhiteSpace(req.TempPassword) ? TabularSpreadsheetHelper.GenerateTempPassword() : req.TempPassword.Trim();
                TabularSpreadsheetHelper.ValidatePasswordStrength(plainPwd);
                req.TempPassword = plainPwd;
                var hash = _hasher.HashPassword(plainPwd);

                var (studentId, enrolmentNo) = await _repo.CreateStudentAsync(req, hash, userId, actingUserName, correlationId, ct);

                result.AddedStudents.Add(new CreateStudentResult
                {
                    StudentId = studentId,
                    EnrolmentNo = enrolmentNo,
                    FullName = $"{req.FirstName.Trim()} {req.LastName.Trim()}".Trim(),
                    Email = req.Email.Trim(),
                    ProgramCode = matchedProg.Code,
                    SectionName = matchedSecName,
                    CurrentSemesterNo = semNo,
                    LoginCreated = true,
                    PortalUserName = req.PortalUserName ?? enrolmentNo,
                    TempPassword = plainPwd
                });
            }
            catch (DomainException ex)
            {
                result.FailedRows.Add(new StudentBulkImportRowError
                {
                    RowNumber = row.RowNumber,
                    FirstName = firstName,
                    LastName = lastName,
                    Email = email,
                    Mobile = mobile,
                    DOB = dobRaw,
                    Gender = gender,
                    Address = address,
                    ProgramCode = progCodeRaw,
                    BatchName = batchNameRaw,
                    SectionName = secNameRaw,
                    SemesterNo = semRaw,
                    RollNo = rollNo,
                    PortalUserName = portalUser,
                    ErrorReason = ex.Message
                });
            }
        }

        result.AddedCount = result.AddedStudents.Count;
        result.SkippedCount = result.FailedRows.Count;
        return result;
    }

    private static void ValidateStudentRequest(CreateStudentRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.FirstName) || string.IsNullOrWhiteSpace(request.LastName))
            throw DomainException.Validation("FirstName and LastName are required.", "INVALID_STUDENT_NAME");
        if (string.IsNullOrWhiteSpace(request.Email) || !MailAddress.TryCreate(request.Email.Trim(), out _))
            throw DomainException.Validation("A valid student Email is required.", "INVALID_EMAIL");
        if (string.IsNullOrWhiteSpace(request.Mobile))
            throw DomainException.Validation("Student Mobile is required.", "INVALID_MOBILE");
        if (string.IsNullOrWhiteSpace(request.Address))
            throw DomainException.Validation("Student Address is required.", "INVALID_ADDRESS");
        if (request.DOB == default || request.DOB > DateTime.UtcNow.Date)
            throw DomainException.Validation("Valid Date of Birth in the past is required.", "INVALID_DOB");
        if (request.ProgramId <= 0 || request.BatchId <= 0)
            throw DomainException.Validation("Program and Batch are required.", "INVALID_ACADEMIC_SCOPE");
        if (request.CurrentSemesterNo is < 1 or > 12)
            throw DomainException.Validation("CurrentSemesterNo must be between 1 and 12.", "INVALID_SEMESTER");
    }
}

