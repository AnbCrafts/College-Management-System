using System.Net;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.AspNetCore.Mvc.ModelBinding;
using Microsoft.AspNetCore.Mvc.ViewFeatures;

namespace CMS.Web.Filters;

public sealed class ApiClientExceptionFilter : IAsyncExceptionFilter
{
    private readonly IAuthSessionStore _session;
    private readonly ITempDataDictionaryFactory _tempData;

    public ApiClientExceptionFilter(IAuthSessionStore session, ITempDataDictionaryFactory tempData)
    {
        _session = session;
        _tempData = tempData;
    }

    public async Task OnExceptionAsync(ExceptionContext context)
    {
        if (context.Exception is OperationCanceledException && context.HttpContext.RequestAborted.IsCancellationRequested)
        {
            context.ExceptionHandled = true;
            context.Result = new StatusCodeResult(499);
            return;
        }

        if (context.Exception is ApiClientException ex)
        {
            if (ex.StatusCode == HttpStatusCode.Forbidden &&
                ex.ErrorCode is "TENANT_INACTIVE" or "SUBSCRIPTION_EXPIRED")
            {
                context.ExceptionHandled = true;
                context.Result = new RedirectToActionResult("TenantUnavailable", "Home", new { area = "", message = ex.Message, code = ex.ErrorCode });
                return;
            }

            if (ex.StatusCode == HttpStatusCode.Unauthorized)
            {
                await _session.SignOutAsync();
                _tempData.GetTempData(context.HttpContext)["ToastError"] = "Session expired or invalid credentials. Please sign in.";
                context.ExceptionHandled = true;
                context.Result = new RedirectToActionResult("Login", "Account", new { area = "" });
                return;
            }

            if (ex.StatusCode == HttpStatusCode.Forbidden)
            {
                context.ExceptionHandled = true;
                context.Result = new RedirectToActionResult("AccessDenied", "Account", new { area = "" });
                return;
            }

            HandleInUi(context, (int)ex.StatusCode, ex.Message, ex.TraceId);
            return;
        }

        if (context.Exception is HttpRequestException or TaskCanceledException)
        {
            HandleInUi(context, StatusCodes.Status503ServiceUnavailable,
                "Unable to reach the AcademixOne API service right now. Please try again in a moment.",
                context.HttpContext.TraceIdentifier);
            return;
        }

        HandleInUi(context, StatusCodes.Status500InternalServerError,
            "Something went wrong while processing your request. Please try again.",
            context.HttpContext.TraceIdentifier);
    }

    private void HandleInUi(ExceptionContext context, int statusCode, string message, string? traceId)
    {
        var req = context.HttpContext.Request;
        var accept = req.Headers.Accept.ToString();
        if (accept.Contains("application/json", StringComparison.OrdinalIgnoreCase) &&
            !accept.Contains("text/html", StringComparison.OrdinalIgnoreCase))
        {
            context.ExceptionHandled = true;
            context.Result = new JsonResult(new { success = false, message, traceId }) { StatusCode = statusCode };
            return;
        }

        _tempData.GetTempData(context.HttpContext)["ToastError"] = message;
        context.ExceptionHandled = true;

        var referer = req.Headers.Referer.ToString();
        if (Uri.TryCreate(referer, UriKind.Absolute, out var refUri) &&
            string.Equals(refUri.Host, req.Host.Host, StringComparison.OrdinalIgnoreCase))
        {
            var target = refUri.PathAndQuery;
            var current = req.Path + req.QueryString;
            if (!HttpMethods.IsGet(req.Method) || !string.Equals(target, current, StringComparison.OrdinalIgnoreCase))
            {
                context.Result = new LocalRedirectResult(target);
                return;
            }
        }

        if (!HttpMethods.IsGet(req.Method))
        {
            var fallback = context.HttpContext.User.Identity?.IsAuthenticated == true ? "/Dashboard/Home" : "/";
            context.Result = new LocalRedirectResult(fallback);
            return;
        }

        var vdd = new ViewDataDictionary(new EmptyModelMetadataProvider(), context.ModelState)
        {
            ["ErrorMsg"] = message,
            ["TraceId"] = traceId ?? context.HttpContext.TraceIdentifier,
            ["RetryUrl"] = context.HttpContext.User.Identity?.IsAuthenticated == true ? "/Dashboard/Home" : "/"
        };
        context.Result = new ViewResult { ViewName = "~/Views/Shared/Error.cshtml", ViewData = vdd };
    }
}
