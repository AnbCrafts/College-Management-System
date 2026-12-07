using System.Net.Http.Headers;
using System.Net.Http.Json;
using CMS.Business.Abstractions;
using MailKit;
using MailKit.Net.Smtp;
using MailKit.Security;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using MimeKit;

namespace CMS.Business.Integrations;

/// <summary>
/// Config-driven MailKit SMTP email &amp; DLT-compliant HTTP SMS notification sender.
/// Automatically falls back to structured dev logging when SMTP/SMS gateway secrets are blank.
/// </summary>
public sealed class ConfigurableNotificationSender : INotificationSender
{
    private readonly IConfiguration _config;
    private readonly IHttpClientFactory _httpClientFactory;
    private readonly ILogger<ConfigurableNotificationSender> _logger;

    public ConfigurableNotificationSender(
        IConfiguration config,
        IHttpClientFactory httpClientFactory,
        ILogger<ConfigurableNotificationSender> logger)
    {
        _config = config;
        _httpClientFactory = httpClientFactory;
        _logger = logger;
    }

    public async Task SendEmailAsync(string toEmail, string subject, string htmlBody, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(toEmail))
            return;

        var host = _config["Notifications:Smtp:Host"];
        if (string.IsNullOrWhiteSpace(host))
        {
            _logger.LogInformation(
                "[Email-DevStub] Suppressed outbound SMTP send (Notifications:Smtp:Host not configured). Subject={Subject}",
                subject);
            return;
        }

        var port = int.TryParse(_config["Notifications:Smtp:Port"], out var p) && p > 0 ? p : 587;
        var useSsl = !bool.TryParse(_config["Notifications:Smtp:UseSsl"], out var ssl) || ssl;
        var fromEmail = _config["Notifications:Smtp:FromEmail"] ?? "noreply@cms-campus.local";
        var fromName = _config["Notifications:Smtp:FromName"] ?? "AnbCrafts CMS";
        var user = _config["Notifications:Smtp:Username"];
        var password = _config["Notifications:Smtp:Password"];

        var message = new MimeMessage();
        message.From.Add(new MailboxAddress(fromName, fromEmail));
        message.To.Add(MailboxAddress.Parse(toEmail.Trim()));
        message.Subject = subject;
        message.Body = new BodyBuilder { HtmlBody = htmlBody }.ToMessageBody();

        using var client = new SmtpClient();
        var secureOption = !useSsl
            ? SecureSocketOptions.None
            : port == 465 ? SecureSocketOptions.SslOnConnect : SecureSocketOptions.StartTls;

        await client.ConnectAsync(host.Trim(), port, secureOption, ct);
        if (!string.IsNullOrWhiteSpace(user))
            await client.AuthenticateAsync(user, password ?? string.Empty, ct);

        await client.SendAsync(message, ct);
        await client.DisconnectAsync(true, ct);
    }

    public async Task SendSmsAsync(string toMobile, string message, string? dltTemplateId = null, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(toMobile))
            return;

        var apiUrl = _config["Notifications:Sms:ApiUrl"];
        if (string.IsNullOrWhiteSpace(apiUrl))
        {
            _logger.LogInformation(
                "[Sms-DevStub] Suppressed outbound DLT SMS send (Notifications:Sms:ApiUrl not configured). DltTemplateId={TemplateId}",
                dltTemplateId ?? "NONE");
            return;
        }

        var apiKey = _config["Notifications:Sms:ApiKey"];
        var senderId = _config["Notifications:Sms:SenderId"] ?? "CMSIND";
        var entityId = _config["Notifications:Sms:EntityId"];
        var resolvedTemplateId = !string.IsNullOrWhiteSpace(dltTemplateId)
            ? dltTemplateId.Trim()
            : _config["Notifications:Sms:DefaultDltTemplateId"];

        var http = _httpClientFactory.CreateClient("CmsSms");
        using var req = new HttpRequestMessage(HttpMethod.Post, apiUrl.Trim())
        {
            Content = JsonContent.Create(new
            {
                to = toMobile.Trim(),
                senderId,
                entityId,
                dltTemplateId = resolvedTemplateId,
                message
            })
        };

        if (!string.IsNullOrWhiteSpace(apiKey))
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey);

        using var resp = await http.SendAsync(req, ct);
        resp.EnsureSuccessStatusCode();
    }
}
