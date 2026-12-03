using System.Collections.Concurrent;
using System.Security.Claims;
using CMS.Models.Auth;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;

namespace CMS.Web.Services.ApiClient;

public interface IAuthSessionStore
{
    string? GetAccessToken();
    string? GetRefreshToken();
    string GetRefreshLockKey();
    SemaphoreSlim GetLock(string key);
    Task SignInAsync(AuthLoginResult result, CancellationToken ct = default);
    void SetTokenCookies(TokenPairDto tokens);
    Task SignOutAsync();
}

public sealed class AuthSessionStore : IAuthSessionStore
{
    private const string AccessCookieName = "cms.at";
    private const string RefreshCookieName = "cms.rt";
    private const string FamilyCookieName = "cms.tf";

    private static readonly ConcurrentDictionary<string, SemaphoreSlim> RefreshLocks = new();
    private readonly IHttpContextAccessor _httpContextAccessor;

    public AuthSessionStore(IHttpContextAccessor httpContextAccessor) =>
        _httpContextAccessor = httpContextAccessor;

    public string? GetAccessToken() =>
        _httpContextAccessor.HttpContext?.Request.Cookies[AccessCookieName];

    public string? GetRefreshToken() =>
        _httpContextAccessor.HttpContext?.Request.Cookies[RefreshCookieName];

    public string GetRefreshLockKey() =>
        _httpContextAccessor.HttpContext?.Request.Cookies[FamilyCookieName]
        ?? _httpContextAccessor.HttpContext?.User.FindFirstValue(ClaimTypes.NameIdentifier)
        ?? "anon";

    public SemaphoreSlim GetLock(string key) =>
        RefreshLocks.GetOrAdd(key, _ => new SemaphoreSlim(1, 1));

    public async Task SignInAsync(AuthLoginResult result, CancellationToken ct = default)
    {
        var context = _httpContextAccessor.HttpContext
            ?? throw new InvalidOperationException("HttpContext is unavailable.");

        if (result.User is null || result.Tokens is null)
            throw new InvalidOperationException("Cannot sign in without user and tokens.");

        SetTokenCookies(result.Tokens);

        var claims = new List<Claim>
        {
            new(ClaimTypes.NameIdentifier, result.User.UserId.ToString()),
            new(ClaimTypes.Name, result.User.UserName),
            new("display_name", result.User.DisplayName),
            new("must_change_pwd", result.User.MustChangePassword ? "1" : "0")
        };

        foreach (var role in result.User.Roles)
            claims.Add(new Claim(ClaimTypes.Role, role.RoleCode));

        foreach (var perm in result.User.Permissions)
            claims.Add(new Claim("perm", perm));

        var identity = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
        var principal = new ClaimsPrincipal(identity);

        await context.SignInAsync(
            CookieAuthenticationDefaults.AuthenticationScheme,
            principal,
            new AuthenticationProperties
            {
                IsPersistent = true,
                ExpiresUtc = DateTimeOffset.UtcNow.AddMinutes(30)
            });
    }

    public void SetTokenCookies(TokenPairDto tokens)
    {
        var context = _httpContextAccessor.HttpContext
            ?? throw new InvalidOperationException("HttpContext is unavailable.");

        var isHttps = context.Request.IsHttps;

        var accessOpts = new CookieOptions
        {
            HttpOnly = true,
            Secure = isHttps,
            SameSite = SameSiteMode.Lax,
            Expires = tokens.ExpiresAtUtc,
            IsEssential = true
        };

        var refreshOpts = new CookieOptions
        {
            HttpOnly = true,
            Secure = isHttps,
            SameSite = SameSiteMode.Lax,
            Expires = DateTimeOffset.UtcNow.AddDays(7),
            IsEssential = true
        };

        context.Response.Cookies.Append(AccessCookieName, tokens.AccessToken, accessOpts);
        context.Response.Cookies.Append(RefreshCookieName, tokens.RefreshToken, refreshOpts);
        context.Response.Cookies.Append(FamilyCookieName, tokens.TokenFamilyId.ToString("N"), refreshOpts);
    }

    public async Task SignOutAsync()
    {
        var context = _httpContextAccessor.HttpContext;
        if (context is null) return;

        context.Response.Cookies.Delete(AccessCookieName);
        context.Response.Cookies.Delete(RefreshCookieName);
        context.Response.Cookies.Delete(FamilyCookieName);
        await context.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    }
}
