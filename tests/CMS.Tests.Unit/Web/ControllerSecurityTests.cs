using System.Reflection;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Routing;
using Xunit;

namespace CMS.Tests.Unit.Web;

public sealed class ControllerSecurityTests
{
    [Fact]
    public void AllMvcStateChangingActions_MustHaveValidateAntiForgeryToken()
    {
        var webAssembly = typeof(CMS.Web.Controllers.HomeController).Assembly;
        var controllers = webAssembly.GetTypes()
            .Where(t => typeof(Controller).IsAssignableFrom(t) && !t.IsAbstract);

        var violations = new List<string>();
        foreach (var controller in controllers)
        {
            foreach (var method in controller.GetMethods(BindingFlags.Instance | BindingFlags.Public | BindingFlags.DeclaredOnly))
            {
                var isMutating = method.GetCustomAttributes<HttpMethodAttribute>(true)
                    .Any(a => a is HttpPostAttribute or HttpPutAttribute or HttpPatchAttribute or HttpDeleteAttribute);

                if (isMutating && method.GetCustomAttribute<ValidateAntiForgeryTokenAttribute>(true) is null)
                    violations.Add($"{controller.Name}.{method.Name}");
            }
        }

        Assert.Empty(violations);
    }
}
