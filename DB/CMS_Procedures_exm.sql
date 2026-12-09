/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_exm.sql
   Purpose     : Examinations & Results stored procedures (ExamTypes, Exams,
                 ExamSchedules, HallTickets eligibility & generation, Bulk TVP
                 Marks entry/lock/approval, Revaluations, SGPA/CGPA Result
                 Processing, Result Publication, and Exam Analytics) under CMS.
   Standards   :
     - Schema: CMS (CMS.usp_EXM_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 14:48:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 14:48:00 IST (anb) - Initial EXM procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_EXM_HallTicket_Generate
      Purpose        : Evaluates attendance (>=75% or condoned) and fee-due
                       eligibility for students in an Exam, issues HallTickets
                       via CMS.Seq_HallTicketNo for eligible students, records
                       withheld reasons for ineligible students, and logs AuditLog.
   2. Parameters     :
      - @ExamId               | INT                   | INPUT | Target ExamId
      - @ProgramId            | INT NULL              | INPUT | Optional ProgramId override
      - @RequireClearDues     | BIT = 1               | INPUT | Block if unpaid dues > 0
      - @RequireMinAttendance | BIT = 1               | INPUT | Block if attendance < threshold
      - @MinAttendancePercent | DECIMAL(5,2) = 75.00  | INPUT | Attendance threshold %
      - @RequestingUserId     | INT                   | INPUT | Exam Controller UserId
      - @ActingUserName       | NVARCHAR(100)         | INPUT | Acting username
      - @CorrelationId        | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:48:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:48:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Exams (Read)
      - CMS.AcademicYears (Read)
      - CMS.Students (Read)
      - CMS.StudentFeeDemands (Read)
      - CMS.AttendanceDetails (Read)
      - CMS.AttendanceSessions (Read)
      - CMS.AttendanceCondonations (Read)
      - CMS.HallTickets (Read, Insert, Update)
      - CMS.AuditLog (Insert)
      - CMS.Seq_HallTicketNo (Sequence)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_HallTicket_Generate
    @ExamId               INT,
    @ProgramId            INT = NULL,
    @RequireClearDues     BIT = 1,
    @RequireMinAttendance BIT = 1,
    @MinAttendancePercent DECIMAL(5,2) = 75.00,
    @RequestingUserId     INT,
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
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @AcademicYearId INT;
    DECLARE @SemesterNo TINYINT;
    DECLARE @ExamProgramId INT;
    DECLARE @YearStart INT;

    SELECT
        @AcademicYearId = e.AcademicYearId,
        @SemesterNo     = e.SemesterNo,
        @ExamProgramId  = e.ProgramId,
        @YearStart      = YEAR(ay.StartDate)
    FROM CMS.Exams e
    JOIN CMS.AcademicYears ay ON ay.AcademicYearId = e.AcademicYearId
    WHERE e.ExamId = @ExamId AND e.isDeleted = 0;

    IF @ExamProgramId IS NULL
        THROW 50001, 'Exam not found.', 1;

    IF @ProgramId IS NULL SET @ProgramId = @ExamProgramId;

    DECLARE @Candidates TABLE (
        StudentId      INT NOT NULL PRIMARY KEY,
        IsEligible     BIT NOT NULL,
        WithheldReason NVARCHAR(300) NULL
    );

    INSERT INTO @Candidates (StudentId, IsEligible, WithheldReason)
    SELECT
        s.StudentId,
        CASE
            WHEN s.Status <> 'Active' THEN 0
            WHEN @RequireClearDues = 1 AND COALESCE(dues.TotalDue, 0) > 0 THEN 0
            WHEN @RequireMinAttendance = 1 AND att.TotalSessions > 0 AND COALESCE(cond.CondonedPercent, att.AttPct) < @MinAttendancePercent THEN 0
            ELSE 1
        END,
        CASE
            WHEN s.Status <> 'Active' THEN CONCAT(N'Student status is ', s.Status)
            WHEN @RequireClearDues = 1 AND COALESCE(dues.TotalDue, 0) > 0 THEN CONCAT(N'Pending fee dues: INR ', COALESCE(dues.TotalDue, 0))
            WHEN @RequireMinAttendance = 1 AND att.TotalSessions > 0 AND COALESCE(cond.CondonedPercent, att.AttPct) < @MinAttendancePercent THEN CONCAT(N'Attendance shortage: ', att.AttPct, N'% (< ', @MinAttendancePercent, N'%)')
            ELSE NULL
        END
    FROM CMS.Students s
    OUTER APPLY (
        SELECT SUM(d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount) AS TotalDue
        FROM CMS.StudentFeeDemands d
        WHERE d.StudentId = s.StudentId AND d.Status IN ('Pending','Partial') AND d.isDeleted = 0
    ) dues
    OUTER APPLY (
        SELECT
            COUNT(ad.SessionId) AS TotalSessions,
            CAST(ROUND(100.0 * SUM(CASE WHEN ad.Status IN ('P','L','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(ad.SessionId), 0), 2) AS DECIMAL(5,2)) AS AttPct
        FROM CMS.AttendanceDetails ad
        JOIN CMS.AttendanceSessions ats ON ats.SessionId = ad.SessionId
        WHERE ad.StudentId = s.StudentId AND ats.AcademicYearId = @AcademicYearId
          AND ad.isDeleted = 0 AND ats.isDeleted = 0
    ) att
    OUTER APPLY (
        SELECT TOP (1) ac.CondonedPercent
        FROM CMS.AttendanceCondonations ac
        WHERE ac.StudentId = s.StudentId AND ac.AcademicYearId = @AcademicYearId
          AND ac.SemesterNo = @SemesterNo AND ac.CourseId IS NULL
          AND ac.Status = 'Approved' AND ac.isDeleted = 0
    ) cond
    WHERE s.ProgramId = @ProgramId
      AND s.CurrentSemesterNo = @SemesterNo
      AND s.isDeleted = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Update existing records if eligibility changed
        UPDATE ht
        SET ht.IsEligible     = c.IsEligible,
            ht.WithheldReason = c.WithheldReason,
            ht.GeneratedOn    = @Now,
            ht.updatedBy      = @ActingUserName,
            ht.updatedAt      = @Now,
            ht.correlationId  = @CorrelationId,
            ht.logs           = N'Hall ticket eligibility refreshed'
        FROM CMS.HallTickets ht
        JOIN @Candidates c ON c.StudentId = ht.StudentId
        WHERE ht.ExamId = @ExamId AND ht.isDeleted = 0;

        -- Reserve per-tenant hall ticket numbers atomically
        DECLARE @NewHtCount INT = (
            SELECT COUNT(1)
            FROM @Candidates c
            WHERE NOT EXISTS (
                SELECT 1 FROM CMS.HallTickets ht
                WHERE ht.ExamId = @ExamId AND ht.StudentId = c.StudentId AND ht.isDeleted = 0
            )
        );
        DECLARE @BaseHtSeq BIGINT = 0;
        IF @NewHtCount > 0
        BEGIN
            UPDATE ts WITH (UPDLOCK, HOLDLOCK)
            SET @BaseHtSeq      = ts.CurrentValue,
                ts.CurrentValue = ts.CurrentValue + @NewHtCount,
                ts.updatedBy    = @ActingUserName,
                ts.updatedAt    = @Now
            FROM CMS.TenantSequences ts
            WHERE ts.TenantId = @TenantId AND ts.SequenceName = 'HallTicketNo' AND ts.isDeleted = 0;

            IF @@ROWCOUNT = 0
            BEGIN
                INSERT INTO CMS.TenantSequences (TenantId, SequenceName, CurrentValue, Prefix, createdBy, logs)
                VALUES (@TenantId, 'HallTicketNo', @NewHtCount, N'HT-' + CAST(@YearStart AS NVARCHAR(4)) + N'-', @ActingUserName, N'Auto-initialized HallTicketNo sequence');
                SET @BaseHtSeq = 0;
            END
        END

        -- Insert new hall tickets using per-tenant sequence block
        INSERT INTO CMS.HallTickets (
            TenantId,
            ExamId, StudentId, HallTicketNo, IsEligible, WithheldReason, GeneratedOn,
            createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            @ExamId,
            c.StudentId,
            CONCAT(N'HT-', @YearStart, N'-', RIGHT(CONCAT(N'000000', @BaseHtSeq + ROW_NUMBER() OVER (ORDER BY c.StudentId)), 6)),
            c.IsEligible,
            c.WithheldReason,
            @Now,
            @ActingUserName,
            @Now,
            N'Hall ticket generated',
            @CorrelationId
        FROM @Candidates c
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.HallTickets ht
            WHERE ht.ExamId = @ExamId AND ht.StudentId = c.StudentId AND ht.isDeleted = 0
        );

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'HallTickets', CONVERT(NVARCHAR(50), @ExamId), 'Create', NULL,
            (SELECT COUNT(1) AS Total, SUM(CASE WHEN IsEligible = 1 THEN 1 ELSE 0 END) AS Eligible, SUM(CASE WHEN IsEligible = 0 THEN 1 ELSE 0 END) AS Withheld FROM @Candidates FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Hall tickets generated for exam'
        );

        COMMIT TRANSACTION;

        SELECT
            COUNT(1) AS TotalCandidates,
            SUM(CASE WHEN IsEligible = 1 THEN 1 ELSE 0 END) AS EligibleCount,
            SUM(CASE WHEN IsEligible = 0 THEN 1 ELSE 0 END) AS WithheldCount
        FROM @Candidates;

        SELECT ht.HallTicketId, ht.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName, ht.WithheldReason
        FROM CMS.HallTickets ht
        JOIN CMS.Students s ON s.StudentId = ht.StudentId
        WHERE ht.ExamId = @ExamId AND ht.IsEligible = 0 AND ht.isDeleted = 0
        ORDER BY s.EnrolmentNo;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_EXM_Marks_SaveBulk
      Purpose        : Validates faculty allocation scope, ExamSchedules.MaxMarks,
                       malpractice rules, and lock state, then merges bulk student
                       marks via CMS.MarkEntryType TVP + AuditLog (FR-EXM-04).
   2. Parameters     :
      - @ExamId           | INT                   | INPUT | Target ExamId
      - @CourseId         | INT                   | INPUT | Target CourseId
      - @ExamTypeId       | INT                   | INPUT | Target ExamTypeId
      - @Marks            | CMS.MarkEntryType TVP | INPUT | Bulk student marks rows
      - @RequestingUserId | INT                   | INPUT | Faculty/caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:48:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:48:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Exams (Read)
      - CMS.ExamSchedules (Read)
      - CMS.Marks (Read, Insert, Update)
      - CMS.SubjectAllocations (Read)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_Marks_SaveBulk
    @ExamId           INT,
    @CourseId         INT,
    @ExamTypeId       INT,
    @Marks            CMS.MarkEntryType READONLY,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10) = 'FAC',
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
    DECLARE @ScheduleId INT;
    DECLARE @MaxMarks DECIMAL(6,2);
    DECLARE @AcademicYearId INT;
    DECLARE @ExamStatus VARCHAR(20);
    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    SELECT @AcademicYearId = AcademicYearId, @ExamStatus = Status
    FROM CMS.Exams WHERE ExamId = @ExamId AND isDeleted = 0;

    IF @ExamStatus IS NULL
        THROW 50001, 'Exam not found.', 1;

    IF @ExamStatus IN ('MarksLocked','Processed','Published')
        THROW 50004, 'MARKS_LOCKED: Exam is already locked or processed.', 1;

    SELECT @ScheduleId = ScheduleId, @MaxMarks = MaxMarks
    FROM CMS.ExamSchedules
    WHERE ExamId = @ExamId AND CourseId = @CourseId AND ExamTypeId = @ExamTypeId AND isDeleted = 0;

    IF @ScheduleId IS NULL
        THROW 50001, 'ExamSchedule not found for this exam, course, and exam type.', 1;

    IF @RequestingRole = 'FAC'
    BEGIN
        IF NOT EXISTS (
            SELECT 1 FROM CMS.SubjectAllocations sa
            WHERE sa.EmployeeId = @LinkedEmpId AND sa.CourseId = @CourseId AND sa.AcademicYearId = @AcademicYearId AND sa.isDeleted = 0
        ) AND NOT EXISTS (
            SELECT 1 FROM CMS.TimetableEntries tt
            WHERE tt.EmployeeId = @LinkedEmpId AND tt.CourseId = @CourseId AND tt.AcademicYearId = @AcademicYearId AND tt.isDeleted = 0
        )
            THROW 50003, 'Forbidden: faculty is not allocated to this course.', 1;
    END

    IF EXISTS (
        SELECT 1 FROM @Marks m
        WHERE (m.IsAbsent = 0 AND m.IsMalpractice = 0 AND (m.MarksObtained IS NULL OR m.MarksObtained < 0 OR m.MarksObtained > @MaxMarks))
           OR (m.MarksObtained IS NOT NULL AND (m.MarksObtained < 0 OR m.MarksObtained > @MaxMarks))
    )
        THROW 50004, 'MAX_EXCEEDED: MarksObtained must be between 0 and ExamSchedules.MaxMarks.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF EXISTS (
            SELECT 1 FROM CMS.Marks mk WITH (UPDLOCK, HOLDLOCK)
            JOIN @Marks m ON m.StudentId = mk.StudentId
            WHERE mk.ExamId = @ExamId AND mk.CourseId = @CourseId AND mk.ExamTypeId = @ExamTypeId
              AND mk.IsLocked = 1 AND mk.isDeleted = 0
        )
            THROW 50004, 'MARKS_LOCKED: One or more student mark entries are already locked.', 1;

        UPDATE mk
        SET mk.ExamScheduleId = @ScheduleId,
            mk.MarksObtained  = CASE WHEN m.IsAbsent = 1 OR m.IsMalpractice = 1 THEN 0.00 ELSE m.MarksObtained END,
            mk.IsAbsent       = m.IsAbsent,
            mk.IsMalpractice  = m.IsMalpractice,
            mk.EnteredBy      = @RequestingUserId,
            mk.EnteredOn      = @Now,
            mk.updatedBy      = @ActingUserName,
            mk.updatedAt      = @Now,
            mk.correlationId  = @CorrelationId,
            mk.logs           = N'Marks updated in bulk'
        FROM CMS.Marks mk
        JOIN @Marks m ON m.StudentId = mk.StudentId
        WHERE mk.ExamId = @ExamId AND mk.CourseId = @CourseId AND mk.ExamTypeId = @ExamTypeId AND mk.isDeleted = 0;

        INSERT INTO CMS.Marks (
            TenantId,
            ExamId, CourseId, ExamTypeId, ExamScheduleId, StudentId, MarksObtained,
            IsAbsent, IsMalpractice, IsLocked, EnteredBy, EnteredOn,
            createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            @ExamId, @CourseId, @ExamTypeId, @ScheduleId, m.StudentId,
            CASE WHEN m.IsAbsent = 1 OR m.IsMalpractice = 1 THEN 0.00 ELSE m.MarksObtained END,
            m.IsAbsent, m.IsMalpractice, 0, @RequestingUserId, @Now,
            @ActingUserName, @Now, N'Marks entered in bulk', @CorrelationId
        FROM @Marks m
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.Marks mk
            WHERE mk.ExamId = @ExamId AND mk.CourseId = @CourseId AND mk.ExamTypeId = @ExamTypeId
              AND mk.StudentId = m.StudentId AND mk.isDeleted = 0
        );

        DECLARE @SavedCount INT = (SELECT COUNT(1) FROM @Marks);

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Marks', CONCAT(@ExamId, N'-', @CourseId, N'-', @ExamTypeId), 'Update', NULL,
            CONCAT(N'{"examId":', @ExamId, N',"courseId":', @CourseId, N',"rowsSaved":', @SavedCount, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Bulk marks saved'
        );

        COMMIT TRANSACTION;

        SELECT @SavedCount AS RowsSaved;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_EXM_Result_Process
      Purpose        : Verifies all exam marks are locked, computes course
                       internal/external totals, letter grades & grade points via
                       GradeSchemes, calculates SGPA, CGPA, and backlogs into
                       CMS.Results and CMS.ResultDetails, and logs AuditLog.
   2. Parameters     :
      - @ExamId           | INT                   | INPUT  | Target ExamId
      - @ProgramId        | INT NULL              | INPUT  | Target ProgramId
      - @Semester         | TINYINT NULL          | INPUT  | Target SemesterNo
      - @RequestingUserId | INT                   | INPUT  | Exam Controller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Acting username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @ProcessedCount   | INT OUTPUT            | OUTPUT | Students processed count
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:48:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:48:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Exams (Read, Update)
      - CMS.Programs (Read)
      - CMS.GradeSchemes (Read)
      - CMS.GradeSchemeDetails (Read)
      - CMS.Courses (Read)
      - CMS.ExamTypes (Read)
      - CMS.ExamSchedules (Read)
      - CMS.Marks (Read)
      - CMS.Results (Read, Insert, Update)
      - CMS.ResultDetails (Insert, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_Result_Process
    @ExamId           INT,
    @ProgramId        INT = NULL,
    @Semester         TINYINT = NULL,
    @RequestingUserId INT,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @ProcessedCount   INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @ExamStatus VARCHAR(20);
    DECLARE @GradeSchemeId INT;
    DECLARE @PassPct DECIMAL(5,2);
    DECLARE @MinIntPct DECIMAL(5,2);
    DECLARE @MinExtPct DECIMAL(5,2);

    SELECT
        @ExamStatus    = e.Status,
        @ProgramId     = COALESCE(@ProgramId, e.ProgramId),
        @Semester      = COALESCE(@Semester, e.SemesterNo),
        @GradeSchemeId = p.GradeSchemeId,
        @PassPct       = gs.PassMarksPercent,
        @MinIntPct     = gs.MinSubjectInternalPercent,
        @MinExtPct     = gs.MinSubjectExternalPercent
    FROM CMS.Exams e
    JOIN CMS.Programs p ON p.ProgramId = e.ProgramId
    JOIN CMS.GradeSchemes gs ON gs.GradeSchemeId = p.GradeSchemeId
    WHERE e.ExamId = @ExamId AND e.isDeleted = 0;

    IF @ExamStatus IS NULL
        THROW 50001, 'Exam not found.', 1;

    IF @ExamStatus = 'Published'
        THROW 50004, 'INVALID_STATE_TRANSITION: Cannot reprocess an already published exam.', 1;

    IF NOT EXISTS (SELECT 1 FROM CMS.Marks WHERE ExamId = @ExamId AND isDeleted = 0)
        THROW 50004, 'MARKS_NOT_FOUND: No marks entered for this exam.', 1;

    IF EXISTS (SELECT 1 FROM CMS.Marks WHERE ExamId = @ExamId AND IsLocked = 0 AND isDeleted = 0)
        THROW 50004, 'MARKS_NOT_LOCKED: All marks must be locked before processing results.', 1;

    SET @ProcessedCount = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Aggregate per student, per course
        DECLARE @CourseAgg TABLE (
            StudentId      INT NOT NULL,
            CourseId       INT NOT NULL,
            Credits        DECIMAL(4,1) NOT NULL,
            InternalMarks  DECIMAL(6,2) NOT NULL,
            ExternalMarks  DECIMAL(6,2) NOT NULL,
            TotalMarks     DECIMAL(6,2) NOT NULL,
            MaxTotal       DECIMAL(6,2) NOT NULL,
            HasMalpractice BIT NOT NULL,
            HasAbsent      BIT NOT NULL,
            CoursePct      DECIMAL(5,2) NOT NULL,
            InternalPct    DECIMAL(5,2) NOT NULL,
            ExternalPct    DECIMAL(5,2) NOT NULL,
            Grade          NVARCHAR(4) NOT NULL,
            GradePoint     DECIMAL(4,2) NOT NULL,
            IsPass         BIT NOT NULL,
            PRIMARY KEY (StudentId, CourseId)
        );

        ;WITH RawCourse AS (
            SELECT
                mk.StudentId,
                mk.CourseId,
                c.Credits,
                c.MaxInternalMarks,
                c.MaxExternalMarks,
                c.PassMarksPercent AS CoursePassPct,
                SUM(CASE WHEN et.Category IN ('Internal','MidTerm','Practical') THEN COALESCE(mk.MarksObtained, 0) ELSE 0 END) AS IntMarks,
                SUM(CASE WHEN et.Category = 'SemesterEnd' THEN COALESCE(mk.MarksObtained, 0) ELSE 0 END) AS ExtMarks,
                SUM(CASE WHEN et.Category IN ('Internal','MidTerm','Practical') THEN COALESCE(es.MaxMarks, 0) ELSE 0 END) AS SchedIntMax,
                SUM(CASE WHEN et.Category = 'SemesterEnd' THEN COALESCE(es.MaxMarks, 0) ELSE 0 END) AS SchedExtMax,
                MAX(CAST(mk.IsMalpractice AS INT)) AS HasMal,
                MAX(CAST(mk.IsAbsent AS INT)) AS HasAbs
            FROM CMS.Marks mk
            JOIN CMS.Courses c ON c.CourseId = mk.CourseId
            JOIN CMS.ExamTypes et ON et.ExamTypeId = mk.ExamTypeId
            LEFT JOIN CMS.ExamSchedules es ON es.ScheduleId = mk.ExamScheduleId
            WHERE mk.ExamId = @ExamId AND mk.isDeleted = 0
            GROUP BY mk.StudentId, mk.CourseId, c.Credits, c.MaxInternalMarks, c.MaxExternalMarks, c.PassMarksPercent
        ),
        Computed AS (
            SELECT
                rc.StudentId,
                rc.CourseId,
                rc.Credits,
                CAST(rc.IntMarks AS DECIMAL(6,2)) AS InternalMarks,
                CAST(rc.ExtMarks AS DECIMAL(6,2)) AS ExternalMarks,
                CAST(rc.IntMarks + rc.ExtMarks AS DECIMAL(6,2)) AS TotalMarks,
                CAST(NULLIF(rc.SchedIntMax + rc.SchedExtMax, 0) AS DECIMAL(6,2)) AS MaxTotal,
                CAST(rc.HasMal AS BIT) AS HasMalpractice,
                CAST(rc.HasAbs AS BIT) AS HasAbsent,
                CAST(ROUND(100.0 * (rc.IntMarks + rc.ExtMarks) / NULLIF(rc.SchedIntMax + rc.SchedExtMax, 0), 2) AS DECIMAL(5,2)) AS CoursePct,
                CAST(CASE WHEN rc.SchedIntMax > 0 THEN ROUND(100.0 * rc.IntMarks / rc.SchedIntMax, 2) ELSE 100.00 END AS DECIMAL(5,2)) AS InternalPct,
                CAST(CASE WHEN rc.SchedExtMax > 0 THEN ROUND(100.0 * rc.ExtMarks / rc.SchedExtMax, 2) ELSE 100.00 END AS DECIMAL(5,2)) AS ExternalPct,
                rc.CoursePassPct
            FROM RawCourse rc
        )
        INSERT INTO @CourseAgg (
            StudentId, CourseId, Credits, InternalMarks, ExternalMarks, TotalMarks, MaxTotal,
            HasMalpractice, HasAbsent, CoursePct, InternalPct, ExternalPct, Grade, GradePoint, IsPass
        )
        SELECT
            cp.StudentId, cp.CourseId, cp.Credits, cp.InternalMarks, cp.ExternalMarks, cp.TotalMarks, COALESCE(cp.MaxTotal, 100.00),
            cp.HasMalpractice, cp.HasAbsent, COALESCE(cp.CoursePct, 0.00), cp.InternalPct, cp.ExternalPct,
            CASE
                WHEN cp.HasMalpractice = 1 OR cp.HasAbsent = 1 THEN N'F'
                WHEN cp.CoursePct < COALESCE(cp.CoursePassPct, @PassPct) THEN N'F'
                WHEN @MinIntPct IS NOT NULL AND cp.InternalPct < @MinIntPct THEN N'F'
                WHEN @MinExtPct IS NOT NULL AND cp.ExternalPct < @MinExtPct THEN N'F'
                ELSE COALESCE(gsd.Grade, N'F')
            END,
            CASE
                WHEN cp.HasMalpractice = 1 OR cp.HasAbsent = 1 THEN 0.00
                WHEN cp.CoursePct < COALESCE(cp.CoursePassPct, @PassPct) THEN 0.00
                WHEN @MinIntPct IS NOT NULL AND cp.InternalPct < @MinIntPct THEN 0.00
                WHEN @MinExtPct IS NOT NULL AND cp.ExternalPct < @MinExtPct THEN 0.00
                ELSE COALESCE(gsd.GradePoint, 0.00)
            END,
            CASE
                WHEN cp.HasMalpractice = 1 OR cp.HasAbsent = 1 THEN 0
                WHEN cp.CoursePct < COALESCE(cp.CoursePassPct, @PassPct) THEN 0
                WHEN @MinIntPct IS NOT NULL AND cp.InternalPct < @MinIntPct THEN 0
                WHEN @MinExtPct IS NOT NULL AND cp.ExternalPct < @MinExtPct THEN 0
                ELSE COALESCE(gsd.IsPassGrade, 0)
            END
        FROM Computed cp
        OUTER APPLY (
            SELECT TOP (1) d.Grade, d.GradePoint, d.IsPassGrade
            FROM CMS.GradeSchemeDetails d
            WHERE d.GradeSchemeId = @GradeSchemeId AND d.isDeleted = 0
              AND cp.CoursePct BETWEEN d.MinPercent AND d.MaxPercent
            ORDER BY d.MinPercent DESC
        ) gsd;

        -- Upsert CMS.Results per student
        DECLARE @StuSummary TABLE (
            StudentId    INT NOT NULL PRIMARY KEY,
            TotalMarks   DECIMAL(8,2) NOT NULL,
            Pct          DECIMAL(5,2) NOT NULL,
            Sgpa         DECIMAL(4,2) NOT NULL,
            Cgpa         DECIMAL(4,2) NOT NULL,
            ResultStatus VARCHAR(15) NOT NULL,
            Backlogs     INT NOT NULL
        );

        ;WITH StuAgg AS (
            SELECT
                ca.StudentId,
                CAST(SUM(ca.TotalMarks) AS DECIMAL(8,2)) AS TotalMarks,
                CAST(ROUND(100.0 * SUM(ca.TotalMarks) / NULLIF(SUM(ca.MaxTotal), 0), 2) AS DECIMAL(5,2)) AS Pct,
                CAST(ROUND(SUM(ca.Credits * ca.GradePoint) / NULLIF(SUM(ca.Credits), 0), 2) AS DECIMAL(4,2)) AS Sgpa,
                SUM(CASE WHEN ca.IsPass = 0 THEN 1 ELSE 0 END) AS Backlogs,
                MAX(CAST(ca.HasMalpractice AS INT)) AS AnyMal
            FROM @CourseAgg ca
            GROUP BY ca.StudentId
        )
        INSERT INTO @StuSummary (StudentId, TotalMarks, Pct, Sgpa, Cgpa, ResultStatus, Backlogs)
        SELECT
            sa.StudentId,
            sa.TotalMarks,
            COALESCE(sa.Pct, 0.00),
            COALESCE(sa.Sgpa, 0.00),
            CAST(ROUND((COALESCE(prior.SumSgpa, 0) + COALESCE(sa.Sgpa, 0)) / (COALESCE(prior.Cnt, 0) + 1), 2) AS DECIMAL(4,2)),
            CASE
                WHEN sa.AnyMal = 1 THEN 'Withheld'
                WHEN sa.Backlogs > 0 THEN 'Fail'
                ELSE 'Pass'
            END,
            sa.Backlogs
        FROM StuAgg sa
        OUTER APPLY (
            SELECT SUM(r.Sgpa) AS SumSgpa, COUNT(1) AS Cnt
            FROM CMS.Results r
            WHERE r.StudentId = sa.StudentId AND r.ExamId <> @ExamId AND r.isDeleted = 0
        ) prior;

        -- Soft-delete prior ResultDetails for re-processed unlocked results
        UPDATE rd
        SET rd.isDeleted = 1, rd.active = 0, rd.updatedBy = @ActingUserName, rd.updatedAt = @Now, rd.correlationId = @CorrelationId
        FROM CMS.ResultDetails rd
        JOIN CMS.Results r ON r.ResultId = rd.ResultId
        WHERE r.ExamId = @ExamId AND rd.isDeleted = 0;

        UPDATE r
        SET r.TotalMarks   = ss.TotalMarks,
            r.[Percentage] = ss.Pct,
            r.Sgpa         = ss.Sgpa,
            r.Cgpa         = ss.Cgpa,
            r.ResultStatus = ss.ResultStatus,
            r.BacklogCount = ss.Backlogs,
            r.updatedBy    = @ActingUserName,
            r.updatedAt    = @Now,
            r.correlationId = @CorrelationId,
            r.logs         = N'Result reprocessed'
        FROM CMS.Results r
        JOIN @StuSummary ss ON ss.StudentId = r.StudentId
        WHERE r.ExamId = @ExamId AND r.isDeleted = 0;

        INSERT INTO CMS.Results (
            TenantId,
            ExamId, StudentId, TotalMarks, [Percentage], Sgpa, Cgpa, ResultStatus, BacklogCount,
            createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            @ExamId, ss.StudentId, ss.TotalMarks, ss.Pct, ss.Sgpa, ss.Cgpa, ss.ResultStatus, ss.Backlogs,
            @ActingUserName, @Now, N'Result processed', @CorrelationId
        FROM @StuSummary ss
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.Results r WHERE r.ExamId = @ExamId AND r.StudentId = ss.StudentId AND r.isDeleted = 0
        );

        INSERT INTO CMS.ResultDetails (
            TenantId,
            ResultId, CourseId, Credits, InternalMarks, ExternalMarks, TotalMarks, Grade, GradePoint, IsPass,
            createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            r.ResultId, ca.CourseId, ca.Credits, ca.InternalMarks, ca.ExternalMarks, ca.TotalMarks, ca.Grade, ca.GradePoint, ca.IsPass,
            @ActingUserName, @Now, N'Course result detail processed', @CorrelationId
        FROM @CourseAgg ca
        JOIN CMS.Results r ON r.ExamId = @ExamId AND r.StudentId = ca.StudentId AND r.isDeleted = 0;

        -- Sync CMS.StudentBacklogs: mark newly failed courses Open (eligible Sem + 2, odd->odd / even->even) & clear passed backlog courses
        UPDATE sb
        SET sb.Status           = CASE WHEN ca.IsPass = 1 THEN 'Cleared' ELSE 'Open' END,
            sb.AttemptCount     = CASE WHEN ca.IsPass = 0 AND sb.OriginExamId <> @ExamId THEN sb.AttemptCount + 1 ELSE sb.AttemptCount END,
            sb.RegisteredExamId = CASE WHEN ca.IsPass = 1 THEN sb.RegisteredExamId ELSE NULL END,
            sb.ClearedExamId    = CASE WHEN ca.IsPass = 1 THEN @ExamId ELSE NULL END,
            sb.ClearedOn        = CASE WHEN ca.IsPass = 1 THEN @Now ELSE NULL END,
            sb.updatedBy        = @ActingUserName,
            sb.updatedAt        = @Now,
            sb.correlationId    = @CorrelationId,
            sb.logs             = CASE WHEN ca.IsPass = 1 THEN CONCAT(N'Cleared in ExamId ', @ExamId) ELSE CONCAT(N'Failed re-attempt in ExamId ', @ExamId) END
        FROM CMS.StudentBacklogs sb
        JOIN @CourseAgg ca ON ca.StudentId = sb.StudentId AND ca.CourseId = sb.CourseId
        WHERE sb.isDeleted = 0
          AND (ca.IsPass = 1 OR sb.OriginExamId <> @ExamId OR sb.Status = 'Registered');

        INSERT INTO CMS.StudentBacklogs (
            TenantId, StudentId, ProgramId, CourseId, OriginExamId, OriginResultId,
            FailedSemesterNo, EligibleFromSemesterNo, AttemptCount, Status,
            createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId, ca.StudentId, @ProgramId, ca.CourseId, @ExamId, r.ResultId,
            COALESCE(c.SemesterNo, @Semester),
            CAST(COALESCE(c.SemesterNo, @Semester) + 2 AS TINYINT),
            1,
            'Open',
            @ActingUserName, @Now,
            CONCAT(N'Backlog recorded from ExamId ', @ExamId, N' (Eligible from Sem ', COALESCE(c.SemesterNo, @Semester) + 2, N')'),
            @CorrelationId
        FROM @CourseAgg ca
        JOIN CMS.Courses c ON c.CourseId = ca.CourseId
        JOIN CMS.Results r ON r.ExamId = @ExamId AND r.StudentId = ca.StudentId AND r.isDeleted = 0
        WHERE ca.IsPass = 0
          AND NOT EXISTS (
              SELECT 1 FROM CMS.StudentBacklogs sb
              WHERE sb.TenantId = @TenantId AND sb.StudentId = ca.StudentId AND sb.CourseId = ca.CourseId AND sb.isDeleted = 0
          );

        SELECT @ProcessedCount = COUNT(1) FROM @StuSummary;

        UPDATE CMS.Exams
        SET Status = 'Processed', updatedBy = @ActingUserName, updatedAt = @Now,
            correlationId = @CorrelationId, logs = N'Exam results processed'
        WHERE ExamId = @ExamId;

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Exams', CONVERT(NVARCHAR(50), @ExamId), 'Update', NULL,
            CONCAT(N'{"status":"Processed","processedCount":', @ProcessedCount, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Examination results processed'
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
   1. Procedure Name : CMS.usp_EXM_ExamAndSchedule_Manage
      Purpose        : Manages CRUD for ExamTypes, Exams, and ExamSchedules
                       (date sheet, MaxMarks, room, invigilator) + AuditLog.
   2. Parameters     :
      - @Action                | VARCHAR(25)           | INPUT  | ListTypes/UpsertType/DeleteType/ListExams/UpsertExam/DeleteExam/ListSchedules/UpsertSchedule/DeleteSchedule
      - @ExamTypeId            | INT NULL OUTPUT       | IN/OUT | ExamTypeId PK
      - @ExamId                | INT NULL OUTPUT       | IN/OUT | ExamId PK
      - @ScheduleId            | INT NULL OUTPUT       | IN/OUT | ScheduleId PK
      - @AcademicYearId        | INT NULL              | INPUT  | AcademicYearId
      - @SemesterNo            | TINYINT NULL          | INPUT  | Semester number
      - @ProgramId             | INT NULL              | INPUT  | ProgramId
      - @Name                  | NVARCHAR(120) NULL    | INPUT  | Exam or ExamType name
      - @Category              | VARCHAR(20) NULL      | INPUT  | Internal/MidTerm/Practical/SemesterEnd
      - @WeightagePercent      | DECIMAL(5,2) NULL     | INPUT  | Weightage (0..100]
      - @Status                | VARCHAR(20) NULL      | INPUT  | Exam status
      - @CourseId              | INT NULL              | INPUT  | CourseId for schedule
      - @ExamDate              | DATE NULL             | INPUT  | Scheduled exam date
      - @StartTime             | TIME(0) NULL          | INPUT  | Start time
      - @EndTime               | TIME(0) NULL          | INPUT  | End time
      - @MaxMarks              | DECIMAL(6,2) NULL     | INPUT  | Maximum marks (> 0)
      - @RoomId                | INT NULL              | INPUT  | Exam room ID
      - @InvigilatorEmployeeId | INT NULL              | INPUT  | Invigilator EmployeeId
      - @RowVer                | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @RequestingUserId      | INT                   | INPUT  | Caller UserId
      - @ActingUserName        | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId         | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:48:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:48:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.ExamTypes (Read, Insert, Update)
      - CMS.Exams (Read, Insert, Update)
      - CMS.ExamSchedules (Read, Insert, Update)
      - CMS.Courses (Read)
      - CMS.Rooms (Read)
      - CMS.Employees (Read)
      - CMS.Programs (Read)
      - CMS.AcademicYears (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_ExamAndSchedule_Manage
    @Action                VARCHAR(25),
    @ExamTypeId            INT = NULL OUTPUT,
    @ExamId                INT = NULL OUTPUT,
    @ScheduleId            INT = NULL OUTPUT,
    @AcademicYearId        INT = NULL,
    @SemesterNo            TINYINT = NULL,
    @ProgramId             INT = NULL,
    @Name                  NVARCHAR(120) = NULL,
    @Category              VARCHAR(20) = NULL,
    @WeightagePercent      DECIMAL(5,2) = NULL,
    @Status                VARCHAR(20) = 'Draft',
    @CourseId              INT = NULL,
    @ExamDate              DATE = NULL,
    @StartTime             TIME(0) = NULL,
    @EndTime               TIME(0) = NULL,
    @MaxMarks              DECIMAL(6,2) = NULL,
    @RoomId                INT = NULL,
    @InvigilatorEmployeeId INT = NULL,
    @RowVer                BINARY(8) = NULL,
    @RequestingUserId      INT = 1,
    @ActingUserName        NVARCHAR(100) = N'anb',
    @CorrelationId         UNIQUEIDENTIFIER = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Action = 'ListTypes'
    BEGIN
        SELECT ExamTypeId, Name, Category, WeightagePercent, active, rowVersion
        FROM CMS.ExamTypes WHERE isDeleted = 0 ORDER BY ExamTypeId;
        RETURN;
    END;

    IF @Action = 'ListExams'
    BEGIN
        SELECT
            ex.ExamId, ex.AcademicYearId, ay.Name AS AcademicYearName, ex.SemesterNo,
            ex.ProgramId, p.Code AS ProgramCode, p.Name AS ProgramName, ex.Name, ex.Status, ex.rowVersion
        FROM CMS.Exams ex
        JOIN CMS.AcademicYears ay ON ay.AcademicYearId = ex.AcademicYearId
        JOIN CMS.Programs p ON p.ProgramId = ex.ProgramId
        WHERE ex.isDeleted = 0
          AND (@AcademicYearId IS NULL OR ex.AcademicYearId = @AcademicYearId)
          AND (@ProgramId IS NULL OR ex.ProgramId = @ProgramId)
          AND (@SemesterNo IS NULL OR ex.SemesterNo = @SemesterNo)
        ORDER BY ex.ExamId DESC;
        RETURN;
    END;

    IF @Action = 'ListSchedules'
    BEGIN
        SELECT
            es.ScheduleId, es.ExamId, es.CourseId, c.Code AS CourseCode, c.Name AS CourseName,
            es.ExamTypeId, et.Name AS ExamTypeName, et.Category, es.ExamDate, es.StartTime, es.EndTime,
            es.MaxMarks, es.RoomId, rm.Code AS RoomCode, es.InvigilatorEmployeeId,
            CONCAT(e.FirstName, N' ', e.LastName) AS InvigilatorName, es.rowVersion
        FROM CMS.ExamSchedules es
        JOIN CMS.Courses c ON c.CourseId = es.CourseId
        JOIN CMS.ExamTypes et ON et.ExamTypeId = es.ExamTypeId
        LEFT JOIN CMS.Rooms rm ON rm.RoomId = es.RoomId
        LEFT JOIN CMS.Employees e ON e.EmployeeId = es.InvigilatorEmployeeId
        WHERE es.ExamId = @ExamId AND es.isDeleted = 0
        ORDER BY es.ExamDate ASC, es.StartTime ASC;
        RETURN;
    END;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @AuditEntity NVARCHAR(100) = N'Exams';
    DECLARE @AuditId NVARCHAR(50) = N'0';

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'UpsertType'
        BEGIN
            SET @AuditEntity = N'ExamTypes';
            SET @Name = NULLIF(LTRIM(RTRIM(@Name)), N'');
            IF @Name IS NULL THROW 50004, 'ExamType name is required.', 1;
            IF @WeightagePercent IS NULL OR @WeightagePercent <= 0 OR @WeightagePercent > 100
                THROW 50004, 'WeightagePercent must be greater than 0 and up to 100.', 1;
            IF EXISTS (
                SELECT 1 FROM CMS.ExamTypes
                WHERE LOWER(Name) = LOWER(@Name) AND isDeleted = 0
                  AND (@ExamTypeId IS NULL OR ExamTypeId <> @ExamTypeId)
            )
                THROW 50002, 'ExamType with this name already exists.', 1;

            IF @ExamTypeId IS NULL
            BEGIN
                INSERT INTO CMS.ExamTypes (TenantId, Name, Category, WeightagePercent, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @Name, @Category, @WeightagePercent, @ActingUserName, @Now, N'ExamType created', @CorrelationId);
                SET @ExamTypeId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.ExamTypes
                SET Name = @Name, Category = @Category, WeightagePercent = @WeightagePercent,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'ExamType updated'
                WHERE ExamTypeId = @ExamTypeId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or ExamType not found.', 1;
            END
            SET @AuditId = CONVERT(NVARCHAR(50), @ExamTypeId);
        END
        ELSE IF @Action = 'DeleteType'
        BEGIN
            SET @AuditEntity = N'ExamTypes';
            IF EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE ExamTypeId = @ExamTypeId AND isDeleted = 0)
                OR EXISTS (SELECT 1 FROM CMS.Marks WHERE ExamTypeId = @ExamTypeId AND isDeleted = 0)
                THROW 50004, 'Cannot delete ExamType that is referenced by active schedules or marks.', 1;

            UPDATE CMS.ExamTypes SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE ExamTypeId = @ExamTypeId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'ExamType not found.', 1;
            SET @AuditId = CONVERT(NVARCHAR(50), @ExamTypeId);
        END
        ELSE IF @Action = 'UpsertExam'
        BEGIN
            SET @AuditEntity = N'Exams';
            SET @Name = NULLIF(LTRIM(RTRIM(@Name)), N'');
            IF @Name IS NULL THROW 50004, 'Exam name is required.', 1;
            IF EXISTS (
                SELECT 1 FROM CMS.Exams
                WHERE AcademicYearId = @AcademicYearId AND ProgramId = @ProgramId AND SemesterNo = @SemesterNo
                  AND LOWER(Name) = LOWER(@Name) AND isDeleted = 0
                  AND (@ExamId IS NULL OR ExamId <> @ExamId)
            )
                THROW 50002, 'Exam with the same name already exists for this academic year, program, and semester.', 1;

            IF @ExamId IS NULL
            BEGIN
                INSERT INTO CMS.Exams (TenantId, AcademicYearId, SemesterNo, ProgramId, Name, Status, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @AcademicYearId, @SemesterNo, @ProgramId, @Name, COALESCE(@Status, 'Draft'), @ActingUserName, @Now, N'Exam created', @CorrelationId);
                SET @ExamId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.Exams
                SET AcademicYearId = @AcademicYearId, SemesterNo = @SemesterNo, ProgramId = @ProgramId, Name = @Name, Status = COALESCE(@Status, Status),
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Exam updated'
                WHERE ExamId = @ExamId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or Exam not found.', 1;
            END
            SET @AuditId = CONVERT(NVARCHAR(50), @ExamId);
        END
        ELSE IF @Action = 'DeleteExam'
        BEGIN
            SET @AuditEntity = N'Exams';
            IF EXISTS (SELECT 1 FROM CMS.Exams WHERE ExamId = @ExamId AND Status IN ('Processed','Published') AND isDeleted = 0)
                THROW 50004, 'Cannot delete a Processed or Published exam.', 1;
            IF EXISTS (SELECT 1 FROM CMS.Marks WHERE ExamId = @ExamId AND isDeleted = 0)
                THROW 50004, 'Cannot delete an exam that already has marks entered.', 1;

            UPDATE CMS.ExamSchedules
            SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Parent exam deleted'
            WHERE ExamId = @ExamId AND isDeleted = 0;

            UPDATE CMS.Exams SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE ExamId = @ExamId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Exam not found.', 1;
            SET @AuditId = CONVERT(NVARCHAR(50), @ExamId);
        END
        ELSE IF @Action = 'UpsertSchedule'
        BEGIN
            SET @AuditEntity = N'ExamSchedules';
            DECLARE @ExamProgramId INT, @ExamSemesterNo TINYINT, @ParentExamStatus VARCHAR(20);
            SELECT @ExamProgramId = ProgramId, @ExamSemesterNo = SemesterNo, @ParentExamStatus = Status
            FROM CMS.Exams WHERE ExamId = @ExamId AND isDeleted = 0;
            IF @ExamProgramId IS NULL THROW 50001, 'Exam not found.', 1;
            IF @ParentExamStatus IN ('MarksLocked','Processed','Published')
                THROW 50004, 'Cannot modify schedule after marks are locked or exam is processed/published.', 1;
            IF @StartTime IS NULL OR @EndTime IS NULL OR @EndTime <= @StartTime
                THROW 50004, 'EndTime must be later than StartTime.', 1;
            IF @MaxMarks IS NULL OR @MaxMarks <= 0
                THROW 50004, 'MaxMarks must be greater than zero.', 1;
            IF NOT EXISTS (
                SELECT 1 FROM CMS.Courses
                WHERE CourseId = @CourseId AND ProgramId = @ExamProgramId AND SemesterNo = @ExamSemesterNo AND isDeleted = 0
            )
                THROW 50004, 'Selected course does not belong to this exam''s program and semester.', 1;

            IF @ScheduleId IS NULL
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE ExamId = @ExamId AND CourseId = @CourseId AND ExamTypeId = @ExamTypeId AND isDeleted = 0)
                    THROW 50002, 'ExamSchedule already exists for this Exam, Course, and ExamType.', 1;

                INSERT INTO CMS.ExamSchedules (
                    TenantId,
                    ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId,
                    createdBy, createdAt, logs, correlationId
                )
                VALUES (
                    @TenantId,
                    @ExamId, @CourseId, @ExamTypeId, @ExamDate, @StartTime, @EndTime, @MaxMarks, @RoomId, @InvigilatorEmployeeId,
                    @ActingUserName, @Now, N'Exam schedule created', @CorrelationId
                );
                SET @ScheduleId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE ExamId = @ExamId AND CourseId = @CourseId AND ExamTypeId = @ExamTypeId AND ScheduleId <> @ScheduleId AND isDeleted = 0)
                    THROW 50002, 'ExamSchedule already exists for this Exam, Course, and ExamType.', 1;

                UPDATE CMS.ExamSchedules
                SET CourseId = @CourseId, ExamTypeId = @ExamTypeId, ExamDate = @ExamDate, StartTime = @StartTime, EndTime = @EndTime,
                    MaxMarks = @MaxMarks, RoomId = @RoomId, InvigilatorEmployeeId = @InvigilatorEmployeeId,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Exam schedule updated'
                WHERE ScheduleId = @ScheduleId AND ExamId = @ExamId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or ExamSchedule not found.', 1;
            END
            SET @AuditId = CONVERT(NVARCHAR(50), @ScheduleId);
        END
        ELSE IF @Action = 'DeleteSchedule'
        BEGIN
            SET @AuditEntity = N'ExamSchedules';
            UPDATE CMS.ExamSchedules SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE ScheduleId = @ScheduleId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'ExamSchedule not found.', 1;
            SET @AuditId = CONVERT(NVARCHAR(50), @ScheduleId);
        END
        ELSE
            THROW 50004, 'Unsupported ExamAndSchedule action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            @AuditEntity, @AuditId, CASE WHEN @Action LIKE 'Delete%' THEN 'Delete' ELSE 'Update' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(@AuditEntity, N' ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_EXM_HallTicket_Query
      Purpose        : Retrieves a student's hall ticket + exam timetable
                       (role-scoped for STU/PAR/EXC/RG) or lists withheld
                       hall ticket exceptions for an Exam (FR-EXM-03).
   2. Parameters     :
      - @Action           | VARCHAR(25) | INPUT | GetStudentHallTicket or ListExceptions
      - @ExamId           | INT         | INPUT | Target ExamId
      - @StudentId        | INT NULL    | INPUT | Target StudentId (for GetStudentHallTicket)
      - @RequestingUserId | INT         | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT | Caller RoleCode
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:48:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:48:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.HallTickets (Read)
      - CMS.Exams (Read)
      - CMS.ExamSchedules (Read)
      - CMS.Courses (Read)
      - CMS.Rooms (Read)
      - CMS.Students (Read)
      - CMS.Programs (Read)
      - CMS.Departments (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Users (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_HallTicket_Query
    @Action           VARCHAR(25),
    @ExamId           INT,
    @StudentId        INT = NULL,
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

    IF @Action = 'ListExceptions'
    BEGIN
        SELECT
            ht.HallTicketId, ht.ExamId, ht.StudentId, s.EnrolmentNo, s.RollNo,
            CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            p.Code AS ProgramCode, ht.IsEligible, ht.WithheldReason, ht.GeneratedOn
        FROM CMS.HallTickets ht
        JOIN CMS.Students s ON s.StudentId = ht.StudentId
        JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
        JOIN CMS.Departments d ON d.DepartmentId = p.DepartmentId
        WHERE ht.ExamId = @ExamId
          AND ht.IsEligible = 0
          AND ht.isDeleted = 0
          AND (@RequestingRole <> 'HOD' OR d.HodEmployeeId = @LinkedEntityId OR d.DepartmentId = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEntityId AND isDeleted = 0) OR @LinkedEntityId IS NULL)
        ORDER BY s.EnrolmentNo;
        RETURN;
    END;

    IF @Action <> 'GetStudentHallTicket' OR @StudentId IS NULL
        THROW 50004, 'Invalid action or missing StudentId.', 1;

    IF NOT (
        @RequestingRole IN ('SA','RG','EXC','MG')
        OR (@RequestingRole = 'STU' AND @StudentId = @LinkedEntityId)
        OR (@RequestingRole = 'PAR' AND EXISTS (
            SELECT 1 FROM CMS.StudentGuardians sg
            JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
            WHERE sg.StudentId = @StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
        ))
    )
        THROW 50003, 'Forbidden: cannot access hall ticket for this student.', 1;

    SELECT
        ht.HallTicketId, ht.HallTicketNo, ht.IsEligible, ht.WithheldReason, ht.GeneratedOn,
        ex.ExamId, ex.Name AS ExamName, ex.SemesterNo,
        s.StudentId, s.EnrolmentNo, s.RollNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
        s.PhotoPath, p.Code AS ProgramCode, p.Name AS ProgramName
    FROM CMS.HallTickets ht
    JOIN CMS.Exams ex ON ex.ExamId = ht.ExamId
    JOIN CMS.Students s ON s.StudentId = ht.StudentId
    JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
    WHERE ht.ExamId = @ExamId AND ht.StudentId = @StudentId AND ht.isDeleted = 0;

    SELECT
        es.ScheduleId, c.Code AS CourseCode, c.Name AS CourseName,
        es.ExamDate, es.StartTime, es.EndTime, rm.Code AS RoomCode
    FROM CMS.ExamSchedules es
    JOIN CMS.Courses c ON c.CourseId = es.CourseId
    LEFT JOIN CMS.Rooms rm ON rm.RoomId = es.RoomId
    WHERE es.ExamId = @ExamId AND es.isDeleted = 0
    ORDER BY es.ExamDate ASC, es.StartTime ASC;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_EXM_Marks_QueryAndLock
      Purpose        : Fetches marks entry grid, completion/lock status matrix,
                       locks marks by faculty, or HOD-approves/unlocks marks
                       prior to result processing + AuditLog (FR-EXM-04).
   2. Parameters     :
      - @Action           | VARCHAR(25)           | INPUT | GetGrid / GetStatus / FacultyLock / HodApprove / HodUnlock
      - @ExamId           | INT                   | INPUT | Target ExamId
      - @CourseId         | INT NULL              | INPUT | Target CourseId
      - @SectionId        | INT NULL              | INPUT | Optional SectionId filter
      - @ExamTypeId       | INT NULL              | INPUT | Target ExamTypeId
      - @DepartmentId     | INT NULL              | INPUT | Optional Dept filter for GetStatus
      - @RequestingUserId | INT                   | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:48:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:48:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Marks (Read, Update)
      - CMS.Students (Read)
      - CMS.Exams (Read)
      - CMS.ExamSchedules (Read)
      - CMS.ExamTypes (Read)
      - CMS.Courses (Read)
      - CMS.Programs (Read)
      - CMS.Departments (Read)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_Marks_QueryAndLock
    @Action           VARCHAR(25),
    @ExamId           INT,
    @CourseId         INT = NULL,
    @SectionId        INT = NULL,
    @ExamTypeId       INT = NULL,
    @DepartmentId     INT = NULL,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10) = 'FAC',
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
    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @Action = 'GetGrid'
    BEGIN
        DECLARE @ProgramId INT;
        DECLARE @SemesterNo TINYINT;
        SELECT @ProgramId = ProgramId, @SemesterNo = SemesterNo FROM CMS.Exams WHERE ExamId = @ExamId AND isDeleted = 0;

        SELECT
            st.StudentId, st.EnrolmentNo, st.RollNo, CONCAT(st.FirstName, N' ', st.LastName) AS StudentName,
            es.MaxMarks,
            mk.MarkId, mk.MarksObtained, COALESCE(mk.IsAbsent, 0) AS IsAbsent,
            COALESCE(mk.IsMalpractice, 0) AS IsMalpractice, COALESCE(mk.IsLocked, 0) AS IsLocked,
            mk.ApprovedBy, mk.ApprovedOn, mk.rowVersion
        FROM CMS.Students st
        LEFT JOIN CMS.ExamSchedules es
          ON es.ExamId = @ExamId AND es.CourseId = @CourseId AND es.ExamTypeId = @ExamTypeId AND es.isDeleted = 0
        LEFT JOIN CMS.Marks mk
          ON mk.ExamId = @ExamId AND mk.CourseId = @CourseId AND mk.ExamTypeId = @ExamTypeId
         AND mk.StudentId = st.StudentId AND mk.isDeleted = 0
        WHERE (
            (st.ProgramId = @ProgramId AND st.CurrentSemesterNo = @SemesterNo AND (@SectionId IS NULL OR st.SectionId = @SectionId))
            OR EXISTS (
                SELECT 1 FROM CMS.StudentBacklogs sb
                WHERE sb.StudentId = st.StudentId
                  AND sb.CourseId = @CourseId
                  AND sb.RegisteredExamId = @ExamId
                  AND sb.Status = 'Registered'
                  AND sb.isDeleted = 0
            )
        )
          AND st.Status IN ('Active','PassedOut') AND st.isDeleted = 0
        ORDER BY st.RollNo, st.EnrolmentNo;
        RETURN;
    END;

    IF @Action = 'GetStatus'
    BEGIN
        SELECT
            es.CourseId, c.Code AS CourseCode, c.Name AS CourseName,
            es.ExamTypeId, et.Name AS ExamTypeName,
            COUNT(mk.MarkId) AS EnteredCount,
            SUM(CASE WHEN mk.IsLocked = 1 THEN 1 ELSE 0 END) AS LockedCount,
            SUM(CASE WHEN mk.ApprovedBy IS NOT NULL THEN 1 ELSE 0 END) AS ApprovedCount
        FROM CMS.ExamSchedules es
        JOIN CMS.Courses c ON c.CourseId = es.CourseId
        JOIN CMS.Programs p ON p.ProgramId = c.ProgramId
        JOIN CMS.Departments d ON d.DepartmentId = p.DepartmentId
        JOIN CMS.ExamTypes et ON et.ExamTypeId = es.ExamTypeId
        LEFT JOIN CMS.Marks mk
          ON mk.ExamId = es.ExamId AND mk.CourseId = es.CourseId AND mk.ExamTypeId = es.ExamTypeId AND mk.isDeleted = 0
        WHERE es.ExamId = @ExamId AND es.isDeleted = 0
          AND (@DepartmentId IS NULL OR d.DepartmentId = @DepartmentId)
          AND (@RequestingRole <> 'HOD' OR d.HodEmployeeId = @LinkedEmpId OR d.DepartmentId = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEmpId AND isDeleted = 0) OR @LinkedEmpId IS NULL)
        GROUP BY es.CourseId, c.Code, c.Name, es.ExamTypeId, et.Name
        ORDER BY c.Code, et.Name;
        RETURN;
    END;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'FacultyLock'
        BEGIN
            UPDATE mk
            SET mk.IsLocked = 1, mk.updatedBy = @ActingUserName, mk.updatedAt = @Now,
                mk.correlationId = @CorrelationId, mk.logs = N'Marks locked by faculty'
            FROM CMS.Marks mk
            JOIN CMS.Students st ON st.StudentId = mk.StudentId
            WHERE mk.ExamId = @ExamId AND mk.CourseId = @CourseId AND mk.ExamTypeId = @ExamTypeId
              AND (@SectionId IS NULL OR st.SectionId = @SectionId)
              AND mk.isDeleted = 0;

            IF @@ROWCOUNT = 0 THROW 50001, 'No mark rows found to lock.', 1;
        END
        ELSE IF @Action = 'HodApprove'
        BEGIN
            UPDATE mk
            SET mk.IsLocked = 1, mk.ApprovedBy = @RequestingUserId, mk.ApprovedOn = @Now,
                mk.updatedBy = @ActingUserName, mk.updatedAt = @Now, mk.correlationId = @CorrelationId,
                mk.logs = N'Marks approved by HOD'
            FROM CMS.Marks mk
            JOIN CMS.Students st ON st.StudentId = mk.StudentId
            WHERE mk.ExamId = @ExamId AND mk.CourseId = @CourseId AND mk.ExamTypeId = @ExamTypeId
              AND (@SectionId IS NULL OR st.SectionId = @SectionId)
              AND mk.isDeleted = 0;
        END
        ELSE IF @Action = 'HodUnlock'
        BEGIN
            IF EXISTS (SELECT 1 FROM CMS.Exams WHERE ExamId = @ExamId AND Status IN ('Processed','Published'))
                THROW 50004, 'Cannot unlock marks after exam results are processed or published.', 1;

            UPDATE mk
            SET mk.IsLocked = 0, mk.ApprovedBy = NULL, mk.ApprovedOn = NULL,
                mk.updatedBy = @ActingUserName, mk.updatedAt = @Now, mk.correlationId = @CorrelationId,
                mk.logs = N'Marks unlocked by HOD'
            FROM CMS.Marks mk
            JOIN CMS.Students st ON st.StudentId = mk.StudentId
            WHERE mk.ExamId = @ExamId AND mk.CourseId = @CourseId AND mk.ExamTypeId = @ExamTypeId
              AND (@SectionId IS NULL OR st.SectionId = @SectionId)
              AND mk.isDeleted = 0;
        END
        ELSE
            THROW 50004, 'Unsupported Marks action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Marks', CONCAT(@ExamId, N'-', COALESCE(@CourseId, 0), N'-', COALESCE(@ExamTypeId, 0)),
                CASE WHEN @Action = 'HodApprove' THEN 'Approve' WHEN @Action = 'HodUnlock' THEN 'Unlock' ELSE 'Lock' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Marks ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_EXM_Revaluation_Manage
      Purpose        : Lists, submits, or approves/rejects student revaluation
                       requests with RowVersion concurrency check, updating
                       CMS.Marks on approval + AuditLog (FR-EXM-05).
   2. Parameters     :
      - @Action           | VARCHAR(15)           | INPUT  | List / Submit / Decide
      - @RevaluationId    | INT NULL OUTPUT       | IN/OUT | RevaluationId PK
      - @ExamId           | INT NULL              | INPUT  | Optional ExamId filter
      - @MarkId           | BIGINT NULL           | INPUT  | Target MarkId for Submit
      - @NewMarks         | DECIMAL(6,2) NULL     | INPUT  | Revised marks on Approve
      - @Decision         | VARCHAR(20) NULL      | INPUT  | Approved or Rejected
      - @StatusFilter     | VARCHAR(20) NULL      | INPUT  | List status filter
      - @Remarks          | NVARCHAR(500) NULL    | INPUT  | Request or decision remarks
      - @RowVer           | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT  | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:48:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:48:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Revaluations (Read, Insert, Update)
      - CMS.Marks (Read, Update)
      - CMS.ExamSchedules (Read)
      - CMS.Students (Read)
      - CMS.Courses (Read)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_Revaluation_Manage
    @Action           VARCHAR(15),
    @RevaluationId    INT = NULL OUTPUT,
    @ExamId           INT = NULL,
    @MarkId           BIGINT = NULL,
    @NewMarks         DECIMAL(6,2) = NULL,
    @Decision         VARCHAR(20) = NULL,
    @StatusFilter     VARCHAR(20) = NULL,
    @Remarks          NVARCHAR(500) = NULL,
    @RowVer           BINARY(8) = NULL,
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
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @LinkedEntityId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @Action = 'List'
    BEGIN
        SELECT
            rv.RevaluationId, rv.MarkId, mk.ExamId, mk.StudentId, s.EnrolmentNo,
            CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            c.Code AS CourseCode, c.Name AS CourseName,
            rv.OldMarks, rv.NewMarks, rv.Status, rv.Remarks, rv.DecisionBy, rv.DecisionOn, rv.rowVersion
        FROM CMS.Revaluations rv
        JOIN CMS.Marks mk ON mk.MarkId = rv.MarkId
        JOIN CMS.Students s ON s.StudentId = mk.StudentId
        JOIN CMS.Courses c ON c.CourseId = mk.CourseId
        WHERE rv.isDeleted = 0
          AND (@ExamId IS NULL OR mk.ExamId = @ExamId)
          AND (@StatusFilter IS NULL OR rv.Status = @StatusFilter)
          AND (@RequestingRole <> 'STU' OR mk.StudentId = @LinkedEntityId)
        ORDER BY rv.createdAt DESC;
        RETURN;
    END;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Submit'
        BEGIN
            DECLARE @MarkStudentId INT;
            DECLARE @OldMarks DECIMAL(6,2);
            SELECT @MarkStudentId = StudentId, @OldMarks = COALESCE(MarksObtained, 0)
            FROM CMS.Marks WHERE MarkId = @MarkId AND isDeleted = 0;

            IF @MarkStudentId IS NULL THROW 50001, 'Mark entry not found.', 1;
            IF @RequestingRole = 'STU' AND @MarkStudentId <> @LinkedEntityId
                THROW 50003, 'Forbidden: cannot request revaluation for another student.', 1;

            INSERT INTO CMS.Revaluations (TenantId, MarkId, RequestedBy, OldMarks, Status, Remarks, createdBy, createdAt, logs, correlationId)
            VALUES (@TenantId,
            @MarkId, @RequestingUserId, @OldMarks, 'Pending', @Remarks, @ActingUserName, @Now, N'Revaluation requested', @CorrelationId);
            SET @RevaluationId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'Decide'
        BEGIN
            IF @Decision NOT IN ('Approved','Rejected')
                THROW 50004, 'Decision must be Approved or Rejected.', 1;

            DECLARE @TargetMarkId BIGINT;
            DECLARE @CurrStatus VARCHAR(20);
            DECLARE @CurrRowVer BINARY(8);

            SELECT @TargetMarkId = MarkId, @CurrStatus = Status, @CurrRowVer = rowVersion
            FROM CMS.Revaluations WITH (UPDLOCK, HOLDLOCK)
            WHERE RevaluationId = @RevaluationId AND isDeleted = 0;

            IF @CurrStatus IS NULL THROW 50001, 'Revaluation not found.', 1;
            IF @CurrStatus <> 'Pending' THROW 50004, 'Revaluation already decided.', 1;
            IF @RowVer IS NOT NULL AND @CurrRowVer <> @RowVer THROW 50009, 'Concurrency conflict on Revaluations.', 1;

            IF @Decision = 'Approved'
            BEGIN
                DECLARE @MaxMarks DECIMAL(6,2), @RevExamId INT, @RevStudentId INT, @RevCourseId INT;
                SELECT @MaxMarks = es.MaxMarks, @RevExamId = mk.ExamId, @RevStudentId = mk.StudentId, @RevCourseId = mk.CourseId
                FROM CMS.Marks mk
                LEFT JOIN CMS.ExamSchedules es ON es.ScheduleId = mk.ExamScheduleId
                WHERE mk.MarkId = @TargetMarkId;

                IF @NewMarks IS NULL OR @NewMarks < 0 OR (@MaxMarks IS NOT NULL AND @NewMarks > @MaxMarks)
                    THROW 50004, 'MAX_EXCEEDED: NewMarks exceeds schedule MaxMarks.', 1;

                UPDATE CMS.Marks
                SET MarksObtained = @NewMarks, IsAbsent = 0, updatedBy = @ActingUserName, updatedAt = @Now,
                    correlationId = @CorrelationId, logs = N'Updated via approved revaluation'
                WHERE MarkId = @TargetMarkId;

                DECLARE @TargetResultId INT = (
                    SELECT ResultId FROM CMS.Results
                    WHERE ExamId = @RevExamId AND StudentId = @RevStudentId AND isDeleted = 0
                );

                IF @TargetResultId IS NOT NULL
                BEGIN
                    DECLARE @RevSchemeId INT, @RevPassPct DECIMAL(5,2), @RevMinInt DECIMAL(5,2), @RevMinExt DECIMAL(5,2);
                    SELECT @RevSchemeId = p.GradeSchemeId, @RevPassPct = gs.PassMarksPercent,
                           @RevMinInt = gs.MinSubjectInternalPercent, @RevMinExt = gs.MinSubjectExternalPercent
                    FROM CMS.Exams ex
                    JOIN CMS.Programs p ON p.ProgramId = ex.ProgramId
                    JOIN CMS.GradeSchemes gs ON gs.GradeSchemeId = p.GradeSchemeId
                    WHERE ex.ExamId = @RevExamId AND ex.isDeleted = 0;

                    DECLARE @CInt DECIMAL(6,2) = 0, @CExt DECIMAL(6,2) = 0, @CTot DECIMAL(6,2) = 0, @CMax DECIMAL(6,2) = 100.00;
                    DECLARE @CIntMax DECIMAL(6,2) = 0, @CExtMax DECIMAL(6,2) = 0, @CCoursePass DECIMAL(5,2);
                    DECLARE @CHasMal BIT = 0, @CHasAbs BIT = 0;

                    SELECT
                        @CInt = SUM(CASE WHEN et.Category IN ('Internal','MidTerm','Practical') THEN COALESCE(mk.MarksObtained, 0) ELSE 0 END),
                        @CExt = SUM(CASE WHEN et.Category = 'SemesterEnd' THEN COALESCE(mk.MarksObtained, 0) ELSE 0 END),
                        @CIntMax = SUM(CASE WHEN et.Category IN ('Internal','MidTerm','Practical') THEN COALESCE(es.MaxMarks, 0) ELSE 0 END),
                        @CExtMax = SUM(CASE WHEN et.Category = 'SemesterEnd' THEN COALESCE(es.MaxMarks, 0) ELSE 0 END),
                        @CHasMal = MAX(CAST(mk.IsMalpractice AS INT)),
                        @CHasAbs = MAX(CAST(mk.IsAbsent AS INT)),
                        @CCoursePass = MAX(c.PassMarksPercent)
                    FROM CMS.Marks mk
                    JOIN CMS.Courses c ON c.CourseId = mk.CourseId
                    JOIN CMS.ExamTypes et ON et.ExamTypeId = mk.ExamTypeId
                    LEFT JOIN CMS.ExamSchedules es ON es.ScheduleId = mk.ExamScheduleId
                    WHERE mk.ExamId = @RevExamId AND mk.StudentId = @RevStudentId AND mk.CourseId = @RevCourseId AND mk.isDeleted = 0;

                    SET @CTot = @CInt + @CExt;
                    SET @CMax = NULLIF(@CIntMax + @CExtMax, 0);
                    DECLARE @CPct DECIMAL(5,2) = COALESCE(ROUND(100.0 * @CTot / COALESCE(@CMax, 100.00), 2), 0.00);
                    DECLARE @CIntPct DECIMAL(5,2) = CASE WHEN @CIntMax > 0 THEN ROUND(100.0 * @CInt / @CIntMax, 2) ELSE 100.00 END;
                    DECLARE @CExtPct DECIMAL(5,2) = CASE WHEN @CExtMax > 0 THEN ROUND(100.0 * @CExt / @CExtMax, 2) ELSE 100.00 END;

                    DECLARE @NewGrade NVARCHAR(4) = N'F', @NewGp DECIMAL(4,2) = 0.00, @NewPass BIT = 0;
                    IF @CHasMal = 0 AND @CHasAbs = 0
                       AND @CPct >= COALESCE(@CCoursePass, @RevPassPct)
                       AND (@RevMinInt IS NULL OR @CIntPct >= @RevMinInt)
                       AND (@RevMinExt IS NULL OR @CExtPct >= @RevMinExt)
                    BEGIN
                        SELECT TOP (1) @NewGrade = d.Grade, @NewGp = d.GradePoint, @NewPass = d.IsPassGrade
                        FROM CMS.GradeSchemeDetails d
                        WHERE d.GradeSchemeId = @RevSchemeId AND d.isDeleted = 0
                          AND @CPct BETWEEN d.MinPercent AND d.MaxPercent
                        ORDER BY d.MinPercent DESC;
                    END

                    UPDATE CMS.ResultDetails
                    SET InternalMarks = @CInt, ExternalMarks = @CExt, TotalMarks = @CTot,
                        Grade = COALESCE(@NewGrade, N'F'), GradePoint = COALESCE(@NewGp, 0.00), IsPass = COALESCE(@NewPass, 0),
                        updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId,
                        logs = N'Recalculated via revaluation approval'
                    WHERE ResultId = @TargetResultId AND CourseId = @RevCourseId AND isDeleted = 0;

                    DECLARE @SumMarks DECIMAL(8,2), @SumMax DECIMAL(8,2), @NewSgpa DECIMAL(4,2), @NewBacklogs INT, @AnyStuMal BIT;
                    SELECT
                        @SumMarks = SUM(rd.TotalMarks),
                        @NewSgpa = COALESCE(CAST(ROUND(SUM(rd.Credits * rd.GradePoint) / NULLIF(SUM(rd.Credits), 0), 2) AS DECIMAL(4,2)), 0.00),
                        @NewBacklogs = SUM(CASE WHEN rd.IsPass = 0 THEN 1 ELSE 0 END)
                    FROM CMS.ResultDetails rd
                    WHERE rd.ResultId = @TargetResultId AND rd.isDeleted = 0;

                    SELECT @SumMax = COALESCE(NULLIF(SUM(es.MaxMarks), 0), 100.00)
                    FROM CMS.Marks mk
                    JOIN CMS.ExamSchedules es ON es.ScheduleId = mk.ExamScheduleId AND es.isDeleted = 0
                    WHERE mk.ExamId = @RevExamId AND mk.StudentId = @RevStudentId AND mk.isDeleted = 0
                      AND mk.CourseId IN (SELECT CourseId FROM CMS.ResultDetails WHERE ResultId = @TargetResultId AND isDeleted = 0);

                    SELECT @AnyStuMal = CASE WHEN MAX(CAST(mk.IsMalpractice AS INT)) = 1 THEN 1 ELSE 0 END
                    FROM CMS.Marks mk
                    WHERE mk.ExamId = @RevExamId AND mk.StudentId = @RevStudentId AND mk.isDeleted = 0;

                    DECLARE @PriorSumSgpa DECIMAL(8,2) = 0, @PriorCnt INT = 0;
                    SELECT @PriorSumSgpa = COALESCE(SUM(Sgpa), 0), @PriorCnt = COUNT(1)
                    FROM CMS.Results
                    WHERE StudentId = @RevStudentId AND ExamId <> @RevExamId AND isDeleted = 0;

                    UPDATE CMS.Results
                    SET TotalMarks   = COALESCE(@SumMarks, TotalMarks),
                        [Percentage] = COALESCE(CAST(ROUND(100.0 * @SumMarks / NULLIF(@SumMax, 0), 2) AS DECIMAL(5,2)), [Percentage]),
                        Sgpa         = COALESCE(@NewSgpa, Sgpa),
                        Cgpa         = CAST(ROUND((@PriorSumSgpa + COALESCE(@NewSgpa, 0)) / (@PriorCnt + 1), 2) AS DECIMAL(4,2)),
                        BacklogCount = COALESCE(@NewBacklogs, BacklogCount),
                        ResultStatus = CASE WHEN @AnyStuMal = 1 THEN 'Withheld' WHEN COALESCE(@NewBacklogs, 0) > 0 THEN 'Fail' ELSE 'Pass' END,
                        updatedBy    = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId,
                        logs         = N'Recalculated via revaluation approval'
                    WHERE ResultId = @TargetResultId;
                END
            END

            UPDATE CMS.Revaluations
            SET Status = @Decision, NewMarks = @NewMarks, Remarks = COALESCE(@Remarks, Remarks),
                DecisionBy = @RequestingUserId, DecisionOn = @Now,
                updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId,
                logs = CONCAT(N'Revaluation ', @Decision)
            WHERE RevaluationId = @RevaluationId;
        END
        ELSE
            THROW 50004, 'Unsupported Revaluation action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Revaluations', CONVERT(NVARCHAR(50), @RevaluationId),
                CASE WHEN @Action = 'Submit' THEN 'Create' WHEN @Decision = 'Approved' THEN 'Approve' ELSE 'Reject' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Revaluation ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_EXM_Result_Publish
      Purpose        : Publishes processed Results for an Exam, updates
                       Exams.Status to Published, queues deduplicated InApp
                       notifications for students & parents, and logs AuditLog.
   2. Parameters     :
      - @ExamId           | INT                   | INPUT | Target ExamId
      - @RequestingUserId | INT                   | INPUT | Exam Controller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Acting username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:48:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:48:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Exams (Read, Update)
      - CMS.Results (Read, Update)
      - CMS.Users (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Notifications (Read, Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_Result_Publish
    @ExamId           INT,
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
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @ExamName NVARCHAR(120);
    DECLARE @ExamStatus VARCHAR(20);

    SELECT @ExamName = Name, @ExamStatus = Status FROM CMS.Exams WHERE ExamId = @ExamId AND isDeleted = 0;

    IF @ExamStatus IS NULL THROW 50001, 'Exam not found.', 1;
    IF @ExamStatus <> 'Processed' THROW 50004, 'INVALID_STATE_TRANSITION: Exam results must be Processed before publishing.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE CMS.Results
        SET PublishedOn = @Now, updatedBy = @ActingUserName, updatedAt = @Now,
            correlationId = @CorrelationId, logs = N'Result published'
        WHERE ExamId = @ExamId AND isDeleted = 0;

        DECLARE @PublishedCount INT = @@ROWCOUNT;

        UPDATE CMS.Exams
        SET Status = 'Published', updatedBy = @ActingUserName, updatedAt = @Now,
            correlationId = @CorrelationId, logs = N'Exam published'
        WHERE ExamId = @ExamId;

        INSERT INTO CMS.Notifications (TenantId, UserId, Channel, Title, [Message], DedupeKey, Status, createdBy, createdAt, logs, correlationId)
        SELECT
            @TenantId,
            u.UserId, 'InApp', N'Semester Results Published',
            CONCAT(N'Results for ', @ExamName, N' have been published. SGPA: ', r.Sgpa, N'.'),
            CONCAT(N'RES:STU:', @ExamId, N':', r.StudentId), 'Queued', @ActingUserName, @Now,
            N'Result published notification queued', @CorrelationId
        FROM CMS.Results r
        JOIN CMS.Users u ON u.LinkedEntityType = 'Student' AND u.LinkedEntityId = r.StudentId AND u.isDeleted = 0 AND u.IsActive = 1
        WHERE r.ExamId = @ExamId AND r.isDeleted = 0
          AND NOT EXISTS (SELECT 1 FROM CMS.Notifications n WHERE n.DedupeKey = CONCAT(N'RES:STU:', @ExamId, N':', r.StudentId));

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Exams', CONVERT(NVARCHAR(50), @ExamId), 'Publish', N'{"status":"Processed"}',
                CONCAT(N'{"status":"Published","publishedCount":', @PublishedCount, N'}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Exam results published');

        COMMIT TRANSACTION;

        SELECT @PublishedCount AS PublishedCount;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_EXM_Result_GetStudent
      Purpose        : Returns role-scoped published examination results and
                       subject-wise ResultDetails grade card dataset for a
                       student (FR-EXM-07).
   2. Parameters     :
      - @StudentId        | INT         | INPUT | Target StudentId
      - @ExamId           | INT NULL    | INPUT | Optional ExamId for grade card
      - @RequestingUserId | INT         | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT | Caller RoleCode
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:48:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:48:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Results (Read)
      - CMS.ResultDetails (Read)
      - CMS.Exams (Read)
      - CMS.Courses (Read)
      - CMS.Students (Read)
      - CMS.Programs (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Users (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_Result_GetStudent
    @StudentId        INT,
    @ExamId           INT = NULL,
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

    IF NOT (
        @RequestingRole IN ('SA','RG','EXC','MG','HOD')
        OR (@RequestingRole = 'STU' AND @StudentId = @LinkedEntityId)
        OR (@RequestingRole = 'PAR' AND EXISTS (
            SELECT 1 FROM CMS.StudentGuardians sg
            JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
            WHERE sg.StudentId = @StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
        ))
    )
        THROW 50003, 'Forbidden: cannot view results for this student.', 1;

    SELECT
        r.ResultId, r.ExamId, ex.Name AS ExamName, ex.SemesterNo,
        s.EnrolmentNo, s.RollNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
        p.Code AS ProgramCode, p.Name AS ProgramName,
        r.TotalMarks, r.[Percentage], r.Sgpa, r.Cgpa, r.ResultStatus, r.BacklogCount, r.PublishedOn
    FROM CMS.Results r
    JOIN CMS.Exams ex ON ex.ExamId = r.ExamId
    JOIN CMS.Students s ON s.StudentId = r.StudentId
    JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
    WHERE r.StudentId = @StudentId
      AND (@ExamId IS NULL OR r.ExamId = @ExamId)
      AND r.isDeleted = 0
      AND (@RequestingRole NOT IN ('STU','PAR') OR r.PublishedOn IS NOT NULL)
    ORDER BY ex.SemesterNo DESC, r.ResultId DESC;

    IF @ExamId IS NOT NULL
    BEGIN
        SELECT
            rd.ResultDetailId, rd.CourseId, c.Code AS CourseCode, c.Name AS CourseName,
            rd.Credits, rd.InternalMarks, rd.ExternalMarks, rd.TotalMarks, rd.Grade, rd.GradePoint, rd.IsPass
        FROM CMS.ResultDetails rd
        JOIN CMS.Results r ON r.ResultId = rd.ResultId
        JOIN CMS.Courses c ON c.CourseId = rd.CourseId
        WHERE r.StudentId = @StudentId AND r.ExamId = @ExamId
          AND rd.isDeleted = 0 AND r.isDeleted = 0
          AND (@RequestingRole NOT IN ('STU','PAR') OR r.PublishedOn IS NOT NULL)
        ORDER BY c.Code;
    END
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_EXM_Analytics_Get
      Purpose        : Returns exam pass %, grade distribution, subject-wise
                       performance, and top-10 SGPA toppers for an Exam
                       (FR-EXM-08).
   2. Parameters     :
      - @ExamId | INT | INPUT | Target ExamId
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:48:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:48:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Results (Read)
      - CMS.ResultDetails (Read)
      - CMS.Courses (Read)
      - CMS.Students (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_Analytics_Get
    @ExamId INT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    -- 1. Overall pass/fail summary
    SELECT
        COUNT(1) AS TotalStudents,
        SUM(CASE WHEN ResultStatus = 'Pass' THEN 1 ELSE 0 END) AS PassedCount,
        SUM(CASE WHEN ResultStatus = 'Fail' THEN 1 ELSE 0 END) AS FailedCount,
        SUM(CASE WHEN ResultStatus = 'Withheld' THEN 1 ELSE 0 END) AS WithheldCount,
        CAST(ROUND(100.0 * SUM(CASE WHEN ResultStatus = 'Pass' THEN 1 ELSE 0 END) / NULLIF(COUNT(1), 0), 2) AS DECIMAL(5,2)) AS PassPercent,
        CAST(AVG(Sgpa) AS DECIMAL(4,2)) AS AverageSgpa
    FROM CMS.Results
    WHERE ExamId = @ExamId AND isDeleted = 0;

    -- 2. Grade distribution
    SELECT
        rd.Grade, COUNT(1) AS SubjectGradeCount
    FROM CMS.ResultDetails rd
    JOIN CMS.Results r ON r.ResultId = rd.ResultId
    WHERE r.ExamId = @ExamId AND r.isDeleted = 0 AND rd.isDeleted = 0
    GROUP BY rd.Grade
    ORDER BY rd.Grade;

    -- 3. Subject-wise pass % and average marks
    SELECT
        c.CourseId, c.Code AS CourseCode, c.Name AS CourseName,
        COUNT(1) AS AppearedCount,
        SUM(CASE WHEN rd.IsPass = 1 THEN 1 ELSE 0 END) AS PassedCount,
        CAST(ROUND(100.0 * SUM(CASE WHEN rd.IsPass = 1 THEN 1 ELSE 0 END) / NULLIF(COUNT(1), 0), 2) AS DECIMAL(5,2)) AS PassPercent,
        CAST(AVG(rd.TotalMarks) AS DECIMAL(6,2)) AS AverageMarks
    FROM CMS.ResultDetails rd
    JOIN CMS.Results r ON r.ResultId = rd.ResultId
    JOIN CMS.Courses c ON c.CourseId = rd.CourseId
    WHERE r.ExamId = @ExamId AND r.isDeleted = 0 AND rd.isDeleted = 0
    GROUP BY c.CourseId, c.Code, c.Name
    ORDER BY c.Code;

    -- 4. Top 10 Toppers
    SELECT TOP (10)
        r.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
        r.TotalMarks, r.[Percentage], r.Sgpa, r.Cgpa
    FROM CMS.Results r
    JOIN CMS.Students s ON s.StudentId = r.StudentId
    WHERE r.ExamId = @ExamId AND r.ResultStatus = 'Pass' AND r.isDeleted = 0
    ORDER BY r.Sgpa DESC, r.TotalMarks DESC;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_EXM_Backlogs_Manage
      Purpose        : Manages student academic backlogs, odd/even next-to-next
                       semester eligibility (FailedSem + 2, same parity),
                       one-time clearance registration, and legacy seeding.
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_EXM_Backlogs_Manage
    @Action               VARCHAR(25),
    @ProgramId            INT = NULL,
    @StudentId            INT = NULL,
    @StatusFilter         VARCHAR(20) = NULL,
    @TargetExamId         INT = NULL,
    @AllowOneTimeClearance BIT = 0,
    @BacklogIdsJson       NVARCHAR(MAX) = NULL,
    @RequestingUserId     INT = 1,
    @ActingUserName       NVARCHAR(100) = N'anb',
    @CorrelationId        UNIQUEIDENTIFIER = NULL,
    @TenantId             INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    IF @Action = 'SeedFromResults'
    BEGIN
        INSERT INTO CMS.StudentBacklogs (
            TenantId, StudentId, ProgramId, CourseId, OriginExamId, OriginResultId,
            FailedSemesterNo, EligibleFromSemesterNo, AttemptCount, Status,
            createdBy, createdAt, logs, correlationId
        )
        SELECT DISTINCT
            @TenantId,
            r.StudentId,
            e.ProgramId,
            rd.CourseId,
            r.ExamId,
            r.ResultId,
            COALESCE(c.SemesterNo, e.SemesterNo),
            CAST(COALESCE(c.SemesterNo, e.SemesterNo) + 2 AS TINYINT),
            1,
            'Open',
            @ActingUserName,
            @Now,
            N'Seeded from historical ResultDetails fail',
            @CorrelationId
        FROM CMS.ResultDetails rd
        JOIN CMS.Results r ON r.ResultId = rd.ResultId AND r.isDeleted = 0
        JOIN CMS.Exams e ON e.ExamId = r.ExamId AND e.isDeleted = 0
        JOIN CMS.Courses c ON c.CourseId = rd.CourseId
        WHERE rd.isDeleted = 0
          AND rd.IsPass = 0
          AND (@ProgramId IS NULL OR e.ProgramId = @ProgramId)
          AND NOT EXISTS (
              SELECT 1 FROM CMS.StudentBacklogs sb
              WHERE sb.TenantId = @TenantId AND sb.StudentId = r.StudentId AND sb.CourseId = rd.CourseId AND sb.isDeleted = 0
          );

        SELECT @@ROWCOUNT AS SeededCount;
        RETURN;
    END

    IF @Action = 'List'
    BEGIN
        DECLARE @TargetSem TINYINT = NULL;
        IF @TargetExamId IS NOT NULL
            SELECT @TargetSem = SemesterNo FROM CMS.Exams WHERE ExamId = @TargetExamId AND isDeleted = 0;

        SELECT
            sb.BacklogId,
            sb.StudentId,
            st.EnrolmentNo,
            CONCAT(st.FirstName, N' ', st.LastName) AS StudentName,
            st.CurrentSemesterNo,
            st.Status AS StudentStatus,
            sb.ProgramId,
            p.Code AS ProgramCode,
            p.DurationSemesters,
            sb.CourseId,
            c.Code AS CourseCode,
            c.Name AS CourseName,
            sb.OriginExamId,
            oe.Name AS OriginExamName,
            sb.FailedSemesterNo,
            sb.EligibleFromSemesterNo,
            sb.AttemptCount,
            sb.Status,
            sb.RegisteredExamId,
            re.Name AS RegisteredExamName,
            sb.ClearedExamId,
            ce.Name AS ClearedExamName,
            sb.ClearedOn,
            sb.IsOneTimeClearance,
            CAST(CASE
                WHEN sb.Status = 'Cleared' THEN 0
                WHEN @AllowOneTimeClearance = 1 THEN 1
                WHEN COALESCE(@TargetSem, st.CurrentSemesterNo) >= p.DurationSemesters THEN 1
                WHEN COALESCE(@TargetSem, st.CurrentSemesterNo) >= sb.EligibleFromSemesterNo
                     AND ((COALESCE(@TargetSem, st.CurrentSemesterNo) - sb.FailedSemesterNo) % 2) = 0 THEN 1
                ELSE 0
            END AS BIT) AS IsEligibleForTarget,
            CASE
                WHEN sb.Status = 'Cleared' THEN CONCAT(N'Cleared on ', CONVERT(VARCHAR(10), sb.ClearedOn, 120))
                WHEN @AllowOneTimeClearance = 1 THEN N'One-Time Clearance Mode Enabled'
                WHEN COALESCE(@TargetSem, st.CurrentSemesterNo) >= p.DurationSemesters THEN N'Final-Year / Supplementary Eligible'
                WHEN COALESCE(@TargetSem, st.CurrentSemesterNo) < sb.EligibleFromSemesterNo
                    THEN CONCAT(N'Eligible from Sem ', sb.EligibleFromSemesterNo, N' (next-to-next ', CASE WHEN sb.FailedSemesterNo % 2 = 1 THEN N'Odd' ELSE N'Even' END, N' cycle)')
                WHEN ((COALESCE(@TargetSem, st.CurrentSemesterNo) - sb.FailedSemesterNo) % 2) <> 0
                    THEN CONCAT(N'Requires ', CASE WHEN sb.FailedSemesterNo % 2 = 1 THEN N'Odd' ELSE N'Even' END, N' semester exam (failed Sem ', sb.FailedSemesterNo, N')')
                ELSE CONCAT(N'Eligible in Sem ', COALESCE(@TargetSem, st.CurrentSemesterNo), N' (', CASE WHEN sb.FailedSemesterNo % 2 = 1 THEN N'Odd' ELSE N'Even' END, N'-to-', CASE WHEN sb.FailedSemesterNo % 2 = 1 THEN N'Odd' ELSE N'Even' END, N')')
            END AS EligibilityNote
        FROM CMS.StudentBacklogs sb
        JOIN CMS.Students st ON st.StudentId = sb.StudentId AND st.isDeleted = 0
        JOIN CMS.Programs p ON p.ProgramId = sb.ProgramId
        JOIN CMS.Courses c ON c.CourseId = sb.CourseId
        JOIN CMS.Exams oe ON oe.ExamId = sb.OriginExamId
        LEFT JOIN CMS.Exams re ON re.ExamId = sb.RegisteredExamId
        LEFT JOIN CMS.Exams ce ON ce.ExamId = sb.ClearedExamId
        WHERE sb.isDeleted = 0
          AND (@ProgramId IS NULL OR sb.ProgramId = @ProgramId)
          AND (@StudentId IS NULL OR sb.StudentId = @StudentId)
          AND (@StatusFilter IS NULL OR @StatusFilter = '' OR sb.Status = @StatusFilter)
        ORDER BY CASE sb.Status WHEN 'Open' THEN 0 WHEN 'Registered' THEN 1 ELSE 2 END, sb.FailedSemesterNo ASC, st.EnrolmentNo ASC;
        RETURN;
    END

    IF @Action = 'Register'
    BEGIN
        IF @TargetExamId IS NULL
            THROW 50004, 'TargetExamId is required to register backlog students.', 1;

        DECLARE @RegExamSem TINYINT;
        DECLARE @RegExamStatus VARCHAR(20);
        SELECT @RegExamSem = SemesterNo, @RegExamStatus = Status FROM CMS.Exams WHERE ExamId = @TargetExamId AND isDeleted = 0;
        IF @RegExamSem IS NULL
            THROW 50001, 'Target exam cycle not found.', 1;
        IF @RegExamStatus = 'Published'
            THROW 50004, 'Cannot register backlogs to an already published exam.', 1;

        DECLARE @Ids TABLE (Id BIGINT PRIMARY KEY);
        INSERT INTO @Ids (Id)
        SELECT DISTINCT TRY_CAST([value] AS BIGINT)
        FROM OPENJSON(COALESCE(@BacklogIdsJson, N'[]'))
        WHERE TRY_CAST([value] AS BIGINT) IS NOT NULL;

        IF NOT EXISTS (SELECT 1 FROM @Ids)
            THROW 50004, 'Select at least one open backlog to register.', 1;

        DECLARE @IneligibleMsg NVARCHAR(400);
        SELECT TOP (1)
            @IneligibleMsg = CONCAT(st.EnrolmentNo, N' / ', c.Code, N': Failed Sem ', sb.FailedSemesterNo,
                N' is eligible from Sem ', sb.EligibleFromSemesterNo, N' in matching ',
                CASE WHEN sb.FailedSemesterNo % 2 = 1 THEN N'Odd' ELSE N'Even' END,
                N' semesters (selected exam is Sem ', @RegExamSem, N'). Enable One-Time Clearance if overriding.')
        FROM @Ids i
        JOIN CMS.StudentBacklogs sb ON sb.BacklogId = i.Id AND sb.isDeleted = 0
        JOIN CMS.Students st ON st.StudentId = sb.StudentId
        JOIN CMS.Programs p ON p.ProgramId = sb.ProgramId
        JOIN CMS.Courses c ON c.CourseId = sb.CourseId
        WHERE @AllowOneTimeClearance = 0
          AND st.CurrentSemesterNo < p.DurationSemesters
          AND @RegExamSem < p.DurationSemesters
          AND (@RegExamSem < sb.EligibleFromSemesterNo OR ((@RegExamSem - sb.FailedSemesterNo) % 2) <> 0);

        IF @IneligibleMsg IS NOT NULL
            THROW 50004, @IneligibleMsg, 1;

        UPDATE sb
        SET sb.Status             = 'Registered',
            sb.RegisteredExamId   = @TargetExamId,
            sb.IsOneTimeClearance = @AllowOneTimeClearance,
            sb.updatedBy          = @ActingUserName,
            sb.updatedAt          = @Now,
            sb.correlationId      = @CorrelationId,
            sb.logs               = CONCAT(N'Registered for ExamId ', @TargetExamId, CASE WHEN @AllowOneTimeClearance = 1 THEN N' (One-Time Clearance)' ELSE N'' END)
        FROM CMS.StudentBacklogs sb
        JOIN @Ids i ON i.Id = sb.BacklogId
        WHERE sb.isDeleted = 0 AND sb.Status IN ('Open','Registered');

        SELECT @@ROWCOUNT AS RegisteredCount;
        RETURN;
    END

    IF @Action = 'DropRegistration'
    BEGIN
        DECLARE @DropIds TABLE (Id BIGINT PRIMARY KEY);
        INSERT INTO @DropIds (Id)
        SELECT DISTINCT TRY_CAST([value] AS BIGINT)
        FROM OPENJSON(COALESCE(@BacklogIdsJson, N'[]'))
        WHERE TRY_CAST([value] AS BIGINT) IS NOT NULL;

        UPDATE sb
        SET sb.Status             = 'Open',
            sb.RegisteredExamId   = NULL,
            sb.IsOneTimeClearance = 0,
            sb.updatedBy          = @ActingUserName,
            sb.updatedAt          = @Now,
            sb.correlationId      = @CorrelationId,
            sb.logs               = N'Backlog registration dropped'
        FROM CMS.StudentBacklogs sb
        JOIN @DropIds i ON i.Id = sb.BacklogId
        WHERE sb.isDeleted = 0 AND sb.Status = 'Registered';

        SELECT @@ROWCOUNT AS DroppedCount;
        RETURN;
    END

    ;THROW 50004, 'Unsupported Backlogs action.', 1;
END;
GO
