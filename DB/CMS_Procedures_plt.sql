/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_plt.sql
   Purpose     : Platform SuperAdmin (PSA), SaaS Subscription Plans, College
                 Onboarding & Provisioning, Cross-Tenant Monitoring, and
                 Per-Tenant Sequence generation stored procedures under CMS.
   Standards   :
     - Schema: CMS (CMS.usp_PLT_*, CMS.usp_SYS_NextSequenceValue)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-03 19:22:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-03 19:22:00 IST (anb) - Initial PLT & multi-tenant sequence procedures (Phase MT-1.5)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_SYS_NextSequenceValue
      Purpose        : Atomically increments and formats a per-tenant sequence
                       value from CMS.TenantSequences (ApplicationNo,
                       EnrolmentNo, HallTicketNo, ReceiptNo).
   2. Parameters     :
      - @TenantId       | INT          | INPUT  | Owning college TenantId
      - @SequenceName   | VARCHAR(40)  | INPUT  | Sequence key name
      - @ActingUserName | NVARCHAR(100)| INPUT  | Acting username
      - @NextNumber     | BIGINT       | OUTPUT | Incremented numeric value
      - @FormattedValue | NVARCHAR(40) | OUTPUT | Prefix + zero-padded code
   3. Created On     : 2026-12-03 19:22:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:22:00 IST (anb) - Initial creation (Phase MT-1.5)
   4. Related Tables Used :
      - CMS.TenantSequences (Read, Write)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_SYS_NextSequenceValue
    @TenantId       INT,
    @SequenceName   VARCHAR(40),
    @ActingUserName NVARCHAR(100) = N'SYSTEM',
    @NextNumber     BIGINT        OUTPUT,
    @FormattedValue NVARCHAR(40)  OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Prefix NVARCHAR(20);
    DECLARE @OwnTran BIT = 0;

    BEGIN TRY
        IF @@TRANCOUNT = 0
        BEGIN
            SET @OwnTran = 1;
            BEGIN TRANSACTION;
        END

        UPDATE ts WITH (UPDLOCK, HOLDLOCK)
        SET
            @NextNumber    = ts.CurrentValue + 1,
            ts.CurrentValue = ts.CurrentValue + 1,
            @Prefix         = ts.Prefix,
            ts.updatedBy    = @ActingUserName,
            ts.updatedAt    = SYSUTCDATETIME()
        FROM CMS.TenantSequences ts
        WHERE ts.TenantId = @TenantId
          AND ts.SequenceName = @SequenceName
          AND ts.isDeleted = 0;

        IF @@ROWCOUNT = 0
        BEGIN
            SET @Prefix = CASE @SequenceName
                WHEN 'ApplicationNo' THEN N'APP-2026-'
                WHEN 'EnrolmentNo'   THEN N'26ENR'
                WHEN 'HallTicketNo'  THEN N'HT-2026-'
                WHEN 'ReceiptNo'     THEN N'RCP-2627-'
                ELSE N'DOC-'
            END;
            SET @NextNumber = 1;

            INSERT INTO CMS.TenantSequences (TenantId, SequenceName, CurrentValue, Prefix, createdBy, logs)
            VALUES (@TenantId, @SequenceName, 1, @Prefix, @ActingUserName, N'Auto-initialized tenant sequence');
        END

        SET @FormattedValue = @Prefix + RIGHT(N'000000' + CAST(@NextNumber AS NVARCHAR(20)), 6);

        IF @OwnTran = 1
            COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @OwnTran = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_User_ValidateLogin
      Purpose        : Authenticates a Platform SuperAdmin (PSA) account from
                       CMS.PlatformUsers separately from college CMS.Users.
   2. Parameters     :
      - @UserName | NVARCHAR(200) | INPUT | Submitted platform username or email
   3. Created On     : 2026-12-03 19:22:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:22:00 IST (anb) - Initial creation (Phase MT-1.5)
   4. Related Tables Used :
      - CMS.PlatformUsers (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_User_ValidateLogin
    @UserName NVARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SELECT TOP (1)
        pu.PlatformUserId,
        pu.UserName,
        pu.Email,
        pu.PasswordHash,
        pu.RoleCode,
        pu.IsActive,
        pu.active,
        pu.TwoFactorEnabled,
        pu.FailedAttempts,
        pu.LockoutUntil,
        pu.SecurityStamp,
        pu.LastLoginOn,
        pu.rowVersion
    FROM CMS.PlatformUsers pu
    WHERE (pu.UserName = @UserName OR pu.Email = @UserName)
      AND pu.isDeleted = 0;
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Plan_CRUD
      Purpose        : Lists public or all SaaS subscription Plans, or creates,
                       updates, and soft-deletes a Plan.
   2. Parameters     :
      - @Action             | VARCHAR(15)      | INPUT | List / GetById / Upsert / Delete
      - @PlanId             | INT NULL         | INPUT | Target PlanId
      - @Code               | NVARCHAR(30)     | INPUT | Plan code
      - @Name               | NVARCHAR(100)    | INPUT | Plan name
      - @Description        | NVARCHAR(500)    | INPUT | Plan description
      - @MonthlyPriceInr    | DECIMAL(12,2)    | INPUT | Monthly price in INR
      - @AnnualPriceInr     | DECIMAL(12,2)    | INPUT | Annual price in INR
      - @MaxStudents        | INT              | INPUT | Student limit
      - @MaxStaff           | INT              | INPUT | Staff limit
      - @MaxStorageMb       | INT              | INPUT | Storage limit MB
      - @EnabledModulesJson | NVARCHAR(MAX)    | INPUT | JSON array of modules
      - @IsPublic           | BIT              | INPUT | Public visibility flag
      - @PublicOnly         | BIT              | INPUT | Filter to public active plans
      - @RowVer             | BINARY(8) NULL   | INPUT | Optimistic concurrency token
      - @ActingUserName     | NVARCHAR(100)    | INPUT | Acting Platform SuperAdmin
      - @CorrelationId      | UNIQUEIDENTIFIER | INPUT | Request trace correlation ID
   3. Created On     : 2026-12-03 19:22:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:22:00 IST (anb) - Initial creation (Phase MT-1.5)
   4. Related Tables Used :
      - CMS.Plans (Read, Write)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Plan_CRUD
    @Action             VARCHAR(15),
    @PlanId             INT = NULL,
    @Code               NVARCHAR(30) = NULL,
    @Name               NVARCHAR(100) = NULL,
    @Description        NVARCHAR(500) = NULL,
    @MonthlyPriceInr    DECIMAL(12,2) = NULL,
    @AnnualPriceInr     DECIMAL(12,2) = NULL,
    @MaxStudents        INT = NULL,
    @MaxStaff           INT = NULL,
    @MaxStorageMb       INT = NULL,
    @EnabledModulesJson NVARCHAR(MAX) = NULL,
    @IsPublic           BIT = 1,
    @PublicOnly         BIT = 0,
    @RowVer             BINARY(8) = NULL,
    @ActingUserName     NVARCHAR(100) = N'SYSTEM',
    @CorrelationId      UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Action = 'List'
    BEGIN
        SELECT
            PlanId, Code, Name, [Description], MonthlyPriceInr, AnnualPriceInr,
            MaxStudents, MaxStaff, MaxStorageMb, EnabledModulesJson, IsPublic,
            active, createdAt, rowVersion
        FROM CMS.Plans
        WHERE isDeleted = 0
          AND (@PublicOnly = 0 OR (IsPublic = 1 AND active = 1))
        ORDER BY MonthlyPriceInr ASC, PlanId ASC;
        RETURN;
    END

    IF @Action = 'GetById'
    BEGIN
        SELECT
            PlanId, Code, Name, [Description], MonthlyPriceInr, AnnualPriceInr,
            MaxStudents, MaxStaff, MaxStorageMb, EnabledModulesJson, IsPublic,
            active, createdAt, rowVersion
        FROM CMS.Plans
        WHERE PlanId = @PlanId AND isDeleted = 0;
        RETURN;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Upsert'
        BEGIN
            IF @PlanId IS NULL OR @PlanId = 0
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.Plans WHERE Code = @Code AND isDeleted = 0)
                    THROW 50002, 'Plan code already exists.', 1;

                INSERT INTO CMS.Plans (
                    Code, Name, [Description], MonthlyPriceInr, AnnualPriceInr,
                    MaxStudents, MaxStaff, MaxStorageMb, EnabledModulesJson, IsPublic,
                    createdBy, correlationId, logs
                )
                VALUES (
                    UPPER(LTRIM(RTRIM(@Code))), @Name, @Description, @MonthlyPriceInr, @AnnualPriceInr,
                    @MaxStudents, @MaxStaff, @MaxStorageMb, @EnabledModulesJson, @IsPublic,
                    @ActingUserName, @CorrelationId, N'Plan created'
                );

                SET @PlanId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.Plans WHERE Code = @Code AND PlanId <> @PlanId AND isDeleted = 0)
                    THROW 50002, 'Plan code already exists.', 1;

                UPDATE CMS.Plans
                SET
                    Code               = UPPER(LTRIM(RTRIM(@Code))),
                    Name               = @Name,
                    [Description]      = @Description,
                    MonthlyPriceInr    = @MonthlyPriceInr,
                    AnnualPriceInr     = @AnnualPriceInr,
                    MaxStudents        = @MaxStudents,
                    MaxStaff           = @MaxStaff,
                    MaxStorageMb       = @MaxStorageMb,
                    EnabledModulesJson = @EnabledModulesJson,
                    IsPublic           = @IsPublic,
                    updatedBy          = @ActingUserName,
                    updatedAt          = SYSUTCDATETIME(),
                    correlationId      = @CorrelationId,
                    logs               = N'Plan updated'
                WHERE PlanId = @PlanId
                  AND isDeleted = 0
                  AND (@RowVer IS NULL OR rowVersion = @RowVer);

                IF @@ROWCOUNT = 0
                    THROW 50009, 'Concurrency conflict or plan not found.', 1;
            END

            SELECT
                PlanId, Code, Name, [Description], MonthlyPriceInr, AnnualPriceInr,
                MaxStudents, MaxStaff, MaxStorageMb, EnabledModulesJson, IsPublic,
                active, createdAt, rowVersion
            FROM CMS.Plans
            WHERE PlanId = @PlanId;
        END
        ELSE IF @Action = 'Delete'
        BEGIN
            IF EXISTS (SELECT 1 FROM CMS.Tenants WHERE PlanId = @PlanId AND isDeleted = 0)
                THROW 50003, 'Cannot delete plan assigned to active tenants.', 1;

            UPDATE CMS.Plans
            SET
                isDeleted     = 1,
                active        = 0,
                updatedBy     = @ActingUserName,
                updatedAt     = SYSUTCDATETIME(),
                correlationId = @CorrelationId,
                logs          = N'Plan soft-deleted'
            WHERE PlanId = @PlanId AND isDeleted = 0;

            IF @@ROWCOUNT = 0
                THROW 50001, 'Plan not found.', 1;
        END
        ELSE
        BEGIN
            THROW 50004, 'Unsupported action for CMS.usp_PLT_Plan_CRUD.', 1;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Onboarding_Submit
      Purpose        : Saves a public college plan-purchase and onboarding
                       request into CMS.TenantOnboardingRequests for Platform
                       SuperAdmin verification and approval.
   2. Parameters     :
      - @CollegeName         | NVARCHAR(200)    | INPUT  | Purchasing college name
      - @DesiredSlug         | NVARCHAR(60)     | INPUT  | Desired subdomain slug
      - @DesiredCollegeCode  | NVARCHAR(20)     | INPUT  | Desired short login code
      - @OfficialEmail       | NVARCHAR(200)    | INPUT  | Official contact email
      - @ContactName         | NVARCHAR(150)    | INPUT  | Admin contact person
      - @ContactPhone        | NVARCHAR(30)     | INPUT  | Contact phone
      - @Address             | NVARCHAR(500)    | INPUT  | Campus address
      - @PlanId              | INT              | INPUT  | Selected PlanId
      - @BillingCycle        | VARCHAR(15)      | INPUT  | Monthly / Annual
      - @PaymentReference    | NVARCHAR(120)    | INPUT  | Payment UTR/txn ref
      - @PaymentProofPath    | NVARCHAR(500)    | INPUT  | Uploaded proof file path
      - @CorrelationId       | UNIQUEIDENTIFIER | INPUT  | Trace correlation ID
      - @OnboardingRequestId | BIGINT           | OUTPUT | Created request PK
      - @RequestNo           | NVARCHAR(30)     | OUTPUT | Generated request no
   3. Created On     : 2026-12-03 19:22:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:22:00 IST (anb) - Initial creation (Phase MT-1.5)
   4. Related Tables Used :
      - CMS.Plans (Read)
      - CMS.Tenants (Read)
      - CMS.TenantOnboardingRequests (Read, Write)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Onboarding_Submit
    @CollegeName         NVARCHAR(200),
    @DesiredSlug         NVARCHAR(60),
    @DesiredCollegeCode  NVARCHAR(20),
    @OfficialEmail       NVARCHAR(200),
    @ContactName         NVARCHAR(150),
    @ContactPhone        NVARCHAR(30),
    @Address             NVARCHAR(500),
    @PlanId              INT,
    @BillingCycle        VARCHAR(15),
    @PaymentReference    NVARCHAR(120) = NULL,
    @PaymentProofPath    NVARCHAR(500) = NULL,
    @CorrelationId       UNIQUEIDENTIFIER = NULL,
    @OnboardingRequestId BIGINT OUTPUT,
    @RequestNo           NVARCHAR(30) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @SlugNorm NVARCHAR(60) = LOWER(LTRIM(RTRIM(@DesiredSlug)));
    DECLARE @CodeNorm NVARCHAR(20) = UPPER(LTRIM(RTRIM(@DesiredCollegeCode)));
    DECLARE @QuotedAmount DECIMAL(12,2);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @QuotedAmount = CASE WHEN @BillingCycle = 'Annual' THEN p.AnnualPriceInr ELSE p.MonthlyPriceInr END
        FROM CMS.Plans p
        WHERE p.PlanId = @PlanId AND p.isDeleted = 0 AND p.active = 1;

        IF @QuotedAmount IS NULL
            THROW 50001, 'Selected subscription plan is invalid or inactive.', 1;

        IF EXISTS (SELECT 1 FROM CMS.Tenants WHERE Slug = @SlugNorm AND isDeleted = 0)
           OR EXISTS (SELECT 1 FROM CMS.TenantOnboardingRequests WHERE DesiredSlug = @SlugNorm AND [Status] IN ('PendingApproval','PaymentPending') AND isDeleted = 0)
            THROW 50002, 'Desired college subdomain slug is already taken or pending approval.', 1;

        IF EXISTS (SELECT 1 FROM CMS.Tenants WHERE CollegeCode = @CodeNorm AND isDeleted = 0)
           OR EXISTS (SELECT 1 FROM CMS.TenantOnboardingRequests WHERE DesiredCollegeCode = @CodeNorm AND [Status] IN ('PendingApproval','PaymentPending') AND isDeleted = 0)
            THROW 50002, 'Desired college code is already taken or pending approval.', 1;

        DECLARE @NextSeq BIGINT = COALESCE((SELECT MAX(OnboardingRequestId) FROM CMS.TenantOnboardingRequests), 0) + 1;
        SET @RequestNo = N'ONB-2026-' + RIGHT(N'000000' + CAST(@NextSeq AS NVARCHAR(20)), 6);

        INSERT INTO CMS.TenantOnboardingRequests (
            RequestNo, CollegeName, DesiredSlug, DesiredCollegeCode, OfficialEmail,
            ContactName, ContactPhone, Address, PlanId, BillingCycle, QuotedAmountInr,
            PaymentReference, PaymentProofPath, [Status], createdBy, correlationId, logs
        )
        VALUES (
            @RequestNo, @CollegeName, @SlugNorm, @CodeNorm, @OfficialEmail,
            @ContactName, @ContactPhone, @Address, @PlanId, @BillingCycle, @QuotedAmount,
            @PaymentReference, @PaymentProofPath, 'PendingApproval', N'PUB', @CorrelationId,
            N'Public college onboarding request submitted'
        );

        SET @OnboardingRequestId = SCOPE_IDENTITY();

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Onboarding_Query
      Purpose        : Lists paged onboarding requests for Platform SuperAdmin
                       or retrieves a single onboarding request status by
                       RequestNo / ID.
   2. Parameters     :
      - @Action              | VARCHAR(15)   | INPUT  | List / GetByNo / GetById
      - @OnboardingRequestId | BIGINT NULL   | INPUT  | Target OnboardingRequestId
      - @RequestNo           | NVARCHAR(30)  | INPUT  | Canonical request number
      - @Status              | VARCHAR(20)   | INPUT  | Status filter
      - @Search              | NVARCHAR(100) | INPUT  | Search college/email/code
      - @PageNo              | INT           | INPUT  | 1-based page number
      - @PageSize            | INT           | INPUT  | Page size
      - @TotalCount          | INT           | OUTPUT | Total matched records
   3. Created On     : 2026-12-03 19:22:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:22:00 IST (anb) - Initial creation (Phase MT-1.5)
   4. Related Tables Used :
      - CMS.TenantOnboardingRequests (Read)
      - CMS.Plans (Read)
      - CMS.Tenants (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Onboarding_Query
    @Action              VARCHAR(15) = 'List',
    @OnboardingRequestId BIGINT = NULL,
    @RequestNo           NVARCHAR(30) = NULL,
    @CollegeName         NVARCHAR(200) = NULL,
    @CollegeCode         NVARCHAR(20) = NULL,
    @Status              VARCHAR(20) = NULL,
    @Search              NVARCHAR(100) = NULL,
    @PageNo              INT = 1,
    @PageSize            INT = 20,
    @TotalCount          INT = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Action IN ('GetByNo', 'GetById', 'Lookup')
    BEGIN
        DECLARE @NameNorm NVARCHAR(200) = NULLIF(LOWER(LTRIM(RTRIM(@CollegeName))), N'');
        DECLARE @CodeNorm NVARCHAR(20) = NULLIF(UPPER(LTRIM(RTRIM(@CollegeCode))), N'');

        SELECT TOP (1)
            r.OnboardingRequestId, r.RequestNo, r.CollegeName, r.DesiredSlug, r.DesiredCollegeCode,
            r.OfficialEmail, r.ContactName, r.ContactPhone, r.Address,
            r.PlanId, p.Code AS PlanCode, p.Name AS PlanName, r.BillingCycle, r.QuotedAmountInr,
            r.PaymentReference, r.PaymentProofPath, r.StripeSessionId, r.PaymentCheckoutUrl, r.PaidOn,
            r.[Status], r.ReviewedByPlatformUserId, r.ReviewedOn, r.ReviewRemarks,
            r.ProvisionedTenantId, t.Slug AS ProvisionedSlug,
            t.InitialAdminUserName AS AdminUserName, t.InitialAdminTempPassword AS AdminTempPassword,
            r.createdAt, r.rowVersion
        FROM CMS.TenantOnboardingRequests r
        JOIN CMS.Plans p ON p.PlanId = r.PlanId
        LEFT JOIN CMS.Tenants t ON t.TenantId = r.ProvisionedTenantId
        WHERE r.isDeleted = 0
          AND ((@Action = 'GetById' AND r.OnboardingRequestId = @OnboardingRequestId)
               OR (@Action = 'GetByNo' AND r.RequestNo = @RequestNo)
               OR (@Action = 'Lookup' AND r.DesiredCollegeCode = @CodeNorm AND LOWER(LTRIM(RTRIM(r.CollegeName))) = @NameNorm))
        ORDER BY r.OnboardingRequestId DESC;
        RETURN;
    END

    SELECT @TotalCount = COUNT(1)
    FROM CMS.TenantOnboardingRequests r
    WHERE r.isDeleted = 0
      AND (@Status IS NULL OR r.[Status] = @Status)
      AND (@Search IS NULL OR r.CollegeName LIKE N'%' + @Search + N'%'
           OR r.RequestNo LIKE N'%' + @Search + N'%'
           OR r.OfficialEmail LIKE N'%' + @Search + N'%'
           OR r.DesiredCollegeCode LIKE N'%' + @Search + N'%');

    SELECT
        r.OnboardingRequestId, r.RequestNo, r.CollegeName, r.DesiredSlug, r.DesiredCollegeCode,
        r.OfficialEmail, r.ContactName, r.ContactPhone, r.PlanId, p.Code AS PlanCode, p.Name AS PlanName,
        r.BillingCycle, r.QuotedAmountInr, r.PaymentReference, r.StripeSessionId, r.PaymentCheckoutUrl, r.PaidOn,
        r.[Status], r.ReviewedOn, r.ProvisionedTenantId, t.Slug AS ProvisionedSlug,
        t.InitialAdminUserName AS AdminUserName, t.InitialAdminTempPassword AS AdminTempPassword,
        r.createdAt, r.rowVersion
    FROM CMS.TenantOnboardingRequests r
    JOIN CMS.Plans p ON p.PlanId = r.PlanId
    LEFT JOIN CMS.Tenants t ON t.TenantId = r.ProvisionedTenantId
    WHERE r.isDeleted = 0
      AND (@Status IS NULL OR r.[Status] = @Status)
      AND (@Search IS NULL OR r.CollegeName LIKE N'%' + @Search + N'%'
           OR r.RequestNo LIKE N'%' + @Search + N'%'
           OR r.OfficialEmail LIKE N'%' + @Search + N'%'
           OR r.DesiredCollegeCode LIKE N'%' + @Search + N'%')
    ORDER BY r.createdAt DESC, r.OnboardingRequestId DESC
    OFFSET ((@PageNo - 1) * @PageSize) ROWS FETCH NEXT @PageSize ROWS ONLY;
END
GO

CREATE OR ALTER PROCEDURE CMS.usp_PLT_Onboarding_VerifyForPayment
    @OnboardingRequestId BIGINT,
    @StripeSessionId     NVARCHAR(200),
    @PaymentCheckoutUrl  NVARCHAR(1000),
    @ReviewRemarks       NVARCHAR(500) = N'Verified by platform admin. Payment link issued.',
    @RowVer              BINARY(8) = NULL,
    @PlatformUserId      INT,
    @ActingUserName      NVARCHAR(100) = N'platform.admin',
    @CorrelationId       UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    UPDATE CMS.TenantOnboardingRequests
    SET
        [Status]                 = 'PaymentPending',
        StripeSessionId          = @StripeSessionId,
        PaymentCheckoutUrl       = @PaymentCheckoutUrl,
        ReviewedByPlatformUserId = @PlatformUserId,
        ReviewedOn               = SYSUTCDATETIME(),
        ReviewRemarks            = COALESCE(NULLIF(LTRIM(RTRIM(@ReviewRemarks)), N''), N'Verified by platform admin. Payment link issued.'),
        updatedBy                = @ActingUserName,
        updatedAt                = SYSUTCDATETIME(),
        correlationId            = @CorrelationId,
        logs                     = N'Verified and payment link issued'
    WHERE OnboardingRequestId = @OnboardingRequestId
      AND [Status] IN ('PendingApproval','PaymentPending')
      AND isDeleted = 0
      AND (@RowVer IS NULL OR rowVersion = @RowVer);

    IF @@ROWCOUNT = 0
        THROW 50009, 'Onboarding request not found, already approved/rejected, or concurrency conflict.', 1;
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Onboarding_ApproveAndProvision
      Purpose        : Atomically approves a college onboarding request and
                       provisions the new Tenant, Subscription, Invoice,
                       TenantSequences, InstitutionProfile, 11 RBAC Roles &
                       RolePermissions, default CBCS-10PT GradeScheme, initial
                       AcademicYear + Semesters, College Admin (SA) account,
                       and welcome Notification.
   2. Parameters     :
      - @OnboardingRequestId      | BIGINT           | INPUT  | Request to approve
      - @AdminUserName            | NVARCHAR(100)    | INPUT  | College Admin username
      - @AdminEmail               | NVARCHAR(200)    | INPUT  | College Admin email
      - @AdminPasswordHash        | NVARCHAR(255)    | INPUT  | PBKDF2-SHA256 hash
      - @ReviewRemarks            | NVARCHAR(500)    | INPUT  | Approval remarks
      - @RowVer                   | BINARY(8)        | INPUT  | Optimistic concurrency token
      - @PlatformUserId           | INT              | INPUT  | Approving PSA ID
      - @ActingUserName           | NVARCHAR(100)    | INPUT  | Approving PSA username
      - @CorrelationId            | UNIQUEIDENTIFIER | INPUT  | Request correlation ID
      - @ProvisionedTenantId      | INT              | OUTPUT | Created TenantId
   3. Created On     : 2026-12-03 19:22:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:22:00 IST (anb) - Initial creation (Phase MT-1.5)
   4. Related Tables Used :
      - CMS.TenantOnboardingRequests (Read, Write)
      - CMS.Plans (Read)
      - CMS.Tenants (Write)
      - CMS.TenantSubscriptions (Write)
      - CMS.TenantInvoices (Write)
      - CMS.TenantSequences (Write)
      - CMS.InstitutionProfile (Write)
      - CMS.Roles, CMS.Permissions, CMS.RolePermissions (Read, Write)
      - CMS.GradeSchemes, CMS.GradeSchemeDetails (Write)
      - CMS.AcademicYears, CMS.Semesters (Write)
      - CMS.Users, CMS.UserRoles (Write)
      - CMS.Notifications, CMS.AuditLog (Write)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Onboarding_ApproveAndProvision
    @OnboardingRequestId BIGINT,
    @AdminUserName       NVARCHAR(100),
    @AdminEmail          NVARCHAR(200),
    @AdminPasswordHash   NVARCHAR(255),
    @ReviewRemarks       NVARCHAR(500) = N'Payment verified and tenant provisioned.',
    @RowVer              BINARY(8) = NULL,
    @PlatformUserId      INT,
    @ActingUserName      NVARCHAR(100) = N'platform.admin',
    @CorrelationId       UNIQUEIDENTIFIER = NULL,
    @ProvisionedTenantId INT OUTPUT,
    @PaidPaymentRef      NVARCHAR(120) = NULL,
    @PaidStripeSessionId NVARCHAR(200) = NULL,
    @OutInvoiceNo        NVARCHAR(40) = NULL OUTPUT,
    @AdminTempPassword   NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @CollegeName NVARCHAR(200), @Slug NVARCHAR(60), @CollegeCode NVARCHAR(20),
            @OfficialEmail NVARCHAR(200), @ContactPhone NVARCHAR(30), @Address NVARCHAR(500),
            @PlanId INT, @BillingCycle VARCHAR(15), @Amount DECIMAL(12,2),
            @PayRef NVARCHAR(120), @CurrentStatus VARCHAR(20),
            @ExistingReviewedBy INT;

    DECLARE @StartsOn DATE = CAST(SYSUTCDATETIME() AS DATE);
    DECLARE @EndsOn DATE;
    DECLARE @SubscriptionId BIGINT;
    DECLARE @InvoiceNo NVARCHAR(40);
    DECLARE @AdminUserId INT;
    DECLARE @SaRoleId INT;
    DECLARE @GradeSchemeId INT;
    DECLARE @YearId INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Ensure RLS permits platform provisioning across tenant-owned tables
        EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;

        SELECT
            @CollegeName = CollegeName,
            @Slug = DesiredSlug,
            @CollegeCode = DesiredCollegeCode,
            @OfficialEmail = OfficialEmail,
            @ContactPhone = ContactPhone,
            @Address = Address,
            @PlanId = PlanId,
            @BillingCycle = BillingCycle,
            @Amount = QuotedAmountInr,
            @PayRef = COALESCE(@PaidPaymentRef, PaymentReference),
            @CurrentStatus = [Status],
            @ExistingReviewedBy = ReviewedByPlatformUserId
        FROM CMS.TenantOnboardingRequests WITH (UPDLOCK, HOLDLOCK)
        WHERE OnboardingRequestId = @OnboardingRequestId AND isDeleted = 0;

        IF @CurrentStatus IS NULL
            THROW 50001, 'Onboarding request not found.', 1;

        IF @CurrentStatus NOT IN ('PendingApproval','PaymentPending')
            THROW 50002, 'Onboarding request has already been processed.', 1;

        IF @RowVer IS NOT NULL AND NOT EXISTS (
            SELECT 1 FROM CMS.TenantOnboardingRequests
            WHERE OnboardingRequestId = @OnboardingRequestId AND rowVersion = @RowVer
        )
            THROW 50009, 'Concurrency conflict on onboarding request.', 1;

        IF EXISTS (SELECT 1 FROM CMS.Tenants WHERE (Slug = @Slug OR CollegeCode = @CollegeCode) AND isDeleted = 0)
            THROW 50002, 'Tenant slug or college code is already active.', 1;

        SET @EndsOn = CASE WHEN @BillingCycle = 'Annual'
            THEN DATEADD(YEAR, 1, @StartsOn)
            ELSE DATEADD(MONTH, 1, @StartsOn)
        END;

        -- 1. Create Tenant
        INSERT INTO CMS.Tenants (
            Slug, CollegeCode, Name, PlanId, [Status], SubscriptionStartsOn, SubscriptionEndsOn,
            OnboardingRequestId, InitialAdminUserName, InitialAdminTempPassword,
            createdBy, correlationId, logs
        )
        VALUES (
            @Slug, @CollegeCode, @CollegeName, @PlanId, 'Active', @StartsOn, @EndsOn,
            @OnboardingRequestId, LTRIM(RTRIM(@AdminUserName)), NULLIF(@AdminTempPassword, N''),
            @ActingUserName, @CorrelationId, N'Provisioned from onboarding approval'
        );
        SET @ProvisionedTenantId = SCOPE_IDENTITY();

        -- 2. Create Subscription & Paid Invoice
        INSERT INTO CMS.TenantSubscriptions (
            TenantId, PlanId, BillingCycle, AmountInr, StartsOn, EndsOn, [Status],
            createdBy, correlationId, logs
        )
        VALUES (
            @ProvisionedTenantId, @PlanId, @BillingCycle, @Amount, @StartsOn, @EndsOn, 'Active',
            @ActingUserName, @CorrelationId, N'Initial subscription'
        );
        SET @SubscriptionId = SCOPE_IDENTITY();

        SET @InvoiceNo = N'INV-' + @CollegeCode + N'-' + RIGHT(N'000000' + CAST(@SubscriptionId AS NVARCHAR(20)), 6);
        SET @OutInvoiceNo = @InvoiceNo;
        INSERT INTO CMS.TenantInvoices (
            TenantId, SubscriptionId, InvoiceNo, AmountInr, PaymentStatus, PaymentRef, PaidOn,
            createdBy, correlationId, logs
        )
        VALUES (
            @ProvisionedTenantId, @SubscriptionId, @InvoiceNo, @Amount, 'Paid', @PayRef, SYSUTCDATETIME(),
            @ActingUserName, @CorrelationId, N'Approved onboarding payment'
        );

        -- 3. Initialize TenantSequences
        INSERT INTO CMS.TenantSequences (TenantId, SequenceName, CurrentValue, Prefix, createdBy, correlationId, logs)
        VALUES
            (@ProvisionedTenantId, 'ApplicationNo', 0, N'APP-' + CAST(YEAR(@StartsOn) AS NVARCHAR(4)) + N'-', @ActingUserName, @CorrelationId, N'Initial seed'),
            (@ProvisionedTenantId, 'EnrolmentNo',   0, RIGHT(CAST(YEAR(@StartsOn) AS NVARCHAR(4)), 2) + N'ENR', @ActingUserName, @CorrelationId, N'Initial seed'),
            (@ProvisionedTenantId, 'HallTicketNo',  0, N'HT-' + CAST(YEAR(@StartsOn) AS NVARCHAR(4)) + N'-',  @ActingUserName, @CorrelationId, N'Initial seed'),
            (@ProvisionedTenantId, 'ReceiptNo',     0, N'RCP-' + RIGHT(CAST(YEAR(@StartsOn) AS NVARCHAR(4)), 2) + N'-', @ActingUserName, @CorrelationId, N'Initial seed');

        -- 4. Seed InstitutionProfile
        INSERT INTO CMS.InstitutionProfile (
            TenantId, Name, Address, Email, Phone, PrimaryColorHex, Settings,
            createdBy, correlationId, logs
        )
        VALUES (
            @ProvisionedTenantId, @CollegeName, @Address, @OfficialEmail, @ContactPhone, '#3730A3',
            N'{"attendanceThresholdPercent":75.00,"attendanceEditWindowHours":24,"maxUploadSizeBytes":10485760,"dateFormat":"dd-MMM-yyyy","currencyCode":"INR","twoFactorRequiredRoles":["SA","ACC","EXC"],"lockoutMaxAttempts":5,"lockoutDurationMinutes":15,"passwordMinLength":10,"passwordHistoryCount":5,"hallTicketRequireClearDues":true,"hallTicketRequireMinAttendance":true}',
            @ActingUserName, @CorrelationId, N'Provisioned institution profile'
        );

        -- 5. Seed 11 standard college Roles + SA full permissions
        ;WITH RoleSeed (RoleCode, RoleName, [Description]) AS (
            SELECT 'SA',  N'College Admin',             N'Full college administration and configuration' UNION ALL
            SELECT 'MG',  N'Management / Principal',    N'Executive oversight, approvals, and MIS dashboards' UNION ALL
            SELECT 'RG',  N'Registrar / Admin Staff',   N'Admissions, SIS records, certificates, and student masters' UNION ALL
            SELECT 'HOD', N'Head of Department',        N'Department faculty, timetable, attendance, and leave approvals' UNION ALL
            SELECT 'FAC', N'Faculty',                   N'Teaching, attendance marking, and internal marks entry' UNION ALL
            SELECT 'EXC', N'Exam Controller',           N'Exam scheduling, hall tickets, marks lock, and results publication' UNION ALL
            SELECT 'ACC', N'Accountant',                N'Fee structures, demands, counter receipts, concessions, and Tally exports' UNION ALL
            SELECT 'LIB', N'Librarian',                 N'Book catalog, circulation, reservations, and overdue fines' UNION ALL
            SELECT 'WRD', N'Hostel / Transport Warden', N'Hostel room allocation and transport route/pass management' UNION ALL
            SELECT 'STU', N'Student',                   N'Student self-service portal' UNION ALL
            SELECT 'PAR', N'Parent / Guardian',         N'Parent self-service portal for linked wards'
        )
        INSERT INTO CMS.Roles (TenantId, RoleCode, RoleName, [Description], createdBy, correlationId, logs)
        SELECT @ProvisionedTenantId, rs.RoleCode, rs.RoleName, rs.[Description], @ActingUserName, @CorrelationId, N'Provisioned tenant role'
        FROM RoleSeed rs;

        SELECT @SaRoleId = RoleId FROM CMS.Roles WHERE TenantId = @ProvisionedTenantId AND RoleCode = 'SA' AND isDeleted = 0;

        INSERT INTO CMS.RolePermissions (TenantId, RoleId, PermissionId, createdBy, correlationId, logs)
        SELECT @ProvisionedTenantId, @SaRoleId, p.PermissionId, @ActingUserName, @CorrelationId, N'College Admin full permission grant'
        FROM CMS.Permissions p
        WHERE p.isDeleted = 0;

        -- Grant baseline domain permissions to the remaining provisioned college roles
        ;WITH RolePermMap (RoleCode, PermCode) AS (
            SELECT 'MG',  N'reports.view' UNION ALL
            SELECT 'MG',  N'reports.regulatory' UNION ALL
            SELECT 'MG',  N'audit.view' UNION ALL
            SELECT 'MG',  N'students.view' UNION ALL
            SELECT 'MG',  N'leaves.approve' UNION ALL
            SELECT 'MG',  N'attendance.condone' UNION ALL
            SELECT 'MG',  N'fees.refund' UNION ALL
            SELECT 'RG',  N'master.manage' UNION ALL
            SELECT 'RG',  N'admissions.review' UNION ALL
            SELECT 'RG',  N'admissions.merit' UNION ALL
            SELECT 'RG',  N'students.view' UNION ALL
            SELECT 'RG',  N'students.promote' UNION ALL
            SELECT 'RG',  N'students.certificates' UNION ALL
            SELECT 'RG',  N'notices.publish' UNION ALL
            SELECT 'HOD', N'students.view' UNION ALL
            SELECT 'HOD', N'faculty.manage' UNION ALL
            SELECT 'HOD', N'leaves.approve' UNION ALL
            SELECT 'HOD', N'timetable.manage' UNION ALL
            SELECT 'HOD', N'attendance.approve-edit' UNION ALL
            SELECT 'HOD', N'attendance.condone' UNION ALL
            SELECT 'HOD', N'reports.view' UNION ALL
            SELECT 'FAC', N'students.view' UNION ALL
            SELECT 'FAC', N'attendance.mark' UNION ALL
            SELECT 'FAC', N'marks.enter' UNION ALL
            SELECT 'EXC', N'exams.schedule' UNION ALL
            SELECT 'EXC', N'marks.approve' UNION ALL
            SELECT 'EXC', N'results.process' UNION ALL
            SELECT 'EXC', N'results.publish' UNION ALL
            SELECT 'ACC', N'fees.collect' UNION ALL
            SELECT 'ACC', N'fees.refund' UNION ALL
            SELECT 'ACC', N'reports.view' UNION ALL
            SELECT 'ACC', N'reports.regulatory' UNION ALL
            SELECT 'LIB', N'library.issue' UNION ALL
            SELECT 'WRD', N'hostel.manage' UNION ALL
            SELECT 'WRD', N'transport.manage'
        )
        INSERT INTO CMS.RolePermissions (TenantId, RoleId, PermissionId, createdBy, correlationId, logs)
        SELECT @ProvisionedTenantId, r.RoleId, p.PermissionId, @ActingUserName, @CorrelationId, N'Provisioned baseline role permission'
        FROM RolePermMap m
        JOIN CMS.Roles r ON r.TenantId = @ProvisionedTenantId AND r.RoleCode = m.RoleCode AND r.isDeleted = 0
        JOIN CMS.Permissions p ON p.Code = m.PermCode AND p.isDeleted = 0
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.RolePermissions rp
            WHERE rp.TenantId = @ProvisionedTenantId AND rp.RoleId = r.RoleId AND rp.PermissionId = p.PermissionId
        );

        -- 6. Seed initial active AcademicYear, Semesters, and default CBCS-10PT GradeScheme
        INSERT INTO CMS.AcademicYears (TenantId, Name, StartDate, EndDate, IsActive, createdBy, correlationId, logs)
        VALUES (@ProvisionedTenantId, N'2026-27', '2026-07-01', '2027-06-30', 1, @ActingUserName, @CorrelationId, N'Initial active academic year');
        SET @YearId = SCOPE_IDENTITY();

        INSERT INTO CMS.Semesters (TenantId, AcademicYearId, SemesterNo, Name, StartDate, EndDate, createdBy, correlationId, logs)
        VALUES
            (@ProvisionedTenantId, @YearId, 1, N'Odd Semester 2026',  '2026-07-15', '2026-12-20', @ActingUserName, @CorrelationId, N'Initial Odd Semester'),
            (@ProvisionedTenantId, @YearId, 2, N'Even Semester 2027', '2027-01-10', '2027-05-30', @ActingUserName, @CorrelationId, N'Initial Even Semester');

        INSERT INTO CMS.GradeSchemes (
            TenantId, Code, Name, Regulation, PassMarksPercent, MinSubjectInternalPercent,
            MinSubjectExternalPercent, IsDefault, EffectiveFromAcademicYearId, createdBy, correlationId, logs
        )
        VALUES (
            @ProvisionedTenantId, N'CBCS-10PT', N'CBCS 10-Point Grading Scale', N'UGC-CBCS-2026',
            40.00, 40.00, 35.00, 1, @YearId, @ActingUserName, @CorrelationId, N'Default CBCS grading scheme'
        );
        SET @GradeSchemeId = SCOPE_IDENTITY();

        INSERT INTO CMS.GradeSchemeDetails (TenantId, GradeSchemeId, Grade, MinPercent, MaxPercent, GradePoint, IsPassGrade, [Description], createdBy, correlationId, logs)
        VALUES
            (@ProvisionedTenantId, @GradeSchemeId, N'O',  90.00, 100.00, 10.00, 1, N'Outstanding',   @ActingUserName, @CorrelationId, N'Default band'),
            (@ProvisionedTenantId, @GradeSchemeId, N'A+', 80.00,  89.99,  9.00, 1, N'Excellent',     @ActingUserName, @CorrelationId, N'Default band'),
            (@ProvisionedTenantId, @GradeSchemeId, N'A',  70.00,  79.99,  8.00, 1, N'Very Good',     @ActingUserName, @CorrelationId, N'Default band'),
            (@ProvisionedTenantId, @GradeSchemeId, N'B+', 60.00,  69.99,  7.00, 1, N'Good',          @ActingUserName, @CorrelationId, N'Default band'),
            (@ProvisionedTenantId, @GradeSchemeId, N'B',  50.00,  59.99,  6.00, 1, N'Above Average', @ActingUserName, @CorrelationId, N'Default band'),
            (@ProvisionedTenantId, @GradeSchemeId, N'C',  40.00,  49.99,  5.00, 1, N'Pass',          @ActingUserName, @CorrelationId, N'Default band'),
            (@ProvisionedTenantId, @GradeSchemeId, N'F',   0.00,  39.99,  0.00, 0, N'Fail',          @ActingUserName, @CorrelationId, N'Default band');

        -- 6b. Seed operational master baselines (FeeHeads, LeaveTypes, ExamTypes, MessageTemplates)
        INSERT INTO CMS.FeeHeads (TenantId, Code, Name, HeadType, createdBy, correlationId, logs)
        VALUES
            (@ProvisionedTenantId, N'TUITION',      N'Tuition Fee',         'Tuition',   @ActingUserName, @CorrelationId, N'Provisioned baseline fee head'),
            (@ProvisionedTenantId, N'EXAM',         N'Examination Fee',     'Exam',      @ActingUserName, @CorrelationId, N'Provisioned baseline fee head'),
            (@ProvisionedTenantId, N'HOSTEL',       N'Hostel & Mess Fee',   'Hostel',    @ActingUserName, @CorrelationId, N'Provisioned baseline fee head'),
            (@ProvisionedTenantId, N'TRANSPORT',    N'Bus Transport Fee',   'Transport', @ActingUserName, @CorrelationId, N'Provisioned baseline fee head'),
            (@ProvisionedTenantId, N'LIBRARY-FINE', N'Library Overdue Fine','Library',   @ActingUserName, @CorrelationId, N'Provisioned baseline fee head');

        INSERT INTO CMS.LeaveTypes (TenantId, Code, Name, AnnualQuota, createdBy, correlationId, logs)
        VALUES
            (@ProvisionedTenantId, N'CL', N'Casual Leave', 12.0, @ActingUserName, @CorrelationId, N'Provisioned baseline leave type'),
            (@ProvisionedTenantId, N'SL', N'Sick Leave',   10.0, @ActingUserName, @CorrelationId, N'Provisioned baseline leave type'),
            (@ProvisionedTenantId, N'EL', N'Earned Leave', 15.0, @ActingUserName, @CorrelationId, N'Provisioned baseline leave type');

        INSERT INTO CMS.ExamTypes (TenantId, Name, Category, WeightagePercent, createdBy, correlationId, logs)
        VALUES
            (@ProvisionedTenantId, N'Internal Assessment', 'Internal',    30.00, @ActingUserName, @CorrelationId, N'Provisioned baseline exam type'),
            (@ProvisionedTenantId, N'End Semester Exam',   'SemesterEnd', 70.00, @ActingUserName, @CorrelationId, N'Provisioned baseline exam type');

        INSERT INTO CMS.Periods (TenantId, PeriodNo, StartTime, EndTime, IsBreak, createdBy, correlationId, logs)
        VALUES
            (@ProvisionedTenantId, 1, '09:00:00', '09:50:00', 0, @ActingUserName, @CorrelationId, N'Provisioned default period'),
            (@ProvisionedTenantId, 2, '09:50:00', '10:40:00', 0, @ActingUserName, @CorrelationId, N'Provisioned default period'),
            (@ProvisionedTenantId, 3, '10:50:00', '11:40:00', 0, @ActingUserName, @CorrelationId, N'Provisioned default period'),
            (@ProvisionedTenantId, 4, '11:40:00', '12:30:00', 0, @ActingUserName, @CorrelationId, N'Provisioned default period'),
            (@ProvisionedTenantId, 5, '12:30:00', '13:15:00', 1, @ActingUserName, @CorrelationId, N'Provisioned lunch break'),
            (@ProvisionedTenantId, 6, '13:15:00', '14:05:00', 0, @ActingUserName, @CorrelationId, N'Provisioned default period'),
            (@ProvisionedTenantId, 7, '14:05:00', '14:55:00', 0, @ActingUserName, @CorrelationId, N'Provisioned default period');

        INSERT INTO CMS.Rooms (TenantId, Code, Name, Capacity, RoomType, createdBy, correlationId, logs)
        VALUES
            (@ProvisionedTenantId, N'LH-101', N'Lecture Hall 101', 60, 'Class', @ActingUserName, @CorrelationId, N'Provisioned default classroom'),
            (@ProvisionedTenantId, N'LH-102', N'Lecture Hall 102', 60, 'Class', @ActingUserName, @CorrelationId, N'Provisioned default classroom'),
            (@ProvisionedTenantId, N'LAB-01', N'Computer Lab 01',  40, 'Lab',   @ActingUserName, @CorrelationId, N'Provisioned default lab');

        INSERT INTO CMS.MessageTemplates (TenantId, Code, Channel, Subject, Body, DltTemplateId, createdBy, correlationId, logs)
        VALUES
            (@ProvisionedTenantId, N'ATT_SHORTAGE',     'Email', N'Attendance Shortage Alert',           N'Dear {StudentName}, your attendance in {CourseName} is {Percent}%, below the required 75%.', NULL,               @ActingUserName, @CorrelationId, N'Provisioned template'),
            (@ProvisionedTenantId, N'ATT_SHORTAGE',     'Sms',   NULL,                                  N'CMS Alert: Your attendance in {CourseName} is {Percent}% (below 75%).',                     N'DLT_TMPL_ATT_001', @ActingUserName, @CorrelationId, N'Provisioned template'),
            (@ProvisionedTenantId, N'FEE_DUE',          'Email', N'Fee Payment Reminder',               N'Dear {StudentName}, fee demand of INR {Amount} is due on {DueDate}.',                         NULL,               @ActingUserName, @CorrelationId, N'Provisioned template'),
            (@ProvisionedTenantId, N'FEE_DUE',          'InApp', N'Fee Due Reminder',                   N'Fee demand of INR {Amount} is due on {DueDate}.',                                           NULL,               @ActingUserName, @CorrelationId, N'Provisioned template'),
            (@ProvisionedTenantId, N'FEE_DUE',          'Sms',   NULL,                                  N'CMS Fee Reminder: INR {Amount} due on {DueDate}.',                                          N'DLT_TMPL_FEE_001', @ActingUserName, @CorrelationId, N'Provisioned template'),
            (@ProvisionedTenantId, N'FEE_RECEIPT',      'Email', N'Fee Payment Receipt {ReceiptNo}',    N'Thank you. Received INR {Amount} via {Mode}. Receipt No: {ReceiptNo}.',                     NULL,               @ActingUserName, @CorrelationId, N'Provisioned template'),
            (@ProvisionedTenantId, N'OTP',              'Email', N'Your CMS Verification OTP',          N'Your one-time verification code is {Otp}. Valid for {Minutes} minutes.',                    NULL,               @ActingUserName, @CorrelationId, N'Provisioned template'),
            (@ProvisionedTenantId, N'OTP',              'Sms',   NULL,                                  N'Your CMS OTP is {Otp}. Valid for {Minutes} min. Do not share.',                             N'DLT_TMPL_OTP_001', @ActingUserName, @CorrelationId, N'Provisioned template'),
            (@ProvisionedTenantId, N'APP_STATUS',       'Email', N'Application {ApplicationNo} Update', N'Your application {ApplicationNo} status is now {Status}.',                                    NULL,               @ActingUserName, @CorrelationId, N'Provisioned template'),
            (@ProvisionedTenantId, N'RESULT_PUBLISHED', 'InApp', N'Semester Results Published',         N'Results for {ExamName} have been published. SGPA: {Sgpa}.',                                 NULL,               @ActingUserName, @CorrelationId, N'Provisioned template');

        -- 7. Create College Admin User
        INSERT INTO CMS.Users (
            TenantId, UserName, Email, PasswordHash, IssuedTempPassword, MustChangePassword, IsActive, TwoFactorEnabled,
            createdBy, correlationId, logs
        )
        VALUES (
            @ProvisionedTenantId, LTRIM(RTRIM(@AdminUserName)), LTRIM(RTRIM(@AdminEmail)),
            @AdminPasswordHash, NULLIF(@AdminTempPassword, N''), 1, 1, 0, @ActingUserName, @CorrelationId, N'Provisioned College Admin account'
        );
        SET @AdminUserId = SCOPE_IDENTITY();

        INSERT INTO CMS.UserRoles (TenantId, UserId, RoleId, createdBy, correlationId, logs)
        VALUES (@ProvisionedTenantId, @AdminUserId, @SaRoleId, @ActingUserName, @CorrelationId, N'Assigned College Admin role');

        -- 8. Update Onboarding Request status
        UPDATE CMS.TenantOnboardingRequests
        SET
            [Status]                 = 'Approved',
            PaymentReference         = COALESCE(@PaidPaymentRef, PaymentReference),
            StripeSessionId          = COALESCE(@PaidStripeSessionId, StripeSessionId),
            PaidOn                   = CASE WHEN @PaidPaymentRef IS NOT NULL THEN SYSUTCDATETIME() ELSE PaidOn END,
            ReviewedByPlatformUserId = COALESCE(@PlatformUserId, @ExistingReviewedBy),
            ReviewedOn               = COALESCE(ReviewedOn, SYSUTCDATETIME()),
            ReviewRemarks            = @ReviewRemarks,
            ProvisionedTenantId      = @ProvisionedTenantId,
            updatedBy                = @ActingUserName,
            updatedAt                = SYSUTCDATETIME(),
            correlationId            = @CorrelationId,
            logs                     = N'Approved and tenant provisioned'
        WHERE OnboardingRequestId = @OnboardingRequestId;

        -- 9. Queue welcome notification & audit log
        INSERT INTO CMS.Notifications (
            TenantId, UserId, Channel, Title, [Message], [Status], DedupeKey,
            createdBy, correlationId, logs
        )
        VALUES (
            @ProvisionedTenantId, @AdminUserId, 'Email',
            N'Welcome to AcademixOne — Your College Portal Is Ready',
            N'Your college (' + @CollegeName + N') has been provisioned. Slug: ' + @Slug + N', Admin Username: ' + @AdminUserName + N'. Please sign in and change your temporary password.',
            'Queued', N'TENANT_WELCOME:' + CAST(@ProvisionedTenantId AS NVARCHAR(20)),
            @ActingUserName, @CorrelationId, N'Onboarding welcome notification queued'
        );

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], NewValue, UserId, correlationId, createdBy, logs)
        VALUES (
            @ProvisionedTenantId, N'Tenants', CAST(@ProvisionedTenantId AS NVARCHAR(50)), 'Approve',
            N'{"slug":"' + REPLACE(@Slug, N'"', N'\"') + N'","planId":' + CAST(@PlanId AS NVARCHAR(20)) + N'}',
            @PlatformUserId, @CorrelationId, @ActingUserName, N'Platform SuperAdmin provisioned college tenant'
        );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE CMS.usp_PLT_Onboarding_CompletePaymentAndProvision
    @OnboardingRequestId BIGINT,
    @StripeSessionId     NVARCHAR(200),
    @PaymentRef          NVARCHAR(120),
    @AdminUserName       NVARCHAR(100),
    @AdminEmail          NVARCHAR(200),
    @AdminPasswordHash   NVARCHAR(255),
    @CorrelationId       UNIQUEIDENTIFIER = NULL,
    @ProvisionedTenantId INT OUTPUT,
    @InvoiceNo           NVARCHAR(40) OUTPUT,
    @AlreadyProvisioned  BIT OUTPUT,
    @AdminTempPassword   NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @AlreadyProvisioned = 0;

    DECLARE @ExistingTenantId INT, @Status VARCHAR(20), @ReviewerId INT;

    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;

        SELECT
            @Status = [Status],
            @ExistingTenantId = ProvisionedTenantId,
            @ReviewerId = ReviewedByPlatformUserId
        FROM CMS.TenantOnboardingRequests WITH (UPDLOCK, HOLDLOCK)
        WHERE OnboardingRequestId = @OnboardingRequestId AND isDeleted = 0;

        IF @Status IS NULL
            THROW 50001, 'Onboarding request not found.', 1;

        IF @Status = 'Approved' AND @ExistingTenantId IS NOT NULL
        BEGIN
            SET @ProvisionedTenantId = @ExistingTenantId;
            SET @AlreadyProvisioned = 1;
            SELECT TOP (1) @InvoiceNo = InvoiceNo
            FROM CMS.TenantInvoices
            WHERE TenantId = @ExistingTenantId AND isDeleted = 0
            ORDER BY InvoiceId DESC;
            COMMIT TRANSACTION;
            RETURN;
        END

        IF @Status = 'Rejected'
            THROW 50002, 'Rejected onboarding request cannot be paid.', 1;

        IF @ReviewerId IS NULL
            SELECT TOP (1) @ReviewerId = PlatformUserId FROM CMS.PlatformUsers WHERE isDeleted = 0 ORDER BY PlatformUserId;

        EXEC CMS.usp_PLT_Onboarding_ApproveAndProvision
            @OnboardingRequestId = @OnboardingRequestId,
            @AdminUserName       = @AdminUserName,
            @AdminEmail          = @AdminEmail,
            @AdminPasswordHash   = @AdminPasswordHash,
            @ReviewRemarks       = N'Stripe subscription payment confirmed and tenant auto-provisioned.',
            @RowVer              = NULL,
            @PlatformUserId      = @ReviewerId,
            @ActingUserName      = N'STRIPE',
            @CorrelationId       = @CorrelationId,
            @ProvisionedTenantId = @ProvisionedTenantId OUTPUT,
            @PaidPaymentRef      = @PaymentRef,
            @PaidStripeSessionId = @StripeSessionId,
            @OutInvoiceNo        = @InvoiceNo OUTPUT,
            @AdminTempPassword   = @AdminTempPassword;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Onboarding_Reject
      Purpose        : Rejects a pending college onboarding request with
                       reviewer remarks.
   2. Parameters     :
      - @OnboardingRequestId | BIGINT           | INPUT | Target request ID
      - @ReviewRemarks       | NVARCHAR(500)    | INPUT | Rejection reason
      - @RowVer              | BINARY(8) NULL   | INPUT | Optimistic concurrency token
      - @PlatformUserId      | INT              | INPUT | Reviewing PSA ID
      - @ActingUserName      | NVARCHAR(100)    | INPUT | Reviewing PSA username
      - @CorrelationId       | UNIQUEIDENTIFIER | INPUT | Trace correlation ID
   3. Created On     : 2026-12-03 19:22:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:22:00 IST (anb) - Initial creation (Phase MT-1.5)
   4. Related Tables Used :
      - CMS.TenantOnboardingRequests (Read, Write)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Onboarding_Reject
    @OnboardingRequestId BIGINT,
    @ReviewRemarks       NVARCHAR(500),
    @RowVer              BINARY(8) = NULL,
    @PlatformUserId      INT,
    @ActingUserName      NVARCHAR(100) = N'platform.admin',
    @CorrelationId       UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    UPDATE CMS.TenantOnboardingRequests
    SET
        [Status]                 = 'Rejected',
        ReviewedByPlatformUserId = @PlatformUserId,
        ReviewedOn               = SYSUTCDATETIME(),
        ReviewRemarks            = @ReviewRemarks,
        updatedBy                = @ActingUserName,
        updatedAt                = SYSUTCDATETIME(),
        correlationId            = @CorrelationId,
        logs                     = N'Onboarding request rejected'
    WHERE OnboardingRequestId = @OnboardingRequestId
      AND [Status] IN ('PendingApproval','PaymentPending')
      AND isDeleted = 0
      AND (@RowVer IS NULL OR rowVersion = @RowVer);

    IF @@ROWCOUNT = 0
        THROW 50009, 'Onboarding request not found, already processed, or concurrency conflict.', 1;
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Tenant_ListAndActivity
      Purpose        : Returns paged college tenants with plan details, active
                       student/staff counts, fee volume, and recent login
                       activity for Platform SuperAdmin monitoring.
   2. Parameters     :
      - @Search     | NVARCHAR(100) | INPUT  | Search name, slug, or code
      - @Status     | VARCHAR(20)   | INPUT  | Active/Suspended/Expired/Archived
      - @PlanId     | INT NULL      | INPUT  | Filter by PlanId
      - @PageNo     | INT           | INPUT  | 1-based page number
      - @PageSize   | INT           | INPUT  | Page size
      - @TotalCount | INT           | OUTPUT | Total matching tenants
   3. Created On     : 2026-12-03 19:22:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:22:00 IST (anb) - Initial creation (Phase MT-1.5)
   4. Related Tables Used :
      - CMS.Tenants (Read)
      - CMS.Plans (Read)
      - CMS.Students (Read)
      - CMS.Employees (Read)
      - CMS.Users (Read)
      - CMS.Payments (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Tenant_ListAndActivity
    @Search     NVARCHAR(100) = NULL,
    @Status     VARCHAR(20) = NULL,
    @PlanId     INT = NULL,
    @PageNo     INT = 1,
    @PageSize   INT = 20,
    @TotalCount INT = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;

    SELECT @TotalCount = COUNT(1)
    FROM CMS.Tenants t
    WHERE t.isDeleted = 0
      AND (@Status IS NULL OR t.[Status] = @Status)
      AND (@PlanId IS NULL OR t.PlanId = @PlanId)
      AND (@Search IS NULL OR t.Name LIKE N'%' + @Search + N'%'
           OR t.Slug LIKE N'%' + @Search + N'%'
           OR t.CollegeCode LIKE N'%' + @Search + N'%');

    SELECT
        t.TenantId, t.Slug, t.CollegeCode, t.Name, t.[Status],
        t.PlanId, p.Code AS PlanCode, p.Name AS PlanName,
        p.MaxStudents, p.MaxStaff, t.SubscriptionStartsOn, t.SubscriptionEndsOn,
        (SELECT COUNT(1) FROM CMS.Students s WHERE s.TenantId = t.TenantId AND s.Status = 'Active' AND s.isDeleted = 0) AS ActiveStudents,
        (SELECT COUNT(1) FROM CMS.Employees e WHERE e.TenantId = t.TenantId AND e.Status = 'Active' AND e.isDeleted = 0) AS ActiveStaff,
        (SELECT COUNT(1) FROM CMS.Users u WHERE u.TenantId = t.TenantId AND u.IsActive = 1 AND u.isDeleted = 0) AS ActiveUsers,
        (SELECT COALESCE(SUM(py.TotalAmount), 0) FROM CMS.Payments py WHERE py.TenantId = t.TenantId AND py.Status = 'Success' AND py.isDeleted = 0) AS CollegeFeeCollectedInr,
        (SELECT MAX(u.LastLoginOn) FROM CMS.Users u WHERE u.TenantId = t.TenantId AND u.isDeleted = 0) AS LastUserActivityUtc,
        t.InitialAdminUserName AS AdminUserName,
        t.InitialAdminTempPassword AS AdminTempPassword,
        CAST(COALESCE((SELECT TOP (1) u.MustChangePassword FROM CMS.Users u WHERE u.TenantId = t.TenantId AND u.UserName = COALESCE(t.InitialAdminUserName, N'admin') AND u.isDeleted = 0), 0) AS BIT) AS AdminMustChangePassword,
        t.createdAt, t.rowVersion
    FROM CMS.Tenants t
    JOIN CMS.Plans p ON p.PlanId = t.PlanId
    WHERE t.isDeleted = 0
      AND (@Status IS NULL OR t.[Status] = @Status)
      AND (@PlanId IS NULL OR t.PlanId = @PlanId)
      AND (@Search IS NULL OR t.Name LIKE N'%' + @Search + N'%'
           OR t.Slug LIKE N'%' + @Search + N'%'
           OR t.CollegeCode LIKE N'%' + @Search + N'%')
    ORDER BY t.createdAt DESC, t.TenantId DESC
    OFFSET ((@PageNo - 1) * @PageSize) ROWS FETCH NEXT @PageSize ROWS ONLY;
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Tenant_UpdateStatus
      Purpose        : Suspends, reactivates, renews, or switches the plan for
                       an onboarded college tenant.
   2. Parameters     :
      - @TenantId           | INT              | INPUT | Target TenantId
      - @NewStatus          | VARCHAR(20) NULL | INPUT | Active/Suspended/Expired/Archived
      - @NewPlanId          | INT NULL         | INPUT | Optional updated PlanId
      - @SubscriptionEndsOn | DATE NULL        | INPUT | Optional extended end date
      - @Reason             | NVARCHAR(500)    | INPUT | Audit remarks
      - @RowVer             | BINARY(8) NULL   | INPUT | Optimistic concurrency token
      - @PlatformUserId     | INT              | INPUT | Acting PSA ID
      - @ActingUserName     | NVARCHAR(100)    | INPUT | Acting PSA username
      - @CorrelationId      | UNIQUEIDENTIFIER | INPUT | Trace correlation ID
   3. Created On     : 2026-12-03 19:22:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:22:00 IST (anb) - Initial creation (Phase MT-1.5)
   4. Related Tables Used :
      - CMS.Tenants (Read, Write)
      - CMS.AuditLog (Write)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Tenant_UpdateStatus
    @TenantId           INT,
    @NewStatus          VARCHAR(20) = NULL,
    @NewPlanId          INT = NULL,
    @SubscriptionEndsOn DATE = NULL,
    @Reason             NVARCHAR(500) = NULL,
    @RowVer             BINARY(8) = NULL,
    @PlatformUserId     INT,
    @ActingUserName     NVARCHAR(100) = N'platform.admin',
    @CorrelationId      UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;

        IF @NewPlanId IS NOT NULL AND NOT EXISTS (
            SELECT 1 FROM CMS.Plans WHERE PlanId = @NewPlanId AND isDeleted = 0 AND active = 1
        )
            THROW 50004, 'PLT_INVALID_PLAN: Target subscription plan was not found.', 1;

        UPDATE CMS.Tenants
        SET
            [Status]           = COALESCE(@NewStatus, [Status]),
            PlanId             = COALESCE(@NewPlanId, PlanId),
            SubscriptionEndsOn = COALESCE(@SubscriptionEndsOn, SubscriptionEndsOn),
            updatedBy          = @ActingUserName,
            updatedAt          = SYSUTCDATETIME(),
            correlationId      = @CorrelationId,
            logs               = COALESCE(@Reason, N'Tenant status/plan updated by Platform SuperAdmin')
        WHERE TenantId = @TenantId
          AND isDeleted = 0
          AND (@RowVer IS NULL OR rowVersion = @RowVer);

        IF @@ROWCOUNT = 0
            THROW 50009, 'Tenant not found or concurrency conflict.', 1;

        IF @NewPlanId IS NOT NULL OR @SubscriptionEndsOn IS NOT NULL
        BEGIN
            DECLARE @LatestSubId BIGINT;
            SELECT TOP (1) @LatestSubId = ts.SubscriptionId
            FROM CMS.TenantSubscriptions ts
            WHERE ts.TenantId = @TenantId AND ts.isDeleted = 0 AND ts.[Status] = 'Active'
            ORDER BY ts.EndsOn DESC, ts.SubscriptionId DESC;

            IF @LatestSubId IS NOT NULL
            BEGIN
                UPDATE CMS.TenantSubscriptions
                SET
                    PlanId        = COALESCE(@NewPlanId, PlanId),
                    EndsOn        = COALESCE(@SubscriptionEndsOn, EndsOn),
                    updatedBy     = @ActingUserName,
                    updatedAt     = SYSUTCDATETIME(),
                    correlationId = @CorrelationId,
                    logs          = COALESCE(@Reason, N'Subscription synced via SuperAdmin tenant update')
                WHERE SubscriptionId = @LatestSubId;
            END
            ELSE IF @NewPlanId IS NOT NULL
            BEGIN
                DECLARE @PlanAnnualPrice DECIMAL(12,2) = (SELECT TOP (1) AnnualPriceInr FROM CMS.Plans WHERE PlanId = @NewPlanId);
                DECLARE @TenantStartsOn DATE = (SELECT TOP (1) SubscriptionStartsOn FROM CMS.Tenants WHERE TenantId = @TenantId);
                DECLARE @TenantEndsOn DATE = (SELECT TOP (1) SubscriptionEndsOn FROM CMS.Tenants WHERE TenantId = @TenantId);

                INSERT INTO CMS.TenantSubscriptions (
                    TenantId, PlanId, BillingCycle, AmountInr, StartsOn, EndsOn, [Status],
                    createdBy, correlationId, logs
                )
                VALUES (
                    @TenantId, @NewPlanId, 'Annual', COALESCE(@PlanAnnualPrice, 0.00),
                    COALESCE(@TenantStartsOn, CAST(SYSUTCDATETIME() AS DATE)),
                    COALESCE(@SubscriptionEndsOn, @TenantEndsOn, DATEADD(YEAR, 1, CAST(SYSUTCDATETIME() AS DATE))),
                    'Active', @ActingUserName, @CorrelationId,
                    COALESCE(@Reason, N'Subscription created via SuperAdmin plan change')
                );
            END
        END

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], NewValue, UserId, correlationId, createdBy, logs)
        VALUES (
            @TenantId, N'Tenants', CAST(@TenantId AS NVARCHAR(50)), 'Update',
            N'{"status":"' + COALESCE(@NewStatus, N'') + N'","planId":' + COALESCE(CAST(@NewPlanId AS NVARCHAR(20)), N'null')
                + N',"subscriptionEndsOn":' + CASE WHEN @SubscriptionEndsOn IS NULL THEN N'null' ELSE N'"' + CONVERT(NVARCHAR(10), @SubscriptionEndsOn, 23) + N'"' END + N'}',
            @PlatformUserId, @CorrelationId, @ActingUserName, COALESCE(@Reason, N'Platform status update')
        );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Dashboard_Overview
      Purpose        : Returns cross-college KPIs, plan distribution, and recent
                       college activities for the Platform SuperAdmin dashboard.
   2. Parameters     : None
   3. Created On     : 2026-12-03 19:22:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:22:00 IST (anb) - Initial creation (Phase MT-1.5)
   4. Related Tables Used :
      - CMS.Tenants (Read)
      - CMS.TenantOnboardingRequests (Read)
      - CMS.TenantInvoices (Read)
      - CMS.Plans (Read)
      - CMS.Students (Read)
      - CMS.Employees (Read)
      - CMS.AuditLog (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Dashboard_Overview
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;

    -- 1. Platform KPIs
    SELECT
        (SELECT COUNT(1) FROM CMS.Tenants WHERE [Status] = 'Active' AND isDeleted = 0) AS ActiveColleges,
        (SELECT COUNT(1) FROM CMS.Tenants WHERE [Status] = 'Suspended' AND isDeleted = 0) AS SuspendedColleges,
        (SELECT COUNT(1) FROM CMS.TenantOnboardingRequests WHERE [Status] = 'PendingApproval' AND isDeleted = 0) AS PendingOnboardingApprovals,
        (SELECT COALESCE(SUM(AmountInr), 0) FROM CMS.TenantInvoices WHERE PaymentStatus = 'Paid' AND isDeleted = 0) AS TotalPlatformRevenueInr,
        (SELECT COUNT(1) FROM CMS.Students WHERE Status = 'Active' AND isDeleted = 0) AS TotalStudentsAcrossColleges,
        (SELECT COUNT(1) FROM CMS.Employees WHERE Status = 'Active' AND isDeleted = 0) AS TotalStaffAcrossColleges;

    -- 2. Tenants by Plan
    SELECT
        p.PlanId, p.Code AS PlanCode, p.Name AS PlanName,
        COUNT(t.TenantId) AS TenantCount
    FROM CMS.Plans p
    LEFT JOIN CMS.Tenants t ON t.PlanId = p.PlanId AND t.isDeleted = 0
    WHERE p.isDeleted = 0
    GROUP BY p.PlanId, p.Code, p.Name
    ORDER BY TenantCount DESC, p.PlanId ASC;

    -- 3. Recent cross-college activity (latest 20 audit events)
    SELECT TOP (20)
        a.AuditId, a.TenantId, t.Name AS CollegeName, t.Slug,
        a.Entity, a.EntityId, a.[Action], a.createdBy, a.[Timestamp]
    FROM CMS.AuditLog a
    JOIN CMS.Tenants t ON t.TenantId = a.TenantId
    ORDER BY a.[Timestamp] DESC, a.AuditId DESC;
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Tenant_Resolve
      Purpose        : Resolves a college tenant and its active plan limits by
                       Slug, CollegeCode, or TenantId for API middleware and
                       login flows without inline SQL.
   2. Parameters     :
      - @Slug        | NVARCHAR(60) NULL | INPUT | Subdomain / tenant slug
      - @CollegeCode | NVARCHAR(20) NULL | INPUT | College login code
      - @TenantId    | INT NULL          | INPUT | TenantId lookup
   3. Created On     : 2026-12-03 19:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:42:00 IST (anb) - Initial creation (Phase MT-2.2)
   4. Related Tables Used :
      - CMS.Tenants (Read)
      - CMS.Plans (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Tenant_Resolve
    @Slug        NVARCHAR(60) = NULL,
    @CollegeCode NVARCHAR(20) = NULL,
    @TenantId    INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SELECT TOP (1)
        t.TenantId,
        t.Slug,
        t.CollegeCode,
        t.Name,
        t.[Status],
        t.PlanId,
        p.Code AS PlanCode,
        p.MaxStudents,
        p.MaxStaff,
        p.MaxStorageMb,
        p.EnabledModulesJson,
        t.SubscriptionStartsOn,
        t.SubscriptionEndsOn
    FROM CMS.Tenants t
    JOIN CMS.Plans p ON p.PlanId = t.PlanId
    WHERE t.isDeleted = 0
      AND (
          (@TenantId IS NOT NULL AND t.TenantId = @TenantId)
          OR (@Slug IS NOT NULL AND t.Slug = LOWER(LTRIM(RTRIM(@Slug))))
          OR (@CollegeCode IS NOT NULL AND t.CollegeCode = UPPER(LTRIM(RTRIM(@CollegeCode))))
      );
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_User_RecordLoginAttempt
      Purpose        : Updates PlatformUsers lockout counters / LastLoginOn
                       after Platform SuperAdmin authentication attempts.
   2. Parameters     :
      - @PlatformUserId    | INT NULL | INPUT | Matched PlatformUserId
      - @Success           | BIT      | INPUT | Authentication success flag
      - @MaxFailedAttempts | INT      | INPUT | Lockout threshold (default 5)
      - @LockoutMinutes    | INT      | INPUT | Lockout duration minutes (default 15)
   3. Created On     : 2026-12-03 19:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 19:42:00 IST (anb) - Initial creation (Phase MT-2.2)
   4. Related Tables Used :
      - CMS.PlatformUsers (Update)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_User_RecordLoginAttempt
    @PlatformUserId    INT = NULL,
    @Success           BIT,
    @MaxFailedAttempts INT = 5,
    @LockoutMinutes    INT = 15
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @PlatformUserId IS NULL
        RETURN;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    IF @Success = 1
    BEGIN
        UPDATE CMS.PlatformUsers
        SET FailedAttempts = 0,
            LockoutUntil   = NULL,
            LastLoginOn    = @Now,
            updatedBy      = UserName,
            updatedAt      = @Now
        WHERE PlatformUserId = @PlatformUserId AND isDeleted = 0;
    END
    ELSE
    BEGIN
        UPDATE CMS.PlatformUsers
        SET FailedAttempts = FailedAttempts + 1,
            LockoutUntil   = CASE WHEN FailedAttempts + 1 >= @MaxFailedAttempts
                                  THEN DATEADD(MINUTE, @LockoutMinutes, @Now)
                                  ELSE LockoutUntil END,
            updatedBy      = N'SYSTEM',
            updatedAt      = @Now
        WHERE PlatformUserId = @PlatformUserId AND isDeleted = 0;
    END
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Worker_RunScheduledJob
      Purpose        : Executes scheduled multi-tenant background maintenance
                       (subscription expiry, late-fee evaluation & fee reminders,
                       stale online payment reconciliation) guarded by an exclusive
                       SQL Transaction sp_getapplock lease across API instances.
   2. Parameters     :
      - @Action   | VARCHAR(40)  | INPUT | ExpireSubscriptions / EvaluateLateFeesAndReminders / ExpireAbandonedPayments
      - @WorkerId | NVARCHAR(60) | INPUT | Unique API worker instance identifier
   3. Created On     : 2026-12-04 19:30:00 IST
      Created By     : anb
      Last Updated   : 2026-12-04 19:30:00 IST (anb) - Initial distributed-lock scheduled maintenance SP (ISSUE-08)
   4. Related Tables Used :
      - CMS.Tenants, CMS.TenantSubscriptions, CMS.StudentFeeDemands, CMS.LateFeeRules,
        CMS.Students, CMS.Users, CMS.Notifications, CMS.Payments, CMS.AuditLog
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Worker_RunScheduledJob
    @Action   VARCHAR(40),
    @WorkerId NVARCHAR(60) = N'OutboxWorker'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = NULL;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @Today DATE = CAST(@Now AS DATE);
    DECLARE @LockResource NVARCHAR(120) = CONCAT(N'CMS:Job:', @Action);
    DECLARE @LockResult INT;
    DECLARE @AffectedCount INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        EXEC @LockResult = sys.sp_getapplock
            @Resource    = @LockResource,
            @LockMode    = 'Exclusive',
            @LockOwner   = 'Transaction',
            @LockTimeout = 0;

        IF @LockResult < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(1 AS BIT) AS LockedByAnotherInstance, 0 AS AffectedCount;
            RETURN;
        END

        IF @Action = 'ExpireSubscriptions'
        BEGIN
            DECLARE @ExpiredTenants TABLE (TenantId INT NOT NULL);

            UPDATE CMS.Tenants
            SET [Status]  = 'Expired',
                updatedBy = @WorkerId,
                updatedAt = @Now,
                logs      = N'Automatically expired past SubscriptionEndsOn'
            OUTPUT INSERTED.TenantId INTO @ExpiredTenants(TenantId)
            WHERE [Status] = 'Active'
              AND SubscriptionEndsOn < @Today
              AND isDeleted = 0;

            SET @AffectedCount = @@ROWCOUNT;

            UPDATE ts
            SET ts.[Status] = 'Expired',
                ts.updatedBy = @WorkerId,
                ts.updatedAt = @Now,
                ts.logs = N'Automatically expired past EndsOn'
            FROM CMS.TenantSubscriptions ts
            WHERE ts.[Status] = 'Active'
              AND ts.EndsOn < @Today
              AND ts.isDeleted = 0;

            INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, [Timestamp], createdBy, createdAt, logs)
            SELECT et.TenantId, N'Tenants', CONVERT(NVARCHAR(50), et.TenantId), 'Update', N'Active', N'Expired',
                   NULL, @Now, @WorkerId, @Now, N'Subscription expired by scheduled worker'
            FROM @ExpiredTenants et;
        END
        ELSE IF @Action = 'EvaluateLateFeesAndReminders'
        BEGIN
            ;WITH Calc AS (
                SELECT
                    d.DemandId,
                    d.TenantId,
                    d.StudentId,
                    CASE
                        WHEN r.CalculationType = 'FixedFlat' THEN r.RateValue
                        WHEN r.CalculationType = 'FixedPerDay' THEN CAST(DATEDIFF(DAY, DATEADD(DAY, r.GraceDays, d.DueDate), @Today) * r.RateValue AS DECIMAL(12,2))
                        WHEN r.CalculationType = 'PercentPerMonth' THEN CAST(ROUND((d.Amount - d.ConcessionAmount) * (r.RateValue / 100.0) * CEILING(DATEDIFF(DAY, DATEADD(DAY, r.GraceDays, d.DueDate), @Today) / 30.0), 2) AS DECIMAL(12,2))
                        ELSE 0.00
                    END AS RawPenalty,
                    r.MaxCapAmount
                FROM CMS.StudentFeeDemands d
                JOIN CMS.Tenants t ON t.TenantId = d.TenantId AND t.[Status] = 'Active' AND t.isDeleted = 0
                JOIN CMS.Students s ON s.StudentId = d.StudentId AND s.isDeleted = 0
                CROSS APPLY (
                    SELECT TOP (1) lr.*
                    FROM CMS.LateFeeRules lr
                    WHERE lr.TenantId = d.TenantId
                      AND lr.AcademicYearId = d.AcademicYearId
                      AND lr.IsActive = 1 AND lr.isDeleted = 0
                      AND (lr.ProgramId IS NULL OR lr.ProgramId = s.ProgramId)
                      AND (lr.FeeHeadId IS NULL OR lr.FeeHeadId = d.FeeHeadId)
                      AND DATEADD(DAY, lr.GraceDays, d.DueDate) < @Today
                    ORDER BY CASE WHEN lr.ProgramId IS NOT NULL THEN 0 ELSE 1 END,
                             CASE WHEN lr.FeeHeadId IS NOT NULL THEN 0 ELSE 1 END
                ) r
                WHERE d.[Status] IN ('Pending', 'Partial')
                  AND d.isDeleted = 0
            )
            UPDATE d
            SET d.LateFee = CASE
                    WHEN c.MaxCapAmount IS NOT NULL AND c.RawPenalty > c.MaxCapAmount THEN c.MaxCapAmount
                    ELSE c.RawPenalty
                END,
                d.updatedBy = @WorkerId,
                d.updatedAt = @Now,
                d.logs = CONCAT(N'Scheduled late fee update on ', CONVERT(VARCHAR(10), @Today, 23))
            FROM CMS.StudentFeeDemands d
            JOIN Calc c ON c.DemandId = d.DemandId
            WHERE CASE WHEN c.MaxCapAmount IS NOT NULL AND c.RawPenalty > c.MaxCapAmount THEN c.MaxCapAmount ELSE c.RawPenalty END > d.LateFee;

            SET @AffectedCount = @@ROWCOUNT;

            ;WITH OverdueUsers AS (
                SELECT DISTINCT
                    d.TenantId,
                    d.DemandId,
                    u.UserId,
                    (d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount) AS BalanceDue,
                    d.DueDate,
                    CONCAT(N'FEEREM:', d.DemandId, N':', CONVERT(VARCHAR(10), @Today, 23)) AS BaseDedupe
                FROM CMS.StudentFeeDemands d
                JOIN CMS.Tenants t ON t.TenantId = d.TenantId AND t.[Status] = 'Active' AND t.isDeleted = 0
                JOIN CMS.Users u ON u.TenantId = d.TenantId AND u.LinkedEntityId = d.StudentId
                                 AND u.LinkedEntityType = 'Student' AND u.IsActive = 1 AND u.isDeleted = 0
                WHERE d.[Status] IN ('Pending', 'Partial')
                  AND d.isDeleted = 0
                  AND d.DueDate < @Today
                  AND (d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount) > 0
            )
            INSERT INTO CMS.Notifications (TenantId, UserId, Channel, Title, [Message], DedupeKey, [Status], createdBy, createdAt, logs)
            SELECT
                ou.TenantId,
                ou.UserId,
                N'InApp',
                N'Overdue Fee Reminder',
                CONCAT(N'Fee Demand #', ou.DemandId, N' of INR ', CONVERT(VARCHAR(20), ou.BalanceDue), N' was due on ', CONVERT(VARCHAR(10), ou.DueDate, 23), N'. Please clear your dues promptly.'),
                ou.BaseDedupe,
                N'Queued',
                @WorkerId,
                @Now,
                N'Queued by FeeReminderAndLateFeeWorker'
            FROM OverdueUsers ou
            WHERE NOT EXISTS (
                SELECT 1 FROM CMS.Notifications n
                WHERE n.TenantId = ou.TenantId AND n.DedupeKey = ou.BaseDedupe AND n.isDeleted = 0
            );

            SET @AffectedCount = @AffectedCount + @@ROWCOUNT;
        END
        ELSE IF @Action = 'ExpireAbandonedPayments'
        BEGIN
            DECLARE @Cutoff DATETIME2(0) = DATEADD(HOUR, -24, @Now);

            UPDATE CMS.Payments
            SET [Status]  = 'Failed',
                updatedBy = @WorkerId,
                updatedAt = @Now,
                logs      = N'Expired abandoned pending online checkout (>24h)'
            WHERE Mode = 'Online'
              AND [Status] = 'Pending'
              AND CreatedAt < @Cutoff
              AND isDeleted = 0;

            SET @AffectedCount = @@ROWCOUNT;
        END
        ELSE
            THROW 50004, 'Unsupported scheduled worker action.', 1;

        COMMIT TRANSACTION;

        SELECT CAST(0 AS BIT) AS LockedByAnotherInstance, @AffectedCount AS AffectedCount;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Tenant_GetUsage
      Purpose        : Returns live plan subscription limits and active counts
                       for the current college tenant.
   2. Parameters     :
      - @TenantId | INT NULL | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-07 11:35:00 IST
      Created By     : anb
   4. Related Tables Used :
      - CMS.Tenants (Read)
      - CMS.Plans (Read)
      - CMS.Students (Read)
      - CMS.Employees (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Tenant_GetUsage
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;

    SELECT TOP (1)
        t.TenantId,
        t.Slug,
        t.CollegeCode,
        t.Name AS CollegeName,
        t.[Status] AS TenantStatus,
        t.PlanId,
        p.Code AS PlanCode,
        p.Name AS PlanName,
        t.SubscriptionStartsOn,
        t.SubscriptionEndsOn,
        p.EnabledModulesJson,
        (SELECT COUNT(1) FROM CMS.Students s  WHERE s.TenantId = t.TenantId AND s.[Status] = 'Active' AND s.isDeleted = 0) AS ActiveStudents,
        p.MaxStudents,
        (SELECT COUNT(1) FROM CMS.Employees e WHERE e.TenantId = t.TenantId AND e.[Status] = 'Active' AND e.isDeleted = 0) AS ActiveStaff,
        p.MaxStaff,
        p.MaxStorageMb
    FROM CMS.Tenants t
    JOIN CMS.Plans p ON p.PlanId = t.PlanId AND p.isDeleted = 0
    WHERE t.TenantId = @TenantId
      AND t.isDeleted = 0;
END
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_PLT_Payment_ListPendingForReconcile
      Purpose        : Returns stale pending online payment orders (>10 min,
                       <=24h) across all tenants for active gateway polling.
   2. Parameters     :
      - @MaxRows | INT = 20 | INPUT | Maximum orders per reconciliation poll
   3. Created On     : 2026-12-07 11:42:00 IST
      Created By     : anb
   4. Related Tables Used :
      - CMS.Payments (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_PLT_Payment_ListPendingForReconcile
    @MaxRows INT = 20
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = NULL;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @MinAge DATETIME2(0) = DATEADD(MINUTE, -10, @Now);
    DECLARE @MaxAge DATETIME2(0) = DATEADD(HOUR, -24, @Now);

    SELECT TOP (@MaxRows)
        p.PaymentId,
        p.TenantId,
        p.GatewayOrderId,
        p.TotalAmount
    FROM CMS.Payments p
    WHERE p.Mode = 'Online'
      AND p.[Status] = 'Pending'
      AND p.GatewayOrderId IS NOT NULL
      AND p.createdAt <= @MinAge
      AND p.createdAt >= @MaxAge
      AND p.isDeleted = 0
    ORDER BY p.createdAt ASC, p.PaymentId ASC;
END
GO
