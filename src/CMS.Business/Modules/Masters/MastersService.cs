using System.Globalization;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Common;
using CMS.DataAccess.Core;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Masters;

namespace CMS.Business.Modules.Masters;

public interface IMastersService
{
    Task<PagedResult<AcademicYearDto>> ListAcademicYearsAsync(PagedRequest paging, CancellationToken ct = default);
    Task<int> CreateAcademicYearAsync(AcademicYearUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateAcademicYearAsync(int id, AcademicYearUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task<AcademicYearDto?> ActivateAcademicYearAsync(int id, int userId, string userName, Guid? correlationId, CancellationToken ct = default);

    Task<PagedResult<DepartmentDto>> ListDepartmentsAsync(PagedRequest paging, CancellationToken ct = default);
    Task<int> CreateDepartmentAsync(DepartmentUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateDepartmentAsync(int id, DepartmentUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteCatalogItemAsync(string entity, int id, byte[]? rowVersion, int userId, string userName, Guid? correlationId, CancellationToken ct = default);

    Task<PagedResult<ProgramDto>> ListProgramsAsync(int? departmentId, PagedRequest paging, CancellationToken ct = default);
    Task<int> CreateProgramAsync(ProgramUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateProgramAsync(int id, ProgramUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);

    Task<PagedResult<CourseDto>> ListCoursesAsync(int? programId, PagedRequest paging, CancellationToken ct = default);
    Task<int> CreateCourseAsync(CourseUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateCourseAsync(int id, CourseUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);

    Task<PagedResult<SectionDto>> ListSectionsAsync(int? programId, PagedRequest paging, CancellationToken ct = default);
    Task<int> CreateSectionAsync(SectionUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateSectionAsync(int id, SectionUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);

    Task<PagedResult<BatchDto>> ListBatchesAsync(int? programId, PagedRequest paging, CancellationToken ct = default);
    Task<int> CreateBatchAsync(BatchUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateBatchAsync(int id, BatchUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);

    Task<List<GradeSchemes>> ListGradeSchemesAsync(CancellationToken ct = default);
    Task<int> CreateGradeSchemeAsync(GradeSchemeUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task UpdateGradeSchemeAsync(int id, GradeSchemeUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteGradeSchemeAsync(int id, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task<InstitutionProfile?> GetInstitutionProfileAsync(CancellationToken ct = default);
    Task<InstitutionProfile?> UpdateInstitutionProfileAsync(InstitutionProfileUpdateRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
    Task<(byte[] Content, string ContentType, string FileName)> BuildBulkTemplateAsync(string entity, string format, CancellationToken ct = default);
    Task<EntityBulkImportResult> BulkImportAsync(string entity, string fileName, Stream fileStream, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class MastersService : IMastersService
{
    private readonly IMastersRepository _repo;
    private readonly IMalwareScanner? _scanner;

    public MastersService(IMastersRepository repo, IMalwareScanner? scanner = null)
    {
        _repo = repo;
        _scanner = scanner;
    }

    public Task<PagedResult<AcademicYearDto>> ListAcademicYearsAsync(PagedRequest paging, CancellationToken ct = default) =>
        _repo.ListCatalogAsync("AcademicYears", null, paging, r => new AcademicYearDto
        {
            AcademicYearId = r.GetInt32("AcademicYearId"),
            Name = r.GetString("Name"),
            StartDate = r.GetDateTime("StartDate"),
            EndDate = r.GetDateTime("EndDate"),
            IsActive = r.GetBoolean("IsActive"),
            Active = r.GetBoolean("active"),
            RowVersion = r.GetNullableBytes("rowVersion")
        }, ct);

    public Task<int> CreateAcademicYearAsync(AcademicYearUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.EndDate <= request.StartDate)
            throw DomainException.Validation("EndDate must be after StartDate.", "INVALID_DATE_RANGE", nameof(request.EndDate));

        var json = MastersRepository.SerializeCamelCase(new
        {
            name = request.Name.Trim(),
            startDate = request.StartDate.ToString("yyyy-MM-dd"),
            endDate = request.EndDate.ToString("yyyy-MM-dd")
        });
        return _repo.ExecuteCatalogWriteAsync("AcademicYears", "Create", null, json, null, userId, userName, correlationId, ct);
    }

    public Task UpdateAcademicYearAsync(int id, AcademicYearUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        if (request.EndDate <= request.StartDate)
            throw DomainException.Validation("EndDate must be after StartDate.", "INVALID_DATE_RANGE", nameof(request.EndDate));

        var json = MastersRepository.SerializeCamelCase(new
        {
            name = request.Name.Trim(),
            startDate = request.StartDate.ToString("yyyy-MM-dd"),
            endDate = request.EndDate.ToString("yyyy-MM-dd")
        });
        return _repo.ExecuteCatalogWriteAsync("AcademicYears", "Update", id, json, request.RowVersion, userId, userName, correlationId, ct);
    }

    public Task<AcademicYearDto?> ActivateAcademicYearAsync(int id, int userId, string userName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.ActivateAcademicYearAsync(id, userId, userName, correlationId, ct);

    public Task<PagedResult<DepartmentDto>> ListDepartmentsAsync(PagedRequest paging, CancellationToken ct = default) =>
        _repo.ListCatalogAsync("Departments", null, paging, r => new DepartmentDto
        {
            DepartmentId = r.GetInt32("DepartmentId"),
            Code = r.GetString("Code"),
            Name = r.GetString("Name"),
            HodEmployeeId = r.GetNullableInt32("HodEmployeeId"),
            HodName = r.GetNullableString("HodName"),
            Active = r.GetBoolean("active"),
            RowVersion = r.GetNullableBytes("rowVersion")
        }, ct);

    public Task<int> CreateDepartmentAsync(DepartmentUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        var json = MastersRepository.SerializeCamelCase(new
        {
            code = request.Code.Trim().ToUpperInvariant(),
            name = request.Name.Trim(),
            hodEmployeeId = request.HodEmployeeId
        });
        return _repo.ExecuteCatalogWriteAsync("Departments", "Create", null, json, null, userId, userName, correlationId, ct);
    }

    public Task UpdateDepartmentAsync(int id, DepartmentUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        var json = MastersRepository.SerializeCamelCase(new
        {
            code = request.Code.Trim().ToUpperInvariant(),
            name = request.Name.Trim(),
            hodEmployeeId = request.HodEmployeeId
        });
        return _repo.ExecuteCatalogWriteAsync("Departments", "Update", id, json, request.RowVersion, userId, userName, correlationId, ct);
    }

    public Task DeleteCatalogItemAsync(string entity, int id, byte[]? rowVersion, int userId, string userName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.ExecuteCatalogWriteAsync(entity, "Delete", id, null, rowVersion, userId, userName, correlationId, ct);

    public Task<PagedResult<ProgramDto>> ListProgramsAsync(int? departmentId, PagedRequest paging, CancellationToken ct = default) =>
        _repo.ListCatalogAsync("Programs", departmentId, paging, r => new ProgramDto
        {
            ProgramId = r.GetInt32("ProgramId"),
            DepartmentId = r.GetInt32("DepartmentId"),
            DepartmentCode = r.GetString("DepartmentCode"),
            Code = r.GetString("Code"),
            Name = r.GetString("Name"),
            Level = r.GetString("Level"),
            DurationSemesters = r.GetByte("DurationSemesters"),
            GradeSchemeId = r.GetInt32("GradeSchemeId"),
            GradeSchemeCode = r.GetString("GradeSchemeCode"),
            Active = r.GetBoolean("active"),
            RowVersion = r.GetNullableBytes("rowVersion")
        }, ct);

    public Task<int> CreateProgramAsync(ProgramUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.ExecuteCatalogWriteAsync("Programs", "Create", null, SerializeProgramPayload(request), null, userId, userName, correlationId, ct);

    public Task UpdateProgramAsync(int id, ProgramUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.ExecuteCatalogWriteAsync("Programs", "Update", id, SerializeProgramPayload(request), request.RowVersion, userId, userName, correlationId, ct);

    private static string SerializeProgramPayload(ProgramUpsertRequest request) =>
        MastersRepository.SerializeCamelCase(new
        {
            departmentId = request.DepartmentId,
            code = request.Code.Trim().ToUpperInvariant(),
            name = request.Name.Trim(),
            level = request.Level,
            durationSemesters = request.DurationSemesters,
            gradeSchemeId = request.GradeSchemeId
        });

    public Task<PagedResult<CourseDto>> ListCoursesAsync(int? programId, PagedRequest paging, CancellationToken ct = default) =>
        _repo.ListCatalogAsync("Courses", programId, paging, r => new CourseDto
        {
            CourseId = r.GetInt32("CourseId"),
            ProgramId = r.GetInt32("ProgramId"),
            ProgramCode = r.GetString("ProgramCode"),
            SemesterNo = r.GetByte("SemesterNo"),
            Code = r.GetString("Code"),
            Name = r.GetString("Name"),
            Credits = r.GetDecimal("Credits"),
            CourseType = r.GetString("CourseType"),
            MaxInternalMarks = r.GetDecimal("MaxInternalMarks"),
            MaxExternalMarks = r.GetDecimal("MaxExternalMarks"),
            PassMarksPercent = r.GetDecimal("PassMarksPercent"),
            IsElective = r.GetBoolean("IsElective"),
            Active = r.GetBoolean("active"),
            RowVersion = r.GetNullableBytes("rowVersion")
        }, ct);

    public Task<int> CreateCourseAsync(CourseUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        ValidateCourseRequest(request);
        return _repo.ExecuteCatalogWriteAsync("Courses", "Create", null, SerializeCoursePayload(request), null, userId, userName, correlationId, ct);
    }

    public Task UpdateCourseAsync(int id, CourseUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        ValidateCourseRequest(request);
        return _repo.ExecuteCatalogWriteAsync("Courses", "Update", id, SerializeCoursePayload(request), request.RowVersion, userId, userName, correlationId, ct);
    }

    private static void ValidateCourseRequest(CourseUpsertRequest request)
    {
        if (request.ProgramId <= 0)
            throw DomainException.Validation("Program is required.", "INVALID_PROGRAM");
        if (request.SemesterNo is < 1 or > 12)
            throw DomainException.Validation("SemesterNo must be between 1 and 12.", "INVALID_SEMESTER");
        if (string.IsNullOrWhiteSpace(request.Code) || request.Code.Trim().Length > 20)
            throw DomainException.Validation("Course Code is required (max 20 characters).", "INVALID_COURSE_CODE");
        if (string.IsNullOrWhiteSpace(request.Name) || request.Name.Trim().Length > 150)
            throw DomainException.Validation("Course Name is required (max 150 characters).", "INVALID_COURSE_NAME");
        if (request.Credits < 0)
            throw DomainException.Validation("Credits cannot be negative.", "INVALID_CREDITS");
        if (request.CourseType is not ("Theory" or "Lab" or "Practical" or "Project" or "Elective"))
            throw DomainException.Validation("CourseType must be Theory, Lab, Practical, Project, or Elective.", "INVALID_COURSE_TYPE");
        if (request.MaxInternalMarks < 0 || request.MaxExternalMarks < 0 || request.PassMarksPercent is < 0 or > 100)
            throw DomainException.Validation("Marks cannot be negative and PassMarksPercent must be 0..100.", "INVALID_COURSE_MARKS");
    }

    private static string SerializeCoursePayload(CourseUpsertRequest request) =>
        MastersRepository.SerializeCamelCase(new
        {
            programId = request.ProgramId,
            semesterNo = request.SemesterNo,
            code = request.Code.Trim().ToUpperInvariant(),
            name = request.Name.Trim(),
            credits = request.Credits,
            courseType = request.CourseType,
            maxInternalMarks = request.MaxInternalMarks,
            maxExternalMarks = request.MaxExternalMarks,
            passMarksPercent = request.PassMarksPercent,
            isElective = request.IsElective
        });

    public Task<List<GradeSchemes>> ListGradeSchemesAsync(CancellationToken ct = default) =>
        _repo.ListGradeSchemesAsync(ct);

    public Task<int> CreateGradeSchemeAsync(GradeSchemeUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        ValidateGradeScheme(request);
        return _repo.UpsertGradeSchemeAsync(null, request, userId, userName, correlationId, ct);
    }

    public Task UpdateGradeSchemeAsync(int id, GradeSchemeUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        ValidateGradeScheme(request);
        return _repo.UpsertGradeSchemeAsync(id, request, userId, userName, correlationId, ct);
    }

    public Task DeleteGradeSchemeAsync(int id, int userId, string userName, Guid? correlationId, CancellationToken ct = default) =>
        _repo.DeleteGradeSchemeAsync(id, userId, userName, correlationId, ct);

    public Task<PagedResult<SectionDto>> ListSectionsAsync(int? programId, PagedRequest paging, CancellationToken ct = default) =>
        _repo.ListCatalogAsync("Sections", programId, paging, r => new SectionDto
        {
            SectionId = r.GetInt32("SectionId"),
            ProgramId = r.GetInt32("ProgramId"),
            ProgramCode = r.GetString("ProgramCode"),
            AcademicYearId = r.GetInt32("AcademicYearId"),
            AcademicYearName = r.GetString("AcademicYearName"),
            SemesterNo = r.GetByte("SemesterNo"),
            Name = r.GetString("Name"),
            Capacity = r.GetInt32("Capacity"),
            EnrolledStudents = r.HasColumn("EnrolledStudents") ? r.GetInt32("EnrolledStudents") : 0,
            RowVersion = r.GetNullableBytes("rowVersion")
        }, ct);

    public Task<int> CreateSectionAsync(SectionUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        var json = ValidateAndSerializeSection(request);
        return _repo.ExecuteCatalogWriteAsync("Sections", "Create", null, json, null, userId, userName, correlationId, ct);
    }

    public Task UpdateSectionAsync(int id, SectionUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        var json = ValidateAndSerializeSection(request);
        return _repo.ExecuteCatalogWriteAsync("Sections", "Update", id, json, request.RowVersion, userId, userName, correlationId, ct);
    }

    public Task<PagedResult<BatchDto>> ListBatchesAsync(int? programId, PagedRequest paging, CancellationToken ct = default) =>
        _repo.ListCatalogAsync("Batches", programId, paging, r => new BatchDto
        {
            BatchId = r.GetInt32("BatchId"),
            ProgramId = r.GetInt32("ProgramId"),
            ProgramCode = r.GetString("ProgramCode"),
            AdmissionYear = r.GetInt16("AdmissionYear"),
            Name = r.GetString("Name"),
            RowVersion = r.GetNullableBytes("rowVersion")
        }, ct);

    public Task<int> CreateBatchAsync(BatchUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        var json = ValidateAndSerializeBatch(request);
        return _repo.ExecuteCatalogWriteAsync("Batches", "Create", null, json, null, userId, userName, correlationId, ct);
    }

    public Task UpdateBatchAsync(int id, BatchUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        var json = ValidateAndSerializeBatch(request);
        return _repo.ExecuteCatalogWriteAsync("Batches", "Update", id, json, request.RowVersion, userId, userName, correlationId, ct);
    }

    private static string ValidateAndSerializeSection(SectionUpsertRequest request)
    {
        if (request.ProgramId <= 0 || request.AcademicYearId <= 0)
            throw DomainException.Validation("Program and Academic Year are required.", "INVALID_SECTION");
        if (string.IsNullOrWhiteSpace(request.Name))
            throw DomainException.Validation("Section name is required.", "INVALID_SECTION", nameof(request.Name));
        if (request.Capacity <= 0)
            throw DomainException.Validation("Section capacity must be greater than zero.", "INVALID_SECTION_CAPACITY", nameof(request.Capacity));

        return MastersRepository.SerializeCamelCase(new
        {
            programId = request.ProgramId,
            academicYearId = request.AcademicYearId,
            semesterNo = request.SemesterNo,
            name = request.Name.Trim().ToUpperInvariant(),
            capacity = request.Capacity
        });
    }

    private static string ValidateAndSerializeBatch(BatchUpsertRequest request)
    {
        if (request.ProgramId <= 0)
            throw DomainException.Validation("Program is required.", "INVALID_BATCH");
        if (request.AdmissionYear is < 1990 or > 2100)
            throw DomainException.Validation("AdmissionYear must be between 1990 and 2100.", "INVALID_BATCH_YEAR", nameof(request.AdmissionYear));
        if (string.IsNullOrWhiteSpace(request.Name))
            throw DomainException.Validation("Batch name is required.", "INVALID_BATCH", nameof(request.Name));

        return MastersRepository.SerializeCamelCase(new
        {
            programId = request.ProgramId,
            admissionYear = request.AdmissionYear,
            name = request.Name.Trim()
        });
    }

    private static void ValidateGradeScheme(GradeSchemeUpsertRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.Code) || string.IsNullOrWhiteSpace(request.Name) || string.IsNullOrWhiteSpace(request.Regulation))
            throw DomainException.Validation("Code, Name, and Regulation are required.", "INVALID_GRADE_SCHEME");
        if (request.PassMarksPercent is < 0 or > 100)
            throw DomainException.Validation("PassMarksPercent must be between 0 and 100.", "INVALID_PASS_PERCENT", nameof(request.PassMarksPercent));
    }

    public Task<InstitutionProfile?> GetInstitutionProfileAsync(CancellationToken ct = default) =>
        _repo.GetInstitutionProfileAsync(ct);

    public Task<InstitutionProfile?> UpdateInstitutionProfileAsync(InstitutionProfileUpdateRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        ValidateWcagPrimaryContrast(request.PrimaryColorHex);
        return _repo.UpdateInstitutionProfileAsync(request, userId, userName, correlationId, ct);
    }

    private static void ValidateWcagPrimaryContrast(string hex)
    {
        if (string.IsNullOrWhiteSpace(hex) || hex.Length != 7 || hex[0] != '#' ||
            !int.TryParse(hex.AsSpan(1, 2), System.Globalization.NumberStyles.HexNumber, null, out var r) ||
            !int.TryParse(hex.AsSpan(3, 2), System.Globalization.NumberStyles.HexNumber, null, out var g) ||
            !int.TryParse(hex.AsSpan(5, 2), System.Globalization.NumberStyles.HexNumber, null, out var b))
        {
            throw DomainException.Validation("PrimaryColorHex must be a valid #RRGGBB color.", "INVALID_COLOR", nameof(InstitutionProfileUpdateRequest.PrimaryColorHex));
        }

        static double Channel(int c)
        {
            var s = c / 255.0;
            return s <= 0.03928 ? s / 12.92 : Math.Pow((s + 0.055) / 1.055, 2.4);
        }

        var luminance = 0.2126 * Channel(r) + 0.7152 * Channel(g) + 0.0722 * Channel(b);
        var contrastOnWhite = (1.0 + 0.05) / (luminance + 0.05);
        if (contrastOnWhite < 4.5)
        {
            throw new DomainException(
                422,
                "CONTRAST_TOO_LOW",
                $"Selected primary color {hex} has contrast {contrastOnWhite:F2}:1 on white; WCAG 2.1 AA requires >= 4.5:1.",
                nameof(InstitutionProfileUpdateRequest.PrimaryColorHex));
        }
    }

    public async Task<(byte[] Content, string ContentType, string FileName)> BuildBulkTemplateAsync(
        string entity, string format, CancellationToken ct = default)
    {
        var spec = MasterBulkSpreadsheetCatalog.Resolve(entity);
        var years = (await ListAcademicYearsAsync(new PagedRequest { PageSize = 10 }, ct)).Items;
        var depts = (await ListDepartmentsAsync(new PagedRequest { PageSize = 10 }, ct)).Items;
        var progs = (await ListProgramsAsync(null, new PagedRequest { PageSize = 10 }, ct)).Items;
        var schemes = await ListGradeSchemesAsync(ct);

        var ayName = years.FirstOrDefault(y => y.IsActive)?.Name ?? years.FirstOrDefault()?.Name ?? $"{DateTime.UtcNow.Year}-{(DateTime.UtcNow.Year + 1) % 100:00}";
        var deptCode = depts.FirstOrDefault()?.Code ?? "CSE";
        var progCode = progs.FirstOrDefault()?.Code ?? "BTECH-CSE";
        var gsCode = schemes.FirstOrDefault(g => g.IsDefault)?.Code ?? schemes.FirstOrDefault()?.Code ?? "CBCS-10PT";

        string[] sampleRow = spec.CanonicalKey switch
        {
            "AcademicYears" => [ayName, $"{DateTime.UtcNow.Year}-07-01", $"{DateTime.UtcNow.Year + 1}-06-30", "false"],
            "Departments" => ["IT", "Information Technology"],
            "Programs" => [deptCode, "BTECH-IT", "B.Tech Information Technology", "UG", "8", gsCode],
            "Courses" => [progCode, "1", "CS101", "Data Structures and Algorithms", "4", "Theory", "30", "70", "40", "false"],
            "Sections" => [progCode, ayName, "1", "A", "60"],
            "Batches" => [progCode, DateTime.UtcNow.Year.ToString(CultureInfo.InvariantCulture), $"{DateTime.UtcNow.Year}-{DateTime.UtcNow.Year + 4}"],
            "GradeSchemes" => ["NEP-10PT", "NEP 10-Point Relative Scale", "NEP 2020", "40", "35", "35", "false"],
            _ => []
        };

        var bytes = MasterBulkSpreadsheetCatalog.BuildSampleFile(spec, format, sampleRow);
        var isXlsx = string.Equals(format, "xlsx", StringComparison.OrdinalIgnoreCase);
        return (
            bytes,
            isXlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv",
            isXlsx ? $"{spec.FilePrefix}.xlsx" : $"{spec.FilePrefix}.csv"
        );
    }

    public async Task<EntityBulkImportResult> BulkImportAsync(
        string entity,
        string fileName,
        Stream fileStream,
        int userId,
        string userName,
        Guid? correlationId,
        CancellationToken ct = default)
    {
        var spec = MasterBulkSpreadsheetCatalog.Resolve(entity);
        var rows = await TabularSpreadsheetHelper.ScanAndParseAsync(_scanner, fileName, fileStream, spec.RequiredHeaders, ct);

        var years = (await ListAcademicYearsAsync(new PagedRequest { PageSize = 100 }, ct)).Items.ToList();
        var depts = (await ListDepartmentsAsync(new PagedRequest { PageSize = 100 }, ct)).Items.ToList();
        var progs = (await ListProgramsAsync(null, new PagedRequest { PageSize = 100 }, ct)).Items.ToList();
        var schemes = (await ListGradeSchemesAsync(ct)).ToList();

        var result = new EntityBulkImportResult
        {
            Entity = spec.CanonicalKey,
            FileName = Path.GetFileName(fileName),
            TotalRows = rows.Count
        };

        foreach (var row in rows)
        {
            var rawMap = row.ToColumnMap(spec.Columns);
            var idLabel = string.Empty;
            var summaryLabel = string.Empty;

            try
            {
                EntityBulkCreatedItem created = spec.CanonicalKey switch
                {
                    "AcademicYears" => await ImportAcademicYearRowAsync(row, years, userId, userName, correlationId, ct),
                    "Departments" => await ImportDepartmentRowAsync(row, depts, userId, userName, correlationId, ct),
                    "Programs" => await ImportProgramRowAsync(row, depts, progs, schemes, userId, userName, correlationId, ct),
                    "Courses" => await ImportCourseRowAsync(row, progs, userId, userName, correlationId, ct),
                    "Sections" => await ImportSectionRowAsync(row, progs, years, userId, userName, correlationId, ct),
                    "Batches" => await ImportBatchRowAsync(row, progs, userId, userName, correlationId, ct),
                    "GradeSchemes" => await ImportGradeSchemeRowAsync(row, schemes, userId, userName, correlationId, ct),
                    _ => throw DomainException.Validation($"Unsupported entity '{spec.CanonicalKey}'.")
                };
                result.AddedItems.Add(created);
            }
            catch (DomainException ex)
            {
                idLabel = spec.CanonicalKey switch
                {
                    "AcademicYears" => row.Get("Name"),
                    "Sections" => $"{row.Get("ProgramCode")} Sem {row.Get("SemesterNo")} {row.Get("Name")}".Trim(),
                    "Batches" => $"{row.Get("ProgramCode")} {row.Get("Name")}".Trim(),
                    _ => row.Get("Code")
                };
                summaryLabel = row.Get("Name");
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

    private async Task<EntityBulkCreatedItem> ImportAcademicYearRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<AcademicYearDto> years,
        int userId, string userName, Guid? correlationId, CancellationToken ct)
    {
        var name = row.Get("Name");
        if (string.IsNullOrWhiteSpace(name) || name.Length > 20)
            throw DomainException.Validation("Academic Year Name is required (max 20 chars).", "INVALID_ACADEMIC_YEAR");
        if (!TabularSpreadsheetHelper.TryParseDate(row.Get("StartDate"), out var startDate))
            throw DomainException.Validation("Invalid StartDate (expected YYYY-MM-DD).", "INVALID_DATE");
        if (!TabularSpreadsheetHelper.TryParseDate(row.Get("EndDate"), out var endDate))
            throw DomainException.Validation("Invalid EndDate (expected YYYY-MM-DD).", "INVALID_DATE");
        if (!TabularSpreadsheetHelper.TryParseBool(row.Get("IsActive"), out var isActive))
            throw DomainException.Validation("IsActive must be true or false.", "INVALID_BOOL");

        var id = await CreateAcademicYearAsync(new AcademicYearUpsertRequest { Name = name, StartDate = startDate, EndDate = endDate }, userId, userName, correlationId, ct);
        if (isActive)
            await ActivateAcademicYearAsync(id, userId, userName, correlationId, ct);

        years.Add(new AcademicYearDto { AcademicYearId = id, Name = name, StartDate = startDate, EndDate = endDate, IsActive = isActive });
        return new EntityBulkCreatedItem { RecordId = id, Code = name, Name = $"{startDate:dd-MMM-yyyy} – {endDate:dd-MMM-yyyy}", Detail = isActive ? "Activated" : "Created" };
    }

    private async Task<EntityBulkCreatedItem> ImportDepartmentRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<DepartmentDto> depts,
        int userId, string userName, Guid? correlationId, CancellationToken ct)
    {
        var code = row.Get("Code").ToUpperInvariant();
        var name = row.Get("Name");
        if (string.IsNullOrWhiteSpace(code) || code.Length > 20)
            throw DomainException.Validation("Department Code is required (max 20 chars).", "INVALID_DEPT_CODE");
        if (string.IsNullOrWhiteSpace(name) || name.Length > 120)
            throw DomainException.Validation("Department Name is required (max 120 chars).", "INVALID_DEPT_NAME");

        var id = await CreateDepartmentAsync(new DepartmentUpsertRequest { Code = code, Name = name }, userId, userName, correlationId, ct);
        depts.Add(new DepartmentDto { DepartmentId = id, Code = code, Name = name });
        return new EntityBulkCreatedItem { RecordId = id, Code = code, Name = name };
    }

    private async Task<EntityBulkCreatedItem> ImportProgramRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<DepartmentDto> depts, List<ProgramDto> progs, List<GradeSchemes> schemes,
        int userId, string userName, Guid? correlationId, CancellationToken ct)
    {
        var deptCode = row.Get("DepartmentCode");
        var dept = depts.FirstOrDefault(d => string.Equals(d.Code, deptCode, StringComparison.OrdinalIgnoreCase))
            ?? throw DomainException.Validation($"Unknown DepartmentCode '{deptCode}'.", "INVALID_DEPARTMENT");

        var code = row.Get("Code").ToUpperInvariant();
        var name = row.Get("Name");
        if (string.IsNullOrWhiteSpace(code) || code.Length > 20)
            throw DomainException.Validation("Program Code is required (max 20 chars).", "INVALID_PROGRAM_CODE");
        if (string.IsNullOrWhiteSpace(name) || name.Length > 150)
            throw DomainException.Validation("Program Name is required (max 150 chars).", "INVALID_PROGRAM_NAME");

        var level = string.IsNullOrWhiteSpace(row.Get("Level")) ? "UG" : row.Get("Level").ToUpperInvariant();
        if (level is not ("UG" or "PG"))
            throw DomainException.Validation($"Program Level '{level}' must be UG or PG.", "INVALID_LEVEL");

        byte dur = 6;
        if (!string.IsNullOrWhiteSpace(row.Get("DurationSemesters")) && (!byte.TryParse(row.Get("DurationSemesters"), out dur) || dur is < 1 or > 12))
            throw DomainException.Validation("DurationSemesters must be between 1 and 12.", "INVALID_DURATION");

        var gsRaw = row.Get("GradeSchemeCode");
        var gs = !string.IsNullOrWhiteSpace(gsRaw)
            ? schemes.FirstOrDefault(g => string.Equals(g.Code, gsRaw, StringComparison.OrdinalIgnoreCase))
              ?? throw DomainException.Validation($"Unknown GradeSchemeCode '{gsRaw}'.", "INVALID_GRADE_SCHEME")
            : schemes.FirstOrDefault(g => g.IsDefault) ?? schemes.FirstOrDefault()
              ?? throw DomainException.Validation("No GradeScheme exists in college yet.", "INVALID_GRADE_SCHEME");

        var req = new ProgramUpsertRequest { DepartmentId = dept.DepartmentId, Code = code, Name = name, Level = level, DurationSemesters = dur, GradeSchemeId = gs.GradeSchemeId };
        var id = await CreateProgramAsync(req, userId, userName, correlationId, ct);
        progs.Add(new ProgramDto { ProgramId = id, DepartmentId = dept.DepartmentId, DepartmentCode = dept.Code, Code = code, Name = name, Level = level, DurationSemesters = dur, GradeSchemeId = gs.GradeSchemeId, GradeSchemeCode = gs.Code });
        return new EntityBulkCreatedItem { RecordId = id, Code = code, Name = name, Detail = $"{dept.Code} · {level} ({dur} sem)" };
    }

    private async Task<EntityBulkCreatedItem> ImportCourseRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<ProgramDto> progs,
        int userId, string userName, Guid? correlationId, CancellationToken ct)
    {
        var progCode = row.Get("ProgramCode");
        var prog = progs.FirstOrDefault(p => string.Equals(p.Code, progCode, StringComparison.OrdinalIgnoreCase))
            ?? throw DomainException.Validation($"Unknown ProgramCode '{progCode}'.", "INVALID_PROGRAM");

        byte semNo = 1;
        if (!string.IsNullOrWhiteSpace(row.Get("SemesterNo")) && (!byte.TryParse(row.Get("SemesterNo"), out semNo) || semNo is < 1 or > 12))
            throw DomainException.Validation("SemesterNo must be between 1 and 12.", "INVALID_SEMESTER");
        if (semNo > prog.DurationSemesters)
            throw DomainException.Validation($"SemesterNo {semNo} exceeds {prog.Code} duration ({prog.DurationSemesters} semesters).", "INVALID_SEMESTER");

        decimal credits = 4;
        if (!string.IsNullOrWhiteSpace(row.Get("Credits")) && !decimal.TryParse(row.Get("Credits"), NumberStyles.Float, CultureInfo.InvariantCulture, out credits))
            throw DomainException.Validation("Credits must be a valid number >= 0.", "INVALID_CREDITS");

        var courseTypeRaw = string.IsNullOrWhiteSpace(row.Get("CourseType")) ? "Theory" : CultureInfo.InvariantCulture.TextInfo.ToTitleCase(row.Get("CourseType").ToLowerInvariant());
        decimal maxInt = 30, maxExt = 70, passPct = 40;
        if (!string.IsNullOrWhiteSpace(row.Get("MaxInternalMarks")) && !decimal.TryParse(row.Get("MaxInternalMarks"), NumberStyles.Float, CultureInfo.InvariantCulture, out maxInt))
            throw DomainException.Validation("MaxInternalMarks must be a valid number.", "INVALID_COURSE_MARKS");
        if (!string.IsNullOrWhiteSpace(row.Get("MaxExternalMarks")) && !decimal.TryParse(row.Get("MaxExternalMarks"), NumberStyles.Float, CultureInfo.InvariantCulture, out maxExt))
            throw DomainException.Validation("MaxExternalMarks must be a valid number.", "INVALID_COURSE_MARKS");
        if (!string.IsNullOrWhiteSpace(row.Get("PassMarksPercent")) && !decimal.TryParse(row.Get("PassMarksPercent"), NumberStyles.Float, CultureInfo.InvariantCulture, out passPct))
            throw DomainException.Validation("PassMarksPercent must be 0..100.", "INVALID_COURSE_MARKS");
        if (!TabularSpreadsheetHelper.TryParseBool(row.Get("IsElective"), out var isElective))
            throw DomainException.Validation("IsElective must be true or false.", "INVALID_BOOL");

        var code = row.Get("Code").ToUpperInvariant();
        var name = row.Get("Name");
        var id = await CreateCourseAsync(new CourseUpsertRequest
        {
            ProgramId = prog.ProgramId,
            SemesterNo = semNo,
            Code = code,
            Name = name,
            Credits = credits,
            CourseType = courseTypeRaw,
            MaxInternalMarks = maxInt,
            MaxExternalMarks = maxExt,
            PassMarksPercent = passPct,
            IsElective = isElective
        }, userId, userName, correlationId, ct);

        return new EntityBulkCreatedItem { RecordId = id, Code = code, Name = name, Detail = $"{prog.Code} · Sem {semNo} · {courseTypeRaw}" };
    }

    private async Task<EntityBulkCreatedItem> ImportSectionRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<ProgramDto> progs, List<AcademicYearDto> years,
        int userId, string userName, Guid? correlationId, CancellationToken ct)
    {
        var progCode = row.Get("ProgramCode");
        var prog = progs.FirstOrDefault(p => string.Equals(p.Code, progCode, StringComparison.OrdinalIgnoreCase))
            ?? throw DomainException.Validation($"Unknown ProgramCode '{progCode}'.", "INVALID_PROGRAM");

        var ayRaw = row.Get("AcademicYearName");
        var ay = !string.IsNullOrWhiteSpace(ayRaw)
            ? years.FirstOrDefault(y => string.Equals(y.Name, ayRaw, StringComparison.OrdinalIgnoreCase))
              ?? throw DomainException.Validation($"Unknown AcademicYearName '{ayRaw}'.", "INVALID_ACADEMIC_YEAR")
            : years.FirstOrDefault(y => y.IsActive) ?? years.FirstOrDefault()
              ?? throw DomainException.Validation("No Academic Year exists in college yet.", "INVALID_ACADEMIC_YEAR");

        byte semNo = 1;
        if (!string.IsNullOrWhiteSpace(row.Get("SemesterNo")) && (!byte.TryParse(row.Get("SemesterNo"), out semNo) || semNo is < 1 or > 12))
            throw DomainException.Validation("SemesterNo must be between 1 and 12.", "INVALID_SEMESTER");
        if (semNo > prog.DurationSemesters)
            throw DomainException.Validation($"SemesterNo {semNo} exceeds {prog.Code} duration ({prog.DurationSemesters} semesters).", "INVALID_SEMESTER");

        var secName = row.Get("Name").ToUpperInvariant();
        if (string.IsNullOrWhiteSpace(secName) || secName.Length > 20)
            throw DomainException.Validation("Section Name is required (max 20 chars).", "INVALID_SECTION");

        var cap = 60;
        if (!string.IsNullOrWhiteSpace(row.Get("Capacity")) && (!int.TryParse(row.Get("Capacity"), out cap) || cap <= 0))
            throw DomainException.Validation("Capacity must be a positive integer.", "INVALID_SECTION_CAPACITY");

        var id = await CreateSectionAsync(new SectionUpsertRequest
        {
            ProgramId = prog.ProgramId,
            AcademicYearId = ay.AcademicYearId,
            SemesterNo = semNo,
            Name = secName,
            Capacity = cap
        }, userId, userName, correlationId, ct);

        return new EntityBulkCreatedItem { RecordId = id, Code = $"{prog.Code} {secName}", Name = $"Sem {semNo} ({ay.Name})", Detail = $"Capacity: {cap}" };
    }

    private async Task<EntityBulkCreatedItem> ImportBatchRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<ProgramDto> progs,
        int userId, string userName, Guid? correlationId, CancellationToken ct)
    {
        var progCode = row.Get("ProgramCode");
        var prog = progs.FirstOrDefault(p => string.Equals(p.Code, progCode, StringComparison.OrdinalIgnoreCase))
            ?? throw DomainException.Validation($"Unknown ProgramCode '{progCode}'.", "INVALID_PROGRAM");

        if (!short.TryParse(row.Get("AdmissionYear"), out var admYear) || admYear is < 1990 or > 2100)
            throw DomainException.Validation("AdmissionYear must be between 1990 and 2100.", "INVALID_BATCH_YEAR");

        var name = row.Get("Name");
        if (string.IsNullOrWhiteSpace(name) || name.Length > 50)
            throw DomainException.Validation("Batch Name is required (max 50 chars).", "INVALID_BATCH");

        var id = await CreateBatchAsync(new BatchUpsertRequest { ProgramId = prog.ProgramId, AdmissionYear = admYear, Name = name }, userId, userName, correlationId, ct);
        return new EntityBulkCreatedItem { RecordId = id, Code = prog.Code, Name = name, Detail = $"Intake {admYear}" };
    }

    private async Task<EntityBulkCreatedItem> ImportGradeSchemeRowAsync(
        TabularSpreadsheetHelper.ParsedSheetRow row, List<GradeSchemes> schemes,
        int userId, string userName, Guid? correlationId, CancellationToken ct)
    {
        var code = row.Get("Code").ToUpperInvariant();
        var name = row.Get("Name");
        var reg = string.IsNullOrWhiteSpace(row.Get("Regulation")) ? "UGC / NEP" : row.Get("Regulation");
        decimal passPct = 40;
        if (!string.IsNullOrWhiteSpace(row.Get("PassMarksPercent")) && !decimal.TryParse(row.Get("PassMarksPercent"), NumberStyles.Float, CultureInfo.InvariantCulture, out passPct))
            throw DomainException.Validation("PassMarksPercent must be 0..100.", "INVALID_PASS_PERCENT");

        decimal? minInt = null;
        if (!string.IsNullOrWhiteSpace(row.Get("MinSubjectInternalPercent")))
        {
            if (!decimal.TryParse(row.Get("MinSubjectInternalPercent"), NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed) || parsed is < 0 or > 100)
                throw DomainException.Validation("MinSubjectInternalPercent must be 0..100.", "INVALID_PASS_PERCENT");
            minInt = parsed;
        }

        decimal? minExt = null;
        if (!string.IsNullOrWhiteSpace(row.Get("MinSubjectExternalPercent")))
        {
            if (!decimal.TryParse(row.Get("MinSubjectExternalPercent"), NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed) || parsed is < 0 or > 100)
                throw DomainException.Validation("MinSubjectExternalPercent must be 0..100.", "INVALID_PASS_PERCENT");
            minExt = parsed;
        }

        if (!TabularSpreadsheetHelper.TryParseBool(row.Get("IsDefault"), out var isDef))
            throw DomainException.Validation("IsDefault must be true or false.", "INVALID_BOOL");

        var req = new GradeSchemeUpsertRequest
        {
            Code = code,
            Name = name,
            Regulation = reg,
            PassMarksPercent = passPct,
            MinSubjectInternalPercent = minInt,
            MinSubjectExternalPercent = minExt,
            IsDefault = isDef
        };
        var id = await CreateGradeSchemeAsync(req, userId, userName, correlationId, ct);
        schemes.Add(new GradeSchemes { GradeSchemeId = id, Code = code, Name = name, IsDefault = isDef });
        return new EntityBulkCreatedItem { RecordId = id, Code = code, Name = name, Detail = reg };
    }
}
