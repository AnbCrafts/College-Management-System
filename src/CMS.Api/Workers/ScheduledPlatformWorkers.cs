using System.Text.Json;
using CMS.Business.Abstractions;
using CMS.Business.Integrations;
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
/// Actively polls configured live payment gateways for stale pending orders before expiring abandoned checkouts (>24h).
/// </summary>
public sealed class PaymentReconciliationWorker : BackgroundService
{
    private readonly IServiceScopeFactory _scopeFactory;
    private readonly ILogger<PaymentReconciliationWorker> _logger;
    private readonly string _workerId = WorkerInstanceIdentity.Create("PayRec");

    public PaymentReconciliationWorker(IServiceScopeFactory scopeFactory, ILogger<PaymentReconciliationWorker> logger)
    {
        _scopeFactory = scopeFactory;
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        try
        {
            await Task.Delay(TimeSpan.FromSeconds(45), stoppingToken);
        }
        catch (OperationCanceledException)
        {
            return;
        }

        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                await RunCycleAsync(stoppingToken);
            }
            catch (Exception ex) when (!stoppingToken.IsCancellationRequested)
            {
                _logger.LogWarning(ex, "PaymentReconciliationWorker cycle failed; will retry next schedule.");
            }

            try
            {
                await Task.Delay(TimeSpan.FromMinutes(15), stoppingToken);
            }
            catch (OperationCanceledException)
            {
                return;
            }
        }
    }

    private async Task RunCycleAsync(CancellationToken ct)
    {
        using var scope = _scopeFactory.CreateScope();
        var tenantCtx = scope.ServiceProvider.GetRequiredService<ITenantContext>();
        var platformRepo = scope.ServiceProvider.GetRequiredService<IPlatformRepository>();
        var feesRepo = scope.ServiceProvider.GetRequiredService<IFeesRepository>();
        var gateway = scope.ServiceProvider.GetRequiredService<IPaymentGateway>();

        if (gateway is RazorpayPaymentGateway razorpay && razorpay.IsLiveConfigured)
        {
            tenantCtx.SetPlatformMode();
            var staleOrders = await platformRepo.ListPendingPaymentsForReconcileAsync(20, ct);
            foreach (var item in staleOrders)
            {
                try
                {
                    var verified = await gateway.QueryPaymentStatusAsync(item.GatewayOrderId, ct);
                    if (verified.IsVerified && string.Equals(verified.Status, "Paid", StringComparison.OrdinalIgnoreCase))
                    {
                        tenantCtx.SetTenant(item.TenantId);
                        var rawPayload = JsonSerializer.Serialize(new
                        {
                            source = "PaymentReconciliationWorker",
                            orderId = item.GatewayOrderId,
                            txnId = verified.GatewayTransactionId,
                            amount = verified.Amount
                        });
                        await feesRepo.ProcessWebhookAsync(
                            gateway.ProviderName,
                            $"POLL:{item.GatewayOrderId}",
                            rawPayload,
                            signatureValid: true,
                            item.GatewayOrderId,
                            verified.GatewayTransactionId,
                            "Captured",
                            _workerId,
                            Guid.NewGuid(),
                            ct);
                    }
                }
                catch (Exception ex)
                {
                    _logger.LogWarning(ex, "Active payment poll failed for OrderId={OrderId} TenantId={TenantId}", item.GatewayOrderId, item.TenantId);
                }
            }
        }

        tenantCtx.SetPlatformMode();
        var (lockedByOther, affected) = await platformRepo.RunScheduledMaintenanceAsync("ExpireAbandonedPayments", _workerId, ct);
        if (lockedByOther)
            _logger.LogDebug("PaymentReconciliationWorker skipped expire step: lock held by another API instance.");
        else if (affected > 0)
            _logger.LogInformation("PaymentReconciliationWorker expired {Affected} abandoned payment(s).", affected);
    }
}
