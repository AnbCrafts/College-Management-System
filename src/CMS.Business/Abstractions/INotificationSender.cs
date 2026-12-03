namespace CMS.Business.Abstractions;

public interface INotificationSender
{
    Task SendEmailAsync(string toEmail, string subject, string htmlBody, CancellationToken ct = default);
    Task SendSmsAsync(string toMobile, string message, string? dltTemplateId = null, CancellationToken ct = default);
}

public sealed class FakeNotificationSender : INotificationSender
{
    public Task SendEmailAsync(string toEmail, string subject, string htmlBody, CancellationToken ct = default) =>
        Task.CompletedTask;

    public Task SendSmsAsync(string toMobile, string message, string? dltTemplateId = null, CancellationToken ct = default) =>
        Task.CompletedTask;
}
