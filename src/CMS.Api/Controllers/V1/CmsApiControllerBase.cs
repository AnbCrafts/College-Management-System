using System.Diagnostics;
using CMS.Models.Core;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Api.Controllers.V1;

/// <summary>
/// Executes API controller actions inside user-code exception boundaries so expected
/// <see cref="DomainException"/> responses (401/403/404/409/422/423) and unexpected errors
/// return structured <see cref="ApiResponse"/> envelopes without escaping through framework code.
/// </summary>
public abstract class CmsApiControllerBase : ControllerBase
{
    protected async Task<ActionResult> ExecuteAsync(Func<Task<ActionResult>> action)
    {
        try
        {
            return await action();
        }
        catch (DomainException ex)
        {
            return DomainErrorResult(ex);
        }
        catch (OperationCanceledException) when (HttpContext.RequestAborted.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            return UnexpectedErrorResult(ex);
        }
    }

    protected ObjectResult DomainErrorResult(DomainException ex)
    {
        var traceId = Activity.Current?.Id ?? HttpContext.TraceIdentifier;
        return StatusCode(ex.StatusCode, ApiResponse.Fail(ex.Message, [new ApiError(ex.Code, ex.Message, ex.Field)], traceId));
    }

    private ObjectResult UnexpectedErrorResult(Exception ex)
    {
        var traceId = Activity.Current?.Id ?? HttpContext.TraceIdentifier;
        var logger = HttpContext.RequestServices.GetService<ILogger<CmsApiControllerBase>>();
        logger?.LogError(ex, "Unhandled exception on {Method} {Path}. TraceId={TraceId}", Request.Method, Request.Path, traceId);
        const string msg = "An unexpected error occurred. Share the traceId with support.";
        return StatusCode(
            StatusCodes.Status500InternalServerError,
            ApiResponse.Fail(msg, [new ApiError("INTERNAL_ERROR", msg, null)], traceId));
    }
}
