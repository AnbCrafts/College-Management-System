using System.Text;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Students;
using CMS.Business.Security;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Students;
using Microsoft.Data.SqlClient;
using Moq;
using Xunit;

namespace CMS.Tests.Unit.Modules;

public sealed class StudentsBulkAndCreateTests
{
    [Fact]
    public async Task SpreadsheetHelper_CsvAndXlsxTemplates_ParseCleanly()
    {
        var csv = StudentBulkSpreadsheetHelper.BuildSampleCsv("BTECH-CSE", "2026-2030", "A", 1);
        await using (var csvStream = new MemoryStream(csv))
        {
            var rows = await StudentBulkSpreadsheetHelper.ParseAsync("sample.csv", csvStream, TestContext.Current.CancellationToken);
            Assert.Single(rows);
            Assert.Equal("Aarav", rows[0].Get("firstname"));
            Assert.Equal("BTECH-CSE", rows[0].Get("programcode"));
        }

        var xlsx = StudentBulkSpreadsheetHelper.BuildSampleXlsx("BTECH-CSE", "2026-2030", "A", 1);
        await using (var xlsxStream = new MemoryStream(xlsx))
        {
            var rows = await StudentBulkSpreadsheetHelper.ParseAsync("sample.xlsx", xlsxStream, TestContext.Current.CancellationToken);
            Assert.Single(rows);
            Assert.Equal("Aarav", rows[0].Get("firstname"));
            Assert.Equal("2006-05-14", rows[0].Get("dob"));
        }
    }

    [Fact]
    public async Task BulkImport_AddsValidRowsAndSkipsErroredRows()
    {
        var stuRepo = new Mock<IStudentsRepository>();
        var mstRepo = new Mock<IMastersRepository>();
        var hasher = new Mock<IPasswordHasher>();
        var scanner = new Mock<IMalwareScanner>();

        scanner.Setup(s => s.ScanAsync(It.IsAny<Stream>(), It.IsAny<string>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new MalwareScanResult(true, "TestScanner"));
        hasher.Setup(h => h.HashPassword(It.IsAny<string>())).Returns("HASHED_PWD");

        mstRepo.Setup(r => r.ListCatalogAsync("Programs", null, It.IsAny<PagedRequest>(), It.IsAny<Func<SqlDataReader, (int Id, string Code)>>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<(int Id, string Code)> { Items = [(1, "BTECH-CSE")] });
        mstRepo.Setup(r => r.ListCatalogAsync("Batches", null, It.IsAny<PagedRequest>(), It.IsAny<Func<SqlDataReader, (int Id, int ProgramId, string Name)>>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<(int Id, int ProgramId, string Name)> { Items = [(1, 1, "2026-2030")] });
        mstRepo.Setup(r => r.ListCatalogAsync("Sections", null, It.IsAny<PagedRequest>(), It.IsAny<Func<SqlDataReader, (int Id, int ProgramId, byte Sem, string Name)>>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new PagedResult<(int Id, int ProgramId, byte Sem, string Name)> { Items = [(1, 1, (byte)1, "A")] });

        stuRepo.Setup(r => r.CreateStudentAsync(
                It.Is<CreateStudentRequest>(req => req.Email == "valid1@stu.edu"),
                "HASHED_PWD", 1, "admin", It.IsAny<Guid?>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync((101, "ENR-2026-000101"));

        stuRepo.Setup(r => r.CreateStudentAsync(
                It.Is<CreateStudentRequest>(req => req.Email == "full@stu.edu"),
                "HASHED_PWD", 1, "admin", It.IsAny<Guid?>(), It.IsAny<CancellationToken>()))
            .ThrowsAsync(DomainException.Conflict("SECTION_CAPACITY_EXCEEDED: Section A capacity reached (60/60 active students enrolled)."));

        var csvContent = new StringBuilder()
            .AppendLine("FirstName,LastName,Email,Mobile,DOB,Gender,Address,ProgramCode,BatchName,SectionName,SemesterNo,RollNo,PortalUserName,TempPassword")
            .AppendLine("Valid,Student,valid1@stu.edu,9999999991,2006-01-10,Male,Pune,BTECH-CSE,2026-2030,A,1,101,,Student@123")
            .AppendLine("Bad,Email,not-an-email,9999999992,2006-01-10,Female,Pune,BTECH-CSE,2026-2030,A,1,102,,Student@123")
            .AppendLine("Full,Section,full@stu.edu,9999999993,2006-01-10,Male,Pune,BTECH-CSE,2026-2030,A,1,103,,Student@123")
            .ToString();

        var sut = new StudentsService(stuRepo.Object, mstRepo.Object, hasher.Object, scanner.Object);
        await using var ms = new MemoryStream(Encoding.UTF8.GetBytes(csvContent));

        var result = await sut.BulkImportStudentsAsync("students.csv", ms, null, null, null, null, null, 1, "admin", null, TestContext.Current.CancellationToken);

        Assert.Equal(3, result.TotalRows);
        Assert.Equal(1, result.AddedCount);
        Assert.Equal(2, result.SkippedCount);
        Assert.Equal("ENR-2026-000101", result.AddedStudents[0].PortalUserName);
        Assert.Contains(result.FailedRows, r => r.RowNumber == 3 && r.ErrorReason.Contains("Email", StringComparison.OrdinalIgnoreCase));
        Assert.Contains(result.FailedRows, r => r.RowNumber == 4 && r.ErrorReason.Contains("SECTION_CAPACITY_EXCEEDED", StringComparison.OrdinalIgnoreCase));
    }
}
