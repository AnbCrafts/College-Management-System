using System.Security.Claims;
using CMS.Models.Platform;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;

namespace CMS.SuperAdmin.Services;

public interface IPlatformSessionStore
{
    string? GetAccessToken();
    Task SignInAsync(PlatformAuthResult result);
    Task SignOutAsync();
}

public sealed class PlatformSessionStore : IPlatformSessionStore
{
    private const string AccessCookie = "cms.psa.at";
    private readonly IHttpContextAccessor _http;

    public PlatformSessionStore(IHttpContextAccessor http) => _http = http;

    public string? GetAccessToken() => _http.HttpContext?.Request.Cookies[AccessCookie];

    public async Task SignInAsync(PlatformAuthResult result)
    {
        var ctx = _http.HttpContext ?? throw new InvalidOperationException("No HttpContext.");
        ctx.Response.Cookies.Append(AccessCookie, result.Tokens.AccessToken, new CookieOptions
        {
            HttpOnly = true,
            SameSite = SameSiteMode.Lax,
            Secure = ctx.Request.IsHttps,
            Expires = result.Tokens.ExpiresAtUtc
        });

        var claims = new List<Claim>
        {
            new(ClaimTypes.NameIdentifier, result.User.PlatformUserId.ToString()),
            new(ClaimTypes.Name, result.User.UserName),
            new(ClaimTypes.Email, result.User.Email),
            new(ClaimTypes.Role, result.User.RoleCode)
        };

        var principal = new ClaimsPrincipal(new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme));
        await ctx.SignInAsync(CookieAuthenticationDefaults.AuthenticationScheme, principal, new AuthenticationProperties
        {
            IsPersistent = false,
            ExpiresUtc = result.Tokens.ExpiresAtUtc
        });
    }

    public async Task SignOutAsync()
    {
        var ctx = _http.HttpContext;
        if (ctx == null) return;
        ctx.Response.Cookies.Delete(AccessCookie);
        await ctx.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    }
}
