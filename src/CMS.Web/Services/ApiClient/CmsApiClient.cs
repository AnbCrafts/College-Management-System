using System.Diagnostics;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using CMS.Models.Auth;
using CMS.Models.Core;

namespace CMS.Web.Services.ApiClient;

public sealed class ApiClientException : Exception
{
    public HttpStatusCode StatusCode { get; }
    public string? TraceId { get; }
    public IReadOnlyList<ApiError> Errors { get; }

    public ApiClientException(HttpStatusCode statusCode, string message, IReadOnlyList<ApiError>? errors = null, string? traceId = null)
        : base(message)
    {
        StatusCode = statusCode;
        Errors = errors ?? [];
        TraceId = traceId;
    }
}

public interface ICmsApiClient
{
    Task<T> GetAsync<T>(string relativeUrl, CancellationToken ct = default);
    Task<T> PostAsync<TRequest, T>(string relativeUrl, TRequest body, string? idempotencyKey = null, CancellationToken ct = default);
    Task PostAsync<TRequest>(string relativeUrl, TRequest body, string? idempotencyKey = null, CancellationToken ct = default);
    Task<T> PutAsync<TRequest, T>(string relativeUrl, TRequest body, CancellationToken ct = default);
    Task PutAsync<TRequest>(string relativeUrl, TRequest body, CancellationToken ct = default);
    Task<T> PatchAsync<TRequest, T>(string relativeUrl, TRequest body, CancellationToken ct = default);
    Task PatchAsync<TRequest>(string relativeUrl, TRequest body, CancellationToken ct = default);
    Task DeleteAsync(string relativeUrl, CancellationToken ct = default);
}

public sealed class CmsApiClient : ICmsApiClient
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    private readonly HttpClient _http;
    private readonly IAuthSessionStore _session;
    private readonly IHttpContextAccessor _httpContext;

    public CmsApiClient(HttpClient http, IAuthSessionStore session, IHttpContextAccessor httpContext)
    {
        _http = http;
        _session = session;
        _httpContext = httpContext;
    }

    public Task<T> GetAsync<T>(string relativeUrl, CancellationToken ct = default) =>
        SendAsync<T>(HttpMethod.Get, relativeUrl, null, null, ct);

    public Task<T> PostAsync<TRequest, T>(string relativeUrl, TRequest body, string? idempotencyKey = null, CancellationToken ct = default) =>
        SendAsync<T>(HttpMethod.Post, relativeUrl, body, idempotencyKey, ct);

    public Task PostAsync<TRequest>(string relativeUrl, TRequest body, string? idempotencyKey = null, CancellationToken ct = default) =>
        SendAsync<object?>(HttpMethod.Post, relativeUrl, body, idempotencyKey, ct);

    public Task<T> PutAsync<TRequest, T>(string relativeUrl, TRequest body, CancellationToken ct = default) =>
        SendAsync<T>(HttpMethod.Put, relativeUrl, body, null, ct);

    public Task PutAsync<TRequest>(string relativeUrl, TRequest body, CancellationToken ct = default) =>
        SendAsync<object?>(HttpMethod.Put, relativeUrl, body, null, ct);

    public Task<T> PatchAsync<TRequest, T>(string relativeUrl, TRequest body, CancellationToken ct = default) =>
        SendAsync<T>(HttpMethod.Patch, relativeUrl, body, null, ct);

    public Task PatchAsync<TRequest>(string relativeUrl, TRequest body, CancellationToken ct = default) =>
        SendAsync<object?>(HttpMethod.Patch, relativeUrl, body, null, ct);

    public Task DeleteAsync(string relativeUrl, CancellationToken ct = default) =>
        SendAsync<object?>(HttpMethod.Delete, relativeUrl, null, null, ct);

    private async Task<T> SendAsync<T>(
        HttpMethod method, string relativeUrl, object? body, string? idempotencyKey, CancellationToken ct)
    {
        var response = await ExecuteWithAuthAsync(method, relativeUrl, body, idempotencyKey, allowRefresh: true, ct);

        var content = await response.Content.ReadAsStringAsync(ct);
        ApiResponse<T>? envelope = null;
        if (!string.IsNullOrWhiteSpace(content))
        {
            try
            {
                envelope = JsonSerializer.Deserialize<ApiResponse<T>>(content, JsonOptions);
            }
            catch (JsonException)
            {
                // Non-envelope response fallback
            }
        }

        if (!response.IsSuccessStatusCode || envelope is { Success: false })
        {
            var msg = envelope?.Message ?? $"API request failed ({(int)response.StatusCode}).";
            throw new ApiClientException(response.StatusCode, msg, envelope?.Errors, envelope?.TraceId);
        }

        if (envelope is null)
            return default!;

        return envelope.Data!;
    }

    private async Task<HttpResponseMessage> ExecuteWithAuthAsync(
        HttpMethod method, string relativeUrl, object? body, string? idempotencyKey, bool allowRefresh, CancellationToken ct)
    {
        using var request = BuildRequest(method, relativeUrl, body, idempotencyKey, _session.GetAccessToken());
        var response = await _http.SendAsync(request, ct);

        if (response.StatusCode != HttpStatusCode.Unauthorized || !allowRefresh)
            return response;

        var currentTokenBeforeLock = _session.GetAccessToken();
        var lockKey = _session.GetRefreshLockKey();
        var gate = _session.GetLock(lockKey);

        await gate.WaitAsync(ct);
        try
        {
            var latestAccess = _session.GetAccessToken();
            if (!string.IsNullOrEmpty(latestAccess) && !string.Equals(latestAccess, currentTokenBeforeLock, StringComparison.Ordinal))
            {
                response.Dispose();
                using var retryAfterOther = BuildRequest(method, relativeUrl, body, idempotencyKey, latestAccess);
                return await _http.SendAsync(retryAfterOther, ct);
            }

            var refreshToken = _session.GetRefreshToken();
            if (string.IsNullOrWhiteSpace(refreshToken))
                return response;

            using var refreshReq = BuildRequest(
                HttpMethod.Post,
                "auth/refresh-token",
                new RefreshTokenRequest { RefreshToken = refreshToken },
                null,
                null);

            using var refreshResp = await _http.SendAsync(refreshReq, ct);
            if (!refreshResp.IsSuccessStatusCode)
            {
                await _session.SignOutAsync();
                return response;
            }

            var refreshEnv = await refreshResp.Content.ReadFromJsonAsync<ApiResponse<TokenPairDto>>(JsonOptions, ct);
            if (refreshEnv?.Success != true || refreshEnv.Data is null)
            {
                await _session.SignOutAsync();
                return response;
            }

            _session.SetTokenCookies(refreshEnv.Data);
            response.Dispose();

            using var retry = BuildRequest(method, relativeUrl, body, idempotencyKey, refreshEnv.Data.AccessToken);
            return await _http.SendAsync(retry, ct);
        }
        finally
        {
            gate.Release();
        }
    }

    private HttpRequestMessage BuildRequest(
        HttpMethod method, string relativeUrl, object? body, string? idempotencyKey, string? accessToken)
    {
        var cleaned = relativeUrl.TrimStart('/');
        var req = new HttpRequestMessage(method, cleaned);

        var traceId = Activity.Current?.Id ?? _httpContext.HttpContext?.TraceIdentifier;
        if (!string.IsNullOrWhiteSpace(traceId))
            req.Headers.TryAddWithoutValidation("X-Correlation-Id", Guid.TryParse(traceId, out _) ? traceId : Guid.NewGuid().ToString("D"));

        if (!string.IsNullOrWhiteSpace(idempotencyKey))
            req.Headers.TryAddWithoutValidation("Idempotency-Key", idempotencyKey);

        if (!string.IsNullOrWhiteSpace(accessToken))
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);

        if (body is not null)
            req.Content = JsonContent.Create(body, options: JsonOptions);

        return req;
    }
}
