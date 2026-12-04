using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace CMS.Web.Filters;

/// <summary>
/// Enforces forced first-login password change across all protected MVC actions
/// when the authenticated user's <c>must_change_password</c> claim is <c>"true"</c>.
/// </summary>
public sealed class ForcePasswordChangeFilter : IAsyncActionFilter
{
    public async Task OnActionExecutionAsync(ActionExecutingContext context, ActionExecutionDelegate next)
    {
        var user = context.HttpContext.User;
        if (user.Identity?.IsAuthenticated == true &&
            string.Equals(user.FindFirst("must_change_password")?.Value, "true", StringComparison.OrdinalIgnoreCase))
        {
            var area = context.RouteData.Values["area"]?.ToString();
            var controller = context.RouteData.Values["controller"]?.ToString();
            var action = context.RouteData.Values["action"]?.ToString();

            var isAllowedAccountRoute = string.IsNullOrEmpty(area) &&
                string.Equals(controller, "Account", StringComparison.OrdinalIgnoreCase) &&
                (string.Equals(action, "ChangePassword", StringComparison.OrdinalIgnoreCase)
                 || string.Equals(action, "Logout", StringComparison.OrdinalIgnoreCase)
                 || string.Equals(action, "Login", StringComparison.OrdinalIgnoreCase)
                 || string.Equals(action, "AccessDenied", StringComparison.OrdinalIgnoreCase));

            if (!isAllowedAccountRoute)
            {
                if (context.Controller is Controller mvc)
                    mvc.TempData["ToastWarning"] = "Please update your temporary password before continuing.";

                context.Result = new RedirectToActionResult("ChangePassword", "Account", new { area = "" });
                return;
            }
        }

        await next();
    }
}
