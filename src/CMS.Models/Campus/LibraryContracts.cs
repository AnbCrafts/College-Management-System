namespace CMS.Models.Library;

public sealed class LibraryBookOpacDto
{
    public int BookId { get; set; }
    public string? Isbn { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Author { get; set; } = string.Empty;
    public string? Publisher { get; set; }
    public string Category { get; set; } = string.Empty;
    public string? Edition { get; set; }
    public string Type { get; set; } = "Book";
    public int TotalCopies { get; set; }
    public int AvailableCopies { get; set; }
}

public sealed class LibraryBookCopyDto
{
    public int CopyId { get; set; }
    public int BookId { get; set; }
    public string Barcode { get; set; } = string.Empty;
    public string RackLocation { get; set; } = string.Empty;
    public string Status { get; set; } = "Available";
    public byte[]? RowVersion { get; set; }
}

public sealed class LibraryBookDetailDto
{
    public Books Book { get; set; } = new();
    public List<LibraryBookCopyDto> Copies { get; set; } = [];
}

public sealed class BookUpsertRequest
{
    public int? BookId { get; set; }
    public string? Isbn { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Author { get; set; } = string.Empty;
    public string? Publisher { get; set; }
    public string Category { get; set; } = "Computer Science";
    public string? Edition { get; set; }
    public string Type { get; set; } = "Book";
}

public sealed class BookCopyUpsertRequest
{
    public int? CopyId { get; set; }
    public int BookId { get; set; }
    public string Barcode { get; set; } = string.Empty;
    public string RackLocation { get; set; } = string.Empty;
    public string CopyStatus { get; set; } = "Available";
    public byte[]? RowVersion { get; set; }
}

public sealed class BookIssueRequest
{
    public int CopyId { get; set; }
    public int MemberId { get; set; }
    public DateTime DueDate { get; set; } = DateTime.UtcNow.Date.AddDays(14);
}

public sealed class BookIssueCreatedDto
{
    public int IssueId { get; set; }
    public DateTime DueDate { get; set; }
}

public sealed class BookReturnRequest
{
    public DateTime? ReturnDate { get; set; }
    public bool IsLost { get; set; }
    public bool IsDamaged { get; set; }
    public decimal DailyFineRate { get; set; } = 5.00m;
    public decimal PenaltyAmount { get; set; } = 0.00m;
}

public sealed class BookReturnResultDto
{
    public int IssueId { get; set; }
    public decimal FineAmount { get; set; }
    public long? DemandId { get; set; }
}

public sealed class LibraryIssueDto
{
    public int IssueId { get; set; }
    public int CopyId { get; set; }
    public string Barcode { get; set; } = string.Empty;
    public int BookId { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Author { get; set; } = string.Empty;
    public int MemberId { get; set; }
    public DateTime IssueDate { get; set; }
    public DateTime DueDate { get; set; }
    public DateTime? ReturnDate { get; set; }
    public byte RenewCount { get; set; }
}

public sealed class LibraryFineDto
{
    public int FineId { get; set; }
    public int IssueId { get; set; }
    public string BookTitle { get; set; } = string.Empty;
    public int MemberId { get; set; }
    public string MemberType { get; set; } = string.Empty;
    public int? StudentId { get; set; }
    public string Reason { get; set; } = string.Empty;
    public decimal Amount { get; set; }
    public long? DemandId { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; }
}

public sealed class LibraryReservationDto
{
    public int ReservationId { get; set; }
    public int BookId { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Author { get; set; } = string.Empty;
    public int MemberId { get; set; }
    public string MemberType { get; set; } = string.Empty;
    public DateTime ReservedOn { get; set; }
    public string Status { get; set; } = string.Empty;
}

public sealed class CreateReservationRequest
{
    public int BookId { get; set; }
    public int MemberId { get; set; }
}
