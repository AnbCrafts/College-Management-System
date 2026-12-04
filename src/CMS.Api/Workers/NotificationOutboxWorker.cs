using CMS.Business.Abstractions;
using CMS.DataAccess.Repositories;

namespace CMS.Api.Workers;

/// <summary>
/// Polls CMS.Notifications Outbox (UPDLOCK, READPAST) every 15 seconds and dispatches queued Email/SMS alerts.
/// Meets the &lt;= 15 min SLA for &lt;75% attendance shortage alerts.
/// </summary>
public sealed class NotificationOutboxWorker : BackgroundService
{
    private readonly string _workerId = WorkerInstanceIdentity.Create("Outbox");
    private readonly IServiceScopeFactory _scopeFactory;
    private readonly ILogger<NotificationOutboxWorker> _logger;

    public NotificationOutboxWorker(IServiceScopeFactory scopeFactory, ILogger<NotificationOutboxWorker> logger)
    {
        _scopeFactory = scopeFactory;
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                await ProcessBatchAsync(stoppingToken);
            }
            catch (Exception ex) when (!stoppingToken.IsCancellationRequested)
            {
                _logger.LogWarning(ex, "NotificationOutboxWorker cycle failed; will retry on next poll.");
            }

            await Task.Delay(TimeSpan.FromSeconds(15), stoppingToken);
        }
    }

    private async Task ProcessBatchAsync(CancellationToken ct)
    {
        using var scope = _scopeFactory.CreateScope();
        scope.ServiceProvider.GetRequiredService<CMS.Models.Core.ITenantContext>().SetPlatformMode();
        var repo = scope.ServiceProvider.GetRequiredService<IAttendanceRepository>();
        var sender = scope.ServiceProvider.GetRequiredService<INotificationSender>();

        var items = await repo.DequeueOutboxAsync(50, _workerId, ct);
        foreach (var item in items)
        {
            try
            {
                if (item.Channel == "Email" && !string.IsNullOrWhiteSpace(item.RecipientEmail))
                    await sender.SendEmailAsync(item.RecipientEmail, item.Title, item.Message, ct);
                else if (item.Channel == "Sms" && !string.IsNullOrWhiteSpace(item.RecipientMobile))
                    await sender.SendSmsAsync(item.RecipientMobile, item.Message, null, ct);

                await repo.RecordNotificationDeliveryAsync(item.NotificationId, true, $"OUTBOX_{item.NotificationId}", null, _workerId, ct);
            }
            catch (Exception ex)
            {
                await repo.RecordNotificationDeliveryAsync(item.NotificationId, false, null, ex.Message, _workerId, ct);
            }
        }
    }
}
