using CMS.DataAccess.Repositories;
using CMS.Models.Core;

namespace CMS.Api.Workers;

internal static class WorkerInstanceIdentity
{
    public static string Create(string prefix)
    {
        var raw = $"{prefix}-{Environment.MachineName}-{Guid.NewGuid():N}";
        return raw.Length <= 50 ? raw : raw[..50];
    }
}

public abstract class ScheduledMaintenanceWorkerBase : BackgroundService
{
    private readonly IServiceScopeFactory _scopeFactory;
    private readonly ILogger _logger;
    private readonly string _action;
    private readonly TimeSpan _initialDelay;
    private readonly TimeSpan _interval;
    private readonly string _workerId;

    protected ScheduledMaintenanceWorkerBase(
        IServiceScopeFactory scopeFactory,
        ILogger logger,
        string prefix,
        string action,
        TimeSpan initialDelay,
        TimeSpan interval)
    {
        _scopeFactory = scopeFactory;
        _logger = logger;
        _action = action;
        _initialDelay = initialDelay;
        _interval = interval;
        _workerId = WorkerInstanceIdentity.Create(prefix);
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        try
        {
            await Task.Delay(_initialDelay, stoppingToken);
        }
        catch (OperationCanceledException)
        {
            return;
        }

        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                using var scope = _scopeFactory.CreateScope();
                scope.ServiceProvider.GetRequiredService<ITenantContext>().SetPlatformMode();
                var platformRepo = scope.ServiceProvider.GetRequiredService<IPlatformRepository>();

                var (lockedByOther, affected) = await platformRepo.RunScheduledMaintenanceAsync(_action, _workerId, stoppingToken);
                if (lockedByOther)
                    _logger.LogDebug("{Worker} skipped cycle: lock held by another API instance.", GetType().Name);
                else if (affected > 0)
                    _logger.LogInformation("{Worker} completed {Action}: {Affected} record(s) updated.", GetType().Name, _action, affected);
            }
            catch (Exception ex) when (!stoppingToken.IsCancellationRequested)
            {
                _logger.LogWarning(ex, "{Worker} cycle failed for {Action}; will retry next schedule.", GetType().Name, _action);
            }

            try
            {
                await Task.Delay(_interval, stoppingToken);
            }
            catch (OperationCanceledException)
            {
                return;
            }
        }
    }
}

/// <summary>
/// Expires overdue active college subscriptions across all tenants using SQL sp_getapplock lease coordination.
/// </summary>
public sealed class SubscriptionExpiryWorker : ScheduledMaintenanceWorkerBase
{
    public SubscriptionExpiryWorker(IServiceScopeFactory scopeFactory, ILogger<SubscriptionExpiryWorker> logger)
        : base(scopeFactory, logger, "SubExp", "ExpireSubscriptions", TimeSpan.FromSeconds(20), TimeSpan.FromHours(1))
    {
    }
}

/// <summary>
/// Evaluates LateFeeRules and queues deduplicated daily overdue fee reminders across active tenants.
/// </summary>
public sealed class FeeReminderAndLateFeeWorker : ScheduledMaintenanceWorkerBase
{
    public FeeReminderAndLateFeeWorker(IServiceScopeFactory scopeFactory, ILogger<FeeReminderAndLateFeeWorker> logger)
        : base(scopeFactory, logger, "LateFee", "EvaluateLateFeesAndReminders", TimeSpan.FromSeconds(35), TimeSpan.FromHours(6))
    {
    }
}

/// <summary>
/// Expires abandoned pending online checkouts older than 24h using SQL sp_getapplock lease coordination.
/// </summary>
public sealed class PaymentReconciliationWorker : ScheduledMaintenanceWorkerBase
{
    public PaymentReconciliationWorker(IServiceScopeFactory scopeFactory, ILogger<PaymentReconciliationWorker> logger)
        : base(scopeFactory, logger, "PayRec", "ExpireAbandonedPayments", TimeSpan.FromSeconds(45), TimeSpan.FromMinutes(15))
    {
    }
}
