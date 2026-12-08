using CMS.Business.Modules.Masters;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Masters;
using Moq;
using Xunit;

namespace CMS.Tests.Unit.Modules;

public sealed class MastersServiceTests
{
    private readonly Mock<IMastersRepository> _repo = new();

    [Fact]
    public async Task CreateAcademicYear_EndBeforeStart_Throws400()
    {
        var sut = new MastersService(_repo.Object);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.CreateAcademicYearAsync(new AcademicYearUpsertRequest
            {
                Name = "2027-28",
                StartDate = new DateTime(2027, 6, 1),
                EndDate = new DateTime(2027, 5, 1)
            }, 1, "admin", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
    }

    [Fact]
    public async Task UpdateInstitutionProfile_LowContrastColor_Throws422()
    {
        var sut = new MastersService(_repo.Object);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.UpdateInstitutionProfileAsync(new InstitutionProfileUpdateRequest
            {
                Name = "College",
                Address = "Campus",
                Email = "info@college.edu",
                Phone = "9999999999",
                PrimaryColorHex = "#FFFF00"
            }, 1, "admin", null, TestContext.Current.CancellationToken));

        Assert.Equal(422, ex.StatusCode);
    }

    [Fact]
    public async Task CreateSection_NonPositiveCapacity_Throws400()
    {
        var sut = new MastersService(_repo.Object);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.CreateSectionAsync(new SectionUpsertRequest
            {
                ProgramId = 1,
                AcademicYearId = 1,
                SemesterNo = 1,
                Name = "A",
                Capacity = 0
            }, 1, "admin", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
    }

    [Fact]
    public async Task CreateGradeScheme_OutOfRangePassPercent_Throws400()
    {
        var sut = new MastersService(_repo.Object);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.CreateGradeSchemeAsync(new GradeSchemeUpsertRequest
            {
                Code = "CBCS",
                Name = "CBCS",
                Regulation = "2026",
                PassMarksPercent = 120
            }, 1, "admin", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
    }
}
