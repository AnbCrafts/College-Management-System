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

    public static DataTable CreateMarkEntries(IEnumerable<(int StudentId, decimal? MarksObtained, bool IsAbsent, bool IsMalpractice)> rows)
    {
        var table = new DataTable();
        table.Columns.Add("StudentId", typeof(int));
        table.Columns.Add("MarksObtained", typeof(decimal));
        table.Columns.Add("IsAbsent", typeof(bool));
        table.Columns.Add("IsMalpractice", typeof(bool));

        foreach (var r in rows)
        {
            table.Rows.Add(
                r.StudentId,
                (object?)r.MarksObtained ?? DBNull.Value,
                r.IsAbsent,
                r.IsMalpractice);
        }

        return table;
    }
}
