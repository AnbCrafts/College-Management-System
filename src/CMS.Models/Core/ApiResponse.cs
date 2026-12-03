namespace CMS.Models.Core;

/// <summary>
/// Standard REST API response envelope: { success, message, data, errors[], traceId }.
/// </summary>
/// <typeparam name="T">Payload type carried in <see cref="Data"/>.</typeparam>
public class ApiResponse<T>
{
    /// <summary>Indicates whether the operation succeeded.</summary>
    public bool Success { get; set; }

    /// <summary>Human-readable summary message.</summary>
    public string Message { get; set; } = string.Empty;

    /// <summary>Response payload on success (null on failure).</summary>
    public T? Data { get; set; }

    /// <summary>Structured field or domain errors on failure.</summary>
    public List<ApiError> Errors { get; set; } = [];

    /// <summary>End-to-end correlation / W3C trace identifier.</summary>
    public string? TraceId { get; set; }

    /// <summary>Creates a successful envelope with data.</summary>
    public static ApiResponse<T> Ok(T data, string message = "OK", string? traceId = null) => new()
    {
        Success = true,
        Message = message,
        Data = data,
        Errors = [],
        TraceId = traceId
    };

    /// <summary>Creates a failed envelope with one or more errors.</summary>
    public static ApiResponse<T> Fail(string message, IEnumerable<ApiError>? errors = null, string? traceId = null) => new()
    {
        Success = false,
        Message = message,
        Data = default,
        Errors = errors is null ? [] : [.. errors],
        TraceId = traceId
    };

    /// <summary>Creates a failed envelope with a single error.</summary>
    public static ApiResponse<T> Fail(string message, string code, string? field = null, string? traceId = null) =>
        Fail(message, [new ApiError(code, message, field)], traceId);
}

/// <summary>
/// Non-generic convenience envelope for operations without a typed data payload.
/// </summary>
public sealed class ApiResponse : ApiResponse<object?>
{
    /// <summary>Creates a successful empty envelope.</summary>
    public static ApiResponse Ok(string message = "OK", string? traceId = null) => new()
    {
        Success = true,
        Message = message,
        Data = null,
        Errors = [],
        TraceId = traceId
    };

    /// <summary>Creates a failed empty envelope.</summary>
    public new static ApiResponse Fail(string message, IEnumerable<ApiError>? errors = null, string? traceId = null) => new()
    {
        Success = false,
        Message = message,
        Data = null,
        Errors = errors is null ? [] : [.. errors],
        TraceId = traceId
    };
}
