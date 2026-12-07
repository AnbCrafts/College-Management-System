using System.Net;
using System.Security.Claims;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading.RateLimiting;
using CMS.Api.Logging;
using CMS.Api.Middleware;
using CMS.Business;
using CMS.Business.Modules.Auth;
using CMS.Models.Core;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.IdentityModel.Tokens;
using Scalar.AspNetCore;
using Serilog;

var builder = WebApplication.CreateBuilder(args);

builder.Configuration.AddEnvironmentVariables("CMS_");

Log.Logger = new LoggerConfiguration()
    .ReadFrom.Configuration(builder.Configuration)
    .Destructure.With<PiiMaskingDestructuringPolicy>()
    .Enrich.With<PiiPropertyMaskingEnricher>()
    .Enrich.FromLogContext()
    .WriteTo.Console()
    .CreateLogger();

builder.Host.UseSerilog();

builder.Services.AddControllers();
builder.Services.AddOpenApi();
builder.Services.AddCmsPlatformServices();
builder.Services.AddHostedService<CMS.Api.Workers.NotificationOutboxWorker>();
builder.Services.AddHostedService<CMS.Api.Workers.SubscriptionExpiryWorker>();
builder.Services.AddHostedService<CMS.Api.Workers.FeeReminderAndLateFeeWorker>();
builder.Services.AddHostedService<CMS.Api.Workers.PaymentReconciliationWorker>();

var jwtKey = builder.Configuration["Jwt:SigningKey"]
    ?? throw new InvalidOperationException("Jwt:SigningKey is required.");
var jwtIssuer = builder.Configuration["Jwt:Issuer"] ?? "cms-api";
var jwtAudience = builder.Configuration["Jwt:Audience"] ?? "cms-web";

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.MapInboundClaims = false;
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidIssuer = jwtIssuer,
            ValidateAudience = true,
            ValidAudience = jwtAudience,
            ValidateIssuerSigningKey = true,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey)),
            ValidateLifetime = true,
            ClockSkew = TimeSpan.FromSeconds(30),
            NameClaimType = ClaimTypes.Name,
            RoleClaimType = ClaimTypes.Role
        };

        options.Events = new JwtBearerEvents
        {
            OnTokenValidated = async ctx =>
            {
                var principal = ctx.Principal;
                var sub = principal?.FindFirstValue(ClaimTypes.NameIdentifier);
                var sst = principal?.FindFirstValue("sst");
                if (!int.TryParse(sub, out var userId) || !Guid.TryParse(sst, out var stamp))
                {
                    ctx.Fail("Missing user identity or security stamp.");
                    return;
                }

                var tenantContext = ctx.HttpContext.RequestServices.GetRequiredService<CMS.Models.Core.ITenantContext>();
                var scope = principal?.FindFirstValue("scope");
                if (string.Equals(scope, "platform", StringComparison.OrdinalIgnoreCase))
                {
                    tenantContext.SetPlatformMode();
                    var userName = principal?.FindFirstValue(ClaimTypes.Name) ?? principal?.Identity?.Name ?? string.Empty;
                    var platformService = ctx.HttpContext.RequestServices.GetRequiredService<CMS.Business.Modules.Platform.IPlatformService>();
                    var validPlatform = await platformService.ValidatePlatformSecurityStampAsync(userName, stamp, ctx.HttpContext.RequestAborted);
                    if (!validPlatform)
                        ctx.Fail("Platform administrator session invalidated. Please sign in again.");
                    return;
                }

                var tidRaw = principal?.FindFirstValue("tid");
                if (int.TryParse(tidRaw, out var tid) && tid > 0)
                    tenantContext.SetTenant(tid, principal?.FindFirstValue("tslug"));

                var authService = ctx.HttpContext.RequestServices.GetRequiredService<IAuthService>();
                var valid = await authService.ValidateSecurityStampAsync(userId, stamp, ctx.HttpContext.RequestAborted);
                if (!valid)
                    ctx.Fail("Session invalidated. Please sign in again.");
            }
        };
    });

var corsOrigins = (builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>()
    ?? ["https://localhost:7001", "http://localhost:5173", "http://localhost:5174", "http://localhost:3000"])
    .ToHashSet(StringComparer.OrdinalIgnoreCase);

var saasRootDomain = (builder.Configuration["CMS:SaaS:RootDomain"] ?? "academixone.com").Trim().Trim('.').ToLowerInvariant();
var slugPattern = new Regex(@"^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", RegexOptions.Compiled);

builder.Services.AddCors(options =>
{
    options.AddPolicy("CmsExternalFrontends", policy =>
    {
        policy.SetIsOriginAllowed(origin =>
        {
            if (string.IsNullOrWhiteSpace(origin)) return false;
            if (corsOrigins.Contains(origin)) return true;
            if (!Uri.TryCreate(origin, UriKind.Absolute, out var uri)) return false;
            if (uri.Scheme is not ("https" or "http")) return false;

            var host = uri.Host.ToLowerInvariant();
            if (builder.Environment.IsDevelopment() && host.EndsWith(".localhost", StringComparison.Ordinal))
            {
                var sub = host[..^".localhost".Length];
                return slugPattern.IsMatch(sub);
            }

            var suffix = "." + saasRootDomain;
            if (host.EndsWith(suffix, StringComparison.Ordinal))
            {
                var sub = host[..^suffix.Length];
                return slugPattern.IsMatch(sub);
            }

            return false;
        })
        .AllowAnyHeader()
        .AllowAnyMethod()
        .AllowCredentials();
    });
});

var authPermitLimit = int.TryParse(builder.Configuration["RateLimiting:AuthPermitLimit"], out var apl) && apl > 0 ? apl : 20;
var publicPermitLimit = int.TryParse(builder.Configuration["RateLimiting:PublicSubmitPermitLimit"], out var ppl) && ppl > 0 ? ppl : 10;

builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.OnRejected = async (context, token) =>
    {
        var http = context.HttpContext;
        if (context.Lease.TryGetMetadata(MetadataName.RetryAfter, out var retryAfter))
            http.Response.Headers.RetryAfter = ((int)Math.Ceiling(retryAfter.TotalSeconds)).ToString();

        http.Response.ContentType = "application/json";
        var traceId = http.TraceIdentifier;
        var envelope = ApiResponse.Fail(
            "Too many requests. Please wait before trying again.",
            [new ApiError("RATE_LIMIT_EXCEEDED", "Too many requests. Please slow down.")],
            traceId);
        await http.Response.WriteAsync(JsonSerializer.Serialize(envelope, new JsonSerializerOptions(JsonSerializerDefaults.Web)), token);
    };

    options.AddPolicy("auth", context =>
    {
        var ip = context.Connection.RemoteIpAddress?.ToString() ?? "unknown";
        var path = context.Request.Path.Value?.ToLowerInvariant() ?? "";
        return RateLimitPartition.GetFixedWindowLimiter(
            $"{ip}:{path}",
            _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = authPermitLimit,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0,
                AutoReplenishment = true
            });
    });

    options.AddPolicy("public-submit", context =>
    {
        var ip = context.Connection.RemoteIpAddress?.ToString() ?? "unknown";
        return RateLimitPartition.GetFixedWindowLimiter(
            ip,
            _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = publicPermitLimit,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0,
                AutoReplenishment = true
            });
    });
});

builder.Services.Configure<ForwardedHeadersOptions>(options =>
{
    options.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    options.ForwardLimit = 2;
    options.KnownIPNetworks.Clear();
    options.KnownProxies.Clear();
});

builder.Services.AddAuthorization(options =>
{
    options.AddPolicy("PlatformAdmin", policy =>
        policy.RequireAuthenticatedUser()
              .RequireRole("PSA")
              .RequireClaim("scope", "platform"));

    options.AddPolicy("TenantUser", policy =>
        policy.RequireAuthenticatedUser()
              .RequireClaim("tid"));
});

var app = builder.Build();

app.UseForwardedHeaders();
app.Use(async (context, next) =>
{
    context.Response.Headers["X-Content-Type-Options"] = "nosniff";
    context.Response.Headers["Referrer-Policy"] = "strict-origin-when-cross-origin";
    context.Response.Headers["X-Frame-Options"] = "DENY";
    await next();
});
app.UseMiddleware<CorrelationIdMiddleware>();
app.UseMiddleware<ExceptionMiddleware>();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
    app.MapScalarApiReference();
}
else
{
    app.UseHsts();
}

app.UseHttpsRedirection();
app.UseCors("CmsExternalFrontends");
app.UseRateLimiter();
app.UseAuthentication();
app.UseMiddleware<TenantResolutionMiddleware>();
app.UseAuthorization();
app.MapControllers();

app.Run();

public partial class Program;
