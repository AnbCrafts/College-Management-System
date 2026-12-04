/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_com_por.sql
   Purpose     : Communication & Student/Parent Portal stored procedures
                 (Notification outbox dequeue & delivery tracking, Audience-
                 targeted Notices, MessageTemplates, Events, Grievances &
                 Comments FR-COM-04, and Consolidated Portal Dashboard/Wards/
                 Downloads FR-POR-01..03) under the CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_COM_*, CMS.usp_POR_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 15:03:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 15:03:00 IST (anb) - Initial COM & POR procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_COM_Notifications_DequeueBatch
      Purpose        : Atomically claims up to @BatchSize queued outbox
                       Notifications using UPDLOCK, READPAST for background
                       Email/SMS delivery workers and resolves recipient
                       email/mobile addresses (FR-COM-02).
   2. Parameters     :
      - @BatchSize | INT = 50      | INPUT | Maximum notifications to claim
      - @WorkerId  | NVARCHAR(50)  | INPUT | Worker instance identifier
   3. Created On     : 2026-12-02 15:03:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:03:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Notifications (Read, Update)
      - CMS.Users (Read)
      - CMS.Students (Read)
      - CMS.Employees (Read)
      - CMS.Guardians (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_COM_Notifications_DequeueBatch
    @BatchSize INT = 50,
    @WorkerId  NVARCHAR(50) = N'OutboxWorker-1'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @BatchSize < 1 OR @BatchSize > 500 SET @BatchSize = 50;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @Claimed TABLE (NotificationId BIGINT NOT NULL PRIMARY KEY);

    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = NULL;

    BEGIN TRY
        BEGIN TRANSACTION;

        ;WITH NextBatch AS (
            SELECT TOP (@BatchSize) n.NotificationId
            FROM CMS.Notifications n WITH (UPDLOCK, READPAST)
            JOIN CMS.Tenants t ON t.TenantId = n.TenantId AND t.[Status] = 'Active' AND t.isDeleted = 0
            WHERE n.Status = 'Queued'
              AND n.Channel IN ('Email','Sms')
              AND n.Attempts < n.MaxAttempts
              AND (n.NextRetryOn IS NULL OR n.NextRetryOn <= @Now)
              AND n.isDeleted = 0
            ORDER BY n.createdAt ASC, n.NotificationId ASC
        )
        UPDATE n
        SET n.Status    = 'Processing',
            n.Attempts  = n.Attempts + 1,
            n.updatedBy = @WorkerId,
            n.updatedAt = @Now,
            n.logs      = CONCAT(N'Claimed by ', @WorkerId)
        OUTPUT inserted.NotificationId INTO @Claimed(NotificationId)
        FROM CMS.Notifications n
        JOIN NextBatch nb ON nb.NotificationId = n.NotificationId;

        SELECT
            n.NotificationId, n.TenantId, n.UserId, n.Channel, n.Title, n.[Message],
            n.Attempts, n.MaxAttempts, n.DedupeKey,
            u.Email AS RecipientEmail,
            CASE
                WHEN u.LinkedEntityType = 'Student'  THEN s.Mobile
                WHEN u.LinkedEntityType = 'Employee' THEN e.Mobile
                WHEN u.LinkedEntityType = 'Guardian' THEN g.Mobile
                ELSE NULL
            END AS RecipientMobile
        FROM CMS.Notifications n
        JOIN @Claimed c ON c.NotificationId = n.NotificationId
        JOIN CMS.Users u ON u.UserId = n.UserId
        LEFT JOIN CMS.Students s  ON u.LinkedEntityType = 'Student'  AND s.StudentId  = u.LinkedEntityId
        LEFT JOIN CMS.Employees e ON u.LinkedEntityType = 'Employee' AND e.EmployeeId = u.LinkedEntityId
        LEFT JOIN CMS.Guardians g ON u.LinkedEntityType = 'Guardian' AND g.GuardianId = u.LinkedEntityId
        ORDER BY n.NotificationId ASC;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_COM_Notice_Manage
      Purpose        : Returns audience-filtered notices for the caller, gets
                       notice detail + targets, publishes/updates notices with
                       outbox notification fan-out, or soft-deletes notices
                       + AuditLog (FR-COM-01).
   2. Parameters     :
      - @Action           | VARCHAR(20)           | INPUT  | List / GetById / Upsert / Delete
      - @NoticeId         | INT NULL OUTPUT       | IN/OUT | NoticeId PK
      - @Title            | NVARCHAR(200) NULL    | INPUT  | Notice headline
      - @Body             | NVARCHAR(MAX) NULL    | INPUT  | Sanitized HTML/text body
      - @PublishOn        | DATETIME2(0) NULL     | INPUT  | Publish timestamp UTC
      - @ExpiresOn        | DATETIME2(0) NULL     | INPUT  | Optional expiry timestamp
      - @AttachmentPath   | NVARCHAR(500) NULL    | INPUT  | Optional attachment path
      - @Status           | VARCHAR(15) NULL      | INPUT  | Draft / Published / Archived
      - @TargetsJson      | NVARCHAR(MAX) NULL    | INPUT  | JSON [{targetType, targetId}]
      - @ChannelsJson     | NVARCHAR(MAX) NULL    | INPUT  | JSON ["InApp","Email"]
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT  | Caller RoleCode
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:03:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:03:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Notices (Read, Insert, Update)
      - CMS.NoticeTargets (Read, Insert, Update)
      - CMS.Notifications (Read, Insert)
      - CMS.Users (Read)
      - CMS.UserRoles (Read)
      - CMS.Roles (Read)
      - CMS.Students (Read)
      - CMS.Employees (Read)
      - CMS.Programs (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_COM_Notice_Manage
    @Action           VARCHAR(20),
    @NoticeId         INT = NULL OUTPUT,
    @Title            NVARCHAR(200) = NULL,
    @Body             NVARCHAR(MAX) = NULL,
    @PublishOn        DATETIME2(0) = NULL,
    @ExpiresOn        DATETIME2(0) = NULL,
    @AttachmentPath   NVARCHAR(500) = NULL,
    @Status           VARCHAR(15) = 'Published',
    @TargetsJson      NVARCHAR(MAX) = NULL,
    @ChannelsJson     NVARCHAR(MAX) = N'["InApp"]',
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
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    IF @Action = 'List'
    BEGIN
        DECLARE @UserRoleId INT = (SELECT TOP (1) RoleId FROM CMS.Roles WHERE RoleCode = @RequestingRole AND isDeleted = 0);
        DECLARE @LinkedType VARCHAR(20);
        DECLARE @LinkedId INT;
        SELECT @LinkedType = LinkedEntityType, @LinkedId = LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0;

        DECLARE @UserDeptId INT = NULL;
        DECLARE @UserProgId INT = NULL;
        DECLARE @UserBatchId INT = NULL;

        IF @LinkedType = 'Student'
            SELECT @UserProgId = s.ProgramId, @UserBatchId = s.BatchId, @UserDeptId = p.DepartmentId
            FROM CMS.Students s JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
            WHERE s.StudentId = @LinkedId AND s.isDeleted = 0;
        ELSE IF @LinkedType = 'Employee'
            SELECT @UserDeptId = DepartmentId FROM CMS.Employees WHERE EmployeeId = @LinkedId AND isDeleted = 0;

        SELECT DISTINCT
            n.NoticeId, n.Title, n.Body, n.PublishOn, n.ExpiresOn, n.AttachmentPath, n.Status, n.createdBy, n.createdAt
        FROM CMS.Notices n
        LEFT JOIN CMS.NoticeTargets nt ON nt.NoticeId = n.NoticeId AND nt.isDeleted = 0
        WHERE n.isDeleted = 0
          AND (
              @RequestingRole IN ('SA','RG','MG')
              OR (
                  n.Status = 'Published'
                  AND n.PublishOn <= @Now
                  AND (n.ExpiresOn IS NULL OR n.ExpiresOn >= @Now)
                  AND (
                      nt.TargetType = 'All'
                      OR (nt.TargetType = 'Role'       AND nt.TargetId = @UserRoleId)
                      OR (nt.TargetType = 'Department' AND nt.TargetId = @UserDeptId)
                      OR (nt.TargetType = 'Program'    AND nt.TargetId = @UserProgId)
                      OR (nt.TargetType = 'Batch'      AND nt.TargetId = @UserBatchId)
                  )
              )
          )
        ORDER BY n.PublishOn DESC, n.NoticeId DESC;
        RETURN;
    END;

    IF @Action = 'GetById'
    BEGIN
        SELECT * FROM CMS.Notices WHERE NoticeId = @NoticeId AND isDeleted = 0;
        SELECT NoticeTargetId, NoticeId, TargetType, TargetId FROM CMS.NoticeTargets WHERE NoticeId = @NoticeId AND isDeleted = 0;
        RETURN;
    END;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Upsert'
        BEGIN
            IF @PublishOn IS NULL SET @PublishOn = @Now;

            IF @NoticeId IS NULL
            BEGIN
                INSERT INTO CMS.Notices (TenantId, Title, Body, PublishOn, ExpiresOn, AttachmentPath, Status, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @Title, @Body, @PublishOn, @ExpiresOn, @AttachmentPath, @Status, @ActingUserName, @Now, N'Notice created', @CorrelationId);
                SET @NoticeId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.Notices
                SET Title = @Title, Body = @Body, PublishOn = @PublishOn, ExpiresOn = @ExpiresOn,
                    AttachmentPath = COALESCE(@AttachmentPath, AttachmentPath), Status = @Status,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Notice updated'
                WHERE NoticeId = @NoticeId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'Notice not found.', 1;
            END

            IF @TargetsJson IS NOT NULL AND ISJSON(@TargetsJson) = 1
            BEGIN
                UPDATE CMS.NoticeTargets SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
                WHERE NoticeId = @NoticeId AND isDeleted = 0;

                INSERT INTO CMS.NoticeTargets (TenantId, NoticeId, TargetType, TargetId, createdBy, createdAt, logs, correlationId) SELECT @TenantId, @NoticeId, JSON_VALUE(value, '$.targetType'), TRY_CAST(JSON_VALUE(value, '$.targetId') AS INT),
                       @ActingUserName, @Now, N'Notice target assigned', @CorrelationId
                FROM OPENJSON(@TargetsJson);
            END

            DECLARE @Queued INT = 0;
            IF @Status = 'Published' AND @ChannelsJson IS NOT NULL AND ISJSON(@ChannelsJson) = 1
            BEGIN
                ;WITH TargetUsers AS (
                    SELECT DISTINCT u.UserId
                    FROM CMS.Users u
                    LEFT JOIN CMS.UserRoles ur ON ur.UserId = u.UserId AND ur.isDeleted = 0
                    LEFT JOIN CMS.Students s ON u.LinkedEntityType = 'Student' AND s.StudentId = u.LinkedEntityId AND s.isDeleted = 0
                    LEFT JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
                    LEFT JOIN CMS.Employees e ON u.LinkedEntityType = 'Employee' AND e.EmployeeId = u.LinkedEntityId AND e.isDeleted = 0
                    JOIN CMS.NoticeTargets nt ON nt.NoticeId = @NoticeId AND nt.isDeleted = 0
                    WHERE u.IsActive = 1 AND u.isDeleted = 0
                      AND (
                          nt.TargetType = 'All'
                          OR (nt.TargetType = 'Role'       AND ur.RoleId = nt.TargetId)
                          OR (nt.TargetType = 'Department' AND (e.DepartmentId = nt.TargetId OR p.DepartmentId = nt.TargetId))
                          OR (nt.TargetType = 'Program'    AND s.ProgramId = nt.TargetId)
                          OR (nt.TargetType = 'Batch'      AND s.BatchId = nt.TargetId)
                      )
                )
                INSERT INTO CMS.Notifications (TenantId, UserId, Channel, Title, [Message], DedupeKey, Status, createdBy, createdAt, logs, correlationId)
        SELECT
                    @TenantId,
                    tu.UserId,
                    ch.[value],
                    @Title,
                    LEFT(@Title, 1000),
                    CONCAT(N'NTC:', @NoticeId, N':', tu.UserId, N':', ch.[value]),
                    'Queued',
                    @ActingUserName,
                    @Now,
                    N'Notice fan-out queued',
                    @CorrelationId
                FROM TargetUsers tu
                CROSS JOIN OPENJSON(@ChannelsJson) ch
                WHERE ch.[value] IN ('InApp','Email','Sms')
                  AND NOT EXISTS (
                      SELECT 1 FROM CMS.Notifications n
                      WHERE n.DedupeKey = CONCAT(N'NTC:', @NoticeId, N':', tu.UserId, N':', ch.[value])
                  );
                SET @Queued = @@ROWCOUNT;
            END

            SELECT @NoticeId AS NoticeId, @Queued AS NotificationsQueued;
        END
        ELSE IF @Action = 'Delete'
        BEGIN
            UPDATE CMS.Notices SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE NoticeId = @NoticeId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Notice not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported Notice action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Notices', CONVERT(NVARCHAR(50), @NoticeId), CASE WHEN @Action = 'Delete' THEN 'Delete' WHEN @Status = 'Published' THEN 'Publish' ELSE 'Update' END,
                NULL, CONCAT(N'{"title":"', COALESCE(@Title, N''), N'","status":"', COALESCE(@Status, N''), N'"}'),
                @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Notice ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_COM_Notification_QueryAndRead
      Purpose        : Returns the authenticated user's InApp notifications,
                       marks single/all notifications as read, or records
                       outbox worker delivery/retry status (FR-COM-02).
   2. Parameters     :
      - @Action            | VARCHAR(20)        | INPUT | ListOwn / MarkRead / MarkAllRead / RecordDelivery
      - @NotificationId    | BIGINT NULL        | INPUT | Target NotificationId
      - @UnreadOnly        | BIT = 0            | INPUT | 1=unread InApp only
      - @DeliverySuccess   | BIT = 1            | INPUT | Worker outcome (RecordDelivery)
      - @ProviderMessageId | NVARCHAR(120) NULL | INPUT | External SMTP/SMS message ID
      - @Error             | NVARCHAR(500) NULL | INPUT | Delivery error message
      - @RequestingUserId  | INT                | INPUT | Caller UserId
      - @ActingUserName    | NVARCHAR(100)      | INPUT | Caller/worker name
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:03:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:03:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Notifications (Read, Update)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_COM_Notification_QueryAndRead
    @Action            VARCHAR(20),
    @NotificationId    BIGINT = NULL,
    @UnreadOnly        BIT = 0,
    @DeliverySuccess   BIT = 1,
    @ProviderMessageId NVARCHAR(120) = NULL,
    @Error             NVARCHAR(500) = NULL,
    @RequestingUserId  INT = 1,
    @ActingUserName    NVARCHAR(100) = N'anb',
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    IF @Action IN ('RecordDelivery', 'MarkDelivery') AND @TenantId IS NULL AND @NotificationId IS NOT NULL
    BEGIN
        EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
        SELECT TOP (1) @TenantId = n.TenantId
        FROM CMS.Notifications n
        WHERE n.NotificationId = @NotificationId AND n.isDeleted = 0;
    END

    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    IF @Action = 'ListOwn'
    BEGIN
        SELECT TOP (50)
            NotificationId, Channel, Title, [Message], Status, ReadOn, createdAt
        FROM CMS.Notifications
        WHERE UserId = @RequestingUserId
          AND Channel = 'InApp'
          AND isDeleted = 0
          AND (@UnreadOnly = 0 OR ReadOn IS NULL)
        ORDER BY createdAt DESC, NotificationId DESC;
        RETURN;
    END;

    IF @Action = 'MarkRead'
    BEGIN
        UPDATE CMS.Notifications
        SET ReadOn = COALESCE(ReadOn, @Now), Status = 'Sent', SentOn = COALESCE(SentOn, @Now),
            updatedBy = @ActingUserName, updatedAt = @Now
        WHERE NotificationId = @NotificationId AND UserId = @RequestingUserId AND isDeleted = 0;
        RETURN;
    END;

    IF @Action = 'MarkAllRead'
    BEGIN
        UPDATE CMS.Notifications
        SET ReadOn = @Now, Status = 'Sent', SentOn = COALESCE(SentOn, @Now),
            updatedBy = @ActingUserName, updatedAt = @Now
        WHERE UserId = @RequestingUserId AND Channel = 'InApp' AND ReadOn IS NULL AND isDeleted = 0;
        RETURN;
    END;

    IF @Action = 'RecordDelivery'
    BEGIN
        IF @DeliverySuccess = 1
        BEGIN
            UPDATE CMS.Notifications
            SET Status = 'Sent', SentOn = @Now, ProviderMessageId = @ProviderMessageId, Error = NULL,
                updatedBy = @ActingUserName, updatedAt = @Now, logs = N'Notification delivered'
            WHERE NotificationId = @NotificationId;
        END
        ELSE
        BEGIN
            UPDATE CMS.Notifications
            SET Status      = CASE WHEN Attempts >= MaxAttempts THEN 'Failed' ELSE 'Queued' END,
                NextRetryOn = CASE WHEN Attempts >= MaxAttempts THEN NULL ELSE DATEADD(MINUTE, POWER(2, Attempts), @Now) END,
                Error       = @Error,
                updatedBy   = @ActingUserName,
                updatedAt   = @Now,
                logs        = N'Delivery attempt failed'
            WHERE NotificationId = @NotificationId;
        END
        RETURN;
    END;

    THROW 50004, 'Unsupported Notification action.', 1;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_COM_TemplateAndEvent_Manage
      Purpose        : Manages CRUD for CMS.MessageTemplates (Email/SMS/InApp
                       with DltTemplateId) and campus CMS.Events (FR-COM-02/03).
   2. Parameters     :
      - @Action           | VARCHAR(20)           | INPUT  | ListTemplates/UpsertTemplate/DeleteTemplate/ListEvents/UpsertEvent/DeleteEvent
      - @TemplateId       | INT NULL OUTPUT       | IN/OUT | TemplateId PK
      - @EventId          | INT NULL OUTPUT       | IN/OUT | EventId PK
      - @Code             | NVARCHAR(50) NULL     | INPUT  | Template code
      - @Channel          | VARCHAR(10) NULL      | INPUT  | InApp / Email / Sms
      - @Subject          | NVARCHAR(200) NULL    | INPUT  | Email/InApp subject
      - @Body             | NVARCHAR(MAX) NULL    | INPUT  | Template body text
      - @DltTemplateId    | NVARCHAR(50) NULL     | INPUT  | TRAI DLT SMS template ID
      - @Title            | NVARCHAR(200) NULL    | INPUT  | Event title
      - @Description      | NVARCHAR(1000) NULL   | INPUT  | Event description
      - @StartOn          | DATETIME2(0) NULL     | INPUT  | Event start UTC
      - @EndOn            | DATETIME2(0) NULL     | INPUT  | Event end UTC
      - @Audience         | VARCHAR(30) NULL      | INPUT  | Event target audience
      - @RequestingUserId | INT                   | INPUT  | Caller UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:03:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:03:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.MessageTemplates (Read, Insert, Update)
      - CMS.Events (Read, Insert, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_COM_TemplateAndEvent_Manage
    @Action           VARCHAR(20),
    @TemplateId       INT = NULL OUTPUT,
    @EventId          INT = NULL OUTPUT,
    @Code             NVARCHAR(50) = NULL,
    @Channel          VARCHAR(10) = NULL,
    @Subject          NVARCHAR(200) = NULL,
    @Body             NVARCHAR(MAX) = NULL,
    @DltTemplateId    NVARCHAR(50) = NULL,
    @Title            NVARCHAR(200) = NULL,
    @Description      NVARCHAR(1000) = NULL,
    @StartOn          DATETIME2(0) = NULL,
    @EndOn            DATETIME2(0) = NULL,
    @Audience         VARCHAR(30) = 'All',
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
    IF @Action = 'ListTemplates'
    BEGIN
        SELECT TemplateId, Code, Channel, Subject, Body, DltTemplateId, active, rowVersion
        FROM CMS.MessageTemplates WHERE isDeleted = 0 ORDER BY Code, Channel;
        RETURN;
    END;

    IF @Action = 'ListEvents'
    BEGIN
        SELECT EventId, Title, [Description], StartOn, EndOn, Audience, active, rowVersion
        FROM CMS.Events WHERE isDeleted = 0 ORDER BY StartOn DESC;
        RETURN;
    END;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'UpsertTemplate'
        BEGIN
            IF @TemplateId IS NULL
            BEGIN
                IF EXISTS (SELECT 1 FROM CMS.MessageTemplates WHERE Code = @Code AND Channel = @Channel AND isDeleted = 0)
                    THROW 50002, 'Duplicate MessageTemplate Code and Channel.', 1;
                INSERT INTO CMS.MessageTemplates (TenantId, Code, Channel, Subject, Body, DltTemplateId, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @Code, @Channel, @Subject, @Body, @DltTemplateId, @ActingUserName, @Now, N'Template created', @CorrelationId);
                SET @TemplateId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.MessageTemplates
                SET Code = @Code, Channel = @Channel, Subject = @Subject, Body = @Body, DltTemplateId = @DltTemplateId,
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Template updated'
                WHERE TemplateId = @TemplateId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'MessageTemplate not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteTemplate'
        BEGIN
            UPDATE CMS.MessageTemplates SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE TemplateId = @TemplateId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'MessageTemplate not found.', 1;
        END
        ELSE IF @Action = 'UpsertEvent'
        BEGIN
            IF @EndOn < @StartOn THROW 50004, 'Event EndOn must be >= StartOn.', 1;
            IF @EventId IS NULL
            BEGIN
                INSERT INTO CMS.Events (TenantId, Title, [Description], StartOn, EndOn, Audience, createdBy, createdAt, logs, correlationId)
                VALUES (@TenantId,
            @Title, @Description, @StartOn, @EndOn, COALESCE(@Audience, 'All'), @ActingUserName, @Now, N'Event created', @CorrelationId);
                SET @EventId = SCOPE_IDENTITY();
            END
            ELSE
            BEGIN
                UPDATE CMS.Events
                SET Title = @Title, [Description] = @Description, StartOn = @StartOn, EndOn = @EndOn, Audience = COALESCE(@Audience, 'All'),
                    updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId, logs = N'Event updated'
                WHERE EventId = @EventId AND isDeleted = 0;
                IF @@ROWCOUNT = 0 THROW 50001, 'Event not found.', 1;
            END
        END
        ELSE IF @Action = 'DeleteEvent'
        BEGIN
            UPDATE CMS.Events SET isDeleted = 1, active = 0, updatedBy = @ActingUserName, updatedAt = @Now, correlationId = @CorrelationId
            WHERE EventId = @EventId AND isDeleted = 0;
            IF @@ROWCOUNT = 0 THROW 50001, 'Event not found.', 1;
        END
        ELSE
            THROW 50004, 'Unsupported TemplateAndEvent action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            CASE WHEN @Action LIKE '%Template' THEN N'MessageTemplates' ELSE N'Events' END,
                CONVERT(NVARCHAR(50), COALESCE(@TemplateId, @EventId)),
                CASE WHEN @Action LIKE 'Delete%' THEN 'Delete' ELSE 'Update' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'COM ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_COM_Grievance_Manage
      Purpose        : Manages helpdesk/grievance tickets (List, GetDetail,
                       Raise, AddComment, UpdateStatusAndAssign) enforcing
                       complainant ownership and internal-note privacy (FR-COM-04).
   2. Parameters     :
      - @Action            | VARCHAR(25)           | INPUT  | List / GetDetail / Raise / AddComment / UpdateStatus
      - @TicketId          | INT NULL OUTPUT       | IN/OUT | Grievance TicketId PK
      - @StudentId         | INT NULL              | INPUT  | Optional linked StudentId
      - @Category          | VARCHAR(30) NULL      | INPUT  | Academic/Examination/Fees/Hostel/Transport/Library/Infrastructure/Other
      - @Subject           | NVARCHAR(200) NULL    | INPUT  | Ticket subject
      - @Description       | NVARCHAR(MAX) NULL    | INPUT  | Ticket description
      - @Priority          | VARCHAR(10) NULL      | INPUT  | Low/Medium/High/Urgent
      - @Status            | VARCHAR(20) NULL      | INPUT  | Open/InProgress/Resolved/Closed
      - @AssignedToUserId  | INT NULL              | INPUT  | Assigned staff UserId
      - @ResolutionRemarks | NVARCHAR(MAX) NULL    | INPUT  | Resolution summary
      - @CommentText       | NVARCHAR(2000) NULL   | INPUT  | Thread comment body
      - @IsInternalNote    | BIT = 0               | INPUT  | Staff-only internal note flag
      - @AttachmentPath    | NVARCHAR(500) NULL    | INPUT  | Optional attachment path
      - @RequestingUserId  | INT                   | INPUT  | Caller UserId
      - @RequestingRole    | VARCHAR(10)           | INPUT  | Caller RoleCode
      - @ActingUserName    | NVARCHAR(100)         | INPUT  | Caller username
      - @CorrelationId     | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:03:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:03:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Grievances (Read, Insert, Update)
      - CMS.GrievanceComments (Read, Insert)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_COM_Grievance_Manage
    @Action            VARCHAR(25),
    @TicketId          INT = NULL OUTPUT,
    @StudentId         INT = NULL,
    @Category          VARCHAR(30) = NULL,
    @Subject           NVARCHAR(200) = NULL,
    @Description       NVARCHAR(MAX) = NULL,
    @Priority          VARCHAR(10) = 'Medium',
    @Status            VARCHAR(20) = NULL,
    @AssignedToUserId  INT = NULL,
    @ResolutionRemarks NVARCHAR(MAX) = NULL,
    @CommentText       NVARCHAR(2000) = NULL,
    @IsInternalNote    BIT = 0,
    @AttachmentPath    NVARCHAR(500) = NULL,
    @RequestingUserId  INT = 1,
    @RequestingRole    VARCHAR(10) = 'SA',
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
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @IsOverseer BIT = CASE WHEN @RequestingRole IN ('SA','MG','RG') THEN 1 ELSE 0 END;
    DECLARE @CanRoleHandle BIT = CASE WHEN @RequestingRole IN ('SA','RG','MG','HOD','ACC','EXC','LIB','WRD') THEN 1 ELSE 0 END;

    -- Normalize common category aliases
    IF @Category IN ('Fee', 'Finance') SET @Category = 'Fees';
    IF @Category IN ('Exam', 'Exams') SET @Category = 'Examination';

    IF @Action = 'List'
    BEGIN
        SELECT
            g.TicketId, g.TicketNo, g.RaisedByUserId, ru.UserName AS RaisedByUserName,
            g.StudentId, g.Category, g.Subject, g.Priority, g.Status,
            g.AssignedToUserId, au.UserName AS AssignedToUserName, g.ResolutionRemarks, g.ResolvedOn, g.createdAt
        FROM CMS.Grievances g
        JOIN CMS.Users ru ON ru.UserId = g.RaisedByUserId
        LEFT JOIN CMS.Users au ON au.UserId = g.AssignedToUserId
        WHERE g.isDeleted = 0
          AND (@Status IS NULL OR g.Status = @Status)
          AND (@Category IS NULL OR g.Category = @Category)
          AND (
              @IsOverseer = 1
              OR g.RaisedByUserId = @RequestingUserId
              OR g.AssignedToUserId = @RequestingUserId
              OR (@RequestingRole = 'WRD' AND g.Category IN ('Hostel','Transport'))
              OR (@RequestingRole = 'LIB' AND g.Category = 'Library')
              OR (@RequestingRole = 'ACC' AND g.Category IN ('Fees','Fee'))
              OR (@RequestingRole = 'EXC' AND g.Category IN ('Examination','Exams'))
              OR (@RequestingRole = 'HOD' AND g.Category = 'Academic')
          )
        ORDER BY g.createdAt DESC, g.TicketId DESC;
        RETURN;
    END;

    IF @Action = 'GetDetail'
    BEGIN
        DECLARE @OwnerUserId INT;
        DECLARE @TicketCat VARCHAR(30);
        DECLARE @AssignedId INT;
        SELECT @OwnerUserId = RaisedByUserId, @TicketCat = Category, @AssignedId = AssignedToUserId
        FROM CMS.Grievances WHERE TicketId = @TicketId AND isDeleted = 0;

        IF @OwnerUserId IS NULL THROW 50001, 'Grievance ticket not found.', 1;

        DECLARE @CanViewDetail BIT = CASE WHEN (
            @IsOverseer = 1
            OR @OwnerUserId = @RequestingUserId
            OR @AssignedId = @RequestingUserId
            OR (@RequestingRole = 'WRD' AND @TicketCat IN ('Hostel','Transport'))
            OR (@RequestingRole = 'LIB' AND @TicketCat = 'Library')
            OR (@RequestingRole = 'ACC' AND @TicketCat IN ('Fees','Fee'))
            OR (@RequestingRole = 'EXC' AND @TicketCat IN ('Examination','Exams'))
            OR (@RequestingRole = 'HOD' AND @TicketCat = 'Academic')
        ) THEN 1 ELSE 0 END;

        IF @CanViewDetail = 0
            THROW 50003, 'Forbidden: this grievance ticket belongs to another department/user.', 1;

        SELECT g.*, ru.UserName AS RaisedByUserName, au.UserName AS AssignedToUserName
        FROM CMS.Grievances g
        JOIN CMS.Users ru ON ru.UserId = g.RaisedByUserId
        LEFT JOIN CMS.Users au ON au.UserId = g.AssignedToUserId
        WHERE g.TicketId = @TicketId AND g.isDeleted = 0;

        SELECT
            gc.CommentId, gc.TicketId, gc.AuthorUserId, u.UserName AS AuthorUserName,
            gc.CommentText, gc.IsInternalNote, gc.AttachmentPath, gc.createdAt
        FROM CMS.GrievanceComments gc
        JOIN CMS.Users u ON u.UserId = gc.AuthorUserId
        WHERE gc.TicketId = @TicketId AND gc.isDeleted = 0
          AND (@CanRoleHandle = 1 OR gc.IsInternalNote = 0)
        ORDER BY gc.createdAt ASC, gc.CommentId ASC;
        RETURN;
    END;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'Raise'
        BEGIN
            DECLARE @NextNo INT = COALESCE((SELECT COUNT(1) FROM CMS.Grievances WHERE TenantId = @TenantId), 0) + 1;
            DECLARE @TicketNo NVARCHAR(30) = CONCAT(N'GRV-', @TenantId, N'-', YEAR(@Now), N'-', RIGHT(CONCAT(N'000000', @NextNo), 6));

            INSERT INTO CMS.Grievances (
                TenantId,
                TicketNo, RaisedByUserId, StudentId, Category, Subject, [Description], Priority, Status,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @TicketNo, @RequestingUserId, @StudentId, COALESCE(NULLIF(@Category, ''), 'Other'), @Subject, @Description, COALESCE(@Priority, 'Medium'), 'Open',
                @ActingUserName, @Now, N'Grievance ticket raised', @CorrelationId
            );
            SET @TicketId = SCOPE_IDENTITY();
            SELECT @TicketId AS TicketId, @TicketNo AS TicketNo;
        END
        ELSE IF @Action = 'AddComment'
        BEGIN
            DECLARE @TicketOwner INT;
            DECLARE @CommentCat VARCHAR(30);
            DECLARE @CommentAssigned INT;
            SELECT @TicketOwner = RaisedByUserId, @CommentCat = Category, @CommentAssigned = AssignedToUserId
            FROM CMS.Grievances WHERE TicketId = @TicketId AND isDeleted = 0;

            IF @TicketOwner IS NULL THROW 50001, 'Grievance ticket not found.', 1;

            DECLARE @CanComment BIT = CASE WHEN (
                @IsOverseer = 1
                OR @TicketOwner = @RequestingUserId
                OR @CommentAssigned = @RequestingUserId
                OR (@RequestingRole = 'WRD' AND @CommentCat IN ('Hostel','Transport'))
                OR (@RequestingRole = 'LIB' AND @CommentCat = 'Library')
                OR (@RequestingRole = 'ACC' AND @CommentCat IN ('Fees','Fee'))
                OR (@RequestingRole = 'EXC' AND @CommentCat IN ('Examination','Exams'))
                OR (@RequestingRole = 'HOD' AND @CommentCat = 'Academic')
            ) THEN 1 ELSE 0 END;

            IF @CanComment = 0
                THROW 50003, 'Forbidden: cannot comment on a ticket outside your domain.', 1;

            INSERT INTO CMS.GrievanceComments (
                TenantId,
                TicketId, AuthorUserId, CommentText, IsInternalNote, AttachmentPath,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @TicketId, @RequestingUserId, @CommentText, CASE WHEN @CanRoleHandle = 1 THEN @IsInternalNote ELSE 0 END,
                @AttachmentPath, @ActingUserName, @Now, N'Grievance comment added', @CorrelationId
            );
        END
        ELSE IF @Action = 'UpdateStatus'
        BEGIN
            DECLARE @UpdCat VARCHAR(30);
            DECLARE @UpdAssigned INT;
            SELECT @UpdCat = Category, @UpdAssigned = AssignedToUserId
            FROM CMS.Grievances WHERE TicketId = @TicketId AND isDeleted = 0;

            IF @UpdCat IS NULL THROW 50001, 'Grievance ticket not found.', 1;

            DECLARE @CanHandle BIT = CASE WHEN (
                @IsOverseer = 1
                OR @UpdAssigned = @RequestingUserId
                OR (@RequestingRole = 'WRD' AND @UpdCat IN ('Hostel','Transport'))
                OR (@RequestingRole = 'LIB' AND @UpdCat = 'Library')
                OR (@RequestingRole = 'ACC' AND @UpdCat IN ('Fees','Fee'))
                OR (@RequestingRole = 'EXC' AND @UpdCat IN ('Examination','Exams'))
                OR (@RequestingRole = 'HOD' AND @UpdCat = 'Academic')
            ) THEN 1 ELSE 0 END;

            IF @CanHandle = 0
                THROW 50003, 'Forbidden: your role cannot handle tickets in this category.', 1;

            UPDATE CMS.Grievances
            SET Status            = COALESCE(@Status, Status),
                AssignedToUserId  = COALESCE(@AssignedToUserId, AssignedToUserId, @RequestingUserId),
                ResolutionRemarks = COALESCE(@ResolutionRemarks, ResolutionRemarks),
                ResolvedOn        = CASE WHEN @Status IN ('Resolved','Closed') THEN COALESCE(ResolvedOn, @Now) ELSE ResolvedOn END,
                updatedBy         = @ActingUserName,
                updatedAt         = @Now,
                correlationId     = @CorrelationId,
                logs              = COALESCE(@ResolutionRemarks, CONCAT(N'Grievance updated to ', COALESCE(@Status, N'')))
            WHERE TicketId = @TicketId AND isDeleted = 0;
        END
        ELSE
            THROW 50004, 'Unsupported Grievance action.', 1;

        INSERT INTO CMS.AuditLog (TenantId, Entity, EntityId, [Action], OldValue, NewValue, UserId, correlationId, [Timestamp], createdBy, createdAt, logs)
        VALUES (@TenantId,
            N'Grievances', CONVERT(NVARCHAR(50), @TicketId), CASE WHEN @Action = 'Raise' THEN 'Create' ELSE 'Update' END,
                NULL, NULL, @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now, CONCAT(N'Grievance ', @Action));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_POR_Dashboard_Get
      Purpose        : Consolidated Student & Parent self-service portal
                       endpoint: Dashboard (today's timetable, attendance %,
                       latest results, fee dues, recent notices), linked Wards,
                       and downloadable receipts/hall tickets/grade cards index
                       (FR-POR-01..03).
   2. Parameters     :
      - @Action           | VARCHAR(15) | INPUT | Dashboard / Wards / Downloads
      - @StudentId        | INT NULL    | INPUT | Target ward StudentId (auto for STU)
      - @RequestingUserId | INT         | INPUT | Caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT | STU or PAR (or SA/RG)
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 15:03:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 15:03:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Users (Read)
      - CMS.Students (Read)
      - CMS.Programs (Read)
      - CMS.Sections (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.AcademicYears (Read)
      - CMS.TimetableEntries (Read)
      - CMS.Periods (Read)
      - CMS.Courses (Read)
      - CMS.Rooms (Read)
      - CMS.Employees (Read)
      - CMS.AttendanceDetails (Read)
      - CMS.AttendanceSessions (Read)
      - CMS.Results (Read)
      - CMS.Exams (Read)
      - CMS.StudentFeeDemands (Read)
      - CMS.Payments (Read)
      - CMS.HallTickets (Read)
      - CMS.Notices (Read)
      - CMS.NoticeTargets (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_POR_Dashboard_Get
    @Action           VARCHAR(15) = 'Dashboard',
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
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @Today DATE = CAST(@Now AS DATE);
    DECLARE @LinkedEntityId INT = (SELECT LinkedEntityId FROM CMS.Users WHERE UserId = @RequestingUserId AND isDeleted = 0);
    DECLARE @ActiveYearId INT = (SELECT TOP (1) AcademicYearId FROM CMS.AcademicYears WHERE IsActive = 1 AND isDeleted = 0);

    IF @Action = 'Wards'
    BEGIN
        SELECT
            s.StudentId, s.EnrolmentNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
            p.Code AS ProgramCode, p.Name AS ProgramName, s.CurrentSemesterNo, sec.Name AS SectionName,
            sg.IsPrimary
        FROM CMS.Guardians g
        JOIN CMS.StudentGuardians sg ON sg.GuardianId = g.GuardianId AND sg.isDeleted = 0
        JOIN CMS.Students s ON s.StudentId = sg.StudentId AND s.isDeleted = 0
        JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
        LEFT JOIN CMS.Sections sec ON sec.SectionId = s.SectionId
        WHERE g.UserId = @RequestingUserId AND g.isDeleted = 0
        ORDER BY sg.IsPrimary DESC, s.EnrolmentNo ASC;
        RETURN;
    END;

    IF @RequestingRole = 'STU'
        SET @StudentId = @LinkedEntityId;
    ELSE IF @RequestingRole = 'PAR'
    BEGIN
        IF @StudentId IS NULL
        BEGIN
            SELECT TOP (1) @StudentId = sg.StudentId
            FROM CMS.Guardians g
            JOIN CMS.StudentGuardians sg ON sg.GuardianId = g.GuardianId AND sg.isDeleted = 0
            WHERE g.UserId = @RequestingUserId AND g.isDeleted = 0
            ORDER BY sg.IsPrimary DESC;
        END
        ELSE IF NOT EXISTS (
            SELECT 1 FROM CMS.Guardians g
            JOIN CMS.StudentGuardians sg ON sg.GuardianId = g.GuardianId
            WHERE g.UserId = @RequestingUserId AND sg.StudentId = @StudentId AND g.isDeleted = 0 AND sg.isDeleted = 0
        )
            THROW 50003, 'Forbidden: cannot access portal for an unlinked ward.', 1;
    END

    IF @Action = 'Downloads'
    BEGIN
        -- 1. Fee Receipts
        SELECT PaymentId, ReceiptNo, TotalAmount, PaymentDate, Mode
        FROM CMS.Payments
        WHERE StudentId = @StudentId AND Status = 'Success' AND isDeleted = 0
        ORDER BY PaymentDate DESC;

        -- 2. Eligible Hall Tickets
        SELECT ht.HallTicketId, ht.ExamId, ex.Name AS ExamName, ht.HallTicketNo, ht.GeneratedOn
        FROM CMS.HallTickets ht
        JOIN CMS.Exams ex ON ex.ExamId = ht.ExamId
        WHERE ht.StudentId = @StudentId AND ht.IsEligible = 1 AND ht.isDeleted = 0
        ORDER BY ht.GeneratedOn DESC;

        -- 3. Published Grade Cards
        SELECT r.ResultId, r.ExamId, ex.Name AS ExamName, ex.SemesterNo, r.Sgpa, r.Cgpa, r.ResultStatus, r.PublishedOn
        FROM CMS.Results r
        JOIN CMS.Exams ex ON ex.ExamId = r.ExamId
        WHERE r.StudentId = @StudentId AND r.PublishedOn IS NOT NULL AND r.isDeleted = 0
        ORDER BY ex.SemesterNo DESC;
        RETURN;
    END;

    IF @Action <> 'Dashboard'
        THROW 50004, 'Unsupported Portal action.', 1;

    DECLARE @SectionId INT;
    DECLARE @ProgramId INT;
    DECLARE @BatchId INT;
    DECLARE @DeptId INT;
    SELECT
        @SectionId = s.SectionId,
        @ProgramId = s.ProgramId,
        @BatchId   = s.BatchId,
        @DeptId    = p.DepartmentId
    FROM CMS.Students s
    JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
    WHERE s.StudentId = @StudentId AND s.isDeleted = 0;

    -- 1. Student Summary
    SELECT
        s.StudentId, s.EnrolmentNo, s.RollNo, CONCAT(s.FirstName, N' ', s.LastName) AS StudentName,
        p.Code AS ProgramCode, p.Name AS ProgramName, sec.Name AS SectionName, s.CurrentSemesterNo, s.Status
    FROM CMS.Students s
    JOIN CMS.Programs p ON p.ProgramId = s.ProgramId
    LEFT JOIN CMS.Sections sec ON sec.SectionId = s.SectionId
    WHERE s.StudentId = @StudentId;

    -- 2. Today's Timetable
    DECLARE @Dow TINYINT = ((DATEDIFF(DAY, '1900-01-01', @Today) % 7) + 1);
    SELECT
        per.PeriodNo, per.StartTime, per.EndTime, c.Code AS CourseCode, c.Name AS CourseName,
        CONCAT(e.FirstName, N' ', e.LastName) AS FacultyName, rm.Code AS RoomCode
    FROM CMS.TimetableEntries tt
    JOIN CMS.Periods per ON per.PeriodId = tt.PeriodId
    JOIN CMS.Courses c ON c.CourseId = tt.CourseId
    JOIN CMS.Employees e ON e.EmployeeId = tt.EmployeeId
    JOIN CMS.Rooms rm ON rm.RoomId = tt.RoomId
    WHERE tt.AcademicYearId = @ActiveYearId AND tt.SectionId = @SectionId
      AND tt.[DayOfWeek] = @Dow AND tt.isDeleted = 0
    ORDER BY per.PeriodNo;

    -- 3. Attendance % Overview
    SELECT
        c.Code AS CourseCode, c.Name AS CourseName,
        COUNT(ad.SessionId) AS TotalClasses,
        SUM(CASE WHEN ad.Status IN ('P','L','OD') THEN 1 ELSE 0 END) AS AttendedClasses,
        CAST(ROUND(100.0 * SUM(CASE WHEN ad.Status IN ('P','L','OD') THEN 1 ELSE 0 END) / NULLIF(COUNT(ad.SessionId), 0), 2) AS DECIMAL(5,2)) AS AttendancePercent
    FROM CMS.AttendanceDetails ad
    JOIN CMS.AttendanceSessions s ON s.SessionId = ad.SessionId
    JOIN CMS.Courses c ON c.CourseId = s.CourseId
    WHERE ad.StudentId = @StudentId AND s.AcademicYearId = @ActiveYearId AND ad.isDeleted = 0 AND s.isDeleted = 0
    GROUP BY c.Code, c.Name
    ORDER BY c.Code;

    -- 4. Latest Published Result
    SELECT TOP (3)
        r.ResultId, ex.Name AS ExamName, ex.SemesterNo, r.Sgpa, r.Cgpa, r.ResultStatus, r.BacklogCount, r.PublishedOn
    FROM CMS.Results r
    JOIN CMS.Exams ex ON ex.ExamId = r.ExamId
    WHERE r.StudentId = @StudentId AND r.PublishedOn IS NOT NULL AND r.isDeleted = 0
    ORDER BY ex.SemesterNo DESC, r.ResultId DESC;

    -- 5. Fee Dues Summary
    SELECT
        COALESCE(SUM(d.Amount - d.ConcessionAmount + d.LateFee - d.PaidAmount), 0) AS TotalBalanceDue,
        MIN(CASE WHEN d.Status IN ('Pending','Partial') THEN d.DueDate END) AS NextDueDate
    FROM CMS.StudentFeeDemands d
    WHERE d.StudentId = @StudentId AND d.Status IN ('Pending','Partial') AND d.isDeleted = 0;

    -- 6. Recent Relevant Notices
    SELECT DISTINCT TOP (5)
        n.NoticeId, n.Title, n.PublishOn, n.AttachmentPath
    FROM CMS.Notices n
    JOIN CMS.NoticeTargets nt ON nt.NoticeId = n.NoticeId AND nt.isDeleted = 0
    WHERE n.Status = 'Published' AND n.isDeleted = 0
      AND n.PublishOn <= @Now AND (n.ExpiresOn IS NULL OR n.ExpiresOn >= @Now)
      AND (
          nt.TargetType = 'All'
          OR (nt.TargetType = 'Program'    AND nt.TargetId = @ProgramId)
          OR (nt.TargetType = 'Batch'      AND nt.TargetId = @BatchId)
          OR (nt.TargetType = 'Department' AND nt.TargetId = @DeptId)
      )
    ORDER BY n.PublishOn DESC;
END;
GO
