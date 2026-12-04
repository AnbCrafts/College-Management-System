using System.Reflection;
using Serilog.Core;
using Serilog.Events;

namespace CMS.Api.Logging;

/// <summary>
/// Masks sensitive PII and secret fields (passwords, OTPs, tokens, emails, phones, national IDs)
/// across structured Serilog object logs (<c>{@Request}</c>) for DPDP Act 2023 compliance.
/// </summary>
public sealed class PiiMaskingDestructuringPolicy : IDestructuringPolicy
{
    internal static bool IsSensitiveKey(string name)
    {
        var lower = name.ToLowerInvariant();
        return lower.Contains("password", StringComparison.Ordinal)
            || lower.Contains("passwd", StringComparison.Ordinal)
            || lower.Contains("secret", StringComparison.Ordinal)
            || lower.Contains("token", StringComparison.Ordinal)
            || lower.Contains("otp", StringComparison.Ordinal)
            || lower.Contains("nationalid", StringComparison.Ordinal)
            || lower.Contains("aadhaar", StringComparison.Ordinal)
            || lower.Contains("bankaccount", StringComparison.Ordinal)
            || lower.Contains("signingkey", StringComparison.Ordinal)
            || lower.Contains("connectionstring", StringComparison.Ordinal)
            || lower.Contains("authorization", StringComparison.Ordinal)
            || lower.Contains("email", StringComparison.Ordinal)
            || lower.Contains("mobile", StringComparison.Ordinal)
            || lower.Contains("phone", StringComparison.Ordinal);
    }

    internal static string MaskValue(string propertyName, string? raw)
    {
        if (string.IsNullOrEmpty(raw))
            return string.Empty;

        var lower = propertyName.ToLowerInvariant();
        if (lower.Contains("email", StringComparison.Ordinal))
        {
            var at = raw.IndexOf('@');
            if (at > 0 && at < raw.Length - 1)
                return $"{raw[0]}***{raw[at..]}";
            return "[REDACTED_EMAIL]";
        }

        if (lower.Contains("mobile", StringComparison.Ordinal) || lower.Contains("phone", StringComparison.Ordinal))
        {
            return raw.Length > 4 ? new string('*', raw.Length - 4) + raw[^4..] : "[REDACTED_PHONE]";
        }

        return "[REDACTED]";
    }

    public bool TryDestructure(object value, ILogEventPropertyValueFactory propertyValueFactory, out LogEventPropertyValue result)
    {
        var type = value.GetType();
        if (type.IsPrimitive || value is string || value is decimal || value is DateTime || value is DateTimeOffset || value is Guid)
        {
            result = null!;
            return false;
        }

        var props = type.GetProperties(BindingFlags.Public | BindingFlags.Instance)
            .Where(p => p.CanRead && p.GetIndexParameters().Length == 0)
            .ToList();

        if (!props.Any(p => IsSensitiveKey(p.Name)))
        {
            result = null!;
            return false;
        }

        var mapped = new List<LogEventProperty>(props.Count);
        foreach (var prop in props)
        {
            object? propVal;
            try
            {
                propVal = prop.GetValue(value);
            }
            catch
            {
                propVal = "[UNREADABLE]";
            }

            if (IsSensitiveKey(prop.Name))
            {
                var masked = propVal is null ? null : MaskValue(prop.Name, propVal.ToString());
                mapped.Add(new LogEventProperty(prop.Name, new ScalarValue(masked)));
            }
            else
            {
                mapped.Add(new LogEventProperty(prop.Name, propertyValueFactory.CreatePropertyValue(propVal, destructureObjects: true)));
            }
        }

        result = new StructureValue(mapped, type.Name);
        return true;
    }
}

/// <summary>
/// Masks flat top-level sensitive Serilog message properties (e.g. <c>{Email}</c>, <c>{Token}</c>, <c>{Mobile}</c>).
/// </summary>
public sealed class PiiPropertyMaskingEnricher : ILogEventEnricher
{
    public void Enrich(LogEvent logEvent, ILogEventPropertyFactory propertyFactory)
    {
        if (logEvent.Properties.Count == 0)
            return;

        List<LogEventProperty>? updates = null;
        foreach (var kv in logEvent.Properties)
        {
            if (!PiiMaskingDestructuringPolicy.IsSensitiveKey(kv.Key))
                continue;

            var raw = kv.Value is ScalarValue sv ? sv.Value?.ToString() : kv.Value.ToString();
            var masked = kv.Value is ScalarValue { Value: null } ? null : PiiMaskingDestructuringPolicy.MaskValue(kv.Key, raw);
            updates ??= [];
            updates.Add(new LogEventProperty(kv.Key, new ScalarValue(masked)));
        }

        if (updates is null)
            return;

        foreach (var prop in updates)
            logEvent.AddOrUpdateProperty(prop);
    }
}
