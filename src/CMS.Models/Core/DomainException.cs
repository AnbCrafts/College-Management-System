namespace CMS.Models.Core;

/// <summary>
/// Represents a controlled domain, validation, authorization, or concurrency failure
/// translated into HTTP status codes and standard API envelopes.
/// </summary>
public sealed class DomainException : Exception
{
    public int StatusCode { get; }
    public string Code { get; }
    public string? Field { get; }

    public DomainException(int statusCode, string code, string message, string? field = null, Exception? innerException = null)
        : base(message, innerException)
    {
        StatusCode = statusCode;
        Code = code;
        Field = field;
    }

    public static DomainException NotFound(string message, string code = "NOT_FOUND") =>
        new(404, code, message);

    public static DomainException Conflict(string message, string code = "CONFLICT", Exception? innerException = null) =>
        new(409, code, message, null, innerException);

    public static DomainException Forbidden(string message, string code = "FORBIDDEN") =>
        new(403, code, message);

    public static DomainException Unauthorized(string message, string code = "UNAUTHORIZED") =>
        new(401, code, message);

    public static DomainException Validation(string message, string code = "VALIDATION_ERROR", string? field = null) =>
        new(400, code, message, field);

    public static DomainException Locked(string message, string code = "ACCOUNT_LOCKED") =>
        new(423, code, message);
}
