using System.Security.Claims;
using System.Text;
using CMS.Api.Middleware;
using CMS.Business;
using CMS.Business.Modules.Auth;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;
using Scalar.AspNetCore;
using Serilog;

var builder = WebApplication.CreateBuilder(args);

builder.Configuration.AddEnvironmentVariables("CMS_");

Log.Logger = new LoggerConfiguration()
    .ReadFrom.Configuration(builder.Configuration)
    .Enrich.FromLogContext()
    .WriteTo.Console()
    .CreateLogger();

builder.Host.UseSerilog();

builder.Services.AddControllers();
builder.Services.AddOpenApi();
builder.Services.AddCmsPlatformServices();
builder.Services.AddHostedService<CMS.Api.Workers.NotificationOutboxWorker>();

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

var corsOrigins = builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>()
    ?? ["https://localhost:7001", "http://localhost:5173", "http://localhost:5174", "http://localhost:3000"];

builder.Services.AddCors(options =>
{
    options.AddPolicy("CmsExternalFrontends", policy =>
    {
        policy.WithOrigins(corsOrigins)
              .AllowAnyHeader()
              .AllowAnyMethod()
              .AllowCredentials();
    });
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

app.UseMiddleware<CorrelationIdMiddleware>();
app.UseMiddleware<ExceptionMiddleware>();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
    app.MapScalarApiReference();
}

app.UseHttpsRedirection();
app.UseCors("CmsExternalFrontends");
app.UseAuthentication();
app.UseMiddleware<TenantResolutionMiddleware>();
app.UseAuthorization();
app.MapControllers();

app.Run();

public partial class Program;
