using System.Data;
using CMS.Models.Core;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Configuration;

namespace CMS.DataAccess.Core;

/// <summary>
/// Pure ADO.NET (<see cref="Microsoft.Data.SqlClient"/>) helper enforcing stored-procedure-only access.
/// Translates standardized SQL THROW codes (50001..50009) into <see cref="DomainException"/>.
/// </summary>
public sealed class SqlHelper
{
    private readonly string _connectionString;
    private readonly string? _fallbackConnectionString;
    private readonly ITenantContext? _tenantContext;

    public SqlHelper(IConfiguration configuration, ITenantContext? tenantContext = null)
    {
        _connectionString = configuration.GetConnectionString("Default")
            ?? throw new InvalidOperationException("ConnectionStrings:Default is not configured.");
        _fallbackConnectionString = configuration.GetConnectionString("Fallback");
        _tenantContext = tenantContext;
    }

    public SqlHelper(string connectionString, string? fallbackConnectionString = null, ITenantContext? tenantContext = null)
    {
        _connectionString = string.IsNullOrWhiteSpace(connectionString)
            ? throw new ArgumentException("Connection string cannot be empty.", nameof(connectionString))
            : connectionString;
        _fallbackConnectionString = string.IsNullOrWhiteSpace(fallbackConnectionString) ? null : fallbackConnectionString;
        _tenantContext = tenantContext;
    }

    public static SqlParameter Param(string name, SqlDbType dbType, object? value) => new(name, dbType)
    {
        Value = value ?? DBNull.Value
    };

    public static SqlParameter OutputParam(string name, SqlDbType dbType, int size = 0)
    {
        var p = size > 0 ? new SqlParameter(name, dbType, size) : new SqlParameter(name, dbType);
        p.Direction = ParameterDirection.Output;
        return p;
    }

    public static SqlParameter InOutParam(string name, SqlDbType dbType, object? value, int size = 0)
    {
        var p = size > 0 ? new SqlParameter(name, dbType, size) : new SqlParameter(name, dbType);
        p.Direction = ParameterDirection.InputOutput;
        p.Value = value ?? DBNull.Value;
        return p;
    }

    public static SqlParameter TvpParam(string name, string sqlTypeName, DataTable table) => new(name, SqlDbType.Structured)
    {
        TypeName = sqlTypeName,
        Value = table
    };

    public async Task<int> ExecuteNonQueryAsync(
        string storedProcedure,
        IEnumerable<SqlParameter>? parameters = null,
        CancellationToken ct = default)
    {
        try
        {
            await using var conn = await OpenConnectionWithFallbackAsync(ct);
            await using var cmd = CreateCommand(conn, storedProcedure, parameters);
            return await cmd.ExecuteNonQueryAsync(ct);
        }
        catch (SqlException ex)
        {
            throw MapSqlException(ex);
        }
    }

    public async Task<T?> ExecuteScalarAsync<T>(
        string storedProcedure,
        IEnumerable<SqlParameter>? parameters = null,
        CancellationToken ct = default)
    {
        try
        {
            await using var conn = await OpenConnectionWithFallbackAsync(ct);
            await using var cmd = CreateCommand(conn, storedProcedure, parameters);
            var scalar = await cmd.ExecuteScalarAsync(ct);
            return scalar is null or DBNull ? default : (T)Convert.ChangeType(scalar, typeof(T));
        }
        catch (SqlException ex)
        {
            throw MapSqlException(ex);
        }
    }

    public async Task ExecuteReaderAsync(
        string storedProcedure,
        IEnumerable<SqlParameter>? parameters,
        Func<SqlDataReader, CancellationToken, Task> readAsync,
        CancellationToken ct = default)
    {
        try
        {
            await using var conn = await OpenConnectionWithFallbackAsync(ct);
            await using var cmd = CreateCommand(conn, storedProcedure, parameters);
            await using var reader = await cmd.ExecuteReaderAsync(ct);
            await readAsync(reader, ct);
        }
        catch (SqlException ex)
        {
            throw MapSqlException(ex);
        }
    }

    private async Task<SqlConnection> OpenConnectionWithFallbackAsync(CancellationToken ct)
    {
        var primary = new SqlConnection(_connectionString);
        try
        {
            await primary.OpenAsync(ct);
            await ApplyTenantSessionContextAsync(primary, ct);
            return primary;
        }
        catch (SqlException) when (!string.IsNullOrWhiteSpace(_fallbackConnectionString))
        {
            await primary.DisposeAsync();
            var fallback = new SqlConnection(_fallbackConnectionString);
            try
            {
                await fallback.OpenAsync(ct);
                await ApplyTenantSessionContextAsync(fallback, ct);
                return fallback;
            }
            catch
            {
                await fallback.DisposeAsync();
                throw;
            }
        }
        catch
        {
            await primary.DisposeAsync();
            throw;
        }
    }

    private async Task ApplyTenantSessionContextAsync(SqlConnection conn, CancellationToken ct)
    {
        if (_tenantContext is null)
        {
            await SetSessionContextKeyAsync(conn, "IsPlatformContext", SqlDbType.Bit, false, ct);
            await SetSessionContextKeyAsync(conn, "TenantId", SqlDbType.Int, DBNull.Value, ct);
            return;
        }

        if (_tenantContext.IsPlatformContext && _tenantContext.TenantId > 0)
            throw new InvalidOperationException("Inconsistent ITenantContext state: IsPlatformContext cannot be combined with a positive TenantId.");

        if (!_tenantContext.IsPlatformContext && _tenantContext.TenantId < 0)
            throw DomainException.Forbidden("Invalid tenant execution context.", "TENANT_REQUIRED");

        await SetSessionContextKeyAsync(conn, "IsPlatformContext", SqlDbType.Bit, _tenantContext.IsPlatformContext, ct);
        await SetSessionContextKeyAsync(
            conn,
            "TenantId",
            SqlDbType.Int,
            !_tenantContext.IsPlatformContext && _tenantContext.TenantId > 0 ? _tenantContext.TenantId : DBNull.Value,
            ct);
    }

    private static async Task SetSessionContextKeyAsync(
        SqlConnection conn,
        string key,
        SqlDbType valueType,
        object value,
        CancellationToken ct)
    {
        await using var cmd = new SqlCommand("sys.sp_set_session_context", conn)
        {
            CommandType = CommandType.StoredProcedure,
            CommandTimeout = 10
        };
        cmd.Parameters.Add(Param("@key", SqlDbType.NVarChar, key));
        cmd.Parameters.Add(Param("@value", valueType, value));
        cmd.Parameters.Add(Param("@read_only", SqlDbType.Bit, false));
        await cmd.ExecuteNonQueryAsync(ct);
    }

    private static SqlCommand CreateCommand(SqlConnection conn, string storedProcedure, IEnumerable<SqlParameter>? parameters)
    {
        var cmd = new SqlCommand(storedProcedure, conn)
        {
            CommandType = CommandType.StoredProcedure,
            CommandTimeout = 30
        };

        if (parameters is not null)
        {
            foreach (var p in parameters)
                cmd.Parameters.Add(p);
        }

        return cmd;
    }

    private static Exception MapSqlException(SqlException ex) => ex.Number switch
    {
        50001 => DomainException.NotFound(ex.Message, "NOT_FOUND"),
        50002 => DomainException.Conflict(ex.Message, "CONFLICT"),
        50003 => ex.Message.StartsWith("PLAN_QUOTA_EXCEEDED:", StringComparison.Ordinal)
            ? DomainException.Forbidden(ex.Message, "PLAN_QUOTA_EXCEEDED")
            : DomainException.Forbidden(ex.Message, "FORBIDDEN"),
        50004 => DomainException.Validation(ex.Message, "VALIDATION_ERROR"),
        50005 => DomainException.Unauthorized(ex.Message, "UNAUTHORIZED"),
        50009 => DomainException.Conflict(ex.Message, "CONCURRENCY_CONFLICT"),
        2601 or 2627 => DomainException.Conflict("A record with the same unique key already exists.", "DUPLICATE_KEY", ex),
        547 => DomainException.Conflict("Cannot complete operation because the record is referenced by other data.", "FOREIGN_KEY_CONFLICT", ex),
        _ => ex
    };
}

/// <summary>
/// Typed null-safe column readers for <see cref="SqlDataReader"/>.
/// </summary>
public static class SqlDataReaderExtensions
{
    public static int GetInt32(this SqlDataReader r, string col) => r.GetInt32(r.GetOrdinal(col));
    public static int? GetNullableInt32(this SqlDataReader r, string col) { var i = r.GetOrdinal(col); return r.IsDBNull(i) ? null : r.GetInt32(i); }
    public static int? GetInt32OrNull(this SqlDataReader r, string col) => r.GetNullableInt32(col);
    public static long GetInt64(this SqlDataReader r, string col) => r.GetInt64(r.GetOrdinal(col));
    public static long? GetInt64OrNull(this SqlDataReader r, string col) { var i = r.GetOrdinal(col); return r.IsDBNull(i) ? null : r.GetInt64(i); }
    public static short? GetInt16OrNull(this SqlDataReader r, string col) { var i = r.GetOrdinal(col); return r.IsDBNull(i) ? null : Convert.ToInt16(r.GetValue(i)); }
    public static decimal? GetDecimalOrNull(this SqlDataReader r, string col) { var i = r.GetOrdinal(col); return r.IsDBNull(i) ? null : r.GetDecimal(i); }
    public static byte GetByte(this SqlDataReader r, string col) => Convert.ToByte(r.GetValue(r.GetOrdinal(col)));
    public static short GetInt16(this SqlDataReader r, string col) => Convert.ToInt16(r.GetValue(r.GetOrdinal(col)));
    public static decimal GetDecimal(this SqlDataReader r, string col) => r.GetDecimal(r.GetOrdinal(col));
    public static bool GetBoolean(this SqlDataReader r, string col) => r.GetBoolean(r.GetOrdinal(col));
    public static string GetString(this SqlDataReader r, string col) => r.GetString(r.GetOrdinal(col));
    public static string? GetNullableString(this SqlDataReader r, string col) { var i = r.GetOrdinal(col); return r.IsDBNull(i) ? null : r.GetString(i); }
    public static string? GetStringOrNull(this SqlDataReader r, string col) => r.GetNullableString(col);
    public static Guid GetGuid(this SqlDataReader r, string col) => r.GetGuid(r.GetOrdinal(col));
    public static DateTime GetDateTime(this SqlDataReader r, string col) => r.GetDateTime(r.GetOrdinal(col));
    public static DateTime? GetNullableDateTime(this SqlDataReader r, string col) { var i = r.GetOrdinal(col); return r.IsDBNull(i) ? null : r.GetDateTime(i); }
    public static DateTime? GetDateTimeOrNull(this SqlDataReader r, string col) => r.GetNullableDateTime(col);
    public static byte[]? GetNullableBytes(this SqlDataReader r, string col) { var i = r.GetOrdinal(col); return r.IsDBNull(i) ? null : (byte[])r.GetValue(i); }
    public static byte[]? GetBytesOrNull(this SqlDataReader r, string col) => r.GetNullableBytes(col);
    public static bool HasColumn(this SqlDataReader r, string col)
    {
        for (var i = 0; i < r.FieldCount; i++)
            if (string.Equals(r.GetName(i), col, StringComparison.OrdinalIgnoreCase))
                return true;
        return false;
    }
}
