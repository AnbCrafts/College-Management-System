using System.Security.Claims;
using System.Text.Json;
using CMS.Models.Auth;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;

namespace CMS.Web.Services.ApiClient;

public interface IAuthSessionStore
{
    bool IsAuthenticated { get; }
    string? GetAccessToken();
    string? GetRefreshToken();
    DateTime? GetExpiresAtUtc();
    int? GetSelectedWardId();
    void SetSelectedWardId(int studentId);
    Task SignInAsync(AuthLoginResult result, string? tenantSlug = null);
    Task ClearMustChangePasswordClaimAsync();
    void UpdateTokens(TokenPairDto tokens);
    Task SignOutAsync();
}

public sealed class AuthSessionStore : IAuthSessionStore
{
    private const string AccessCookie = "cms.at";
    private const string RefreshCookie = "cms.rt";
    private const string ExpCookie = "cms.exp";
    private const string WardCookie = "cms.ward";

    private readonly IHttpContextAccessor _http;
    private readonly ITenantContextAccessor _tenant;

    public AuthSessionStore(IHttpContextAccessor http, ITenantContextAccessor tenant)
    {
        _http = http;
        _tenant = tenant;
    }

    public bool IsAuthenticated => _http.HttpContext?.User?.Identity?.IsAuthenticated == true;

    public string? GetAccessToken()
    {
        var ctx = _http.HttpContext;
        if (ctx == null) return null;
        return ctx.Items.TryGetValue(AccessCookie, out var cached) && cached is string s
            ? s
            : ctx.Request.Cookies[AccessCookie];
    }

    public string? GetRefreshToken()
    {
        var ctx = _http.HttpContext;
        if (ctx == null) return null;
        return ctx.Items.TryGetValue(RefreshCookie, out var cached) && cached is string s
            ? s
            : ctx.Request.Cookies[RefreshCookie];
    }

    public DateTime? GetExpiresAtUtc()
    {
        var ctx = _http.HttpContext;
        if (ctx == null) return null;
        var raw = ctx.Items.TryGetValue(ExpCookie, out var cached) && cached is string s
            ? s
            : ctx.Request.Cookies[ExpCookie];
        return DateTime.TryParse(raw, null, System.Globalization.DateTimeStyles.RoundtripKind, out var dt) ? dt : null;
    }

    public int? GetSelectedWardId()
    {
        var raw = _http.HttpContext?.Request.Cookies[WardCookie];
        if (int.TryParse(raw, out var id) && id > 0) return id;
        var wardsJson = _http.HttpContext?.User.FindFirst("wards_json")?.Value;
        if (!string.IsNullOrWhiteSpace(wardsJson))
        {
            try
            {
                var wards = JsonSerializer.Deserialize<List<LinkedWardDto>>(wardsJson);
                return wards?.FirstOrDefault(w => w.IsPrimary)?.StudentId ?? wards?.FirstOrDefault()?.StudentId;
            }
            catch { }
        }
        return null;
    }

    public void SetSelectedWardId(int studentId)
    {
        var ctx = _http.HttpContext;
        if (ctx == null) return;
        ctx.Response.Cookies.Append(WardCookie, studentId.ToString(), new CookieOptions
        {
            HttpOnly = true,
            SameSite = SameSiteMode.Lax,
            Secure = ctx.Request.IsHttps,
            Expires = DateTimeOffset.UtcNow.AddDays(7)
        });
    }

    public async Task SignInAsync(AuthLoginResult result, string? tenantSlug = null)
    {
        var ctx = _http.HttpContext ?? throw new InvalidOperationException("No active HttpContext.");
        if (result.Tokens == null || result.User == null)
            throw new InvalidOperationException("Login result missing tokens or user.");

        var u = result.User;
        var slug = !string.IsNullOrWhiteSpace(u.TenantSlug) ? u.TenantSlug : tenantSlug;
        if (!string.IsNullOrWhiteSpace(slug))
            _tenant.SetSlugCookie(slug);

        UpdateTokens(result.Tokens);

        var claims = new List<Claim>
        {
            new(ClaimTypes.NameIdentifier, u.UserId.ToString()),
            new(ClaimTypes.Name, u.UserName),
            new("display_name", u.DisplayName),
            new("tenant_id", u.TenantId.ToString()),
            new("tenant_slug", slug ?? string.Empty),
            new("must_change_password", u.MustChangePassword ? "true" : "false"),
            new("linked_entity_type", u.LinkedEntityType ?? string.Empty),
            new("linked_entity_id", u.LinkedEntityId?.ToString() ?? string.Empty),
            new("enabled_modules", string.Join(",", u.EnabledModules)),
            new("wards_json", JsonSerializer.Serialize(u.Wards))
        };

        if (!string.IsNullOrWhiteSpace(u.Email))
            claims.Add(new(ClaimTypes.Email, u.Email));

        foreach (var r in u.Roles)
            claims.Add(new(ClaimTypes.Role, r.RoleCode));

        foreach (var p in u.Permissions)
            claims.Add(new("permission", p));

        var identity = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
        var principal = new ClaimsPrincipal(identity);

        await ctx.SignInAsync(
            CookieAuthenticationDefaults.AuthenticationScheme,
            principal,
            new AuthenticationProperties
            {
                IsPersistent = true,
                ExpiresUtc = DateTimeOffset.UtcNow.AddMinutes(30)
            });

        if (u.Wards.Count > 0)
        {
            var defaultWard = u.Wards.FirstOrDefault(w => w.IsPrimary) ?? u.Wards[0];
            SetSelectedWardId(defaultWard.StudentId);
        }
    }

    public async Task ClearMustChangePasswordClaimAsync()
    {
        var ctx = _http.HttpContext;
        if (ctx?.User?.Identity is not ClaimsIdentity existing)
            return;

        var claims = existing.Claims
            .Where(c => !string.Equals(c.Type, "must_change_password", StringComparison.OrdinalIgnoreCase))
            .ToList();
        claims.Add(new Claim("must_change_password", "false"));

        var identity = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
        await ctx.SignInAsync(
            CookieAuthenticationDefaults.AuthenticationScheme,
            new ClaimsPrincipal(identity),
            new AuthenticationProperties
            {
                IsPersistent = true,
                ExpiresUtc = DateTimeOffset.UtcNow.AddMinutes(30)
            });
    }

    public void UpdateTokens(TokenPairDto tokens)
    {
        var ctx = _http.HttpContext;
        if (ctx == null) return;

        var opts = new CookieOptions
        {
            HttpOnly = true,
            SameSite = SameSiteMode.Lax,
            Secure = ctx.Request.IsHttps,
            Expires = DateTimeOffset.UtcNow.AddDays(7)
        };

        ctx.Items[AccessCookie] = tokens.AccessToken;
        ctx.Items[RefreshCookie] = tokens.RefreshToken;
        ctx.Items[ExpCookie] = tokens.ExpiresAtUtc.ToString("O");

        ctx.Response.Cookies.Append(AccessCookie, tokens.AccessToken, opts);
        ctx.Response.Cookies.Append(RefreshCookie, tokens.RefreshToken, opts);
        ctx.Response.Cookies.Append(ExpCookie, tokens.ExpiresAtUtc.ToString("O"), opts);
    }

    public async Task SignOutAsync()
    {
        var ctx = _http.HttpContext;
        if (ctx == null) return;
        ctx.Items.Remove(AccessCookie);
        ctx.Items.Remove(RefreshCookie);
        ctx.Items.Remove(ExpCookie);
        ctx.Response.Cookies.Delete(AccessCookie);
        ctx.Response.Cookies.Delete(RefreshCookie);
        ctx.Response.Cookies.Delete(ExpCookie);
        ctx.Response.Cookies.Delete(WardCookie);
        await ctx.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    }
}
