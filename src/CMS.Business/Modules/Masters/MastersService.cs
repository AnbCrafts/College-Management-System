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

    Task<PagedResult<CourseDto>> ListCoursesAsync(int? programId, PagedRequest paging, CancellationToken ct = default);
    Task<int> CreateCourseAsync(CourseUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);

    Task<PagedResult<SectionDto>> ListSectionsAsync(int? programId, PagedRequest paging, CancellationToken ct = default);
    Task<PagedResult<BatchDto>> ListBatchesAsync(int? programId, PagedRequest paging, CancellationToken ct = default);

    Task<List<GradeSchemes>> ListGradeSchemesAsync(CancellationToken ct = default);
    Task<InstitutionProfile?> GetInstitutionProfileAsync(CancellationToken ct = default);
    Task<InstitutionProfile?> UpdateInstitutionProfileAsync(InstitutionProfileUpdateRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class MastersService : IMastersService
{
    private readonly IMastersRepository _repo;

    public MastersService(IMastersRepository repo) => _repo = repo;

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

    public Task<int> CreateProgramAsync(ProgramUpsertRequest request, int userId, string userName, Guid? correlationId, CancellationToken ct = default)
    {
        var json = MastersRepository.SerializeCamelCase(new
        {
            departmentId = request.DepartmentId,
            code = request.Code.Trim().ToUpperInvariant(),
            name = request.Name.Trim(),
            level = request.Level,
            durationSemesters = request.DurationSemesters,
            gradeSchemeId = request.GradeSchemeId
        });
        return _repo.ExecuteCatalogWriteAsync("Programs", "Create", null, json, null, userId, userName, correlationId, ct);
    }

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
        var json = MastersRepository.SerializeCamelCase(new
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
        return _repo.ExecuteCatalogWriteAsync("Courses", "Create", null, json, null, userId, userName, correlationId, ct);
    }

    public Task<List<GradeSchemes>> ListGradeSchemesAsync(CancellationToken ct = default) =>
        _repo.ListGradeSchemesAsync(ct);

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
            Capacity = r.GetInt32("Capacity")
        }, ct);

    public Task<PagedResult<BatchDto>> ListBatchesAsync(int? programId, PagedRequest paging, CancellationToken ct = default) =>
        _repo.ListCatalogAsync("Batches", programId, paging, r => new BatchDto
        {
            BatchId = r.GetInt32("BatchId"),
            ProgramId = r.GetInt32("ProgramId"),
            ProgramCode = r.GetString("ProgramCode"),
            AdmissionYear = r.GetInt16("AdmissionYear"),
            Name = r.GetString("Name")
        }, ct);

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
}
