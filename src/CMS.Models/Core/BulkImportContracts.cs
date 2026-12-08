using System.Globalization;
using System.Text;

namespace CMS.Models.Core;

public sealed class EntityBulkRowError
{
    public int RowNumber { get; set; }
    public string Identifier { get; set; } = string.Empty;
    public string Summary { get; set; } = string.Empty;
    public string ErrorReason { get; set; } = string.Empty;
    public Dictionary<string, string> Values { get; set; } = new(StringComparer.OrdinalIgnoreCase);
}

public sealed class EntityBulkCreatedItem
{
    public int RecordId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? Detail { get; set; }
    public string? PortalUserName { get; set; }
    public string? TempPassword { get; set; }
}

public sealed class EntityBulkImportResult
{
    public string Entity { get; set; } = string.Empty;
    public string FileName { get; set; } = string.Empty;
    public int TotalRows { get; set; }
    public int AddedCount { get; set; }
    public int SkippedCount { get; set; }
    public List<EntityBulkCreatedItem> AddedItems { get; set; } = [];
    public List<EntityBulkRowError> FailedRows { get; set; } = [];
}

public static class BulkCsvExportHelper
{
    public static string Escape(string? val)
    {
        var s = val ?? string.Empty;
        if (s.Length > 0 && s[0] is '=' or '+' or '-' or '@' or '\t' or '\r')
            s = "'" + s;
        return s.Contains(',') || s.Contains('"') || s.Contains('\n') || s.Contains('\r')
            ? $"\"{s.Replace("\"", "\"\"")}\""
            : s;
    }

    public static byte[] BuildFailedRowsCsv(IEnumerable<EntityBulkRowError> failedRows)
    {
        var list = failedRows.ToList();
        var columns = list.FirstOrDefault()?.Values.Keys.ToList() ?? [];
        var sb = new StringBuilder();
        var header = new List<string> { "RowNumber", "Identifier", "ErrorReason" };
        header.AddRange(columns);
        sb.AppendLine(string.Join(",", header.Select(Escape)));

        foreach (var err in list)
        {
            var row = new List<string>
            {
                err.RowNumber.ToString(CultureInfo.InvariantCulture),
                err.Identifier,
                err.ErrorReason
            };
            foreach (var col in columns)
                row.Add(err.Values.TryGetValue(col, out var v) ? v : string.Empty);
            sb.AppendLine(string.Join(",", row.Select(Escape)));
        }

        return new UTF8Encoding(encoderShouldEmitUTF8Identifier: true).GetBytes(sb.ToString());
    }
}
