using System.Net;
using System.Text;
using System.Text.Json;
using CMS.Models.Auth;
using CMS.Models.Core;
using CMS.Web.Services.ApiClient;
using Moq;
using Xunit;

namespace CMS.Tests.Unit.Modules;

public sealed class CmsApiClientRefreshTests
{
    private static readonly JsonSerializerOptions JsonOpts = new(JsonSerializerDefaults.Web);

    [Fact]
    public async Task SendAsync_WhenAccessTokenExpired_RefreshesTokenPairDtoAndRetries()
    {
        var handler = new StubHttpHandler(req =>
        {
            var path = req.RequestUri?.AbsolutePath.TrimStart('/') ?? "";
            if (path == "api/v1/auth/refresh-token")
            {
                var body = ApiResponse<TokenPairDto>.Ok(new TokenPairDto
                {
                    AccessToken = "new-jwt-access",
                    RefreshToken = "new-opaque-refresh",
                    ExpiresAtUtc = DateTime.UtcNow.AddMinutes(20),
                    TokenFamilyId = Guid.NewGuid()
                }, "Token refreshed.", "trace-1");
                return JsonResponse(HttpStatusCode.OK, body);
            }

            if (path == "api/v1/users")
            {
                var bearer = req.Headers.Authorization?.Parameter;
                if (bearer == "new-jwt-access")
                    return JsonResponse(HttpStatusCode.OK, ApiResponse<string>.Ok("created", "OK", "trace-2"));

                return new HttpResponseMessage(HttpStatusCode.Unauthorized);
            }

            return new HttpResponseMessage(HttpStatusCode.NotFound);
        });

        var currentAccess = "stale-jwt-access";
        var currentRefresh = $"rt-{Guid.NewGuid():N}";
        DateTime? exp = DateTime.UtcNow.AddMinutes(5); // forces reactive 401 path rather than pre-emptive
        var signOutCount = 0;

        var session = new Mock<IAuthSessionStore>();
        session.SetupGet(s => s.IsAuthenticated).Returns(true);
        session.Setup(s => s.GetAccessToken()).Returns(() => currentAccess);
        session.Setup(s => s.GetRefreshToken()).Returns(() => currentRefresh);
        session.Setup(s => s.GetExpiresAtUtc()).Returns(() => exp);
        session.Setup(s => s.UpdateTokens(It.IsAny<TokenPairDto>())).Callback<TokenPairDto>(t =>
        {
            currentAccess = t.AccessToken;
            currentRefresh = t.RefreshToken;
            exp = t.ExpiresAtUtc;
        });
        session.Setup(s => s.SignOutAsync()).Callback(() => signOutCount++).Returns(Task.CompletedTask);

        var tenant = new Mock<ITenantContextAccessor>();
        tenant.SetupGet(t => t.CurrentSlug).Returns("abc");

        using var http = new HttpClient(handler) { BaseAddress = new Uri("https://localhost:7101/api/v1/") };
        var sut = new CmsApiClient(http, session.Object, tenant.Object);

        var res = await sut.PostAsync<string>("users", new { userName = "u1" }, TestContext.Current.CancellationToken);

        Assert.Equal("created", res);
        Assert.Equal("new-jwt-access", currentAccess);
        Assert.Equal("new-opaque-refresh", currentRefresh);
        Assert.Equal(0, signOutCount);
    }

    private static HttpResponseMessage JsonResponse<T>(HttpStatusCode code, T payload) =>
        new(code)
        {
            Content = new StringContent(JsonSerializer.Serialize(payload, JsonOpts), Encoding.UTF8, "application/json")
        };

    private sealed class StubHttpHandler(Func<HttpRequestMessage, HttpResponseMessage> responder) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(responder(request));
    }
}
