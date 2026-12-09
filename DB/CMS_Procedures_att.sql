/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_att.sql
   Purpose     : Attendance Management stored procedures (Bulk TVP session
                 marking + <75% alert queuing, edit window & HOD unlock
                 requests, shortage & condonation reports, and staff biometric
                 sync/attendance) under the CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_ATT_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 14:44:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 14:44:00 IST (anb) - Initial ATT procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ATT_Attendance_SaveBulk
      Purpose        : Inserts an AttendanceSession and bulk AttendanceDetails
                       via TVP, rejects duplicate slot sessions (409), detects
                       students falling below ThresholdPercent (<75%), logs
                       AttendanceAlerts, queues Notifications, and writes AuditLog.
   2. Parameters     :
      - @SessionInfo      | NVARCHAR(MAX)                 | INPUT  | JSON {academicYearId,sectionId,courseId,employeeId,periodId,sessionDate,timetableEntryId}
      - @Details          | CMS.AttendanceDetailType TVP  | INPUT  | Student attendance marks
      - @ThresholdPercent | DECIMAL(5,2) = 75.00          | INPUT  | Shortage alert threshold %
      - @RequestingUserId | INT                           | INPUT  | Faculty/caller UserId
      - @RequestingRole   | VARCHAR(10)                   | INPUT  | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)                 | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL         | INPUT  | API trace correlation ID
      - @SessionId        | BIGINT OUTPUT                 | OUTPUT | Created SessionId
      - @AlertsQueued     | INT OUTPUT                    | OUTPUT | Count of alerts queued
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:44:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:44:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AttendanceSessions (Read, Insert)
      - CMS.AttendanceDetails (Read, Insert)
      - CMS.AttendanceAlerts (Insert)
      - CMS.Notifications (Read, Insert)
      - CMS.SubjectAllocations (Read)
      - CMS.Substitutions (Read)
      - CMS.TimetableEntries (Read)
      - CMS.Courses (Read)
      - CMS.Users (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ATT_Attendance_SaveBulk
    @SessionInfo      NVARCHAR(MAX),
    @Details          CMS.AttendanceDetailType READONLY,
    @ThresholdPercent DECIMAL(5,2) = 75.00,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10) = 'FAC',
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @SessionId        BIGINT OUTPUT,
    @AlertsQueued     INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @SessionInfo IS NULL OR ISJSON(@SessionInfo) = 0
        THROW 50004, 'SessionInfo must be valid JSON.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @AcademicYearId INT = TRY_CAST(JSON_VALUE(@SessionInfo, '$.academicYearId') AS INT);
    DECLARE @SectionId INT      = TRY_CAST(JSON_VALUE(@SessionInfo, '$.sectionId') AS INT);
    DECLARE @CourseId INT       = TRY_CAST(JSON_VALUE(@SessionInfo, '$.courseId') AS INT);
    DECLARE @EmployeeId INT     = TRY_CAST(JSON_VALUE(@SessionInfo, '$.employeeId') AS INT);
    DECLARE @PeriodId INT       = TRY_CAST(JSON_VALUE(@SessionInfo, '$.periodId') AS INT);
    DECLARE @SessionDate DATE   = TRY_CAST(JSON_VALUE(@SessionInfo, '$.sessionDate') AS DATE);
    DECLARE @TimetableEntryId INT = TRY_CAST(JSON_VALUE(@SessionInfo, '$.timetableEntryId') AS INT);

    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);
    IF @EmployeeId IS NULL SET @EmployeeId = @LinkedEmpId;
    IF @EmployeeId IS NULL
        SELECT TOP (1) @EmployeeId = sa.EmployeeId
        FROM CMS.SubjectAllocations sa
        WHERE sa.SectionId = @SectionId AND sa.CourseId = @CourseId
          AND sa.AcademicYearId = @AcademicYearId AND sa.isDeleted = 0;
    IF @EmployeeId IS NULL
        SELECT TOP (1) @EmployeeId = tt.EmployeeId
        FROM CMS.TimetableEntries tt
        WHERE tt.SectionId = @SectionId AND tt.CourseId = @CourseId
          AND tt.AcademicYearId = @AcademicYearId AND tt.isDeleted = 0;
    IF @EmployeeId IS NULL AND @RequestingRole IN ('SA', 'RG', 'MG', 'HOD')
        SELECT TOP (1) @EmployeeId = e.EmployeeId
        FROM CMS.Employees e
        WHERE e.TenantId = @TenantId AND e.isDeleted = 0
        ORDER BY e.EmployeeId ASC;
    IF @EmployeeId IS NULL
        THROW 50004, 'ATT_MARKER_REQUIRED: Specify an EmployeeId or link an employee account before marking attendance.', 1;

    SET @SessionId = NULL;
    SET @AlertsQueued = 0;

    IF @RequestingRole = 'FAC'
    BEGIN
        IF NOT EXISTS (
            SELECT 1 FROM CMS.SubjectAllocations sa
            WHERE sa.EmployeeId = @LinkedEmpId AND sa.SectionId = @SectionId AND sa.CourseId = @CourseId
              AND sa.AcademicYearId = @AcademicYearId AND sa.isDeleted = 0
        ) AND NOT EXISTS (
            SELECT 1 FROM CMS.Substitutions sub
            JOIN CMS.TimetableEntries tt ON tt.EntryId = sub.EntryId
            WHERE sub.SubstituteEmployeeId = @LinkedEmpId AND sub.SubstitutionDate = @SessionDate
              AND tt.SectionId = @SectionId AND tt.CourseId = @CourseId AND sub.isDeleted = 0
        )
            THROW 50003, 'Forbidden: faculty is not allocated or substituted for this section/course.', 1;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        IF EXISTS (
            SELECT 1 FROM CMS.AttendanceSessions WITH (UPDLOCK, HOLDLOCK)
            WHERE SectionId = @SectionId AND CourseId = @CourseId AND PeriodId = @PeriodId AND SessionDate = @SessionDate AND isDeleted = 0
        )
            THROW 50002, 'DUPLICATE_SESSION: Attendance already marked for this section, course, period, and date.', 1;

        INSERT INTO CMS.AttendanceSessions (
            TenantId,
            AcademicYearId, SectionId, CourseId, EmployeeId, PeriodId, SessionDate, TimetableEntryId, IsLocked,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @AcademicYearId, @SectionId, @CourseId, @EmployeeId, @PeriodId, @SessionDate, @TimetableEntryId, 0,
            @ActingUserName, @Now, N'Attendance session saved', @CorrelationId
        );
        SET @SessionId = SCOPE_IDENTITY();

        INSERT INTO CMS.AttendanceDetails (
            TenantId,
            SessionId, StudentId, Status, Remarks, createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            @SessionId, d.StudentId, d.Status, d.Remarks, @ActingUserName, @Now, N'Attendance marked', @CorrelationId
        FROM @Details d;

        -- Compute shortage alerts for students in this batch dropping below ThresholdPercent
        DECLARE @CourseName NVARCHAR(150) = (SELECT Name FROM CMS.Courses WHERE CourseId = @CourseId);
        DECLARE @LowStudents TABLE (
            StudentId INT NOT NULL PRIMARY KEY,
            Pct       DECIMAL(5,2) NOT NULL
        );

        INSERT INTO @LowStudents (StudentId, Pct)
        SELECT
            ad.StudentId,
            CAST(ROUND(100.0 * SUM(CASE WHEN RTRIM(ad.Status) IN ('P','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(1), 0), 2) AS DECIMAL(5,2))
        FROM CMS.AttendanceDetails ad
        JOIN CMS.AttendanceSessions s ON s.SessionId = ad.SessionId
        WHERE s.AcademicYearId = @AcademicYearId
          AND s.CourseId = @CourseId
          AND s.isDeleted = 0 AND ad.isDeleted = 0
          AND ad.StudentId IN (SELECT StudentId FROM @Details WHERE RTRIM(Status) IN ('A','L'))
        GROUP BY ad.StudentId
        HAVING CAST(ROUND(100.0 * SUM(CASE WHEN RTRIM(ad.Status) IN ('P','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(1), 0), 2) AS DECIMAL(5,2)) < @ThresholdPercent;

        INSERT INTO CMS.AttendanceAlerts (
            TenantId,
            StudentId, CourseId, RecordedPercent, ThresholdPercent, NotifiedOn,
            createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            ls.StudentId, @CourseId, ls.Pct, @ThresholdPercent, @Now,
            @ActingUserName, @Now, N'Attendance shortage alert triggered', @CorrelationId
        FROM @LowStudents ls;

        -- Queue InApp notifications for affected students (deduped per day)
        INSERT INTO CMS.Notifications (
            TenantId,
            UserId, Channel, Title, [Message], DedupeKey, Status, createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            u.UserId,
            'InApp',
            N'Attendance Shortage Alert',
            CONCAT(N'Your attendance in ', @CourseName, N' is ', ls.Pct, N'%, below ', @ThresholdPercent, N'%.'),
            CONCAT(N'ATT:STU:', ls.StudentId, N':', @CourseId, N':', CONVERT(VARCHAR(10), @SessionDate, 23)),
            'Queued',
            @ActingUserName,
            @Now,
            N'Shortage alert queued for student',
            @CorrelationId
        FROM @LowStudents ls
        JOIN CMS.Users u ON u.LinkedEntityType = 'Student' AND u.LinkedEntityId = ls.StudentId AND u.isDeleted = 0 AND u.IsActive = 1
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.Notifications n
            WHERE n.DedupeKey = CONCAT(N'ATT:STU:', ls.StudentId, N':', @CourseId, N':', CONVERT(VARCHAR(10), @SessionDate, 23))
        );
        SET @AlertsQueued = @@ROWCOUNT;

        -- Queue InApp notifications for linked parent accounts (deduped per day)
        INSERT INTO CMS.Notifications (
            TenantId,
            UserId, Channel, Title, [Message], DedupeKey, Status, createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            u.UserId,
            'InApp',
            N'Ward Attendance Shortage Alert',
            CONCAT(N'Attendance in ', @CourseName, N' is ', ls.Pct, N'%, below ', @ThresholdPercent, N'%.'),
            CONCAT(N'ATT:PAR:', ls.StudentId, N':', g.GuardianId, N':', @CourseId, N':', CONVERT(VARCHAR(10), @SessionDate, 23)),
            'Queued',
            @ActingUserName,
            @Now,
            N'Shortage alert queued for guardian',
            @CorrelationId
        FROM @LowStudents ls
        JOIN CMS.StudentGuardians sg ON sg.StudentId = ls.StudentId AND sg.isDeleted = 0
        JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId AND g.UserId IS NOT NULL AND g.isDeleted = 0
        JOIN CMS.Users u ON u.UserId = g.UserId AND u.isDeleted = 0 AND u.IsActive = 1
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.Notifications n
            WHERE n.DedupeKey = CONCAT(N'ATT:PAR:', ls.StudentId, N':', g.GuardianId, N':', @CourseId, N':', CONVERT(VARCHAR(10), @SessionDate, 23))
        );

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'AttendanceSessions', CONVERT(NVARCHAR(50), @SessionId), 'Create', NULL,
            CONCAT(N'{"sectionId":', @SectionId, N',"courseId":', @CourseId, N',"alertsQueued":', @AlertsQueued, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Bulk attendance saved'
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
   1. Procedure Name : CMS.usp_ATT_Report_Shortage
      Purpose        : Lists students whose attendance % is below Threshold
                       (factoring approved AttendanceCondonations) for a
                       Section, optional Course, and date range (FR-ATT-05).
   2. Parameters     :
      - @SectionId | INT          | INPUT | Target SectionId
      - @CourseId  | INT NULL     | INPUT | Optional CourseId (NULL=overall)
      - @Threshold | DECIMAL(5,2) | INPUT | Required minimum % (e.g. 75.00)
      - @FromDate  | DATE NULL    | INPUT | Optional start date filter
      - @ToDate    | DATE NULL    | INPUT | Optional end date filter
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:44:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:44:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AttendanceSessions (Read)
      - CMS.AttendanceDetails (Read)
      - CMS.AttendanceCondonations (Read)
      - CMS.Students (Read)
      - CMS.Sections (Read)
      - CMS.Courses (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ATT_Report_Shortage
    @SectionId INT,
    @CourseId  INT = NULL,
    @Threshold DECIMAL(5,2) = 75.00,
    @FromDate  DATE = NULL,
    @ToDate    DATE = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @AcademicYearId INT;
    DECLARE @SemesterNo TINYINT;
    SELECT @AcademicYearId = AcademicYearId, @SemesterNo = SemesterNo
    FROM CMS.Sections WHERE SectionId = @SectionId AND isDeleted = 0;

    ;WITH Agg AS (
        SELECT
            st.StudentId,
            st.EnrolmentNo,
            st.RollNo,
            CONCAT(st.FirstName, N' ', st.LastName) AS StudentName,
            COUNT(ad.SessionId) AS TotalClasses,
            SUM(CASE WHEN RTRIM(ad.Status) IN ('P','OD') THEN 1 ELSE 0 END) AS AttendedClasses,
            CAST(ROUND(100.0 * SUM(CASE WHEN RTRIM(ad.Status) IN ('P','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(ad.SessionId), 0), 2) AS DECIMAL(5,2)) AS ActualPercent
        FROM CMS.Students st
        JOIN CMS.AttendanceDetails ad ON ad.StudentId = st.StudentId AND ad.isDeleted = 0
        JOIN CMS.AttendanceSessions s ON s.SessionId = ad.SessionId AND s.isDeleted = 0
        WHERE st.isDeleted = 0
          AND s.SectionId = @SectionId
          AND (@CourseId IS NULL OR s.CourseId = @CourseId)
          AND (@FromDate IS NULL OR s.SessionDate >= @FromDate)
          AND (@ToDate IS NULL OR s.SessionDate <= @ToDate)
        GROUP BY st.StudentId, st.EnrolmentNo, st.RollNo, st.FirstName, st.LastName
    )
    SELECT
        a.StudentId,
        a.EnrolmentNo,
        a.RollNo,
        a.StudentName,
        a.TotalClasses,
        a.AttendedClasses,
        a.ActualPercent,
        cond.CondonedPercent,
        COALESCE(cond.CondonedPercent, a.ActualPercent) AS EffectivePercent,
        CASE WHEN cond.CondonationId IS NOT NULL THEN 1 ELSE 0 END AS IsCondoned
    FROM Agg a
    OUTER APPLY (
        SELECT TOP (1) c.CondonationId, c.CondonedPercent
        FROM CMS.AttendanceCondonations c
        WHERE c.StudentId = a.StudentId
          AND c.AcademicYearId = @AcademicYearId
          AND c.SemesterNo = @SemesterNo
          AND c.Status = 'Approved'
          AND c.isDeleted = 0
          AND ((@CourseId IS NOT NULL AND c.CourseId = @CourseId) OR c.CourseId IS NULL)
        ORDER BY CASE WHEN c.CourseId IS NOT NULL THEN 0 ELSE 1 END
    ) cond
    WHERE COALESCE(cond.CondonedPercent, a.ActualPercent) < @Threshold
       OR a.ActualPercent < @Threshold
    ORDER BY EffectivePercent ASC, a.EnrolmentNo ASC;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ATT_Biometric_SyncBatch
      Purpose        : Idempotently ingests biometric device/CSV punches into
                       BiometricRawPunches, rolls up daily InTime/OutTime into
                       EmployeeAttendance, and records BiometricSyncLogs (FR-ATT-06).
   2. Parameters     :
      - @DeviceId         | NVARCHAR(50)          | INPUT  | Biometric device ID
      - @SourceType       | VARCHAR(20)           | INPUT  | CsvUpload/DbPoll/PushApi
      - @BatchRef         | NVARCHAR(100)         | INPUT  | Idempotent batch reference
      - @RowsJson         | NVARCHAR(MAX)         | INPUT  | JSON [{employeeCode, punchTime}]
      - @RequestingUserId | INT NULL              | INPUT  | Operator/worker UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Operator/worker name
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @SyncLogId        | BIGINT OUTPUT         | OUTPUT | Created/existing SyncLogId
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:44:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:44:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.BiometricSyncLogs (Read, Insert, Update)
      - CMS.BiometricRawPunches (Read, Insert)
      - CMS.EmployeeAttendance (Read, Insert, Update)
      - CMS.Employees (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ATT_Biometric_SyncBatch
    @DeviceId         NVARCHAR(50),
    @SourceType       VARCHAR(20),
    @BatchRef         NVARCHAR(100),
    @RowsJson         NVARCHAR(MAX),
    @RequestingUserId INT = NULL,
    @ActingUserName   NVARCHAR(100) = N'BiometricWorker',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @SyncLogId        BIGINT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @RowsJson IS NULL OR ISJSON(@RowsJson) = 0
        THROW 50004, 'RowsJson must be a valid JSON array.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @ReadCount INT = 0;
    DECLARE @InsertedCount INT = 0;
    DECLARE @DupCount INT = 0;
    DECLARE @FailCount INT = 0;
    DECLARE @MaxWatermark DATETIME2(0);

    SELECT TOP (1) @SyncLogId = SyncLogId
    FROM CMS.BiometricSyncLogs
    WHERE DeviceId = @DeviceId AND BatchRef = @BatchRef AND Status IN ('Completed','PartialSuccess');

    IF @SyncLogId IS NOT NULL
    BEGIN
        SELECT * FROM CMS.BiometricSyncLogs WHERE SyncLogId = @SyncLogId;
        RETURN;
    END

    DECLARE @Parsed TABLE (
        DeviceEmployeeCode NVARCHAR(50) NOT NULL,
        PunchTime          DATETIME2(0) NOT NULL,
        EmployeeId         INT NULL
    );

    INSERT INTO @Parsed (DeviceEmployeeCode, PunchTime, EmployeeId)
    SELECT
        LTRIM(RTRIM(JSON_VALUE(value, '$.employeeCode'))),
        TRY_CAST(JSON_VALUE(value, '$.punchTime') AS DATETIME2(0)),
        e.EmployeeId
    FROM OPENJSON(@RowsJson) j
    LEFT JOIN CMS.Employees e ON e.EmployeeCode = LTRIM(RTRIM(JSON_VALUE(j.value, '$.employeeCode'))) AND e.isDeleted = 0
    WHERE TRY_CAST(JSON_VALUE(j.value, '$.punchTime') AS DATETIME2(0)) IS NOT NULL
      AND NULLIF(LTRIM(RTRIM(JSON_VALUE(j.value, '$.employeeCode'))), N'') IS NOT NULL;

    SELECT
        @ReadCount = COUNT(1),
        @FailCount = SUM(CASE WHEN EmployeeId IS NULL THEN 1 ELSE 0 END),
        @MaxWatermark = MAX(PunchTime)
    FROM @Parsed;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO CMS.BiometricSyncLogs (
            TenantId,
            DeviceId, SourceType, BatchRef, WatermarkTimestamp, RecordsRead, Status, SyncedOn,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @DeviceId, @SourceType, @BatchRef, @MaxWatermark, @ReadCount, 'Started', @Now,
            @ActingUserName, @Now, N'Biometric batch started', @CorrelationId
        );
        SET @SyncLogId = SCOPE_IDENTITY();

        SELECT @DupCount = COUNT(1)
        FROM @Parsed p
        WHERE p.EmployeeId IS NOT NULL
          AND EXISTS (
              SELECT 1 FROM CMS.BiometricRawPunches bp
              WHERE bp.DeviceId = @DeviceId AND bp.DeviceEmployeeCode = p.DeviceEmployeeCode AND bp.PunchTime = p.PunchTime
          );

        INSERT INTO CMS.BiometricRawPunches (
            TenantId,
            DeviceId, DeviceEmployeeCode, EmployeeId, PunchTime, SyncLogId,
            createdBy, createdAt, logs, correlationId
        )
        SELECT DISTINCT
            @TenantId,
            @DeviceId, p.DeviceEmployeeCode, p.EmployeeId, p.PunchTime, @SyncLogId,
            @ActingUserName, @Now, N'Raw biometric punch ingested', @CorrelationId
        FROM @Parsed p
        WHERE p.EmployeeId IS NOT NULL
          AND NOT EXISTS (
              SELECT 1 FROM CMS.BiometricRawPunches bp
              WHERE bp.DeviceId = @DeviceId AND bp.DeviceEmployeeCode = p.DeviceEmployeeCode AND bp.PunchTime = p.PunchTime
          );
        SET @InsertedCount = @@ROWCOUNT;

        -- Rollup daily InTime / OutTime into CMS.EmployeeAttendance
        ;WITH DailyRollup AS (
            SELECT
                bp.EmployeeId,
                CAST(bp.PunchTime AS DATE) AS AttendanceDate,
                MIN(bp.PunchTime) AS InTime,
                CASE WHEN MAX(bp.PunchTime) > MIN(bp.PunchTime) THEN MAX(bp.PunchTime) ELSE NULL END AS OutTime
            FROM CMS.BiometricRawPunches bp
            WHERE bp.EmployeeId IS NOT NULL
              AND EXISTS (
                  SELECT 1 FROM @Parsed p
                  WHERE p.EmployeeId = bp.EmployeeId AND CAST(p.PunchTime AS DATE) = CAST(bp.PunchTime AS DATE)
              )
            GROUP BY bp.EmployeeId, CAST(bp.PunchTime AS DATE)
        )
        UPDATE ea
        SET ea.InTime        = dr.InTime,
            ea.OutTime       = dr.OutTime,
            ea.Status        = CASE WHEN dr.OutTime IS NOT NULL AND DATEDIFF(MINUTE, dr.InTime, dr.OutTime) < 240 THEN 'HalfDay' ELSE 'Present' END,
            ea.[Source]      = CASE WHEN @SourceType = 'CsvUpload' THEN 'ManualCsv' ELSE 'Biometric' END,
            ea.DeviceId      = @DeviceId,
            ea.LastSyncLogId = @SyncLogId,
            ea.updatedBy     = @ActingUserName,
            ea.updatedAt     = @Now,
            ea.correlationId = @CorrelationId,
            ea.logs          = N'Updated from biometric sync'
        FROM CMS.EmployeeAttendance ea
        JOIN DailyRollup dr ON dr.EmployeeId = ea.EmployeeId AND dr.AttendanceDate = ea.AttendanceDate
        WHERE ea.isDeleted = 0;

        ;WITH DailyRollup AS (
            SELECT
                bp.EmployeeId,
                CAST(bp.PunchTime AS DATE) AS AttendanceDate,
                MIN(bp.PunchTime) AS InTime,
                CASE WHEN MAX(bp.PunchTime) > MIN(bp.PunchTime) THEN MAX(bp.PunchTime) ELSE NULL END AS OutTime
            FROM CMS.BiometricRawPunches bp
            WHERE bp.EmployeeId IS NOT NULL
              AND EXISTS (
                  SELECT 1 FROM @Parsed p
                  WHERE p.EmployeeId = bp.EmployeeId AND CAST(p.PunchTime AS DATE) = CAST(bp.PunchTime AS DATE)
              )
            GROUP BY bp.EmployeeId, CAST(bp.PunchTime AS DATE)
        )
        INSERT INTO CMS.EmployeeAttendance (
            TenantId,
            EmployeeId, AttendanceDate, InTime, OutTime, Status, [Source], DeviceId, LastSyncLogId,
            createdBy, createdAt, logs, correlationId
        )
        SELECT
            @TenantId,
            dr.EmployeeId, dr.AttendanceDate, dr.InTime, dr.OutTime,
            CASE WHEN dr.OutTime IS NOT NULL AND DATEDIFF(MINUTE, dr.InTime, dr.OutTime) < 240 THEN 'HalfDay' ELSE 'Present' END,
            CASE WHEN @SourceType = 'CsvUpload' THEN 'ManualCsv' ELSE 'Biometric' END,
            @DeviceId, @SyncLogId, @ActingUserName, @Now, N'Inserted from biometric sync', @CorrelationId
        FROM DailyRollup dr
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.EmployeeAttendance ea
            WHERE ea.EmployeeId = dr.EmployeeId AND ea.AttendanceDate = dr.AttendanceDate AND ea.isDeleted = 0
        );

        UPDATE CMS.BiometricSyncLogs
        SET RecordsInserted         = @InsertedCount,
            RecordsSkippedDuplicate = @DupCount,
            RecordsFailed           = @FailCount,
            Status                  = CASE WHEN @FailCount > 0 THEN 'PartialSuccess' ELSE 'Completed' END,
            ErrorSummary            = CASE WHEN @FailCount > 0 THEN CONCAT(@FailCount, N' unmatched employee badge code(s).') ELSE NULL END,
            logs                    = N'Biometric batch finished'
        WHERE SyncLogId = @SyncLogId;

        COMMIT TRANSACTION;

        SELECT * FROM CMS.BiometricSyncLogs WHERE SyncLogId = @SyncLogId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ATT_Session_GetAndEdit
      Purpose        : Fetches faculty scheduled periods for a date, fetches
                       an attendance session grid, or edits an unlocked session
                       within the configured edit window (FR-ATT-01/02).
   2. Parameters     :
      - @Action           | VARCHAR(20)                  | INPUT | GetMySessions / GetGrid / EditWithinWindow
      - @SessionId        | BIGINT NULL                  | INPUT | Target AttendanceSessionId
      - @SessionDate      | DATE NULL                    | INPUT | Date for GetMySessions
      - @EditWindowHours  | INT = 24                     | INPUT | Allowed edit window in hours
      - @Details          | CMS.AttendanceDetailType TVP | INPUT | Updated marks for EditWithinWindow
      - @RequestingUserId | INT                          | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10)                  | INPUT | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)                | INPUT | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL        | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:44:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:44:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AttendanceSessions (Read, Update)
      - CMS.AttendanceDetails (Read, Insert, Update)
      - CMS.TimetableEntries (Read)
      - CMS.Substitutions (Read)
      - CMS.Periods (Read)
      - CMS.Courses (Read)
      - CMS.Sections (Read)
      - CMS.Students (Read)
      - CMS.AcademicYears (Read)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ATT_Session_GetAndEdit
    @Action           VARCHAR(20),
    @SessionId        BIGINT = NULL,
    @SessionDate      DATE = NULL,
    @EditWindowHours  INT = 24,
    @Details          CMS.AttendanceDetailType READONLY,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10) = 'FAC',
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @TenantId INT = NULL,
    @SectionId        INT = NULL,
    @CourseId         INT = NULL,
    @PageNo           INT = 1,
    @PageSize         INT = 20,
    @TotalCount       INT = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @Action = 'ListSessions'
    BEGIN
        IF @PageNo < 1 SET @PageNo = 1;
        IF @PageSize < 1 OR @PageSize > 100 SET @PageSize = 20;

        SELECT @TotalCount = COUNT(1)
        FROM CMS.AttendanceSessions s
        WHERE s.isDeleted = 0
          AND (@SectionId IS NULL OR s.SectionId = @SectionId)
          AND (@CourseId IS NULL OR s.CourseId = @CourseId)
          AND (@SessionDate IS NULL OR s.SessionDate = @SessionDate);

        SELECT
            s.SessionId,
            s.SessionDate,
            s.SectionId,
            sec.Name AS SectionName,
            p.Code AS ProgramCode,
            sec.SemesterNo,
            s.CourseId,
            c.Code AS CourseCode,
            c.Name AS CourseName,
            s.PeriodId,
            per.PeriodNo,
            per.StartTime,
            per.EndTime,
            s.IsLocked,
            CONCAT(COALESCE(e.FirstName, N''), N' ', COALESCE(e.LastName, N'')) AS MarkedByName,
            COALESCE(SUM(CASE WHEN RTRIM(ad.Status) = 'P' THEN 1 ELSE 0 END), 0) AS PresentCount,
            COALESCE(SUM(CASE WHEN RTRIM(ad.Status) = 'A' THEN 1 ELSE 0 END), 0) AS AbsentCount,
            COALESCE(SUM(CASE WHEN RTRIM(ad.Status) = 'L' THEN 1 ELSE 0 END), 0) AS LateCount,
            COALESCE(SUM(CASE WHEN RTRIM(ad.Status) = 'OD' THEN 1 ELSE 0 END), 0) AS OdCount,
            COUNT(ad.StudentId) AS TotalMarked
        FROM CMS.AttendanceSessions s
        JOIN CMS.Sections sec ON sec.SectionId = s.SectionId
        JOIN CMS.Programs p ON p.ProgramId = sec.ProgramId
        JOIN CMS.Courses c ON c.CourseId = s.CourseId
        JOIN CMS.Periods per ON per.PeriodId = s.PeriodId
        LEFT JOIN CMS.Employees e ON e.EmployeeId = s.EmployeeId
        LEFT JOIN CMS.AttendanceDetails ad ON ad.SessionId = s.SessionId AND ad.isDeleted = 0
        WHERE s.isDeleted = 0
          AND (@SectionId IS NULL OR s.SectionId = @SectionId)
          AND (@CourseId IS NULL OR s.CourseId = @CourseId)
          AND (@SessionDate IS NULL OR s.SessionDate = @SessionDate)
        GROUP BY s.SessionId, s.SessionDate, s.SectionId, sec.Name, p.Code, sec.SemesterNo,
                 s.CourseId, c.Code, c.Name, s.PeriodId, per.PeriodNo, per.StartTime, per.EndTime,
                 s.IsLocked, e.FirstName, e.LastName
        ORDER BY s.SessionDate DESC, per.PeriodNo DESC, s.SessionId DESC
        OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        RETURN;
    END

    IF @Action = 'GetMySessions'
    BEGIN
        IF @SessionDate IS NULL SET @SessionDate = CAST(@Now AS DATE);
        DECLARE @ActiveYearId INT = (SELECT TOP (1) AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0);
        -- ISO weekday mapping (Mon=1..Sun=7) independent of @@DATEFIRST
        DECLARE @Dow TINYINT = ((DATEDIFF(DAY, '1900-01-01', @SessionDate) % 7) + 1);

        SELECT
            tt.EntryId AS TimetableEntryId,
            tt.AcademicYearId,
            tt.SectionId,
            sec.Name AS SectionName,
            tt.CourseId,
            c.Code AS CourseCode,
            c.Name AS CourseName,
            tt.PeriodId,
            per.PeriodNo,
            per.StartTime,
            per.EndTime,
            CASE WHEN sub.SubstitutionId IS NOT NULL THEN 1 ELSE 0 END AS IsSubstitution,
            ats.SessionId,
            ats.IsLocked
        FROM CMS.TimetableEntries tt
        JOIN CMS.Sections sec ON sec.SectionId = tt.SectionId
        JOIN CMS.Courses c ON c.CourseId = tt.CourseId
        JOIN CMS.Periods per ON per.PeriodId = tt.PeriodId
        LEFT JOIN CMS.Substitutions sub
          ON sub.EntryId = tt.EntryId AND sub.SubstitutionDate = @SessionDate AND sub.isDeleted = 0
        LEFT JOIN CMS.AttendanceSessions ats
          ON ats.SectionId = tt.SectionId AND ats.CourseId = tt.CourseId
         AND ats.PeriodId = tt.PeriodId AND ats.SessionDate = @SessionDate AND ats.isDeleted = 0
        WHERE tt.AcademicYearId = @ActiveYearId
          AND tt.[DayOfWeek] = @Dow
          AND tt.isDeleted = 0
          AND (tt.EmployeeId = @LinkedEmpId OR sub.SubstituteEmployeeId = @LinkedEmpId)
        ORDER BY per.PeriodNo ASC;
        RETURN;
    END

    IF @Action = 'GetGrid'
    BEGIN
        SELECT
            s.*, c.Code AS CourseCode, c.Name AS CourseName, sec.Name AS SectionName, per.PeriodNo
        FROM CMS.AttendanceSessions s
        JOIN CMS.Courses c ON c.CourseId = s.CourseId
        JOIN CMS.Sections sec ON sec.SectionId = s.SectionId
        JOIN CMS.Periods per ON per.PeriodId = s.PeriodId
        WHERE s.SessionId = @SessionId AND s.isDeleted = 0;

        SELECT
            ad.StudentId, st.EnrolmentNo, st.RollNo, CONCAT(st.FirstName, N' ', st.LastName) AS StudentName,
            RTRIM(ad.Status) AS Status, ad.Remarks
        FROM CMS.AttendanceDetails ad
        JOIN CMS.Students st ON st.StudentId = ad.StudentId
        WHERE ad.SessionId = @SessionId AND ad.isDeleted = 0
        ORDER BY st.RollNo, st.EnrolmentNo;
        RETURN;
    END

    IF @Action <> 'EditWithinWindow'
        THROW 50004, 'Unsupported Attendance session action.', 1;

    DECLARE @SessCreatedAt DATETIME2(0);
    DECLARE @IsLocked BIT;
    DECLARE @SessEmployeeId INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @SessCreatedAt  = s.createdAt,
            @IsLocked       = s.IsLocked,
            @SessEmployeeId = s.EmployeeId
        FROM CMS.AttendanceSessions s WITH (UPDLOCK, HOLDLOCK)
        WHERE s.SessionId = @SessionId AND s.isDeleted = 0;

        IF @SessCreatedAt IS NULL
            THROW 50001, 'AttendanceSession not found.', 1;

        IF @RequestingRole = 'FAC' AND @SessEmployeeId <> @LinkedEmpId
            THROW 50003, 'Forbidden: cannot edit another faculty''s attendance session.', 1;

        IF @IsLocked = 1 OR DATEDIFF(HOUR, @SessCreatedAt, @Now) > @EditWindowHours
            THROW 50004, 'EDIT_WINDOW_EXPIRED: Session is locked or past the edit window; submit an edit request.', 1;

        UPDATE ad
        SET ad.Status        = d.Status,
            ad.Remarks       = d.Remarks,
            ad.updatedBy     = @ActingUserName,
            ad.updatedAt     = @Now,
            ad.correlationId = @CorrelationId,
            ad.logs          = N'Attendance edited within window'
        FROM CMS.AttendanceDetails ad
        JOIN @Details d ON d.StudentId = ad.StudentId
        WHERE ad.SessionId = @SessionId AND ad.isDeleted = 0;

        INSERT INTO CMS.AttendanceDetails (TenantId, SessionId, StudentId, Status, Remarks, createdBy, createdAt, logs, correlationId) SELECT @TenantId, @SessionId, d.StudentId, d.Status, d.Remarks, @ActingUserName, @Now, N'Added during edit', @CorrelationId
        FROM @Details d
        WHERE NOT EXISTS (SELECT 1 FROM CMS.AttendanceDetails ad WHERE ad.SessionId = @SessionId AND ad.StudentId = d.StudentId);

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'AttendanceSessions', CONVERT(NVARCHAR(50), @SessionId), 'Update', NULL, N'{"edited":true}', @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Attendance session edited');

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ATT_EditRequest_Manage
      Purpose        : Submits late attendance edit requests, lists HOD/faculty
                       queues, and approves/rejects requests (unlocking the
                       session on approval) + AuditLog (FR-ATT-02).
   2. Parameters     :
      - @Action           | VARCHAR(15)           | INPUT  | Submit / List / Decide
      - @RequestId        | INT NULL OUTPUT       | IN/OUT | AttendanceEditRequests PK
      - @SessionId        | BIGINT NULL           | INPUT  | Target AttendanceSessionId
      - @Reason           | NVARCHAR(500) NULL    | INPUT  | Late edit justification
      - @Decision         | VARCHAR(20) NULL      | INPUT  | Approved or Rejected
      - @StatusFilter     | VARCHAR(20) NULL      | INPUT  | Optional List status filter
      - @DepartmentId     | INT NULL              | INPUT  | Optional List dept filter
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT  | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:44:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:44:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AttendanceEditRequests (Read, Insert, Update)
      - CMS.AttendanceSessions (Read, Update)
      - CMS.Sections (Read)
      - CMS.Programs (Read)
      - CMS.Departments (Read)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ATT_EditRequest_Manage
    @Action           VARCHAR(15),
    @RequestId        INT = NULL OUTPUT,
    @SessionId        BIGINT = NULL,
    @Reason           NVARCHAR(500) = NULL,
    @Decision         VARCHAR(20) = NULL,
    @StatusFilter     VARCHAR(20) = 'Pending',
    @DepartmentId     INT = NULL,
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
    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @Action = 'List'
    BEGIN
        SELECT
            aer.RequestId, aer.SessionId, s.SessionDate, s.SectionId, sec.Name AS SectionName,
            c.Code AS CourseCode, aer.RequestedBy, u.UserName AS RequestedByUserName,
            aer.Reason, aer.Status, aer.ApprovedBy, aer.DecisionOn, aer.createdAt
        FROM CMS.AttendanceEditRequests aer
        JOIN CMS.AttendanceSessions s ON s.SessionId = aer.SessionId
        JOIN CMS.Courses c ON c.CourseId = s.CourseId
        JOIN CMS.Sections sec ON sec.SectionId = s.SectionId
        JOIN CMS.Programs p ON p.ProgramId = sec.ProgramId
        JOIN CMS.Departments d ON d.DepartmentId = p.DepartmentId
        JOIN CMS.Users u ON u.UserId = aer.RequestedBy
        WHERE aer.isDeleted = 0
          AND (@StatusFilter IS NULL OR aer.Status = @StatusFilter)
          AND (@DepartmentId IS NULL OR d.DepartmentId = @DepartmentId)
          AND (@RequestingRole <> 'FAC' OR aer.RequestedBy = @RequestingUserId)
          AND (@RequestingRole <> 'HOD' OR d.HodEmployeeId = @LinkedEmpId OR d.DepartmentId = (SELECT DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedEmpId AND isDeleted = 0) OR @LinkedEmpId IS NULL)
        ORDER BY aer.createdAt DESC;
        RETURN;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Submit'
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM CMS.AttendanceSessions WHERE SessionId = @SessionId AND isDeleted = 0)
                THROW 50001, 'AttendanceSession not found.', 1;

            INSERT INTO CMS.AttendanceEditRequests (
                TenantId,
                SessionId, RequestedBy, Reason, Status, createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @SessionId, @RequestingUserId, @Reason, 'Pending', @ActingUserName, @Now,
                N'Late attendance edit requested', @CorrelationId
            );
            SET @RequestId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'Decide'
        BEGIN
            IF @Decision NOT IN ('Approved','Rejected')
                THROW 50004, 'Decision must be Approved or Rejected.', 1;

            DECLARE @TargetSessionId BIGINT;
            DECLARE @CurrStatus VARCHAR(20);

            SELECT @TargetSessionId = SessionId, @CurrStatus = Status
            FROM CMS.AttendanceEditRequests WITH (UPDLOCK, HOLDLOCK)
            WHERE RequestId = @RequestId AND isDeleted = 0;

            IF @CurrStatus IS NULL THROW 50001, 'AttendanceEditRequest not found.', 1;
            IF @CurrStatus <> 'Pending' THROW 50004, 'AttendanceEditRequest already decided.', 1;

            UPDATE CMS.AttendanceEditRequests
            SET Status = @Decision, ApprovedBy = @RequestingUserId, DecisionOn = @Now,
                updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId,
                logs = CONCAT(N'Edit request ', @Decision)
            WHERE RequestId = @RequestId;

            IF @Decision = 'Approved'
            BEGIN
                UPDATE CMS.AttendanceSessions
                SET IsLocked = 0, updatedBy = @ActingUserName, updatedAt = @Now,
                    correlationId = @CorrelationId, logs = N'Unlocked via approved edit request'
                WHERE SessionId = @TargetSessionId;
            END
        END
        ELSE
            THROW 50004, 'Unsupported AttendanceEditRequest action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'AttendanceEditRequests', CONVERT(NVARCHAR(50), @RequestId),
                CASE WHEN @Action = 'Submit' THEN 'Create' WHEN @Decision = 'Approved' THEN 'Approve' ELSE 'Reject' END,
                NULL, CONCAT(N'{"status":"', COALESCE(@Decision, 'Pending'), N'"}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'AttendanceEditRequest ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ATT_StudentSummaryAndAlerts
      Purpose        : Returns role-scoped student attendance % by course and
                       overall (factoring approved condonations), or lists
                       AttendanceAlerts (FR-ATT-03/04).
   2. Parameters     :
      - @Action           | VARCHAR(20) | INPUT | StudentSummary or ListAlerts
      - @StudentId        | INT NULL    | INPUT | Target StudentId
      - @CourseId         | INT NULL    | INPUT | Optional CourseId filter
      - @AcademicYearId   | INT NULL    | INPUT | Optional AcademicYearId (NULL=active)
      - @FromDate         | DATE NULL   | INPUT | Optional alert start date
      - @ToDate           | DATE NULL   | INPUT | Optional alert end date
      - @RequestingUserId | INT         | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT | Caller RoleCode
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:44:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:44:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AttendanceDetails (Read)
      - CMS.AttendanceSessions (Read)
      - CMS.AttendanceCondonations (Read)
      - CMS.AttendanceAlerts (Read)
      - CMS.Courses (Read)
      - CMS.Students (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Users (Read)
      - CMS.AcademicYears (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ATT_StudentSummaryAndAlerts
    @Action           VARCHAR(20),
    @StudentId        INT = NULL,
    @CourseId         INT = NULL,
    @AcademicYearId   INT = NULL,
    @FromDate         DATE = NULL,
    @ToDate           DATE = NULL,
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

    DECLARE @LinkedEntityId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @RequestingRole = 'STU'
        SET @StudentId = @LinkedEntityId;
    ELSE IF @RequestingRole = 'PAR' AND @StudentId IS NOT NULL
    BEGIN
        IF NOT EXISTS (
            SELECT 1 FROM CMS.StudentGuardians sg
            JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
            WHERE sg.StudentId = @StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
        )
            THROW 50003, 'Forbidden: cannot view attendance for unlinked ward.', 1;
    END

    IF @Action = 'StudentSummary'
    BEGIN
        SELECT
            c.CourseId, c.Code AS CourseCode, c.Name AS CourseName,
            COUNT(ad.SessionId) AS TotalClasses,
            SUM(CASE WHEN RTRIM(ad.Status) IN ('P','OD') THEN 1 ELSE 0 END) AS AttendedClasses,
            CAST(ROUND(100.0 * SUM(CASE WHEN RTRIM(ad.Status) IN ('P','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(ad.SessionId), 0), 2) AS DECIMAL(5,2)) AS ActualPercent,
            cond.CondonedPercent,
            COALESCE(cond.CondonedPercent, CAST(ROUND(100.0 * SUM(CASE WHEN RTRIM(ad.Status) IN ('P','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(ad.SessionId), 0), 2) AS DECIMAL(5,2))) AS EffectivePercent
        FROM CMS.AttendanceDetails ad
        JOIN CMS.AttendanceSessions s ON s.SessionId = ad.SessionId
        JOIN CMS.Courses c ON c.CourseId = s.CourseId
        OUTER APPLY (
            SELECT TOP (1) ac.CondonedPercent
            FROM CMS.AttendanceCondonations ac
            WHERE ac.StudentId = @StudentId AND ac.AcademicYearId = @AcademicYearId
              AND ac.Status = 'Approved' AND ac.isDeleted = 0
              AND (ac.CourseId = c.CourseId OR ac.CourseId IS NULL)
            ORDER BY CASE WHEN ac.CourseId IS NOT NULL THEN 0 ELSE 1 END
        ) cond
        WHERE ad.StudentId = @StudentId
          AND s.AcademicYearId = @AcademicYearId
          AND ad.isDeleted = 0 AND s.isDeleted = 0
        GROUP BY c.CourseId, c.Code, c.Name, cond.CondonedPercent
        ORDER BY c.Code;
        RETURN;
    END

    IF @Action = 'ListAlerts'
    BEGIN
        SELECT
            aa.AlertId, aa.StudentId, st.EnrolmentNo, CONCAT(st.FirstName, N' ', st.LastName) AS StudentName,
            aa.CourseId, c.Code AS CourseCode, c.Name AS CourseName,
            aa.RecordedPercent, aa.ThresholdPercent, aa.NotifiedOn
        FROM CMS.AttendanceAlerts aa
        JOIN CMS.Students st ON st.StudentId = aa.StudentId
        JOIN CMS.Courses c ON c.CourseId = aa.CourseId
        WHERE aa.isDeleted = 0
          AND (@StudentId IS NULL OR aa.StudentId = @StudentId)
          AND (@CourseId IS NULL OR aa.CourseId = @CourseId)
          AND (@FromDate IS NULL OR CAST(aa.NotifiedOn AS DATE) >= @FromDate)
          AND (@ToDate IS NULL OR CAST(aa.NotifiedOn AS DATE) <= @ToDate)
          AND (
              @RequestingRole IN ('SA','RG','MG','HOD','FAC')
              OR (@RequestingRole = 'STU' AND aa.StudentId = @LinkedEntityId)
              OR (@RequestingRole = 'PAR' AND EXISTS (
                  SELECT 1 FROM CMS.StudentGuardians sg
                  JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
                  WHERE sg.StudentId = aa.StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
              ))
          )
        ORDER BY aa.NotifiedOn DESC;
        RETURN;
    END;

    THROW 50004, 'Unsupported StudentSummaryAndAlerts action.', 1;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ATT_Condonation_Manage
      Purpose        : Lists, creates, or approves/rejects student attendance
                       shortage condonations with RowVersion check and AuditLog
                       (FR-ATT-05).
   2. Parameters     :
      - @Action            | VARCHAR(15)           | INPUT  | List / Create / Decide
      - @CondonationId     | INT NULL OUTPUT       | IN/OUT | CondonationId PK
      - @StudentId         | INT NULL              | INPUT  | Target StudentId
      - @AcademicYearId    | INT NULL              | INPUT  | Target AcademicYearId
      - @SemesterNo        | TINYINT NULL          | INPUT  | Target semester
      - @CourseId          | INT NULL              | INPUT  | CourseId or NULL=overall
      - @RecordedPercent   | DECIMAL(5,2) NULL     | INPUT  | Actual recorded %
      - @CondonedPercent   | DECIMAL(5,2) NULL     | INPUT  | Approved effective %
      - @Reason            | NVARCHAR(500) NULL    | INPUT  | Medical/official reason
      - @SupportingDocPath | NVARCHAR(500) NULL    | INPUT  | Proof document path
      - @Decision          | VARCHAR(20) NULL      | INPUT  | Approved or Rejected
      - @Remarks           | NVARCHAR(500) NULL    | INPUT  | Approver remarks
      - @RowVer            | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @RequestingUserId  | INT                   | INPUT  | Caller UserId
      - @ActingUserName    | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId     | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:44:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:44:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AttendanceCondonations (Read, Insert, Update)
      - CMS.Students (Read)
      - CMS.Courses (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ATT_Condonation_Manage
    @Action            VARCHAR(15),
    @CondonationId     INT = NULL OUTPUT,
    @StudentId         INT = NULL,
    @AcademicYearId    INT = NULL,
    @SemesterNo        TINYINT = NULL,
    @CourseId          INT = NULL,
    @RecordedPercent   DECIMAL(5,2) = NULL,
    @CondonedPercent   DECIMAL(5,2) = NULL,
    @Reason            NVARCHAR(500) = NULL,
    @SupportingDocPath NVARCHAR(500) = NULL,
    @Decision          VARCHAR(20) = NULL,
    @Remarks           NVARCHAR(500) = NULL,
    @RowVer            BINARY(8) = NULL,
    @RequestingUserId  INT = 1,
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
        SELECT
            ac.CondonationId, ac.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            ac.AcademicYearId, ac.SemesterNo, ac.CourseId, c.Code AS CourseCode,
            ac.RecordedPercent, ac.CondonedPercent, ac.Reason, ac.Status, ac.ApprovedBy, ac.DecisionOn, ac.rowVersion
        FROM CMS.AttendanceCondonations ac
        JOIN CMS.Students s ON s.StudentId = ac.StudentId
        LEFT JOIN CMS.Courses c ON c.CourseId = ac.CourseId
        WHERE ac.isDeleted = 0
          AND (@StudentId IS NULL OR ac.StudentId = @StudentId)
          AND (@AcademicYearId IS NULL OR ac.AcademicYearId = @AcademicYearId)
        ORDER BY ac.createdAt DESC;
        RETURN;
    END

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Create'
        BEGIN
            DECLARE @InitialStatus VARCHAR(20) = COALESCE(@Decision, 'Approved');
            INSERT INTO CMS.AttendanceCondonations (
                TenantId,
                StudentId, AcademicYearId, SemesterNo, CourseId, RecordedPercent, CondonedPercent,
                Reason, SupportingDocPath, Status, RequestedBy,
                ApprovedBy, DecisionOn, Remarks, createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @StudentId, @AcademicYearId, @SemesterNo, @CourseId, @RecordedPercent, @CondonedPercent,
                @Reason, @SupportingDocPath, @InitialStatus, @RequestingUserId,
                CASE WHEN @InitialStatus = 'Approved' THEN @RequestingUserId ELSE NULL END,
                CASE WHEN @InitialStatus = 'Approved' THEN @Now ELSE NULL END,
                @Remarks, @ActingUserName, @Now, N'Attendance condonation recorded', @CorrelationId
            );
            SET @CondonationId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'Decide'
        BEGIN
            IF @Decision NOT IN ('Approved','Rejected')
                THROW 50004, 'Decision must be Approved or Rejected.', 1;

            UPDATE CMS.AttendanceCondonations
            SET Status = @Decision, ApprovedBy = @RequestingUserId, DecisionOn = @Now, Remarks = @Remarks,
                updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId,
                logs = CONCAT(N'Condonation ', @Decision)
            WHERE CondonationId = @CondonationId AND Status = 'Pending' AND isDeleted = 0
              AND (@RowVer IS NULL OR rowVersion = @RowVer);

            IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or pending condonation not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported Condonation action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'AttendanceCondonations', CONVERT(NVARCHAR(50), @CondonationId),
                CASE WHEN @Action = 'Create' THEN 'Create' WHEN @Decision = 'Approved' THEN 'Approve' ELSE 'Reject' END,
                NULL, CONCAT(N'{"studentId":', COALESCE(@StudentId, 0), N',"condonedPercent":', COALESCE(@CondonedPercent, 0), N'}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'AttendanceCondonation ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_ATT_ReportsAndStaffQuery
      Purpose        : Returns daily absentees, monthly attendance register,
                       biometric sync logs, or role-scoped staff attendance
                       history (FR-ATT-05/06).
   2. Parameters     :
      - @ReportType       | VARCHAR(25) | INPUT | DailyAbsentees / MonthlyRegister / BiometricSyncLogs / StaffAttendance
      - @SectionId        | INT NULL    | INPUT | Target SectionId
      - @CourseId         | INT NULL    | INPUT | Optional CourseId
      - @EmployeeId       | INT NULL    | INPUT | Target staff EmployeeId
      - @FromDate         | DATE NULL   | INPUT | Date range start
      - @ToDate           | DATE NULL   | INPUT | Date range end
      - @RequestingUserId | INT         | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT | Caller RoleCode
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:44:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:44:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AttendanceSessions (Read)
      - CMS.AttendanceDetails (Read)
      - CMS.Students (Read)
      - CMS.Courses (Read)
      - CMS.Periods (Read)
      - CMS.BiometricSyncLogs (Read)
      - CMS.EmployeeAttendance (Read)
      - CMS.Employees (Read)
      - CMS.Departments (Read)
      - CMS.Users (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_ATT_ReportsAndStaffQuery
    @ReportType       VARCHAR(25),
    @SectionId        INT = NULL,
    @CourseId         INT = NULL,
    @EmployeeId       INT = NULL,
    @FromDate         DATE = NULL,
    @ToDate           DATE = NULL,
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
    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @ReportType = 'DailyAbsentees'
    BEGIN
        IF @FromDate IS NULL SET @FromDate = CAST(SYSUTCDATETIME() AS DATE);
        SELECT
            s.SessionDate, per.PeriodNo, c.Code AS CourseCode, c.Name AS CourseName,
            st.StudentId, st.EnrolmentNo, st.RollNo, CONCAT(st.FirstName, N' ', st.LastName) AS StudentName,
            ad.Status, ad.Remarks
        FROM CMS.AttendanceDetails ad
        JOIN CMS.AttendanceSessions s ON s.SessionId = ad.SessionId
        JOIN CMS.Students st ON st.StudentId = ad.StudentId
        JOIN CMS.Courses c ON c.CourseId = s.CourseId
        JOIN CMS.Periods per ON per.PeriodId = s.PeriodId
        WHERE s.SessionDate = @FromDate
          AND ad.Status = 'A'
          AND (@SectionId IS NULL OR s.SectionId = @SectionId)
          AND (@CourseId IS NULL OR s.CourseId = @CourseId)
          AND s.isDeleted = 0 AND ad.isDeleted = 0
        ORDER BY per.PeriodNo, st.RollNo, st.EnrolmentNo;
        RETURN;
    END

    IF @ReportType = 'MonthlyRegister'
    BEGIN
        SELECT
            st.StudentId, st.EnrolmentNo, st.RollNo, CONCAT(st.FirstName, N' ', st.LastName) AS StudentName,
            c.Code AS CourseCode,
            COUNT(ad.SessionId) AS TotalSessions,
            SUM(CASE WHEN RTRIM(ad.Status) IN ('P','OD') THEN 1 ELSE 0 END) AS PresentCount,
            SUM(CASE WHEN RTRIM(ad.Status) IN ('A','L') THEN 1 ELSE 0 END) AS AbsentCount,
            CAST(ROUND(100.0 * SUM(CASE WHEN RTRIM(ad.Status) IN ('P','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(ad.SessionId), 0), 2) AS DECIMAL(5,2)) AS AttendancePercent
        FROM CMS.AttendanceDetails ad
        JOIN CMS.AttendanceSessions s ON s.SessionId = ad.SessionId
        JOIN CMS.Students st ON st.StudentId = ad.StudentId
        JOIN CMS.Courses c ON c.CourseId = s.CourseId
        WHERE s.isDeleted = 0 AND ad.isDeleted = 0
          AND (@SectionId IS NULL OR s.SectionId = @SectionId)
          AND (@CourseId IS NULL OR s.CourseId = @CourseId)
          AND (@FromDate IS NULL OR s.SessionDate >= @FromDate)
          AND (@ToDate IS NULL OR s.SessionDate <= @ToDate)
        GROUP BY st.StudentId, st.EnrolmentNo, st.RollNo, st.FirstName, st.LastName, c.Code
        ORDER BY st.RollNo, st.EnrolmentNo, c.Code;
        RETURN;
    END

    IF @ReportType = 'BiometricSyncLogs'
    BEGIN
        SELECT TOP (100)
            SyncLogId, DeviceId, SourceType, BatchRef, WatermarkTimestamp,
            RecordsRead, RecordsInserted, RecordsSkippedDuplicate, RecordsFailed,
            Status, ErrorSummary, SyncedOn
        FROM CMS.BiometricSyncLogs
        ORDER BY SyncedOn DESC, SyncLogId DESC;
        RETURN;
    END

    IF @ReportType = 'StaffAttendance'
    BEGIN
        SELECT
            ea.EmployeeAttendanceId, ea.EmployeeId, e.EmployeeCode, CONCAT(e.FirstName, N' ', e.LastName) AS EmployeeName,
            d.Code AS DepartmentCode, ea.AttendanceDate, ea.InTime, ea.OutTime, ea.WorkMinutes,
            ea.Status, ea.[Source], ea.DeviceId
        FROM CMS.EmployeeAttendance ea
        JOIN CMS.Employees e ON e.EmployeeId = ea.EmployeeId
        JOIN CMS.Departments d ON d.DepartmentId = e.DepartmentId
        WHERE ea.isDeleted = 0
          AND (@EmployeeId IS NULL OR ea.EmployeeId = @EmployeeId)
          AND (@FromDate IS NULL OR ea.AttendanceDate >= @FromDate)
          AND (@ToDate IS NULL OR ea.AttendanceDate <= @ToDate)
          AND (@RequestingRole <> 'FAC' OR ea.EmployeeId = @LinkedEmpId)
          AND (@RequestingRole <> 'HOD' OR d.HodEmployeeId = @LinkedEmpId)
        ORDER BY ea.AttendanceDate DESC, e.EmployeeCode ASC;
        RETURN;
    END;

    THROW 50004, 'Unsupported ATT report type.', 1;
END;
GO
