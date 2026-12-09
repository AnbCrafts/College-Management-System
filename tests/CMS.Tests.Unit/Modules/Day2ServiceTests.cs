using CMS.Business.Abstractions;
using CMS.Business.Modules.Admissions;
using CMS.Business.Modules.Attendance;
using CMS.Business.Modules.Exams;
using CMS.Business.Modules.Students;
using CMS.Business.Security;
using CMS.DataAccess.Repositories;
using CMS.Models.Admissions;
using CMS.Models.Attendance;
using CMS.Models.Core;
using CMS.Models.Exams;
using CMS.Models.Students;
using Moq;
using Xunit;

namespace CMS.Tests.Unit.Modules;

public sealed class Day2ServiceTests
{
    [Fact]
    public async Task SubmitPublicApplication_WithoutDpdpConsent_Throws400()
    {
        var repo = new Mock<IAdmissionsRepository>();
        var sut = new AdmissionsService(repo.Object, new Pbkdf2PasswordHasher(), new FakePaymentGateway());

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.SubmitPublicApplicationAsync(new PublicApplicationRequest
            {
                AcademicYearId = 1,
                ProgramId = 1,
                FirstName = "Riya",
                LastName = "Sharma",
                Email = "riya@example.com",
                Mobile = "9876543210",
                DpdpConsentGiven = false
            }, null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("DPDP_CONSENT_REQUIRED", ex.Code);
    }

    [Fact]
    public async Task ExecutePromotion_EmptyStudents_Throws400()
    {
        var repo = new Mock<IStudentsRepository>();
        var sut = new StudentsService(repo.Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.ExecutePromotionAsync(new PromotionExecuteRequest { StudentIds = [] }, 1, "admin", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
    }

    [Fact]
    public async Task SaveBulkAttendance_InvalidStatusCode_Throws400()
    {
        var repo = new Mock<IAttendanceRepository>();
        var sut = new AttendanceService(repo.Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.SaveBulkAsync(new SaveBulkAttendanceRequest
            {
                AcademicYearId = 1,
                SectionId = 1,
                CourseId = 1,
                PeriodId = 1,
                Details = [new AttendanceMarkRow { StudentId = 1, Status = "INVALID" }]
            }, 5, "FAC", "fac.arjun", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("INVALID_ATTENDANCE_STATUS", ex.Code);
    }

    [Fact]
    public async Task SaveBulkAttendance_EmptyDetails_Throws400()
    {
        var repo = new Mock<IAttendanceRepository>();
        var sut = new AttendanceService(repo.Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.SaveBulkAsync(new SaveBulkAttendanceRequest
            {
                AcademicYearId = 1,
                SectionId = 1,
                CourseId = 1,
                PeriodId = 1,
                Details = []
            }, 5, "FAC", "fac.arjun", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
    }

    [Fact]
    public async Task RegisterBacklogs_EmptySelection_Throws400()
    {
        var repo = new Mock<IExamsRepository>();
        var sut = new ExamsService(repo.Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.RegisterBacklogsAsync(new BacklogRegisterRequest
            {
                TargetExamId = 10,
                BacklogIds = []
            }, 1, "admin", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("BACKLOG_SELECTION_REQUIRED", ex.Code);
    }

    [Fact]
    public async Task DropBacklogRegistration_EmptyIds_Throws400()
    {
        var repo = new Mock<IExamsRepository>();
        var sut = new ExamsService(repo.Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.DropBacklogRegistrationAsync([], 1, "admin", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("BACKLOG_IDS_REQUIRED", ex.Code);
    }
}
