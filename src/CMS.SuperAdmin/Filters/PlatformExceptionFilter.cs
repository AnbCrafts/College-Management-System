using System.Net;
using CMS.SuperAdmin.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace CMS.SuperAdmin.Filters;

public sealed class PlatformExceptionFilter : IAsyncExceptionFilter
{
    private readonly IPlatformSessionStore _session;

    public PlatformExceptionFilter(IPlatformSessionStore session) => _session = session;

    public async Task OnExceptionAsync(ExceptionContext context)
    {
        if (context.Exception is not PlatformApiException ex) return;

        if (ex.StatusCode == HttpStatusCode.Unauthorized)
        {
            await _session.SignOutAsync();
            context.ExceptionHandled = true;
            context.Result = new RedirectToActionResult("Login", "Auth", null);
        }
        else if (ex.StatusCode == HttpStatusCode.Forbidden)
        {
            context.ExceptionHandled = true;
            context.Result = new RedirectToActionResult("AccessDenied", "Auth", null);
        }
    }
}
