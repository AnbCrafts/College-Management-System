using System.Collections.Concurrent;
using CMS.Models.Core;

namespace CMS.Web.Services;

/// <summary>
/// Ephemeral 15-minute server-side store for bulk import summaries so large added/error
/// reports and downloadable failed-row CSVs do not overflow cookie TempData size limits.
/// </summary>
public static class BulkImportTempStore
{
    private static readonly ConcurrentDictionary<string, (EntityBulkImportResult Result, DateTime ExpiresUtc)> Store = new();

    public static string Put(EntityBulkImportResult result)
    {
        var now = DateTime.UtcNow;
        foreach (var kv in Store)
        {
            if (kv.Value.ExpiresUtc < now)
                Store.TryRemove(kv.Key, out _);
        }

        var token = Guid.NewGuid().ToString("N");
        Store[token] = (result, now.AddMinutes(15));
        return token;
    }

    public static EntityBulkImportResult? TryGet(string? token) =>
        !string.IsNullOrWhiteSpace(token) && Store.TryGetValue(token, out var entry) && entry.ExpiresUtc >= DateTime.UtcNow
            ? entry.Result
            : null;

    public static byte[]? BuildFailedCsvBytes(string? token)
    {
        var res = TryGet(token);
        if (res is null || res.FailedRows.Count == 0)
            return null;
        return BulkCsvExportHelper.BuildFailedRowsCsv(res.FailedRows);
    }
}
