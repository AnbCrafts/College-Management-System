namespace CMS.Models.Core;

/// <summary>
/// Per-request multi-tenant execution context resolved from JWT claims, host subdomain, or platform scope.
/// </summary>
public interface ITenantContext
{
    int TenantId { get; }
    string? TenantSlug { get; }
    string? CollegeCode { get; }
    bool IsPlatformContext { get; }
    int MaxStudents { get; }
    int MaxStaff { get; }
    int MaxStorageMb { get; }
    IReadOnlyCollection<string> EnabledModules { get; }
    bool HasModule(string moduleCode);
    void SetTenant(int tenantId, string? slug = null, string? collegeCode = null, int maxStudents = 0, int maxStaff = 0, int maxStorageMb = 0, IEnumerable<string>? enabledModules = null);
    void SetPlatformMode();
}

public sealed class TenantContext : ITenantContext
{
    private readonly HashSet<string> _modules = new(StringComparer.OrdinalIgnoreCase);

    public int TenantId { get; private set; }
    public string? TenantSlug { get; private set; }
    public string? CollegeCode { get; private set; }
    public bool IsPlatformContext { get; private set; }
    public int MaxStudents { get; private set; }
    public int MaxStaff { get; private set; }
    public int MaxStorageMb { get; private set; }
    public IReadOnlyCollection<string> EnabledModules => _modules;

    public bool HasModule(string moduleCode) =>
        IsPlatformContext || _modules.Count == 0 || _modules.Contains(moduleCode);

    public void SetTenant(
        int tenantId,
        string? slug = null,
        string? collegeCode = null,
        int maxStudents = 0,
        int maxStaff = 0,
        int maxStorageMb = 0,
        IEnumerable<string>? enabledModules = null)
    {
        TenantId = tenantId;
        TenantSlug = slug;
        CollegeCode = collegeCode;
        IsPlatformContext = false;
        MaxStudents = maxStudents;
        MaxStaff = maxStaff;
        MaxStorageMb = maxStorageMb;
        _modules.Clear();
        if (enabledModules is not null)
        {
            foreach (var m in enabledModules)
            {
                if (!string.IsNullOrWhiteSpace(m))
                    _modules.Add(m.Trim());
            }
        }
    }

    public void SetPlatformMode()
    {
        TenantId = 0;
        TenantSlug = null;
        CollegeCode = null;
        IsPlatformContext = true;
        _modules.Clear();
    }
}
