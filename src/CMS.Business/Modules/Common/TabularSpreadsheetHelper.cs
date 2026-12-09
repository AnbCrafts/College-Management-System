using System.Globalization;
using System.IO.Compression;
using System.Security;
using System.Security.Cryptography;
using System.Text;
using System.Xml;
using System.Xml.Linq;
using CMS.Business.Abstractions;
using CMS.Models.Core;

namespace CMS.Business.Modules.Common;

/// <summary>
/// Shared zero-dependency CSV and OpenXML (.xlsx) parser/generator used for bulk uploads across
/// Students, Faculty, Subject Allocations, and Academic Masters.
/// Enforces 5 MB cap, extension allow-list, ZIP magic bytes, zip-bomb bounds, DTD-prohibited XML,
/// 2000-row cap, and Excel formula-injection protection on CSV exports.
/// </summary>
public static class TabularSpreadsheetHelper
{
    public const long MaxSheetBytes = 5L * 1024L * 1024L;
    private const long MaxUncompressedXlsxBytes = 20L * 1024L * 1024L;
    private const int MaxXlsxEntries = 64;
    private const int MaxImportRows = 2000;

    public sealed record ParsedSheetRow(int RowNumber, Dictionary<string, string> Values)
    {
        public string Get(string key) => Values.TryGetValue(NormalizeHeader(key), out var v) ? v.Trim() : string.Empty;

        public Dictionary<string, string> ToColumnMap(string[] displayColumns)
        {
            var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (var col in displayColumns)
                map[col] = Get(col);
            return map;
        }
    }

    public static async Task<List<ParsedSheetRow>> ParseAsync(
        string fileName,
        Stream stream,
        string[] requiredNormalizedHeaders,
        CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(fileName))
            throw DomainException.Validation("Spreadsheet file name is required.", "FILE_NAME_REQUIRED");

        var ext = Path.GetExtension(fileName.Trim()).ToLowerInvariant();
        if (ext is not (".csv" or ".xlsx"))
            throw DomainException.Validation("Only .csv or .xlsx spreadsheets are permitted.", "FILE_TYPE_NOT_ALLOWED");

        using var ms = new MemoryStream();
        await stream.CopyToAsync(ms, ct);
        if (ms.Length == 0)
            throw DomainException.Validation("Uploaded spreadsheet cannot be empty.", "FILE_EMPTY");
        if (ms.Length > MaxSheetBytes)
            throw DomainException.Validation("Uploaded spreadsheet exceeds the 5 MB limit.", "FILE_TOO_LARGE");

        ms.Position = 0;
        var table = ext == ".csv" ? ParseCsv(ms) : ParseXlsx(ms);
        if (table.Count < 2)
            throw DomainException.Validation("Spreadsheet must contain a header row and at least one data row.", "SHEET_EMPTY");

        var headers = table[0].Select(NormalizeHeader).ToList();
        foreach (var req in requiredNormalizedHeaders)
        {
            var norm = NormalizeHeader(req);
            if (!headers.Contains(norm))
                throw DomainException.Validation($"Missing required column '{req}' in uploaded sheet headers.", "INVALID_SHEET_HEADERS");
        }

        var rows = new List<ParsedSheetRow>();
        for (var r = 1; r < table.Count; r++)
        {
            var rawRow = table[r];
            if (rawRow.All(string.IsNullOrWhiteSpace))
                continue;

            if (rows.Count >= MaxImportRows)
                throw DomainException.Validation($"Maximum {MaxImportRows} data rows allowed per upload.", "ROW_LIMIT_EXCEEDED");

            var dict = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (var c = 0; c < headers.Count && c < rawRow.Count; c++)
            {
                if (!string.IsNullOrEmpty(headers[c]))
                    dict[headers[c]] = rawRow[c].Trim();
            }
            rows.Add(new ParsedSheetRow(r + 1, dict));
        }

        if (rows.Count == 0)
            throw DomainException.Validation("No non-empty data rows found in sheet.", "SHEET_NO_DATA");

        return rows;
    }

    public static byte[] BuildSampleCsv(string[] columns, IReadOnlyList<string[]> sampleRows)
    {
        var sb = new StringBuilder();
        sb.AppendLine(string.Join(",", columns.Select(CsvEscape)));
        foreach (var row in sampleRows)
            sb.AppendLine(string.Join(",", row.Select(CsvEscape)));
        return new UTF8Encoding(encoderShouldEmitUTF8Identifier: true).GetBytes(sb.ToString());
    }

    public static byte[] BuildSampleXlsx(
        string dataSheetName,
        string[] columns,
        IReadOnlyList<string[]> sampleRows,
        IReadOnlyList<string[]> guideRows)
    {
        List<string[]> sheet1 = [columns, .. sampleRows];
        var safeSheetName = SecurityElement.Escape(
            string.IsNullOrWhiteSpace(dataSheetName) ? "Data" : dataSheetName[..Math.Min(31, dataSheetName.Length)]);

        using var ms = new MemoryStream();
        using (var zip = new ZipArchive(ms, ZipArchiveMode.Create, leaveOpen: true))
        {
            WriteZipEntry(zip, "[Content_Types].xml",
                """
                <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
                <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
                  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
                  <Default Extension="xml" ContentType="application/xml"/>
                  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
                  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
                  <Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
                </Types>
                """);

            WriteZipEntry(zip, "_rels/.rels",
                """
                <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
                <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
                  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
                </Relationships>
                """);

            WriteZipEntry(zip, "xl/workbook.xml",
                $"""
                <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
                <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
                  <sheets>
                    <sheet name="{safeSheetName}" sheetId="1" r:id="rId1"/>
                    <sheet name="FormatGuide" sheetId="2" r:id="rId2"/>
                  </sheets>
                </workbook>
                """);

            WriteZipEntry(zip, "xl/_rels/workbook.xml.rels",
                """
                <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
                <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
                  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
                  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>
                </Relationships>
                """);

            WriteZipEntry(zip, "xl/worksheets/sheet1.xml", BuildWorksheetXml(sheet1));
            WriteZipEntry(zip, "xl/worksheets/sheet2.xml", BuildWorksheetXml(guideRows));
        }

        return ms.ToArray();
    }

    public static byte[] BuildFailedRowsCsv(string[] columns, IEnumerable<EntityBulkRowError> failedRows)
    {
        var sb = new StringBuilder();
        var header = new List<string> { "RowNumber", "ErrorReason" };
        header.AddRange(columns);
        sb.AppendLine(string.Join(",", header.Select(CsvEscape)));

        foreach (var err in failedRows)
        {
            var vals = new List<string> { err.RowNumber.ToString(CultureInfo.InvariantCulture), err.ErrorReason };
            foreach (var col in columns)
                vals.Add(err.Values.TryGetValue(col, out var v) ? v : string.Empty);
            sb.AppendLine(string.Join(",", vals.Select(CsvEscape)));
        }

        return new UTF8Encoding(encoderShouldEmitUTF8Identifier: true).GetBytes(sb.ToString());
    }

    public static async Task<List<ParsedSheetRow>> ScanAndParseAsync(
        IMalwareScanner? scanner,
        string fileName,
        Stream stream,
        string[] requiredNormalizedHeaders,
        CancellationToken ct = default)
    {
        using var buffered = new MemoryStream();
        await stream.CopyToAsync(buffered, ct);
        buffered.Position = 0;

        if (scanner != null)
        {
            var scan = await scanner.ScanAsync(buffered, fileName, ct);
            if (!scan.IsClean)
                throw new DomainException(422, "FILE_MALWARE_DETECTED", $"Uploaded sheet failed security scan ({scan.ThreatName ?? "Suspicious content"}).");
            buffered.Position = 0;
        }

        return await ParseAsync(fileName, buffered, requiredNormalizedHeaders, ct);
    }

    public static void ValidatePasswordStrength(string password)
    {
        if (password.Length < 8 || !password.Any(char.IsUpper) || !password.Any(char.IsLower) || !password.Any(char.IsDigit))
            throw DomainException.Validation("Temporary password must be >= 8 characters and include uppercase, lowercase, and numeric characters.", "WEAK_PASSWORD");
    }

    public static string GenerateTempPassword()
    {
        const string upper = "ABCDEFGHJKLMNPQRSTUVWXYZ";
        const string lower = "abcdefghijkmnopqrstuvwxyz";
        const string digits = "23456789";
        const string symbols = "@#$!";
        var all = upper + lower + digits + symbols;
        var chars = new char[10];
        chars[0] = upper[RandomNumberGenerator.GetInt32(upper.Length)];
        chars[1] = lower[RandomNumberGenerator.GetInt32(lower.Length)];
        chars[2] = digits[RandomNumberGenerator.GetInt32(digits.Length)];
        chars[3] = symbols[RandomNumberGenerator.GetInt32(symbols.Length)];
        for (var i = 4; i < chars.Length; i++)
            chars[i] = all[RandomNumberGenerator.GetInt32(all.Length)];
        for (var i = chars.Length - 1; i > 0; i--)
        {
            var j = RandomNumberGenerator.GetInt32(i + 1);
            (chars[i], chars[j]) = (chars[j], chars[i]);
        }
        return new string(chars);
    }

    public static bool TryParseDate(string raw, out DateTime dt)
    {
        dt = default;
        if (string.IsNullOrWhiteSpace(raw)) return false;

        if (double.TryParse(raw.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out var oa) && oa is > 10000 and < 90000)
        {
            dt = DateTime.FromOADate(oa).Date;
            return true;
        }

        string[] formats = ["yyyy-MM-dd", "dd-MM-yyyy", "dd/MM/yyyy", "MM/dd/yyyy", "yyyy/MM/dd", "dd-MMM-yyyy"];
        return DateTime.TryParseExact(raw.Trim(), formats, CultureInfo.InvariantCulture, DateTimeStyles.None, out dt)
            || DateTime.TryParse(raw.Trim(), CultureInfo.InvariantCulture, DateTimeStyles.None, out dt);
    }

    public static bool TryParseBool(string raw, out bool val, bool defaultValue = false)
    {
        if (string.IsNullOrWhiteSpace(raw))
        {
            val = defaultValue;
            return true;
        }
        var norm = raw.Trim().ToLowerInvariant();
        if (norm is "true" or "yes" or "y" or "1")
        {
            val = true;
            return true;
        }
        if (norm is "false" or "no" or "n" or "0")
        {
            val = false;
            return true;
        }
        val = defaultValue;
        return false;
    }

    public static string NormalizeHeader(string raw)
    {
        var cleaned = new StringBuilder(raw.Length);
        foreach (var ch in raw)
        {
            if (char.IsLetterOrDigit(ch))
                cleaned.Append(char.ToLowerInvariant(ch));
        }
        return cleaned.ToString();
    }

    public static string CsvEscape(string? val) => BulkCsvExportHelper.Escape(val);

    private static List<List<string>> ParseCsv(MemoryStream ms)
    {
        var bytes = ms.ToArray();
        if (bytes.Contains((byte)0))
            throw DomainException.Validation("CSV upload appears to contain binary data.", "INVALID_CSV");

        var text = Encoding.UTF8.GetString(bytes).TrimStart('\uFEFF');
        var rows = new List<List<string>>();
        var currentRow = new List<string>();
        var field = new StringBuilder();
        var inQuotes = false;

        for (var i = 0; i < text.Length; i++)
        {
            var ch = text[i];
            if (inQuotes)
            {
                if (ch == '"')
                {
                    if (i + 1 < text.Length && text[i + 1] == '"')
                    {
                        field.Append('"');
                        i++;
                    }
                    else
                    {
                        inQuotes = false;
                    }
                }
                else
                {
                    field.Append(ch);
                }
            }
            else if (ch == '"')
            {
                inQuotes = true;
            }
            else if (ch == ',')
            {
                currentRow.Add(field.ToString());
                field.Clear();
            }
            else if (ch is '\r' or '\n')
            {
                if (ch == '\r' && i + 1 < text.Length && text[i + 1] == '\n')
                    i++;
                currentRow.Add(field.ToString());
                field.Clear();
                rows.Add(currentRow);
                currentRow = [];
            }
            else
            {
                field.Append(ch);
            }
        }

        if (field.Length > 0 || currentRow.Count > 0)
        {
            currentRow.Add(field.ToString());
            rows.Add(currentRow);
        }

        return rows;
    }

    private static List<List<string>> ParseXlsx(MemoryStream ms)
    {
        Span<byte> sig = stackalloc byte[4];
        if (ms.Read(sig) < 4 || sig[0] != 0x50 || sig[1] != 0x4B || sig[2] != 0x03 || sig[3] != 0x04)
            throw DomainException.Validation("Uploaded .xlsx file has an invalid Excel/OpenXML signature.", "FILE_SIGNATURE_INVALID");
        ms.Position = 0;

        using var zip = new ZipArchive(ms, ZipArchiveMode.Read, leaveOpen: true);
        if (zip.Entries.Count > MaxXlsxEntries)
            throw DomainException.Validation("Spreadsheet package contains too many entries.", "INVALID_XLSX");

        var totalUncompressed = zip.Entries.Sum(e => e.Length);
        if (totalUncompressed > MaxUncompressedXlsxBytes)
            throw DomainException.Validation("Spreadsheet uncompressed content exceeds safety limits.", "FILE_TOO_LARGE");

        var sharedStrings = new List<string>();
        var ssEntry = zip.GetEntry("xl/sharedStrings.xml");
        if (ssEntry != null)
        {
            using var s = ssEntry.Open();
            var ssDoc = LoadXmlSafe(s);
            XNamespace ns = ssDoc.Root?.Name.Namespace ?? XNamespace.None;
            foreach (var si in ssDoc.Descendants(ns + "si"))
                sharedStrings.Add(string.Concat(si.Descendants(ns + "t").Select(t => t.Value)));
        }

        var sheetEntry = zip.GetEntry("xl/worksheets/sheet1.xml")
            ?? zip.Entries.FirstOrDefault(e => e.FullName.StartsWith("xl/worksheets/sheet", StringComparison.OrdinalIgnoreCase) && e.FullName.EndsWith(".xml", StringComparison.OrdinalIgnoreCase))
            ?? throw DomainException.Validation("No worksheet found inside .xlsx workbook.", "INVALID_XLSX");

        using var wsStream = sheetEntry.Open();
        var wsDoc = LoadXmlSafe(wsStream);
        XNamespace wsNs = wsDoc.Root?.Name.Namespace ?? XNamespace.None;

        var rows = new List<List<string>>();
        foreach (var rowEl in wsDoc.Descendants(wsNs + "row"))
        {
            var dict = new SortedDictionary<int, string>();
            var maxCol = -1;
            var sequentialCol = 0;
            foreach (var cell in rowEl.Elements(wsNs + "c"))
            {
                var cellRef = cell.Attribute("r")?.Value;
                var colIdx = string.IsNullOrWhiteSpace(cellRef) ? sequentialCol : ParseColumnIndex(cellRef);
                sequentialCol = colIdx + 1;
                if (colIdx > maxCol) maxCol = colIdx;

                var type = cell.Attribute("t")?.Value;
                string val;
                if (type == "s" && int.TryParse(cell.Element(wsNs + "v")?.Value, out var sIdx) && sIdx >= 0 && sIdx < sharedStrings.Count)
                    val = sharedStrings[sIdx];
                else if (type == "inlineStr")
                    val = string.Concat(cell.Descendants(wsNs + "t").Select(t => t.Value));
                else
                    val = cell.Element(wsNs + "v")?.Value ?? string.Empty;

                dict[colIdx] = val;
            }

            if (maxCol < 0) continue;
            var rowList = Enumerable.Repeat(string.Empty, maxCol + 1).ToList();
            foreach (var kv in dict)
                rowList[kv.Key] = kv.Value;
            rows.Add(rowList);
        }

        return rows;
    }

    private static XDocument LoadXmlSafe(Stream s)
    {
        var settings = new XmlReaderSettings { DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null };
        using var reader = XmlReader.Create(s, settings);
        return XDocument.Load(reader);
    }

    private static int ParseColumnIndex(string cellRef)
    {
        var col = 0;
        foreach (var ch in cellRef)
        {
            if (char.IsLetter(ch))
                col = col * 26 + (char.ToUpperInvariant(ch) - 'A' + 1);
            else
                break;
        }
        return Math.Max(0, col - 1);
    }

    private static void WriteZipEntry(ZipArchive zip, string path, string xml)
    {
        var entry = zip.CreateEntry(path, CompressionLevel.Optimal);
        using var sw = new StreamWriter(entry.Open(), new UTF8Encoding(false));
        sw.Write(xml.TrimStart());
    }

    private static string BuildWorksheetXml(IReadOnlyList<string[]> rows)
    {
        var sb = new StringBuilder();
        sb.Append("""<?xml version="1.0" encoding="UTF-8" standalone="yes"?>""");
        sb.Append("""<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>""");
        for (var r = 0; r < rows.Count; r++)
        {
            var rowNum = r + 1;
            sb.Append($"<row r=\"{rowNum}\">");
            for (var c = 0; c < rows[r].Length; c++)
            {
                var colRef = ColumnIndexToName(c) + rowNum;
                var val = SecurityElement.Escape(rows[r][c] ?? string.Empty);
                sb.Append($"<c r=\"{colRef}\" t=\"inlineStr\"><is><t>{val}</t></is></c>");
            }
            sb.Append("</row>");
        }
        sb.Append("</sheetData></worksheet>");
        return sb.ToString();
    }

    private static string ColumnIndexToName(int index)
    {
        var dividend = index + 1;
        var name = string.Empty;
        while (dividend > 0)
        {
            var modulo = (dividend - 1) % 26;
            name = Convert.ToChar(65 + modulo) + name;
            dividend = (dividend - modulo) / 26;
        }
        return name;
    }

    /// <summary>
    /// Collects all items from a paginated lookup endpoint/repository (bounded to 25 pages of 100 rows = 2,500 items).
    /// </summary>
    public static async Task<List<T>> LoadAllPagesAsync<T>(
        Func<int, Task<PagedResult<T>>> fetchPage,
        int maxPages = 25,
        CancellationToken ct = default)
    {
        var all = new List<T>();
        for (var p = 1; p <= maxPages; p++)
        {
            ct.ThrowIfCancellationRequested();
            var page = await fetchPage(p);
            all.AddRange(page.Items);
            if (page.Items.Count < 100)
                break;
        }
        return all;
    }
}
