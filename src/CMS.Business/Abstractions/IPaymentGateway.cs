namespace CMS.Business.Abstractions;

public sealed record PaymentInitiationRequest(
    string ReferenceType,
    long ReferenceId,
    decimal Amount,
    string Currency,
    string ReturnUrl,
    string CustomerName,
    string? CustomerEmail,
    string? CustomerPhone);

public sealed record PaymentInitiationResult(
    string GatewayOrderId,
    string CheckoutUrl,
    string ProviderName);

public sealed record PaymentVerificationResult(
    bool IsVerified,
    string GatewayTransactionId,
    string Status,
    decimal Amount);

public interface IPaymentGateway
{
    string ProviderName { get; }
    Task<PaymentInitiationResult> CreateOrderAsync(PaymentInitiationRequest request, CancellationToken ct = default);
    bool VerifyWebhookSignature(string rawPayload, string signatureHeader);
    Task<PaymentVerificationResult> QueryPaymentStatusAsync(string gatewayOrderId, CancellationToken ct = default);
}

public sealed class FakePaymentGateway : IPaymentGateway
{
    public string ProviderName => "FakeSandbox";

    public Task<PaymentInitiationResult> CreateOrderAsync(PaymentInitiationRequest request, CancellationToken ct = default)
    {
        var orderId = $"FAKE_ORD_{Guid.NewGuid():N}"[..24];
        var checkoutUrl = $"{request.ReturnUrl}?orderId={Uri.EscapeDataString(orderId)}&status=Paid";
        return Task.FromResult(new PaymentInitiationResult(orderId, checkoutUrl, ProviderName));
    }

    public bool VerifyWebhookSignature(string rawPayload, string signatureHeader) =>
        !string.IsNullOrWhiteSpace(rawPayload) && !string.IsNullOrWhiteSpace(signatureHeader);

    public Task<PaymentVerificationResult> QueryPaymentStatusAsync(string gatewayOrderId, CancellationToken ct = default) =>
        Task.FromResult(new PaymentVerificationResult(true, $"FAKE_TXN_{gatewayOrderId}", "Paid", 0m));
}
