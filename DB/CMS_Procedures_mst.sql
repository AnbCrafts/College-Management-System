/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_mst.sql
   Purpose     : Master Data & Configuration stored procedures (AcademicYears,
                 Semesters, Departments, Programs, Courses, Sections, Batches,
                 Holidays, FeeHeads, GradeSchemes, InstitutionProfile, and
                 Bulk Import) under the CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_MST_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 13:45:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 13:45:00 IST (anb) - Initial MST procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_MST_AcademicYear_Activate
      Purpose        : Atomically deactivates the currently active AcademicYear
                       and activates the target AcademicYear, writing AuditLog.
   2. Parameters     :
      - @AcademicYearId   | INT                   | INPUT | Target AcademicYearId
      - @RequestingUserId | INT                   | INPUT | Admin UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Admin username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @Logs             | NVARCHAR(MAX) NULL    | INPUT | Optional change note
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:45:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:45:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AcademicYears (Read, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_MST_AcademicYear_Activate
    @AcademicYearId   INT,
    @RequestingUserId INT,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @Logs             NVARCHAR(MAX) = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @OldJson NVARCHAR(MAX);
    DECLARE @NewJson NVARCHAR(MAX);

    BEGIN TRY
        BEGIN TRANSACTION;

        IF NOT EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE AcademicYearId = @AcademicYearId AND isDeleted = 0)
            THROW 50001, 'AcademicYear not found.', 1;

        SELECT @OldJson = (
            SELECT AcademicYearId, Name, IsActive
            FROM CMS.AcademicYears
            WHERE IsActive = 1 AND isDeleted = 0
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        UPDATE CMS.AcademicYears
        SET IsActive      = 0,
            updatedBy     = @ActingUserName,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = COALESCE(@Logs, N'Deactivated during academic year switch')
        WHERE IsActive = 1
          AND AcademicYearId <> @AcademicYearId
          AND isDeleted = 0;

        UPDATE CMS.AcademicYears
        SET IsActive      = 1,
            active        = 1,
            updatedBy     = @ActingUserName,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = COALESCE(@Logs, N'Activated academic year')
        WHERE AcademicYearId = @AcademicYearId
          AND isDeleted = 0;

        SELECT @NewJson = (
            SELECT AcademicYearId, Name, IsActive
            FROM CMS.AcademicYears
            WHERE AcademicYearId = @AcademicYearId
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'AcademicYears', CONVERT(NVARCHAR(50), @AcademicYearId), 'Update',
            @OldJson, @NewJson, @RequestingUserId,
            @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(@Logs, N'Active academic year switched')
        );

        COMMIT TRANSACTION;

        SELECT AcademicYearId, Name, StartDate, EndDate, IsActive, rowVersion
        FROM CMS.AcademicYears
        WHERE AcademicYearId = @AcademicYearId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_MST_Catalog_CRUD
      Purpose        : Unified paged list, detail lookup, create, update (with
                       RowVersion check), and soft-delete + AuditLog for 9
                       master tables: AcademicYears, Semesters, Departments,
                       Programs, Courses, Sections, Batches, Holidays, FeeHeads.
   2. Parameters     :
      - @Entity           | NVARCHAR(50)          | INPUT  | Target master table name
      - @Action           | VARCHAR(15)           | INPUT  | List/GetById/Create/Update/Delete
      - @RecordId         | INT NULL              | INPUT  | PK for GetById/Update/Delete
      - @ParentId         | INT NULL              | INPUT  | Optional parent filter (Dept/Prog/Year)
      - @Search           | NVARCHAR(100) NULL    | INPUT  | Search filter for List
      - @PayloadJson      | NVARCHAR(MAX) NULL    | INPUT  | JSON field payload for Create/Update
      - @RowVer           | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @PageNo           | INT = 1               | INPUT  | 1-based page number
      - @PageSize         | INT = 20              | INPUT  | Page size (1..100)
      - @SortBy           | NVARCHAR(50)          | INPUT  | Allow-listed sort column
      - @SortDir          | VARCHAR(4)            | INPUT  | ASC or DESC
      - @RequestingUserId | INT NULL              | INPUT  | Acting UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Acting username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @Logs             | NVARCHAR(MAX) NULL    | INPUT  | Optional change note
      - @TotalCount       | INT OUTPUT            | OUTPUT | Total matching rows for List
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:45:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:45:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.AcademicYears (Read, Insert, Update)
      - CMS.Semesters (Read, Insert, Update)
      - CMS.Departments (Read, Insert, Update)
      - CMS.Programs (Read, Insert, Update)
      - CMS.Courses (Read, Insert, Update)
      - CMS.Sections (Read, Insert, Update)
      - CMS.Batches (Read, Insert, Update)
      - CMS.Holidays (Read, Insert, Update)
      - CMS.FeeHeads (Read, Insert, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_MST_Catalog_CRUD
    @Entity           NVARCHAR(50),
    @Action           VARCHAR(15),
    @RecordId         INT = NULL,
    @ParentId         INT = NULL,
    @Search           NVARCHAR(100) = NULL,
    @PayloadJson      NVARCHAR(MAX) = NULL,
    @RowVer           BINARY(8) = NULL,
    @PageNo           INT = 1,
    @PageSize         INT = 20,
    @SortBy           NVARCHAR(50) = N'Id',
    @SortDir          VARCHAR(4) = 'ASC',
    @RequestingUserId INT = NULL,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @Logs             NVARCHAR(MAX) = NULL,
    @TotalCount       INT = 0 OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Entity NOT IN (N'AcademicYears',N'Semesters',N'Departments',N'Programs',N'Courses',N'Sections',N'Batches',N'Holidays',N'FeeHeads')
        THROW 50004, 'Unsupported master catalog entity.', 1;

    IF @Action NOT IN ('List','GetById','Create','Update','Delete')
        THROW 50004, 'Unsupported catalog action.', 1;

    IF @Action IN ('Create','Update') AND (@PayloadJson IS NULL OR ISJSON(@PayloadJson) = 0)
        THROW 50004, 'Valid JSON PayloadJson is required.', 1;

    IF @PageNo < 1 SET @PageNo = 1;
    IF @PageSize < 1 OR @PageSize > 100 SET @PageSize = 20;
    IF UPPER(@SortDir) NOT IN ('ASC','DESC') SET @SortDir = 'ASC';

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @OldJson NVARCHAR(MAX) = NULL;
    DECLARE @NewJson NVARCHAR(MAX) = NULL;
    DECLARE @AffectedId INT = @RecordId;

    /* ------------------------------------------------------------------------
       READ OPERATIONS (List / GetById)
       ------------------------------------------------------------------------ */
    IF @Action = 'List'
    BEGIN
        IF @Entity = N'AcademicYears'
        BEGIN
            SELECT @TotalCount = COUNT(1) FROM CMS.AcademicYears WHERE isDeleted = 0 AND (@Search IS NULL OR Name LIKE N'%' + @Search + N'%');
            SELECT AcademicYearId, Name, StartDate, EndDate, IsActive, active, createdAt, rowVersion
            FROM CMS.AcademicYears
            WHERE isDeleted = 0 AND (@Search IS NULL OR Name LIKE N'%' + @Search + N'%')
            ORDER BY CASE WHEN @SortBy = N'Name' AND @SortDir = 'DESC' THEN Name END DESC,
                     CASE WHEN @SortBy = N'Name' AND @SortDir = 'ASC' THEN Name END ASC,
                     StartDate DESC
            OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        END
        ELSE IF @Entity = N'Semesters'
        BEGIN
            SELECT @TotalCount = COUNT(1) FROM CMS.Semesters s WHERE s.isDeleted = 0 AND (@ParentId IS NULL OR s.AcademicYearId = @ParentId) AND (@Search IS NULL OR s.Name LIKE N'%' + @Search + N'%');
            SELECT s.SemesterId, s.AcademicYearId, ay.Name AS AcademicYearName, s.SemesterNo, s.Name, s.StartDate, s.EndDate, s.active, s.rowVersion
            FROM CMS.Semesters s
            JOIN CMS.AcademicYears ay ON ay.AcademicYearId = s.AcademicYearId
            WHERE s.isDeleted = 0 AND (@ParentId IS NULL OR s.AcademicYearId = @ParentId) AND (@Search IS NULL OR s.Name LIKE N'%' + @Search + N'%')
            ORDER BY s.AcademicYearId DESC, s.SemesterNo ASC
            OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        END
        ELSE IF @Entity = N'Departments'
        BEGIN
            SELECT @TotalCount = COUNT(1) FROM CMS.Departments d WHERE d.isDeleted = 0 AND (@Search IS NULL OR d.Code LIKE N'%' + @Search + N'%' OR d.Name LIKE N'%' + @Search + N'%');
            SELECT d.DepartmentId, d.Code, d.Name, d.HodEmployeeId, CONCAT(e.FirstName, N' ', e.LastName) AS HodName, d.active, d.rowVersion
            FROM CMS.Departments d
            LEFT JOIN CMS.Employees e ON e.EmployeeId = d.HodEmployeeId AND e.isDeleted = 0
            WHERE d.isDeleted = 0 AND (@Search IS NULL OR d.Code LIKE N'%' + @Search + N'%' OR d.Name LIKE N'%' + @Search + N'%')
            ORDER BY CASE WHEN @SortBy = N'Code' AND @SortDir = 'DESC' THEN d.Code END DESC, d.Name ASC
            OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        END
        ELSE IF @Entity = N'Programs'
        BEGIN
            SELECT @TotalCount = COUNT(1) FROM CMS.Programs p WHERE p.isDeleted = 0 AND (@ParentId IS NULL OR p.DepartmentId = @ParentId) AND (@Search IS NULL OR p.Code LIKE N'%' + @Search + N'%' OR p.Name LIKE N'%' + @Search + N'%');
            SELECT p.ProgramId, p.DepartmentId, d.Code AS DepartmentCode, p.Code, p.Name, p.[Level], p.DurationSemesters, p.GradeSchemeId, gs.Code AS GradeSchemeCode, p.active, p.rowVersion
            FROM CMS.Programs p
            JOIN CMS.Departments d ON d.DepartmentId = p.DepartmentId
            JOIN CMS.GradeSchemes gs ON gs.GradeSchemeId = p.GradeSchemeId
            WHERE p.isDeleted = 0 AND (@ParentId IS NULL OR p.DepartmentId = @ParentId) AND (@Search IS NULL OR p.Code LIKE N'%' + @Search + N'%' OR p.Name LIKE N'%' + @Search + N'%')
            ORDER BY p.Code ASC
            OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        END
        ELSE IF @Entity = N'Courses'
        BEGIN
            SELECT @TotalCount = COUNT(1) FROM CMS.Courses c WHERE c.isDeleted = 0 AND (@ParentId IS NULL OR c.ProgramId = @ParentId) AND (@Search IS NULL OR c.Code LIKE N'%' + @Search + N'%' OR c.Name LIKE N'%' + @Search + N'%');
            SELECT c.CourseId, c.ProgramId, p.Code AS ProgramCode, c.SemesterNo, c.Code, c.Name, c.Credits, c.CourseType, c.MaxInternalMarks, c.MaxExternalMarks, c.PassMarksPercent, c.IsElective, c.active, c.rowVersion
            FROM CMS.Courses c
            JOIN CMS.Programs p ON p.ProgramId = c.ProgramId
            WHERE c.isDeleted = 0 AND (@ParentId IS NULL OR c.ProgramId = @ParentId) AND (@Search IS NULL OR c.Code LIKE N'%' + @Search + N'%' OR c.Name LIKE N'%' + @Search + N'%')
            ORDER BY c.ProgramId, c.SemesterNo, c.Code
            OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        END
        ELSE IF @Entity = N'Sections'
        BEGIN
            SELECT @TotalCount = COUNT(1) FROM CMS.Sections s WHERE s.isDeleted = 0 AND (@ParentId IS NULL OR s.ProgramId = @ParentId) AND (@Search IS NULL OR s.Name LIKE N'%' + @Search + N'%');
            SELECT
                s.SectionId, s.ProgramId, p.Code AS ProgramCode, s.AcademicYearId, ay.Name AS AcademicYearName,
                s.SemesterNo, s.Name, s.Capacity,
                (SELECT COUNT(1) FROM CMS.Students st WHERE st.SectionId = s.SectionId AND st.Status = 'Active' AND st.isDeleted = 0) AS EnrolledStudents,
                s.active, s.rowVersion
            FROM CMS.Sections s
            JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
            JOIN CMS.AcademicYears ay ON ay.AcademicYearId = s.AcademicYearId
            WHERE s.isDeleted = 0 AND (@ParentId IS NULL OR s.ProgramId = @ParentId) AND (@Search IS NULL OR s.Name LIKE N'%' + @Search + N'%')
            ORDER BY s.AcademicYearId DESC, s.ProgramId, s.SemesterNo, s.Name
            OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        END
        ELSE IF @Entity = N'Batches'
        BEGIN
            SELECT @TotalCount = COUNT(1) FROM CMS.Batches b WHERE b.isDeleted = 0 AND (@ParentId IS NULL OR b.ProgramId = @ParentId) AND (@Search IS NULL OR b.Name LIKE N'%' + @Search + N'%');
            SELECT b.BatchId, b.ProgramId, p.Code AS ProgramCode, b.AdmissionYear, b.Name, b.active, b.rowVersion
            FROM CMS.Batches b
            JOIN CMS.Programs p ON p.ProgramId = b.ProgramId
            WHERE b.isDeleted = 0 AND (@ParentId IS NULL OR b.ProgramId = @ParentId) AND (@Search IS NULL OR b.Name LIKE N'%' + @Search + N'%')
            ORDER BY b.AdmissionYear DESC, b.Name
            OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        END
        ELSE IF @Entity = N'Holidays'
        BEGIN
            SELECT @TotalCount = COUNT(1) FROM CMS.Holidays h WHERE h.isDeleted = 0 AND (@ParentId IS NULL OR h.AcademicYearId = @ParentId) AND (@Search IS NULL OR h.Title LIKE N'%' + @Search + N'%');
            SELECT h.HolidayId, h.AcademicYearId, ay.Name AS AcademicYearName, h.HolidayDate, h.Title, h.active, h.rowVersion
            FROM CMS.Holidays h
            JOIN CMS.AcademicYears ay ON ay.AcademicYearId = h.AcademicYearId
            WHERE h.isDeleted = 0 AND (@ParentId IS NULL OR h.AcademicYearId = @ParentId) AND (@Search IS NULL OR h.Title LIKE N'%' + @Search + N'%')
            ORDER BY h.HolidayDate ASC
            OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        END
        ELSE IF @Entity = N'FeeHeads'
        BEGIN
            SELECT @TotalCount = COUNT(1) FROM CMS.FeeHeads fh WHERE fh.isDeleted = 0 AND (@Search IS NULL OR fh.Code LIKE N'%' + @Search + N'%' OR fh.Name LIKE N'%' + @Search + N'%');
            SELECT fh.FeeHeadId, fh.Code, fh.Name, fh.HeadType, fh.active, fh.rowVersion
            FROM CMS.FeeHeads fh
            WHERE fh.isDeleted = 0 AND (@Search IS NULL OR fh.Code LIKE N'%' + @Search + N'%' OR fh.Name LIKE N'%' + @Search + N'%')
            ORDER BY fh.HeadType, fh.Code
            OFFSET (@PageNo - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
        END

        RETURN;
    END

    IF @Action = 'GetById'
    BEGIN
        IF @RecordId IS NULL THROW 50004, 'RecordId is required for GetById.', 1;

        IF @Entity = N'AcademicYears' SELECT * FROM CMS.AcademicYears WHERE AcademicYearId = @RecordId AND isDeleted = 0;
        ELSE IF @Entity = N'Semesters' SELECT * FROM CMS.Semesters WHERE SemesterId = @RecordId AND isDeleted = 0;
        ELSE IF @Entity = N'Departments' SELECT * FROM CMS.Departments WHERE DepartmentId = @RecordId AND isDeleted = 0;
        ELSE IF @Entity = N'Programs' SELECT * FROM CMS.Programs WHERE ProgramId = @RecordId AND isDeleted = 0;
        ELSE IF @Entity = N'Courses' SELECT * FROM CMS.Courses WHERE CourseId = @RecordId AND isDeleted = 0;
        ELSE IF @Entity = N'Sections' SELECT * FROM CMS.Sections WHERE SectionId = @RecordId AND isDeleted = 0;
        ELSE IF @Entity = N'Batches' SELECT * FROM CMS.Batches WHERE BatchId = @RecordId AND isDeleted = 0;
        ELSE IF @Entity = N'Holidays' SELECT * FROM CMS.Holidays WHERE HolidayId = @RecordId AND isDeleted = 0;
        ELSE IF @Entity = N'FeeHeads' SELECT * FROM CMS.FeeHeads WHERE FeeHeadId = @RecordId AND isDeleted = 0;

        SET @TotalCount = @@ROWCOUNT;
        RETURN;
    END

    /* ------------------------------------------------------------------------
       WRITE OPERATIONS (Create / Update / Delete)
       ------------------------------------------------------------------------ */
    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Entity = N'AcademicYears'
        BEGIN
            DECLARE @AyName NVARCHAR(20) = JSON_VALUE(@PayloadJson, '$.name');
            DECLARE @AyStart DATE = TRY_CAST(JSON_VALUE(@PayloadJson, '$.startDate') AS DATE);
            DECLARE @AyEnd DATE = TRY_CAST(JSON_VALUE(@PayloadJson, '$.endDate') AS DATE);

            IF @Action = 'Create'
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE Name = @AyName AND isDeleted = 0)
                    THROW 50002, 'Duplicate AcademicYear Name.', 1;
                INSERT INTO CMS.AcademicYears (TenantId, Name, StartDate, EndDate, IsActive, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @AyName, @AyStart, @AyEnd, 0, @ActingUserName, @Now, COALESCE(@Logs, N'AcademicYear created'), @CorrelationId);
                SET @AffectedId = SCOPE_IDENTITY();
            END
            ELSE IF @Action = 'Update'
            BEGIN
                SELECT @OldJson = (SELECT AcademicYearId, Name, StartDate, EndDate, IsActive FROM CMS.AcademicYears WHERE AcademicYearId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'AcademicYear not found.', 1;
                IF EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE Name = @AyName AND AcademicYearId <> @RecordId AND isDeleted = 0)
                    THROW 50002, 'Duplicate AcademicYear Name.', 1;
                UPDATE CMS.AcademicYears
                SET Name = @AyName, StartDate = @AyStart, EndDate = @AyEnd,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'AcademicYear updated'), correlationId = @CorrelationId
                WHERE AcademicYearId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on AcademicYears.', 1;
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                SELECT @OldJson = (SELECT AcademicYearId, Name, IsActive FROM CMS.AcademicYears WHERE AcademicYearId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'AcademicYear not found.', 1;
                IF EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE AcademicYearId = @RecordId AND IsActive = 1 AND isDeleted = 0)
                    THROW 50004, 'Cannot delete the currently active AcademicYear.', 1;
                UPDATE CMS.AcademicYears SET isDeleted = 1, active = 0, IsActive = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'AcademicYear soft-deleted'), correlationId = @CorrelationId
                WHERE AcademicYearId = @RecordId AND isDeleted = 0;
            END
            SELECT @NewJson = (SELECT AcademicYearId, Name, StartDate, EndDate, IsActive, isDeleted FROM CMS.AcademicYears WHERE AcademicYearId = @AffectedId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        ELSE IF @Entity = N'Semesters'
        BEGIN
            DECLARE @SemAyId INT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.academicYearId') AS INT);
            DECLARE @SemNo TINYINT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.semesterNo') AS TINYINT);
            DECLARE @SemName NVARCHAR(30) = JSON_VALUE(@PayloadJson, '$.name');
            DECLARE @SemStart DATE = TRY_CAST(JSON_VALUE(@PayloadJson, '$.startDate') AS DATE);
            DECLARE @SemEnd DATE = TRY_CAST(JSON_VALUE(@PayloadJson, '$.endDate') AS DATE);

            IF @Action = 'Create'
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.Semesters WHERE AcademicYearId = @SemAyId AND SemesterNo = @SemNo AND isDeleted = 0)
                    THROW 50002, 'Duplicate SemesterNo for AcademicYear.', 1;
                INSERT INTO CMS.Semesters (TenantId, AcademicYearId, SemesterNo, Name, StartDate, EndDate, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @SemAyId, @SemNo, @SemName, @SemStart, @SemEnd, @ActingUserName, @Now, COALESCE(@Logs, N'Semester created'), @CorrelationId);
                SET @AffectedId = SCOPE_IDENTITY();
            END
            ELSE IF @Action = 'Update'
            BEGIN
                SELECT @OldJson = (SELECT SemesterId, AcademicYearId, SemesterNo, Name, StartDate, EndDate FROM CMS.Semesters WHERE SemesterId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Semester not found.', 1;
                UPDATE CMS.Semesters
                SET AcademicYearId = @SemAyId, SemesterNo = @SemNo, Name = @SemName, StartDate = @SemStart, EndDate = @SemEnd,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Semester updated'), correlationId = @CorrelationId
                WHERE SemesterId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on Semesters.', 1;
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                SELECT @OldJson = (SELECT SemesterId, AcademicYearId, SemesterNo, Name FROM CMS.Semesters WHERE SemesterId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Semester not found.', 1;
                UPDATE CMS.Semesters SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Semester soft-deleted'), correlationId = @CorrelationId
                WHERE SemesterId = @RecordId AND isDeleted = 0;
            END
            SELECT @NewJson = (SELECT SemesterId, AcademicYearId, SemesterNo, Name, StartDate, EndDate, isDeleted FROM CMS.Semesters WHERE SemesterId = @AffectedId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        ELSE IF @Entity = N'Departments'
        BEGIN
            DECLARE @DeptCode NVARCHAR(20) = JSON_VALUE(@PayloadJson, '$.code');
            DECLARE @DeptName NVARCHAR(120) = JSON_VALUE(@PayloadJson, '$.name');
            DECLARE @DeptHod INT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.hodEmployeeId') AS INT);

            IF @Action = 'Create'
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.Departments WHERE Code = @DeptCode AND isDeleted = 0)
                    THROW 50002, 'Duplicate Department Code.', 1;
                INSERT INTO CMS.Departments (TenantId, Code, Name, HodEmployeeId, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @DeptCode, @DeptName, @DeptHod, @ActingUserName, @Now, COALESCE(@Logs, N'Department created'), @CorrelationId);
                SET @AffectedId = SCOPE_IDENTITY();
            END
            ELSE IF @Action = 'Update'
            BEGIN
                SELECT @OldJson = (SELECT DepartmentId, Code, Name, HodEmployeeId FROM CMS.Departments WHERE DepartmentId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Department not found.', 1;
                IF EXISTS (SELECT 1 FROM CMS.Departments WHERE Code = @DeptCode AND DepartmentId <> @RecordId AND isDeleted = 0)
                    THROW 50002, 'Duplicate Department Code.', 1;
                UPDATE CMS.Departments
                SET Code = @DeptCode, Name = @DeptName, HodEmployeeId = @DeptHod,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Department updated'), correlationId = @CorrelationId
                WHERE DepartmentId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on Departments.', 1;
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                SELECT @OldJson = (SELECT DepartmentId, Code, Name FROM CMS.Departments WHERE DepartmentId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Department not found.', 1;
                UPDATE CMS.Departments SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Department soft-deleted'), correlationId = @CorrelationId
                WHERE DepartmentId = @RecordId AND isDeleted = 0;
            END
            SELECT @NewJson = (SELECT DepartmentId, Code, Name, HodEmployeeId, isDeleted FROM CMS.Departments WHERE DepartmentId = @AffectedId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        ELSE IF @Entity = N'Programs'
        BEGIN
            DECLARE @PrDeptId INT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.departmentId') AS INT);
            DECLARE @PrCode NVARCHAR(20) = JSON_VALUE(@PayloadJson, '$.code');
            DECLARE @PrName NVARCHAR(150) = JSON_VALUE(@PayloadJson, '$.name');
            DECLARE @PrLevel CHAR(2) = JSON_VALUE(@PayloadJson, '$.level');
            DECLARE @PrDur TINYINT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.durationSemesters') AS TINYINT);
            DECLARE @PrGsId INT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.gradeSchemeId') AS INT);

            IF @Action = 'Create'
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.Programs WHERE Code = @PrCode AND isDeleted = 0)
                    THROW 50002, 'Duplicate Program Code.', 1;
                INSERT INTO CMS.Programs (TenantId, DepartmentId, Code, Name, [Level], DurationSemesters, GradeSchemeId, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @PrDeptId, @PrCode, @PrName, @PrLevel, @PrDur, @PrGsId, @ActingUserName, @Now, COALESCE(@Logs, N'Program created'), @CorrelationId);
                SET @AffectedId = SCOPE_IDENTITY();
            END
            ELSE IF @Action = 'Update'
            BEGIN
                SELECT @OldJson = (SELECT ProgramId, DepartmentId, Code, Name, [Level], DurationSemesters, GradeSchemeId FROM CMS.Programs WHERE ProgramId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Program not found.', 1;
                IF EXISTS (SELECT 1 FROM CMS.Programs WHERE Code = @PrCode AND ProgramId <> @RecordId AND isDeleted = 0)
                    THROW 50002, 'Duplicate Program Code.', 1;
                UPDATE CMS.Programs
                SET DepartmentId = @PrDeptId, Code = @PrCode, Name = @PrName, [Level] = @PrLevel, DurationSemesters = @PrDur, GradeSchemeId = @PrGsId,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Program updated'), correlationId = @CorrelationId
                WHERE ProgramId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on Programs.', 1;
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                SELECT @OldJson = (SELECT ProgramId, Code, Name FROM CMS.Programs WHERE ProgramId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Program not found.', 1;
                UPDATE CMS.Programs SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Program soft-deleted'), correlationId = @CorrelationId
                WHERE ProgramId = @RecordId AND isDeleted = 0;
            END
            SELECT @NewJson = (SELECT ProgramId, DepartmentId, Code, Name, [Level], DurationSemesters, GradeSchemeId, isDeleted FROM CMS.Programs WHERE ProgramId = @AffectedId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        ELSE IF @Entity = N'Courses'
        BEGIN
            DECLARE @CrProgId INT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.programId') AS INT);
            DECLARE @CrSemNo TINYINT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.semesterNo') AS TINYINT);
            DECLARE @CrCode NVARCHAR(20) = JSON_VALUE(@PayloadJson, '$.code');
            DECLARE @CrName NVARCHAR(150) = JSON_VALUE(@PayloadJson, '$.name');
            DECLARE @CrCredits DECIMAL(4,1) = TRY_CAST(JSON_VALUE(@PayloadJson, '$.credits') AS DECIMAL(4,1));
            DECLARE @CrType VARCHAR(15) = JSON_VALUE(@PayloadJson, '$.courseType');
            DECLARE @CrMaxInt DECIMAL(6,2) = COALESCE(TRY_CAST(JSON_VALUE(@PayloadJson, '$.maxInternalMarks') AS DECIMAL(6,2)), 0);
            DECLARE @CrMaxExt DECIMAL(6,2) = COALESCE(TRY_CAST(JSON_VALUE(@PayloadJson, '$.maxExternalMarks') AS DECIMAL(6,2)), 0);
            DECLARE @CrPassPct DECIMAL(5,2) = COALESCE(TRY_CAST(JSON_VALUE(@PayloadJson, '$.passMarksPercent') AS DECIMAL(5,2)), 40.00);
            DECLARE @CrIsElec BIT = COALESCE(TRY_CAST(JSON_VALUE(@PayloadJson, '$.isElective') AS BIT), 0);

            IF @Action = 'Create'
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.Courses WHERE Code = @CrCode AND isDeleted = 0)
                    THROW 50002, 'Duplicate Course Code.', 1;
                INSERT INTO CMS.Courses (TenantId, ProgramId, SemesterNo, Code, Name, Credits, CourseType, MaxInternalMarks, MaxExternalMarks, PassMarksPercent, IsElective, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @CrProgId, @CrSemNo, @CrCode, @CrName, @CrCredits, @CrType, @CrMaxInt, @CrMaxExt, @CrPassPct, @CrIsElec, @ActingUserName, @Now, COALESCE(@Logs, N'Course created'), @CorrelationId);
                SET @AffectedId = SCOPE_IDENTITY();
            END
            ELSE IF @Action = 'Update'
            BEGIN
                SELECT @OldJson = (SELECT CourseId, ProgramId, SemesterNo, Code, Name, Credits, CourseType, MaxInternalMarks, MaxExternalMarks, PassMarksPercent, IsElective FROM CMS.Courses WHERE CourseId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Course not found.', 1;
                IF EXISTS (SELECT 1 FROM CMS.Courses WHERE Code = @CrCode AND CourseId <> @RecordId AND isDeleted = 0)
                    THROW 50002, 'Duplicate Course Code.', 1;
                UPDATE CMS.Courses
                SET ProgramId = @CrProgId, SemesterNo = @CrSemNo, Code = @CrCode, Name = @CrName, Credits = @CrCredits, CourseType = @CrType,
                    MaxInternalMarks = @CrMaxInt, MaxExternalMarks = @CrMaxExt, PassMarksPercent = @CrPassPct, IsElective = @CrIsElec,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Course updated'), correlationId = @CorrelationId
                WHERE CourseId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on Courses.', 1;
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                SELECT @OldJson = (SELECT CourseId, Code, Name FROM CMS.Courses WHERE CourseId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Course not found.', 1;
                UPDATE CMS.Courses SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Course soft-deleted'), correlationId = @CorrelationId
                WHERE CourseId = @RecordId AND isDeleted = 0;
            END
            SELECT @NewJson = (SELECT CourseId, ProgramId, SemesterNo, Code, Name, Credits, CourseType, isDeleted FROM CMS.Courses WHERE CourseId = @AffectedId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        ELSE IF @Entity = N'Sections'
        BEGIN
            DECLARE @ScProgId INT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.programId') AS INT);
            DECLARE @ScAyId INT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.academicYearId') AS INT);
            DECLARE @ScSemNo TINYINT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.semesterNo') AS TINYINT);
            DECLARE @ScName NVARCHAR(20) = LTRIM(RTRIM(JSON_VALUE(@PayloadJson, '$.name')));
            DECLARE @ScCap INT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.capacity') AS INT);

            IF @Action IN ('Create', 'Update') AND (@ScCap IS NULL OR @ScCap <= 0)
                THROW 50004, 'Section Capacity must be greater than zero.', 1;

            IF @Action = 'Create'
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.Sections WHERE ProgramId = @ScProgId AND AcademicYearId = @ScAyId AND SemesterNo = @ScSemNo AND Name = @ScName AND isDeleted = 0)
                    THROW 50002, 'Duplicate Section for Program/Year/Semester.', 1;
                INSERT INTO CMS.Sections (TenantId, ProgramId, AcademicYearId, SemesterNo, Name, Capacity, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @ScProgId, @ScAyId, @ScSemNo, @ScName, @ScCap, @ActingUserName, @Now, COALESCE(@Logs, N'Section created'), @CorrelationId);
                SET @AffectedId = SCOPE_IDENTITY();
            END
            ELSE IF @Action = 'Update'
            BEGIN
                SELECT @OldJson = (SELECT SectionId, ProgramId, AcademicYearId, SemesterNo, Name, Capacity FROM CMS.Sections WHERE SectionId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Section not found.', 1;
                IF EXISTS (SELECT 1 FROM CMS.Sections WHERE ProgramId = @ScProgId AND AcademicYearId = @ScAyId AND SemesterNo = @ScSemNo AND Name = @ScName AND SectionId <> @RecordId AND isDeleted = 0)
                    THROW 50002, 'Duplicate Section for Program/Year/Semester.', 1;
                DECLARE @SecEnrolled INT = (SELECT COUNT(1) FROM CMS.Students WHERE SectionId = @RecordId AND Status = 'Active' AND isDeleted = 0);
                IF @ScCap < @SecEnrolled
                    THROW 50002, 'SECTION_CAPACITY_EXCEEDED: Cannot reduce section capacity below currently enrolled active students.', 1;
                UPDATE CMS.Sections
                SET ProgramId = @ScProgId, AcademicYearId = @ScAyId, SemesterNo = @ScSemNo, Name = @ScName, Capacity = @ScCap,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Section updated'), correlationId = @CorrelationId
                WHERE SectionId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on Sections.', 1;
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                SELECT @OldJson = (SELECT SectionId, Name, Capacity FROM CMS.Sections WHERE SectionId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Section not found.', 1;
                IF EXISTS (SELECT 1 FROM CMS.Students WHERE SectionId = @RecordId AND Status = 'Active' AND isDeleted = 0)
                    THROW 50002, 'Cannot delete Section while active students are assigned to it.', 1;
                UPDATE CMS.Sections SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Section soft-deleted'), correlationId = @CorrelationId
                WHERE SectionId = @RecordId AND isDeleted = 0;
            END
            SELECT @NewJson = (SELECT SectionId, ProgramId, AcademicYearId, SemesterNo, Name, Capacity, isDeleted FROM CMS.Sections WHERE SectionId = @AffectedId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        ELSE IF @Entity = N'Batches'
        BEGIN
            DECLARE @BtProgId INT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.programId') AS INT);
            DECLARE @BtYear SMALLINT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.admissionYear') AS SMALLINT);
            DECLARE @BtName NVARCHAR(50) = LTRIM(RTRIM(JSON_VALUE(@PayloadJson, '$.name')));

            IF @Action = 'Create'
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.Batches WHERE ProgramId = @BtProgId AND AdmissionYear = @BtYear AND Name = @BtName AND isDeleted = 0)
                    THROW 50002, 'Duplicate Batch for Program/AdmissionYear.', 1;
                INSERT INTO CMS.Batches (TenantId, ProgramId, AdmissionYear, Name, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @BtProgId, @BtYear, @BtName, @ActingUserName, @Now, COALESCE(@Logs, N'Batch created'), @CorrelationId);
                SET @AffectedId = SCOPE_IDENTITY();
            END
            ELSE IF @Action = 'Update'
            BEGIN
                SELECT @OldJson = (SELECT BatchId, ProgramId, AdmissionYear, Name FROM CMS.Batches WHERE BatchId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Batch not found.', 1;
                IF EXISTS (SELECT 1 FROM CMS.Batches WHERE ProgramId = @BtProgId AND AdmissionYear = @BtYear AND Name = @BtName AND BatchId <> @RecordId AND isDeleted = 0)
                    THROW 50002, 'Duplicate Batch for Program/AdmissionYear.', 1;
                UPDATE CMS.Batches
                SET ProgramId = @BtProgId, AdmissionYear = @BtYear, Name = @BtName,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Batch updated'), correlationId = @CorrelationId
                WHERE BatchId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on Batches.', 1;
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                SELECT @OldJson = (SELECT BatchId, AdmissionYear, Name FROM CMS.Batches WHERE BatchId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Batch not found.', 1;
                IF EXISTS (SELECT 1 FROM CMS.Students WHERE BatchId = @RecordId AND Status = 'Active' AND isDeleted = 0)
                    THROW 50002, 'Cannot delete Batch while active students are assigned to it.', 1;
                UPDATE CMS.Batches SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Batch soft-deleted'), correlationId = @CorrelationId
                WHERE BatchId = @RecordId AND isDeleted = 0;
            END
            SELECT @NewJson = (SELECT BatchId, ProgramId, AdmissionYear, Name, isDeleted FROM CMS.Batches WHERE BatchId = @AffectedId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        ELSE IF @Entity = N'Holidays'
        BEGIN
            DECLARE @HlAyId INT = TRY_CAST(JSON_VALUE(@PayloadJson, '$.academicYearId') AS INT);
            DECLARE @HlDate DATE = TRY_CAST(JSON_VALUE(@PayloadJson, '$.holidayDate') AS DATE);
            DECLARE @HlTitle NVARCHAR(150) = JSON_VALUE(@PayloadJson, '$.title');

            IF @Action = 'Create'
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.Holidays WHERE AcademicYearId = @HlAyId AND HolidayDate = @HlDate AND isDeleted = 0)
                    THROW 50002, 'Duplicate Holiday on same date for AcademicYear.', 1;
                INSERT INTO CMS.Holidays (TenantId, AcademicYearId, HolidayDate, Title, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @HlAyId, @HlDate, @HlTitle, @ActingUserName, @Now, COALESCE(@Logs, N'Holiday created'), @CorrelationId);
                SET @AffectedId = SCOPE_IDENTITY();
            END
            ELSE IF @Action = 'Update'
            BEGIN
                SELECT @OldJson = (SELECT HolidayId, AcademicYearId, HolidayDate, Title FROM CMS.Holidays WHERE HolidayId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Holiday not found.', 1;
                UPDATE CMS.Holidays
                SET AcademicYearId = @HlAyId, HolidayDate = @HlDate, Title = @HlTitle,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Holiday updated'), correlationId = @CorrelationId
                WHERE HolidayId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on Holidays.', 1;
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                SELECT @OldJson = (SELECT HolidayId, HolidayDate, Title FROM CMS.Holidays WHERE HolidayId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'Holiday not found.', 1;
                UPDATE CMS.Holidays SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Holiday soft-deleted'), correlationId = @CorrelationId
                WHERE HolidayId = @RecordId AND isDeleted = 0;
            END
            SELECT @NewJson = (SELECT HolidayId, AcademicYearId, HolidayDate, Title, isDeleted FROM CMS.Holidays WHERE HolidayId = @AffectedId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        ELSE IF @Entity = N'FeeHeads'
        BEGIN
            DECLARE @FhCode NVARCHAR(25) = JSON_VALUE(@PayloadJson, '$.code');
            DECLARE @FhName NVARCHAR(100) = JSON_VALUE(@PayloadJson, '$.name');
            DECLARE @FhType VARCHAR(20) = JSON_VALUE(@PayloadJson, '$.headType');

            IF @Action = 'Create'
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.FeeHeads WHERE Code = @FhCode AND isDeleted = 0)
                    THROW 50002, 'Duplicate FeeHead Code.', 1;
                INSERT INTO CMS.FeeHeads (TenantId, Code, Name, HeadType, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @FhCode, @FhName, @FhType, @ActingUserName, @Now, COALESCE(@Logs, N'FeeHead created'), @CorrelationId);
                SET @AffectedId = SCOPE_IDENTITY();
            END
            ELSE IF @Action = 'Update'
            BEGIN
                SELECT @OldJson = (SELECT FeeHeadId, Code, Name, HeadType FROM CMS.FeeHeads WHERE FeeHeadId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'FeeHead not found.', 1;
                UPDATE CMS.FeeHeads
                SET Code = @FhCode, Name = @FhName, HeadType = @FhType,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'FeeHead updated'), correlationId = @CorrelationId
                WHERE FeeHeadId = @RecordId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on FeeHeads.', 1;
            END
            ELSE IF @Action = 'Delete'
            BEGIN
                SELECT @OldJson = (SELECT FeeHeadId, Code, Name, HeadType FROM CMS.FeeHeads WHERE FeeHeadId = @RecordId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'FeeHead not found.', 1;
                UPDATE CMS.FeeHeads SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'FeeHead soft-deleted'), correlationId = @CorrelationId
                WHERE FeeHeadId = @RecordId AND isDeleted = 0;
            END
            SELECT @NewJson = (SELECT FeeHeadId, Code, Name, HeadType, isDeleted FROM CMS.FeeHeads WHERE FeeHeadId = @AffectedId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            @Entity, CONVERT(NVARCHAR(50), @AffectedId), @Action,
            @OldJson, @NewJson, @RequestingUserId,
            @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(@Logs, CONCAT(@Entity, N' ', @Action))
        );

        COMMIT TRANSACTION;

        SELECT @AffectedId AS Id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_MST_GradeScheme_Manage
      Purpose        : Manages GradeSchemes and GradeSchemeDetails bands with
                       overlap validation, default toggle, RowVersion check,
                       and AuditLog entries (FR-MST-03).
   2. Parameters     :
      - @Action                    | VARCHAR(20)           | INPUT  | List/GetById/UpsertScheme/DeleteScheme/UpsertDetail/DeleteDetail
      - @GradeSchemeId             | INT NULL OUTPUT       | IN/OUT | GradeScheme PK
      - @GradeSchemeDetailId       | INT NULL OUTPUT       | IN/OUT | GradeSchemeDetail PK
      - @Code                      | NVARCHAR(30) NULL     | INPUT  | Scheme code
      - @Name                      | NVARCHAR(100) NULL    | INPUT  | Scheme name
      - @Regulation                | NVARCHAR(100) NULL    | INPUT  | University regulation
      - @PassMarksPercent          | DECIMAL(5,2) NULL     | INPUT  | Pass threshold %
      - @MinSubjectInternalPercent | DECIMAL(5,2) NULL     | INPUT  | Min internal %
      - @MinSubjectExternalPercent | DECIMAL(5,2) NULL     | INPUT  | Min external %
      - @IsDefault                 | BIT = 0               | INPUT  | Default flag
      - @EffectiveFromAcademicYearId | INT NULL            | INPUT  | Optional effective year
      - @Grade                     | NVARCHAR(4) NULL      | INPUT  | Grade letter (O, A+, etc.)
      - @MinPercent                | DECIMAL(5,2) NULL     | INPUT  | Band lower % bound
      - @MaxPercent                | DECIMAL(5,2) NULL     | INPUT  | Band upper % bound
      - @GradePoint                | DECIMAL(4,2) NULL     | INPUT  | Band grade point
      - @IsPassGrade               | BIT = 1               | INPUT  | Pass indicator
      - @Description               | NVARCHAR(50) NULL     | INPUT  | Band description
      - @RowVer                    | BINARY(8) NULL        | INPUT  | Concurrency token
      - @RequestingUserId          | INT NULL              | INPUT  | Admin/EXC UserId
      - @ActingUserName            | NVARCHAR(100)         | INPUT  | Acting username
      - @CorrelationId             | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @Logs                      | NVARCHAR(MAX) NULL    | INPUT  | Optional change note
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:45:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:45:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.GradeSchemes (Read, Insert, Update)
      - CMS.GradeSchemeDetails (Read, Insert, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_MST_GradeScheme_Manage
    @Action                      VARCHAR(20),
    @GradeSchemeId               INT = NULL OUTPUT,
    @GradeSchemeDetailId         INT = NULL OUTPUT,
    @Code                        NVARCHAR(30) = NULL,
    @Name                        NVARCHAR(100) = NULL,
    @Regulation                  NVARCHAR(100) = NULL,
    @PassMarksPercent            DECIMAL(5,2) = NULL,
    @MinSubjectInternalPercent   DECIMAL(5,2) = NULL,
    @MinSubjectExternalPercent   DECIMAL(5,2) = NULL,
    @IsDefault                   BIT = 0,
    @EffectiveFromAcademicYearId INT = NULL,
    @Grade                       NVARCHAR(4) = NULL,
    @MinPercent                  DECIMAL(5,2) = NULL,
    @MaxPercent                  DECIMAL(5,2) = NULL,
    @GradePoint                  DECIMAL(4,2) = NULL,
    @IsPassGrade                 BIT = 1,
    @Description                 NVARCHAR(50) = NULL,
    @RowVer                      BINARY(8) = NULL,
    @RequestingUserId            INT = NULL,
    @ActingUserName              NVARCHAR(100) = N'anb',
    @CorrelationId               UNIQUEIDENTIFIER = NULL,
    @Logs                        NVARCHAR(MAX) = NULL,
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
        SELECT GradeSchemeId, Code, Name, Regulation, PassMarksPercent, MinSubjectInternalPercent, MinSubjectExternalPercent, IsDefault, EffectiveFromAcademicYearId, active, rowVersion
        FROM CMS.GradeSchemes
        WHERE isDeleted = 0
        ORDER BY IsDefault DESC, Code ASC;
        RETURN;
    END

    IF @Action = 'GetById'
    BEGIN
        SELECT GradeSchemeId, Code, Name, Regulation, PassMarksPercent, MinSubjectInternalPercent, MinSubjectExternalPercent, IsDefault, EffectiveFromAcademicYearId, active, rowVersion
        FROM CMS.GradeSchemes
        WHERE GradeSchemeId = @GradeSchemeId AND isDeleted = 0;

        SELECT GradeSchemeDetailId, GradeSchemeId, Grade, MinPercent, MaxPercent, GradePoint, IsPassGrade, [Description], active, rowVersion
        FROM CMS.GradeSchemeDetails
        WHERE GradeSchemeId = @GradeSchemeId AND isDeleted = 0
        ORDER BY MinPercent DESC;
        RETURN;
    END

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @OldJson NVARCHAR(MAX) = NULL;
    DECLARE @NewJson NVARCHAR(MAX) = NULL;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'UpsertScheme'
        BEGIN
            IF @IsDefault = 1
            BEGIN
                UPDATE CMS.GradeSchemes
                SET IsDefault = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
                WHERE IsDefault = 1 AND isDeleted = 0 AND (@GradeSchemeId IS NULL OR GradeSchemeId <> @GradeSchemeId);
            END

            IF @GradeSchemeId IS NULL
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.GradeSchemes WHERE Code = @Code AND isDeleted = 0)
                    THROW 50002, 'Duplicate GradeScheme Code.', 1;

                INSERT INTO CMS.GradeSchemes (
                    TenantId,
                    Code, Name, Regulation, PassMarksPercent, MinSubjectInternalPercent,
                    MinSubjectExternalPercent, IsDefault, EffectiveFromAcademicYearId,
                    createdBy, createdAt, logs, correlationId
                )
                VALUES (
                    @TenantId,
                    @Code, @Name, @Regulation, @PassMarksPercent, @MinSubjectInternalPercent,
                    @MinSubjectExternalPercent, @IsDefault, @EffectiveFromAcademicYearId,
                    @ActingUserName, @Now, COALESCE(@Logs, N'GradeScheme created'), @CorrelationId
                );
                SET @GradeSchemeId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                SELECT @OldJson = (SELECT GradeSchemeId, Code, Name, Regulation, PassMarksPercent, IsDefault FROM CMS.GradeSchemes WHERE GradeSchemeId = @GradeSchemeId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'GradeScheme not found.', 1;
                IF EXISTS (SELECT 1 FROM CMS.GradeSchemes WHERE Code = @Code AND GradeSchemeId <> @GradeSchemeId AND isDeleted = 0)
                    THROW 50002, 'Duplicate GradeScheme Code.', 1;

                UPDATE CMS.GradeSchemes
                SET Code = @Code, Name = @Name, Regulation = @Regulation, PassMarksPercent = @PassMarksPercent,
                    MinSubjectInternalPercent = @MinSubjectInternalPercent, MinSubjectExternalPercent = @MinSubjectExternalPercent,
                    IsDefault = @IsDefault, EffectiveFromAcademicYearId = @EffectiveFromAcademicYearId,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'GradeScheme updated'), correlationId = @CorrelationId
                WHERE GradeSchemeId = @GradeSchemeId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);

                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on GradeSchemes.', 1;
            END

            SELECT @NewJson = (SELECT GradeSchemeId, Code, Name, Regulation, PassMarksPercent, IsDefault FROM CMS.GradeSchemes WHERE GradeSchemeId = @GradeSchemeId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
            VALUES (@TenantId,
            N'GradeSchemes', CONVERT(NVARCHAR(50), @GradeSchemeId), CASE WHEN @OldJson IS NULL THEN 'Create' ELSE 'Update' END, @OldJson, @NewJson, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, COALESCE(@Logs, N'GradeScheme saved'));
            SELECT @GradeSchemeId AS GradeSchemeId;
        END
        ELSE IF @Action = 'DeleteScheme'
        BEGIN
            SELECT @OldJson = (SELECT GradeSchemeId, Code, Name FROM CMS.GradeSchemes WHERE GradeSchemeId = @GradeSchemeId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            IF @OldJson IS NULL THROW 50001, 'GradeScheme not found.', 1;
            IF EXISTS (SELECT 1 FROM CMS.Programs WHERE GradeSchemeId = @GradeSchemeId AND isDeleted = 0)
                THROW 50002, 'Cannot delete GradeScheme while active Programs reference it.', 1;

            UPDATE CMS.GradeSchemes SET isDeleted = 1, active = 0, IsDefault = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'GradeScheme deleted'), correlationId = @CorrelationId
            WHERE GradeSchemeId = @GradeSchemeId AND isDeleted = 0;

            INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
            VALUES (@TenantId,
            N'GradeSchemes', CONVERT(NVARCHAR(50), @GradeSchemeId), 'Delete', @OldJson, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, COALESCE(@Logs, N'GradeScheme deleted'));
            SELECT @GradeSchemeId AS GradeSchemeId;
        END
        ELSE IF @Action = 'UpsertDetail'
        BEGIN
            IF @GradeSchemeId IS NULL OR NOT EXISTS (SELECT 1 FROM CMS.GradeSchemes WHERE GradeSchemeId = @GradeSchemeId AND isDeleted = 0)
                THROW 50001, 'Parent GradeScheme not found.', 1;

            IF @MaxPercent < @MinPercent
                THROW 50004, 'MaxPercent must be greater than or equal to MinPercent.', 1;

            IF EXISTS (
                SELECT 1 FROM CMS.GradeSchemeDetails d
                WHERE d.GradeSchemeId = @GradeSchemeId
                  AND d.isDeleted = 0
                  AND (@GradeSchemeDetailId IS NULL OR d.GradeSchemeDetailId <> @GradeSchemeDetailId)
                  AND (@MinPercent <= d.MaxPercent AND @MaxPercent >= d.MinPercent)
            )
                THROW 50002, 'Percentage range overlaps with an existing grade band.', 1;

            IF @GradeSchemeDetailId IS NULL
            BEGIN
                INSERT INTO CMS.GradeSchemeDetails (
                    TenantId,
                    GradeSchemeId, Grade, MinPercent, MaxPercent, GradePoint, IsPassGrade, [Description],
                    createdBy, createdAt, logs, correlationId
                )
                VALUES (
                    @TenantId,
                    @GradeSchemeId, @Grade, @MinPercent, @MaxPercent, @GradePoint, @IsPassGrade, @Description,
                    @ActingUserName, @Now, COALESCE(@Logs, N'Grade band added'), @CorrelationId
                );
                SET @GradeSchemeDetailId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                SELECT @OldJson = (SELECT GradeSchemeDetailId, Grade, MinPercent, MaxPercent, GradePoint, IsPassGrade FROM CMS.GradeSchemeDetails WHERE GradeSchemeDetailId = @GradeSchemeDetailId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                IF @OldJson IS NULL THROW 50001, 'GradeSchemeDetail not found.', 1;

                UPDATE CMS.GradeSchemeDetails
                SET Grade = @Grade, MinPercent = @MinPercent, MaxPercent = @MaxPercent, GradePoint = @GradePoint,
                    IsPassGrade = @IsPassGrade, [Description] = @Description,
                    updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Grade band updated'), correlationId = @CorrelationId
                WHERE GradeSchemeDetailId = @GradeSchemeDetailId AND GradeSchemeId = @GradeSchemeId AND isDeleted = 0
                  AND (@RowVer IS NULL OR rowVersion = @RowVer);

                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict on GradeSchemeDetails.', 1;
            END

            SELECT @NewJson = (SELECT GradeSchemeDetailId, GradeSchemeId, Grade, MinPercent, MaxPercent, GradePoint, IsPassGrade FROM CMS.GradeSchemeDetails WHERE GradeSchemeDetailId = @GradeSchemeDetailId FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
            VALUES (@TenantId,
            N'GradeSchemeDetails', CONVERT(NVARCHAR(50), @GradeSchemeDetailId), CASE WHEN @OldJson IS NULL THEN 'Create' ELSE 'Update' END, @OldJson, @NewJson, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, COALESCE(@Logs, N'GradeSchemeDetail saved'));
        END
        ELSE IF @Action = 'DeleteDetail'
        BEGIN
            SELECT @OldJson = (SELECT GradeSchemeDetailId, GradeSchemeId, Grade FROM CMS.GradeSchemeDetails WHERE GradeSchemeDetailId = @GradeSchemeDetailId AND isDeleted = 0 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            IF @OldJson IS NULL THROW 50001, 'GradeSchemeDetail not found.', 1;

            UPDATE CMS.GradeSchemeDetails SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, logs = COALESCE(@Logs, N'Grade band deleted'), correlationId = @CorrelationId
            WHERE GradeSchemeDetailId = @GradeSchemeDetailId AND isDeleted = 0;

            INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
            VALUES (@TenantId,
            N'GradeSchemeDetails', CONVERT(NVARCHAR(50), @GradeSchemeDetailId), 'Delete', @OldJson, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, COALESCE(@Logs, N'GradeSchemeDetail deleted'));
        END
        ELSE
            THROW 50004, 'Unsupported GradeScheme action.', 1;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_MST_CheckSectionCapacity
      Purpose        : Verifies under lock that assigning @AddingCount student(s)
                       into @SectionId does not exceed CMS.Sections.Capacity.
   2. Parameters     :
      - @TenantId         | INT      | INPUT | Owning college TenantId
      - @SectionId        | INT      | INPUT | Target SectionId
      - @AddingCount      | INT      | INPUT | Number of incoming students (>=1)
      - @ExcludeStudentId | INT NULL | INPUT | Existing StudentId excluded on update
   3. Created On     : 2026-12-08 13:00:00 IST
      Created By     : anb
      Last Updated   : 2026-12-08 13:00:00 IST (anb) - Section capacity enforcement
   4. Related Tables Used :
      - CMS.Sections (Read + UPDLOCK)
      - CMS.Students (Read + UPDLOCK)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_MST_CheckSectionCapacity
    @TenantId         INT,
    @SectionId        INT,
    @AddingCount      INT = 1,
    @ExcludeStudentId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;

    DECLARE @Capacity INT;
    DECLARE @SecName NVARCHAR(20);
    SELECT @Capacity = s.Capacity, @SecName = s.Name
    FROM CMS.Sections s WITH (UPDLOCK, HOLDLOCK)
    WHERE s.SectionId = @SectionId AND s.TenantId = @TenantId AND s.isDeleted = 0;

    IF @Capacity IS NULL
        THROW 50001, 'Section not found.', 1;

    DECLARE @EnrolledCount INT = (
        SELECT COUNT(1)
        FROM CMS.Students st WITH (UPDLOCK, HOLDLOCK)
        WHERE st.TenantId = @TenantId
          AND st.SectionId = @SectionId
          AND st.Status = 'Active'
          AND st.isDeleted = 0
          AND (@ExcludeStudentId IS NULL OR st.StudentId <> @ExcludeStudentId)
    );

    IF (@EnrolledCount + @AddingCount) > @Capacity
    BEGIN
        DECLARE @CapMsg NVARCHAR(250) = CONCAT(
            N'SECTION_CAPACITY_EXCEEDED: Section ', @SecName,
            N' capacity reached (', @EnrolledCount, N'/', @Capacity, N' active students enrolled).'
        );
        THROW 50002, @CapMsg, 1;
    END
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_MST_InstitutionProfile_GetUpdate
      Purpose        : Reads or updates the active CMS.InstitutionProfile
                       branding, contact metadata, and Settings JSON (FR-MST-04).
   2. Parameters     :
      - @Action           | VARCHAR(10)           | INPUT | Get or Update
      - @Name             | NVARCHAR(200) NULL    | INPUT | Institution name
      - @Address          | NVARCHAR(500) NULL    | INPUT | Campus address
      - @LogoPath         | NVARCHAR(500) NULL    | INPUT | Stored logo path
      - @Email            | NVARCHAR(200) NULL    | INPUT | Official email
      - @Phone            | NVARCHAR(30) NULL     | INPUT | Official phone
      - @Website          | NVARCHAR(200) NULL    | INPUT | Website URL
      - @PrimaryColorHex  | CHAR(7) NULL          | INPUT | Theme hex color
      - @Settings         | NVARCHAR(MAX) NULL    | INPUT | JSON settings payload
      - @RowVer           | BINARY(8) NULL        | INPUT | Concurrency token
      - @RequestingUserId | INT NULL              | INPUT | Admin UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Admin username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @Logs             | NVARCHAR(MAX) NULL    | INPUT | Optional change note
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:45:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:45:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.InstitutionProfile (Read, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_MST_InstitutionProfile_GetUpdate
    @Action           VARCHAR(10) = 'Get',
    @Name             NVARCHAR(200) = NULL,
    @Address          NVARCHAR(500) = NULL,
    @LogoPath         NVARCHAR(500) = NULL,
    @Email            NVARCHAR(200) = NULL,
    @Phone            NVARCHAR(30) = NULL,
    @Website          NVARCHAR(200) = NULL,
    @PrimaryColorHex  CHAR(7) = NULL,
    @Settings         NVARCHAR(MAX) = NULL,
    @RowVer           BINARY(8) = NULL,
    @RequestingUserId INT = NULL,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @Logs             NVARCHAR(MAX) = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Action = 'Get'
    BEGIN
        SELECT TOP (1)
            InstitutionId, Name, Address, LogoPath, Email, Phone, Website,
            PrimaryColorHex, Settings, updatedBy, updatedAt, rowVersion
        FROM CMS.InstitutionProfile
        WHERE isDeleted = 0 AND active = 1
        ORDER BY InstitutionId ASC;
        RETURN;
    END

    IF @Action <> 'Update'
        THROW 50004, 'Unsupported action for InstitutionProfile.', 1;

    IF @Settings IS NULL OR ISJSON(@Settings) = 0
        THROW 50004, 'Settings must be valid JSON.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @InstId INT;
    DECLARE @OldJson NVARCHAR(MAX);
    DECLARE @NewJson NVARCHAR(MAX);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT TOP (1) @InstId = InstitutionId
        FROM CMS.InstitutionProfile
        WHERE isDeleted = 0 AND active = 1
        ORDER BY InstitutionId ASC;

        IF @InstId IS NULL
            THROW 50001, 'InstitutionProfile record not found.', 1;

        SELECT @OldJson = (
            SELECT InstitutionId, Name, Email, Phone, PrimaryColorHex, Settings
            FROM CMS.InstitutionProfile
            WHERE InstitutionId = @InstId
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        UPDATE CMS.InstitutionProfile
        SET Name            = COALESCE(@Name, Name),
            Address         = COALESCE(@Address, Address),
            LogoPath        = COALESCE(@LogoPath, LogoPath),
            Email           = COALESCE(@Email, Email),
            Phone           = COALESCE(@Phone, Phone),
            Website         = COALESCE(@Website, Website),
            PrimaryColorHex = COALESCE(@PrimaryColorHex, PrimaryColorHex),
            Settings        = @Settings,
            updatedBy       = @ActingUserName,
            updatedAt       = @Now,
            correlationId   = @CorrelationId,
            logs            = COALESCE(@Logs, N'Institution profile updated')
        WHERE InstitutionId = @InstId
          AND isDeleted = 0
          AND (@RowVer IS NULL OR rowVersion = @RowVer);

        IF @@ROWCOUNT = 0
            THROW 50009, 'Concurrency conflict on InstitutionProfile.', 1;

        SELECT @NewJson = (
            SELECT InstitutionId, Name, Email, Phone, PrimaryColorHex, Settings
            FROM CMS.InstitutionProfile
            WHERE InstitutionId = @InstId
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'InstitutionProfile', CONVERT(NVARCHAR(50), @InstId), 'Update',
            @OldJson, @NewJson, @RequestingUserId,
            @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(@Logs, N'Institution profile and settings updated')
        );

        COMMIT TRANSACTION;

        SELECT InstitutionId, Name, Address, LogoPath, Email, Phone, Website, PrimaryColorHex, Settings, updatedBy, updatedAt, rowVersion
        FROM CMS.InstitutionProfile
        WHERE InstitutionId = @InstId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_MST_Catalog_BulkImport
      Purpose        : Validates and atomically imports master rows from JSON
                       (Departments, Programs, Courses, FeeHeads); in strict
                       mode aborts on any validation error and returns row-level
                       error diagnostics (FR-MST-05).
   2. Parameters     :
      - @Entity           | NVARCHAR(50)          | INPUT | Departments/Programs/Courses/FeeHeads
      - @RowsJson         | NVARCHAR(MAX)         | INPUT | JSON array of parsed spreadsheet rows
      - @Strict           | BIT = 1               | INPUT | 1=abort if any row invalid, 0=partial
      - @RequestingUserId | INT                   | INPUT | Admin UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Admin username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:45:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:45:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Departments (Read, Insert, Update)
      - CMS.Programs (Read, Insert, Update)
      - CMS.GradeSchemes (Read)
      - CMS.Courses (Read, Insert, Update)
      - CMS.FeeHeads (Read, Insert, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_MST_Catalog_BulkImport
    @Entity           NVARCHAR(50),
    @RowsJson         NVARCHAR(MAX),
    @Strict           BIT = 1,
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
    IF @Entity NOT IN (N'Departments',N'Programs',N'Courses',N'FeeHeads')
        THROW 50004, 'Unsupported entity for bulk master import.', 1;

    IF @RowsJson IS NULL OR ISJSON(@RowsJson) = 0
        THROW 50004, 'RowsJson must be a valid JSON array.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @TotalRows INT = 0;
    DECLARE @ErrorCount INT = 0;
    DECLARE @InsertedRows INT = 0;
    DECLARE @UpdatedRows INT = 0;
    DECLARE @DefaultGradeSchemeId INT = (SELECT TOP (1) GradeSchemeId FROM CMS.GradeSchemes WHERE isDeleted = 0 ORDER BY IsDefault DESC, GradeSchemeId ASC);

    DECLARE @Errors TABLE (
        RowNumber  INT NOT NULL,
        ColumnName NVARCHAR(50) NOT NULL,
        ErrorCode  VARCHAR(40) NOT NULL,
        [Message]  NVARCHAR(300) NOT NULL
    );

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Entity = N'Departments'
        BEGIN
            DECLARE @Depts TABLE (RowNumber INT, Code NVARCHAR(20), Name NVARCHAR(120));
            INSERT INTO @Depts
            SELECT
                COALESCE(TRY_CAST(JSON_VALUE(value, '$.rowNumber') AS INT), CAST([key] AS INT) + 1),
                LTRIM(RTRIM(JSON_VALUE(value, '$.code'))),
                LTRIM(RTRIM(JSON_VALUE(value, '$.name')))
            FROM OPENJSON(@RowsJson);

            SELECT @TotalRows = COUNT(1) FROM @Depts;

            INSERT INTO @Errors (RowNumber, ColumnName, ErrorCode, [Message])
            SELECT RowNumber, N'Code', 'VALIDATION_ERROR', N'Department Code is required.' FROM @Depts WHERE NULLIF(Code, N'') IS NULL
            UNION ALL
            SELECT RowNumber, N'Name', 'VALIDATION_ERROR', N'Department Name is required.' FROM @Depts WHERE NULLIF(Name, N'') IS NULL;

            SELECT @ErrorCount = COUNT(1) FROM @Errors;

            IF @Strict = 0 OR @ErrorCount = 0
            BEGIN
                UPDATE d
                SET d.Name = s.Name, d.updatedBy = @ActingUserName, d.updatedAt = @Now, d.correlationId = @CorrelationId, d.logs = N'Updated via bulk import'
                FROM CMS.Departments d
                JOIN @Depts s ON s.Code = d.Code
                WHERE d.isDeleted = 0 AND NOT EXISTS (SELECT 1 FROM @Errors e WHERE e.RowNumber = s.RowNumber);
                SET @UpdatedRows = @@ROWCOUNT;

                INSERT INTO CMS.Departments (TenantId, Code, Name, createdBy, createdAt, logs, correlationId) SELECT @TenantId, s.Code, s.Name, @ActingUserName, @Now, N'Inserted via bulk import', @CorrelationId
                FROM @Depts s
                WHERE NOT EXISTS (SELECT 1 FROM @Errors e WHERE e.RowNumber = s.RowNumber)
                  AND NOT EXISTS (SELECT 1 FROM CMS.Departments d WHERE d.Code = s.Code AND d.isDeleted = 0);
                SET @InsertedRows = @@ROWCOUNT;
            END
        END
        ELSE IF @Entity = N'Programs'
        BEGIN
            DECLARE @Progs TABLE (RowNumber INT, DepartmentCode NVARCHAR(20), Code NVARCHAR(20), Name NVARCHAR(150), [Level] CHAR(2), DurationSemesters TINYINT, GradeSchemeCode NVARCHAR(30));
            INSERT INTO @Progs
            SELECT
                COALESCE(TRY_CAST(JSON_VALUE(value, '$.rowNumber') AS INT), CAST([key] AS INT) + 1),
                LTRIM(RTRIM(JSON_VALUE(value, '$.departmentCode'))),
                LTRIM(RTRIM(JSON_VALUE(value, '$.code'))),
                LTRIM(RTRIM(JSON_VALUE(value, '$.name'))),
                UPPER(LTRIM(RTRIM(JSON_VALUE(value, '$.level')))),
                TRY_CAST(JSON_VALUE(value, '$.durationSemesters') AS TINYINT),
                LTRIM(RTRIM(JSON_VALUE(value, '$.gradeSchemeCode')))
            FROM OPENJSON(@RowsJson);

            SELECT @TotalRows = COUNT(1) FROM @Progs;

            INSERT INTO @Errors (RowNumber, ColumnName, ErrorCode, [Message])
            SELECT p.RowNumber, N'DepartmentCode', 'VALIDATION_ERROR', CONCAT(N'Unknown department code ''', COALESCE(p.DepartmentCode, N''), N'''.')
            FROM @Progs p WHERE NOT EXISTS (SELECT 1 FROM CMS.Departments d WHERE d.Code = p.DepartmentCode AND d.isDeleted = 0)
            UNION ALL
            SELECT p.RowNumber, N'Code', 'VALIDATION_ERROR', N'Program Code is required.' FROM @Progs p WHERE NULLIF(p.Code, N'') IS NULL
            UNION ALL
            SELECT p.RowNumber, N'Level', 'VALIDATION_ERROR', N'Level must be UG or PG.' FROM @Progs p WHERE p.[Level] NOT IN ('UG','PG') OR p.[Level] IS NULL
            UNION ALL
            SELECT p.RowNumber, N'DurationSemesters', 'VALIDATION_ERROR', N'DurationSemesters must be between 1 and 12.' FROM @Progs p WHERE p.DurationSemesters IS NULL OR p.DurationSemesters NOT BETWEEN 1 AND 12;

            SELECT @ErrorCount = COUNT(1) FROM @Errors;

            IF @Strict = 0 OR @ErrorCount = 0
            BEGIN
                UPDATE pr
                SET pr.DepartmentId = d.DepartmentId,
                    pr.Name = s.Name,
                    pr.[Level] = s.[Level],
                    pr.DurationSemesters = s.DurationSemesters,
                    pr.GradeSchemeId = COALESCE(gs.GradeSchemeId, @DefaultGradeSchemeId),
                    pr.updatedBy = @ActingUserName, pr.updatedAt = @Now, pr.correlationId = @CorrelationId, pr.logs = N'Updated via bulk import'
                FROM CMS.Programs pr
                JOIN @Progs s ON s.Code = pr.Code
                JOIN CMS.Departments d ON d.Code = s.DepartmentCode AND d.isDeleted = 0
                LEFT JOIN CMS.GradeSchemes gs ON gs.Code = s.GradeSchemeCode AND gs.isDeleted = 0
                WHERE pr.isDeleted = 0 AND NOT EXISTS (SELECT 1 FROM @Errors e WHERE e.RowNumber = s.RowNumber);
                SET @UpdatedRows = @@ROWCOUNT;

                INSERT INTO CMS.Programs (TenantId, DepartmentId, Code, Name, [Level], DurationSemesters, GradeSchemeId, createdBy, createdAt, logs, correlationId) SELECT @TenantId, d.DepartmentId, s.Code, s.Name, s.[Level], s.DurationSemesters, COALESCE(gs.GradeSchemeId, @DefaultGradeSchemeId), @ActingUserName, @Now, N'Inserted via bulk import', @CorrelationId
                FROM @Progs s
                JOIN CMS.Departments d ON d.Code = s.DepartmentCode AND d.isDeleted = 0
                LEFT JOIN CMS.GradeSchemes gs ON gs.Code = s.GradeSchemeCode AND gs.isDeleted = 0
                WHERE NOT EXISTS (SELECT 1 FROM @Errors e WHERE e.RowNumber = s.RowNumber)
                  AND NOT EXISTS (SELECT 1 FROM CMS.Programs pr WHERE pr.Code = s.Code AND pr.isDeleted = 0);
                SET @InsertedRows = @@ROWCOUNT;
            END
        END
        ELSE IF @Entity = N'Courses'
        BEGIN
            DECLARE @Courses TABLE (RowNumber INT, ProgramCode NVARCHAR(20), SemesterNo TINYINT, Code NVARCHAR(20), Name NVARCHAR(150), Credits DECIMAL(4,1), CourseType VARCHAR(15), MaxInt DECIMAL(6,2), MaxExt DECIMAL(6,2));
            INSERT INTO @Courses
            SELECT
                COALESCE(TRY_CAST(JSON_VALUE(value, '$.rowNumber') AS INT), CAST([key] AS INT) + 1),
                LTRIM(RTRIM(JSON_VALUE(value, '$.programCode'))),
                TRY_CAST(JSON_VALUE(value, '$.semesterNo') AS TINYINT),
                LTRIM(RTRIM(JSON_VALUE(value, '$.code'))),
                LTRIM(RTRIM(JSON_VALUE(value, '$.name'))),
                TRY_CAST(JSON_VALUE(value, '$.credits') AS DECIMAL(4,1)),
                LTRIM(RTRIM(JSON_VALUE(value, '$.courseType'))),
                COALESCE(TRY_CAST(JSON_VALUE(value, '$.maxInternalMarks') AS DECIMAL(6,2)), 30.00),
                COALESCE(TRY_CAST(JSON_VALUE(value, '$.maxExternalMarks') AS DECIMAL(6,2)), 70.00)
            FROM OPENJSON(@RowsJson);

            SELECT @TotalRows = COUNT(1) FROM @Courses;

            INSERT INTO @Errors (RowNumber, ColumnName, ErrorCode, [Message])
            SELECT c.RowNumber, N'ProgramCode', 'VALIDATION_ERROR', CONCAT(N'Unknown program code ''', COALESCE(c.ProgramCode, N''), N'''.')
            FROM @Courses c WHERE NOT EXISTS (SELECT 1 FROM CMS.Programs p WHERE p.Code = c.ProgramCode AND p.isDeleted = 0)
            UNION ALL
            SELECT c.RowNumber, N'Code', 'VALIDATION_ERROR', N'Course Code is required.' FROM @Courses c WHERE NULLIF(c.Code, N'') IS NULL
            UNION ALL
            SELECT c.RowNumber, N'CourseType', 'VALIDATION_ERROR', N'Invalid CourseType.' FROM @Courses c WHERE c.CourseType NOT IN ('Theory','Lab','Practical','Project','Elective') OR c.CourseType IS NULL;

            SELECT @ErrorCount = COUNT(1) FROM @Errors;

            IF @Strict = 0 OR @ErrorCount = 0
            BEGIN
                UPDATE cr
                SET cr.ProgramId = p.ProgramId, cr.SemesterNo = s.SemesterNo, cr.Name = s.Name, cr.Credits = s.Credits,
                    cr.CourseType = s.CourseType, cr.MaxInternalMarks = s.MaxInt, cr.MaxExternalMarks = s.MaxExt,
                    cr.updatedBy = @ActingUserName, cr.updatedAt = @Now, cr.correlationId = @CorrelationId, cr.logs = N'Updated via bulk import'
                FROM CMS.Courses cr
                JOIN @Courses s ON s.Code = cr.Code
                JOIN CMS.Programs p ON p.Code = s.ProgramCode AND p.isDeleted = 0
                WHERE cr.isDeleted = 0 AND NOT EXISTS (SELECT 1 FROM @Errors e WHERE e.RowNumber = s.RowNumber);
                SET @UpdatedRows = @@ROWCOUNT;

                INSERT INTO CMS.Courses (TenantId, ProgramId, SemesterNo, Code, Name, Credits, CourseType, MaxInternalMarks, MaxExternalMarks, createdBy, createdAt, logs, correlationId) SELECT @TenantId, p.ProgramId, s.SemesterNo, s.Code, s.Name, s.Credits, s.CourseType, s.MaxInt, s.MaxExt, @ActingUserName, @Now, N'Inserted via bulk import', @CorrelationId
                FROM @Courses s
                JOIN CMS.Programs p ON p.Code = s.ProgramCode AND p.isDeleted = 0
                WHERE NOT EXISTS (SELECT 1 FROM @Errors e WHERE e.RowNumber = s.RowNumber)
                  AND NOT EXISTS (SELECT 1 FROM CMS.Courses cr WHERE cr.Code = s.Code AND cr.isDeleted = 0);
                SET @InsertedRows = @@ROWCOUNT;
            END
        END
        ELSE IF @Entity = N'FeeHeads'
        BEGIN
            DECLARE @FeeHeads TABLE (RowNumber INT, Code NVARCHAR(25), Name NVARCHAR(100), HeadType VARCHAR(20));
            INSERT INTO @FeeHeads
            SELECT
                COALESCE(TRY_CAST(JSON_VALUE(value, '$.rowNumber') AS INT), CAST([key] AS INT) + 1),
                LTRIM(RTRIM(JSON_VALUE(value, '$.code'))),
                LTRIM(RTRIM(JSON_VALUE(value, '$.name'))),
                LTRIM(RTRIM(JSON_VALUE(value, '$.headType')))
            FROM OPENJSON(@RowsJson);

            SELECT @TotalRows = COUNT(1) FROM @FeeHeads;

            INSERT INTO @Errors (RowNumber, ColumnName, ErrorCode, [Message])
            SELECT f.RowNumber, N'Code', 'VALIDATION_ERROR', N'FeeHead Code is required.' FROM @FeeHeads f WHERE NULLIF(f.Code, N'') IS NULL
            UNION ALL
            SELECT f.RowNumber, N'HeadType', 'VALIDATION_ERROR', N'Invalid HeadType.' FROM @FeeHeads f WHERE f.HeadType NOT IN ('Tuition','Exam','Hostel','Transport','Library','Misc') OR f.HeadType IS NULL;

            SELECT @ErrorCount = COUNT(1) FROM @Errors;

            IF @Strict = 0 OR @ErrorCount = 0
            BEGIN
                UPDATE fh
                SET fh.Name = s.Name, fh.HeadType = s.HeadType, fh.updatedBy = @ActingUserName, fh.updatedAt = @Now, fh.correlationId = @CorrelationId, fh.logs = N'Updated via bulk import'
                FROM CMS.FeeHeads fh
                JOIN @FeeHeads s ON s.Code = fh.Code
                WHERE fh.isDeleted = 0 AND NOT EXISTS (SELECT 1 FROM @Errors e WHERE e.RowNumber = s.RowNumber);
                SET @UpdatedRows = @@ROWCOUNT;

                INSERT INTO CMS.FeeHeads (TenantId, Code, Name, HeadType, createdBy, createdAt, logs, correlationId) SELECT @TenantId, s.Code, s.Name, s.HeadType, @ActingUserName, @Now, N'Inserted via bulk import', @CorrelationId
                FROM @FeeHeads s
                WHERE NOT EXISTS (SELECT 1 FROM @Errors e WHERE e.RowNumber = s.RowNumber)
                  AND NOT EXISTS (SELECT 1 FROM CMS.FeeHeads fh WHERE fh.Code = s.Code AND fh.isDeleted = 0);
                SET @InsertedRows = @@ROWCOUNT;
            END
        END

        IF (@InsertedRows + @UpdatedRows) > 0
        BEGIN
            INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
            VALUES (
                @TenantId,
                @Entity, N'BULK_IMPORT', 'Create', NULL,
                CONCAT(N'{"totalRows":', @TotalRows, N',"insertedRows":', @InsertedRows, N',"updatedRows":', @UpdatedRows, N',"errorCount":', @ErrorCount, N'}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
                CONCAT(N'Bulk master import for ', @Entity)
            );
        END

        COMMIT TRANSACTION;

        -- Resultset 1: Import summary
        SELECT
            @TotalRows AS TotalRows,
            (@TotalRows - @ErrorCount) AS ValidRows,
            @InsertedRows AS InsertedRows,
            @UpdatedRows AS UpdatedRows,
            @ErrorCount AS ErrorCount;

        -- Resultset 2: Row-level validation errors
        SELECT RowNumber, ColumnName, ErrorCode, [Message]
        FROM @Errors
        ORDER BY RowNumber;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
