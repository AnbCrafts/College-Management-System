using CMS.Business.Security;
using CMS.DataAccess.Repositories;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace CMS.Tests.Integration;

public sealed class CmsApiFactory : WebApplicationFactory<Program>
{
    public string TempStorageRoot { get; } = Path.Combine(
        Path.GetTempPath(),
        $"cms_it_storage_{Guid.NewGuid():N}");

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Development");
        builder.UseSetting("Storage:RootPath", TempStorageRoot);
        builder.UseSetting("Storage:MaxFileSizeBytes", "10485760");
    }

    public async Task<string> MintPlatformAdminTokenAsync()
    {
        using var scope = Services.CreateScope();
        var repo = scope.ServiceProvider.GetRequiredService<IPlatformRepository>();
        var jwt = scope.ServiceProvider.GetRequiredService<IJwtTokenService>();

        var user = await repo.ValidatePlatformLoginAsync("platform.admin")
            ?? throw new InvalidOperationException("Seeded platform.admin user not found in CMS DB.");

        return jwt.GeneratePlatformAccessToken(
            user.PlatformUserId,
            user.UserName,
            user.SecurityStamp,
            user.RoleCode).AccessToken;
    }

    public async Task CleanupTenantsAsync(IEnumerable<int> tenantIds, IEnumerable<long> onboardingIds)
    {
        var ids = tenantIds.Distinct().Where(id => id > 1).ToList();
        var reqIds = onboardingIds.Distinct().Where(id => id > 0).ToList();
        if (ids.Count == 0 && reqIds.Count == 0)
            return;

        using var scope = Services.CreateScope();
        var config = scope.ServiceProvider.GetRequiredService<IConfiguration>();
        await using var conn = await OpenWithFallbackAsync(config);
        await using (var ctxCmd = conn.CreateCommand())
        {
            ctxCmd.CommandText = "SET QUOTED_IDENTIFIER ON; EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1; EXEC sys.sp_set_session_context @key = N'TenantId', @value = NULL;";
            await ctxCmd.ExecuteNonQueryAsync();
        }

        string[] childTables =
        [
            "CMS.AuditLog",
            "CMS.Notifications",
            "CMS.LoginAudit",
            "CMS.PasswordResetTokens",
            "CMS.UserOtps",
            "CMS.RefreshTokens",
            "CMS.UserRoles",
            "CMS.RolePermissions",
            "CMS.Users",
            "CMS.Roles",
            "CMS.MessageTemplates",
            "CMS.Periods",
            "CMS.Rooms",
            "CMS.ExamTypes",
            "CMS.LeaveTypes",
            "CMS.FeeHeads",
            "CMS.GradeSchemeDetails",
            "CMS.GradeSchemes",
            "CMS.Semesters",
            "CMS.AcademicYears",
            "CMS.InstitutionProfile",
            "CMS.TenantSequences",
            "CMS.TenantInvoices",
            "CMS.TenantSubscriptions"
        ];

        foreach (var tid in ids)
        {
            await using var breakCycle = conn.CreateCommand();
            breakCycle.CommandText = """
                UPDATE CMS.Tenants SET OnboardingRequestId = NULL WHERE TenantId = @Tid;
                UPDATE CMS.TenantOnboardingRequests SET ProvisionedTenantId = NULL WHERE ProvisionedTenantId = @Tid;
                """;
            breakCycle.Parameters.AddWithValue("@Tid", tid);
            await breakCycle.ExecuteNonQueryAsync();

            foreach (var table in childTables)
            {
                await using var delChild = conn.CreateCommand();
                delChild.CommandText = $"DELETE FROM {table} WHERE TenantId = @Tid;";
                delChild.Parameters.AddWithValue("@Tid", tid);
                await delChild.ExecuteNonQueryAsync();
            }

            await using var delTenant = conn.CreateCommand();
            delTenant.CommandText = "DELETE FROM CMS.Tenants WHERE TenantId = @Tid;";
            delTenant.Parameters.AddWithValue("@Tid", tid);
            await delTenant.ExecuteNonQueryAsync();
        }

        foreach (var reqId in reqIds)
        {
            await using var cmd = conn.CreateCommand();
            cmd.CommandText = "DELETE FROM CMS.TenantOnboardingRequests WHERE OnboardingRequestId = @Id;";
            cmd.Parameters.AddWithValue("@Id", reqId);
            await cmd.ExecuteNonQueryAsync();
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing && Directory.Exists(TempStorageRoot))
        {
            try
            {
                Directory.Delete(TempStorageRoot, recursive: true);
            }
            catch
            {
                // Best effort cleanup for temp files
            }
        }
        base.Dispose(disposing);
    }

    public static async Task<SqlConnection> OpenWithFallbackAsync(IConfiguration config, CancellationToken ct = default)
    {
        var primary = config.GetConnectionString("Default")
            ?? throw new InvalidOperationException("ConnectionStrings:Default not configured.");
        var fallback = config.GetConnectionString("Fallback");

        var conn = new SqlConnection(primary);
        try
        {
            await conn.OpenAsync(ct);
            return conn;
        }
        catch (SqlException) when (!string.IsNullOrWhiteSpace(fallback))
        {
            await conn.DisposeAsync();
            var fbConn = new SqlConnection(fallback);
            await fbConn.OpenAsync(ct);
            return fbConn;
        }
    }
}
