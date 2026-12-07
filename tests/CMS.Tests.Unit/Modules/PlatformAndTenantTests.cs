using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using CMS.Api.Middleware;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Auth;
using CMS.Business.Modules.Platform;
using CMS.Business.Security;
using CMS.DataAccess.Repositories;
using CMS.Models.Auth;
using CMS.Models.Core;
using CMS.Models.Platform;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Moq;
using Xunit;

namespace CMS.Tests.Unit.Modules;

public sealed class PlatformAndTenantTests
{
    private readonly IPasswordHasher _hasher = new Pbkdf2PasswordHasher();
    private readonly IConfiguration _config = new ConfigurationBuilder()
        .AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Jwt:Issuer"] = "cms-api-test",
            ["Jwt:Audience"] = "cms-web-test",
            ["Jwt:SigningKey"] = "TEST_SIGNING_KEY_WITH_AT_LEAST_48_BYTES_FOR_HMAC_SHA256!",
            ["Jwt:AccessTokenMinutes"] = "20",
            ["Jwt:RefreshTokenDays"] = "7"
        })
        .Build();

    [Fact]
    public void JwtTokenService_EmitsTenantAndPlatformClaimsAccurately()
    {
        var sut = new JwtTokenService(_config);
        var stamp = Guid.NewGuid();
        var family = Guid.NewGuid();

        var (tenantJwt, _) = sut.GenerateAccessToken(
            42, "dean.mit", stamp, family,
            [new RoleSummaryDto { RoleId = 1, RoleCode = "SA", RoleName = "College Admin" }],
            tenantId: 7, tenantSlug: "mitpune", scope: "tenant");

        var handler = new JwtSecurityTokenHandler();
        var parsedTenant = handler.ReadJwtToken(tenantJwt);
        Assert.Equal("7", parsedTenant.Claims.First(c => c.Type == "tid").Value);
        Assert.Equal("mitpune", parsedTenant.Claims.First(c => c.Type == "tslug").Value);
        Assert.Equal("tenant", parsedTenant.Claims.First(c => c.Type == "scope").Value);
        Assert.Contains(parsedTenant.Claims, c => c.Type == ClaimTypes.Role && c.Value == "SA");

        var (platformJwt, _) = sut.GeneratePlatformAccessToken(1, "platform.admin", stamp, "PSA");
        var parsedPlatform = handler.ReadJwtToken(platformJwt);
        Assert.Equal("0", parsedPlatform.Claims.First(c => c.Type == "tid").Value);
        Assert.Equal("platform", parsedPlatform.Claims.First(c => c.Type == "scope").Value);
        Assert.Contains(parsedPlatform.Claims, c => c.Type == ClaimTypes.Role && c.Value == "PSA");
    }

    [Fact]
    public async Task AuthService_LoginWithCollegeCode_ResolvesTenantAndRejectsSuspendedTenant()
    {
        var ct = TestContext.Current.CancellationToken;
        var authRepo = new Mock<IAuthRepository>();
        var platformRepo = new Mock<IPlatformRepository>();
        var notify = new Mock<INotificationSender>();
        var jwt = new JwtTokenService(_config);
        var tenantCtx = new TenantContext();

        var activeTenant = new TenantResolutionDto
        {
            TenantId = 2,
            Slug = "mitpune",
            CollegeCode = "MIT01",
            Name = "MIT Pune",
            Status = "Active",
            PlanId = 2,
            PlanCode = "GROWTH",
            MaxStudents = 5000,
            MaxStaff = 500,
            MaxStorageMb = 10240,
            EnabledModulesJson = "[\"ADM\",\"SIS\",\"FEE\"]",
            SubscriptionStartsOn = DateTime.UtcNow.AddDays(-10),
            SubscriptionEndsOn = DateTime.UtcNow.AddDays(300)
        };

        platformRepo.Setup(r => r.ResolveTenantAsync(null, "MIT01", null, ct))
            .ReturnsAsync(activeTenant);

        var hash = _hasher.HashPassword("MitAdmin@123");
        var stamp = Guid.NewGuid();
        authRepo.Setup(r => r.ValidateLoginAsync("admin", 2, ct))
            .ReturnsAsync(new LoginValidationRecord(
                new Users
                {
                    UserId = 10,
                    TenantId = 2,
                    UserName = "admin",
                    Email = "admin@mit.edu",
                    PasswordHash = hash,
                    IsActive = true,
                    Active = true,
                    SecurityStamp = stamp
                },
                [new RoleSummaryDto { RoleId = 11, RoleCode = "SA", RoleName = "College Admin" }],
                []));

        authRepo.Setup(r => r.GetProfileAsync(10, ct))
            .ReturnsAsync(new AuthenticatedUserDto
            {
                UserId = 10,
                TenantId = 2,
                UserName = "admin",
                Email = "admin@mit.edu",
                IsActive = true,
                SecurityStamp = stamp,
                Roles = [new RoleSummaryDto { RoleId = 11, RoleCode = "SA", RoleName = "College Admin" }]
            });

        var sut = new AuthService(authRepo.Object, _hasher, jwt, notify.Object, _config, tenantCtx, platformRepo.Object);
        var result = await sut.LoginAsync(
            new LoginRequest { UserName = "admin", Password = "MitAdmin@123", CollegeCode = "MIT01" },
            "127.0.0.1", "TestAgent", Guid.NewGuid(), ct);

        Assert.Equal(2, tenantCtx.TenantId);
        Assert.Equal("mitpune", tenantCtx.TenantSlug);
        Assert.Equal(2, result.User!.TenantId);
        Assert.Equal("mitpune", result.User.TenantSlug);
        Assert.True(tenantCtx.HasModule("ADM"));

        activeTenant.Status = "Suspended";
        var suspendedEx = await Assert.ThrowsAsync<DomainException>(() =>
            sut.LoginAsync(new LoginRequest { UserName = "admin", Password = "MitAdmin@123", CollegeCode = "MIT01" }, null, null, null, ct));
        Assert.Equal(403, suspendedEx.StatusCode);
        Assert.Equal("TENANT_INACTIVE", suspendedEx.Code);
    }

    [Fact]
    public async Task PlatformService_LoginAndApproveProvisioning_HashesPasswordAndSetsPlatformMode()
    {
        var ct = TestContext.Current.CancellationToken;
        var repo = new Mock<IPlatformRepository>();
        var jwt = new JwtTokenService(_config);
        var tenantCtx = new TenantContext();
        tenantCtx.SetTenant(5, "other-college");

        var stamp = Guid.NewGuid();
        repo.Setup(r => r.ValidatePlatformLoginAsync("platform.admin", ct))
            .ReturnsAsync(new PlatformUserDto
            {
                PlatformUserId = 1,
                UserName = "platform.admin",
                Email = "superadmin@academixone.com",
                PasswordHash = _hasher.HashPassword("Platform@123"),
                RoleCode = "PSA",
                IsActive = true,
                Active = true,
                SecurityStamp = stamp
            });

        string? capturedHash = null;
        repo.Setup(r => r.ApproveAndProvisionOnboardingAsync(
                99, It.IsAny<OnboardingApproveRequest>(), It.IsAny<string>(), 1, "platform.admin", It.IsAny<Guid?>(), ct))
            .Callback<long, OnboardingApproveRequest, string, int, string, Guid?, CancellationToken>((_, _, h, _, _, _, _) => capturedHash = h)
            .ReturnsAsync(3);

        var sut = new PlatformService(repo.Object, _hasher, jwt, tenantCtx);
        var login = await sut.LoginPlatformAsync(new PlatformLoginRequest { UserName = "platform.admin", Password = "Platform@123" }, ct);

        Assert.True(tenantCtx.IsPlatformContext);
        Assert.Equal(0, tenantCtx.TenantId);
        Assert.Equal("PSA", login.User.RoleCode);

        var parsed = new JwtSecurityTokenHandler().ReadJwtToken(login.Tokens.AccessToken);
        Assert.Equal("platform", parsed.Claims.First(c => c.Type == "scope").Value);

        var approved = await sut.ApproveAndProvisionAsync(
            99,
            new OnboardingApproveRequest
            {
                AdminUserName = "mit.admin",
                AdminEmail = "admin@mit.edu",
                AdminTempPassword = "TempPassword@1"
            },
            1, "platform.admin", Guid.NewGuid(), ct);

        Assert.Equal(3, approved.ProvisionedTenantId);
        Assert.NotNull(capturedHash);
        Assert.True(_hasher.VerifyPassword("TempPassword@1", capturedHash!));
    }

    [Fact]
    public async Task TenantResolutionMiddleware_AuthenticatedToken_AlwaysEnforcesLiveTenantStatus()
    {
        var platformSvc = new Mock<IPlatformService>();
        var tenantCtx = new TenantContext();
        // Simulate OnTokenValidated pre-seeding tid and tslug from an already-issued JWT.
        tenantCtx.SetTenant(5, "mitpune");

        var suspendedTenant = new TenantResolutionDto
        {
            TenantId = 5,
            Slug = "mitpune",
            CollegeCode = "MIT01",
            Name = "MIT Pune",
            Status = "Suspended",
            PlanId = 2,
            PlanCode = "GROWTH",
            MaxStudents = 5000,
            MaxStaff = 500,
            MaxStorageMb = 10240,
            EnabledModulesJson = "[\"ADM\",\"SIS\"]",
            SubscriptionStartsOn = DateTime.UtcNow.AddDays(-5),
            SubscriptionEndsOn = DateTime.UtcNow.AddDays(300)
        };

        platformSvc.Setup(s => s.ResolveTenantAsync(null, null, 5, It.IsAny<CancellationToken>()))
            .ReturnsAsync(suspendedTenant);

        var nextCalled = false;
        var middleware = new TenantResolutionMiddleware(_ =>
        {
            nextCalled = true;
            return Task.CompletedTask;
        });

        var http = new DefaultHttpContext
        {
            User = new ClaimsPrincipal(new ClaimsIdentity(
            [
                new Claim(ClaimTypes.NameIdentifier, "42"),
                new Claim("tid", "5"),
                new Claim("tslug", "mitpune"),
                new Claim("scope", "tenant")
            ], "Bearer"))
        };

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            middleware.InvokeAsync(http, tenantCtx, platformSvc.Object));

        Assert.False(nextCalled);
        Assert.Equal(403, ex.StatusCode);
        Assert.Equal("TENANT_INACTIVE", ex.Code);
    }

    [Fact]
    public async Task TenantResolutionMiddleware_AuthenticatedToken_ActiveTenantPopulatesModulesAndContinues()
    {
        var platformSvc = new Mock<IPlatformService>();
        var tenantCtx = new TenantContext();
        tenantCtx.SetTenant(5, "mitpune");

        var activeTenant = new TenantResolutionDto
        {
            TenantId = 5,
            Slug = "mitpune",
            CollegeCode = "MIT01",
            Name = "MIT Pune",
            Status = "Active",
            PlanId = 2,
            PlanCode = "GROWTH",
            MaxStudents = 5000,
            MaxStaff = 500,
            MaxStorageMb = 10240,
            EnabledModulesJson = "[\"ADM\",\"SIS\",\"FEE\"]",
            SubscriptionStartsOn = DateTime.UtcNow.AddDays(-5),
            SubscriptionEndsOn = DateTime.UtcNow.AddDays(300)
        };

        platformSvc.Setup(s => s.ResolveTenantAsync(null, null, 5, It.IsAny<CancellationToken>()))
            .ReturnsAsync(activeTenant);

        var nextCalled = false;
        var middleware = new TenantResolutionMiddleware(_ =>
        {
            nextCalled = true;
            return Task.CompletedTask;
        });

        var http = new DefaultHttpContext
        {
            User = new ClaimsPrincipal(new ClaimsIdentity(
            [
                new Claim(ClaimTypes.NameIdentifier, "42"),
                new Claim("tid", "5"),
                new Claim("tslug", "mitpune"),
                new Claim("scope", "tenant")
            ], "Bearer"))
        };

        await middleware.InvokeAsync(http, tenantCtx, platformSvc.Object);

        Assert.True(nextCalled);
        Assert.Equal(5, tenantCtx.TenantId);
        Assert.Equal("MIT01", tenantCtx.CollegeCode);
        Assert.True(tenantCtx.HasModule("FEE"));
    }

    [Fact]
    public async Task ResolveTenantAsync_CachesLookupsAndInvalidatesImmediatelyOnStatusUpdate()
    {
        var ct = TestContext.Current.CancellationToken;
        var repo = new Mock<IPlatformRepository>();
        var tenantCtx = new TenantContext();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var active = new TenantResolutionDto { TenantId = 7, Slug = "alpha", Status = "Active", SubscriptionEndsOn = DateTime.UtcNow.AddDays(30) };
        var suspended = new TenantResolutionDto { TenantId = 7, Slug = "alpha", Status = "Suspended", SubscriptionEndsOn = DateTime.UtcNow.AddDays(30) };

        repo.SetupSequence(r => r.ResolveTenantAsync(null, null, 7, ct))
            .ReturnsAsync(active)
            .ReturnsAsync(suspended);
        repo.Setup(r => r.UpdateTenantStatusAsync(7, It.IsAny<TenantUpdateStatusRequest>(), 1, "platform.admin", null, ct))
            .Returns(Task.CompletedTask);

        var sut = new PlatformService(repo.Object, _hasher, new JwtTokenService(_config), tenantCtx, cache);

        var first = await sut.ResolveTenantAsync(null, null, 7, ct);
        var second = await sut.ResolveTenantAsync(null, null, 7, ct);
        Assert.Equal("Active", first?.Status);
        Assert.Equal("Active", second?.Status);
        repo.Verify(r => r.ResolveTenantAsync(null, null, 7, ct), Times.Once);

        await sut.UpdateTenantStatusAsync(7, new TenantUpdateStatusRequest { NewStatus = "Suspended" }, 1, "platform.admin", null, ct);

        var afterSuspend = await sut.ResolveTenantAsync(null, null, 7, ct);
        Assert.Equal("Suspended", afterSuspend?.Status);
        repo.Verify(r => r.ResolveTenantAsync(null, null, 7, ct), Times.Exactly(2));
    }

    [Fact]
    public async Task ValidateSecurityStampAsync_CachesStampAndEvictsOnLogoutAll()
    {
        var ct = TestContext.Current.CancellationToken;
        var authRepo = new Mock<IAuthRepository>();
        var notify = new Mock<INotificationSender>();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var stamp1 = Guid.NewGuid();
        var stamp2 = Guid.NewGuid();

        authRepo.SetupSequence(r => r.GetProfileAsync(12, ct))
            .ReturnsAsync(new AuthenticatedUserDto { UserId = 12, UserName = "fac.12", IsActive = true, SecurityStamp = stamp1 })
            .ReturnsAsync(new AuthenticatedUserDto { UserId = 12, UserName = "fac.12", IsActive = true, SecurityStamp = stamp2 });
        authRepo.Setup(r => r.RevokeSessionAsync(12, null, null, true, "LogoutAll", 12, "FAC", null, "fac.12", ct))
            .Returns(Task.CompletedTask);

        var sut = new AuthService(authRepo.Object, _hasher, new JwtTokenService(_config), notify.Object, _config, cache: cache);

        Assert.True(await sut.ValidateSecurityStampAsync(12, stamp1, ct));
        Assert.True(await sut.ValidateSecurityStampAsync(12, stamp1, ct));
        authRepo.Verify(r => r.GetProfileAsync(12, ct), Times.Once);

        await sut.LogoutAsync(12, "FAC", "fac.12", new LogoutRequest { AllDevices = true }, null, ct);

        Assert.False(await sut.ValidateSecurityStampAsync(12, stamp1, ct));
        Assert.True(await sut.ValidateSecurityStampAsync(12, stamp2, ct));
        authRepo.Verify(r => r.GetProfileAsync(12, ct), Times.Exactly(2));
    }

    [Fact]
    public void PiiMaskingPolicy_MasksSensitiveFieldsPreservingNonPii()
    {
        var policy = new CMS.Api.Logging.PiiMaskingDestructuringPolicy();
        var payload = new LoginRequest
        {
            UserName = "stu.ananya",
            Password = "SuperSecretPassword123",
            CollegeCode = "ACADEMIXONE"
        };

        var matched = policy.TryDestructure(payload, new DummyLogPropFactory(), out var result);
        Assert.True(matched);
        var rendered = result.ToString();
        Assert.DoesNotContain("SuperSecretPassword123", rendered);
        Assert.Contains("[REDACTED]", rendered);
        Assert.Contains("stu.ananya", rendered);
        Assert.Contains("ACADEMIXONE", rendered);
    }

    private sealed class DummyLogPropFactory : Serilog.Core.ILogEventPropertyValueFactory
    {
        public Serilog.Events.LogEventPropertyValue CreatePropertyValue(object? value, bool destructureObjects = false) =>
            new Serilog.Events.ScalarValue(value);
    }
}
