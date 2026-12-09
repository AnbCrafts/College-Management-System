	/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_tables.sql
   Purpose     : Creates the CMS database (if absent), CMS schema, partitioning
                 objects, sequences, table-valued parameter (TVP) types, all 105
                 3NF tables across 14 domains, foreign keys, and indexes.
   Standards   :
     - Schema: CMS
     - Standard audit/status columns on EVERY table:
       createdBy, createdAt, updatedBy, updatedAt, active, isDeleted,
       logs, correlationId, rowVersion
     - Compulsory header comment block on EVERY table (Name/Purpose, Fields,
       Creation & Update metadata with anb/avi).
     - Target Engine: SQL Server 2019 / 2022 / 2025
   Created On  : 2026-12-02 13:18:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-03 19:15:00 IST (anb) - Added 8 Multi-Tenant Platform & SaaS tables (Phase MT-1.1)
   ============================================================================ */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF DB_ID(N'CMS') IS NULL
BEGIN
    CREATE DATABASE [CMS];
END
GO

USE [CMS];
GO

IF EXISTS (SELECT 1 FROM sys.security_policies WHERE name = N'TenantIsolationPolicy' AND schema_id = SCHEMA_ID(N'CMS'))
    DROP SECURITY POLICY CMS.TenantIsolationPolicy;
GO


SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF EXISTS (SELECT 1 FROM sys.databases WHERE name = N'CMS' AND is_read_committed_snapshot_on = 0)
BEGIN
    ALTER DATABASE [CMS] SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
END
GO

/* ============================================================================
   0. SCHEMA, PARTITIONING, SEQUENCES & USER-DEFINED TABLE TYPES
   ============================================================================ */

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'CMS')
BEGIN
    EXEC(N'CREATE SCHEMA [CMS] AUTHORIZATION [dbo];');
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = N'PF_AuditLog_Yearly')
BEGIN
    CREATE PARTITION FUNCTION PF_AuditLog_Yearly (DATETIME2(0))
    AS RANGE RIGHT FOR VALUES (
        '2026-01-01T00:00:00',
        '2027-01-01T00:00:00',
        '2028-01-01T00:00:00',
        '2029-01-01T00:00:00',
        '2030-01-01T00:00:00',
        '2031-01-01T00:00:00',
        '2032-01-01T00:00:00',
        '2033-01-01T00:00:00'
    );
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = N'PS_AuditLog_Yearly')
BEGIN
    CREATE PARTITION SCHEME PS_AuditLog_Yearly
    AS PARTITION PF_AuditLog_Yearly ALL TO ([PRIMARY]);
END
GO

IF OBJECT_ID(N'CMS.Seq_ApplicationNo', N'SO') IS NULL
    CREATE SEQUENCE CMS.Seq_ApplicationNo AS BIGINT START WITH 1 INCREMENT BY 1 NO CYCLE;
GO

IF OBJECT_ID(N'CMS.Seq_EnrolmentNo', N'SO') IS NULL
    CREATE SEQUENCE CMS.Seq_EnrolmentNo AS BIGINT START WITH 1 INCREMENT BY 1 NO CYCLE;
GO

IF OBJECT_ID(N'CMS.Seq_HallTicketNo', N'SO') IS NULL
    CREATE SEQUENCE CMS.Seq_HallTicketNo AS BIGINT START WITH 1 INCREMENT BY 1 NO CYCLE;
GO

IF OBJECT_ID(N'CMS.Seq_ReceiptNo', N'SO') IS NULL
    CREATE SEQUENCE CMS.Seq_ReceiptNo AS BIGINT START WITH 1 INCREMENT BY 1 NO CYCLE;
GO

IF TYPE_ID(N'CMS.AttendanceDetailType') IS NULL
BEGIN
    CREATE TYPE CMS.AttendanceDetailType AS TABLE (
        StudentId INT NOT NULL,
        Status    CHAR(2) NOT NULL CHECK (Status IN ('P','A','L','OD')),
        Remarks   NVARCHAR(200) NULL,
        PRIMARY KEY (StudentId)
    );
END
GO

IF TYPE_ID(N'CMS.MarkEntryType') IS NULL
BEGIN
    CREATE TYPE CMS.MarkEntryType AS TABLE (
        StudentId     INT NOT NULL,
        MarksObtained DECIMAL(6,2) NULL,
        IsAbsent      BIT NOT NULL DEFAULT 0,
        IsMalpractice BIT NOT NULL DEFAULT 0,
        PRIMARY KEY (StudentId)
    );
END
GO

IF TYPE_ID(N'CMS.IdListType') IS NULL
BEGIN
    CREATE TYPE CMS.IdListType AS TABLE (
        Id INT NOT NULL PRIMARY KEY
    );
END
GO

IF TYPE_ID(N'CMS.BigIntIdListType') IS NULL
BEGIN
    CREATE TYPE CMS.BigIntIdListType AS TABLE (
        Id BIGINT NOT NULL PRIMARY KEY
    );
END
GO

/* ============================================================================
   0B. PLATFORM & MULTI-TENANCY DOMAIN (8 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.PlatformUsers
      Purpose     : Stores Platform SuperAdmin (PSA) accounts for the external
                    SuperAdmin portal, isolated from college-level CMS.Users.
   2. Fields      :
      - PlatformUserId   | INT IDENTITY(1,1) PK       | Surrogate primary key
      - UserName         | NVARCHAR(100) NOT NULL     | Unique platform login username
      - Email            | NVARCHAR(200) NOT NULL     | Platform admin email address
      - PasswordHash     | NVARCHAR(255) NOT NULL     | PBKDF2-SHA256 hash
      - RoleCode         | VARCHAR(10) NOT NULL       | Canonical platform role ('PSA')
      - IsActive         | BIT NOT NULL               | Account login enabled flag
      - TwoFactorEnabled | BIT NOT NULL               | 2FA OTP requirement flag
      - FailedAttempts   | INT NOT NULL               | Consecutive failed logins
      - LockoutUntil     | DATETIME2(0) NULL          | UTC account unlock time
      - SecurityStamp    | UNIQUEIDENTIFIER NOT NULL  | Token invalidation stamp
      - LastLoginOn      | DATETIME2(0) NULL          | Last successful login UTC
      - createdBy        | NVARCHAR(100) NOT NULL     | Username who created row
      - createdAt        | DATETIME2(0) NOT NULL      | UTC creation timestamp
      - updatedBy        | NVARCHAR(100) NULL         | Username who last updated
      - updatedAt        | DATETIME2(0) NULL          | UTC last update timestamp
      - active           | BIT NOT NULL               | Record active status (1/0)
      - isDeleted        | BIT NOT NULL               | Soft delete flag (1/0)
      - logs             | NVARCHAR(MAX) NULL         | Change notes/remarks
      - correlationId    | UNIQUEIDENTIFIER NULL      | API trace correlation ID
      - rowVersion       | ROWVERSION NOT NULL        | Optimistic concurrency token
   3. Created On  : 2026-12-03 19:15:00 IST
      Created By  : anb
      Last Updated: 2026-12-03 19:15:00 IST (anb) - Initial creation (Phase MT-1.1)
   ============================================================================ */
IF OBJECT_ID(N'CMS.PlatformUsers', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.PlatformUsers (
        PlatformUserId   INT IDENTITY(1,1) NOT NULL,
        UserName         NVARCHAR(100) NOT NULL,
        Email            NVARCHAR(200) NOT NULL,
        PasswordHash     NVARCHAR(255) NOT NULL,
        RoleCode         VARCHAR(10) NOT NULL CONSTRAINT DF_PlatformUsers_RoleCode DEFAULT 'PSA',
        IsActive         BIT NOT NULL CONSTRAINT DF_PlatformUsers_IsActive DEFAULT 1,
        TwoFactorEnabled BIT NOT NULL CONSTRAINT DF_PlatformUsers_TwoFactorEnabled DEFAULT 1,
        FailedAttempts   INT NOT NULL CONSTRAINT DF_PlatformUsers_FailedAttempts DEFAULT 0,
        LockoutUntil     DATETIME2(0) NULL,
        SecurityStamp    UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_PlatformUsers_SecurityStamp DEFAULT NEWID(),
        LastLoginOn      DATETIME2(0) NULL,
        createdBy        NVARCHAR(100) NOT NULL CONSTRAINT DF_PlatformUsers_createdBy DEFAULT N'anb',
        createdAt        DATETIME2(0) NOT NULL CONSTRAINT DF_PlatformUsers_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy        NVARCHAR(100) NULL,
        updatedAt        DATETIME2(0) NULL,
        active           BIT NOT NULL CONSTRAINT DF_PlatformUsers_active DEFAULT 1,
        isDeleted        BIT NOT NULL CONSTRAINT DF_PlatformUsers_isDeleted DEFAULT 0,
        logs             NVARCHAR(MAX) NULL,
        correlationId    UNIQUEIDENTIFIER NULL,
        rowVersion       ROWVERSION NOT NULL,
        CONSTRAINT PK_PlatformUsers PRIMARY KEY CLUSTERED (PlatformUserId),
        CONSTRAINT CK_PlatformUsers_RoleCode CHECK (RoleCode IN ('PSA'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_PlatformUsers_UserName' AND object_id = OBJECT_ID(N'CMS.PlatformUsers'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_PlatformUsers_UserName ON CMS.PlatformUsers(UserName) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_PlatformUsers_Email' AND object_id = OBJECT_ID(N'CMS.PlatformUsers'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_PlatformUsers_Email ON CMS.PlatformUsers(Email) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Plans
      Purpose     : Defines SaaS subscription tiers, pricing (INR), resource
                    quotas, and enabled module flags sold to colleges.
   2. Fields      :
      - PlanId             | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Code               | NVARCHAR(30) NOT NULL  | Canonical plan code (STARTER/GROWTH/ENTERPRISE)
      - Name               | NVARCHAR(100) NOT NULL | Display name of subscription plan
      - [Description]      | NVARCHAR(500) NULL     | Plan highlights and summary
      - MonthlyPriceInr    | DECIMAL(12,2) NOT NULL | Monthly subscription fee in INR
      - AnnualPriceInr     | DECIMAL(12,2) NOT NULL | Annual subscription fee in INR
      - MaxStudents        | INT NOT NULL           | Active student capacity limit
      - MaxStaff           | INT NOT NULL           | Active staff/faculty capacity limit
      - MaxStorageMb       | INT NOT NULL           | Document upload storage quota in MB
      - EnabledModulesJson | NVARCHAR(MAX) NOT NULL | JSON array of enabled CMS modules
      - IsPublic           | BIT NOT NULL           | Visible on SaaS landing pricing page
      - createdBy          | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt          | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy          | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt          | DATETIME2(0) NULL      | UTC last update timestamp
      - active             | BIT NOT NULL           | Record active status (1/0)
      - isDeleted          | BIT NOT NULL           | Soft delete flag (1/0)
      - logs               | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId      | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion         | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-03 19:15:00 IST
      Created By  : anb
      Last Updated: 2026-12-03 19:15:00 IST (anb) - Initial creation (Phase MT-1.1)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Plans', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Plans (
        PlanId             INT IDENTITY(1,1) NOT NULL,
        Code               NVARCHAR(30) NOT NULL,
        Name               NVARCHAR(100) NOT NULL,
        [Description]      NVARCHAR(500) NULL,
        MonthlyPriceInr    DECIMAL(12,2) NOT NULL,
        AnnualPriceInr     DECIMAL(12,2) NOT NULL,
        MaxStudents        INT NOT NULL,
        MaxStaff           INT NOT NULL,
        MaxStorageMb       INT NOT NULL,
        EnabledModulesJson NVARCHAR(MAX) NOT NULL,
        IsPublic           BIT NOT NULL CONSTRAINT DF_Plans_IsPublic DEFAULT 1,
        createdBy          NVARCHAR(100) NOT NULL CONSTRAINT DF_Plans_createdBy DEFAULT N'anb',
        createdAt          DATETIME2(0) NOT NULL CONSTRAINT DF_Plans_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy          NVARCHAR(100) NULL,
        updatedAt          DATETIME2(0) NULL,
        active             BIT NOT NULL CONSTRAINT DF_Plans_active DEFAULT 1,
        isDeleted          BIT NOT NULL CONSTRAINT DF_Plans_isDeleted DEFAULT 0,
        logs               NVARCHAR(MAX) NULL,
        correlationId      UNIQUEIDENTIFIER NULL,
        rowVersion         ROWVERSION NOT NULL,
        CONSTRAINT PK_Plans PRIMARY KEY CLUSTERED (PlanId),
        CONSTRAINT CK_Plans_Pricing CHECK (MonthlyPriceInr >= 0 AND AnnualPriceInr >= 0),
        CONSTRAINT CK_Plans_Quotas CHECK (MaxStudents > 0 AND MaxStaff > 0 AND MaxStorageMb > 0),
        CONSTRAINT CK_Plans_EnabledModulesJson CHECK (ISJSON(EnabledModulesJson) = 1)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Plans_Code' AND object_id = OBJECT_ID(N'CMS.Plans'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Plans_Code ON CMS.Plans(Code) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Tenants
      Purpose     : Master registry of onboarded college tenants, subdomain
                    slugs, current subscription plan, and operational status.
   2. Fields      :
      - TenantId            | INT IDENTITY(1,1) PK   | Surrogate tenant primary key
      - Slug                | NVARCHAR(60) NOT NULL  | Subdomain / URL tenant slug
      - CollegeCode         | NVARCHAR(20) NOT NULL  | Short unique college login code
      - Name                | NVARCHAR(200) NOT NULL | Registered college name
      - PlanId              | INT NOT NULL FK        | Active CMS.Plans(PlanId)
      - [Status]            | VARCHAR(20) NOT NULL   | Active/Suspended/Expired/Archived
      - SubscriptionStartsOn| DATE NOT NULL          | Current billing period start
      - SubscriptionEndsOn  | DATE NOT NULL          | Current billing period end
      - OnboardingRequestId | BIGINT NULL FK         | Originating TenantOnboardingRequests ID
      - createdBy           | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt           | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy           | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt           | DATETIME2(0) NULL      | UTC last update timestamp
      - active              | BIT NOT NULL           | Record active status (1/0)
      - isDeleted           | BIT NOT NULL           | Soft delete flag (1/0)
      - logs                | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId       | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion          | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-03 19:15:00 IST
      Created By  : anb
      Last Updated: 2026-12-03 19:15:00 IST (anb) - Initial creation (Phase MT-1.1)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Tenants', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Tenants (
        TenantId             INT IDENTITY(1,1) NOT NULL,
        Slug                 NVARCHAR(60) NOT NULL,
        CollegeCode          NVARCHAR(20) NOT NULL,
        Name                 NVARCHAR(200) NOT NULL,
        PlanId               INT NOT NULL,
        [Status]             VARCHAR(20) NOT NULL CONSTRAINT DF_Tenants_Status DEFAULT 'Active',
        SubscriptionStartsOn DATE NOT NULL,
        SubscriptionEndsOn   DATE NOT NULL,
        OnboardingRequestId  BIGINT NULL,
        InitialAdminUserName     NVARCHAR(100) NULL,
        InitialAdminTempPassword NVARCHAR(255) NULL,
        createdBy            NVARCHAR(100) NOT NULL CONSTRAINT DF_Tenants_createdBy DEFAULT N'anb',
        createdAt            DATETIME2(0) NOT NULL CONSTRAINT DF_Tenants_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy            NVARCHAR(100) NULL,
        updatedAt            DATETIME2(0) NULL,
        active               BIT NOT NULL CONSTRAINT DF_Tenants_active DEFAULT 1,
        isDeleted            BIT NOT NULL CONSTRAINT DF_Tenants_isDeleted DEFAULT 0,
        logs                 NVARCHAR(MAX) NULL,
        correlationId        UNIQUEIDENTIFIER NULL,
        rowVersion           ROWVERSION NOT NULL,
        CONSTRAINT PK_Tenants PRIMARY KEY CLUSTERED (TenantId),
        CONSTRAINT FK_Tenants_Plans_PlanId FOREIGN KEY (PlanId) REFERENCES CMS.Plans(PlanId),
        CONSTRAINT CK_Tenants_Status CHECK ([Status] IN ('Active','Suspended','Expired','Archived')),
        CONSTRAINT CK_Tenants_SubDates CHECK (SubscriptionEndsOn >= SubscriptionStartsOn)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Tenants_Slug' AND object_id = OBJECT_ID(N'CMS.Tenants'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Tenants_Slug ON CMS.Tenants(Slug) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Tenants_CollegeCode' AND object_id = OBJECT_ID(N'CMS.Tenants'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Tenants_CollegeCode ON CMS.Tenants(CollegeCode) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.TenantOnboardingRequests
      Purpose     : Captures public plan-purchase & onboarding requests filled
                    by college administrations for Platform SuperAdmin approval.
   2. Fields      :
      - OnboardingRequestId     | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - RequestNo               | NVARCHAR(30) NOT NULL     | Canonical request reference
      - CollegeName             | NVARCHAR(200) NOT NULL    | Purchasing college name
      - DesiredSlug             | NVARCHAR(60) NOT NULL     | Requested subdomain slug
      - DesiredCollegeCode      | NVARCHAR(20) NOT NULL     | Requested college login code
      - OfficialEmail           | NVARCHAR(200) NOT NULL    | Official admin/college email
      - ContactName             | NVARCHAR(150) NOT NULL    | Primary contact person name
      - ContactPhone            | NVARCHAR(30) NOT NULL     | Contact phone number
      - Address                 | NVARCHAR(500) NOT NULL    | Campus street address
      - PlanId                  | INT NOT NULL FK           | Selected CMS.Plans(PlanId)
      - BillingCycle            | VARCHAR(15) NOT NULL      | Monthly / Annual
      - QuotedAmountInr         | DECIMAL(12,2) NOT NULL    | Plan amount quoted in INR
      - PaymentReference        | NVARCHAR(120) NULL        | UTR / Gateway / Challan ref
      - PaymentProofPath        | NVARCHAR(500) NULL        | Uploaded payment receipt path
      - [Status]                | VARCHAR(20) NOT NULL      | PendingApproval/Approved/Rejected
      - ReviewedByPlatformUserId| INT NULL FK               | Reviewing PlatformUsers ID
      - ReviewedOn              | DATETIME2(0) NULL         | UTC approval/rejection time
      - ReviewRemarks           | NVARCHAR(500) NULL        | Reviewer notes or rejection reason
      - ProvisionedTenantId     | INT NULL FK               | Created CMS.Tenants(TenantId)
      - createdBy               | NVARCHAR(100) NOT NULL    | Username who created row
      - createdAt               | DATETIME2(0) NOT NULL     | UTC creation timestamp
      - updatedBy               | NVARCHAR(100) NULL        | Username who last updated
      - updatedAt               | DATETIME2(0) NULL         | UTC last update timestamp
      - active                  | BIT NOT NULL              | Record active status (1/0)
      - isDeleted               | BIT NOT NULL              | Soft delete flag (1/0)
      - logs                    | NVARCHAR(MAX) NULL        | Change notes/remarks
      - correlationId           | UNIQUEIDENTIFIER NULL     | API trace correlation ID
      - rowVersion              | ROWVERSION NOT NULL       | Optimistic concurrency token
   3. Created On  : 2026-12-03 19:15:00 IST
      Created By  : anb
      Last Updated: 2026-12-03 19:15:00 IST (anb) - Initial creation (Phase MT-1.1)
   ============================================================================ */
IF OBJECT_ID(N'CMS.TenantOnboardingRequests', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.TenantOnboardingRequests (
        OnboardingRequestId      BIGINT IDENTITY(1,1) NOT NULL,
        RequestNo                NVARCHAR(30) NOT NULL,
        CollegeName              NVARCHAR(200) NOT NULL,
        DesiredSlug              NVARCHAR(60) NOT NULL,
        DesiredCollegeCode       NVARCHAR(20) NOT NULL,
        OfficialEmail            NVARCHAR(200) NOT NULL,
        ContactName              NVARCHAR(150) NOT NULL,
        ContactPhone             NVARCHAR(30) NOT NULL,
        Address                  NVARCHAR(500) NOT NULL,
        PlanId                   INT NOT NULL,
        BillingCycle             VARCHAR(15) NOT NULL,
        QuotedAmountInr          DECIMAL(12,2) NOT NULL,
        PaymentReference         NVARCHAR(120) NULL,
        PaymentProofPath         NVARCHAR(500) NULL,
        StripeSessionId          NVARCHAR(200) NULL,
        PaymentCheckoutUrl       NVARCHAR(1000) NULL,
        PaidOn                   DATETIME2(0) NULL,
        [Status]                 VARCHAR(20) NOT NULL CONSTRAINT DF_TenantOnboardingRequests_Status DEFAULT 'PendingApproval',
        ReviewedByPlatformUserId INT NULL,
        ReviewedOn               DATETIME2(0) NULL,
        ReviewRemarks            NVARCHAR(500) NULL,
        ProvisionedTenantId      INT NULL,
        createdBy                NVARCHAR(100) NOT NULL CONSTRAINT DF_TenantOnboardingRequests_createdBy DEFAULT N'PUB',
        createdAt                DATETIME2(0) NOT NULL CONSTRAINT DF_TenantOnboardingRequests_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy                NVARCHAR(100) NULL,
        updatedAt                DATETIME2(0) NULL,
        active                   BIT NOT NULL CONSTRAINT DF_TenantOnboardingRequests_active DEFAULT 1,
        isDeleted                BIT NOT NULL CONSTRAINT DF_TenantOnboardingRequests_isDeleted DEFAULT 0,
        logs                     NVARCHAR(MAX) NULL,
        correlationId            UNIQUEIDENTIFIER NULL,
        rowVersion               ROWVERSION NOT NULL,
        CONSTRAINT PK_TenantOnboardingRequests PRIMARY KEY CLUSTERED (OnboardingRequestId),
        CONSTRAINT FK_TenantOnboardingRequests_Plans_PlanId FOREIGN KEY (PlanId) REFERENCES CMS.Plans(PlanId),
        CONSTRAINT FK_TenantOnboardingRequests_PlatformUsers_ReviewedBy FOREIGN KEY (ReviewedByPlatformUserId) REFERENCES CMS.PlatformUsers(PlatformUserId),
        CONSTRAINT FK_TenantOnboardingRequests_Tenants_ProvisionedTenantId FOREIGN KEY (ProvisionedTenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_TenantOnboardingRequests_BillingCycle CHECK (BillingCycle IN ('Monthly','Annual')),
        CONSTRAINT CK_TenantOnboardingRequests_QuotedAmount CHECK (QuotedAmountInr >= 0),
        CONSTRAINT CK_TenantOnboardingRequests_Status CHECK ([Status] IN ('PendingApproval','PaymentPending','Approved','Rejected'))
    );
END
GO
IF COL_LENGTH(N'CMS.TenantOnboardingRequests', N'StripeSessionId') IS NULL
    ALTER TABLE CMS.TenantOnboardingRequests ADD StripeSessionId NVARCHAR(200) NULL;
GO
IF COL_LENGTH(N'CMS.TenantOnboardingRequests', N'PaymentCheckoutUrl') IS NULL
    ALTER TABLE CMS.TenantOnboardingRequests ADD PaymentCheckoutUrl NVARCHAR(1000) NULL;
GO
IF COL_LENGTH(N'CMS.TenantOnboardingRequests', N'PaidOn') IS NULL
    ALTER TABLE CMS.TenantOnboardingRequests ADD PaidOn DATETIME2(0) NULL;
GO
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'CK_TenantOnboardingRequests_Status' AND parent_object_id = OBJECT_ID(N'CMS.TenantOnboardingRequests'))
BEGIN
    ALTER TABLE CMS.TenantOnboardingRequests DROP CONSTRAINT CK_TenantOnboardingRequests_Status;
    ALTER TABLE CMS.TenantOnboardingRequests ADD CONSTRAINT CK_TenantOnboardingRequests_Status CHECK ([Status] IN ('PendingApproval','PaymentPending','Approved','Rejected'));
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_TenantOnboardingRequests_RequestNo' AND object_id = OBJECT_ID(N'CMS.TenantOnboardingRequests'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_TenantOnboardingRequests_RequestNo ON CMS.TenantOnboardingRequests(RequestNo) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_TenantOnboardingRequests_Status' AND object_id = OBJECT_ID(N'CMS.TenantOnboardingRequests'))
    CREATE NONCLUSTERED INDEX IX_TenantOnboardingRequests_Status ON CMS.TenantOnboardingRequests([Status], createdAt DESC) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_Tenants_TenantOnboardingRequests_OnboardingRequestId')
BEGIN
    ALTER TABLE CMS.Tenants
        ADD CONSTRAINT FK_Tenants_TenantOnboardingRequests_OnboardingRequestId
        FOREIGN KEY (OnboardingRequestId) REFERENCES CMS.TenantOnboardingRequests(OnboardingRequestId);
END
GO

/* ============================================================================
   1. Table Name  : CMS.TenantSubscriptions
      Purpose     : Historical and active subscription terms purchased by each
                    college tenant.
   2. Fields      :
      - SubscriptionId | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - TenantId       | INT NOT NULL FK         | References CMS.Tenants(TenantId)
      - PlanId         | INT NOT NULL FK         | References CMS.Plans(PlanId)
      - BillingCycle   | VARCHAR(15) NOT NULL    | Monthly / Annual
      - AmountInr      | DECIMAL(12,2) NOT NULL  | Contracted INR amount
      - StartsOn       | DATE NOT NULL           | Subscription start date
      - EndsOn         | DATE NOT NULL           | Subscription end date
      - [Status]       | VARCHAR(20) NOT NULL    | Active/Expired/Cancelled
      - createdBy      | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt      | DATETIME2(0) NULL       | UTC last update timestamp
      - active         | BIT NOT NULL            | Record active status (1/0)
      - isDeleted      | BIT NOT NULL            | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-03 19:15:00 IST
      Created By  : anb
      Last Updated: 2026-12-03 19:15:00 IST (anb) - Initial creation (Phase MT-1.1)
   ============================================================================ */
IF OBJECT_ID(N'CMS.TenantSubscriptions', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.TenantSubscriptions (
        SubscriptionId BIGINT IDENTITY(1,1) NOT NULL,
        TenantId       INT NOT NULL,
        PlanId         INT NOT NULL,
        BillingCycle   VARCHAR(15) NOT NULL,
        AmountInr      DECIMAL(12,2) NOT NULL,
        StartsOn       DATE NOT NULL,
        EndsOn         DATE NOT NULL,
        [Status]       VARCHAR(20) NOT NULL CONSTRAINT DF_TenantSubscriptions_Status DEFAULT 'Active',
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_TenantSubscriptions_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_TenantSubscriptions_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_TenantSubscriptions_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_TenantSubscriptions_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_TenantSubscriptions PRIMARY KEY CLUSTERED (SubscriptionId),
        CONSTRAINT FK_TenantSubscriptions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_TenantSubscriptions_Plans_PlanId FOREIGN KEY (PlanId) REFERENCES CMS.Plans(PlanId),
        CONSTRAINT CK_TenantSubscriptions_BillingCycle CHECK (BillingCycle IN ('Monthly','Annual')),
        CONSTRAINT CK_TenantSubscriptions_Amount CHECK (AmountInr >= 0),
        CONSTRAINT CK_TenantSubscriptions_Dates CHECK (EndsOn >= StartsOn),
        CONSTRAINT CK_TenantSubscriptions_Status CHECK ([Status] IN ('Active','Expired','Cancelled'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_TenantSubscriptions_Tenant_Status' AND object_id = OBJECT_ID(N'CMS.TenantSubscriptions'))
    CREATE NONCLUSTERED INDEX IX_TenantSubscriptions_Tenant_Status ON CMS.TenantSubscriptions(TenantId, [Status], EndsOn DESC) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.TenantInvoices
      Purpose     : Tracks SaaS platform billing invoices and verified payments
                    for college tenant subscriptions.
   2. Fields      :
      - InvoiceId      | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - TenantId       | INT NOT NULL FK         | References CMS.Tenants(TenantId)
      - SubscriptionId | BIGINT NOT NULL FK      | References CMS.TenantSubscriptions
      - InvoiceNo      | NVARCHAR(40) NOT NULL   | Unique SaaS invoice number
      - AmountInr      | DECIMAL(12,2) NOT NULL  | Invoice amount in INR
      - PaymentStatus  | VARCHAR(20) NOT NULL    | Pending / Paid / Void
      - PaymentRef     | NVARCHAR(120) NULL      | Approved transaction reference
      - PaidOn         | DATETIME2(0) NULL       | UTC payment confirmation time
      - createdBy      | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt      | DATETIME2(0) NULL       | UTC last update timestamp
      - active         | BIT NOT NULL            | Record active status (1/0)
      - isDeleted      | BIT NOT NULL            | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-03 19:15:00 IST
      Created By  : anb
      Last Updated: 2026-12-03 19:15:00 IST (anb) - Initial creation (Phase MT-1.1)
   ============================================================================ */
IF OBJECT_ID(N'CMS.TenantInvoices', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.TenantInvoices (
        InvoiceId      BIGINT IDENTITY(1,1) NOT NULL,
        TenantId       INT NOT NULL,
        SubscriptionId BIGINT NOT NULL,
        InvoiceNo      NVARCHAR(40) NOT NULL,
        AmountInr      DECIMAL(12,2) NOT NULL,
        PaymentStatus  VARCHAR(20) NOT NULL CONSTRAINT DF_TenantInvoices_PaymentStatus DEFAULT 'Pending',
        PaymentRef     NVARCHAR(120) NULL,
        PaidOn         DATETIME2(0) NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_TenantInvoices_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_TenantInvoices_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_TenantInvoices_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_TenantInvoices_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_TenantInvoices PRIMARY KEY CLUSTERED (InvoiceId),
        CONSTRAINT FK_TenantInvoices_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_TenantInvoices_TenantSubscriptions_SubscriptionId FOREIGN KEY (SubscriptionId) REFERENCES CMS.TenantSubscriptions(SubscriptionId),
        CONSTRAINT CK_TenantInvoices_Amount CHECK (AmountInr >= 0),
        CONSTRAINT CK_TenantInvoices_PaymentStatus CHECK (PaymentStatus IN ('Pending','Paid','Void'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_TenantInvoices_InvoiceNo' AND object_id = OBJECT_ID(N'CMS.TenantInvoices'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_TenantInvoices_InvoiceNo ON CMS.TenantInvoices(InvoiceNo) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.TenantSequences
      Purpose     : Per-tenant gap-safe sequential counters for ApplicationNo,
                    EnrolmentNo, HallTicketNo, and ReceiptNo (replacing global
                    database SEQUENCE objects).
   2. Fields      :
      - TenantId      | INT NOT NULL PK/FK     | References CMS.Tenants(TenantId)
      - SequenceName  | VARCHAR(40) NOT NULL PK| ApplicationNo/EnrolmentNo/HallTicketNo/ReceiptNo
      - CurrentValue  | BIGINT NOT NULL        | Last issued sequence number
      - Prefix        | NVARCHAR(20) NOT NULL  | Formatted document prefix (e.g. APP/RCP)
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-03 19:15:00 IST
      Created By  : anb
      Last Updated: 2026-12-03 19:15:00 IST (anb) - Initial creation (Phase MT-1.1)
   ============================================================================ */
IF OBJECT_ID(N'CMS.TenantSequences', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.TenantSequences (
        TenantId      INT NOT NULL,
        SequenceName  VARCHAR(40) NOT NULL,
        CurrentValue  BIGINT NOT NULL CONSTRAINT DF_TenantSequences_CurrentValue DEFAULT 0,
        Prefix        NVARCHAR(20) NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_TenantSequences_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_TenantSequences_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_TenantSequences_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_TenantSequences_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_TenantSequences PRIMARY KEY CLUSTERED (TenantId, SequenceName),
        CONSTRAINT FK_TenantSequences_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_TenantSequences_SequenceName CHECK (SequenceName IN ('ApplicationNo','EnrolmentNo','HallTicketNo','ReceiptNo')),
        CONSTRAINT CK_TenantSequences_CurrentValue CHECK (CurrentValue >= 0)
    );
END
GO

/* ============================================================================
   1. Table Name  : CMS.TenantIntegrations
      Purpose     : Stores per-college encrypted integration credentials for
                    Payment Gateway, SMTP, SMS (DLT), and Biometric sync.
   2. Fields      :
      - IntegrationId   | INT IDENTITY(1,1) PK   | Surrogate primary key
      - TenantId        | INT NOT NULL FK        | References CMS.Tenants(TenantId)
      - IntegrationType | VARCHAR(30) NOT NULL   | PaymentGateway/Smtp/Sms/Biometric
      - ConfigEncrypted | NVARCHAR(MAX) NOT NULL | Encrypted JSON credentials payload
      - IsEnabled       | BIT NOT NULL           | Integration enabled toggle
      - createdBy       | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt       | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy       | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt       | DATETIME2(0) NULL      | UTC last update timestamp
      - active          | BIT NOT NULL           | Record active status (1/0)
      - isDeleted       | BIT NOT NULL           | Soft delete flag (1/0)
      - logs            | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId   | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion      | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-03 19:15:00 IST
      Created By  : anb
      Last Updated: 2026-12-03 19:15:00 IST (anb) - Initial creation (Phase MT-1.1)
   ============================================================================ */
IF OBJECT_ID(N'CMS.TenantIntegrations', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.TenantIntegrations (
        IntegrationId   INT IDENTITY(1,1) NOT NULL,
        TenantId        INT NOT NULL,
        IntegrationType VARCHAR(30) NOT NULL,
        ConfigEncrypted NVARCHAR(MAX) NOT NULL,
        IsEnabled       BIT NOT NULL CONSTRAINT DF_TenantIntegrations_IsEnabled DEFAULT 1,
        createdBy       NVARCHAR(100) NOT NULL CONSTRAINT DF_TenantIntegrations_createdBy DEFAULT N'anb',
        createdAt       DATETIME2(0) NOT NULL CONSTRAINT DF_TenantIntegrations_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy       NVARCHAR(100) NULL,
        updatedAt       DATETIME2(0) NULL,
        active          BIT NOT NULL CONSTRAINT DF_TenantIntegrations_active DEFAULT 1,
        isDeleted       BIT NOT NULL CONSTRAINT DF_TenantIntegrations_isDeleted DEFAULT 0,
        logs            NVARCHAR(MAX) NULL,
        correlationId   UNIQUEIDENTIFIER NULL,
        rowVersion      ROWVERSION NOT NULL,
        CONSTRAINT PK_TenantIntegrations PRIMARY KEY CLUSTERED (IntegrationId),
        CONSTRAINT FK_TenantIntegrations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_TenantIntegrations_Type CHECK (IntegrationType IN ('PaymentGateway','Smtp','Sms','Biometric'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_TenantIntegrations_Tenant_Type' AND object_id = OBJECT_ID(N'CMS.TenantIntegrations'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_TenantIntegrations_Tenant_Type ON CMS.TenantIntegrations(TenantId, IntegrationType) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. SECURITY DOMAIN (9 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.Users
      Purpose     : Stores authentication accounts, PBKDF2 password hashes,
                    lockout counters, 2FA settings, and entity linkage.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - UserId           | INT IDENTITY(1,1) PK       | Surrogate primary key
      - UserName         | NVARCHAR(100) NOT NULL     | Unique login username
      - Email            | NVARCHAR(200) NULL         | User email address
      - PasswordHash     | NVARCHAR(255) NOT NULL     | PBKDF2-SHA256 hash
      - MustChangePassword | BIT NOT NULL             | Force password reset flag
      - FailedAttempts   | INT NOT NULL               | Consecutive failed logins
      - LockoutUntil     | DATETIME2(0) NULL          | UTC account unlock time
      - IsActive         | BIT NOT NULL               | Account login enabled flag
      - TwoFactorEnabled | BIT NOT NULL               | 2FA OTP requirement flag
      - SecurityStamp    | UNIQUEIDENTIFIER NOT NULL  | Token invalidation stamp
      - LinkedEntityType | VARCHAR(20) NULL           | Student/Employee/Guardian
      - LinkedEntityId   | INT NULL                   | FK target ID of entity
      - LastLoginOn      | DATETIME2(0) NULL          | Last successful login UTC
      - createdBy        | NVARCHAR(100) NOT NULL     | Username who created row
      - createdAt        | DATETIME2(0) NOT NULL      | UTC creation timestamp
      - updatedBy        | NVARCHAR(100) NULL         | Username who last updated
      - updatedAt        | DATETIME2(0) NULL          | UTC last update timestamp
      - active           | BIT NOT NULL               | Record active status (1/0)
      - isDeleted        | BIT NOT NULL               | Soft delete flag (1/0)
      - logs             | NVARCHAR(MAX) NULL         | Change notes/remarks
      - correlationId    | UNIQUEIDENTIFIER NULL      | API trace correlation ID
      - rowVersion       | ROWVERSION NOT NULL        | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Users', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Users (
        UserId             INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Users_TenantId DEFAULT 1,
        UserName           NVARCHAR(100) NOT NULL,
        Email              NVARCHAR(200) NULL,
        PasswordHash       NVARCHAR(255) NOT NULL,
        IssuedTempPassword NVARCHAR(255) NULL,
        MustChangePassword BIT NOT NULL CONSTRAINT DF_Users_MustChangePassword DEFAULT 1,
        FailedAttempts     INT NOT NULL CONSTRAINT DF_Users_FailedAttempts DEFAULT 0,
        LockoutUntil       DATETIME2(0) NULL,
        IsActive           BIT NOT NULL CONSTRAINT DF_Users_IsActive DEFAULT 1,
        TwoFactorEnabled   BIT NOT NULL CONSTRAINT DF_Users_TwoFactorEnabled DEFAULT 0,
        SecurityStamp      UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_Users_SecurityStamp DEFAULT NEWID(),
        LinkedEntityType   VARCHAR(20) NULL,
        LinkedEntityId     INT NULL,
        LastLoginOn        DATETIME2(0) NULL,
        createdBy          NVARCHAR(100) NOT NULL CONSTRAINT DF_Users_createdBy DEFAULT N'anb',
        createdAt          DATETIME2(0) NOT NULL CONSTRAINT DF_Users_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy          NVARCHAR(100) NULL,
        updatedAt          DATETIME2(0) NULL,
        active             BIT NOT NULL CONSTRAINT DF_Users_active DEFAULT 1,
        isDeleted          BIT NOT NULL CONSTRAINT DF_Users_isDeleted DEFAULT 0,
        logs               NVARCHAR(MAX) NULL,
        correlationId      UNIQUEIDENTIFIER NULL,
        rowVersion         ROWVERSION NOT NULL,
        CONSTRAINT PK_Users PRIMARY KEY CLUSTERED (UserId),
        CONSTRAINT FK_Users_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_Users_LinkedEntityType CHECK (LinkedEntityType IS NULL OR LinkedEntityType IN ('Student','Employee','Guardian'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Users_UserName' AND object_id = OBJECT_ID(N'CMS.Users'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Users_UserName ON CMS.Users(TenantId, UserName) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Users_Email' AND object_id = OBJECT_ID(N'CMS.Users'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Users_Email ON CMS.Users(TenantId, Email) WHERE Email IS NOT NULL AND isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Roles
      Purpose     : Defines the 11 RBAC security roles (SA, MG, RG, HOD, etc.).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - RoleId        | INT IDENTITY(1,1) PK  | Surrogate primary key
      - RoleCode      | VARCHAR(10) NOT NULL  | Short canonical role code
      - RoleName      | NVARCHAR(50) NOT NULL | Display name of role
      - Description   | NVARCHAR(250) NULL    | Role responsibilities summary
      - createdBy     | NVARCHAR(100) NOT NULL| Username who created row
      - createdAt     | DATETIME2(0) NOT NULL | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL    | Username who last updated
      - updatedAt     | DATETIME2(0) NULL     | UTC last update timestamp
      - active        | BIT NOT NULL          | Record active status (1/0)
      - isDeleted     | BIT NOT NULL          | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL    | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL   | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Roles', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Roles (
        RoleId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Roles_TenantId DEFAULT 1,
        RoleCode      VARCHAR(10) NOT NULL,
        RoleName      NVARCHAR(50) NOT NULL,
        Description   NVARCHAR(250) NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Roles_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Roles_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Roles_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Roles_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Roles PRIMARY KEY CLUSTERED (RoleId),
        CONSTRAINT FK_Roles_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),

    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Roles_RoleCode' AND object_id = OBJECT_ID(N'CMS.Roles'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Roles_RoleCode ON CMS.Roles(TenantId, RoleCode) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Roles_RoleName' AND object_id = OBJECT_ID(N'CMS.Roles'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Roles_RoleName ON CMS.Roles(TenantId, RoleName) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Permissions
      Purpose     : Stores granular RBAC permission codes grouped by module.
   2. Fields      :
      - PermissionId  | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Code          | NVARCHAR(100) NOT NULL | Canonical permission key
      - Module        | NVARCHAR(50) NOT NULL  | Owning CMS module name
      - Description   | NVARCHAR(250) NULL     | Permission purpose
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation
   ============================================================================ */
IF OBJECT_ID(N'CMS.Permissions', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Permissions (
        PermissionId  INT IDENTITY(1,1) NOT NULL,
        Code          NVARCHAR(100) NOT NULL,
        Module        NVARCHAR(50) NOT NULL,
        Description   NVARCHAR(250) NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Permissions_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Permissions_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Permissions_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Permissions_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Permissions PRIMARY KEY CLUSTERED (PermissionId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Permissions_Code' AND object_id = OBJECT_ID(N'CMS.Permissions'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Permissions_Code ON CMS.Permissions(Code) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.UserRoles
      Purpose     : Many-to-many assignment between Users and Roles.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - UserId        | INT NOT NULL PK/FK    | References CMS.Users(UserId)
      - RoleId        | INT NOT NULL PK/FK    | References CMS.Roles(RoleId)
      - createdBy     | NVARCHAR(100) NOT NULL| Username who created row
      - createdAt     | DATETIME2(0) NOT NULL | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL    | Username who last updated
      - updatedAt     | DATETIME2(0) NULL     | UTC last update timestamp
      - active        | BIT NOT NULL          | Record active status (1/0)
      - isDeleted     | BIT NOT NULL          | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL    | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL   | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.UserRoles', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.UserRoles (
        UserId        INT NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_UserRoles_TenantId DEFAULT 1,
        RoleId        INT NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_UserRoles_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_UserRoles_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_UserRoles_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_UserRoles_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_UserRoles PRIMARY KEY CLUSTERED (UserId, RoleId),
        CONSTRAINT FK_UserRoles_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_UserRoles_Users_UserId FOREIGN KEY (UserId) REFERENCES CMS.Users(UserId),
        CONSTRAINT FK_UserRoles_Roles_RoleId FOREIGN KEY (RoleId) REFERENCES CMS.Roles(RoleId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_UserRoles_RoleId' AND object_id = OBJECT_ID(N'CMS.UserRoles'))
    CREATE NONCLUSTERED INDEX IX_UserRoles_RoleId ON CMS.UserRoles(RoleId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.RolePermissions
      Purpose     : Many-to-many mapping of Permissions granted to each Role.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - RoleId        | INT NOT NULL PK/FK    | References CMS.Roles(RoleId)
      - PermissionId  | INT NOT NULL PK/FK    | References CMS.Permissions(PermissionId)
      - createdBy     | NVARCHAR(100) NOT NULL| Username who created row
      - createdAt     | DATETIME2(0) NOT NULL | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL    | Username who last updated
      - updatedAt     | DATETIME2(0) NULL     | UTC last update timestamp
      - active        | BIT NOT NULL          | Record active status (1/0)
      - isDeleted     | BIT NOT NULL          | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL    | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL   | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.RolePermissions', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.RolePermissions (
        RoleId        INT NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_RolePermissions_TenantId DEFAULT 1,
        PermissionId  INT NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_RolePermissions_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_RolePermissions_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_RolePermissions_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_RolePermissions_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_RolePermissions PRIMARY KEY CLUSTERED (RoleId, PermissionId),
        CONSTRAINT FK_RolePermissions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_RolePermissions_Roles_RoleId FOREIGN KEY (RoleId) REFERENCES CMS.Roles(RoleId),
        CONSTRAINT FK_RolePermissions_Permissions_PermissionId FOREIGN KEY (PermissionId) REFERENCES CMS.Permissions(PermissionId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_RolePermissions_PermissionId' AND object_id = OBJECT_ID(N'CMS.RolePermissions'))
    CREATE NONCLUSTERED INDEX IX_RolePermissions_PermissionId ON CMS.RolePermissions(PermissionId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.RefreshTokens
      Purpose     : Stores rotating JWT refresh tokens with token-family reuse
                    detection and revocation tracking.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - RefreshTokenId      | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - UserId              | INT NOT NULL FK         | References CMS.Users
      - TokenFamilyId       | UNIQUEIDENTIFIER NOT NULL | Refresh chain ID
      - TokenHash           | NVARCHAR(128) NOT NULL  | SHA-256 hash of token
      - ExpiresOn           | DATETIME2(0) NOT NULL   | Token expiry timestamp
      - RevokedOn           | DATETIME2(0) NULL       | UTC revocation timestamp
      - RevokedReason       | VARCHAR(30) NULL        | Reason code for revoke
      - ReplacedByTokenHash | NVARCHAR(128) NULL      | Next token hash in chain
      - CreatedByIp         | NVARCHAR(45) NULL       | Client IPv4/IPv6 address
      - createdBy           | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt           | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy           | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt           | DATETIME2(0) NULL       | UTC last update timestamp
      - active              | BIT NOT NULL            | Record active status (1/0)
      - isDeleted           | BIT NOT NULL            | Soft delete flag (1/0)
      - logs                | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId       | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion          | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.RefreshTokens', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.RefreshTokens (
        RefreshTokenId      BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_RefreshTokens_TenantId DEFAULT 1,
        UserId              INT NOT NULL,
        TokenFamilyId       UNIQUEIDENTIFIER NOT NULL,
        TokenHash           NVARCHAR(128) NOT NULL,
        ExpiresOn           DATETIME2(0) NOT NULL,
        RevokedOn           DATETIME2(0) NULL,
        RevokedReason       VARCHAR(30) NULL,
        ReplacedByTokenHash NVARCHAR(128) NULL,
        CreatedByIp         NVARCHAR(45) NULL,
        createdBy           NVARCHAR(100) NOT NULL CONSTRAINT DF_RefreshTokens_createdBy DEFAULT N'anb',
        createdAt           DATETIME2(0) NOT NULL CONSTRAINT DF_RefreshTokens_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy           NVARCHAR(100) NULL,
        updatedAt           DATETIME2(0) NULL,
        active              BIT NOT NULL CONSTRAINT DF_RefreshTokens_active DEFAULT 1,
        isDeleted           BIT NOT NULL CONSTRAINT DF_RefreshTokens_isDeleted DEFAULT 0,
        logs                NVARCHAR(MAX) NULL,
        correlationId       UNIQUEIDENTIFIER NULL,
        rowVersion          ROWVERSION NOT NULL,
        CONSTRAINT PK_RefreshTokens PRIMARY KEY CLUSTERED (RefreshTokenId),
        CONSTRAINT FK_RefreshTokens_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_RefreshTokens_Users_UserId FOREIGN KEY (UserId) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_RefreshTokens_RevokedReason CHECK (RevokedReason IS NULL OR RevokedReason IN ('Rotated','Logout','LogoutAll','ReuseDetected','UserDeactivated','PasswordChanged','AdminRevoked'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_RefreshTokens_TokenHash' AND object_id = OBJECT_ID(N'CMS.RefreshTokens'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_RefreshTokens_TokenHash ON CMS.RefreshTokens(TenantId, TokenHash);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_RefreshTokens_TokenFamilyId' AND object_id = OBJECT_ID(N'CMS.RefreshTokens'))
    CREATE NONCLUSTERED INDEX IX_RefreshTokens_TokenFamilyId ON CMS.RefreshTokens(TokenFamilyId) INCLUDE (RevokedOn);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_RefreshTokens_UserId' AND object_id = OBJECT_ID(N'CMS.RefreshTokens'))
    CREATE NONCLUSTERED INDEX IX_RefreshTokens_UserId ON CMS.RefreshTokens(UserId);
GO

/* ============================================================================
   1. Table Name  : CMS.LoginAudit
      Purpose     : Append-only authentication audit log recording every login
                    attempt, lockout, and 2FA failure.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - LoginAuditId  | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - UserId        | INT NULL FK             | Matched UserId if found
      - UserNameTried | NVARCHAR(200) NOT NULL  | Submitted username/email
      - Success       | BIT NOT NULL            | Auth outcome (1=OK,0=Fail)
      - FailureReason | VARCHAR(50) NULL        | Failure reason code
      - IpAddress     | NVARCHAR(45) NULL       | Client IPv4/IPv6 address
      - UserAgent     | NVARCHAR(500) NULL      | Browser/client user-agent
      - AttemptedOn   | DATETIME2(0) NOT NULL   | UTC login attempt time
      - createdBy     | NVARCHAR(100) NOT NULL  | Username/system inserting row
      - createdAt     | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL      | Reserved (append-only table)
      - updatedAt     | DATETIME2(0) NULL       | Reserved (append-only table)
      - active        | BIT NOT NULL            | Record active status (1/0)
      - isDeleted     | BIT NOT NULL            | Reserved (never soft-deleted)
      - logs          | NVARCHAR(MAX) NULL      | Additional audit notes
      - correlationId | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL     | Concurrency stamp
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.LoginAudit', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.LoginAudit (
        LoginAuditId  BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_LoginAudit_TenantId DEFAULT 1,
        UserId        INT NULL,
        UserNameTried NVARCHAR(200) NOT NULL,
        Success       BIT NOT NULL,
        FailureReason VARCHAR(50) NULL,
        IpAddress     NVARCHAR(45) NULL,
        UserAgent     NVARCHAR(500) NULL,
        AttemptedOn   DATETIME2(0) NOT NULL CONSTRAINT DF_LoginAudit_AttemptedOn DEFAULT SYSUTCDATETIME(),
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_LoginAudit_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_LoginAudit_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_LoginAudit_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_LoginAudit_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_LoginAudit PRIMARY KEY CLUSTERED (LoginAuditId),
        CONSTRAINT FK_LoginAudit_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_LoginAudit_Users_UserId FOREIGN KEY (UserId) REFERENCES CMS.Users(UserId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_LoginAudit_User_Time' AND object_id = OBJECT_ID(N'CMS.LoginAudit'))
    CREATE NONCLUSTERED INDEX IX_LoginAudit_User_Time ON CMS.LoginAudit(UserId, AttemptedOn DESC);
GO

/* ============================================================================
   1. Table Name  : CMS.PasswordResetTokens
      Purpose     : Stores single-use password reset token hashes with expiry.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - TokenId       | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - UserId        | INT NOT NULL FK         | References CMS.Users
      - TokenHash     | NVARCHAR(128) NOT NULL  | SHA-256 hash of reset token
      - ExpiresOn     | DATETIME2(0) NOT NULL   | UTC expiry timestamp
      - UsedOn        | DATETIME2(0) NULL       | UTC consumption timestamp
      - createdBy     | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt     | DATETIME2(0) NULL       | UTC last update timestamp
      - active        | BIT NOT NULL            | Record active status (1/0)
      - isDeleted     | BIT NOT NULL            | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.PasswordResetTokens', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.PasswordResetTokens (
        TokenId       BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_PasswordResetTokens_TenantId DEFAULT 1,
        UserId        INT NOT NULL,
        TokenHash     NVARCHAR(128) NOT NULL,
        ExpiresOn     DATETIME2(0) NOT NULL,
        UsedOn        DATETIME2(0) NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_PasswordResetTokens_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_PasswordResetTokens_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_PasswordResetTokens_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_PasswordResetTokens_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_PasswordResetTokens PRIMARY KEY CLUSTERED (TokenId),
        CONSTRAINT FK_PasswordResetTokens_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_PasswordResetTokens_Users_UserId FOREIGN KEY (UserId) REFERENCES CMS.Users(UserId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_PasswordResetTokens_Hash' AND object_id = OBJECT_ID(N'CMS.PasswordResetTokens'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_PasswordResetTokens_Hash ON CMS.PasswordResetTokens(TenantId, TokenHash) WHERE UsedOn IS NULL AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_PasswordResetTokens_UserId' AND object_id = OBJECT_ID(N'CMS.PasswordResetTokens'))
    CREATE NONCLUSTERED INDEX IX_PasswordResetTokens_UserId ON CMS.PasswordResetTokens(UserId);
GO

/* ============================================================================
   1. Table Name  : CMS.UserOtps
      Purpose     : Stores hashed 6-digit OTP challenges for 2FA login and
                    password reset with retry/expiry enforcement (FR-AUTH-07).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - OtpId              | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - UserId             | INT NOT NULL FK         | References CMS.Users
      - Purpose            | VARCHAR(20) NOT NULL    | TwoFactor / PasswordReset
      - Channel            | VARCHAR(10) NOT NULL    | Email / Sms
      - OtpHash            | NVARCHAR(128) NOT NULL  | Salted hash of 6-digit OTP
      - ChallengeTokenHash | NVARCHAR(128) NOT NULL  | Hash of opaque challenge ID
      - Attempts           | TINYINT NOT NULL        | Verification tries count
      - MaxAttempts        | TINYINT NOT NULL        | Max allowed tries (default 5)
      - ResendCount        | TINYINT NOT NULL        | OTP resend counter
      - ExpiresOn          | DATETIME2(0) NOT NULL   | UTC challenge expiry
      - VerifiedOn         | DATETIME2(0) NULL       | UTC verification timestamp
      - CreatedByIp        | NVARCHAR(45) NULL       | Requesting client IP
      - createdBy          | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt          | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy          | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt          | DATETIME2(0) NULL       | UTC last update timestamp
      - active             | BIT NOT NULL            | Record active status (1/0)
      - isDeleted          | BIT NOT NULL            | Soft delete flag (1/0)
      - logs               | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId      | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion         | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.UserOtps', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.UserOtps (
        OtpId              BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_UserOtps_TenantId DEFAULT 1,
        UserId             INT NOT NULL,
        Purpose            VARCHAR(20) NOT NULL,
        Channel            VARCHAR(10) NOT NULL,
        OtpHash            NVARCHAR(128) NOT NULL,
        ChallengeTokenHash NVARCHAR(128) NOT NULL,
        Attempts           TINYINT NOT NULL CONSTRAINT DF_UserOtps_Attempts DEFAULT 0,
        MaxAttempts        TINYINT NOT NULL CONSTRAINT DF_UserOtps_MaxAttempts DEFAULT 5,
        ResendCount        TINYINT NOT NULL CONSTRAINT DF_UserOtps_ResendCount DEFAULT 0,
        ExpiresOn          DATETIME2(0) NOT NULL,
        VerifiedOn         DATETIME2(0) NULL,
        CreatedByIp        NVARCHAR(45) NULL,
        createdBy          NVARCHAR(100) NOT NULL CONSTRAINT DF_UserOtps_createdBy DEFAULT N'anb',
        createdAt          DATETIME2(0) NOT NULL CONSTRAINT DF_UserOtps_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy          NVARCHAR(100) NULL,
        updatedAt          DATETIME2(0) NULL,
        active             BIT NOT NULL CONSTRAINT DF_UserOtps_active DEFAULT 1,
        isDeleted          BIT NOT NULL CONSTRAINT DF_UserOtps_isDeleted DEFAULT 0,
        logs               NVARCHAR(MAX) NULL,
        correlationId      UNIQUEIDENTIFIER NULL,
        rowVersion         ROWVERSION NOT NULL,
        CONSTRAINT PK_UserOtps PRIMARY KEY CLUSTERED (OtpId),
        CONSTRAINT FK_UserOtps_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_UserOtps_Users_UserId FOREIGN KEY (UserId) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_UserOtps_Purpose CHECK (Purpose IN ('TwoFactor','PasswordReset')),
        CONSTRAINT CK_UserOtps_Channel CHECK (Channel IN ('Email','Sms'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_UserOtps_ChallengeTokenHash' AND object_id = OBJECT_ID(N'CMS.UserOtps'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_UserOtps_ChallengeTokenHash ON CMS.UserOtps(TenantId, ChallengeTokenHash) WHERE VerifiedOn IS NULL AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_UserOtps_User_Active' AND object_id = OBJECT_ID(N'CMS.UserOtps'))
    CREATE NONCLUSTERED INDEX IX_UserOtps_User_Active ON CMS.UserOtps(UserId, Purpose, ExpiresOn DESC) WHERE VerifiedOn IS NULL AND isDeleted = 0;
GO

/* ============================================================================
   2. MASTER DATA DOMAIN (11 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.AcademicYears
      Purpose     : Defines institution academic years and enforces a single
                    active academic year at any time.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - AcademicYearId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Name           | NVARCHAR(20) NOT NULL  | Label e.g. '2026-27'
      - StartDate      | DATE NOT NULL          | Academic year start date
      - EndDate        | DATE NOT NULL          | Academic year end date
      - IsActive       | BIT NOT NULL           | Current active year flag
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.AcademicYears', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.AcademicYears (
        AcademicYearId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_AcademicYears_TenantId DEFAULT 1,
        Name           NVARCHAR(20) NOT NULL,
        StartDate      DATE NOT NULL,
        EndDate        DATE NOT NULL,
        IsActive       BIT NOT NULL CONSTRAINT DF_AcademicYears_IsActive DEFAULT 0,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_AcademicYears_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_AcademicYears_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_AcademicYears_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_AcademicYears_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_AcademicYears PRIMARY KEY CLUSTERED (AcademicYearId),
        CONSTRAINT FK_AcademicYears_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_AcademicYears_Dates CHECK (EndDate > StartDate)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_AcademicYears_Name' AND object_id = OBJECT_ID(N'CMS.AcademicYears'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_AcademicYears_Name ON CMS.AcademicYears(TenantId, Name) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_AcademicYears_SingleActive' AND object_id = OBJECT_ID(N'CMS.AcademicYears'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_AcademicYears_SingleActive ON CMS.AcademicYears(TenantId, IsActive) WHERE IsActive = 1 AND isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.GradeSchemes
      Purpose     : Stores configurable grading regulations (e.g., CBCS 10-pt)
                    linked to programs.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - GradeSchemeId               | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Code                        | NVARCHAR(30) NOT NULL  | Unique regulation code
      - Name                        | NVARCHAR(100) NOT NULL | Display name
      - Regulation                  | NVARCHAR(100) NOT NULL | University regulation
      - PassMarksPercent            | DECIMAL(5,2) NOT NULL  | Overall pass %
      - MinSubjectInternalPercent   | DECIMAL(5,2) NULL      | Min internal marks %
      - MinSubjectExternalPercent   | DECIMAL(5,2) NULL      | Min external marks %
      - IsDefault                   | BIT NOT NULL           | Default scheme flag
      - EffectiveFromAcademicYearId | INT NULL FK            | Starting academic year
      - createdBy                   | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt                   | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy                   | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt                   | DATETIME2(0) NULL      | UTC last update timestamp
      - active                      | BIT NOT NULL           | Record active status (1/0)
      - isDeleted                   | BIT NOT NULL           | Soft delete flag (1/0)
      - logs                        | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId               | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion                  | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.GradeSchemes', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.GradeSchemes (
        GradeSchemeId               INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_GradeSchemes_TenantId DEFAULT 1,
        Code                        NVARCHAR(30) NOT NULL,
        Name                        NVARCHAR(100) NOT NULL,
        Regulation                  NVARCHAR(100) NOT NULL,
        PassMarksPercent            DECIMAL(5,2) NOT NULL,
        MinSubjectInternalPercent   DECIMAL(5,2) NULL,
        MinSubjectExternalPercent   DECIMAL(5,2) NULL,
        IsDefault                   BIT NOT NULL CONSTRAINT DF_GradeSchemes_IsDefault DEFAULT 0,
        EffectiveFromAcademicYearId INT NULL,
        createdBy                   NVARCHAR(100) NOT NULL CONSTRAINT DF_GradeSchemes_createdBy DEFAULT N'anb',
        createdAt                   DATETIME2(0) NOT NULL CONSTRAINT DF_GradeSchemes_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy                   NVARCHAR(100) NULL,
        updatedAt                   DATETIME2(0) NULL,
        active                      BIT NOT NULL CONSTRAINT DF_GradeSchemes_active DEFAULT 1,
        isDeleted                   BIT NOT NULL CONSTRAINT DF_GradeSchemes_isDeleted DEFAULT 0,
        logs                        NVARCHAR(MAX) NULL,
        correlationId               UNIQUEIDENTIFIER NULL,
        rowVersion                  ROWVERSION NOT NULL,
        CONSTRAINT PK_GradeSchemes PRIMARY KEY CLUSTERED (GradeSchemeId),
        CONSTRAINT FK_GradeSchemes_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_GradeSchemes_AcademicYears_EffectiveYear FOREIGN KEY (EffectiveFromAcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_GradeSchemes_Code' AND object_id = OBJECT_ID(N'CMS.GradeSchemes'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_GradeSchemes_Code ON CMS.GradeSchemes(TenantId, Code) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.GradeSchemeDetails
      Purpose     : Stores grade band percentage thresholds and grade points
                    for each GradeScheme.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - GradeSchemeDetailId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - GradeSchemeId       | INT NOT NULL FK        | References CMS.GradeSchemes
      - Grade               | NVARCHAR(4) NOT NULL   | Letter grade (O, A+, etc.)
      - MinPercent          | DECIMAL(5,2) NOT NULL  | Lower % bound inclusive
      - MaxPercent          | DECIMAL(5,2) NOT NULL  | Upper % bound inclusive
      - GradePoint          | DECIMAL(4,2) NOT NULL  | Numeric grade points
      - IsPassGrade         | BIT NOT NULL           | Whether grade counts as pass
      - Description         | NVARCHAR(50) NOT NULL  | Qualitative label
      - createdBy           | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt           | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy           | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt           | DATETIME2(0) NULL      | UTC last update timestamp
      - active              | BIT NOT NULL           | Record active status (1/0)
      - isDeleted           | BIT NOT NULL           | Soft delete flag (1/0)
      - logs                | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId       | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion          | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.GradeSchemeDetails', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.GradeSchemeDetails (
        GradeSchemeDetailId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_GradeSchemeDetails_TenantId DEFAULT 1,
        GradeSchemeId       INT NOT NULL,
        Grade               NVARCHAR(4) NOT NULL,
        MinPercent          DECIMAL(5,2) NOT NULL,
        MaxPercent          DECIMAL(5,2) NOT NULL,
        GradePoint          DECIMAL(4,2) NOT NULL,
        IsPassGrade         BIT NOT NULL CONSTRAINT DF_GradeSchemeDetails_IsPassGrade DEFAULT 1,
        Description         NVARCHAR(50) NOT NULL,
        createdBy           NVARCHAR(100) NOT NULL CONSTRAINT DF_GradeSchemeDetails_createdBy DEFAULT N'anb',
        createdAt           DATETIME2(0) NOT NULL CONSTRAINT DF_GradeSchemeDetails_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy           NVARCHAR(100) NULL,
        updatedAt           DATETIME2(0) NULL,
        active              BIT NOT NULL CONSTRAINT DF_GradeSchemeDetails_active DEFAULT 1,
        isDeleted           BIT NOT NULL CONSTRAINT DF_GradeSchemeDetails_isDeleted DEFAULT 0,
        logs                NVARCHAR(MAX) NULL,
        correlationId       UNIQUEIDENTIFIER NULL,
        rowVersion          ROWVERSION NOT NULL,
        CONSTRAINT PK_GradeSchemeDetails PRIMARY KEY CLUSTERED (GradeSchemeDetailId),
        CONSTRAINT FK_GradeSchemeDetails_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_GradeSchemeDetails_GradeSchemes_GradeSchemeId FOREIGN KEY (GradeSchemeId) REFERENCES CMS.GradeSchemes(GradeSchemeId),
        CONSTRAINT CK_GradeSchemeDetails_Range CHECK (MaxPercent >= MinPercent)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_GradeSchemeDetails_Scheme' AND object_id = OBJECT_ID(N'CMS.GradeSchemeDetails'))
    CREATE NONCLUSTERED INDEX IX_GradeSchemeDetails_Scheme ON CMS.GradeSchemeDetails(GradeSchemeId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Semesters
      Purpose     : Stores semester term definitions and date ranges per
                    AcademicYear.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - SemesterId     | INT IDENTITY(1,1) PK   | Surrogate primary key
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - SemesterNo     | TINYINT NOT NULL       | Numeric semester index
      - Name           | NVARCHAR(30) NOT NULL  | Display label e.g. 'Odd Sem'
      - StartDate      | DATE NOT NULL          | Term start date
      - EndDate        | DATE NOT NULL          | Term end date
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Semesters', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Semesters (
        SemesterId     INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Semesters_TenantId DEFAULT 1,
        AcademicYearId INT NOT NULL,
        SemesterNo     TINYINT NOT NULL,
        Name           NVARCHAR(30) NOT NULL,
        StartDate      DATE NOT NULL,
        EndDate        DATE NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_Semesters_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_Semesters_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_Semesters_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_Semesters_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_Semesters PRIMARY KEY CLUSTERED (SemesterId),
        CONSTRAINT FK_Semesters_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Semesters_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT CK_Semesters_Dates CHECK (EndDate > StartDate)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Semesters_Year_No' AND object_id = OBJECT_ID(N'CMS.Semesters'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Semesters_Year_No ON CMS.Semesters(TenantId, AcademicYearId, SemesterNo) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Departments
      Purpose     : Stores academic and administrative departments and their
                    assigned Head of Department (HOD).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - DepartmentId  | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Code          | NVARCHAR(20) NOT NULL  | Short department code (CSE)
      - Name          | NVARCHAR(120) NOT NULL | Full department name
      - HodEmployeeId | INT NULL FK            | Head employee (FK added later)
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Departments', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Departments (
        DepartmentId  INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Departments_TenantId DEFAULT 1,
        Code          NVARCHAR(20) NOT NULL,
        Name          NVARCHAR(120) NOT NULL,
        HodEmployeeId INT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Departments_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Departments_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Departments_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Departments_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Departments PRIMARY KEY CLUSTERED (DepartmentId),
        CONSTRAINT FK_Departments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),

    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Departments_Code' AND object_id = OBJECT_ID(N'CMS.Departments'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Departments_Code ON CMS.Departments(TenantId, Code) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Programs
      Purpose     : Stores degree programs offered by departments (e.g. BTECH-CSE)
                    along with duration and grading regulation.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ProgramId         | INT IDENTITY(1,1) PK   | Surrogate primary key
      - DepartmentId      | INT NOT NULL FK        | References CMS.Departments
      - Code              | NVARCHAR(20) NOT NULL  | Unique program code
      - Name              | NVARCHAR(150) NOT NULL | Program display title
      - Level             | CHAR(2) NOT NULL       | UG or PG
      - DurationSemesters | TINYINT NOT NULL       | Total semesters (1..12)
      - GradeSchemeId     | INT NOT NULL FK        | References CMS.GradeSchemes
      - createdBy         | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt         | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy         | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt         | DATETIME2(0) NULL      | UTC last update timestamp
      - active            | BIT NOT NULL           | Record active status (1/0)
      - isDeleted         | BIT NOT NULL           | Soft delete flag (1/0)
      - logs              | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId     | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion        | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Programs', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Programs (
        ProgramId         INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Programs_TenantId DEFAULT 1,
        DepartmentId      INT NOT NULL,
        Code              NVARCHAR(20) NOT NULL,
        Name              NVARCHAR(150) NOT NULL,
        Level             CHAR(2) NOT NULL,
        DurationSemesters TINYINT NOT NULL,
        GradeSchemeId     INT NOT NULL,
        createdBy         NVARCHAR(100) NOT NULL CONSTRAINT DF_Programs_createdBy DEFAULT N'anb',
        createdAt         DATETIME2(0) NOT NULL CONSTRAINT DF_Programs_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy         NVARCHAR(100) NULL,
        updatedAt         DATETIME2(0) NULL,
        active            BIT NOT NULL CONSTRAINT DF_Programs_active DEFAULT 1,
        isDeleted         BIT NOT NULL CONSTRAINT DF_Programs_isDeleted DEFAULT 0,
        logs              NVARCHAR(MAX) NULL,
        correlationId     UNIQUEIDENTIFIER NULL,
        rowVersion        ROWVERSION NOT NULL,
        CONSTRAINT PK_Programs PRIMARY KEY CLUSTERED (ProgramId),
        CONSTRAINT FK_Programs_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Programs_Departments_DepartmentId FOREIGN KEY (DepartmentId) REFERENCES CMS.Departments(DepartmentId),
        CONSTRAINT FK_Programs_GradeSchemes_GradeSchemeId FOREIGN KEY (GradeSchemeId) REFERENCES CMS.GradeSchemes(GradeSchemeId),
        CONSTRAINT CK_Programs_Level CHECK (Level IN ('UG','PG')),
        CONSTRAINT CK_Programs_Duration CHECK (DurationSemesters BETWEEN 1 AND 12)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Programs_Code' AND object_id = OBJECT_ID(N'CMS.Programs'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Programs_Code ON CMS.Programs(TenantId, Code) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Programs_DepartmentId' AND object_id = OBJECT_ID(N'CMS.Programs'))
    CREATE NONCLUSTERED INDEX IX_Programs_DepartmentId ON CMS.Programs(DepartmentId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Courses
      Purpose     : Stores subject/course catalog per program and semester with
                    credits, internal/external max marks, and pass threshold.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - CourseId         | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ProgramId        | INT NOT NULL FK        | References CMS.Programs
      - SemesterNo       | TINYINT NOT NULL       | Target semester number
      - Code             | NVARCHAR(20) NOT NULL  | Unique course code
      - Name             | NVARCHAR(150) NOT NULL | Course title
      - Credits          | DECIMAL(4,1) NOT NULL  | Academic credit weight
      - CourseType       | VARCHAR(15) NOT NULL   | Theory/Lab/Practical/Project/Elective
      - MaxInternalMarks | DECIMAL(6,2) NOT NULL  | Max internal assessment marks
      - MaxExternalMarks | DECIMAL(6,2) NOT NULL  | Max end-semester exam marks
      - PassMarksPercent | DECIMAL(5,2) NOT NULL  | Course passing percentage
      - IsElective       | BIT NOT NULL           | Elective indicator
      - createdBy        | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt        | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy        | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt        | DATETIME2(0) NULL      | UTC last update timestamp
      - active           | BIT NOT NULL           | Record active status (1/0)
      - isDeleted        | BIT NOT NULL           | Soft delete flag (1/0)
      - logs             | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId    | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion       | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Courses', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Courses (
        CourseId         INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Courses_TenantId DEFAULT 1,
        ProgramId        INT NOT NULL,
        SemesterNo       TINYINT NOT NULL,
        Code             NVARCHAR(20) NOT NULL,
        Name             NVARCHAR(150) NOT NULL,
        Credits          DECIMAL(4,1) NOT NULL,
        CourseType       VARCHAR(15) NOT NULL,
        MaxInternalMarks DECIMAL(6,2) NOT NULL CONSTRAINT DF_Courses_MaxInternalMarks DEFAULT 0,
        MaxExternalMarks DECIMAL(6,2) NOT NULL CONSTRAINT DF_Courses_MaxExternalMarks DEFAULT 0,
        PassMarksPercent DECIMAL(5,2) NOT NULL CONSTRAINT DF_Courses_PassMarksPercent DEFAULT 40.00,
        IsElective       BIT NOT NULL CONSTRAINT DF_Courses_IsElective DEFAULT 0,
        createdBy        NVARCHAR(100) NOT NULL CONSTRAINT DF_Courses_createdBy DEFAULT N'anb',
        createdAt        DATETIME2(0) NOT NULL CONSTRAINT DF_Courses_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy        NVARCHAR(100) NULL,
        updatedAt        DATETIME2(0) NULL,
        active           BIT NOT NULL CONSTRAINT DF_Courses_active DEFAULT 1,
        isDeleted        BIT NOT NULL CONSTRAINT DF_Courses_isDeleted DEFAULT 0,
        logs             NVARCHAR(MAX) NULL,
        correlationId    UNIQUEIDENTIFIER NULL,
        rowVersion       ROWVERSION NOT NULL,
        CONSTRAINT PK_Courses PRIMARY KEY CLUSTERED (CourseId),
        CONSTRAINT FK_Courses_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Courses_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId),
        CONSTRAINT CK_Courses_Credits CHECK (Credits >= 0),
        CONSTRAINT CK_Courses_CourseType CHECK (CourseType IN ('Theory','Lab','Practical','Project','Elective'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Courses_Code' AND object_id = OBJECT_ID(N'CMS.Courses'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Courses_Code ON CMS.Courses(TenantId, Code) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Courses_Program_Sem' AND object_id = OBJECT_ID(N'CMS.Courses'))
    CREATE NONCLUSTERED INDEX IX_Courses_Program_Sem ON CMS.Courses(ProgramId, SemesterNo) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Sections
      Purpose     : Defines class sections per program, academic year, and
                    semester with seat capacity.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - SectionId      | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ProgramId      | INT NOT NULL FK        | References CMS.Programs
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - SemesterNo     | TINYINT NOT NULL       | Semester number
      - Name           | NVARCHAR(20) NOT NULL  | Section label (A, B, etc.)
      - Capacity       | INT NOT NULL           | Max student seat capacity
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Sections', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Sections (
        SectionId      INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Sections_TenantId DEFAULT 1,
        ProgramId      INT NOT NULL,
        AcademicYearId INT NOT NULL,
        SemesterNo     TINYINT NOT NULL,
        Name           NVARCHAR(20) NOT NULL,
        Capacity       INT NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_Sections_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_Sections_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_Sections_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_Sections_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_Sections PRIMARY KEY CLUSTERED (SectionId),
        CONSTRAINT FK_Sections_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Sections_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId),
        CONSTRAINT FK_Sections_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT CK_Sections_Capacity CHECK (Capacity > 0)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Sections_Composite' AND object_id = OBJECT_ID(N'CMS.Sections'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Sections_Composite ON CMS.Sections(TenantId, ProgramId, AcademicYearId, SemesterNo, Name) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Batches
      Purpose     : Represents admission cohort batches per program and intake
                    year (e.g., BTECH-CSE 2026-2030).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - BatchId       | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ProgramId     | INT NOT NULL FK        | References CMS.Programs
      - AdmissionYear | SMALLINT NOT NULL      | Intake year (e.g. 2026)
      - Name          | NVARCHAR(50) NOT NULL  | Batch display name
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Batches', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Batches (
        BatchId       INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Batches_TenantId DEFAULT 1,
        ProgramId     INT NOT NULL,
        AdmissionYear SMALLINT NOT NULL,
        Name          NVARCHAR(50) NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Batches_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Batches_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Batches_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Batches_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Batches PRIMARY KEY CLUSTERED (BatchId),
        CONSTRAINT FK_Batches_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Batches_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Batches_Composite' AND object_id = OBJECT_ID(N'CMS.Batches'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Batches_Composite ON CMS.Batches(TenantId, ProgramId, AdmissionYear, Name) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Holidays
      Purpose     : Stores institutional holiday calendar dates per academic year.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - HolidayId      | INT IDENTITY(1,1) PK   | Surrogate primary key
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - HolidayDate    | DATE NOT NULL          | Calendar holiday date
      - Title          | NVARCHAR(150) NOT NULL | Holiday occasion title
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Holidays', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Holidays (
        HolidayId      INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Holidays_TenantId DEFAULT 1,
        AcademicYearId INT NOT NULL,
        HolidayDate    DATE NOT NULL,
        Title          NVARCHAR(150) NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_Holidays_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_Holidays_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_Holidays_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_Holidays_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_Holidays PRIMARY KEY CLUSTERED (HolidayId),
        CONSTRAINT FK_Holidays_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Holidays_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Holidays_Year_Date' AND object_id = OBJECT_ID(N'CMS.Holidays'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Holidays_Year_Date ON CMS.Holidays(TenantId, AcademicYearId, HolidayDate) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.InstitutionProfile
      Purpose     : Stores college branding, contact metadata, and JSON system
                    configuration settings (single active institution row).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - InstitutionId   | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Name            | NVARCHAR(200) NOT NULL | Institution official name
      - Address         | NVARCHAR(500) NOT NULL | Campus postal address
      - LogoPath        | NVARCHAR(500) NULL     | Stored logo image path
      - Email           | NVARCHAR(200) NOT NULL | Official contact email
      - Phone           | NVARCHAR(30) NOT NULL  | Official contact phone
      - Website         | NVARCHAR(200) NULL     | Institution website URL
      - PrimaryColorHex | CHAR(7) NOT NULL       | UI branding hex color
      - Settings        | NVARCHAR(MAX) NOT NULL | JSON policy configuration
      - createdBy       | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt       | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy       | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt       | DATETIME2(0) NULL      | UTC last update timestamp
      - active          | BIT NOT NULL           | Record active status (1/0)
      - isDeleted       | BIT NOT NULL           | Soft delete flag (1/0)
      - logs            | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId   | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion      | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.InstitutionProfile', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.InstitutionProfile (
        InstitutionId   INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_InstitutionProfile_TenantId DEFAULT 1,
        Name            NVARCHAR(200) NOT NULL,
        Address         NVARCHAR(500) NOT NULL,
        LogoPath        NVARCHAR(500) NULL,
        Email           NVARCHAR(200) NOT NULL,
        Phone           NVARCHAR(30) NOT NULL,
        Website         NVARCHAR(200) NULL,
        PrimaryColorHex CHAR(7) NOT NULL CONSTRAINT DF_InstitutionProfile_Color DEFAULT '#1E3A5F',
        Settings        NVARCHAR(MAX) NOT NULL,
        createdBy       NVARCHAR(100) NOT NULL CONSTRAINT DF_InstitutionProfile_createdBy DEFAULT N'anb',
        createdAt       DATETIME2(0) NOT NULL CONSTRAINT DF_InstitutionProfile_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy       NVARCHAR(100) NULL,
        updatedAt       DATETIME2(0) NULL,
        active          BIT NOT NULL CONSTRAINT DF_InstitutionProfile_active DEFAULT 1,
        isDeleted       BIT NOT NULL CONSTRAINT DF_InstitutionProfile_isDeleted DEFAULT 0,
        logs            NVARCHAR(MAX) NULL,
        correlationId   UNIQUEIDENTIFIER NULL,
        rowVersion      ROWVERSION NOT NULL,
        CONSTRAINT PK_InstitutionProfile PRIMARY KEY CLUSTERED (InstitutionId),
        CONSTRAINT FK_InstitutionProfile_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_InstitutionProfile_Settings CHECK (ISJSON(Settings) = 1)
    );
END
GO
IF COL_LENGTH(N'CMS.InstitutionProfile', N'TenantId') IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_InstitutionProfile_TenantId' AND object_id = OBJECT_ID(N'CMS.InstitutionProfile'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_InstitutionProfile_TenantId ON CMS.InstitutionProfile(TenantId) WHERE isDeleted = 0;
GO

/* ============================================================================
   3. FACULTY & STAFF DOMAIN (9 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.Employees
      Purpose     : Stores teaching faculty and non-teaching staff profiles.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - EmployeeId      | INT IDENTITY(1,1) PK   | Surrogate primary key
      - EmployeeCode    | NVARCHAR(30) NOT NULL  | Unique staff HR code
      - FirstName       | NVARCHAR(100) NOT NULL | First name
      - LastName        | NVARCHAR(100) NOT NULL | Last name
      - Email           | NVARCHAR(200) NOT NULL | Official email address
      - Mobile          | NVARCHAR(20) NOT NULL  | Contact mobile number
      - DOB             | DATE NOT NULL          | Date of birth
      - Gender          | VARCHAR(15) NOT NULL   | Gender
      - DepartmentId    | INT NOT NULL FK        | References CMS.Departments
      - Designation     | NVARCHAR(100) NOT NULL | Job title / rank
      - JoiningDate     | DATE NOT NULL          | Date of joining
      - ExperienceYears | DECIMAL(4,1) NOT NULL  | Prior experience in years
      - EmployeeType    | VARCHAR(15) NOT NULL   | Teaching / NonTeaching
      - Status          | VARCHAR(20) NOT NULL   | Employment status
      - createdBy       | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt       | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy       | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt       | DATETIME2(0) NULL      | UTC last update timestamp
      - active          | BIT NOT NULL           | Record active status (1/0)
      - isDeleted       | BIT NOT NULL           | Soft delete flag (1/0)
      - logs            | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId   | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion      | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Employees', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Employees (
        EmployeeId      INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Employees_TenantId DEFAULT 1,
        EmployeeCode    NVARCHAR(30) NOT NULL,
        FirstName       NVARCHAR(100) NOT NULL,
        LastName        NVARCHAR(100) NOT NULL,
        Email           NVARCHAR(200) NOT NULL,
        Mobile          NVARCHAR(20) NOT NULL,
        DOB             DATE NOT NULL,
        Gender          VARCHAR(15) NOT NULL,
        DepartmentId    INT NOT NULL,
        Designation     NVARCHAR(100) NOT NULL,
        JoiningDate     DATE NOT NULL,
        ExperienceYears DECIMAL(4,1) NOT NULL CONSTRAINT DF_Employees_ExperienceYears DEFAULT 0,
        EmployeeType    VARCHAR(15) NOT NULL,
        Status          VARCHAR(20) NOT NULL CONSTRAINT DF_Employees_Status DEFAULT 'Active',
        createdBy       NVARCHAR(100) NOT NULL CONSTRAINT DF_Employees_createdBy DEFAULT N'anb',
        createdAt       DATETIME2(0) NOT NULL CONSTRAINT DF_Employees_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy       NVARCHAR(100) NULL,
        updatedAt       DATETIME2(0) NULL,
        active          BIT NOT NULL CONSTRAINT DF_Employees_active DEFAULT 1,
        isDeleted       BIT NOT NULL CONSTRAINT DF_Employees_isDeleted DEFAULT 0,
        logs            NVARCHAR(MAX) NULL,
        correlationId   UNIQUEIDENTIFIER NULL,
        rowVersion      ROWVERSION NOT NULL,
        CONSTRAINT PK_Employees PRIMARY KEY CLUSTERED (EmployeeId),
        CONSTRAINT FK_Employees_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Employees_Departments_DepartmentId FOREIGN KEY (DepartmentId) REFERENCES CMS.Departments(DepartmentId),
        CONSTRAINT CK_Employees_EmployeeType CHECK (EmployeeType IN ('Teaching','NonTeaching'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Employees_Code' AND object_id = OBJECT_ID(N'CMS.Employees'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Employees_Code ON CMS.Employees(TenantId, EmployeeCode) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Employees_DepartmentId' AND object_id = OBJECT_ID(N'CMS.Employees'))
    CREATE NONCLUSTERED INDEX IX_Employees_DepartmentId ON CMS.Employees(DepartmentId) WHERE isDeleted = 0;
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_Departments_Employees_HodEmployeeId')
BEGIN
    ALTER TABLE CMS.Departments
    ADD CONSTRAINT FK_Departments_Employees_HodEmployeeId FOREIGN KEY (HodEmployeeId) REFERENCES CMS.Employees(EmployeeId);
END
GO

/* ============================================================================
   1. Table Name  : CMS.Qualifications
      Purpose     : Stores academic degrees and credentials for each Employee.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - QualificationId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - EmployeeId      | INT NOT NULL FK        | References CMS.Employees
      - Degree          | NVARCHAR(100) NOT NULL | Degree title (Ph.D., M.Tech)
      - University      | NVARCHAR(150) NOT NULL | Awarding university
      - Year            | SMALLINT NOT NULL      | Year of completion
      - createdBy       | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt       | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy       | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt       | DATETIME2(0) NULL      | UTC last update timestamp
      - active          | BIT NOT NULL           | Record active status (1/0)
      - isDeleted       | BIT NOT NULL           | Soft delete flag (1/0)
      - logs            | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId   | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion      | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Qualifications', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Qualifications (
        QualificationId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Qualifications_TenantId DEFAULT 1,
        EmployeeId      INT NOT NULL,
        Degree          NVARCHAR(100) NOT NULL,
        University      NVARCHAR(150) NOT NULL,
        [Year]          SMALLINT NOT NULL,
        createdBy       NVARCHAR(100) NOT NULL CONSTRAINT DF_Qualifications_createdBy DEFAULT N'anb',
        createdAt       DATETIME2(0) NOT NULL CONSTRAINT DF_Qualifications_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy       NVARCHAR(100) NULL,
        updatedAt       DATETIME2(0) NULL,
        active          BIT NOT NULL CONSTRAINT DF_Qualifications_active DEFAULT 1,
        isDeleted       BIT NOT NULL CONSTRAINT DF_Qualifications_isDeleted DEFAULT 0,
        logs            NVARCHAR(MAX) NULL,
        correlationId   UNIQUEIDENTIFIER NULL,
        rowVersion      ROWVERSION NOT NULL,
        CONSTRAINT PK_Qualifications PRIMARY KEY CLUSTERED (QualificationId),
        CONSTRAINT FK_Qualifications_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Qualifications_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Qualifications_EmployeeId' AND object_id = OBJECT_ID(N'CMS.Qualifications'))
    CREATE NONCLUSTERED INDEX IX_Qualifications_EmployeeId ON CMS.Qualifications(EmployeeId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.SubjectAllocations
      Purpose     : Assigns faculty members to courses and sections per
                    academic year and drives faculty RBAC row scoping.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - AllocationId   | INT IDENTITY(1,1) PK   | Surrogate primary key
      - EmployeeId     | INT NOT NULL FK        | References CMS.Employees
      - CourseId       | INT NOT NULL FK        | References CMS.Courses
      - SectionId      | INT NOT NULL FK        | References CMS.Sections
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - WeeklyHours    | TINYINT NOT NULL       | Allocated weekly hours
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.SubjectAllocations', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.SubjectAllocations (
        AllocationId   INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_SubjectAllocations_TenantId DEFAULT 1,
        EmployeeId     INT NOT NULL,
        CourseId       INT NOT NULL,
        SectionId      INT NOT NULL,
        AcademicYearId INT NOT NULL,
        WeeklyHours    TINYINT NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_SubjectAllocations_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_SubjectAllocations_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_SubjectAllocations_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_SubjectAllocations_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_SubjectAllocations PRIMARY KEY CLUSTERED (AllocationId),
        CONSTRAINT FK_SubjectAllocations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_SubjectAllocations_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT FK_SubjectAllocations_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId),
        CONSTRAINT FK_SubjectAllocations_Sections_SectionId FOREIGN KEY (SectionId) REFERENCES CMS.Sections(SectionId),
        CONSTRAINT FK_SubjectAllocations_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_SubjectAllocations' AND object_id = OBJECT_ID(N'CMS.SubjectAllocations'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_SubjectAllocations ON CMS.SubjectAllocations(TenantId, CourseId, SectionId, AcademicYearId, EmployeeId) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_SubjectAllocations_Employee' AND object_id = OBJECT_ID(N'CMS.SubjectAllocations'))
    CREATE NONCLUSTERED INDEX IX_SubjectAllocations_Employee ON CMS.SubjectAllocations(EmployeeId, AcademicYearId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.LeaveTypes
      Purpose     : Master catalog of employee leave categories and annual quotas.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - LeaveTypeId   | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Code          | NVARCHAR(15) NOT NULL  | Short leave code (CL, SL, EL)
      - Name          | NVARCHAR(80) NOT NULL  | Leave type display name
      - AnnualQuota   | DECIMAL(4,1) NOT NULL  | Default days per year
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.LeaveTypes', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.LeaveTypes (
        LeaveTypeId   INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_LeaveTypes_TenantId DEFAULT 1,
        Code          NVARCHAR(15) NOT NULL,
        Name          NVARCHAR(80) NOT NULL,
        AnnualQuota   DECIMAL(4,1) NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_LeaveTypes_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_LeaveTypes_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_LeaveTypes_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_LeaveTypes_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_LeaveTypes PRIMARY KEY CLUSTERED (LeaveTypeId),
        CONSTRAINT FK_LeaveTypes_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),

    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_LeaveTypes_Code' AND object_id = OBJECT_ID(N'CMS.LeaveTypes'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_LeaveTypes_Code ON CMS.LeaveTypes(TenantId, Code) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.LeaveApplications
      Purpose     : Stores staff leave requests and HOD/Admin approval status
                    with optimistic concurrency.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - LeaveId       | INT IDENTITY(1,1) PK   | Surrogate primary key
      - EmployeeId    | INT NOT NULL FK        | References CMS.Employees
      - LeaveTypeId   | INT NOT NULL FK        | References CMS.LeaveTypes
      - FromDate      | DATE NOT NULL          | Leave start date
      - ToDate        | DATE NOT NULL          | Leave end date
      - Days          | DECIMAL(4,1) NOT NULL  | Total leave days requested
      - Reason        | NVARCHAR(500) NOT NULL | Leave justification
      - Status        | VARCHAR(20) NOT NULL   | Pending/Approved/Rejected/Cancelled
      - ApprovedBy    | INT NULL FK            | Approver CMS.Users(UserId)
      - DecisionOn    | DATETIME2(0) NULL      | Approval/rejection UTC time
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.LeaveApplications', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.LeaveApplications (
        LeaveId       INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_LeaveApplications_TenantId DEFAULT 1,
        EmployeeId    INT NOT NULL,
        LeaveTypeId   INT NOT NULL,
        FromDate      DATE NOT NULL,
        ToDate        DATE NOT NULL,
        Days          DECIMAL(4,1) NOT NULL,
        Reason        NVARCHAR(500) NOT NULL,
        Status        VARCHAR(20) NOT NULL CONSTRAINT DF_LeaveApplications_Status DEFAULT 'Pending',
        ApprovedBy    INT NULL,
        DecisionOn    DATETIME2(0) NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_LeaveApplications_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_LeaveApplications_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_LeaveApplications_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_LeaveApplications_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_LeaveApplications PRIMARY KEY CLUSTERED (LeaveId),
        CONSTRAINT FK_LeaveApplications_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_LeaveApplications_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT FK_LeaveApplications_LeaveTypes_LeaveTypeId FOREIGN KEY (LeaveTypeId) REFERENCES CMS.LeaveTypes(LeaveTypeId),
        CONSTRAINT FK_LeaveApplications_Users_ApprovedBy FOREIGN KEY (ApprovedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_LeaveApplications_Status CHECK (Status IN ('Pending','Approved','Rejected','Cancelled')),
        CONSTRAINT CK_LeaveApplications_Dates CHECK (ToDate >= FromDate)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_LeaveApplications_Employee_Status' AND object_id = OBJECT_ID(N'CMS.LeaveApplications'))
    CREATE NONCLUSTERED INDEX IX_LeaveApplications_Employee_Status ON CMS.LeaveApplications(EmployeeId, Status) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.LeaveBalances
      Purpose     : Tracks remaining leave day balances per employee, leave
                    type, and academic year.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - LeaveBalanceId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - EmployeeId     | INT NOT NULL FK        | References CMS.Employees
      - LeaveTypeId    | INT NOT NULL FK        | References CMS.LeaveTypes
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - Balance        | DECIMAL(4,1) NOT NULL  | Available remaining days
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.LeaveBalances', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.LeaveBalances (
        LeaveBalanceId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_LeaveBalances_TenantId DEFAULT 1,
        EmployeeId     INT NOT NULL,
        LeaveTypeId    INT NOT NULL,
        AcademicYearId INT NOT NULL,
        Balance        DECIMAL(4,1) NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_LeaveBalances_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_LeaveBalances_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_LeaveBalances_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_LeaveBalances_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_LeaveBalances PRIMARY KEY CLUSTERED (LeaveBalanceId),
        CONSTRAINT FK_LeaveBalances_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_LeaveBalances_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT FK_LeaveBalances_LeaveTypes_LeaveTypeId FOREIGN KEY (LeaveTypeId) REFERENCES CMS.LeaveTypes(LeaveTypeId),
        CONSTRAINT FK_LeaveBalances_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_LeaveBalances' AND object_id = OBJECT_ID(N'CMS.LeaveBalances'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_LeaveBalances ON CMS.LeaveBalances(TenantId, EmployeeId, LeaveTypeId, AcademicYearId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.FeedbackCycles
      Purpose     : Configures student-to-faculty anonymous feedback windows
                    and questionnaire schemas (FR-FAC-06).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - CycleId        | INT IDENTITY(1,1) PK   | Surrogate primary key
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - SemesterNo     | TINYINT NOT NULL       | Target semester number
      - Name           | NVARCHAR(120) NOT NULL | Feedback cycle title
      - StartDate      | DATE NOT NULL          | Collection window start
      - EndDate        | DATE NOT NULL          | Collection window end
      - IsActive       | BIT NOT NULL           | Window open flag
      - QuestionsJson  | NVARCHAR(MAX) NOT NULL | JSON questionnaire prompts
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.FeedbackCycles', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.FeedbackCycles (
        CycleId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_FeedbackCycles_TenantId DEFAULT 1,
        AcademicYearId INT NOT NULL,
        SemesterNo     TINYINT NOT NULL,
        Name           NVARCHAR(120) NOT NULL,
        StartDate      DATE NOT NULL,
        EndDate        DATE NOT NULL,
        IsActive       BIT NOT NULL CONSTRAINT DF_FeedbackCycles_IsActive DEFAULT 1,
        QuestionsJson  NVARCHAR(MAX) NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_FeedbackCycles_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_FeedbackCycles_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_FeedbackCycles_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_FeedbackCycles_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_FeedbackCycles PRIMARY KEY CLUSTERED (CycleId),
        CONSTRAINT FK_FeedbackCycles_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_FeedbackCycles_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT CK_FeedbackCycles_QuestionsJson CHECK (ISJSON(QuestionsJson) = 1),
        CONSTRAINT CK_FeedbackCycles_Dates CHECK (EndDate >= StartDate)
    );
END
GO

/* ============================================================================
   1. Table Name  : CMS.FeedbackSubmissions
      Purpose     : Tracks completion only to enforce one submission per
                    student/course/faculty; zero FK to FeedbackResponses to
                    preserve strict anonymity (FR-FAC-06).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - SubmissionId  | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - CycleId       | INT NOT NULL FK         | References CMS.FeedbackCycles
      - StudentId     | INT NOT NULL FK         | References CMS.Students (FK added later)
      - CourseId      | INT NOT NULL FK         | References CMS.Courses
      - EmployeeId    | INT NOT NULL FK         | References CMS.Employees
      - SubmittedOn   | DATETIME2(0) NOT NULL   | UTC completion timestamp
      - createdBy     | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt     | DATETIME2(0) NULL       | UTC last update timestamp
      - active        | BIT NOT NULL            | Record active status (1/0)
      - isDeleted     | BIT NOT NULL            | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.FeedbackSubmissions', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.FeedbackSubmissions (
        SubmissionId  BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_FeedbackSubmissions_TenantId DEFAULT 1,
        CycleId       INT NOT NULL,
        StudentId     INT NOT NULL,
        CourseId      INT NOT NULL,
        EmployeeId    INT NOT NULL,
        SubmittedOn   DATETIME2(0) NOT NULL CONSTRAINT DF_FeedbackSubmissions_SubmittedOn DEFAULT SYSUTCDATETIME(),
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_FeedbackSubmissions_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_FeedbackSubmissions_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_FeedbackSubmissions_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_FeedbackSubmissions_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_FeedbackSubmissions PRIMARY KEY CLUSTERED (SubmissionId),
        CONSTRAINT FK_FeedbackSubmissions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_FeedbackSubmissions_FeedbackCycles_CycleId FOREIGN KEY (CycleId) REFERENCES CMS.FeedbackCycles(CycleId),
        CONSTRAINT FK_FeedbackSubmissions_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId),
        CONSTRAINT FK_FeedbackSubmissions_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_FeedbackSubmissions_Unique' AND object_id = OBJECT_ID(N'CMS.FeedbackSubmissions'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_FeedbackSubmissions_Unique ON CMS.FeedbackSubmissions(TenantId, CycleId, StudentId, CourseId, EmployeeId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.FeedbackResponses
      Purpose     : Stores anonymous faculty ratings and comments with zero
                    StudentId or SubmissionId reference (FR-FAC-06).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ResponseId    | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - CycleId       | INT NOT NULL FK         | References CMS.FeedbackCycles
      - CourseId      | INT NOT NULL FK         | References CMS.Courses
      - EmployeeId    | INT NOT NULL FK         | References CMS.Employees
      - SectionId     | INT NULL FK             | References CMS.Sections
      - RatingsJson   | NVARCHAR(MAX) NOT NULL  | JSON per-question ratings
      - OverallRating | DECIMAL(3,2) NOT NULL   | Mean score (1.00..5.00)
      - Comments      | NVARCHAR(1000) NULL     | Optional anonymous remarks
      - SubmittedDate | DATE NOT NULL           | Date only (privacy bucket)
      - createdBy     | NVARCHAR(100) NOT NULL  | System/anonymous marker
      - createdAt     | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt     | DATETIME2(0) NULL       | UTC last update timestamp
      - active        | BIT NOT NULL            | Record active status (1/0)
      - isDeleted     | BIT NOT NULL            | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.FeedbackResponses', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.FeedbackResponses (
        ResponseId    BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_FeedbackResponses_TenantId DEFAULT 1,
        CycleId       INT NOT NULL,
        CourseId      INT NOT NULL,
        EmployeeId    INT NOT NULL,
        SectionId     INT NULL,
        RatingsJson   NVARCHAR(MAX) NOT NULL,
        OverallRating DECIMAL(3,2) NOT NULL,
        Comments      NVARCHAR(1000) NULL,
        SubmittedDate DATE NOT NULL CONSTRAINT DF_FeedbackResponses_SubmittedDate DEFAULT CAST(SYSUTCDATETIME() AS DATE),
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_FeedbackResponses_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_FeedbackResponses_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_FeedbackResponses_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_FeedbackResponses_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_FeedbackResponses PRIMARY KEY CLUSTERED (ResponseId),
        CONSTRAINT FK_FeedbackResponses_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_FeedbackResponses_FeedbackCycles_CycleId FOREIGN KEY (CycleId) REFERENCES CMS.FeedbackCycles(CycleId),
        CONSTRAINT FK_FeedbackResponses_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId),
        CONSTRAINT FK_FeedbackResponses_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT FK_FeedbackResponses_Sections_SectionId FOREIGN KEY (SectionId) REFERENCES CMS.Sections(SectionId),
        CONSTRAINT CK_FeedbackResponses_RatingsJson CHECK (ISJSON(RatingsJson) = 1),
        CONSTRAINT CK_FeedbackResponses_OverallRating CHECK (OverallRating BETWEEN 1.00 AND 5.00)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_FeedbackResponses_Faculty' AND object_id = OBJECT_ID(N'CMS.FeedbackResponses'))
    CREATE NONCLUSTERED INDEX IX_FeedbackResponses_Faculty ON CMS.FeedbackResponses(CycleId, EmployeeId, CourseId) INCLUDE (OverallRating) WHERE isDeleted = 0;
GO

/* ============================================================================
   4. ADMISSIONS DOMAIN (6 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.Applications
      Purpose     : Stores online admission applications, DPDP consent,
                    tracking token hash, and student conversion linkage.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ApplicationId           | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ApplicationNo           | NVARCHAR(30) NOT NULL  | Generated APP number
      - AcademicYearId          | INT NOT NULL FK        | References CMS.AcademicYears
      - ProgramId               | INT NOT NULL FK        | References CMS.Programs
      - FirstName               | NVARCHAR(100) NOT NULL | Applicant first name
      - LastName                | NVARCHAR(100) NOT NULL | Applicant last name
      - DOB                     | DATE NOT NULL          | Date of birth
      - Gender                  | VARCHAR(15) NOT NULL   | Gender
      - Email                   | NVARCHAR(200) NOT NULL | Contact email
      - Mobile                  | NVARCHAR(20) NOT NULL  | Contact mobile
      - Category                | VARCHAR(20) NOT NULL   | Admission quota category
      - GuardianName            | NVARCHAR(150) NOT NULL | Parent/guardian name
      - GuardianMobile          | NVARCHAR(20) NOT NULL  | Guardian mobile
      - Address                 | NVARCHAR(500) NOT NULL | Residential address
      - PreviousMarksPercent    | DECIMAL(5,2) NOT NULL  | Qualifying exam %
      - EntranceScore           | DECIMAL(6,2) NULL      | Optional entrance score
      - SourceChannel           | VARCHAR(30) NULL       | PublicWeb / WalkIn / etc.
      - Status                  | VARCHAR(20) NOT NULL   | Workflow state
      - ConsentGivenOn          | DATETIME2(0) NOT NULL  | DPDP Act consent UTC
      - TrackingTokenHash       | NVARCHAR(128) NULL     | Public tracker token hash
      - SubmittedOn             | DATETIME2(0) NULL      | UTC submission timestamp
      - ApplicationFeePaymentId | BIGINT NULL FK         | Fee payment (FK added later)
      - ConvertedStudentId      | INT NULL FK            | Enroled student (FK later)
      - createdBy               | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt               | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy               | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt               | DATETIME2(0) NULL      | UTC last update timestamp
      - active                  | BIT NOT NULL           | Record active status (1/0)
      - isDeleted               | BIT NOT NULL           | Soft delete flag (1/0)
      - logs                    | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId           | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion              | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Applications', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Applications (
        ApplicationId           INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Applications_TenantId DEFAULT 1,
        ApplicationNo           NVARCHAR(30) NOT NULL,
        AcademicYearId          INT NOT NULL,
        ProgramId               INT NOT NULL,
        FirstName               NVARCHAR(100) NOT NULL,
        LastName                NVARCHAR(100) NOT NULL,
        DOB                     DATE NOT NULL,
        Gender                  VARCHAR(15) NOT NULL,
        Email                   NVARCHAR(200) NOT NULL,
        Mobile                  NVARCHAR(20) NOT NULL,
        Category                VARCHAR(20) NOT NULL,
        GuardianName            NVARCHAR(150) NOT NULL,
        GuardianMobile          NVARCHAR(20) NOT NULL,
        Address                 NVARCHAR(500) NOT NULL,
        PreviousMarksPercent    DECIMAL(5,2) NOT NULL,
        EntranceScore           DECIMAL(6,2) NULL,
        SourceChannel           VARCHAR(30) NULL,
        Status                  VARCHAR(20) NOT NULL CONSTRAINT DF_Applications_Status DEFAULT 'PaymentPending',
        ConsentGivenOn          DATETIME2(0) NOT NULL,
        TrackingTokenHash       NVARCHAR(128) NULL,
        SubmittedOn             DATETIME2(0) NULL,
        ApplicationFeePaymentId BIGINT NULL,
        ConvertedStudentId      INT NULL,
        createdBy               NVARCHAR(100) NOT NULL CONSTRAINT DF_Applications_createdBy DEFAULT N'anb',
        createdAt               DATETIME2(0) NOT NULL CONSTRAINT DF_Applications_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy               NVARCHAR(100) NULL,
        updatedAt               DATETIME2(0) NULL,
        active                  BIT NOT NULL CONSTRAINT DF_Applications_active DEFAULT 1,
        isDeleted               BIT NOT NULL CONSTRAINT DF_Applications_isDeleted DEFAULT 0,
        logs                    NVARCHAR(MAX) NULL,
        correlationId           UNIQUEIDENTIFIER NULL,
        rowVersion              ROWVERSION NOT NULL,
        CONSTRAINT PK_Applications PRIMARY KEY CLUSTERED (ApplicationId),
        CONSTRAINT FK_Applications_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Applications_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT FK_Applications_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId),
        CONSTRAINT CK_Applications_Status CHECK (Status IN ('PaymentPending','Submitted','Verified','Shortlisted','Admitted','Rejected'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Applications_No' AND object_id = OBJECT_ID(N'CMS.Applications'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Applications_No ON CMS.Applications(TenantId, ApplicationNo) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Applications_ConvertedStudentId' AND object_id = OBJECT_ID(N'CMS.Applications'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Applications_ConvertedStudentId ON CMS.Applications(TenantId, ConvertedStudentId) WHERE ConvertedStudentId IS NOT NULL AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Applications_Year_Program_Status' AND object_id = OBJECT_ID(N'CMS.Applications'))
    CREATE NONCLUSTERED INDEX IX_Applications_Year_Program_Status ON CMS.Applications(AcademicYearId, ProgramId, Status) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.ApplicationDocuments
      Purpose     : Stores metadata for documents uploaded by applicants
                    (marksheets, ID proof, photo) capped at 2 MB.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - DocumentId    | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ApplicationId | INT NOT NULL FK        | References CMS.Applications
      - DocType       | VARCHAR(30) NOT NULL   | Document category
      - FileName      | NVARCHAR(255) NOT NULL | Original sanitized file name
      - StoredPath    | NVARCHAR(500) NOT NULL | Server storage path
      - MimeType      | VARCHAR(80) NOT NULL   | Verified MIME content type
      - SizeBytes     | INT NOT NULL           | File size (1..2097152 bytes)
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.ApplicationDocuments', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.ApplicationDocuments (
        DocumentId    INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_ApplicationDocuments_TenantId DEFAULT 1,
        ApplicationId INT NOT NULL,
        DocType       VARCHAR(30) NOT NULL,
        FileName      NVARCHAR(255) NOT NULL,
        StoredPath    NVARCHAR(500) NOT NULL,
        MimeType      VARCHAR(80) NOT NULL,
        SizeBytes     INT NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_ApplicationDocuments_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_ApplicationDocuments_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_ApplicationDocuments_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_ApplicationDocuments_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_ApplicationDocuments PRIMARY KEY CLUSTERED (DocumentId),
        CONSTRAINT FK_ApplicationDocuments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_ApplicationDocuments_Applications_ApplicationId FOREIGN KEY (ApplicationId) REFERENCES CMS.Applications(ApplicationId),
        CONSTRAINT CK_ApplicationDocuments_SizeBytes CHECK (SizeBytes > 0 AND SizeBytes <= 2097152)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ApplicationDocuments_ApplicationId' AND object_id = OBJECT_ID(N'CMS.ApplicationDocuments'))
    CREATE NONCLUSTERED INDEX IX_ApplicationDocuments_ApplicationId ON CMS.ApplicationDocuments(ApplicationId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.ApplicationStatusHistory
      Purpose     : Append-only audit trail of every status transition on an
                    admission application.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - HistoryId     | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - ApplicationId | INT NOT NULL FK         | References CMS.Applications
      - FromStatus    | VARCHAR(20) NULL        | Prior status
      - ToStatus      | VARCHAR(20) NOT NULL    | New status
      - Remarks       | NVARCHAR(500) NULL      | Reviewer remarks
      - ChangedBy     | INT NULL FK             | Staff CMS.Users(UserId)
      - ChangedOn     | DATETIME2(0) NOT NULL   | UTC transition timestamp
      - createdBy     | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL      | Reserved (append-only table)
      - updatedAt     | DATETIME2(0) NULL       | Reserved (append-only table)
      - active        | BIT NOT NULL            | Record active status (1/0)
      - isDeleted     | BIT NOT NULL            | Reserved (never soft-deleted)
      - logs          | NVARCHAR(MAX) NULL      | Additional transition notes
      - correlationId | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL     | Concurrency stamp
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.ApplicationStatusHistory', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.ApplicationStatusHistory (
        HistoryId     BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_ApplicationStatusHistory_TenantId DEFAULT 1,
        ApplicationId INT NOT NULL,
        FromStatus    VARCHAR(20) NULL,
        ToStatus      VARCHAR(20) NOT NULL,
        Remarks       NVARCHAR(500) NULL,
        ChangedBy     INT NULL,
        ChangedOn     DATETIME2(0) NOT NULL CONSTRAINT DF_ApplicationStatusHistory_ChangedOn DEFAULT SYSUTCDATETIME(),
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_ApplicationStatusHistory_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_ApplicationStatusHistory_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_ApplicationStatusHistory_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_ApplicationStatusHistory_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_ApplicationStatusHistory PRIMARY KEY CLUSTERED (HistoryId),
        CONSTRAINT FK_ApplicationStatusHistory_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_ApplicationStatusHistory_Applications_ApplicationId FOREIGN KEY (ApplicationId) REFERENCES CMS.Applications(ApplicationId),
        CONSTRAINT FK_ApplicationStatusHistory_Users_ChangedBy FOREIGN KEY (ChangedBy) REFERENCES CMS.Users(UserId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ApplicationStatusHistory_AppId' AND object_id = OBJECT_ID(N'CMS.ApplicationStatusHistory'))
    CREATE NONCLUSTERED INDEX IX_ApplicationStatusHistory_AppId ON CMS.ApplicationStatusHistory(ApplicationId, ChangedOn DESC);
GO

/* ============================================================================
   1. Table Name  : CMS.Quotas
      Purpose     : Defines seat intake quotas per program, academic year, and
                    reservation category.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - QuotaId        | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ProgramId      | INT NOT NULL FK        | References CMS.Programs
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - Category       | VARCHAR(20) NOT NULL   | Reservation category code
      - Seats          | INT NOT NULL           | Allocated seat count (>= 0)
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Quotas', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Quotas (
        QuotaId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Quotas_TenantId DEFAULT 1,
        ProgramId      INT NOT NULL,
        AcademicYearId INT NOT NULL,
        Category       VARCHAR(20) NOT NULL,
        Seats          INT NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_Quotas_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_Quotas_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_Quotas_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_Quotas_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_Quotas PRIMARY KEY CLUSTERED (QuotaId),
        CONSTRAINT FK_Quotas_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Quotas_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId),
        CONSTRAINT FK_Quotas_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT CK_Quotas_Seats CHECK (Seats >= 0)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Quotas_Prog_Year_Cat' AND object_id = OBJECT_ID(N'CMS.Quotas'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Quotas_Prog_Year_Cat ON CMS.Quotas(TenantId, ProgramId, AcademicYearId, Category) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.MeritLists
      Purpose     : Stores generated admission merit list headers and scoring
                    criteria JSON per program and academic year.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - MeritListId    | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ProgramId      | INT NOT NULL FK        | References CMS.Programs
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - CriteriaJson   | NVARCHAR(MAX) NOT NULL | JSON weightage/tie-break rules
      - GeneratedOn    | DATETIME2(0) NOT NULL  | UTC generation timestamp
      - Status         | VARCHAR(20) NOT NULL   | Draft or Published
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.MeritLists', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.MeritLists (
        MeritListId    INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_MeritLists_TenantId DEFAULT 1,
        ProgramId      INT NOT NULL,
        AcademicYearId INT NOT NULL,
        CriteriaJson   NVARCHAR(MAX) NOT NULL,
        GeneratedOn    DATETIME2(0) NOT NULL CONSTRAINT DF_MeritLists_GeneratedOn DEFAULT SYSUTCDATETIME(),
        Status         VARCHAR(20) NOT NULL CONSTRAINT DF_MeritLists_Status DEFAULT 'Draft',
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_MeritLists_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_MeritLists_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_MeritLists_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_MeritLists_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_MeritLists PRIMARY KEY CLUSTERED (MeritListId),
        CONSTRAINT FK_MeritLists_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_MeritLists_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId),
        CONSTRAINT FK_MeritLists_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT CK_MeritLists_CriteriaJson CHECK (ISJSON(CriteriaJson) = 1),
        CONSTRAINT CK_MeritLists_Status CHECK (Status IN ('Draft','Published'))
    );
END
GO

/* ============================================================================
   1. Table Name  : CMS.MeritListItems
      Purpose     : Stores ranked applicants within a generated MeritList.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - MeritListItemId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - MeritListId     | INT NOT NULL FK        | References CMS.MeritLists
      - ApplicationId   | INT NOT NULL FK        | References CMS.Applications
      - Rank            | INT NOT NULL           | Merit rank position
      - Score           | DECIMAL(7,2) NOT NULL  | Computed merit score
      - Category        | VARCHAR(20) NOT NULL   | Applicant category
      - QuotaType       | VARCHAR(20) NOT NULL   | Seat quota bucket assigned
      - createdBy       | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt       | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy       | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt       | DATETIME2(0) NULL      | UTC last update timestamp
      - active          | BIT NOT NULL           | Record active status (1/0)
      - isDeleted       | BIT NOT NULL           | Soft delete flag (1/0)
      - logs            | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId   | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion      | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.MeritListItems', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.MeritListItems (
        MeritListItemId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_MeritListItems_TenantId DEFAULT 1,
        MeritListId     INT NOT NULL,
        ApplicationId   INT NOT NULL,
        [Rank]          INT NOT NULL,
        Score           DECIMAL(7,2) NOT NULL,
        Category        VARCHAR(20) NOT NULL,
        QuotaType       VARCHAR(20) NOT NULL,
        createdBy       NVARCHAR(100) NOT NULL CONSTRAINT DF_MeritListItems_createdBy DEFAULT N'anb',
        createdAt       DATETIME2(0) NOT NULL CONSTRAINT DF_MeritListItems_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy       NVARCHAR(100) NULL,
        updatedAt       DATETIME2(0) NULL,
        active          BIT NOT NULL CONSTRAINT DF_MeritListItems_active DEFAULT 1,
        isDeleted       BIT NOT NULL CONSTRAINT DF_MeritListItems_isDeleted DEFAULT 0,
        logs            NVARCHAR(MAX) NULL,
        correlationId   UNIQUEIDENTIFIER NULL,
        rowVersion      ROWVERSION NOT NULL,
        CONSTRAINT PK_MeritListItems PRIMARY KEY CLUSTERED (MeritListItemId),
        CONSTRAINT FK_MeritListItems_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_MeritListItems_MeritLists_MeritListId FOREIGN KEY (MeritListId) REFERENCES CMS.MeritLists(MeritListId),
        CONSTRAINT FK_MeritListItems_Applications_ApplicationId FOREIGN KEY (ApplicationId) REFERENCES CMS.Applications(ApplicationId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_MeritListItems_List_App' AND object_id = OBJECT_ID(N'CMS.MeritListItems'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_MeritListItems_List_App ON CMS.MeritListItems(TenantId, MeritListId, ApplicationId) WHERE isDeleted = 0;
GO

/* ============================================================================
   5. STUDENT INFORMATION SYSTEM (SIS) DOMAIN (8 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.Students
      Purpose     : Master student record holding academic placement, status,
                    contact info, encrypted national ID, and DPDP consent.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - StudentId          | INT IDENTITY(1,1) PK   | Surrogate primary key
      - EnrolmentNo        | NVARCHAR(30) NOT NULL  | Unique college enrolment ID
      - RollNo             | NVARCHAR(30) NULL      | Class/exam roll number
      - FirstName          | NVARCHAR(100) NOT NULL | First name
      - LastName           | NVARCHAR(100) NOT NULL | Last name
      - DOB                | DATE NOT NULL          | Date of birth
      - Gender             | VARCHAR(15) NOT NULL   | Gender
      - Email              | NVARCHAR(200) NOT NULL | Student email
      - Mobile             | NVARCHAR(20) NOT NULL  | Student mobile
      - Address            | NVARCHAR(500) NOT NULL | Permanent address
      - PhotoPath          | NVARCHAR(500) NULL     | Profile photo path
      - NationalIdEncrypted| VARBINARY(256) NULL    | Always Encrypted govt ID
      - ProgramId          | INT NOT NULL FK        | References CMS.Programs
      - BatchId            | INT NOT NULL FK        | References CMS.Batches
      - SectionId          | INT NULL FK            | References CMS.Sections
      - CurrentSemesterNo  | TINYINT NOT NULL       | Active semester number
      - Status             | VARCHAR(15) NOT NULL   | Active/Detained/Transferred/Dropped/PassedOut
      - ApplicationId      | INT NULL FK            | Source CMS.Applications
      - AdmissionDate      | DATE NOT NULL          | Date of admission
      - ConsentGivenOn     | DATETIME2(0) NOT NULL  | DPDP Act consent UTC
      - createdBy          | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt          | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy          | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt          | DATETIME2(0) NULL      | UTC last update timestamp
      - active             | BIT NOT NULL           | Record active status (1/0)
      - isDeleted          | BIT NOT NULL           | Soft delete flag (1/0)
      - logs               | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId      | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion         | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Students', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Students (
        StudentId           INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Students_TenantId DEFAULT 1,
        EnrolmentNo         NVARCHAR(30) NOT NULL,
        RollNo              NVARCHAR(30) NULL,
        FirstName           NVARCHAR(100) NOT NULL,
        LastName            NVARCHAR(100) NOT NULL,
        DOB                 DATE NOT NULL,
        Gender              VARCHAR(15) NOT NULL,
        Email               NVARCHAR(200) NOT NULL,
        Mobile              NVARCHAR(20) NOT NULL,
        Address             NVARCHAR(500) NOT NULL,
        PhotoPath           NVARCHAR(500) NULL,
        NationalIdEncrypted VARBINARY(256) NULL,
        ProgramId           INT NOT NULL,
        BatchId             INT NOT NULL,
        SectionId           INT NULL,
        CurrentSemesterNo   TINYINT NOT NULL,
        Status              VARCHAR(15) NOT NULL CONSTRAINT DF_Students_Status DEFAULT 'Active',
        ApplicationId       INT NULL,
        AdmissionDate       DATE NOT NULL,
        ConsentGivenOn      DATETIME2(0) NOT NULL,
        createdBy           NVARCHAR(100) NOT NULL CONSTRAINT DF_Students_createdBy DEFAULT N'anb',
        createdAt           DATETIME2(0) NOT NULL CONSTRAINT DF_Students_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy           NVARCHAR(100) NULL,
        updatedAt           DATETIME2(0) NULL,
        active              BIT NOT NULL CONSTRAINT DF_Students_active DEFAULT 1,
        isDeleted           BIT NOT NULL CONSTRAINT DF_Students_isDeleted DEFAULT 0,
        logs                NVARCHAR(MAX) NULL,
        correlationId       UNIQUEIDENTIFIER NULL,
        rowVersion          ROWVERSION NOT NULL,
        CONSTRAINT PK_Students PRIMARY KEY CLUSTERED (StudentId),
        CONSTRAINT FK_Students_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Students_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId),
        CONSTRAINT FK_Students_Batches_BatchId FOREIGN KEY (BatchId) REFERENCES CMS.Batches(BatchId),
        CONSTRAINT FK_Students_Sections_SectionId FOREIGN KEY (SectionId) REFERENCES CMS.Sections(SectionId),
        CONSTRAINT FK_Students_Applications_ApplicationId FOREIGN KEY (ApplicationId) REFERENCES CMS.Applications(ApplicationId),
        CONSTRAINT CK_Students_Status CHECK (Status IN ('Active','Detained','Transferred','Dropped','PassedOut'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Students_EnrolmentNo' AND object_id = OBJECT_ID(N'CMS.Students'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Students_EnrolmentNo ON CMS.Students(TenantId, EnrolmentNo) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Students_Search' AND object_id = OBJECT_ID(N'CMS.Students'))
    CREATE NONCLUSTERED INDEX IX_Students_Search ON CMS.Students(ProgramId, BatchId, SectionId, Status) INCLUDE (FirstName, LastName, EnrolmentNo) WHERE isDeleted = 0;
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_Applications_Students_ConvertedStudentId')
BEGIN
    ALTER TABLE CMS.Applications
    ADD CONSTRAINT FK_Applications_Students_ConvertedStudentId FOREIGN KEY (ConvertedStudentId) REFERENCES CMS.Students(StudentId);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_FeedbackSubmissions_Students_StudentId')
BEGIN
    ALTER TABLE CMS.FeedbackSubmissions
    ADD CONSTRAINT FK_FeedbackSubmissions_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId);
END
GO

/* ============================================================================
   1. Table Name  : CMS.Guardians
      Purpose     : Stores parent/guardian contact details and optional portal
                    UserId for parent self-service access.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - GuardianId    | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Name          | NVARCHAR(150) NOT NULL | Guardian full name
      - Relation      | VARCHAR(30) NOT NULL   | Father/Mother/Guardian
      - Mobile        | NVARCHAR(20) NOT NULL  | Contact mobile
      - Email         | NVARCHAR(200) NULL     | Contact email
      - Occupation    | NVARCHAR(100) NULL     | Profession/occupation
      - UserId        | INT NULL FK            | Portal CMS.Users(UserId)
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Guardians', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Guardians (
        GuardianId    INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Guardians_TenantId DEFAULT 1,
        Name          NVARCHAR(150) NOT NULL,
        Relation      VARCHAR(30) NOT NULL,
        Mobile        NVARCHAR(20) NOT NULL,
        Email         NVARCHAR(200) NULL,
        Occupation    NVARCHAR(100) NULL,
        UserId        INT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Guardians_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Guardians_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Guardians_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Guardians_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Guardians PRIMARY KEY CLUSTERED (GuardianId),
        CONSTRAINT FK_Guardians_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Guardians_Users_UserId FOREIGN KEY (UserId) REFERENCES CMS.Users(UserId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Guardians_UserId' AND object_id = OBJECT_ID(N'CMS.Guardians'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Guardians_UserId ON CMS.Guardians(TenantId, UserId) WHERE UserId IS NOT NULL AND isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.StudentGuardians
      Purpose     : Many-to-many link between Students and Guardians enforcing
                    parent RBAC ward ownership scoping.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - StudentId     | INT NOT NULL PK/FK     | References CMS.Students
      - GuardianId    | INT NOT NULL PK/FK     | References CMS.Guardians
      - IsPrimary     | BIT NOT NULL           | Primary contact flag
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.StudentGuardians', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.StudentGuardians (
        StudentId     INT NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_StudentGuardians_TenantId DEFAULT 1,
        GuardianId    INT NOT NULL,
        IsPrimary     BIT NOT NULL CONSTRAINT DF_StudentGuardians_IsPrimary DEFAULT 0,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_StudentGuardians_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_StudentGuardians_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_StudentGuardians_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_StudentGuardians_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_StudentGuardians PRIMARY KEY CLUSTERED (StudentId, GuardianId),
        CONSTRAINT FK_StudentGuardians_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_StudentGuardians_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_StudentGuardians_Guardians_GuardianId FOREIGN KEY (GuardianId) REFERENCES CMS.Guardians(GuardianId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_StudentGuardians_GuardianId' AND object_id = OBJECT_ID(N'CMS.StudentGuardians'))
    CREATE NONCLUSTERED INDEX IX_StudentGuardians_GuardianId ON CMS.StudentGuardians(GuardianId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.StudentDocuments
      Purpose     : Stores enrolled student document records (TC, ID, certificates).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - StudentDocumentId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - StudentId         | INT NOT NULL FK        | References CMS.Students
      - DocType           | VARCHAR(30) NOT NULL   | Document category
      - FileName          | NVARCHAR(255) NOT NULL | Original file name
      - StoredPath        | NVARCHAR(500) NOT NULL | Storage location path
      - MimeType          | VARCHAR(80) NOT NULL   | Verified MIME type
      - SizeBytes         | INT NOT NULL           | File size in bytes
      - createdBy         | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt         | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy         | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt         | DATETIME2(0) NULL      | UTC last update timestamp
      - active            | BIT NOT NULL           | Record active status (1/0)
      - isDeleted         | BIT NOT NULL           | Soft delete flag (1/0)
      - logs              | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId     | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion        | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.StudentDocuments', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.StudentDocuments (
        StudentDocumentId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_StudentDocuments_TenantId DEFAULT 1,
        StudentId         INT NOT NULL,
        DocType           VARCHAR(30) NOT NULL,
        FileName          NVARCHAR(255) NOT NULL,
        StoredPath        NVARCHAR(500) NOT NULL,
        MimeType          VARCHAR(80) NOT NULL,
        SizeBytes         INT NOT NULL,
        createdBy         NVARCHAR(100) NOT NULL CONSTRAINT DF_StudentDocuments_createdBy DEFAULT N'anb',
        createdAt         DATETIME2(0) NOT NULL CONSTRAINT DF_StudentDocuments_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy         NVARCHAR(100) NULL,
        updatedAt         DATETIME2(0) NULL,
        active            BIT NOT NULL CONSTRAINT DF_StudentDocuments_active DEFAULT 1,
        isDeleted         BIT NOT NULL CONSTRAINT DF_StudentDocuments_isDeleted DEFAULT 0,
        logs              NVARCHAR(MAX) NULL,
        correlationId     UNIQUEIDENTIFIER NULL,
        rowVersion        ROWVERSION NOT NULL,
        CONSTRAINT PK_StudentDocuments PRIMARY KEY CLUSTERED (StudentDocumentId),
        CONSTRAINT FK_StudentDocuments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_StudentDocuments_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_StudentDocuments_StudentId' AND object_id = OBJECT_ID(N'CMS.StudentDocuments'))
    CREATE NONCLUSTERED INDEX IX_StudentDocuments_StudentId ON CMS.StudentDocuments(StudentId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.StudentAcademicHistory
      Purpose     : Stores prior school/college qualifications of each Student.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - HistoryId     | INT IDENTITY(1,1) PK   | Surrogate primary key
      - StudentId     | INT NOT NULL FK        | References CMS.Students
      - Institution   | NVARCHAR(200) NOT NULL | Previous school/college name
      - Qualification | NVARCHAR(100) NOT NULL | Exam/degree (10th, 12th, UG)
      - YearOfPassing | SMALLINT NOT NULL      | Year passed
      - MarksPercent  | DECIMAL(5,2) NOT NULL  | Percentage scored
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.StudentAcademicHistory', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.StudentAcademicHistory (
        HistoryId     INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_StudentAcademicHistory_TenantId DEFAULT 1,
        StudentId     INT NOT NULL,
        Institution   NVARCHAR(200) NOT NULL,
        Qualification NVARCHAR(100) NOT NULL,
        YearOfPassing SMALLINT NOT NULL,
        MarksPercent  DECIMAL(5,2) NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_StudentAcademicHistory_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_StudentAcademicHistory_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_StudentAcademicHistory_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_StudentAcademicHistory_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_StudentAcademicHistory PRIMARY KEY CLUSTERED (HistoryId),
        CONSTRAINT FK_StudentAcademicHistory_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_StudentAcademicHistory_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_StudentAcademicHistory_StudentId' AND object_id = OBJECT_ID(N'CMS.StudentAcademicHistory'))
    CREATE NONCLUSTERED INDEX IX_StudentAcademicHistory_StudentId ON CMS.StudentAcademicHistory(StudentId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.StudentEnrollments
      Purpose     : Tracks term-by-term enrollment of a student in an academic
                    year, semester, and section.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - EnrollmentId   | INT IDENTITY(1,1) PK   | Surrogate primary key
      - StudentId      | INT NOT NULL FK        | References CMS.Students
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - SemesterNo     | TINYINT NOT NULL       | Enrolled semester number
      - SectionId      | INT NOT NULL FK        | References CMS.Sections
      - Status         | VARCHAR(20) NOT NULL   | Enrolled/Completed/Detained
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.StudentEnrollments', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.StudentEnrollments (
        EnrollmentId   INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_StudentEnrollments_TenantId DEFAULT 1,
        StudentId      INT NOT NULL,
        AcademicYearId INT NOT NULL,
        SemesterNo     TINYINT NOT NULL,
        SectionId      INT NOT NULL,
        Status         VARCHAR(20) NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_StudentEnrollments_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_StudentEnrollments_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_StudentEnrollments_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_StudentEnrollments_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_StudentEnrollments PRIMARY KEY CLUSTERED (EnrollmentId),
        CONSTRAINT FK_StudentEnrollments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_StudentEnrollments_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_StudentEnrollments_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT FK_StudentEnrollments_Sections_SectionId FOREIGN KEY (SectionId) REFERENCES CMS.Sections(SectionId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_StudentEnrollments_Term' AND object_id = OBJECT_ID(N'CMS.StudentEnrollments'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_StudentEnrollments_Term ON CMS.StudentEnrollments(TenantId, StudentId, AcademicYearId, SemesterNo) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Promotions
      Purpose     : Records semester promotion, detention, or re-admission
                    decisions per student.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - PromotionId    | INT IDENTITY(1,1) PK   | Surrogate primary key
      - StudentId      | INT NOT NULL FK        | References CMS.Students
      - FromSemesterNo | TINYINT NOT NULL       | Source semester
      - ToSemesterNo   | TINYINT NOT NULL       | Target semester
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - Outcome        | VARCHAR(15) NOT NULL   | Promoted/Detained/ReAdmitted
      - Remarks        | NVARCHAR(500) NULL     | Promotion committee remarks
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Promotions', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Promotions (
        PromotionId    INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Promotions_TenantId DEFAULT 1,
        StudentId      INT NOT NULL,
        FromSemesterNo TINYINT NOT NULL,
        ToSemesterNo   TINYINT NOT NULL,
        AcademicYearId INT NOT NULL,
        Outcome        VARCHAR(15) NOT NULL,
        Remarks        NVARCHAR(500) NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_Promotions_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_Promotions_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_Promotions_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_Promotions_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_Promotions PRIMARY KEY CLUSTERED (PromotionId),
        CONSTRAINT FK_Promotions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Promotions_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_Promotions_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT CK_Promotions_Outcome CHECK (Outcome IN ('Promoted','Detained','ReAdmitted','PassedOut'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Promotions_StudentId' AND object_id = OBJECT_ID(N'CMS.Promotions'))
    CREATE NONCLUSTERED INDEX IX_Promotions_StudentId ON CMS.Promotions(StudentId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.ProfileUpdateRequests
      Purpose     : Stores student/parent self-service profile edit requests
                    requiring registrar approval (FR-POR-04).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - RequestId         | INT IDENTITY(1,1) PK   | Surrogate primary key
      - StudentId         | INT NOT NULL FK        | References CMS.Students
      - RequestedByUserId | INT NOT NULL FK        | Submitter CMS.Users(UserId)
      - FieldName         | NVARCHAR(50) NOT NULL  | Allowed target field name
      - OldValue          | NVARCHAR(500) NULL     | Previous field value
      - NewValue          | NVARCHAR(500) NOT NULL | Requested new value
      - SupportingDocPath | NVARCHAR(500) NULL     | Optional proof document path
      - Reason            | NVARCHAR(500) NULL     | Change reason
      - Status            | VARCHAR(20) NOT NULL   | Pending/Approved/Rejected/Cancelled
      - ReviewedBy        | INT NULL FK            | Approver CMS.Users(UserId)
      - ReviewedOn        | DATETIME2(0) NULL      | UTC decision timestamp
      - ReviewRemarks     | NVARCHAR(500) NULL     | Admin review note
      - createdBy         | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt         | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy         | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt         | DATETIME2(0) NULL      | UTC last update timestamp
      - active            | BIT NOT NULL           | Record active status (1/0)
      - isDeleted         | BIT NOT NULL           | Soft delete flag (1/0)
      - logs              | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId     | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion        | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.ProfileUpdateRequests', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.ProfileUpdateRequests (
        RequestId         INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_ProfileUpdateRequests_TenantId DEFAULT 1,
        StudentId         INT NOT NULL,
        RequestedByUserId INT NOT NULL,
        FieldName         NVARCHAR(50) NOT NULL,
        OldValue          NVARCHAR(500) NULL,
        NewValue          NVARCHAR(500) NOT NULL,
        SupportingDocPath NVARCHAR(500) NULL,
        Reason            NVARCHAR(500) NULL,
        Status            VARCHAR(20) NOT NULL CONSTRAINT DF_ProfileUpdateRequests_Status DEFAULT 'Pending',
        ReviewedBy        INT NULL,
        ReviewedOn        DATETIME2(0) NULL,
        ReviewRemarks     NVARCHAR(500) NULL,
        createdBy         NVARCHAR(100) NOT NULL CONSTRAINT DF_ProfileUpdateRequests_createdBy DEFAULT N'anb',
        createdAt         DATETIME2(0) NOT NULL CONSTRAINT DF_ProfileUpdateRequests_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy         NVARCHAR(100) NULL,
        updatedAt         DATETIME2(0) NULL,
        active            BIT NOT NULL CONSTRAINT DF_ProfileUpdateRequests_active DEFAULT 1,
        isDeleted         BIT NOT NULL CONSTRAINT DF_ProfileUpdateRequests_isDeleted DEFAULT 0,
        logs              NVARCHAR(MAX) NULL,
        correlationId     UNIQUEIDENTIFIER NULL,
        rowVersion        ROWVERSION NOT NULL,
        CONSTRAINT PK_ProfileUpdateRequests PRIMARY KEY CLUSTERED (RequestId),
        CONSTRAINT FK_ProfileUpdateRequests_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_ProfileUpdateRequests_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_ProfileUpdateRequests_Users_RequestedBy FOREIGN KEY (RequestedByUserId) REFERENCES CMS.Users(UserId),
        CONSTRAINT FK_ProfileUpdateRequests_Users_ReviewedBy FOREIGN KEY (ReviewedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_ProfileUpdateRequests_FieldName CHECK (FieldName IN ('Mobile','Email','Address','PhotoPath','GuardianMobile','GuardianEmail')),
        CONSTRAINT CK_ProfileUpdateRequests_Status CHECK (Status IN ('Pending','Approved','Rejected','Cancelled'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ProfileUpdateRequests_Student_Status' AND object_id = OBJECT_ID(N'CMS.ProfileUpdateRequests'))
    CREATE NONCLUSTERED INDEX IX_ProfileUpdateRequests_Student_Status ON CMS.ProfileUpdateRequests(StudentId, Status) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ProfileUpdateRequests_Pending' AND object_id = OBJECT_ID(N'CMS.ProfileUpdateRequests'))
    CREATE NONCLUSTERED INDEX IX_ProfileUpdateRequests_Pending ON CMS.ProfileUpdateRequests(Status, createdAt) WHERE Status = 'Pending' AND isDeleted = 0;
GO

/* ============================================================================
   6. TIMETABLE DOMAIN (4 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.Periods
      Purpose     : Defines daily bell schedule slots and break intervals.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - PeriodId      | INT IDENTITY(1,1) PK   | Surrogate primary key
      - PeriodNo      | TINYINT NOT NULL       | Sequential slot number
      - StartTime     | TIME(0) NOT NULL       | Slot start time
      - EndTime       | TIME(0) NOT NULL       | Slot end time
      - IsBreak       | BIT NOT NULL           | Lunch/recess break indicator
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Periods', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Periods (
        PeriodId      INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Periods_TenantId DEFAULT 1,
        PeriodNo      TINYINT NOT NULL,
        StartTime     TIME(0) NOT NULL,
        EndTime       TIME(0) NOT NULL,
        IsBreak       BIT NOT NULL CONSTRAINT DF_Periods_IsBreak DEFAULT 0,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Periods_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Periods_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Periods_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Periods_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Periods PRIMARY KEY CLUSTERED (PeriodId),
        CONSTRAINT FK_Periods_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_Periods_Times CHECK (EndTime > StartTime)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Periods_PeriodNo' AND object_id = OBJECT_ID(N'CMS.Periods'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Periods_PeriodNo ON CMS.Periods(TenantId, PeriodNo) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Rooms
      Purpose     : Master catalog of lecture halls and labs with seating
                    capacity (distinct from HostelRooms).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - RoomId        | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Code          | NVARCHAR(20) NOT NULL  | Unique room code
      - Name          | NVARCHAR(100) NOT NULL | Room title/building
      - Capacity      | INT NOT NULL           | Seating capacity
      - RoomType      | VARCHAR(10) NOT NULL   | Class or Lab
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Rooms', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Rooms (
        RoomId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Rooms_TenantId DEFAULT 1,
        Code          NVARCHAR(20) NOT NULL,
        Name          NVARCHAR(100) NOT NULL,
        Capacity      INT NOT NULL,
        RoomType      VARCHAR(10) NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Rooms_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Rooms_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Rooms_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Rooms_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Rooms PRIMARY KEY CLUSTERED (RoomId),
        CONSTRAINT FK_Rooms_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_Rooms_RoomType CHECK (RoomType IN ('Class','Lab'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Rooms_Code' AND object_id = OBJECT_ID(N'CMS.Rooms'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Rooms_Code ON CMS.Rooms(TenantId, Code) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.TimetableEntries
      Purpose     : Weekly class timetable slots enforcing 3-way clash
                    prevention across Section, Faculty, and Room.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - EntryId        | INT IDENTITY(1,1) PK   | Surrogate primary key
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - SectionId      | INT NOT NULL FK        | References CMS.Sections
      - DayOfWeek      | TINYINT NOT NULL       | 1=Mon .. 6=Sat
      - PeriodId       | INT NOT NULL FK        | References CMS.Periods
      - CourseId       | INT NOT NULL FK        | References CMS.Courses
      - EmployeeId     | INT NOT NULL FK        | Assigned faculty
      - RoomId         | INT NOT NULL FK        | Assigned classroom/lab
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.TimetableEntries', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.TimetableEntries (
        EntryId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_TimetableEntries_TenantId DEFAULT 1,
        AcademicYearId INT NOT NULL,
        SectionId      INT NOT NULL,
        [DayOfWeek]    TINYINT NOT NULL,
        PeriodId       INT NOT NULL,
        CourseId       INT NOT NULL,
        EmployeeId     INT NOT NULL,
        RoomId         INT NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_TimetableEntries_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_TimetableEntries_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_TimetableEntries_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_TimetableEntries_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_TimetableEntries PRIMARY KEY CLUSTERED (EntryId),
        CONSTRAINT FK_TimetableEntries_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_TimetableEntries_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT FK_TimetableEntries_Sections_SectionId FOREIGN KEY (SectionId) REFERENCES CMS.Sections(SectionId),
        CONSTRAINT FK_TimetableEntries_Periods_PeriodId FOREIGN KEY (PeriodId) REFERENCES CMS.Periods(PeriodId),
        CONSTRAINT FK_TimetableEntries_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId),
        CONSTRAINT FK_TimetableEntries_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT FK_TimetableEntries_Rooms_RoomId FOREIGN KEY (RoomId) REFERENCES CMS.Rooms(RoomId),
        CONSTRAINT CK_TimetableEntries_DayOfWeek CHECK ([DayOfWeek] BETWEEN 1 AND 6)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_TT_Section' AND object_id = OBJECT_ID(N'CMS.TimetableEntries'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_TT_Section ON CMS.TimetableEntries(TenantId, AcademicYearId, SectionId, [DayOfWeek], PeriodId) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_TT_Faculty' AND object_id = OBJECT_ID(N'CMS.TimetableEntries'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_TT_Faculty ON CMS.TimetableEntries(TenantId, AcademicYearId, EmployeeId, [DayOfWeek], PeriodId) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_TT_Room' AND object_id = OBJECT_ID(N'CMS.TimetableEntries'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_TT_Room ON CMS.TimetableEntries(TenantId, AcademicYearId, RoomId, [DayOfWeek], PeriodId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Substitutions
      Purpose     : Records date-specific faculty substitutions when regular
                    faculty are on leave or unavailable.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - SubstitutionId       | INT IDENTITY(1,1) PK   | Surrogate primary key
      - EntryId              | INT NOT NULL FK        | References CMS.TimetableEntries
      - SubstitutionDate     | DATE NOT NULL          | Date of substitution
      - SubstituteEmployeeId | INT NOT NULL FK        | Covering CMS.Employees
      - Reason               | NVARCHAR(300) NOT NULL | Substitution reason
      - createdBy            | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt            | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy            | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt            | DATETIME2(0) NULL      | UTC last update timestamp
      - active               | BIT NOT NULL           | Record active status (1/0)
      - isDeleted            | BIT NOT NULL           | Soft delete flag (1/0)
      - logs                 | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId        | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion           | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Substitutions', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Substitutions (
        SubstitutionId       INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Substitutions_TenantId DEFAULT 1,
        EntryId              INT NOT NULL,
        SubstitutionDate     DATE NOT NULL,
        SubstituteEmployeeId INT NOT NULL,
        Reason               NVARCHAR(300) NOT NULL,
        createdBy            NVARCHAR(100) NOT NULL CONSTRAINT DF_Substitutions_createdBy DEFAULT N'anb',
        createdAt            DATETIME2(0) NOT NULL CONSTRAINT DF_Substitutions_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy            NVARCHAR(100) NULL,
        updatedAt            DATETIME2(0) NULL,
        active               BIT NOT NULL CONSTRAINT DF_Substitutions_active DEFAULT 1,
        isDeleted            BIT NOT NULL CONSTRAINT DF_Substitutions_isDeleted DEFAULT 0,
        logs                 NVARCHAR(MAX) NULL,
        correlationId        UNIQUEIDENTIFIER NULL,
        rowVersion           ROWVERSION NOT NULL,
        CONSTRAINT PK_Substitutions PRIMARY KEY CLUSTERED (SubstitutionId),
        CONSTRAINT FK_Substitutions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Substitutions_TimetableEntries_EntryId FOREIGN KEY (EntryId) REFERENCES CMS.TimetableEntries(EntryId),
        CONSTRAINT FK_Substitutions_Employees_SubEmployeeId FOREIGN KEY (SubstituteEmployeeId) REFERENCES CMS.Employees(EmployeeId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Substitutions_Entry_Date' AND object_id = OBJECT_ID(N'CMS.Substitutions'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Substitutions_Entry_Date ON CMS.Substitutions(TenantId, EntryId, SubstitutionDate) WHERE isDeleted = 0;
GO

/* ============================================================================
   7. ATTENDANCE DOMAIN (8 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.AttendanceSessions
      Purpose     : Header record for each class period attendance session,
                    preventing duplicate sessions for the same slot.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - SessionId        | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - AcademicYearId   | INT NOT NULL FK         | References CMS.AcademicYears
      - SectionId        | INT NOT NULL FK         | References CMS.Sections
      - CourseId         | INT NOT NULL FK         | References CMS.Courses
      - EmployeeId       | INT NOT NULL FK         | Faculty CMS.Employees
      - PeriodId         | INT NOT NULL FK         | References CMS.Periods
      - SessionDate      | DATE NOT NULL           | Date class was held
      - TimetableEntryId | INT NULL FK             | Optional TimetableEntries link
      - IsLocked         | BIT NOT NULL            | Edit window lock flag
      - createdBy        | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt        | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy        | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt        | DATETIME2(0) NULL       | UTC last update timestamp
      - active           | BIT NOT NULL            | Record active status (1/0)
      - isDeleted        | BIT NOT NULL            | Soft delete flag (1/0)
      - logs             | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId    | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion       | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.AttendanceSessions', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.AttendanceSessions (
        SessionId        BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_AttendanceSessions_TenantId DEFAULT 1,
        AcademicYearId   INT NOT NULL,
        SectionId        INT NOT NULL,
        CourseId         INT NOT NULL,
        EmployeeId       INT NOT NULL,
        PeriodId         INT NOT NULL,
        SessionDate      DATE NOT NULL,
        TimetableEntryId INT NULL,
        IsLocked         BIT NOT NULL CONSTRAINT DF_AttendanceSessions_IsLocked DEFAULT 0,
        createdBy        NVARCHAR(100) NOT NULL CONSTRAINT DF_AttendanceSessions_createdBy DEFAULT N'anb',
        createdAt        DATETIME2(0) NOT NULL CONSTRAINT DF_AttendanceSessions_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy        NVARCHAR(100) NULL,
        updatedAt        DATETIME2(0) NULL,
        active           BIT NOT NULL CONSTRAINT DF_AttendanceSessions_active DEFAULT 1,
        isDeleted        BIT NOT NULL CONSTRAINT DF_AttendanceSessions_isDeleted DEFAULT 0,
        logs             NVARCHAR(MAX) NULL,
        correlationId    UNIQUEIDENTIFIER NULL,
        rowVersion       ROWVERSION NOT NULL,
        CONSTRAINT PK_AttendanceSessions PRIMARY KEY CLUSTERED (SessionId),
        CONSTRAINT FK_AttendanceSessions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_AttendanceSessions_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT FK_AttendanceSessions_Sections_SectionId FOREIGN KEY (SectionId) REFERENCES CMS.Sections(SectionId),
        CONSTRAINT FK_AttendanceSessions_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId),
        CONSTRAINT FK_AttendanceSessions_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT FK_AttendanceSessions_Periods_PeriodId FOREIGN KEY (PeriodId) REFERENCES CMS.Periods(PeriodId),
        CONSTRAINT FK_AttendanceSessions_TimetableEntries_EntryId FOREIGN KEY (TimetableEntryId) REFERENCES CMS.TimetableEntries(EntryId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_AttendanceSessions_Unique' AND object_id = OBJECT_ID(N'CMS.AttendanceSessions'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_AttendanceSessions_Unique ON CMS.AttendanceSessions(TenantId, SectionId, CourseId, PeriodId, SessionDate) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AttendanceSessions_Lookup' AND object_id = OBJECT_ID(N'CMS.AttendanceSessions'))
    CREATE NONCLUSTERED INDEX IX_AttendanceSessions_Lookup ON CMS.AttendanceSessions(SectionId, CourseId, SessionDate) INCLUDE (IsLocked) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.AttendanceDetails
      Purpose     : Stores per-student attendance status (P/A/L/OD) for each
                    AttendanceSession.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - SessionId     | BIGINT NOT NULL PK/FK  | References CMS.AttendanceSessions
      - StudentId     | INT NOT NULL PK/FK     | References CMS.Students
      - Status        | CHAR(2) NOT NULL       | P=Present,A=Absent,L=Late,OD=OnDuty
      - Remarks       | NVARCHAR(200) NULL     | Optional faculty note
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.AttendanceDetails', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.AttendanceDetails (
        SessionId     BIGINT NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_AttendanceDetails_TenantId DEFAULT 1,
        StudentId     INT NOT NULL,
        Status        CHAR(2) NOT NULL,
        Remarks       NVARCHAR(200) NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_AttendanceDetails_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_AttendanceDetails_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_AttendanceDetails_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_AttendanceDetails_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_AttendanceDetails PRIMARY KEY CLUSTERED (SessionId, StudentId),
        CONSTRAINT FK_AttendanceDetails_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_AttendanceDetails_Sessions_SessionId FOREIGN KEY (SessionId) REFERENCES CMS.AttendanceSessions(SessionId),
        CONSTRAINT FK_AttendanceDetails_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT CK_AttendanceDetails_Status CHECK (Status IN ('P','A','L','OD'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AttendanceDetails_Student' AND object_id = OBJECT_ID(N'CMS.AttendanceDetails'))
    CREATE NONCLUSTERED INDEX IX_AttendanceDetails_Student ON CMS.AttendanceDetails(StudentId, SessionId) INCLUDE (Status);
GO

/* ============================================================================
   1. Table Name  : CMS.AttendanceEditRequests
      Purpose     : Tracks faculty requests to unlock/edit locked attendance
                    sessions after the 24-hour edit window expires.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - RequestId     | INT IDENTITY(1,1) PK   | Surrogate primary key
      - SessionId     | BIGINT NOT NULL FK     | References CMS.AttendanceSessions
      - RequestedBy   | INT NOT NULL FK        | Requester CMS.Users(UserId)
      - Reason        | NVARCHAR(500) NOT NULL | Edit justification
      - Status        | VARCHAR(20) NOT NULL   | Pending/Approved/Rejected
      - ApprovedBy    | INT NULL FK            | Approver CMS.Users(UserId)
      - DecisionOn    | DATETIME2(0) NULL      | UTC approval timestamp
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.AttendanceEditRequests', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.AttendanceEditRequests (
        RequestId     INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_AttendanceEditRequests_TenantId DEFAULT 1,
        SessionId     BIGINT NOT NULL,
        RequestedBy   INT NOT NULL,
        Reason        NVARCHAR(500) NOT NULL,
        Status        VARCHAR(20) NOT NULL CONSTRAINT DF_AttendanceEditRequests_Status DEFAULT 'Pending',
        ApprovedBy    INT NULL,
        DecisionOn    DATETIME2(0) NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_AttendanceEditRequests_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_AttendanceEditRequests_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_AttendanceEditRequests_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_AttendanceEditRequests_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_AttendanceEditRequests PRIMARY KEY CLUSTERED (RequestId),
        CONSTRAINT FK_AttendanceEditRequests_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_AttendanceEditRequests_Sessions_SessionId FOREIGN KEY (SessionId) REFERENCES CMS.AttendanceSessions(SessionId),
        CONSTRAINT FK_AttendanceEditRequests_Users_RequestedBy FOREIGN KEY (RequestedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT FK_AttendanceEditRequests_Users_ApprovedBy FOREIGN KEY (ApprovedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_AttendanceEditRequests_Status CHECK (Status IN ('Pending','Approved','Rejected'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AttendanceEditRequests_Session_Status' AND object_id = OBJECT_ID(N'CMS.AttendanceEditRequests'))
    CREATE NONCLUSTERED INDEX IX_AttendanceEditRequests_Session_Status ON CMS.AttendanceEditRequests(SessionId, Status) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.AttendanceAlerts
      Purpose     : Logs triggered below-threshold (<75%) attendance alerts
                    for students and courses.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - AlertId          | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - StudentId        | INT NOT NULL FK         | References CMS.Students
      - CourseId         | INT NOT NULL FK         | References CMS.Courses
      - RecordedPercent  | DECIMAL(5,2) NOT NULL   | Computed attendance %
      - ThresholdPercent | DECIMAL(5,2) NOT NULL   | Configured threshold %
      - NotifiedOn       | DATETIME2(0) NOT NULL   | UTC alert generated time
      - createdBy        | NVARCHAR(100) NOT NULL  | Username/system creating row
      - createdAt        | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy        | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt        | DATETIME2(0) NULL       | UTC last update timestamp
      - active           | BIT NOT NULL            | Record active status (1/0)
      - isDeleted        | BIT NOT NULL            | Soft delete flag (1/0)
      - logs             | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId    | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion       | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.AttendanceAlerts', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.AttendanceAlerts (
        AlertId          BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_AttendanceAlerts_TenantId DEFAULT 1,
        StudentId        INT NOT NULL,
        CourseId         INT NOT NULL,
        RecordedPercent  DECIMAL(5,2) NOT NULL,
        ThresholdPercent DECIMAL(5,2) NOT NULL,
        NotifiedOn       DATETIME2(0) NOT NULL CONSTRAINT DF_AttendanceAlerts_NotifiedOn DEFAULT SYSUTCDATETIME(),
        createdBy        NVARCHAR(100) NOT NULL CONSTRAINT DF_AttendanceAlerts_createdBy DEFAULT N'anb',
        createdAt        DATETIME2(0) NOT NULL CONSTRAINT DF_AttendanceAlerts_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy        NVARCHAR(100) NULL,
        updatedAt        DATETIME2(0) NULL,
        active           BIT NOT NULL CONSTRAINT DF_AttendanceAlerts_active DEFAULT 1,
        isDeleted        BIT NOT NULL CONSTRAINT DF_AttendanceAlerts_isDeleted DEFAULT 0,
        logs             NVARCHAR(MAX) NULL,
        correlationId    UNIQUEIDENTIFIER NULL,
        rowVersion       ROWVERSION NOT NULL,
        CONSTRAINT PK_AttendanceAlerts PRIMARY KEY CLUSTERED (AlertId),
        CONSTRAINT FK_AttendanceAlerts_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_AttendanceAlerts_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_AttendanceAlerts_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AttendanceAlerts_Student_Course' AND object_id = OBJECT_ID(N'CMS.AttendanceAlerts'))
    CREATE NONCLUSTERED INDEX IX_AttendanceAlerts_Student_Course ON CMS.AttendanceAlerts(StudentId, CourseId, NotifiedOn DESC) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.AttendanceCondonations
      Purpose     : Stores medical/official attendance shortage condonation
                    requests and HOD/Principal approvals (FR-ATT-05).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - CondonationId     | INT IDENTITY(1,1) PK   | Surrogate primary key
      - StudentId         | INT NOT NULL FK        | References CMS.Students
      - AcademicYearId    | INT NOT NULL FK        | References CMS.AcademicYears
      - SemesterNo        | TINYINT NOT NULL       | Target semester
      - CourseId          | INT NULL FK            | CourseId or NULL=overall sem
      - RecordedPercent   | DECIMAL(5,2) NOT NULL  | Actual attendance %
      - CondonedPercent   | DECIMAL(5,2) NOT NULL  | Approved effective %
      - Reason            | NVARCHAR(500) NOT NULL | Medical/official reason
      - SupportingDocPath | NVARCHAR(500) NULL     | Proof certificate path
      - Status            | VARCHAR(20) NOT NULL   | Pending/Approved/Rejected
      - RequestedBy       | INT NOT NULL FK        | Requester CMS.Users(UserId)
      - ApprovedBy        | INT NULL FK            | Approver CMS.Users(UserId)
      - DecisionOn        | DATETIME2(0) NULL      | UTC approval timestamp
      - Remarks           | NVARCHAR(500) NULL     | Approver remarks
      - createdBy         | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt         | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy         | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt         | DATETIME2(0) NULL      | UTC last update timestamp
      - active            | BIT NOT NULL           | Record active status (1/0)
      - isDeleted         | BIT NOT NULL           | Soft delete flag (1/0)
      - logs              | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId     | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion        | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.AttendanceCondonations', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.AttendanceCondonations (
        CondonationId     INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_AttendanceCondonations_TenantId DEFAULT 1,
        StudentId         INT NOT NULL,
        AcademicYearId    INT NOT NULL,
        SemesterNo        TINYINT NOT NULL,
        CourseId          INT NULL,
        RecordedPercent   DECIMAL(5,2) NOT NULL,
        CondonedPercent   DECIMAL(5,2) NOT NULL,
        Reason            NVARCHAR(500) NOT NULL,
        SupportingDocPath NVARCHAR(500) NULL,
        Status            VARCHAR(20) NOT NULL CONSTRAINT DF_AttendanceCondonations_Status DEFAULT 'Pending',
        RequestedBy       INT NOT NULL,
        ApprovedBy        INT NULL,
        DecisionOn        DATETIME2(0) NULL,
        Remarks           NVARCHAR(500) NULL,
        createdBy         NVARCHAR(100) NOT NULL CONSTRAINT DF_AttendanceCondonations_createdBy DEFAULT N'anb',
        createdAt         DATETIME2(0) NOT NULL CONSTRAINT DF_AttendanceCondonations_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy         NVARCHAR(100) NULL,
        updatedAt         DATETIME2(0) NULL,
        active            BIT NOT NULL CONSTRAINT DF_AttendanceCondonations_active DEFAULT 1,
        isDeleted         BIT NOT NULL CONSTRAINT DF_AttendanceCondonations_isDeleted DEFAULT 0,
        logs              NVARCHAR(MAX) NULL,
        correlationId     UNIQUEIDENTIFIER NULL,
        rowVersion        ROWVERSION NOT NULL,
        CONSTRAINT PK_AttendanceCondonations PRIMARY KEY CLUSTERED (CondonationId),
        CONSTRAINT FK_AttendanceCondonations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_AttendanceCondonations_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_AttendanceCondonations_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT FK_AttendanceCondonations_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId),
        CONSTRAINT FK_AttendanceCondonations_Users_RequestedBy FOREIGN KEY (RequestedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT FK_AttendanceCondonations_Users_ApprovedBy FOREIGN KEY (ApprovedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_AttendanceCondonations_CondonedPercent CHECK (CondonedPercent > 0 AND CondonedPercent <= 100),
        CONSTRAINT CK_AttendanceCondonations_Status CHECK (Status IN ('Pending','Approved','Rejected'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_AttendanceCondonations_Course' AND object_id = OBJECT_ID(N'CMS.AttendanceCondonations'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_AttendanceCondonations_Course ON CMS.AttendanceCondonations(TenantId, StudentId, AcademicYearId, SemesterNo, CourseId) WHERE CourseId IS NOT NULL AND Status = 'Approved' AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_AttendanceCondonations_Overall' AND object_id = OBJECT_ID(N'CMS.AttendanceCondonations'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_AttendanceCondonations_Overall ON CMS.AttendanceCondonations(TenantId, StudentId, AcademicYearId, SemesterNo) WHERE CourseId IS NULL AND Status = 'Approved' AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AttendanceCondonations_Lookup' AND object_id = OBJECT_ID(N'CMS.AttendanceCondonations'))
    CREATE NONCLUSTERED INDEX IX_AttendanceCondonations_Lookup ON CMS.AttendanceCondonations(StudentId, AcademicYearId, SemesterNo, Status) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.BiometricSyncLogs
      Purpose     : Append-only audit log of staff biometric device/CSV sync
                    batches and watermarks (FR-ATT-06).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - SyncLogId               | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - DeviceId                | NVARCHAR(50) NOT NULL   | Biometric device ID
      - SourceType              | VARCHAR(20) NOT NULL    | CsvUpload/DbPoll/PushApi
      - BatchRef                | NVARCHAR(100) NOT NULL  | Idempotent batch reference
      - WatermarkTimestamp      | DATETIME2(0) NULL       | Last punch watermark UTC
      - RecordsRead             | INT NOT NULL            | Total punches read
      - RecordsInserted         | INT NOT NULL            | New rows inserted
      - RecordsSkippedDuplicate | INT NOT NULL            | Duplicate rows skipped
      - RecordsFailed           | INT NOT NULL            | Failed/unmatched rows
      - Status                  | VARCHAR(20) NOT NULL    | Started/Completed/PartialSuccess/Failed
      - ErrorSummary            | NVARCHAR(MAX) NULL      | Failure summary details
      - SyncedOn                | DATETIME2(0) NOT NULL   | UTC sync timestamp
      - createdBy               | NVARCHAR(100) NOT NULL  | Username/worker creating row
      - createdAt               | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy               | NVARCHAR(100) NULL      | Reserved (append-only table)
      - updatedAt               | DATETIME2(0) NULL       | Reserved (append-only table)
      - active                  | BIT NOT NULL            | Record active status (1/0)
      - isDeleted               | BIT NOT NULL            | Reserved (never soft-deleted)
      - logs                    | NVARCHAR(MAX) NULL      | Additional sync notes
      - correlationId           | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion              | ROWVERSION NOT NULL     | Concurrency stamp
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.BiometricSyncLogs', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.BiometricSyncLogs (
        SyncLogId               BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_BiometricSyncLogs_TenantId DEFAULT 1,
        DeviceId                NVARCHAR(50) NOT NULL,
        SourceType              VARCHAR(20) NOT NULL,
        BatchRef                NVARCHAR(100) NOT NULL,
        WatermarkTimestamp      DATETIME2(0) NULL,
        RecordsRead             INT NOT NULL CONSTRAINT DF_BiometricSyncLogs_Read DEFAULT 0,
        RecordsInserted         INT NOT NULL CONSTRAINT DF_BiometricSyncLogs_Ins DEFAULT 0,
        RecordsSkippedDuplicate INT NOT NULL CONSTRAINT DF_BiometricSyncLogs_Skip DEFAULT 0,
        RecordsFailed           INT NOT NULL CONSTRAINT DF_BiometricSyncLogs_Fail DEFAULT 0,
        Status                  VARCHAR(20) NOT NULL,
        ErrorSummary            NVARCHAR(MAX) NULL,
        SyncedOn                DATETIME2(0) NOT NULL CONSTRAINT DF_BiometricSyncLogs_SyncedOn DEFAULT SYSUTCDATETIME(),
        createdBy               NVARCHAR(100) NOT NULL CONSTRAINT DF_BiometricSyncLogs_createdBy DEFAULT N'anb',
        createdAt               DATETIME2(0) NOT NULL CONSTRAINT DF_BiometricSyncLogs_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy               NVARCHAR(100) NULL,
        updatedAt               DATETIME2(0) NULL,
        active                  BIT NOT NULL CONSTRAINT DF_BiometricSyncLogs_active DEFAULT 1,
        isDeleted               BIT NOT NULL CONSTRAINT DF_BiometricSyncLogs_isDeleted DEFAULT 0,
        logs                    NVARCHAR(MAX) NULL,
        correlationId           UNIQUEIDENTIFIER NULL,
        rowVersion              ROWVERSION NOT NULL,
        CONSTRAINT PK_BiometricSyncLogs PRIMARY KEY CLUSTERED (SyncLogId),
        CONSTRAINT FK_BiometricSyncLogs_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_BiometricSyncLogs_SourceType CHECK (SourceType IN ('CsvUpload','DbPoll','PushApi')),
        CONSTRAINT CK_BiometricSyncLogs_Status CHECK (Status IN ('Started','Completed','PartialSuccess','Failed'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_BiometricSyncLogs_Device_Time' AND object_id = OBJECT_ID(N'CMS.BiometricSyncLogs'))
    CREATE NONCLUSTERED INDEX IX_BiometricSyncLogs_Device_Time ON CMS.BiometricSyncLogs(DeviceId, SyncedOn DESC);
GO

/* ============================================================================
   1. Table Name  : CMS.EmployeeAttendance
      Purpose     : Daily staff attendance register populated from biometric
                    sync, manual CSV, or approved leave sync (FR-ATT-06).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - EmployeeAttendanceId | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - EmployeeId           | INT NOT NULL FK         | References CMS.Employees
      - AttendanceDate       | DATE NOT NULL           | Calendar attendance date
      - InTime               | DATETIME2(0) NULL       | First check-in timestamp
      - OutTime              | DATETIME2(0) NULL       | Last check-out timestamp
      - WorkMinutes          | INT PERSISTED COMPUTED  | Minutes between In/Out
      - Status               | VARCHAR(15) NOT NULL    | Present/Absent/HalfDay/OnLeave/Holiday/WeekOff
      - Source               | VARCHAR(20) NOT NULL    | Biometric/ManualCsv/LeaveSync
      - DeviceId             | NVARCHAR(50) NULL       | Source biometric device ID
      - LastSyncLogId        | BIGINT NULL FK          | References CMS.BiometricSyncLogs
      - createdBy            | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt            | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy            | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt            | DATETIME2(0) NULL       | UTC last update timestamp
      - active               | BIT NOT NULL            | Record active status (1/0)
      - isDeleted            | BIT NOT NULL            | Soft delete flag (1/0)
      - logs                 | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId        | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion           | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.EmployeeAttendance', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.EmployeeAttendance (
        EmployeeAttendanceId BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_EmployeeAttendance_TenantId DEFAULT 1,
        EmployeeId           INT NOT NULL,
        AttendanceDate       DATE NOT NULL,
        InTime               DATETIME2(0) NULL,
        OutTime              DATETIME2(0) NULL,
        WorkMinutes          AS DATEDIFF(MINUTE, InTime, OutTime) PERSISTED,
        Status               VARCHAR(15) NOT NULL,
        [Source]             VARCHAR(20) NOT NULL,
        DeviceId             NVARCHAR(50) NULL,
        LastSyncLogId        BIGINT NULL,
        createdBy            NVARCHAR(100) NOT NULL CONSTRAINT DF_EmployeeAttendance_createdBy DEFAULT N'anb',
        createdAt            DATETIME2(0) NOT NULL CONSTRAINT DF_EmployeeAttendance_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy            NVARCHAR(100) NULL,
        updatedAt            DATETIME2(0) NULL,
        active               BIT NOT NULL CONSTRAINT DF_EmployeeAttendance_active DEFAULT 1,
        isDeleted            BIT NOT NULL CONSTRAINT DF_EmployeeAttendance_isDeleted DEFAULT 0,
        logs                 NVARCHAR(MAX) NULL,
        correlationId        UNIQUEIDENTIFIER NULL,
        rowVersion           ROWVERSION NOT NULL,
        CONSTRAINT PK_EmployeeAttendance PRIMARY KEY CLUSTERED (EmployeeAttendanceId),
        CONSTRAINT FK_EmployeeAttendance_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_EmployeeAttendance_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT FK_EmployeeAttendance_BiometricSyncLogs_SyncLogId FOREIGN KEY (LastSyncLogId) REFERENCES CMS.BiometricSyncLogs(SyncLogId),
        CONSTRAINT CK_EmployeeAttendance_Status CHECK (Status IN ('Present','Absent','HalfDay','OnLeave','Holiday','WeekOff')),
        CONSTRAINT CK_EmployeeAttendance_Source CHECK ([Source] IN ('Biometric','ManualCsv','LeaveSync'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_EmployeeAttendance_Emp_Date' AND object_id = OBJECT_ID(N'CMS.EmployeeAttendance'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_EmployeeAttendance_Emp_Date ON CMS.EmployeeAttendance(TenantId, EmployeeId, AttendanceDate) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_EmployeeAttendance_Date' AND object_id = OBJECT_ID(N'CMS.EmployeeAttendance'))
    CREATE NONCLUSTERED INDEX IX_EmployeeAttendance_Date ON CMS.EmployeeAttendance(AttendanceDate) INCLUDE (EmployeeId, Status, WorkMinutes) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.BiometricRawPunches
      Purpose     : Optional staging table for raw biometric punch events
                    prior to daily IN/OUT rollup into EmployeeAttendance.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - PunchId            | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - DeviceId           | NVARCHAR(50) NOT NULL   | Biometric terminal ID
      - DeviceEmployeeCode | NVARCHAR(50) NOT NULL   | Raw employee badge code
      - EmployeeId         | INT NULL FK             | Resolved CMS.Employees
      - PunchTime          | DATETIME2(0) NOT NULL   | Raw punch timestamp
      - SyncLogId          | BIGINT NOT NULL FK      | References CMS.BiometricSyncLogs
      - createdBy          | NVARCHAR(100) NOT NULL  | Username/worker creating row
      - createdAt          | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy          | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt          | DATETIME2(0) NULL       | UTC last update timestamp
      - active             | BIT NOT NULL            | Record active status (1/0)
      - isDeleted          | BIT NOT NULL            | Soft delete flag (1/0)
      - logs               | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId      | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion         | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.BiometricRawPunches', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.BiometricRawPunches (
        PunchId            BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_BiometricRawPunches_TenantId DEFAULT 1,
        DeviceId           NVARCHAR(50) NOT NULL,
        DeviceEmployeeCode NVARCHAR(50) NOT NULL,
        EmployeeId         INT NULL,
        PunchTime          DATETIME2(0) NOT NULL,
        SyncLogId          BIGINT NOT NULL,
        createdBy          NVARCHAR(100) NOT NULL CONSTRAINT DF_BiometricRawPunches_createdBy DEFAULT N'anb',
        createdAt          DATETIME2(0) NOT NULL CONSTRAINT DF_BiometricRawPunches_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy          NVARCHAR(100) NULL,
        updatedAt          DATETIME2(0) NULL,
        active             BIT NOT NULL CONSTRAINT DF_BiometricRawPunches_active DEFAULT 1,
        isDeleted          BIT NOT NULL CONSTRAINT DF_BiometricRawPunches_isDeleted DEFAULT 0,
        logs               NVARCHAR(MAX) NULL,
        correlationId      UNIQUEIDENTIFIER NULL,
        rowVersion         ROWVERSION NOT NULL,
        CONSTRAINT PK_BiometricRawPunches PRIMARY KEY CLUSTERED (PunchId),
        CONSTRAINT FK_BiometricRawPunches_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_BiometricRawPunches_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT FK_BiometricRawPunches_BiometricSyncLogs_SyncLogId FOREIGN KEY (SyncLogId) REFERENCES CMS.BiometricSyncLogs(SyncLogId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_BiometricRawPunches_Device_Emp_Time' AND object_id = OBJECT_ID(N'CMS.BiometricRawPunches'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_BiometricRawPunches_Device_Emp_Time ON CMS.BiometricRawPunches(TenantId, DeviceId, DeviceEmployeeCode, PunchTime);
GO

/* ============================================================================
   8. EXAMINATIONS & RESULTS DOMAIN (8 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.ExamTypes
      Purpose     : Master catalog of exam components (Internal, MidTerm,
                    Practical, SemesterEnd) and result weightages.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ExamTypeId       | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Name             | NVARCHAR(60) NOT NULL  | Exam type label
      - Category         | VARCHAR(20) NOT NULL   | Internal/MidTerm/Practical/SemesterEnd
      - WeightagePercent | DECIMAL(5,2) NOT NULL  | Contribution weight (0..100]
      - createdBy        | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt        | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy        | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt        | DATETIME2(0) NULL      | UTC last update timestamp
      - active           | BIT NOT NULL           | Record active status (1/0)
      - isDeleted        | BIT NOT NULL           | Soft delete flag (1/0)
      - logs             | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId    | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion       | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.ExamTypes', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.ExamTypes (
        ExamTypeId       INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_ExamTypes_TenantId DEFAULT 1,
        Name             NVARCHAR(60) NOT NULL,
        Category         VARCHAR(20) NOT NULL,
        WeightagePercent DECIMAL(5,2) NOT NULL,
        createdBy        NVARCHAR(100) NOT NULL CONSTRAINT DF_ExamTypes_createdBy DEFAULT N'anb',
        createdAt        DATETIME2(0) NOT NULL CONSTRAINT DF_ExamTypes_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy        NVARCHAR(100) NULL,
        updatedAt        DATETIME2(0) NULL,
        active           BIT NOT NULL CONSTRAINT DF_ExamTypes_active DEFAULT 1,
        isDeleted        BIT NOT NULL CONSTRAINT DF_ExamTypes_isDeleted DEFAULT 0,
        logs             NVARCHAR(MAX) NULL,
        correlationId    UNIQUEIDENTIFIER NULL,
        rowVersion       ROWVERSION NOT NULL,
        CONSTRAINT PK_ExamTypes PRIMARY KEY CLUSTERED (ExamTypeId),
        CONSTRAINT FK_ExamTypes_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_ExamTypes_Category CHECK (Category IN ('Internal','MidTerm','Practical','SemesterEnd')),
        CONSTRAINT CK_ExamTypes_Weightage CHECK (WeightagePercent > 0 AND WeightagePercent <= 100)
    );
END
GO

/* ============================================================================
   1. Table Name  : CMS.Exams
      Purpose     : Exam cycle header per academic year, semester, and program
                    tracking lifecycle status through publication.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ExamId         | INT IDENTITY(1,1) PK   | Surrogate primary key
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - SemesterNo     | TINYINT NOT NULL       | Target semester
      - ProgramId      | INT NOT NULL FK        | References CMS.Programs
      - Name           | NVARCHAR(120) NOT NULL | Examination title
      - Status         | VARCHAR(20) NOT NULL   | Draft/Scheduled/MarksOpen/MarksLocked/Processed/Published
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Exams', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Exams (
        ExamId         INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Exams_TenantId DEFAULT 1,
        AcademicYearId INT NOT NULL,
        SemesterNo     TINYINT NOT NULL,
        ProgramId      INT NOT NULL,
        Name           NVARCHAR(120) NOT NULL,
        Status         VARCHAR(20) NOT NULL CONSTRAINT DF_Exams_Status DEFAULT 'Draft',
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_Exams_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_Exams_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_Exams_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_Exams_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_Exams PRIMARY KEY CLUSTERED (ExamId),
        CONSTRAINT FK_Exams_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Exams_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT FK_Exams_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId),
        CONSTRAINT CK_Exams_Status CHECK (Status IN ('Draft','Scheduled','MarksOpen','MarksLocked','Processed','Published'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Exams_Program_Year_Sem' AND object_id = OBJECT_ID(N'CMS.Exams'))
    CREATE NONCLUSTERED INDEX IX_Exams_Program_Year_Sem ON CMS.Exams(ProgramId, AcademicYearId, SemesterNo) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.ExamSchedules
      Purpose     : Date/time/room/invigilator timetable and MaxMarks definition
                    for each course and exam type within an Exam.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ScheduleId            | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ExamId                | INT NOT NULL FK        | References CMS.Exams
      - CourseId              | INT NOT NULL FK        | References CMS.Courses
      - ExamTypeId            | INT NOT NULL FK        | References CMS.ExamTypes
      - ExamDate              | DATE NOT NULL          | Scheduled exam date
      - StartTime             | TIME(0) NOT NULL       | Exam start time
      - EndTime               | TIME(0) NOT NULL       | Exam end time
      - MaxMarks              | DECIMAL(6,2) NOT NULL  | Maximum obtainable marks
      - RoomId                | INT NULL FK            | Exam hall CMS.Rooms
      - InvigilatorEmployeeId | INT NULL FK            | Assigned invigilator
      - createdBy             | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt             | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy             | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt             | DATETIME2(0) NULL      | UTC last update timestamp
      - active                | BIT NOT NULL           | Record active status (1/0)
      - isDeleted             | BIT NOT NULL           | Soft delete flag (1/0)
      - logs                  | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId         | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion            | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.ExamSchedules', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.ExamSchedules (
        ScheduleId            INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_ExamSchedules_TenantId DEFAULT 1,
        ExamId                INT NOT NULL,
        CourseId              INT NOT NULL,
        ExamTypeId            INT NOT NULL,
        ExamDate              DATE NOT NULL,
        StartTime             TIME(0) NOT NULL,
        EndTime               TIME(0) NOT NULL,
        MaxMarks              DECIMAL(6,2) NOT NULL,
        RoomId                INT NULL,
        InvigilatorEmployeeId INT NULL,
        createdBy             NVARCHAR(100) NOT NULL CONSTRAINT DF_ExamSchedules_createdBy DEFAULT N'anb',
        createdAt             DATETIME2(0) NOT NULL CONSTRAINT DF_ExamSchedules_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy             NVARCHAR(100) NULL,
        updatedAt             DATETIME2(0) NULL,
        active                BIT NOT NULL CONSTRAINT DF_ExamSchedules_active DEFAULT 1,
        isDeleted             BIT NOT NULL CONSTRAINT DF_ExamSchedules_isDeleted DEFAULT 0,
        logs                  NVARCHAR(MAX) NULL,
        correlationId         UNIQUEIDENTIFIER NULL,
        rowVersion            ROWVERSION NOT NULL,
        CONSTRAINT PK_ExamSchedules PRIMARY KEY CLUSTERED (ScheduleId),
        CONSTRAINT FK_ExamSchedules_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_ExamSchedules_Exams_ExamId FOREIGN KEY (ExamId) REFERENCES CMS.Exams(ExamId),
        CONSTRAINT FK_ExamSchedules_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId),
        CONSTRAINT FK_ExamSchedules_ExamTypes_ExamTypeId FOREIGN KEY (ExamTypeId) REFERENCES CMS.ExamTypes(ExamTypeId),
        CONSTRAINT FK_ExamSchedules_Rooms_RoomId FOREIGN KEY (RoomId) REFERENCES CMS.Rooms(RoomId),
        CONSTRAINT FK_ExamSchedules_Employees_InvigilatorId FOREIGN KEY (InvigilatorEmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT CK_ExamSchedules_MaxMarks CHECK (MaxMarks > 0),
        CONSTRAINT CK_ExamSchedules_Times CHECK (EndTime > StartTime)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_ExamSchedules' AND object_id = OBJECT_ID(N'CMS.ExamSchedules'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_ExamSchedules ON CMS.ExamSchedules(TenantId, ExamId, CourseId, ExamTypeId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.HallTickets
      Purpose     : Stores generated exam admit cards and eligibility hold
                    reasons (attendance shortage / unpaid fee dues).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - HallTicketId   | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ExamId         | INT NOT NULL FK        | References CMS.Exams
      - StudentId      | INT NOT NULL FK        | References CMS.Students
      - HallTicketNo   | NVARCHAR(30) NOT NULL  | Generated Seq_HallTicketNo
      - IsEligible     | BIT NOT NULL           | 1=Issued, 0=Withheld
      - WithheldReason | NVARCHAR(300) NULL     | Hold reason if ineligible
      - GeneratedOn    | DATETIME2(0) NOT NULL  | UTC generation timestamp
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.HallTickets', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.HallTickets (
        HallTicketId   INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_HallTickets_TenantId DEFAULT 1,
        ExamId         INT NOT NULL,
        StudentId      INT NOT NULL,
        HallTicketNo   NVARCHAR(30) NOT NULL,
        IsEligible     BIT NOT NULL,
        WithheldReason NVARCHAR(300) NULL,
        GeneratedOn    DATETIME2(0) NOT NULL CONSTRAINT DF_HallTickets_GeneratedOn DEFAULT SYSUTCDATETIME(),
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_HallTickets_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_HallTickets_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_HallTickets_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_HallTickets_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_HallTickets PRIMARY KEY CLUSTERED (HallTicketId),
        CONSTRAINT FK_HallTickets_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_HallTickets_Exams_ExamId FOREIGN KEY (ExamId) REFERENCES CMS.Exams(ExamId),
        CONSTRAINT FK_HallTickets_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_HallTickets_No' AND object_id = OBJECT_ID(N'CMS.HallTickets'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_HallTickets_No ON CMS.HallTickets(TenantId, HallTicketNo) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_HallTickets_Exam_Student' AND object_id = OBJECT_ID(N'CMS.HallTickets'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_HallTickets_Exam_Student ON CMS.HallTickets(TenantId, ExamId, StudentId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Marks
      Purpose     : Stores per-student exam component marks, absent/malpractice
                    flags, lock state, and approval metadata.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - MarkId         | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - ExamId         | INT NOT NULL FK         | References CMS.Exams
      - CourseId       | INT NOT NULL FK         | References CMS.Courses
      - ExamTypeId     | INT NOT NULL FK         | References CMS.ExamTypes
      - ExamScheduleId | INT NULL FK             | References CMS.ExamSchedules
      - StudentId      | INT NOT NULL FK         | References CMS.Students
      - MarksObtained  | DECIMAL(6,2) NULL       | Raw marks scored
      - IsAbsent       | BIT NOT NULL            | Absent flag
      - IsMalpractice  | BIT NOT NULL            | Unfair means / malpractice flag
      - IsLocked       | BIT NOT NULL            | Marks finalized/locked flag
      - EnteredBy      | INT NULL FK             | Faculty CMS.Users(UserId)
      - EnteredOn      | DATETIME2(0) NULL       | UTC entry timestamp
      - ApprovedBy     | INT NULL FK             | Approver CMS.Users(UserId)
      - ApprovedOn     | DATETIME2(0) NULL       | UTC approval timestamp
      - createdBy      | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt      | DATETIME2(0) NULL       | UTC last update timestamp
      - active         | BIT NOT NULL            | Record active status (1/0)
      - isDeleted      | BIT NOT NULL            | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Marks', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Marks (
        MarkId         BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Marks_TenantId DEFAULT 1,
        ExamId         INT NOT NULL,
        CourseId       INT NOT NULL,
        ExamTypeId     INT NOT NULL,
        ExamScheduleId INT NULL,
        StudentId      INT NOT NULL,
        MarksObtained  DECIMAL(6,2) NULL,
        IsAbsent       BIT NOT NULL CONSTRAINT DF_Marks_IsAbsent DEFAULT 0,
        IsMalpractice  BIT NOT NULL CONSTRAINT DF_Marks_IsMalpractice DEFAULT 0,
        IsLocked       BIT NOT NULL CONSTRAINT DF_Marks_IsLocked DEFAULT 0,
        EnteredBy      INT NULL,
        EnteredOn      DATETIME2(0) NULL,
        ApprovedBy     INT NULL,
        ApprovedOn     DATETIME2(0) NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_Marks_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_Marks_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_Marks_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_Marks_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_Marks PRIMARY KEY CLUSTERED (MarkId),
        CONSTRAINT FK_Marks_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Marks_Exams_ExamId FOREIGN KEY (ExamId) REFERENCES CMS.Exams(ExamId),
        CONSTRAINT FK_Marks_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId),
        CONSTRAINT FK_Marks_ExamTypes_ExamTypeId FOREIGN KEY (ExamTypeId) REFERENCES CMS.ExamTypes(ExamTypeId),
        CONSTRAINT FK_Marks_ExamSchedules_ScheduleId FOREIGN KEY (ExamScheduleId) REFERENCES CMS.ExamSchedules(ScheduleId),
        CONSTRAINT FK_Marks_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_Marks_Users_EnteredBy FOREIGN KEY (EnteredBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT FK_Marks_Users_ApprovedBy FOREIGN KEY (ApprovedBy) REFERENCES CMS.Users(UserId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Marks_Composite' AND object_id = OBJECT_ID(N'CMS.Marks'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Marks_Composite ON CMS.Marks(TenantId, ExamId, CourseId, ExamTypeId, StudentId) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Marks_Student' AND object_id = OBJECT_ID(N'CMS.Marks'))
    CREATE NONCLUSTERED INDEX IX_Marks_Student ON CMS.Marks(StudentId, ExamId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Results
      Purpose     : Stores compiled semester results, SGPA, CGPA, backlog count,
                    and publication timestamp per student and exam.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ResultId      | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ExamId        | INT NOT NULL FK        | References CMS.Exams
      - StudentId     | INT NOT NULL FK        | References CMS.Students
      - TotalMarks    | DECIMAL(8,2) NOT NULL  | Aggregate marks scored
      - Percentage    | DECIMAL(5,2) NOT NULL  | Aggregate percentage
      - Sgpa          | DECIMAL(4,2) NOT NULL  | Semester GPA
      - Cgpa          | DECIMAL(4,2) NOT NULL  | Cumulative GPA
      - ResultStatus  | VARCHAR(15) NOT NULL   | Pass/Fail/Withheld
      - BacklogCount  | INT NOT NULL           | Count of failed subjects
      - PublishedOn   | DATETIME2(0) NULL      | UTC publication timestamp
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Results', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Results (
        ResultId      INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Results_TenantId DEFAULT 1,
        ExamId        INT NOT NULL,
        StudentId     INT NOT NULL,
        TotalMarks    DECIMAL(8,2) NOT NULL,
        [Percentage]  DECIMAL(5,2) NOT NULL,
        Sgpa          DECIMAL(4,2) NOT NULL,
        Cgpa          DECIMAL(4,2) NOT NULL,
        ResultStatus  VARCHAR(15) NOT NULL,
        BacklogCount  INT NOT NULL CONSTRAINT DF_Results_BacklogCount DEFAULT 0,
        PublishedOn   DATETIME2(0) NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Results_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Results_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Results_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Results_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Results PRIMARY KEY CLUSTERED (ResultId),
        CONSTRAINT FK_Results_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Results_Exams_ExamId FOREIGN KEY (ExamId) REFERENCES CMS.Exams(ExamId),
        CONSTRAINT FK_Results_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT CK_Results_ResultStatus CHECK (ResultStatus IN ('Pass','Fail','Withheld'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Results_Exam_Student' AND object_id = OBJECT_ID(N'CMS.Results'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Results_Exam_Student ON CMS.Results(TenantId, ExamId, StudentId) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Results_Student' AND object_id = OBJECT_ID(N'CMS.Results'))
    CREATE NONCLUSTERED INDEX IX_Results_Student ON CMS.Results(StudentId, ExamId) INCLUDE (Sgpa, Cgpa, ResultStatus) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.ResultDetails
      Purpose     : Course-wise breakdown of marks, grades, and grade points
                    under each student Result header.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ResultDetailId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ResultId       | INT NOT NULL FK        | References CMS.Results
      - CourseId       | INT NOT NULL FK        | References CMS.Courses
      - Credits        | DECIMAL(4,1) NOT NULL  | Course credits snapshot
      - InternalMarks  | DECIMAL(6,2) NOT NULL  | Compiled internal marks
      - ExternalMarks  | DECIMAL(6,2) NOT NULL  | Compiled external marks
      - TotalMarks     | DECIMAL(6,2) NOT NULL  | Combined course total
      - Grade          | NVARCHAR(4) NOT NULL   | Awarded letter grade
      - GradePoint     | DECIMAL(4,2) NOT NULL  | Awarded grade points
      - IsPass         | BIT NOT NULL           | Course pass indicator
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.ResultDetails', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.ResultDetails (
        ResultDetailId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_ResultDetails_TenantId DEFAULT 1,
        ResultId       INT NOT NULL,
        CourseId       INT NOT NULL,
        Credits        DECIMAL(4,1) NOT NULL,
        InternalMarks  DECIMAL(6,2) NOT NULL CONSTRAINT DF_ResultDetails_InternalMarks DEFAULT 0,
        ExternalMarks  DECIMAL(6,2) NOT NULL CONSTRAINT DF_ResultDetails_ExternalMarks DEFAULT 0,
        TotalMarks     DECIMAL(6,2) NOT NULL,
        Grade          NVARCHAR(4) NOT NULL,
        GradePoint     DECIMAL(4,2) NOT NULL,
        IsPass         BIT NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_ResultDetails_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_ResultDetails_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_ResultDetails_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_ResultDetails_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_ResultDetails PRIMARY KEY CLUSTERED (ResultDetailId),
        CONSTRAINT FK_ResultDetails_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_ResultDetails_Results_ResultId FOREIGN KEY (ResultId) REFERENCES CMS.Results(ResultId),
        CONSTRAINT FK_ResultDetails_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ResultDetails_ResultId' AND object_id = OBJECT_ID(N'CMS.ResultDetails'))
    CREATE NONCLUSTERED INDEX IX_ResultDetails_ResultId ON CMS.ResultDetails(ResultId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Revaluations
      Purpose     : Tracks student answer-script revaluation requests and
                    approved mark adjustments.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - RevaluationId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - MarkId        | BIGINT NOT NULL FK     | References CMS.Marks
      - RequestedBy   | INT NOT NULL FK        | Requester CMS.Users(UserId)
      - OldMarks      | DECIMAL(6,2) NOT NULL  | Original marks before review
      - NewMarks      | DECIMAL(6,2) NULL      | Revised marks if approved
      - Status        | VARCHAR(20) NOT NULL   | Pending/Approved/Rejected
      - Remarks       | NVARCHAR(500) NULL     | Examiner remarks
      - DecisionBy    | INT NULL FK            | Exam Controller CMS.Users
      - DecisionOn    | DATETIME2(0) NULL      | UTC decision timestamp
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Revaluations', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Revaluations (
        RevaluationId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Revaluations_TenantId DEFAULT 1,
        MarkId        BIGINT NOT NULL,
        RequestedBy   INT NOT NULL,
        OldMarks      DECIMAL(6,2) NOT NULL,
        NewMarks      DECIMAL(6,2) NULL,
        Status        VARCHAR(20) NOT NULL CONSTRAINT DF_Revaluations_Status DEFAULT 'Pending',
        Remarks       NVARCHAR(500) NULL,
        DecisionBy    INT NULL,
        DecisionOn    DATETIME2(0) NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Revaluations_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Revaluations_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Revaluations_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Revaluations_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Revaluations PRIMARY KEY CLUSTERED (RevaluationId),
        CONSTRAINT FK_Revaluations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Revaluations_Marks_MarkId FOREIGN KEY (MarkId) REFERENCES CMS.Marks(MarkId),
        CONSTRAINT FK_Revaluations_Users_RequestedBy FOREIGN KEY (RequestedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT FK_Revaluations_Users_DecisionBy FOREIGN KEY (DecisionBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_Revaluations_Status CHECK (Status IN ('Pending','Approved','Rejected'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Revaluations_MarkId' AND object_id = OBJECT_ID(N'CMS.Revaluations'))
    CREATE NONCLUSTERED INDEX IX_Revaluations_MarkId ON CMS.Revaluations(MarkId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.StudentBacklogs
      Purpose     : Tracks subject-level academic backlogs per student, odd/even
                    next-to-next semester eligibility (FailedSem + 2), re-exam
                    registrations, one-time clearance attempts, and clearance.
   ============================================================================ */
IF OBJECT_ID(N'CMS.StudentBacklogs', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.StudentBacklogs (
        BacklogId              BIGINT IDENTITY(1,1) NOT NULL,
        TenantId               INT NOT NULL CONSTRAINT DF_StudentBacklogs_TenantId DEFAULT 1,
        StudentId              INT NOT NULL,
        ProgramId              INT NOT NULL,
        CourseId               INT NOT NULL,
        OriginExamId           INT NOT NULL,
        OriginResultId         INT NULL,
        FailedSemesterNo       TINYINT NOT NULL,
        EligibleFromSemesterNo TINYINT NOT NULL,
        AttemptCount           INT NOT NULL CONSTRAINT DF_StudentBacklogs_AttemptCount DEFAULT 1,
        Status                 VARCHAR(20) NOT NULL CONSTRAINT DF_StudentBacklogs_Status DEFAULT 'Open',
        RegisteredExamId       INT NULL,
        ClearedExamId          INT NULL,
        ClearedOn              DATETIME2(0) NULL,
        IsOneTimeClearance     BIT NOT NULL CONSTRAINT DF_StudentBacklogs_OneTime DEFAULT 0,
        createdBy              NVARCHAR(100) NOT NULL CONSTRAINT DF_StudentBacklogs_createdBy DEFAULT N'anb',
        createdAt              DATETIME2(0) NOT NULL CONSTRAINT DF_StudentBacklogs_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy              NVARCHAR(100) NULL,
        updatedAt              DATETIME2(0) NULL,
        active                 BIT NOT NULL CONSTRAINT DF_StudentBacklogs_active DEFAULT 1,
        isDeleted              BIT NOT NULL CONSTRAINT DF_StudentBacklogs_isDeleted DEFAULT 0,
        logs                   NVARCHAR(MAX) NULL,
        correlationId          UNIQUEIDENTIFIER NULL,
        rowVersion             ROWVERSION NOT NULL,
        CONSTRAINT PK_StudentBacklogs PRIMARY KEY CLUSTERED (BacklogId),
        CONSTRAINT FK_StudentBacklogs_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_StudentBacklogs_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_StudentBacklogs_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId),
        CONSTRAINT FK_StudentBacklogs_Courses_CourseId FOREIGN KEY (CourseId) REFERENCES CMS.Courses(CourseId),
        CONSTRAINT FK_StudentBacklogs_Exams_OriginExamId FOREIGN KEY (OriginExamId) REFERENCES CMS.Exams(ExamId),
        CONSTRAINT FK_StudentBacklogs_Exams_RegisteredExamId FOREIGN KEY (RegisteredExamId) REFERENCES CMS.Exams(ExamId),
        CONSTRAINT FK_StudentBacklogs_Exams_ClearedExamId FOREIGN KEY (ClearedExamId) REFERENCES CMS.Exams(ExamId),
        CONSTRAINT CK_StudentBacklogs_Status CHECK (Status IN ('Open','Registered','Cleared'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_StudentBacklogs_Stu_Course' AND object_id = OBJECT_ID(N'CMS.StudentBacklogs'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_StudentBacklogs_Stu_Course ON CMS.StudentBacklogs(TenantId, StudentId, CourseId) WHERE isDeleted = 0;
GO
IF EXISTS (SELECT 1 FROM sys.security_policies WHERE name = N'TenantIsolationPolicy' AND schema_id = SCHEMA_ID(N'CMS'))
   AND NOT EXISTS (SELECT 1 FROM sys.security_predicates WHERE target_object_id = OBJECT_ID(N'CMS.StudentBacklogs'))
BEGIN
    EXEC(N'ALTER SECURITY POLICY CMS.TenantIsolationPolicy
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentBacklogs,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentBacklogs;');
END
GO

/* ============================================================================
   9. COMMUNICATION DOMAIN (7 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.Notices
      Purpose     : Stores institutional announcements and circulars with
                    publish/expiry windows and optional attachment.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - NoticeId       | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Title          | NVARCHAR(200) NOT NULL | Notice headline
      - Body           | NVARCHAR(MAX) NOT NULL | Sanitized HTML/text content
      - PublishOn      | DATETIME2(0) NOT NULL  | Scheduled publish UTC time
      - ExpiresOn      | DATETIME2(0) NULL      | Optional expiry UTC time
      - AttachmentPath | NVARCHAR(500) NULL     | Optional PDF/doc attachment
      - Status         | VARCHAR(15) NOT NULL   | Draft/Published/Archived
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Notices', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Notices (
        NoticeId       INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Notices_TenantId DEFAULT 1,
        Title          NVARCHAR(200) NOT NULL,
        Body           NVARCHAR(MAX) NOT NULL,
        PublishOn      DATETIME2(0) NOT NULL,
        ExpiresOn      DATETIME2(0) NULL,
        AttachmentPath NVARCHAR(500) NULL,
        Status         VARCHAR(15) NOT NULL CONSTRAINT DF_Notices_Status DEFAULT 'Draft',
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_Notices_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_Notices_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_Notices_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_Notices_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_Notices PRIMARY KEY CLUSTERED (NoticeId),
        CONSTRAINT FK_Notices_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_Notices_Status CHECK (Status IN ('Draft','Published','Archived'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Notices_Status_Publish' AND object_id = OBJECT_ID(N'CMS.Notices'))
    CREATE NONCLUSTERED INDEX IX_Notices_Status_Publish ON CMS.Notices(Status, PublishOn DESC) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.NoticeTargets
      Purpose     : Defines audience targeting rules (All/Role/Department/
                    Program/Batch) for each Notice.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - NoticeTargetId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - NoticeId       | INT NOT NULL FK        | References CMS.Notices
      - TargetType     | VARCHAR(20) NOT NULL   | All/Role/Department/Program/Batch
      - TargetId       | INT NULL               | Target entity ID (NULL for All)
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.NoticeTargets', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.NoticeTargets (
        NoticeTargetId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_NoticeTargets_TenantId DEFAULT 1,
        NoticeId       INT NOT NULL,
        TargetType     VARCHAR(20) NOT NULL,
        TargetId       INT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_NoticeTargets_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_NoticeTargets_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_NoticeTargets_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_NoticeTargets_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_NoticeTargets PRIMARY KEY CLUSTERED (NoticeTargetId),
        CONSTRAINT FK_NoticeTargets_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_NoticeTargets_Notices_NoticeId FOREIGN KEY (NoticeId) REFERENCES CMS.Notices(NoticeId),
        CONSTRAINT CK_NoticeTargets_TargetType CHECK (TargetType IN ('All','Role','Department','Program','Batch'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_NoticeTargets_NoticeId' AND object_id = OBJECT_ID(N'CMS.NoticeTargets'))
    CREATE NONCLUSTERED INDEX IX_NoticeTargets_NoticeId ON CMS.NoticeTargets(NoticeId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Notifications
      Purpose     : Transactional notification outbox supporting InApp, Email,
                    and SMS delivery with retry backoff and deduplication.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - NotificationId    | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - UserId            | INT NOT NULL FK         | Recipient CMS.Users(UserId)
      - Channel           | VARCHAR(10) NOT NULL    | InApp/Email/Sms
      - Title             | NVARCHAR(200) NOT NULL  | Notification subject/title
      - Message           | NVARCHAR(1000) NOT NULL | Notification body text
      - DedupeKey         | NVARCHAR(150) NULL      | Idempotent deduplication key
      - Status            | VARCHAR(15) NOT NULL    | Queued/Processing/Sent/Failed
      - ReadOn            | DATETIME2(0) NULL       | InApp read UTC timestamp
      - SentOn            | DATETIME2(0) NULL       | Delivery UTC timestamp
      - Attempts          | TINYINT NOT NULL        | Delivery attempts count
      - MaxAttempts       | TINYINT NOT NULL        | Max retry limit (default 5)
      - NextRetryOn       | DATETIME2(0) NULL       | Next scheduled retry UTC
      - ProviderMessageId | NVARCHAR(120) NULL      | Gateway tracking ID
      - Error             | NVARCHAR(500) NULL      | Last delivery failure reason
      - createdBy         | NVARCHAR(100) NOT NULL  | Username/system creating row
      - createdAt         | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy         | NVARCHAR(100) NULL      | Worker/user updating status
      - updatedAt         | DATETIME2(0) NULL       | UTC last update timestamp
      - active            | BIT NOT NULL            | Record active status (1/0)
      - isDeleted         | BIT NOT NULL            | Soft delete flag (1/0)
      - logs              | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId     | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion        | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Notifications', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Notifications (
        NotificationId    BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Notifications_TenantId DEFAULT 1,
        UserId            INT NOT NULL,
        Channel           VARCHAR(10) NOT NULL,
        Title             NVARCHAR(200) NOT NULL,
        [Message]         NVARCHAR(1000) NOT NULL,
        DedupeKey         NVARCHAR(150) NULL,
        Status            VARCHAR(15) NOT NULL CONSTRAINT DF_Notifications_Status DEFAULT 'Queued',
        ReadOn            DATETIME2(0) NULL,
        SentOn            DATETIME2(0) NULL,
        Attempts          TINYINT NOT NULL CONSTRAINT DF_Notifications_Attempts DEFAULT 0,
        MaxAttempts       TINYINT NOT NULL CONSTRAINT DF_Notifications_MaxAttempts DEFAULT 5,
        NextRetryOn       DATETIME2(0) NULL,
        ProviderMessageId NVARCHAR(120) NULL,
        Error             NVARCHAR(500) NULL,
        createdBy         NVARCHAR(100) NOT NULL CONSTRAINT DF_Notifications_createdBy DEFAULT N'anb',
        createdAt         DATETIME2(0) NOT NULL CONSTRAINT DF_Notifications_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy         NVARCHAR(100) NULL,
        updatedAt         DATETIME2(0) NULL,
        active            BIT NOT NULL CONSTRAINT DF_Notifications_active DEFAULT 1,
        isDeleted         BIT NOT NULL CONSTRAINT DF_Notifications_isDeleted DEFAULT 0,
        logs              NVARCHAR(MAX) NULL,
        correlationId     UNIQUEIDENTIFIER NULL,
        rowVersion        ROWVERSION NOT NULL,
        CONSTRAINT PK_Notifications PRIMARY KEY CLUSTERED (NotificationId),
        CONSTRAINT FK_Notifications_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Notifications_Users_UserId FOREIGN KEY (UserId) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_Notifications_Channel CHECK (Channel IN ('InApp','Email','Sms')),
        CONSTRAINT CK_Notifications_Status CHECK (Status IN ('Queued','Processing','Sent','Failed'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Notifications_DedupeKey' AND object_id = OBJECT_ID(N'CMS.Notifications'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Notifications_DedupeKey ON CMS.Notifications(TenantId, DedupeKey) WHERE DedupeKey IS NOT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Notifications_Queue' AND object_id = OBJECT_ID(N'CMS.Notifications'))
    CREATE NONCLUSTERED INDEX IX_Notifications_Queue ON CMS.Notifications(Status, NextRetryOn) INCLUDE (Channel, Attempts, MaxAttempts) WHERE Status = 'Queued' AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Notifications_UserId' AND object_id = OBJECT_ID(N'CMS.Notifications'))
    CREATE NONCLUSTERED INDEX IX_Notifications_UserId ON CMS.Notifications(UserId, createdAt DESC) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.MessageTemplates
      Purpose     : Stores reusable Email, SMS (with TRAI DLT TemplateId), and
                    InApp message templates.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - TemplateId    | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Code          | NVARCHAR(50) NOT NULL  | Canonical template code
      - Channel       | VARCHAR(10) NOT NULL   | InApp/Email/Sms
      - Subject       | NVARCHAR(200) NULL     | Email/InApp subject template
      - Body          | NVARCHAR(MAX) NOT NULL | Template body with placeholders
      - DltTemplateId | NVARCHAR(50) NULL      | India DLT SMS template ID
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.MessageTemplates', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.MessageTemplates (
        TemplateId    INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_MessageTemplates_TenantId DEFAULT 1,
        Code          NVARCHAR(50) NOT NULL,
        Channel       VARCHAR(10) NOT NULL,
        Subject       NVARCHAR(200) NULL,
        Body          NVARCHAR(MAX) NOT NULL,
        DltTemplateId NVARCHAR(50) NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_MessageTemplates_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_MessageTemplates_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_MessageTemplates_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_MessageTemplates_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_MessageTemplates PRIMARY KEY CLUSTERED (TemplateId),
        CONSTRAINT FK_MessageTemplates_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_MessageTemplates_Channel CHECK (Channel IN ('InApp','Email','Sms'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_MessageTemplates_Code_Channel' AND object_id = OBJECT_ID(N'CMS.MessageTemplates'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_MessageTemplates_Code_Channel ON CMS.MessageTemplates(TenantId, Code, Channel) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Events
      Purpose     : Campus academic and cultural event calendar entries.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - EventId       | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Title         | NVARCHAR(200) NOT NULL | Event title
      - Description   | NVARCHAR(1000) NULL    | Event details/venue
      - StartOn       | DATETIME2(0) NOT NULL  | Start date/time UTC
      - EndOn         | DATETIME2(0) NOT NULL  | End date/time UTC
      - Audience      | VARCHAR(30) NOT NULL   | Target audience label
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Events', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Events (
        EventId       INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Events_TenantId DEFAULT 1,
        Title         NVARCHAR(200) NOT NULL,
        Description   NVARCHAR(1000) NULL,
        StartOn       DATETIME2(0) NOT NULL,
        EndOn         DATETIME2(0) NOT NULL,
        Audience      VARCHAR(30) NOT NULL CONSTRAINT DF_Events_Audience DEFAULT 'All',
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Events_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Events_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Events_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Events_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Events PRIMARY KEY CLUSTERED (EventId),
        CONSTRAINT FK_Events_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_Events_Dates CHECK (EndOn >= StartOn)
    );
END
GO

/* ============================================================================
   1. Table Name  : CMS.Grievances
      Purpose     : Tracks student/parent/staff support and grievance tickets
                    through assignment and resolution (FR-COM-04).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - TicketId          | INT IDENTITY(1,1) PK   | Surrogate primary key
      - TicketNo          | NVARCHAR(30) NOT NULL  | Human-readable ticket code
      - RaisedByUserId    | INT NOT NULL FK        | Submitter CMS.Users(UserId)
      - StudentId         | INT NULL FK            | Related CMS.Students if any
      - Category          | VARCHAR(30) NOT NULL   | Academic/Exam/Fees/Hostel/etc.
      - Subject           | NVARCHAR(200) NOT NULL | Ticket summary
      - Description       | NVARCHAR(MAX) NOT NULL | Detailed issue description
      - Priority          | VARCHAR(10) NOT NULL   | Low/Medium/High/Urgent
      - Status            | VARCHAR(20) NOT NULL   | Open/InProgress/Resolved/Closed
      - AssignedToUserId  | INT NULL FK            | Handler CMS.Users(UserId)
      - ResolutionRemarks | NVARCHAR(MAX) NULL     | Final resolution note
      - ResolvedOn        | DATETIME2(0) NULL      | UTC resolution timestamp
      - createdBy         | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt         | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy         | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt         | DATETIME2(0) NULL      | UTC last update timestamp
      - active            | BIT NOT NULL           | Record active status (1/0)
      - isDeleted         | BIT NOT NULL           | Soft delete flag (1/0)
      - logs              | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId     | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion        | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Grievances', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Grievances (
        TicketId          INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Grievances_TenantId DEFAULT 1,
        TicketNo          NVARCHAR(30) NOT NULL,
        RaisedByUserId    INT NOT NULL,
        StudentId         INT NULL,
        Category          VARCHAR(30) NOT NULL,
        Subject           NVARCHAR(200) NOT NULL,
        Description       NVARCHAR(MAX) NOT NULL,
        Priority          VARCHAR(10) NOT NULL CONSTRAINT DF_Grievances_Priority DEFAULT 'Medium',
        Status            VARCHAR(20) NOT NULL CONSTRAINT DF_Grievances_Status DEFAULT 'Open',
        AssignedToUserId  INT NULL,
        ResolutionRemarks NVARCHAR(MAX) NULL,
        ResolvedOn        DATETIME2(0) NULL,
        createdBy         NVARCHAR(100) NOT NULL CONSTRAINT DF_Grievances_createdBy DEFAULT N'anb',
        createdAt         DATETIME2(0) NOT NULL CONSTRAINT DF_Grievances_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy         NVARCHAR(100) NULL,
        updatedAt         DATETIME2(0) NULL,
        active            BIT NOT NULL CONSTRAINT DF_Grievances_active DEFAULT 1,
        isDeleted         BIT NOT NULL CONSTRAINT DF_Grievances_isDeleted DEFAULT 0,
        logs              NVARCHAR(MAX) NULL,
        correlationId     UNIQUEIDENTIFIER NULL,
        rowVersion        ROWVERSION NOT NULL,
        CONSTRAINT PK_Grievances PRIMARY KEY CLUSTERED (TicketId),
        CONSTRAINT FK_Grievances_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Grievances_Users_RaisedBy FOREIGN KEY (RaisedByUserId) REFERENCES CMS.Users(UserId),
        CONSTRAINT FK_Grievances_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_Grievances_Users_AssignedTo FOREIGN KEY (AssignedToUserId) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_Grievances_Category CHECK (Category IN ('Academic','Examination','Fees','Hostel','Transport','Library','Infrastructure','Other')),
        CONSTRAINT CK_Grievances_Priority CHECK (Priority IN ('Low','Medium','High','Urgent')),
        CONSTRAINT CK_Grievances_Status CHECK (Status IN ('Open','InProgress','Resolved','Closed'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Grievances_TicketNo' AND object_id = OBJECT_ID(N'CMS.Grievances'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Grievances_TicketNo ON CMS.Grievances(TenantId, TicketNo) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Grievances_Status_User' AND object_id = OBJECT_ID(N'CMS.Grievances'))
    CREATE NONCLUSTERED INDEX IX_Grievances_Status_User ON CMS.Grievances(Status, RaisedByUserId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.GrievanceComments
      Purpose     : Thread of public replies and internal staff notes on a
                    grievance ticket (FR-COM-04).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - CommentId      | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - TicketId       | INT NOT NULL FK         | References CMS.Grievances
      - AuthorUserId   | INT NOT NULL FK         | Author CMS.Users(UserId)
      - CommentText    | NVARCHAR(2000) NOT NULL | Reply or note body
      - IsInternalNote | BIT NOT NULL            | Hidden from complainant if 1
      - AttachmentPath | NVARCHAR(500) NULL      | Optional attachment path
      - createdBy      | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt      | DATETIME2(0) NULL       | UTC last update timestamp
      - active         | BIT NOT NULL            | Record active status (1/0)
      - isDeleted      | BIT NOT NULL            | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.GrievanceComments', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.GrievanceComments (
        CommentId      BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_GrievanceComments_TenantId DEFAULT 1,
        TicketId       INT NOT NULL,
        AuthorUserId   INT NOT NULL,
        CommentText    NVARCHAR(2000) NOT NULL,
        IsInternalNote BIT NOT NULL CONSTRAINT DF_GrievanceComments_IsInternal DEFAULT 0,
        AttachmentPath NVARCHAR(500) NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_GrievanceComments_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_GrievanceComments_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_GrievanceComments_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_GrievanceComments_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_GrievanceComments PRIMARY KEY CLUSTERED (CommentId),
        CONSTRAINT FK_GrievanceComments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_GrievanceComments_Grievances_TicketId FOREIGN KEY (TicketId) REFERENCES CMS.Grievances(TicketId),
        CONSTRAINT FK_GrievanceComments_Users_AuthorUserId FOREIGN KEY (AuthorUserId) REFERENCES CMS.Users(UserId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_GrievanceComments_Ticket' AND object_id = OBJECT_ID(N'CMS.GrievanceComments'))
    CREATE NONCLUSTERED INDEX IX_GrievanceComments_Ticket ON CMS.GrievanceComments(TicketId, createdAt);
GO

/* ============================================================================
   10. FEES & FINANCE DOMAIN (13 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.FeeHeads
      Purpose     : Master catalog of fee categories (Tuition, Exam, Hostel,
                    Transport, Library, Misc).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - FeeHeadId     | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Code          | NVARCHAR(25) NOT NULL  | Unique fee head code
      - Name          | NVARCHAR(100) NOT NULL | Display name
      - HeadType      | VARCHAR(20) NOT NULL   | Tuition/Exam/Hostel/Transport/Library/Misc
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.FeeHeads', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.FeeHeads (
        FeeHeadId     INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_FeeHeads_TenantId DEFAULT 1,
        Code          NVARCHAR(25) NOT NULL,
        Name          NVARCHAR(100) NOT NULL,
        HeadType      VARCHAR(20) NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_FeeHeads_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_FeeHeads_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_FeeHeads_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_FeeHeads_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_FeeHeads PRIMARY KEY CLUSTERED (FeeHeadId),
        CONSTRAINT FK_FeeHeads_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_FeeHeads_HeadType CHECK (HeadType IN ('Tuition','Exam','Hostel','Transport','Library','Misc'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_FeeHeads_Code' AND object_id = OBJECT_ID(N'CMS.FeeHeads'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_FeeHeads_Code ON CMS.FeeHeads(TenantId, Code) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.FeeStructures
      Purpose     : Fee schedule template header per program, academic year,
                    study year, and quota category.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - FeeStructureId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ProgramId      | INT NOT NULL FK        | References CMS.Programs
      - AcademicYearId | INT NOT NULL FK        | References CMS.AcademicYears
      - YearNo         | TINYINT NOT NULL       | Study year (1, 2, 3, 4)
      - Category       | NVARCHAR(30) NOT NULL  | Quota/student category
      - Name           | NVARCHAR(120) NOT NULL | Fee structure label
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.FeeStructures', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.FeeStructures (
        FeeStructureId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_FeeStructures_TenantId DEFAULT 1,
        ProgramId      INT NOT NULL,
        AcademicYearId INT NOT NULL,
        YearNo         TINYINT NOT NULL,
        Category       NVARCHAR(30) NOT NULL,
        Name           NVARCHAR(120) NOT NULL,
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_FeeStructures_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_FeeStructures_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_FeeStructures_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_FeeStructures_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_FeeStructures PRIMARY KEY CLUSTERED (FeeStructureId),
        CONSTRAINT FK_FeeStructures_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_FeeStructures_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId),
        CONSTRAINT FK_FeeStructures_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_FeeStructures_Prog_Year' AND object_id = OBJECT_ID(N'CMS.FeeStructures'))
    CREATE NONCLUSTERED INDEX IX_FeeStructures_Prog_Year ON CMS.FeeStructures(ProgramId, AcademicYearId, YearNo) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.FeeStructureDetails
      Purpose     : Line items (FeeHead, term/installment, amount, due date)
                    within a FeeStructure.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - FeeStructureDetailId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - FeeStructureId       | INT NOT NULL FK        | References CMS.FeeStructures
      - FeeHeadId            | INT NOT NULL FK        | References CMS.FeeHeads
      - Term                 | TINYINT NOT NULL       | Installment / semester term
      - Amount               | DECIMAL(12,2) NOT NULL | Fee amount (>= 0)
      - DueDate              | DATE NOT NULL          | Payment due date
      - createdBy            | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt            | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy            | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt            | DATETIME2(0) NULL      | UTC last update timestamp
      - active               | BIT NOT NULL           | Record active status (1/0)
      - isDeleted            | BIT NOT NULL           | Soft delete flag (1/0)
      - logs                 | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId        | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion           | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.FeeStructureDetails', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.FeeStructureDetails (
        FeeStructureDetailId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_FeeStructureDetails_TenantId DEFAULT 1,
        FeeStructureId       INT NOT NULL,
        FeeHeadId            INT NOT NULL,
        Term                 TINYINT NOT NULL,
        Amount               DECIMAL(12,2) NOT NULL,
        DueDate              DATE NOT NULL,
        createdBy            NVARCHAR(100) NOT NULL CONSTRAINT DF_FeeStructureDetails_createdBy DEFAULT N'anb',
        createdAt            DATETIME2(0) NOT NULL CONSTRAINT DF_FeeStructureDetails_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy            NVARCHAR(100) NULL,
        updatedAt            DATETIME2(0) NULL,
        active               BIT NOT NULL CONSTRAINT DF_FeeStructureDetails_active DEFAULT 1,
        isDeleted            BIT NOT NULL CONSTRAINT DF_FeeStructureDetails_isDeleted DEFAULT 0,
        logs                 NVARCHAR(MAX) NULL,
        correlationId        UNIQUEIDENTIFIER NULL,
        rowVersion           ROWVERSION NOT NULL,
        CONSTRAINT PK_FeeStructureDetails PRIMARY KEY CLUSTERED (FeeStructureDetailId),
        CONSTRAINT FK_FeeStructureDetails_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_FeeStructureDetails_FeeStructures_StructureId FOREIGN KEY (FeeStructureId) REFERENCES CMS.FeeStructures(FeeStructureId),
        CONSTRAINT FK_FeeStructureDetails_FeeHeads_FeeHeadId FOREIGN KEY (FeeHeadId) REFERENCES CMS.FeeHeads(FeeHeadId),
        CONSTRAINT CK_FeeStructureDetails_Amount CHECK (Amount >= 0)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_FeeStructureDetails_StructureId' AND object_id = OBJECT_ID(N'CMS.FeeStructureDetails'))
    CREATE NONCLUSTERED INDEX IX_FeeStructureDetails_StructureId ON CMS.FeeStructureDetails(FeeStructureId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.StudentFeeDemands
      Purpose     : Individual fee receivable ledger per student covering
                    tuition, library fines, hostel, transport, and late fees.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - DemandId             | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - StudentId            | INT NOT NULL FK         | References CMS.Students
      - FeeStructureDetailId | INT NULL FK             | Optional FeeStructureDetails
      - FeeHeadId            | INT NOT NULL FK         | References CMS.FeeHeads
      - AcademicYearId       | INT NOT NULL FK         | References CMS.AcademicYears
      - Term                 | TINYINT NOT NULL        | Term/installment index
      - SourceType           | VARCHAR(20) NOT NULL    | FeeStructure/LibraryFine/HostelMess/Transport/LateFee/Misc
      - SourceEntityId       | BIGINT NULL             | Origin entity ID (FineId, etc.)
      - Amount               | DECIMAL(12,2) NOT NULL  | Gross demand amount
      - ConcessionAmount     | DECIMAL(12,2) NOT NULL  | Approved waiver/concession
      - LateFee              | DECIMAL(12,2) NOT NULL  | Accrued late fee penalty
      - PaidAmount           | DECIMAL(12,2) NOT NULL  | Total settled so far
      - DueDate              | DATE NOT NULL           | Payment due date
      - Status               | VARCHAR(15) NOT NULL    | Pending/Partial/Paid/Cancelled
      - createdBy            | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt            | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy            | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt            | DATETIME2(0) NULL       | UTC last update timestamp
      - active               | BIT NOT NULL            | Record active status (1/0)
      - isDeleted            | BIT NOT NULL            | Soft delete flag (1/0)
      - logs                 | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId        | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion           | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.StudentFeeDemands', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.StudentFeeDemands (
        DemandId             BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_StudentFeeDemands_TenantId DEFAULT 1,
        StudentId            INT NOT NULL,
        FeeStructureDetailId INT NULL,
        FeeHeadId            INT NOT NULL,
        AcademicYearId       INT NOT NULL,
        Term                 TINYINT NOT NULL,
        SourceType           VARCHAR(20) NOT NULL CONSTRAINT DF_StudentFeeDemands_SourceType DEFAULT 'FeeStructure',
        SourceEntityId       BIGINT NULL,
        Amount               DECIMAL(12,2) NOT NULL,
        ConcessionAmount     DECIMAL(12,2) NOT NULL CONSTRAINT DF_StudentFeeDemands_Concession DEFAULT 0,
        LateFee              DECIMAL(12,2) NOT NULL CONSTRAINT DF_StudentFeeDemands_LateFee DEFAULT 0,
        PaidAmount           DECIMAL(12,2) NOT NULL CONSTRAINT DF_StudentFeeDemands_PaidAmount DEFAULT 0,
        DueDate              DATE NOT NULL,
        Status               VARCHAR(15) NOT NULL CONSTRAINT DF_StudentFeeDemands_Status DEFAULT 'Pending',
        createdBy            NVARCHAR(100) NOT NULL CONSTRAINT DF_StudentFeeDemands_createdBy DEFAULT N'anb',
        createdAt            DATETIME2(0) NOT NULL CONSTRAINT DF_StudentFeeDemands_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy            NVARCHAR(100) NULL,
        updatedAt            DATETIME2(0) NULL,
        active               BIT NOT NULL CONSTRAINT DF_StudentFeeDemands_active DEFAULT 1,
        isDeleted            BIT NOT NULL CONSTRAINT DF_StudentFeeDemands_isDeleted DEFAULT 0,
        logs                 NVARCHAR(MAX) NULL,
        correlationId        UNIQUEIDENTIFIER NULL,
        rowVersion           ROWVERSION NOT NULL,
        CONSTRAINT PK_StudentFeeDemands PRIMARY KEY CLUSTERED (DemandId),
        CONSTRAINT FK_StudentFeeDemands_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_StudentFeeDemands_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_StudentFeeDemands_FeeStructureDetails_DetailId FOREIGN KEY (FeeStructureDetailId) REFERENCES CMS.FeeStructureDetails(FeeStructureDetailId),
        CONSTRAINT FK_StudentFeeDemands_FeeHeads_FeeHeadId FOREIGN KEY (FeeHeadId) REFERENCES CMS.FeeHeads(FeeHeadId),
        CONSTRAINT FK_StudentFeeDemands_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT CK_StudentFeeDemands_SourceType CHECK (SourceType IN ('FeeStructure','LibraryFine','HostelMess','Transport','LateFee','Misc')),
        CONSTRAINT CK_StudentFeeDemands_Status CHECK (Status IN ('Pending','Partial','Paid','Cancelled'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_StudentFeeDemands_Structure' AND object_id = OBJECT_ID(N'CMS.StudentFeeDemands'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_StudentFeeDemands_Structure ON CMS.StudentFeeDemands(TenantId, StudentId, FeeHeadId, AcademicYearId, Term) WHERE FeeStructureDetailId IS NOT NULL AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_StudentFeeDemands_Source' AND object_id = OBJECT_ID(N'CMS.StudentFeeDemands'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_StudentFeeDemands_Source ON CMS.StudentFeeDemands(TenantId, SourceType, SourceEntityId) WHERE SourceEntityId IS NOT NULL AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_StudentFeeDemands_Dues' AND object_id = OBJECT_ID(N'CMS.StudentFeeDemands'))
    CREATE NONCLUSTERED INDEX IX_StudentFeeDemands_Dues ON CMS.StudentFeeDemands(StudentId, Status) INCLUDE (Amount, ConcessionAmount, LateFee, PaidAmount, DueDate) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_StudentFeeDemands_DueDate' AND object_id = OBJECT_ID(N'CMS.StudentFeeDemands'))
    CREATE NONCLUSTERED INDEX IX_StudentFeeDemands_DueDate ON CMS.StudentFeeDemands(DueDate, Status) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Payments
      Purpose     : Stores counter and online gateway fee/application payment
                    receipts with idempotency keys and encrypted refund bank.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - PaymentId                  | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - ReceiptNo                  | NVARCHAR(30) NOT NULL   | Generated Seq_ReceiptNo
      - StudentId                  | INT NULL FK             | References CMS.Students
      - ApplicationId              | INT NULL FK             | References CMS.Applications
      - Mode                       | VARCHAR(15) NOT NULL    | Cash/Cheque/DD/Online
      - TotalAmount                | DECIMAL(12,2) NOT NULL  | Payment total (> 0)
      - PaymentDate                | DATETIME2(0) NOT NULL   | Payment UTC timestamp
      - GatewayOrderId             | NVARCHAR(100) NULL      | PG order identifier
      - GatewayTxnId               | NVARCHAR(100) NULL      | Unique PG transaction ID
      - IdempotencyKey             | NVARCHAR(100) NULL      | Client idempotency key
      - Status                     | VARCHAR(15) NOT NULL    | Pending/Success/Failed/Refunded
      - CollectedBy                | INT NULL FK             | Cashier CMS.Users(UserId)
      - RefundBankAccountEncrypted | VARBINARY(256) NULL     | Always Encrypted bank acct
      - createdBy                  | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt                  | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy                  | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt                  | DATETIME2(0) NULL       | UTC last update timestamp
      - active                     | BIT NOT NULL            | Record active status (1/0)
      - isDeleted                  | BIT NOT NULL            | Soft delete flag (1/0)
      - logs                       | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId              | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion                 | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Payments', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Payments (
        PaymentId                  BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Payments_TenantId DEFAULT 1,
        ReceiptNo                  NVARCHAR(30) NOT NULL,
        StudentId                  INT NULL,
        ApplicationId              INT NULL,
        Mode                       VARCHAR(15) NOT NULL,
        TotalAmount                DECIMAL(12,2) NOT NULL,
        PaymentDate                DATETIME2(0) NOT NULL,
        GatewayOrderId             NVARCHAR(100) NULL,
        GatewayTxnId               NVARCHAR(100) NULL,
        IdempotencyKey             NVARCHAR(100) NULL,
        Status                     VARCHAR(15) NOT NULL,
        CollectedBy                INT NULL,
        RefundBankAccountEncrypted VARBINARY(256) NULL,
        createdBy                  NVARCHAR(100) NOT NULL CONSTRAINT DF_Payments_createdBy DEFAULT N'anb',
        createdAt                  DATETIME2(0) NOT NULL CONSTRAINT DF_Payments_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy                  NVARCHAR(100) NULL,
        updatedAt                  DATETIME2(0) NULL,
        active                     BIT NOT NULL CONSTRAINT DF_Payments_active DEFAULT 1,
        isDeleted                  BIT NOT NULL CONSTRAINT DF_Payments_isDeleted DEFAULT 0,
        logs                       NVARCHAR(MAX) NULL,
        correlationId              UNIQUEIDENTIFIER NULL,
        rowVersion                 ROWVERSION NOT NULL,
        CONSTRAINT PK_Payments PRIMARY KEY CLUSTERED (PaymentId),
        CONSTRAINT FK_Payments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Payments_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_Payments_Applications_ApplicationId FOREIGN KEY (ApplicationId) REFERENCES CMS.Applications(ApplicationId),
        CONSTRAINT FK_Payments_Users_CollectedBy FOREIGN KEY (CollectedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_Payments_Mode CHECK (Mode IN ('Cash','Cheque','DD','Online')),
        CONSTRAINT CK_Payments_TotalAmount CHECK (TotalAmount > 0),
        CONSTRAINT CK_Payments_Status CHECK (Status IN ('Pending','Success','Failed','Refunded'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Payments_ReceiptNo' AND object_id = OBJECT_ID(N'CMS.Payments'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Payments_ReceiptNo ON CMS.Payments(TenantId, ReceiptNo) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Payments_GatewayTxnId' AND object_id = OBJECT_ID(N'CMS.Payments'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Payments_GatewayTxnId ON CMS.Payments(TenantId, GatewayTxnId) WHERE GatewayTxnId IS NOT NULL AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Payments_IdempotencyKey' AND object_id = OBJECT_ID(N'CMS.Payments'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Payments_IdempotencyKey ON CMS.Payments(TenantId, IdempotencyKey) WHERE IdempotencyKey IS NOT NULL AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Payments_StudentId' AND object_id = OBJECT_ID(N'CMS.Payments'))
    CREATE NONCLUSTERED INDEX IX_Payments_StudentId ON CMS.Payments(StudentId, PaymentDate DESC) WHERE isDeleted = 0;
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_Applications_Payments_ApplicationFeePaymentId')
BEGIN
    ALTER TABLE CMS.Applications
    ADD CONSTRAINT FK_Applications_Payments_ApplicationFeePaymentId FOREIGN KEY (ApplicationFeePaymentId) REFERENCES CMS.Payments(PaymentId);
END
GO

/* ============================================================================
   1. Table Name  : CMS.PaymentDetails
      Purpose     : Allocates each Payment across one or more StudentFeeDemands.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - PaymentDetailId | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - PaymentId       | BIGINT NOT NULL FK      | References CMS.Payments
      - DemandId        | BIGINT NOT NULL FK      | References CMS.StudentFeeDemands
      - Amount          | DECIMAL(12,2) NOT NULL  | Allocated amount (> 0)
      - createdBy       | NVARCHAR(100) NOT NULL  | Username who created row
      - createdAt       | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy       | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt       | DATETIME2(0) NULL       | UTC last update timestamp
      - active          | BIT NOT NULL            | Record active status (1/0)
      - isDeleted       | BIT NOT NULL            | Soft delete flag (1/0)
      - logs            | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId   | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion      | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.PaymentDetails', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.PaymentDetails (
        PaymentDetailId BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_PaymentDetails_TenantId DEFAULT 1,
        PaymentId       BIGINT NOT NULL,
        DemandId        BIGINT NOT NULL,
        Amount          DECIMAL(12,2) NOT NULL,
        createdBy       NVARCHAR(100) NOT NULL CONSTRAINT DF_PaymentDetails_createdBy DEFAULT N'anb',
        createdAt       DATETIME2(0) NOT NULL CONSTRAINT DF_PaymentDetails_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy       NVARCHAR(100) NULL,
        updatedAt       DATETIME2(0) NULL,
        active          BIT NOT NULL CONSTRAINT DF_PaymentDetails_active DEFAULT 1,
        isDeleted       BIT NOT NULL CONSTRAINT DF_PaymentDetails_isDeleted DEFAULT 0,
        logs            NVARCHAR(MAX) NULL,
        correlationId   UNIQUEIDENTIFIER NULL,
        rowVersion      ROWVERSION NOT NULL,
        CONSTRAINT PK_PaymentDetails PRIMARY KEY CLUSTERED (PaymentDetailId),
        CONSTRAINT FK_PaymentDetails_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_PaymentDetails_Payments_PaymentId FOREIGN KEY (PaymentId) REFERENCES CMS.Payments(PaymentId),
        CONSTRAINT FK_PaymentDetails_StudentFeeDemands_DemandId FOREIGN KEY (DemandId) REFERENCES CMS.StudentFeeDemands(DemandId),
        CONSTRAINT CK_PaymentDetails_Amount CHECK (Amount > 0)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_PaymentDetails_Payment_Demand' AND object_id = OBJECT_ID(N'CMS.PaymentDetails'))
    CREATE NONCLUSTERED INDEX IX_PaymentDetails_Payment_Demand ON CMS.PaymentDetails(PaymentId, DemandId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Concessions
      Purpose     : Tracks student scholarships, fee waivers, and concessions
                    requiring approval before adjusting StudentFeeDemands.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ConcessionId    | INT IDENTITY(1,1) PK   | Surrogate primary key
      - StudentId       | INT NOT NULL FK        | References CMS.Students
      - FeeHeadId       | INT NOT NULL FK        | References CMS.FeeHeads
      - AcademicYearId  | INT NOT NULL FK        | References CMS.AcademicYears
      - [Type]          | VARCHAR(20) NOT NULL   | Scholarship/Waiver/Concession
      - AmountOrPercent | DECIMAL(10,2) NOT NULL | Value (> 0)
      - IsPercent       | BIT NOT NULL           | 1=percentage, 0=flat amount
      - Reason          | NVARCHAR(500) NOT NULL | Justification
      - Status          | VARCHAR(20) NOT NULL   | Pending/Approved/Rejected
      - ApprovedBy      | INT NULL FK            | Approver CMS.Users(UserId)
      - DecisionOn      | DATETIME2(0) NULL      | UTC decision timestamp
      - Remarks         | NVARCHAR(500) NULL     | Approver remarks
      - createdBy       | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt       | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy       | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt       | DATETIME2(0) NULL      | UTC last update timestamp
      - active          | BIT NOT NULL           | Record active status (1/0)
      - isDeleted       | BIT NOT NULL           | Soft delete flag (1/0)
      - logs            | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId   | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion      | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Concessions', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Concessions (
        ConcessionId    INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Concessions_TenantId DEFAULT 1,
        StudentId       INT NOT NULL,
        FeeHeadId       INT NOT NULL,
        AcademicYearId  INT NOT NULL,
        [Type]          VARCHAR(20) NOT NULL,
        AmountOrPercent DECIMAL(10,2) NOT NULL,
        IsPercent       BIT NOT NULL,
        Reason          NVARCHAR(500) NOT NULL,
        Status          VARCHAR(20) NOT NULL CONSTRAINT DF_Concessions_Status DEFAULT 'Pending',
        ApprovedBy      INT NULL,
        DecisionOn      DATETIME2(0) NULL,
        Remarks         NVARCHAR(500) NULL,
        createdBy       NVARCHAR(100) NOT NULL CONSTRAINT DF_Concessions_createdBy DEFAULT N'anb',
        createdAt       DATETIME2(0) NOT NULL CONSTRAINT DF_Concessions_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy       NVARCHAR(100) NULL,
        updatedAt       DATETIME2(0) NULL,
        active          BIT NOT NULL CONSTRAINT DF_Concessions_active DEFAULT 1,
        isDeleted       BIT NOT NULL CONSTRAINT DF_Concessions_isDeleted DEFAULT 0,
        logs            NVARCHAR(MAX) NULL,
        correlationId   UNIQUEIDENTIFIER NULL,
        rowVersion      ROWVERSION NOT NULL,
        CONSTRAINT PK_Concessions PRIMARY KEY CLUSTERED (ConcessionId),
        CONSTRAINT FK_Concessions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Concessions_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_Concessions_FeeHeads_FeeHeadId FOREIGN KEY (FeeHeadId) REFERENCES CMS.FeeHeads(FeeHeadId),
        CONSTRAINT FK_Concessions_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT FK_Concessions_Users_ApprovedBy FOREIGN KEY (ApprovedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_Concessions_Type CHECK ([Type] IN ('Scholarship','Waiver','Concession')),
        CONSTRAINT CK_Concessions_Amount CHECK (AmountOrPercent > 0),
        CONSTRAINT CK_Concessions_Status CHECK (Status IN ('Pending','Approved','Rejected'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Concessions_Student_Year' AND object_id = OBJECT_ID(N'CMS.Concessions'))
    CREATE NONCLUSTERED INDEX IX_Concessions_Student_Year ON CMS.Concessions(StudentId, AcademicYearId, Status) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Refunds
      Purpose     : Tracks fee refund requests, approvals, and gateway
                    disbursement references linked to original Payments.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - RefundId        | INT IDENTITY(1,1) PK   | Surrogate primary key
      - PaymentId       | BIGINT NOT NULL FK     | References CMS.Payments
      - Amount          | DECIMAL(12,2) NOT NULL | Refund amount (> 0)
      - Reason          | NVARCHAR(500) NOT NULL | Refund justification
      - Status          | VARCHAR(20) NOT NULL   | Pending/Approved/Rejected/Processed
      - ApprovedBy      | INT NULL FK            | Approver CMS.Users(UserId)
      - RefundedOn      | DATETIME2(0) NULL      | UTC disbursement timestamp
      - GatewayRefundId | NVARCHAR(100) NULL     | PG refund transaction ID
      - createdBy       | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt       | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy       | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt       | DATETIME2(0) NULL      | UTC last update timestamp
      - active          | BIT NOT NULL           | Record active status (1/0)
      - isDeleted       | BIT NOT NULL           | Soft delete flag (1/0)
      - logs            | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId   | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion      | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Refunds', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Refunds (
        RefundId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Refunds_TenantId DEFAULT 1,
        PaymentId       BIGINT NOT NULL,
        Amount          DECIMAL(12,2) NOT NULL,
        Reason          NVARCHAR(500) NOT NULL,
        Status          VARCHAR(20) NOT NULL CONSTRAINT DF_Refunds_Status DEFAULT 'Pending',
        ApprovedBy      INT NULL,
        RefundedOn      DATETIME2(0) NULL,
        GatewayRefundId NVARCHAR(100) NULL,
        createdBy       NVARCHAR(100) NOT NULL CONSTRAINT DF_Refunds_createdBy DEFAULT N'anb',
        createdAt       DATETIME2(0) NOT NULL CONSTRAINT DF_Refunds_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy       NVARCHAR(100) NULL,
        updatedAt       DATETIME2(0) NULL,
        active          BIT NOT NULL CONSTRAINT DF_Refunds_active DEFAULT 1,
        isDeleted       BIT NOT NULL CONSTRAINT DF_Refunds_isDeleted DEFAULT 0,
        logs            NVARCHAR(MAX) NULL,
        correlationId   UNIQUEIDENTIFIER NULL,
        rowVersion      ROWVERSION NOT NULL,
        CONSTRAINT PK_Refunds PRIMARY KEY CLUSTERED (RefundId),
        CONSTRAINT FK_Refunds_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Refunds_Payments_PaymentId FOREIGN KEY (PaymentId) REFERENCES CMS.Payments(PaymentId),
        CONSTRAINT FK_Refunds_Users_ApprovedBy FOREIGN KEY (ApprovedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_Refunds_Amount CHECK (Amount > 0),
        CONSTRAINT CK_Refunds_Status CHECK (Status IN ('Pending','Approved','Rejected','Processed'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Refunds_PaymentId' AND object_id = OBJECT_ID(N'CMS.Refunds'))
    CREATE NONCLUSTERED INDEX IX_Refunds_PaymentId ON CMS.Refunds(PaymentId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.PaymentWebhookEvents
      Purpose     : Append-only inbound payment gateway webhook ledger used to
                    deduplicate replayed callbacks via (Provider, EventKey).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - EventId          | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - Provider         | VARCHAR(30) NOT NULL    | PG name (Razorpay/PayU/etc.)
      - EventKey         | NVARCHAR(150) NOT NULL  | Unique gateway event ID
      - Payload          | NVARCHAR(MAX) NOT NULL  | Raw verified JSON payload
      - SignatureValid   | BIT NOT NULL            | HMAC signature verification
      - ProcessingStatus | VARCHAR(20) NOT NULL    | Received/Processed/Ignored/Failed
      - ProcessedOn      | DATETIME2(0) NULL       | UTC processing completion
      - CreatedOn        | DATETIME2(0) NOT NULL   | UTC receipt timestamp
      - createdBy        | NVARCHAR(100) NOT NULL  | System/webhook handler name
      - createdAt        | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy        | NVARCHAR(100) NULL      | Handler updating status only
      - updatedAt        | DATETIME2(0) NULL       | UTC status update timestamp
      - active           | BIT NOT NULL            | Record active status (1/0)
      - isDeleted        | BIT NOT NULL            | Reserved (never soft-deleted)
      - logs             | NVARCHAR(MAX) NULL      | Processing/error notes
      - correlationId    | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion       | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.PaymentWebhookEvents', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.PaymentWebhookEvents (
        EventId          BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_PaymentWebhookEvents_TenantId DEFAULT 1,
        Provider         VARCHAR(30) NOT NULL,
        EventKey         NVARCHAR(150) NOT NULL,
        Payload          NVARCHAR(MAX) NOT NULL,
        SignatureValid   BIT NOT NULL,
        ProcessingStatus VARCHAR(20) NOT NULL CONSTRAINT DF_PaymentWebhookEvents_Status DEFAULT 'Received',
        ProcessedOn      DATETIME2(0) NULL,
        CreatedOn        DATETIME2(0) NOT NULL CONSTRAINT DF_PaymentWebhookEvents_CreatedOn DEFAULT SYSUTCDATETIME(),
        createdBy        NVARCHAR(100) NOT NULL CONSTRAINT DF_PaymentWebhookEvents_createdBy DEFAULT N'anb',
        createdAt        DATETIME2(0) NOT NULL CONSTRAINT DF_PaymentWebhookEvents_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy        NVARCHAR(100) NULL,
        updatedAt        DATETIME2(0) NULL,
        active           BIT NOT NULL CONSTRAINT DF_PaymentWebhookEvents_active DEFAULT 1,
        isDeleted        BIT NOT NULL CONSTRAINT DF_PaymentWebhookEvents_isDeleted DEFAULT 0,
        logs             NVARCHAR(MAX) NULL,
        correlationId    UNIQUEIDENTIFIER NULL,
        rowVersion       ROWVERSION NOT NULL,
        CONSTRAINT PK_PaymentWebhookEvents PRIMARY KEY CLUSTERED (EventId),
        CONSTRAINT FK_PaymentWebhookEvents_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_PaymentWebhookEvents_Payload CHECK (ISJSON(Payload) = 1),
        CONSTRAINT CK_PaymentWebhookEvents_Status CHECK (ProcessingStatus IN ('Received','Processed','Ignored','Failed'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_PaymentWebhookEvents_Provider_Key' AND object_id = OBJECT_ID(N'CMS.PaymentWebhookEvents'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_PaymentWebhookEvents_Provider_Key ON CMS.PaymentWebhookEvents(TenantId, Provider, EventKey);
GO

/* ============================================================================
   1. Table Name  : CMS.LateFeeRules
      Purpose     : Configurable overdue fee penalty calculation rules per
                    academic year, optional program, and fee head (FR-FEE-06).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - LateFeeRuleId   | INT IDENTITY(1,1) PK   | Surrogate primary key
      - AcademicYearId  | INT NOT NULL FK        | References CMS.AcademicYears
      - ProgramId       | INT NULL FK            | Optional CMS.Programs scope
      - FeeHeadId       | INT NULL FK            | Optional CMS.FeeHeads scope
      - GraceDays       | TINYINT NOT NULL       | Grace period after DueDate
      - CalculationType | VARCHAR(20) NOT NULL   | FixedPerDay/FixedFlat/PercentPerMonth
      - RateValue       | DECIMAL(10,2) NOT NULL | Penalty rate/amount (>= 0)
      - MaxCapAmount    | DECIMAL(12,2) NULL     | Optional penalty cap
      - IsActive        | BIT NOT NULL           | Rule enabled flag
      - createdBy       | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt       | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy       | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt       | DATETIME2(0) NULL      | UTC last update timestamp
      - active          | BIT NOT NULL           | Record active status (1/0)
      - isDeleted       | BIT NOT NULL           | Soft delete flag (1/0)
      - logs            | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId   | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion      | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.LateFeeRules', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.LateFeeRules (
        LateFeeRuleId   INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_LateFeeRules_TenantId DEFAULT 1,
        AcademicYearId  INT NOT NULL,
        ProgramId       INT NULL,
        FeeHeadId       INT NULL,
        GraceDays       TINYINT NOT NULL CONSTRAINT DF_LateFeeRules_GraceDays DEFAULT 0,
        CalculationType VARCHAR(20) NOT NULL,
        RateValue       DECIMAL(10,2) NOT NULL,
        MaxCapAmount    DECIMAL(12,2) NULL,
        IsActive        BIT NOT NULL CONSTRAINT DF_LateFeeRules_IsActive DEFAULT 1,
        createdBy       NVARCHAR(100) NOT NULL CONSTRAINT DF_LateFeeRules_createdBy DEFAULT N'anb',
        createdAt       DATETIME2(0) NOT NULL CONSTRAINT DF_LateFeeRules_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy       NVARCHAR(100) NULL,
        updatedAt       DATETIME2(0) NULL,
        active          BIT NOT NULL CONSTRAINT DF_LateFeeRules_active DEFAULT 1,
        isDeleted       BIT NOT NULL CONSTRAINT DF_LateFeeRules_isDeleted DEFAULT 0,
        logs            NVARCHAR(MAX) NULL,
        correlationId   UNIQUEIDENTIFIER NULL,
        rowVersion      ROWVERSION NOT NULL,
        CONSTRAINT PK_LateFeeRules PRIMARY KEY CLUSTERED (LateFeeRuleId),
        CONSTRAINT FK_LateFeeRules_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_LateFeeRules_AcademicYears_AcademicYearId FOREIGN KEY (AcademicYearId) REFERENCES CMS.AcademicYears(AcademicYearId),
        CONSTRAINT FK_LateFeeRules_Programs_ProgramId FOREIGN KEY (ProgramId) REFERENCES CMS.Programs(ProgramId),
        CONSTRAINT FK_LateFeeRules_FeeHeads_FeeHeadId FOREIGN KEY (FeeHeadId) REFERENCES CMS.FeeHeads(FeeHeadId),
        CONSTRAINT CK_LateFeeRules_CalcType CHECK (CalculationType IN ('FixedPerDay','FixedFlat','PercentPerMonth')),
        CONSTRAINT CK_LateFeeRules_RateValue CHECK (RateValue >= 0)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_LateFeeRules_Active' AND object_id = OBJECT_ID(N'CMS.LateFeeRules'))
    CREATE NONCLUSTERED INDEX IX_LateFeeRules_Active ON CMS.LateFeeRules(AcademicYearId, IsActive) INCLUDE (ProgramId, FeeHeadId) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.FeeReminders
      Purpose     : Append-only log of scheduled/manual fee reminder dispatches
                    with deduplication across automated reminder tiers (FR-FEE-06).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ReminderId     | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - DemandId       | BIGINT NOT NULL FK      | References CMS.StudentFeeDemands
      - StudentId      | INT NOT NULL FK         | References CMS.Students
      - ReminderType   | VARCHAR(20) NOT NULL    | PreDue/OnDue/Overdue7/15/30/Manual
      - Channel        | VARCHAR(10) NOT NULL    | InApp/Email/Sms
      - NotificationId | BIGINT NULL FK          | References CMS.Notifications
      - SentOn         | DATETIME2(0) NOT NULL   | UTC dispatch timestamp
      - createdBy      | NVARCHAR(100) NOT NULL  | Worker/username creating row
      - createdAt      | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL      | Reserved (append-only table)
      - updatedAt      | DATETIME2(0) NULL       | Reserved (append-only table)
      - active         | BIT NOT NULL            | Record active status (1/0)
      - isDeleted      | BIT NOT NULL            | Reserved (never soft-deleted)
      - logs           | NVARCHAR(MAX) NULL      | Additional dispatch notes
      - correlationId  | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL     | Concurrency stamp
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.FeeReminders', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.FeeReminders (
        ReminderId     BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_FeeReminders_TenantId DEFAULT 1,
        DemandId       BIGINT NOT NULL,
        StudentId      INT NOT NULL,
        ReminderType   VARCHAR(20) NOT NULL,
        Channel        VARCHAR(10) NOT NULL,
        NotificationId BIGINT NULL,
        SentOn         DATETIME2(0) NOT NULL CONSTRAINT DF_FeeReminders_SentOn DEFAULT SYSUTCDATETIME(),
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_FeeReminders_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_FeeReminders_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_FeeReminders_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_FeeReminders_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_FeeReminders PRIMARY KEY CLUSTERED (ReminderId),
        CONSTRAINT FK_FeeReminders_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_FeeReminders_StudentFeeDemands_DemandId FOREIGN KEY (DemandId) REFERENCES CMS.StudentFeeDemands(DemandId),
        CONSTRAINT FK_FeeReminders_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_FeeReminders_Notifications_NotificationId FOREIGN KEY (NotificationId) REFERENCES CMS.Notifications(NotificationId),
        CONSTRAINT CK_FeeReminders_ReminderType CHECK (ReminderType IN ('PreDue','OnDue','Overdue7','Overdue15','Overdue30','Manual')),
        CONSTRAINT CK_FeeReminders_Channel CHECK (Channel IN ('InApp','Email','Sms'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_FeeReminders_Dedupe' AND object_id = OBJECT_ID(N'CMS.FeeReminders'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_FeeReminders_Dedupe ON CMS.FeeReminders(TenantId, DemandId, ReminderType, Channel) WHERE ReminderType <> 'Manual';
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_FeeReminders_Student' AND object_id = OBJECT_ID(N'CMS.FeeReminders'))
    CREATE NONCLUSTERED INDEX IX_FeeReminders_Student ON CMS.FeeReminders(StudentId, SentOn DESC);
GO

/* ============================================================================
   1. Table Name  : CMS.AccountingExports
      Purpose     : Tracks generated Tally, Payroll, and University portal
                    export batches with SHA-256 checksums and re-export audit.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ExportBatchId  | INT IDENTITY(1,1) PK   | Surrogate primary key
      - ExportType     | VARCHAR(25) NOT NULL   | TallyXml/TallyExcel/PayrollCsv/etc.
      - FromDate       | DATE NOT NULL          | Batch start date
      - ToDate         | DATE NOT NULL          | Batch end date
      - RecordCount    | INT NOT NULL           | Exported rows count
      - TotalAmount    | DECIMAL(14,2) NULL     | Batch financial total
      - PayloadHash    | CHAR(64) NOT NULL      | SHA-256 hex digest
      - FilePath       | NVARCHAR(500) NOT NULL | Stored file path
      - IsReExport     | BIT NOT NULL           | Re-export override flag
      - ReExportReason | NVARCHAR(300) NULL     | Reason if IsReExport = 1
      - ExportedBy     | INT NOT NULL FK        | Operator CMS.Users(UserId)
      - ExportedOn     | DATETIME2(0) NOT NULL  | UTC export timestamp
      - createdBy      | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt      | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy      | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt      | DATETIME2(0) NULL      | UTC last update timestamp
      - active         | BIT NOT NULL           | Record active status (1/0)
      - isDeleted      | BIT NOT NULL           | Soft delete flag (1/0)
      - logs           | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId  | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion     | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.AccountingExports', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.AccountingExports (
        ExportBatchId  INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_AccountingExports_TenantId DEFAULT 1,
        ExportType     VARCHAR(25) NOT NULL,
        FromDate       DATE NOT NULL,
        ToDate         DATE NOT NULL,
        RecordCount    INT NOT NULL,
        TotalAmount    DECIMAL(14,2) NULL,
        PayloadHash    CHAR(64) NOT NULL,
        FilePath       NVARCHAR(500) NOT NULL,
        IsReExport     BIT NOT NULL CONSTRAINT DF_AccountingExports_IsReExport DEFAULT 0,
        ReExportReason NVARCHAR(300) NULL,
        ExportedBy     INT NOT NULL,
        ExportedOn     DATETIME2(0) NOT NULL CONSTRAINT DF_AccountingExports_ExportedOn DEFAULT SYSUTCDATETIME(),
        createdBy      NVARCHAR(100) NOT NULL CONSTRAINT DF_AccountingExports_createdBy DEFAULT N'anb',
        createdAt      DATETIME2(0) NOT NULL CONSTRAINT DF_AccountingExports_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy      NVARCHAR(100) NULL,
        updatedAt      DATETIME2(0) NULL,
        active         BIT NOT NULL CONSTRAINT DF_AccountingExports_active DEFAULT 1,
        isDeleted      BIT NOT NULL CONSTRAINT DF_AccountingExports_isDeleted DEFAULT 0,
        logs           NVARCHAR(MAX) NULL,
        correlationId  UNIQUEIDENTIFIER NULL,
        rowVersion     ROWVERSION NOT NULL,
        CONSTRAINT PK_AccountingExports PRIMARY KEY CLUSTERED (ExportBatchId),
        CONSTRAINT FK_AccountingExports_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_AccountingExports_Users_ExportedBy FOREIGN KEY (ExportedBy) REFERENCES CMS.Users(UserId),
        CONSTRAINT CK_AccountingExports_ExportType CHECK (ExportType IN ('TallyXml','TallyExcel','PayrollCsv','PayrollExcel','UniversityPortal'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_AccountingExports_Batch' AND object_id = OBJECT_ID(N'CMS.AccountingExports'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_AccountingExports_Batch ON CMS.AccountingExports(TenantId, ExportType, FromDate, ToDate) WHERE IsReExport = 0 AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AccountingExports_ExportedOn' AND object_id = OBJECT_ID(N'CMS.AccountingExports'))
    CREATE NONCLUSTERED INDEX IX_AccountingExports_ExportedOn ON CMS.AccountingExports(ExportedOn DESC);
GO

/* ============================================================================
   1. Table Name  : CMS.IdempotencyKeys
      Purpose     : Enforces API-level Idempotency-Key deduplication and
                    cached response replay for payment and critical POSTs.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - IdempotencyKeyId   | BIGINT IDENTITY(1,1) PK | Surrogate primary key
      - IdempotencyKey     | NVARCHAR(100) NOT NULL  | Client Idempotency-Key header
      - Scope              | VARCHAR(80) NOT NULL    | Endpoint/operation scope
      - RequestUserId      | INT NULL                | Acting UserId
      - RequestHash        | CHAR(64) NOT NULL       | SHA-256 of request body
      - Status             | VARCHAR(15) NOT NULL    | InProgress/Completed/Failed
      - ResponseStatusCode | SMALLINT NULL           | Cached HTTP status code
      - ResponseBody       | NVARCHAR(MAX) NULL      | Cached JSON response
      - LockedUntil        | DATETIME2(0) NOT NULL   | In-flight lock expiration
      - ExpiresOn          | DATETIME2(0) NOT NULL   | Key retention TTL UTC
      - CreatedOn          | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - createdBy          | NVARCHAR(100) NOT NULL  | Username/system creating row
      - createdAt          | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy          | NVARCHAR(100) NULL      | Username who last updated
      - updatedAt          | DATETIME2(0) NULL       | UTC last update timestamp
      - active             | BIT NOT NULL            | Record active status (1/0)
      - isDeleted          | BIT NOT NULL            | Soft delete flag (1/0)
      - logs               | NVARCHAR(MAX) NULL      | Change notes/remarks
      - correlationId      | UNIQUEIDENTIFIER NULL   | API trace correlation ID
      - rowVersion         | ROWVERSION NOT NULL     | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.IdempotencyKeys', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.IdempotencyKeys (
        IdempotencyKeyId   BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_IdempotencyKeys_TenantId DEFAULT 1,
        IdempotencyKey     NVARCHAR(100) NOT NULL,
        Scope              VARCHAR(80) NOT NULL,
        RequestUserId      INT NULL,
        RequestHash        CHAR(64) NOT NULL,
        Status             VARCHAR(15) NOT NULL CONSTRAINT DF_IdempotencyKeys_Status DEFAULT 'InProgress',
        ResponseStatusCode SMALLINT NULL,
        ResponseBody       NVARCHAR(MAX) NULL,
        LockedUntil        DATETIME2(0) NOT NULL,
        ExpiresOn          DATETIME2(0) NOT NULL,
        CreatedOn          DATETIME2(0) NOT NULL CONSTRAINT DF_IdempotencyKeys_CreatedOn DEFAULT SYSUTCDATETIME(),
        createdBy          NVARCHAR(100) NOT NULL CONSTRAINT DF_IdempotencyKeys_createdBy DEFAULT N'anb',
        createdAt          DATETIME2(0) NOT NULL CONSTRAINT DF_IdempotencyKeys_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy          NVARCHAR(100) NULL,
        updatedAt          DATETIME2(0) NULL,
        active             BIT NOT NULL CONSTRAINT DF_IdempotencyKeys_active DEFAULT 1,
        isDeleted          BIT NOT NULL CONSTRAINT DF_IdempotencyKeys_isDeleted DEFAULT 0,
        logs               NVARCHAR(MAX) NULL,
        correlationId      UNIQUEIDENTIFIER NULL,
        rowVersion         ROWVERSION NOT NULL,
        CONSTRAINT PK_IdempotencyKeys PRIMARY KEY CLUSTERED (IdempotencyKeyId),
        CONSTRAINT FK_IdempotencyKeys_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_IdempotencyKeys_Status CHECK (Status IN ('InProgress','Completed','Failed')),
        CONSTRAINT CK_IdempotencyKeys_ResponseBody CHECK (ResponseBody IS NULL OR ISJSON(ResponseBody) = 1)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_IdempotencyKeys_Key_Scope' AND object_id = OBJECT_ID(N'CMS.IdempotencyKeys'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_IdempotencyKeys_Key_Scope ON CMS.IdempotencyKeys(TenantId, IdempotencyKey, Scope);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_IdempotencyKeys_ExpiresOn' AND object_id = OBJECT_ID(N'CMS.IdempotencyKeys'))
    CREATE NONCLUSTERED INDEX IX_IdempotencyKeys_ExpiresOn ON CMS.IdempotencyKeys(ExpiresOn);
GO

/* ============================================================================
   11. LIBRARY DOMAIN (6 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.Books
      Purpose     : Bibliographic catalog of library books and journals.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - BookId        | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Isbn          | NVARCHAR(20) NULL      | ISBN-10 / ISBN-13
      - Title         | NVARCHAR(250) NOT NULL | Publication title
      - Author        | NVARCHAR(200) NOT NULL | Author(s)
      - Publisher     | NVARCHAR(150) NULL     | Publisher name
      - Category      | NVARCHAR(80) NOT NULL  | Subject category
      - Edition       | NVARCHAR(30) NULL      | Edition string
      - [Type]        | VARCHAR(15) NOT NULL   | Book or Journal
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Books', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Books (
        BookId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Books_TenantId DEFAULT 1,
        Isbn          NVARCHAR(20) NULL,
        Title         NVARCHAR(250) NOT NULL,
        Author        NVARCHAR(200) NOT NULL,
        Publisher     NVARCHAR(150) NULL,
        Category      NVARCHAR(80) NOT NULL,
        Edition       NVARCHAR(30) NULL,
        [Type]        VARCHAR(15) NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Books_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Books_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Books_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Books_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Books PRIMARY KEY CLUSTERED (BookId),
        CONSTRAINT FK_Books_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_Books_Type CHECK ([Type] IN ('Book','Journal'))
    );
END
GO

/* ============================================================================
   1. Table Name  : CMS.BookCopies
      Purpose     : Physical barcoded inventory copies of Books with shelf
                    location and circulation availability status.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - CopyId        | INT IDENTITY(1,1) PK   | Surrogate primary key
      - BookId        | INT NOT NULL FK        | References CMS.Books
      - Barcode       | NVARCHAR(50) NOT NULL  | Unique physical barcode
      - RackLocation  | NVARCHAR(50) NOT NULL  | Shelf/rack identifier
      - Status        | VARCHAR(15) NOT NULL   | Available/Issued/Lost/Reserved
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.BookCopies', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.BookCopies (
        CopyId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_BookCopies_TenantId DEFAULT 1,
        BookId        INT NOT NULL,
        Barcode       NVARCHAR(50) NOT NULL,
        RackLocation  NVARCHAR(50) NOT NULL,
        Status        VARCHAR(15) NOT NULL CONSTRAINT DF_BookCopies_Status DEFAULT 'Available',
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_BookCopies_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_BookCopies_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_BookCopies_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_BookCopies_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_BookCopies PRIMARY KEY CLUSTERED (CopyId),
        CONSTRAINT FK_BookCopies_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_BookCopies_Books_BookId FOREIGN KEY (BookId) REFERENCES CMS.Books(BookId),
        CONSTRAINT CK_BookCopies_Status CHECK (Status IN ('Available','Issued','Lost','Reserved'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_BookCopies_Barcode' AND object_id = OBJECT_ID(N'CMS.BookCopies'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_BookCopies_Barcode ON CMS.BookCopies(TenantId, Barcode) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Members
      Purpose     : Library membership accounts linked to either a Student
                    or Faculty Employee with borrowing quota limits.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - MemberId      | INT IDENTITY(1,1) PK   | Surrogate primary key
      - MemberType    | VARCHAR(15) NOT NULL   | Student or Faculty
      - StudentId     | INT NULL FK            | References CMS.Students
      - EmployeeId    | INT NULL FK            | References CMS.Employees
      - BorrowLimit   | INT NOT NULL           | Max concurrent books (> 0)
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Members', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Members (
        MemberId      INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Members_TenantId DEFAULT 1,
        MemberType    VARCHAR(15) NOT NULL,
        StudentId     INT NULL,
        EmployeeId    INT NULL,
        BorrowLimit   INT NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Members_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Members_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Members_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Members_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Members PRIMARY KEY CLUSTERED (MemberId),
        CONSTRAINT FK_Members_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Members_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_Members_Employees_EmployeeId FOREIGN KEY (EmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT CK_Members_MemberType CHECK (MemberType IN ('Student','Faculty')),
        CONSTRAINT CK_Members_BorrowLimit CHECK (BorrowLimit > 0),
        CONSTRAINT CK_Members_ExclusiveEntity CHECK ((MemberType = 'Student' AND StudentId IS NOT NULL AND EmployeeId IS NULL) OR (MemberType = 'Faculty' AND EmployeeId IS NOT NULL AND StudentId IS NULL))
    );
END
GO

/* ============================================================================
   1. Table Name  : CMS.Issues
      Purpose     : Tracks library book circulation checkouts, due dates,
                    renewals, and return dates.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - IssueId       | INT IDENTITY(1,1) PK   | Surrogate primary key
      - CopyId        | INT NOT NULL FK        | References CMS.BookCopies
      - MemberId      | INT NOT NULL FK        | References CMS.Members
      - IssueDate     | DATE NOT NULL          | Checkout date
      - DueDate       | DATE NOT NULL          | Expected return date
      - ReturnDate    | DATE NULL              | Actual return date
      - RenewCount    | TINYINT NOT NULL       | Number of renewals
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Issues', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Issues (
        IssueId       INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Issues_TenantId DEFAULT 1,
        CopyId        INT NOT NULL,
        MemberId      INT NOT NULL,
        IssueDate     DATE NOT NULL,
        DueDate       DATE NOT NULL,
        ReturnDate    DATE NULL,
        RenewCount    TINYINT NOT NULL CONSTRAINT DF_Issues_RenewCount DEFAULT 0,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Issues_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Issues_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Issues_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Issues_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Issues PRIMARY KEY CLUSTERED (IssueId),
        CONSTRAINT FK_Issues_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Issues_BookCopies_CopyId FOREIGN KEY (CopyId) REFERENCES CMS.BookCopies(CopyId),
        CONSTRAINT FK_Issues_Members_MemberId FOREIGN KEY (MemberId) REFERENCES CMS.Members(MemberId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Issues_Member_Open' AND object_id = OBJECT_ID(N'CMS.Issues'))
    CREATE NONCLUSTERED INDEX IX_Issues_Member_Open ON CMS.Issues(MemberId, ReturnDate) INCLUDE (CopyId, DueDate) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Reservations
      Purpose     : Manages member hold/reservation queue for checked-out books.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - ReservationId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - BookId        | INT NOT NULL FK        | References CMS.Books
      - MemberId      | INT NOT NULL FK        | References CMS.Members
      - ReservedOn    | DATETIME2(0) NOT NULL  | UTC reservation timestamp
      - Status        | VARCHAR(20) NOT NULL   | Active/Fulfilled/Cancelled/Expired
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Reservations', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Reservations (
        ReservationId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Reservations_TenantId DEFAULT 1,
        BookId        INT NOT NULL,
        MemberId      INT NOT NULL,
        ReservedOn    DATETIME2(0) NOT NULL CONSTRAINT DF_Reservations_ReservedOn DEFAULT SYSUTCDATETIME(),
        Status        VARCHAR(20) NOT NULL CONSTRAINT DF_Reservations_Status DEFAULT 'Active',
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Reservations_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Reservations_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Reservations_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Reservations_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Reservations PRIMARY KEY CLUSTERED (ReservationId),
        CONSTRAINT FK_Reservations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Reservations_Books_BookId FOREIGN KEY (BookId) REFERENCES CMS.Books(BookId),
        CONSTRAINT FK_Reservations_Members_MemberId FOREIGN KEY (MemberId) REFERENCES CMS.Members(MemberId),
        CONSTRAINT CK_Reservations_Status CHECK (Status IN ('Active','Fulfilled','Cancelled','Expired'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Reservations_Book_Status' AND object_id = OBJECT_ID(N'CMS.Reservations'))
    CREATE NONCLUSTERED INDEX IX_Reservations_Book_Status ON CMS.Reservations(BookId, Status) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Fines
      Purpose     : Records overdue, lost, or damaged library fines and links
                    billed fines to StudentFeeDemands.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - FineId        | INT IDENTITY(1,1) PK   | Surrogate primary key
      - IssueId       | INT NOT NULL FK        | References CMS.Issues
      - Reason        | VARCHAR(15) NOT NULL   | Overdue/Lost/Damaged
      - Amount        | DECIMAL(12,2) NOT NULL | Fine amount (>= 0)
      - DemandId      | BIGINT NULL FK         | Linked CMS.StudentFeeDemands
      - Status        | VARCHAR(15) NOT NULL   | Pending/Billed/Paid/Waived
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Fines', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Fines (
        FineId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Fines_TenantId DEFAULT 1,
        IssueId       INT NOT NULL,
        Reason        VARCHAR(15) NOT NULL,
        Amount        DECIMAL(12,2) NOT NULL,
        DemandId      BIGINT NULL,
        Status        VARCHAR(15) NOT NULL CONSTRAINT DF_Fines_Status DEFAULT 'Pending',
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Fines_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Fines_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Fines_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Fines_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Fines PRIMARY KEY CLUSTERED (FineId),
        CONSTRAINT FK_Fines_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Fines_Issues_IssueId FOREIGN KEY (IssueId) REFERENCES CMS.Issues(IssueId),
        CONSTRAINT FK_Fines_StudentFeeDemands_DemandId FOREIGN KEY (DemandId) REFERENCES CMS.StudentFeeDemands(DemandId),
        CONSTRAINT CK_Fines_Reason CHECK (Reason IN ('Overdue','Lost','Damaged')),
        CONSTRAINT CK_Fines_Amount CHECK (Amount >= 0),
        CONSTRAINT CK_Fines_Status CHECK (Status IN ('Pending','Billed','Paid','Waived'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Fines_IssueId' AND object_id = OBJECT_ID(N'CMS.Fines'))
    CREATE NONCLUSTERED INDEX IX_Fines_IssueId ON CMS.Fines(IssueId) WHERE isDeleted = 0;
GO

/* ============================================================================
   12. HOSTEL & TRANSPORT DOMAIN (7 Tables)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.Hostels
      Purpose     : Master catalog of campus residential hostel buildings and
                    assigned wardens.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - HostelId         | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Name             | NVARCHAR(100) NOT NULL | Unique hostel name
      - Gender           | VARCHAR(10) NOT NULL   | Male/Female/CoEd
      - WardenEmployeeId | INT NULL FK            | Warden CMS.Employees
      - createdBy        | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt        | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy        | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt        | DATETIME2(0) NULL      | UTC last update timestamp
      - active           | BIT NOT NULL           | Record active status (1/0)
      - isDeleted        | BIT NOT NULL           | Soft delete flag (1/0)
      - logs             | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId    | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion       | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Hostels', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Hostels (
        HostelId         INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Hostels_TenantId DEFAULT 1,
        Name             NVARCHAR(100) NOT NULL,
        Gender           VARCHAR(10) NOT NULL,
        WardenEmployeeId INT NULL,
        createdBy        NVARCHAR(100) NOT NULL CONSTRAINT DF_Hostels_createdBy DEFAULT N'anb',
        createdAt        DATETIME2(0) NOT NULL CONSTRAINT DF_Hostels_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy        NVARCHAR(100) NULL,
        updatedAt        DATETIME2(0) NULL,
        active           BIT NOT NULL CONSTRAINT DF_Hostels_active DEFAULT 1,
        isDeleted        BIT NOT NULL CONSTRAINT DF_Hostels_isDeleted DEFAULT 0,
        logs             NVARCHAR(MAX) NULL,
        correlationId    UNIQUEIDENTIFIER NULL,
        rowVersion       ROWVERSION NOT NULL,
        CONSTRAINT PK_Hostels PRIMARY KEY CLUSTERED (HostelId),
        CONSTRAINT FK_Hostels_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Hostels_Employees_WardenId FOREIGN KEY (WardenEmployeeId) REFERENCES CMS.Employees(EmployeeId),
        CONSTRAINT CK_Hostels_Gender CHECK (Gender IN ('Male','Female','CoEd'))
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Hostels_Name' AND object_id = OBJECT_ID(N'CMS.Hostels'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Hostels_Name ON CMS.Hostels(TenantId, Name) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.HostelRooms
      Purpose     : Inventory of hostel rooms, bed capacity, and monthly fee
                    (distinct from Timetable CMS.Rooms).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - RoomId        | INT IDENTITY(1,1) PK   | Surrogate primary key
      - HostelId      | INT NOT NULL FK        | References CMS.Hostels
      - Block         | NVARCHAR(20) NOT NULL  | Wing/block identifier
      - RoomNo        | NVARCHAR(20) NOT NULL  | Room number
      - BedCapacity   | TINYINT NOT NULL       | Total beds (> 0)
      - MonthlyFee    | DECIMAL(10,2) NOT NULL | Monthly room tariff
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.HostelRooms', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.HostelRooms (
        RoomId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_HostelRooms_TenantId DEFAULT 1,
        HostelId      INT NOT NULL,
        Block         NVARCHAR(20) NOT NULL,
        RoomNo        NVARCHAR(20) NOT NULL,
        BedCapacity   TINYINT NOT NULL,
        MonthlyFee    DECIMAL(10,2) NOT NULL CONSTRAINT DF_HostelRooms_MonthlyFee DEFAULT 0,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_HostelRooms_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_HostelRooms_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_HostelRooms_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_HostelRooms_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_HostelRooms PRIMARY KEY CLUSTERED (RoomId),
        CONSTRAINT FK_HostelRooms_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_HostelRooms_Hostels_HostelId FOREIGN KEY (HostelId) REFERENCES CMS.Hostels(HostelId),
        CONSTRAINT CK_HostelRooms_BedCapacity CHECK (BedCapacity > 0)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_HostelRooms_Composite' AND object_id = OBJECT_ID(N'CMS.HostelRooms'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_HostelRooms_Composite ON CMS.HostelRooms(TenantId, HostelId, Block, RoomNo) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.HostelAllocations
      Purpose     : Tracks student hostel room assignments and mess charges,
                    enforcing at most one active room per student.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - AllocationId  | INT IDENTITY(1,1) PK   | Surrogate primary key
      - StudentId     | INT NOT NULL FK        | References CMS.Students
      - RoomId        | INT NOT NULL FK        | References CMS.HostelRooms
      - FromDate      | DATE NOT NULL          | Check-in date
      - ToDate        | DATE NULL              | Vacate date (NULL=active)
      - MessCharge    | DECIMAL(10,2) NOT NULL | Monthly mess fee
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.HostelAllocations', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.HostelAllocations (
        AllocationId  INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_HostelAllocations_TenantId DEFAULT 1,
        StudentId     INT NOT NULL,
        RoomId        INT NOT NULL,
        FromDate      DATE NOT NULL,
        ToDate        DATE NULL,
        MessCharge    DECIMAL(10,2) NOT NULL CONSTRAINT DF_HostelAllocations_MessCharge DEFAULT 0,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_HostelAllocations_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_HostelAllocations_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_HostelAllocations_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_HostelAllocations_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_HostelAllocations PRIMARY KEY CLUSTERED (AllocationId),
        CONSTRAINT FK_HostelAllocations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_HostelAllocations_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_HostelAllocations_HostelRooms_RoomId FOREIGN KEY (RoomId) REFERENCES CMS.HostelRooms(RoomId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_HostelAllocations_ActiveStudent' AND object_id = OBJECT_ID(N'CMS.HostelAllocations'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_HostelAllocations_ActiveStudent ON CMS.HostelAllocations(TenantId, StudentId) WHERE ToDate IS NULL AND isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_HostelAllocations_RoomId' AND object_id = OBJECT_ID(N'CMS.HostelAllocations'))
    CREATE NONCLUSTERED INDEX IX_HostelAllocations_RoomId ON CMS.HostelAllocations(RoomId) WHERE ToDate IS NULL AND isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.MessMenus
      Purpose     : Stores hostel/college mess meal plans, weekly food menus,
                    and standard monthly mess fee tariffs.
   2. Fields      :
      - MessMenuId     | INT IDENTITY(1,1) PK   | Surrogate primary key
      - TenantId       | INT NOT NULL FK        | References CMS.Tenants(TenantId)
      - HostelId       | INT NULL FK            | Optional CMS.Hostels (NULL=College-wide)
      - MealPlanName   | NVARCHAR(60) NOT NULL  | Plan label (Standard Veg, Special, etc.)
      - DayOfWeek      | VARCHAR(15) NOT NULL   | Daily / Monday..Sunday
      - MealType       | VARCHAR(20) NOT NULL   | Breakfast / Lunch / Snacks / Dinner
      - MenuItems      | NVARCHAR(500) NOT NULL | Food items list
      - MonthlyFee     | DECIMAL(10,2) NOT NULL | Monthly mess tariff
   ============================================================================ */
IF OBJECT_ID(N'CMS.MessMenus', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.MessMenus (
        MessMenuId    INT IDENTITY(1,1) NOT NULL,
        TenantId      INT NOT NULL CONSTRAINT DF_MessMenus_TenantId DEFAULT 1,
        HostelId      INT NULL,
        MealPlanName  NVARCHAR(60) NOT NULL,
        [DayOfWeek]   VARCHAR(15) NOT NULL,
        MealType      VARCHAR(20) NOT NULL,
        MenuItems     NVARCHAR(500) NOT NULL,
        MonthlyFee    DECIMAL(10,2) NOT NULL CONSTRAINT DF_MessMenus_MonthlyFee DEFAULT 2500,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_MessMenus_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_MessMenus_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_MessMenus_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_MessMenus_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_MessMenus PRIMARY KEY CLUSTERED (MessMenuId),
        CONSTRAINT FK_MessMenus_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_MessMenus_Hostels_HostelId FOREIGN KEY (HostelId) REFERENCES CMS.Hostels(HostelId),
        CONSTRAINT CK_MessMenus_DayOfWeek CHECK ([DayOfWeek] IN ('Daily','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday')),
        CONSTRAINT CK_MessMenus_MealType CHECK (MealType IN ('Breakfast','Lunch','Snacks','Dinner')),
        CONSTRAINT CK_MessMenus_MonthlyFee CHECK (MonthlyFee >= 0)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_MessMenus_Composite' AND object_id = OBJECT_ID(N'CMS.MessMenus'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_MessMenus_Composite ON CMS.MessMenus(TenantId, HostelId, MealPlanName, [DayOfWeek], MealType) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Routes
      Purpose     : Master catalog of college bus transport routes and base fare.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - RouteId       | INT IDENTITY(1,1) PK   | Surrogate primary key
      - Name          | NVARCHAR(100) NOT NULL | Unique route name
      - Fare          | DECIMAL(10,2) NOT NULL | Default route fare
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Routes', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Routes (
        RouteId       INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Routes_TenantId DEFAULT 1,
        Name          NVARCHAR(100) NOT NULL,
        Fare          DECIMAL(10,2) NOT NULL CONSTRAINT DF_Routes_Fare DEFAULT 0,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Routes_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Routes_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Routes_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Routes_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Routes PRIMARY KEY CLUSTERED (RouteId),
        CONSTRAINT FK_Routes_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),

    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Routes_Name' AND object_id = OBJECT_ID(N'CMS.Routes'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Routes_Name ON CMS.Routes(TenantId, Name) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Stops
      Purpose     : Ordered pickup/drop stops and stop-wise fares along a Route.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - StopId        | INT IDENTITY(1,1) PK   | Surrogate primary key
      - RouteId       | INT NOT NULL FK        | References CMS.Routes
      - Name          | NVARCHAR(100) NOT NULL | Stop/landmark name
      - Sequence      | SMALLINT NOT NULL      | Stop order along route
      - Fare          | DECIMAL(10,2) NOT NULL | Stop-specific fare (>= 0)
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Stops', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Stops (
        StopId        INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Stops_TenantId DEFAULT 1,
        RouteId       INT NOT NULL,
        Name          NVARCHAR(100) NOT NULL,
        [Sequence]    SMALLINT NOT NULL,
        Fare          DECIMAL(10,2) NOT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Stops_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Stops_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Stops_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Stops_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Stops PRIMARY KEY CLUSTERED (StopId),
        CONSTRAINT FK_Stops_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Stops_Routes_RouteId FOREIGN KEY (RouteId) REFERENCES CMS.Routes(RouteId),
        CONSTRAINT CK_Stops_Fare CHECK (Fare >= 0)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Stops_Route_Seq' AND object_id = OBJECT_ID(N'CMS.Stops'))
    CREATE NONCLUSTERED INDEX IX_Stops_Route_Seq ON CMS.Stops(RouteId, [Sequence]) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.Vehicles
      Purpose     : Fleet registry of college buses, seating capacity, driver
                    contacts, and route assignments.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - VehicleId     | INT IDENTITY(1,1) PK   | Surrogate primary key
      - RegNo         | NVARCHAR(30) NOT NULL  | Vehicle registration number
      - Capacity      | SMALLINT NOT NULL      | Seating capacity (> 0)
      - DriverName    | NVARCHAR(100) NOT NULL | Assigned driver name
      - DriverMobile  | NVARCHAR(20) NOT NULL  | Driver contact mobile
      - RouteId       | INT NULL FK            | Assigned CMS.Routes
      - createdBy     | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt     | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt     | DATETIME2(0) NULL      | UTC last update timestamp
      - active        | BIT NOT NULL           | Record active status (1/0)
      - isDeleted     | BIT NOT NULL           | Soft delete flag (1/0)
      - logs          | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion    | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.Vehicles', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.Vehicles (
        VehicleId     INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_Vehicles_TenantId DEFAULT 1,
        RegNo         NVARCHAR(30) NOT NULL,
        Capacity      SMALLINT NOT NULL,
        DriverName    NVARCHAR(100) NOT NULL,
        DriverMobile  NVARCHAR(20) NOT NULL,
        RouteId       INT NULL,
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_Vehicles_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Vehicles_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_Vehicles_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_Vehicles_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_Vehicles PRIMARY KEY CLUSTERED (VehicleId),
        CONSTRAINT FK_Vehicles_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_Vehicles_Routes_RouteId FOREIGN KEY (RouteId) REFERENCES CMS.Routes(RouteId),
        CONSTRAINT CK_Vehicles_Capacity CHECK (Capacity > 0)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_Vehicles_RegNo' AND object_id = OBJECT_ID(N'CMS.Vehicles'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_Vehicles_RegNo ON CMS.Vehicles(TenantId, RegNo) WHERE isDeleted = 0;
GO

/* ============================================================================
   1. Table Name  : CMS.TransportAllocations
      Purpose     : Tracks student bus route and stop passes, enforcing at
                    most one active transport pass per student.
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - TransportAllocationId | INT IDENTITY(1,1) PK   | Surrogate primary key
      - StudentId             | INT NOT NULL FK        | References CMS.Students
      - RouteId               | INT NOT NULL FK        | References CMS.Routes
      - StopId                | INT NOT NULL FK        | References CMS.Stops
      - FromDate              | DATE NOT NULL          | Pass effective start date
      - ToDate                | DATE NULL              | Pass end date (NULL=active)
      - createdBy             | NVARCHAR(100) NOT NULL | Username who created row
      - createdAt             | DATETIME2(0) NOT NULL  | UTC creation timestamp
      - updatedBy             | NVARCHAR(100) NULL     | Username who last updated
      - updatedAt             | DATETIME2(0) NULL      | UTC last update timestamp
      - active                | BIT NOT NULL           | Record active status (1/0)
      - isDeleted             | BIT NOT NULL           | Soft delete flag (1/0)
      - logs                  | NVARCHAR(MAX) NULL     | Change notes/remarks
      - correlationId         | UNIQUEIDENTIFIER NULL  | API trace correlation ID
      - rowVersion            | ROWVERSION NOT NULL    | Optimistic concurrency token
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.TransportAllocations', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.TransportAllocations (
        TransportAllocationId INT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_TransportAllocations_TenantId DEFAULT 1,
        StudentId             INT NOT NULL,
        RouteId               INT NOT NULL,
        StopId                INT NOT NULL,
        FromDate              DATE NOT NULL,
        ToDate                DATE NULL,
        createdBy             NVARCHAR(100) NOT NULL CONSTRAINT DF_TransportAllocations_createdBy DEFAULT N'anb',
        createdAt             DATETIME2(0) NOT NULL CONSTRAINT DF_TransportAllocations_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy             NVARCHAR(100) NULL,
        updatedAt             DATETIME2(0) NULL,
        active                BIT NOT NULL CONSTRAINT DF_TransportAllocations_active DEFAULT 1,
        isDeleted             BIT NOT NULL CONSTRAINT DF_TransportAllocations_isDeleted DEFAULT 0,
        logs                  NVARCHAR(MAX) NULL,
        correlationId         UNIQUEIDENTIFIER NULL,
        rowVersion            ROWVERSION NOT NULL,
        CONSTRAINT PK_TransportAllocations PRIMARY KEY CLUSTERED (TransportAllocationId),
        CONSTRAINT FK_TransportAllocations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT FK_TransportAllocations_Students_StudentId FOREIGN KEY (StudentId) REFERENCES CMS.Students(StudentId),
        CONSTRAINT FK_TransportAllocations_Routes_RouteId FOREIGN KEY (RouteId) REFERENCES CMS.Routes(RouteId),
        CONSTRAINT FK_TransportAllocations_Stops_StopId FOREIGN KEY (StopId) REFERENCES CMS.Stops(StopId)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_TransportAllocations_ActiveStudent' AND object_id = OBJECT_ID(N'CMS.TransportAllocations'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_TransportAllocations_ActiveStudent ON CMS.TransportAllocations(TenantId, StudentId) WHERE ToDate IS NULL AND isDeleted = 0;
GO

/* ============================================================================
   13. AUDIT DOMAIN (1 Table — Yearly Partitioned, 7-Year Retention)
   ============================================================================ */

/* ============================================================================
   1. Table Name  : CMS.AuditLog
      Purpose     : Append-only, yearly-partitioned audit trail recording JSON
                    before/after snapshots for all domain mutations (NFR-10).
   2. Fields      :
      - TenantId         | INT NOT NULL FK            | References CMS.Tenants(TenantId)
      - AuditId       | BIGINT IDENTITY(1,1) PK | Surrogate sequence ID
      - Entity        | NVARCHAR(100) NOT NULL  | Target table/entity name
      - EntityId      | NVARCHAR(50) NOT NULL   | Primary key value of entity
      - [Action]      | VARCHAR(20) NOT NULL    | Create/Update/Delete/Approve/Reject/Lock/Unlock/Publish/Export
      - OldValue      | NVARCHAR(MAX) NULL      | Pre-change JSON snapshot
      - NewValue      | NVARCHAR(MAX) NULL      | Post-change JSON snapshot
      - UserId        | INT NULL                | Acting UserId
      - CorrelationId | UNIQUEIDENTIFIER NULL   | Request correlation ID (API trace)
      - IpAddress     | NVARCHAR(45) NULL       | Client IPv4/IPv6 address
      - [Timestamp]   | DATETIME2(0) NOT NULL   | Partition key UTC timestamp
      - createdBy     | NVARCHAR(100) NOT NULL  | Acting username inserting row
      - createdAt     | DATETIME2(0) NOT NULL   | UTC creation timestamp
      - updatedBy     | NVARCHAR(100) NULL      | Reserved (append-only table)
      - updatedAt     | DATETIME2(0) NULL       | Reserved (append-only table)
      - active        | BIT NOT NULL            | Record active status (1/0)
      - isDeleted     | BIT NOT NULL            | Reserved (never soft-deleted)
      - logs          | NVARCHAR(MAX) NULL      | Additional audit context
      - rowVersion    | ROWVERSION NOT NULL     | Concurrency stamp
   3. Created On  : 2026-12-02 13:18:00 IST
      Created By  : anb
      Last Updated: 2026-12-02 13:18:00 IST (anb) - Initial creation; 2026-12-03 19:20:00 IST (anb) - Added TenantId (Phase MT-1.2)
   ============================================================================ */
IF OBJECT_ID(N'CMS.AuditLog', N'U') IS NULL
BEGIN
    CREATE TABLE CMS.AuditLog (
        AuditId       BIGINT IDENTITY(1,1) NOT NULL,
        TenantId           INT NOT NULL CONSTRAINT DF_AuditLog_TenantId DEFAULT 1,
        Entity        NVARCHAR(100) NOT NULL,
        EntityId      NVARCHAR(50) NOT NULL,
        [Action]      VARCHAR(20) NOT NULL,
        OldValue      NVARCHAR(MAX) NULL,
        NewValue      NVARCHAR(MAX) NULL,
        UserId        INT NULL,
        correlationId UNIQUEIDENTIFIER NULL,
        IpAddress     NVARCHAR(45) NULL,
        [Timestamp]   DATETIME2(0) NOT NULL CONSTRAINT DF_AuditLog_Timestamp DEFAULT SYSUTCDATETIME(),
        createdBy     NVARCHAR(100) NOT NULL CONSTRAINT DF_AuditLog_createdBy DEFAULT N'anb',
        createdAt     DATETIME2(0) NOT NULL CONSTRAINT DF_AuditLog_createdAt DEFAULT SYSUTCDATETIME(),
        updatedBy     NVARCHAR(100) NULL,
        updatedAt     DATETIME2(0) NULL,
        active        BIT NOT NULL CONSTRAINT DF_AuditLog_active DEFAULT 1,
        isDeleted     BIT NOT NULL CONSTRAINT DF_AuditLog_isDeleted DEFAULT 0,
        logs          NVARCHAR(MAX) NULL,
        rowVersion    ROWVERSION NOT NULL,
        CONSTRAINT PK_AuditLog PRIMARY KEY CLUSTERED (AuditId, [Timestamp]) ON PS_AuditLog_Yearly([Timestamp]),
        CONSTRAINT FK_AuditLog_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId),
        CONSTRAINT CK_AuditLog_Action CHECK ([Action] IN ('Create','Update','Delete','Approve','Reject','Lock','Unlock','Publish','Export')),
        CONSTRAINT CK_AuditLog_OldValue CHECK (OldValue IS NULL OR ISJSON(OldValue) = 1),
        CONSTRAINT CK_AuditLog_NewValue CHECK (NewValue IS NULL OR ISJSON(NewValue) = 1)
    );
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AuditLog_Entity' AND object_id = OBJECT_ID(N'CMS.AuditLog'))
    CREATE NONCLUSTERED INDEX IX_AuditLog_Entity ON CMS.AuditLog(Entity, EntityId, [Timestamp] DESC) ON PS_AuditLog_Yearly([Timestamp]);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AuditLog_User' AND object_id = OBJECT_ID(N'CMS.AuditLog'))
    CREATE NONCLUSTERED INDEX IX_AuditLog_User ON CMS.AuditLog(UserId, [Timestamp] DESC) ON PS_AuditLog_Yearly([Timestamp]);
GO

IF COL_LENGTH(N'CMS.AuditLog', N'TenantId') IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AuditLog_Tenant_Timestamp' AND object_id = OBJECT_ID(N'CMS.AuditLog'))
    CREATE NONCLUSTERED INDEX IX_AuditLog_Tenant_Timestamp ON CMS.AuditLog(TenantId, [Timestamp] DESC) ON PS_AuditLog_Yearly([Timestamp]);
GO

/* ============================================================================
   14. MULTI-TENANCY MIGRATION, SCOPED INDEX UPGRADE & ROW-LEVEL SECURITY
   ============================================================================ */

-- 14.1 Ensure default starter Plan & TenantId = 1 exist before adding TenantId FKs
IF NOT EXISTS (SELECT 1 FROM CMS.Plans WHERE Code = N'STARTER' AND isDeleted = 0)
BEGIN
    INSERT INTO CMS.Plans (Code, Name, [Description], MonthlyPriceInr, AnnualPriceInr, MaxStudents, MaxStaff, MaxStorageMb, EnabledModulesJson, IsPublic, createdBy, logs)
    VALUES (N'STARTER', N'Starter Campus', N'Core Admissions, SIS, Attendance, Timetable & Fees', 9999.00, 99999.00, 1500, 150, 10240, N'["AUTH","MST","ADM","STU","FAC","TT","ATT","EXM","FEE","COM","POR","RPT"]', 1, N'anb', N'Baseline multi-tenant plan seed');
END
GO
IF NOT EXISTS (SELECT 1 FROM CMS.Tenants WHERE TenantId = 1)
BEGIN
    DECLARE @StarterPlanId INT = (SELECT TOP (1) PlanId FROM CMS.Plans WHERE Code = N'STARTER' AND isDeleted = 0 ORDER BY PlanId);
    SET IDENTITY_INSERT CMS.Tenants ON;
    INSERT INTO CMS.Tenants (TenantId, Slug, CollegeCode, Name, PlanId, [Status], SubscriptionStartsOn, SubscriptionEndsOn, createdBy, logs)
    VALUES (1, N'academixone', N'ACADEMIXONE', N'AcademixOne Institute of Technology', @StarterPlanId, 'Active', '2026-07-01', '2027-06-30', N'anb', N'Baseline Tenant 1 seed');
    SET IDENTITY_INSERT CMS.Tenants OFF;
END
GO

-- 14.2 Seed default TenantSequences for TenantId = 1
;WITH SeqSeed (SequenceName, Prefix) AS (
    SELECT 'ApplicationNo', N'APP-2026-' UNION ALL
    SELECT 'EnrolmentNo',   N'26ENR'     UNION ALL
    SELECT 'HallTicketNo',  N'HT-2026-'  UNION ALL
    SELECT 'ReceiptNo',     N'RCP-2627-'
)
INSERT INTO CMS.TenantSequences (TenantId, SequenceName, CurrentValue, Prefix, createdBy, logs)
SELECT 1, s.SequenceName, 0, s.Prefix, N'anb', N'Initial Tenant 1 sequence seed'
FROM SeqSeed s
WHERE NOT EXISTS (SELECT 1 FROM CMS.TenantSequences ts WHERE ts.TenantId = 1 AND ts.SequenceName = s.SequenceName);
GO

-- 14.3 Idempotently add TenantId + FK on any pre-existing tenant-owned tables
IF COL_LENGTH(N'CMS.Users', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Users ADD TenantId INT NOT NULL CONSTRAINT DF_Users_TenantId DEFAULT 1;
    ALTER TABLE CMS.Users ADD CONSTRAINT FK_Users_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Roles', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Roles ADD TenantId INT NOT NULL CONSTRAINT DF_Roles_TenantId DEFAULT 1;
    ALTER TABLE CMS.Roles ADD CONSTRAINT FK_Roles_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.UserRoles', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.UserRoles ADD TenantId INT NOT NULL CONSTRAINT DF_UserRoles_TenantId DEFAULT 1;
    ALTER TABLE CMS.UserRoles ADD CONSTRAINT FK_UserRoles_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.RolePermissions', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.RolePermissions ADD TenantId INT NOT NULL CONSTRAINT DF_RolePermissions_TenantId DEFAULT 1;
    ALTER TABLE CMS.RolePermissions ADD CONSTRAINT FK_RolePermissions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.RefreshTokens', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.RefreshTokens ADD TenantId INT NOT NULL CONSTRAINT DF_RefreshTokens_TenantId DEFAULT 1;
    ALTER TABLE CMS.RefreshTokens ADD CONSTRAINT FK_RefreshTokens_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.LoginAudit', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.LoginAudit ADD TenantId INT NOT NULL CONSTRAINT DF_LoginAudit_TenantId DEFAULT 1;
    ALTER TABLE CMS.LoginAudit ADD CONSTRAINT FK_LoginAudit_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.PasswordResetTokens', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.PasswordResetTokens ADD TenantId INT NOT NULL CONSTRAINT DF_PasswordResetTokens_TenantId DEFAULT 1;
    ALTER TABLE CMS.PasswordResetTokens ADD CONSTRAINT FK_PasswordResetTokens_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.UserOtps', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.UserOtps ADD TenantId INT NOT NULL CONSTRAINT DF_UserOtps_TenantId DEFAULT 1;
    ALTER TABLE CMS.UserOtps ADD CONSTRAINT FK_UserOtps_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.AcademicYears', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.AcademicYears ADD TenantId INT NOT NULL CONSTRAINT DF_AcademicYears_TenantId DEFAULT 1;
    ALTER TABLE CMS.AcademicYears ADD CONSTRAINT FK_AcademicYears_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.GradeSchemes', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.GradeSchemes ADD TenantId INT NOT NULL CONSTRAINT DF_GradeSchemes_TenantId DEFAULT 1;
    ALTER TABLE CMS.GradeSchemes ADD CONSTRAINT FK_GradeSchemes_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.GradeSchemeDetails', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.GradeSchemeDetails ADD TenantId INT NOT NULL CONSTRAINT DF_GradeSchemeDetails_TenantId DEFAULT 1;
    ALTER TABLE CMS.GradeSchemeDetails ADD CONSTRAINT FK_GradeSchemeDetails_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Semesters', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Semesters ADD TenantId INT NOT NULL CONSTRAINT DF_Semesters_TenantId DEFAULT 1;
    ALTER TABLE CMS.Semesters ADD CONSTRAINT FK_Semesters_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Departments', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Departments ADD TenantId INT NOT NULL CONSTRAINT DF_Departments_TenantId DEFAULT 1;
    ALTER TABLE CMS.Departments ADD CONSTRAINT FK_Departments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Programs', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Programs ADD TenantId INT NOT NULL CONSTRAINT DF_Programs_TenantId DEFAULT 1;
    ALTER TABLE CMS.Programs ADD CONSTRAINT FK_Programs_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Courses', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Courses ADD TenantId INT NOT NULL CONSTRAINT DF_Courses_TenantId DEFAULT 1;
    ALTER TABLE CMS.Courses ADD CONSTRAINT FK_Courses_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Sections', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Sections ADD TenantId INT NOT NULL CONSTRAINT DF_Sections_TenantId DEFAULT 1;
    ALTER TABLE CMS.Sections ADD CONSTRAINT FK_Sections_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Batches', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Batches ADD TenantId INT NOT NULL CONSTRAINT DF_Batches_TenantId DEFAULT 1;
    ALTER TABLE CMS.Batches ADD CONSTRAINT FK_Batches_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Holidays', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Holidays ADD TenantId INT NOT NULL CONSTRAINT DF_Holidays_TenantId DEFAULT 1;
    ALTER TABLE CMS.Holidays ADD CONSTRAINT FK_Holidays_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.InstitutionProfile', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.InstitutionProfile ADD TenantId INT NOT NULL CONSTRAINT DF_InstitutionProfile_TenantId DEFAULT 1;
    ALTER TABLE CMS.InstitutionProfile ADD CONSTRAINT FK_InstitutionProfile_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Employees', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Employees ADD TenantId INT NOT NULL CONSTRAINT DF_Employees_TenantId DEFAULT 1;
    ALTER TABLE CMS.Employees ADD CONSTRAINT FK_Employees_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Qualifications', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Qualifications ADD TenantId INT NOT NULL CONSTRAINT DF_Qualifications_TenantId DEFAULT 1;
    ALTER TABLE CMS.Qualifications ADD CONSTRAINT FK_Qualifications_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.SubjectAllocations', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.SubjectAllocations ADD TenantId INT NOT NULL CONSTRAINT DF_SubjectAllocations_TenantId DEFAULT 1;
    ALTER TABLE CMS.SubjectAllocations ADD CONSTRAINT FK_SubjectAllocations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.LeaveTypes', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.LeaveTypes ADD TenantId INT NOT NULL CONSTRAINT DF_LeaveTypes_TenantId DEFAULT 1;
    ALTER TABLE CMS.LeaveTypes ADD CONSTRAINT FK_LeaveTypes_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.LeaveApplications', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.LeaveApplications ADD TenantId INT NOT NULL CONSTRAINT DF_LeaveApplications_TenantId DEFAULT 1;
    ALTER TABLE CMS.LeaveApplications ADD CONSTRAINT FK_LeaveApplications_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.LeaveBalances', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.LeaveBalances ADD TenantId INT NOT NULL CONSTRAINT DF_LeaveBalances_TenantId DEFAULT 1;
    ALTER TABLE CMS.LeaveBalances ADD CONSTRAINT FK_LeaveBalances_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.FeedbackCycles', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.FeedbackCycles ADD TenantId INT NOT NULL CONSTRAINT DF_FeedbackCycles_TenantId DEFAULT 1;
    ALTER TABLE CMS.FeedbackCycles ADD CONSTRAINT FK_FeedbackCycles_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.FeedbackSubmissions', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.FeedbackSubmissions ADD TenantId INT NOT NULL CONSTRAINT DF_FeedbackSubmissions_TenantId DEFAULT 1;
    ALTER TABLE CMS.FeedbackSubmissions ADD CONSTRAINT FK_FeedbackSubmissions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.FeedbackResponses', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.FeedbackResponses ADD TenantId INT NOT NULL CONSTRAINT DF_FeedbackResponses_TenantId DEFAULT 1;
    ALTER TABLE CMS.FeedbackResponses ADD CONSTRAINT FK_FeedbackResponses_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Applications', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Applications ADD TenantId INT NOT NULL CONSTRAINT DF_Applications_TenantId DEFAULT 1;
    ALTER TABLE CMS.Applications ADD CONSTRAINT FK_Applications_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.ApplicationDocuments', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.ApplicationDocuments ADD TenantId INT NOT NULL CONSTRAINT DF_ApplicationDocuments_TenantId DEFAULT 1;
    ALTER TABLE CMS.ApplicationDocuments ADD CONSTRAINT FK_ApplicationDocuments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.ApplicationStatusHistory', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.ApplicationStatusHistory ADD TenantId INT NOT NULL CONSTRAINT DF_ApplicationStatusHistory_TenantId DEFAULT 1;
    ALTER TABLE CMS.ApplicationStatusHistory ADD CONSTRAINT FK_ApplicationStatusHistory_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Quotas', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Quotas ADD TenantId INT NOT NULL CONSTRAINT DF_Quotas_TenantId DEFAULT 1;
    ALTER TABLE CMS.Quotas ADD CONSTRAINT FK_Quotas_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.MeritLists', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.MeritLists ADD TenantId INT NOT NULL CONSTRAINT DF_MeritLists_TenantId DEFAULT 1;
    ALTER TABLE CMS.MeritLists ADD CONSTRAINT FK_MeritLists_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.MeritListItems', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.MeritListItems ADD TenantId INT NOT NULL CONSTRAINT DF_MeritListItems_TenantId DEFAULT 1;
    ALTER TABLE CMS.MeritListItems ADD CONSTRAINT FK_MeritListItems_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Students', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Students ADD TenantId INT NOT NULL CONSTRAINT DF_Students_TenantId DEFAULT 1;
    ALTER TABLE CMS.Students ADD CONSTRAINT FK_Students_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Guardians', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Guardians ADD TenantId INT NOT NULL CONSTRAINT DF_Guardians_TenantId DEFAULT 1;
    ALTER TABLE CMS.Guardians ADD CONSTRAINT FK_Guardians_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.StudentGuardians', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.StudentGuardians ADD TenantId INT NOT NULL CONSTRAINT DF_StudentGuardians_TenantId DEFAULT 1;
    ALTER TABLE CMS.StudentGuardians ADD CONSTRAINT FK_StudentGuardians_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.StudentDocuments', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.StudentDocuments ADD TenantId INT NOT NULL CONSTRAINT DF_StudentDocuments_TenantId DEFAULT 1;
    ALTER TABLE CMS.StudentDocuments ADD CONSTRAINT FK_StudentDocuments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.StudentAcademicHistory', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.StudentAcademicHistory ADD TenantId INT NOT NULL CONSTRAINT DF_StudentAcademicHistory_TenantId DEFAULT 1;
    ALTER TABLE CMS.StudentAcademicHistory ADD CONSTRAINT FK_StudentAcademicHistory_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.StudentEnrollments', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.StudentEnrollments ADD TenantId INT NOT NULL CONSTRAINT DF_StudentEnrollments_TenantId DEFAULT 1;
    ALTER TABLE CMS.StudentEnrollments ADD CONSTRAINT FK_StudentEnrollments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Promotions', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Promotions ADD TenantId INT NOT NULL CONSTRAINT DF_Promotions_TenantId DEFAULT 1;
    ALTER TABLE CMS.Promotions ADD CONSTRAINT FK_Promotions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.ProfileUpdateRequests', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.ProfileUpdateRequests ADD TenantId INT NOT NULL CONSTRAINT DF_ProfileUpdateRequests_TenantId DEFAULT 1;
    ALTER TABLE CMS.ProfileUpdateRequests ADD CONSTRAINT FK_ProfileUpdateRequests_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Periods', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Periods ADD TenantId INT NOT NULL CONSTRAINT DF_Periods_TenantId DEFAULT 1;
    ALTER TABLE CMS.Periods ADD CONSTRAINT FK_Periods_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Rooms', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Rooms ADD TenantId INT NOT NULL CONSTRAINT DF_Rooms_TenantId DEFAULT 1;
    ALTER TABLE CMS.Rooms ADD CONSTRAINT FK_Rooms_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.TimetableEntries', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.TimetableEntries ADD TenantId INT NOT NULL CONSTRAINT DF_TimetableEntries_TenantId DEFAULT 1;
    ALTER TABLE CMS.TimetableEntries ADD CONSTRAINT FK_TimetableEntries_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Substitutions', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Substitutions ADD TenantId INT NOT NULL CONSTRAINT DF_Substitutions_TenantId DEFAULT 1;
    ALTER TABLE CMS.Substitutions ADD CONSTRAINT FK_Substitutions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.AttendanceSessions', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.AttendanceSessions ADD TenantId INT NOT NULL CONSTRAINT DF_AttendanceSessions_TenantId DEFAULT 1;
    ALTER TABLE CMS.AttendanceSessions ADD CONSTRAINT FK_AttendanceSessions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.AttendanceDetails', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.AttendanceDetails ADD TenantId INT NOT NULL CONSTRAINT DF_AttendanceDetails_TenantId DEFAULT 1;
    ALTER TABLE CMS.AttendanceDetails ADD CONSTRAINT FK_AttendanceDetails_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.AttendanceEditRequests', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.AttendanceEditRequests ADD TenantId INT NOT NULL CONSTRAINT DF_AttendanceEditRequests_TenantId DEFAULT 1;
    ALTER TABLE CMS.AttendanceEditRequests ADD CONSTRAINT FK_AttendanceEditRequests_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.AttendanceAlerts', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.AttendanceAlerts ADD TenantId INT NOT NULL CONSTRAINT DF_AttendanceAlerts_TenantId DEFAULT 1;
    ALTER TABLE CMS.AttendanceAlerts ADD CONSTRAINT FK_AttendanceAlerts_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.AttendanceCondonations', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.AttendanceCondonations ADD TenantId INT NOT NULL CONSTRAINT DF_AttendanceCondonations_TenantId DEFAULT 1;
    ALTER TABLE CMS.AttendanceCondonations ADD CONSTRAINT FK_AttendanceCondonations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.BiometricSyncLogs', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.BiometricSyncLogs ADD TenantId INT NOT NULL CONSTRAINT DF_BiometricSyncLogs_TenantId DEFAULT 1;
    ALTER TABLE CMS.BiometricSyncLogs ADD CONSTRAINT FK_BiometricSyncLogs_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.EmployeeAttendance', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.EmployeeAttendance ADD TenantId INT NOT NULL CONSTRAINT DF_EmployeeAttendance_TenantId DEFAULT 1;
    ALTER TABLE CMS.EmployeeAttendance ADD CONSTRAINT FK_EmployeeAttendance_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.BiometricRawPunches', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.BiometricRawPunches ADD TenantId INT NOT NULL CONSTRAINT DF_BiometricRawPunches_TenantId DEFAULT 1;
    ALTER TABLE CMS.BiometricRawPunches ADD CONSTRAINT FK_BiometricRawPunches_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.ExamTypes', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.ExamTypes ADD TenantId INT NOT NULL CONSTRAINT DF_ExamTypes_TenantId DEFAULT 1;
    ALTER TABLE CMS.ExamTypes ADD CONSTRAINT FK_ExamTypes_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Exams', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Exams ADD TenantId INT NOT NULL CONSTRAINT DF_Exams_TenantId DEFAULT 1;
    ALTER TABLE CMS.Exams ADD CONSTRAINT FK_Exams_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.ExamSchedules', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.ExamSchedules ADD TenantId INT NOT NULL CONSTRAINT DF_ExamSchedules_TenantId DEFAULT 1;
    ALTER TABLE CMS.ExamSchedules ADD CONSTRAINT FK_ExamSchedules_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.HallTickets', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.HallTickets ADD TenantId INT NOT NULL CONSTRAINT DF_HallTickets_TenantId DEFAULT 1;
    ALTER TABLE CMS.HallTickets ADD CONSTRAINT FK_HallTickets_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Marks', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Marks ADD TenantId INT NOT NULL CONSTRAINT DF_Marks_TenantId DEFAULT 1;
    ALTER TABLE CMS.Marks ADD CONSTRAINT FK_Marks_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Results', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Results ADD TenantId INT NOT NULL CONSTRAINT DF_Results_TenantId DEFAULT 1;
    ALTER TABLE CMS.Results ADD CONSTRAINT FK_Results_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.ResultDetails', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.ResultDetails ADD TenantId INT NOT NULL CONSTRAINT DF_ResultDetails_TenantId DEFAULT 1;
    ALTER TABLE CMS.ResultDetails ADD CONSTRAINT FK_ResultDetails_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Revaluations', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Revaluations ADD TenantId INT NOT NULL CONSTRAINT DF_Revaluations_TenantId DEFAULT 1;
    ALTER TABLE CMS.Revaluations ADD CONSTRAINT FK_Revaluations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Notices', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Notices ADD TenantId INT NOT NULL CONSTRAINT DF_Notices_TenantId DEFAULT 1;
    ALTER TABLE CMS.Notices ADD CONSTRAINT FK_Notices_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.NoticeTargets', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.NoticeTargets ADD TenantId INT NOT NULL CONSTRAINT DF_NoticeTargets_TenantId DEFAULT 1;
    ALTER TABLE CMS.NoticeTargets ADD CONSTRAINT FK_NoticeTargets_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Notifications', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Notifications ADD TenantId INT NOT NULL CONSTRAINT DF_Notifications_TenantId DEFAULT 1;
    ALTER TABLE CMS.Notifications ADD CONSTRAINT FK_Notifications_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.MessageTemplates', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.MessageTemplates ADD TenantId INT NOT NULL CONSTRAINT DF_MessageTemplates_TenantId DEFAULT 1;
    ALTER TABLE CMS.MessageTemplates ADD CONSTRAINT FK_MessageTemplates_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Events', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Events ADD TenantId INT NOT NULL CONSTRAINT DF_Events_TenantId DEFAULT 1;
    ALTER TABLE CMS.Events ADD CONSTRAINT FK_Events_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Grievances', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Grievances ADD TenantId INT NOT NULL CONSTRAINT DF_Grievances_TenantId DEFAULT 1;
    ALTER TABLE CMS.Grievances ADD CONSTRAINT FK_Grievances_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.GrievanceComments', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.GrievanceComments ADD TenantId INT NOT NULL CONSTRAINT DF_GrievanceComments_TenantId DEFAULT 1;
    ALTER TABLE CMS.GrievanceComments ADD CONSTRAINT FK_GrievanceComments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.FeeHeads', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.FeeHeads ADD TenantId INT NOT NULL CONSTRAINT DF_FeeHeads_TenantId DEFAULT 1;
    ALTER TABLE CMS.FeeHeads ADD CONSTRAINT FK_FeeHeads_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.FeeStructures', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.FeeStructures ADD TenantId INT NOT NULL CONSTRAINT DF_FeeStructures_TenantId DEFAULT 1;
    ALTER TABLE CMS.FeeStructures ADD CONSTRAINT FK_FeeStructures_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.FeeStructureDetails', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.FeeStructureDetails ADD TenantId INT NOT NULL CONSTRAINT DF_FeeStructureDetails_TenantId DEFAULT 1;
    ALTER TABLE CMS.FeeStructureDetails ADD CONSTRAINT FK_FeeStructureDetails_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.StudentFeeDemands', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.StudentFeeDemands ADD TenantId INT NOT NULL CONSTRAINT DF_StudentFeeDemands_TenantId DEFAULT 1;
    ALTER TABLE CMS.StudentFeeDemands ADD CONSTRAINT FK_StudentFeeDemands_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Payments', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Payments ADD TenantId INT NOT NULL CONSTRAINT DF_Payments_TenantId DEFAULT 1;
    ALTER TABLE CMS.Payments ADD CONSTRAINT FK_Payments_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.PaymentDetails', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.PaymentDetails ADD TenantId INT NOT NULL CONSTRAINT DF_PaymentDetails_TenantId DEFAULT 1;
    ALTER TABLE CMS.PaymentDetails ADD CONSTRAINT FK_PaymentDetails_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Concessions', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Concessions ADD TenantId INT NOT NULL CONSTRAINT DF_Concessions_TenantId DEFAULT 1;
    ALTER TABLE CMS.Concessions ADD CONSTRAINT FK_Concessions_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Refunds', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Refunds ADD TenantId INT NOT NULL CONSTRAINT DF_Refunds_TenantId DEFAULT 1;
    ALTER TABLE CMS.Refunds ADD CONSTRAINT FK_Refunds_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.PaymentWebhookEvents', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.PaymentWebhookEvents ADD TenantId INT NOT NULL CONSTRAINT DF_PaymentWebhookEvents_TenantId DEFAULT 1;
    ALTER TABLE CMS.PaymentWebhookEvents ADD CONSTRAINT FK_PaymentWebhookEvents_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.LateFeeRules', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.LateFeeRules ADD TenantId INT NOT NULL CONSTRAINT DF_LateFeeRules_TenantId DEFAULT 1;
    ALTER TABLE CMS.LateFeeRules ADD CONSTRAINT FK_LateFeeRules_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.FeeReminders', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.FeeReminders ADD TenantId INT NOT NULL CONSTRAINT DF_FeeReminders_TenantId DEFAULT 1;
    ALTER TABLE CMS.FeeReminders ADD CONSTRAINT FK_FeeReminders_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.AccountingExports', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.AccountingExports ADD TenantId INT NOT NULL CONSTRAINT DF_AccountingExports_TenantId DEFAULT 1;
    ALTER TABLE CMS.AccountingExports ADD CONSTRAINT FK_AccountingExports_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.IdempotencyKeys', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.IdempotencyKeys ADD TenantId INT NOT NULL CONSTRAINT DF_IdempotencyKeys_TenantId DEFAULT 1;
    ALTER TABLE CMS.IdempotencyKeys ADD CONSTRAINT FK_IdempotencyKeys_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Books', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Books ADD TenantId INT NOT NULL CONSTRAINT DF_Books_TenantId DEFAULT 1;
    ALTER TABLE CMS.Books ADD CONSTRAINT FK_Books_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.BookCopies', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.BookCopies ADD TenantId INT NOT NULL CONSTRAINT DF_BookCopies_TenantId DEFAULT 1;
    ALTER TABLE CMS.BookCopies ADD CONSTRAINT FK_BookCopies_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Members', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Members ADD TenantId INT NOT NULL CONSTRAINT DF_Members_TenantId DEFAULT 1;
    ALTER TABLE CMS.Members ADD CONSTRAINT FK_Members_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Issues', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Issues ADD TenantId INT NOT NULL CONSTRAINT DF_Issues_TenantId DEFAULT 1;
    ALTER TABLE CMS.Issues ADD CONSTRAINT FK_Issues_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Reservations', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Reservations ADD TenantId INT NOT NULL CONSTRAINT DF_Reservations_TenantId DEFAULT 1;
    ALTER TABLE CMS.Reservations ADD CONSTRAINT FK_Reservations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Fines', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Fines ADD TenantId INT NOT NULL CONSTRAINT DF_Fines_TenantId DEFAULT 1;
    ALTER TABLE CMS.Fines ADD CONSTRAINT FK_Fines_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Hostels', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Hostels ADD TenantId INT NOT NULL CONSTRAINT DF_Hostels_TenantId DEFAULT 1;
    ALTER TABLE CMS.Hostels ADD CONSTRAINT FK_Hostels_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.HostelRooms', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.HostelRooms ADD TenantId INT NOT NULL CONSTRAINT DF_HostelRooms_TenantId DEFAULT 1;
    ALTER TABLE CMS.HostelRooms ADD CONSTRAINT FK_HostelRooms_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.HostelAllocations', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.HostelAllocations ADD TenantId INT NOT NULL CONSTRAINT DF_HostelAllocations_TenantId DEFAULT 1;
    ALTER TABLE CMS.HostelAllocations ADD CONSTRAINT FK_HostelAllocations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Routes', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Routes ADD TenantId INT NOT NULL CONSTRAINT DF_Routes_TenantId DEFAULT 1;
    ALTER TABLE CMS.Routes ADD CONSTRAINT FK_Routes_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Stops', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Stops ADD TenantId INT NOT NULL CONSTRAINT DF_Stops_TenantId DEFAULT 1;
    ALTER TABLE CMS.Stops ADD CONSTRAINT FK_Stops_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.Vehicles', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.Vehicles ADD TenantId INT NOT NULL CONSTRAINT DF_Vehicles_TenantId DEFAULT 1;
    ALTER TABLE CMS.Vehicles ADD CONSTRAINT FK_Vehicles_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.TransportAllocations', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.TransportAllocations ADD TenantId INT NOT NULL CONSTRAINT DF_TransportAllocations_TenantId DEFAULT 1;
    ALTER TABLE CMS.TransportAllocations ADD CONSTRAINT FK_TransportAllocations_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO
IF COL_LENGTH(N'CMS.AuditLog', N'TenantId') IS NULL
BEGIN
    ALTER TABLE CMS.AuditLog ADD TenantId INT NOT NULL CONSTRAINT DF_AuditLog_TenantId DEFAULT 1;
    ALTER TABLE CMS.AuditLog ADD CONSTRAINT FK_AuditLog_Tenants_TenantId FOREIGN KEY (TenantId) REFERENCES CMS.Tenants(TenantId);
END
GO

-- 14.4 Upgrade any pre-existing global UX_* indexes to include TenantId as leading key
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Users_UserName' AND i.object_id = OBJECT_ID(N'CMS.Users')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Users_UserName ON CMS.Users;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Users_UserName ON CMS.Users(TenantId, UserName) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Users_Email' AND i.object_id = OBJECT_ID(N'CMS.Users')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Users_Email ON CMS.Users;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Users_Email ON CMS.Users(TenantId, Email) WHERE Email IS NOT NULL AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Roles_RoleCode' AND i.object_id = OBJECT_ID(N'CMS.Roles')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Roles_RoleCode ON CMS.Roles;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Roles_RoleCode ON CMS.Roles(TenantId, RoleCode) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Roles_RoleName' AND i.object_id = OBJECT_ID(N'CMS.Roles')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Roles_RoleName ON CMS.Roles;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Roles_RoleName ON CMS.Roles(TenantId, RoleName) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_RefreshTokens_TokenHash' AND i.object_id = OBJECT_ID(N'CMS.RefreshTokens')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_RefreshTokens_TokenHash ON CMS.RefreshTokens;
    CREATE UNIQUE NONCLUSTERED INDEX UX_RefreshTokens_TokenHash ON CMS.RefreshTokens(TenantId, TokenHash);
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_PasswordResetTokens_Hash' AND i.object_id = OBJECT_ID(N'CMS.PasswordResetTokens')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_PasswordResetTokens_Hash ON CMS.PasswordResetTokens;
    CREATE UNIQUE NONCLUSTERED INDEX UX_PasswordResetTokens_Hash ON CMS.PasswordResetTokens(TenantId, TokenHash) WHERE UsedOn IS NULL AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_UserOtps_ChallengeTokenHash' AND i.object_id = OBJECT_ID(N'CMS.UserOtps')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_UserOtps_ChallengeTokenHash ON CMS.UserOtps;
    CREATE UNIQUE NONCLUSTERED INDEX UX_UserOtps_ChallengeTokenHash ON CMS.UserOtps(TenantId, ChallengeTokenHash) WHERE VerifiedOn IS NULL AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_AcademicYears_Name' AND i.object_id = OBJECT_ID(N'CMS.AcademicYears')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_AcademicYears_Name ON CMS.AcademicYears;
    CREATE UNIQUE NONCLUSTERED INDEX UX_AcademicYears_Name ON CMS.AcademicYears(TenantId, Name) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_AcademicYears_SingleActive' AND i.object_id = OBJECT_ID(N'CMS.AcademicYears')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_AcademicYears_SingleActive ON CMS.AcademicYears;
    CREATE UNIQUE NONCLUSTERED INDEX UX_AcademicYears_SingleActive ON CMS.AcademicYears(TenantId, IsActive) WHERE IsActive = 1 AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_GradeSchemes_Code' AND i.object_id = OBJECT_ID(N'CMS.GradeSchemes')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_GradeSchemes_Code ON CMS.GradeSchemes;
    CREATE UNIQUE NONCLUSTERED INDEX UX_GradeSchemes_Code ON CMS.GradeSchemes(TenantId, Code) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Semesters_Year_No' AND i.object_id = OBJECT_ID(N'CMS.Semesters')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Semesters_Year_No ON CMS.Semesters;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Semesters_Year_No ON CMS.Semesters(TenantId, AcademicYearId, SemesterNo) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Departments_Code' AND i.object_id = OBJECT_ID(N'CMS.Departments')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Departments_Code ON CMS.Departments;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Departments_Code ON CMS.Departments(TenantId, Code) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Programs_Code' AND i.object_id = OBJECT_ID(N'CMS.Programs')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Programs_Code ON CMS.Programs;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Programs_Code ON CMS.Programs(TenantId, Code) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Courses_Code' AND i.object_id = OBJECT_ID(N'CMS.Courses')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Courses_Code ON CMS.Courses;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Courses_Code ON CMS.Courses(TenantId, Code) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Sections_Composite' AND i.object_id = OBJECT_ID(N'CMS.Sections')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Sections_Composite ON CMS.Sections;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Sections_Composite ON CMS.Sections(TenantId, ProgramId, AcademicYearId, SemesterNo, Name) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Batches_Composite' AND i.object_id = OBJECT_ID(N'CMS.Batches')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Batches_Composite ON CMS.Batches;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Batches_Composite ON CMS.Batches(TenantId, ProgramId, AdmissionYear, Name) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Holidays_Year_Date' AND i.object_id = OBJECT_ID(N'CMS.Holidays')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Holidays_Year_Date ON CMS.Holidays;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Holidays_Year_Date ON CMS.Holidays(TenantId, AcademicYearId, HolidayDate) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_InstitutionProfile_TenantId' AND i.object_id = OBJECT_ID(N'CMS.InstitutionProfile')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_InstitutionProfile_TenantId ON CMS.InstitutionProfile;
    CREATE UNIQUE NONCLUSTERED INDEX UX_InstitutionProfile_TenantId ON CMS.InstitutionProfile(TenantId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Employees_Code' AND i.object_id = OBJECT_ID(N'CMS.Employees')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Employees_Code ON CMS.Employees;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Employees_Code ON CMS.Employees(TenantId, EmployeeCode) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_SubjectAllocations' AND i.object_id = OBJECT_ID(N'CMS.SubjectAllocations')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_SubjectAllocations ON CMS.SubjectAllocations;
    CREATE UNIQUE NONCLUSTERED INDEX UX_SubjectAllocations ON CMS.SubjectAllocations(TenantId, CourseId, SectionId, AcademicYearId, EmployeeId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_LeaveTypes_Code' AND i.object_id = OBJECT_ID(N'CMS.LeaveTypes')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_LeaveTypes_Code ON CMS.LeaveTypes;
    CREATE UNIQUE NONCLUSTERED INDEX UX_LeaveTypes_Code ON CMS.LeaveTypes(TenantId, Code) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_LeaveBalances' AND i.object_id = OBJECT_ID(N'CMS.LeaveBalances')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_LeaveBalances ON CMS.LeaveBalances;
    CREATE UNIQUE NONCLUSTERED INDEX UX_LeaveBalances ON CMS.LeaveBalances(TenantId, EmployeeId, LeaveTypeId, AcademicYearId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_FeedbackSubmissions_Unique' AND i.object_id = OBJECT_ID(N'CMS.FeedbackSubmissions')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_FeedbackSubmissions_Unique ON CMS.FeedbackSubmissions;
    CREATE UNIQUE NONCLUSTERED INDEX UX_FeedbackSubmissions_Unique ON CMS.FeedbackSubmissions(TenantId, CycleId, StudentId, CourseId, EmployeeId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Applications_No' AND i.object_id = OBJECT_ID(N'CMS.Applications')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Applications_No ON CMS.Applications;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Applications_No ON CMS.Applications(TenantId, ApplicationNo) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Applications_ConvertedStudentId' AND i.object_id = OBJECT_ID(N'CMS.Applications')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Applications_ConvertedStudentId ON CMS.Applications;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Applications_ConvertedStudentId ON CMS.Applications(TenantId, ConvertedStudentId) WHERE ConvertedStudentId IS NOT NULL AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Quotas_Prog_Year_Cat' AND i.object_id = OBJECT_ID(N'CMS.Quotas')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Quotas_Prog_Year_Cat ON CMS.Quotas;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Quotas_Prog_Year_Cat ON CMS.Quotas(TenantId, ProgramId, AcademicYearId, Category) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_MeritListItems_List_App' AND i.object_id = OBJECT_ID(N'CMS.MeritListItems')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_MeritListItems_List_App ON CMS.MeritListItems;
    CREATE UNIQUE NONCLUSTERED INDEX UX_MeritListItems_List_App ON CMS.MeritListItems(TenantId, MeritListId, ApplicationId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Students_EnrolmentNo' AND i.object_id = OBJECT_ID(N'CMS.Students')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Students_EnrolmentNo ON CMS.Students;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Students_EnrolmentNo ON CMS.Students(TenantId, EnrolmentNo) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Guardians_UserId' AND i.object_id = OBJECT_ID(N'CMS.Guardians')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Guardians_UserId ON CMS.Guardians;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Guardians_UserId ON CMS.Guardians(TenantId, UserId) WHERE UserId IS NOT NULL AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_StudentEnrollments_Term' AND i.object_id = OBJECT_ID(N'CMS.StudentEnrollments')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_StudentEnrollments_Term ON CMS.StudentEnrollments;
    CREATE UNIQUE NONCLUSTERED INDEX UX_StudentEnrollments_Term ON CMS.StudentEnrollments(TenantId, StudentId, AcademicYearId, SemesterNo) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Periods_PeriodNo' AND i.object_id = OBJECT_ID(N'CMS.Periods')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Periods_PeriodNo ON CMS.Periods;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Periods_PeriodNo ON CMS.Periods(TenantId, PeriodNo) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Rooms_Code' AND i.object_id = OBJECT_ID(N'CMS.Rooms')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Rooms_Code ON CMS.Rooms;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Rooms_Code ON CMS.Rooms(TenantId, Code) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_TT_Section' AND i.object_id = OBJECT_ID(N'CMS.TimetableEntries')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_TT_Section ON CMS.TimetableEntries;
    CREATE UNIQUE NONCLUSTERED INDEX UX_TT_Section ON CMS.TimetableEntries(TenantId, AcademicYearId, SectionId, [DayOfWeek], PeriodId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_TT_Faculty' AND i.object_id = OBJECT_ID(N'CMS.TimetableEntries')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_TT_Faculty ON CMS.TimetableEntries;
    CREATE UNIQUE NONCLUSTERED INDEX UX_TT_Faculty ON CMS.TimetableEntries(TenantId, AcademicYearId, EmployeeId, [DayOfWeek], PeriodId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_TT_Room' AND i.object_id = OBJECT_ID(N'CMS.TimetableEntries')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_TT_Room ON CMS.TimetableEntries;
    CREATE UNIQUE NONCLUSTERED INDEX UX_TT_Room ON CMS.TimetableEntries(TenantId, AcademicYearId, RoomId, [DayOfWeek], PeriodId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Substitutions_Entry_Date' AND i.object_id = OBJECT_ID(N'CMS.Substitutions')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Substitutions_Entry_Date ON CMS.Substitutions;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Substitutions_Entry_Date ON CMS.Substitutions(TenantId, EntryId, SubstitutionDate) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_AttendanceSessions_Unique' AND i.object_id = OBJECT_ID(N'CMS.AttendanceSessions')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_AttendanceSessions_Unique ON CMS.AttendanceSessions;
    CREATE UNIQUE NONCLUSTERED INDEX UX_AttendanceSessions_Unique ON CMS.AttendanceSessions(TenantId, SectionId, CourseId, PeriodId, SessionDate) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_AttendanceCondonations_Course' AND i.object_id = OBJECT_ID(N'CMS.AttendanceCondonations')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_AttendanceCondonations_Course ON CMS.AttendanceCondonations;
    CREATE UNIQUE NONCLUSTERED INDEX UX_AttendanceCondonations_Course ON CMS.AttendanceCondonations(TenantId, StudentId, AcademicYearId, SemesterNo, CourseId) WHERE CourseId IS NOT NULL AND Status = 'Approved' AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_AttendanceCondonations_Overall' AND i.object_id = OBJECT_ID(N'CMS.AttendanceCondonations')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_AttendanceCondonations_Overall ON CMS.AttendanceCondonations;
    CREATE UNIQUE NONCLUSTERED INDEX UX_AttendanceCondonations_Overall ON CMS.AttendanceCondonations(TenantId, StudentId, AcademicYearId, SemesterNo) WHERE CourseId IS NULL AND Status = 'Approved' AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_EmployeeAttendance_Emp_Date' AND i.object_id = OBJECT_ID(N'CMS.EmployeeAttendance')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_EmployeeAttendance_Emp_Date ON CMS.EmployeeAttendance;
    CREATE UNIQUE NONCLUSTERED INDEX UX_EmployeeAttendance_Emp_Date ON CMS.EmployeeAttendance(TenantId, EmployeeId, AttendanceDate) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_BiometricRawPunches_Device_Emp_Time' AND i.object_id = OBJECT_ID(N'CMS.BiometricRawPunches')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_BiometricRawPunches_Device_Emp_Time ON CMS.BiometricRawPunches;
    CREATE UNIQUE NONCLUSTERED INDEX UX_BiometricRawPunches_Device_Emp_Time ON CMS.BiometricRawPunches(TenantId, DeviceId, DeviceEmployeeCode, PunchTime);
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_ExamSchedules' AND i.object_id = OBJECT_ID(N'CMS.ExamSchedules')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_ExamSchedules ON CMS.ExamSchedules;
    CREATE UNIQUE NONCLUSTERED INDEX UX_ExamSchedules ON CMS.ExamSchedules(TenantId, ExamId, CourseId, ExamTypeId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_HallTickets_No' AND i.object_id = OBJECT_ID(N'CMS.HallTickets')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_HallTickets_No ON CMS.HallTickets;
    CREATE UNIQUE NONCLUSTERED INDEX UX_HallTickets_No ON CMS.HallTickets(TenantId, HallTicketNo) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_HallTickets_Exam_Student' AND i.object_id = OBJECT_ID(N'CMS.HallTickets')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_HallTickets_Exam_Student ON CMS.HallTickets;
    CREATE UNIQUE NONCLUSTERED INDEX UX_HallTickets_Exam_Student ON CMS.HallTickets(TenantId, ExamId, StudentId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Marks_Composite' AND i.object_id = OBJECT_ID(N'CMS.Marks')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Marks_Composite ON CMS.Marks;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Marks_Composite ON CMS.Marks(TenantId, ExamId, CourseId, ExamTypeId, StudentId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Results_Exam_Student' AND i.object_id = OBJECT_ID(N'CMS.Results')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Results_Exam_Student ON CMS.Results;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Results_Exam_Student ON CMS.Results(TenantId, ExamId, StudentId) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Notifications_DedupeKey' AND i.object_id = OBJECT_ID(N'CMS.Notifications')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Notifications_DedupeKey ON CMS.Notifications;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Notifications_DedupeKey ON CMS.Notifications(TenantId, DedupeKey) WHERE DedupeKey IS NOT NULL;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_MessageTemplates_Code_Channel' AND i.object_id = OBJECT_ID(N'CMS.MessageTemplates')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_MessageTemplates_Code_Channel ON CMS.MessageTemplates;
    CREATE UNIQUE NONCLUSTERED INDEX UX_MessageTemplates_Code_Channel ON CMS.MessageTemplates(TenantId, Code, Channel) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Grievances_TicketNo' AND i.object_id = OBJECT_ID(N'CMS.Grievances')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Grievances_TicketNo ON CMS.Grievances;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Grievances_TicketNo ON CMS.Grievances(TenantId, TicketNo) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_FeeHeads_Code' AND i.object_id = OBJECT_ID(N'CMS.FeeHeads')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_FeeHeads_Code ON CMS.FeeHeads;
    CREATE UNIQUE NONCLUSTERED INDEX UX_FeeHeads_Code ON CMS.FeeHeads(TenantId, Code) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_StudentFeeDemands_Structure' AND i.object_id = OBJECT_ID(N'CMS.StudentFeeDemands')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_StudentFeeDemands_Structure ON CMS.StudentFeeDemands;
    CREATE UNIQUE NONCLUSTERED INDEX UX_StudentFeeDemands_Structure ON CMS.StudentFeeDemands(TenantId, StudentId, FeeHeadId, AcademicYearId, Term) WHERE FeeStructureDetailId IS NOT NULL AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_StudentFeeDemands_Source' AND i.object_id = OBJECT_ID(N'CMS.StudentFeeDemands')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_StudentFeeDemands_Source ON CMS.StudentFeeDemands;
    CREATE UNIQUE NONCLUSTERED INDEX UX_StudentFeeDemands_Source ON CMS.StudentFeeDemands(TenantId, SourceType, SourceEntityId) WHERE SourceEntityId IS NOT NULL AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Payments_ReceiptNo' AND i.object_id = OBJECT_ID(N'CMS.Payments')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Payments_ReceiptNo ON CMS.Payments;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Payments_ReceiptNo ON CMS.Payments(TenantId, ReceiptNo) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Payments_GatewayTxnId' AND i.object_id = OBJECT_ID(N'CMS.Payments')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Payments_GatewayTxnId ON CMS.Payments;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Payments_GatewayTxnId ON CMS.Payments(TenantId, GatewayTxnId) WHERE GatewayTxnId IS NOT NULL AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Payments_IdempotencyKey' AND i.object_id = OBJECT_ID(N'CMS.Payments')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Payments_IdempotencyKey ON CMS.Payments;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Payments_IdempotencyKey ON CMS.Payments(TenantId, IdempotencyKey) WHERE IdempotencyKey IS NOT NULL AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_PaymentWebhookEvents_Provider_Key' AND i.object_id = OBJECT_ID(N'CMS.PaymentWebhookEvents')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_PaymentWebhookEvents_Provider_Key ON CMS.PaymentWebhookEvents;
    CREATE UNIQUE NONCLUSTERED INDEX UX_PaymentWebhookEvents_Provider_Key ON CMS.PaymentWebhookEvents(TenantId, Provider, EventKey);
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_FeeReminders_Dedupe' AND i.object_id = OBJECT_ID(N'CMS.FeeReminders')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_FeeReminders_Dedupe ON CMS.FeeReminders;
    CREATE UNIQUE NONCLUSTERED INDEX UX_FeeReminders_Dedupe ON CMS.FeeReminders(TenantId, DemandId, ReminderType, Channel) WHERE ReminderType <> 'Manual';
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_AccountingExports_Batch' AND i.object_id = OBJECT_ID(N'CMS.AccountingExports')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_AccountingExports_Batch ON CMS.AccountingExports;
    CREATE UNIQUE NONCLUSTERED INDEX UX_AccountingExports_Batch ON CMS.AccountingExports(TenantId, ExportType, FromDate, ToDate) WHERE IsReExport = 0 AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_IdempotencyKeys_Key_Scope' AND i.object_id = OBJECT_ID(N'CMS.IdempotencyKeys')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_IdempotencyKeys_Key_Scope ON CMS.IdempotencyKeys;
    CREATE UNIQUE NONCLUSTERED INDEX UX_IdempotencyKeys_Key_Scope ON CMS.IdempotencyKeys(TenantId, IdempotencyKey, Scope);
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_BookCopies_Barcode' AND i.object_id = OBJECT_ID(N'CMS.BookCopies')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_BookCopies_Barcode ON CMS.BookCopies;
    CREATE UNIQUE NONCLUSTERED INDEX UX_BookCopies_Barcode ON CMS.BookCopies(TenantId, Barcode) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Hostels_Name' AND i.object_id = OBJECT_ID(N'CMS.Hostels')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Hostels_Name ON CMS.Hostels;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Hostels_Name ON CMS.Hostels(TenantId, Name) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_HostelRooms_Composite' AND i.object_id = OBJECT_ID(N'CMS.HostelRooms')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_HostelRooms_Composite ON CMS.HostelRooms;
    CREATE UNIQUE NONCLUSTERED INDEX UX_HostelRooms_Composite ON CMS.HostelRooms(TenantId, HostelId, Block, RoomNo) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_HostelAllocations_ActiveStudent' AND i.object_id = OBJECT_ID(N'CMS.HostelAllocations')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_HostelAllocations_ActiveStudent ON CMS.HostelAllocations;
    CREATE UNIQUE NONCLUSTERED INDEX UX_HostelAllocations_ActiveStudent ON CMS.HostelAllocations(TenantId, StudentId) WHERE ToDate IS NULL AND isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Routes_Name' AND i.object_id = OBJECT_ID(N'CMS.Routes')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Routes_Name ON CMS.Routes;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Routes_Name ON CMS.Routes(TenantId, Name) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_Vehicles_RegNo' AND i.object_id = OBJECT_ID(N'CMS.Vehicles')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_Vehicles_RegNo ON CMS.Vehicles;
    CREATE UNIQUE NONCLUSTERED INDEX UX_Vehicles_RegNo ON CMS.Vehicles(TenantId, RegNo) WHERE isDeleted = 0;
END
GO
IF EXISTS (SELECT 1 FROM sys.indexes i WHERE i.name = N'UX_TransportAllocations_ActiveStudent' AND i.object_id = OBJECT_ID(N'CMS.TransportAllocations')
    AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal = 1 AND c.name = N'TenantId'))
BEGIN
    DROP INDEX UX_TransportAllocations_ActiveStudent ON CMS.TransportAllocations;
    CREATE UNIQUE NONCLUSTERED INDEX UX_TransportAllocations_ActiveStudent ON CMS.TransportAllocations(TenantId, StudentId) WHERE ToDate IS NULL AND isDeleted = 0;
END
GO

-- 14.5 SQL Server Row-Level Security (RLS) predicate & policy
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_InstitutionProfile_TenantId' AND object_id = OBJECT_ID(N'CMS.InstitutionProfile'))
    CREATE UNIQUE NONCLUSTERED INDEX UX_InstitutionProfile_TenantId ON CMS.InstitutionProfile(TenantId) WHERE isDeleted = 0;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AuditLog_Tenant_Timestamp' AND object_id = OBJECT_ID(N'CMS.AuditLog'))
    CREATE NONCLUSTERED INDEX IX_AuditLog_Tenant_Timestamp ON CMS.AuditLog(TenantId, [Timestamp] DESC) ON PS_AuditLog_Yearly([Timestamp]);
GO
CREATE OR ALTER FUNCTION CMS.fn_TenantAccessPredicate(@TenantId INT)
RETURNS TABLE
WITH SCHEMABINDING
AS
RETURN SELECT 1 AS fn_access_result
WHERE @TenantId = TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT)
   OR TRY_CAST(SESSION_CONTEXT(N'IsPlatformContext') AS BIT) = 1
   OR (SESSION_CONTEXT(N'TenantId') IS NULL AND SESSION_CONTEXT(N'IsPlatformContext') IS NULL AND IS_ROLEMEMBER(N'db_owner') = 1);
GO

IF NOT EXISTS (SELECT 1 FROM sys.security_policies WHERE name = N'TenantIsolationPolicy' AND schema_id = SCHEMA_ID(N'CMS'))
BEGIN
    CREATE SECURITY POLICY CMS.TenantIsolationPolicy
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Users,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Users,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Roles,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Roles,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.UserRoles,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.UserRoles,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.RolePermissions,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.RolePermissions,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.RefreshTokens,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.RefreshTokens,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.LoginAudit,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.LoginAudit,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.PasswordResetTokens,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.PasswordResetTokens,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.UserOtps,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.UserOtps,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AcademicYears,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AcademicYears,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.GradeSchemes,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.GradeSchemes,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.GradeSchemeDetails,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.GradeSchemeDetails,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Semesters,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Semesters,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Departments,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Departments,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Programs,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Programs,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Courses,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Courses,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Sections,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Sections,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Batches,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Batches,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Holidays,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Holidays,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.InstitutionProfile,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.InstitutionProfile,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Employees,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Employees,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Qualifications,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Qualifications,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.SubjectAllocations,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.SubjectAllocations,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.LeaveTypes,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.LeaveTypes,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.LeaveApplications,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.LeaveApplications,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.LeaveBalances,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.LeaveBalances,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeedbackCycles,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeedbackCycles,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeedbackSubmissions,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeedbackSubmissions,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeedbackResponses,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeedbackResponses,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Applications,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Applications,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ApplicationDocuments,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ApplicationDocuments,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ApplicationStatusHistory,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ApplicationStatusHistory,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Quotas,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Quotas,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.MeritLists,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.MeritLists,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.MeritListItems,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.MeritListItems,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Students,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Students,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Guardians,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Guardians,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentGuardians,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentGuardians,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentDocuments,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentDocuments,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentAcademicHistory,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentAcademicHistory,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentEnrollments,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentEnrollments,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Promotions,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Promotions,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ProfileUpdateRequests,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ProfileUpdateRequests,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Periods,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Periods,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Rooms,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Rooms,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.TimetableEntries,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.TimetableEntries,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Substitutions,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Substitutions,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AttendanceSessions,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AttendanceSessions,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AttendanceDetails,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AttendanceDetails,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AttendanceEditRequests,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AttendanceEditRequests,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AttendanceAlerts,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AttendanceAlerts,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AttendanceCondonations,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AttendanceCondonations,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.BiometricSyncLogs,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.BiometricSyncLogs,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.EmployeeAttendance,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.EmployeeAttendance,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.BiometricRawPunches,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.BiometricRawPunches,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ExamTypes,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ExamTypes,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Exams,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Exams,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ExamSchedules,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ExamSchedules,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.HallTickets,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.HallTickets,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Marks,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Marks,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Results,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Results,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ResultDetails,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.ResultDetails,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Revaluations,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Revaluations,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Notices,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Notices,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.NoticeTargets,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.NoticeTargets,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Notifications,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Notifications,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.MessageTemplates,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.MessageTemplates,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Events,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Events,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Grievances,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Grievances,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.GrievanceComments,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.GrievanceComments,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeeHeads,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeeHeads,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeeStructures,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeeStructures,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeeStructureDetails,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeeStructureDetails,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentFeeDemands,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.StudentFeeDemands,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Payments,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Payments,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.PaymentDetails,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.PaymentDetails,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Concessions,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Concessions,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Refunds,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Refunds,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.PaymentWebhookEvents,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.PaymentWebhookEvents,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.LateFeeRules,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.LateFeeRules,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeeReminders,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.FeeReminders,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AccountingExports,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AccountingExports,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.IdempotencyKeys,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.IdempotencyKeys,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Books,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Books,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.BookCopies,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.BookCopies,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Members,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Members,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Issues,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Issues,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Reservations,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Reservations,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Fines,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Fines,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Hostels,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Hostels,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.HostelRooms,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.HostelRooms,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.HostelAllocations,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.HostelAllocations,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.MessMenus,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.MessMenus,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Routes,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Routes,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Stops,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Stops,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Vehicles,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.Vehicles,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.TransportAllocations,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.TransportAllocations,
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AuditLog,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.AuditLog
    WITH (STATE = ON);
END
GO
IF EXISTS (SELECT 1 FROM sys.security_policies WHERE name = N'TenantIsolationPolicy' AND schema_id = SCHEMA_ID(N'CMS'))
   AND NOT EXISTS (
       SELECT 1 FROM sys.security_predicates sp
       WHERE sp.object_id = OBJECT_ID(N'CMS.TenantIsolationPolicy')
         AND sp.target_object_id = OBJECT_ID(N'CMS.MessMenus')
   )
BEGIN
    ALTER SECURITY POLICY CMS.TenantIsolationPolicy
        ADD FILTER PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.MessMenus,
        ADD BLOCK PREDICATE CMS.fn_TenantAccessPredicate(TenantId) ON CMS.MessMenus;
END
GO
