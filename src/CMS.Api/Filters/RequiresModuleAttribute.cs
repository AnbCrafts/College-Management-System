using CMS.Models.Core;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace CMS.Api.Filters;

/// <summary>
/// Enforces tenant subscription plan module entitlement via <see cref="ITenantContext.HasModule"/>.
/// Skips endpoints marked <see cref="IAllowAnonymous"/> and platform-admin scopes.
/// </summary>
[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method, AllowMultiple = true)]
public sealed class RequiresModuleAttribute : TypeFilterAttribute
{
    public RequiresModuleAttribute(string moduleCode) : base(typeof(RequiresModuleFilter))
    {
        Arguments = [moduleCode];
    }

    private sealed class RequiresModuleFilter : IAsyncActionFilter
    {
        private readonly string _moduleCode;
        private readonly ITenantContext _tenant;

        public RequiresModuleFilter(string moduleCode, ITenantContext tenant)
        {
            _moduleCode = moduleCode;
            _tenant = tenant;
        }

        public async Task OnActionExecutionAsync(ActionExecutingContext context, ActionExecutionDelegate next)
        {
            if (context.ActionDescriptor.EndpointMetadata.OfType<IAllowAnonymous>().Any()
                || _tenant.IsPlatformContext
                || _tenant.TenantId <= 0)
            {
                await next();
                return;
            }

            if (!_tenant.HasModule(_moduleCode))
            {
                throw DomainException.Forbidden(
                    $"Module '{_moduleCode}' is not included in your current subscription plan.",
                    "MODULE_NOT_IN_PLAN");
            }

            await next();
        }
    }
}
