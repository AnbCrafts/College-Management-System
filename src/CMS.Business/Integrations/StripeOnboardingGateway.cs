using System.Globalization;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using CMS.Business.Abstractions;
using Microsoft.Extensions.Configuration;

namespace CMS.Business.Integrations;

/// <summary>
/// Config-driven Stripe Checkout Sessions REST adapter with a local sandbox fallback
/// when Payments:Stripe:SecretKey is not configured.
/// </summary>
public sealed class StripeOnboardingGateway : IStripeOnboardingGateway
{
    private readonly IHttpClientFactory _httpClientFactory;
    private readonly string? _secretKey;
    private readonly string? _webhookSecret;
    private readonly string _baseUrl;

    public StripeOnboardingGateway(IConfiguration config, IHttpClientFactory httpClientFactory)
    {
        _httpClientFactory = httpClientFactory;
        _secretKey = config["Payments:Stripe:SecretKey"];
        _webhookSecret = config["Payments:Stripe:WebhookSecret"];
        _baseUrl = (config["Payments:Stripe:BaseUrl"] ?? "https://api.stripe.com/v1/").TrimEnd('/') + "/";
    }

    public bool IsConfigured => !string.IsNullOrWhiteSpace(_secretKey);

    public async Task<StripeCheckoutSessionResult> CreateCheckoutSessionAsync(
        long onboardingRequestId,
        string requestNo,
        string collegeName,
        string collegeCode,
        string slug,
        string officialEmail,
        string planName,
        string billingCycle,
        decimal amountInr,
        string successUrl,
        string cancelUrl,
        CancellationToken ct = default)
    {
        if (!IsConfigured)
        {
            var sbSessionId = $"cs_sandbox_{onboardingRequestId}_{Guid.NewGuid():N}"[..36];
            var sbUrl = successUrl.Replace("{CHECKOUT_SESSION_ID}", Uri.EscapeDataString(sbSessionId), StringComparison.Ordinal);
            return new StripeCheckoutSessionResult(sbSessionId, sbUrl, IsSandbox: true);
        }

        var unitAmountPaise = (long)Math.Round(amountInr * 100m, MidpointRounding.AwayFromZero);
        if (unitAmountPaise < 5000) unitAmountPaise = 5000; // Stripe INR minimum guard

        var formFields = new List<KeyValuePair<string, string>>
        {
            new("mode", "payment"),
            new("client_reference_id", onboardingRequestId.ToString(CultureInfo.InvariantCulture)),
            new("customer_email", officialEmail),
            new("success_url", successUrl),
            new("cancel_url", cancelUrl),
            new("line_items[0][price_data][currency]", "inr"),
            new("line_items[0][price_data][unit_amount]", unitAmountPaise.ToString(CultureInfo.InvariantCulture)),
            new("line_items[0][price_data][product_data][name]", $"AcademixOne {planName} ({billingCycle}) - {collegeName}"),
            new("line_items[0][quantity]", "1"),
            new("metadata[onboardingRequestId]", onboardingRequestId.ToString(CultureInfo.InvariantCulture)),
            new("metadata[requestNo]", requestNo),
            new("metadata[collegeCode]", collegeCode),
            new("metadata[slug]", slug)
        };

        var http = CreateAuthedClient();
        using var resp = await http.PostAsync("checkout/sessions", new FormUrlEncodedContent(formFields), ct);
        var raw = await resp.Content.ReadAsStringAsync(ct);
        if (!resp.IsSuccessStatusCode)
            throw new InvalidOperationException($"Stripe Checkout Session creation failed ({(int)resp.StatusCode}): {ExtractStripeError(raw)}");

        using var doc = JsonDocument.Parse(raw);
        var root = doc.RootElement;
        var sessionId = root.GetProperty("id").GetString()
            ?? throw new InvalidOperationException("Stripe session missing id.");
        var checkoutUrl = root.GetProperty("url").GetString()
            ?? throw new InvalidOperationException("Stripe session missing checkout url.");

        return new StripeCheckoutSessionResult(sessionId, checkoutUrl, IsSandbox: false);
    }

    public async Task<StripeSessionVerificationResult> VerifyCheckoutSessionAsync(string sessionId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(sessionId))
            return new StripeSessionVerificationResult(false, string.Empty, string.Empty, 0, 0m);

        var trimmed = sessionId.Trim();
        if (trimmed.StartsWith("cs_sandbox_", StringComparison.OrdinalIgnoreCase))
        {
            var parts = trimmed.Split('_', StringSplitOptions.RemoveEmptyEntries);
            long reqId = parts.Length >= 3 && long.TryParse(parts[2], out var parsed) ? parsed : 0;
            return new StripeSessionVerificationResult(reqId > 0, trimmed, $"pi_sandbox_{Guid.NewGuid():N}"[..24], reqId, 0m);
        }

        if (!IsConfigured)
            throw new InvalidOperationException("Stripe SecretKey is not configured.");

        var http = CreateAuthedClient();
        using var resp = await http.GetAsync($"checkout/sessions/{Uri.EscapeDataString(trimmed)}", ct);
        var raw = await resp.Content.ReadAsStringAsync(ct);
        if (!resp.IsSuccessStatusCode)
            throw new InvalidOperationException($"Stripe Checkout Session lookup failed ({(int)resp.StatusCode}): {ExtractStripeError(raw)}");

        using var doc = JsonDocument.Parse(raw);
        var root = doc.RootElement;
        var paymentStatus = root.TryGetProperty("payment_status", out var ps) ? ps.GetString() : null;
        var isPaid = string.Equals(paymentStatus, "paid", StringComparison.OrdinalIgnoreCase);

        var paymentIntent = root.TryGetProperty("payment_intent", out var pi) && pi.ValueKind == JsonValueKind.String
            ? pi.GetString() ?? trimmed
            : trimmed;

        long onboardingId = 0;
        if (root.TryGetProperty("metadata", out var meta)
            && meta.ValueKind == JsonValueKind.Object
            && meta.TryGetProperty("onboardingRequestId", out var mid)
            && long.TryParse(mid.GetString(), out var parsedMeta))
        {
            onboardingId = parsedMeta;
        }
        else if (root.TryGetProperty("client_reference_id", out var cref)
            && long.TryParse(cref.GetString(), out var parsedRef))
        {
            onboardingId = parsedRef;
        }

        var amountInr = root.TryGetProperty("amount_total", out var amt) && amt.TryGetInt64(out var paise)
            ? paise / 100m
            : 0m;

        return new StripeSessionVerificationResult(isPaid, trimmed, paymentIntent, onboardingId, amountInr);
    }

    public bool VerifyWebhookSignature(string rawPayload, string? stripeSignatureHeader)
    {
        if (string.IsNullOrWhiteSpace(_webhookSecret))
            return !IsConfigured; // sandbox bypass only when unconfigured

        if (string.IsNullOrWhiteSpace(rawPayload) || string.IsNullOrWhiteSpace(stripeSignatureHeader))
            return false;

        string? timestamp = null;
        var signatures = new List<string>();
        foreach (var part in stripeSignatureHeader.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
        {
            if (part.StartsWith("t=", StringComparison.Ordinal))
                timestamp = part[2..];
            else if (part.StartsWith("v1=", StringComparison.Ordinal))
                signatures.Add(part[3..]);
        }

        if (string.IsNullOrWhiteSpace(timestamp) || signatures.Count == 0)
            return false;

        var signedPayload = $"{timestamp}.{rawPayload}";
        using var hmac = new HMACSHA256(Encoding.UTF8.GetBytes(_webhookSecret));
        var expectedBytes = Encoding.UTF8.GetBytes(Convert.ToHexStringLower(hmac.ComputeHash(Encoding.UTF8.GetBytes(signedPayload))));

        foreach (var sig in signatures)
        {
            var sigBytes = Encoding.UTF8.GetBytes(sig.Trim().ToLowerInvariant());
            if (sigBytes.Length == expectedBytes.Length && CryptographicOperations.FixedTimeEquals(sigBytes, expectedBytes))
                return true;
        }

        return false;
    }

    private HttpClient CreateAuthedClient()
    {
        var client = _httpClientFactory.CreateClient("CmsStripe");
        client.BaseAddress = new Uri(_baseUrl);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", _secretKey);
        return client;
    }

    private static string ExtractStripeError(string raw)
    {
        try
        {
            using var doc = JsonDocument.Parse(raw);
            if (doc.RootElement.TryGetProperty("error", out var err)
                && err.TryGetProperty("message", out var msg))
            {
                return msg.GetString() ?? raw;
            }
        }
        catch { }
        return raw;
    }
}
