using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using CMS.Models.Auth;
using CMS.Models.Core;

namespace CMS.Web.Services.ApiClient;

public sealed class ApiClientException : Exception
{
    public HttpStatusCode StatusCode { get; }
    public string? ErrorCode { get; }
    public string? TraceId { get; }
    public List<ApiError> Errors { get; }

    public ApiClientException(HttpStatusCode statusCode, string message, string? errorCode = null, string? traceId = null, List<ApiError>? errors = null)
        : base(message)
    {
        StatusCode = statusCode;
        ErrorCode = errorCode;
        TraceId = traceId;
        Errors = errors ?? [];
    }
}

public sealed record UploadedFileDto(
    string StorageKey,
    string OriginalFileName,
    string ContentType,
    long SizeBytes,
    string Sha256Hex,
    string DownloadUrl);

public interface ICmsApiClient
{
    Task<T?> GetAsync<T>(string relativeUrl, CancellationToken ct = default, bool allowAnonymous = false);
    Task<T?> PostAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default, string? idempotencyKey = null);
    Task<T?> PostFileAsync<T>(string relativeUrl, IFormFile file, CancellationToken ct = default, bool allowAnonymous = false);
    Task<T?> PostMultipartAsync<T>(string relativeUrl, Func<MultipartFormDataContent> buildContent, CancellationToken ct = default, bool allowAnonymous = false);
    Task<T?> PutAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default);
    Task<T?> PatchAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default);
    Task<T?> DeleteAsync<T>(string relativeUrl, CancellationToken ct = default);
    Task<byte[]> GetBytesAsync(string relativeUrl, CancellationToken ct = default);

    async Task<List<T>> GetAllPagesAsync<T>(string relativeUrlWithoutPaging, int maxPages = 25, CancellationToken ct = default)
    {
        var all = new List<T>();
        var sep = relativeUrlWithoutPaging.Contains('?') ? "&" : "?";
        for (var p = 1; p <= maxPages; p++)
        {
            var res = await GetAsync<PagedResult<T>>($"{relativeUrlWithoutPaging}{sep}page={p}&pageSize=100", ct);
            if (res == null || res.Items.Count == 0)
                break;
            all.AddRange(res.Items);
            if (res.Items.Count < 100 || (res.TotalCount > 0 && all.Count >= res.TotalCount))
                break;
        }
        return all;
    }
}

public sealed class CmsApiClient : ICmsApiClient
{
    private static readonly JsonSerializerOptions JsonOpts = new(JsonSerializerDefaults.Web);
    private static readonly SemaphoreSlim RefreshLock = new(1, 1);
    private static readonly ConcurrentDictionary<string, (TokenPairDto Tokens, DateTime CachedAtUtc)> RecentRefreshes = new(StringComparer.Ordinal);

    private readonly HttpClient _http;
    private readonly IAuthSessionStore _session;
    private readonly ITenantContextAccessor _tenant;

    public CmsApiClient(HttpClient http, IAuthSessionStore session, ITenantContextAccessor tenant)
    {
        _http = http;
        _session = session;
        _tenant = tenant;
    }

    public Task<T?> GetAsync<T>(string relativeUrl, CancellationToken ct = default, bool allowAnonymous = false)
        => SendAsync<T>(HttpMethod.Get, relativeUrl, null, ct, allowAnonymous: allowAnonymous);

    public Task<T?> PostAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default, string? idempotencyKey = null)
        => SendAsync<T>(HttpMethod.Post, relativeUrl, body, ct, idempotencyKey);

    public async Task<T?> PostFileAsync<T>(string relativeUrl, IFormFile file, CancellationToken ct = default, bool allowAnonymous = false)
    {
        using var ms = new MemoryStream();
        await file.CopyToAsync(ms, ct);
        var bytes = ms.ToArray();

        return await PostMultipartAsync<T>(relativeUrl, () =>
        {
            var form = new MultipartFormDataContent();
            var content = new ByteArrayContent(bytes);
            if (!string.IsNullOrWhiteSpace(file.ContentType))
                content.Headers.ContentType = new MediaTypeHeaderValue(file.ContentType);
            form.Add(content, "file", file.FileName);
            return form;
        }, ct, allowAnonymous);
    }

    public Task<T?> PostMultipartAsync<T>(string relativeUrl, Func<MultipartFormDataContent> buildContent, CancellationToken ct = default, bool allowAnonymous = false) =>
        SendCoreAsync<T?>(
            relativeUrl,
            allowAnonymous,
            () =>
            {
                var r = BuildRequest(HttpMethod.Post, relativeUrl, null, null, includeBearer: true);
                r.Content = buildContent();
                return r;
            },
            () =>
            {
                var r = BuildRequest(HttpMethod.Post, relativeUrl, null, null, includeBearer: false);
                r.Content = buildContent();
                return r;
            },
            (res, token) => HandleResponseAsync<T>(res, token),
            default,
            ct);

    public Task<T?> PutAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default)
        => SendAsync<T>(HttpMethod.Put, relativeUrl, body, ct);

    public Task<T?> PatchAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default)
        => SendAsync<T>(HttpMethod.Patch, relativeUrl, body, ct);

    public Task<T?> DeleteAsync<T>(string relativeUrl, CancellationToken ct = default)
        => SendAsync<T>(HttpMethod.Delete, relativeUrl, null, ct);

    public async Task<byte[]> GetBytesAsync(string relativeUrl, CancellationToken ct = default)
    {
        var bytes = await SendCoreAsync(
            relativeUrl,
            allowAnonymous: false,
            () => BuildRequest(HttpMethod.Get, relativeUrl, null, null, includeBearer: true),
            () => BuildRequest(HttpMethod.Get, relativeUrl, null, null, includeBearer: false),
            async (res, token) =>
            {
                if (!res.IsSuccessStatusCode)
                {
                    var raw = await res.Content.ReadAsStringAsync(token);
                    throw ParseError(res.StatusCode, raw);
                }
                return await res.Content.ReadAsByteArrayAsync(token);
            },
            Array.Empty<byte>(),
            ct);
        return bytes ?? Array.Empty<byte>();
    }

    private static bool IsPublicOrAnonymousAuthRoute(string relativeUrl)
    {
        var path = relativeUrl.TrimStart('/').Split('?')[0];
        return path.StartsWith("public/", StringComparison.OrdinalIgnoreCase)
            || path.Equals("files/public-upload", StringComparison.OrdinalIgnoreCase)
            || path.Equals("auth/login", StringComparison.OrdinalIgnoreCase)
            || path.Equals("auth/verify-otp", StringComparison.OrdinalIgnoreCase)
            || path.Equals("auth/resend-otp", StringComparison.OrdinalIgnoreCase)
            || path.Equals("auth/refresh-token", StringComparison.OrdinalIgnoreCase)
            || path.Equals("auth/forgot-password", StringComparison.OrdinalIgnoreCase)
            || path.Equals("auth/reset-password", StringComparison.OrdinalIgnoreCase);
    }

    private Task<T?> SendAsync<T>(HttpMethod method, string relativeUrl, object? body, CancellationToken ct, string? idempotencyKey = null, bool allowAnonymous = false) =>
        SendCoreAsync<T?>(
            relativeUrl,
            allowAnonymous,
            () => BuildRequest(method, relativeUrl, body, idempotencyKey, includeBearer: true),
            () => BuildRequest(method, relativeUrl, body, idempotencyKey, includeBearer: false),
            (res, token) => HandleResponseAsync<T>(res, token),
            default,
            ct);

    private async Task<TResult?> SendCoreAsync<TResult>(
        string relativeUrl,
        bool allowAnonymous,
        Func<HttpRequestMessage> buildBearerRequest,
        Func<HttpRequestMessage> buildAnonymousRequest,
        Func<HttpResponseMessage, CancellationToken, Task<TResult?>> readResponse,
        TResult? abortedFallback,
        CancellationToken ct)
    {
        var skipAuth = allowAnonymous || !_session.IsAuthenticated || IsPublicOrAnonymousAuthRoute(relativeUrl);
        try
        {
            if (!skipAuth)
                await EnsureFreshTokenAsync(ct);

            var usedAccessToken = skipAuth ? null : _session.GetAccessToken();
            using var req = skipAuth ? buildAnonymousRequest() : buildBearerRequest();
            using var res = await _http.SendAsync(req, ct);

            if (!skipAuth && res.StatusCode == HttpStatusCode.Unauthorized && !string.IsNullOrWhiteSpace(_session.GetRefreshToken()))
            {
                var refreshed = await TryRefreshAsync(usedAccessToken, ct);
                if (refreshed)
                {
                    using var retryReq = buildBearerRequest();
                    using var retryRes = await _http.SendAsync(retryReq, ct);
                    return await readResponse(retryRes, ct);
                }
            }

            return await readResponse(res, ct);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            // Browser navigated away or superseded an in-flight AJAX request via AbortController.
            return abortedFallback;
        }
        catch (OperationCanceledException)
        {
            throw new ApiClientException(HttpStatusCode.GatewayTimeout, "The API request timed out. Please try again.");
        }
    }

    private HttpRequestMessage BuildRequest(HttpMethod method, string relativeUrl, object? body, string? idempotencyKey, bool includeBearer = true)
    {
        var req = new HttpRequestMessage(method, relativeUrl.TrimStart('/'));

        if (includeBearer)
        {
            var token = _session.GetAccessToken();
            if (!string.IsNullOrWhiteSpace(token))
                req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        }

        var slug = _tenant.CurrentSlug;
        if (!string.IsNullOrWhiteSpace(slug))
            req.Headers.TryAddWithoutValidation("X-Tenant-Slug", slug);

        if (!string.IsNullOrWhiteSpace(idempotencyKey))
            req.Headers.TryAddWithoutValidation("Idempotency-Key", idempotencyKey);

        req.Headers.TryAddWithoutValidation("X-Correlation-Id", Guid.NewGuid().ToString("N"));

        if (body != null)
        {
            var json = JsonSerializer.Serialize(body, JsonOpts);
            req.Content = new StringContent(json, Encoding.UTF8, "application/json");
        }

        return req;
    }

    private async Task EnsureFreshTokenAsync(CancellationToken ct)
    {
        var exp = _session.GetExpiresAtUtc();
        if (exp.HasValue && exp.Value <= DateTime.UtcNow.AddSeconds(45) && !string.IsNullOrWhiteSpace(_session.GetRefreshToken()))
        {
            await TryRefreshAsync(null, ct);
        }
    }

    private async Task<bool> TryRefreshAsync(string? failedAccessToken, CancellationToken ct)
    {
        await RefreshLock.WaitAsync(ct);
        try
        {
            var currentAccess = _session.GetAccessToken();
            var exp = _session.GetExpiresAtUtc();
            if (!string.IsNullOrWhiteSpace(failedAccessToken) && currentAccess != failedAccessToken && !string.IsNullOrWhiteSpace(currentAccess))
                return true;
            if (failedAccessToken == null && exp.HasValue && exp.Value > DateTime.UtcNow.AddSeconds(45))
                return true;

            var rt = _session.GetRefreshToken();
            if (string.IsNullOrWhiteSpace(rt)) return false;

            if (RecentRefreshes.TryGetValue(rt, out var cached))
            {
                if (cached.CachedAtUtc >= DateTime.UtcNow.AddSeconds(-30))
                {
                    _session.UpdateTokens(cached.Tokens);
                    return true;
                }
                RecentRefreshes.TryRemove(rt, out _);
            }

            using var req = new HttpRequestMessage(HttpMethod.Post, "auth/refresh-token");
            var slug = _tenant.CurrentSlug;
            if (!string.IsNullOrWhiteSpace(slug))
                req.Headers.TryAddWithoutValidation("X-Tenant-Slug", slug);

            req.Content = new StringContent(JsonSerializer.Serialize(new RefreshTokenRequest { RefreshToken = rt }, JsonOpts), Encoding.UTF8, "application/json");
            // Never let a browser-aborted navigation cancel an in-flight refresh once sent,
            // otherwise the API rotates rt1->rt2 while the browser keeps stale rt1 and triggers reuse lock.
            using var refreshCts = new CancellationTokenSource(TimeSpan.FromSeconds(10));
            using var res = await _http.SendAsync(req, refreshCts.Token);
            if (!res.IsSuccessStatusCode)
            {
                if (res.StatusCode == HttpStatusCode.Unauthorized)
                    await _session.SignOutAsync();
                return false;
            }

            var raw = await res.Content.ReadAsStringAsync(refreshCts.Token);
            var env = JsonSerializer.Deserialize<ApiResponse<TokenPairDto>>(raw, JsonOpts);
            if (env?.Success == true && env.Data != null && !string.IsNullOrWhiteSpace(env.Data.AccessToken))
            {
                RecentRefreshes[rt] = (env.Data, DateTime.UtcNow);
                PruneExpiredRefreshCache();
                _session.UpdateTokens(env.Data);
                return true;
            }
            return false;
        }
        catch
        {
            return false;
        }
        finally
        {
            RefreshLock.Release();
        }
    }

    private static void PruneExpiredRefreshCache()
    {
        var cutoff = DateTime.UtcNow.AddSeconds(-30);
        foreach (var kv in RecentRefreshes)
        {
            if (kv.Value.CachedAtUtc < cutoff)
                RecentRefreshes.TryRemove(kv.Key, out _);
        }
    }

    private static async Task<T?> HandleResponseAsync<T>(HttpResponseMessage res, CancellationToken ct)
    {
        var raw = await res.Content.ReadAsStringAsync(ct);
        if (!res.IsSuccessStatusCode)
            throw ParseError(res.StatusCode, raw);

        if (string.IsNullOrWhiteSpace(raw))
            return default;

        var env = JsonSerializer.Deserialize<ApiResponse<T>>(raw, JsonOpts);
        if (env == null)
            return default;

        if (!env.Success)
            throw new ApiClientException(res.StatusCode, env.Message, env.Errors.FirstOrDefault()?.Code, env.TraceId, env.Errors);

        return env.Data;
    }

    private static ApiClientException ParseError(HttpStatusCode status, string raw)
    {
        try
        {
            var env = JsonSerializer.Deserialize<ApiResponse<object?>>(raw, JsonOpts);
            if (env != null && !string.IsNullOrWhiteSpace(env.Message))
            {
                return new ApiClientException(status, env.Message, env.Errors.FirstOrDefault()?.Code, env.TraceId, env.Errors);
            }
        }
        catch { }

        return new ApiClientException(status, $"API request failed ({(int)status}).");
    }
}
