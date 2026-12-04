using CMS.Business.Modules.Communication;
using CMS.Business.Modules.HostelTransport;
using CMS.Business.Modules.Library;
using CMS.Business.Modules.ReportsAudit;
using CMS.DataAccess.Repositories;
using CMS.Models.Communication;
using CMS.Models.Core;
using CMS.Models.HostelTransport;
using CMS.Models.Library;
using CMS.Models.ReportsAudit;
using Moq;
using Xunit;

namespace CMS.Tests.Unit.Modules;

public sealed class Day4ServiceTests
{
    [Fact]
    public async Task AllocateHostelRoom_NegativeMessCharge_Throws400()
    {
        var sut = new HostelTransportService(new Mock<IHostelTransportRepository>().Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.AllocateHostelRoomAsync(new HostelAllocateRequest { StudentId = 1, RoomId = 1, MessCharge = -100m }, 1, "warden.ravi", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("HOSTEL_ALLOC_INVALID", ex.Code);
    }

    [Fact]
    public async Task UpsertVehicle_ZeroCapacity_Throws400()
    {
        var sut = new HostelTransportService(new Mock<IHostelTransportRepository>().Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.UpsertVehicleAsync(new TransportVehicleUpsertRequest { RegNo = "DL-01-XY-9999", Capacity = 0 }, 1, "warden.ravi", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("VEHICLE_INVALID", ex.Code);
    }

    [Fact]
    public async Task IssueBook_PastDueDate_Throws400()
    {
        var sut = new LibraryService(new Mock<ILibraryRepository>().Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.IssueBookAsync(new BookIssueRequest { CopyId = 1, MemberId = 1, DueDate = DateTime.UtcNow.Date.AddDays(-1) }, 1, "lib.karan", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("INVALID_DUE_DATE", ex.Code);
    }

    [Fact]
    public async Task CreateReservation_StudentWithoutMemberId_AutoResolvesMembership()
    {
        var repo = new Mock<ILibraryRepository>();
        repo.Setup(r => r.GetOrEnsureMyMemberAsync(42, "STU", "stu.ananya", null, It.IsAny<CancellationToken>()))
            .ReturnsAsync(new LibraryMemberDto { MemberId = 77, MemberType = "Student", BorrowLimit = 4 });
        repo.Setup(r => r.CreateReservationAsync(
                It.Is<CreateReservationRequest>(req => req.BookId == 5 && req.MemberId == 77),
                42, "stu.ananya", null, It.IsAny<CancellationToken>()))
            .ReturnsAsync(901);

        var sut = new LibraryService(repo.Object);
        var id = await sut.CreateReservationAsync(
            new CreateReservationRequest { BookId = 5, MemberId = 0 },
            42, "STU", "stu.ananya", null, TestContext.Current.CancellationToken);

        Assert.Equal(901, id);
    }

    [Fact]
    public async Task UpdateFineStatus_UnsupportedStatus_Throws400()
    {
        var sut = new LibraryService(new Mock<ILibraryRepository>().Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.UpdateFineStatusAsync(10, "Deleted", 1, "lib.karan", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("FINE_STATUS_INVALID", ex.Code);
    }

    [Fact]
    public async Task UpsertEvent_EndBeforeStart_Throws400()
    {
        var sut = new CommunicationService(new Mock<ICommunicationRepository>().Object);
        var now = DateTime.UtcNow;

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.UpsertEventAsync(new CampusEventUpsertRequest { Title = "Tech Fest", StartOn = now.AddDays(2), EndOn = now.AddDays(1) }, 1, "admin", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("EVENT_DATE_INVALID", ex.Code);
    }

    [Fact]
    public async Task ExportPayrollCsv_GeneratesCsvAndWritesAuditEvent()
    {
        var repo = new Mock<IReportsAuditRepository>();
        repo.Setup(r => r.GetPayrollExportAsync(1, null, It.IsAny<DateTime?>(), 1, "ACC", It.IsAny<CancellationToken>()))
            .ReturnsAsync(
            [
                new PayrollExportRow
                {
                    EmployeeCode = "EMP-001",
                    EmployeeName = "Dr. Arjun Kumar",
                    DepartmentCode = "CSE",
                    Designation = "Professor",
                    EmployeeType = "Teaching",
                    Month = "2026-12",
                    TotalCalendarDays = 31,
                    WorkingDays = 26,
                    Holidays = 5,
                    PresentDays = 24m,
                    PaidLeaveDays = 2m,
                    PayableDays = 26m
                }
            ]);

        var sut = new ReportsAuditService(repo.Object);
        var csv = await sut.ExportPayrollCsvAsync(1, null, new DateTime(2026, 12, 1), 1, "ACC", "acc.neha", null, "127.0.0.1", TestContext.Current.CancellationToken);

        Assert.Contains("\"EMP-001\",\"Dr. Arjun Kumar\",\"CSE\"", csv);
        repo.Verify(r => r.InsertAuditEventAsync("PayrollExport", "2026-12", "Export", It.IsAny<string>(), 1, null, "127.0.0.1", "acc.neha", It.IsAny<CancellationToken>()), Times.Once);
    }

    [Fact]
    public async Task ExportPayrollCsv_NeutralizesFormulaInjection()
    {
        var repo = new Mock<IReportsAuditRepository>();
        repo.Setup(r => r.GetPayrollExportAsync(1, null, It.IsAny<DateTime?>(), 1, "ACC", It.IsAny<CancellationToken>()))
            .ReturnsAsync(
            [
                new PayrollExportRow
                {
                    EmployeeCode = "=CMD|' /C calc'!A0",
                    EmployeeName = "+SUM(1+1)",
                    DepartmentCode = "-1+1",
                    Designation = "@evil",
                    EmployeeType = "Teaching",
                    Month = "2026-12"
                }
            ]);

        var sut = new ReportsAuditService(repo.Object);
        var csv = await sut.ExportPayrollCsvAsync(1, null, new DateTime(2026, 12, 1), 1, "ACC", "acc.neha", null, null, TestContext.Current.CancellationToken);

        Assert.Contains("\"'=CMD|' /C calc'!A0\"", csv);
        Assert.Contains("\"'+SUM(1+1)\"", csv);
        Assert.Contains("\"'-1+1\"", csv);
        Assert.Contains("\"'@evil\"", csv);
    }
}
