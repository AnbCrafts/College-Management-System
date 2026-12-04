using System.Text;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Files;
using CMS.Business.Security;
using CMS.Models.Core;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace CMS.Tests.Unit.Modules;

public sealed class FileStorageSecurityTests : IDisposable
{
    private readonly string _tempRoot = Path.Combine(Path.GetTempPath(), $"cms_file_test_{Guid.NewGuid():N}");

    public void Dispose()
    {
        if (Directory.Exists(_tempRoot))
            Directory.Delete(_tempRoot, recursive: true);
    }

    private FileStorageService CreateSut(ITenantContext tenantContext)
    {
        var cfg = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?> { ["Storage:RootPath"] = _tempRoot })
            .Build();
        return new FileStorageService(
            new LocalTenantFileStorage(cfg),
            new BasicSignatureMalwareScanner(),
            tenantContext,
            cfg);
    }

    [Fact]
    public async Task Upload_ValidPdf_PersistsInTenantDirectoryAndDownloadsSafely()
    {
        var tenant = new TenantContext();
        tenant.SetTenant(3, "gamma", maxStorageMb: 10);
        var sut = CreateSut(tenant);
        var pdfBytes = Encoding.ASCII.GetBytes("%PDF-1.7\n1 0 obj\n<<>>\nendobj\n");

        await using var ms = new MemoryStream(pdfBytes);
        var res = await sut.UploadAsync(3, "admission", "marksheet.pdf", ms, TestContext.Current.CancellationToken);

        Assert.StartsWith("t-3/admission/", res.StorageKey);
        Assert.Equal("application/pdf", res.ContentType);
        Assert.Equal(pdfBytes.Length, res.SizeBytes);
        Assert.Equal(64, res.Sha256Hex.Length);

        var downloaded = await sut.DownloadAsync(3, res.StorageKey, TestContext.Current.CancellationToken);
        await using (downloaded.Stream)
        {
            using var copy = new MemoryStream();
            await downloaded.Stream.CopyToAsync(copy, TestContext.Current.CancellationToken);
            Assert.Equal(pdfBytes, copy.ToArray());
        }
    }

    [Fact]
    public async Task Upload_SpoofedPdfSignature_Throws400()
    {
        var tenant = new TenantContext();
        tenant.SetTenant(3, "gamma", maxStorageMb: 10);
        var sut = CreateSut(tenant);

        await using var ms = new MemoryStream(Encoding.UTF8.GetBytes("<html><body>not a pdf</body></html>"));
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.UploadAsync(3, "admission", "fake.pdf", ms, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("FILE_SIGNATURE_MISMATCH", ex.Code);
    }

    [Fact]
    public async Task Upload_PolyglotWithEicarSignature_Throws422AndDoesNotSave()
    {
        var tenant = new TenantContext();
        tenant.SetTenant(4, "delta", maxStorageMb: 10);
        var sut = CreateSut(tenant);
        var polyglot = Encoding.ASCII.GetBytes(@"%PDF-1.4\nX5O!P%@AP[4\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*");

        await using var ms = new MemoryStream(polyglot);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.UploadAsync(4, "notice", "evil.pdf", ms, TestContext.Current.CancellationToken));

        Assert.Equal(422, ex.StatusCode);
        Assert.Equal("FILE_MALWARE_DETECTED", ex.Code);
        Assert.False(Directory.Exists(Path.Combine(_tempRoot, "t-4", "notice")) &&
                     Directory.EnumerateFiles(Path.Combine(_tempRoot, "t-4", "notice")).Any());
    }

    [Fact]
    public async Task Download_CrossTenantOrTraversal_ThrowsForbiddenOrValidation()
    {
        var tenant = new TenantContext();
        tenant.SetTenant(1, "alpha", maxStorageMb: 10);
        var sut = CreateSut(tenant);
        var pdfBytes = Encoding.ASCII.GetBytes("%PDF-1.7\nSafeContent\n");

        await using var ms = new MemoryStream(pdfBytes);
        var uploaded = await sut.UploadAsync(1, "logos", "crest.pdf", ms, TestContext.Current.CancellationToken);

        var crossTenantEx = await Assert.ThrowsAsync<DomainException>(() =>
            sut.DownloadAsync(2, uploaded.StorageKey, TestContext.Current.CancellationToken));
        Assert.Equal(403, crossTenantEx.StatusCode);
        Assert.Equal("TENANT_FILE_ACCESS_DENIED", crossTenantEx.Code);

        var traversalEx = await Assert.ThrowsAsync<DomainException>(() =>
            sut.DownloadAsync(2, "t-2/../t-1/logos/crest.pdf", TestContext.Current.CancellationToken));
        Assert.Equal(400, traversalEx.StatusCode);
        Assert.Equal("INVALID_STORAGE_KEY", traversalEx.Code);
    }

    [Fact]
    public async Task Upload_ExceedingPlanMaxStorageMb_Throws403QuotaExceeded()
    {
        var tenant = new TenantContext();
        tenant.SetTenant(9, "quota", maxStorageMb: 1);
        var sut = CreateSut(tenant);

        // Pre-populate 1 MB in tenant directory
        var existingDir = Path.Combine(_tempRoot, "t-9", "existing");
        Directory.CreateDirectory(existingDir);
        await File.WriteAllBytesAsync(Path.Combine(existingDir, "used.bin"), new byte[1024 * 1024], TestContext.Current.CancellationToken);

        var nextPdf = Encoding.ASCII.GetBytes("%PDF-1.7\nExtraBytes\n");
        await using var ms = new MemoryStream(nextPdf);
        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.UploadAsync(9, "admission", "overflow.pdf", ms, TestContext.Current.CancellationToken));

        Assert.Equal(403, ex.StatusCode);
        Assert.Equal("PLAN_STORAGE_QUOTA_EXCEEDED", ex.Code);
    }
}
