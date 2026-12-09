/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_fac.sql
   Purpose     : Faculty & Staff management stored procedures (Employees,
                 Qualifications, SubjectAllocations, LeaveTypes/Balances/
                 Applications, Anonymous Faculty Feedback FR-FAC-06, and
                 Workload/Feedback reports) under the CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_FAC_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 14:40:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 14:40:00 IST (anb) - Initial FAC procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FAC_Leave_Apply
      Purpose        : Validates date range, overlapping leave dates, and
                       available LeaveBalances, then inserts a Pending leave
                       application and writes AuditLog (FR-FAC-03).
   2. Parameters     :
      - @EmployeeId       | INT                   | INPUT  | Applying EmployeeId
      - @LeaveTypeId      | INT                   | INPUT  | Target LeaveTypeId
      - @FromDate         | DATE                  | INPUT  | Leave start date
      - @ToDate           | DATE                  | INPUT  | Leave end date
      - @Days             | DECIMAL(4,1)          | INPUT  | Leave days requested (> 0)
      - @Reason           | NVARCHAR(500)         | INPUT  | Leave justification
      - @AcademicYearId   | INT NULL              | INPUT  | Target AcademicYearId (NULL=active)
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @LeaveId          | INT OUTPUT            | OUTPUT | Created LeaveId
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:40:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:40:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Employees (Read)
      - CMS.AcademicYears (Read)
      - CMS.LeaveBalances (Read)
      - CMS.LeaveApplications (Read, Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FAC_Leave_Apply
    @EmployeeId       INT,
    @LeaveTypeId      INT,
    @FromDate         DATE,
    @ToDate           DATE,
    @Days             DECIMAL(4,1),
    @Reason           NVARCHAR(500),
    @AcademicYearId   INT = NULL,
    @RequestingUserId INT,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @LeaveId          INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @ToDate < @FromDate OR @Days <= 0
        THROW 50004, 'Invalid leave dates or days.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @Balance DECIMAL(4,1);

    IF @AcademicYearId IS NULL
        SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF NOT EXISTS (SELECT 1 FROM CMS.Employees WHERE EmployeeId = @EmployeeId AND isDeleted = 0 AND active = 1)
            THROW 50001, 'Active employee not found.', 1;

        IF EXISTS (
            SELECT 1 FROM CMS.LeaveApplications la
            WHERE la.EmployeeId = @EmployeeId
              AND la.isDeleted = 0
              AND la.Status IN ('Pending','Approved')
              AND @FromDate <= la.ToDate
              AND @ToDate >= la.FromDate
        )
            THROW 50002, 'Overlapping leave application already exists for these dates.', 1;

        SELECT @Balance = lb.Balance
        FROM CMS.LeaveBalances lb WITH (UPDLOCK, HOLDLOCK)
        WHERE lb.EmployeeId = @EmployeeId
          AND lb.LeaveTypeId = @LeaveTypeId
          AND lb.AcademicYearId = @AcademicYearId
          AND lb.isDeleted = 0;

        IF @Balance IS NULL OR @Balance < @Days
            THROW 50004, 'Insufficient leave balance.', 1;

        INSERT INTO CMS.LeaveApplications (
            TenantId,
            EmployeeId, LeaveTypeId, FromDate, ToDate, Days, Reason, Status,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @EmployeeId, @LeaveTypeId, @FromDate, @ToDate, @Days, @Reason, 'Pending',
            @ActingUserName, @Now, N'Leave application submitted', @CorrelationId
        );

        SET @LeaveId = SCOPE_IDENTITY();

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'LeaveApplications', CONVERT(NVARCHAR(50), @LeaveId), 'Create', NULL,
            CONCAT(N'{"employeeId":', @EmployeeId, N',"leaveTypeId":', @LeaveTypeId, N',"days":', @Days, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Leave application created'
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
   1. Procedure Name : CMS.usp_FAC_Leave_Decide
      Purpose        : Approves or rejects a pending LeaveApplication with
                       RowVersion concurrency check, HOD department scoping,
                       atomic LeaveBalances deduction on approval, and AuditLog.
   2. Parameters     :
      - @LeaveId          | INT                   | INPUT | Target LeaveId
      - @Decision         | VARCHAR(20)           | INPUT | Approved / Rejected / Cancelled
      - @AcademicYearId   | INT NULL              | INPUT | Target AcademicYearId (NULL=active)
      - @RowVer           | BINARY(8) NULL        | INPUT | Optimistic concurrency token
      - @RequestingUserId | INT                   | INPUT | Approver/caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT | Approver/caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Acting username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @Remarks          | NVARCHAR(500) NULL    | INPUT | Optional decision remarks
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:40:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:40:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.LeaveApplications (Read, Update)
      - CMS.LeaveBalances (Read, Update)
      - CMS.Employees (Read)
      - CMS.Departments (Read)
      - CMS.Users (Read)
      - CMS.AcademicYears (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FAC_Leave_Decide
    @LeaveId          INT,
    @Decision         VARCHAR(20),
    @AcademicYearId   INT = NULL,
    @RowVer           BINARY(8) = NULL,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10) = 'MG',
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @Remarks          NVARCHAR(500) = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Decision NOT IN ('Approved','Rejected','Cancelled')
        THROW 50004, 'Decision must be Approved, Rejected, or Cancelled.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @EmployeeId INT;
    DECLARE @LeaveTypeId INT;
    DECLARE @Days DECIMAL(4,1);
    DECLARE @CurrStatus VARCHAR(20);
    DECLARE @CurrRowVer BINARY(8);
    DECLARE @EmpDeptHodId INT;
    DECLARE @EmpDeptId INT;
    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);
    DECLARE @HodDeptId INT = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEmpId AND isDeleted = 0);

    IF @AcademicYearId IS NULL
        SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @EmployeeId   = la.EmployeeId,
            @LeaveTypeId  = la.LeaveTypeId,
            @Days         = la.Days,
            @CurrStatus   = la.Status,
            @CurrRowVer   = la.rowVersion,
            @EmpDeptId    = e.DepartmentId,
            @EmpDeptHodId = d.HodEmployeeId
        FROM CMS.LeaveApplications la WITH (UPDLOCK, HOLDLOCK)
        JOIN CMS.Employees e ON e.EmployeeId = la.EmployeeId
        JOIN CMS.Departments d ON d.DepartmentId = e.DepartmentId
        WHERE la.LeaveId = @LeaveId AND la.isDeleted = 0;

        IF @CurrStatus IS NULL
            THROW 50001, 'Leave application not found.', 1;

        IF @RequestingRole = 'HOD'
           AND NOT (@EmpDeptHodId = @LinkedEmpId OR (@HodDeptId IS NOT NULL AND @EmpDeptId = @HodDeptId) OR @LinkedEmpId IS NULL)
            THROW 50003, 'Forbidden: HOD can only decide leave requests within their department.', 1;

        IF @CurrStatus <> 'Pending'
            THROW 50004, 'Leave application has already been decided.', 1;

        IF @RowVer IS NOT NULL AND @CurrRowVer <> @RowVer
            THROW 50009, 'Concurrency conflict on LeaveApplications.', 1;

        IF @Decision = 'Approved'
        BEGIN
            UPDATE CMS.LeaveBalances
            SET Balance       = Balance - @Days,
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = CONCAT(N'Deducted ', @Days, N' days for LeaveId ', @LeaveId)
            WHERE EmployeeId = @EmployeeId
              AND LeaveTypeId = @LeaveTypeId
              AND AcademicYearId = @AcademicYearId
              AND Balance >= @Days
              AND isDeleted = 0;

            IF @@ROWCOUNT = 0
                THROW 50004, 'Insufficient leave balance at approval time.', 1;
        END

        UPDATE CMS.LeaveApplications
        SET Status        = @Decision,
            ApprovedBy    = @RequestingUserId,
            DecisionOn    = @Now,
            updatedBy     = @ActingUserName,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = COALESCE(@Remarks, CONCAT(N'Leave ', @Decision))
        WHERE LeaveId = @LeaveId;

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'LeaveApplications', CONVERT(NVARCHAR(50), @LeaveId),
            CASE WHEN @Decision = 'Approved' THEN 'Approve' WHEN @Decision = 'Rejected' THEN 'Reject' ELSE 'Update' END,
            N'{"status":"Pending"}',
            CONCAT(N'{"status":"', @Decision, N'","days":', @Days, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(@Remarks, CONCAT(N'Leave decision: ', @Decision))
        );

        COMMIT TRANSACTION;

        SELECT LeaveId, EmployeeId, LeaveTypeId, FromDate, ToDate, Days, Status, ApprovedBy, DecisionOn, rowVersion
        FROM CMS.LeaveApplications WHERE LeaveId = @LeaveId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FAC_Employee_Manage
      Purpose        : Role-scoped paged employee list, profile + qualifications
                       detail, employee create (seeding LeaveBalances), update,
                       status transition, and qualification management (FR-FAC-01).
   2. Parameters     :
      - @Action           | VARCHAR(25)           | INPUT  | List/GetById/Create/Update/UpdateStatus/AddQualification/DeleteQualification
      - @EmployeeId       | INT NULL OUTPUT       | IN/OUT | EmployeeId PK
      - @QualificationId  | INT NULL OUTPUT       | IN/OUT | QualificationId PK
      - @DepartmentId     | INT NULL              | INPUT  | Department filter or value
      - @EmployeeType     | VARCHAR(15) NULL      | INPUT  | Teaching / NonTeaching
      - @Status           | VARCHAR(20) NULL      | INPUT  | Active / Relieved / etc.
      - @Search           | NVARCHAR(100) NULL    | INPUT  | Code/Name/Email/Designation filter
      - @EmployeeCode     | NVARCHAR(30) NULL     | INPUT  | Unique HR code
      - @FirstName        | NVARCHAR(100) NULL    | INPUT  | First name
      - @LastName         | NVARCHAR(100) NULL    | INPUT  | Last name
      - @Email            | NVARCHAR(200) NULL    | INPUT  | Email
      - @Mobile           | NVARCHAR(20) NULL     | INPUT  | Mobile
      - @DOB              | DATE NULL             | INPUT  | Date of birth
      - @Gender           | VARCHAR(15) NULL      | INPUT  | Gender
      - @Designation      | NVARCHAR(100) NULL    | INPUT  | Job designation
      - @JoiningDate      | DATE NULL             | INPUT  | Date of joining
      - @ExperienceYears  | DECIMAL(4,1) NULL     | INPUT  | Years of experience
      - @Degree           | NVARCHAR(100) NULL    | INPUT  | Qualification degree
      - @University       | NVARCHAR(150) NULL    | INPUT  | Awarding university
      - @GradYear         | SMALLINT NULL         | INPUT  | Qualification completion year
      - @RowVer           | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @PageNo           | INT = 1               | INPUT  | 1-based page number
      - @PageSize         | INT = 20              | INPUT  | Page size (1..100)
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT  | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TotalCount       | INT OUTPUT            | OUTPUT | Total matching employees for List
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:40:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:40:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Employees (Read, Insert, Update)
      - CMS.Qualifications (Read, Insert, Update)
      - CMS.Departments (Read)
      - CMS.Users (Read)
      - CMS.AcademicYears (Read)
      - CMS.LeaveTypes (Read)
      - CMS.LeaveBalances (Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FAC_Employee_Manage
    @Action           VARCHAR(25),
    @EmployeeId       INT = NULL OUTPUT,
    @QualificationId  INT = NULL OUTPUT,
    @DepartmentId     INT = NULL,
    @EmployeeType     VARCHAR(15) = NULL,
    @Status           VARCHAR(20) = NULL,
    @Search           NVARCHAR(100) = NULL,
    @EmployeeCode     NVARCHAR(30) = NULL,
    @FirstName        NVARCHAR(100) = NULL,
    @LastName         NVARCHAR(100) = NULL,
    @Email            NVARCHAR(200) = NULL,
    @Mobile           NVARCHAR(20) = NULL,
    @DOB              DATE = NULL,
    @Gender           VARCHAR(15) = NULL,
    @Designation      NVARCHAR(100) = NULL,
    @JoiningDate      DATE = NULL,
    @ExperienceYears  DECIMAL(4,1) = 0,
    @Degree           NVARCHAR(100) = NULL,
    @University       NVARCHAR(150) = NULL,
    @GradYear         SMALLINT = NULL,
    @CreatePortalLogin BIT = 1,
    @PortalRoleCode   VARCHAR(10) = 'FAC',
    @PortalUserName   NVARCHAR(100) = NULL,
    @EmpTempPasswordHash NVARCHAR(255) = NULL,
    @TempPasswordPlain   NVARCHAR(255) = NULL,
    @RowVer           BINARY(8) = NULL,
    @PageNo           INT = 1,
    @PageSize         INT = 20,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10),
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
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @Action = 'List'
    BEGIN
        IF @PageNo < 1 SET @PageNo = 1;
        IF @PageSize < 1 OR @PageSize > 100 SET @PageSize = 20;

        SELECT @TotalCount = COUNT(1)
        FROM CMS.Employees e
        JOIN CMS.Departments d ON d.DepartmentId = e.DepartmentId
        WHERE e.isDeleted = 0
          AND (@DepartmentId IS NULL OR e.DepartmentId = @DepartmentId)
          AND (@EmployeeType IS NULL OR e.EmployeeType = @EmployeeType)
          AND (@Status IS NULL OR e.Status = @Status)
          AND (
              @Search IS NULL
              OR e.EmployeeCode LIKE N'%' + @Search + N'%'
              OR e.FirstName LIKE N'%' + @Search + N'%'
              OR e.LastName LIKE N'%' + @Search + N'%'
              OR e.Email LIKE N'%' + @Search + N'%'
              OR e.Designation LIKE N'%' + @Search + N'%'
          );

        SELECT
            e.EmployeeId, e.EmployeeCode, e.FirstName, e.LastName, e.Email, e.Mobile,
            e.DepartmentId, d.Code AS DepartmentCode, d.Name AS DepartmentName,
            e.Designation, e.JoiningDate, e.ExperienceYears, e.EmployeeType, e.Status, e.active, e.rowVersion
        FROM CMS.Employees e
        JOIN CMS.Departments d ON d.DepartmentId = e.DepartmentId
        WHERE e.isDeleted = 0
          AND (@DepartmentId IS NULL OR e.DepartmentId = @DepartmentId)
          AND (@EmployeeType IS NULL OR e.EmployeeType = @EmployeeType)
          AND (@Status IS NULL OR e.Status = @Status)
          AND (
              @Search IS NULL
              OR e.EmployeeCode LIKE N'%' + @Search + N'%'
              OR e.FirstName LIKE N'%' + @Search + N'%'
              OR e.LastName LIKE N'%' + @Search + N'%'
              OR e.Email LIKE N'%' + @Search + N'%'
              OR e.Designation LIKE N'%' + @Search + N'%'
          )
        ORDER BY e.EmployeeCode ASC
        OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        RETURN;
    END

    IF @Action = 'GetById'
    BEGIN
        IF @RequestingRole = 'FAC' AND @EmployeeId <> @LinkedEmpId
            THROW 50003, 'Forbidden: faculty can only view their own profile.', 1;

        SELECT
            e.*, d.Code AS DepartmentCode, d.Name AS DepartmentName
        FROM CMS.Employees e
        JOIN CMS.Departments d ON d.DepartmentId = e.DepartmentId
        WHERE e.EmployeeId = @EmployeeId AND e.isDeleted = 0;

        SELECT QualificationId, EmployeeId, Degree, University, [Year], createdAt
        FROM CMS.Qualifications
        WHERE EmployeeId = @EmployeeId AND isDeleted = 0
        ORDER BY [Year] DESC;
        RETURN;
    END

    DECLARE @OldJson NVARCHAR(MAX) = NULL;
    DECLARE @NewJson NVARCHAR(MAX) = NULL;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Create'
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM CMS.Departments WHERE DepartmentId = @DepartmentId AND TenantId = @TenantId AND isDeleted = 0)
                THROW 50001, 'Department not found in this college.', 1;

            IF EXISTS (SELECT 1 FROM CMS.Employees WHERE EmployeeCode = @EmployeeCode AND TenantId = @TenantId AND isDeleted = 0)
                THROW 50002, 'Duplicate EmployeeCode.', 1;

            IF EXISTS (SELECT 1 FROM CMS.Employees WHERE Email = @Email AND TenantId = @TenantId AND isDeleted = 0)
                THROW 50002, 'An employee with this email already exists in this college.', 1;

            IF @EmployeeType NOT IN ('Teaching','NonTeaching')
                THROW 50004, 'EmployeeType must be Teaching or NonTeaching.', 1;

            DECLARE @MaxStaff INT = (
                SELECT p.MaxStaff
                FROM CMS.Tenants t
                JOIN CMS.Plans p ON p.PlanId = t.PlanId
                WHERE t.TenantId = @TenantId AND t.isDeleted = 0 AND p.isDeleted = 0
            );
            IF @MaxStaff IS NOT NULL AND @MaxStaff > 0
            BEGIN
                DECLARE @ActiveStaffCount INT = (
                    SELECT COUNT(1)
                    FROM CMS.Employees WITH (UPDLOCK, HOLDLOCK)
                    WHERE TenantId = @TenantId AND Status = 'Active' AND isDeleted = 0
                );
                IF @ActiveStaffCount >= @MaxStaff
                    THROW 50003, 'PLAN_QUOTA_EXCEEDED: Active staff limit for this subscription plan has been reached.', 1;
            END

            INSERT INTO CMS.Employees (
                TenantId,
                EmployeeCode, FirstName, LastName, Email, Mobile, DOB, Gender,
                DepartmentId, Designation, JoiningDate, ExperienceYears, EmployeeType, Status,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @EmployeeCode, @FirstName, @LastName, @Email, @Mobile, @DOB, @Gender,
                @DepartmentId, @Designation, @JoiningDate, COALESCE(@ExperienceYears, 0), @EmployeeType, 'Active',
                @ActingUserName, @Now, N'Employee created', @CorrelationId
            );
            SET @EmployeeId = SCOPE_IDENTITY();

            DECLARE @ActiveYearId INT = (SELECT TOP (1) AcademicYearId FROM CMS.AcademicYears WHERE TenantId = @TenantId AND IsActive = 1 AND isDeleted = 0);
            IF @ActiveYearId IS NOT NULL
            BEGIN
                INSERT INTO CMS.LeaveBalances (TenantId, EmployeeId, LeaveTypeId, AcademicYearId, Balance, createdBy, createdAt, logs, correlationId)
                SELECT @TenantId, @EmployeeId, lt.LeaveTypeId, @ActiveYearId, lt.AnnualQuota, @ActingUserName, @Now, N'Initial leave balance', @CorrelationId
                FROM CMS.LeaveTypes lt WHERE lt.TenantId = @TenantId AND lt.isDeleted = 0 AND lt.active = 1;
            END

            IF @CreatePortalLogin = 1 AND @EmpTempPasswordHash IS NOT NULL
            BEGIN
                IF @PortalRoleCode NOT IN ('FAC','HOD','LIB','WRD','EXC','RG','ACC','MG') SET @PortalRoleCode = 'FAC';
                DECLARE @EffectiveEmpUser NVARCHAR(100) = COALESCE(NULLIF(LTRIM(RTRIM(@PortalUserName)), N''), @EmployeeCode);
                IF EXISTS (SELECT 1 FROM CMS.Users WHERE UserName = @EffectiveEmpUser AND TenantId = @TenantId AND isDeleted = 0)
                    THROW 50002, 'Portal username already exists in this college.', 1;

                INSERT INTO CMS.Users (
                    TenantId, UserName, Email, PasswordHash, IssuedTempPassword, MustChangePassword, IsActive,
                    LinkedEntityType, LinkedEntityId, createdBy, createdAt, logs, correlationId
                )
                VALUES (
                    @TenantId,
                    @EffectiveEmpUser,
                    CASE WHEN EXISTS (SELECT 1 FROM CMS.Users WHERE Email = @Email AND TenantId = @TenantId AND isDeleted = 0) THEN NULL ELSE @Email END,
                    @EmpTempPasswordHash, NULLIF(@TempPasswordPlain, N''), 0, 1,
                    'Employee', @EmployeeId, @ActingUserName, @Now, N'Faculty portal account auto-provisioned', @CorrelationId
                );
                DECLARE @NewEmpUserId INT = SCOPE_IDENTITY();
                DECLARE @EmpRoleId INT = (SELECT TOP (1) RoleId FROM CMS.Roles WHERE RoleCode = @PortalRoleCode AND TenantId = @TenantId AND isDeleted = 0);
                IF @EmpRoleId IS NOT NULL
                BEGIN
                    INSERT INTO CMS.UserRoles (TenantId, UserId, RoleId, createdBy, createdAt, logs, correlationId)
                    VALUES (@TenantId, @NewEmpUserId, @EmpRoleId, @ActingUserName, @Now, CONCAT(@PortalRoleCode, N' role auto-assigned'), @CorrelationId);
                END
                IF @PortalRoleCode = 'HOD'
                BEGIN
                    UPDATE CMS.Departments
                    SET HodEmployeeId = @EmployeeId, updatedBy = @ActingUserName, updatedAt = @Now,
                        correlationId = @CorrelationId, logs = N'Auto-linked HOD employee'
                    WHERE DepartmentId = @DepartmentId AND TenantId = @TenantId AND HodEmployeeId IS NULL AND isDeleted = 0;
                END
            END
        END
        ELSE IF @Action = 'Update'
        BEGIN
            SELECT @OldJson = (SELECT EmployeeId, EmployeeCode, FirstName, LastName, Email, Mobile, DepartmentId, Designation, ExperienceYears, EmployeeType FROM CMS.Employees WHERE EmployeeId = @EmployeeId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            IF @OldJson IS NULL THROW 50001, 'Employee not found.', 1;

            UPDATE CMS.Employees
            SET FirstName       = COALESCE(@FirstName, FirstName),
                LastName        = COALESCE(@LastName, LastName),
                Email           = COALESCE(@Email, Email),
                Mobile          = COALESCE(@Mobile, Mobile),
                DOB             = COALESCE(@DOB, DOB),
                Gender          = COALESCE(@Gender, Gender),
                DepartmentId    = COALESCE(@DepartmentId, DepartmentId),
                Designation     = COALESCE(@Designation, Designation),
                JoiningDate     = COALESCE(@JoiningDate, JoiningDate),
                ExperienceYears = COALESCE(@ExperienceYears, ExperienceYears),
                EmployeeType    = COALESCE(@EmployeeType, EmployeeType),
                updatedBy       = @ActingUserName,
                updatedAt       = @Now,
                correlationId   = @CorrelationId,
                logs            = N'Employee profile updated'
            WHERE EmployeeId = @EmployeeId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
            IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on Employees.', 1;
        END
        ELSE IF @Action = 'UpdateStatus'
        BEGIN
            UPDATE CMS.Employees
            SET Status        = @Status,
                active        = CASE WHEN @Status = 'Active' THEN 1 ELSE 0 END,
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = CONCAT(N'Employee status set to ', @Status)
            WHERE EmployeeId = @EmployeeId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
            IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or Employee not found.', 1;
        END
        ELSE IF @Action = 'AddQualification'
        BEGIN
            INSERT INTO CMS.Qualifications (TenantId, EmployeeId, Degree, University, [Year], createdBy, createdAt, logs, correlationId)
            VALUES (@TenantId,
            @EmployeeId, @Degree, @University, @GradYear, @ActingUserName, @Now, N'Qualification added', @CorrelationId);
            SET @QualificationId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'DeleteQualification'
        BEGIN
            UPDATE CMS.Qualifications
            SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Qualification removed'
            WHERE QualificationId = @QualificationId AND EmployeeId = @EmployeeId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Qualification not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported Employee action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Employees', CONVERT(NVARCHAR(50), @EmployeeId), CASE WHEN @Action = 'Create' THEN 'Create' ELSE 'Update' END,
                @OldJson, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Employee ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FAC_SubjectAllocation_Manage
      Purpose        : Lists, assigns (preventing duplicate allocations), or
                       soft-deletes SubjectAllocations with AuditLog (FR-FAC-02).
   2. Parameters     :
      - @Action           | VARCHAR(15)           | INPUT  | List / Assign / Delete
      - @AllocationId     | INT NULL OUTPUT       | IN/OUT | AllocationId PK
      - @EmployeeId       | INT NULL              | INPUT  | Faculty EmployeeId
      - @CourseId         | INT NULL              | INPUT  | CourseId
      - @SectionId        | INT NULL              | INPUT  | SectionId
      - @AcademicYearId   | INT NULL              | INPUT  | AcademicYearId
      - @DepartmentId     | INT NULL              | INPUT  | Optional department filter
      - @WeeklyHours      | TINYINT NULL          | INPUT  | Allocated weekly teaching hours
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT  | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:40:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:40:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.SubjectAllocations (Read, Insert, Update)
      - CMS.Employees (Read)
      - CMS.Courses (Read)
      - CMS.Sections (Read)
      - CMS.Programs (Read)
      - CMS.Departments (Read)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FAC_SubjectAllocation_Manage
    @Action           VARCHAR(15),
    @AllocationId     INT = NULL OUTPUT,
    @EmployeeId       INT = NULL,
    @CourseId         INT = NULL,
    @SectionId        INT = NULL,
    @AcademicYearId   INT = NULL,
    @DepartmentId     INT = NULL,
    @WeeklyHours      TINYINT = NULL,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10),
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
    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);
    DECLARE @LinkedDeptId INT = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEmpId AND isDeleted = 0);

    IF @Action = 'List'
    BEGIN
        SELECT
            sa.AllocationId, sa.AcademicYearId, sa.EmployeeId,
            e.EmployeeCode, CONCAT(e.FirstName, N' ', e.LastName) AS FacultyName,
            sa.CourseId, c.Code AS CourseCode, c.Name AS CourseName,
            sa.SectionId, sec.Name AS SectionName, p.Code AS ProgramCode, sec.SemesterNo,
            sa.WeeklyHours
        FROM CMS.SubjectAllocations sa
        JOIN CMS.Employees e ON e.EmployeeId = sa.EmployeeId
        JOIN CMS.Courses c ON c.CourseId = sa.CourseId
        JOIN CMS.Sections sec ON sec.SectionId = sa.SectionId
        JOIN CMS.Programs p ON p.ProgramId = sec.ProgramId
        JOIN CMS.Departments d ON d.DepartmentId = p.DepartmentId
        WHERE sa.isDeleted = 0
          AND (@AcademicYearId IS NULL OR sa.AcademicYearId = @AcademicYearId)
          AND (@DepartmentId IS NULL OR d.DepartmentId = @DepartmentId)
          AND (@SectionId IS NULL OR sa.SectionId = @SectionId)
          AND (@EmployeeId IS NULL OR sa.EmployeeId = @EmployeeId)
          AND (@RequestingRole <> 'HOD' OR d.HodEmployeeId = @LinkedEmpId OR (@LinkedDeptId IS NOT NULL AND d.DepartmentId = @LinkedDeptId) OR @LinkedEmpId IS NULL)
          AND (@RequestingRole <> 'FAC' OR sa.EmployeeId = @LinkedEmpId)
        ORDER BY p.Code, sec.SemesterNo, sec.Name, c.Code;
        RETURN;
    END

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Assign'
        BEGIN
            IF @WeeklyHours IS NULL OR @WeeklyHours < 1 OR @WeeklyHours > 40
                THROW 50004, 'WeeklyHours must be between 1 and 40.', 1;

            IF NOT EXISTS (SELECT 1 FROM CMS.Employees WHERE EmployeeId = @EmployeeId AND TenantId = @TenantId AND Status = 'Active' AND isDeleted = 0)
                THROW 50001, 'Active faculty/employee not found.', 1;

            IF NOT EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE AcademicYearId = @AcademicYearId AND TenantId = @TenantId AND isDeleted = 0)
                THROW 50001, 'AcademicYear not found.', 1;

            DECLARE @CrProgId INT, @CrSemNo TINYINT;
            SELECT @CrProgId = ProgramId, @CrSemNo = SemesterNo
            FROM CMS.Courses WHERE CourseId = @CourseId AND TenantId = @TenantId AND isDeleted = 0;
            IF @CrProgId IS NULL
                THROW 50001, 'Course not found.', 1;

            DECLARE @SecProgId INT, @SecSemNo TINYINT;
            SELECT @SecProgId = ProgramId, @SecSemNo = SemesterNo
            FROM CMS.Sections WHERE SectionId = @SectionId AND TenantId = @TenantId AND isDeleted = 0;
            IF @SecProgId IS NULL
                THROW 50001, 'Section not found.', 1;

            IF @CrProgId <> @SecProgId
                THROW 50004, 'Selected Course and Section must belong to the same Program.', 1;

            IF @CrSemNo <> @SecSemNo
                THROW 50004, 'Selected Course and Section must belong to the same Semester.', 1;

            IF EXISTS (
                SELECT 1 FROM CMS.SubjectAllocations
                WHERE CourseId = @CourseId AND SectionId = @SectionId AND AcademicYearId = @AcademicYearId AND EmployeeId = @EmployeeId AND TenantId = @TenantId AND isDeleted = 0
            )
                THROW 50002, 'Subject allocation already exists for this faculty, course, section, and year.', 1;

            INSERT INTO CMS.SubjectAllocations (
                TenantId,
                EmployeeId, CourseId, SectionId, AcademicYearId, WeeklyHours,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @EmployeeId, @CourseId, @SectionId, @AcademicYearId, @WeeklyHours,
                @ActingUserName, @Now, N'Subject allocated', @CorrelationId
            );
            SET @AllocationId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'Delete'
        BEGIN
            UPDATE CMS.SubjectAllocations
            SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now,
                correlationId = @CorrelationId, logs = N'Subject allocation removed'
            WHERE AllocationId = @AllocationId AND isDeleted = 0;

            IF @@ROWCOUNT = 0 THROW 50001, 'SubjectAllocation not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported SubjectAllocation action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'SubjectAllocations', CONVERT(NVARCHAR(50), @AllocationId), CASE WHEN @Action = 'Assign' THEN 'Create' ELSE 'Delete' END,
                NULL, CONCAT(N'{"employeeId":', COALESCE(@EmployeeId, 0), N',"courseId":', COALESCE(@CourseId, 0), N',"sectionId":', COALESCE(@SectionId, 0), N'}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'SubjectAllocation ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FAC_Leave_QueryAndTypes
      Purpose        : Queries leave applications (role-scoped), retrieves
                       LeaveBalances, and manages LeaveTypes CRUD (FR-FAC-03).
   2. Parameters     :
      - @Action           | VARCHAR(25)           | INPUT  | ListApplications/GetBalances/ListTypes/UpsertType/DeleteType
      - @LeaveTypeId      | INT NULL OUTPUT       | IN/OUT | LeaveTypeId PK
      - @EmployeeId       | INT NULL              | INPUT  | Filter or balance EmployeeId
      - @DepartmentId     | INT NULL              | INPUT  | Optional department filter
      - @AcademicYearId   | INT NULL              | INPUT  | Optional year filter
      - @Status           | VARCHAR(20) NULL      | INPUT  | Pending/Approved/Rejected/Cancelled
      - @FromDate         | DATE NULL             | INPUT  | Date range start
      - @ToDate           | DATE NULL             | INPUT  | Date range end
      - @Code             | NVARCHAR(15) NULL     | INPUT  | LeaveType code
      - @Name             | NVARCHAR(80) NULL     | INPUT  | LeaveType name
      - @AnnualQuota      | DECIMAL(4,1) NULL     | INPUT  | LeaveType annual quota
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT  | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:40:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:40:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.LeaveApplications (Read)
      - CMS.LeaveBalances (Read)
      - CMS.LeaveTypes (Read, Insert, Update)
      - CMS.Employees (Read)
      - CMS.Departments (Read)
      - CMS.Users (Read)
      - CMS.AcademicYears (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FAC_Leave_QueryAndTypes
    @Action           VARCHAR(25),
    @LeaveTypeId      INT = NULL OUTPUT,
    @EmployeeId       INT = NULL,
    @DepartmentId     INT = NULL,
    @AcademicYearId   INT = NULL,
    @Status           VARCHAR(20) = NULL,
    @FromDate         DATE = NULL,
    @ToDate           DATE = NULL,
    @Code             NVARCHAR(15) = NULL,
    @Name             NVARCHAR(80) = NULL,
    @AnnualQuota      DECIMAL(4,1) = NULL,
    @RequestingUserId INT = 1,
    @RequestingRole   VARCHAR(10) = 'SA',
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
    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);
    DECLARE @LinkedDeptId INT = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEmpId AND isDeleted = 0);

    IF @Action = 'ListApplications'
    BEGIN
        SELECT
            la.LeaveId, la.EmployeeId, e.EmployeeCode, CONCAT(e.FirstName, N' ', e.LastName) AS EmployeeName,
            d.Code AS DepartmentCode, la.LeaveTypeId, lt.Code AS LeaveTypeCode, lt.Name AS LeaveTypeName,
            la.FromDate, la.ToDate, la.Days, la.Reason, la.Status, la.ApprovedBy, la.DecisionOn, la.createdAt, la.rowVersion
        FROM CMS.LeaveApplications la
        JOIN CMS.Employees e ON e.EmployeeId = la.EmployeeId
        JOIN CMS.Departments d ON d.DepartmentId = e.DepartmentId
        JOIN CMS.LeaveTypes lt ON lt.LeaveTypeId = la.LeaveTypeId
        WHERE la.isDeleted = 0
          AND (@Status IS NULL OR la.Status = @Status)
          AND (@EmployeeId IS NULL OR la.EmployeeId = @EmployeeId)
          AND (@DepartmentId IS NULL OR e.DepartmentId = @DepartmentId)
          AND (@FromDate IS NULL OR la.ToDate >= @FromDate)
          AND (@ToDate IS NULL OR la.FromDate <= @ToDate)
          AND (@RequestingRole <> 'FAC' OR la.EmployeeId = @LinkedEmpId)
          AND (@RequestingRole <> 'HOD' OR d.HodEmployeeId = @LinkedEmpId OR (@LinkedDeptId IS NOT NULL AND d.DepartmentId = @LinkedDeptId) OR @LinkedEmpId IS NULL)
        ORDER BY la.createdAt DESC, la.LeaveId DESC;
        RETURN;
    END

    IF @Action = 'GetBalances'
    BEGIN
        IF @AcademicYearId IS NULL
            SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0;

        SELECT
            lb.LeaveBalanceId, lb.EmployeeId, lb.LeaveTypeId, lt.Code AS LeaveTypeCode, lt.Name AS LeaveTypeName,
            lt.AnnualQuota, lb.AcademicYearId, lb.Balance
        FROM CMS.LeaveBalances lb
        JOIN CMS.LeaveTypes lt ON lt.LeaveTypeId = lb.LeaveTypeId
        WHERE lb.EmployeeId = @EmployeeId
          AND lb.AcademicYearId = @AcademicYearId
          AND lb.isDeleted = 0 AND lt.isDeleted = 0
        ORDER BY lt.Code;
        RETURN;
    END

    IF @Action = 'ListTypes'
    BEGIN
        SELECT LeaveTypeId, Code, Name, AnnualQuota, active, rowVersion
        FROM CMS.LeaveTypes
        WHERE isDeleted = 0
        ORDER BY Code;
        RETURN;
    END

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'UpsertType'
        BEGIN
            IF @LeaveTypeId IS NULL
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.LeaveTypes WHERE Code = @Code AND isDeleted = 0)
                    THROW 50002, 'Duplicate LeaveType Code.', 1;
                INSERT INTO CMS.LeaveTypes (TenantId, Code, Name, AnnualQuota, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @Code, @Name, @AnnualQuota, @ActingUserName, @Now, N'LeaveType created', @CorrelationId);
                SET @LeaveTypeId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.LeaveTypes
                SET Code = @Code, Name = @Name, AnnualQuota = @AnnualQuota,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'LeaveType updated'
                WHERE LeaveTypeId = @LeaveTypeId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'LeaveType not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteType'
        BEGIN
            UPDATE CMS.LeaveTypes
            SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'LeaveType deleted'
            WHERE LeaveTypeId = @LeaveTypeId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'LeaveType not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported Leave query/type action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'LeaveTypes', CONVERT(NVARCHAR(50), @LeaveTypeId), CASE WHEN @Action = 'DeleteType' THEN 'Delete' ELSE 'Update' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'LeaveTypes ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FAC_FeedbackCycle_Manage
      Purpose        : Lists, creates/updates/closes FeedbackCycles, or returns
                       pending subject-faculty feedback forms for a student
                       (FR-FAC-06).
   2. Parameters     :
      - @Action           | VARCHAR(20)           | INPUT  | ListCycles / UpsertCycle / GetMyPending
      - @CycleId          | INT NULL OUTPUT       | IN/OUT | CycleId PK
      - @AcademicYearId   | INT NULL              | INPUT  | AcademicYearId
      - @SemesterNo       | TINYINT NULL          | INPUT  | Semester number
      - @Name             | NVARCHAR(120) NULL    | INPUT  | Cycle name
      - @StartDate        | DATE NULL             | INPUT  | Collection start date
      - @EndDate          | DATE NULL             | INPUT  | Collection end date
      - @IsActive         | BIT = 1               | INPUT  | Active window toggle
      - @QuestionsJson    | NVARCHAR(MAX) NULL    | INPUT  | JSON question definitions
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:40:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:40:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.FeedbackCycles (Read, Insert, Update)
      - CMS.FeedbackSubmissions (Read)
      - CMS.Students (Read)
      - CMS.SubjectAllocations (Read)
      - CMS.Courses (Read)
      - CMS.Employees (Read)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FAC_FeedbackCycle_Manage
    @Action           VARCHAR(20),
    @CycleId          INT = NULL OUTPUT,
    @AcademicYearId   INT = NULL,
    @SemesterNo       TINYINT = NULL,
    @Name             NVARCHAR(120) = NULL,
    @StartDate        DATE = NULL,
    @EndDate          DATE = NULL,
    @IsActive         BIT = 1,
    @QuestionsJson    NVARCHAR(MAX) = NULL,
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
    IF @Action = 'ListCycles'
    BEGIN
        SELECT CycleId, AcademicYearId, SemesterNo, Name, StartDate, EndDate, IsActive, QuestionsJson, rowVersion
        FROM CMS.FeedbackCycles
        WHERE isDeleted = 0
          AND (@AcademicYearId IS NULL OR AcademicYearId = @AcademicYearId)
        ORDER BY StartDate DESC, CycleId DESC;
        RETURN;
    END

    IF @Action = 'GetMyPending'
    BEGIN
        DECLARE @StudentId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND LinkedEntityType = 'Student' AND isDeleted = 0);
        DECLARE @Today DATE = CAST(SYSUTCDATETIME() AS DATE);

        SELECT
            fc.CycleId, fc.Name AS CycleName, fc.QuestionsJson, fc.EndDate,
            sa.CourseId, c.Code AS CourseCode, c.Name AS CourseName,
            sa.EmployeeId, CONCAT(e.FirstName, N' ', e.LastName) AS FacultyName,
            s.SectionId
        FROM CMS.Students s
        JOIN CMS.FeedbackCycles fc
          ON fc.IsActive = 1 AND fc.isDeleted = 0 AND fc.SemesterNo = s.CurrentSemesterNo
         AND @Today BETWEEN fc.StartDate AND fc.EndDate
        JOIN CMS.SubjectAllocations sa
          ON sa.SectionId = s.SectionId AND sa.AcademicYearId = fc.AcademicYearId AND sa.isDeleted = 0
        JOIN CMS.Courses c ON c.CourseId = sa.CourseId AND c.isDeleted = 0
        JOIN CMS.Employees e ON e.EmployeeId = sa.EmployeeId AND e.isDeleted = 0
        WHERE s.StudentId = @StudentId
          AND s.isDeleted = 0
          AND NOT EXISTS (
              SELECT 1 FROM CMS.FeedbackSubmissions fs
              WHERE fs.CycleId = fc.CycleId AND fs.StudentId = @StudentId
                AND fs.CourseId = sa.CourseId AND fs.EmployeeId = sa.EmployeeId AND fs.isDeleted = 0
          )
        ORDER BY c.Code;
        RETURN;
    END

    IF @Action <> 'UpsertCycle'
        THROW 50004, 'Unsupported FeedbackCycle action.', 1;

    IF @QuestionsJson IS NULL OR ISJSON(@QuestionsJson) = 0
        THROW 50004, 'QuestionsJson must be valid JSON.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @CycleId IS NULL
        BEGIN
            INSERT INTO CMS.FeedbackCycles (TenantId, AcademicYearId, SemesterNo, Name, StartDate, EndDate, IsActive, QuestionsJson, createdBy, createdAt, logs, correlationId)
            VALUES (@TenantId,
            @AcademicYearId, @SemesterNo, @Name, @StartDate, @EndDate, @IsActive, @QuestionsJson, @ActingUserName, @Now, N'Feedback cycle created', @CorrelationId);
            SET @CycleId = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            UPDATE CMS.FeedbackCycles
            SET AcademicYearId = COALESCE(@AcademicYearId, AcademicYearId),
                SemesterNo     = COALESCE(@SemesterNo, SemesterNo),
                Name           = COALESCE(@Name, Name),
                StartDate      = COALESCE(@StartDate, StartDate),
                EndDate        = COALESCE(@EndDate, EndDate),
                IsActive       = @IsActive,
                QuestionsJson  = @QuestionsJson,
                updatedBy      = @ActingUserName,
                updatedAt      = @Now,
                correlationId  = @CorrelationId,
                logs           = N'Feedback cycle updated'
            WHERE CycleId = @CycleId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'FeedbackCycle not found.', 1;
        END

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'FeedbackCycles', CONVERT(NVARCHAR(50), @CycleId), 'Update', NULL,
                CONCAT(N'{"name":"', @Name, N'","isActive":', @IsActive, N'}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Feedback cycle saved');

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_FAC_Feedback_Submit
      Purpose        : Atomically records completion in FeedbackSubmissions and
                       stores anonymous ratings in FeedbackResponses with zero
                       StudentId/SubmissionId link (FR-FAC-06).
   2. Parameters     :
      - @CycleId          | INT                   | INPUT | Target FeedbackCycleId
      - @CourseId         | INT                   | INPUT | Evaluated CourseId
      - @EmployeeId       | INT                   | INPUT | Evaluated Faculty EmployeeId
      - @RatingsJson      | NVARCHAR(MAX)         | INPUT | JSON per-question ratings
      - @OverallRating    | DECIMAL(3,2)          | INPUT | Mean rating (1.00..5.00)
      - @Comments         | NVARCHAR(1000) NULL   | INPUT | Optional anonymous comments
      - @RequestingUserId | INT                   | INPUT | Student UserId (for duplicate check only)
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:40:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:40:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.FeedbackCycles (Read)
      - CMS.FeedbackSubmissions (Read, Insert)
      - CMS.FeedbackResponses (Insert — anonymous, zero StudentId)
      - CMS.Students (Read)
      - CMS.Users (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FAC_Feedback_Submit
    @CycleId          INT,
    @CourseId         INT,
    @EmployeeId       INT,
    @RatingsJson      NVARCHAR(MAX),
    @OverallRating    DECIMAL(3,2),
    @Comments         NVARCHAR(1000) = NULL,
    @RequestingUserId INT,
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @RatingsJson IS NULL OR ISJSON(@RatingsJson) = 0
        THROW 50004, 'RatingsJson must be valid JSON.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @Today DATE = CAST(@Now AS DATE);
    DECLARE @StudentId INT;
    DECLARE @SectionId INT;

    SELECT
        @StudentId = s.StudentId,
        @SectionId = s.SectionId
    FROM CMS.Users u
    JOIN CMS.Students s ON s.StudentId = u.LinkedEntityId
    WHERE u.UserId = @RequestingUserId
      AND u.LinkedEntityType = 'Student'
      AND u.isDeleted = 0 AND s.isDeleted = 0;

    IF @StudentId IS NULL
        THROW 50003, 'Forbidden: only enrolled students can submit faculty feedback.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF NOT EXISTS (
            SELECT 1 FROM CMS.FeedbackCycles
            WHERE CycleId = @CycleId AND IsActive = 1 AND isDeleted = 0 AND @Today BETWEEN StartDate AND EndDate
        )
            THROW 50004, 'Feedback cycle is not active or window has closed.', 1;

        IF EXISTS (
            SELECT 1 FROM CMS.FeedbackSubmissions WITH (UPDLOCK, HOLDLOCK)
            WHERE CycleId = @CycleId AND StudentId = @StudentId AND CourseId = @CourseId AND EmployeeId = @EmployeeId AND isDeleted = 0
        )
            THROW 50002, 'Feedback already submitted for this subject and faculty in the current cycle.', 1;

        INSERT INTO CMS.FeedbackSubmissions (
            TenantId,
            CycleId, StudentId, CourseId, EmployeeId, SubmittedOn,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @CycleId, @StudentId, @CourseId, @EmployeeId, @Now,
            N'SYSTEM', @Now, N'Completion marker recorded', @CorrelationId
        );

        -- Strictly anonymous: zero StudentId, zero SubmissionId, createdBy='ANONYMOUS'
        INSERT INTO CMS.FeedbackResponses (
            TenantId,
            CycleId, CourseId, EmployeeId, SectionId, RatingsJson, OverallRating, Comments,
            SubmittedDate, createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @CycleId, @CourseId, @EmployeeId, @SectionId, @RatingsJson, @OverallRating, @Comments,
            @Today, N'ANONYMOUS', @Now, N'Anonymous faculty feedback response', NULL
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
   1. Procedure Name : CMS.usp_FAC_WorkloadAndFeedback_Report
      Purpose        : Returns faculty weekly teaching workload summary
                       (FR-FAC-04) or aggregated anonymous feedback scores and
                       anonymized comments (FR-FAC-06), scoped by role.
   2. Parameters     :
      - @ReportType       | VARCHAR(20) | INPUT | Workload or FeedbackSummary
      - @AcademicYearId   | INT NULL    | INPUT | Target AcademicYearId
      - @DepartmentId     | INT NULL    | INPUT | Optional department filter
      - @EmployeeId       | INT NULL    | INPUT | Optional faculty EmployeeId
      - @RequestingUserId | INT         | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT | Caller RoleCode
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:40:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:40:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.SubjectAllocations (Read)
      - CMS.TimetableEntries (Read)
      - CMS.Employees (Read)
      - CMS.Departments (Read)
      - CMS.FeedbackResponses (Read)
      - CMS.FeedbackCycles (Read)
      - CMS.Courses (Read)
      - CMS.Users (Read)
      - CMS.AcademicYears (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_FAC_WorkloadAndFeedback_Report
    @ReportType       VARCHAR(20),
    @AcademicYearId   INT = NULL,
    @DepartmentId     INT = NULL,
    @EmployeeId       INT = NULL,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10),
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

    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @ReportType = 'Workload'
    BEGIN
        SELECT
            e.EmployeeId, e.EmployeeCode, CONCAT(e.FirstName, N' ', e.LastName) AS FacultyName,
            d.Code AS DepartmentCode, e.Designation,
            COUNT(DISTINCT sa.AllocationId) AS AllocatedSubjects,
            COALESCE(SUM(sa.WeeklyHours), 0) AS AllocatedWeeklyHours,
            (
                SELECT COUNT(1) FROM CMS.TimetableEntries tt
                WHERE tt.EmployeeId = e.EmployeeId AND tt.AcademicYearId = @AcademicYearId AND tt.isDeleted = 0
            ) AS ScheduledPeriodsPerWeek
        FROM CMS.Employees e
        JOIN CMS.Departments d ON d.DepartmentId = e.DepartmentId
        LEFT JOIN CMS.SubjectAllocations sa
          ON sa.EmployeeId = e.EmployeeId AND sa.AcademicYearId = @AcademicYearId AND sa.isDeleted = 0
        WHERE e.isDeleted = 0 AND e.EmployeeType = 'Teaching'
          AND (@DepartmentId IS NULL OR e.DepartmentId = @DepartmentId)
          AND (@EmployeeId IS NULL OR e.EmployeeId = @EmployeeId)
          AND (@RequestingRole <> 'HOD' OR d.HodEmployeeId = @LinkedEmpId OR e.DepartmentId = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEmpId AND isDeleted = 0) OR @LinkedEmpId IS NULL)
          AND (@RequestingRole <> 'FAC' OR e.EmployeeId = @LinkedEmpId)
        GROUP BY e.EmployeeId, e.EmployeeCode, e.FirstName, e.LastName, d.Code, e.Designation
        ORDER BY d.Code, e.EmployeeCode;
        RETURN;
    END

    IF @ReportType = 'FeedbackSummary'
    BEGIN
        -- Aggregated metrics
        SELECT
            fr.CycleId, fc.Name AS CycleName,
            fr.EmployeeId, e.EmployeeCode, CONCAT(e.FirstName, N' ', e.LastName) AS FacultyName,
            fr.CourseId, c.Code AS CourseCode, c.Name AS CourseName,
            COUNT(1) AS ResponseCount,
            CAST(AVG(fr.OverallRating) AS DECIMAL(3,2)) AS AverageRating
        FROM CMS.FeedbackResponses fr
        JOIN CMS.FeedbackCycles fc ON fc.CycleId = fr.CycleId
        JOIN CMS.Employees e ON e.EmployeeId = fr.EmployeeId
        JOIN CMS.Departments d ON d.DepartmentId = e.DepartmentId
        JOIN CMS.Courses c ON c.CourseId = fr.CourseId
        WHERE fr.isDeleted = 0
          AND (@AcademicYearId IS NULL OR fc.AcademicYearId = @AcademicYearId)
          AND (@DepartmentId IS NULL OR e.DepartmentId = @DepartmentId)
          AND (@EmployeeId IS NULL OR fr.EmployeeId = @EmployeeId)
          AND (@RequestingRole <> 'HOD' OR d.HodEmployeeId = @LinkedEmpId OR e.DepartmentId = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEmpId AND isDeleted = 0) OR @LinkedEmpId IS NULL)
          AND (@RequestingRole <> 'FAC' OR fr.EmployeeId = @LinkedEmpId)
        GROUP BY fr.CycleId, fc.Name, fr.EmployeeId, e.EmployeeCode, e.FirstName, e.LastName, fr.CourseId, c.Code, c.Name
        ORDER BY fc.Name, e.EmployeeCode, c.Code;

        -- Anonymized comments (randomly ordered so submission timing cannot be inferred)
        SELECT
            fr.CycleId, fr.EmployeeId, fr.CourseId, fr.OverallRating, fr.Comments
        FROM CMS.FeedbackResponses fr
        JOIN CMS.FeedbackCycles fc ON fc.CycleId = fr.CycleId
        JOIN CMS.Employees e ON e.EmployeeId = fr.EmployeeId
        JOIN CMS.Departments d ON d.DepartmentId = e.DepartmentId
        WHERE fr.isDeleted = 0
          AND NULLIF(LTRIM(RTRIM(fr.Comments)), N'') IS NOT NULL
          AND (@AcademicYearId IS NULL OR fc.AcademicYearId = @AcademicYearId)
          AND (@DepartmentId IS NULL OR e.DepartmentId = @DepartmentId)
          AND (@EmployeeId IS NULL OR fr.EmployeeId = @EmployeeId)
          AND (@RequestingRole <> 'HOD' OR d.HodEmployeeId = @LinkedEmpId OR e.DepartmentId = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEmpId AND isDeleted = 0) OR @LinkedEmpId IS NULL)
          AND (@RequestingRole <> 'FAC' OR fr.EmployeeId = @LinkedEmpId)
        ORDER BY NEWID();
        RETURN;
    END;

    THROW 50004, 'Unsupported FAC report type.', 1;
END;
GO
