using System.Net;
using CMS.SuperAdmin.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.AspNetCore.Mvc.ViewFeatures;

namespace CMS.SuperAdmin.Filters;

public sealed class PlatformExceptionFilter : IAsyncExceptionFilter
{
    private readonly IPlatformSessionStore _session;
    private readonly ITempDataDictionaryFactory _tempData;

    public PlatformExceptionFilter(IPlatformSessionStore session, ITempDataDictionaryFactory tempData)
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

        if (context.Exception is PlatformApiException ex)
        {
            if (ex.StatusCode == HttpStatusCode.Unauthorized)
            {
                await _session.SignOutAsync();
                _tempData.GetTempData(context.HttpContext)["ToastError"] = "Platform session expired. Please sign in.";
                context.ExceptionHandled = true;
                context.Result = new RedirectToActionResult("Login", "Auth", null);
                return;
            }
            if (ex.StatusCode == HttpStatusCode.Forbidden)
            {
                context.ExceptionHandled = true;
                context.Result = new RedirectToActionResult("AccessDenied", "Auth", null);
                return;
            }

            RedirectWithToast(context, ex.Message);
            return;
        }

        if (context.Exception is HttpRequestException or TaskCanceledException)
        {
            RedirectWithToast(context, "Unable to reach the AcademixOne API service right now. Please try again.");
            return;
        }

        RedirectWithToast(context, "Something went wrong while processing your platform request.");
    }

    private void RedirectWithToast(ExceptionContext context, string message)
    {
        _tempData.GetTempData(context.HttpContext)["ToastError"] = message;
        context.ExceptionHandled = true;

        var req = context.HttpContext.Request;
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

        context.Result = context.HttpContext.User.Identity?.IsAuthenticated == true
            ? new RedirectToActionResult("Index", "Dashboard", null)
            : new RedirectToActionResult("Login", "Auth", null);
    }
}
