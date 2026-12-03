using System.Reflection;
using CMS.Web.Controllers;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Routing;
using Moq;
using Xunit;

namespace CMS.Tests.Unit.Web;

public sealed class ControllerSecurityTests
{
    [Fact]
    public void AllMvcStateChangingActions_MustHaveValidateAntiForgeryToken()
    {
        var webAssembly = typeof(HomeController).Assembly;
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

    [Fact]
    public async Task DevQuickLogin_OutsideDevelopment_ReturnsNotFound()
    {
        var api = new Mock<ICmsApiClient>();
        var session = new Mock<IAuthSessionStore>();
        var env = new Mock<IWebHostEnvironment>();
        env.Setup(e => e.EnvironmentName).Returns("Production");

        var controller = new AccountController(api.Object, session.Object, env.Object);
        var result = await controller.DevQuickLogin("admin", null, TestContext.Current.CancellationToken);

        Assert.IsType<NotFoundResult>(result);
    }
}
