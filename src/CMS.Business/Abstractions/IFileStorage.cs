namespace CMS.Business.Abstractions;

public sealed record FileUploadResult(
    string StorageKey,
    string OriginalFileName,
    string ContentType,
    long SizeBytes,
    string Sha256Hex,
    string DownloadUrl);

public sealed record StoredFileContent(
    Stream Stream,
    string ContentType,
    string FileName);

public sealed record MalwareScanResult(
    bool IsClean,
    string ScannerName,
    string? ThreatName = null);

public interface IFileStorage
{
    Task<FileUploadResult> SaveAsync(int tenantId, string category, string originalFileName, string contentType, Stream content, CancellationToken ct = default);
    Task<StoredFileContent?> OpenReadAsync(int tenantId, string storageKey, CancellationToken ct = default);
    Task<bool> DeleteAsync(int tenantId, string storageKey, CancellationToken ct = default);
    long GetTenantUsedBytes(int tenantId);
}

public interface IMalwareScanner
{
    Task<MalwareScanResult> ScanAsync(Stream content, string fileName, CancellationToken ct = default);
}
