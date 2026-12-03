namespace CMS.Models.Core;

/// <summary>
/// Standard server-side paging, sorting, and search parameters passed to stored procedures.
/// </summary>
public class PagedRequest
{
    private int _page = 1;
    private int _pageSize = 20;

    /// <summary>1-based page number (minimum 1).</summary>
    public int Page
    {
        get => _page;
        set => _page = value < 1 ? 1 : value;
    }

    /// <summary>Items per page (clamped to 1..100).</summary>
    public int PageSize
    {
        get => _pageSize;
        set => _pageSize = value < 1 ? 20 : (value > 100 ? 100 : value);
    }

    /// <summary>Optional free-text search filter.</summary>
    public string? Search { get; set; }

    /// <summary>Optional sort column identifier (whitelisted in stored procedures).</summary>
    public string? SortBy { get; set; }

    /// <summary>Sort direction: "asc" or "desc".</summary>
    public string SortDir { get; set; } = "asc";
}

/// <summary>
/// Standard paginated result container returned by list endpoints.
/// </summary>
/// <typeparam name="T">Row DTO type.</typeparam>
public sealed class PagedResult<T>
{
    public IReadOnlyList<T> Items { get; init; } = [];
    public int Page { get; init; }
    public int PageSize { get; init; }
    public int TotalCount { get; init; }
    public int TotalPages => PageSize > 0 ? (int)Math.Ceiling((double)TotalCount / PageSize) : 0;
    public bool HasPreviousPage => Page > 1;
    public bool HasNextPage => Page < TotalPages;
}
