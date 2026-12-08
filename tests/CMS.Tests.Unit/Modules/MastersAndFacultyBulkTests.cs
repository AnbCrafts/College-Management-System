using System.Text;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Common;
using CMS.Business.Modules.Faculty;
using CMS.Business.Modules.Masters;
using CMS.Business.Security;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Faculty;
using CMS.Models.Masters;
using Microsoft.Data.SqlClient;
using Moq;
using Xunit;

namespace CMS.Tests.Unit.Modules;

public sealed class MastersAndFacultyBulkTests
{
    private static Mock<IMastersRepository> CreateMastersRepoMock()
    {
        var repo = new Mock<IMastersRepository>();
        repo.Setup(r => r.ListCatalogAsync("AcademicYears", null, It.IsAny<PagedRequest>(), It.IsAny<Func<SqlDataReader, AcademicYearDto>>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<AcademicYearDto>
            {
                Items = [new AcademicYearDto { AcademicYearId = 1, Name = "2026-27", StartDate = new(2026, 7, 1), EndDate = new(2027, 6, 30), IsActive = true }]
            });
        repo.Setup(r => r.ListCatalogAsync("Departments", null, It.IsAny<PagedRequest>(), It.IsAny<Func<SqlDataReader, DepartmentDto>>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<DepartmentDto>
            {
                Items = [new DepartmentDto { DepartmentId = 1, Code = "CSE", Name = "Computer Science" }]
            });
        repo.Setup(r => r.ListCatalogAsync("Programs", null, It.IsAny<PagedRequest>(), It.IsAny<Func<SqlDataReader, ProgramDto>>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<ProgramDto>
            {
                Items = [new ProgramDto { ProgramId = 9, DepartmentId = 1, DepartmentCode = "CSE", Code = "CSE-01", Name = "B.Tech", Level = "UG", DurationSemesters = 8, GradeSchemeId = 1, GradeSchemeCode = "CBCS-10PT" }]
            });
        repo.Setup(r => r.ListGradeSchemesAsync(It.IsAny<CancellationToken>()))
            .ReturnsAsync([new GradeSchemes { GradeSchemeId = 1, Code = "CBCS-10PT", Name = "CBCS", Regulation = "UGC", PassMarksPercent = 40, IsDefault = true }]);
        return repo;
    }

    [Theory]
    [InlineData("AcademicYears")]
    [InlineData("Departments")]
    [InlineData("Programs")]
    [InlineData("Courses")]
    [InlineData("Sections")]
    [InlineData("Batches")]
    [InlineData("GradeSchemes")]
    public async Task MastersService_Templates_GenerateValidCsvAndXlsx(string entity)
    {
        var repo = CreateMastersRepoMock();
        var sut = new MastersService(repo.Object);

        var (csvBytes, _, _) = await sut.BuildBulkTemplateAsync(entity, "csv", TestContext.Current.CancellationToken);
        await using (var ms = new MemoryStream(csvBytes))
        {
            var spec = MasterBulkSpreadsheetCatalog.Resolve(entity);
            var rows = await TabularSpreadsheetHelper.ParseAsync("template.csv", ms, spec.RequiredHeaders, TestContext.Current.CancellationToken);
            Assert.Single(rows);
        }

        var (xlsxBytes, _, _) = await sut.BuildBulkTemplateAsync(entity, "xlsx", TestContext.Current.CancellationToken);
        await using (var ms = new MemoryStream(xlsxBytes))
        {
            var spec = MasterBulkSpreadsheetCatalog.Resolve(entity);
            var rows = await TabularSpreadsheetHelper.ParseAsync("template.xlsx", ms, spec.RequiredHeaders, TestContext.Current.CancellationToken);
            Assert.Single(rows);
        }
    }

    [Fact]
    public async Task MastersService_BulkImportCourses_CommitsValidAndSkipsConstraintErrors()
    {
        var repo = CreateMastersRepoMock();
        repo.Setup(r => r.ExecuteCatalogWriteAsync("Courses", "Create", null, It.IsAny<string?>(), null, 1, "admin", It.IsAny<Guid?>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(55);

        var scanner = new Mock<IMalwareScanner>();
        scanner.Setup(s => s.ScanAsync(It.IsAny<Stream>(), It.IsAny<string>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new MalwareScanResult(true, "TestScanner"));

        var csv = new StringBuilder()
            .AppendLine("ProgramCode,SemesterNo,Code,Name,Credits,CourseType,MaxInternalMarks,MaxExternalMarks,PassMarksPercent,IsElective")
            .AppendLine("CSE-01,1,CS101,Data Structures,4,Theory,30,70,40,false")
            .AppendLine("UNKNOWN,1,CS102,Bad Program,4,Theory,30,70,40,false")
            .AppendLine("CSE-01,10,CS103,Over Semester,4,Theory,30,70,40,false")
            .ToString();

        var sut = new MastersService(repo.Object, scanner.Object);
        await using var ms = new MemoryStream(Encoding.UTF8.GetBytes(csv));
        var res = await sut.BulkImportAsync("Courses", "courses.csv", ms, 1, "admin", Guid.NewGuid(), TestContext.Current.CancellationToken);

        Assert.Equal(3, res.TotalRows);
        Assert.Equal(1, res.AddedCount);
        Assert.Equal(2, res.SkippedCount);
        Assert.Equal("CS101", res.AddedItems[0].Code);
        Assert.Contains("Unknown ProgramCode", res.FailedRows[0].ErrorReason);
        Assert.Contains("exceeds CSE-01 duration", res.FailedRows[1].ErrorReason);
    }

    [Fact]
    public async Task FacultyService_BulkImportEmployeesAndAllocations_PartialSuccess()
    {
        var facRepo = new Mock<IFacultyRepository>();
        var mstRepo = new Mock<IMastersRepository>();
        var hasher = new Mock<IPasswordHasher>();
        var scanner = new Mock<IMalwareScanner>();

        scanner.Setup(s => s.ScanAsync(It.IsAny<Stream>(), It.IsAny<string>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new MalwareScanResult(true, "TestScanner"));
        hasher.Setup(h => h.HashPassword(It.IsAny<string>())).Returns("HASHED_FAC");

        mstRepo.Setup(r => r.ListCatalogAsync("Departments", null, It.IsAny<PagedRequest>(), It.IsAny<Func<SqlDataReader, (int Id, string Code)>>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<(int Id, string Code)> { Items = [(1, "CSE")] });

        facRepo.Setup(r => r.CreateEmployeeAsync(
                It.Is<EmployeeCreateRequest>(e => e.EmployeeCode == "FAC-001"),
                1, "admin", It.IsAny<Guid?>(), "HASHED_FAC", It.IsAny<CancellationToken>()))
            .ReturnsAsync(201);

        var empCsv = new StringBuilder()
            .AppendLine("EmployeeCode,FirstName,LastName,Email,Mobile,DOB,Gender,DepartmentCode,Designation,JoiningDate,ExperienceYears,EmployeeType,PortalRoleCode,PortalUserName,TempPassword")
            .AppendLine("FAC-001,Meera,Nair,meera@college.edu,9876501234,1988-08-20,Female,CSE,Professor,2020-07-01,6,Teaching,FAC,,Faculty@123")
            .AppendLine("FAC-002,John,Doe,john@college.edu,9876501235,1989-01-10,Male,INVALID,Lecturer,2021-01-01,3,Teaching,FAC,,Faculty@123")
            .ToString();

        var sut = new FacultyService(facRepo.Object, mstRepo.Object, hasher.Object, scanner.Object);
        await using var empStream = new MemoryStream(Encoding.UTF8.GetBytes(empCsv));
        var empRes = await sut.BulkImportAsync("employees", "faculty.csv", empStream, 1, "SA", "admin", Guid.NewGuid(), TestContext.Current.CancellationToken);

        Assert.Equal(2, empRes.TotalRows);
        Assert.Equal(1, empRes.AddedCount);
        Assert.Equal(1, empRes.SkippedCount);
        Assert.Equal("FAC-001", empRes.AddedItems[0].PortalUserName);
        Assert.Contains("Unknown DepartmentCode", empRes.FailedRows[0].ErrorReason);

        mstRepo.Setup(r => r.ListCatalogAsync("AcademicYears", null, It.IsAny<PagedRequest>(), It.IsAny<Func<SqlDataReader, (int Id, string Name, bool IsActive)>>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<(int Id, string Name, bool IsActive)> { Items = [(1, "2026-27", true)] });
        mstRepo.Setup(r => r.ListCatalogAsync("Courses", null, It.IsAny<PagedRequest>(), It.IsAny<Func<SqlDataReader, (int Id, int ProgId, string ProgCode, byte Sem, string Code, string Name)>>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<(int Id, int ProgId, string ProgCode, byte Sem, string Code, string Name)> { Items = [(10, 9, "CSE-01", (byte)1, "CS101", "Data Structures")] });
        mstRepo.Setup(r => r.ListCatalogAsync("Sections", null, It.IsAny<PagedRequest>(), It.IsAny<Func<SqlDataReader, (int Id, int ProgId, int AyId, byte Sem, string Name)>>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<(int Id, int ProgId, int AyId, byte Sem, string Name)> { Items = [(20, 9, 1, (byte)1, "A")] });
        facRepo.Setup(r => r.ListEmployeesAsync(null, null, It.IsAny<PagedRequest>(), 1, "SA", It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<EmployeeListItemDto> { Items = [new EmployeeListItemDto { EmployeeId = 201, EmployeeCode = "FAC-001", FirstName = "Meera", LastName = "Nair" }] });
        facRepo.Setup(r => r.AssignAllocationAsync(It.Is<SubjectAllocationRequest>(a => a.EmployeeId == 201 && a.CourseId == 10 && a.SectionId == 20), 1, "admin", It.IsAny<Guid?>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(301);

        var allocCsv = new StringBuilder()
            .AppendLine("AcademicYearName,EmployeeCode,ProgramCode,SemesterNo,CourseCode,SectionName,WeeklyHours")
            .AppendLine("2026-27,FAC-001,CSE-01,1,CS101,A,4")
            .AppendLine("2026-27,FAC-001,OTHER-PROG,1,CS101,A,4")
            .ToString();

        await using var allocStream = new MemoryStream(Encoding.UTF8.GetBytes(allocCsv));
        var allocRes = await sut.BulkImportAsync("allocations", "alloc.csv", allocStream, 1, "SA", "admin", Guid.NewGuid(), TestContext.Current.CancellationToken);

        Assert.Equal(2, allocRes.TotalRows);
        Assert.Equal(1, allocRes.AddedCount);
        Assert.Equal(1, allocRes.SkippedCount);
        Assert.Contains("belongs to Program", allocRes.FailedRows[0].ErrorReason);
    }
}
