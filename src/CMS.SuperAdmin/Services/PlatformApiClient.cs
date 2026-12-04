using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using CMS.Models.Core;

namespace CMS.SuperAdmin.Services;

public sealed class PlatformApiException : Exception
{
    public HttpStatusCode StatusCode { get; }
    public string? ErrorCode { get; }
    public string? TraceId { get; }

    public PlatformApiException(HttpStatusCode statusCode, string message, string? errorCode = null, string? traceId = null)
        : base(message)
    {
        StatusCode = statusCode;
        ErrorCode = errorCode;
        TraceId = traceId;
    }
}

public interface IPlatformApiClient
{
    Task<T?> GetAsync<T>(string relativeUrl, CancellationToken ct = default);
    Task<T?> PostAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default);
    Task<T?> PutAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default);
    Task<T?> PatchAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default);
    Task<T?> DeleteAsync<T>(string relativeUrl, CancellationToken ct = default);
}

public sealed class PlatformApiClient : IPlatformApiClient
{
    private static readonly JsonSerializerOptions JsonOpts = new(JsonSerializerDefaults.Web);
    private readonly HttpClient _http;
    private readonly IPlatformSessionStore _session;

    public PlatformApiClient(HttpClient http, IPlatformSessionStore session)
    {
        _http = http;
        _session = session;
    }

    public Task<T?> GetAsync<T>(string relativeUrl, CancellationToken ct = default) => SendAsync<T>(HttpMethod.Get, relativeUrl, null, ct);
    public Task<T?> PostAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default) => SendAsync<T>(HttpMethod.Post, relativeUrl, body, ct);
    public Task<T?> PutAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default) => SendAsync<T>(HttpMethod.Put, relativeUrl, body, ct);
    public Task<T?> PatchAsync<T>(string relativeUrl, object? body = null, CancellationToken ct = default) => SendAsync<T>(HttpMethod.Patch, relativeUrl, body, ct);
    public Task<T?> DeleteAsync<T>(string relativeUrl, CancellationToken ct = default) => SendAsync<T>(HttpMethod.Delete, relativeUrl, null, ct);

    private async Task<T?> SendAsync<T>(HttpMethod method, string relativeUrl, object? body, CancellationToken ct)
    {
        using var req = new HttpRequestMessage(method, relativeUrl.TrimStart('/'));

        // Platform mode: NEVER send X-Tenant-Slug or X-College-Code
        var token = _session.GetAccessToken();
        if (!string.IsNullOrWhiteSpace(token))
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);

        req.Headers.TryAddWithoutValidation("X-Correlation-Id", Guid.NewGuid().ToString("N"));

        if (body != null)
            req.Content = new StringContent(JsonSerializer.Serialize(body, JsonOpts), Encoding.UTF8, "application/json");

        using var res = await _http.SendAsync(req, ct);
        var raw = await res.Content.ReadAsStringAsync(ct);

        if (!res.IsSuccessStatusCode)
        {
            try
            {
                var errEnv = JsonSerializer.Deserialize<ApiResponse<object?>>(raw, JsonOpts);
                if (errEnv != null && !string.IsNullOrWhiteSpace(errEnv.Message))
                    throw new PlatformApiException(res.StatusCode, errEnv.Message, errEnv.Errors.FirstOrDefault()?.Code, errEnv.TraceId);
            }
            catch (PlatformApiException) { throw; }
            catch { }

            throw new PlatformApiException(res.StatusCode, $"Platform API request failed ({(int)res.StatusCode}).");
        }

        if (string.IsNullOrWhiteSpace(raw)) return default;
        var env = JsonSerializer.Deserialize<ApiResponse<T>>(raw, JsonOpts);
        if (env == null) return default;
        if (!env.Success)
            throw new PlatformApiException(res.StatusCode, env.Message, env.Errors.FirstOrDefault()?.Code, env.TraceId);

        return env.Data;
    }
}
