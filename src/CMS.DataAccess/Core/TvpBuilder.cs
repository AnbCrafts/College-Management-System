using System.Data;

namespace CMS.DataAccess.Core;

/// <summary>
/// Builds strongly-typed <see cref="DataTable"/> instances matching SQL Server TVP types under schema CMS.
/// </summary>
public static class TvpBuilder
{
    public static DataTable CreateIdList(IEnumerable<int>? ids)
    {
        var table = new DataTable();
        table.Columns.Add("Id", typeof(int));

        if (ids is null)
            return table;

        foreach (var id in ids.Distinct())
            table.Rows.Add(id);

        return table;
    }

    public static DataTable CreateBigIntIdList(IEnumerable<long>? ids)
    {
        var table = new DataTable();
        table.Columns.Add("Id", typeof(long));

        if (ids is null)
            return table;

        foreach (var id in ids.Distinct())
            table.Rows.Add(id);

        return table;
    }

    public static DataTable CreateAttendanceDetails(IEnumerable<(int StudentId, string Status, string? Remarks)> rows)
    {
        var table = new DataTable();
        table.Columns.Add("StudentId", typeof(int));
        table.Columns.Add("Status", typeof(string));
        table.Columns.Add("Remarks", typeof(string));

        foreach (var (studentId, status, remarks) in rows)
            table.Rows.Add(studentId, status, (object?)remarks ?? DBNull.Value);

        return table;
    }

    public static DataTable CreateMarkEntries(IEnumerable<(int StudentId, decimal? InternalMarks, decimal? ExternalMarks, bool IsAbsent, bool IsMalpractice, string? Remarks)> rows)
    {
        var table = new DataTable();
        table.Columns.Add("StudentId", typeof(int));
        table.Columns.Add("InternalMarks", typeof(decimal));
        table.Columns.Add("ExternalMarks", typeof(decimal));
        table.Columns.Add("IsAbsent", typeof(bool));
        table.Columns.Add("IsMalpractice", typeof(bool));
        table.Columns.Add("Remarks", typeof(string));

        foreach (var r in rows)
        {
            table.Rows.Add(
                r.StudentId,
                (object?)r.InternalMarks ?? DBNull.Value,
                (object?)r.ExternalMarks ?? DBNull.Value,
                r.IsAbsent,
                r.IsMalpractice,
                (object?)r.Remarks ?? DBNull.Value);
        }

        return table;
    }
}
