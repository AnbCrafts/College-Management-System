using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using CMS.Business.Abstractions;
using Microsoft.Extensions.Configuration;

namespace CMS.Business.Integrations;

/// <summary>
/// Config-driven Razorpay REST payment gateway adapter with safe local sandbox fallback
/// when Payments:Razorpay credentials are not configured.
/// </summary>
public sealed class RazorpayPaymentGateway : IPaymentGateway
{
    private readonly IHttpClientFactory _httpClientFactory;
    private readonly string? _keyId;
    private readonly string? _keySecret;
    private readonly string? _webhookSecret;
    private readonly string _baseUrl;
    private readonly FakePaymentGateway _sandboxFallback = new();

    public RazorpayPaymentGateway(IConfiguration config, IHttpClientFactory httpClientFactory)
    {
        _httpClientFactory = httpClientFactory;
        _keyId = config["Payments:Razorpay:KeyId"];
        _keySecret = config["Payments:Razorpay:KeySecret"];
        _webhookSecret = config["Payments:Razorpay:WebhookSecret"];
        _baseUrl = (config["Payments:Razorpay:BaseUrl"] ?? "https://api.razorpay.com/v1/").TrimEnd('/') + "/";
    }

    public bool IsLiveConfigured =>
        !string.IsNullOrWhiteSpace(_keyId) && !string.IsNullOrWhiteSpace(_keySecret);

    public string ProviderName => IsLiveConfigured ? "Razorpay" : _sandboxFallback.ProviderName;

    public async Task<PaymentInitiationResult> CreateOrderAsync(PaymentInitiationRequest request, CancellationToken ct = default)
    {
        if (!IsLiveConfigured)
            return await _sandboxFallback.CreateOrderAsync(request, ct);

        var http = CreateAuthedClient();
        var amountPaise = (long)Math.Round(request.Amount * 100m, MidpointRounding.AwayFromZero);
        var payload = new
        {
            amount = amountPaise,
            currency = string.IsNullOrWhiteSpace(request.Currency) ? "INR" : request.Currency.Trim().ToUpperInvariant(),
            receipt = $"{request.ReferenceType}_{request.ReferenceId}"
        };

        using var resp = await http.PostAsJsonAsync("orders", payload, ct);
        resp.EnsureSuccessStatusCode();

        using var doc = JsonDocument.Parse(await resp.Content.ReadAsStringAsync(ct));
        var orderId = doc.RootElement.GetProperty("id").GetString()
            ?? throw new InvalidOperationException("Razorpay order response did not contain an order id.");

        var separator = request.ReturnUrl.Contains('?') ? '&' : '?';
        var checkoutUrl = $"{request.ReturnUrl}{separator}orderId={Uri.EscapeDataString(orderId)}&provider=Razorpay";
        return new PaymentInitiationResult(orderId, checkoutUrl, ProviderName);
    }

    public bool VerifyWebhookSignature(string rawPayload, string signatureHeader)
    {
        if (!IsLiveConfigured)
            return _sandboxFallback.VerifyWebhookSignature(rawPayload, signatureHeader);

        var secret = !string.IsNullOrWhiteSpace(_webhookSecret) ? _webhookSecret : _keySecret;
        if (string.IsNullOrWhiteSpace(secret) || string.IsNullOrWhiteSpace(rawPayload) || string.IsNullOrWhiteSpace(signatureHeader))
            return false;

        using var hmac = new HMACSHA256(Encoding.UTF8.GetBytes(secret));
        var hash = hmac.ComputeHash(Encoding.UTF8.GetBytes(rawPayload));
        var expectedHex = Convert.ToHexStringLower(hash);
        var providedBytes = Encoding.UTF8.GetBytes(signatureHeader.Trim().ToLowerInvariant());
        var expectedBytes = Encoding.UTF8.GetBytes(expectedHex);

        return providedBytes.Length == expectedBytes.Length
            && CryptographicOperations.FixedTimeEquals(providedBytes, expectedBytes);
    }

    public async Task<PaymentVerificationResult> QueryPaymentStatusAsync(string gatewayOrderId, CancellationToken ct = default)
    {
        if (!IsLiveConfigured)
            return await _sandboxFallback.QueryPaymentStatusAsync(gatewayOrderId, ct);

        var http = CreateAuthedClient();
        using var resp = await http.GetAsync($"orders/{Uri.EscapeDataString(gatewayOrderId)}/payments", ct);
        resp.EnsureSuccessStatusCode();

        using var doc = JsonDocument.Parse(await resp.Content.ReadAsStringAsync(ct));
        if (doc.RootElement.TryGetProperty("items", out var items) && items.ValueKind == JsonValueKind.Array)
        {
            foreach (var item in items.EnumerateArray())
            {
                var status = item.TryGetProperty("status", out var s) ? s.GetString() : null;
                if (string.Equals(status, "captured", StringComparison.OrdinalIgnoreCase))
                {
                    var txnId = item.GetProperty("id").GetString() ?? string.Empty;
                    var paise = item.TryGetProperty("amount", out var amt) ? amt.GetInt64() : 0L;
                    return new PaymentVerificationResult(true, txnId, "Paid", paise / 100m);
                }
            }
        }

        return new PaymentVerificationResult(false, string.Empty, "Pending", 0m);
    }

    private HttpClient CreateAuthedClient()
    {
        var client = _httpClientFactory.CreateClient("CmsRazorpay");
        client.BaseAddress = new Uri(_baseUrl);
        var basic = Convert.ToBase64String(Encoding.ASCII.GetBytes($"{_keyId}:{_keySecret}"));
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Basic", basic);
        return client;
    }
}
