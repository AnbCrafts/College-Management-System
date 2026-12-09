/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_adm.sql
   Purpose     : Admissions module stored procedures (Application submission,
                 document upload/lookup, status workflow, merit list generation
                 and retrieval, seat quotas, student conversion, and analytics)
                 under the CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_ADM_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 13:54:00 IST
   Created By  : anb
   Last Updated: 2026-12-02 13:54:00 IST (anb) - Initial ADM procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ADM_Application_Insert
      Purpose        : Inserts a new admission application with DPDP consent,
                       generates unique ApplicationNo via CMS.Seq_ApplicationNo,
                       records initial ApplicationStatusHistory and AuditLog.
   2. Parameters     :
      - @AcademicYearId       | INT                   | INPUT  | Target AcademicYearId
      - @ProgramId            | INT                   | INPUT  | Target ProgramId
      - @FirstName            | NVARCHAR(100)         | INPUT  | Applicant first name
      - @LastName             | NVARCHAR(100)         | INPUT  | Applicant last name
      - @DOB                  | DATE                  | INPUT  | Date of birth
      - @Gender               | VARCHAR(15)           | INPUT  | Gender
      - @Email                | NVARCHAR(200)         | INPUT  | Applicant email
      - @Mobile               | NVARCHAR(20)          | INPUT  | Applicant mobile
      - @Category             | VARCHAR(20)           | INPUT  | Quota category
      - @GuardianName         | NVARCHAR(150)         | INPUT  | Parent/guardian name
      - @GuardianMobile       | NVARCHAR(20)          | INPUT  | Guardian mobile
      - @Address              | NVARCHAR(500)         | INPUT  | Residential address
      - @PreviousMarksPercent | DECIMAL(5,2)          | INPUT  | Qualifying exam %
      - @EntranceScore        | DECIMAL(6,2) NULL     | INPUT  | Optional entrance test score
      - @SourceChannel        | VARCHAR(30) NULL      | INPUT  | PublicWeb / WalkIn / etc.
      - @InitialStatus        | VARCHAR(20)           | INPUT  | PaymentPending or Submitted
      - @ConsentGivenOn       | DATETIME2(0)          | INPUT  | DPDP Act consent UTC timestamp
      - @TrackingTokenHash    | NVARCHAR(128) NULL    | INPUT  | Public tracker token hash
      - @RequestingUserId     | INT NULL              | INPUT  | Staff UserId if walk-in
      - @ActingUserName       | NVARCHAR(100)         | INPUT  | Acting username/PublicWeb
      - @CorrelationId        | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @ApplicationId        | INT OUTPUT            | OUTPUT | Created ApplicationId
      - @ApplicationNo        | NVARCHAR(30) OUTPUT   | OUTPUT | Generated ApplicationNo
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Applications (Read, Insert)
      - CMS.AcademicYears (Read)
      - CMS.Programs (Read)
      - CMS.ApplicationStatusHistory (Insert)
      - CMS.AuditLog (Insert)
      - CMS.Seq_ApplicationNo (Sequence)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ADM_Application_Insert
    @AcademicYearId       INT,
    @ProgramId            INT,
    @FirstName            NVARCHAR(100),
    @LastName             NVARCHAR(100),
    @DOB                  DATE,
    @Gender               VARCHAR(15),
    @Email                NVARCHAR(200),
    @Mobile               NVARCHAR(20),
    @Category             VARCHAR(20),
    @GuardianName         NVARCHAR(150),
    @GuardianMobile       NVARCHAR(20),
    @Address              NVARCHAR(500),
    @PreviousMarksPercent DECIMAL(5,2),
    @EntranceScore        DECIMAL(6,2) = NULL,
    @SourceChannel        VARCHAR(30) = 'PublicWeb',
    @InitialStatus        VARCHAR(20) = 'PaymentPending',
    @ConsentGivenOn       DATETIME2(0),
    @TrackingTokenHash    NVARCHAR(128) = NULL,
    @RequestingUserId     INT = NULL,
    @ActingUserName       NVARCHAR(100) = N'PublicWeb',
    @CorrelationId        UNIQUEIDENTIFIER = NULL,
    @ApplicationId        INT OUTPUT,
    @ApplicationNo        NVARCHAR(30) OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @ConsentGivenOn IS NULL
        THROW 50004, 'Explicit DPDP consent timestamp is required.', 1;

    IF @InitialStatus NOT IN ('PaymentPending','Submitted')
        THROW 50004, 'Initial application status must be PaymentPending or Submitted.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @YearStart INT;
    DECLARE @SeqVal BIGINT;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @YearStart = YEAR(ay.StartDate)
        FROM CMS.AcademicYears ay
        WHERE ay.AcademicYearId = @AcademicYearId AND ay.isDeleted = 0;

        IF @YearStart IS NULL
            THROW 50001, 'AcademicYear not found.', 1;

        IF NOT EXISTS (SELECT 1 FROM CMS.Programs WHERE ProgramId = @ProgramId AND isDeleted = 0 AND active = 1)
            THROW 50001, 'Program not found or inactive.', 1;

        IF EXISTS (
            SELECT 1 FROM CMS.Applications a
            WHERE a.Email = @Email
              AND a.ProgramId = @ProgramId
              AND a.AcademicYearId = @AcademicYearId
              AND a.isDeleted = 0
        )
            THROW 50002, 'An application already exists for this email, program, and academic year.', 1;

        DECLARE @FormattedAppSeq NVARCHAR(40);
        EXEC CMS.usp_SYS_NextSequenceValue
            @TenantId       = @TenantId,
            @SequenceName   = 'ApplicationNo',
            @ActingUserName = @ActingUserName,
            @NextNumber     = @SeqVal OUTPUT,
            @FormattedValue = @FormattedAppSeq OUTPUT;
        SET @ApplicationNo = CONCAT(N'APP-', @YearStart, N'-', RIGHT(CONCAT(N'000000', @SeqVal), 6));

        INSERT INTO CMS.Applications (
            TenantId,
            ApplicationNo, AcademicYearId, ProgramId, FirstName, LastName, DOB, Gender,
            Email, Mobile, Category, GuardianName, GuardianMobile, Address,
            PreviousMarksPercent, EntranceScore, SourceChannel, Status, ConsentGivenOn,
            TrackingTokenHash, SubmittedOn, createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @ApplicationNo, @AcademicYearId, @ProgramId, @FirstName, @LastName, @DOB, @Gender,
            @Email, @Mobile, @Category, @GuardianName, @GuardianMobile, @Address,
            @PreviousMarksPercent, @EntranceScore, @SourceChannel, @InitialStatus, @ConsentGivenOn,
            @TrackingTokenHash, CASE WHEN @InitialStatus = 'Submitted' THEN @Now ELSE NULL END,
            @ActingUserName, @Now, N'Application created', @CorrelationId
        );

        SET @ApplicationId = SCOPE_IDENTITY();

        INSERT INTO CMS.ApplicationStatusHistory (
            TenantId,
            ApplicationId, FromStatus, ToStatus, Remarks, ChangedBy, ChangedOn,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @ApplicationId, NULL, @InitialStatus, N'Application submitted', @RequestingUserId, @Now,
            @ActingUserName, @Now, N'Initial application state', @CorrelationId
        );

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Applications', CONVERT(NVARCHAR(50), @ApplicationId), 'Create', NULL,
            CONCAT(N'{"applicationNo":"', @ApplicationNo, N'","status":"', @InitialStatus, N'","programId":', @ProgramId, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Admission application created'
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
   1. Procedure Name : CMS.usp_ADM_Application_TransitionStatus
      Purpose        : Enforces the admission scrutiny state machine
                       (PaymentPending -> Submitted -> Verified -> Shortlisted
                       -> Admitted | Rejected), records ApplicationStatusHistory
                       and AuditLog with RowVersion concurrency check.
   2. Parameters     :
      - @ApplicationId    | INT                   | INPUT | Target ApplicationId
      - @ToStatus         | VARCHAR(20)           | INPUT | Target status
      - @Remarks          | NVARCHAR(500) NULL    | INPUT | Reviewer decision remarks
      - @RowVer           | BINARY(8) NULL        | INPUT | Optimistic concurrency token
      - @RequestingUserId | INT NULL              | INPUT | Staff UserId (NULL for webhook)
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Acting username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Applications (Read, Update)
      - CMS.ApplicationStatusHistory (Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ADM_Application_TransitionStatus
    @ApplicationId    INT,
    @ToStatus         VARCHAR(20),
    @Remarks          NVARCHAR(500) = NULL,
    @RowVer           BINARY(8) = NULL,
    @RequestingUserId INT = NULL,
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
    IF @ToStatus NOT IN ('Submitted','Verified','Shortlisted','Admitted','Rejected')
        THROW 50004, 'Invalid target application status.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @FromStatus VARCHAR(20);
    DECLARE @CurrRowVer BINARY(8);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @FromStatus = a.Status,
            @CurrRowVer = a.rowVersion
        FROM CMS.Applications a WITH (UPDLOCK, HOLDLOCK)
        WHERE a.ApplicationId = @ApplicationId
          AND a.isDeleted = 0;

        IF @FromStatus IS NULL
            THROW 50001, 'Application not found.', 1;

        IF @RowVer IS NOT NULL AND @CurrRowVer <> @RowVer
            THROW 50009, 'Concurrency conflict: application was modified.', 1;

        IF NOT (
            (@FromStatus = 'PaymentPending' AND @ToStatus IN ('Submitted','Rejected')) OR
            (@FromStatus = 'Submitted'      AND @ToStatus IN ('Verified','Rejected')) OR
            (@FromStatus = 'Verified'       AND @ToStatus IN ('Shortlisted','Rejected')) OR
            (@FromStatus = 'Shortlisted'    AND @ToStatus IN ('Admitted','Rejected'))
        )
            THROW 50004, 'Disallowed application status transition.', 1;

        UPDATE CMS.Applications
        SET Status        = @ToStatus,
            SubmittedOn   = CASE WHEN @ToStatus = 'Submitted' AND SubmittedOn IS NULL THEN @Now ELSE SubmittedOn END,
            updatedBy     = @ActingUserName,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = COALESCE(@Remarks, CONCAT(N'Status changed from ', @FromStatus, N' to ', @ToStatus))
        WHERE ApplicationId = @ApplicationId;

        INSERT INTO CMS.ApplicationStatusHistory (
            TenantId,
            ApplicationId, FromStatus, ToStatus, Remarks, ChangedBy, ChangedOn,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @ApplicationId, @FromStatus, @ToStatus, @Remarks, @RequestingUserId, @Now,
            @ActingUserName, @Now, COALESCE(@Remarks, N'Status transitioned'), @CorrelationId
        );

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Applications', CONVERT(NVARCHAR(50), @ApplicationId),
            CASE WHEN @ToStatus = 'Rejected' THEN 'Reject' WHEN @ToStatus = 'Admitted' THEN 'Approve' ELSE 'Update' END,
            CONCAT(N'{"status":"', @FromStatus, N'"}'),
            CONCAT(N'{"status":"', @ToStatus, N'"}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(@Remarks, N'Application status transitioned')
        );

        COMMIT TRANSACTION;

        SELECT ApplicationId, ApplicationNo, Status, SubmittedOn, rowVersion
        FROM CMS.Applications
        WHERE ApplicationId = @ApplicationId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ADM_MeritList_Generate
      Purpose        : Computes ranked MeritLists and MeritListItems for a
                       Program and AcademicYear using weighted criteria JSON
                       and category Quotas, then logs AuditLog (FR-ADM-05).
   2. Parameters     :
      - @ProgramId        | INT                   | INPUT  | Target ProgramId
      - @AcademicYearId   | INT                   | INPUT  | Target AcademicYearId
      - @CriteriaJson     | NVARCHAR(MAX)         | INPUT  | JSON weights & tie-break config
      - @Status           | VARCHAR(20)           | INPUT  | Draft or Published
      - @RequestingUserId | INT                   | INPUT  | Registrar UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Acting username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @MeritListId      | INT OUTPUT            | OUTPUT | Created MeritListId
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.MeritLists (Insert)
      - CMS.MeritListItems (Insert)
      - CMS.Applications (Read)
      - CMS.Quotas (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ADM_MeritList_Generate
    @ProgramId        INT,
    @AcademicYearId   INT,
    @CriteriaJson     NVARCHAR(MAX),
    @Status           VARCHAR(20) = 'Draft',
    @RequestingUserId INT,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @MeritListId      INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @CriteriaJson IS NULL OR ISJSON(@CriteriaJson) = 0
        THROW 50004, 'CriteriaJson must be valid JSON.', 1;

    IF @Status NOT IN ('Draft','Published')
        THROW 50004, 'Status must be Draft or Published.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @PrevWeight DECIMAL(5,4) = COALESCE(TRY_CAST(JSON_VALUE(@CriteriaJson, '$.prevMarksWeight') AS DECIMAL(5,4)), 1.0000);
    DECLARE @EntWeight DECIMAL(5,4) = COALESCE(TRY_CAST(JSON_VALUE(@CriteriaJson, '$.entranceWeight') AS DECIMAL(5,4)), 0.0000);

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO CMS.MeritLists (
            TenantId,
            ProgramId, AcademicYearId, CriteriaJson, GeneratedOn, Status,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @ProgramId, @AcademicYearId, @CriteriaJson, @Now, @Status,
            @ActingUserName, @Now, N'Merit list generated', @CorrelationId
        );

        SET @MeritListId = SCOPE_IDENTITY();

        ;WITH Scored AS (
            SELECT
                a.ApplicationId,
                a.Category,
                a.DOB,
                CAST((a.PreviousMarksPercent * @PrevWeight) + (COALESCE(a.EntranceScore, 0) * @EntWeight) AS DECIMAL(7,2)) AS ComputedScore
            FROM CMS.Applications a
            WHERE a.ProgramId = @ProgramId
              AND a.AcademicYearId = @AcademicYearId
              AND a.Status IN ('Verified','Shortlisted')
              AND a.isDeleted = 0
        ),
        Ranked AS (
            SELECT
                s.ApplicationId,
                s.ComputedScore,
                s.Category,
                ROW_NUMBER() OVER (ORDER BY s.ComputedScore DESC, s.DOB ASC, s.ApplicationId ASC) AS OverallRank,
                ROW_NUMBER() OVER (PARTITION BY s.Category ORDER BY s.ComputedScore DESC, s.DOB ASC, s.ApplicationId ASC) AS CatRank,
                COALESCE(q.Seats, 0) AS CatSeats
            FROM Scored s
            LEFT JOIN CMS.Quotas q
                ON q.ProgramId = @ProgramId
               AND q.AcademicYearId = @AcademicYearId
               AND q.Category = s.Category
               AND q.isDeleted = 0
        )
        INSERT INTO CMS.MeritListItems (
            TenantId,
            MeritListId, ApplicationId, [Rank], Score, Category, QuotaType,
            createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            @MeritListId,
            r.ApplicationId,
            r.OverallRank,
            r.ComputedScore,
            r.Category,
            CASE WHEN r.CatRank <= r.CatSeats THEN r.Category ELSE 'GEN' END,
            @ActingUserName,
            @Now,
            N'Generated merit rank item',
            @CorrelationId
        FROM Ranked r;

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'MeritLists', CONVERT(NVARCHAR(50), @MeritListId),
            CASE WHEN @Status = 'Published' THEN 'Publish' ELSE 'Create' END,
            NULL,
            CONCAT(N'{"programId":', @ProgramId, N',"academicYearId":', @AcademicYearId, N',"status":"', @Status, N'"}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Merit list generated'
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
   1. Procedure Name : CMS.usp_ADM_MeritList_Get
      Purpose        : Retrieves a MeritList header and its ranked
                       MeritListItems, or lists MeritLists by program/year.
   2. Parameters     :
      - @MeritListId    | INT NULL | INPUT | Specific MeritListId (NULL=list headers)
      - @ProgramId      | INT NULL | INPUT | Optional program filter
      - @AcademicYearId | INT NULL | INPUT | Optional academic year filter
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.MeritLists (Read)
      - CMS.MeritListItems (Read)
      - CMS.Applications (Read)
      - CMS.Programs (Read)
      - CMS.AcademicYears (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ADM_MeritList_Get
    @MeritListId    INT = NULL,
    @ProgramId      INT = NULL,
    @AcademicYearId INT = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @MeritListId IS NULL
    BEGIN
        SELECT
            ml.MeritListId, ml.ProgramId, p.Code AS ProgramCode, p.Name AS ProgramName,
            ml.AcademicYearId, ay.Name AS AcademicYearName, ml.CriteriaJson, ml.GeneratedOn, ml.Status
        FROM CMS.MeritLists ml
        JOIN CMS.Programs p ON p.ProgramId = ml.ProgramId
        JOIN CMS.AcademicYears ay ON ay.AcademicYearId = ml.AcademicYearId
        WHERE ml.isDeleted = 0
          AND (@ProgramId IS NULL OR ml.ProgramId = @ProgramId)
          AND (@AcademicYearId IS NULL OR ml.AcademicYearId = @AcademicYearId)
        ORDER BY ml.GeneratedOn DESC;
        RETURN;
    END

    SELECT
        ml.MeritListId, ml.ProgramId, p.Code AS ProgramCode, p.Name AS ProgramName,
        ml.AcademicYearId, ay.Name AS AcademicYearName, ml.CriteriaJson, ml.GeneratedOn, ml.Status
    FROM CMS.MeritLists ml
    JOIN CMS.Programs p ON p.ProgramId = ml.ProgramId
    JOIN CMS.AcademicYears ay ON ay.AcademicYearId = ml.AcademicYearId
    WHERE ml.MeritListId = @MeritListId AND ml.isDeleted = 0;

    SELECT
        mli.MeritListItemId, mli.[Rank], mli.Score, mli.Category, mli.QuotaType,
        a.ApplicationId, a.ApplicationNo, a.FirstName, a.LastName,
        a.PreviousMarksPercent, a.EntranceScore, a.Status AS ApplicationStatus
    FROM CMS.MeritListItems mli
    JOIN CMS.Applications a ON a.ApplicationId = mli.ApplicationId
    WHERE mli.MeritListId = @MeritListId AND mli.isDeleted = 0 AND a.isDeleted = 0
    ORDER BY mli.[Rank] ASC;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ADM_Application_ConfirmToStudent
      Purpose        : Converts an Admitted application into an enrolled Student
                       (with Seq_EnrolmentNo), StudentEnrollment, Guardian link,
                       optional student portal User account, and AuditLog.
   2. Parameters     :
      - @ApplicationId           | INT                   | INPUT  | Admitted ApplicationId
      - @BatchId                 | INT                   | INPUT  | Target BatchId
      - @SectionId               | INT                   | INPUT  | Assigned SectionId
      - @StudentTempPasswordHash | NVARCHAR(255) NULL    | INPUT  | Optional initial password hash
      - @RequestingUserId        | INT                   | INPUT  | Registrar UserId
      - @ActingUserName          | NVARCHAR(100)         | INPUT  | Registrar username
      - @CorrelationId           | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @StudentId               | INT OUTPUT            | OUTPUT | Created StudentId
      - @EnrolmentNo             | NVARCHAR(30) OUTPUT   | OUTPUT | Generated EnrolmentNo
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Applications (Read, Update)
      - CMS.AcademicYears (Read)
      - CMS.Students (Insert)
      - CMS.StudentEnrollments (Insert)
      - CMS.Guardians (Insert)
      - CMS.StudentGuardians (Insert)
      - CMS.Users (Read, Insert)
      - CMS.Roles (Read)
      - CMS.UserRoles (Insert)
      - CMS.AuditLog (Insert)
      - CMS.Seq_EnrolmentNo (Sequence)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ADM_Application_ConfirmToStudent
    @ApplicationId           INT,
    @BatchId                 INT,
    @SectionId               INT,
    @StudentTempPasswordHash NVARCHAR(255) = NULL,
    @TempPasswordPlain       NVARCHAR(255) = NULL,
    @RequestingUserId        INT,
    @ActingUserName          NVARCHAR(100) = N'anb',
    @CorrelationId           UNIQUEIDENTIFIER = NULL,
    @StudentId               INT OUTPUT,
    @EnrolmentNo             NVARCHAR(30) OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @AppStatus VARCHAR(20);
    DECLARE @ExistingStudentId INT;
    DECLARE @AcademicYearId INT;
    DECLARE @ProgramId INT;
    DECLARE @FirstName NVARCHAR(100);
    DECLARE @LastName NVARCHAR(100);
    DECLARE @DOB DATE;
    DECLARE @Gender VARCHAR(15);
    DECLARE @Email NVARCHAR(200);
    DECLARE @Mobile NVARCHAR(20);
    DECLARE @Address NVARCHAR(500);
    DECLARE @GuardianName NVARCHAR(150);
    DECLARE @GuardianMobile NVARCHAR(20);
    DECLARE @ConsentGivenOn DATETIME2(0);
    DECLARE @YearStart INT;
    DECLARE @SeqVal BIGINT;
    DECLARE @GuardianId INT;
    DECLARE @NewUserId INT;
    DECLARE @StuRoleId INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @AppStatus         = a.Status,
            @ExistingStudentId = a.ConvertedStudentId,
            @AcademicYearId    = a.AcademicYearId,
            @ProgramId         = a.ProgramId,
            @FirstName         = a.FirstName,
            @LastName          = a.LastName,
            @DOB               = a.DOB,
            @Gender            = a.Gender,
            @Email             = a.Email,
            @Mobile            = a.Mobile,
            @Address           = a.Address,
            @GuardianName      = a.GuardianName,
            @GuardianMobile    = a.GuardianMobile,
            @ConsentGivenOn    = a.ConsentGivenOn
        FROM CMS.Applications a WITH (UPDLOCK, HOLDLOCK)
        WHERE a.ApplicationId = @ApplicationId
          AND a.isDeleted = 0;

        IF @AppStatus IS NULL
            THROW 50001, 'Application not found.', 1;

        IF @ExistingStudentId IS NOT NULL
            THROW 50002, 'Application has already been converted to a student.', 1;

        IF @AppStatus <> 'Admitted'
            THROW 50004, 'Only Admitted applications can be confirmed to a student.', 1;

        DECLARE @MaxStudents INT = (
            SELECT p.MaxStudents
            FROM CMS.Tenants t
            JOIN CMS.Plans p ON p.PlanId = t.PlanId
            WHERE t.TenantId = @TenantId AND t.isDeleted = 0 AND p.isDeleted = 0
        );
        IF @MaxStudents IS NOT NULL AND @MaxStudents > 0
        BEGIN
            DECLARE @ActiveStudentCount INT = (
                SELECT COUNT(1)
                FROM CMS.Students WITH (UPDLOCK, HOLDLOCK)
                WHERE TenantId = @TenantId AND Status = 'Active' AND isDeleted = 0
            );
            IF @ActiveStudentCount >= @MaxStudents
                THROW 50003, 'PLAN_QUOTA_EXCEEDED: Active student limit for this subscription plan has been reached.', 1;
        END

        IF NOT EXISTS (SELECT 1 FROM CMS.Batches WHERE BatchId = @BatchId AND TenantId = @TenantId AND isDeleted = 0)
            THROW 50001, 'Batch not found.', 1;

        EXEC CMS.usp_MST_CheckSectionCapacity
            @TenantId = @TenantId,
            @SectionId = @SectionId,
            @AddingCount = 1;

        SELECT @YearStart = YEAR(ay.StartDate)
        FROM CMS.AcademicYears ay
        WHERE ay.AcademicYearId = @AcademicYearId AND ay.isDeleted = 0;

        DECLARE @FormattedEnrSeq NVARCHAR(40);
        EXEC CMS.usp_SYS_NextSequenceValue
            @TenantId       = @TenantId,
            @SequenceName   = 'EnrolmentNo',
            @ActingUserName = @ActingUserName,
            @NextNumber     = @SeqVal OUTPUT,
            @FormattedValue = @FormattedEnrSeq OUTPUT;
        SET @EnrolmentNo = CONCAT(N'ENR-', COALESCE(@YearStart, YEAR(@Now)), N'-', RIGHT(CONCAT(N'000000', @SeqVal), 6));

        INSERT INTO CMS.Students (
            TenantId,
            EnrolmentNo, FirstName, LastName, DOB, Gender, Email, Mobile, Address,
            ProgramId, BatchId, SectionId, CurrentSemesterNo, Status, ApplicationId,
            AdmissionDate, ConsentGivenOn, createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @EnrolmentNo, @FirstName, @LastName, @DOB, @Gender, @Email, @Mobile, @Address,
            @ProgramId, @BatchId, @SectionId, 1, 'Active', @ApplicationId,
            CAST(@Now AS DATE), @ConsentGivenOn, @ActingUserName, @Now,
            CONCAT(N'Confirmed from application ', @ApplicationId), @CorrelationId
        );

        SET @StudentId = SCOPE_IDENTITY();

        INSERT INTO CMS.StudentEnrollments (
            TenantId,
            StudentId, AcademicYearId, SemesterNo, SectionId, Status,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @StudentId, @AcademicYearId, 1, @SectionId, 'Enrolled',
            @ActingUserName, @Now, N'Initial Semester 1 enrollment', @CorrelationId
        );

        INSERT INTO CMS.Guardians (
            TenantId,
            Name, Relation, Mobile, createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @GuardianName, 'Guardian', @GuardianMobile,
            @ActingUserName, @Now, N'Auto-created from admission application', @CorrelationId
        );
        SET @GuardianId = SCOPE_IDENTITY();

        INSERT INTO CMS.StudentGuardians (
            TenantId,
            StudentId, GuardianId, IsPrimary, createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @StudentId, @GuardianId, 1, @ActingUserName, @Now, N'Primary guardian linked', @CorrelationId
        );

        IF @StudentTempPasswordHash IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM CMS.Users WHERE UserName = @EnrolmentNo AND isDeleted = 0)
        BEGIN
            INSERT INTO CMS.Users (
                TenantId,
                UserName, Email, PasswordHash, IssuedTempPassword, MustChangePassword, IsActive,
                LinkedEntityType, LinkedEntityId, createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @EnrolmentNo,
                CASE WHEN EXISTS (SELECT 1 FROM CMS.Users WHERE Email = @Email AND isDeleted = 0) THEN NULL ELSE @Email END,
                @StudentTempPasswordHash, NULLIF(@TempPasswordPlain, N''), 0, 1,
                'Student', @StudentId, @ActingUserName, @Now, N'Student portal account auto-provisioned', @CorrelationId
            );
            SET @NewUserId = SCOPE_IDENTITY();

            SELECT @StuRoleId = RoleId FROM CMS.Roles WHERE RoleCode = 'STU' AND isDeleted = 0;
            IF @StuRoleId IS NOT NULL
            BEGIN
                INSERT INTO CMS.UserRoles (TenantId, UserId, RoleId, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @NewUserId, @StuRoleId, @ActingUserName, @Now, N'Student role auto-assigned', @CorrelationId);
            END
        END

        UPDATE CMS.Applications
        SET ConvertedStudentId = @StudentId,
            updatedBy          = @ActingUserName,
            updatedAt          = @Now,
            correlationId      = @CorrelationId,
            logs               = CONCAT(N'Converted to Student ', @EnrolmentNo)
        WHERE ApplicationId = @ApplicationId;

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Students', CONVERT(NVARCHAR(50), @StudentId), 'Create', NULL,
            CONCAT(N'{"enrolmentNo":"', @EnrolmentNo, N'","applicationId":', @ApplicationId, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Admission confirmed to student record'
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
   1. Procedure Name : CMS.usp_ADM_Application_Search
      Purpose        : Paged search over admission applications with filters
                       for status, program, academic year, category, and text.
   2. Parameters     :
      - @AcademicYearId | INT NULL           | INPUT  | Optional academic year filter
      - @ProgramId      | INT NULL           | INPUT  | Optional program filter
      - @Status         | VARCHAR(20) NULL   | INPUT  | Optional status filter
      - @Category       | VARCHAR(20) NULL   | INPUT  | Optional category filter
      - @Search         | NVARCHAR(100) NULL | INPUT  | ApplicationNo/Name/Email/Mobile
      - @PageNo         | INT = 1            | INPUT  | 1-based page number
      - @PageSize       | INT = 20           | INPUT  | Page size (1..100)
      - @SortBy         | NVARCHAR(50)       | INPUT  | Allow-listed sort column
      - @SortDir        | VARCHAR(4)         | INPUT  | ASC or DESC
      - @TotalCount     | INT OUTPUT         | OUTPUT | Total matching applications
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Applications (Read)
      - CMS.Programs (Read)
      - CMS.AcademicYears (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ADM_Application_Search
    @AcademicYearId INT = NULL,
    @ProgramId      INT = NULL,
    @Status         VARCHAR(20) = NULL,
    @Category       VARCHAR(20) = NULL,
    @Search         NVARCHAR(100) = NULL,
    @PageNo         INT = 1,
    @PageSize       INT = 20,
    @SortBy         NVARCHAR(50) = N'ApplicationId',
    @SortDir        VARCHAR(4) = 'DESC',
    @TotalCount     INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @PageNo < 1 SET @PageNo = 1;
    IF @PageSize < 1 OR @PageSize > 100 SET @PageSize = 20;
    IF UPPER(@SortDir) NOT IN ('ASC','DESC') SET @SortDir = 'DESC';

    SELECT @TotalCount = COUNT(1)
    FROM CMS.Applications a
    WHERE a.isDeleted = 0
      AND (@AcademicYearId IS NULL OR a.AcademicYearId = @AcademicYearId)
      AND (@ProgramId IS NULL OR a.ProgramId = @ProgramId)
      AND (@Status IS NULL OR a.Status = @Status)
      AND (@Category IS NULL OR a.Category = @Category)
      AND (
          @Search IS NULL
          OR a.ApplicationNo LIKE N'%' + @Search + N'%'
          OR a.FirstName LIKE N'%' + @Search + N'%'
          OR a.LastName LIKE N'%' + @Search + N'%'
          OR a.Email LIKE N'%' + @Search + N'%'
          OR a.Mobile LIKE N'%' + @Search + N'%'
      );

    SELECT
        a.ApplicationId,
        a.ApplicationNo,
        a.AcademicYearId,
        ay.Name AS AcademicYearName,
        a.ProgramId,
        p.Code AS ProgramCode,
        p.Name AS ProgramName,
        a.FirstName,
        a.LastName,
        a.Email,
        a.Mobile,
        a.Category,
        a.PreviousMarksPercent,
        a.EntranceScore,
        a.Status,
        a.SubmittedOn,
        a.ConvertedStudentId,
        a.createdAt,
        a.rowVersion
    FROM CMS.Applications a
    JOIN CMS.Programs p ON p.ProgramId = a.ProgramId
    JOIN CMS.AcademicYears ay ON ay.AcademicYearId = a.AcademicYearId
    WHERE a.isDeleted = 0
      AND (@AcademicYearId IS NULL OR a.AcademicYearId = @AcademicYearId)
      AND (@ProgramId IS NULL OR a.ProgramId = @ProgramId)
      AND (@Status IS NULL OR a.Status = @Status)
      AND (@Category IS NULL OR a.Category = @Category)
      AND (
          @Search IS NULL
          OR a.ApplicationNo LIKE N'%' + @Search + N'%'
          OR a.FirstName LIKE N'%' + @Search + N'%'
          OR a.LastName LIKE N'%' + @Search + N'%'
          OR a.Email LIKE N'%' + @Search + N'%'
          OR a.Mobile LIKE N'%' + @Search + N'%'
      )
    ORDER BY
        CASE WHEN @SortBy = N'PreviousMarksPercent' AND @SortDir = 'ASC'  THEN a.PreviousMarksPercent END ASC,
        CASE WHEN @SortBy = N'PreviousMarksPercent' AND @SortDir = 'DESC' THEN a.PreviousMarksPercent END DESC,
        CASE WHEN @SortBy = N'ApplicationNo'        AND @SortDir = 'ASC'  THEN a.ApplicationNo END ASC,
        CASE WHEN @SortBy = N'ApplicationNo'        AND @SortDir = 'DESC' THEN a.ApplicationNo END DESC,
        CASE WHEN @SortBy = N'ApplicationId'        AND @SortDir = 'ASC'  THEN a.ApplicationId END ASC,
        a.ApplicationId DESC
    OFFSET (@PageNo - 1) * @PageSize ROWS
    FETCH NEXT @PageSize ROWS ONLY;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ADM_Application_GetDetail
      Purpose        : Returns full application detail (header, documents,
                       payment, status history) for staff, OR masked public
                       tracker status by ApplicationNo + DOB (FR-ADM-04/07).
   2. Parameters     :
      - @ApplicationId | INT NULL          | INPUT | Admin detail lookup ID
      - @ApplicationNo | NVARCHAR(30) NULL | INPUT | Public tracker ApplicationNo
      - @DOB           | DATE NULL         | INPUT | Public tracker DOB verification
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Applications (Read)
      - CMS.Programs (Read)
      - CMS.AcademicYears (Read)
      - CMS.ApplicationDocuments (Read)
      - CMS.Payments (Read)
      - CMS.ApplicationStatusHistory (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ADM_Application_GetDetail
    @ApplicationId INT = NULL,
    @ApplicationNo NVARCHAR(30) = NULL,
    @DOB           DATE = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @ApplicationNo IS NOT NULL AND @DOB IS NOT NULL
    BEGIN
        -- Public masked tracker lookup (FR-ADM-07)
        SELECT
            a.ApplicationId,
            a.ApplicationNo,
            CONCAT(LEFT(a.FirstName, 1), N'*** ', LEFT(a.LastName, 1), N'***') AS MaskedName,
            p.Code AS ProgramCode,
            p.Name AS ProgramName,
            ay.Name AS AcademicYearName,
            a.Status,
            a.SubmittedOn
        FROM CMS.Applications a
        JOIN CMS.Programs p ON p.ProgramId = a.ProgramId
        JOIN CMS.AcademicYears ay ON ay.AcademicYearId = a.AcademicYearId
        WHERE a.ApplicationNo = @ApplicationNo
          AND a.DOB = @DOB
          AND a.isDeleted = 0;

        SELECT
            h.FromStatus,
            h.ToStatus,
            h.Remarks,
            h.ChangedOn
        FROM CMS.ApplicationStatusHistory h
        JOIN CMS.Applications a ON a.ApplicationId = h.ApplicationId
        WHERE a.ApplicationNo = @ApplicationNo
          AND a.DOB = @DOB
          AND a.isDeleted = 0
        ORDER BY h.ChangedOn DESC;

        RETURN;
    END

    -- Admin full multi-resultset detail
    SELECT
        a.*,
        p.Code AS ProgramCode,
        p.Name AS ProgramName,
        ay.Name AS AcademicYearName
    FROM CMS.Applications a
    JOIN CMS.Programs p ON p.ProgramId = a.ProgramId
    JOIN CMS.AcademicYears ay ON ay.AcademicYearId = a.AcademicYearId
    WHERE a.ApplicationId = @ApplicationId
      AND a.isDeleted = 0;

    SELECT
        d.DocumentId, d.ApplicationId, d.DocType, d.FileName, d.StoredPath,
        d.MimeType, d.SizeBytes, d.createdAt
    FROM CMS.ApplicationDocuments d
    WHERE d.ApplicationId = @ApplicationId
      AND d.isDeleted = 0
    ORDER BY d.DocumentId;

    SELECT
        pay.PaymentId, pay.ReceiptNo, pay.Mode, pay.TotalAmount, pay.PaymentDate,
        pay.GatewayOrderId, pay.GatewayTxnId, pay.Status
    FROM CMS.Payments pay
    JOIN CMS.Applications a ON a.ApplicationFeePaymentId = pay.PaymentId
    WHERE a.ApplicationId = @ApplicationId
      AND pay.isDeleted = 0;

    SELECT
        h.HistoryId, h.FromStatus, h.ToStatus, h.Remarks, h.ChangedBy, h.ChangedOn
    FROM CMS.ApplicationStatusHistory h
    WHERE h.ApplicationId = @ApplicationId
    ORDER BY h.ChangedOn DESC, h.HistoryId DESC;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ADM_ApplicationDocument_Manage
      Purpose        : Inserts, retrieves, lists, or soft-deletes applicant
                       document metadata (<= 2 MB limit enforced) + AuditLog.
   2. Parameters     :
      - @Action        | VARCHAR(20)           | INPUT  | Insert / GetById / List / Delete
      - @DocumentId    | INT NULL OUTPUT       | IN/OUT | DocumentId PK
      - @ApplicationId | INT NULL              | INPUT  | Parent ApplicationId
      - @DocType       | VARCHAR(30) NULL      | INPUT  | Document category
      - @FileName      | NVARCHAR(255) NULL    | INPUT  | Sanitized original file name
      - @StoredPath    | NVARCHAR(500) NULL    | INPUT  | Out-of-web-root file path
      - @MimeType      | VARCHAR(80) NULL      | INPUT  | Verified MIME type
      - @SizeBytes     | INT NULL              | INPUT  | File byte size (1..2097152)
      - @ActingUserName| NVARCHAR(100)         | INPUT  | Acting username
      - @CorrelationId | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.ApplicationDocuments (Read, Insert, Update)
      - CMS.Applications (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ADM_ApplicationDocument_Manage
    @Action         VARCHAR(20),
    @DocumentId     INT = NULL OUTPUT,
    @ApplicationId  INT = NULL,
    @DocType        VARCHAR(30) = NULL,
    @FileName       NVARCHAR(255) = NULL,
    @StoredPath     NVARCHAR(500) = NULL,
    @MimeType       VARCHAR(80) = NULL,
    @SizeBytes      INT = NULL,
    @ActingUserName NVARCHAR(100) = N'PublicWeb',
    @CorrelationId  UNIQUEIDENTIFIER = NULL,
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
        SELECT DocumentId, ApplicationId, DocType, FileName, StoredPath, MimeType, SizeBytes, createdAt
        FROM CMS.ApplicationDocuments
        WHERE ApplicationId = @ApplicationId AND isDeleted = 0
        ORDER BY DocumentId;
        RETURN;
    END

    IF @Action = 'GetById'
    BEGIN
        SELECT DocumentId, ApplicationId, DocType, FileName, StoredPath, MimeType, SizeBytes, createdAt
        FROM CMS.ApplicationDocuments
        WHERE DocumentId = @DocumentId AND isDeleted = 0;
        RETURN;
    END

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Insert'
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM CMS.Applications WHERE ApplicationId = @ApplicationId AND isDeleted = 0)
                THROW 50001, 'Application not found.', 1;

            IF @SizeBytes IS NULL OR @SizeBytes <= 0 OR @SizeBytes > 2097152
                THROW 50004, 'Document size must be between 1 byte and 2 MB.', 1;

            INSERT INTO CMS.ApplicationDocuments (
                TenantId,
                ApplicationId, DocType, FileName, StoredPath, MimeType, SizeBytes,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @ApplicationId, @DocType, @FileName, @StoredPath, @MimeType, @SizeBytes,
                @ActingUserName, @Now, N'Application document uploaded', @CorrelationId
            );
            SET @DocumentId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'Delete'
        BEGIN
            UPDATE CMS.ApplicationDocuments
            SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now,
                logs = N'Document soft-deleted', correlationId = @CorrelationId
            WHERE DocumentId = @DocumentId AND isDeleted = 0;

            IF @@ROWCOUNT = 0 THROW 50001, 'Document not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported ApplicationDocument action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'ApplicationDocuments', CONVERT(NVARCHAR(50), @DocumentId), CASE WHEN @Action = 'Insert' THEN 'Create' ELSE 'Delete' END, NULL,
                CONCAT(N'{"applicationId":', COALESCE(@ApplicationId, 0), N',"docType":"', COALESCE(@DocType, N''), N'"}'),
                NULL, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Application document ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ADM_Quota_GetUpdate
      Purpose        : Lists or updates category seat quotas per Program and
                       AcademicYear with AuditLog tracking (FR-ADM-05).
   2. Parameters     :
      - @Action           | VARCHAR(15)           | INPUT | List or Upsert
      - @ProgramId        | INT NULL              | INPUT | Target ProgramId
      - @AcademicYearId   | INT NULL              | INPUT | Target AcademicYearId
      - @QuotasJson       | NVARCHAR(MAX) NULL    | INPUT | JSON array [{category, seats}]
      - @RequestingUserId | INT NULL              | INPUT | Admin/Registrar UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Acting username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Quotas (Read, Insert, Update)
      - CMS.Programs (Read)
      - CMS.AcademicYears (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ADM_Quota_GetUpdate
    @Action           VARCHAR(15) = 'List',
    @ProgramId        INT = NULL,
    @AcademicYearId   INT = NULL,
    @QuotasJson       NVARCHAR(MAX) = NULL,
    @RequestingUserId INT = NULL,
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
            q.QuotaId, q.ProgramId, p.Code AS ProgramCode, p.Name AS ProgramName,
            q.AcademicYearId, ay.Name AS AcademicYearName, q.Category, q.Seats, q.rowVersion
        FROM CMS.Quotas q
        JOIN CMS.Programs p ON p.ProgramId = q.ProgramId
        JOIN CMS.AcademicYears ay ON ay.AcademicYearId = q.AcademicYearId
        WHERE q.isDeleted = 0
          AND (@ProgramId IS NULL OR q.ProgramId = @ProgramId)
          AND (@AcademicYearId IS NULL OR q.AcademicYearId = @AcademicYearId)
        ORDER BY q.ProgramId, q.Category;
        RETURN;
    END

    IF @Action <> 'Upsert' OR @ProgramId IS NULL OR @AcademicYearId IS NULL OR @QuotasJson IS NULL OR ISJSON(@QuotasJson) = 0
        THROW 50004, 'Valid ProgramId, AcademicYearId, and JSON QuotasJson are required.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @Items TABLE (Category VARCHAR(20) NOT NULL, Seats INT NOT NULL);

    INSERT INTO @Items (Category, Seats)
    SELECT LTRIM(RTRIM(JSON_VALUE(value, '$.category'))), TRY_CAST(JSON_VALUE(value, '$.seats') AS INT)
    FROM OPENJSON(@QuotasJson);

    IF EXISTS (SELECT 1 FROM @Items WHERE Seats IS NULL OR Seats < 0 OR NULLIF(Category, '') IS NULL)
        THROW 50004, 'Each quota item must specify a valid Category and non-negative Seats.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE q
        SET q.Seats = i.Seats, q.updatedBy = @ActingUserName, q.updatedAt = @Now,
            q.correlationId = @CorrelationId, q.logs = N'Quota seats updated'
        FROM CMS.Quotas q
        JOIN @Items i ON i.Category = q.Category
        WHERE q.ProgramId = @ProgramId AND q.AcademicYearId = @AcademicYearId AND q.isDeleted = 0;

        INSERT INTO CMS.Quotas (TenantId, ProgramId, AcademicYearId, Category, Seats, createdBy, createdAt, logs, correlationId) SELECT @TenantId, @ProgramId, @AcademicYearId, i.Category, i.Seats, @ActingUserName, @Now, N'Quota seats created', @CorrelationId
        FROM @Items i
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.Quotas q
            WHERE q.ProgramId = @ProgramId AND q.AcademicYearId = @AcademicYearId AND q.Category = i.Category AND q.isDeleted = 0
        );

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Quotas', CONCAT(@ProgramId, N'-', @AcademicYearId), 'Update', NULL, @QuotasJson, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Program quotas updated');

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ADM_Analytics_Get
      Purpose        : Returns admission conversion funnel, program-wise counts,
                       category distribution, and source-channel metrics for
                       GET /admissions/analytics (FR-ADM-08).
   2. Parameters     :
      - @AcademicYearId | INT NULL | INPUT | Target AcademicYearId (NULL=active)
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:54:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:54:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Applications (Read)
      - CMS.Programs (Read)
      - CMS.AcademicYears (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ADM_Analytics_Get
    @AcademicYearId INT = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @AcademicYearId IS NULL
        SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0;

    -- Resultset 1: Funnel by Status
    SELECT Status, COUNT(1) AS ApplicationCount
    FROM CMS.Applications
    WHERE isDeleted = 0 AND (@AcademicYearId IS NULL OR AcademicYearId = @AcademicYearId)
    GROUP BY Status;

    -- Resultset 2: Program-wise breakdown
    SELECT
        p.ProgramId, p.Code AS ProgramCode, p.Name AS ProgramName,
        COUNT(a.ApplicationId) AS TotalApplications,
        SUM(CASE WHEN a.Status = 'Admitted' THEN 1 ELSE 0 END) AS AdmittedCount,
        SUM(CASE WHEN a.ConvertedStudentId IS NOT NULL THEN 1 ELSE 0 END) AS EnrolledCount
    FROM CMS.Programs p
    LEFT JOIN CMS.Applications a
        ON a.ProgramId = p.ProgramId AND a.isDeleted = 0
       AND (@AcademicYearId IS NULL OR a.AcademicYearId = @AcademicYearId)
    WHERE p.isDeleted = 0
    GROUP BY p.ProgramId, p.Code, p.Name
    ORDER BY p.Code;

    -- Resultset 3: Category & SourceChannel breakdown
    SELECT
        Category,
        COALESCE(SourceChannel, 'Unspecified') AS SourceChannel,
        COUNT(1) AS ApplicationCount
    FROM CMS.Applications
    WHERE isDeleted = 0 AND (@AcademicYearId IS NULL OR AcademicYearId = @AcademicYearId)
    GROUP BY Category, COALESCE(SourceChannel, 'Unspecified');
END;
GO