using System.Security.Cryptography;
using System.Text;
using CMS.Business.Integrations;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace CMS.Tests.Unit;

public sealed class StripeOnboardingTests
{
    [Fact]
    public void VerifyWebhookSignature_ValidatesTimestampAndHmacSha256()
    {
        const string webhookSecret = "whsec_unit_test_secret_1234567890";
        var config = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Payments:Stripe:SecretKey"] = "sk_test_unit",
                ["Payments:Stripe:WebhookSecret"] = webhookSecret
            })
            .Build();

        var gateway = new StripeOnboardingGateway(config, new DummyHttpClientFactory());
        const string payload = """{"id":"evt_1","type":"checkout.session.completed","data":{"object":{"id":"cs_test_1","payment_status":"paid"}}}""";
        const string ts = "1733570000";

        using var hmac = new HMACSHA256(Encoding.UTF8.GetBytes(webhookSecret));
        var sig = Convert.ToHexStringLower(hmac.ComputeHash(Encoding.UTF8.GetBytes($"{ts}.{payload}")));
        var header = $"t={ts},v1={sig}";

        Assert.True(gateway.VerifyWebhookSignature(payload, header));
        Assert.False(gateway.VerifyWebhookSignature(payload + "tamper", header));
        Assert.False(gateway.VerifyWebhookSignature(payload, $"t={ts},v1=deadbeef"));
    }

    [Fact]
    public async Task SandboxFallback_CreatesAndVerifiesCheckoutSession()
    {
        var config = new ConfigurationBuilder().Build();
        var gateway = new StripeOnboardingGateway(config, new DummyHttpClientFactory());

        Assert.False(gateway.IsConfigured);

        var session = await gateway.CreateCheckoutSessionAsync(
            42, "ONB-2026-000042", "Demo College", "DEMO", "demo", "dean@demo.edu.in",
            "Growth Campus", "Annual", 199999m,
            "https://localhost:7011/Onboarding/PaymentSuccess?session_id={CHECKOUT_SESSION_ID}",
            "https://localhost:7011/Onboarding/Track",
            TestContext.Current.CancellationToken);

        Assert.True(session.IsSandbox);
        Assert.StartsWith("cs_sandbox_42_", session.SessionId);
        Assert.Contains(session.SessionId, session.CheckoutUrl);

        var verified = await gateway.VerifyCheckoutSessionAsync(session.SessionId, TestContext.Current.CancellationToken);
        Assert.True(verified.IsPaid);
        Assert.Equal(42, verified.OnboardingRequestId);
    }

    private sealed class DummyHttpClientFactory : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new();
    }
}
