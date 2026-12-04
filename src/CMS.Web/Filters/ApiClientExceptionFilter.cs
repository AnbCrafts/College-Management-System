using System.Net;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace CMS.Web.Filters;

public sealed class ApiClientExceptionFilter : IAsyncExceptionFilter
{
    private readonly IAuthSessionStore _session;

    public ApiClientExceptionFilter(IAuthSessionStore session)
    {
        _session = session;
    }

    public async Task OnExceptionAsync(ExceptionContext context)
    {
        if (context.Exception is not ApiClientException ex)
            return;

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
            context.ExceptionHandled = true;
            context.Result = new RedirectToActionResult("Login", "Account", new { area = "" });
            return;
        }

        if (ex.StatusCode == HttpStatusCode.Forbidden)
        {
            context.ExceptionHandled = true;
            context.Result = new RedirectToActionResult("AccessDenied", "Account", new { area = "" });
        }
    }
}
