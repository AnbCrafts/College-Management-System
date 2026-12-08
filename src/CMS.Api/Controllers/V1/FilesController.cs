using CMS.Api.Extensions;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Files;
using CMS.Models.Core;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1/files")]
public sealed class FilesController : CmsApiControllerBase
{
    private readonly IFileStorageService _files;
    private readonly ITenantContext _tenant;

    public FilesController(IFileStorageService files, ITenantContext tenant)
    {
        _files = files;
        _tenant = tenant;
    }

    [HttpPost("upload")]
    [Authorize]
    [RequestSizeLimit(12_582_912)]
    public async Task<ActionResult<ApiResponse<FileUploadResult>>> Upload(
        IFormFile file,
        [FromQuery] string category = "general",
        CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            if (file is null || file.Length <= 0)
                throw DomainException.Validation("A non-empty file is required.", "FILE_EMPTY");

            var tenantId = User.IsPlatformAdmin() || _tenant.IsPlatformContext ? 0 : _tenant.TenantId;
            if (!User.IsPlatformAdmin() && !_tenant.IsPlatformContext && tenantId <= 0)
                throw DomainException.Forbidden("Valid tenant scope is required for file upload.", "TENANT_REQUIRED");

            await using var stream = file.OpenReadStream();
            var result = await _files.UploadAsync(tenantId, category, file.FileName, stream, ct);
            return Created(result.DownloadUrl, ApiResponse<FileUploadResult>.Ok(result, "File uploaded and scanned.", HttpContext.GetTraceId()));
        });

    [HttpPost("public-upload")]
    [AllowAnonymous]
    [EnableRateLimiting("public-submit")]
    [RequestSizeLimit(5_242_880)]
    public async Task<ActionResult<ApiResponse<FileUploadResult>>> PublicUpload(
        IFormFile file,
        [FromQuery] string category = "admission",
        CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            if (file is null || file.Length <= 0)
                throw DomainException.Validation("A non-empty file is required.", "FILE_EMPTY");

            var normalizedCat = category.Trim().ToLowerInvariant();
            if (normalizedCat is not ("admission" or "onboarding"))
                throw DomainException.Validation("Public uploads only allow 'admission' or 'onboarding' categories.", "CATEGORY_NOT_ALLOWED");

            var tenantId = normalizedCat == "onboarding" || _tenant.IsPlatformContext ? 0 : Math.Max(0, _tenant.TenantId);
            await using var stream = file.OpenReadStream();
            var result = await _files.UploadAsync(tenantId, normalizedCat, file.FileName, stream, ct);
            return Created(result.DownloadUrl, ApiResponse<FileUploadResult>.Ok(result, "Public document uploaded and scanned.", HttpContext.GetTraceId()));
        });

    [HttpGet("{**storageKey}")]
    [Authorize]
    public async Task<IActionResult> Download(string storageKey, CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            var tenantId = User.IsPlatformAdmin() || _tenant.IsPlatformContext ? 0 : _tenant.TenantId;
            var file = await _files.DownloadAsync(tenantId, Uri.UnescapeDataString(storageKey), ct);
            Response.Headers["X-Content-Type-Options"] = "nosniff";
            return File(file.Stream, file.ContentType, file.FileName);
        });

    [HttpDelete("{**storageKey}")]
    [Authorize(Roles = "SA,PSA,RG,ACC,COM,LIB")]
    public async Task<ActionResult<ApiResponse>> Delete(string storageKey, CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            var tenantId = User.IsPlatformAdmin() || _tenant.IsPlatformContext ? 0 : _tenant.TenantId;
            await _files.DeleteAsync(tenantId, Uri.UnescapeDataString(storageKey), ct);
            return Ok(ApiResponse.Ok("File deleted.", HttpContext.GetTraceId()));
        });
}
