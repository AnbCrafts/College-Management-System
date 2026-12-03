/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_lib.sql
   Purpose     : Library Management stored procedures (Catalog & OPAC search,
                 BookCopies inventory, Book Issue with UPDLOCK & BorrowLimit
                 guard, Book Return with overdue/lost Fine -> StudentFeeDemands
                 billing, Issue Renewals, and Reservations) under CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_LIB_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 14:54:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 14:54:00 IST (anb) - Initial LIB procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_LIB_Book_Issue
      Purpose        : Atomically issues a physical BookCopy to a library
                       Member using UPDLOCK to verify availability (and fulfill
                       matching reservation), checks BorrowLimit, inserts Issues,
                       updates BookCopies.Status = 'Issued', and logs AuditLog.
   2. Parameters     :
      - @CopyId           | INT                   | INPUT  | Physical BookCopyId
      - @MemberId         | INT                   | INPUT  | Borrowing MemberId
      - @DueDate          | DATE                  | INPUT  | Expected return date
      - @RequestingUserId | INT                   | INPUT  | Librarian UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Librarian username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @IssueId          | INT OUTPUT            | OUTPUT | Created IssueId
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.BookCopies (Read, Update)
      - CMS.Members (Read)
      - CMS.Issues (Read, Insert)
      - CMS.Reservations (Read, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_LIB_Book_Issue
    @CopyId           INT,
    @MemberId         INT,
    @DueDate          DATE,
    @RequestingUserId INT,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @IssueId          INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @BookId INT;
    DECLARE @CopyStatus VARCHAR(15);
    DECLARE @BorrowLimit INT;
    DECLARE @OpenIssues INT;
    DECLARE @ActiveResId INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @BookId = BookId, @CopyStatus = Status
        FROM CMS.BookCopies WITH (UPDLOCK, HOLDLOCK)
        WHERE CopyId = @CopyId AND isDeleted = 0 AND active = 1;

        IF @BookId IS NULL
            THROW 50001, 'BookCopy not found.', 1;

        IF @CopyStatus NOT IN ('Available','Reserved')
            THROW 50002, 'COPY_UNAVAILABLE: BookCopy is already issued or lost.', 1;

        IF @CopyStatus = 'Reserved'
        BEGIN
            SELECT TOP (1) @ActiveResId = ReservationId
            FROM CMS.Reservations WITH (UPDLOCK, HOLDLOCK)
            WHERE BookId = @BookId AND MemberId = @MemberId AND Status = 'Active' AND isDeleted = 0
            ORDER BY ReservedOn ASC;

            IF @ActiveResId IS NULL
                THROW 50002, 'COPY_UNAVAILABLE: BookCopy is currently reserved for another member.', 1;

            UPDATE CMS.Reservations
            SET Status = 'Fulfilled', updatedBy = @ActingUserName, updatedAt = @Now,
                correlationId = @CorrelationId, logs = N'Reservation fulfilled on book issue'
            WHERE ReservationId = @ActiveResId;
        END

        SELECT @BorrowLimit = BorrowLimit
        FROM CMS.Members
        WHERE MemberId = @MemberId AND isDeleted = 0 AND active = 1;

        IF @BorrowLimit IS NULL
            THROW 50001, 'Active library member not found.', 1;

        SELECT @OpenIssues = COUNT(1)
        FROM CMS.Issues
        WHERE MemberId = @MemberId AND ReturnDate IS NULL AND isDeleted = 0;

        IF @OpenIssues >= @BorrowLimit
            THROW 50004, 'BORROW_LIMIT_EXCEEDED: Member has reached maximum concurrent borrow limit.', 1;

        INSERT INTO CMS.Issues (
            TenantId,
            CopyId, MemberId, IssueDate, DueDate, RenewCount,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @CopyId, @MemberId, CAST(@Now AS DATE), @DueDate, 0,
            @ActingUserName, @Now, N'Book issued', @CorrelationId
        );
        SET @IssueId = SCOPE_IDENTITY();

        UPDATE CMS.BookCopies
        SET Status = 'Issued', updatedBy = @ActingUserName, updatedAt = @Now,
            correlationId = @CorrelationId, logs = CONCAT(N'Issued via IssueId ', @IssueId)
        WHERE CopyId = @CopyId;

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Issues', CONVERT(NVARCHAR(50), @IssueId), 'Create', NULL,
            CONCAT(N'{"copyId":', @CopyId, N',"memberId":', @MemberId, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Library book issued'
        );

        COMMIT TRANSACTION;

        SELECT @IssueId AS IssueId, @DueDate AS DueDate;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_LIB_Book_Return
      Purpose        : Processes book return or lost/damaged reporting, updates
                       Issues.ReturnDate & BookCopies.Status, computes overdue
                       or replacement fines, inserts Fines and bills StudentFeeDemands
                       (SourceType='LibraryFine') for student members + AuditLog.
   2. Parameters     :
      - @IssueId          | INT                   | INPUT  | Open IssueId
      - @ReturnDate       | DATE NULL             | INPUT  | Return date (default today)
      - @IsLost           | BIT = 0               | INPUT  | 1=Book lost
      - @IsDamaged        | BIT = 0               | INPUT  | 1=Book damaged
      - @DailyFineRate    | DECIMAL(10,2) = 5.00  | INPUT  | Per-day overdue fine INR
      - @PenaltyAmount    | DECIMAL(12,2) = 0.00  | INPUT  | Extra lost/damage charge
      - @RequestingUserId | INT                   | INPUT  | Librarian UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Librarian username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @FineAmount       | DECIMAL(12,2) OUTPUT  | OUTPUT | Total computed fine amount
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Issues (Read, Update)
      - CMS.BookCopies (Read, Update)
      - CMS.Members (Read)
      - CMS.Reservations (Read, Update)
      - CMS.Fines (Insert, Update)
      - CMS.FeeHeads (Read)
      - CMS.AcademicYears (Read)
      - CMS.StudentFeeDemands (Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_LIB_Book_Return
    @IssueId          INT,
    @ReturnDate       DATE = NULL,
    @IsLost           BIT = 0,
    @IsDamaged        BIT = 0,
    @DailyFineRate    DECIMAL(10,2) = 5.00,
    @PenaltyAmount    DECIMAL(12,2) = 0.00,
    @RequestingUserId INT,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @FineAmount       DECIMAL(12,2) OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    IF @ReturnDate IS NULL SET @ReturnDate = CAST(@Now AS DATE);

    DECLARE @CopyId INT;
    DECLARE @BookId INT;
    DECLARE @MemberId INT;
    DECLARE @DueDate DATE;
    DECLARE @ExistingReturn DATE;
    DECLARE @StudentId INT;
    DECLARE @OverdueDays INT;
    DECLARE @Reason VARCHAR(15);
    DECLARE @FineId INT;
    DECLARE @DemandId BIGINT = NULL;

    SET @FineAmount = 0.00;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @CopyId         = i.CopyId,
            @BookId         = bc.BookId,
            @MemberId       = i.MemberId,
            @DueDate        = i.DueDate,
            @ExistingReturn = i.ReturnDate,
            @StudentId      = m.StudentId
        FROM CMS.Issues i WITH (UPDLOCK, HOLDLOCK)
        JOIN CMS.BookCopies bc ON bc.CopyId = i.CopyId
        JOIN CMS.Members m ON m.MemberId = i.MemberId
        WHERE i.IssueId = @IssueId AND i.isDeleted = 0;

        IF @CopyId IS NULL
            THROW 50001, 'Issue record not found.', 1;

        IF @ExistingReturn IS NOT NULL
            THROW 50004, 'Book has already been returned.', 1;

        SET @OverdueDays = CASE WHEN @ReturnDate > @DueDate THEN DATEDIFF(DAY, @DueDate, @ReturnDate) ELSE 0 END;
        SET @FineAmount = CAST((@OverdueDays * @DailyFineRate) + COALESCE(@PenaltyAmount, 0) AS DECIMAL(12,2));
        SET @Reason = CASE WHEN @IsLost = 1 THEN 'Lost' WHEN @IsDamaged = 1 THEN 'Damaged' ELSE 'Overdue' END;

        UPDATE CMS.Issues
        SET ReturnDate = @ReturnDate, updatedBy = @ActingUserName, updatedAt = @Now,
            correlationId = @CorrelationId, logs = CASE WHEN @IsLost = 1 THEN N'Marked lost' ELSE N'Book returned' END
        WHERE IssueId = @IssueId;

        DECLARE @HasPendingRes BIT = CASE
            WHEN @IsLost = 0 AND EXISTS (SELECT 1 FROM CMS.Reservations WHERE BookId = @BookId AND Status = 'Active' AND isDeleted = 0) THEN 1
            ELSE 0
        END;

        UPDATE CMS.BookCopies
        SET Status = CASE WHEN @IsLost = 1 THEN 'Lost' WHEN @HasPendingRes = 1 THEN 'Reserved' ELSE 'Available' END,
            updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId,
            logs = CASE WHEN @IsLost = 1 THEN N'Book marked lost' WHEN @HasPendingRes = 1 THEN N'Held for reservation' ELSE N'Returned to shelf' END
        WHERE CopyId = @CopyId;

        IF @FineAmount > 0
        BEGIN
            INSERT INTO CMS.Fines (TenantId, IssueId, Reason, Amount, Status, createdBy, createdAt, logs, correlationId)
            VALUES (@TenantId,
            @IssueId, @Reason, @FineAmount, CASE WHEN @StudentId IS NOT NULL THEN 'Billed' ELSE 'Pending' END, @ActingUserName, @Now, N'Library fine assessed', @CorrelationId);
            SET @FineId = SCOPE_IDENTITY();

            IF @StudentId IS NOT NULL
            BEGIN
                DECLARE @FeeHeadId INT = (SELECT TOP (1) FeeHeadId FROM CMS.FeeHeads WHERE Code = N'LIBRARY-FINE' AND isDeleted = 0);
                DECLARE @ActiveYearId INT = (SELECT TOP (1) AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0);

                IF @FeeHeadId IS NOT NULL AND @ActiveYearId IS NOT NULL
                BEGIN
                    INSERT INTO CMS.StudentFeeDemands (
                        TenantId,
                        StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term,
                        SourceType, SourceEntityId, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status,
                        createdBy, createdAt, logs, correlationId
                    )
                    VALUES (
                        @TenantId,
                        @StudentId, NULL, @FeeHeadId, @ActiveYearId, 1,
                        'LibraryFine', @FineId, @FineAmount, 0, 0, 0, DATEADD(DAY, 7, @ReturnDate), 'Pending',
                        @ActingUserName, @Now, CONCAT(N'Billed from Library FineId ', @FineId), @CorrelationId
                    );
                    SET @DemandId = SCOPE_IDENTITY();

                    UPDATE CMS.Fines SET DemandId = @DemandId WHERE FineId = @FineId;
                END
            END
        END

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Issues', CONVERT(NVARCHAR(50), @IssueId), 'Update', NULL,
            CONCAT(N'{"returnDate":"', CONVERT(VARCHAR(10), @ReturnDate, 23), N'","fineAmount":', @FineAmount, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Library book returned'
        );

        COMMIT TRANSACTION;

        SELECT @IssueId AS IssueId, @FineAmount AS FineAmount, @DemandId AS DemandId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_LIB_Catalog_Manage
      Purpose        : Provides paged OPAC availability search, book + copy
                       detail lookup, and CRUD for CMS.Books & CMS.BookCopies
                       with AuditLog (FR-LIB-01/04).
   2. Parameters     :
      - @Action           | VARCHAR(20)           | INPUT  | SearchOpac/GetBookDetail/UpsertBook/DeleteBook/UpsertCopy/DeleteCopy
      - @BookId           | INT NULL OUTPUT       | IN/OUT | BookId PK
      - @CopyId           | INT NULL OUTPUT       | IN/OUT | CopyId PK
      - @Search           | NVARCHAR(100) NULL    | INPUT  | Title/Author/ISBN/Barcode search
      - @Category         | NVARCHAR(80) NULL     | INPUT  | Category filter
      - @AvailableOnly    | BIT = 0               | INPUT  | Filter books with >= 1 Available copy
      - @Isbn             | NVARCHAR(20) NULL     | INPUT  | Book ISBN
      - @Title            | NVARCHAR(250) NULL    | INPUT  | Book/Journal title
      - @Author           | NVARCHAR(200) NULL    | INPUT  | Author name
      - @Publisher        | NVARCHAR(150) NULL    | INPUT  | Publisher name
      - @Edition          | NVARCHAR(30) NULL     | INPUT  | Edition string
      - @Type             | VARCHAR(15) NULL      | INPUT  | Book or Journal
      - @Barcode          | NVARCHAR(50) NULL     | INPUT  | Physical copy barcode
      - @RackLocation     | NVARCHAR(50) NULL     | INPUT  | Shelf/rack location
      - @CopyStatus       | VARCHAR(15) NULL      | INPUT  | Available/Issued/Lost/Reserved
      - @RowVer           | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @PageNo           | INT = 1               | INPUT  | 1-based page number
      - @PageSize         | INT = 20              | INPUT  | Page size (1..100)
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TotalCount       | INT OUTPUT            | OUTPUT | Total matching books for SearchOpac
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Books (Read, Insert, Update)
      - CMS.BookCopies (Read, Insert, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_LIB_Catalog_Manage
    @Action           VARCHAR(20),
    @BookId           INT = NULL OUTPUT,
    @CopyId           INT = NULL OUTPUT,
    @Search           NVARCHAR(100) = NULL,
    @Category         NVARCHAR(80) = NULL,
    @AvailableOnly    BIT = 0,
    @Isbn             NVARCHAR(20) = NULL,
    @Title            NVARCHAR(250) = NULL,
    @Author           NVARCHAR(200) = NULL,
    @Publisher        NVARCHAR(150) = NULL,
    @Edition          NVARCHAR(30) = NULL,
    @Type             VARCHAR(15) = 'Book',
    @Barcode          NVARCHAR(50) = NULL,
    @RackLocation     NVARCHAR(50) = NULL,
    @CopyStatus       VARCHAR(15) = 'Available',
    @RowVer           BINARY(8) = NULL,
    @PageNo           INT = 1,
    @PageSize         INT = 20,
    @RequestingUserId INT = 1,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @TotalCount       INT = 0 OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Action = 'SearchOpac'
    BEGIN
        IF @PageNo < 1 SET @PageNo = 1;
        IF @PageSize < 1 OR @PageSize > 100 SET @PageSize = 20;

        ;WITH BookCounts AS (
            SELECT
                b.BookId, b.Isbn, b.Title, b.Author, b.Publisher, b.Category, b.Edition, b.[Type],
                COUNT(bc.CopyId) AS TotalCopies,
                SUM(CASE WHEN bc.Status = 'Available' THEN 1 ELSE 0 END) AS AvailableCopies
            FROM CMS.Books b
            LEFT JOIN CMS.BookCopies bc ON bc.BookId = b.BookId AND bc.isDeleted = 0
            WHERE b.isDeleted = 0
              AND (@Category IS NULL OR b.Category = @Category)
              AND (
                  @Search IS NULL
                  OR b.Title LIKE N'%' + @Search + N'%'
                  OR b.Author LIKE N'%' + @Search + N'%'
                  OR b.Isbn LIKE N'%' + @Search + N'%'
                  OR b.Publisher LIKE N'%' + @Search + N'%'
              )
            GROUP BY b.BookId, b.Isbn, b.Title, b.Author, b.Publisher, b.Category, b.Edition, b.[Type]
            HAVING @AvailableOnly = 0 OR SUM(CASE WHEN bc.Status = 'Available' THEN 1 ELSE 0 END) > 0
        )
        SELECT @TotalCount = COUNT(1) FROM BookCounts;

        ;WITH BookCounts AS (
            SELECT
                b.BookId, b.Isbn, b.Title, b.Author, b.Publisher, b.Category, b.Edition, b.[Type],
                COUNT(bc.CopyId) AS TotalCopies,
                SUM(CASE WHEN bc.Status = 'Available' THEN 1 ELSE 0 END) AS AvailableCopies
            FROM CMS.Books b
            LEFT JOIN CMS.BookCopies bc ON bc.BookId = b.BookId AND bc.isDeleted = 0
            WHERE b.isDeleted = 0
              AND (@Category IS NULL OR b.Category = @Category)
              AND (
                  @Search IS NULL
                  OR b.Title LIKE N'%' + @Search + N'%'
                  OR b.Author LIKE N'%' + @Search + N'%'
                  OR b.Isbn LIKE N'%' + @Search + N'%'
                  OR b.Publisher LIKE N'%' + @Search + N'%'
              )
            GROUP BY b.BookId, b.Isbn, b.Title, b.Author, b.Publisher, b.Category, b.Edition, b.[Type]
            HAVING @AvailableOnly = 0 OR SUM(CASE WHEN bc.Status = 'Available' THEN 1 ELSE 0 END) > 0
        )
        SELECT BookId, Isbn, Title, Author, Publisher, Category, Edition, [Type], TotalCopies, AvailableCopies
        FROM BookCounts
        ORDER BY Title ASC
        OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        RETURN;
    END;

    IF @Action = 'GetBookDetail'
    BEGIN
        SELECT * FROM CMS.Books WHERE BookId = @BookId AND isDeleted = 0;
        SELECT CopyId, BookId, Barcode, RackLocation, Status, rowVersion
        FROM CMS.BookCopies WHERE BookId = @BookId AND isDeleted = 0 ORDER BY Barcode;
        RETURN;
    END;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'UpsertBook'
        BEGIN
            IF @BookId IS NULL
            BEGIN
                INSERT INTO CMS.Books (TenantId, Isbn, Title, Author, Publisher, Category, Edition, [Type], createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @Isbn, @Title, @Author, @Publisher, @Category, @Edition, @Type, @ActingUserName, @Now, N'Book cataloged', @CorrelationId);
                SET @BookId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.Books
                SET Isbn = @Isbn, Title = @Title, Author = @Author, Publisher = @Publisher,
                    Category = @Category, Edition = @Edition, [Type] = @Type,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Book updated'
                WHERE BookId = @BookId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'Book not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteBook'
        BEGIN
            UPDATE CMS.Books SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE BookId = @BookId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Book not found.', 1;
        END
        ELSE IF @Action = 'UpsertCopy'
        BEGIN
            IF @CopyId IS NULL
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.BookCopies WHERE Barcode = @Barcode AND isDeleted = 0)
                    THROW 50002, 'Duplicate book copy barcode.', 1;
                INSERT INTO CMS.BookCopies (TenantId, BookId, Barcode, RackLocation, Status, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @BookId, @Barcode, @RackLocation, COALESCE(@CopyStatus, 'Available'), @ActingUserName, @Now, N'Book copy added', @CorrelationId);
                SET @CopyId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.BookCopies
                SET Barcode = @Barcode, RackLocation = @RackLocation, Status = COALESCE(@CopyStatus, Status),
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Book copy updated'
                WHERE CopyId = @CopyId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or BookCopy not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteCopy'
        BEGIN
            UPDATE CMS.BookCopies SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE CopyId = @CopyId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'BookCopy not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported Library catalog action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Books', CONVERT(NVARCHAR(50), COALESCE(@BookId, @CopyId)), CASE WHEN @Action LIKE 'Delete%' THEN 'Delete' ELSE 'Update' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Library ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_LIB_Issue_RenewAndQuery
      Purpose        : Renews an open book issue (checking max renewals and
                       active reservation queue), lists member issues, or lists
                       library fines scoped by role (FR-LIB-02/03).
   2. Parameters     :
      - @Action           | VARCHAR(20)           | INPUT | Renew / ListMemberIssues / ListFines
      - @IssueId          | INT NULL              | INPUT | Target IssueId for Renew
      - @MemberId         | INT NULL              | INPUT | Filter MemberId
      - @StatusFilter     | VARCHAR(15) NULL      | INPUT | Fine status filter
      - @MaxRenewals      | TINYINT = 2           | INPUT | Max renewal count
      - @ExtendDays       | INT = 14              | INPUT | Days added on renewal
      - @RequestingUserId | INT                   | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Issues (Read, Update)
      - CMS.BookCopies (Read)
      - CMS.Books (Read)
      - CMS.Members (Read)
      - CMS.Reservations (Read)
      - CMS.Fines (Read)
      - CMS.Users (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_LIB_Issue_RenewAndQuery
    @Action           VARCHAR(20),
    @IssueId          INT = NULL,
    @MemberId         INT = NULL,
    @StatusFilter     VARCHAR(15) = NULL,
    @MaxRenewals      TINYINT = 2,
    @ExtendDays       INT = 14,
    @RequestingUserId INT = 1,
    @RequestingRole   VARCHAR(10) = 'LIB',
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @LinkedEntityId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @Action = 'ListMemberIssues'
    BEGIN
        SELECT
            i.IssueId, i.CopyId, bc.Barcode, b.BookId, b.Title, b.Author,
            i.MemberId, i.IssueDate, i.DueDate, i.ReturnDate, i.RenewCount
        FROM CMS.Issues i
        JOIN CMS.BookCopies bc ON bc.CopyId = i.CopyId
        JOIN CMS.Books b ON b.BookId = bc.BookId
        JOIN CMS.Members m ON m.MemberId = i.MemberId
        WHERE i.isDeleted = 0
          AND (@MemberId IS NULL OR i.MemberId = @MemberId)
          AND (
              @RequestingRole IN ('LIB','SA','MG')
              OR (@RequestingRole = 'STU' AND m.StudentId = @LinkedEntityId)
              OR (@RequestingRole = 'FAC' AND m.EmployeeId = @LinkedEntityId)
          )
        ORDER BY CASE WHEN i.ReturnDate IS NULL THEN 0 ELSE 1 END, i.DueDate ASC;
        RETURN;
    END;

    IF @Action = 'ListFines'
    BEGIN
        SELECT
            f.FineId, f.IssueId, b.Title AS BookTitle, m.MemberId, m.MemberType, m.StudentId,
            f.Reason, f.Amount, f.DemandId, f.Status, f.createdAt
        FROM CMS.Fines f
        JOIN CMS.Issues i ON i.IssueId = f.IssueId
        JOIN CMS.BookCopies bc ON bc.CopyId = i.CopyId
        JOIN CMS.Books b ON b.BookId = bc.BookId
        JOIN CMS.Members m ON m.MemberId = i.MemberId
        WHERE f.isDeleted = 0
          AND (@MemberId IS NULL OR m.MemberId = @MemberId)
          AND (@StatusFilter IS NULL OR f.Status = @StatusFilter)
          AND (
              @RequestingRole IN ('LIB','ACC','SA','MG')
              OR (@RequestingRole = 'STU' AND m.StudentId = @LinkedEntityId)
              OR (@RequestingRole = 'PAR' AND EXISTS (
                  SELECT 1 FROM CMS.StudentGuardians sg
                  JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
                  WHERE sg.StudentId = m.StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
              ))
          )
        ORDER BY f.createdAt DESC;
        RETURN;
    END;

    IF @Action <> 'Renew'
        THROW 50004, 'Unsupported IssueRenewAndQuery action.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @BookId INT;
        DECLARE @RenewCount TINYINT;
        DECLARE @DueDate DATE;
        DECLARE @ReturnDate DATE;
        DECLARE @IssueMemberId INT;

        SELECT
            @BookId        = bc.BookId,
            @RenewCount    = i.RenewCount,
            @DueDate       = i.DueDate,
            @ReturnDate    = i.ReturnDate,
            @IssueMemberId = i.MemberId
        FROM CMS.Issues i WITH (UPDLOCK, HOLDLOCK)
        JOIN CMS.BookCopies bc ON bc.CopyId = i.CopyId
        WHERE i.IssueId = @IssueId AND i.isDeleted = 0;

        IF @BookId IS NULL THROW 50001, 'Issue not found.', 1;
        IF @ReturnDate IS NOT NULL THROW 50004, 'Cannot renew an already returned issue.', 1;
        IF @RenewCount >= @MaxRenewals THROW 50004, 'MAX_RENEWALS_REACHED: Maximum renewals reached.', 1;
        IF EXISTS (SELECT 1 FROM CMS.Reservations WHERE BookId = @BookId AND MemberId <> @IssueMemberId AND Status = 'Active' AND isDeleted = 0)
            THROW 50004, 'BOOK_RESERVED: Cannot renew while another member holds an active reservation.', 1;

        DECLARE @NewDueDate DATE = DATEADD(DAY, @ExtendDays, @DueDate);

        UPDATE CMS.Issues
        SET DueDate = @NewDueDate, RenewCount = @RenewCount + 1,
            updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId,
            logs = CONCAT(N'Renewed #', @RenewCount + 1)
        WHERE IssueId = @IssueId;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Issues', CONVERT(NVARCHAR(50), @IssueId), 'Update', NULL,
                CONCAT(N'{"newDueDate":"', CONVERT(VARCHAR(10), @NewDueDate, 23), N'"}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Library issue renewed');

        COMMIT TRANSACTION;

        SELECT @IssueId AS IssueId, @NewDueDate AS DueDate, @RenewCount + 1 AS RenewCount;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_LIB_Reservation_Manage
      Purpose        : Lists, creates (preventing duplicate active holds), or
                       cancels library book Reservations + AuditLog (FR-LIB-04).
   2. Parameters     :
      - @Action           | VARCHAR(15)           | INPUT  | List / Create / Cancel
      - @ReservationId    | INT NULL OUTPUT       | IN/OUT | ReservationId PK
      - @BookId           | INT NULL              | INPUT  | Target BookId
      - @MemberId         | INT NULL              | INPUT  | Reserving MemberId
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Reservations (Read, Insert, Update)
      - CMS.Books (Read)
      - CMS.Members (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_LIB_Reservation_Manage
    @Action           VARCHAR(15),
    @ReservationId    INT = NULL OUTPUT,
    @BookId           INT = NULL,
    @MemberId         INT = NULL,
    @RequestingUserId INT = 1,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Action = 'List'
    BEGIN
        SELECT
            r.ReservationId, r.BookId, b.Title, b.Author, r.MemberId, m.MemberType,
            r.ReservedOn, r.Status
        FROM CMS.Reservations r
        JOIN CMS.Books b ON b.BookId = r.BookId
        JOIN CMS.Members m ON m.MemberId = r.MemberId
        WHERE r.isDeleted = 0
          AND (@BookId IS NULL OR r.BookId = @BookId)
          AND (@MemberId IS NULL OR r.MemberId = @MemberId)
        ORDER BY r.ReservedOn ASC;
        RETURN;
    END;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Create'
        BEGIN
            IF EXISTS (
                SELECT 1 FROM CMS.Reservations
                WHERE BookId = @BookId AND MemberId = @MemberId AND Status = 'Active' AND isDeleted = 0
            )
                THROW 50002, 'Active reservation already exists for this book and member.', 1;

            INSERT INTO CMS.Reservations (TenantId, BookId, MemberId, ReservedOn, Status, createdBy, createdAt, logs, correlationId)
            VALUES (@TenantId,
            @BookId, @MemberId, @Now, 'Active', @ActingUserName, @Now, N'Book reserved', @CorrelationId);
            SET @ReservationId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'Cancel'
        BEGIN
            UPDATE CMS.Reservations
            SET Status = 'Cancelled', updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Reservation cancelled'
            WHERE ReservationId = @ReservationId AND Status = 'Active' AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Active reservation not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported Reservation action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Reservations', CONVERT(NVARCHAR(50), @ReservationId), CASE WHEN @Action = 'Create' THEN 'Create' ELSE 'Update' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Reservation ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
