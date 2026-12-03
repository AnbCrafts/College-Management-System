using System.Diagnostics;
using System.Text.Json;
using CMS.Models.Core;

namespace CMS.Api.Middleware;

public sealed class ExceptionMiddleware
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);
    private readonly RequestDelegate _next;
    private readonly ILogger<ExceptionMiddleware> _logger;

    public ExceptionMiddleware(RequestDelegate next, ILogger<ExceptionMiddleware> logger)
    {
        _next = next;
        _logger = logger;
    }

    public async Task InvokeAsync(HttpContext context)
    {
        try
        {
            await _next(context);
        }
        catch (DomainException ex)
        {
            await WriteEnvelopeAsync(context, ex.StatusCode, ex.Code, ex.Message, ex.Field);
        }
        catch (Exception ex)
        {
            var traceId = Activity.Current?.Id ?? context.TraceIdentifier;
            _logger.LogError(ex, "Unhandled exception on {Method} {Path}. TraceId={TraceId}", context.Request.Method, context.Request.Path, traceId);
            await WriteEnvelopeAsync(context, StatusCodes.Status500InternalServerError, "INTERNAL_ERROR", "An unexpected error occurred. Share the traceId with support.", null);
        }
    }

    private static async Task WriteEnvelopeAsync(HttpContext context, int statusCode, string code, string message, string? field)
    {
        if (context.Response.HasStarted) return;

        var traceId = Activity.Current?.Id ?? context.TraceIdentifier;
        context.Response.StatusCode = statusCode;
        context.Response.ContentType = "application/json";

        var envelope = ApiResponse.Fail(message, [new ApiError(code, message, field)], traceId);
        await context.Response.WriteAsync(JsonSerializer.Serialize(envelope, JsonOptions));
    }
}
