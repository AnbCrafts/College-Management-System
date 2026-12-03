using System.Diagnostics;

namespace CMS.Api.Middleware;

public sealed class CorrelationIdMiddleware
{
    public const string HeaderName = "X-Correlation-Id";
    public const string ItemKey = "CmsCorrelationGuid";

    private readonly RequestDelegate _next;

    public CorrelationIdMiddleware(RequestDelegate next) => _next = next;

    public async Task InvokeAsync(HttpContext context)
    {
        var raw = context.Request.Headers[HeaderName].FirstOrDefault();
        var correlationGuid = Guid.TryParse(raw, out var parsed) ? parsed : Guid.NewGuid();

        context.Items[ItemKey] = correlationGuid;
        context.Response.Headers[HeaderName] = correlationGuid.ToString("D");

        using (Serilog.Context.LogContext.PushProperty("CorrelationId", correlationGuid))
        using (Serilog.Context.LogContext.PushProperty("TraceId", Activity.Current?.Id ?? context.TraceIdentifier))
        {
            await _next(context);
        }
    }
}
