using CMS.Business.Abstractions;
using CMS.Business.Modules.Auth;
using CMS.Business.Security;
using CMS.DataAccess.Repositories;
using CMS.Models.Auth;
using CMS.Models.Core;
using Microsoft.Extensions.Configuration;
using Moq;
using Xunit;

namespace CMS.Tests.Unit.Modules;

public sealed class AuthServiceTests
{
    private readonly Mock<IAuthRepository> _repo = new();
    private readonly Pbkdf2PasswordHasher _hasher = new();
    private readonly Mock<IJwtTokenService> _jwt = new();
    private readonly Mock<INotificationSender> _notify = new();
    private readonly IConfiguration _config = new ConfigurationBuilder()
        .AddInMemoryCollection(new Dictionary<string, string?> { ["ASPNETCORE_ENVIRONMENT"] = "Development" })
        .Build();

    private AuthService CreateSut() => new(_repo.Object, _hasher, _jwt.Object, _notify.Object, _config);

    [Fact]
    public async Task Login_UnknownUser_Throws401()
    {
        _repo.Setup(r => r.ValidateLoginAsync("missing", It.IsAny<CancellationToken>()))
            .ReturnsAsync((LoginValidationRecord?)null);

        var sut = CreateSut();
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.LoginAsync(new LoginRequest { UserName = "missing", Password = "x" }, null, null, null, TestContext.Current.CancellationToken));

        Assert.Equal(401, ex.StatusCode);
    }

    [Fact]
    public async Task Login_FifthFailedAttempt_Throws423Locked()
    {
        var hash = _hasher.HashPassword("Correct@123");
        var user = new Users
        {
            UserId = 5,
            UserName = "fac.arjun",
            PasswordHash = hash,
            IsActive = true,
            Active = true,
            FailedAttempts = 4
        };
        _repo.Setup(r => r.ValidateLoginAsync("fac.arjun", It.IsAny<CancellationToken>()))
            .ReturnsAsync(new LoginValidationRecord(user, [], []));

        var sut = CreateSut();
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.LoginAsync(new LoginRequest { UserName = "fac.arjun", Password = "Wrong" }, null, null, null, TestContext.Current.CancellationToken));

        Assert.Equal(423, ex.StatusCode);
    }

    [Fact]
    public async Task Login_WithTwoFactorEnabled_ReturnsChallengeWithoutIssuingJwt()
    {
        var hash = _hasher.HashPassword("Cms@12345");
        var user = new Users
        {
            UserId = 1,
            UserName = "admin",
            Email = "admin@cms.edu.in",
            PasswordHash = hash,
            IsActive = true,
            Active = true,
            TwoFactorEnabled = true
        };
        _repo.Setup(r => r.ValidateLoginAsync("admin", It.IsAny<CancellationToken>()))
            .ReturnsAsync(new LoginValidationRecord(user, [], []));
        _repo.Setup(r => r.CreateOtpAsync(1, "TwoFactor", "Email", It.IsAny<string>(), It.IsAny<string>(), It.IsAny<DateTime>(), null, null, It.IsAny<CancellationToken>()))
            .ReturnsAsync(10L);

        var sut = CreateSut();
        var result = await sut.LoginAsync(new LoginRequest { UserName = "admin", Password = "Cms@12345" }, null, null, null, TestContext.Current.CancellationToken);

        Assert.True(result.RequiresTwoFactor);
        Assert.False(string.IsNullOrWhiteSpace(result.ChallengeToken));
        Assert.Null(result.Tokens);
    }

    [Fact]
    public async Task Refresh_ReusedToken_Throws401()
    {
        _repo.Setup(r => r.RotateRefreshTokenAsync(
                It.IsAny<string>(), It.IsAny<string>(), It.IsAny<Guid>(), It.IsAny<DateTime>(),
                null, null, null, "SYSTEM", It.IsAny<CancellationToken>()))
            .ReturnsAsync((true, null));

        var sut = CreateSut();
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.RefreshAsync(new RefreshTokenRequest { RefreshToken = "reused-token" }, null, null, TestContext.Current.CancellationToken));

        Assert.Equal(401, ex.StatusCode);
    }
}
