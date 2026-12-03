using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using CMS.Business.Security;
using CMS.Models.Auth;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace CMS.Tests.Unit.Security;

public sealed class JwtTokenServiceTests
{
    [Fact]
    public void GenerateAccessToken_ContainsRoleAndSecurityStampClaims()
    {
        var config = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Jwt:Issuer"] = "cms-api",
                ["Jwt:Audience"] = "cms-web",
                ["Jwt:SigningKey"] = "UNIT_TEST_SIGNING_KEY_AT_LEAST_32_CHARS_LONG_2026!",
                ["Jwt:AccessTokenMinutes"] = "20"
            })
            .Build();

        var svc = new JwtTokenService(config);
        var sst = Guid.NewGuid();
        var tfid = Guid.NewGuid();
        var (token, expires) = svc.GenerateAccessToken(
            1,
            "admin",
            sst,
            tfid,
            [new RoleSummaryDto { RoleId = 1, RoleCode = "SA", RoleName = "Super Admin" }]);

        var parsed = new JwtSecurityTokenHandler().ReadJwtToken(token);
        Assert.True(expires > DateTime.UtcNow.AddMinutes(15));
        Assert.Equal(sst.ToString("N"), parsed.Claims.First(c => c.Type == "sst").Value);
        Assert.Equal("SA", parsed.Claims.First(c => c.Type == ClaimTypes.Role).Value);
    }
}
