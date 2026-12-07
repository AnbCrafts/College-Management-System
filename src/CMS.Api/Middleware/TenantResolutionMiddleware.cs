using System.Net;
using System.Text.Json;
using CMS.Api.Extensions;
using CMS.Business.Modules.Platform;
using CMS.Models.Core;

namespace CMS.Api.Middleware;

/// <summary>
/// Resolves per-request tenant scope from JWT claims (authenticated users) or
/// X-Tenant-Slug / X-College-Code / host subdomain (unauthenticated college requests).
/// </summary>
public sealed class TenantResolutionMiddleware
{
    private static readonly string[] PlatformPathPrefixes =
    [
        "/api/v1/public",
        "/api/v1/platform"
    ];

    private static readonly string[] SkipPathPrefixes =
    [
        "/health",
        "/openapi",
        "/scalar"
    ];

    private static readonly HashSet<string> ReservedSubdomains = new(StringComparer.OrdinalIgnoreCase)
    {
        "www", "api", "admin", "platform", "app", "portal", "localhost"
    };

    private readonly RequestDelegate _next;

    public TenantResolutionMiddleware(RequestDelegate next) => _next = next;

    public async Task InvokeAsync(HttpContext context, ITenantContext tenantContext, IPlatformService platformService)
    {
        var path = context.Request.Path.Value ?? string.Empty;

        if (SkipPathPrefixes.Any(p => path.StartsWith(p, StringComparison.OrdinalIgnoreCase)))
        {
            await _next(context);
            return;
        }

        if (PlatformPathPrefixes.Any(p => path.StartsWith(p, StringComparison.OrdinalIgnoreCase)))
        {
            tenantContext.SetPlatformMode();
            await _next(context);
            return;
        }

        if (context.User.Identity?.IsAuthenticated == true)
        {
            if (context.User.IsPlatformAdmin())
            {
                tenantContext.SetPlatformMode();
                await _next(context);
                return;
            }

            var claimTenantId = context.User.GetTenantId();
            if (claimTenantId <= 0)
                throw DomainException.Forbidden("Missing tenant scope in authentication token.", "TENANT_REQUIRED");

            var resolved = await platformService.ResolveTenantAsync(null, null, claimTenantId, context.RequestAborted)
                ?? throw DomainException.Forbidden("College tenant is missing or inactive.", "TENANT_NOT_FOUND");

            var headerSlug = context.Request.Headers["X-Tenant-Slug"].FirstOrDefault();
            if (!string.IsNullOrWhiteSpace(headerSlug) &&
                !string.Equals(headerSlug.Trim(), resolved.Slug, StringComparison.OrdinalIgnoreCase))
            {
                throw DomainException.Forbidden("Requested tenant header does not match authenticated college session.", "TENANT_MISMATCH");
            }

            EnsureActiveTenant(resolved);
            ApplyTenant(tenantContext, resolved);

            await _next(context);
            return;
        }

        var slug = context.Request.Headers["X-Tenant-Slug"].FirstOrDefault();
        var collegeCode = context.Request.Headers["X-College-Code"].FirstOrDefault();

        if (string.IsNullOrWhiteSpace(slug))
            slug = context.Request.Query["tenantSlug"].FirstOrDefault();
        if (string.IsNullOrWhiteSpace(collegeCode))
            collegeCode = context.Request.Query["collegeCode"].FirstOrDefault();

        if (string.IsNullOrWhiteSpace(slug) && string.IsNullOrWhiteSpace(collegeCode))
            slug = ExtractSubdomainSlug(context.Request.Host.Host);

        if (!string.IsNullOrWhiteSpace(slug) || !string.IsNullOrWhiteSpace(collegeCode))
        {
            var resolved = await platformService.ResolveTenantAsync(
                string.IsNullOrWhiteSpace(slug) ? null : slug.Trim(),
                string.IsNullOrWhiteSpace(collegeCode) ? null : collegeCode.Trim(),
                null,
                context.RequestAborted)
                ?? throw DomainException.NotFound("Requested college tenant was not found.");

            EnsureActiveTenant(resolved);
            ApplyTenant(tenantContext, resolved);
        }

        await _next(context);
    }

    private static void EnsureActiveTenant(CMS.Models.Platform.TenantResolutionDto tenant)
    {
        if (!string.Equals(tenant.Status, "Active", StringComparison.OrdinalIgnoreCase))
            throw DomainException.Forbidden($"College '{tenant.Name}' is currently {tenant.Status}.", "TENANT_INACTIVE");

        if (tenant.SubscriptionEndsOn.Date < DateTime.UtcNow.Date)
            throw DomainException.Forbidden($"College subscription for '{tenant.Name}' has expired.", "SUBSCRIPTION_EXPIRED");
    }

    private static void ApplyTenant(ITenantContext tenantContext, CMS.Models.Platform.TenantResolutionDto tenant)
    {
        string[]? modules = null;
        if (!string.IsNullOrWhiteSpace(tenant.EnabledModulesJson))
        {
            try { modules = JsonSerializer.Deserialize<string[]>(tenant.EnabledModulesJson); }
            catch { modules = null; }
        }

        tenantContext.SetTenant(
            tenant.TenantId,
            tenant.Slug,
            tenant.CollegeCode,
            tenant.MaxStudents,
            tenant.MaxStaff,
            tenant.MaxStorageMb,
            modules);
    }

    private static string? ExtractSubdomainSlug(string? host)
    {
        if (string.IsNullOrWhiteSpace(host) || IPAddress.TryParse(host, out _))
            return null;

        var parts = host.Split('.', StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length == 2 && string.Equals(parts[1], "localhost", StringComparison.OrdinalIgnoreCase))
            return ReservedSubdomains.Contains(parts[0]) ? null : parts[0];

        if (parts.Length >= 3)
            return ReservedSubdomains.Contains(parts[0]) ? null : parts[0];

        return null;
    }
}
