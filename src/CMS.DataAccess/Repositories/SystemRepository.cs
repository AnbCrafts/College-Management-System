using CMS.DataAccess.Core;

namespace CMS.DataAccess.Repositories;

public interface ISystemRepository
{
    Task<(bool IsHealthy, DateTime UtcNow)> PingAsync(CancellationToken ct = default);
}

public sealed class SystemRepository : ISystemRepository
{
    private readonly SqlHelper _sql;

    public SystemRepository(SqlHelper sql) => _sql = sql;

    public async Task<(bool IsHealthy, DateTime UtcNow)> PingAsync(CancellationToken ct = default)
    {
        var isHealthy = false;
        var utcNow = DateTime.UtcNow;

        await _sql.ExecuteReaderAsync(StoredProcedures.SysPing, null, async (reader, token) =>
        {
            if (await reader.ReadAsync(token))
            {
                isHealthy = reader.GetInt32("IsHealthy") == 1;
                utcNow = reader.GetDateTime("UtcNow");
            }
        }, ct);

        return (isHealthy, utcNow);
    }
}
