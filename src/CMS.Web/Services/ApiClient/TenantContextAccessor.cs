namespace CMS.Web.Services.ApiClient;

public interface ITenantContextAccessor
{
    string? CurrentSlug { get; }
    bool IsRootSaas { get; }
    void SetSlugCookie(string slug);
    void ClearSlugCookie();
}

public sealed class TenantContextAccessor : ITenantContextAccessor
{
    private const string SlugCookieName = "cms.tenant.slug";
    private readonly IHttpContextAccessor _http;
    private readonly IConfiguration _config;

    public TenantContextAccessor(IHttpContextAccessor http, IConfiguration config)
    {
        _http = http;
        _config = config;
    }

    private static string NormalizeSlug(string slug)
    {
        var normalized = slug.Trim().ToLowerInvariant();
        return string.Equals(normalized, "anbcrafts", StringComparison.OrdinalIgnoreCase)
            ? "academixone"
            : normalized;
    }

    public string? CurrentSlug
    {
        get
        {
            var ctx = _http.HttpContext;
            if (ctx == null) return null;

            // 1. Authenticated user's tenant_slug claim
            var claimSlug = ctx.User.FindFirst("tenant_slug")?.Value;
            if (!string.IsNullOrWhiteSpace(claimSlug))
                return NormalizeSlug(claimSlug);

            // 2. Explicit query param (?tenantSlug=academixone)
            if (ctx.Request.Query.TryGetValue("tenantSlug", out var qSlug) && !string.IsNullOrWhiteSpace(qSlug))
                return NormalizeSlug(qSlug.ToString());

            // 3. Subdomain ({slug}.yourcms.com or {slug}.localhost)
            var host = ctx.Request.Host.Host.ToLowerInvariant();
            var rootDomain = (_config["CMS:SaaS:RootDomain"] ?? "localhost").ToLowerInvariant();
            if (host.EndsWith("." + rootDomain, StringComparison.OrdinalIgnoreCase))
            {
                var sub = host[..^(rootDomain.Length + 1)];
                if (!string.IsNullOrWhiteSpace(sub) && sub != "www" && sub != "admin" && sub != "api")
                    return NormalizeSlug(sub);
            }

            // 4. Cookie set by College Workspace Finder or Tenant Login
            if (ctx.Request.Cookies.TryGetValue(SlugCookieName, out var cSlug) && !string.IsNullOrWhiteSpace(cSlug))
                return NormalizeSlug(cSlug);

            return null;
        }
    }

    public bool IsRootSaas => string.IsNullOrWhiteSpace(CurrentSlug);

    public void SetSlugCookie(string slug)
    {
        var ctx = _http.HttpContext;
        if (ctx == null || string.IsNullOrWhiteSpace(slug)) return;
        ctx.Response.Cookies.Append(SlugCookieName, NormalizeSlug(slug), new CookieOptions
        {
            HttpOnly = true,
            SameSite = SameSiteMode.Lax,
            Secure = ctx.Request.IsHttps,
            Expires = DateTimeOffset.UtcNow.AddDays(14)
        });
    }

    public void ClearSlugCookie()
    {
        var ctx = _http.HttpContext;
        if (ctx == null) return;
        ctx.Response.Cookies.Delete(SlugCookieName, new CookieOptions
        {
            Path = "/",
            HttpOnly = true,
            SameSite = SameSiteMode.Lax,
            Secure = ctx.Request.IsHttps
        });
    }
}
