using CMS.Business.Abstractions;
using CMS.Business.Security;
using CMS.Models.Core;
using Microsoft.Extensions.Configuration;

namespace CMS.Business.Modules.Files;

public interface IFileStorageService
{
    Task<FileUploadResult> UploadAsync(int tenantId, string category, string fileName, Stream content, CancellationToken ct = default);
    Task<StoredFileContent> DownloadAsync(int tenantId, string storageKey, CancellationToken ct = default);
    Task DeleteAsync(int tenantId, string storageKey, CancellationToken ct = default);
}

public sealed class FileStorageService : IFileStorageService
{
    private readonly IFileStorage _storage;
    private readonly IMalwareScanner _scanner;
    private readonly ITenantContext _tenant;
    private readonly long _maxFileBytes;

    public FileStorageService(
        IFileStorage storage,
        IMalwareScanner scanner,
        ITenantContext tenant,
        IConfiguration? configuration = null)
    {
        _storage = storage;
        _scanner = scanner;
        _tenant = tenant;
        _maxFileBytes = long.TryParse(configuration?["Storage:MaxFileSizeBytes"], out var max) && max > 0
            ? max
            : 10L * 1024L * 1024L;
    }

    public async Task<FileUploadResult> UploadAsync(
        int tenantId,
        string category,
        string fileName,
        Stream content,
        CancellationToken ct = default)
    {
        var (_, contentType) = FileSignatureValidator.Validate(fileName, content, _maxFileBytes);

        // Buffer non-seekable streams before scanning & persistence.
        Stream buffered = content;
        MemoryStream? temp = null;
        if (!content.CanSeek)
        {
            temp = new MemoryStream();
            await content.CopyToAsync(temp, ct);
            temp.Position = 0;
            FileSignatureValidator.Validate(fileName, temp, _maxFileBytes);
            buffered = temp;
        }

        try
        {
            if (tenantId > 0 && _tenant.MaxStorageMb > 0)
            {
                var used = _storage.GetTenantUsedBytes(tenantId);
                var quotaBytes = (long)_tenant.MaxStorageMb * 1024L * 1024L;
                if (used + buffered.Length > quotaBytes)
                {
                    throw DomainException.Forbidden(
                        $"Storage quota ({_tenant.MaxStorageMb} MB) exceeded for this college plan.",
                        "PLAN_STORAGE_QUOTA_EXCEEDED");
                }
            }

            var scan = await _scanner.ScanAsync(buffered, fileName, ct);
            if (!scan.IsClean)
            {
                throw new DomainException(
                    422,
                    "FILE_MALWARE_DETECTED",
                    $"Uploaded file failed security scan ({scan.ThreatName ?? "Suspicious payload"}).");
            }

            return await _storage.SaveAsync(tenantId, category, fileName, contentType, buffered, ct);
        }
        finally
        {
            if (temp is not null)
                await temp.DisposeAsync();
        }
    }

    public async Task<StoredFileContent> DownloadAsync(int tenantId, string storageKey, CancellationToken ct = default) =>
        await _storage.OpenReadAsync(tenantId, storageKey, ct)
        ?? throw DomainException.NotFound("Requested file was not found.", "FILE_NOT_FOUND");

    public async Task DeleteAsync(int tenantId, string storageKey, CancellationToken ct = default)
    {
        var deleted = await _storage.DeleteAsync(tenantId, storageKey, ct);
        if (!deleted)
            throw DomainException.NotFound("Requested file was not found.", "FILE_NOT_FOUND");
    }
}
