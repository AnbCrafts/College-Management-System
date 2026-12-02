namespace CMS.Models.Core;

/// <summary>
/// Represents a single field-level or domain error inside <see cref="ApiResponse{T}.Errors"/>.
/// </summary>
public sealed class ApiError
{
    /// <summary>Gets or sets the offending request field name, if applicable.</summary>
    public string? Field { get; set; }

    /// <summary>Gets or sets the canonical machine-readable error code.</summary>
    public string Code { get; set; } = string.Empty;

    /// <summary>Gets or sets the human-readable error message.</summary>
    public string Message { get; set; } = string.Empty;

    public ApiError() { }

    public ApiError(string code, string message, string? field = null)
    {
        Code = code;
        Message = message;
        Field = field;
    }
}
