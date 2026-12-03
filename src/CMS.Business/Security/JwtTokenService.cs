using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using CMS.Models.Auth;
using Microsoft.Extensions.Configuration;
using Microsoft.IdentityModel.Tokens;

namespace CMS.Business.Security;

public interface IJwtTokenService
{
    (string AccessToken, DateTime ExpiresAtUtc) GenerateAccessToken(
        int userId,
        string userName,
        Guid securityStamp,
        Guid tokenFamilyId,
        IEnumerable<RoleSummaryDto> roles);
}

public sealed class JwtTokenService : IJwtTokenService
{
    private readonly string _issuer;
    private readonly string _audience;
    private readonly SymmetricSecurityKey _signingKey;
    private readonly int _accessTokenMinutes;

    public JwtTokenService(IConfiguration configuration)
    {
        _issuer = configuration["Jwt:Issuer"] ?? "cms-api";
        _audience = configuration["Jwt:Audience"] ?? "cms-web";
        var key = configuration["Jwt:SigningKey"]
            ?? throw new InvalidOperationException("Jwt:SigningKey must be configured.");
        if (Encoding.UTF8.GetByteCount(key) < 32)
            throw new InvalidOperationException("Jwt:SigningKey must be at least 32 bytes.");

        _signingKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(key));
        _accessTokenMinutes = int.TryParse(configuration["Jwt:AccessTokenMinutes"], out var mins) && mins is >= 5 and <= 60
            ? mins
            : 20;
    }

    public (string AccessToken, DateTime ExpiresAtUtc) GenerateAccessToken(
        int userId,
        string userName,
        Guid securityStamp,
        Guid tokenFamilyId,
        IEnumerable<RoleSummaryDto> roles)
    {
        var now = DateTime.UtcNow;
        var expires = now.AddMinutes(_accessTokenMinutes);

        var claims = new List<Claim>
        {
            new(JwtRegisteredClaimNames.Sub, userId.ToString()),
            new(ClaimTypes.NameIdentifier, userId.ToString()),
            new(JwtRegisteredClaimNames.UniqueName, userName),
            new(ClaimTypes.Name, userName),
            new(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString("N")),
            new("sst", securityStamp.ToString("N")),
            new("tfid", tokenFamilyId.ToString("N"))
        };

        foreach (var role in roles)
        {
            claims.Add(new Claim(ClaimTypes.Role, role.RoleCode));
            claims.Add(new Claim("rid", role.RoleId.ToString()));
        }

        var creds = new SigningCredentials(_signingKey, SecurityAlgorithms.HmacSha256);
        var token = new JwtSecurityToken(
            issuer: _issuer,
            audience: _audience,
            claims: claims,
            notBefore: now,
            expires: expires,
            signingCredentials: creds);

        return (new JwtSecurityTokenHandler().WriteToken(token), expires);
    }
}
