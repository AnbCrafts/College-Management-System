/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_stu.sql
   Purpose     : Student Information System (SIS) stored procedures (Scoped
                 search, Student 360 view, manual create/update/status, guardian
                 linking, documents, promotion preview/execute, and profile
                 update requests) under the CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_STU_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 14:37:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 14:37:00 IST (anb) - Initial STU procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_STU_Student_Search
      Purpose        : Paged search across Students strictly scoped by
                       @RequestingUserId and @RequestingRole (SA/RG/MG/EXC/ACC
                       all; HOD own dept; FAC allocated sections; STU self;
                       PAR linked wards).
   2. Parameters     :
      - @Search           | NVARCHAR(100) NULL | INPUT  | EnrolmentNo/RollNo/Name/Email/Mobile
      - @ProgramId        | INT NULL           | INPUT  | Optional program filter
      - @BatchId          | INT NULL           | INPUT  | Optional batch filter
      - @SectionId        | INT NULL           | INPUT  | Optional section filter
      - @Status           | VARCHAR(15) NULL   | INPUT  | Active/Detained/Transferred/Dropped/PassedOut
      - @RequestingUserId | INT                | INPUT  | Authenticated caller UserId
      - @RequestingRole   | VARCHAR(10)        | INPUT  | Authenticated caller RoleCode
      - @PageNo           | INT = 1            | INPUT  | 1-based page number
      - @PageSize         | INT = 20           | INPUT  | Page size (1..100)
      - @SortBy           | NVARCHAR(50)       | INPUT  | Allow-listed sort column
      - @SortDir          | VARCHAR(4)         | INPUT  | ASC or DESC
      - @TotalCount       | INT OUTPUT         | OUTPUT | Total matching scoped rows
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:37:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:37:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Students (Read)
      - CMS.Programs (Read)
      - CMS.Departments (Read)
      - CMS.Batches (Read)
      - CMS.Sections (Read)
      - CMS.Users (Read)
      - CMS.SubjectAllocations (Read)
      - CMS.AcademicYears (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_STU_Student_Search
    @Search           NVARCHAR(100) = NULL,
    @ProgramId        INT = NULL,
    @BatchId          INT = NULL,
    @SectionId        INT = NULL,
    @Status           VARCHAR(15) = NULL,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10),
    @PageNo           INT = 1,
    @PageSize         INT = 20,
    @SortBy           NVARCHAR(50) = N'EnrolmentNo',
    @SortDir          VARCHAR(4) = 'ASC',
    @TotalCount       INT OUTPUT,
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
    IF UPPER(@SortDir) NOT IN ('ASC','DESC') SET @SortDir = 'ASC';

    DECLARE @LinkedEntityId INT = (
        SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0
    );
    DECLARE @ActiveYearId INT = (
        SELECT TOP (1) AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0
    );

    SELECT @TotalCount = COUNT(1)
    FROM CMS.Students s
    JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
    JOIN CMS.Departments d ON d.DepartmentId = p.DepartmentId
    WHERE s.isDeleted = 0
      AND (@ProgramId IS NULL OR s.ProgramId = @ProgramId)
      AND (@BatchId IS NULL OR s.BatchId = @BatchId)
      AND (@SectionId IS NULL OR s.SectionId = @SectionId)
      AND (@Status IS NULL OR s.Status = @Status)
      AND (
          @Search IS NULL
          OR s.EnrolmentNo LIKE N'%' + @Search + N'%'
          OR s.RollNo LIKE N'%' + @Search + N'%'
          OR s.FirstName LIKE N'%' + @Search + N'%'
          OR s.LastName LIKE N'%' + @Search + N'%'
          OR s.Email LIKE N'%' + @Search + N'%'
          OR s.Mobile LIKE N'%' + @Search + N'%'
      )
      AND (
          @RequestingRole IN ('SA','RG','MG','EXC','ACC','WRD','LIB')
          OR (@RequestingRole = 'HOD' AND (
              d.HodEmployeeId = @LinkedEntityId
              OR d.DepartmentId = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEntityId AND isDeleted = 0)
              OR @LinkedEntityId IS NULL
          ))
          OR (@RequestingRole = 'FAC' AND (
              EXISTS (
                  SELECT 1 FROM CMS.SubjectAllocations sa
                  WHERE sa.EmployeeId = @LinkedEntityId
                    AND sa.SectionId = s.SectionId
                    AND (@ActiveYearId IS NULL OR sa.AcademicYearId = @ActiveYearId)
                    AND sa.isDeleted = 0
              )
              OR EXISTS (
                  SELECT 1 FROM CMS.TimetableEntries tt
                  WHERE tt.EmployeeId = @LinkedEntityId
                    AND tt.SectionId = s.SectionId
                    AND (@ActiveYearId IS NULL OR tt.AcademicYearId = @ActiveYearId)
                    AND tt.isDeleted = 0
              )
              OR EXISTS (
                  SELECT 1 FROM CMS.Substitutions sub
                  JOIN CMS.TimetableEntries tt2 ON tt2.EntryId = sub.EntryId
                  WHERE sub.SubstituteEmployeeId = @LinkedEntityId
                    AND tt2.SectionId = s.SectionId
                    AND sub.isDeleted = 0 AND tt2.isDeleted = 0
              )
          ))
          OR (@RequestingRole = 'STU' AND s.StudentId = @LinkedEntityId)
          OR (@RequestingRole = 'PAR' AND EXISTS (
              SELECT 1 FROM CMS.StudentGuardians sg
              JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
              WHERE sg.StudentId = s.StudentId AND g.UserId = @RequestingUserId
                AND sg.isDeleted = 0 AND g.isDeleted = 0
          ))
      );

    SELECT
        s.StudentId,
        s.EnrolmentNo,
        s.RollNo,
        s.FirstName,
        s.LastName,
        s.Email,
        s.Mobile,
        s.ProgramId,
        p.Code AS ProgramCode,
        p.Name AS ProgramName,
        d.Code AS DepartmentCode,
        s.BatchId,
        b.Name AS BatchName,
        s.SectionId,
        sec.Name AS SectionName,
        s.CurrentSemesterNo,
        s.Status,
        s.AdmissionDate,
        s.rowVersion
    FROM CMS.Students s
    JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
    JOIN CMS.Departments d ON d.DepartmentId = p.DepartmentId
    JOIN CMS.Batches b ON b.BatchId = s.BatchId
    LEFT JOIN CMS.Sections sec ON sec.SectionId = s.SectionId
    WHERE s.isDeleted = 0
      AND (@ProgramId IS NULL OR s.ProgramId = @ProgramId)
      AND (@BatchId IS NULL OR s.BatchId = @BatchId)
      AND (@SectionId IS NULL OR s.SectionId = @SectionId)
      AND (@Status IS NULL OR s.Status = @Status)
      AND (
          @Search IS NULL
          OR s.EnrolmentNo LIKE N'%' + @Search + N'%'
          OR s.RollNo LIKE N'%' + @Search + N'%'
          OR s.FirstName LIKE N'%' + @Search + N'%'
          OR s.LastName LIKE N'%' + @Search + N'%'
          OR s.Email LIKE N'%' + @Search + N'%'
          OR s.Mobile LIKE N'%' + @Search + N'%'
      )
      AND (
          @RequestingRole IN ('SA','RG','MG','EXC','ACC','WRD','LIB')
          OR (@RequestingRole = 'HOD' AND (
              d.HodEmployeeId = @LinkedEntityId
              OR d.DepartmentId = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEntityId AND isDeleted = 0)
              OR @LinkedEntityId IS NULL
          ))
          OR (@RequestingRole = 'FAC' AND (
              EXISTS (
                  SELECT 1 FROM CMS.SubjectAllocations sa
                  WHERE sa.EmployeeId = @LinkedEntityId
                    AND sa.SectionId = s.SectionId
                    AND (@ActiveYearId IS NULL OR sa.AcademicYearId = @ActiveYearId)
                    AND sa.isDeleted = 0
              )
              OR EXISTS (
                  SELECT 1 FROM CMS.TimetableEntries tt
                  WHERE tt.EmployeeId = @LinkedEntityId
                    AND tt.SectionId = s.SectionId
                    AND (@ActiveYearId IS NULL OR tt.AcademicYearId = @ActiveYearId)
                    AND tt.isDeleted = 0
              )
              OR EXISTS (
                  SELECT 1 FROM CMS.Substitutions sub
                  JOIN CMS.TimetableEntries tt2 ON tt2.EntryId = sub.EntryId
                  WHERE sub.SubstituteEmployeeId = @LinkedEntityId
                    AND tt2.SectionId = s.SectionId
                    AND sub.isDeleted = 0 AND tt2.isDeleted = 0
              )
          ))
          OR (@RequestingRole = 'STU' AND s.StudentId = @LinkedEntityId)
          OR (@RequestingRole = 'PAR' AND EXISTS (
              SELECT 1 FROM CMS.StudentGuardians sg
              JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
              WHERE sg.StudentId = s.StudentId AND g.UserId = @RequestingUserId
                AND sg.isDeleted = 0 AND g.isDeleted = 0
          ))
      )
    ORDER BY
        CASE WHEN @SortBy = N'FirstName'   AND @SortDir = 'ASC'  THEN s.FirstName END ASC,
        CASE WHEN @SortBy = N'FirstName'   AND @SortDir = 'DESC' THEN s.FirstName END DESC,
        CASE WHEN @SortBy = N'StudentId'   AND @SortDir = 'DESC' THEN s.StudentId END DESC,
        CASE WHEN @SortBy = N'EnrolmentNo' AND @SortDir = 'DESC' THEN s.EnrolmentNo END DESC,
        s.EnrolmentNo ASC
    OFFSET (@PageNo - 1) * @PageSize ROWS
    FETCH NEXT @PageSize ROWS ONLY;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_STU_Student_Get360
      Purpose        : Returns role-scoped Student 360 multi-resultset profile
                       (core profile, guardians, academic history, documents,
                       attendance %, published results, fee dues, library/hostel/
                       transport summary) enforcing IDOR protection (FR-STU-06).
   2. Parameters     :
      - @StudentId        | INT         | INPUT | Target StudentId
      - @RequestingUserId | INT         | INPUT | Authenticated caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT | Authenticated caller RoleCode
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:37:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:37:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Students (Read)
      - CMS.Programs (Read)
      - CMS.Departments (Read)
      - CMS.Batches (Read)
      - CMS.Sections (Read)
      - CMS.Users (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.StudentAcademicHistory (Read)
      - CMS.StudentDocuments (Read)
      - CMS.AttendanceSessions (Read)
      - CMS.AttendanceDetails (Read)
      - CMS.Courses (Read)
      - CMS.Results (Read)
      - CMS.Exams (Read)
      - CMS.StudentFeeDemands (Read)
      - CMS.FeeHeads (Read)
      - CMS.Issues (Read)
      - CMS.BookCopies (Read)
      - CMS.Books (Read)
      - CMS.HostelAllocations (Read)
      - CMS.HostelRooms (Read)
      - CMS.Hostels (Read)
      - CMS.TransportAllocations (Read)
      - CMS.Routes (Read)
      - CMS.Stops (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_STU_Student_Get360
    @StudentId        INT,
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
    DECLARE @LinkedEntityId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);
    DECLARE @DeptHodEmployeeId INT;
    DECLARE @StudentDeptId INT;
    DECLARE @SectionId INT;

    SELECT
        @DeptHodEmployeeId = d.HodEmployeeId,
        @StudentDeptId     = d.DepartmentId,
        @SectionId         = s.SectionId
    FROM CMS.Students s
    JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
    JOIN CMS.Departments d ON d.DepartmentId = p.DepartmentId
    WHERE s.StudentId = @StudentId AND s.isDeleted = 0;

    IF @SectionId IS NULL AND NOT EXISTS (SELECT 1 FROM CMS.Students WHERE StudentId = @StudentId AND isDeleted = 0)
        THROW 50001, 'Student not found.', 1;

    -- Record-level IDOR authorization gate
    IF NOT (
        @RequestingRole IN ('SA','RG','MG','EXC','ACC','WRD')
        OR (@RequestingRole = 'HOD' AND (
            @DeptHodEmployeeId = @LinkedEntityId
            OR @StudentDeptId = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEntityId AND isDeleted = 0)
            OR @LinkedEntityId IS NULL
        ))
        OR (@RequestingRole = 'FAC' AND (
            EXISTS (SELECT 1 FROM CMS.SubjectAllocations sa WHERE sa.EmployeeId = @LinkedEntityId AND sa.SectionId = @SectionId AND sa.isDeleted = 0)
            OR EXISTS (SELECT 1 FROM CMS.TimetableEntries tt WHERE tt.EmployeeId = @LinkedEntityId AND tt.SectionId = @SectionId AND tt.isDeleted = 0)
        ))
        OR (@RequestingRole = 'STU' AND @StudentId = @LinkedEntityId)
        OR (@RequestingRole = 'PAR' AND EXISTS (
            SELECT 1 FROM CMS.StudentGuardians sg
            JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
            WHERE sg.StudentId = @StudentId AND g.UserId = @RequestingUserId
              AND sg.isDeleted = 0 AND g.isDeleted = 0
        ))
    )
        THROW 50003, 'Forbidden: you do not have access to this student record.', 1;

    -- 1. Core Profile
    SELECT
        s.StudentId, s.EnrolmentNo, s.RollNo, s.FirstName, s.LastName, s.DOB, s.Gender,
        s.Email, s.Mobile, s.Address, s.PhotoPath, s.ProgramId, p.Code AS ProgramCode, p.Name AS ProgramName,
        d.DepartmentId, d.Code AS DepartmentCode, d.Name AS DepartmentName,
        s.BatchId, b.Name AS BatchName, s.SectionId, sec.Name AS SectionName,
        s.CurrentSemesterNo, s.Status, s.ApplicationId, s.AdmissionDate, s.ConsentGivenOn, s.rowVersion
    FROM CMS.Students s
    JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
    JOIN CMS.Departments d ON d.DepartmentId = p.DepartmentId
    JOIN CMS.Batches b ON b.BatchId = s.BatchId
    LEFT JOIN CMS.Sections sec ON sec.SectionId = s.SectionId
    WHERE s.StudentId = @StudentId AND s.isDeleted = 0;

    -- 2. Guardians
    SELECT
        g.GuardianId, g.Name, g.Relation, g.Mobile, g.Email, g.Occupation, sg.IsPrimary
    FROM CMS.StudentGuardians sg
    JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
    WHERE sg.StudentId = @StudentId AND sg.isDeleted = 0 AND g.isDeleted = 0
    ORDER BY sg.IsPrimary DESC, g.GuardianId ASC;

    -- 3. Academic History
    SELECT HistoryId, Institution, Qualification, YearOfPassing, MarksPercent
    FROM CMS.StudentAcademicHistory
    WHERE StudentId = @StudentId AND isDeleted = 0
    ORDER BY YearOfPassing DESC;

    -- 4. Documents
    SELECT StudentDocumentId, DocType, FileName, StoredPath, MimeType, SizeBytes, createdAt
    FROM CMS.StudentDocuments
    WHERE StudentId = @StudentId AND isDeleted = 0
    ORDER BY StudentDocumentId DESC;

    -- 5. Course-wise Attendance Summary
    SELECT
        c.CourseId,
        c.Code AS CourseCode,
        c.Name AS CourseName,
        COUNT(1) AS TotalClasses,
        SUM(CASE WHEN ad.Status IN ('P','L','OD') THEN 1 ELSE 0 END) AS AttendedClasses,
        CAST(ROUND(100.0 * SUM(CASE WHEN ad.Status IN ('P','L','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(1), 0), 2) AS DECIMAL(5,2)) AS AttendancePercent
    FROM CMS.AttendanceDetails ad
    JOIN CMS.AttendanceSessions s ON s.SessionId = ad.SessionId
    JOIN CMS.Courses c ON c.CourseId = s.CourseId
    WHERE ad.StudentId = @StudentId AND ad.isDeleted = 0 AND s.isDeleted = 0
    GROUP BY c.CourseId, c.Code, c.Name
    ORDER BY c.Code;

    -- 6. Published Results
    SELECT
        r.ResultId, r.ExamId, ex.Name AS ExamName, ex.SemesterNo,
        r.TotalMarks, r.[Percentage], r.Sgpa, r.Cgpa, r.ResultStatus, r.BacklogCount, r.PublishedOn
    FROM CMS.Results r
    JOIN CMS.Exams ex ON ex.ExamId = r.ExamId
    WHERE r.StudentId = @StudentId AND r.isDeleted = 0 AND r.PublishedOn IS NOT NULL
    ORDER BY ex.SemesterNo DESC, r.ResultId DESC;

    -- 7. Fee Demands & Balance Summary
    SELECT
        d.DemandId, d.AcademicYearId, d.Term, fh.Code AS FeeHeadCode, fh.Name AS FeeHeadName,
        d.SourceType, d.Amount, d.ConcessionAmount, d.LateFee, d.PaidAmount,
        (d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount) AS BalanceDue,
        d.DueDate, d.Status
    FROM CMS.StudentFeeDemands d
    JOIN CMS.FeeHeads fh ON fh.FeeHeadId = d.FeeHeadId
    WHERE d.StudentId = @StudentId AND d.isDeleted = 0 AND d.Status <> 'Cancelled'
    ORDER BY d.DueDate ASC, d.DemandId ASC;

    -- 8. Active Library, Hostel & Transport Summary
    SELECT
        i.IssueId, b.Title AS BookTitle, bc.Barcode, i.IssueDate, i.DueDate, i.ReturnDate
    FROM CMS.Issues i
    JOIN CMS.Members m ON m.MemberId = i.MemberId
    JOIN CMS.BookCopies bc ON bc.CopyId = i.CopyId
    JOIN CMS.Books b ON b.BookId = bc.BookId
    WHERE m.StudentId = @StudentId AND i.ReturnDate IS NULL AND i.isDeleted = 0;

    SELECT
        ha.AllocationId, h.Name AS HostelName, hr.Block, hr.RoomNo, ha.FromDate, ha.MessCharge
    FROM CMS.HostelAllocations ha
    JOIN CMS.HostelRooms hr ON hr.RoomId = ha.RoomId
    JOIN CMS.Hostels h ON h.HostelId = hr.HostelId
    WHERE ha.StudentId = @StudentId AND ha.ToDate IS NULL AND ha.isDeleted = 0;

    SELECT
        ta.TransportAllocationId, rt.Name AS RouteName, st.Name AS StopName, st.Fare, ta.FromDate
    FROM CMS.TransportAllocations ta
    JOIN CMS.Routes rt ON rt.RouteId = ta.RouteId
    JOIN CMS.Stops st ON st.StopId = ta.StopId
    WHERE ta.StudentId = @StudentId AND ta.ToDate IS NULL AND ta.isDeleted = 0;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_STU_Promotion_Execute
      Purpose        : Previews eligibility holds (unpaid dues, detained status,
                       excess backlogs) or atomically executes bulk semester
                       promotion/detention/re-admission for StudentIds TVP
                       (FR-STU-03).
   2. Parameters     :
      - @FromYearId       | INT                   | INPUT  | Source AcademicYearId
      - @ToYearId         | INT                   | INPUT  | Target AcademicYearId
      - @ToSemesterNo     | TINYINT               | INPUT  | Target semester number
      - @ToSectionId      | INT NULL              | INPUT  | Optional target SectionId
      - @Outcome          | VARCHAR(15)           | INPUT  | Promoted / Detained / ReAdmitted
      - @MaxAllowedBacklogs | INT = 4             | INPUT  | Eligibility backlog threshold
      - @RequireClearDues | BIT = 1               | INPUT  | Block promotion if unpaid dues > 0
      - @PreviewOnly      | BIT = 0               | INPUT  | 1=dry-run preview, 0=commit
      - @Remarks          | NVARCHAR(500) NULL    | INPUT  | Promotion committee note
      - @StudentIds       | CMS.IdListType TVP    | INPUT  | Target StudentId list
      - @RequestingUserId | INT                   | INPUT  | Registrar UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Registrar username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:37:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:37:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Students (Read, Update)
      - CMS.StudentFeeDemands (Read)
      - CMS.Results (Read)
      - CMS.Promotions (Insert)
      - CMS.StudentEnrollments (Read, Insert, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_STU_Promotion_Execute
    @FromYearId         INT,
    @ToYearId           INT,
    @ToSemesterNo       TINYINT,
    @ToSectionId        INT = NULL,
    @Outcome            VARCHAR(15) = 'Promoted',
    @MaxAllowedBacklogs INT = 4,
    @RequireClearDues   BIT = 1,
    @PreviewOnly        BIT = 0,
    @AllowEarlyCompletion BIT = 0,
    @Remarks            NVARCHAR(500) = NULL,
    @StudentIds         CMS.IdListType READONLY,
    @RequestingUserId   INT,
    @ActingUserName     NVARCHAR(100) = N'anb',
    @CorrelationId      UNIQUEIDENTIFIER = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Outcome NOT IN ('Promoted','Detained','ReAdmitted','PassedOut')
        THROW 50004, 'Outcome must be Promoted, Detained, ReAdmitted, or PassedOut.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    DECLARE @Eval TABLE (
        StudentId          INT NOT NULL PRIMARY KEY,
        EnrolmentNo        NVARCHAR(30) NOT NULL,
        FullName           NVARCHAR(201) NOT NULL,
        FromSemesterNo     TINYINT NOT NULL,
        CurrentStatus      VARCHAR(15) NOT NULL,
        CurrentSectionId   INT NULL,
        DurationSemesters  TINYINT NOT NULL,
        OutstandingDues    DECIMAL(14,2) NOT NULL,
        LatestBacklogs     INT NOT NULL,
        IsEligible         BIT NOT NULL,
        HoldReason         NVARCHAR(300) NULL
    );

    INSERT INTO @Eval (StudentId, EnrolmentNo, FullName, FromSemesterNo, CurrentStatus, CurrentSectionId, DurationSemesters, OutstandingDues, LatestBacklogs, IsEligible, HoldReason)
    SELECT
        s.StudentId,
        s.EnrolmentNo,
        CONCAT(s.FirstName, N' ', s.LastName),
        s.CurrentSemesterNo,
        s.Status,
        s.SectionId,
        pr.DurationSemesters,
        COALESCE(dues.TotalDue, 0),
        COALESCE(res.BacklogCount, 0),
        CASE
            WHEN @Outcome = 'Detained' THEN 1
            WHEN @Outcome IN ('Promoted','PassedOut') AND s.Status <> 'Active' THEN 0
            WHEN @Outcome = 'Promoted' AND s.CurrentSemesterNo >= pr.DurationSemesters THEN 0
            WHEN @Outcome = 'PassedOut' AND @AllowEarlyCompletion = 0 AND s.CurrentSemesterNo < pr.DurationSemesters THEN 0
            WHEN @RequireClearDues = 1 AND COALESCE(dues.TotalDue, 0) > 0 THEN 0
            WHEN @Outcome = 'PassedOut' AND COALESCE(res.BacklogCount, 0) > 0 THEN 0
            WHEN COALESCE(res.BacklogCount, 0) > @MaxAllowedBacklogs THEN 0
            ELSE 1
        END,
        CASE
            WHEN @Outcome = 'Detained' THEN NULL
            WHEN @Outcome IN ('Promoted','PassedOut') AND s.Status <> 'Active' THEN CONCAT(N'Student status is ', s.Status)
            WHEN @Outcome = 'Promoted' AND s.CurrentSemesterNo >= pr.DurationSemesters THEN CONCAT(N'Final semester (', pr.DurationSemesters, N') reached — execute Graduate (PassedOut)')
            WHEN @Outcome = 'PassedOut' AND @AllowEarlyCompletion = 0 AND s.CurrentSemesterNo < pr.DurationSemesters THEN CONCAT(N'Must be in final semester ', pr.DurationSemesters, N' to graduate (currently Sem ', s.CurrentSemesterNo, N')')
            WHEN @RequireClearDues = 1 AND COALESCE(dues.TotalDue, 0) > 0 THEN CONCAT(N'Unpaid dues: INR ', COALESCE(dues.TotalDue, 0))
            WHEN @Outcome = 'PassedOut' AND COALESCE(res.BacklogCount, 0) > 0 THEN CONCAT(N'Pending backlogs: ', COALESCE(res.BacklogCount, 0), N' (must be 0 to graduate)')
            WHEN COALESCE(res.BacklogCount, 0) > @MaxAllowedBacklogs THEN CONCAT(N'Backlogs exceed limit: ', COALESCE(res.BacklogCount, 0))
            ELSE NULL
        END
    FROM @StudentIds ids
    JOIN CMS.Students s ON s.StudentId = ids.Id AND s.isDeleted = 0
    JOIN CMS.Programs pr ON pr.ProgramId = s.ProgramId
    OUTER APPLY (
        SELECT SUM(d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount) AS TotalDue
        FROM CMS.StudentFeeDemands d
        WHERE d.StudentId = s.StudentId AND d.Status IN ('Pending','Partial') AND d.isDeleted = 0
    ) dues
    OUTER APPLY (
        SELECT
            CASE
                WHEN EXISTS (SELECT 1 FROM CMS.StudentBacklogs sb0 WHERE sb0.StudentId = s.StudentId AND sb0.isDeleted = 0)
                    THEN (SELECT COUNT(1) FROM CMS.StudentBacklogs sb WHERE sb.StudentId = s.StudentId AND sb.Status IN ('Open','Registered') AND sb.isDeleted = 0)
                ELSE COALESCE((SELECT TOP (1) r.BacklogCount FROM CMS.Results r WHERE r.StudentId = s.StudentId AND r.isDeleted = 0 ORDER BY r.ResultId DESC), 0)
            END AS BacklogCount
    ) res;

    IF @PreviewOnly = 1
    BEGIN
        SELECT StudentId, EnrolmentNo, FullName, FromSemesterNo, CurrentStatus, OutstandingDues, LatestBacklogs, IsEligible, HoldReason
        FROM @Eval
        ORDER BY IsEligible ASC, EnrolmentNo ASC;
        RETURN;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO CMS.Promotions (
            TenantId,
            StudentId, FromSemesterNo, ToSemesterNo, AcademicYearId, Outcome, Remarks,
            createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            e.StudentId,
            e.FromSemesterNo,
            CASE WHEN @Outcome IN ('Detained','PassedOut') THEN e.FromSemesterNo ELSE @ToSemesterNo END,
            @ToYearId,
            @Outcome,
            @Remarks,
            @ActingUserName,
            @Now,
            COALESCE(@Remarks, CONCAT(N'Bulk ', @Outcome)),
            @CorrelationId
        FROM @Eval e
        WHERE e.IsEligible = 1;

        DECLARE @AffectedCount INT = @@ROWCOUNT;

        IF @Outcome NOT IN ('Detained','PassedOut') AND @ToSectionId IS NOT NULL
        BEGIN
            DECLARE @IncomingSecCount INT = (
                SELECT COUNT(1)
                FROM @Eval e
                WHERE e.IsEligible = 1
                  AND (e.CurrentSectionId IS NULL OR e.CurrentSectionId <> @ToSectionId)
            );
            IF @IncomingSecCount > 0
                EXEC CMS.usp_MST_CheckSectionCapacity
                    @TenantId = @TenantId,
                    @SectionId = @ToSectionId,
                    @AddingCount = @IncomingSecCount;
        END

        UPDATE s
        SET s.CurrentSemesterNo = CASE WHEN @Outcome IN ('Detained','PassedOut') THEN s.CurrentSemesterNo ELSE @ToSemesterNo END,
            s.SectionId         = CASE WHEN @Outcome = 'PassedOut' THEN s.SectionId ELSE COALESCE(@ToSectionId, s.SectionId) END,
            s.Status            = CASE WHEN @Outcome = 'Detained' THEN 'Detained' WHEN @Outcome = 'PassedOut' THEN 'PassedOut' ELSE 'Active' END,
            s.updatedBy         = @ActingUserName,
            s.updatedAt         = @Now,
            s.correlationId     = @CorrelationId,
            s.logs              = COALESCE(@Remarks, CASE WHEN @Outcome = 'PassedOut' THEN N'Program completed / Graduated' ELSE CONCAT(N'Bulk ', @Outcome, N' to Sem ', @ToSemesterNo) END)
        FROM CMS.Students s
        JOIN @Eval e ON e.StudentId = s.StudentId AND e.IsEligible = 1;

        IF @Outcome <> 'Detained'
        BEGIN
            UPDATE se
            SET se.Status = 'Completed', se.updatedBy = @ActingUserName, se.updatedAt = @Now, se.correlationId = @CorrelationId
            FROM CMS.StudentEnrollments se
            JOIN @Eval e ON e.StudentId = se.StudentId AND e.IsEligible = 1
            WHERE se.AcademicYearId = @FromYearId AND se.SemesterNo = e.FromSemesterNo AND se.isDeleted = 0;

            IF @Outcome <> 'PassedOut'
            BEGIN
                INSERT INTO CMS.StudentEnrollments (
                    TenantId,
                    StudentId, AcademicYearId, SemesterNo, SectionId, Status,
                    createdBy, createdAt, logs, correlationId
                )
                SELECT
                    @TenantId,
                    e.StudentId, @ToYearId, @ToSemesterNo, COALESCE(@ToSectionId, e.CurrentSectionId), 'Enrolled',
                    @ActingUserName, @Now, N'Promoted semester enrollment', @CorrelationId
                FROM @Eval e
                WHERE e.IsEligible = 1
                  AND COALESCE(@ToSectionId, e.CurrentSectionId) IS NOT NULL
                  AND NOT EXISTS (
                      SELECT 1 FROM CMS.StudentEnrollments se
                      WHERE se.StudentId = e.StudentId AND se.AcademicYearId = @ToYearId AND se.SemesterNo = @ToSemesterNo AND se.isDeleted = 0
                  );
            END
        END

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Promotions', CONCAT(@ToYearId, N'-SEM', @ToSemesterNo), 'Create', NULL,
            CONCAT(N'{"outcome":"', @Outcome, N'","processedCount":', @AffectedCount, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(@Remarks, N'Bulk semester promotion executed')
        );

        COMMIT TRANSACTION;

        SELECT StudentId, EnrolmentNo, FullName, FromSemesterNo, OutstandingDues, LatestBacklogs, IsEligible, HoldReason
        FROM @Eval
        ORDER BY IsEligible ASC, EnrolmentNo ASC;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_STU_ProfileUpdateRequest_Decide
      Purpose        : Approves or rejects a pending student/parent
                       ProfileUpdateRequest with RowVersion concurrency check,
                       applies approved field edits to Students/Guardians, and
                       logs AuditLog (FR-POR-04).
   2. Parameters     :
      - @RequestId        | INT                   | INPUT | Target RequestId
      - @Decision         | VARCHAR(20)           | INPUT | Approved or Rejected
      - @ReviewRemarks    | NVARCHAR(500) NULL    | INPUT | Remarks (required on Reject)
      - @RowVer           | BINARY(8) NULL        | INPUT | Optimistic concurrency token
      - @RequestingUserId | INT                   | INPUT | Registrar UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Registrar username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:37:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:37:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.ProfileUpdateRequests (Read, Update)
      - CMS.Students (Read, Update)
      - CMS.StudentGuardians (Read)
      - CMS.Guardians (Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_STU_ProfileUpdateRequest_Decide
    @RequestId        INT,
    @Decision         VARCHAR(20),
    @ReviewRemarks    NVARCHAR(500) = NULL,
    @RowVer           BINARY(8) = NULL,
    @RequestingUserId INT,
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
    IF @Decision NOT IN ('Approved','Rejected')
        THROW 50004, 'Decision must be Approved or Rejected.', 1;

    IF @Decision = 'Rejected' AND NULLIF(LTRIM(RTRIM(@ReviewRemarks)), N'') IS NULL
        THROW 50004, 'ReviewRemarks is required when rejecting a profile update request.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @StudentId INT;
    DECLARE @FieldName NVARCHAR(50);
    DECLARE @OldValue NVARCHAR(500);
    DECLARE @NewValue NVARCHAR(500);
    DECLARE @CurrStatus VARCHAR(20);
    DECLARE @CurrRowVer BINARY(8);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @StudentId  = r.StudentId,
            @FieldName  = r.FieldName,
            @OldValue   = r.OldValue,
            @NewValue   = r.NewValue,
            @CurrStatus = r.Status,
            @CurrRowVer = r.rowVersion
        FROM CMS.ProfileUpdateRequests r WITH (UPDLOCK, HOLDLOCK)
        WHERE r.RequestId = @RequestId AND r.isDeleted = 0;

        IF @CurrStatus IS NULL
            THROW 50001, 'ProfileUpdateRequest not found.', 1;

        IF @CurrStatus <> 'Pending'
            THROW 50004, 'ProfileUpdateRequest has already been decided.', 1;

        IF @RowVer IS NOT NULL AND @CurrRowVer <> @RowVer
            THROW 50009, 'Concurrency conflict on ProfileUpdateRequests.', 1;

        UPDATE CMS.ProfileUpdateRequests
        SET Status        = @Decision,
            ReviewedBy    = @RequestingUserId,
            ReviewedOn    = @Now,
            ReviewRemarks = @ReviewRemarks,
            updatedBy     = @ActingUserName,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = COALESCE(@ReviewRemarks, CONCAT(N'Request ', @Decision))
        WHERE RequestId = @RequestId;

        IF @Decision = 'Approved'
        BEGIN
            IF @FieldName = N'Mobile'
                UPDATE CMS.Students SET Mobile = @NewValue, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Updated via ProfileUpdateRequest' WHERE StudentId = @StudentId;
            ELSE IF @FieldName = N'Email'
                UPDATE CMS.Students SET Email = @NewValue, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Updated via ProfileUpdateRequest' WHERE StudentId = @StudentId;
            ELSE IF @FieldName = N'Address'
                UPDATE CMS.Students SET Address = @NewValue, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Updated via ProfileUpdateRequest' WHERE StudentId = @StudentId;
            ELSE IF @FieldName = N'PhotoPath'
                UPDATE CMS.Students SET PhotoPath = @NewValue, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Updated via ProfileUpdateRequest' WHERE StudentId = @StudentId;
            ELSE IF @FieldName IN (N'GuardianMobile', N'GuardianEmail')
            BEGIN
                DECLARE @PrimaryGuardianId INT = (
                    SELECT TOP (1) sg.GuardianId
                    FROM CMS.StudentGuardians sg
                    WHERE sg.StudentId = @StudentId AND sg.isDeleted = 0
                    ORDER BY sg.IsPrimary DESC, sg.GuardianId ASC
                );
                IF @PrimaryGuardianId IS NOT NULL
                BEGIN
                    UPDATE CMS.Guardians
                    SET Mobile        = CASE WHEN @FieldName = N'GuardianMobile' THEN @NewValue ELSE Mobile END,
                        Email         = CASE WHEN @FieldName = N'GuardianEmail'  THEN @NewValue ELSE Email END,
                        updatedBy     = @ActingUserName,
                        updatedAt     = @Now,
                        correlationId = @CorrelationId,
                        logs          = N'Updated via ProfileUpdateRequest'
                    WHERE GuardianId = @PrimaryGuardianId;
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
            N'ProfileUpdateRequests', CONVERT(NVARCHAR(50), @RequestId),
            CASE WHEN @Decision = 'Approved' THEN 'Approve' ELSE 'Reject' END,
            CONCAT(N'{"field":"', @FieldName, N'","value":"', COALESCE(@OldValue, N''), N'"}'),
            CONCAT(N'{"field":"', @FieldName, N'","value":"', @NewValue, N'","decision":"', @Decision, N'"}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(@ReviewRemarks, CONCAT(N'Profile update ', @Decision))
        );

        COMMIT TRANSACTION;

        -- Notify requesting student/parent of the decision
        DECLARE @ReqUserId INT;
        DECLARE @StuUserId INT;
        SELECT @ReqUserId = r.RequestedByUserId, @StuUserId = u.UserId
        FROM CMS.ProfileUpdateRequests r
        LEFT JOIN CMS.Users u ON u.LinkedEntityType = 'Student' AND u.LinkedEntityId = r.StudentId AND u.isDeleted = 0 AND u.IsActive = 1
        WHERE r.RequestId = @RequestId;

        INSERT INTO CMS.Notifications (TenantId, UserId, Channel, Title, [Message], DedupeKey, Status, createdBy, createdAt, logs, correlationId)
        SELECT DISTINCT
            @TenantId,
            target.UserId,
            'InApp',
            CONCAT(N'Request ', @Decision, N': ', @FieldName),
            LEFT(CONCAT(N'Your request to change ', @FieldName, N' to "', @NewValue, N'" was ', LOWER(@Decision), CASE WHEN NULLIF(LTRIM(RTRIM(@ReviewRemarks)), N'') IS NOT NULL THEN CONCAT(N' - Remarks: ', @ReviewRemarks) ELSE N'' END), 1000),
            CONCAT(N'PUR-DEC:', @RequestId, N':', target.UserId),
            'Sent',
            @ActingUserName,
            @Now,
            N'Profile update decision notification',
            @CorrelationId
        FROM (VALUES (@ReqUserId), (@StuUserId)) AS target(UserId)
        WHERE target.UserId IS NOT NULL;

        -- Mark admin request notifications for this item as read
        UPDATE CMS.Notifications
        SET ReadOn = COALESCE(ReadOn, @Now), updatedBy = @ActingUserName, updatedAt = @Now
        WHERE DedupeKey LIKE CONCAT(N'PUR:', @RequestId, N':%') AND isDeleted = 0;

        SELECT RequestId, StudentId, FieldName, Status, ReviewedBy, ReviewedOn, ReviewRemarks, rowVersion
        FROM CMS.ProfileUpdateRequests
        WHERE RequestId = @RequestId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_STU_Student_UpsertAndStatus
      Purpose        : Supports manual/lateral Student creation (using
                       CMS.Seq_EnrolmentNo + StudentEnrollments), master profile
                       updates (RowVersion checked), and lifecycle status changes
                       with AuditLog (FR-STU-01/04).
   2. Parameters     :
      - @Action            | VARCHAR(15)           | INPUT  | Create / Update / UpdateStatus
      - @StudentId         | INT NULL OUTPUT       | IN/OUT | StudentId PK
      - @RollNo            | NVARCHAR(30) NULL     | INPUT  | Class/exam roll number
      - @FirstName         | NVARCHAR(100) NULL    | INPUT  | First name
      - @LastName          | NVARCHAR(100) NULL    | INPUT  | Last name
      - @DOB               | DATE NULL             | INPUT  | Date of birth
      - @Gender            | VARCHAR(15) NULL      | INPUT  | Gender
      - @Email             | NVARCHAR(200) NULL    | INPUT  | Email
      - @Mobile            | NVARCHAR(20) NULL     | INPUT  | Mobile
      - @Address           | NVARCHAR(500) NULL    | INPUT  | Address
      - @ProgramId         | INT NULL              | INPUT  | ProgramId
      - @BatchId           | INT NULL              | INPUT  | BatchId
      - @SectionId         | INT NULL              | INPUT  | SectionId
      - @CurrentSemesterNo | TINYINT NULL          | INPUT  | Current semester
      - @AcademicYearId    | INT NULL              | INPUT  | AcademicYearId for enrollment
      - @AdmissionDate     | DATE NULL             | INPUT  | Admission date
      - @Status            | VARCHAR(15) NULL      | INPUT  | Active/Detained/Transferred/Dropped/PassedOut
      - @RowVer            | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @RequestingUserId  | INT                   | INPUT  | Registrar UserId
      - @ActingUserName    | NVARCHAR(100)         | INPUT  | Registrar username
      - @CorrelationId     | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @Logs              | NVARCHAR(MAX) NULL    | INPUT  | Change notes/remarks
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:37:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:37:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Students (Read, Insert, Update)
      - CMS.StudentEnrollments (Insert)
      - CMS.AcademicYears (Read)
      - CMS.AuditLog (Insert)
      - CMS.Seq_EnrolmentNo (Sequence)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_STU_Student_UpsertAndStatus
    @Action                  VARCHAR(15),
    @StudentId               INT = NULL OUTPUT,
    @EnrolmentNo             NVARCHAR(30) = NULL OUTPUT,
    @RollNo                  NVARCHAR(30) = NULL,
    @FirstName               NVARCHAR(100) = NULL,
    @LastName                NVARCHAR(100) = NULL,
    @DOB                     DATE = NULL,
    @Gender                  VARCHAR(15) = NULL,
    @Email                   NVARCHAR(200) = NULL,
    @Mobile                  NVARCHAR(20) = NULL,
    @Address                 NVARCHAR(500) = NULL,
    @ProgramId               INT = NULL,
    @BatchId                 INT = NULL,
    @SectionId               INT = NULL,
    @CurrentSemesterNo       TINYINT = 1,
    @AcademicYearId          INT = NULL,
    @AdmissionDate           DATE = NULL,
    @Status                  VARCHAR(15) = 'Active',
    @CreatePortalLogin       BIT = 1,
    @PortalUserName          NVARCHAR(100) = NULL,
    @StudentTempPasswordHash NVARCHAR(255) = NULL,
    @TempPasswordPlain       NVARCHAR(255) = NULL,
    @RowVer                  BINARY(8) = NULL,
    @RequestingUserId        INT,
    @ActingUserName          NVARCHAR(100) = N'anb',
    @CorrelationId           UNIQUEIDENTIFIER = NULL,
    @Logs                    NVARCHAR(MAX) = NULL,
    @TenantId                INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @OldJson NVARCHAR(MAX) = NULL;
    DECLARE @NewJson NVARCHAR(MAX) = NULL;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Create'
        BEGIN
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

            IF NOT EXISTS (SELECT 1 FROM CMS.Programs WHERE ProgramId = @ProgramId AND TenantId = @TenantId AND isDeleted = 0)
                THROW 50001, 'Program not found.', 1;

            IF NOT EXISTS (SELECT 1 FROM CMS.Batches WHERE BatchId = @BatchId AND ProgramId = @ProgramId AND TenantId = @TenantId AND isDeleted = 0)
                THROW 50001, 'Batch not found for selected Program.', 1;

            IF @SectionId IS NOT NULL
            BEGIN
                IF NOT EXISTS (SELECT 1 FROM CMS.Sections WHERE SectionId = @SectionId AND ProgramId = @ProgramId AND TenantId = @TenantId AND isDeleted = 0)
                    THROW 50004, 'Selected Section does not belong to the chosen Program.', 1;

                EXEC CMS.usp_MST_CheckSectionCapacity
                    @TenantId = @TenantId,
                    @SectionId = @SectionId,
                    @AddingCount = 1;
            END

            IF EXISTS (SELECT 1 FROM CMS.Students WHERE Email = @Email AND TenantId = @TenantId AND isDeleted = 0)
                THROW 50002, 'A student with this email already exists in this college.', 1;

            IF @AcademicYearId IS NULL
                SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE TenantId = @TenantId AND IsActive = 1 AND isDeleted = 0;

            IF @AcademicYearId IS NULL
                SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE TenantId = @TenantId AND isDeleted = 0 ORDER BY AcademicYearId DESC;

            DECLARE @YearStart INT = (SELECT YEAR(StartDate) FROM CMS.AcademicYears WHERE AcademicYearId = @AcademicYearId);
            DECLARE @SeqVal BIGINT;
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
                EnrolmentNo, RollNo, FirstName, LastName, DOB, Gender, Email, Mobile, Address,
                ProgramId, BatchId, SectionId, CurrentSemesterNo, Status, AdmissionDate, ConsentGivenOn,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @EnrolmentNo, NULLIF(LTRIM(RTRIM(@RollNo)), N''), @FirstName, @LastName, @DOB, @Gender, @Email, @Mobile, @Address,
                @ProgramId, @BatchId, @SectionId, @CurrentSemesterNo, 'Active', COALESCE(@AdmissionDate, CAST(@Now AS DATE)), @Now,
                @ActingUserName, @Now, COALESCE(@Logs, N'Direct student created'), @CorrelationId
            );
            SET @StudentId = SCOPE_IDENTITY();

            IF @SectionId IS NOT NULL AND @AcademicYearId IS NOT NULL
            BEGIN
                INSERT INTO CMS.StudentEnrollments (TenantId, StudentId, AcademicYearId, SemesterNo, SectionId, Status, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @StudentId, @AcademicYearId, @CurrentSemesterNo, @SectionId, 'Enrolled', @ActingUserName, @Now, N'Direct initial enrollment', @CorrelationId);
            END

            IF @CreatePortalLogin = 1 AND @StudentTempPasswordHash IS NOT NULL
            BEGIN
                DECLARE @EffectivePortalUser NVARCHAR(100) = COALESCE(NULLIF(LTRIM(RTRIM(@PortalUserName)), N''), @EnrolmentNo);
                IF EXISTS (SELECT 1 FROM CMS.Users WHERE UserName = @EffectivePortalUser AND TenantId = @TenantId AND isDeleted = 0)
                    THROW 50002, 'Portal username already exists in this college.', 1;

                INSERT INTO CMS.Users (
                    TenantId, UserName, Email, PasswordHash, IssuedTempPassword, MustChangePassword, IsActive,
                    LinkedEntityType, LinkedEntityId, createdBy, createdAt, logs, correlationId
                )
                VALUES (
                    @TenantId,
                    @EffectivePortalUser,
                    CASE WHEN EXISTS (SELECT 1 FROM CMS.Users WHERE Email = @Email AND TenantId = @TenantId AND isDeleted = 0) THEN NULL ELSE @Email END,
                    @StudentTempPasswordHash, NULLIF(@TempPasswordPlain, N''), 0, 1,
                    'Student', @StudentId, @ActingUserName, @Now, N'Student portal account auto-provisioned', @CorrelationId
                );
                DECLARE @NewStuUserId INT = SCOPE_IDENTITY();
                DECLARE @StuRoleId INT = (SELECT TOP (1) RoleId FROM CMS.Roles WHERE RoleCode = 'STU' AND TenantId = @TenantId AND isDeleted = 0);
                IF @StuRoleId IS NOT NULL
                BEGIN
                    INSERT INTO CMS.UserRoles (TenantId, UserId, RoleId, createdBy, createdAt, logs, correlationId)
                    VALUES (@TenantId, @NewStuUserId, @StuRoleId, @ActingUserName, @Now, N'Student role auto-assigned', @CorrelationId);
                END
            END
        END
        ELSE IF @Action = 'Update'
        BEGIN
            SELECT @OldJson = (SELECT StudentId, RollNo, FirstName, LastName, Email, Mobile, Address, ProgramId, BatchId, SectionId, CurrentSemesterNo FROM CMS.Students WHERE StudentId = @StudentId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            IF @OldJson IS NULL THROW 50001, 'Student not found.', 1;

            IF @SectionId IS NOT NULL
                EXEC CMS.usp_MST_CheckSectionCapacity
                    @TenantId = @TenantId,
                    @SectionId = @SectionId,
                    @AddingCount = 1,
                    @ExcludeStudentId = @StudentId;

            UPDATE CMS.Students
            SET RollNo            = @RollNo,
                FirstName         = COALESCE(@FirstName, FirstName),
                LastName          = COALESCE(@LastName, LastName),
                DOB               = COALESCE(@DOB, DOB),
                Gender            = COALESCE(@Gender, Gender),
                Email             = COALESCE(@Email, Email),
                Mobile            = COALESCE(@Mobile, Mobile),
                Address           = COALESCE(@Address, Address),
                ProgramId         = COALESCE(@ProgramId, ProgramId),
                BatchId           = COALESCE(@BatchId, BatchId),
                SectionId         = @SectionId,
                CurrentSemesterNo = COALESCE(@CurrentSemesterNo, CurrentSemesterNo),
                updatedBy         = @ActingUserName,
                updatedAt         = @Now,
                correlationId     = @CorrelationId,
                logs              = COALESCE(@Logs, N'Student profile updated')
            WHERE StudentId = @StudentId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);

            IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on Students.', 1;
        END
        ELSE IF @Action IN ('UpdateStatus', 'ChangeStatus')
        BEGIN
            IF @Status NOT IN ('Active','Detained','Transferred','Dropped','PassedOut')
                THROW 50004, 'Invalid student lifecycle status.', 1;

            SELECT @OldJson = (SELECT StudentId, Status, active FROM CMS.Students WHERE StudentId = @StudentId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            IF @OldJson IS NULL THROW 50001, 'Student not found.', 1;

            UPDATE CMS.Students
            SET Status        = @Status,
                active        = CASE WHEN @Status IN ('Transferred','Dropped','PassedOut') THEN 0 ELSE 1 END,
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = COALESCE(@Logs, CONCAT(N'Status updated to ', @Status))
            WHERE StudentId = @StudentId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);

            IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on Students.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported Student action.', 1;

        SELECT @NewJson = (SELECT StudentId, EnrolmentNo, FirstName, LastName, Status, SectionId, CurrentSemesterNo FROM CMS.Students WHERE StudentId = @StudentId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Students', CONVERT(NVARCHAR(50), @StudentId), CASE WHEN @Action = 'Create' THEN 'Create' ELSE 'Update' END, @OldJson, @NewJson, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, COALESCE(@Logs, CONCAT(N'Student ', @Action)));

        COMMIT TRANSACTION;

        SELECT StudentId, EnrolmentNo, FirstName, LastName, Status, CurrentSemesterNo, rowVersion
        FROM CMS.Students WHERE StudentId = @StudentId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_STU_Guardian_Link
      Purpose        : Lists, creates/links, or unlinks Guardians for a Student
                       with optional portal UserId linkage and AuditLog.
   2. Parameters     :
      - @Action           | VARCHAR(15)           | INPUT | List / AddOrLink / Unlink
      - @StudentId        | INT                   | INPUT | Target StudentId
      - @GuardianId       | INT NULL              | INPUT | Existing GuardianId (optional)
      - @Name             | NVARCHAR(150) NULL    | INPUT | Guardian full name
      - @Relation         | VARCHAR(30) NULL      | INPUT | Father/Mother/Guardian
      - @Mobile           | NVARCHAR(20) NULL     | INPUT | Guardian mobile
      - @Email            | NVARCHAR(200) NULL    | INPUT | Guardian email
      - @Occupation       | NVARCHAR(100) NULL    | INPUT | Guardian occupation
      - @GuardianUserId   | INT NULL              | INPUT | Optional portal UserId
      - @IsPrimary        | BIT = 0               | INPUT | Primary guardian flag
      - @RequestingUserId | INT                   | INPUT | Registrar UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Registrar username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:37:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:37:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Guardians (Read, Insert, Update)
      - CMS.StudentGuardians (Read, Insert, Update)
      - CMS.Students (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_STU_Guardian_Link
    @Action           VARCHAR(15),
    @StudentId        INT,
    @GuardianId       INT = NULL,
    @Name             NVARCHAR(150) = NULL,
    @Relation         VARCHAR(30) = NULL,
    @Mobile           NVARCHAR(20) = NULL,
    @Email            NVARCHAR(200) = NULL,
    @Occupation       NVARCHAR(100) = NULL,
    @GuardianUserId   INT = NULL,
    @IsPrimary        BIT = 0,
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
        SELECT g.GuardianId, g.Name, g.Relation, g.Mobile, g.Email, g.Occupation, g.UserId, sg.IsPrimary
        FROM CMS.StudentGuardians sg
        JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
        WHERE sg.StudentId = @StudentId AND sg.isDeleted = 0 AND g.isDeleted = 0
        ORDER BY sg.IsPrimary DESC, g.GuardianId ASC;
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM CMS.Students WHERE StudentId = @StudentId AND isDeleted = 0)
        THROW 50001, 'Student not found.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'AddOrLink'
        BEGIN
            IF @GuardianId IS NULL
            BEGIN
                INSERT INTO CMS.Guardians (TenantId, Name, Relation, Mobile, Email, Occupation, UserId, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @Name, @Relation, @Mobile, @Email, @Occupation, @GuardianUserId, @ActingUserName, @Now, N'Guardian created', @CorrelationId);
                SET @GuardianId = SCOPE_IDENTITY();
            END

            IF @IsPrimary = 1
            BEGIN
                UPDATE CMS.StudentGuardians
                SET IsPrimary = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
                WHERE StudentId = @StudentId AND isDeleted = 0;
            END

            IF EXISTS (SELECT 1 FROM CMS.StudentGuardians WHERE StudentId = @StudentId AND GuardianId = @GuardianId)
            BEGIN
                UPDATE CMS.StudentGuardians
                SET IsPrimary = @IsPrimary, isDeleted = 0, active = 1, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Guardian re-linked'
                WHERE StudentId = @StudentId AND GuardianId = @GuardianId;
            END
            ELSE
            BEGIN
                INSERT INTO CMS.StudentGuardians (TenantId, StudentId, GuardianId, IsPrimary, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @StudentId, @GuardianId, @IsPrimary, @ActingUserName, @Now, N'Guardian linked to student', @CorrelationId);
            END
        END
        ELSE IF @Action = 'Unlink'
        BEGIN
            UPDATE CMS.StudentGuardians
            SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Guardian unlinked'
            WHERE StudentId = @StudentId AND GuardianId = @GuardianId AND isDeleted = 0;
        END
        ELSE
            THROW 50004, 'Unsupported Guardian action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'StudentGuardians', CONCAT(@StudentId, N'-', @GuardianId), CASE WHEN @Action = 'Unlink' THEN 'Delete' ELSE 'Update' END, NULL,
                CONCAT(N'{"studentId":', @StudentId, N',"guardianId":', @GuardianId, N',"isPrimary":', @IsPrimary, N'}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Guardian ', @Action));

        COMMIT TRANSACTION;

        SELECT @GuardianId AS GuardianId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_STU_Document_Manage
      Purpose        : Inserts, retrieves, lists, or soft-deletes Student
                       documents (<= 2 MB) with AuditLog tracking (FR-STU-01).
   2. Parameters     :
      - @Action            | VARCHAR(20)           | INPUT  | Insert / GetById / List / Delete
      - @StudentDocumentId | INT NULL OUTPUT       | IN/OUT | StudentDocumentId PK
      - @StudentId         | INT NULL              | INPUT  | Target StudentId
      - @DocType           | VARCHAR(30) NULL      | INPUT  | Document type
      - @FileName          | NVARCHAR(255) NULL    | INPUT  | Sanitized original file name
      - @StoredPath        | NVARCHAR(500) NULL    | INPUT  | Out-of-web-root file path
      - @MimeType          | VARCHAR(80) NULL      | INPUT  | Verified MIME type
      - @SizeBytes         | INT NULL              | INPUT  | File byte size (1..2097152)
      - @RequestingUserId  | INT NULL              | INPUT  | Caller UserId
      - @ActingUserName    | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId     | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:37:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:37:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.StudentDocuments (Read, Insert, Update)
      - CMS.Students (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_STU_Document_Manage
    @Action            VARCHAR(20),
    @StudentDocumentId INT = NULL OUTPUT,
    @StudentId         INT = NULL,
    @DocType           VARCHAR(30) = NULL,
    @FileName          NVARCHAR(255) = NULL,
    @StoredPath        NVARCHAR(500) = NULL,
    @MimeType          VARCHAR(80) = NULL,
    @SizeBytes         INT = NULL,
    @RequestingUserId  INT = NULL,
    @ActingUserName    NVARCHAR(100) = N'anb',
    @CorrelationId     UNIQUEIDENTIFIER = NULL,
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
        SELECT StudentDocumentId, StudentId, DocType, FileName, StoredPath, MimeType, SizeBytes, createdAt
        FROM CMS.StudentDocuments
        WHERE StudentId = @StudentId AND isDeleted = 0
        ORDER BY StudentDocumentId DESC;
        RETURN;
    END

    IF @Action = 'GetById'
    BEGIN
        SELECT StudentDocumentId, StudentId, DocType, FileName, StoredPath, MimeType, SizeBytes, createdAt
        FROM CMS.StudentDocuments
        WHERE StudentDocumentId = @StudentDocumentId AND isDeleted = 0;
        RETURN;
    END

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Insert'
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM CMS.Students WHERE StudentId = @StudentId AND isDeleted = 0)
                THROW 50001, 'Student not found.', 1;

            IF @SizeBytes IS NULL OR @SizeBytes <= 0 OR @SizeBytes > 2097152
                THROW 50004, 'Document size must be between 1 byte and 2 MB.', 1;

            INSERT INTO CMS.StudentDocuments (
                TenantId,
                StudentId, DocType, FileName, StoredPath, MimeType, SizeBytes,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @StudentId, @DocType, @FileName, @StoredPath, @MimeType, @SizeBytes,
                @ActingUserName, @Now, N'Student document uploaded', @CorrelationId
            );
            SET @StudentDocumentId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'Delete'
        BEGIN
            UPDATE CMS.StudentDocuments
            SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now,
                logs = N'Student document soft-deleted', correlationId = @CorrelationId
            WHERE StudentDocumentId = @StudentDocumentId AND isDeleted = 0;

            IF @@ROWCOUNT = 0 THROW 50001, 'StudentDocument not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported StudentDocument action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'StudentDocuments', CONVERT(NVARCHAR(50), @StudentDocumentId), CASE WHEN @Action = 'Insert' THEN 'Create' ELSE 'Delete' END, NULL,
                CONCAT(N'{"studentId":', COALESCE(@StudentId, 0), N',"docType":"', COALESCE(@DocType, N''), N'"}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Student document ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_STU_ProfileUpdateRequest_SubmitList
      Purpose        : Submits a student/parent profile change request (with
                       automatic OldValue snapshot & ownership verification) or
                       lists requests by student or registrar queue (FR-POR-04).
   2. Parameters     :
      - @Action            | VARCHAR(20)           | INPUT  | Submit / ListByStudent / ListQueue
      - @StudentId         | INT NULL              | INPUT  | Target StudentId
      - @FieldName         | NVARCHAR(50) NULL     | INPUT  | Mobile/Email/Address/PhotoPath/GuardianMobile/GuardianEmail
      - @NewValue          | NVARCHAR(500) NULL    | INPUT  | Requested new value
      - @SupportingDocPath | NVARCHAR(500) NULL    | INPUT  | Optional proof attachment path
      - @Reason            | NVARCHAR(500) NULL    | INPUT  | Reason for change
      - @StatusFilter      | VARCHAR(20) NULL      | INPUT  | Queue status filter (Pending, etc.)
      - @RequestingUserId  | INT                   | INPUT  | Authenticated caller UserId
      - @RequestingRole    | VARCHAR(10)           | INPUT  | Authenticated caller RoleCode
      - @ActingUserName    | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId     | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @PageNo            | INT = 1               | INPUT  | 1-based page number
      - @PageSize          | INT = 20              | INPUT  | Page size
      - @TotalCount        | INT OUTPUT            | OUTPUT | Total matching queue items
      - @RequestId         | INT OUTPUT            | OUTPUT | Created RequestId on Submit
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:37:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:37:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.ProfileUpdateRequests (Read, Insert)
      - CMS.Students (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE CMS.usp_STU_ProfileUpdateRequest_SubmitList
    @Action            VARCHAR(20),
    @StudentId         INT = NULL,
    @FieldName         NVARCHAR(50) = NULL,
    @NewValue          NVARCHAR(500) = NULL,
    @SupportingDocPath NVARCHAR(500) = NULL,
    @Reason            NVARCHAR(500) = NULL,
    @StatusFilter      VARCHAR(20) = 'Pending',
    @RequestingUserId  INT,
    @RequestingRole    VARCHAR(10),
    @ActingUserName    NVARCHAR(100) = N'anb',
    @CorrelationId     UNIQUEIDENTIFIER = NULL,
    @PageNo            INT = 1,
    @PageSize          INT = 20,
    @TotalCount        INT = 0 OUTPUT,
    @RequestId         INT = NULL OUTPUT,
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

    IF @Action = 'ListQueue'
    BEGIN
        SELECT @TotalCount = COUNT(1)
        FROM CMS.ProfileUpdateRequests r
        WHERE r.isDeleted = 0
          AND (@StatusFilter IS NULL OR r.Status = @StatusFilter);

        SELECT
            r.RequestId, r.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            r.RequestedByUserId, r.FieldName, r.OldValue, r.NewValue, r.SupportingDocPath,
            r.Reason, r.Status, r.ReviewedBy, r.ReviewedOn, r.ReviewRemarks, r.createdAt, r.rowVersion
        FROM CMS.ProfileUpdateRequests r
        JOIN CMS.Students s ON s.StudentId = r.StudentId
        WHERE r.isDeleted = 0
          AND (@StatusFilter IS NULL OR r.Status = @StatusFilter)
        ORDER BY r.createdAt ASC, r.RequestId ASC
        OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        RETURN;
    END

    IF @Action = 'Delete'
    BEGIN
        IF @RequestId IS NULL OR @RequestId <= 0
            THROW 50004, 'RequestId is required.', 1;

        DECLARE @DelStudentId INT;
        DECLARE @DelRequestedBy INT;
        DECLARE @DelStatus VARCHAR(20);
        SELECT @DelStudentId = r.StudentId, @DelRequestedBy = r.RequestedByUserId, @DelStatus = r.Status
        FROM CMS.ProfileUpdateRequests r
        WHERE r.RequestId = @RequestId AND r.isDeleted = 0;

        IF @DelStatus IS NULL
            THROW 50001, 'Profile update request not found.', 1;

        DECLARE @DelLinkedStuId INT = (
            SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND LinkedEntityType = 'Student' AND isDeleted = 0
        );
        IF NOT (
            @RequestingRole IN ('SA','RG')
            OR @DelRequestedBy = @RequestingUserId
            OR (@RequestingRole = 'STU' AND @DelStudentId = @DelLinkedStuId)
            OR (@RequestingRole = 'PAR' AND EXISTS (
                SELECT 1 FROM CMS.StudentGuardians sg
                JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
                WHERE sg.StudentId = @DelStudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
            ))
        )
            THROW 50003, 'Forbidden: cannot delete this profile update request.', 1;

        IF @DelStatus <> 'Pending'
            THROW 50004, 'Only Pending requests can be deleted.', 1;

        DECLARE @DelNow DATETIME2(0) = SYSUTCDATETIME();
        UPDATE CMS.ProfileUpdateRequests
        SET isDeleted = 1, updatedBy = @ActingUserName, updatedAt = @DelNow, logs = N'Deleted by requester'
        WHERE RequestId = @RequestId AND isDeleted = 0;

        -- Remove pending approval notifications from admin bell/list automatically
        UPDATE CMS.Notifications
        SET isDeleted = 1, updatedBy = @ActingUserName, updatedAt = @DelNow, logs = N'Profile update request cancelled'
        WHERE DedupeKey LIKE CONCAT(N'PUR:', @RequestId, N':%') AND isDeleted = 0;

        RETURN;
    END

    IF @StudentId IS NULL
        THROW 50004, 'StudentId is required.', 1;

    DECLARE @LinkedStudentId INT = (
        SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND LinkedEntityType = 'Student' AND isDeleted = 0
    );

    IF NOT (
        @RequestingRole IN ('SA','RG')
        OR (@RequestingRole = 'STU' AND @StudentId = @LinkedStudentId)
        OR (@RequestingRole = 'PAR' AND EXISTS (
            SELECT 1 FROM CMS.StudentGuardians sg
            JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
            WHERE sg.StudentId = @StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
        ))
    )
        THROW 50003, 'Forbidden: cannot access profile update requests for this student.', 1;

    IF @Action = 'ListByStudent'
    BEGIN
        SELECT @TotalCount = COUNT(1)
        FROM CMS.ProfileUpdateRequests
        WHERE StudentId = @StudentId AND isDeleted = 0;

        SELECT
            RequestId, StudentId, RequestedByUserId, FieldName, OldValue, NewValue,
            SupportingDocPath, Reason, Status, ReviewedBy, ReviewedOn, ReviewRemarks, createdAt, rowVersion
        FROM CMS.ProfileUpdateRequests
        WHERE StudentId = @StudentId AND isDeleted = 0
        ORDER BY createdAt DESC, RequestId DESC;
        RETURN;
    END

    IF @Action <> 'Submit'
        THROW 50004, 'Unsupported ProfileUpdateRequest action.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @OldValue NVARCHAR(500);

    SELECT @OldValue = CASE
        WHEN @FieldName = N'Mobile'    THEN s.Mobile
        WHEN @FieldName = N'Email'     THEN s.Email
        WHEN @FieldName = N'Address'   THEN s.Address
        WHEN @FieldName = N'PhotoPath' THEN s.PhotoPath
        ELSE NULL
    END
    FROM CMS.Students s
    WHERE s.StudentId = @StudentId AND s.isDeleted = 0;

    IF @FieldName IN (N'GuardianMobile', N'GuardianEmail')
    BEGIN
        SELECT TOP (1) @OldValue = CASE WHEN @FieldName = N'GuardianMobile' THEN g.Mobile ELSE g.Email END
        FROM CMS.StudentGuardians sg
        JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
        WHERE sg.StudentId = @StudentId AND sg.isDeleted = 0 AND g.isDeleted = 0
        ORDER BY sg.IsPrimary DESC, g.GuardianId ASC;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO CMS.ProfileUpdateRequests (
            TenantId,
            StudentId, RequestedByUserId, FieldName, OldValue, NewValue,
            SupportingDocPath, Reason, Status, createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @StudentId, @RequestingUserId, @FieldName, @OldValue, @NewValue,
            @SupportingDocPath, @Reason, 'Pending', @ActingUserName, @Now,
            N'Profile update request submitted', @CorrelationId
        );
        SET @RequestId = SCOPE_IDENTITY();

        DECLARE @StuLabel NVARCHAR(200);
        SELECT @StuLabel = CONCAT(s.FirstName, N' ', s.LastName, N' (', s.EnrolmentNo, N')')
        FROM CMS.Students s
        WHERE s.StudentId = @StudentId AND s.isDeleted = 0;

        INSERT INTO CMS.Notifications (TenantId, UserId, Channel, Title, [Message], DedupeKey, Status, createdBy, createdAt, logs, correlationId)
        SELECT DISTINCT
            @TenantId,
            u.UserId,
            'InApp',
            CONCAT(N'Approval Request: ', @FieldName),
            LEFT(CONCAT(COALESCE(@StuLabel, N'A student'), N' requested to change ', @FieldName, N' to "', @NewValue, N'"', CASE WHEN NULLIF(LTRIM(RTRIM(@Reason)), N'') IS NOT NULL THEN CONCAT(N' - Reason: ', @Reason) ELSE N'' END), 1000),
            CONCAT(N'PUR:', @RequestId, N':', u.UserId),
            'Sent',
            @ActingUserName,
            @Now,
            N'Student profile update request notification',
            @CorrelationId
        FROM CMS.Users u
        JOIN CMS.UserRoles ur ON ur.UserId = u.UserId AND ur.isDeleted = 0
        JOIN CMS.Roles r ON r.RoleId = ur.RoleId AND r.isDeleted = 0
        WHERE u.TenantId = @TenantId
          AND u.IsActive = 1
          AND u.isDeleted = 0
          AND r.RoleCode IN ('SA', 'RG', 'MG');

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'ProfileUpdateRequests', CONVERT(NVARCHAR(50), @RequestId), 'Create', NULL,
                CONCAT(N'{"studentId":', @StudentId, N',"field":"', @FieldName, N'"}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Profile update requested');

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
