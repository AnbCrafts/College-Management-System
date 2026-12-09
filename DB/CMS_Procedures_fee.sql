/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_fee.sql
   Purpose     : Fees, Finance & Idempotency stored procedures (FeeStructures,
                 Demands generation/query, Unified Counter & Online Payments,
                 Webhook reconciliation, Concessions, LateFeeRules, Reminders,
                 Refunds, Tally/MIS Exports, and API IdempotencyKeys) under CMS.
   Standards   :
     - Schema: CMS (CMS.usp_FEE_*, CMS.usp_SYS_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 14:51:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 14:51:00 IST (anb) - Initial FEE procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_Demand_CreateManual
      Purpose        : Inserts a single manual/miscellaneous fee demand row for
                       a specific student + AuditLog entry.
   2. Parameters     :
      - @StudentId        | INT                   | INPUT  | Target StudentId
      - @FeeHeadId        | INT                   | INPUT  | Target FeeHeadId
      - @AcademicYearId   | INT                   | INPUT  | Target AcademicYearId
      - @Term             | TINYINT               | INPUT  | Term / Semester number
      - @Amount           | DECIMAL(12,2)         | INPUT  | Demand amount (> 0)
      - @DueDate          | DATE                  | INPUT  | Payment due date
      - @SourceType       | VARCHAR(20)           | INPUT  | Misc / LibraryFine / etc.
      - @Remarks          | NVARCHAR(500) NULL    | INPUT  | Optional demand note
      - @RequestingUserId | INT                   | INPUT  | Accountant UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Accountant username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @DemandId         | BIGINT OUTPUT         | OUTPUT | Newly created DemandId
      - @TenantId         | INT NULL              | INPUT  | Owning college TenantId
   3. Created On     : 2026-12-09 12:55:00 IST
      Created By     : anb
      Last Updated   : 2026-12-09 12:55:00 IST
   4. Related Tables Used :
      - CMS.Students (Read)
      - CMS.FeeHeads (Read)
      - CMS.AcademicYears (Read)
      - CMS.StudentFeeDemands (Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_Demand_CreateManual
    @StudentId        INT,
    @FeeHeadId        INT,
    @AcademicYearId   INT,
    @Term             TINYINT,
    @Amount           DECIMAL(12,2),
    @DueDate          DATE,
    @SourceType       VARCHAR(20) = 'Misc',
    @Remarks          NVARCHAR(500) = NULL,
    @RequestingUserId INT,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @DemandId         BIGINT OUTPUT,
    @TenantId         INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;

    IF @Amount IS NULL OR @Amount <= 0
        THROW 50004, 'Fee amount must be greater than zero.', 1;
    IF @Term < 1 OR @Term > 12
        THROW 50004, 'Term/Semester must be between 1 and 12.', 1;
    IF @SourceType NOT IN ('FeeStructure','LibraryFine','HostelMess','Transport','LateFee','Misc')
        SET @SourceType = 'Misc';
    IF NOT EXISTS (SELECT 1 FROM CMS.Students WHERE StudentId = @StudentId AND isDeleted = 0)
        THROW 50001, 'Student not found.', 1;
    IF NOT EXISTS (SELECT 1 FROM CMS.FeeHeads WHERE FeeHeadId = @FeeHeadId AND isDeleted = 0)
        THROW 50001, 'Fee head not found.', 1;
    IF NOT EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE AcademicYearId = @AcademicYearId AND isDeleted = 0)
        THROW 50001, 'Academic year not found.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    SET @DemandId = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO CMS.StudentFeeDemands (
            TenantId,
            StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term,
            SourceType, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @StudentId, NULL, @FeeHeadId, @AcademicYearId, @Term,
            @SourceType, @Amount, 0.00, 0.00, 0.00, @DueDate, 'Pending',
            @ActingUserName, @Now, COALESCE(NULLIF(LTRIM(RTRIM(@Remarks)), N''), CONCAT(N'Manual fee demand for Term ', @Term)), @CorrelationId
        );

        SET @DemandId = SCOPE_IDENTITY();

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'StudentFeeDemands', CONVERT(NVARCHAR(50), @DemandId), 'Create', NULL,
            CONCAT(N'{"studentId":', @StudentId, N',"feeHeadId":', @FeeHeadId, N',"term":', @Term, N',"amount":', @Amount, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(NULLIF(LTRIM(RTRIM(@Remarks)), N''), N'Manual fee demand created')
        );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_Demand_Generate
      Purpose        : Bulk generates StudentFeeDemands for active students in
                       a Program, AcademicYear, and Term from FeeStructureDetails,
                       skipping already-generated structure demands + AuditLog.
   2. Parameters     :
      - @AcademicYearId   | INT                   | INPUT  | Target AcademicYearId
      - @ProgramId        | INT                   | INPUT  | Target ProgramId
      - @Term             | TINYINT               | INPUT  | Term / installment index
      - @RequestingUserId | INT                   | INPUT  | Accountant UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Accountant username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @DemandsCreated   | INT OUTPUT            | OUTPUT | Count of newly created demands
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Students (Read)
      - CMS.Applications (Read)
      - CMS.FeeStructures (Read)
      - CMS.FeeStructureDetails (Read)
      - CMS.StudentFeeDemands (Read, Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_Demand_Generate
    @AcademicYearId   INT,
    @ProgramId        INT,
    @Term             TINYINT,
    @RequestingUserId INT,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @DemandsCreated   INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    SET @DemandsCreated = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO CMS.StudentFeeDemands (
            TenantId,
            StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term,
            SourceType, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status,
            createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            s.StudentId,
            fsd.FeeStructureDetailId,
            fsd.FeeHeadId,
            @AcademicYearId,
            @Term,
            'FeeStructure',
            fsd.Amount,
            0.00,
            0.00,
            0.00,
            fsd.DueDate,
            'Pending',
            @ActingUserName,
            @Now,
            CONCAT(N'Generated for term ', @Term),
            @CorrelationId
        FROM CMS.Students s
        LEFT JOIN CMS.Applications app ON app.ApplicationId = s.ApplicationId AND app.isDeleted = 0
        CROSS APPLY (
            SELECT TOP (1) fs.FeeStructureId
            FROM CMS.FeeStructures fs
            WHERE fs.ProgramId = s.ProgramId
              AND fs.AcademicYearId = @AcademicYearId
              AND fs.YearNo = CAST(CEILING(s.CurrentSemesterNo / 2.0) AS TINYINT)
              AND fs.isDeleted = 0 AND fs.active = 1
              AND (fs.Category = COALESCE(app.Category, N'GEN') OR fs.Category = N'GEN')
            ORDER BY CASE WHEN fs.Category = COALESCE(app.Category, N'GEN') THEN 0 ELSE 1 END
        ) matchedFs
        JOIN CMS.FeeStructureDetails fsd
          ON fsd.FeeStructureId = matchedFs.FeeStructureId AND fsd.Term = @Term AND fsd.isDeleted = 0
        WHERE s.ProgramId = @ProgramId
          AND s.Status = 'Active'
          AND s.isDeleted = 0
          AND NOT EXISTS (
              SELECT 1 FROM CMS.StudentFeeDemands d
              WHERE d.StudentId = s.StudentId
                AND d.FeeHeadId = fsd.FeeHeadId
                AND d.AcademicYearId = @AcademicYearId
                AND d.Term = @Term
                AND d.FeeStructureDetailId IS NOT NULL
                AND d.isDeleted = 0
          );

        SET @DemandsCreated = @@ROWCOUNT;

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'StudentFeeDemands', CONCAT(@AcademicYearId, N'-', @ProgramId, N'-T', @Term), 'Create', NULL,
            CONCAT(N'{"demandsCreated":', @DemandsCreated, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Bulk fee demands generated'
        );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_Payment_Insert
      Purpose        : Atomically records a counter (Cash/Cheque/DD) or online
                       Pending payment order, validates ownership & allocations
                       against StudentFeeDemands (RowVersion/UPDLOCK), generates
                       ReceiptNo via CMS.Seq_ReceiptNo, enforces IdempotencyKey,
                       queues FEE_RECEIPT notification, and writes AuditLog.
   2. Parameters     :
      - @StudentId        | INT NULL              | INPUT  | StudentId (NULL for app fee)
      - @ApplicationId    | INT NULL              | INPUT  | ApplicationId (for admission fee)
      - @Amount           | DECIMAL(12,2)         | INPUT  | Total payment amount (> 0)
      - @Mode             | VARCHAR(15)           | INPUT  | Cash / Cheque / DD / Online
      - @GatewayOrderId   | NVARCHAR(100) NULL    | INPUT  | PG order ID (for Online)
      - @GatewayTxnId     | NVARCHAR(100) NULL    | INPUT  | PG txn ID if immediate
      - @IdempotencyKey   | NVARCHAR(100) NULL    | INPUT  | Client Idempotency-Key
      - @AllocationsJson  | NVARCHAR(MAX) NULL    | INPUT  | JSON [{demandId, amount}]
      - @RequestingUserId | INT NULL              | INPUT  | Acting UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT  | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Acting username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @PaymentId        | BIGINT OUTPUT         | OUTPUT | Created/replayed PaymentId
      - @ReceiptNo        | NVARCHAR(30) OUTPUT   | OUTPUT | Generated/replayed ReceiptNo
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Payments (Read, Insert)
      - CMS.PaymentDetails (Insert)
      - CMS.StudentFeeDemands (Read, Update)
      - CMS.AcademicYears (Read)
      - CMS.Users (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Notifications (Read, Insert)
      - CMS.AuditLog (Insert)
      - CMS.Seq_ReceiptNo (Sequence)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_Payment_Insert
    @StudentId        INT = NULL,
    @ApplicationId    INT = NULL,
    @Amount           DECIMAL(12,2),
    @Mode             VARCHAR(15),
    @GatewayOrderId   NVARCHAR(100) = NULL,
    @GatewayTxnId     NVARCHAR(100) = NULL,
    @IdempotencyKey   NVARCHAR(100) = NULL,
    @AllocationsJson  NVARCHAR(MAX) = NULL,
    @RequestingUserId INT = NULL,
    @RequestingRole   VARCHAR(10) = 'ACC',
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @PaymentId        BIGINT OUTPUT,
    @ReceiptNo        NVARCHAR(30) OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Amount IS NULL OR @Amount <= 0
        THROW 50004, 'Payment amount must be greater than zero.', 1;

    IF @Mode NOT IN ('Cash','Cheque','DD','Online')
        THROW 50004, 'Invalid payment mode.', 1;

    IF @Mode IN ('Cash','Cheque','DD') AND @RequestingRole NOT IN ('ACC','SA')
        THROW 50003, 'Forbidden: only Accountant can collect counter payments.', 1;

    IF @StudentId IS NULL AND @ApplicationId IS NULL
        THROW 50004, 'Either StudentId or ApplicationId must be provided.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @LinkedEntityId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @StudentId IS NOT NULL AND @RequestingRole IN ('STU','PAR')
    BEGIN
        IF NOT (
            (@RequestingRole = 'STU' AND @StudentId = @LinkedEntityId)
            OR (@RequestingRole = 'PAR' AND EXISTS (
                SELECT 1 FROM CMS.StudentGuardians sg
                JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
                WHERE sg.StudentId = @StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
            ))
        )
            THROW 50003, 'Forbidden: cannot pay fees for an unowned student.', 1;
    END

    -- Return existing payment if IdempotencyKey already recorded
    IF @IdempotencyKey IS NOT NULL
    BEGIN
        SELECT @PaymentId = PaymentId, @ReceiptNo = ReceiptNo
        FROM CMS.Payments
        WHERE IdempotencyKey = @IdempotencyKey AND isDeleted = 0;

        IF @PaymentId IS NOT NULL
        BEGIN
            SELECT PaymentId, ReceiptNo, Status, GatewayOrderId, TotalAmount
            FROM CMS.Payments WHERE PaymentId = @PaymentId;
            RETURN;
        END
    END

    DECLARE @Alloc TABLE (DemandId BIGINT NOT NULL PRIMARY KEY, Amount DECIMAL(12,2) NOT NULL);
    IF @StudentId IS NOT NULL
    BEGIN
        IF @AllocationsJson IS NULL OR ISJSON(@AllocationsJson) = 0
            THROW 50004, 'AllocationsJson is required for student fee payments.', 1;

        INSERT INTO @Alloc (DemandId, Amount)
        SELECT TRY_CAST(JSON_VALUE(value, '$.demandId') AS BIGINT), TRY_CAST(JSON_VALUE(value, '$.amount') AS DECIMAL(12,2))
        FROM OPENJSON(@AllocationsJson);

        IF NOT EXISTS (SELECT 1 FROM @Alloc)
            THROW 50004, 'At least one fee demand allocation is required.', 1;

        IF EXISTS (SELECT 1 FROM @Alloc WHERE Amount IS NULL OR Amount <= 0)
            THROW 50004, 'Each allocation amount must be greater than zero.', 1;

        IF (SELECT SUM(Amount) FROM @Alloc) <> @Amount
            THROW 50004, 'Sum of allocated demand amounts must equal TotalAmount.', 1;
    END

    DECLARE @YearCode VARCHAR(4);
    SELECT TOP (1) @YearCode = CONCAT(RIGHT(YEAR(StartDate), 2), RIGHT(YEAR(EndDate), 2))
    FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0;
    IF @YearCode IS NULL SET @YearCode = CONCAT(RIGHT(YEAR(@Now), 2), RIGHT(YEAR(@Now) + 1, 2));

    DECLARE @InitialStatus VARCHAR(15) = CASE WHEN @Mode = 'Online' THEN 'Pending' ELSE 'Success' END;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @StudentId IS NOT NULL
        BEGIN
            IF EXISTS (
                SELECT 1
                FROM @Alloc a
                LEFT JOIN CMS.StudentFeeDemands d WITH (UPDLOCK, HOLDLOCK) ON d.DemandId = a.DemandId AND d.StudentId = @StudentId AND d.isDeleted = 0
                WHERE d.DemandId IS NULL
                   OR d.Status IN ('Paid','Cancelled')
                   OR a.Amount > (d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount)
            )
                THROW 50004, 'Invalid demand allocation or payment exceeds balance due.', 1;
        END

        DECLARE @ReceiptSeq BIGINT;
        DECLARE @FormattedRcpSeq NVARCHAR(40);
        DECLARE @RcpAttempt INT = 0;
        WHILE @RcpAttempt < 50
        BEGIN
            EXEC CMS.usp_SYS_NextSequenceValue
                @TenantId       = @TenantId,
                @SequenceName   = 'ReceiptNo',
                @ActingUserName = @ActingUserName,
                @NextNumber     = @ReceiptSeq OUTPUT,
                @FormattedValue = @FormattedRcpSeq OUTPUT;
            SET @ReceiptNo = CONCAT(N'RCP-', @YearCode, N'-', RIGHT(CONCAT(N'000000', @ReceiptSeq), 6));

            IF NOT EXISTS (SELECT 1 FROM CMS.Payments WHERE TenantId = @TenantId AND ReceiptNo = @ReceiptNo)
                BREAK;

            SET @RcpAttempt = @RcpAttempt + 1;
        END;

        INSERT INTO CMS.Payments (
            TenantId,
            ReceiptNo, StudentId, ApplicationId, Mode, TotalAmount, PaymentDate,
            GatewayOrderId, GatewayTxnId, IdempotencyKey, Status, CollectedBy,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @ReceiptNo, @StudentId, @ApplicationId, @Mode, @Amount, @Now,
            @GatewayOrderId, @GatewayTxnId, @IdempotencyKey, @InitialStatus,
            CASE WHEN @Mode IN ('Cash','Cheque','DD') THEN @RequestingUserId ELSE NULL END,
            @ActingUserName, @Now, CONCAT(N'Payment ', @InitialStatus, N' (', @Mode, N')'), @CorrelationId
        );
        SET @PaymentId = SCOPE_IDENTITY();

        IF @StudentId IS NOT NULL
        BEGIN
            INSERT INTO CMS.PaymentDetails (TenantId, PaymentId, DemandId, Amount, createdBy, createdAt, logs, correlationId) SELECT @TenantId, @PaymentId, a.DemandId, a.Amount, @ActingUserName, @Now, N'Payment allocated', @CorrelationId
            FROM @Alloc a;

            IF @InitialStatus = 'Success'
            BEGIN
                UPDATE d
                SET d.PaidAmount    = d.PaidAmount + a.Amount,
                    d.Status        = CASE WHEN (d.PaidAmount + a.Amount) >= (d.Amount - d.ConcessionAmount + d.LateFee) THEN 'Paid' ELSE 'Partial' END,
                    d.updatedBy     = @ActingUserName,
                    d.updatedAt     = @Now,
                    d.correlationId = @CorrelationId,
                    d.logs          = CONCAT(N'Settled via Receipt ', @ReceiptNo)
                FROM CMS.StudentFeeDemands d
                JOIN @Alloc a ON a.DemandId = d.DemandId;

                INSERT INTO CMS.Notifications (TenantId, UserId, Channel, Title, [Message], DedupeKey, Status, createdBy, createdAt, logs, correlationId)
        SELECT
                    @TenantId,
                    u.UserId, 'InApp', CONCAT(N'Fee Receipt ', @ReceiptNo),
                    CONCAT(N'Received INR ', @Amount, N' via ', @Mode, N'. Receipt No: ', @ReceiptNo),
                    CONCAT(N'RCP:', @PaymentId), 'Queued', @ActingUserName, @Now, N'Fee receipt notification queued', @CorrelationId
                FROM CMS.Users u
                WHERE u.LinkedEntityType = 'Student' AND u.LinkedEntityId = @StudentId AND u.isDeleted = 0 AND u.IsActive = 1
                  AND NOT EXISTS (SELECT 1 FROM CMS.Notifications n WHERE n.DedupeKey = CONCAT(N'RCP:', @PaymentId));
            END
        END

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Payments', CONVERT(NVARCHAR(50), @PaymentId), 'Create', NULL,
            CONCAT(N'{"receiptNo":"', @ReceiptNo, N'","mode":"', @Mode, N'","amount":', @Amount, N',"status":"', @InitialStatus, N'"}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Fee payment created'
        );

        COMMIT TRANSACTION;

        SELECT PaymentId, ReceiptNo, Status, GatewayOrderId, TotalAmount
        FROM CMS.Payments WHERE PaymentId = @PaymentId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_Webhook_Process
      Purpose        : Deduplicates payment gateway callbacks via
                       CMS.PaymentWebhookEvents(Provider, EventKey), settles
                       Pending online Payments into Success (updating
                       StudentFeeDemands or transitioning Applications from
                       PaymentPending to Submitted), and writes AuditLog.
   2. Parameters     :
      - @Provider       | VARCHAR(30)           | INPUT | Gateway provider name
      - @EventKey       | NVARCHAR(150)         | INPUT | Unique webhook event ID
      - @Payload        | NVARCHAR(MAX)         | INPUT | Raw JSON webhook body
      - @SignatureValid | BIT                   | INPUT | HMAC signature verified flag
      - @GatewayOrderId | NVARCHAR(100) NULL    | INPUT | PG order identifier
      - @GatewayTxnId   | NVARCHAR(100) NULL    | INPUT | PG transaction identifier
      - @CaptureStatus  | VARCHAR(20)           | INPUT | Captured / Failed
      - @ActingUserName | NVARCHAR(100)         | INPUT | Webhook handler name
      - @CorrelationId  | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.PaymentWebhookEvents (Read, Insert, Update)
      - CMS.Payments (Read, Update)
      - CMS.PaymentDetails (Read)
      - CMS.StudentFeeDemands (Read, Update)
      - CMS.Applications (Read, Update)
      - CMS.ApplicationStatusHistory (Insert)
      - CMS.Notifications (Read, Insert)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_Webhook_Process
    @Provider       VARCHAR(30),
    @EventKey       NVARCHAR(150),
    @Payload        NVARCHAR(MAX),
    @SignatureValid BIT,
    @GatewayOrderId NVARCHAR(100) = NULL,
    @GatewayTxnId   NVARCHAR(100) = NULL,
    @CaptureStatus  VARCHAR(20) = 'Captured',
    @ActingUserName NVARCHAR(100) = N'WebhookHandler',
    @CorrelationId  UNIQUEIDENTIFIER = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    IF @TenantId IS NULL AND @GatewayOrderId IS NOT NULL
    BEGIN
        EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
        SELECT TOP (1) @TenantId = p.TenantId
        FROM CMS.Payments p
        WHERE p.GatewayOrderId = @GatewayOrderId AND p.isDeleted = 0;
    END

    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Payload IS NULL OR ISJSON(@Payload) = 0
        THROW 50004, 'Webhook Payload must be valid JSON.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @ExistingEventId BIGINT;
    DECLARE @ExistingProcStatus VARCHAR(20);
    DECLARE @EventId BIGINT;
    DECLARE @PaymentId BIGINT;
    DECLARE @ReceiptNo NVARCHAR(30);
    DECLARE @StudentId INT;
    DECLARE @ApplicationId INT;
    DECLARE @TotalAmount DECIMAL(12,2);
    DECLARE @PayStatus VARCHAR(15);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @ExistingEventId    = EventId,
            @ExistingProcStatus = ProcessingStatus
        FROM CMS.PaymentWebhookEvents WITH (UPDLOCK, HOLDLOCK)
        WHERE Provider = @Provider AND EventKey = @EventKey;

        IF @ExistingEventId IS NOT NULL AND @ExistingProcStatus IN ('Processed','Ignored')
        BEGIN
            COMMIT TRANSACTION;
            SELECT @ExistingEventId AS EventId, 'AlreadyProcessed' AS Outcome, NULL AS PaymentId;
            RETURN;
        END

        IF @ExistingEventId IS NULL
        BEGIN
            INSERT INTO CMS.PaymentWebhookEvents (
                TenantId,
                Provider, EventKey, Payload, SignatureValid, ProcessingStatus, CreatedOn,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @Provider, @EventKey, @Payload, @SignatureValid, 'Received', @Now,
                @ActingUserName, @Now, N'Webhook event received', @CorrelationId
            );
            SET @EventId = SCOPE_IDENTITY();
        END
        ELSE
            SET @EventId = @ExistingEventId;

        IF @SignatureValid = 0
        BEGIN
            UPDATE CMS.PaymentWebhookEvents
            SET ProcessingStatus = 'Failed', ProcessedOn = @Now, updatedBy = @ActingUserName, updatedAt = @Now,
                logs = N'Invalid HMAC webhook signature', correlationId = @CorrelationId
            WHERE EventId = @EventId;
            COMMIT TRANSACTION;
            SELECT @EventId AS EventId, 'InvalidSignature' AS Outcome, NULL AS PaymentId;
            RETURN;
        END

        SELECT
            @PaymentId     = p.PaymentId,
            @ReceiptNo     = p.ReceiptNo,
            @StudentId     = p.StudentId,
            @ApplicationId = p.ApplicationId,
            @TotalAmount   = p.TotalAmount,
            @PayStatus     = p.Status
        FROM CMS.Payments p WITH (UPDLOCK, HOLDLOCK)
        WHERE (p.GatewayOrderId = @GatewayOrderId OR (@GatewayTxnId IS NOT NULL AND p.GatewayTxnId = @GatewayTxnId))
          AND p.isDeleted = 0;

        IF @PaymentId IS NULL
        BEGIN
            UPDATE CMS.PaymentWebhookEvents
            SET ProcessingStatus = 'Ignored', ProcessedOn = @Now, updatedBy = @ActingUserName, updatedAt = @Now,
                logs = N'No matching pending payment order found', correlationId = @CorrelationId
            WHERE EventId = @EventId;
            COMMIT TRANSACTION;
            SELECT @EventId AS EventId, 'PaymentNotFound' AS Outcome, NULL AS PaymentId;
            RETURN;
        END

        IF @PayStatus = 'Success'
        BEGIN
            UPDATE CMS.PaymentWebhookEvents
            SET ProcessingStatus = 'Ignored', ProcessedOn = @Now, updatedBy = @ActingUserName, updatedAt = @Now,
                logs = N'Payment already settled (idempotent no-op)', correlationId = @CorrelationId
            WHERE EventId = @EventId;
            COMMIT TRANSACTION;
            SELECT @EventId AS EventId, 'AlreadySettled' AS Outcome, @PaymentId AS PaymentId;
            RETURN;
        END

        IF @CaptureStatus = 'Captured'
        BEGIN
            UPDATE CMS.Payments
            SET Status        = 'Success',
                GatewayTxnId  = COALESCE(@GatewayTxnId, GatewayTxnId),
                PaymentDate   = @Now,
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = CONCAT(N'Settled via ', @Provider, N' webhook')
            WHERE PaymentId = @PaymentId;

            IF @StudentId IS NOT NULL
            BEGIN
                UPDATE d
                SET d.PaidAmount    = d.PaidAmount + pd.Amount,
                    d.Status        = CASE WHEN (d.PaidAmount + pd.Amount) >= (d.Amount - d.ConcessionAmount + d.LateFee) THEN 'Paid' ELSE 'Partial' END,
                    d.updatedBy     = @ActingUserName,
                    d.updatedAt     = @Now,
                    d.correlationId = @CorrelationId,
                    d.logs          = CONCAT(N'Online payment settled via ', @ReceiptNo)
                FROM CMS.StudentFeeDemands d
                JOIN CMS.PaymentDetails pd ON pd.DemandId = d.DemandId
                WHERE pd.PaymentId = @PaymentId AND pd.isDeleted = 0;

                INSERT INTO CMS.Notifications (TenantId, UserId, Channel, Title, [Message], DedupeKey, Status, createdBy, createdAt, logs, correlationId)
        SELECT
                    @TenantId,
                    u.UserId, 'InApp', CONCAT(N'Fee Receipt ', @ReceiptNo),
                    CONCAT(N'Online payment of INR ', @TotalAmount, N' succeeded. Receipt No: ', @ReceiptNo),
                    CONCAT(N'RCP:', @PaymentId), 'Queued', @ActingUserName, @Now, N'Online receipt notification queued', @CorrelationId
                FROM CMS.Users u
                WHERE u.LinkedEntityType = 'Student' AND u.LinkedEntityId = @StudentId AND u.isDeleted = 0 AND u.IsActive = 1
                  AND NOT EXISTS (SELECT 1 FROM CMS.Notifications n WHERE n.DedupeKey = CONCAT(N'RCP:', @PaymentId));
            END

            IF @ApplicationId IS NOT NULL
            BEGIN
                UPDATE CMS.Applications
                SET ApplicationFeePaymentId = @PaymentId,
                    Status      = CASE WHEN Status = 'PaymentPending' THEN 'Submitted' ELSE Status END,
                    SubmittedOn = COALESCE(SubmittedOn, @Now),
                    updatedBy   = @ActingUserName,
                    updatedAt   = @Now,
                    correlationId = @CorrelationId,
                    logs        = N'Application fee payment captured via webhook'
                WHERE ApplicationId = @ApplicationId AND isDeleted = 0;

                INSERT INTO CMS.ApplicationStatusHistory (TenantId, ApplicationId, FromStatus, ToStatus, Remarks, ChangedOn, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @ApplicationId, 'PaymentPending', 'Submitted', CONCAT(N'Application fee settled (Receipt ', @ReceiptNo, N')'), @Now, @ActingUserName, @Now, N'Webhook transition', @CorrelationId);
            END
        END
        ELSE
        BEGIN
            UPDATE CMS.Payments
            SET Status = 'Failed', GatewayTxnId = COALESCE(@GatewayTxnId, GatewayTxnId),
                updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId,
                logs = CONCAT(N'Payment failed via ', @Provider, N' webhook')
            WHERE PaymentId = @PaymentId;
        END

        UPDATE CMS.PaymentWebhookEvents
        SET ProcessingStatus = 'Processed', ProcessedOn = @Now, updatedBy = @ActingUserName, updatedAt = @Now,
            logs = N'Webhook reconciled successfully', correlationId = @CorrelationId
        WHERE EventId = @EventId;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Payments', CONVERT(NVARCHAR(50), @PaymentId), 'Update', NULL,
                CONCAT(N'{"provider":"', @Provider, N'","captureStatus":"', @CaptureStatus, N'","receiptNo":"', @ReceiptNo, N'"}'),
                NULL, @CorrelationId, @Now, @ActingUserName, @Now, N'Gateway webhook processed');

        COMMIT TRANSACTION;

        SELECT @EventId AS EventId, 'Processed' AS Outcome, @PaymentId AS PaymentId, @ReceiptNo AS ReceiptNo;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_Structure_Manage
      Purpose        : Manages FeeStructures and FeeStructureDetails line items
                       (List, GetDetail, UpsertStructure, DeleteStructure,
                       UpsertDetail, DeleteDetail) + AuditLog (FR-FEE-01).
   2. Parameters     :
      - @Action               | VARCHAR(20)           | INPUT  | List/GetDetail/UpsertStructure/DeleteStructure/UpsertDetail/DeleteDetail
      - @FeeStructureId       | INT NULL OUTPUT       | IN/OUT | FeeStructureId PK
      - @FeeStructureDetailId | INT NULL OUTPUT       | IN/OUT | FeeStructureDetailId PK
      - @ProgramId            | INT NULL              | INPUT  | ProgramId
      - @AcademicYearId       | INT NULL              | INPUT  | AcademicYearId
      - @YearNo               | TINYINT NULL          | INPUT  | Study year (1..6)
      - @Category             | NVARCHAR(30) NULL     | INPUT  | Student category
      - @Name                 | NVARCHAR(120) NULL    | INPUT  | Structure name
      - @FeeHeadId            | INT NULL              | INPUT  | FeeHeadId for detail line
      - @Term                 | TINYINT NULL          | INPUT  | Term number
      - @Amount               | DECIMAL(12,2) NULL    | INPUT  | Line item amount (>= 0)
      - @DueDate              | DATE NULL             | INPUT  | Line item due date
      - @RowVer               | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @RequestingUserId     | INT                   | INPUT  | Accountant/Admin UserId
      - @ActingUserName       | NVARCHAR(100)         | INPUT  | Acting username
      - @CorrelationId        | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.FeeStructures (Read, Insert, Update)
      - CMS.FeeStructureDetails (Read, Insert, Update)
      - CMS.FeeHeads (Read)
      - CMS.Programs (Read)
      - CMS.AcademicYears (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_Structure_Manage
    @Action               VARCHAR(20),
    @FeeStructureId       INT = NULL OUTPUT,
    @FeeStructureDetailId INT = NULL OUTPUT,
    @ProgramId            INT = NULL,
    @AcademicYearId       INT = NULL,
    @YearNo               TINYINT = NULL,
    @Category             NVARCHAR(30) = NULL,
    @Name                 NVARCHAR(120) = NULL,
    @FeeHeadId            INT = NULL,
    @Term                 TINYINT = NULL,
    @Amount               DECIMAL(12,2) = NULL,
    @DueDate              DATE = NULL,
    @RowVer               BINARY(8) = NULL,
    @RequestingUserId     INT = 1,
    @ActingUserName       NVARCHAR(100) = N'anb',
    @CorrelationId        UNIQUEIDENTIFIER = NULL,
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
            fs.FeeStructureId, fs.ProgramId, p.Code AS ProgramCode, p.Name AS ProgramName,
            fs.AcademicYearId, ay.Name AS AcademicYearName, fs.YearNo, fs.Category, fs.Name, fs.rowVersion
        FROM CMS.FeeStructures fs
        JOIN CMS.Programs p ON p.ProgramId = fs.ProgramId
        JOIN CMS.AcademicYears ay ON ay.AcademicYearId = fs.AcademicYearId
        WHERE fs.isDeleted = 0
          AND (@ProgramId IS NULL OR fs.ProgramId = @ProgramId)
          AND (@AcademicYearId IS NULL OR fs.AcademicYearId = @AcademicYearId)
        ORDER BY fs.AcademicYearId DESC, p.Code, fs.YearNo, fs.Category;
        RETURN;
    END;

    IF @Action = 'GetDetail'
    BEGIN
        SELECT * FROM CMS.FeeStructures WHERE FeeStructureId = @FeeStructureId AND isDeleted = 0;
        SELECT d.FeeStructureDetailId, d.FeeStructureId, d.FeeHeadId, fh.Code AS FeeHeadCode, fh.Name AS FeeHeadName, d.Term, d.Amount, d.DueDate, d.rowVersion
        FROM CMS.FeeStructureDetails d
        JOIN CMS.FeeHeads fh ON fh.FeeHeadId = d.FeeHeadId
        WHERE d.FeeStructureId = @FeeStructureId AND d.isDeleted = 0
        ORDER BY d.Term, fh.Code;
        RETURN;
    END;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'UpsertStructure'
        BEGIN
            IF @FeeStructureId IS NULL
            BEGIN
                INSERT INTO CMS.FeeStructures (TenantId, ProgramId, AcademicYearId, YearNo, Category, Name, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @ProgramId, @AcademicYearId, @YearNo, @Category, @Name, @ActingUserName, @Now, N'FeeStructure created', @CorrelationId);
                SET @FeeStructureId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.FeeStructures
                SET ProgramId = @ProgramId, AcademicYearId = @AcademicYearId, YearNo = @YearNo, Category = @Category, Name = @Name,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'FeeStructure updated'
                WHERE FeeStructureId = @FeeStructureId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or FeeStructure not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteStructure'
        BEGIN
            UPDATE CMS.FeeStructures SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE FeeStructureId = @FeeStructureId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'FeeStructure not found.', 1;
        END
        ELSE IF @Action = 'UpsertDetail'
        BEGIN
            IF @FeeStructureDetailId IS NULL
            BEGIN
                INSERT INTO CMS.FeeStructureDetails (TenantId, FeeStructureId, FeeHeadId, Term, Amount, DueDate, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @FeeStructureId, @FeeHeadId, @Term, @Amount, @DueDate, @ActingUserName, @Now, N'FeeStructureDetail added', @CorrelationId);
                SET @FeeStructureDetailId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.FeeStructureDetails
                SET FeeHeadId = @FeeHeadId, Term = @Term, Amount = @Amount, DueDate = @DueDate,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'FeeStructureDetail updated'
                WHERE FeeStructureDetailId = @FeeStructureDetailId AND FeeStructureId = @FeeStructureId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'FeeStructureDetail not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteDetail'
        BEGIN
            UPDATE CMS.FeeStructureDetails SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE FeeStructureDetailId = @FeeStructureDetailId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'FeeStructureDetail not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported FeeStructure action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'FeeStructures', CONVERT(NVARCHAR(50), COALESCE(@FeeStructureId, @FeeStructureDetailId)), 'Update',
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'FeeStructure ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_DemandAndDues_Query
      Purpose        : Searches paged fee demands for finance staff or returns
                       role-scoped student dues summary and line items (FR-FEE-02).
   2. Parameters     :
      - @Action           | VARCHAR(20)      | INPUT  | SearchDemands or GetStudentDues
      - @AcademicYearId   | INT NULL         | INPUT  | Optional AcademicYearId filter
      - @ProgramId        | INT NULL         | INPUT  | Optional ProgramId filter
      - @StudentId        | INT NULL         | INPUT  | Target StudentId
      - @Status           | VARCHAR(15) NULL | INPUT  | Pending/Partial/Paid/Cancelled
      - @RequestingUserId | INT              | INPUT  | Caller UserId
      - @RequestingRole   | VARCHAR(10)      | INPUT  | Caller RoleCode
      - @PageNo           | INT = 1          | INPUT  | 1-based page number
      - @PageSize         | INT = 20         | INPUT  | Page size (1..100)
      - @TotalCount       | INT OUTPUT       | OUTPUT | Total matching demands
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.StudentFeeDemands (Read)
      - CMS.Students (Read)
      - CMS.Programs (Read)
      - CMS.FeeHeads (Read)
      - CMS.AcademicYears (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Users (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_DemandAndDues_Query
    @Action           VARCHAR(20),
    @AcademicYearId   INT = NULL,
    @ProgramId        INT = NULL,
    @StudentId        INT = NULL,
    @Status           VARCHAR(15) = NULL,
    @RequestingUserId INT = 1,
    @RequestingRole   VARCHAR(10) = 'ACC',
    @PageNo           INT = 1,
    @PageSize         INT = 20,
    @TotalCount       INT = 0 OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Action = 'GetStudentDues'
    BEGIN
        DECLARE @LinkedEntityId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);
        IF @RequestingRole = 'STU' SET @StudentId = @LinkedEntityId;
        ELSE IF @RequestingRole = 'PAR' AND NOT EXISTS (
            SELECT 1 FROM CMS.StudentGuardians sg
            JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
            WHERE sg.StudentId = @StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
        )
            THROW 50003, 'Forbidden: cannot view dues for an unlinked ward.', 1;

        SELECT
            COALESCE(SUM(d.Amount), 0) AS TotalGross,
            COALESCE(SUM(d.ConcessionAmount), 0) AS TotalConcession,
            COALESCE(SUM(d.LateFee), 0) AS TotalLateFee,
            COALESCE(SUM(d.PaidAmount), 0) AS TotalPaid,
            COALESCE(SUM(d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount), 0) AS TotalBalanceDue
        FROM CMS.StudentFeeDemands d
        WHERE d.StudentId = @StudentId AND d.Status <> 'Cancelled' AND d.isDeleted = 0;

        SELECT
            d.DemandId, d.AcademicYearId, ay.Name AS AcademicYearName, d.Term,
            fh.Code AS FeeHeadCode, fh.Name AS FeeHeadName, d.SourceType,
            d.Amount, d.ConcessionAmount, d.LateFee, d.PaidAmount,
            (d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount) AS BalanceDue,
            d.DueDate, d.Status, d.rowVersion
        FROM CMS.StudentFeeDemands d
        JOIN CMS.FeeHeads fh ON fh.FeeHeadId = d.FeeHeadId
        JOIN CMS.AcademicYears ay ON ay.AcademicYearId = d.AcademicYearId
        WHERE d.StudentId = @StudentId AND d.Status <> 'Cancelled' AND d.isDeleted = 0
        ORDER BY d.DueDate ASC, d.DemandId ASC;
        RETURN;
    END;

    IF @Action <> 'SearchDemands'
        THROW 50004, 'Unsupported DemandAndDues action.', 1;

    IF @PageNo < 1 SET @PageNo = 1;
    IF @PageSize < 1 OR @PageSize > 100 SET @PageSize = 20;

    SELECT @TotalCount = COUNT(1)
    FROM CMS.StudentFeeDemands d
    JOIN CMS.Students s ON s.StudentId = d.StudentId
    WHERE d.isDeleted = 0
      AND (@AcademicYearId IS NULL OR d.AcademicYearId = @AcademicYearId)
      AND (@ProgramId IS NULL OR s.ProgramId = @ProgramId)
      AND (@StudentId IS NULL OR d.StudentId = @StudentId)
      AND (@Status IS NULL OR d.Status = @Status);

    SELECT
        d.DemandId, d.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
        p.Code AS ProgramCode, d.AcademicYearId, d.Term, fh.Code AS FeeHeadCode, fh.Name AS FeeHeadName,
        d.SourceType, d.Amount, d.ConcessionAmount, d.LateFee, d.PaidAmount,
        (d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount) AS BalanceDue,
        d.DueDate, d.Status, d.rowVersion
    FROM CMS.StudentFeeDemands d
    JOIN CMS.Students s ON s.StudentId = d.StudentId
    JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
    JOIN CMS.FeeHeads fh ON fh.FeeHeadId = d.FeeHeadId
    WHERE d.isDeleted = 0
      AND (@AcademicYearId IS NULL OR d.AcademicYearId = @AcademicYearId)
      AND (@ProgramId IS NULL OR s.ProgramId = @ProgramId)
      AND (@StudentId IS NULL OR d.StudentId = @StudentId)
      AND (@Status IS NULL OR d.Status = @Status)
    ORDER BY d.DueDate ASC, d.DemandId DESC
    OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_Concession_Manage
      Purpose        : Lists, requests, and approves/rejects student fee
                       concessions/waivers, applying approved concession amounts
                       onto StudentFeeDemands + AuditLog (FR-FEE-03).
   2. Parameters     :
      - @Action           | VARCHAR(15)           | INPUT  | List / Request / Decide
      - @ConcessionId     | INT NULL OUTPUT       | IN/OUT | ConcessionId PK
      - @StudentId        | INT NULL              | INPUT  | Target StudentId
      - @FeeHeadId        | INT NULL              | INPUT  | Target FeeHeadId
      - @AcademicYearId   | INT NULL              | INPUT  | Target AcademicYearId
      - @Type             | VARCHAR(20) NULL      | INPUT  | Scholarship / Waiver / Concession
      - @AmountOrPercent  | DECIMAL(10,2) NULL    | INPUT  | Flat amount or percentage
      - @IsPercent        | BIT = 0               | INPUT  | 1=percentage, 0=flat
      - @Reason           | NVARCHAR(500) NULL    | INPUT  | Concession justification
      - @Decision         | VARCHAR(20) NULL      | INPUT  | Approved or Rejected
      - @Remarks          | NVARCHAR(500) NULL    | INPUT  | Approver remarks
      - @StatusFilter     | VARCHAR(20) NULL      | INPUT  | List status filter
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Concessions (Read, Insert, Update)
      - CMS.StudentFeeDemands (Read, Update)
      - CMS.Students (Read)
      - CMS.FeeHeads (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_Concession_Manage
    @Action           VARCHAR(15),
    @ConcessionId     INT = NULL OUTPUT,
    @StudentId        INT = NULL,
    @FeeHeadId        INT = NULL,
    @AcademicYearId   INT = NULL,
    @Type             VARCHAR(20) = NULL,
    @AmountOrPercent  DECIMAL(10,2) = NULL,
    @IsPercent        BIT = 0,
    @Reason           NVARCHAR(500) = NULL,
    @Decision         VARCHAR(20) = NULL,
    @Remarks          NVARCHAR(500) = NULL,
    @StatusFilter     VARCHAR(20) = NULL,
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
            c.ConcessionId, c.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            c.FeeHeadId, fh.Code AS FeeHeadCode, fh.Name AS FeeHeadName, c.AcademicYearId,
            c.[Type], c.AmountOrPercent, c.IsPercent, c.Reason, c.Status, c.ApprovedBy, c.DecisionOn, c.Remarks
        FROM CMS.Concessions c
        JOIN CMS.Students s ON s.StudentId = c.StudentId
        JOIN CMS.FeeHeads fh ON fh.FeeHeadId = c.FeeHeadId
        WHERE c.isDeleted = 0
          AND (@StudentId IS NULL OR c.StudentId = @StudentId)
          AND (@StatusFilter IS NULL OR c.Status = @StatusFilter)
        ORDER BY c.createdAt DESC;
        RETURN;
    END;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Request'
        BEGIN
            INSERT INTO CMS.Concessions (
                TenantId,
                StudentId, FeeHeadId, AcademicYearId, [Type], AmountOrPercent, IsPercent, Reason, Status,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @StudentId, @FeeHeadId, @AcademicYearId, @Type, @AmountOrPercent, @IsPercent, @Reason, 'Pending',
                @ActingUserName, @Now, N'Concession requested', @CorrelationId
            );
            SET @ConcessionId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'Decide'
        BEGIN
            IF @Decision NOT IN ('Approved','Rejected')
                THROW 50004, 'Decision must be Approved or Rejected.', 1;

            DECLARE @CurrStatus VARCHAR(20);
            DECLARE @CStudentId INT;
            DECLARE @CFeeHeadId INT;
            DECLARE @CYearId INT;
            DECLARE @CAmtPct DECIMAL(10,2);
            DECLARE @CIsPct BIT;

            SELECT
                @CurrStatus = Status, @CStudentId = StudentId, @CFeeHeadId = FeeHeadId,
                @CYearId = AcademicYearId, @CAmtPct = AmountOrPercent, @CIsPct = IsPercent
            FROM CMS.Concessions WITH (UPDLOCK, HOLDLOCK)
            WHERE ConcessionId = @ConcessionId AND isDeleted = 0;

            IF @CurrStatus IS NULL THROW 50001, 'Concession not found.', 1;
            IF @CurrStatus <> 'Pending' THROW 50004, 'Concession already decided.', 1;

            UPDATE CMS.Concessions
            SET Status = @Decision, ApprovedBy = @RequestingUserId, DecisionOn = @Now, Remarks = @Remarks,
                updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId,
                logs = CONCAT(N'Concession ', @Decision)
            WHERE ConcessionId = @ConcessionId;

            IF @Decision = 'Approved'
            BEGIN
                UPDATE d
                SET d.ConcessionAmount = CASE
                        WHEN @CIsPct = 1 THEN ROUND(d.Amount * (@CAmtPct / 100.0), 2)
                        WHEN @CAmtPct > d.Amount THEN d.Amount
                        ELSE @CAmtPct
                    END,
                    d.Status = CASE
                        WHEN d.PaidAmount >= (d.Amount - (CASE WHEN @CIsPct = 1 THEN ROUND(d.Amount * (@CAmtPct / 100.0), 2) WHEN @CAmtPct > d.Amount THEN d.Amount ELSE @CAmtPct END) + d.LateFee) THEN 'Paid'
                        WHEN d.PaidAmount > 0 THEN 'Partial'
                        ELSE d.Status
                    END,
                    d.updatedBy = @ActingUserName, d.updatedAt = @Now, d.correlationId = @CorrelationId,
                    d.logs = CONCAT(N'ConcessionId ', @ConcessionId, N' applied')
                FROM CMS.StudentFeeDemands d
                WHERE d.StudentId = @CStudentId AND d.FeeHeadId = @CFeeHeadId
                  AND d.AcademicYearId = @CYearId AND d.Status IN ('Pending','Partial') AND d.isDeleted = 0;
            END
        END
        ELSE
            THROW 50004, 'Unsupported Concession action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Concessions', CONVERT(NVARCHAR(50), @ConcessionId),
                CASE WHEN @Action = 'Request' THEN 'Create' WHEN @Decision = 'Approved' THEN 'Approve' ELSE 'Reject' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Concession ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_Payment_QueryAndReceipt
      Purpose        : Searches paged payment register or fetches role-scoped
                       payment receipt header and PaymentDetails breakdown for
                       PDF receipt generation (FR-FEE-04/05).
   2. Parameters     :
      - @Action           | VARCHAR(20)      | INPUT  | SearchPayments or GetReceipt
      - @PaymentId        | BIGINT NULL      | INPUT  | Target PaymentId for GetReceipt
      - @StudentId        | INT NULL         | INPUT  | Optional StudentId filter
      - @Mode             | VARCHAR(15) NULL | INPUT  | Cash/Cheque/DD/Online filter
      - @Status           | VARCHAR(15) NULL | INPUT  | Pending/Success/Failed/Refunded
      - @FromDate         | DATE NULL        | INPUT  | Start date filter
      - @ToDate           | DATE NULL        | INPUT  | End date filter
      - @RequestingUserId | INT              | INPUT  | Caller UserId
      - @RequestingRole   | VARCHAR(10)      | INPUT  | Caller RoleCode
      - @PageNo           | INT = 1          | INPUT  | 1-based page number
      - @PageSize         | INT = 20         | INPUT  | Page size (1..100)
      - @TotalCount       | INT OUTPUT       | OUTPUT | Total matching receipts
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Payments (Read)
      - CMS.PaymentDetails (Read)
      - CMS.StudentFeeDemands (Read)
      - CMS.FeeHeads (Read)
      - CMS.Students (Read)
      - CMS.Programs (Read)
      - CMS.Applications (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Users (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_Payment_QueryAndReceipt
    @Action           VARCHAR(20),
    @PaymentId        BIGINT = NULL,
    @StudentId        INT = NULL,
    @Mode             VARCHAR(15) = NULL,
    @Status           VARCHAR(15) = NULL,
    @FromDate         DATE = NULL,
    @ToDate           DATE = NULL,
    @RequestingUserId INT = 1,
    @RequestingRole   VARCHAR(10) = 'ACC',
    @PageNo           INT = 1,
    @PageSize         INT = 20,
    @TotalCount       INT = 0 OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @LinkedEntityId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @Action = 'GetReceipt'
    BEGIN
        DECLARE @PayStudentId INT = (SELECT StudentId FROM CMS.Payments WHERE PaymentId = @PaymentId AND isDeleted = 0);
        IF @PayStudentId IS NULL AND NOT EXISTS (SELECT 1 FROM CMS.Payments WHERE PaymentId = @PaymentId AND isDeleted = 0)
            THROW 50001, 'Payment receipt not found.', 1;

        IF @RequestingRole = 'STU' AND @PayStudentId <> @LinkedEntityId
            THROW 50003, 'Forbidden: cannot access another student''s receipt.', 1;

        IF @RequestingRole = 'PAR' AND NOT EXISTS (
            SELECT 1 FROM CMS.StudentGuardians sg
            JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
            WHERE sg.StudentId = @PayStudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
        )
            THROW 50003, 'Forbidden: cannot access unlinked ward''s receipt.', 1;

        SELECT
            pay.PaymentId, pay.ReceiptNo, pay.Mode, pay.TotalAmount, pay.PaymentDate,
            pay.GatewayOrderId, pay.GatewayTxnId, pay.Status,
            s.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            p.Code AS ProgramCode, p.Name AS ProgramName,
            app.ApplicationNo
        FROM CMS.Payments pay
        LEFT JOIN CMS.Students s ON s.StudentId = pay.StudentId
        LEFT JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
        LEFT JOIN CMS.Applications app ON app.ApplicationId = pay.ApplicationId
        WHERE pay.PaymentId = @PaymentId AND pay.isDeleted = 0;

        SELECT
            pd.PaymentDetailId, pd.DemandId, fh.Code AS FeeHeadCode, fh.Name AS FeeHeadName,
            d.Term, pd.Amount
        FROM CMS.PaymentDetails pd
        JOIN CMS.StudentFeeDemands d ON d.DemandId = pd.DemandId
        JOIN CMS.FeeHeads fh ON fh.FeeHeadId = d.FeeHeadId
        WHERE pd.PaymentId = @PaymentId AND pd.isDeleted = 0;
        RETURN;
    END;

    IF @Action <> 'SearchPayments'
        THROW 50004, 'Unsupported PaymentQuery action.', 1;

    IF @PageNo < 1 SET @PageNo = 1;
    IF @PageSize < 1 OR @PageSize > 100 SET @PageSize = 20;

    SELECT @TotalCount = COUNT(1)
    FROM CMS.Payments pay
    WHERE pay.isDeleted = 0
      AND (@StudentId IS NULL OR pay.StudentId = @StudentId)
      AND (@Mode IS NULL OR pay.Mode = @Mode)
      AND (@Status IS NULL OR pay.Status = @Status)
      AND (@FromDate IS NULL OR CAST(pay.PaymentDate AS DATE) >= @FromDate)
      AND (@ToDate IS NULL OR CAST(pay.PaymentDate AS DATE) <= @ToDate)
      AND (
          @RequestingRole IN ('ACC','MG','SA')
          OR (@RequestingRole = 'STU' AND pay.StudentId = @LinkedEntityId)
          OR (@RequestingRole = 'PAR' AND EXISTS (
              SELECT 1 FROM CMS.StudentGuardians sg
              JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
              WHERE sg.StudentId = pay.StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
          ))
      );

    SELECT
        pay.PaymentId, pay.ReceiptNo, pay.StudentId, s.EnrolmentNo,
        COALESCE(CONCAT(s.FirstName, N' ', s.LastName), CONCAT(app.FirstName, N' ', app.LastName)) AS PayerName,
        pay.ApplicationId, pay.Mode, pay.TotalAmount, pay.PaymentDate,
        pay.GatewayOrderId, pay.GatewayTxnId, pay.Status
    FROM CMS.Payments pay
    LEFT JOIN CMS.Students s ON s.StudentId = pay.StudentId
    LEFT JOIN CMS.Applications app ON app.ApplicationId = pay.ApplicationId
    WHERE pay.isDeleted = 0
      AND (@StudentId IS NULL OR pay.StudentId = @StudentId)
      AND (@Mode IS NULL OR pay.Mode = @Mode)
      AND (@Status IS NULL OR pay.Status = @Status)
      AND (@FromDate IS NULL OR CAST(pay.PaymentDate AS DATE) >= @FromDate)
      AND (@ToDate IS NULL OR CAST(pay.PaymentDate AS DATE) <= @ToDate)
      AND (
          @RequestingRole IN ('ACC','MG','SA')
          OR (@RequestingRole = 'STU' AND pay.StudentId = @LinkedEntityId)
          OR (@RequestingRole = 'PAR' AND EXISTS (
              SELECT 1 FROM CMS.StudentGuardians sg
              JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
              WHERE sg.StudentId = pay.StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
          ))
      )
    ORDER BY pay.PaymentDate DESC, pay.PaymentId DESC
    OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_LateFee_ManageAndApply
      Purpose        : Manages LateFeeRules CRUD and evaluates active rules to
                       apply overdue penalties onto StudentFeeDemands + AuditLog
                       (FR-FEE-06).
   2. Parameters     :
      - @Action           | VARCHAR(20)           | INPUT  | ListRules / UpsertRule / DeleteRule / ApplyOverdue
      - @LateFeeRuleId    | INT NULL OUTPUT       | IN/OUT | LateFeeRuleId PK
      - @AcademicYearId   | INT NULL              | INPUT  | AcademicYearId
      - @ProgramId        | INT NULL              | INPUT  | Optional ProgramId scope
      - @FeeHeadId        | INT NULL              | INPUT  | Optional FeeHeadId scope
      - @GraceDays        | TINYINT = 0           | INPUT  | Days grace after DueDate
      - @CalculationType  | VARCHAR(20) NULL      | INPUT  | FixedPerDay / FixedFlat / PercentPerMonth
      - @RateValue        | DECIMAL(10,2) NULL    | INPUT  | Penalty rate/amount
      - @MaxCapAmount     | DECIMAL(12,2) NULL    | INPUT  | Optional cap
      - @IsActive         | BIT = 1               | INPUT  | Rule enabled flag
      - @AsOfDate         | DATE NULL             | INPUT  | Evaluation date (default today)
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.LateFeeRules (Read, Insert, Update)
      - CMS.StudentFeeDemands (Read, Update)
      - CMS.Students (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_LateFee_ManageAndApply
    @Action           VARCHAR(20),
    @LateFeeRuleId    INT = NULL OUTPUT,
    @AcademicYearId   INT = NULL,
    @ProgramId        INT = NULL,
    @FeeHeadId        INT = NULL,
    @GraceDays        TINYINT = 0,
    @CalculationType  VARCHAR(20) = NULL,
    @RateValue        DECIMAL(10,2) = NULL,
    @MaxCapAmount     DECIMAL(12,2) = NULL,
    @IsActive         BIT = 1,
    @AsOfDate         DATE = NULL,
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
    IF @Action = 'ListRules'
    BEGIN
        SELECT LateFeeRuleId, AcademicYearId, ProgramId, FeeHeadId, GraceDays, CalculationType, RateValue, MaxCapAmount, IsActive, rowVersion
        FROM CMS.LateFeeRules
        WHERE isDeleted = 0 AND (@AcademicYearId IS NULL OR AcademicYearId = @AcademicYearId)
        ORDER BY LateFeeRuleId DESC;
        RETURN;
    END;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    IF @AsOfDate IS NULL SET @AsOfDate = CAST(@Now AS DATE);

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'UpsertRule'
        BEGIN
            IF @LateFeeRuleId IS NULL
            BEGIN
                INSERT INTO CMS.LateFeeRules (TenantId, AcademicYearId, ProgramId, FeeHeadId, GraceDays, CalculationType, RateValue, MaxCapAmount, IsActive, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @AcademicYearId, @ProgramId, @FeeHeadId, @GraceDays, @CalculationType, @RateValue, @MaxCapAmount, @IsActive, @ActingUserName, @Now, N'LateFeeRule created', @CorrelationId);
                SET @LateFeeRuleId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.LateFeeRules
                SET AcademicYearId = @AcademicYearId, ProgramId = @ProgramId, FeeHeadId = @FeeHeadId,
                    GraceDays = @GraceDays, CalculationType = @CalculationType, RateValue = @RateValue,
                    MaxCapAmount = @MaxCapAmount, IsActive = @IsActive,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'LateFeeRule updated'
                WHERE LateFeeRuleId = @LateFeeRuleId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'LateFeeRule not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteRule'
        BEGIN
            UPDATE CMS.LateFeeRules SET isDeleted = 1, active = 0, IsActive = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE LateFeeRuleId = @LateFeeRuleId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'LateFeeRule not found.', 1;
        END
        ELSE IF @Action = 'ApplyOverdue'
        BEGIN
            ;WITH Calc AS (
                SELECT
                    d.DemandId,
                    CASE
                        WHEN r.CalculationType = 'FixedFlat' THEN r.RateValue
                        WHEN r.CalculationType = 'FixedPerDay' THEN CAST(DATEDIFF(DAY, DATEADD(DAY, r.GraceDays, d.DueDate), @AsOfDate) * r.RateValue AS DECIMAL(12,2))
                        WHEN r.CalculationType = 'PercentPerMonth' THEN CAST(ROUND((d.Amount - d.ConcessionAmount) * (r.RateValue / 100.0) * CEILING(DATEDIFF(DAY, DATEADD(DAY, r.GraceDays, d.DueDate), @AsOfDate) / 30.0), 2) AS DECIMAL(12,2))
                        ELSE 0.00
                    END AS RawPenalty,
                    r.MaxCapAmount
                FROM CMS.StudentFeeDemands d
                JOIN CMS.Students s ON s.StudentId = d.StudentId
                CROSS APPLY (
                    SELECT TOP (1) lr.*
                    FROM CMS.LateFeeRules lr
                    WHERE lr.AcademicYearId = d.AcademicYearId
                      AND lr.IsActive = 1 AND lr.isDeleted = 0
                      AND (lr.ProgramId IS NULL OR lr.ProgramId = s.ProgramId)
                      AND (lr.FeeHeadId IS NULL OR lr.FeeHeadId = d.FeeHeadId)
                      AND DATEADD(DAY, lr.GraceDays, d.DueDate) < @AsOfDate
                    ORDER BY CASE WHEN lr.ProgramId IS NOT NULL THEN 0 ELSE 1 END,
                             CASE WHEN lr.FeeHeadId IS NOT NULL THEN 0 ELSE 1 END
                ) r
                WHERE d.Status IN ('Pending','Partial')
                  AND d.isDeleted = 0
                  AND (@AcademicYearId IS NULL OR d.AcademicYearId = @AcademicYearId)
            )
            UPDATE d
            SET d.LateFee = CASE
                    WHEN c.MaxCapAmount IS NOT NULL AND c.RawPenalty > c.MaxCapAmount THEN c.MaxCapAmount
                    ELSE c.RawPenalty
                END,
                d.updatedBy = @ActingUserName,
                d.updatedAt = @Now,
                d.correlationId = @CorrelationId,
                d.logs = CONCAT(N'Late fee evaluated as of ', CONVERT(VARCHAR(10), @AsOfDate, 23))
            FROM CMS.StudentFeeDemands d
            JOIN Calc c ON c.DemandId = d.DemandId
            WHERE CASE WHEN c.MaxCapAmount IS NOT NULL AND c.RawPenalty > c.MaxCapAmount THEN c.MaxCapAmount ELSE c.RawPenalty END > d.LateFee;

            SELECT @@ROWCOUNT AS DemandsUpdated;
        END
        ELSE
            THROW 50004, 'Unsupported LateFee action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'LateFeeRules', CONVERT(NVARCHAR(50), COALESCE(@LateFeeRuleId, 0)), 'Update', NULL, NULL,
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'LateFee ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_Reminder_QueueBatch
      Purpose        : Queues deduplicated pre-due, on-due, and overdue fee
                       reminder Notifications and logs append-only FeeReminders
                       records (FR-FEE-06).
   2. Parameters     :
      - @Channel          | VARCHAR(10)           | INPUT | InApp / Email / Sms
      - @AsOfDate         | DATE NULL             | INPUT | Evaluation date (default today)
      - @RequestingUserId | INT NULL              | INPUT | Operator/worker UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Operator/worker name
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.StudentFeeDemands (Read)
      - CMS.FeeReminders (Read, Insert)
      - CMS.Notifications (Read, Insert)
      - CMS.Users (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_Reminder_QueueBatch
    @Channel          VARCHAR(10) = 'InApp',
    @AsOfDate         DATE = NULL,
    @RequestingUserId INT = NULL,
    @ActingUserName   NVARCHAR(100) = N'FeeReminderWorker',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Channel NOT IN ('InApp','Email','Sms')
        THROW 50004, 'Channel must be InApp, Email, or Sms.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    IF @AsOfDate IS NULL SET @AsOfDate = CAST(@Now AS DATE);

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @Queue TABLE (
            DemandId     BIGINT NOT NULL,
            StudentId    INT NOT NULL,
            UserId       INT NOT NULL,
            ReminderType VARCHAR(20) NOT NULL,
            BalanceDue   DECIMAL(12,2) NOT NULL,
            DueDate      DATE NOT NULL
        );

        INSERT INTO @Queue (DemandId, StudentId, UserId, ReminderType, BalanceDue, DueDate)
        SELECT
            d.DemandId,
            d.StudentId,
            u.UserId,
            CASE
                WHEN DATEDIFF(DAY, d.DueDate, @AsOfDate) >= 30 THEN 'Overdue30'
                WHEN DATEDIFF(DAY, d.DueDate, @AsOfDate) >= 15 THEN 'Overdue15'
                WHEN DATEDIFF(DAY, d.DueDate, @AsOfDate) >= 7  THEN 'Overdue7'
                WHEN d.DueDate = @AsOfDate                     THEN 'OnDue'
                WHEN DATEDIFF(DAY, @AsOfDate, d.DueDate) BETWEEN 1 AND 3 THEN 'PreDue'
                ELSE NULL
            END AS ReminderType,
            (d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount),
            d.DueDate
        FROM CMS.StudentFeeDemands d
        JOIN CMS.Users u ON u.LinkedEntityType = 'Student' AND u.LinkedEntityId = d.StudentId AND u.isDeleted = 0 AND u.IsActive = 1
        WHERE d.Status IN ('Pending','Partial')
          AND d.isDeleted = 0
          AND (
              DATEDIFF(DAY, d.DueDate, @AsOfDate) >= 7
              OR d.DueDate = @AsOfDate
              OR DATEDIFF(DAY, @AsOfDate, d.DueDate) BETWEEN 1 AND 3
          );

        DELETE FROM @Queue WHERE ReminderType IS NULL;

        DELETE q
        FROM @Queue q
        WHERE EXISTS (
            SELECT 1 FROM CMS.FeeReminders fr
            WHERE fr.DemandId = q.DemandId AND fr.ReminderType = q.ReminderType AND fr.Channel = @Channel
        );

        INSERT INTO CMS.Notifications (TenantId, UserId, Channel, Title, [Message], DedupeKey, Status, createdBy, createdAt, logs, correlationId)
        SELECT
            @TenantId,
            q.UserId,
            @Channel,
            N'Fee Payment Reminder',
            CONCAT(N'Fee balance of INR ', q.BalanceDue, N' is due on ', CONVERT(VARCHAR(10), q.DueDate, 23), N' (', q.ReminderType, N').'),
            CONCAT(N'FEE:', q.DemandId, N':', q.ReminderType, N':', @Channel),
            'Queued',
            @ActingUserName,
            @Now,
            N'Fee reminder notification queued',
            @CorrelationId
        FROM @Queue q
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.Notifications n WHERE n.DedupeKey = CONCAT(N'FEE:', q.DemandId, N':', q.ReminderType, N':', @Channel)
        );

        INSERT INTO CMS.FeeReminders (TenantId, DemandId, StudentId, ReminderType, Channel, NotificationId, SentOn, createdBy, createdAt, logs, correlationId)
        SELECT
            @TenantId,
            q.DemandId, q.StudentId, q.ReminderType, @Channel, n.NotificationId, @Now, @ActingUserName, @Now,
            N'Automated fee reminder logged', @CorrelationId
        FROM @Queue q
        LEFT JOIN CMS.Notifications n ON n.DedupeKey = CONCAT(N'FEE:', q.DemandId, N':', q.ReminderType, N':', @Channel);

        SELECT @@ROWCOUNT AS RemindersQueued;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_Refund_Manage
      Purpose        : Lists, submits (validating against Payment.TotalAmount),
                       and approves/processes fee Refunds + AuditLog (FR-FEE-07).
   2. Parameters     :
      - @Action           | VARCHAR(15)           | INPUT  | List / Submit / Decide
      - @RefundId         | INT NULL OUTPUT       | IN/OUT | RefundId PK
      - @PaymentId        | BIGINT NULL           | INPUT  | Original PaymentId
      - @StudentId        | INT NULL              | INPUT  | Optional List filter
      - @Amount           | DECIMAL(12,2) NULL    | INPUT  | Refund amount (> 0)
      - @Reason           | NVARCHAR(500) NULL    | INPUT  | Refund justification
      - @Decision         | VARCHAR(20) NULL      | INPUT  | Approved / Rejected / Processed
      - @GatewayRefundId  | NVARCHAR(100) NULL    | INPUT  | PG refund txn reference
      - @StatusFilter     | VARCHAR(20) NULL      | INPUT  | Optional status filter
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Refunds (Read, Insert, Update)
      - CMS.Payments (Read, Update)
      - CMS.Students (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_Refund_Manage
    @Action           VARCHAR(15),
    @RefundId         INT = NULL OUTPUT,
    @PaymentId        BIGINT = NULL,
    @StudentId        INT = NULL,
    @Amount           DECIMAL(12,2) = NULL,
    @Reason           NVARCHAR(500) = NULL,
    @Decision         VARCHAR(20) = NULL,
    @GatewayRefundId  NVARCHAR(100) = NULL,
    @StatusFilter     VARCHAR(20) = NULL,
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
            rf.RefundId, rf.PaymentId, p.ReceiptNo, p.StudentId, s.EnrolmentNo,
            CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            rf.Amount, rf.Reason, rf.Status, rf.ApprovedBy, rf.RefundedOn, rf.GatewayRefundId, rf.createdAt
        FROM CMS.Refunds rf
        JOIN CMS.Payments p ON p.PaymentId = rf.PaymentId
        LEFT JOIN CMS.Students s ON s.StudentId = p.StudentId
        WHERE rf.isDeleted = 0
          AND (@StudentId IS NULL OR p.StudentId = @StudentId)
          AND (@StatusFilter IS NULL OR rf.Status = @StatusFilter)
        ORDER BY rf.createdAt DESC;
        RETURN;
    END;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Submit'
        BEGIN
            DECLARE @PayTotal DECIMAL(12,2);
            DECLARE @PayStatus VARCHAR(15);
            SELECT @PayTotal = TotalAmount, @PayStatus = Status
            FROM CMS.Payments WITH (UPDLOCK, HOLDLOCK)
            WHERE PaymentId = @PaymentId AND isDeleted = 0;

            IF @PayTotal IS NULL OR @PayStatus <> 'Success'
                THROW 50004, 'Only successful payments can be refunded.', 1;

            DECLARE @PriorRefunds DECIMAL(12,2) = COALESCE((
                SELECT SUM(Amount) FROM CMS.Refunds
                WHERE PaymentId = @PaymentId AND Status IN ('Pending','Approved','Processed') AND isDeleted = 0
            ), 0);

            IF @Amount IS NULL OR @Amount <= 0 OR (@PriorRefunds + @Amount) > @PayTotal
                THROW 50004, 'Refund amount exceeds remaining refundable payment balance.', 1;

            INSERT INTO CMS.Refunds (TenantId, PaymentId, Amount, Reason, Status, createdBy, createdAt, logs, correlationId)
            VALUES (@TenantId,
            @PaymentId, @Amount, @Reason, 'Pending', @ActingUserName, @Now, N'Refund requested', @CorrelationId);
            SET @RefundId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'Decide'
        BEGIN
            IF @Decision NOT IN ('Approved','Rejected','Processed')
                THROW 50004, 'Decision must be Approved, Rejected, or Processed.', 1;

            DECLARE @TargetPaymentId BIGINT;
            DECLARE @RefundAmt DECIMAL(12,2);
            SELECT @TargetPaymentId = PaymentId, @RefundAmt = Amount
            FROM CMS.Refunds WITH (UPDLOCK, HOLDLOCK)
            WHERE RefundId = @RefundId AND isDeleted = 0;

            IF @TargetPaymentId IS NULL THROW 50001, 'Refund not found.', 1;

            UPDATE CMS.Refunds
            SET Status = @Decision,
                ApprovedBy = COALESCE(ApprovedBy, @RequestingUserId),
                RefundedOn = CASE WHEN @Decision = 'Processed' THEN @Now ELSE RefundedOn END,
                GatewayRefundId = COALESCE(@GatewayRefundId, GatewayRefundId),
                updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId,
                logs = CONCAT(N'Refund ', @Decision)
            WHERE RefundId = @RefundId;

            IF @Decision = 'Processed'
            BEGIN
                DECLARE @TotalRefunded DECIMAL(12,2) = (SELECT SUM(Amount) FROM CMS.Refunds WHERE PaymentId = @TargetPaymentId AND Status = 'Processed' AND isDeleted = 0);
                DECLARE @OrigTotal DECIMAL(12,2) = (SELECT TotalAmount FROM CMS.Payments WHERE PaymentId = @TargetPaymentId);
                IF @TotalRefunded >= @OrigTotal
                BEGIN
                    UPDATE CMS.Payments SET Status = 'Refunded', updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
                    WHERE PaymentId = @TargetPaymentId;
                END
            END
        END
        ELSE
            THROW 50004, 'Unsupported Refund action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Refunds', CONVERT(NVARCHAR(50), @RefundId),
                CASE WHEN @Action = 'Submit' THEN 'Create' WHEN @Decision = 'Rejected' THEN 'Reject' ELSE 'Approve' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Refund ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FEE_ReportsAndTallyExport
      Purpose        : Returns financial MIS reports (DailyCollection, HeadWise,
                       Defaulters, Outstanding) or validates/records Tally/
                       AccountingExports batches with duplicate-range guard
                       (FR-FEE-08).
   2. Parameters     :
      - @ReportType       | VARCHAR(25)           | INPUT | DailyCollection/HeadWise/Defaulters/Outstanding/RecordTallyExport
      - @FromDate         | DATE NULL             | INPUT | Date range start
      - @ToDate           | DATE NULL             | INPUT | Date range end
      - @AcademicYearId   | INT NULL              | INPUT | Optional AcademicYearId
      - @ExportType       | VARCHAR(25) NULL      | INPUT | TallyXml / TallyExcel / etc.
      - @RecordCount      | INT NULL              | INPUT | Exported record count
      - @TotalAmount      | DECIMAL(14,2) NULL    | INPUT | Exported batch amount
      - @PayloadHash      | CHAR(64) NULL         | INPUT | SHA-256 digest of file
      - @FilePath         | NVARCHAR(500) NULL    | INPUT | Stored export file path
      - @IsReExport       | BIT = 0               | INPUT | Override duplicate check
      - @ReExportReason   | NVARCHAR(300) NULL    | INPUT | Required when @IsReExport = 1
      - @RequestingUserId | INT                   | INPUT | Accountant UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Accountant username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Payments (Read)
      - CMS.PaymentDetails (Read)
      - CMS.StudentFeeDemands (Read)
      - CMS.FeeHeads (Read)
      - CMS.Students (Read)
      - CMS.Programs (Read)
      - CMS.AccountingExports (Read, Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FEE_ReportsAndTallyExport
    @ReportType       VARCHAR(25),
    @FromDate         DATE = NULL,
    @ToDate           DATE = NULL,
    @AcademicYearId   INT = NULL,
    @ExportType       VARCHAR(25) = NULL,
    @RecordCount      INT = NULL,
    @TotalAmount      DECIMAL(14,2) = NULL,
    @PayloadHash      CHAR(64) = NULL,
    @FilePath         NVARCHAR(500) = NULL,
    @IsReExport       BIT = 0,
    @ReExportReason   NVARCHAR(300) = NULL,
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
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    IF @FromDate IS NULL SET @FromDate = CAST(@Now AS DATE);
    IF @ToDate IS NULL SET @ToDate = CAST(@Now AS DATE);

    IF @ReportType = 'DailyCollection'
    BEGIN
        SELECT
            CAST(p.PaymentDate AS DATE) AS CollectionDate,
            p.Mode,
            COUNT(1) AS ReceiptCount,
            SUM(p.TotalAmount) AS TotalCollected
        FROM CMS.Payments p
        WHERE p.Status = 'Success' AND p.isDeleted = 0
          AND CAST(p.PaymentDate AS DATE) BETWEEN @FromDate AND @ToDate
        GROUP BY CAST(p.PaymentDate AS DATE), p.Mode
        ORDER BY CollectionDate DESC, p.Mode;
        RETURN;
    END;

    IF @ReportType = 'HeadWise'
    BEGIN
        SELECT
            fh.FeeHeadId, fh.Code AS FeeHeadCode, fh.Name AS FeeHeadName, fh.HeadType,
            COUNT(DISTINCT pd.PaymentId) AS ReceiptCount,
            SUM(pd.Amount) AS TotalCollected
        FROM CMS.PaymentDetails pd
        JOIN CMS.Payments p ON p.PaymentId = pd.PaymentId
        JOIN CMS.StudentFeeDemands d ON d.DemandId = pd.DemandId
        JOIN CMS.FeeHeads fh ON fh.FeeHeadId = d.FeeHeadId
        WHERE p.Status = 'Success' AND p.isDeleted = 0 AND pd.isDeleted = 0
          AND CAST(p.PaymentDate AS DATE) BETWEEN @FromDate AND @ToDate
        GROUP BY fh.FeeHeadId, fh.Code, fh.Name, fh.HeadType
        ORDER BY fh.HeadType, fh.Code;
        RETURN;
    END;

    IF @ReportType IN ('Defaulters','Outstanding')
    BEGIN
        SELECT
            s.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            p.Code AS ProgramCode, s.CurrentSemesterNo, s.Mobile,
            SUM(d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount) AS TotalOutstanding,
            MIN(d.DueDate) AS EarliestDueDate
        FROM CMS.StudentFeeDemands d
        JOIN CMS.Students s ON s.StudentId = d.StudentId
        JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
        WHERE d.Status IN ('Pending','Partial') AND d.isDeleted = 0 AND s.isDeleted = 0
          AND (@AcademicYearId IS NULL OR d.AcademicYearId = @AcademicYearId)
          AND (@ReportType = 'Outstanding' OR d.DueDate < CAST(@Now AS DATE))
        GROUP BY s.StudentId, s.EnrolmentNo, s.FirstName, s.LastName, p.Code, s.CurrentSemesterNo, s.Mobile
        HAVING SUM(d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount) > 0
        ORDER BY TotalOutstanding DESC, s.EnrolmentNo ASC;
        RETURN;
    END;

    IF @ReportType <> 'RecordTallyExport'
        THROW 50004, 'Unsupported FEE report/export type.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @IsReExport = 0 AND EXISTS (
            SELECT 1 FROM CMS.AccountingExports
            WHERE ExportType = @ExportType AND FromDate = @FromDate AND ToDate = @ToDate AND IsReExport = 0 AND isDeleted = 0
        )
            THROW 50002, 'DUPLICATE_EXPORT_BATCH: Export already recorded for this date range; pass IsReExport=1 with reason.', 1;

        IF @IsReExport = 1 AND NULLIF(LTRIM(RTRIM(@ReExportReason)), N'') IS NULL
            THROW 50004, 'ReExportReason is required when IsReExport = 1.', 1;

        INSERT INTO CMS.AccountingExports (
            TenantId,
            ExportType, FromDate, ToDate, RecordCount, TotalAmount, PayloadHash, FilePath,
            IsReExport, ReExportReason, ExportedBy, ExportedOn, createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @ExportType, @FromDate, @ToDate, COALESCE(@RecordCount, 0), @TotalAmount, @PayloadHash, @FilePath,
            @IsReExport, @ReExportReason, @RequestingUserId, @Now, @ActingUserName, @Now,
            N'Accounting export batch recorded', @CorrelationId
        );
        DECLARE @BatchId INT = SCOPE_IDENTITY();

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'AccountingExports', CONVERT(NVARCHAR(50), @BatchId), 'Export', NULL,
                CONCAT(N'{"exportType":"', @ExportType, N'","from":"', CONVERT(VARCHAR(10), @FromDate, 23), N'","to":"', CONVERT(VARCHAR(10), @ToDate, 23), N'"}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Accounting export recorded');

        COMMIT TRANSACTION;

        SELECT @BatchId AS ExportBatchId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_SYS_IdempotencyKey_CheckAndSave
      Purpose        : Enforces API Idempotency-Key deduplication via
                       CMS.IdempotencyKeys (Begin lock/replay check and
                       Complete cached response storage).
   2. Parameters     :
      - @Action             | VARCHAR(15)           | INPUT | Begin or Complete
      - @IdempotencyKey     | NVARCHAR(100)         | INPUT | Client Idempotency-Key header
      - @Scope              | VARCHAR(80)           | INPUT | Endpoint scope key
      - @RequestUserId      | INT NULL              | INPUT | Caller UserId
      - @RequestHash        | CHAR(64)              | INPUT | SHA-256 of canonical request
      - @LockSeconds        | INT = 60              | INPUT | In-flight lock duration
      - @TtlHours           | INT = 24              | INPUT | Key retention TTL hours
      - @Status             | VARCHAR(15) NULL      | INPUT | Completed or Failed (Complete)
      - @ResponseStatusCode | SMALLINT NULL         | INPUT | Cached HTTP status code
      - @ResponseBody       | NVARCHAR(MAX) NULL    | INPUT | Cached JSON response body
      - @ActingUserName     | NVARCHAR(100)         | INPUT | System/user name
      - @CorrelationId      | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:51:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:51:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.IdempotencyKeys (Read, Insert, Update)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_SYS_IdempotencyKey_CheckAndSave
    @Action             VARCHAR(15),
    @IdempotencyKey     NVARCHAR(100),
    @Scope              VARCHAR(80),
    @RequestUserId      INT = NULL,
    @RequestHash        CHAR(64),
    @LockSeconds        INT = 60,
    @TtlHours           INT = 24,
    @Status             VARCHAR(15) = 'Completed',
    @ResponseStatusCode SMALLINT = NULL,
    @ResponseBody       NVARCHAR(MAX) = NULL,
    @ActingUserName     NVARCHAR(100) = N'SYSTEM',
    @CorrelationId      UNIQUEIDENTIFIER = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Begin'
        BEGIN
            DECLARE @ExistingId BIGINT;
            DECLARE @ExistingHash CHAR(64);
            DECLARE @ExistingStatus VARCHAR(15);
            DECLARE @LockedUntil DATETIME2(0);
            DECLARE @ExpiresOn DATETIME2(0);
            DECLARE @CachedCode SMALLINT;
            DECLARE @CachedBody NVARCHAR(MAX);

            SELECT
                @ExistingId     = IdempotencyKeyId,
                @ExistingHash   = RequestHash,
                @ExistingStatus = Status,
                @LockedUntil    = LockedUntil,
                @ExpiresOn      = ExpiresOn,
                @CachedCode     = ResponseStatusCode,
                @CachedBody     = ResponseBody
            FROM CMS.IdempotencyKeys WITH (UPDLOCK, HOLDLOCK)
            WHERE IdempotencyKey = @IdempotencyKey AND Scope = @Scope;

            IF @ExistingId IS NOT NULL AND @ExpiresOn > @Now
            BEGIN
                IF @ExistingHash <> @RequestHash
                BEGIN
                    COMMIT TRANSACTION;
                    SELECT 'PayloadMismatch' AS Outcome, @CachedCode AS ResponseStatusCode, NULL AS ResponseBody;
                    RETURN;
                END

                IF @ExistingStatus = 'Completed'
                BEGIN
                    COMMIT TRANSACTION;
                    SELECT 'Replay' AS Outcome, @CachedCode AS ResponseStatusCode, @CachedBody AS ResponseBody;
                    RETURN;
                END

                IF @ExistingStatus = 'InProgress' AND @LockedUntil > @Now
                BEGIN
                    COMMIT TRANSACTION;
                    SELECT 'InProgress' AS Outcome, NULL AS ResponseStatusCode, NULL AS ResponseBody;
                    RETURN;
                END

                -- Expired lock or prior failure: re-acquire
                UPDATE CMS.IdempotencyKeys
                SET Status = 'InProgress', RequestUserId = @RequestUserId,
                    LockedUntil = DATEADD(SECOND, @LockSeconds, @Now),
                    ExpiresOn = DATEADD(HOUR, @TtlHours, @Now),
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
                WHERE IdempotencyKeyId = @ExistingId;

                COMMIT TRANSACTION;
                SELECT 'Acquired' AS Outcome, NULL AS ResponseStatusCode, NULL AS ResponseBody;
                RETURN;
            END

            IF @ExistingId IS NOT NULL
            BEGIN
                UPDATE CMS.IdempotencyKeys
                SET RequestUserId = @RequestUserId, RequestHash = @RequestHash, Status = 'InProgress',
                    ResponseStatusCode = NULL, ResponseBody = NULL,
                    LockedUntil = DATEADD(SECOND, @LockSeconds, @Now),
                    ExpiresOn = DATEADD(HOUR, @TtlHours, @Now),
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
                WHERE IdempotencyKeyId = @ExistingId;
            END
            ELSE
            BEGIN
                INSERT INTO CMS.IdempotencyKeys (
                    TenantId,
                    IdempotencyKey, Scope, RequestUserId, RequestHash, Status,
                    LockedUntil, ExpiresOn, CreatedOn, createdBy, createdAt, logs, correlationId
                )
                VALUES (
                    @TenantId,
                    @IdempotencyKey, @Scope, @RequestUserId, @RequestHash, 'InProgress',
                    DATEADD(SECOND, @LockSeconds, @Now), DATEADD(HOUR, @TtlHours, @Now),
                    @Now, @ActingUserName, @Now, N'Idempotency lock acquired', @CorrelationId
                );
            END

            COMMIT TRANSACTION;
            SELECT 'Acquired' AS Outcome, NULL AS ResponseStatusCode, NULL AS ResponseBody;
            RETURN;
        END
        ELSE IF @Action = 'Complete'
        BEGIN
            UPDATE CMS.IdempotencyKeys
            SET Status             = @Status,
                ResponseStatusCode = @ResponseStatusCode,
                ResponseBody       = @ResponseBody,
                updatedBy          = @ActingUserName,
                updatedAt          = @Now,
                correlationId      = @CorrelationId,
                logs               = CONCAT(N'Idempotency completed: ', @Status)
            WHERE IdempotencyKey = @IdempotencyKey AND Scope = @Scope;

            COMMIT TRANSACTION;
            RETURN;
        END
        ELSE
            THROW 50004, 'Unsupported IdempotencyKey action.', 1;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
