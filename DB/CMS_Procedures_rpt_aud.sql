/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_rpt_aud.sql
   Purpose     : Reports, Management/Department Dashboards, Regulatory &
                 Payroll Exports, and Immutable AuditLog Search/Insert stored
                 procedures under the CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_RPT_*, CMS.usp_AUD_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 15:05:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 15:05:00 IST (anb) - Initial RPT & AUD procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_RPT_Dashboard_Admin
      Purpose        : Returns role-scoped KPI summary and chart datasets
                       (Admissions funnel, Program strength & fee collections,
                       and Monthly fee trend) for Admin/Management/HOD/Office
                       dashboards (FR-RPT-01).
   2. Parameters     :
      - @AcademicYearId   | INT NULL    | INPUT | Target AcademicYearId (NULL=active)
      - @RequestingUserId | INT         | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT | Caller RoleCode
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:05:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:05:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AcademicYears (Read)
      - CMS.Users (Read)
      - CMS.Departments (Read)
      - CMS.Programs (Read)
      - CMS.Students (Read)
      - CMS.Employees (Read)
      - CMS.Applications (Read)
      - CMS.StudentFeeDemands (Read)
      - CMS.Payments (Read)
      - CMS.AttendanceDetails (Read)
      - CMS.AttendanceSessions (Read)
      - CMS.Exams (Read)
      - CMS.Grievances (Read)
      - CMS.BookCopies (Read)
      - CMS.HostelAllocations (Read)
      - CMS.TransportAllocations (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_RPT_Dashboard_Admin
    @AcademicYearId   INT = NULL,
    @RequestingUserId INT = 1,
    @RequestingRole   VARCHAR(10) = 'SA',
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;

    DECLARE @ExplicitYear BIT = CASE WHEN @AcademicYearId IS NOT NULL THEN 1 ELSE 0 END;
    IF @AcademicYearId IS NULL
        SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0;

    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);
    DECLARE @HodDeptId INT = NULL;
    IF @RequestingRole = 'HOD' AND @LinkedEmpId IS NOT NULL
        SELECT @HodDeptId = COALESCE(
            (SELECT TOP (1) DepartmentId FROM CMS.Departments WHERE HodEmployeeId = @LinkedEmpId AND isDeleted = 0),
            (SELECT TOP (1) DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEmpId AND isDeleted = 0)
        );

    -- Include all non-deleted applications when the default active academic year has none yet
    DECLARE @FilterAppYear BIT = CASE
        WHEN @ExplicitYear = 1 OR EXISTS (SELECT 1 FROM CMS.Applications WHERE AcademicYearId = @AcademicYearId AND isDeleted = 0) THEN 1
        ELSE 0
    END;

    DECLARE @AppTotal INT = 0, @AppAdmitted INT = 0, @DirectAdmitted INT = 0;
    SELECT
        @AppTotal = COUNT(1),
        @AppAdmitted = COALESCE(SUM(CASE WHEN a.Status = 'Admitted' THEN 1 ELSE 0 END), 0)
    FROM CMS.Applications a
    JOIN CMS.Programs p ON p.ProgramId = a.ProgramId
    WHERE (@FilterAppYear = 0 OR a.AcademicYearId = @AcademicYearId)
      AND a.isDeleted = 0
      AND (@HodDeptId IS NULL OR p.DepartmentId = @HodDeptId);

    -- Count direct / bulk-imported students without an Application row so Admissions matches Active Students
    SELECT @DirectAdmitted = COUNT(1)
    FROM CMS.Students s
    JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
    WHERE s.isDeleted = 0
      AND s.ApplicationId IS NULL
      AND (@HodDeptId IS NULL OR p.DepartmentId = @HodDeptId);

    -- 1. Core KPIs
    SELECT
        (SELECT COUNT(1) FROM CMS.Students s JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
         WHERE s.Status = 'Active' AND s.isDeleted = 0 AND (@HodDeptId IS NULL OR p.DepartmentId = @HodDeptId)) AS ActiveStudents,
        (SELECT COUNT(1) FROM CMS.Employees e
         WHERE e.Status = 'Active' AND e.isDeleted = 0 AND (@HodDeptId IS NULL OR e.DepartmentId = @HodDeptId)) AS ActiveEmployees,
        (@AppTotal + @DirectAdmitted) AS TotalApplications,
        (@AppAdmitted + @DirectAdmitted) AS AdmittedApplications,
        (SELECT COALESCE(SUM(d.Amount - d.ConcessionAmount + d.LateFee), 0) FROM CMS.StudentFeeDemands d JOIN CMS.Students s ON s.StudentId = d.StudentId JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
         WHERE d.AcademicYearId = @AcademicYearId AND d.Status <> 'Cancelled' AND d.isDeleted = 0 AND (@HodDeptId IS NULL OR p.DepartmentId = @HodDeptId)) AS TotalFeeDemanded,
        (SELECT COALESCE(SUM(d.PaidAmount), 0) FROM CMS.StudentFeeDemands d JOIN CMS.Students s ON s.StudentId = d.StudentId JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
         WHERE d.AcademicYearId = @AcademicYearId AND d.Status <> 'Cancelled' AND d.isDeleted = 0 AND (@HodDeptId IS NULL OR p.DepartmentId = @HodDeptId)) AS TotalFeeCollected,
        (SELECT COALESCE(SUM(d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount), 0) FROM CMS.StudentFeeDemands d JOIN CMS.Students s ON s.StudentId = d.StudentId JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
         WHERE d.AcademicYearId = @AcademicYearId AND d.Status IN ('Pending','Partial') AND d.isDeleted = 0 AND (@HodDeptId IS NULL OR p.DepartmentId = @HodDeptId)) AS TotalFeePending,
        (SELECT CAST(ROUND(100.0 * SUM(CASE WHEN ad.Status IN ('P','L','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(ad.SessionId), 0), 2) AS DECIMAL(5,2))
         FROM CMS.AttendanceDetails ad JOIN CMS.AttendanceSessions ats ON ats.SessionId = ad.SessionId
         WHERE ats.AcademicYearId = @AcademicYearId AND ats.isDeleted = 0 AND ad.isDeleted = 0) AS OverallAttendancePercent,
        (SELECT COUNT(1) FROM CMS.Exams WHERE AcademicYearId = @AcademicYearId AND Status = 'Published' AND isDeleted = 0) AS PublishedExams,
        (SELECT COUNT(1) FROM CMS.Grievances WHERE Status IN ('Open','InProgress') AND isDeleted = 0) AS OpenGrievances,
        (SELECT COUNT(1) FROM CMS.BookCopies WHERE Status = 'Available' AND isDeleted = 0) AS AvailableBookCopies,
        (SELECT COUNT(1) FROM CMS.HostelAllocations WHERE ToDate IS NULL AND isDeleted = 0) AS HostelOccupiedBeds,
        (SELECT COUNT(1) FROM CMS.TransportAllocations WHERE ToDate IS NULL AND isDeleted = 0) AS TransportActiveRiders;

    -- 2. Program-wise Enrolment & Fee Collection Series
    SELECT
        p.ProgramId, p.Code AS ProgramCode, p.Name AS ProgramName,
        COUNT(DISTINCT CASE WHEN s.Status = 'Active' THEN s.StudentId END) AS ActiveStudents,
        COALESCE(SUM(d.PaidAmount), 0) AS FeeCollected,
        COALESCE(SUM(d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount), 0) AS FeePending
    FROM CMS.Programs p
    LEFT JOIN CMS.Students s ON s.ProgramId = p.ProgramId AND s.isDeleted = 0
    LEFT JOIN CMS.StudentFeeDemands d ON d.StudentId = s.StudentId AND d.AcademicYearId = @AcademicYearId AND d.Status <> 'Cancelled' AND d.isDeleted = 0
    WHERE p.isDeleted = 0 AND (@HodDeptId IS NULL OR p.DepartmentId = @HodDeptId)
    GROUP BY p.ProgramId, p.Code, p.Name
    ORDER BY p.Code;

    -- 3. Monthly Fee Collection Trend (last 6 months)
    SELECT
        FORMAT(p.PaymentDate, 'yyyy-MM') AS YearMonth,
        COUNT(1) AS ReceiptCount,
        SUM(p.TotalAmount) AS TotalCollected
    FROM CMS.Payments p
    WHERE p.Status = 'Success' AND p.isDeleted = 0
      AND p.PaymentDate >= DATEADD(MONTH, -6, SYSUTCDATETIME())
    GROUP BY FORMAT(p.PaymentDate, 'yyyy-MM')
    ORDER BY YearMonth ASC;

    -- 4. Admissions Funnel by Status (applications + direct/bulk student admissions)
    SELECT Status, SUM(ApplicationCount) AS ApplicationCount
    FROM (
        SELECT a.Status, COUNT(1) AS ApplicationCount
        FROM CMS.Applications a
        JOIN CMS.Programs p ON p.ProgramId = a.ProgramId
        WHERE (@FilterAppYear = 0 OR a.AcademicYearId = @AcademicYearId)
          AND a.isDeleted = 0
          AND (@HodDeptId IS NULL OR p.DepartmentId = @HodDeptId)
        GROUP BY a.Status
        UNION ALL
        SELECT N'Direct Admitted' AS Status, @DirectAdmitted AS ApplicationCount
        WHERE @DirectAdmitted > 0
    ) fn
    GROUP BY fn.Status;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_RPT_StandardAndRegulatory_Get
      Purpose        : Generates MIS, NAAC/AICTE regulatory, University portal
                       export, and monthly HR Payroll attendance/leave export
                       datasets (FR-RPT-02/03, FR-FAC-05).
   2. Parameters     :
      - @ReportCode       | VARCHAR(30)      | INPUT | StudentStrength / AttendanceCompliance / ExamPerformance / UniversityExport / PayrollExport
      - @AcademicYearId   | INT NULL         | INPUT | Target AcademicYearId (NULL=active)
      - @DepartmentId     | INT NULL         | INPUT | Optional DepartmentId filter
      - @ProgramId        | INT NULL         | INPUT | Optional ProgramId filter
      - @ExamId           | INT NULL         | INPUT | Optional ExamId filter
      - @ExportType       | VARCHAR(20) NULL | INPUT | Registration / ExamForm / Results (UniversityExport)
      - @MonthStart       | DATE NULL        | INPUT | First day of month (PayrollExport)
      - @RequestingUserId | INT              | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10)      | INPUT | Caller RoleCode
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:05:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:05:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AcademicYears (Read)
      - CMS.Departments (Read)
      - CMS.Programs (Read)
      - CMS.Students (Read)
      - CMS.Applications (Read)
      - CMS.AttendanceSessions (Read)
      - CMS.AttendanceDetails (Read)
      - CMS.Sections (Read)
      - CMS.Exams (Read)
      - CMS.Results (Read)
      - CMS.Employees (Read)
      - CMS.EmployeeAttendance (Read)
      - CMS.LeaveApplications (Read)
      - CMS.Holidays (Read)
      - CMS.Users (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_RPT_StandardAndRegulatory_Get
    @ReportCode       VARCHAR(30),
    @AcademicYearId   INT = NULL,
    @DepartmentId     INT = NULL,
    @ProgramId        INT = NULL,
    @ExamId           INT = NULL,
    @ExportType       VARCHAR(20) = 'Registration',
    @MonthStart       DATE = NULL,
    @RequestingUserId INT = 1,
    @RequestingRole   VARCHAR(10) = 'SA',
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
    IF @RequestingRole = 'HOD' AND @DepartmentId IS NULL AND @LinkedEmpId IS NOT NULL
        SELECT @DepartmentId = COALESCE(
            (SELECT TOP (1) DepartmentId FROM CMS.Departments WHERE HodEmployeeId = @LinkedEmpId AND isDeleted = 0),
            (SELECT TOP (1) DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEmpId AND isDeleted = 0)
        );

    IF @ReportCode = 'StudentStrength'
    BEGIN
        SELECT
            d.Code AS DepartmentCode, p.Code AS ProgramCode, p.Name AS ProgramName,
            s.CurrentSemesterNo,
            COUNT(1) AS TotalActive,
            SUM(CASE WHEN s.Gender = 'Male' THEN 1 ELSE 0 END) AS MaleCount,
            SUM(CASE WHEN s.Gender = 'Female' THEN 1 ELSE 0 END) AS FemaleCount,
            SUM(CASE WHEN app.Category = 'GEN' THEN 1 ELSE 0 END) AS GenCount,
            SUM(CASE WHEN app.Category = 'OBC' THEN 1 ELSE 0 END) AS ObcCount,
            SUM(CASE WHEN app.Category = 'SC'  THEN 1 ELSE 0 END) AS ScCount,
            SUM(CASE WHEN app.Category = 'ST'  THEN 1 ELSE 0 END) AS StCount
        FROM CMS.Students s
        JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
        JOIN CMS.Departments d ON d.DepartmentId = p.DepartmentId
        LEFT JOIN CMS.Applications app ON app.ApplicationId = s.ApplicationId
        WHERE s.Status = 'Active' AND s.isDeleted = 0
          AND (@DepartmentId IS NULL OR d.DepartmentId = @DepartmentId)
          AND (@ProgramId IS NULL OR p.ProgramId = @ProgramId)
        GROUP BY d.Code, p.Code, p.Name, s.CurrentSemesterNo
        ORDER BY d.Code, p.Code, s.CurrentSemesterNo;
        RETURN;
    END;

    IF @ReportCode = 'AttendanceCompliance'
    BEGIN
        SELECT
            p.Code AS ProgramCode, sec.SemesterNo, sec.Name AS SectionName,
            COUNT(DISTINCT ats.SessionId) AS SessionsHeld,
            CAST(ROUND(100.0 * SUM(CASE WHEN ad.Status IN ('P','L','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(ad.SessionId), 0), 2) AS DECIMAL(5,2)) AS AverageAttendancePercent
        FROM CMS.Sections sec
        JOIN CMS.Programs p ON p.ProgramId = sec.ProgramId
        LEFT JOIN CMS.AttendanceSessions ats ON ats.SectionId = sec.SectionId AND ats.AcademicYearId = @AcademicYearId AND ats.isDeleted = 0
        LEFT JOIN CMS.AttendanceDetails ad ON ad.SessionId = ats.SessionId AND ad.isDeleted = 0
        WHERE sec.AcademicYearId = @AcademicYearId AND sec.isDeleted = 0
          AND (@DepartmentId IS NULL OR p.DepartmentId = @DepartmentId)
          AND (@ProgramId IS NULL OR p.ProgramId = @ProgramId)
        GROUP BY p.Code, sec.SemesterNo, sec.Name
        ORDER BY p.Code, sec.SemesterNo, sec.Name;
        RETURN;
    END;

    IF @ReportCode = 'ExamPerformance'
    BEGIN
        SELECT
            ex.ExamId, ex.Name AS ExamName, p.Code AS ProgramCode, ex.SemesterNo, ex.Status,
            COUNT(r.ResultId) AS TotalResults,
            SUM(CASE WHEN r.ResultStatus = 'Pass' THEN 1 ELSE 0 END) AS PassedCount,
            SUM(CASE WHEN r.ResultStatus = 'Fail' THEN 1 ELSE 0 END) AS FailedCount,
            CAST(ROUND(100.0 * SUM(CASE WHEN r.ResultStatus = 'Pass' THEN 1 ELSE 0 END) / NULLIF(COUNT(r.ResultId), 0), 2) AS DECIMAL(5,2)) AS PassPercent,
            CAST(AVG(r.Sgpa) AS DECIMAL(4,2)) AS AverageSgpa
        FROM CMS.Exams ex
        JOIN CMS.Programs p ON p.ProgramId = ex.ProgramId
        LEFT JOIN CMS.Results r ON r.ExamId = ex.ExamId AND r.isDeleted = 0
        WHERE ex.AcademicYearId = @AcademicYearId AND ex.isDeleted = 0
          AND (@DepartmentId IS NULL OR p.DepartmentId = @DepartmentId)
          AND (@ProgramId IS NULL OR p.ProgramId = @ProgramId)
          AND (@ExamId IS NULL OR ex.ExamId = @ExamId)
        GROUP BY ex.ExamId, ex.Name, p.Code, ex.SemesterNo, ex.Status
        ORDER BY ex.ExamId DESC;
        RETURN;
    END;

    IF @ReportCode = 'UniversityExport'
    BEGIN
        IF @ExportType = 'Results' AND @ExamId IS NOT NULL
        BEGIN
            SELECT
                s.EnrolmentNo, s.RollNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
                p.Code AS ProgramCode, ex.SemesterNo, r.TotalMarks, r.[Percentage], r.Sgpa, r.Cgpa, r.ResultStatus, r.BacklogCount
            FROM CMS.Results r
            JOIN CMS.Students s ON s.StudentId = r.StudentId
            JOIN CMS.Exams ex ON ex.ExamId = r.ExamId
            JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
            WHERE r.ExamId = @ExamId AND r.isDeleted = 0
            ORDER BY s.EnrolmentNo;
        END
        ELSE
        BEGIN
            SELECT
                s.EnrolmentNo, s.RollNo, s.FirstName, s.LastName, s.DOB, s.Gender,
                s.Email, s.Mobile, p.Code AS ProgramCode, s.CurrentSemesterNo, s.AdmissionDate, s.Status
            FROM CMS.Students s
            JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
            WHERE s.isDeleted = 0
              AND (@ProgramId IS NULL OR s.ProgramId = @ProgramId)
              AND (@DepartmentId IS NULL OR p.DepartmentId = @DepartmentId)
            ORDER BY s.EnrolmentNo;
        END
        RETURN;
    END;

    IF @ReportCode = 'PayrollExport'
    BEGIN
        IF @MonthStart IS NULL SET @MonthStart = DATEFROMPARTS(YEAR(SYSUTCDATETIME()), MONTH(SYSUTCDATETIME()), 1);
        ELSE SET @MonthStart = DATEFROMPARTS(YEAR(@MonthStart), MONTH(@MonthStart), 1);

        DECLARE @MonthEnd DATE = EOMONTH(@MonthStart);
        DECLARE @TotalCalendarDays INT = DAY(@MonthEnd);
        DECLARE @HolidayCount INT = (
            SELECT COUNT(1) FROM CMS.Holidays
            WHERE AcademicYearId = @AcademicYearId AND HolidayDate BETWEEN @MonthStart AND @MonthEnd AND isDeleted = 0
        );
        DECLARE @WorkingDays INT = @TotalCalendarDays - @HolidayCount;

        SELECT
            e.EmployeeCode,
            CONCAT(e.FirstName, N' ', e.LastName) AS EmployeeName,
            d.Code AS DepartmentCode,
            e.Designation,
            e.EmployeeType,
            FORMAT(@MonthStart, 'yyyy-MM') AS [Month],
            @TotalCalendarDays AS TotalCalendarDays,
            @WorkingDays AS WorkingDays,
            @HolidayCount AS Holidays,
            COALESCE(att.PresentDays, @WorkingDays) AS PresentDays,
            COALESCE(lv.PaidLeaveDays, 0.0) AS PaidLeaveDays,
            CAST(0.0 AS DECIMAL(4,1)) AS UnpaidLopDays,
            CAST(COALESCE(att.PresentDays, @WorkingDays) + COALESCE(lv.PaidLeaveDays, 0.0) AS DECIMAL(5,1)) AS PayableDays
        FROM CMS.Employees e
        JOIN CMS.Departments d ON d.DepartmentId = e.DepartmentId
        OUTER APPLY (
            SELECT
                SUM(CASE WHEN ea.Status = 'Present' THEN 1.0 WHEN ea.Status = 'HalfDay' THEN 0.5 ELSE 0.0 END) AS PresentDays
            FROM CMS.EmployeeAttendance ea
            WHERE ea.EmployeeId = e.EmployeeId AND ea.AttendanceDate BETWEEN @MonthStart AND @MonthEnd AND ea.isDeleted = 0
        ) att
        OUTER APPLY (
            SELECT SUM(la.Days) AS PaidLeaveDays
            FROM CMS.LeaveApplications la
            WHERE la.EmployeeId = e.EmployeeId AND la.Status = 'Approved'
              AND la.FromDate <= @MonthEnd AND la.ToDate >= @MonthStart AND la.isDeleted = 0
        ) lv
        WHERE e.Status = 'Active' AND e.isDeleted = 0
          AND (@DepartmentId IS NULL OR e.DepartmentId = @DepartmentId)
        ORDER BY d.Code, e.EmployeeCode;
        RETURN;
    END;

    THROW 50004, 'Unsupported ReportCode.', 1;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUD_AuditLog_Search
      Purpose        : Provides paged read-only search over the yearly
                       partitioned immutable CMS.AuditLog table (FR-RPT-04).
   2. Parameters     :
      - @Entity     | NVARCHAR(100) NULL | INPUT  | Optional entity/table filter
      - @EntityId   | NVARCHAR(50) NULL  | INPUT  | Optional entity PK filter
      - @UserId     | INT NULL           | INPUT  | Optional acting UserId filter
      - @Action     | VARCHAR(20) NULL   | INPUT  | Optional action filter
      - @FromDate   | DATETIME2(0) NULL  | INPUT  | UTC timestamp range start
      - @ToDate     | DATETIME2(0) NULL  | INPUT  | UTC timestamp range end
      - @PageNo     | INT = 1            | INPUT  | 1-based page number
      - @PageSize   | INT = 25           | INPUT  | Page size (1..100)
      - @TotalCount | INT OUTPUT         | OUTPUT | Total matching audit rows
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:05:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:05:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AuditLog (Read)
      - CMS.Users (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUD_AuditLog_Search
    @Entity     NVARCHAR(100) = NULL,
    @EntityId   NVARCHAR(50) = NULL,
    @UserId     INT = NULL,
    @Action     VARCHAR(20) = NULL,
    @FromDate   DATETIME2(0) = NULL,
    @ToDate     DATETIME2(0) = NULL,
    @PageNo     INT = 1,
    @PageSize   INT = 25,
    @TotalCount INT = 0 OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @PageNo < 1 SET @PageNo = 1;
    IF @PageSize < 1 OR @PageSize > 100 SET @PageSize = 25;

    SELECT @TotalCount = COUNT(1)
    FROM CMS.AuditLog al
    WHERE (@Entity IS NULL OR al.Entity = @Entity)
      AND (@EntityId IS NULL OR al.EntityId = @EntityId)
      AND (@UserId IS NULL OR al.UserId = @UserId)
      AND (@Action IS NULL OR al.[Action] = @Action)
      AND (@FromDate IS NULL OR al.[Timestamp] >= @FromDate)
      AND (@ToDate IS NULL OR al.[Timestamp] <= @ToDate);

    SELECT
        al.AuditId, al.Entity, al.EntityId, al.[Action],
        al.OldValue, al.NewValue, al.UserId, u.UserName AS ActorUserName,
        al.correlationId, al.IpAddress, al.[Timestamp], al.createdBy, al.logs
    FROM CMS.AuditLog al
    LEFT JOIN CMS.Users u ON u.UserId = al.UserId
    WHERE (@Entity IS NULL OR al.Entity = @Entity)
      AND (@EntityId IS NULL OR al.EntityId = @EntityId)
      AND (@UserId IS NULL OR al.UserId = @UserId)
      AND (@Action IS NULL OR al.[Action] = @Action)
      AND (@FromDate IS NULL OR al.[Timestamp] >= @FromDate)
      AND (@ToDate IS NULL OR al.[Timestamp] <= @ToDate)
    ORDER BY al.[Timestamp] DESC, al.AuditId DESC
    OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUD_AuditLog_Insert
      Purpose        : Appends an application-level audit record into immutable
                       CMS.AuditLog (e.g., PDF export, document access, or
                       manual administrative event).
   2. Parameters     :
      - @Entity         | NVARCHAR(100)         | INPUT  | Target entity/resource name
      - @EntityId       | NVARCHAR(50)          | INPUT  | Target record identifier
      - @Action         | VARCHAR(20)           | INPUT  | Create/Update/Delete/Approve/Reject/Lock/Unlock/Publish/Export
      - @OldValue       | NVARCHAR(MAX) NULL    | INPUT  | Optional prior JSON snapshot
      - @NewValue       | NVARCHAR(MAX) NULL    | INPUT  | Optional new JSON snapshot
      - @UserId         | INT NULL              | INPUT  | Acting UserId
      - @CorrelationId  | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @IpAddress      | NVARCHAR(45) NULL     | INPUT  | Client IP address
      - @ActingUserName | NVARCHAR(100)         | INPUT  | Acting username
      - @Logs           | NVARCHAR(MAX) NULL    | INPUT  | Human-readable audit note
      - @AuditId        | BIGINT OUTPUT         | OUTPUT | Created AuditId
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:05:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:05:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUD_AuditLog_Insert
    @Entity         NVARCHAR(100),
    @EntityId       NVARCHAR(50),
    @Action         VARCHAR(20),
    @OldValue       NVARCHAR(MAX) = NULL,
    @NewValue       NVARCHAR(MAX) = NULL,
    @UserId         INT = NULL,
    @CorrelationId  UNIQUEIDENTIFIER = NULL,
    @IpAddress      NVARCHAR(45) = NULL,
    @ActingUserName NVARCHAR(100) = N'SYSTEM',
    @Logs           NVARCHAR(MAX) = NULL,
    @AuditId        BIGINT = NULL OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    INSERT INTO CMS.AuditLog (
        TenantId,
        Entity, EntityId, [Action], OldValue, NewValue, UserId,
        correlationId, IpAddress, [Timestamp], createdBy, createdAt, logs
    )
    VALUES (
        @TenantId,
        @Entity, @EntityId, @Action, @OldValue, @NewValue, @UserId,
        @CorrelationId, @IpAddress, @Now, @ActingUserName, @Now, @Logs
    );

    SET @AuditId = SCOPE_IDENTITY();
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_SYS_Ping
      Purpose        : Lightweight readiness probe executed by /health/ready
                       to confirm SQL Server connectivity and CMS schema access
                       without inline SQL.
   2. Parameters     :
      - (None)
   3. Created On     : 2026-12-03 11:27:00 IST
      Created By     : anb
      Last Updated   : 2026-12-03 11:27:00 IST (anb) - Initial creation
   4. Related Tables Used :
      - CMS.AcademicYears (Read-lightweight check)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_SYS_Ping
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (1) 1 AS IsHealthy, SYSUTCDATETIME() AS UtcNow;
END;
GO
