using CMS.Models.Core;

namespace CMS.Business.Security;

/// <summary>
/// Validates allowed upload extensions against leading magic-byte signatures and size caps
/// to block spoofed or polyglot payloads.
/// </summary>
public static class FileSignatureValidator
{
    private sealed record AllowedFormat(string ContentType, byte[][] Signatures, int WebpMarkerOffset = -1);

    private static readonly Dictionary<string, AllowedFormat> Allowed = new(StringComparer.OrdinalIgnoreCase)
    {
        [".pdf"] = new("application/pdf", [[0x25, 0x50, 0x44, 0x46, 0x2D]]), // %PDF-
        [".jpg"] = new("image/jpeg", [[0xFF, 0xD8, 0xFF]]),
        [".jpeg"] = new("image/jpeg", [[0xFF, 0xD8, 0xFF]]),
        [".png"] = new("image/png", [[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]]),
        [".webp"] = new("image/webp", [[0x52, 0x49, 0x46, 0x46]], WebpMarkerOffset: 8) // RIFF....WEBP
    };

    public static (string Extension, string ContentType) Validate(
        string fileName,
        Stream content,
        long maxFileSizeBytes = 10L * 1024L * 1024L)
    {
        if (string.IsNullOrWhiteSpace(fileName))
            throw DomainException.Validation("File name is required.", "FILE_NAME_REQUIRED");

        var ext = Path.GetExtension(fileName.Trim());
        if (string.IsNullOrWhiteSpace(ext) || !Allowed.TryGetValue(ext, out var spec))
            throw DomainException.Validation("Only PDF, JPG, JPEG, PNG, and WEBP uploads are permitted.", "FILE_TYPE_NOT_ALLOWED");

        if (!content.CanRead)
            throw DomainException.Validation("File stream is unreadable.", "FILE_UNREADABLE");

        if (content.CanSeek)
        {
            if (content.Length <= 0)
                throw DomainException.Validation("Uploaded file cannot be empty.", "FILE_EMPTY");

            if (content.Length > maxFileSizeBytes)
                throw DomainException.Validation($"File exceeds maximum limit of {maxFileSizeBytes / (1024 * 1024)} MB.", "FILE_TOO_LARGE");

            content.Position = 0;
        }

        Span<byte> header = stackalloc byte[16];
        var read = content.Read(header);
        if (read == 0)
            throw DomainException.Validation("Uploaded file cannot be empty.", "FILE_EMPTY");

        if (content.CanSeek)
            content.Position = 0;

        var matched = false;
        foreach (var sig in spec.Signatures)
        {
            if (read >= sig.Length && header[..sig.Length].SequenceEqual(sig))
            {
                matched = true;
                break;
            }
        }
        if (matched && spec.WebpMarkerOffset >= 0)
        {
            ReadOnlySpan<byte> webpMarker = "WEBP"u8;
            matched = read >= spec.WebpMarkerOffset + 4
                && header.Slice(spec.WebpMarkerOffset, 4).SequenceEqual(webpMarker);
        }

        if (!matched)
            throw DomainException.Validation($"File content does not match declared '{ext}' signature.", "FILE_SIGNATURE_MISMATCH");

        return (ext.ToLowerInvariant(), spec.ContentType);
    }
}
