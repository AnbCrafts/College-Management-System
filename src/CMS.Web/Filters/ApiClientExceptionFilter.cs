using System.Net;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace CMS.Web.Filters;

/// <summary>
/// Converts unhandled 401/403 <see cref="ApiClientException"/> responses from CMS.Api
/// into clean redirects to Login or AccessDenied instead of crashing MVC actions.
/// </summary>
public sealed class ApiClientExceptionFilter : IAsyncExceptionFilter
{
    private readonly IAuthSessionStore _session;

    public ApiClientExceptionFilter(IAuthSessionStore session)
    {
        _session = session;
    }

    public async Task OnExceptionAsync(ExceptionContext context)
    {
        if (context.Exception is not ApiClientException apiEx)
            return;

        if (apiEx.StatusCode == HttpStatusCode.Unauthorized)
        {
            await _session.SignOutAsync();
            var returnUrl = context.HttpContext.Request.Path + context.HttpContext.Request.QueryString;
            context.Result = new RedirectToActionResult("Login", "Account", new { area = "", returnUrl });
            context.ExceptionHandled = true;
        }
        else if (apiEx.StatusCode == HttpStatusCode.Forbidden)
        {
            context.Result = new RedirectToActionResult("AccessDenied", "Account", new { area = "" });
            context.ExceptionHandled = true;
        }
    }
}
