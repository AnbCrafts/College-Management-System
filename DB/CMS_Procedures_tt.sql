/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_tt.sql
   Purpose     : Timetable Management stored procedures (Periods & Rooms CRUD,
                 3-way clash-checked TimetableEntries upsert/delete, role-scoped
                 Timetable view, and faculty Substitutions) under CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_TT_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 14:42:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 14:42:00 IST (anb) - Initial TT procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_TT_Entry_Upsert
      Purpose        : Creates, updates (with RowVersion check), or soft-deletes
                       a TimetableEntry while enforcing non-break period validation
                       and 3-way clash detection (Section, Faculty, Room) +
                       AuditLog (FR-TT-02).
   2. Parameters     :
      - @Action             | VARCHAR(10)           | INPUT  | Upsert or Delete
      - @EntryId            | INT NULL OUTPUT       | IN/OUT | NULL=Insert, >0=Update/Delete
      - @AcademicYearId     | INT NULL              | INPUT  | AcademicYearId
      - @SectionId          | INT NULL              | INPUT  | SectionId
      - @DayOfWeek          | TINYINT NULL          | INPUT  | 1 (Mon) .. 6 (Sat)
      - @PeriodId           | INT NULL              | INPUT  | PeriodId (non-break)
      - @CourseId           | INT NULL              | INPUT  | CourseId
      - @EmployeeId         | INT NULL              | INPUT  | Assigned faculty EmployeeId
      - @RoomId             | INT NULL              | INPUT  | Assigned RoomId
      - @RowVer             | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @RequestingUserId   | INT                   | INPUT  | Caller UserId
      - @ActingUserName     | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId      | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @ClashType          | VARCHAR(20) OUTPUT    | OUTPUT | Section / Faculty / Room if clash
      - @ConflictingEntryId | INT OUTPUT            | OUTPUT | Conflicting EntryId if clash
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.TimetableEntries (Read, Insert, Update)
      - CMS.Periods (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_TT_Entry_Upsert
    @Action             VARCHAR(10) = 'Upsert',
    @EntryId            INT = NULL OUTPUT,
    @AcademicYearId     INT = NULL,
    @SectionId          INT = NULL,
    @DayOfWeek          TINYINT = NULL,
    @PeriodId           INT = NULL,
    @CourseId           INT = NULL,
    @EmployeeId         INT = NULL,
    @RoomId             INT = NULL,
    @RowVer             BINARY(8) = NULL,
    @RequestingUserId   INT,
    @ActingUserName     NVARCHAR(100) = N'anb',
    @CorrelationId      UNIQUEIDENTIFIER = NULL,
    @ClashType          VARCHAR(20) = NULL OUTPUT,
    @ConflictingEntryId INT = NULL OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    SET @ClashType = NULL;
    SET @ConflictingEntryId = NULL;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @OldJson NVARCHAR(MAX) = NULL;
    DECLARE @NewJson NVARCHAR(MAX) = NULL;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Delete'
        BEGIN
            SELECT @OldJson = (SELECT EntryId, AcademicYearId, SectionId, [DayOfWeek], PeriodId, CourseId, EmployeeId, RoomId FROM CMS.TimetableEntries WHERE EntryId = @EntryId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            IF @OldJson IS NULL THROW 50001, 'TimetableEntry not found.', 1;

            UPDATE CMS.TimetableEntries
            SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now,
                correlationId = @CorrelationId, logs = N'Timetable entry deleted'
            WHERE EntryId = @EntryId AND isDeleted = 0;

            INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
            VALUES (@TenantId,
            N'TimetableEntries', CONVERT(NVARCHAR(50), @EntryId), 'Delete', @OldJson, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Timetable entry removed');

            COMMIT TRANSACTION;
            RETURN;
        END

        IF @Action <> 'Upsert'
            THROW 50004, 'Unsupported TimetableEntry action.', 1;

        IF @AcademicYearId IS NULL OR @AcademicYearId <= 0
            SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0;

        IF NOT EXISTS (SELECT 1 FROM CMS.Periods WHERE PeriodId = @PeriodId AND IsBreak = 0 AND isDeleted = 0)
            THROW 50004, 'Cannot schedule a class into a missing or break period.', 1;

        -- 3-way clash checks (Section, Faculty, Room)
        SELECT TOP (1) @ConflictingEntryId = EntryId
        FROM CMS.TimetableEntries WITH (UPDLOCK, HOLDLOCK)
        WHERE AcademicYearId = @AcademicYearId AND SectionId = @SectionId
          AND [DayOfWeek] = @DayOfWeek AND PeriodId = @PeriodId
          AND isDeleted = 0 AND (@EntryId IS NULL OR EntryId <> @EntryId);

        IF @ConflictingEntryId IS NOT NULL
        BEGIN
            SET @ClashType = 'Section';
            THROW 50002, 'TIMETABLE_CLASH: Section already has a class in this day/period.', 1;
        END

        SELECT TOP (1) @ConflictingEntryId = EntryId
        FROM CMS.TimetableEntries WITH (UPDLOCK, HOLDLOCK)
        WHERE AcademicYearId = @AcademicYearId AND EmployeeId = @EmployeeId
          AND [DayOfWeek] = @DayOfWeek AND PeriodId = @PeriodId
          AND isDeleted = 0 AND (@EntryId IS NULL OR EntryId <> @EntryId);

        IF @ConflictingEntryId IS NOT NULL
        BEGIN
            SET @ClashType = 'Faculty';
            THROW 50002, 'TIMETABLE_CLASH: Faculty is already scheduled in this day/period.', 1;
        END

        SELECT TOP (1) @ConflictingEntryId = EntryId
        FROM CMS.TimetableEntries WITH (UPDLOCK, HOLDLOCK)
        WHERE AcademicYearId = @AcademicYearId AND RoomId = @RoomId
          AND [DayOfWeek] = @DayOfWeek AND PeriodId = @PeriodId
          AND isDeleted = 0 AND (@EntryId IS NULL OR EntryId <> @EntryId);

        IF @ConflictingEntryId IS NOT NULL
        BEGIN
            SET @ClashType = 'Room';
            THROW 50002, 'TIMETABLE_CLASH: Room is already booked in this day/period.', 1;
        END

        IF @EntryId IS NULL
        BEGIN
            INSERT INTO CMS.TimetableEntries (
                TenantId,
                AcademicYearId, SectionId, [DayOfWeek], PeriodId, CourseId, EmployeeId, RoomId,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @AcademicYearId, @SectionId, @DayOfWeek, @PeriodId, @CourseId, @EmployeeId, @RoomId,
                @ActingUserName, @Now, N'Timetable slot created', @CorrelationId
            );
            SET @EntryId = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            SELECT @OldJson = (SELECT EntryId, AcademicYearId, SectionId, [DayOfWeek], PeriodId, CourseId, EmployeeId, RoomId FROM CMS.TimetableEntries WHERE EntryId = @EntryId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            IF @OldJson IS NULL THROW 50001, 'TimetableEntry not found.', 1;

            UPDATE CMS.TimetableEntries
            SET AcademicYearId = @AcademicYearId, SectionId = @SectionId, [DayOfWeek] = @DayOfWeek,
                PeriodId = @PeriodId, CourseId = @CourseId, EmployeeId = @EmployeeId, RoomId = @RoomId,
                updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Timetable slot updated'
            WHERE EntryId = @EntryId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);

            IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on TimetableEntries.', 1;
        END

        SELECT @NewJson = (SELECT EntryId, AcademicYearId, SectionId, [DayOfWeek], PeriodId, CourseId, EmployeeId, RoomId FROM CMS.TimetableEntries WHERE EntryId = @EntryId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'TimetableEntries', CONVERT(NVARCHAR(50), @EntryId), CASE WHEN @OldJson IS NULL THEN 'Create' ELSE 'Update' END,
                @OldJson, @NewJson, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Timetable entry saved');

        COMMIT TRANSACTION;

        SELECT EntryId, AcademicYearId, SectionId, [DayOfWeek], PeriodId, CourseId, EmployeeId, RoomId, rowVersion
        FROM CMS.TimetableEntries WHERE EntryId = @EntryId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_TT_Timetable_Get
      Purpose        : Returns role-scoped weekly timetable entries joined with
                       Periods, Courses, Faculty, Rooms, and Sections (FR-TT-03).
   2. Parameters     :
      - @AcademicYearId   | INT NULL    | INPUT | Target AcademicYearId (NULL=active)
      - @SectionId        | INT NULL    | INPUT | Optional Section filter
      - @EmployeeId       | INT NULL    | INPUT | Optional Faculty filter
      - @RoomId           | INT NULL    | INPUT | Optional Room filter
      - @RequestingUserId | INT         | INPUT | Authenticated caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT | Authenticated caller RoleCode
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.TimetableEntries (Read)
      - CMS.Periods (Read)
      - CMS.Courses (Read)
      - CMS.Employees (Read)
      - CMS.Rooms (Read)
      - CMS.Sections (Read)
      - CMS.Programs (Read)
      - CMS.AcademicYears (Read)
      - CMS.Users (Read)
      - CMS.Students (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_TT_Timetable_Get
    @AcademicYearId   INT = NULL,
    @SectionId        INT = NULL,
    @EmployeeId       INT = NULL,
    @RoomId           INT = NULL,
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
    BEGIN
        SELECT @SectionId = SectionId FROM CMS.Students WHERE StudentId = @LinkedEntityId AND isDeleted = 0;
        SET @EmployeeId = NULL;
        SET @RoomId = NULL;
    END
    ELSE IF @RequestingRole = 'PAR'
    BEGIN
        IF @SectionId IS NULL
        BEGIN
            SELECT TOP (1) @SectionId = s.SectionId
            FROM CMS.StudentGuardians sg
            JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
            JOIN CMS.Students s ON s.StudentId = sg.StudentId
            WHERE g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0 AND s.isDeleted = 0
            ORDER BY sg.IsPrimary DESC;
        END
        ELSE IF NOT EXISTS (
            SELECT 1 FROM CMS.StudentGuardians sg
            JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
            JOIN CMS.Students s ON s.StudentId = sg.StudentId
            WHERE g.UserId = @RequestingUserId AND s.SectionId = @SectionId
              AND sg.isDeleted = 0 AND g.isDeleted = 0 AND s.isDeleted = 0
        )
            THROW 50003, 'Forbidden: cannot view timetable for unlinked section.', 1;
    END
    ELSE IF @RequestingRole = 'FAC' AND @SectionId IS NULL AND @EmployeeId IS NULL AND @RoomId IS NULL
    BEGIN
        SET @EmployeeId = @LinkedEntityId;
    END

    SELECT
        tt.EntryId,
        tt.AcademicYearId,
        tt.SectionId,
        prog.Code AS ProgramCode,
        sec.SemesterNo,
        sec.Name AS SectionName,
        tt.[DayOfWeek],
        tt.PeriodId,
        per.PeriodNo,
        per.StartTime,
        per.EndTime,
        per.IsBreak,
        tt.CourseId,
        c.Code AS CourseCode,
        c.Name AS CourseName,
        c.CourseType,
        tt.EmployeeId,
        e.EmployeeCode,
        CONCAT(e.FirstName, N' ', e.LastName) AS FacultyName,
        tt.RoomId,
        rm.Code AS RoomCode,
        rm.Name AS RoomName,
        rm.RoomType,
        tt.rowVersion
    FROM CMS.TimetableEntries tt
    JOIN CMS.Periods per ON per.PeriodId = tt.PeriodId
    JOIN CMS.Courses c ON c.CourseId = tt.CourseId
    JOIN CMS.Employees e ON e.EmployeeId = tt.EmployeeId
    JOIN CMS.Rooms rm ON rm.RoomId = tt.RoomId
    JOIN CMS.Sections sec ON sec.SectionId = tt.SectionId
    JOIN CMS.Programs prog ON prog.ProgramId = sec.ProgramId
    WHERE tt.isDeleted = 0
      AND tt.AcademicYearId = @AcademicYearId
      AND (@SectionId IS NULL OR tt.SectionId = @SectionId)
      AND (@EmployeeId IS NULL OR tt.EmployeeId = @EmployeeId)
      AND (@RoomId IS NULL OR tt.RoomId = @RoomId)
    ORDER BY tt.[DayOfWeek] ASC, per.PeriodNo ASC, sec.Name ASC;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_TT_Reference_CRUD
      Purpose        : Manages Timetable reference masters CMS.Periods and
                       CMS.Rooms (List, Upsert with RowVersion, Delete) with
                       AuditLog tracking (FR-TT-01).
   2. Parameters     :
      - @Entity           | VARCHAR(15)           | INPUT  | Periods or Rooms
      - @Action           | VARCHAR(15)           | INPUT  | List / Upsert / Delete
      - @RecordId         | INT NULL OUTPUT       | IN/OUT | PeriodId or RoomId
      - @PeriodNo         | TINYINT NULL          | INPUT  | Bell period number
      - @StartTime        | TIME(0) NULL          | INPUT  | Slot start time
      - @EndTime          | TIME(0) NULL          | INPUT  | Slot end time
      - @IsBreak          | BIT = 0               | INPUT  | Break flag
      - @Code             | NVARCHAR(20) NULL     | INPUT  | Room code
      - @Name             | NVARCHAR(100) NULL    | INPUT  | Room name
      - @Capacity         | INT NULL              | INPUT  | Room seat capacity
      - @RoomType         | VARCHAR(10) NULL      | INPUT  | Class or Lab
      - @RowVer           | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @RequestingUserId | INT NULL              | INPUT  | Admin UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Admin username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Periods (Read, Insert, Update)
      - CMS.Rooms (Read, Insert, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_TT_Reference_CRUD
    @Entity           VARCHAR(15),
    @Action           VARCHAR(15),
    @RecordId         INT = NULL OUTPUT,
    @PeriodNo         TINYINT = NULL,
    @StartTime        TIME(0) = NULL,
    @EndTime          TIME(0) = NULL,
    @IsBreak          BIT = 0,
    @Code             NVARCHAR(20) = NULL,
    @Name             NVARCHAR(100) = NULL,
    @Capacity         INT = NULL,
    @RoomType         VARCHAR(10) = NULL,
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
    IF @Entity NOT IN ('Periods','Rooms')
        THROW 50004, 'Entity must be Periods or Rooms.', 1;

    IF @Action = 'List'
    BEGIN
        IF @Entity = 'Periods'
            SELECT PeriodId, PeriodNo, StartTime, EndTime, IsBreak, active, rowVersion
            FROM CMS.Periods WHERE isDeleted = 0 ORDER BY PeriodNo ASC;
        ELSE
            SELECT RoomId, Code, Name, Capacity, RoomType, active, rowVersion
            FROM CMS.Rooms WHERE isDeleted = 0 ORDER BY Code ASC;
        RETURN;
    END

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Entity = 'Periods'
        BEGIN
            IF @Action = 'Upsert'
            BEGIN
                IF @EndTime <= @StartTime THROW 50004, 'EndTime must be after StartTime.', 1;
                IF @RecordId IS NULL
                BEGIN
                    IF EXISTS (SELECT 1 FROM CMS.Periods WHERE PeriodNo = @PeriodNo AND isDeleted = 0)
                        THROW 50002, 'Duplicate PeriodNo.', 1;
                    INSERT INTO CMS.Periods (TenantId, PeriodNo, StartTime, EndTime, IsBreak, createdBy, createdAt, logs, correlationId)
                    VALUES (@TenantId,
            @PeriodNo, @StartTime, @EndTime, @IsBreak, @ActingUserName, @Now, N'Period created', @CorrelationId);
                    SET @RecordId = SCOPE_IDENTITY();
                END
                ELSE
                BEGIN
                    UPDATE CMS.Periods
                    SET PeriodNo = @PeriodNo, StartTime = @StartTime, EndTime = @EndTime, IsBreak = @IsBreak,
                        updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Period updated'
                    WHERE PeriodId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                    IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or Period not found.', 1;
                END
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                UPDATE CMS.Periods SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Period deleted'
                WHERE PeriodId = @RecordId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'Period not found.', 1;
            END
            ELSE
                THROW 50004, 'Unsupported action on Periods.', 1;
        END
        ELSE
        BEGIN
            IF @Action = 'Upsert'
            BEGIN
                IF @RecordId IS NULL
                BEGIN
                    IF EXISTS (SELECT 1 FROM CMS.Rooms WHERE Code = @Code AND isDeleted = 0)
                        THROW 50002, 'Duplicate Room Code.', 1;
                    INSERT INTO CMS.Rooms (TenantId, Code, Name, Capacity, RoomType, createdBy, createdAt, logs, correlationId)
                    VALUES (@TenantId,
            @Code, @Name, @Capacity, @RoomType, @ActingUserName, @Now, N'Room created', @CorrelationId);
                    SET @RecordId = SCOPE_IDENTITY();
                END
                ELSE
                BEGIN
                    UPDATE CMS.Rooms
                    SET Code = @Code, Name = @Name, Capacity = @Capacity, RoomType = @RoomType,
                        updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Room updated'
                    WHERE RoomId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                    IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or Room not found.', 1;
                END
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                UPDATE CMS.Rooms SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Room deleted'
                WHERE RoomId = @RecordId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'Room not found.', 1;
            END
            ELSE
                THROW 50004, 'Unsupported action on Rooms.', 1;
        END

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            @Entity, CONVERT(NVARCHAR(50), @RecordId), CASE WHEN @Action = 'Delete' THEN 'Delete' ELSE 'Update' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(@Entity, N' ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_TT_Substitution_Manage
      Purpose        : Lists, assigns (checking substitute faculty slot clashes
                       and approved leave conflicts), or cancels faculty
                       substitutions + AuditLog (FR-TT-04).
   2. Parameters     :
      - @Action               | VARCHAR(15)           | INPUT  | List / Assign / Delete
      - @SubstitutionId       | INT NULL OUTPUT       | IN/OUT | SubstitutionId PK
      - @EntryId              | INT NULL              | INPUT  | Target TimetableEntryId
      - @SubstitutionDate     | DATE NULL             | INPUT  | Date of substitution
      - @SubstituteEmployeeId | INT NULL              | INPUT  | Covering faculty EmployeeId
      - @Reason               | NVARCHAR(300) NULL    | INPUT  | Substitution reason
      - @SectionId            | INT NULL              | INPUT  | Optional List filter
      - @EmployeeId           | INT NULL              | INPUT  | Optional List filter
      - @RequestingUserId     | INT                   | INPUT  | Caller UserId
      - @RequestingRole       | VARCHAR(10)           | INPUT  | Caller RoleCode
      - @ActingUserName       | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId        | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 14:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 14:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Substitutions (Read, Insert, Update)
      - CMS.TimetableEntries (Read)
      - CMS.LeaveApplications (Read)
      - CMS.Employees (Read)
      - CMS.Courses (Read)
      - CMS.Periods (Read)
      - CMS.Sections (Read)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_TT_Substitution_Manage
    @Action               VARCHAR(15),
    @SubstitutionId       INT = NULL OUTPUT,
    @EntryId              INT = NULL,
    @SubstitutionDate     DATE = NULL,
    @SubstituteEmployeeId INT = NULL,
    @Reason               NVARCHAR(300) = NULL,
    @SectionId            INT = NULL,
    @EmployeeId           INT = NULL,
    @RequestingUserId     INT = 1,
    @RequestingRole       VARCHAR(10) = 'SA',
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
    DECLARE @LinkedEmpId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @Action = 'List'
    BEGIN
        SELECT
            sub.SubstitutionId, sub.EntryId, sub.SubstitutionDate, sub.SubstituteEmployeeId,
            CONCAT(se.FirstName, N' ', se.LastName) AS SubstituteFacultyName,
            tt.EmployeeId AS RegularEmployeeId,
            CONCAT(re.FirstName, N' ', re.LastName) AS RegularFacultyName,
            tt.SectionId, sec.Name AS SectionName, tt.PeriodId, per.PeriodNo,
            c.Code AS CourseCode, c.Name AS CourseName, sub.Reason
        FROM CMS.Substitutions sub
        JOIN CMS.TimetableEntries tt ON tt.EntryId = sub.EntryId
        JOIN CMS.Employees se ON se.EmployeeId = sub.SubstituteEmployeeId
        JOIN CMS.Employees re ON re.EmployeeId = tt.EmployeeId
        JOIN CMS.Sections sec ON sec.SectionId = tt.SectionId
        JOIN CMS.Periods per ON per.PeriodId = tt.PeriodId
        JOIN CMS.Courses c ON c.CourseId = tt.CourseId
        WHERE sub.isDeleted = 0
          AND (@SubstitutionDate IS NULL OR sub.SubstitutionDate = @SubstitutionDate)
          AND (@SectionId IS NULL OR tt.SectionId = @SectionId)
          AND (@EmployeeId IS NULL OR sub.SubstituteEmployeeId = @EmployeeId OR tt.EmployeeId = @EmployeeId)
          AND (@RequestingRole <> 'FAC' OR sub.SubstituteEmployeeId = @LinkedEmpId OR tt.EmployeeId = @LinkedEmpId)
        ORDER BY sub.SubstitutionDate DESC, per.PeriodNo ASC;
        RETURN;
    END

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Assign'
        BEGIN
            DECLARE @AcademicYearId INT;
            DECLARE @DayOfWeek TINYINT;
            DECLARE @PeriodId INT;
            DECLARE @RegularEmpId INT;

            SELECT
                @AcademicYearId = tt.AcademicYearId,
                @DayOfWeek      = tt.[DayOfWeek],
                @PeriodId       = tt.PeriodId,
                @RegularEmpId   = tt.EmployeeId
            FROM CMS.TimetableEntries tt
            WHERE tt.EntryId = @EntryId AND tt.isDeleted = 0;

            IF @AcademicYearId IS NULL
                THROW 50001, 'TimetableEntry not found.', 1;

            IF @SubstituteEmployeeId = @RegularEmpId
                THROW 50004, 'Substitute faculty cannot be the same as regular faculty.', 1;

            IF EXISTS (SELECT 1 FROM CMS.Substitutions WHERE EntryId = @EntryId AND SubstitutionDate = @SubstitutionDate AND isDeleted = 0)
                THROW 50002, 'Substitution already exists for this entry and date.', 1;

            IF EXISTS (
                SELECT 1 FROM CMS.TimetableEntries tt2
                WHERE tt2.AcademicYearId = @AcademicYearId AND tt2.EmployeeId = @SubstituteEmployeeId
                  AND tt2.[DayOfWeek] = @DayOfWeek AND tt2.PeriodId = @PeriodId AND tt2.isDeleted = 0
            )
                THROW 50002, 'TIMETABLE_CLASH: Substitute faculty already has a scheduled class in this slot.', 1;

            IF EXISTS (
                SELECT 1 FROM CMS.Substitutions s2
                JOIN CMS.TimetableEntries tt2 ON tt2.EntryId = s2.EntryId
                WHERE s2.SubstituteEmployeeId = @SubstituteEmployeeId AND s2.SubstitutionDate = @SubstitutionDate
                  AND tt2.PeriodId = @PeriodId AND s2.isDeleted = 0
            )
                THROW 50002, 'TIMETABLE_CLASH: Substitute faculty is already assigned to another substitution in this slot.', 1;

            IF EXISTS (
                SELECT 1 FROM CMS.LeaveApplications la
                WHERE la.EmployeeId = @SubstituteEmployeeId AND la.Status = 'Approved' AND la.isDeleted = 0
                  AND @SubstitutionDate BETWEEN la.FromDate AND la.ToDate
            )
                THROW 50004, 'Substitute faculty is on approved leave on this date.', 1;

            INSERT INTO CMS.Substitutions (
                TenantId,
                EntryId, SubstitutionDate, SubstituteEmployeeId, Reason,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @EntryId, @SubstitutionDate, @SubstituteEmployeeId, @Reason,
                @ActingUserName, @Now, N'Faculty substitution assigned', @CorrelationId
            );
            SET @SubstitutionId = SCOPE_IDENTITY();
        END
        ELSE IF @Action = 'Delete'
        BEGIN
            UPDATE CMS.Substitutions
            SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now,
                correlationId = @CorrelationId, logs = N'Substitution cancelled'
            WHERE SubstitutionId = @SubstitutionId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Substitution not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported Substitution action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Substitutions', CONVERT(NVARCHAR(50), @SubstitutionId), CASE WHEN @Action = 'Assign' THEN 'Create' ELSE 'Delete' END,
                NULL, CONCAT(N'{"entryId":', COALESCE(@EntryId, 0), N',"substituteEmployeeId":', COALESCE(@SubstituteEmployeeId, 0), N'}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Substitution ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
