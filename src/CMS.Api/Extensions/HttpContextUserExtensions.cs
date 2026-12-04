using System.Diagnostics;
using System.Security.Claims;
using CMS.Api.Middleware;

namespace CMS.Api.Extensions;

public static class HttpContextUserExtensions
{
    public static int GetUserId(this ClaimsPrincipal user)
    {
        var val = user.FindFirstValue(ClaimTypes.NameIdentifier) ?? user.FindFirstValue("sub");
        return int.TryParse(val, out var id) ? id : 0;
    }

    public static string GetUserName(this ClaimsPrincipal user) =>
        user.FindFirstValue(ClaimTypes.Name) ?? user.Identity?.Name ?? "SYSTEM";

    public static string GetPrimaryRole(this ClaimsPrincipal user) =>
        user.FindFirstValue(ClaimTypes.Role) ?? "PUB";

    public static int GetTenantId(this ClaimsPrincipal user)
    {
        var val = user.FindFirstValue("tid")
            ?? user.FindFirstValue("http://schemas.microsoft.com/identity/claims/tenantid");
        return int.TryParse(val, out var tid) ? tid : 0;
    }

    public static string? GetTenantSlug(this ClaimsPrincipal user) =>
        user.FindFirstValue("tslug");

    public static bool IsPlatformAdmin(this ClaimsPrincipal user) =>
        string.Equals(user.FindFirstValue("scope"), "platform", StringComparison.OrdinalIgnoreCase);

    public static Guid? GetCorrelationId(this HttpContext context) =>
        context.Items.TryGetValue(CorrelationIdMiddleware.ItemKey, out var obj) && obj is Guid guid ? guid : null;

    public static string GetTraceId(this HttpContext context) =>
        Activity.Current?.Id ?? context.TraceIdentifier;
}
