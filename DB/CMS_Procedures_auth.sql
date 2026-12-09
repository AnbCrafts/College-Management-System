/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_Procedures_auth.sql
   Purpose     : Authentication, Authorization (RBAC), 2FA OTP, Refresh Token
                 Rotation, Session Management, Password Reset, and User Admin
                 stored procedures under the CMS schema.
   Standards   :
     - Schema: CMS (CMS.usp_AUTH_*)
     - SET NOCOUNT ON, SET XACT_ABORT ON, TRY...CATCH + THROW
     - Compulsory 4-part header comment on EVERY stored procedure:
       1. Procedure Name & Purpose
       2. Parameters (Name | Type | Use)
       3. Created On / Created By (anb/avi) / Last Updated
       4. Related Tables Used
   Created On  : 2026-12-02 13:42:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-02 13:42:00 IST (anb) - Initial AUTH procedures creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping (Phase MT-1.6)
   ============================================================================ */

USE [CMS];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_User_ValidateLogin
      Purpose        : Fetches user authentication state, PBKDF2 password hash,
                       lockout status, SecurityStamp, assigned active roles, and
                       effective permissions for login verification.
   2. Parameters     :
      - @UserName | NVARCHAR(200) | INPUT | Submitted username or email address
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Users (Read)
      - CMS.UserRoles (Read)
      - CMS.Roles (Read)
      - CMS.RolePermissions (Read)
      - CMS.Permissions (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_User_ValidateLogin
    @UserName NVARCHAR(200),
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @MatchedUserId INT;

    SELECT TOP (1) @MatchedUserId = u.UserId
    FROM CMS.Users u
    JOIN CMS.Tenants t ON t.TenantId = u.TenantId
    WHERE u.TenantId = @TenantId
      AND t.[Status] = 'Active'
      AND t.isDeleted = 0
      AND (u.UserName = @UserName OR (u.Email IS NOT NULL AND u.Email = @UserName))
      AND u.isDeleted = 0;

    -- Resultset 1: Core user credentials & lockout state
    SELECT
        u.UserId,
        u.TenantId,
        u.UserName,
        u.Email,
        u.PasswordHash,
        u.MustChangePassword,
        u.FailedAttempts,
        u.LockoutUntil,
        u.IsActive,
        u.active,
        u.TwoFactorEnabled,
        u.SecurityStamp,
        u.LinkedEntityType,
        u.LinkedEntityId,
        u.LastLoginOn,
        u.rowVersion
    FROM CMS.Users u
    WHERE u.UserId = @MatchedUserId;

    -- Resultset 2: Active roles assigned to user
    SELECT
        r.RoleId,
        r.RoleCode,
        r.RoleName
    FROM CMS.UserRoles ur
    JOIN CMS.Roles r ON r.RoleId = ur.RoleId
    WHERE ur.UserId = @MatchedUserId
      AND ur.isDeleted = 0 AND ur.active = 1
      AND r.isDeleted = 0 AND r.active = 1;

    -- Resultset 3: Distinct effective permission codes
    SELECT DISTINCT
        p.PermissionId,
        p.Code,
        p.Module
    FROM CMS.UserRoles ur
    JOIN CMS.Roles r ON r.RoleId = ur.RoleId
    JOIN CMS.RolePermissions rp ON rp.RoleId = r.RoleId
    JOIN CMS.Permissions p ON p.PermissionId = rp.PermissionId
    WHERE ur.UserId = @MatchedUserId
      AND ur.isDeleted = 0 AND ur.active = 1
      AND r.isDeleted = 0 AND r.active = 1
      AND rp.isDeleted = 0 AND rp.active = 1
      AND p.isDeleted = 0 AND p.active = 1;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_User_RecordLoginAttempt
      Purpose        : Records every login outcome in append-only CMS.LoginAudit
                       and resets or increments FailedAttempts / LockoutUntil
                       on CMS.Users per 5-attempt lockout policy (FR-AUTH-05).
   2. Parameters     :
      - @UserId            | INT NULL              | INPUT | Matched UserId if user exists
      - @UserNameTried     | NVARCHAR(200)         | INPUT | Submitted username/email
      - @Success           | BIT                   | INPUT | 1=Success, 0=Failure
      - @FailureReason     | VARCHAR(50) NULL      | INPUT | Standardized failure reason
      - @IpAddress         | NVARCHAR(45) NULL     | INPUT | Client IPv4/IPv6 address
      - @UserAgent         | NVARCHAR(500) NULL    | INPUT | Client browser user-agent
      - @MaxFailedAttempts | INT = 5               | INPUT | Threshold before lockout
      - @LockoutMinutes    | INT = 15              | INPUT | Lockout duration in minutes
      - @CorrelationId     | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @CreatedBy         | NVARCHAR(100)         | INPUT | Acting system/username
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.LoginAudit (Insert)
      - CMS.Users (Read, Update)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_User_RecordLoginAttempt
    @UserId            INT = NULL,
    @UserNameTried     NVARCHAR(200),
    @Success           BIT,
    @FailureReason     VARCHAR(50) = NULL,
    @IpAddress         NVARCHAR(45) = NULL,
    @UserAgent         NVARCHAR(500) = NULL,
    @MaxFailedAttempts INT = 5,
    @LockoutMinutes    INT = 15,
    @CorrelationId     UNIQUEIDENTIFIER = NULL,
    @CreatedBy         NVARCHAR(100) = N'SYSTEM',
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO CMS.LoginAudit (
            TenantId,
            UserId, UserNameTried, Success, FailureReason, IpAddress, UserAgent,
            AttemptedOn, createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @UserId, @UserNameTried, @Success, @FailureReason, @IpAddress, @UserAgent,
            @Now, @CreatedBy, @Now,
            CASE WHEN @Success = 1 THEN N'Successful authentication' ELSE COALESCE(@FailureReason, N'Authentication failed') END,
            @CorrelationId
        );

        IF @UserId IS NOT NULL
        BEGIN
            IF @Success = 1
            BEGIN
                UPDATE CMS.Users
                SET FailedAttempts = 0,
                    LockoutUntil   = NULL,
                    LastLoginOn    = @Now,
                    updatedBy      = @CreatedBy,
                    updatedAt      = @Now,
                    correlationId  = @CorrelationId
                WHERE UserId = @UserId AND isDeleted = 0;
            END
            ELSE
            BEGIN
                UPDATE CMS.Users
                SET FailedAttempts = CASE
                        WHEN LockoutUntil IS NOT NULL AND LockoutUntil <= @Now THEN 1
                        ELSE FailedAttempts + 1
                    END,
                    LockoutUntil = CASE
                        WHEN (CASE WHEN LockoutUntil IS NOT NULL AND LockoutUntil <= @Now THEN 1 ELSE FailedAttempts + 1 END) >= @MaxFailedAttempts
                            THEN DATEADD(MINUTE, @LockoutMinutes, @Now)
                        ELSE LockoutUntil
                    END,
                    updatedBy     = @CreatedBy,
                    updatedAt     = @Now,
                    correlationId = @CorrelationId,
                    logs          = N'Failed login attempt recorded'
                WHERE UserId = @UserId AND isDeleted = 0;
            END
        END

        COMMIT TRANSACTION;

        SELECT
            u.UserId,
            u.FailedAttempts,
            u.LockoutUntil
        FROM CMS.Users u
        WHERE u.UserId = @UserId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_RefreshToken_Rotate
      Purpose        : Atomically issues an initial refresh token (@OldTokenHash
                       NULL) or rotates an existing refresh token with theft
                       reuse detection revoking the entire TokenFamilyId chain.
   2. Parameters     :
      - @OldTokenHash    | NVARCHAR(128) NULL    | INPUT  | Prior token hash (NULL on new login)
      - @NewTokenHash    | NVARCHAR(128)         | INPUT  | New SHA-256 refresh token hash
      - @TokenFamilyId   | UNIQUEIDENTIFIER      | INPUT  | Session token family GUID
      - @ExpiresOn       | DATETIME2(0)          | INPUT  | New token UTC expiration
      - @IpAddress       | NVARCHAR(45) NULL     | INPUT  | Client IP address
      - @InputUserId     | INT NULL              | INPUT  | Required when @OldTokenHash IS NULL
      - @CorrelationId   | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @ActingUserName  | NVARCHAR(100)         | INPUT  | Acting username/system
      - @IsReuseDetected | BIT OUTPUT            | OUTPUT | 1 if revoked token was replayed
      - @UserId          | INT OUTPUT            | OUTPUT | Resolved owning UserId
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.RefreshTokens (Read, Insert, Update)
      - CMS.Users (Read)
      - CMS.AuditLog (Insert on reuse detection)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_RefreshToken_Rotate
    @OldTokenHash    NVARCHAR(128) = NULL,
    @NewTokenHash    NVARCHAR(128),
    @TokenFamilyId   UNIQUEIDENTIFIER,
    @ExpiresOn       DATETIME2(0),
    @IpAddress       NVARCHAR(45) = NULL,
    @InputUserId     INT = NULL,
    @CorrelationId   UNIQUEIDENTIFIER = NULL,
    @ActingUserName  NVARCHAR(100) = N'SYSTEM',
    @IsReuseDetected BIT OUTPUT,
    @UserId          INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    DECLARE @ExplicitTenantId INT = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT));
    IF @ExplicitTenantId IS NULL
    BEGIN
        EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
        IF @OldTokenHash IS NOT NULL
            SELECT TOP (1) @ExplicitTenantId = rt.TenantId
            FROM CMS.RefreshTokens rt
            WHERE rt.TokenHash = @OldTokenHash AND rt.isDeleted = 0;
        ELSE IF @InputUserId IS NOT NULL
            SELECT TOP (1) @ExplicitTenantId = u.TenantId
            FROM CMS.Users u
            WHERE u.UserId = @InputUserId AND u.isDeleted = 0;
    END

    SET @TenantId = COALESCE(@ExplicitTenantId, 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @FoundTokenId BIGINT;
    DECLARE @FoundUserId INT;
    DECLARE @FoundFamilyId UNIQUEIDENTIFIER;
    DECLARE @FoundRevokedOn DATETIME2(0);
    DECLARE @FoundExpiresOn DATETIME2(0);
    DECLARE @UserIsActive BIT;

    SET @IsReuseDetected = 0;
    SET @UserId = NULL;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @OldTokenHash IS NULL
        BEGIN
            IF @InputUserId IS NULL
                THROW 50004, 'InputUserId is required when issuing a new refresh token.', 1;

            INSERT INTO CMS.RefreshTokens (
                TenantId,
                UserId, TokenFamilyId, TokenHash, ExpiresOn, CreatedByIp,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @InputUserId, @TokenFamilyId, @NewTokenHash, @ExpiresOn, @IpAddress,
                @ActingUserName, @Now, N'Initial refresh token issued', @CorrelationId
            );

            SET @UserId = @InputUserId;
            COMMIT TRANSACTION;
            RETURN;
        END

        SELECT
            @FoundTokenId   = rt.RefreshTokenId,
            @FoundUserId    = rt.UserId,
            @FoundFamilyId  = rt.TokenFamilyId,
            @FoundRevokedOn = rt.RevokedOn,
            @FoundExpiresOn = rt.ExpiresOn,
            @UserIsActive   = CASE WHEN u.IsActive = 1 AND u.active = 1 AND u.isDeleted = 0 THEN 1 ELSE 0 END
        FROM CMS.RefreshTokens rt WITH (UPDLOCK, HOLDLOCK)
        JOIN CMS.Users u ON u.UserId = rt.UserId
        WHERE rt.TokenHash = @OldTokenHash
          AND rt.isDeleted = 0;

        IF @FoundTokenId IS NULL
        BEGIN
            COMMIT TRANSACTION;
            RETURN;
        END

        IF @FoundRevokedOn IS NOT NULL
        BEGIN
            -- Reuse detected: revoke entire family chain immediately
            UPDATE CMS.RefreshTokens
            SET RevokedOn     = @Now,
                RevokedReason = 'ReuseDetected',
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = N'Revoked due to refresh token replay detection'
            WHERE TokenFamilyId = @FoundFamilyId
              AND RevokedOn IS NULL
              AND isDeleted = 0;

            INSERT INTO CMS.AuditLog (
                TenantId,
                Entity, EntityId, [Action], OldValue, NewValue, UserId,
                correlationId, IpAddress, [Timestamp], createdBy, createdAt, logs
            )
            VALUES (
                @TenantId,
                N'RefreshTokens', CONVERT(NVARCHAR(50), @FoundFamilyId), 'Lock',
                NULL, N'{"revokedReason":"ReuseDetected"}', @FoundUserId,
                @CorrelationId, @IpAddress, @Now, @ActingUserName, @Now,
                N'Refresh token reuse detected; token family revoked'
            );

            SET @IsReuseDetected = 1;
            SET @UserId = @FoundUserId;
            COMMIT TRANSACTION;
            RETURN;
        END

        IF @FoundExpiresOn <= @Now OR @UserIsActive = 0
        BEGIN
            UPDATE CMS.RefreshTokens
            SET RevokedOn     = @Now,
                RevokedReason = CASE WHEN @UserIsActive = 0 THEN 'UserDeactivated' ELSE 'Logout' END,
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = CASE WHEN @UserIsActive = 0 THEN N'User deactivated' ELSE N'Refresh token expired' END
            WHERE RefreshTokenId = @FoundTokenId;

            COMMIT TRANSACTION;
            RETURN;
        END

        -- Valid rotation
        UPDATE CMS.RefreshTokens
        SET RevokedOn           = @Now,
            RevokedReason       = 'Rotated',
            ReplacedByTokenHash = @NewTokenHash,
            updatedBy           = @ActingUserName,
            updatedAt           = @Now,
            correlationId       = @CorrelationId,
            logs                = N'Rotated to new refresh token'
        WHERE RefreshTokenId = @FoundTokenId;

        INSERT INTO CMS.RefreshTokens (
            TenantId,
            UserId, TokenFamilyId, TokenHash, ExpiresOn, CreatedByIp,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @FoundUserId, @FoundFamilyId, @NewTokenHash, @ExpiresOn, @IpAddress,
            @ActingUserName, @Now, N'Rotated refresh token', @CorrelationId
        );

        SET @UserId = @FoundUserId;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_Otp_Create
      Purpose        : Soft-invalidates prior open OTP challenges for the user
                       and purpose, then inserts a hashed 2FA/reset OTP record.
   2. Parameters     :
      - @UserId             | INT                   | INPUT  | Target UserId
      - @Purpose            | VARCHAR(20)           | INPUT  | TwoFactor or PasswordReset
      - @Channel            | VARCHAR(10)           | INPUT  | Email or Sms
      - @OtpHash            | NVARCHAR(128)         | INPUT  | Salted hash of 6-digit OTP
      - @ChallengeTokenHash | NVARCHAR(128)         | INPUT  | Hash of opaque challenge token
      - @ExpiresOn          | DATETIME2(0)          | INPUT  | UTC expiration timestamp
      - @CreatedByIp        | NVARCHAR(45) NULL     | INPUT  | Client IP address
      - @CorrelationId      | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @CreatedBy          | NVARCHAR(100)         | INPUT  | Acting username/system
      - @OtpId              | BIGINT OUTPUT         | OUTPUT | Newly created OtpId
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.UserOtps (Update, Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_Otp_Create
    @UserId             INT,
    @Purpose            VARCHAR(20),
    @Channel            VARCHAR(10),
    @OtpHash            NVARCHAR(128),
    @ChallengeTokenHash NVARCHAR(128),
    @ExpiresOn          DATETIME2(0),
    @CreatedByIp        NVARCHAR(45) = NULL,
    @CorrelationId      UNIQUEIDENTIFIER = NULL,
    @CreatedBy          NVARCHAR(100) = N'SYSTEM',
    @OtpId              BIGINT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    BEGIN TRY
        BEGIN TRANSACTION;

        UPDATE CMS.UserOtps
        SET active        = 0,
            isDeleted     = 1,
            updatedBy     = @CreatedBy,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = N'Superseded by new OTP challenge'
        WHERE UserId = @UserId
          AND Purpose = @Purpose
          AND VerifiedOn IS NULL
          AND isDeleted = 0;

        INSERT INTO CMS.UserOtps (
            TenantId,
            UserId, Purpose, Channel, OtpHash, ChallengeTokenHash,
            Attempts, MaxAttempts, ResendCount, ExpiresOn, CreatedByIp,
            createdBy, createdAt, logs, correlationId
        )
        VALUES (
            @TenantId,
            @UserId, @Purpose, @Channel, @OtpHash, @ChallengeTokenHash,
            0, 5, 0, @ExpiresOn, @CreatedByIp,
            @CreatedBy, @Now, N'OTP challenge issued', @CorrelationId
        );

        SET @OtpId = SCOPE_IDENTITY();
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_Otp_Verify
      Purpose        : Validates OTP challenge expiry, attempt limit (max 5),
                       and hash match; marks verified or increments Attempts.
   2. Parameters     :
      - @ChallengeTokenHash | NVARCHAR(128)         | INPUT  | Challenge token hash
      - @OtpHash            | NVARCHAR(128)         | INPUT  | Submitted OTP hash
      - @Purpose            | VARCHAR(20)           | INPUT  | TwoFactor or PasswordReset
      - @CorrelationId      | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @UpdatedBy          | NVARCHAR(100)         | INPUT  | Acting username/system
      - @UserId             | INT OUTPUT            | OUTPUT | Owning UserId if found
      - @IsValid            | BIT OUTPUT            | OUTPUT | 1=Verified, 0=Rejected
      - @RemainingAttempts  | TINYINT OUTPUT        | OUTPUT | Attempts left before lock
      - @FailureCode        | VARCHAR(30) OUTPUT    | OUTPUT | OTP_INVALID / OTP_EXPIRED / OTP_ATTEMPTS_EXCEEDED
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.UserOtps (Read, Update)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_Otp_Verify
    @ChallengeTokenHash NVARCHAR(128),
    @OtpHash            NVARCHAR(128),
    @Purpose            VARCHAR(20) = 'TwoFactor',
    @CorrelationId      UNIQUEIDENTIFIER = NULL,
    @UpdatedBy          NVARCHAR(100) = N'SYSTEM',
    @UserId             INT OUTPUT,
    @IsValid            BIT OUTPUT,
    @RemainingAttempts  TINYINT OUTPUT,
    @FailureCode        VARCHAR(30) OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    DECLARE @ExplicitTenantId INT = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT));
    IF @ExplicitTenantId IS NULL
    BEGIN
        EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
        SELECT TOP (1) @ExplicitTenantId = o.TenantId
        FROM CMS.UserOtps o
        WHERE o.ChallengeTokenHash = @ChallengeTokenHash
          AND o.Purpose = @Purpose
          AND o.isDeleted = 0;
    END

    SET @TenantId = COALESCE(@ExplicitTenantId, 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @OtpId BIGINT;
    DECLARE @StoredHash NVARCHAR(128);
    DECLARE @Attempts TINYINT;
    DECLARE @MaxAttempts TINYINT;
    DECLARE @ExpiresOn DATETIME2(0);

    SET @UserId = NULL;
    SET @IsValid = 0;
    SET @RemainingAttempts = 0;
    SET @FailureCode = 'OTP_INVALID';

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @OtpId       = o.OtpId,
            @UserId      = o.UserId,
            @StoredHash  = o.OtpHash,
            @Attempts    = o.Attempts,
            @MaxAttempts = o.MaxAttempts,
            @ExpiresOn   = o.ExpiresOn
        FROM CMS.UserOtps o WITH (UPDLOCK, HOLDLOCK)
        WHERE o.ChallengeTokenHash = @ChallengeTokenHash
          AND o.Purpose = @Purpose
          AND o.VerifiedOn IS NULL
          AND o.isDeleted = 0
          AND o.active = 1;

        IF @OtpId IS NULL
        BEGIN
            COMMIT TRANSACTION;
            RETURN;
        END

        IF @ExpiresOn <= @Now
        BEGIN
            SET @FailureCode = 'OTP_EXPIRED';
            COMMIT TRANSACTION;
            RETURN;
        END

        IF @Attempts >= @MaxAttempts
        BEGIN
            SET @FailureCode = 'OTP_ATTEMPTS_EXCEEDED';
            COMMIT TRANSACTION;
            RETURN;
        END

        IF @StoredHash = @OtpHash
        BEGIN
            UPDATE CMS.UserOtps
            SET VerifiedOn    = @Now,
                updatedBy     = @UpdatedBy,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = N'OTP verified successfully'
            WHERE OtpId = @OtpId;

            SET @IsValid = 1;
            SET @RemainingAttempts = @MaxAttempts - @Attempts;
            SET @FailureCode = NULL;
        END
        ELSE
        BEGIN
            DECLARE @NewAttempts TINYINT = @Attempts + 1;

            UPDATE CMS.UserOtps
            SET Attempts      = @NewAttempts,
                active        = CASE WHEN @NewAttempts >= @MaxAttempts THEN 0 ELSE active END,
                updatedBy     = @UpdatedBy,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = N'Invalid OTP attempt recorded'
            WHERE OtpId = @OtpId;

            SET @RemainingAttempts = @MaxAttempts - @NewAttempts;
            SET @FailureCode = CASE WHEN @NewAttempts >= @MaxAttempts THEN 'OTP_ATTEMPTS_EXCEEDED' ELSE 'OTP_INVALID' END;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_Otp_Resend
      Purpose        : Enforces 60-second resend cooldown and max 3 resends
                       per challenge, replacing OTP/challenge hashes and TTL.
   2. Parameters     :
      - @ChallengeTokenHash    | NVARCHAR(128)         | INPUT  | Current challenge token hash
      - @NewChallengeTokenHash | NVARCHAR(128)         | INPUT  | New challenge token hash
      - @NewOtpHash            | NVARCHAR(128)         | INPUT  | New OTP hash
      - @NewExpiresOn          | DATETIME2(0)          | INPUT  | Refreshed expiry UTC
      - @CooldownSeconds       | INT = 60              | INPUT  | Minimum seconds between resends
      - @MaxResends            | TINYINT = 3           | INPUT  | Maximum allowed resends
      - @CorrelationId         | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @UpdatedBy             | NVARCHAR(100)         | INPUT  | Acting username/system
      - @UserId                | INT OUTPUT            | OUTPUT | Owning UserId
      - @Channel               | VARCHAR(10) OUTPUT    | OUTPUT | Delivery channel (Email/Sms)
      - @ResendStatus          | VARCHAR(30) OUTPUT    | OUTPUT | OK / INVALID / EXPIRED / COOLDOWN / RESEND_LIMIT_EXCEEDED
      - @RetryAfterSeconds     | INT OUTPUT            | OUTPUT | Remaining cooldown seconds
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.UserOtps (Read, Update)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_Otp_Resend
    @ChallengeTokenHash    NVARCHAR(128),
    @NewChallengeTokenHash NVARCHAR(128),
    @NewOtpHash            NVARCHAR(128),
    @NewExpiresOn          DATETIME2(0),
    @CooldownSeconds       INT = 60,
    @MaxResends            TINYINT = 3,
    @CorrelationId         UNIQUEIDENTIFIER = NULL,
    @UpdatedBy             NVARCHAR(100) = N'SYSTEM',
    @UserId                INT OUTPUT,
    @Channel               VARCHAR(10) OUTPUT,
    @ResendStatus          VARCHAR(30) OUTPUT,
    @RetryAfterSeconds     INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    DECLARE @ExplicitTenantId INT = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT));
    IF @ExplicitTenantId IS NULL
    BEGIN
        EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
        SELECT TOP (1) @ExplicitTenantId = o.TenantId
        FROM CMS.UserOtps o
        WHERE o.ChallengeTokenHash = @ChallengeTokenHash
          AND o.isDeleted = 0;
    END

    SET @TenantId = COALESCE(@ExplicitTenantId, 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @OtpId BIGINT;
    DECLARE @ExpiresOn DATETIME2(0);
    DECLARE @ResendCount TINYINT;
    DECLARE @LastSentAt DATETIME2(0);
    DECLARE @Elapsed INT;

    SET @UserId = NULL;
    SET @Channel = NULL;
    SET @ResendStatus = 'INVALID';
    SET @RetryAfterSeconds = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @OtpId       = o.OtpId,
            @UserId      = o.UserId,
            @Channel     = o.Channel,
            @ExpiresOn   = o.ExpiresOn,
            @ResendCount = o.ResendCount,
            @LastSentAt  = COALESCE(o.updatedAt, o.createdAt)
        FROM CMS.UserOtps o WITH (UPDLOCK, HOLDLOCK)
        WHERE o.ChallengeTokenHash = @ChallengeTokenHash
          AND o.VerifiedOn IS NULL
          AND o.isDeleted = 0
          AND o.active = 1;

        IF @OtpId IS NULL
        BEGIN
            COMMIT TRANSACTION;
            RETURN;
        END

        IF @ExpiresOn <= @Now
        BEGIN
            SET @ResendStatus = 'EXPIRED';
            COMMIT TRANSACTION;
            RETURN;
        END

        IF @ResendCount >= @MaxResends
        BEGIN
            SET @ResendStatus = 'RESEND_LIMIT_EXCEEDED';
            COMMIT TRANSACTION;
            RETURN;
        END

        SET @Elapsed = DATEDIFF(SECOND, @LastSentAt, @Now);
        IF @Elapsed < @CooldownSeconds
        BEGIN
            SET @ResendStatus = 'COOLDOWN';
            SET @RetryAfterSeconds = @CooldownSeconds - @Elapsed;
            COMMIT TRANSACTION;
            RETURN;
        END

        UPDATE CMS.UserOtps
        SET ChallengeTokenHash = @NewChallengeTokenHash,
            OtpHash            = @NewOtpHash,
            ExpiresOn          = @NewExpiresOn,
            ResendCount        = @ResendCount + 1,
            Attempts           = 0,
            updatedBy          = @UpdatedBy,
            updatedAt          = @Now,
            correlationId      = @CorrelationId,
            logs               = N'OTP challenge resent'
        WHERE OtpId = @OtpId;

        SET @ResendStatus = 'OK';
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_Session_Revoke
      Purpose        : Revokes a single refresh token session (by hash or ID)
                       or revokes all active sessions for a user and rotates
                       SecurityStamp for instant JWT invalidation (FR-AUTH-02/08).
   2. Parameters     :
      - @UserId           | INT                   | INPUT | Target UserId
      - @TokenHash        | NVARCHAR(128) NULL    | INPUT | Current refresh token hash
      - @RefreshTokenId   | BIGINT NULL           | INPUT | Specific session ID to revoke
      - @RevokeAll        | BIT = 0               | INPUT | 1=Revoke all sessions & rotate SecurityStamp
      - @RevokedReason    | VARCHAR(30)           | INPUT | Logout / LogoutAll / AdminRevoked
      - @RequestingUserId | INT                   | INPUT | Authenticated caller UserId
      - @RequestingRole   | VARCHAR(10)           | INPUT | Authenticated caller RoleCode
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Acting username
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.RefreshTokens (Update)
      - CMS.Users (Update SecurityStamp on LogoutAll)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_Session_Revoke
    @UserId           INT,
    @TokenHash        NVARCHAR(128) = NULL,
    @RefreshTokenId   BIGINT = NULL,
    @RevokeAll        BIT = 0,
    @RevokedReason    VARCHAR(30) = 'Logout',
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10),
    @CorrelationId    UNIQUEIDENTIFIER = NULL,
    @ActingUserName   NVARCHAR(100) = N'SYSTEM',
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @RequestingRole <> 'SA' AND @UserId <> @RequestingUserId
        THROW 50003, 'Forbidden: cannot revoke sessions belonging to another user.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @EffectiveReason VARCHAR(30) = CASE
        WHEN @RevokeAll = 1 AND @RevokedReason = 'Logout' THEN 'LogoutAll'
        ELSE @RevokedReason
    END;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @RevokeAll = 1
        BEGIN
            UPDATE CMS.RefreshTokens
            SET RevokedOn     = @Now,
                RevokedReason = @EffectiveReason,
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = N'All active sessions revoked'
            WHERE UserId = @UserId
              AND RevokedOn IS NULL
              AND isDeleted = 0;

            UPDATE CMS.Users
            SET SecurityStamp = NEWID(),
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = N'SecurityStamp rotated on logout-all'
            WHERE UserId = @UserId
              AND isDeleted = 0;
        END
        ELSE
        BEGIN
            UPDATE CMS.RefreshTokens
            SET RevokedOn     = @Now,
                RevokedReason = @EffectiveReason,
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = N'Session revoked'
            WHERE UserId = @UserId
              AND RevokedOn IS NULL
              AND isDeleted = 0
              AND (
                  (@RefreshTokenId IS NOT NULL AND RefreshTokenId = @RefreshTokenId)
                  OR (@TokenHash IS NOT NULL AND TokenHash = @TokenHash)
              );

            IF @@ROWCOUNT = 0 AND @RefreshTokenId IS NOT NULL
                THROW 50001, 'Active session not found.', 1;
        END

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'RefreshTokens', CONVERT(NVARCHAR(50), @UserId), 'Update',
            NULL,
            CONCAT(N'{"revokeAll":', CASE WHEN @RevokeAll = 1 THEN N'true' ELSE N'false' END, N',"reason":"', @EffectiveReason, N'"}'),
            @RequestingUserId, @CorrelationId, @Now, @ActingUserName, @Now,
            N'Session revocation executed'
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
   1. Procedure Name : CMS.usp_AUTH_Session_ListByUser
      Purpose        : Returns paged active (unrevoked, unexpired) refresh token
                       sessions for a user (GET /users/{id}/sessions).
   2. Parameters     :
      - @UserId           | INT         | INPUT  | Target UserId
      - @RequestingUserId | INT         | INPUT  | Authenticated caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT  | Authenticated caller RoleCode
      - @PageNo           | INT = 1     | INPUT  | 1-based page number
      - @PageSize         | INT = 20    | INPUT  | Page size
      - @TotalCount       | INT OUTPUT  | OUTPUT | Total active sessions count
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.RefreshTokens (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_Session_ListByUser
    @UserId           INT,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10),
    @PageNo           INT = 1,
    @PageSize         INT = 20,
    @TotalCount       INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @RequestingRole <> 'SA' AND @UserId <> @RequestingUserId
        THROW 50003, 'Forbidden: cannot view sessions belonging to another user.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    IF @PageNo < 1 SET @PageNo = 1;
    IF @PageSize < 1 OR @PageSize > 100 SET @PageSize = 20;

    SELECT @TotalCount = COUNT(1)
    FROM CMS.RefreshTokens rt
    WHERE rt.UserId = @UserId
      AND rt.RevokedOn IS NULL
      AND rt.ExpiresOn > @Now
      AND rt.isDeleted = 0;

    SELECT
        rt.RefreshTokenId,
        rt.TokenFamilyId,
        rt.CreatedByIp,
        rt.createdAt AS IssuedOn,
        rt.ExpiresOn
    FROM CMS.RefreshTokens rt
    WHERE rt.UserId = @UserId
      AND rt.RevokedOn IS NULL
      AND rt.ExpiresOn > @Now
      AND rt.isDeleted = 0
    ORDER BY rt.createdAt DESC, rt.RefreshTokenId DESC
    OFFSET (@PageNo - 1) * @PageSize ROWS
    FETCH NEXT @PageSize ROWS ONLY;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_LoginHistory_ListByUser
      Purpose        : Returns paged authentication history from CMS.LoginAudit
                       for a user (GET /users/{id}/login-history).
   2. Parameters     :
      - @UserId           | INT         | INPUT  | Target UserId
      - @RequestingUserId | INT         | INPUT  | Authenticated caller UserId
      - @RequestingRole   | VARCHAR(10) | INPUT  | Authenticated caller RoleCode
      - @PageNo           | INT = 1     | INPUT  | 1-based page number
      - @PageSize         | INT = 20    | INPUT  | Page size
      - @TotalCount       | INT OUTPUT  | OUTPUT | Total login audit entries
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.LoginAudit (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_LoginHistory_ListByUser
    @UserId           INT,
    @RequestingUserId INT,
    @RequestingRole   VARCHAR(10),
    @PageNo           INT = 1,
    @PageSize         INT = 20,
    @TotalCount       INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @RequestingRole <> 'SA' AND @UserId <> @RequestingUserId
        THROW 50003, 'Forbidden: cannot view login history belonging to another user.', 1;

    IF @PageNo < 1 SET @PageNo = 1;
    IF @PageSize < 1 OR @PageSize > 100 SET @PageSize = 20;

    SELECT @TotalCount = COUNT(1)
    FROM CMS.LoginAudit la
    WHERE la.UserId = @UserId;

    SELECT
        la.LoginAuditId,
        la.UserNameTried,
        la.Success,
        la.FailureReason,
        la.IpAddress,
        la.UserAgent,
        la.AttemptedOn
    FROM CMS.LoginAudit la
    WHERE la.UserId = @UserId
    ORDER BY la.AttemptedOn DESC, la.LoginAuditId DESC
    OFFSET (@PageNo - 1) * @PageSize ROWS
    FETCH NEXT @PageSize ROWS ONLY;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_User_GetProfile
      Purpose        : Returns the authenticated user's profile, roles,
                       effective permissions, and linked parent wards for
                       GET /auth/me.
   2. Parameters     :
      - @UserId | INT | INPUT | Authenticated UserId from JWT sub claim
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Users (Read)
      - CMS.Employees (Read)
      - CMS.Students (Read)
      - CMS.Guardians (Read)
      - CMS.StudentGuardians (Read)
      - CMS.Programs (Read)
      - CMS.UserRoles (Read)
      - CMS.Roles (Read)
      - CMS.RolePermissions (Read)
      - CMS.Permissions (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_User_GetProfile
    @UserId INT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    DECLARE @ExplicitTenantId INT = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT));
    IF @ExplicitTenantId IS NULL
    BEGIN
        EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
        SELECT TOP (1) @ExplicitTenantId = u.TenantId
        FROM CMS.Users u
        WHERE u.UserId = @UserId AND u.isDeleted = 0;
    END

    SET @TenantId = COALESCE(@ExplicitTenantId, 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    -- Resultset 1: User profile + resolved display name + tenant slug
    SELECT
        u.UserId,
        u.TenantId,
        t.Slug AS TenantSlug,
        u.UserName,
        u.Email,
        u.MustChangePassword,
        u.TwoFactorEnabled,
        u.IsActive,
        u.SecurityStamp,
        u.LinkedEntityType,
        u.LinkedEntityId,
        u.LastLoginOn,
        CASE
            WHEN u.LinkedEntityType = 'Employee' THEN CONCAT(e.FirstName, N' ', e.LastName)
            WHEN u.LinkedEntityType = 'Student'  THEN CONCAT(s.FirstName, N' ', s.LastName)
            WHEN u.LinkedEntityType = 'Guardian' THEN g.Name
            ELSE u.UserName
        END AS DisplayName
    FROM CMS.Users u
    LEFT JOIN CMS.Tenants t   ON t.TenantId = u.TenantId AND t.isDeleted = 0
    LEFT JOIN CMS.Employees e ON u.LinkedEntityType = 'Employee' AND e.EmployeeId = u.LinkedEntityId AND e.isDeleted = 0
    LEFT JOIN CMS.Students s  ON u.LinkedEntityType = 'Student'  AND s.StudentId  = u.LinkedEntityId AND s.isDeleted = 0
    LEFT JOIN CMS.Guardians g ON u.LinkedEntityType = 'Guardian' AND g.GuardianId = u.LinkedEntityId AND g.isDeleted = 0
    WHERE u.UserId = @UserId
      AND u.TenantId = @TenantId
      AND u.isDeleted = 0;

    -- Resultset 2: Assigned active roles
    SELECT
        r.RoleId,
        r.RoleCode,
        r.RoleName
    FROM CMS.UserRoles ur
    JOIN CMS.Roles r ON r.RoleId = ur.RoleId
    WHERE ur.UserId = @UserId
      AND ur.isDeleted = 0 AND ur.active = 1
      AND r.isDeleted = 0 AND r.active = 1;

    -- Resultset 3: Effective permissions
    SELECT DISTINCT
        p.PermissionId,
        p.Code,
        p.Module
    FROM CMS.UserRoles ur
    JOIN CMS.Roles r ON r.RoleId = ur.RoleId
    JOIN CMS.RolePermissions rp ON rp.RoleId = r.RoleId
    JOIN CMS.Permissions p ON p.PermissionId = rp.PermissionId
    WHERE ur.UserId = @UserId
      AND ur.isDeleted = 0 AND ur.active = 1
      AND r.isDeleted = 0 AND r.active = 1
      AND rp.isDeleted = 0 AND rp.active = 1
      AND p.isDeleted = 0 AND p.active = 1;

    -- Resultset 4: Linked wards (populated for Guardian/Parent users)
    SELECT
        s.StudentId,
        s.EnrolmentNo,
        s.FirstName,
        s.LastName,
        pr.Code AS ProgramCode,
        pr.Name AS ProgramName,
        s.CurrentSemesterNo,
        sg.IsPrimary
    FROM CMS.Guardians g
    JOIN CMS.StudentGuardians sg ON sg.GuardianId = g.GuardianId AND sg.isDeleted = 0 AND sg.active = 1
    JOIN CMS.Students s ON s.StudentId = sg.StudentId AND s.isDeleted = 0 AND s.active = 1
    JOIN CMS.Programs pr ON pr.ProgramId = s.ProgramId
    WHERE g.UserId = @UserId
      AND g.isDeleted = 0 AND g.active = 1;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_Password_ResetOrChange
      Purpose        : Handles forgot-password token creation, single-use
                       reset-by-token completion, and authenticated password
                       changes while rotating SecurityStamp and revoking tokens.
   2. Parameters     :
      - @Action          | VARCHAR(20)           | INPUT  | ForgotInit / ResetByToken / ChangeOwn
      - @UserId          | INT NULL              | INPUT  | Required for ChangeOwn
      - @EmailOrUserName | NVARCHAR(200) NULL    | INPUT  | Required for ForgotInit
      - @TokenHash       | NVARCHAR(128) NULL    | INPUT  | Reset token hash (ForgotInit / ResetByToken)
      - @ExpiresOn       | DATETIME2(0) NULL     | INPUT  | Reset token UTC expiry (ForgotInit)
      - @NewPasswordHash | NVARCHAR(255) NULL    | INPUT  | New PBKDF2 hash (ResetByToken / ChangeOwn)
      - @CorrelationId   | UNIQUEIDENTIFIER NULL | INPUT  | API trace correlation ID
      - @ActingUserName  | NVARCHAR(100)         | INPUT  | Acting username/system
      - @OutUserId       | INT OUTPUT            | OUTPUT | Resolved target UserId
      - @IsSuccess       | BIT OUTPUT            | OUTPUT | 1=Completed, 0=Invalid/expired token
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Users (Read, Update)
      - CMS.PasswordResetTokens (Read, Insert, Update)
      - CMS.RefreshTokens (Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_Password_ResetOrChange
    @Action          VARCHAR(20),
    @UserId          INT = NULL,
    @EmailOrUserName NVARCHAR(200) = NULL,
    @TokenHash       NVARCHAR(128) = NULL,
    @ExpiresOn       DATETIME2(0) = NULL,
    @NewPasswordHash NVARCHAR(255) = NULL,
    @CorrelationId   UNIQUEIDENTIFIER = NULL,
    @ActingUserName  NVARCHAR(100) = N'SYSTEM',
    @OutUserId       INT OUTPUT,
    @IsSuccess       BIT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    DECLARE @ExplicitTenantId INT = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT));
    IF @ExplicitTenantId IS NULL AND @Action = 'ResetByToken' AND @TokenHash IS NOT NULL
    BEGIN
        EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
        SELECT TOP (1) @ExplicitTenantId = prt.TenantId
        FROM CMS.PasswordResetTokens prt
        WHERE prt.TokenHash = @TokenHash AND prt.isDeleted = 0;
    END

    SET @TenantId = COALESCE(@ExplicitTenantId, 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    SET @OutUserId = NULL;
    SET @IsSuccess = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @Action = 'ForgotInit'
        BEGIN
            SELECT TOP (1) @OutUserId = u.UserId
            FROM CMS.Users u
            WHERE u.TenantId = @TenantId
              AND (u.UserName = @EmailOrUserName OR (u.Email IS NOT NULL AND u.Email = @EmailOrUserName))
              AND u.isDeleted = 0
              AND u.IsActive = 1
              AND u.active = 1;

            IF @OutUserId IS NOT NULL
            BEGIN
                UPDATE CMS.PasswordResetTokens
                SET active        = 0,
                    isDeleted     = 1,
                    updatedBy     = @ActingUserName,
                    updatedAt     = @Now,
                    correlationId = @CorrelationId,
                    logs          = N'Superseded by new password reset token'
                WHERE UserId = @OutUserId
                  AND UsedOn IS NULL
                  AND isDeleted = 0;

                INSERT INTO CMS.PasswordResetTokens (
                    TenantId,
                    UserId, TokenHash, ExpiresOn, createdBy, createdAt, logs, correlationId
                )
                VALUES (
                    @TenantId,
                    @OutUserId, @TokenHash, @ExpiresOn, @ActingUserName, @Now,
                    N'Password reset token issued', @CorrelationId
                );
            END

            -- Uniform success even when user not found to prevent account enumeration
            SET @IsSuccess = 1;
            COMMIT TRANSACTION;
            RETURN;
        END

        IF @Action = 'ResetByToken'
        BEGIN
            DECLARE @ResetTokenId BIGINT;
            DECLARE @TokenUserId INT;
            DECLARE @TokenExpires DATETIME2(0);

            SELECT
                @ResetTokenId = prt.TokenId,
                @TokenUserId  = prt.UserId,
                @TokenExpires = prt.ExpiresOn
            FROM CMS.PasswordResetTokens prt WITH (UPDLOCK, HOLDLOCK)
            WHERE prt.TokenHash = @TokenHash
              AND prt.UsedOn IS NULL
              AND prt.isDeleted = 0
              AND prt.active = 1;

            IF @ResetTokenId IS NULL OR @TokenExpires <= @Now
            BEGIN
                COMMIT TRANSACTION;
                RETURN;
            END

            UPDATE CMS.PasswordResetTokens
            SET UsedOn        = @Now,
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = N'Password reset token consumed'
            WHERE TokenId = @ResetTokenId;

            SET @UserId = @TokenUserId;
        END
        ELSE IF @Action <> 'ChangeOwn' OR @UserId IS NULL
        BEGIN
            THROW 50004, 'Invalid password action or missing UserId.', 1;
        END

        IF @NewPasswordHash IS NULL OR LEN(@NewPasswordHash) = 0
            THROW 50004, 'NewPasswordHash is required.', 1;

        UPDATE CMS.Users
        SET PasswordHash       = @NewPasswordHash,
            IssuedTempPassword = NULL,
            MustChangePassword = 0,
            FailedAttempts     = 0,
            LockoutUntil       = NULL,
            SecurityStamp      = NEWID(),
            updatedBy          = @ActingUserName,
            updatedAt          = @Now,
            correlationId      = @CorrelationId,
            logs               = CONCAT(N'Password updated via ', @Action)
        WHERE UserId = @UserId
          AND isDeleted = 0;

        IF @@ROWCOUNT = 0
            THROW 50001, 'Target user not found.', 1;

        UPDATE CMS.RefreshTokens
        SET RevokedOn     = @Now,
            RevokedReason = 'PasswordChanged',
            updatedBy     = @ActingUserName,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = N'Revoked on password change'
        WHERE UserId = @UserId
          AND RevokedOn IS NULL
          AND isDeleted = 0;

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Users', CONVERT(NVARCHAR(50), @UserId), 'Update',
            NULL, CONCAT(N'{"passwordChangedVia":"', @Action, N'"}'), @UserId,
            @CorrelationId, @Now, @ActingUserName, @Now,
            N'Password updated and active tokens invalidated'
        );

        SET @OutUserId = @UserId;
        SET @IsSuccess = 1;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_User_Search
      Purpose        : Returns paged user search (GET /users) or single user
                       detail with assigned roles (GET /users/{id}).
   2. Parameters     :
      - @UserId     | INT NULL           | INPUT  | Optional single-user detail lookup
      - @Search     | NVARCHAR(100) NULL | INPUT  | Username or Email filter
      - @RoleId     | INT NULL           | INPUT  | Filter by assigned RoleId
      - @IsActive   | BIT NULL           | INPUT  | Filter by IsActive status
      - @IsLocked   | BIT NULL           | INPUT  | 1=currently locked, 0=unlocked
      - @PageNo     | INT = 1            | INPUT  | 1-based page number
      - @PageSize   | INT = 20           | INPUT  | Page size (1..100)
      - @SortBy     | NVARCHAR(50)       | INPUT  | Allow-listed sort column
      - @SortDir    | VARCHAR(4)         | INPUT  | ASC or DESC
      - @TotalCount | INT OUTPUT         | OUTPUT | Total matching records
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Users (Read)
      - CMS.UserRoles (Read)
      - CMS.Roles (Read)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_User_Search
    @UserId     INT = NULL,
    @Search     NVARCHAR(100) = NULL,
    @RoleId     INT = NULL,
    @RoleCode   VARCHAR(10) = NULL,
    @IsActive   BIT = NULL,
    @IsLocked   BIT = NULL,
    @PageNo     INT = 1,
    @PageSize   INT = 20,
    @SortBy     NVARCHAR(50) = N'UserId',
    @SortDir    VARCHAR(4) = 'ASC',
    @TotalCount INT OUTPUT,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    IF @UserId IS NOT NULL
    BEGIN
        SELECT
            u.UserId,
            u.UserName,
            u.Email,
            u.MustChangePassword,
            u.FailedAttempts,
            u.LockoutUntil,
            u.IsActive,
            u.TwoFactorEnabled,
            u.LinkedEntityType,
            u.LinkedEntityId,
            u.LastLoginOn,
            u.createdBy,
            u.createdAt,
            u.updatedBy,
            u.updatedAt,
            u.active,
            u.logs,
            u.rowVersion
        FROM CMS.Users u
        WHERE u.UserId = @UserId
          AND u.isDeleted = 0;

        SELECT
            r.RoleId,
            r.RoleCode,
            r.RoleName
        FROM CMS.UserRoles ur
        JOIN CMS.Roles r ON r.RoleId = ur.RoleId
        WHERE ur.UserId = @UserId
          AND ur.isDeleted = 0 AND ur.active = 1
          AND r.isDeleted = 0 AND r.active = 1;

        SET @TotalCount = @@ROWCOUNT;
        RETURN;
    END

    IF @PageNo < 1 SET @PageNo = 1;
    IF @PageSize < 1 OR @PageSize > 200 SET @PageSize = 20;
    IF UPPER(@SortDir) NOT IN ('ASC','DESC') SET @SortDir = 'ASC';
    SET @RoleCode = NULLIF(UPPER(LTRIM(RTRIM(@RoleCode))), '');

    SELECT @TotalCount = COUNT(1)
    FROM CMS.Users u
    LEFT JOIN CMS.Employees e ON u.LinkedEntityType = 'Employee' AND e.EmployeeId = u.LinkedEntityId AND e.isDeleted = 0
    LEFT JOIN CMS.Students st ON u.LinkedEntityType = 'Student' AND st.StudentId = u.LinkedEntityId AND st.isDeleted = 0
    LEFT JOIN CMS.Guardians g ON u.LinkedEntityType = 'Guardian' AND g.GuardianId = u.LinkedEntityId AND g.isDeleted = 0
    WHERE u.isDeleted = 0
      AND (@Search IS NULL OR u.UserName LIKE N'%' + @Search + N'%' OR u.Email LIKE N'%' + @Search + N'%'
           OR CONCAT(e.FirstName, N' ', e.LastName) LIKE N'%' + @Search + N'%'
           OR CONCAT(st.FirstName, N' ', st.LastName) LIKE N'%' + @Search + N'%'
           OR g.Name LIKE N'%' + @Search + N'%')
      AND (@IsActive IS NULL OR u.IsActive = @IsActive)
      AND (
          @IsLocked IS NULL
          OR (@IsLocked = 1 AND u.LockoutUntil IS NOT NULL AND u.LockoutUntil > @Now)
          OR (@IsLocked = 0 AND (u.LockoutUntil IS NULL OR u.LockoutUntil <= @Now))
      )
      AND (
          @RoleId IS NULL
          OR EXISTS (
              SELECT 1 FROM CMS.UserRoles ur
              WHERE ur.UserId = u.UserId AND ur.RoleId = @RoleId AND ur.isDeleted = 0 AND ur.active = 1
          )
      )
      AND (
          @RoleCode IS NULL
          OR EXISTS (
              SELECT 1 FROM CMS.UserRoles ur
              JOIN CMS.Roles r ON r.RoleId = ur.RoleId AND r.isDeleted = 0 AND r.active = 1
              WHERE ur.UserId = u.UserId AND r.RoleCode = @RoleCode AND ur.isDeleted = 0 AND ur.active = 1
          )
      );

    SELECT
        u.UserId,
        u.UserName,
        u.Email,
        u.IssuedTempPassword,
        COALESCE(
            NULLIF(LTRIM(RTRIM(CONCAT(e.FirstName, N' ', e.LastName))), N''),
            NULLIF(LTRIM(RTRIM(CONCAT(st.FirstName, N' ', st.LastName))), N''),
            NULLIF(LTRIM(RTRIM(g.Name)), N''),
            u.UserName
        ) AS FullName,
        u.IsActive,
        u.TwoFactorEnabled,
        u.MustChangePassword,
        u.FailedAttempts,
        u.LockoutUntil,
        u.LinkedEntityType,
        u.LinkedEntityId,
        u.LastLoginOn,
        (
            SELECT STRING_AGG(CAST(r.RoleCode AS NVARCHAR(20)), N',') WITHIN GROUP (ORDER BY r.RoleCode)
            FROM CMS.UserRoles ur
            JOIN CMS.Roles r ON r.RoleId = ur.RoleId AND r.isDeleted = 0 AND r.active = 1
            WHERE ur.UserId = u.UserId AND ur.isDeleted = 0 AND ur.active = 1
        ) AS RolesSummary,
        u.createdAt,
        u.rowVersion
    FROM CMS.Users u
    LEFT JOIN CMS.Employees e ON u.LinkedEntityType = 'Employee' AND e.EmployeeId = u.LinkedEntityId AND e.isDeleted = 0
    LEFT JOIN CMS.Students st ON u.LinkedEntityType = 'Student' AND st.StudentId = u.LinkedEntityId AND st.isDeleted = 0
    LEFT JOIN CMS.Guardians g ON u.LinkedEntityType = 'Guardian' AND g.GuardianId = u.LinkedEntityId AND g.isDeleted = 0
    WHERE u.isDeleted = 0
      AND (@Search IS NULL OR u.UserName LIKE N'%' + @Search + N'%' OR u.Email LIKE N'%' + @Search + N'%'
           OR CONCAT(e.FirstName, N' ', e.LastName) LIKE N'%' + @Search + N'%'
           OR CONCAT(st.FirstName, N' ', st.LastName) LIKE N'%' + @Search + N'%'
           OR g.Name LIKE N'%' + @Search + N'%')
      AND (@IsActive IS NULL OR u.IsActive = @IsActive)
      AND (
          @IsLocked IS NULL
          OR (@IsLocked = 1 AND u.LockoutUntil IS NOT NULL AND u.LockoutUntil > @Now)
          OR (@IsLocked = 0 AND (u.LockoutUntil IS NULL OR u.LockoutUntil <= @Now))
      )
      AND (
          @RoleId IS NULL
          OR EXISTS (
              SELECT 1 FROM CMS.UserRoles ur
              WHERE ur.UserId = u.UserId AND ur.RoleId = @RoleId AND ur.isDeleted = 0 AND ur.active = 1
          )
      )
      AND (
          @RoleCode IS NULL
          OR EXISTS (
              SELECT 1 FROM CMS.UserRoles ur
              JOIN CMS.Roles r ON r.RoleId = ur.RoleId AND r.isDeleted = 0 AND r.active = 1
              WHERE ur.UserId = u.UserId AND r.RoleCode = @RoleCode AND ur.isDeleted = 0 AND ur.active = 1
          )
      )
    ORDER BY
        CASE WHEN @SortBy = N'UserName'    AND @SortDir = 'ASC'  THEN u.UserName END ASC,
        CASE WHEN @SortBy = N'UserName'    AND @SortDir = 'DESC' THEN u.UserName END DESC,
        CASE WHEN @SortBy = N'Email'       AND @SortDir = 'ASC'  THEN u.Email END ASC,
        CASE WHEN @SortBy = N'Email'       AND @SortDir = 'DESC' THEN u.Email END DESC,
        CASE WHEN @SortBy = N'LastLoginOn' AND @SortDir = 'ASC'  THEN u.LastLoginOn END ASC,
        CASE WHEN @SortBy = N'LastLoginOn' AND @SortDir = 'DESC' THEN u.LastLoginOn END DESC,
        CASE WHEN @SortBy = N'UserId'      AND @SortDir = 'DESC' THEN u.UserId END DESC,
        u.UserId ASC
    OFFSET (@PageNo - 1) * @PageSize ROWS
    FETCH NEXT @PageSize ROWS ONLY;
END;
GO

/* ============================================================================
   1. Procedure Name : CMS.usp_AUTH_User_Upsert
      Purpose        : Creates a new user (with MustChangePassword = 1) or
                       updates an existing user (with RowVersion check), syncs
                       UserRoles from TVP, rotates SecurityStamp, and logs AuditLog.
   2. Parameters     :
      - @UserId           | INT NULL OUTPUT        | IN/OUT | NULL=Insert, >0=Update
      - @UserName         | NVARCHAR(100)          | INPUT  | Unique login username
      - @Email            | NVARCHAR(200) NULL     | INPUT  | User email
      - @PasswordHash     | NVARCHAR(255) NULL     | INPUT  | Required on insert
      - @TwoFactorEnabled | BIT = 0                | INPUT  | 2FA toggle
      - @LinkedEntityType | VARCHAR(20) NULL       | INPUT  | Student/Employee/Guardian
      - @LinkedEntityId   | INT NULL               | INPUT  | Linked entity PK
      - @RoleIds          | CMS.IdListType TVP     | INPUT  | Assigned RoleId set
      - @RowVer           | BINARY(8) NULL         | INPUT  | Required on update
      - @RequestingUserId | INT                    | INPUT  | Admin UserId
      - @ActingUserName   | NVARCHAR(100)          | INPUT  | Admin username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL  | INPUT  | API trace correlation ID
      - @Logs             | NVARCHAR(MAX) NULL     | INPUT  | Optional change note
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Users (Read, Insert, Update)
      - CMS.UserRoles (Read, Insert, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_User_Upsert
    @UserId             INT = NULL OUTPUT,
    @UserName           NVARCHAR(100),
    @Email              NVARCHAR(200) = NULL,
    @PasswordHash       NVARCHAR(255) = NULL,
    @TempPasswordPlain  NVARCHAR(255) = NULL,
    @MustChangePassword BIT = 0,
    @TwoFactorEnabled   BIT = 0,
    @LinkedEntityType   VARCHAR(20) = NULL,
    @LinkedEntityId     INT = NULL,
    @RoleIds            CMS.IdListType READONLY,
    @RowVer             BINARY(8) = NULL,
    @RequestingUserId   INT,
    @ActingUserName     NVARCHAR(100),
    @CorrelationId      UNIQUEIDENTIFIER = NULL,
    @Logs               NVARCHAR(MAX) = NULL,
    @TenantId INT = NULL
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
    DECLARE @AuditAction VARCHAR(20);

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @UserId IS NULL
        BEGIN
            IF @PasswordHash IS NULL OR LEN(@PasswordHash) = 0
                THROW 50004, 'PasswordHash is required when creating a user.', 1;

            IF EXISTS (
                SELECT 1 FROM CMS.Users u
                WHERE u.TenantId = @TenantId
                  AND u.isDeleted = 0
                  AND (u.UserName = @UserName OR (@Email IS NOT NULL AND u.Email = @Email))
            )
                THROW 50002, 'A user with the same UserName or Email already exists.', 1;

            INSERT INTO CMS.Users (
                TenantId,
                UserName, Email, PasswordHash, IssuedTempPassword, MustChangePassword, IsActive,
                TwoFactorEnabled, LinkedEntityType, LinkedEntityId,
                createdBy, createdAt, logs, correlationId
            )
            VALUES (
                @TenantId,
                @UserName, @Email, @PasswordHash, NULLIF(@TempPasswordPlain, N''), COALESCE(@MustChangePassword, 0), 1,
                @TwoFactorEnabled, @LinkedEntityType, @LinkedEntityId,
                @ActingUserName, @Now, COALESCE(@Logs, N'User created by admin'), @CorrelationId
            );

            SET @UserId = SCOPE_IDENTITY();
            SET @AuditAction = 'Create';
        END
        ELSE
        BEGIN
            SELECT @OldJson = (
                SELECT UserId, UserName, Email, TwoFactorEnabled, LinkedEntityType, LinkedEntityId, IsActive
                FROM CMS.Users
                WHERE UserId = @UserId AND isDeleted = 0
                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
            );

            IF @OldJson IS NULL
                THROW 50001, 'User not found.', 1;

            IF EXISTS (
                SELECT 1 FROM CMS.Users u
                WHERE u.TenantId = @TenantId AND u.isDeleted = 0 AND u.UserId <> @UserId
                  AND (u.UserName = @UserName OR (@Email IS NOT NULL AND u.Email = @Email))
            )
                THROW 50002, 'Another user with the same UserName or Email already exists.', 1;

            UPDATE CMS.Users
            SET UserName         = @UserName,
                Email            = @Email,
                TwoFactorEnabled = @TwoFactorEnabled,
                LinkedEntityType = COALESCE(@LinkedEntityType, LinkedEntityType),
                LinkedEntityId   = COALESCE(@LinkedEntityId, LinkedEntityId),
                SecurityStamp    = NEWID(),
                updatedBy        = @ActingUserName,
                updatedAt        = @Now,
                logs             = COALESCE(@Logs, N'User profile/roles updated'),
                correlationId    = @CorrelationId
            WHERE UserId = @UserId
              AND isDeleted = 0
              AND (@RowVer IS NULL OR rowVersion = @RowVer);

            IF @@ROWCOUNT = 0
                THROW 50009, 'Concurrency conflict: user record was modified by another process.', 1;

            SET @AuditAction = 'Update';
        END

        -- Validate that every requested RoleId belongs to the active college tenant
        IF EXISTS (
            SELECT 1
            FROM @RoleIds r
            WHERE NOT EXISTS (
                SELECT 1
                FROM CMS.Roles cr
                WHERE cr.RoleId = r.Id
                  AND cr.TenantId = @TenantId
                  AND cr.isDeleted = 0
                  AND cr.active = 1
            )
        )
            THROW 50004, 'AUTH_INVALID_ROLE: One or more roles do not belong to the active college tenant.', 1;

        -- Sync UserRoles (soft-delete removed, reactivate or insert new)
        UPDATE ur
        SET isDeleted     = 1,
            active        = 0,
            updatedBy     = @ActingUserName,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = N'Role unassigned'
        FROM CMS.UserRoles ur
        WHERE ur.UserId = @UserId
          AND ur.isDeleted = 0
          AND NOT EXISTS (SELECT 1 FROM @RoleIds r WHERE r.Id = ur.RoleId);

        UPDATE ur
        SET isDeleted     = 0,
            active        = 1,
            updatedBy     = @ActingUserName,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = N'Role reassigned'
        FROM CMS.UserRoles ur
        JOIN @RoleIds r ON r.Id = ur.RoleId
        WHERE ur.UserId = @UserId
          AND (ur.isDeleted = 1 OR ur.active = 0);

        INSERT INTO CMS.UserRoles (TenantId, UserId, RoleId, createdBy, createdAt, logs, correlationId) SELECT @TenantId, @UserId, r.Id, @ActingUserName, @Now, N'Role assigned', @CorrelationId
        FROM @RoleIds r
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.UserRoles ur WHERE ur.UserId = @UserId AND ur.RoleId = r.Id
        );

        -- Sync FAC/HOD RBAC users into CMS.Employees so they appear in Faculty Directory, Subject Allocations & Timetable
        IF EXISTS (
            SELECT 1
            FROM CMS.UserRoles ur
            JOIN CMS.Roles rl ON rl.RoleId = ur.RoleId AND rl.TenantId = @TenantId AND rl.isDeleted = 0
            WHERE ur.UserId = @UserId AND ur.isDeleted = 0 AND ur.active = 1
              AND rl.RoleCode IN ('FAC', 'HOD')
        )
        BEGIN
            DECLARE @CurLinkType VARCHAR(20), @CurLinkId INT, @UsrName NVARCHAR(100), @UsrMail NVARCHAR(200);
            SELECT @CurLinkType = LinkedEntityType, @CurLinkId = LinkedEntityId, @UsrName = UserName, @UsrMail = Email
            FROM CMS.Users WHERE UserId = @UserId;

            IF @CurLinkType IS NULL OR @CurLinkId IS NULL OR NOT EXISTS (SELECT 1 FROM CMS.Employees WHERE EmployeeId = @CurLinkId AND TenantId = @TenantId AND isDeleted = 0)
            BEGIN
                DECLARE @MatchedEmpId INT = (
                    SELECT TOP (1) e.EmployeeId
                    FROM CMS.Employees e
                    WHERE e.TenantId = @TenantId AND e.isDeleted = 0
                      AND (@UsrMail IS NOT NULL AND e.Email = @UsrMail)
                );

                IF @MatchedEmpId IS NULL
                BEGIN
                    DECLARE @SyncDeptId INT = (SELECT TOP (1) DepartmentId FROM CMS.Departments WHERE TenantId = @TenantId AND isDeleted = 0 ORDER BY DepartmentId ASC);
                    IF @SyncDeptId IS NOT NULL
                    BEGIN
                        DECLARE @IsHod BIT = CASE WHEN EXISTS (
                            SELECT 1 FROM CMS.UserRoles ur JOIN CMS.Roles rl ON rl.RoleId = ur.RoleId
                            WHERE ur.UserId = @UserId AND ur.isDeleted = 0 AND ur.active = 1 AND rl.RoleCode = 'HOD'
                        ) THEN 1 ELSE 0 END;

                        DECLARE @EmpCode NVARCHAR(30) = CONCAT(CASE WHEN @IsHod = 1 THEN N'HOD-' ELSE N'FAC-' END, RIGHT(CONCAT(N'000', @UserId), 4));
                        WHILE EXISTS (SELECT 1 FROM CMS.Employees WHERE EmployeeCode = @EmpCode AND TenantId = @TenantId AND isDeleted = 0)
                            SET @EmpCode = CONCAT(N'EMP-', @UserId, N'-', LEFT(CONVERT(NVARCHAR(36), NEWID()), 4));

                        INSERT INTO CMS.Employees (
                            TenantId, EmployeeCode, FirstName, LastName, Email, Mobile, DOB, Gender,
                            DepartmentId, Designation, JoiningDate, ExperienceYears, EmployeeType, Status,
                            createdBy, createdAt, logs, correlationId
                        )
                        VALUES (
                            @TenantId,
                            @EmpCode,
                            LEFT(LTRIM(RTRIM(@UsrName)), 100),
                            CASE WHEN @IsHod = 1 THEN N'(HOD)' ELSE N'(Faculty)' END,
                            COALESCE(NULLIF(LTRIM(RTRIM(@UsrMail)), N''), CONCAT(@UsrName, N'@campus.local')),
                            N'0000000000',
                            '1990-01-01',
                            'Other',
                            @SyncDeptId,
                            CASE WHEN @IsHod = 1 THEN N'Head of Department' ELSE N'Assistant Professor' END,
                            CAST(@Now AS DATE),
                            0,
                            'Teaching',
                            'Active',
                            @ActingUserName,
                            @Now,
                            N'Auto-synced from RBAC User',
                            @CorrelationId
                        );
                        SET @MatchedEmpId = SCOPE_IDENTITY();

                        DECLARE @SyncYearId INT = (SELECT TOP (1) AcademicYearId FROM CMS.AcademicYears WHERE TenantId = @TenantId AND IsActive = 1 AND isDeleted = 0);
                        IF @SyncYearId IS NOT NULL
                        BEGIN
                            INSERT INTO CMS.LeaveBalances (TenantId, EmployeeId, LeaveTypeId, AcademicYearId, Balance, createdBy, createdAt, logs, correlationId)
                            SELECT @TenantId, @MatchedEmpId, lt.LeaveTypeId, @SyncYearId, lt.AnnualQuota, @ActingUserName, @Now, N'Initial leave balance (RBAC sync)', @CorrelationId
                            FROM CMS.LeaveTypes lt WHERE lt.TenantId = @TenantId AND lt.isDeleted = 0 AND lt.active = 1;
                        END

                        IF @IsHod = 1
                        BEGIN
                            UPDATE CMS.Departments
                            SET HodEmployeeId = @MatchedEmpId, updatedBy = @ActingUserName, updatedAt = @Now
                            WHERE DepartmentId = @SyncDeptId AND HodEmployeeId IS NULL AND isDeleted = 0;
                        END
                    END
                END

                IF @MatchedEmpId IS NOT NULL
                BEGIN
                    UPDATE CMS.Users
                    SET LinkedEntityType = 'Employee', LinkedEntityId = @MatchedEmpId
                    WHERE UserId = @UserId;
                END
            END
        END

        SELECT @NewJson = (
            SELECT UserId, UserName, Email, TwoFactorEnabled, LinkedEntityType, LinkedEntityId, IsActive
            FROM CMS.Users
            WHERE UserId = @UserId
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Users', CONVERT(NVARCHAR(50), @UserId), @AuditAction,
            @OldJson, @NewJson, @RequestingUserId,
            @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(@Logs, CONCAT(N'User ', @AuditAction))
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
   1. Procedure Name : CMS.usp_AUTH_User_AdminAction
      Purpose        : Executes Super Admin user lifecycle actions: Activate,
                       Deactivate (revoking refresh tokens & rotating stamp),
                       Unlock (resetting lockout), or ForceReset password.
   2. Parameters     :
      - @TargetUserId        | INT                   | INPUT | Target UserId
      - @Action              | VARCHAR(20)           | INPUT | Activate/Deactivate/Unlock/ForceReset
      - @NewTempPasswordHash | NVARCHAR(255) NULL    | INPUT | Optional temp hash for ForceReset
      - @RowVer              | BINARY(8) NULL        | INPUT | Optional RowVersion token
      - @RequestingUserId    | INT                   | INPUT | Admin UserId
      - @ActingUserName      | NVARCHAR(100)         | INPUT | Admin username
      - @CorrelationId       | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @Logs                | NVARCHAR(MAX) NULL    | INPUT | Optional admin note
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Users (Read, Update)
      - CMS.RefreshTokens (Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_User_AdminAction
    @TargetUserId        INT,
    @Action              VARCHAR(20),
    @NewTempPasswordHash NVARCHAR(255) = NULL,
    @TempPasswordPlain   NVARCHAR(255) = NULL,
    @RowVer              BINARY(8) = NULL,
    @RequestingUserId    INT,
    @ActingUserName      NVARCHAR(100),
    @CorrelationId       UNIQUEIDENTIFIER = NULL,
    @Logs                NVARCHAR(MAX) = NULL,
    @TenantId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;


    SET @TenantId = COALESCE(@TenantId, TRY_CAST(SESSION_CONTEXT(N'TenantId') AS INT), 1);
    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @TenantId;
    IF @Action NOT IN ('Activate','Deactivate','Unlock','ForceReset','ResetTempPassword')
        THROW 50004, 'Unsupported admin user action.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @OldJson NVARCHAR(MAX);
    DECLARE @NewJson NVARCHAR(MAX);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @OldJson = (
            SELECT UserId, IsActive, active, FailedAttempts, LockoutUntil, MustChangePassword
            FROM CMS.Users
            WHERE UserId = @TargetUserId AND isDeleted = 0
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        IF @OldJson IS NULL
            THROW 50001, 'Target user not found.', 1;

        IF @Action = 'Deactivate'
        BEGIN
            UPDATE CMS.Users
            SET IsActive      = 0,
                active        = 0,
                SecurityStamp = NEWID(),
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = COALESCE(@Logs, N'User deactivated by admin')
            WHERE UserId = @TargetUserId AND isDeleted = 0
              AND (@RowVer IS NULL OR rowVersion = @RowVer);

            IF @@ROWCOUNT = 0
                THROW 50009, 'Concurrency conflict while deactivating user.', 1;

            UPDATE CMS.RefreshTokens
            SET RevokedOn     = @Now,
                RevokedReason = 'UserDeactivated',
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = N'Revoked on user deactivation'
            WHERE UserId = @TargetUserId AND RevokedOn IS NULL AND isDeleted = 0;
        END
        ELSE IF @Action = 'Activate'
        BEGIN
            UPDATE CMS.Users
            SET IsActive      = 1,
                active        = 1,
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = COALESCE(@Logs, N'User activated by admin')
            WHERE UserId = @TargetUserId AND isDeleted = 0
              AND (@RowVer IS NULL OR rowVersion = @RowVer);

            IF @@ROWCOUNT = 0
                THROW 50009, 'Concurrency conflict while activating user.', 1;
        END
        ELSE IF @Action = 'Unlock'
        BEGIN
            UPDATE CMS.Users
            SET FailedAttempts = 0,
                LockoutUntil   = NULL,
                updatedBy      = @ActingUserName,
                updatedAt      = @Now,
                correlationId  = @CorrelationId,
                logs           = COALESCE(@Logs, N'User unlocked by admin')
            WHERE UserId = @TargetUserId AND isDeleted = 0
              AND (@RowVer IS NULL OR rowVersion = @RowVer);

            IF @@ROWCOUNT = 0
                THROW 50009, 'Concurrency conflict while unlocking user.', 1;
        END
        ELSE IF @Action IN ('ForceReset', 'ResetTempPassword')
        BEGIN
            UPDATE CMS.Users
            SET MustChangePassword = CASE WHEN @Action = 'ForceReset' THEN 1 ELSE 0 END,
                PasswordHash       = COALESCE(@NewTempPasswordHash, PasswordHash),
                IssuedTempPassword = COALESCE(NULLIF(@TempPasswordPlain, N''), IssuedTempPassword),
                FailedAttempts     = 0,
                LockoutUntil       = NULL,
                SecurityStamp      = NEWID(),
                updatedBy          = @ActingUserName,
                updatedAt          = @Now,
                correlationId      = @CorrelationId,
                logs               = COALESCE(@Logs, CONCAT(N'Admin ', @Action))
            WHERE UserId = @TargetUserId AND isDeleted = 0
              AND (@RowVer IS NULL OR rowVersion = @RowVer);

            IF @@ROWCOUNT = 0
                THROW 50009, 'Concurrency conflict while updating user password.', 1;

            UPDATE CMS.RefreshTokens
            SET RevokedOn     = @Now,
                RevokedReason = 'AdminRevoked',
                updatedBy     = @ActingUserName,
                updatedAt     = @Now,
                correlationId = @CorrelationId,
                logs          = N'Revoked on admin password reset'
            WHERE UserId = @TargetUserId AND RevokedOn IS NULL AND isDeleted = 0;
        END

        SELECT @NewJson = (
            SELECT UserId, IsActive, active, FailedAttempts, LockoutUntil, MustChangePassword
            FROM CMS.Users
            WHERE UserId = @TargetUserId
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'Users', CONVERT(NVARCHAR(50), @TargetUserId),
            CASE WHEN @Action = 'Deactivate' THEN 'Lock' WHEN @Action = 'Unlock' THEN 'Unlock' ELSE 'Update' END,
            @OldJson, @NewJson, @RequestingUserId,
            @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(@Logs, CONCAT(N'Admin user action: ', @Action))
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
   1. Procedure Name : CMS.usp_AUTH_Role_PermissionsManage
      Purpose        : Lists all RBAC roles, permissions, and mappings (List),
                       or replaces a role's RolePermissions matrix and records
                       an AuditLog entry (UpdateRolePerms).
   2. Parameters     :
      - @Action           | VARCHAR(20)           | INPUT | List or UpdateRolePerms
      - @RoleId           | INT NULL              | INPUT | Target RoleId for update
      - @PermissionIds    | CMS.IdListType TVP    | INPUT | Granted PermissionId set
      - @RequestingUserId | INT NULL              | INPUT | Admin UserId
      - @ActingUserName   | NVARCHAR(100)         | INPUT | Admin username
      - @CorrelationId    | UNIQUEIDENTIFIER NULL | INPUT | API trace correlation ID
      - @Logs             | NVARCHAR(MAX) NULL    | INPUT | Optional change note
      - @TenantId       | INT NULL         | INPUT | Owning college TenantId (NULL=SESSION_CONTEXT/1)
   3. Created On     : 2026-12-02 13:42:00 IST
      Created By     : anb
      Last Updated   : 2026-12-02 13:42:00 IST (anb) - Initial creation; 2026-12-03 19:25:00 IST (anb) - Multi-tenant @TenantId scoping
   4. Related Tables Used :
      - CMS.Roles (Read)
      - CMS.Permissions (Read)
      - CMS.RolePermissions (Read, Insert, Update)
      - CMS.AuditLog (Insert)
   ============================================================================ */
CREATE OR ALTER PROCEDURE CMS.usp_AUTH_Role_PermissionsManage
    @Action           VARCHAR(20) = 'List',
    @RoleId           INT = NULL,
    @PermissionIds    CMS.IdListType READONLY,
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
    IF @Action = 'List'
    BEGIN
        SELECT RoleId, RoleCode, RoleName, [Description], active
        FROM CMS.Roles
        WHERE isDeleted = 0
        ORDER BY RoleId;

        SELECT PermissionId, Code, Module, [Description]
        FROM CMS.Permissions
        WHERE isDeleted = 0 AND active = 1
        ORDER BY Module, Code;

        SELECT rp.RoleId, rp.PermissionId
        FROM CMS.RolePermissions rp
        WHERE rp.isDeleted = 0 AND rp.active = 1;

        RETURN;
    END

    IF @Action <> 'UpdateRolePerms' OR @RoleId IS NULL
        THROW 50004, 'Invalid action or missing RoleId.', 1;

    IF NOT EXISTS (SELECT 1 FROM CMS.Roles WHERE RoleId = @RoleId AND isDeleted = 0)
        THROW 50001, 'Role not found.', 1;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @OldJson NVARCHAR(MAX);
    DECLARE @NewJson NVARCHAR(MAX);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @OldJson = (
            SELECT p.Code
            FROM CMS.RolePermissions rp
            JOIN CMS.Permissions p ON p.PermissionId = rp.PermissionId
            WHERE rp.RoleId = @RoleId AND rp.isDeleted = 0 AND rp.active = 1
            ORDER BY p.Code
            FOR JSON PATH
        );

        UPDATE rp
        SET isDeleted     = 1,
            active        = 0,
            updatedBy     = @ActingUserName,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = N'Permission revoked from role'
        FROM CMS.RolePermissions rp
        WHERE rp.RoleId = @RoleId
          AND rp.isDeleted = 0
          AND NOT EXISTS (SELECT 1 FROM @PermissionIds p WHERE p.Id = rp.PermissionId);

        UPDATE rp
        SET isDeleted     = 0,
            active        = 1,
            updatedBy     = @ActingUserName,
            updatedAt     = @Now,
            correlationId = @CorrelationId,
            logs          = N'Permission restored to role'
        FROM CMS.RolePermissions rp
        JOIN @PermissionIds p ON p.Id = rp.PermissionId
        WHERE rp.RoleId = @RoleId
          AND (rp.isDeleted = 1 OR rp.active = 0);

        INSERT INTO CMS.RolePermissions (TenantId, RoleId, PermissionId, createdBy, createdAt, logs, correlationId) SELECT @TenantId, @RoleId, p.Id, @ActingUserName, @Now, N'Permission granted to role', @CorrelationId
        FROM @PermissionIds p
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.RolePermissions rp WHERE rp.RoleId = @RoleId AND rp.PermissionId = p.Id
        );

        SELECT @NewJson = (
            SELECT p.Code
            FROM CMS.RolePermissions rp
            JOIN CMS.Permissions p ON p.PermissionId = rp.PermissionId
            WHERE rp.RoleId = @RoleId AND rp.isDeleted = 0 AND rp.active = 1
            ORDER BY p.Code
            FOR JSON PATH
        );

        INSERT INTO CMS.AuditLog (
            TenantId,
            Entity, EntityId, [Action], OldValue, NewValue, UserId,
            correlationId, [Timestamp], createdBy, createdAt, logs
        )
        VALUES (
            @TenantId,
            N'RolePermissions', CONVERT(NVARCHAR(50), @RoleId), 'Update',
            @OldJson, @NewJson, @RequestingUserId,
            @CorrelationId, @Now, @ActingUserName, @Now,
            COALESCE(@Logs, N'Updated role permissions matrix')
        );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
