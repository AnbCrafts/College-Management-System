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
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidIssuer = jwtIssuer,
            ValidateAudience = true,
            ValidAudience = jwtAudience,
            ValidateIssuerSigningKey = true,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey)),
            ValidateLifetime = true,
            ClockSkew = TimeSpan.FromSeconds(30)
        };

        options.Events = new JwtBearerEvents
        {
            OnTokenValidated = async ctx =>
            {
                var sub = ctx.Principal?.FindFirstValue(ClaimTypes.NameIdentifier);
                var sst = ctx.Principal?.FindFirstValue("sst");
                if (!int.TryParse(sub, out var userId) || !Guid.TryParse(sst, out var stamp))
                {
                    ctx.Fail("Missing user identity or security stamp.");
                    return;
                }

                var authService = ctx.HttpContext.RequestServices.GetRequiredService<IAuthService>();
                var valid = await authService.ValidateSecurityStampAsync(userId, stamp, ctx.HttpContext.RequestAborted);
                if (!valid)
                    ctx.Fail("Session invalidated. Please sign in again.");
            }
        };
    });

builder.Services.AddAuthorization();

var app = builder.Build();

app.UseMiddleware<CorrelationIdMiddleware>();
app.UseMiddleware<ExceptionMiddleware>();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
    app.MapScalarApiReference();
}

app.UseHttpsRedirection();
app.UseAuthentication();
app.UseAuthorization();
app.MapControllers();

app.Run();

public partial class Program;
