using System.Security.Cryptography;
using System.Text.RegularExpressions;
using CMS.Business.Abstractions;
using CMS.Models.Core;
using Microsoft.Extensions.Configuration;

namespace CMS.Business.Security;

/// <summary>
/// Stores tenant files outside the web root under <c>{RootPath}/t-{tenantId}/{category}/{guid}{ext}</c>,
/// blocking path traversal and cross-tenant reads.
/// </summary>
public sealed class LocalTenantFileStorage : IFileStorage
{
    private static readonly Regex SafeCategoryRegex = new(@"^[a-z0-9][a-z0-9_-]{0,31}$", RegexOptions.Compiled);

    private static readonly Dictionary<string, string> MimeMap = new(StringComparer.OrdinalIgnoreCase)
    {
        [".pdf"] = "application/pdf",
        [".jpg"] = "image/jpeg",
        [".jpeg"] = "image/jpeg",
        [".png"] = "image/png",
        [".webp"] = "image/webp"
    };

    private readonly string _rootPath;

    public LocalTenantFileStorage(IConfiguration configuration)
    {
        var configured = configuration["Storage:RootPath"];
        _rootPath = Path.GetFullPath(string.IsNullOrWhiteSpace(configured)
            ? Path.Combine(AppContext.BaseDirectory, "cms_uploads")
            : configured.Trim());
        Directory.CreateDirectory(_rootPath);
    }

    public async Task<FileUploadResult> SaveAsync(
        int tenantId,
        string category,
        string originalFileName,
        string contentType,
        Stream content,
        CancellationToken ct = default)
    {
        var safeCat = SanitizeCategory(category);
        var ext = Path.GetExtension(originalFileName).ToLowerInvariant();
        if (!MimeMap.ContainsKey(ext))
            throw DomainException.Validation("Unsupported file extension.", "FILE_TYPE_NOT_ALLOWED");

        var tenantDir = GetTenantDirectory(tenantId);
        var targetDir = Path.Combine(tenantDir, safeCat);
        Directory.CreateDirectory(targetDir);

        var fileName = $"{Guid.NewGuid():N}{ext}";
        var physicalPath = Path.GetFullPath(Path.Combine(targetDir, fileName));
        EnsureWithinTenantDirectory(tenantDir, physicalPath);

        if (content.CanSeek)
            content.Position = 0;

        string shaHex;
        long bytesWritten;
        await using (var fs = new FileStream(physicalPath, FileMode.CreateNew, FileAccess.Write, FileShare.None, 81920, useAsync: true))
        {
            using var hasher = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
            var buffer = new byte[81920];
            bytesWritten = 0;
            int read;
            while ((read = await content.ReadAsync(buffer, ct)) > 0)
            {
                hasher.AppendData(buffer.AsSpan(0, read));
                await fs.WriteAsync(buffer.AsMemory(0, read), ct);
                bytesWritten += read;
            }
            shaHex = Convert.ToHexString(hasher.GetHashAndReset()).ToLowerInvariant();
        }

        var storageKey = $"t-{tenantId}/{safeCat}/{fileName}";
        return new FileUploadResult(
            storageKey,
            Path.GetFileName(originalFileName),
            contentType,
            bytesWritten,
            shaHex,
            $"/api/v1/files/{storageKey}");
    }

    public Task<StoredFileContent?> OpenReadAsync(int tenantId, string storageKey, CancellationToken ct = default)
    {
        var physicalPath = ResolveTenantPhysicalPath(tenantId, storageKey);
        if (!File.Exists(physicalPath))
            return Task.FromResult<StoredFileContent?>(null);

        var ext = Path.GetExtension(physicalPath);
        var contentType = MimeMap.GetValueOrDefault(ext, "application/octet-stream");
        Stream stream = new FileStream(physicalPath, FileMode.Open, FileAccess.Read, FileShare.Read, 81920, useAsync: true);
        return Task.FromResult<StoredFileContent?>(new StoredFileContent(stream, contentType, Path.GetFileName(physicalPath)));
    }

    public Task<bool> DeleteAsync(int tenantId, string storageKey, CancellationToken ct = default)
    {
        var physicalPath = ResolveTenantPhysicalPath(tenantId, storageKey);
        if (!File.Exists(physicalPath))
            return Task.FromResult(false);

        File.Delete(physicalPath);
        return Task.FromResult(true);
    }

    public long GetTenantUsedBytes(int tenantId)
    {
        var tenantDir = GetTenantDirectory(tenantId);
        if (!Directory.Exists(tenantDir))
            return 0;

        return Directory.EnumerateFiles(tenantDir, "*", SearchOption.AllDirectories)
            .Sum(f => new FileInfo(f).Length);
    }

    private string GetTenantDirectory(int tenantId) =>
        Path.GetFullPath(Path.Combine(_rootPath, $"t-{Math.Max(0, tenantId)}"));

    private string ResolveTenantPhysicalPath(int tenantId, string storageKey)
    {
        if (string.IsNullOrWhiteSpace(storageKey) || storageKey.Contains("..", StringComparison.Ordinal))
            throw DomainException.Validation("Invalid file storage key.", "INVALID_STORAGE_KEY");

        var normalized = storageKey.Replace('\\', '/').TrimStart('/');
        var expectedPrefix = $"t-{Math.Max(0, tenantId)}/";
        if (!normalized.StartsWith(expectedPrefix, StringComparison.OrdinalIgnoreCase))
            throw DomainException.Forbidden("Access denied to file outside tenant scope.", "TENANT_FILE_ACCESS_DENIED");

        var relative = normalized[expectedPrefix.Length..];
        if (string.IsNullOrWhiteSpace(relative) || Path.IsPathRooted(relative))
            throw DomainException.Validation("Invalid file storage key.", "INVALID_STORAGE_KEY");

        var tenantDir = GetTenantDirectory(tenantId);
        var physicalPath = Path.GetFullPath(Path.Combine(tenantDir, relative.Replace('/', Path.DirectorySeparatorChar)));
        EnsureWithinTenantDirectory(tenantDir, physicalPath);
        return physicalPath;
    }

    private static void EnsureWithinTenantDirectory(string tenantDir, string physicalPath)
    {
        var baseWithSep = tenantDir.EndsWith(Path.DirectorySeparatorChar)
            ? tenantDir
            : tenantDir + Path.DirectorySeparatorChar;
        if (!physicalPath.StartsWith(baseWithSep, StringComparison.OrdinalIgnoreCase))
            throw DomainException.Forbidden("Path traversal attempt rejected.", "TENANT_FILE_ACCESS_DENIED");
    }

    private static string SanitizeCategory(string? category)
    {
        var clean = (category ?? "general").Trim().ToLowerInvariant();
        return SafeCategoryRegex.IsMatch(clean) ? clean : "general";
    }
}
