namespace CMS.Business.Abstractions;

public sealed record StripeCheckoutSessionResult(
    string SessionId,
    string CheckoutUrl,
    bool IsSandbox);

public sealed record StripeSessionVerificationResult(
    bool IsPaid,
    string SessionId,
    string PaymentRef,
    long OnboardingRequestId,
    decimal AmountPaidInr);

public interface IStripeOnboardingGateway
{
    bool IsConfigured { get; }

    Task<StripeCheckoutSessionResult> CreateCheckoutSessionAsync(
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
        CancellationToken ct = default);

    Task<StripeSessionVerificationResult> VerifyCheckoutSessionAsync(
        string sessionId,
        CancellationToken ct = default);

    bool VerifyWebhookSignature(string rawPayload, string? stripeSignatureHeader);
}
