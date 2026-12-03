using CMS.Models.Core;

namespace CMS.Models.Library;

public class Books : AuditableDto
{
    public int BookId { get; set; }
    public string? Isbn { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Author { get; set; } = string.Empty;
    public string? Publisher { get; set; }
    public string Category { get; set; } = string.Empty;
    public string? Edition { get; set; }
}

public class BookCopies : AuditableDto
{
    public int CopyId { get; set; }
    public int BookId { get; set; }
    public string Barcode { get; set; } = string.Empty;
    public string RackLocation { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
}

public class Members : AuditableDto
{
    public int MemberId { get; set; }
    public string MemberType { get; set; } = string.Empty;
    public int? StudentId { get; set; }
    public int? EmployeeId { get; set; }
    public int BorrowLimit { get; set; }
}

public class Issues : AuditableDto
{
    public int IssueId { get; set; }
    public int CopyId { get; set; }
    public int MemberId { get; set; }
    public DateTime IssueDate { get; set; }
    public DateTime DueDate { get; set; }
    public DateTime? ReturnDate { get; set; }
    public byte RenewCount { get; set; }
}

public class Reservations : AuditableDto
{
    public int ReservationId { get; set; }
    public int BookId { get; set; }
    public int MemberId { get; set; }
    public DateTime ReservedOn { get; set; }
    public string Status { get; set; } = string.Empty;
}

public class Fines : AuditableDto
{
    public int FineId { get; set; }
    public int IssueId { get; set; }
    public string Reason { get; set; } = string.Empty;
    public decimal Amount { get; set; }
    public long? DemandId { get; set; }
    public string Status { get; set; } = string.Empty;
}
