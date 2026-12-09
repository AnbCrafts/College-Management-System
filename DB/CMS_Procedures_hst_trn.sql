/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_hst_trn.sql
   Purpose     : Hostel & Transport Management stored procedures (Hostels,
                 HostelRooms, Bed Occupancy, Room Allocation/Vacate, Monthly
                 Mess Demands, Routes, Stops, Vehicles, and Transport Pass
                 Allocation/Vacate) under the CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_HST_*, CMS.usp_TRN_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 15:01:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 15:01:00 IST (anb) - Initial HST & TRN procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_HST_Room_Allocate
      Purpose        : Checks HostelRooms.BedCapacity using UPDLOCK and ensures
                       no active allocation exists for the student, inserts
                       HostelAllocations, creates a linked HostelMess demand in
                       StudentFeeDemands, and logs AuditLog (FR-HST-01/02).
   2. Parameters     :
      - @StudentId        | INT                   | INPUT  | Target StudentId
      - @RoomId           | INT                   | INPUT  | Target HostelRoomId
      - @FromDate         | DATE                  | INPUT  | Allocation start date
      - @MessCharge       | DECIMAL(10,2) = 0     | INPUT  | Monthly mess charge
      - @AcademicYearId   | INT NULL              | INPUT  | Target AcademicYearId (NULL=active)
      - @RequestingUserId | INT                   | INPUT  | Warden/Admin UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Warden/Admin username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @AllocationId     | INT OUTPUT            | OUTPUT | Created AllocationId
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:01:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:01:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.HostelRooms (Read)
      - CMS.HostelAllocations (Read, Insert)
      - CMS.Students (Read)
      - CMS.FeeHeads (Read)
      - CMS.AcademicYears (Read)
      - CMS.StudentFeeDemands (Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_HST_Room_Allocate
    @StudentId        INT,
    @RoomId           INT,
    @FromDate         DATE,
    @MessCharge       DECIMAL(10,2) = 0.00,
    @AcademicYearId   INT = NULL,
    @RequestingUserId INT,
    @ActingUserName   NVARCHAR(100) = N'anb',
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @AllocationId     INT = NULL OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @BedCapacity TINYINT;
    DECLARE @MonthlyFee DECIMAL(10,2);
    DECLARE @Occupied INT;

    IF @AcademicYearId IS NULL
        SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF NOT EXISTS (SELECT 1 FROM CMS.Students WHERE StudentId = @StudentId AND Status = 'Active' AND isDeleted = 0)
            THROW 50001, 'Active student not found.', 1;

        IF EXISTS (SELECT 1 FROM CMS.HostelAllocations WHERE StudentId = @StudentId AND ToDate IS NULL AND isDeleted = 0)
            THROW 50002, 'ACTIVE_ALLOCATION_EXISTS: Student already has an active hostel allocation.', 1;

        SELECT @BedCapacity = BedCapacity, @MonthlyFee = MonthlyFee
        FROM CMS.HostelRooms WITH (UPDLOCK, HOLDLOCK)
        WHERE RoomId = @RoomId AND isDeleted = 0 AND active = 1;

        IF @BedCapacity IS NULL
            THROW 50001, 'HostelRoom not found.', 1;

        SELECT @Occupied = COUNT(1)
        FROM CMS.HostelAllocations
        WHERE RoomId = @RoomId AND ToDate IS NULL AND isDeleted = 0;

        IF @Occupied >= @BedCapacity
            THROW 50002, 'ROOM_FULL: Hostel room has reached maximum bed capacity.', 1;

        INSERT INTO CMS.HostelAllocations (
            TenantId,
            StudentId, RoomId, FromDate, ToDate, MessCharge,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @StudentId, @RoomId, @FromDate, NULL, COALESCE(@MessCharge, 0),
            @ActingUserName, @Now, N'Hostel room allocated', @CorrelationId
        );
        SET @AllocationId = SCOPE_IDENTITY();

        DECLARE @TotalCharge DECIMAL(12,2) = COALESCE(@MonthlyFee, 0) + COALESCE(@MessCharge, 0);
        DECLARE @FeeHeadId INT = (SELECT TOP (1) FeeHeadId FROM CMS.FeeHeads WHERE Code = N'HOSTEL' AND isDeleted = 0);

        IF @TotalCharge > 0 AND @FeeHeadId IS NOT NULL AND @AcademicYearId IS NOT NULL
        BEGIN
            INSERT INTO CMS.StudentFeeDemands (
                TenantId,
                StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term,
                SourceType, SourceEntityId, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @StudentId, NULL, @FeeHeadId, @AcademicYearId, 1,
                'HostelMess', @AllocationId, @TotalCharge, 0, 0, 0, DATEADD(DAY, 10, @FromDate), 'Pending',
                @ActingUserName, @Now, CONCAT(N'Initial hostel/mess charge for AllocationId ', @AllocationId), @CorrelationId
            );
        END

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'HostelAllocations', CONVERT(NVARCHAR(50), @AllocationId), 'Create', NULL,
            CONCAT(N'{"studentId":', @StudentId, N',"roomId":', @RoomId, N'}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Hostel room allocated'
        );

        COMMIT TRANSACTION;

        SELECT @AllocationId AS AllocationId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_HST_HostelAndRoom_Manage
      Purpose        : Manages Hostels and HostelRooms CRUD and returns live
                       bed occupancy summary by hostel/block/room (FR-HST-01).
   2. Parameters     :
      - @Action           | VARCHAR(20)           | INPUT  | ListHostels/UpsertHostel/DeleteHostel/ListRooms/UpsertRoom/DeleteRoom/OccupancySummary
      - @HostelId         | INT NULL OUTPUT       | IN/OUT | HostelId PK
      - @RoomId           | INT NULL OUTPUT       | IN/OUT | HostelRoomId PK
      - @Name             | NVARCHAR(100) NULL    | INPUT  | Hostel name
      - @Gender           | VARCHAR(10) NULL      | INPUT  | Male / Female / CoEd
      - @WardenEmployeeId | INT NULL              | INPUT  | Warden EmployeeId
      - @Block            | NVARCHAR(20) NULL     | INPUT  | Room block/wing
      - @RoomNo           | NVARCHAR(20) NULL     | INPUT  | Room number
      - @BedCapacity      | TINYINT NULL          | INPUT  | Bed count (> 0)
      - @MonthlyFee       | DECIMAL(10,2) NULL    | INPUT  | Monthly room fee
      - @RowVer           | BINARY(8) NULL        | INPUT  | Optimistic concurrency token
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:01:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:01:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Hostels (Read, Insert, Update)
      - CMS.HostelRooms (Read, Insert, Update)
      - CMS.HostelAllocations (Read)
      - CMS.Employees (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_HST_HostelAndRoom_Manage
    @Action           VARCHAR(20),
    @HostelId         INT = NULL OUTPUT,
    @RoomId           INT = NULL OUTPUT,
    @MessMenuId       INT = NULL OUTPUT,
    @Name             NVARCHAR(100) = NULL,
    @Gender           VARCHAR(10) = NULL,
    @WardenEmployeeId INT = NULL,
    @Block            NVARCHAR(20) = NULL,
    @RoomNo           NVARCHAR(20) = NULL,
    @BedCapacity      TINYINT = NULL,
    @MonthlyFee       DECIMAL(10,2) = 0,
    @MealPlanName     NVARCHAR(60) = NULL,
    @DayOfWeek        VARCHAR(15) = NULL,
    @MealType         VARCHAR(20) = NULL,
    @MenuItems        NVARCHAR(500) = NULL,
    @RowVer           BINARY(8) = NULL,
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
    IF @Action = 'ListHostels'
    BEGIN
        SELECT
            h.HostelId, h.Name, h.Gender, h.WardenEmployeeId,
            CONCAT(e.FirstName, N' ', e.LastName) AS WardenName, h.active, h.rowVersion
        FROM CMS.Hostels h
        LEFT JOIN CMS.Employees e ON e.EmployeeId = h.WardenEmployeeId AND e.isDeleted = 0
        WHERE h.isDeleted = 0
        ORDER BY h.Name;
        RETURN;
    END;

    IF @Action = 'ListRooms'
    BEGIN
        SELECT
            hr.RoomId, hr.HostelId, h.Name AS HostelName, hr.Block, hr.RoomNo,
            hr.BedCapacity, hr.MonthlyFee,
            (SELECT COUNT(1) FROM CMS.HostelAllocations ha WHERE ha.RoomId = hr.RoomId AND ha.ToDate IS NULL AND ha.isDeleted = 0) AS OccupiedBeds,
            hr.active, hr.rowVersion
        FROM CMS.HostelRooms hr
        JOIN CMS.Hostels h ON h.HostelId = hr.HostelId
        WHERE hr.isDeleted = 0 AND (@HostelId IS NULL OR hr.HostelId = @HostelId)
        ORDER BY h.Name, hr.Block, hr.RoomNo;
        RETURN;
    END;

    IF @Action = 'OccupancySummary'
    BEGIN
        SELECT
            h.HostelId, h.Name AS HostelName, h.Gender,
            COUNT(hr.RoomId) AS TotalRooms,
            COALESCE(SUM(CAST(hr.BedCapacity AS INT)), 0) AS TotalBeds,
            COALESCE(SUM(occ.OccupiedBeds), 0) AS OccupiedBeds,
            COALESCE(SUM(CAST(hr.BedCapacity AS INT)), 0) - COALESCE(SUM(occ.OccupiedBeds), 0) AS VacantBeds
        FROM CMS.Hostels h
        LEFT JOIN CMS.HostelRooms hr ON hr.HostelId = h.HostelId AND hr.isDeleted = 0
        OUTER APPLY (
            SELECT COUNT(1) AS OccupiedBeds FROM CMS.HostelAllocations ha
            WHERE ha.RoomId = hr.RoomId AND ha.ToDate IS NULL AND ha.isDeleted = 0
        ) occ
        WHERE h.isDeleted = 0 AND (@HostelId IS NULL OR h.HostelId = @HostelId)
        GROUP BY h.HostelId, h.Name, h.Gender
        ORDER BY h.Name;
        RETURN;
    END;

    IF @Action = 'ListMessMenus'
    BEGIN
        SELECT
            m.MessMenuId, m.HostelId, COALESCE(h.Name, N'All Hostels / Common Mess') AS HostelName,
            m.MealPlanName, m.[DayOfWeek], m.MealType, m.MenuItems, m.MonthlyFee, m.active, m.rowVersion
        FROM CMS.MessMenus m
        LEFT JOIN CMS.Hostels h ON h.HostelId = m.HostelId AND h.isDeleted = 0
        WHERE m.isDeleted = 0 AND (@HostelId IS NULL OR m.HostelId = @HostelId OR m.HostelId IS NULL)
        ORDER BY m.MealPlanName,
            CASE m.[DayOfWeek]
                WHEN 'Daily' THEN 0 WHEN 'Monday' THEN 1 WHEN 'Tuesday' THEN 2 WHEN 'Wednesday' THEN 3
                WHEN 'Thursday' THEN 4 WHEN 'Friday' THEN 5 WHEN 'Saturday' THEN 6 ELSE 7 END,
            CASE m.MealType WHEN 'Breakfast' THEN 1 WHEN 'Lunch' THEN 2 WHEN 'Snacks' THEN 3 ELSE 4 END;
        RETURN;
    END;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'UpsertHostel'
        BEGIN
            SET @Name = NULLIF(LTRIM(RTRIM(@Name)), N'');
            IF @Name IS NULL THROW 50004, 'Hostel name is required.', 1;
            IF EXISTS (SELECT 1 FROM CMS.Hostels WHERE Name = @Name AND isDeleted = 0 AND (@HostelId IS NULL OR HostelId <> @HostelId))
                THROW 50002, 'Duplicate Hostel Name.', 1;

            IF @HostelId IS NULL
            BEGIN
                INSERT INTO CMS.Hostels (TenantId, Name, Gender, WardenEmployeeId, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @Name, COALESCE(@Gender, 'Male'), @WardenEmployeeId, @ActingUserName, @Now, N'Hostel created', @CorrelationId);
                SET @HostelId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.Hostels
                SET Name = @Name, Gender = COALESCE(@Gender, Gender), WardenEmployeeId = @WardenEmployeeId,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Hostel updated'
                WHERE HostelId = @HostelId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or Hostel not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteHostel'
        BEGIN
            IF EXISTS (
                SELECT 1 FROM CMS.HostelAllocations ha
                JOIN CMS.HostelRooms hr ON hr.RoomId = ha.RoomId
                WHERE hr.HostelId = @HostelId AND ha.ToDate IS NULL AND ha.isDeleted = 0
            )
                THROW 50004, 'Cannot delete hostel with active student bed allocations.', 1;

            UPDATE CMS.HostelRooms SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE HostelId = @HostelId AND isDeleted = 0;

            UPDATE CMS.MessMenus SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE HostelId = @HostelId AND isDeleted = 0;

            UPDATE CMS.Hostels SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE HostelId = @HostelId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Hostel not found.', 1;
        END
        ELSE IF @Action = 'UpsertRoom'
        BEGIN
            SET @Block = COALESCE(NULLIF(LTRIM(RTRIM(@Block)), N''), N'A');
            SET @RoomNo = NULLIF(LTRIM(RTRIM(@RoomNo)), N'');
            IF @HostelId IS NULL OR @RoomNo IS NULL OR @BedCapacity IS NULL OR @BedCapacity = 0
                THROW 50004, 'HostelId, RoomNo, and positive BedCapacity are required.', 1;
            IF EXISTS (SELECT 1 FROM CMS.HostelRooms WHERE HostelId = @HostelId AND Block = @Block AND RoomNo = @RoomNo AND isDeleted = 0 AND (@RoomId IS NULL OR RoomId <> @RoomId))
                THROW 50002, 'Duplicate HostelRoom.', 1;

            IF @RoomId IS NULL
            BEGIN
                INSERT INTO CMS.HostelRooms (TenantId, HostelId, Block, RoomNo, BedCapacity, MonthlyFee, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @HostelId, @Block, @RoomNo, @BedCapacity, COALESCE(@MonthlyFee, 0), @ActingUserName, @Now, N'HostelRoom created', @CorrelationId);
                SET @RoomId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.HostelRooms
                SET HostelId = @HostelId, Block = @Block, RoomNo = @RoomNo, BedCapacity = @BedCapacity, MonthlyFee = COALESCE(@MonthlyFee, 0),
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'HostelRoom updated'
                WHERE RoomId = @RoomId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or HostelRoom not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteRoom'
        BEGIN
            IF EXISTS (SELECT 1 FROM CMS.HostelAllocations WHERE RoomId = @RoomId AND ToDate IS NULL AND isDeleted = 0)
                THROW 50004, 'Cannot delete room with active student bed allocations.', 1;

            UPDATE CMS.HostelRooms SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE RoomId = @RoomId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'HostelRoom not found.', 1;
        END
        ELSE IF @Action = 'UpsertMessMenu'
        BEGIN
            SET @MealPlanName = NULLIF(LTRIM(RTRIM(@MealPlanName)), N'');
            SET @DayOfWeek = COALESCE(NULLIF(LTRIM(RTRIM(@DayOfWeek)), ''), 'Daily');
            SET @MealType = NULLIF(LTRIM(RTRIM(@MealType)), '');
            SET @MenuItems = NULLIF(LTRIM(RTRIM(@MenuItems)), N'');
            IF @MealPlanName IS NULL OR @MealType IS NULL OR @MenuItems IS NULL
                THROW 50004, 'MealPlanName, MealType, and MenuItems are required.', 1;
            IF EXISTS (
                SELECT 1 FROM CMS.MessMenus
                WHERE COALESCE(HostelId, 0) = COALESCE(@HostelId, 0)
                  AND MealPlanName = @MealPlanName AND [DayOfWeek] = @DayOfWeek AND MealType = @MealType
                  AND isDeleted = 0 AND (@MessMenuId IS NULL OR MessMenuId <> @MessMenuId)
            )
                THROW 50002, 'Duplicate Mess menu entry for this hostel, plan, day, and meal type.', 1;

            IF @MessMenuId IS NULL
            BEGIN
                INSERT INTO CMS.MessMenus (TenantId, HostelId, MealPlanName, [DayOfWeek], MealType, MenuItems, MonthlyFee, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId, @HostelId, @MealPlanName, @DayOfWeek, @MealType, @MenuItems, COALESCE(@MonthlyFee, 2500), @ActingUserName, @Now, N'Mess menu created', @CorrelationId);
                SET @MessMenuId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.MessMenus
                SET HostelId = @HostelId, MealPlanName = @MealPlanName, [DayOfWeek] = @DayOfWeek, MealType = @MealType,
                    MenuItems = @MenuItems, MonthlyFee = COALESCE(@MonthlyFee, 2500),
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Mess menu updated'
                WHERE MessMenuId = @MessMenuId AND isDeleted = 0 AND (@RowVer IS NULL OR rowVersion = @RowVer);
                IF @@ROWCOUNT = 0 THROW 50009, 'Concurrency conflict or MessMenu not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteMessMenu'
        BEGIN
            UPDATE CMS.MessMenus SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE MessMenuId = @MessMenuId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'MessMenu not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported HostelAndRoom action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Hostels', CONVERT(NVARCHAR(50), COALESCE(@HostelId, @RoomId, @MessMenuId)), CASE WHEN @Action LIKE 'Delete%' THEN 'Delete' ELSE 'Update' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Hostel ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_HST_Allocation_QueryVacateMess
      Purpose        : Lists role-scoped hostel allocations, vacates an active
                       bed allocation, or generates monthly mess/hostel fee
                       demands idempotently for active residents (FR-HST-01/02).
   2. Parameters     :
      - @Action           | VARCHAR(25)           | INPUT | ListAllocations / Vacate / GenerateMessCharges
      - @AllocationId     | INT NULL              | INPUT | Target AllocationId for Vacate
      - @StudentId        | INT NULL              | INPUT | Filter StudentId
      - @HostelId         | INT NULL              | INPUT | Filter HostelId
      - @ActiveOnly       | BIT = 1               | INPUT | 1=active residents only
      - @VacateDate       | DATE NULL             | INPUT | Vacate effective date
      - @BillingMonth     | DATE NULL             | INPUT | Any date in target billing month
      - @DueDate          | DATE NULL             | INPUT | Due date for generated mess demands
      - @AcademicYearId   | INT NULL              | INPUT | Target AcademicYearId
      - @RequestingUserId | INT                   | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:01:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:01:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.HostelAllocations (Read, Update)
      - CMS.HostelRooms (Read)
      - CMS.Hostels (Read)
      - CMS.Students (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Users (Read)
      - CMS.FeeHeads (Read)
      - CMS.AcademicYears (Read)
      - CMS.StudentFeeDemands (Read, Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_HST_Allocation_QueryVacateMess
    @Action           VARCHAR(25),
    @AllocationId     INT = NULL,
    @StudentId        INT = NULL,
    @HostelId         INT = NULL,
    @ActiveOnly       BIT = 1,
    @VacateDate       DATE = NULL,
    @BillingMonth     DATE = NULL,
    @DueDate          DATE = NULL,
    @AcademicYearId   INT = NULL,
    @RequestingUserId INT = 1,
    @RequestingRole   VARCHAR(10) = 'WRD',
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

    IF @Action = 'ListAllocations'
    BEGIN
        SELECT
            ha.AllocationId, ha.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            h.HostelId, h.Name AS HostelName, hr.RoomId, hr.Block, hr.RoomNo, hr.MonthlyFee,
            ha.MessCharge, ha.FromDate, ha.ToDate
        FROM CMS.HostelAllocations ha
        JOIN CMS.Students s ON s.StudentId = ha.StudentId
        JOIN CMS.HostelRooms hr ON hr.RoomId = ha.RoomId
        JOIN CMS.Hostels h ON h.HostelId = hr.HostelId
        WHERE ha.isDeleted = 0
          AND (@StudentId IS NULL OR ha.StudentId = @StudentId)
          AND (@HostelId IS NULL OR h.HostelId = @HostelId)
          AND (@ActiveOnly = 0 OR ha.ToDate IS NULL)
          AND (
              @RequestingRole IN ('WRD','SA','ACC','MG')
              OR (@RequestingRole = 'STU' AND ha.StudentId = @LinkedEntityId)
              OR (@RequestingRole = 'PAR' AND EXISTS (
                  SELECT 1 FROM CMS.StudentGuardians sg
                  JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
                  WHERE sg.StudentId = ha.StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
              ))
          )
        ORDER BY ha.FromDate DESC, ha.AllocationId DESC;
        RETURN;
    END;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Vacate'
        BEGIN
            IF @VacateDate IS NULL SET @VacateDate = CAST(@Now AS DATE);

            UPDATE CMS.HostelAllocations
            SET ToDate = @VacateDate, updatedBy = @ActingUserName, updatedAt = @Now,
                correlationId = @CorrelationId, logs = N'Hostel bed vacated'
            WHERE AllocationId = @AllocationId AND ToDate IS NULL AND isDeleted = 0;

            IF @@ROWCOUNT = 0 THROW 50001, 'Active hostel allocation not found.', 1;

            INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
            VALUES (@TenantId,
            N'HostelAllocations', CONVERT(NVARCHAR(50), @AllocationId), 'Update', NULL,
                    CONCAT(N'{"vacatedOn":"', CONVERT(VARCHAR(10), @VacateDate, 23), N'"}'),
                    @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Hostel vacated');
        END
        ELSE IF @Action = 'GenerateMessCharges'
        BEGIN
            IF @BillingMonth IS NULL SET @BillingMonth = CAST(@Now AS DATE);
            IF @DueDate IS NULL SET @DueDate = DATEADD(DAY, 10, @BillingMonth);
            IF @AcademicYearId IS NULL
                SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0;

            DECLARE @FeeHeadId INT = (SELECT TOP (1) FeeHeadId FROM CMS.FeeHeads WHERE Code = N'HOSTEL' AND isDeleted = 0);
            IF @FeeHeadId IS NULL THROW 50001, 'FeeHead HOSTEL not found.', 1;

            DECLARE @YmSuffix BIGINT = (YEAR(@BillingMonth) * 100) + MONTH(@BillingMonth);
            DECLARE @TermMonth TINYINT = CAST(MONTH(@BillingMonth) AS TINYINT);

            INSERT INTO CMS.StudentFeeDemands (
                TenantId,
                StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term,
                SourceType, SourceEntityId, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status,
                createdBy, createdAt, logs, correlationId
            )
        SELECT
                @TenantId,
                ha.StudentId,
                NULL,
                @FeeHeadId,
                @AcademicYearId,
                @TermMonth,
                'HostelMess',
                (CAST(ha.AllocationId AS BIGINT) * 1000000) + @YmSuffix,
                (hr.MonthlyFee + ha.MessCharge),
                0, 0, 0,
                @DueDate,
                'Pending',
                @ActingUserName,
                @Now,
                CONCAT(N'Monthly hostel/mess demand ', @YmSuffix),
                @CorrelationId
            FROM CMS.HostelAllocations ha
            JOIN CMS.HostelRooms hr ON hr.RoomId = ha.RoomId
            WHERE ha.ToDate IS NULL
              AND ha.isDeleted = 0
              AND (hr.MonthlyFee + ha.MessCharge) > 0
              AND (@HostelId IS NULL OR hr.HostelId = @HostelId)
              AND NOT EXISTS (
                  SELECT 1 FROM CMS.StudentFeeDemands d
                  WHERE d.SourceType = 'HostelMess'
                    AND d.SourceEntityId = (CAST(ha.AllocationId AS BIGINT) * 1000000) + @YmSuffix
                    AND d.isDeleted = 0
              );

            DECLARE @Created INT = @@ROWCOUNT;
            INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
            VALUES (@TenantId,
            N'StudentFeeDemands', CONCAT(N'MESS-', @YmSuffix), 'Create', NULL,
                    CONCAT(N'{"demandsCreated":', @Created, N'}'),
                    @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Monthly mess charges generated');

            SELECT @Created AS DemandsCreated;
        END
        ELSE
            THROW 50004, 'Unsupported HostelAllocation action.', 1;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_TRN_Route_Allocate
      Purpose        : Checks route vehicle seating capacity (UPDLOCK) and
                       ensures no active transport pass exists for the student,
                       inserts TransportAllocations, creates stop-fare
                       StudentFeeDemands (SourceType='Transport'), and logs AuditLog.
   2. Parameters     :
      - @StudentId             | INT                   | INPUT  | Target StudentId
      - @RouteId               | INT                   | INPUT  | Target RouteId
      - @StopId                | INT                   | INPUT  | Target StopId on Route
      - @FromDate              | DATE                  | INPUT  | Pass start date
      - @AcademicYearId        | INT NULL              | INPUT  | Target AcademicYearId
      - @RequestingUserId      | INT                   | INPUT  | Warden/Admin UserId
      - @ActingUserName        | NVARCHAR(100)         | INPUT  | Warden/Admin username
      - @CorrelationId         | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TransportAllocationId | INT OUTPUT            | OUTPUT | Created TransportAllocationId
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:01:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:01:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Routes (Read)
      - CMS.Stops (Read)
      - CMS.Vehicles (Read)
      - CMS.TransportAllocations (Read, Insert)
      - CMS.Students (Read)
      - CMS.FeeHeads (Read)
      - CMS.AcademicYears (Read)
      - CMS.StudentFeeDemands (Insert)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_TRN_Route_Allocate
    @StudentId             INT,
    @RouteId               INT,
    @StopId                INT,
    @FromDate              DATE,
    @AcademicYearId        INT = NULL,
    @RequestingUserId      INT,
    @ActingUserName        NVARCHAR(100) = N'anb',
    @CorrelationId         UNIQUEIDENTIFIER = NULL,
    @TransportAllocationId INT = NULL OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @StopFare DECIMAL(10,2);
    DECLARE @RouteCapacity INT;
    DECLARE @ActiveCount INT;

    IF @AcademicYearId IS NULL
        SELECT TOP (1) @AcademicYearId = AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF NOT EXISTS (SELECT 1 FROM CMS.Students WHERE StudentId = @StudentId AND Status = 'Active' AND isDeleted = 0)
            THROW 50001, 'Active student not found.', 1;

        IF EXISTS (SELECT 1 FROM CMS.TransportAllocations WHERE StudentId = @StudentId AND ToDate IS NULL AND isDeleted = 0)
            THROW 50002, 'ACTIVE_ALLOCATION_EXISTS: Student already has an active transport allocation.', 1;

        SELECT @StopFare = st.Fare
        FROM CMS.Stops st
        WHERE st.StopId = @StopId AND st.RouteId = @RouteId AND st.isDeleted = 0;

        IF @StopFare IS NULL
            THROW 50001, 'Stop not found for the selected route.', 1;

        SELECT @RouteCapacity = COALESCE(SUM(CAST(v.Capacity AS INT)), 0)
        FROM CMS.Vehicles v WITH (UPDLOCK, HOLDLOCK)
        WHERE v.RouteId = @RouteId AND v.isDeleted = 0 AND v.active = 1;

        SELECT @ActiveCount = COUNT(1)
        FROM CMS.TransportAllocations
        WHERE RouteId = @RouteId AND ToDate IS NULL AND isDeleted = 0;

        IF @RouteCapacity > 0 AND @ActiveCount >= @RouteCapacity
            THROW 50002, 'ROUTE_FULL: Assigned vehicles on this route have reached seating capacity.', 1;

        INSERT INTO CMS.TransportAllocations (
            TenantId,
            StudentId, RouteId, StopId, FromDate, ToDate,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @StudentId, @RouteId, @StopId, @FromDate, NULL,
            @ActingUserName, @Now, N'Transport pass allocated', @CorrelationId
        );
        SET @TransportAllocationId = SCOPE_IDENTITY();

        DECLARE @FeeHeadId INT = (SELECT TOP (1) FeeHeadId FROM CMS.FeeHeads WHERE Code = N'TRANSPORT' AND isDeleted = 0);
        IF @StopFare > 0 AND @FeeHeadId IS NOT NULL AND @AcademicYearId IS NOT NULL
        BEGIN
            INSERT INTO CMS.StudentFeeDemands (
                TenantId,
                StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term,
                SourceType, SourceEntityId, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @StudentId, NULL, @FeeHeadId, @AcademicYearId, 1,
                'Transport', @TransportAllocationId, @StopFare, 0, 0, 0, DATEADD(DAY, 10, @FromDate), 'Pending',
                @ActingUserName, @Now, CONCAT(N'Transport stop fare for TransportAllocationId ', @TransportAllocationId), @CorrelationId
            );
        END

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'TransportAllocations', CONVERT(NVARCHAR(50), @TransportAllocationId), 'Create', NULL,
                CONCAT(N'{"studentId":', @StudentId, N',"routeId":', @RouteId, N',"stopId":', @StopId, N'}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Transport route allocated');

        COMMIT TRANSACTION;

        SELECT @TransportAllocationId AS TransportAllocationId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_TRN_Network_Manage
      Purpose        : Manages CRUD for transport Routes, Stops, and Vehicles
                       + AuditLog (FR-TRN-01).
   2. Parameters     :
      - @Action           | VARCHAR(20)           | INPUT  | ListRoutes/UpsertRoute/DeleteRoute/ListStops/UpsertStop/DeleteStop/ListVehicles/UpsertVehicle/DeleteVehicle
      - @RouteId          | INT NULL OUTPUT       | IN/OUT | RouteId PK
      - @StopId           | INT NULL OUTPUT       | IN/OUT | StopId PK
      - @VehicleId        | INT NULL OUTPUT       | IN/OUT | VehicleId PK
      - @Name             | NVARCHAR(100) NULL    | INPUT  | Route or Stop name
      - @Fare             | DECIMAL(10,2) NULL    | INPUT  | Route or Stop fare
      - @Sequence         | SMALLINT NULL         | INPUT  | Stop sequence order
      - @RegNo            | NVARCHAR(30) NULL     | INPUT  | Vehicle registration number
      - @Capacity         | SMALLINT NULL         | INPUT  | Vehicle seating capacity
      - @DriverName       | NVARCHAR(100) NULL    | INPUT  | Driver full name
      - @DriverMobile     | NVARCHAR(20) NULL     | INPUT  | Driver mobile number
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:01:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:01:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Routes (Read, Insert, Update)
      - CMS.Stops (Read, Insert, Update)
      - CMS.Vehicles (Read, Insert, Update)
      - CMS.TransportAllocations (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_TRN_Network_Manage
    @Action           VARCHAR(20),
    @RouteId          INT = NULL OUTPUT,
    @StopId           INT = NULL OUTPUT,
    @VehicleId        INT = NULL OUTPUT,
    @Name             NVARCHAR(100) = NULL,
    @Fare             DECIMAL(10,2) = 0,
    @Sequence         SMALLINT = NULL,
    @RegNo            NVARCHAR(30) = NULL,
    @Capacity         SMALLINT = NULL,
    @DriverName       NVARCHAR(100) = NULL,
    @DriverMobile     NVARCHAR(20) = NULL,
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
    IF @Action = 'ListRoutes'
    BEGIN
        SELECT
            r.RouteId, r.Name, r.Fare, r.active, r.rowVersion,
            (SELECT COUNT(1) FROM CMS.Stops st WHERE st.RouteId = r.RouteId AND st.isDeleted = 0) AS StopCount,
            (SELECT COALESCE(SUM(CAST(v.Capacity AS INT)), 0) FROM CMS.Vehicles v WHERE v.RouteId = r.RouteId AND v.isDeleted = 0 AND v.active = 1) AS TotalCapacity,
            (SELECT COUNT(1) FROM CMS.TransportAllocations ta WHERE ta.RouteId = r.RouteId AND ta.ToDate IS NULL AND ta.isDeleted = 0) AS ActiveRiders
        FROM CMS.Routes r WHERE r.isDeleted = 0 ORDER BY r.Name;
        RETURN;
    END;

    IF @Action = 'ListStops'
    BEGIN
        SELECT StopId, RouteId, Name, [Sequence], Fare, active, rowVersion
        FROM CMS.Stops WHERE isDeleted = 0 AND (@RouteId IS NULL OR RouteId = @RouteId)
        ORDER BY RouteId, [Sequence];
        RETURN;
    END;

    IF @Action = 'ListVehicles'
    BEGIN
        SELECT v.VehicleId, v.RegNo, v.Capacity, v.DriverName, v.DriverMobile, v.RouteId, r.Name AS RouteName, v.active, v.rowVersion
        FROM CMS.Vehicles v
        LEFT JOIN CMS.Routes r ON r.RouteId = v.RouteId
        WHERE v.isDeleted = 0 ORDER BY v.RegNo;
        RETURN;
    END;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'UpsertRoute'
        BEGIN
            SET @Name = NULLIF(LTRIM(RTRIM(@Name)), N'');
            IF @Name IS NULL THROW 50004, 'Route Name is required.', 1;
            IF EXISTS (SELECT 1 FROM CMS.Routes WHERE Name = @Name AND isDeleted = 0 AND (@RouteId IS NULL OR RouteId <> @RouteId))
                THROW 50002, 'Duplicate Route Name.', 1;

            IF @RouteId IS NULL
            BEGIN
                INSERT INTO CMS.Routes (TenantId, Name, Fare, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @Name, COALESCE(@Fare, 0), @ActingUserName, @Now, N'Route created', @CorrelationId);
                SET @RouteId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.Routes SET Name = @Name, Fare = COALESCE(@Fare, 0), updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
                WHERE RouteId = @RouteId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'Route not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteRoute'
        BEGIN
            IF EXISTS (SELECT 1 FROM CMS.TransportAllocations WHERE RouteId = @RouteId AND ToDate IS NULL AND isDeleted = 0)
                THROW 50004, 'Cannot delete route with active student transport passes.', 1;

            UPDATE CMS.Stops SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE RouteId = @RouteId AND isDeleted = 0;

            UPDATE CMS.Vehicles SET RouteId = NULL, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE RouteId = @RouteId AND isDeleted = 0;

            UPDATE CMS.Routes SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE RouteId = @RouteId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Route not found.', 1;
        END
        ELSE IF @Action = 'UpsertStop'
        BEGIN
            SET @Name = NULLIF(LTRIM(RTRIM(@Name)), N'');
            IF @RouteId IS NULL OR @Name IS NULL THROW 50004, 'RouteId and Stop Name are required.', 1;
            IF EXISTS (SELECT 1 FROM CMS.Stops WHERE RouteId = @RouteId AND Name = @Name AND isDeleted = 0 AND (@StopId IS NULL OR StopId <> @StopId))
                THROW 50002, 'Duplicate Stop Name on this Route.', 1;

            IF @StopId IS NULL
            BEGIN
                INSERT INTO CMS.Stops (TenantId, RouteId, Name, [Sequence], Fare, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @RouteId, @Name, @Sequence, @Fare, @ActingUserName, @Now, N'Stop created', @CorrelationId);
                SET @StopId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.Stops SET RouteId = @RouteId, Name = @Name, [Sequence] = @Sequence, Fare = @Fare, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
                WHERE StopId = @StopId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'Stop not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteStop'
        BEGIN
            IF EXISTS (SELECT 1 FROM CMS.TransportAllocations WHERE StopId = @StopId AND ToDate IS NULL AND isDeleted = 0)
                THROW 50004, 'Cannot delete stop with active student transport passes.', 1;

            UPDATE CMS.Stops SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE StopId = @StopId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Stop not found.', 1;
        END
        ELSE IF @Action = 'UpsertVehicle'
        BEGIN
            SET @RegNo = UPPER(NULLIF(LTRIM(RTRIM(@RegNo)), N''));
            IF @RegNo IS NULL OR @Capacity IS NULL OR @Capacity <= 0
                THROW 50004, 'Vehicle RegNo and positive Capacity are required.', 1;
            IF EXISTS (SELECT 1 FROM CMS.Vehicles WHERE RegNo = @RegNo AND isDeleted = 0 AND (@VehicleId IS NULL OR VehicleId <> @VehicleId))
                THROW 50002, 'Duplicate Vehicle RegNo.', 1;

            IF @VehicleId IS NULL
            BEGIN
                INSERT INTO CMS.Vehicles (TenantId, RegNo, Capacity, DriverName, DriverMobile, RouteId, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @RegNo, @Capacity, @DriverName, @DriverMobile, @RouteId, @ActingUserName, @Now, N'Vehicle added', @CorrelationId);
                SET @VehicleId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.Vehicles SET RegNo = @RegNo, Capacity = @Capacity, DriverName = @DriverName, DriverMobile = @DriverMobile, RouteId = @RouteId,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
                WHERE VehicleId = @VehicleId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'Vehicle not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteVehicle'
        BEGIN
            UPDATE CMS.Vehicles SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE VehicleId = @VehicleId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Vehicle not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported Transport Network action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Routes', CONVERT(NVARCHAR(50), COALESCE(@RouteId, @StopId, @VehicleId)), CASE WHEN @Action LIKE 'Delete%' THEN 'Delete' ELSE 'Update' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Transport ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_TRN_Allocation_QueryAndVacate
      Purpose        : Lists role-scoped transport pass allocations or vacates
                       an active pass + AuditLog (FR-TRN-01).
   2. Parameters     :
      - @Action                | VARCHAR(20)           | INPUT | ListAllocations or Vacate
      - @TransportAllocationId | INT NULL              | INPUT | Target TransportAllocationId
      - @RouteId               | INT NULL              | INPUT | Optional RouteId filter
      - @StudentId             | INT NULL              | INPUT | Optional StudentId filter
      - @ActiveOnly            | BIT = 1               | INPUT | 1=active passes only
      - @VacateDate            | DATE NULL             | INPUT | Vacate effective date
      - @RequestingUserId      | INT                   | INPUT | Caller UserId
      - @RequestingRole        | VARCHAR(10)           | INPUT | Caller RoleCode
      - @ActingUserName        | NVARCHAR(100)         | INPUT | Caller username
      - @CorrelationId         | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:01:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:01:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.TransportAllocations (Read, Update)
      - CMS.Routes (Read)
      - CMS.Stops (Read)
      - CMS.Students (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_TRN_Allocation_QueryAndVacate
    @Action                VARCHAR(20),
    @TransportAllocationId INT = NULL,
    @RouteId               INT = NULL,
    @StudentId             INT = NULL,
    @ActiveOnly            BIT = 1,
    @VacateDate            DATE = NULL,
    @RequestingUserId      INT = 1,
    @RequestingRole        VARCHAR(10) = 'WRD',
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
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @LinkedEntityId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);

    IF @Action = 'ListAllocations'
    BEGIN
        SELECT
            ta.TransportAllocationId, ta.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            ta.RouteId, r.Name AS RouteName, ta.StopId, st.Name AS StopName, st.Fare,
            ta.FromDate, ta.ToDate
        FROM CMS.TransportAllocations ta
        JOIN CMS.Students s ON s.StudentId = ta.StudentId
        JOIN CMS.Routes r ON r.RouteId = ta.RouteId
        JOIN CMS.Stops st ON st.StopId = ta.StopId
        WHERE ta.isDeleted = 0
          AND (@RouteId IS NULL OR ta.RouteId = @RouteId)
          AND (@StudentId IS NULL OR ta.StudentId = @StudentId)
          AND (@ActiveOnly = 0 OR ta.ToDate IS NULL)
          AND (
              @RequestingRole IN ('WRD','SA','ACC','MG')
              OR (@RequestingRole = 'STU' AND ta.StudentId = @LinkedEntityId)
              OR (@RequestingRole = 'PAR' AND EXISTS (
                  SELECT 1 FROM CMS.StudentGuardians sg
                  JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId
                  WHERE sg.StudentId = ta.StudentId AND g.UserId = @RequestingUserId AND sg.isDeleted = 0 AND g.isDeleted = 0
              ))
          )
        ORDER BY ta.FromDate DESC, ta.TransportAllocationId DESC;
        RETURN;
    END;

    IF @Action <> 'Vacate'
        THROW 50004, 'Unsupported TransportAllocation action.', 1;

    IF @VacateDate IS NULL SET @VacateDate = CAST(@Now AS DATE);

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE CMS.TransportAllocations
        SET ToDate = @VacateDate, updatedBy = @ActingUserName, updatedAt = @Now,
            correlationId = @CorrelationId, logs = N'Transport pass vacated'
        WHERE TransportAllocationId = @TransportAllocationId AND ToDate IS NULL AND isDeleted = 0;

        IF @@ROWCOUNT = 0 THROW 50001, 'Active transport allocation not found.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'TransportAllocations', CONVERT(NVARCHAR(50), @TransportAllocationId), 'Update', NULL,
                CONCAT(N'{"vacatedOn":"', CONVERT(VARCHAR(10), @VacateDate, 23), N'"}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, N'Transport pass vacated');

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
