# CMS — Database Design (SQL Server 2025 / 2022)

**Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (`01-Dec-2026`, §§9.5, 10.1, 10.2, NFR-04/05/08/10)  
**Companion Specifications:** `PRD.md`, `ARCHITECTURE.md`, `API.md`, `AUTH_SECURITY.md`, `INTEGRATIONS.md`, `DATA_MIGRATION.md`

> **Labeling Convention (`R1` / `R2`):**
> - **`[Baseline: CMS-PRD-BRD-001 v1.0]`** denotes tables, stored procedure standards, data types, and retention mandated by `CMS-PRD-BRD-001` v1.0 (`SQL Server 2019 / 2022`).
> - **`[Production-Grade Upgrade]`** denotes the verified December 2026 database platform (`SQL Server 2025 (17.x) CU11`, GA `18-Nov-2025`, supported to `07-Jan-2036`; `SQL Server 2022 CU28` and `SQL Server 2019` baseline also supported), `DacFx 170.6.60`, `Microsoft.Data.SqlClient 8.0.0`, `READ COMMITTED SNAPSHOT` (`RCSI`), `ROWVERSION` optimistic concurrency, SQL `SEQUENCE` objects, `IdempotencyKeys`, and 7-year yearly partitioning with `PAGE` compression on `CMS.AuditLog`.
> - **Naming & File Convention (`anb` / Team Standard):** All project database objects live in the **`CMS`** schema (`CMS.<TableName>`, `CMS.usp_<Module>_<Entity>_<Action>`, `CMS.Seq_*`). Domain columns use `PascalCase` (`UserId`, `EnrolmentNo`), while standard lifecycle/audit columns on **every table** use `createdBy`, `createdAt`, `updatedBy`, `updatedAt`, `active`, `isDeleted`, `logs`, `correlationId` (plus `rowVersion` on mutable tables). SQL scripts live under `DB/`:
>   - `DB/CMS_tables.sql` — `CMS` schema, storage partition function/scheme, sequences, TVPs, all tables, foreign keys, and indexes
>   - `DB/CMS_sample_data.sql` — seed and sample `INSERT` statements
>   - `DB/CMS_Procedures_<module>.sql` — modular stored procedure files per domain (`CMS_Procedures_auth.sql`, `CMS_Procedures_mst.sql`, `CMS_Procedures_adm.sql`, `CMS_Procedures_stu.sql`, `CMS_Procedures_fac.sql`, `CMS_Procedures_tt.sql`, `CMS_Procedures_att.sql`, `CMS_Procedures_exm.sql`, `CMS_Procedures_fee.sql`, `CMS_Procedures_lib.sql`, `CMS_Procedures_hst_trn.sql`, `CMS_Procedures_com_por.sql`, `CMS_Procedures_rpt_aud.sql`)

---

## 1. Global Standards

- **Normalization & Schema (`CMS`):** 3NF under the **`CMS` schema** (`CREATE SCHEMA CMS AUTHORIZATION dbo;`). Primary keys are `<Entity>Id INT IDENTITY(1,1)` (`BIGINT IDENTITY(1,1)` for high-volume tables: `AuditLog`, `LoginAudit`, `AttendanceSessions`, `AttendanceDetails`, `Marks`, `StudentFeeDemands`, `Payments`, `Notifications`, `UserOtps`, `BiometricSyncLogs`, `BiometricRawPunches`, `EmployeeAttendance`, `FeeReminders`, `IdempotencyKeys`, `FeedbackSubmissions`, `FeedbackResponses`, `GrievanceComments`).
- **Compulsory Table & Procedure Comment Headers (`anb` / `avi` Governance Rule):**
  - Every `CREATE TABLE` in `DB/CMS_tables.sql` and every `CREATE OR ALTER PROCEDURE` in `DB/CMS_Procedures_<module>.sql` **must** carry an up-to-date header comment block, updated on every modification:
    1. **Name & Purpose:** Table or procedure name and its business purpose.
    2. **Fields / Parameters:** Every column (name, SQL data type, use) or parameter.
    3. **Creation & Update Metadata:** Creation date, time (`IST`), and author (`anb` or `avi`), plus a `Last Updated` log whenever altered.
    4. **Related Tables Used *(Procedures only)*:** All tables read/written by the procedure.
- **Standard Audit, Status & Concurrency Columns (Every Table):** Every table in the `CMS` schema includes:
  - `createdBy NVARCHAR(100) NOT NULL DEFAULT N'anb'` *(acting username; developer/seed username `'anb'`/`'avi'`/`'SYSTEM'` on initial seed, application username at runtime)*
  - `createdAt DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`
  - `updatedBy NVARCHAR(100) NULL`
  - `updatedAt DATETIME2(0) NULL`
  - `active BIT NOT NULL DEFAULT 1` *(`1` = active, `0` = inactive)*
  - `isDeleted BIT NOT NULL DEFAULT 0` *(soft-delete flag, kept distinct from `active`)*
  - `logs NVARCHAR(MAX) NULL` *(notes/remarks regarding any subsequent change)*
  - `correlationId UNIQUEIDENTIFIER NULL` *(distributed trace ID linking row changes to `CMS.AuditLog`)*
  - `rowVersion ROWVERSION NOT NULL` *(optimistic concurrency on mutable tables)*
  *(Omitted from per-table column summaries below for brevity unless overridden.)*
- **Append-Only Audit & Event Governance (`[Production-Grade Upgrade]`):** The following immutable/event tables carry the standard schema columns for uniformity (`createdBy`, `createdAt`, `updatedBy`, `updatedAt`, `active`, `isDeleted`, `logs`, `correlationId`) but are **strictly insert-only** in application code and stored procedures:
  - `CMS.AuditLog`, `CMS.LoginAudit`, `CMS.ApplicationStatusHistory`, `CMS.PaymentWebhookEvents`, `CMS.BiometricSyncLogs`, `CMS.FeeReminders`.
  - `CMS.AuditLog` and `CMS.LoginAudit` permit zero `UPDATE` or `DELETE` statements in any stored procedure (`AuditLog` archival uses partition `SWITCH` + cold export). `CMS.PaymentWebhookEvents` updates only `ProcessedOn`, `ProcessingStatus`, `updatedBy`, `updatedAt`, and `logs` without soft deletion.
- **Data Types:** Strings `NVARCHAR`; money `DECIMAL(12,2)` (batch totals `DECIMAL(14,2)`); percentages `DECIMAL(5,2)`; dates `DATE` / `DATETIME2(0)` (UTC).
- **Filtered Unique Indexes:** Business keys (`EnrolmentNo`, `ApplicationNo`, `ReceiptNo`, `Email`, `IdempotencyKey`, `GatewayTxnId`, `UserId` on `Guardians`, `ConvertedStudentId` on `Applications`) use **filtered unique indexes** (`WHERE <Col> IS NOT NULL AND isDeleted = 0`) so soft-deleted records and multiple `NULL` rows do not collide.
- **Least Privilege & Encryption (`[Baseline]` + `[Production-Grade Upgrade]`):**
  - Application SQL login `cms_app` holds `EXECUTE` permission on `CMS` stored procedures **only** (`GRANT EXECUTE ON SCHEMA::CMS TO cms_app`) — zero direct `SELECT`/`INSERT`/`UPDATE`/`DELETE` table permissions.
  - **TDE (Transparent Data Encryption)** encrypts the entire database, backups, and `tempdb` at rest.
  - **Always Encrypted Scope:** Strictly scoped to **non-searchable high-sensitivity government/financial identifiers** (e.g., national ID/Aadhaar token if collected, refund bank account number) using Column Encryption Keys in Azure Key Vault or Windows Certificate Store. **Never** applied to searchable/indexed columns (`FirstName`, `LastName`, `Email`, `Mobile`, `EnrolmentNo`, `ApplicationNo`), which remain queryable via SP index seeks and protected by TDE + TLS + RBAC.
- **Isolation Level (`[Production-Grade Upgrade]`):** Enable `READ_COMMITTED_SNAPSHOT ON` (`RCSI`) so read-heavy MIS dashboards and reports do not block concurrent attendance, marks, or fee payment writes.
- **Audit Retention (`[Baseline: NFR-10]`):** All create/update/delete operations write `AuditLog` inside the same transaction and are retained for **7 years** (§11.3).

---

## 2. Tables

### 2.1 Security

| Table | Columns, Types & Constraints |
|---|---|
| **Users** | `UserId INT IDENTITY(1,1) PK`; `UserName NVARCHAR(100) NOT NULL`; `Email NVARCHAR(200) NULL`; `PasswordHash NVARCHAR(255) NOT NULL` (`PBKDF2-SHA256$600000$<salt>$<hash>`); `MustChangePassword BIT NOT NULL DEFAULT 1`; `FailedAttempts INT NOT NULL DEFAULT 0`; `LockoutUntil DATETIME2(0) NULL`; `IsActive BIT NOT NULL DEFAULT 1`; `TwoFactorEnabled BIT NOT NULL DEFAULT 0`; `SecurityStamp UNIQUEIDENTIFIER NOT NULL DEFAULT NEWID()`; `LinkedEntityType VARCHAR(20) NULL CHECK IN ('Student','Employee','Guardian')`; `LinkedEntityId INT NULL`; `LastLoginOn DATETIME2(0) NULL`; `UX_Users_UserName` (`WHERE IsDeleted = 0`); `UX_Users_Email` (`WHERE Email IS NOT NULL AND IsDeleted = 0`) |
| **Roles** | `RoleId INT IDENTITY(1,1) PK`; `RoleCode VARCHAR(10) NOT NULL`; `RoleName NVARCHAR(50) NOT NULL`; `Description NVARCHAR(250) NULL`; `UX_Roles_RoleCode` (`WHERE IsDeleted = 0`); `UX_Roles_RoleName` (`WHERE IsDeleted = 0`) |
| **Permissions** | `PermissionId INT IDENTITY(1,1) PK`; `Code NVARCHAR(100) NOT NULL`; `Module NVARCHAR(50) NOT NULL`; `Description NVARCHAR(250) NULL`; `UX_Permissions_Code` (`WHERE IsDeleted = 0`) |
| **UserRoles** | `UserId INT NOT NULL FK->Users`; `RoleId INT NOT NULL FK->Roles`; `PK(UserId, RoleId)` |
| **RolePermissions** | `RoleId INT NOT NULL FK->Roles`; `PermissionId INT NOT NULL FK->Permissions`; `PK(RoleId, PermissionId)` |
| **RefreshTokens** | `RefreshTokenId BIGINT IDENTITY(1,1) PK`; `UserId INT NOT NULL FK->Users`; `TokenFamilyId UNIQUEIDENTIFIER NOT NULL`; `TokenHash NVARCHAR(128) NOT NULL`; `ExpiresOn DATETIME2(0) NOT NULL`; `RevokedOn DATETIME2(0) NULL`; `RevokedReason VARCHAR(30) NULL CHECK IN ('Rotated','Logout','LogoutAll','ReuseDetected','UserDeactivated','PasswordChanged','AdminRevoked')`; `ReplacedByTokenHash NVARCHAR(128) NULL`; `CreatedByIp NVARCHAR(45) NULL`; `UX_RefreshTokens_TokenHash`; `IX_RefreshTokens_TokenFamilyId` (`INCLUDE (RevokedOn)`) |
| **LoginAudit** *(append-only)* | `LoginAuditId BIGINT IDENTITY(1,1) PK`; `UserId INT NULL FK->Users`; `UserNameTried NVARCHAR(200) NOT NULL`; `Success BIT NOT NULL`; `FailureReason VARCHAR(50) NULL`; `IpAddress NVARCHAR(45) NULL`; `UserAgent NVARCHAR(500) NULL`; `AttemptedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()` *(exempt from `IsDeleted`/`Modified*`)* |
| **PasswordResetTokens** | `TokenId BIGINT IDENTITY(1,1) PK`; `UserId INT NOT NULL FK->Users`; `TokenHash NVARCHAR(128) NOT NULL`; `ExpiresOn DATETIME2(0) NOT NULL`; `UsedOn DATETIME2(0) NULL`; `UX_PasswordResetTokens_Hash` (`WHERE UsedOn IS NULL AND IsDeleted = 0`) |
| **UserOtps** *(NEW — `FR-AUTH-07`)* | `OtpId BIGINT IDENTITY(1,1) PK`; `UserId INT NOT NULL FK->Users`; `Purpose VARCHAR(20) NOT NULL CHECK IN ('TwoFactor','PasswordReset')`; `Channel VARCHAR(10) NOT NULL CHECK IN ('Email','Sms')`; `OtpHash NVARCHAR(128) NOT NULL` (HMAC-SHA256/SHA-256 of 6-digit CSPRNG OTP + per-challenge salt); `ChallengeTokenHash NVARCHAR(128) NOT NULL`; `Attempts TINYINT NOT NULL DEFAULT 0`; **`MaxAttempts TINYINT NOT NULL DEFAULT 5`** (harmonized with 5-attempt lockout policy `FR-AUTH-05`); `ResendCount TINYINT NOT NULL DEFAULT 0`; **`ExpiresOn DATETIME2(0) NOT NULL`** (`+5 min` for `TwoFactor`, `+30 min` for `PasswordReset`); `VerifiedOn DATETIME2(0) NULL`; `CreatedByIp NVARCHAR(45) NULL`; `UX_UserOtps_ChallengeTokenHash` (`WHERE VerifiedOn IS NULL AND IsDeleted = 0`); `IX_UserOtps_User_Active` on `(UserId, Purpose, ExpiresOn DESC)` (`WHERE VerifiedOn IS NULL AND IsDeleted = 0`) |

### 2.2 Master Data

| Table | Columns, Types & Constraints |
|---|---|
| **AcademicYears** | `AcademicYearId INT IDENTITY(1,1) PK`; `Name NVARCHAR(20) NOT NULL`; `StartDate DATE NOT NULL`; `EndDate DATE NOT NULL`; `IsActive BIT NOT NULL DEFAULT 0`; `CHECK (EndDate > StartDate)`; `UX_AcademicYears_Name` (`WHERE IsDeleted = 0`); filtered `UX_AcademicYears_SingleActive` on `(IsActive) WHERE IsActive = 1 AND IsDeleted = 0` |
| **Semesters** | `SemesterId INT IDENTITY(1,1) PK`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `SemesterNo TINYINT NOT NULL`; `Name NVARCHAR(30) NOT NULL`; `StartDate DATE NOT NULL`; `EndDate DATE NOT NULL`; `UX_Semesters_Year_No` on `(AcademicYearId, SemesterNo) WHERE IsDeleted = 0` |
| **Departments** | `DepartmentId INT IDENTITY(1,1) PK`; `Code NVARCHAR(20) NOT NULL`; `Name NVARCHAR(120) NOT NULL`; `HodEmployeeId INT NULL FK->Employees`; `UX_Departments_Code` (`WHERE IsDeleted = 0`) |
| **Programs** | `ProgramId INT IDENTITY(1,1) PK`; `DepartmentId INT NOT NULL FK->Departments`; `Code NVARCHAR(20) NOT NULL`; `Name NVARCHAR(150) NOT NULL`; `Level CHAR(2) NOT NULL CHECK IN ('UG','PG')`; `DurationSemesters TINYINT NOT NULL CHECK (DurationSemesters BETWEEN 1 AND 12)`; `GradeSchemeId INT NOT NULL FK->GradeSchemes`; `UX_Programs_Code` (`WHERE IsDeleted = 0`) |
| **Courses** | `CourseId INT IDENTITY(1,1) PK`; `ProgramId INT NOT NULL FK->Programs`; `SemesterNo TINYINT NOT NULL`; `Code NVARCHAR(20) NOT NULL`; `Name NVARCHAR(150) NOT NULL`; `Credits DECIMAL(4,1) NOT NULL CHECK (Credits >= 0)`; `CourseType VARCHAR(15) NOT NULL CHECK IN ('Theory','Lab','Practical','Project','Elective')`; `MaxInternalMarks DECIMAL(6,2) NOT NULL DEFAULT 0`; `MaxExternalMarks DECIMAL(6,2) NOT NULL DEFAULT 0`; `PassMarksPercent DECIMAL(5,2) NOT NULL DEFAULT 40.00`; `IsElective BIT NOT NULL DEFAULT 0`; `UX_Courses_Code` (`WHERE IsDeleted = 0`) |
| **Sections** | `SectionId INT IDENTITY(1,1) PK`; `ProgramId INT NOT NULL FK->Programs`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `SemesterNo TINYINT NOT NULL`; `Name NVARCHAR(20) NOT NULL`; `Capacity INT NOT NULL CHECK (Capacity > 0)`; `UX_Sections_Composite` on `(ProgramId, AcademicYearId, SemesterNo, Name) WHERE IsDeleted = 0` |
| **Batches** | `BatchId INT IDENTITY(1,1) PK`; `ProgramId INT NOT NULL FK->Programs`; `AdmissionYear SMALLINT NOT NULL`; `Name NVARCHAR(50) NOT NULL`; `UX_Batches_Composite` on `(ProgramId, AdmissionYear, Name) WHERE IsDeleted = 0` |
| **GradeSchemes** | `GradeSchemeId INT IDENTITY(1,1) PK`; `Code NVARCHAR(30) NOT NULL`; `Name NVARCHAR(100) NOT NULL`; `Regulation NVARCHAR(100) NOT NULL`; `PassMarksPercent DECIMAL(5,2) NOT NULL`; `MinSubjectInternalPercent DECIMAL(5,2) NULL`; `MinSubjectExternalPercent DECIMAL(5,2) NULL`; `IsDefault BIT NOT NULL DEFAULT 0`; `EffectiveFromAcademicYearId INT NULL FK->AcademicYears`; `UX_GradeSchemes_Code` (`WHERE IsDeleted = 0`) |
| **GradeSchemeDetails** | `GradeSchemeDetailId INT IDENTITY(1,1) PK`; `GradeSchemeId INT NOT NULL FK->GradeSchemes`; `Grade NVARCHAR(4) NOT NULL`; `MinPercent DECIMAL(5,2) NOT NULL`; `MaxPercent DECIMAL(5,2) NOT NULL`; `GradePoint DECIMAL(4,2) NOT NULL`; `IsPassGrade BIT NOT NULL DEFAULT 1`; `Description NVARCHAR(50) NOT NULL`; `CHECK (MaxPercent >= MinPercent)` |
| **Holidays** | `HolidayId INT IDENTITY(1,1) PK`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `HolidayDate DATE NOT NULL`; `Title NVARCHAR(150) NOT NULL`; `UX_Holidays_Year_Date` on `(AcademicYearId, HolidayDate) WHERE IsDeleted = 0` |
| **InstitutionProfile** | `InstitutionId INT IDENTITY(1,1) PK` (single active row); `Name NVARCHAR(200) NOT NULL`; `Address NVARCHAR(500) NOT NULL`; `LogoPath NVARCHAR(500) NULL`; `Email NVARCHAR(200) NOT NULL`; `Phone NVARCHAR(30) NOT NULL`; `Website NVARCHAR(200) NULL`; `PrimaryColorHex CHAR(7) NOT NULL DEFAULT '#1E3A5F'`; `Settings NVARCHAR(MAX) NOT NULL CHECK (ISJSON(Settings) = 1)` |

**Documented `InstitutionProfile.Settings` JSON Schema (`CHECK (ISJSON(Settings) = 1)`):**

```json
{
  "attendanceThresholdPercent": 75.00,
  "attendanceEditWindowHours": 24,
  "maxUploadSizeBytes": 2097152,
  "dateFormat": "dd-MMM-yyyy",
  "currencyCode": "INR",
  "twoFactorRequiredRoles": ["SuperAdmin", "Accountant", "ExamController"],
  "lockoutMaxAttempts": 5,
  "lockoutDurationMinutes": 15,
  "passwordMinLength": 10,
  "passwordHistoryCount": 5,
  "hallTicketRequireClearDues": true,
  "hallTicketRequireMinAttendance": true
}
```

### 2.3 Admissions

| Table | Columns, Types & Constraints |
|---|---|
| **Applications** | `ApplicationId INT IDENTITY(1,1) PK`; `ApplicationNo NVARCHAR(30) NOT NULL`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `ProgramId INT NOT NULL FK->Programs`; `FirstName NVARCHAR(100) NOT NULL`; `LastName NVARCHAR(100) NOT NULL`; `DOB DATE NOT NULL`; `Gender VARCHAR(15) NOT NULL`; `Email NVARCHAR(200) NOT NULL`; `Mobile NVARCHAR(20) NOT NULL`; `Category VARCHAR(20) NOT NULL`; `GuardianName NVARCHAR(150) NOT NULL`; `GuardianMobile NVARCHAR(20) NOT NULL`; `Address NVARCHAR(500) NOT NULL`; `PreviousMarksPercent DECIMAL(5,2) NOT NULL`; `EntranceScore DECIMAL(6,2) NULL`; `SourceChannel VARCHAR(30) NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'PaymentPending' CHECK IN ('PaymentPending','Submitted','Verified','Shortlisted','Admitted','Rejected')`; `ConsentGivenOn DATETIME2(0) NOT NULL` (DPDP Act 2023); `TrackingTokenHash NVARCHAR(128) NULL`; `SubmittedOn DATETIME2(0) NULL`; `ApplicationFeePaymentId BIGINT NULL FK->Payments`; `ConvertedStudentId INT NULL FK->Students`; `UX_Applications_No` (`WHERE IsDeleted = 0`); `UX_Applications_ConvertedStudentId` (`WHERE ConvertedStudentId IS NOT NULL AND IsDeleted = 0`) |
| **ApplicationDocuments** | `DocumentId INT IDENTITY(1,1) PK`; `ApplicationId INT NOT NULL FK->Applications`; `DocType VARCHAR(30) NOT NULL`; `FileName NVARCHAR(255) NOT NULL`; `StoredPath NVARCHAR(500) NOT NULL`; `MimeType VARCHAR(80) NOT NULL`; `SizeBytes INT NOT NULL CHECK (SizeBytes > 0 AND SizeBytes <= 2097152)` |
| **ApplicationStatusHistory** *(append-only)* | `HistoryId BIGINT IDENTITY(1,1) PK`; `ApplicationId INT NOT NULL FK->Applications`; `FromStatus VARCHAR(20) NULL`; `ToStatus VARCHAR(20) NOT NULL`; `Remarks NVARCHAR(500) NULL`; `ChangedBy INT NULL FK->Users`; `ChangedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()` *(exempt from `IsDeleted`/`Modified*`)* |
| **Quotas** | `QuotaId INT IDENTITY(1,1) PK`; `ProgramId INT NOT NULL FK->Programs`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `Category VARCHAR(20) NOT NULL`; `Seats INT NOT NULL CHECK (Seats >= 0)`; `UX_Quotas_Prog_Year_Cat` (`WHERE IsDeleted = 0`) |
| **MeritLists** | `MeritListId INT IDENTITY(1,1) PK`; `ProgramId INT NOT NULL FK->Programs`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `CriteriaJson NVARCHAR(MAX) NOT NULL CHECK (ISJSON(CriteriaJson) = 1)`; `GeneratedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `Status VARCHAR(20) NOT NULL CHECK IN ('Draft','Published')` |
| **MeritListItems** | `MeritListItemId INT IDENTITY(1,1) PK`; `MeritListId INT NOT NULL FK->MeritLists`; `ApplicationId INT NOT NULL FK->Applications`; `Rank INT NOT NULL`; `Score DECIMAL(7,2) NOT NULL`; `Category VARCHAR(20) NOT NULL`; `QuotaType VARCHAR(20) NOT NULL`; `UX_MeritListItems_List_App` (`WHERE IsDeleted = 0`) |

### 2.4 Student Information System (SIS)

| Table | Columns, Types & Constraints |
|---|---|
| **Students** | `StudentId INT IDENTITY(1,1) PK`; `EnrolmentNo NVARCHAR(30) NOT NULL`; `RollNo NVARCHAR(30) NULL`; `FirstName NVARCHAR(100) NOT NULL`; `LastName NVARCHAR(100) NOT NULL`; `DOB DATE NOT NULL`; `Gender VARCHAR(15) NOT NULL`; `Email NVARCHAR(200) NOT NULL`; `Mobile NVARCHAR(20) NOT NULL`; `Address NVARCHAR(500) NOT NULL`; `PhotoPath NVARCHAR(500) NULL`; `NationalIdEncrypted VARBINARY(256) NULL` *(Always Encrypted scope)*; `ProgramId INT NOT NULL FK->Programs`; `BatchId INT NOT NULL FK->Batches`; `SectionId INT NULL FK->Sections`; `CurrentSemesterNo TINYINT NOT NULL`; `Status VARCHAR(15) NOT NULL DEFAULT 'Active' CHECK IN ('Active','Detained','Transferred','Dropped','PassedOut')`; `ApplicationId INT NULL FK->Applications`; `AdmissionDate DATE NOT NULL`; `ConsentGivenOn DATETIME2(0) NOT NULL`; `UX_Students_EnrolmentNo` (`WHERE IsDeleted = 0`) |
| **Guardians** | `GuardianId INT IDENTITY(1,1) PK`; `Name NVARCHAR(150) NOT NULL`; `Relation VARCHAR(30) NOT NULL`; `Mobile NVARCHAR(20) NOT NULL`; `Email NVARCHAR(200) NULL`; `Occupation NVARCHAR(100) NULL`; `UserId INT NULL FK->Users`; `UX_Guardians_UserId` (`WHERE UserId IS NOT NULL AND IsDeleted = 0`) |
| **StudentGuardians** | `StudentId INT NOT NULL FK->Students`; `GuardianId INT NOT NULL FK->Guardians`; `IsPrimary BIT NOT NULL DEFAULT 0`; `PK(StudentId, GuardianId)` |
| **StudentDocuments** | `StudentDocumentId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `DocType VARCHAR(30) NOT NULL`; `FileName NVARCHAR(255) NOT NULL`; `StoredPath NVARCHAR(500) NOT NULL`; `MimeType VARCHAR(80) NOT NULL`; `SizeBytes INT NOT NULL` |
| **StudentAcademicHistory** | `HistoryId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `Institution NVARCHAR(200) NOT NULL`; `Qualification NVARCHAR(100) NOT NULL`; `YearOfPassing SMALLINT NOT NULL`; `MarksPercent DECIMAL(5,2) NOT NULL` |
| **StudentEnrollments** | `EnrollmentId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `SemesterNo TINYINT NOT NULL`; `SectionId INT NOT NULL FK->Sections`; `Status VARCHAR(20) NOT NULL`; `UX_StudentEnrollments_Term` on `(StudentId, AcademicYearId, SemesterNo) WHERE IsDeleted = 0` |
| **Promotions** | `PromotionId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `FromSemesterNo TINYINT NOT NULL`; `ToSemesterNo TINYINT NOT NULL`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `Outcome VARCHAR(15) NOT NULL CHECK IN ('Promoted','Detained','ReAdmitted')`; `Remarks NVARCHAR(500) NULL` |
| **ProfileUpdateRequests** *(NEW — `FR-POR-04`)* | `RequestId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `RequestedByUserId INT NOT NULL FK->Users`; `FieldName NVARCHAR(50) NOT NULL CHECK IN ('Mobile','Email','Address','PhotoPath','GuardianMobile','GuardianEmail')`; `OldValue NVARCHAR(500) NULL`; `NewValue NVARCHAR(500) NOT NULL`; `SupportingDocPath NVARCHAR(500) NULL`; `Reason NVARCHAR(500) NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected','Cancelled')`; `ReviewedBy INT NULL FK->Users`; `ReviewedOn DATETIME2(0) NULL`; `ReviewRemarks NVARCHAR(500) NULL`; `RowVer ROWVERSION NOT NULL`; `IX_ProfileUpdateRequests_Student_Status` (`WHERE IsDeleted = 0`); `IX_ProfileUpdateRequests_Pending` (`WHERE Status = 'Pending' AND IsDeleted = 0`) |

### 2.5 Faculty & Staff (Including `FR-FAC-06` Anonymous Feedback `[Could-R1]`)

| Table | Columns, Types & Constraints |
|---|---|
| **Employees** | `EmployeeId INT IDENTITY(1,1) PK`; `EmployeeCode NVARCHAR(30) NOT NULL`; `FirstName NVARCHAR(100) NOT NULL`; `LastName NVARCHAR(100) NOT NULL`; `Email NVARCHAR(200) NOT NULL`; `Mobile NVARCHAR(20) NOT NULL`; `DOB DATE NOT NULL`; `Gender VARCHAR(15) NOT NULL`; `DepartmentId INT NOT NULL FK->Departments`; `Designation NVARCHAR(100) NOT NULL`; `JoiningDate DATE NOT NULL`; `ExperienceYears DECIMAL(4,1) NOT NULL DEFAULT 0`; `EmployeeType VARCHAR(15) NOT NULL CHECK IN ('Teaching','NonTeaching')`; `Status VARCHAR(20) NOT NULL DEFAULT 'Active'`; `UX_Employees_Code` (`WHERE IsDeleted = 0`) |
| **Qualifications** | `QualificationId INT IDENTITY(1,1) PK`; `EmployeeId INT NOT NULL FK->Employees`; `Degree NVARCHAR(100) NOT NULL`; `University NVARCHAR(150) NOT NULL`; `Year SMALLINT NOT NULL` |
| **SubjectAllocations** | `AllocationId INT IDENTITY(1,1) PK`; `EmployeeId INT NOT NULL FK->Employees`; `CourseId INT NOT NULL FK->Courses`; `SectionId INT NOT NULL FK->Sections`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `WeeklyHours TINYINT NOT NULL`; `UX_SubjectAllocations` on `(CourseId, SectionId, AcademicYearId, EmployeeId) WHERE IsDeleted = 0` |
| **LeaveTypes** | `LeaveTypeId INT IDENTITY(1,1) PK`; `Code NVARCHAR(15) NOT NULL`; `Name NVARCHAR(80) NOT NULL`; `AnnualQuota DECIMAL(4,1) NOT NULL`; `UX_LeaveTypes_Code` (`WHERE IsDeleted = 0`) |
| **LeaveApplications** | `LeaveId INT IDENTITY(1,1) PK`; `EmployeeId INT NOT NULL FK->Employees`; `LeaveTypeId INT NOT NULL FK->LeaveTypes`; `FromDate DATE NOT NULL`; `ToDate DATE NOT NULL`; `Days DECIMAL(4,1) NOT NULL`; `Reason NVARCHAR(500) NOT NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected','Cancelled')`; `ApprovedBy INT NULL FK->Users`; `DecisionOn DATETIME2(0) NULL`; `RowVer ROWVERSION NOT NULL`; `CHECK (ToDate >= FromDate)` |
| **LeaveBalances** | `LeaveBalanceId INT IDENTITY(1,1) PK`; `EmployeeId INT NOT NULL FK->Employees`; `LeaveTypeId INT NOT NULL FK->LeaveTypes`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `Balance DECIMAL(4,1) NOT NULL`; `UX_LeaveBalances` on `(EmployeeId, LeaveTypeId, AcademicYearId) WHERE IsDeleted = 0` |
| **FeedbackCycles** *(NEW — `[Baseline: Release 1.0 Could (C), FR-FAC-06]`)* | `CycleId INT IDENTITY(1,1) PK`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `SemesterNo TINYINT NOT NULL`; `Name NVARCHAR(120) NOT NULL`; `StartDate DATE NOT NULL`; `EndDate DATE NOT NULL`; `IsActive BIT NOT NULL DEFAULT 1`; `QuestionsJson NVARCHAR(MAX) NOT NULL CHECK (ISJSON(QuestionsJson) = 1)`; `CHECK (EndDate >= StartDate)` |
| **FeedbackSubmissions** *(NEW — `[Baseline: Release 1.0 Could (C), FR-FAC-06]`)* | `SubmissionId BIGINT IDENTITY(1,1) PK`; `CycleId INT NOT NULL FK->FeedbackCycles`; `StudentId INT NOT NULL FK->Students`; `CourseId INT NOT NULL FK->Courses`; `EmployeeId INT NOT NULL FK->Employees`; `SubmittedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `UX_FeedbackSubmissions_Unique` on `(CycleId, StudentId, CourseId, EmployeeId) WHERE IsDeleted = 0` *(tracks completion only; **zero link or FK to `FeedbackResponses` to preserve strict anonymity**)* |
| **FeedbackResponses** *(NEW — `[Baseline: Release 1.0 Could (C), FR-FAC-06]`)* | `ResponseId BIGINT IDENTITY(1,1) PK`; `CycleId INT NOT NULL FK->FeedbackCycles`; `CourseId INT NOT NULL FK->Courses`; `EmployeeId INT NOT NULL FK->Employees`; `SectionId INT NULL FK->Sections`; `RatingsJson NVARCHAR(MAX) NOT NULL CHECK (ISJSON(RatingsJson) = 1)`; `OverallRating DECIMAL(3,2) NOT NULL CHECK (OverallRating BETWEEN 1.00 AND 5.00)`; `Comments NVARCHAR(1000) NULL`; `SubmittedDate DATE NOT NULL DEFAULT CAST(SYSUTCDATETIME() AS DATE)` *(contains **zero** `StudentId` or `SubmissionId`)*; `IX_FeedbackResponses_Faculty` on `(CycleId, EmployeeId, CourseId) INCLUDE (OverallRating) WHERE IsDeleted = 0` |

### 2.6 Timetable

| Table | Columns, Types & Constraints |
|---|---|
| **Periods** | `PeriodId INT IDENTITY(1,1) PK`; `PeriodNo TINYINT NOT NULL`; `StartTime TIME(0) NOT NULL`; `EndTime TIME(0) NOT NULL`; `IsBreak BIT NOT NULL DEFAULT 0`; `UX_Periods_PeriodNo` (`WHERE IsDeleted = 0`) |
| **Rooms** | `RoomId INT IDENTITY(1,1) PK`; `Code NVARCHAR(20) NOT NULL`; `Name NVARCHAR(100) NOT NULL`; `Capacity INT NOT NULL`; `RoomType VARCHAR(10) NOT NULL CHECK IN ('Class','Lab')`; `UX_Rooms_Code` (`WHERE IsDeleted = 0`) |
| **TimetableEntries** | `EntryId INT IDENTITY(1,1) PK`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `SectionId INT NOT NULL FK->Sections`; `DayOfWeek TINYINT NOT NULL CHECK (DayOfWeek BETWEEN 1 AND 6)`; `PeriodId INT NOT NULL FK->Periods`; `CourseId INT NOT NULL FK->Courses`; `EmployeeId INT NOT NULL FK->Employees`; `RoomId INT NOT NULL FK->Rooms`; 3-way clash prevention via filtered UQs (`WHERE IsDeleted = 0`): `UX_TT_Section` `(AcademicYearId, SectionId, DayOfWeek, PeriodId)`, `UX_TT_Faculty` `(AcademicYearId, EmployeeId, DayOfWeek, PeriodId)`, `UX_TT_Room` `(AcademicYearId, RoomId, DayOfWeek, PeriodId)` |
| **Substitutions** | `SubstitutionId INT IDENTITY(1,1) PK`; `EntryId INT NOT NULL FK->TimetableEntries`; `SubstitutionDate DATE NOT NULL`; `SubstituteEmployeeId INT NOT NULL FK->Employees`; `Reason NVARCHAR(300) NOT NULL`; `UX_Substitutions_Entry_Date` on `(EntryId, SubstitutionDate) WHERE IsDeleted = 0` |

### 2.7 Attendance (Including Staff Biometric `[Could-R1]`)

| Table | Columns, Types & Constraints |
|---|---|
| **AttendanceSessions** | `SessionId BIGINT IDENTITY(1,1) PK`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `SectionId INT NOT NULL FK->Sections`; `CourseId INT NOT NULL FK->Courses`; `EmployeeId INT NOT NULL FK->Employees`; `PeriodId INT NOT NULL FK->Periods`; `SessionDate DATE NOT NULL`; `TimetableEntryId INT NULL FK->TimetableEntries`; `IsLocked BIT NOT NULL DEFAULT 0`; `UX_AttendanceSessions_Unique` on `(SectionId, CourseId, PeriodId, SessionDate) WHERE IsDeleted = 0` |
| **AttendanceDetails** | `SessionId BIGINT NOT NULL FK->AttendanceSessions`; `StudentId INT NOT NULL FK->Students`; `Status CHAR(2) NOT NULL CHECK IN ('P','A','L','OD')`; `Remarks NVARCHAR(200) NULL`; `PK(SessionId, StudentId)` |
| **AttendanceEditRequests** | `RequestId INT IDENTITY(1,1) PK`; `SessionId BIGINT NOT NULL FK->AttendanceSessions`; `RequestedBy INT NOT NULL FK->Users`; `Reason NVARCHAR(500) NOT NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected')`; `ApprovedBy INT NULL FK->Users`; `DecisionOn DATETIME2(0) NULL` |
| **AttendanceAlerts** | `AlertId BIGINT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `CourseId INT NOT NULL FK->Courses`; `RecordedPercent DECIMAL(5,2) NOT NULL`; `ThresholdPercent DECIMAL(5,2) NOT NULL`; `NotifiedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()` |
| **AttendanceCondonations** *(NEW — `FR-ATT-05`)* | `CondonationId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `SemesterNo TINYINT NOT NULL`; `CourseId INT NULL FK->Courses` *(`NULL` = overall semester condonation)*; `RecordedPercent DECIMAL(5,2) NOT NULL`; `CondonedPercent DECIMAL(5,2) NOT NULL CHECK (CondonedPercent > 0 AND CondonedPercent <= 100)`; `Reason NVARCHAR(500) NOT NULL`; `SupportingDocPath NVARCHAR(500) NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected')`; `RequestedBy INT NOT NULL FK->Users`; `ApprovedBy INT NULL FK->Users`; `DecisionOn DATETIME2(0) NULL`; `Remarks NVARCHAR(500) NULL`; `RowVer ROWVERSION NOT NULL`; `UX_AttendanceCondonations_Course` (`WHERE CourseId IS NOT NULL AND Status = 'Approved' AND IsDeleted = 0`); `UX_AttendanceCondonations_Overall` (`WHERE CourseId IS NULL AND Status = 'Approved' AND IsDeleted = 0`); `IX_AttendanceCondonations_Lookup` |
| **BiometricSyncLogs** *(NEW — `[Baseline: Release 1.0 Could (C), FR-ATT-06]`, append-only)* | `SyncLogId BIGINT IDENTITY(1,1) PK`; `DeviceId NVARCHAR(50) NOT NULL`; `SourceType VARCHAR(20) NOT NULL CHECK IN ('CsvUpload','DbPoll','PushApi')`; `BatchRef NVARCHAR(100) NOT NULL`; `WatermarkTimestamp DATETIME2(0) NULL`; `RecordsRead INT NOT NULL DEFAULT 0`; `RecordsInserted INT NOT NULL DEFAULT 0`; `RecordsSkippedDuplicate INT NOT NULL DEFAULT 0`; `RecordsFailed INT NOT NULL DEFAULT 0`; `Status VARCHAR(20) NOT NULL CHECK IN ('Started','Completed','PartialSuccess','Failed')`; `ErrorSummary NVARCHAR(MAX) NULL`; `SyncedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `CreatedBy INT NULL`; `CreatedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()` *(exempt from `IsDeleted`/`Modified*`)*; `IX_BiometricSyncLogs_Device_Time` |
| **EmployeeAttendance** *(NEW — `FR-ATT-06`, `FR-FAC-05`)* | `EmployeeAttendanceId BIGINT IDENTITY(1,1) PK`; `EmployeeId INT NOT NULL FK->Employees`; `AttendanceDate DATE NOT NULL`; `InTime DATETIME2(0) NULL`; `OutTime DATETIME2(0) NULL`; `WorkMinutes AS DATEDIFF(MINUTE, InTime, OutTime) PERSISTED`; `Status VARCHAR(15) NOT NULL CHECK IN ('Present','Absent','HalfDay','OnLeave','Holiday','WeekOff')`; `Source VARCHAR(20) NOT NULL CHECK IN ('Biometric','ManualCsv','LeaveSync')`; `DeviceId NVARCHAR(50) NULL`; `LastSyncLogId BIGINT NULL FK->BiometricSyncLogs`; `UX_EmployeeAttendance_Emp_Date` (`WHERE IsDeleted = 0`); `IX_EmployeeAttendance_Date` (`INCLUDE (EmployeeId, Status, WorkMinutes) WHERE IsDeleted = 0`) |
| **BiometricRawPunches** *(NEW Optional Staging — `FR-ATT-06`)* | `PunchId BIGINT IDENTITY(1,1) PK`; `DeviceId NVARCHAR(50) NOT NULL`; `DeviceEmployeeCode NVARCHAR(50) NOT NULL`; `EmployeeId INT NULL FK->Employees`; `PunchTime DATETIME2(0) NOT NULL`; `SyncLogId BIGINT NOT NULL FK->BiometricSyncLogs`; `UX_BiometricRawPunches_Device_Emp_Time` on `(DeviceId, DeviceEmployeeCode, PunchTime)` *(for multi-punch IN/OUT pairing prior to daily rollup into `EmployeeAttendance`)* |

### 2.8 Examinations & Results

| Table | Columns, Types & Constraints |
|---|---|
| **ExamTypes** | `ExamTypeId INT IDENTITY(1,1) PK`; `Name NVARCHAR(60) NOT NULL`; `Category VARCHAR(20) NOT NULL CHECK IN ('Internal','MidTerm','Practical','SemesterEnd')`; `WeightagePercent DECIMAL(5,2) NOT NULL CHECK (WeightagePercent > 0 AND WeightagePercent <= 100)` |
| **Exams** | `ExamId INT IDENTITY(1,1) PK`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `SemesterNo TINYINT NOT NULL`; `ProgramId INT NOT NULL FK->Programs`; `Name NVARCHAR(120) NOT NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Draft' CHECK IN ('Draft','Scheduled','MarksOpen','MarksLocked','Processed','Published')` |
| **ExamSchedules** | `ScheduleId INT IDENTITY(1,1) PK`; `ExamId INT NOT NULL FK->Exams`; `CourseId INT NOT NULL FK->Courses`; `ExamTypeId INT NOT NULL FK->ExamTypes`; `ExamDate DATE NOT NULL`; `StartTime TIME(0) NOT NULL`; `EndTime TIME(0) NOT NULL`; `MaxMarks DECIMAL(6,2) NOT NULL CHECK (MaxMarks > 0)`; `RoomId INT NULL FK->Rooms`; `InvigilatorEmployeeId INT NULL FK->Employees`; `UX_ExamSchedules` on `(ExamId, CourseId, ExamTypeId) WHERE IsDeleted = 0` |
| **HallTickets** | `HallTicketId INT IDENTITY(1,1) PK`; `ExamId INT NOT NULL FK->Exams`; `StudentId INT NOT NULL FK->Students`; `HallTicketNo NVARCHAR(30) NOT NULL`; `IsEligible BIT NOT NULL`; `WithheldReason NVARCHAR(300) NULL`; `GeneratedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `UX_HallTickets_No` (`WHERE IsDeleted = 0`); `UX_HallTickets_Exam_Student` on `(ExamId, StudentId) WHERE IsDeleted = 0` |
| **Marks** | `MarkId BIGINT IDENTITY(1,1) PK`; `ExamId INT NOT NULL FK->Exams`; `CourseId INT NOT NULL FK->Courses`; `ExamTypeId INT NOT NULL FK->ExamTypes`; `ExamScheduleId INT NULL FK->ExamSchedules`; `StudentId INT NOT NULL FK->Students`; `MarksObtained DECIMAL(6,2) NULL`; `IsAbsent BIT NOT NULL DEFAULT 0`; `IsMalpractice BIT NOT NULL DEFAULT 0`; `IsLocked BIT NOT NULL DEFAULT 0`; `EnteredBy INT NULL FK->Users`; `EnteredOn DATETIME2(0) NULL`; `ApprovedBy INT NULL FK->Users`; `ApprovedOn DATETIME2(0) NULL`; `RowVer ROWVERSION NOT NULL`; `UX_Marks_Composite` on `(ExamId, CourseId, ExamTypeId, StudentId) WHERE IsDeleted = 0` *(max-marks checked in SP against `ExamSchedules.MaxMarks`)* |
| **Results** | `ResultId INT IDENTITY(1,1) PK`; `ExamId INT NOT NULL FK->Exams`; `StudentId INT NOT NULL FK->Students`; `TotalMarks DECIMAL(8,2) NOT NULL`; `Percentage DECIMAL(5,2) NOT NULL`; `Sgpa DECIMAL(4,2) NOT NULL`; `Cgpa DECIMAL(4,2) NOT NULL`; `ResultStatus VARCHAR(15) NOT NULL CHECK IN ('Pass','Fail','Withheld')`; `BacklogCount INT NOT NULL DEFAULT 0`; `PublishedOn DATETIME2(0) NULL`; `UX_Results_Exam_Student` on `(ExamId, StudentId) WHERE IsDeleted = 0` |
| **ResultDetails** | `ResultDetailId INT IDENTITY(1,1) PK`; `ResultId INT NOT NULL FK->Results`; `CourseId INT NOT NULL FK->Courses`; `Credits DECIMAL(4,1) NOT NULL`; `InternalMarks DECIMAL(6,2) NOT NULL DEFAULT 0`; `ExternalMarks DECIMAL(6,2) NOT NULL DEFAULT 0`; `TotalMarks DECIMAL(6,2) NOT NULL`; `Grade NVARCHAR(4) NOT NULL`; `GradePoint DECIMAL(4,2) NOT NULL`; `IsPass BIT NOT NULL` |
| **Revaluations** | `RevaluationId INT IDENTITY(1,1) PK`; `MarkId BIGINT NOT NULL FK->Marks`; `RequestedBy INT NOT NULL FK->Users`; `OldMarks DECIMAL(6,2) NOT NULL`; `NewMarks DECIMAL(6,2) NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected')`; `Remarks NVARCHAR(500) NULL`; `DecisionBy INT NULL FK->Users`; `DecisionOn DATETIME2(0) NULL`; `RowVer ROWVERSION NOT NULL` |

### 2.9 Fees & Finance (Including Exports & Idempotency)

| Table | Columns, Types & Constraints |
|---|---|
| **FeeHeads** | `FeeHeadId INT IDENTITY(1,1) PK`; `Code NVARCHAR(25) NOT NULL`; `Name NVARCHAR(100) NOT NULL`; `HeadType VARCHAR(20) NOT NULL CHECK IN ('Tuition','Exam','Hostel','Transport','Library','Misc')`; `UX_FeeHeads_Code` (`WHERE IsDeleted = 0`) |
| **FeeStructures** | `FeeStructureId INT IDENTITY(1,1) PK`; `ProgramId INT NOT NULL FK->Programs`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `YearNo TINYINT NOT NULL`; `Category NVARCHAR(30) NOT NULL`; `Name NVARCHAR(120) NOT NULL` |
| **FeeStructureDetails** | `FeeStructureDetailId INT IDENTITY(1,1) PK`; `FeeStructureId INT NOT NULL FK->FeeStructures`; `FeeHeadId INT NOT NULL FK->FeeHeads`; `Term TINYINT NOT NULL`; `Amount DECIMAL(12,2) NOT NULL CHECK (Amount >= 0)`; `DueDate DATE NOT NULL` |
| **StudentFeeDemands** | `DemandId BIGINT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `FeeStructureDetailId INT NULL FK->FeeStructureDetails`; `FeeHeadId INT NOT NULL FK->FeeHeads`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `Term TINYINT NOT NULL`; `SourceType VARCHAR(20) NOT NULL DEFAULT 'FeeStructure' CHECK IN ('FeeStructure','LibraryFine','HostelMess','Transport','LateFee','Misc')`; `SourceEntityId BIGINT NULL`; `Amount DECIMAL(12,2) NOT NULL`; `ConcessionAmount DECIMAL(12,2) NOT NULL DEFAULT 0`; `LateFee DECIMAL(12,2) NOT NULL DEFAULT 0`; `PaidAmount DECIMAL(12,2) NOT NULL DEFAULT 0`; `DueDate DATE NOT NULL`; `Status VARCHAR(15) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Partial','Paid','Cancelled')`; `RowVer ROWVERSION NOT NULL`; `UX_StudentFeeDemands_Structure` on `(StudentId, FeeHeadId, AcademicYearId, Term) WHERE FeeStructureDetailId IS NOT NULL AND IsDeleted = 0`; `UX_StudentFeeDemands_Source` on `(SourceType, SourceEntityId) WHERE SourceEntityId IS NOT NULL AND IsDeleted = 0` *(permits multiple library fines or misc charges in the same term)* |
| **Payments** | `PaymentId BIGINT IDENTITY(1,1) PK`; `ReceiptNo NVARCHAR(30) NOT NULL`; `StudentId INT NULL FK->Students`; `ApplicationId INT NULL FK->Applications`; `Mode VARCHAR(15) NOT NULL CHECK IN ('Cash','Cheque','DD','Online')`; `TotalAmount DECIMAL(12,2) NOT NULL CHECK (TotalAmount > 0)`; `PaymentDate DATETIME2(0) NOT NULL`; `GatewayOrderId NVARCHAR(100) NULL`; `GatewayTxnId NVARCHAR(100) NULL`; `IdempotencyKey NVARCHAR(100) NULL`; `Status VARCHAR(15) NOT NULL CHECK IN ('Pending','Success','Failed','Refunded')`; `CollectedBy INT NULL FK->Users`; `RefundBankAccountEncrypted VARBINARY(256) NULL` *(Always Encrypted scope)*; `RowVer ROWVERSION NOT NULL`; `UX_Payments_ReceiptNo` (`WHERE IsDeleted = 0`); `UX_Payments_GatewayTxnId` (`WHERE GatewayTxnId IS NOT NULL AND IsDeleted = 0`); `UX_Payments_IdempotencyKey` (`WHERE IdempotencyKey IS NOT NULL AND IsDeleted = 0`) |
| **PaymentDetails** | `PaymentDetailId BIGINT IDENTITY(1,1) PK`; `PaymentId BIGINT NOT NULL FK->Payments`; `DemandId BIGINT NOT NULL FK->StudentFeeDemands`; `Amount DECIMAL(12,2) NOT NULL CHECK (Amount > 0)` |
| **Concessions** | `ConcessionId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `FeeHeadId INT NOT NULL FK->FeeHeads`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `Type VARCHAR(20) NOT NULL CHECK IN ('Scholarship','Waiver','Concession')`; `AmountOrPercent DECIMAL(10,2) NOT NULL CHECK (AmountOrPercent > 0)`; `IsPercent BIT NOT NULL`; `Reason NVARCHAR(500) NOT NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected')`; `ApprovedBy INT NULL FK->Users`; `DecisionOn DATETIME2(0) NULL`; `Remarks NVARCHAR(500) NULL` |
| **Refunds** | `RefundId INT IDENTITY(1,1) PK`; `PaymentId BIGINT NOT NULL FK->Payments`; `Amount DECIMAL(12,2) NOT NULL CHECK (Amount > 0)`; `Reason NVARCHAR(500) NOT NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected','Processed')`; `ApprovedBy INT NULL FK->Users`; `RefundedOn DATETIME2(0) NULL`; `GatewayRefundId NVARCHAR(100) NULL` |
| **PaymentWebhookEvents** *(append-only)* | `EventId BIGINT IDENTITY(1,1) PK`; `Provider VARCHAR(30) NOT NULL`; `EventKey NVARCHAR(150) NOT NULL`; `Payload NVARCHAR(MAX) NOT NULL CHECK (ISJSON(Payload) = 1)`; `SignatureValid BIT NOT NULL`; `ProcessingStatus VARCHAR(20) NOT NULL DEFAULT 'Received' CHECK IN ('Received','Processed','Ignored','Failed')`; `ProcessedOn DATETIME2(0) NULL`; `CreatedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()` *(exempt from `IsDeleted`/`Modified*`)*; `UX_PaymentWebhookEvents_Provider_Key` on `(Provider, EventKey)` |
| **LateFeeRules** *(NEW — `FR-FEE-06`)* | `LateFeeRuleId INT IDENTITY(1,1) PK`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `ProgramId INT NULL FK->Programs`; `FeeHeadId INT NULL FK->FeeHeads`; `GraceDays TINYINT NOT NULL DEFAULT 0`; `CalculationType VARCHAR(20) NOT NULL CHECK IN ('FixedPerDay','FixedFlat','PercentPerMonth')`; `RateValue DECIMAL(10,2) NOT NULL CHECK (RateValue >= 0)`; `MaxCapAmount DECIMAL(12,2) NULL`; `IsActive BIT NOT NULL DEFAULT 1`; `IX_LateFeeRules_Active` (`INCLUDE (ProgramId, FeeHeadId) WHERE IsDeleted = 0`) |
| **FeeReminders** *(NEW — `FR-FEE-06`, append-only)* | `ReminderId BIGINT IDENTITY(1,1) PK`; `DemandId BIGINT NOT NULL FK->StudentFeeDemands`; `StudentId INT NOT NULL FK->Students`; `ReminderType VARCHAR(20) NOT NULL CHECK IN ('PreDue','OnDue','Overdue7','Overdue15','Overdue30','Manual')`; `Channel VARCHAR(10) NOT NULL CHECK IN ('InApp','Email','Sms')`; `NotificationId BIGINT NULL FK->Notifications`; `SentOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `CreatedBy INT NULL`; `CreatedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()` *(exempt from `IsDeleted`/`Modified*`)*; `UX_FeeReminders_Dedupe` on `(DemandId, ReminderType, Channel) WHERE ReminderType <> 'Manual'`; `IX_FeeReminders_Student` |
| **AccountingExports** *(NEW — `FR-FEE-08`, `FR-FAC-05`)* | `ExportBatchId INT IDENTITY(1,1) PK`; `ExportType VARCHAR(25) NOT NULL CHECK IN ('TallyXml','TallyExcel','PayrollCsv','PayrollExcel','UniversityPortal')`; `FromDate DATE NOT NULL`; `ToDate DATE NOT NULL`; `RecordCount INT NOT NULL`; `TotalAmount DECIMAL(14,2) NULL`; `PayloadHash CHAR(64) NOT NULL` (SHA-256 hex); `FilePath NVARCHAR(500) NOT NULL`; `IsReExport BIT NOT NULL DEFAULT 0`; `ReExportReason NVARCHAR(300) NULL`; `ExportedBy INT NOT NULL FK->Users`; `ExportedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `UX_AccountingExports_Batch` on `(ExportType, FromDate, ToDate) WHERE IsReExport = 0 AND IsDeleted = 0`; `IX_AccountingExports_ExportedOn` |
| **IdempotencyKeys** *(NEW — `[Production-Grade Upgrade]`)* | `IdempotencyKeyId BIGINT IDENTITY(1,1) PK`; `IdempotencyKey NVARCHAR(100) NOT NULL`; `Scope VARCHAR(80) NOT NULL`; `RequestUserId INT NULL`; `RequestHash CHAR(64) NOT NULL`; `Status VARCHAR(15) NOT NULL DEFAULT 'InProgress' CHECK IN ('InProgress','Completed','Failed')`; `ResponseStatusCode SMALLINT NULL`; `ResponseBody NVARCHAR(MAX) NULL CHECK (ResponseBody IS NULL OR ISJSON(ResponseBody) = 1)`; `LockedUntil DATETIME2(0) NOT NULL`; `ExpiresOn DATETIME2(0) NOT NULL`; `CreatedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `UX_IdempotencyKeys_Key_Scope` on `(IdempotencyKey, Scope)`; `IX_IdempotencyKeys_ExpiresOn` |

### 2.10 Library

| Table | Columns, Types & Constraints |
|---|---|
| **Books** | `BookId INT IDENTITY(1,1) PK`; `Isbn NVARCHAR(20) NULL`; `Title NVARCHAR(250) NOT NULL`; `Author NVARCHAR(200) NOT NULL`; `Publisher NVARCHAR(150) NULL`; `Category NVARCHAR(80) NOT NULL`; `Edition NVARCHAR(30) NULL`; `Type VARCHAR(15) NOT NULL CHECK IN ('Book','Journal')` |
| **BookCopies** | `CopyId INT IDENTITY(1,1) PK`; `BookId INT NOT NULL FK->Books`; `Barcode NVARCHAR(50) NOT NULL`; `RackLocation NVARCHAR(50) NOT NULL`; `Status VARCHAR(15) NOT NULL DEFAULT 'Available' CHECK IN ('Available','Issued','Lost','Reserved')`; `RowVer ROWVERSION NOT NULL`; `UX_BookCopies_Barcode` (`WHERE IsDeleted = 0`) |
| **Members** | `MemberId INT IDENTITY(1,1) PK`; `MemberType VARCHAR(15) NOT NULL CHECK IN ('Student','Faculty')`; `StudentId INT NULL FK->Students`; `EmployeeId INT NULL FK->Employees`; `BorrowLimit INT NOT NULL CHECK (BorrowLimit > 0)`; `CHECK ((MemberType = 'Student' AND StudentId IS NOT NULL AND EmployeeId IS NULL) OR (MemberType = 'Faculty' AND EmployeeId IS NOT NULL AND StudentId IS NULL))` |
| **Issues** | `IssueId INT IDENTITY(1,1) PK`; `CopyId INT NOT NULL FK->BookCopies`; `MemberId INT NOT NULL FK->Members`; `IssueDate DATE NOT NULL`; `DueDate DATE NOT NULL`; `ReturnDate DATE NULL`; `RenewCount TINYINT NOT NULL DEFAULT 0` |
| **Reservations** | `ReservationId INT IDENTITY(1,1) PK`; `BookId INT NOT NULL FK->Books`; `MemberId INT NOT NULL FK->Members`; `ReservedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `Status VARCHAR(20) NOT NULL DEFAULT 'Active' CHECK IN ('Active','Fulfilled','Cancelled','Expired')` |
| **Fines** | `FineId INT IDENTITY(1,1) PK`; `IssueId INT NOT NULL FK->Issues`; `Reason VARCHAR(15) NOT NULL CHECK IN ('Overdue','Lost','Damaged')`; `Amount DECIMAL(12,2) NOT NULL CHECK (Amount >= 0)`; `DemandId BIGINT NULL FK->StudentFeeDemands`; `Status VARCHAR(15) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Billed','Paid','Waived')` |

### 2.11 Hostel & Transport

| Table | Columns, Types & Constraints |
|---|---|
| **Hostels** | `HostelId INT IDENTITY(1,1) PK`; `Name NVARCHAR(100) NOT NULL`; `Gender VARCHAR(10) NOT NULL CHECK IN ('Male','Female','CoEd')`; `WardenEmployeeId INT NULL FK->Employees`; `UX_Hostels_Name` (`WHERE IsDeleted = 0`) |
| **HostelRooms** | `RoomId INT IDENTITY(1,1) PK`; `HostelId INT NOT NULL FK->Hostels`; `Block NVARCHAR(20) NOT NULL`; `RoomNo NVARCHAR(20) NOT NULL`; `BedCapacity TINYINT NOT NULL CHECK (BedCapacity > 0)`; `MonthlyFee DECIMAL(10,2) NOT NULL DEFAULT 0`; `RowVer ROWVERSION NOT NULL`; `UX_HostelRooms_Composite` on `(HostelId, Block, RoomNo) WHERE IsDeleted = 0` *(distinct from Timetable `Rooms`)* |
| **HostelAllocations** | `AllocationId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `RoomId INT NOT NULL FK->HostelRooms`; `FromDate DATE NOT NULL`; `ToDate DATE NULL`; `MessCharge DECIMAL(10,2) NOT NULL DEFAULT 0`; `UX_HostelAllocations_ActiveStudent` on `(StudentId) WHERE ToDate IS NULL AND IsDeleted = 0` |
| **Routes** | `RouteId INT IDENTITY(1,1) PK`; `Name NVARCHAR(100) NOT NULL`; `Fare DECIMAL(10,2) NOT NULL DEFAULT 0`; `UX_Routes_Name` (`WHERE IsDeleted = 0`) |
| **Stops** | `StopId INT IDENTITY(1,1) PK`; `RouteId INT NOT NULL FK->Routes`; `Name NVARCHAR(100) NOT NULL`; `Sequence SMALLINT NOT NULL`; `Fare DECIMAL(10,2) NOT NULL CHECK (Fare >= 0)` |
| **Vehicles** | `VehicleId INT IDENTITY(1,1) PK`; `RegNo NVARCHAR(30) NOT NULL`; `Capacity SMALLINT NOT NULL CHECK (Capacity > 0)`; `DriverName NVARCHAR(100) NOT NULL`; `DriverMobile NVARCHAR(20) NOT NULL`; `RouteId INT NULL FK->Routes`; `UX_Vehicles_RegNo` (`WHERE IsDeleted = 0`) |
| **TransportAllocations** | `TransportAllocationId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `RouteId INT NOT NULL FK->Routes`; `StopId INT NOT NULL FK->Stops`; `FromDate DATE NOT NULL`; `ToDate DATE NULL`; `UX_TransportAllocations_ActiveStudent` on `(StudentId) WHERE ToDate IS NULL AND IsDeleted = 0` |

### 2.12 Communication (Including `FR-COM-04` Grievances `[Could-R1]`)

| Table | Columns, Types & Constraints |
|---|---|
| **Notices** | `NoticeId INT IDENTITY(1,1) PK`; `Title NVARCHAR(200) NOT NULL`; `Body NVARCHAR(MAX) NOT NULL`; `PublishOn DATETIME2(0) NOT NULL`; `ExpiresOn DATETIME2(0) NULL`; `AttachmentPath NVARCHAR(500) NULL`; `Status VARCHAR(15) NOT NULL DEFAULT 'Draft' CHECK IN ('Draft','Published','Archived')` |
| **NoticeTargets** | `NoticeTargetId INT IDENTITY(1,1) PK`; `NoticeId INT NOT NULL FK->Notices`; `TargetType VARCHAR(20) NOT NULL CHECK IN ('All','Role','Department','Program','Batch')`; `TargetId INT NULL` |
| **Notifications** | `NotificationId BIGINT IDENTITY(1,1) PK`; `UserId INT NOT NULL FK->Users`; `Channel VARCHAR(10) NOT NULL CHECK IN ('InApp','Email','Sms')`; `Title NVARCHAR(200) NOT NULL`; `Message NVARCHAR(1000) NOT NULL`; `DedupeKey NVARCHAR(150) NULL`; `Status VARCHAR(15) NOT NULL DEFAULT 'Queued' CHECK IN ('Queued','Processing','Sent','Failed')`; `ReadOn DATETIME2(0) NULL`; `SentOn DATETIME2(0) NULL`; `Attempts TINYINT NOT NULL DEFAULT 0`; `MaxAttempts TINYINT NOT NULL DEFAULT 5`; `NextRetryOn DATETIME2(0) NULL`; `ProviderMessageId NVARCHAR(120) NULL`; `Error NVARCHAR(500) NULL`; `UX_Notifications_DedupeKey` (`WHERE DedupeKey IS NOT NULL`); `IX_Notifications_Queue` on `(Status, NextRetryOn) INCLUDE (Channel, Attempts, MaxAttempts) WHERE Status = 'Queued' AND IsDeleted = 0` |
| **MessageTemplates** | `TemplateId INT IDENTITY(1,1) PK`; `Code NVARCHAR(50) NOT NULL`; `Channel VARCHAR(10) NOT NULL CHECK IN ('InApp','Email','Sms')`; `Subject NVARCHAR(200) NULL`; `Body NVARCHAR(MAX) NOT NULL`; `DltTemplateId NVARCHAR(50) NULL`; `UX_MessageTemplates_Code_Channel` on `(Code, Channel) WHERE IsDeleted = 0` |
| **Events** | `EventId INT IDENTITY(1,1) PK`; `Title NVARCHAR(200) NOT NULL`; `Description NVARCHAR(1000) NULL`; `StartOn DATETIME2(0) NOT NULL`; `EndOn DATETIME2(0) NOT NULL`; `Audience VARCHAR(30) NOT NULL DEFAULT 'All'`; `CHECK (EndOn >= StartOn)` |
| **Grievances** *(Fixed — `[Baseline: Release 1.0 Could (C), FR-COM-04]`)* | `TicketId INT IDENTITY(1,1) PK`; `TicketNo NVARCHAR(30) NOT NULL`; `RaisedByUserId INT NOT NULL FK->Users`; `StudentId INT NULL FK->Students`; `Category VARCHAR(30) NOT NULL CHECK IN ('Academic','Examination','Fees','Hostel','Transport','Library','Infrastructure','Other')`; `Subject NVARCHAR(200) NOT NULL`; `Description NVARCHAR(MAX) NOT NULL`; `Priority VARCHAR(10) NOT NULL DEFAULT 'Medium' CHECK IN ('Low','Medium','High','Urgent')`; `Status VARCHAR(20) NOT NULL DEFAULT 'Open' CHECK IN ('Open','InProgress','Resolved','Closed')`; `AssignedToUserId INT NULL FK->Users`; `ResolutionRemarks NVARCHAR(MAX) NULL`; `ResolvedOn DATETIME2(0) NULL`; `UX_Grievances_TicketNo` (`WHERE IsDeleted = 0`); `IX_Grievances_Status_User` |
| **GrievanceComments** *(NEW — `[Baseline: Release 1.0 Could (C), FR-COM-04]`)* | `CommentId BIGINT IDENTITY(1,1) PK`; `TicketId INT NOT NULL FK->Grievances`; `AuthorUserId INT NOT NULL FK->Users`; `CommentText NVARCHAR(2000) NOT NULL`; `IsInternalNote BIT NOT NULL DEFAULT 0`; `AttachmentPath NVARCHAR(500) NULL`; `IX_GrievanceComments_Ticket` on `(TicketId, CreatedOn)` |

### 2.13 Audit

| Table | Columns, Types & Constraints |
|---|---|
| **AuditLog** *(append-only, partitioned yearly)* | `AuditId BIGINT IDENTITY(1,1)`; `Entity NVARCHAR(100) NOT NULL`; `EntityId NVARCHAR(50) NOT NULL`; `Action VARCHAR(20) NOT NULL CHECK IN ('Create','Update','Delete','Approve','Reject','Lock','Unlock','Publish','Export')`; `OldValue NVARCHAR(MAX) NULL CHECK (OldValue IS NULL OR ISJSON(OldValue) = 1)`; `NewValue NVARCHAR(MAX) NULL CHECK (NewValue IS NULL OR ISJSON(NewValue) = 1)`; `UserId INT NULL`; `CorrelationId UNIQUEIDENTIFIER NULL`; `IpAddress NVARCHAR(45) NULL`; `Timestamp DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `PK(AuditId, Timestamp)` aligned to `PS_AuditLog_Yearly` *(exempt from `IsDeleted`/`Modified*`)* |

---

## 3. Relationships

- **One-to-One / Optional Conversion:** `Students` ↔ `Users` (`LinkedEntityType`/`LinkedEntityId`); `Applications` → `Students` (`ConvertedStudentId`, filtered UQ); `Payments` → gateway transaction (`GatewayTxnId`, filtered UQ).
- **One-to-Many:** `Departments` → `Programs` → `Courses` / `Sections` / `Batches`; `Programs` → `Students`; `Students` → `StudentFeeDemands` / `Payments` / `Marks` / `Results` / `ProfileUpdateRequests` / `AttendanceCondonations`; `Exams` → `ExamSchedules` / `HallTickets` / `Marks` / `Results`; `Notices` → `NoticeTargets`; `Hostels` → `HostelRooms` → `HostelAllocations`; `Routes` → `Stops` → `TransportAllocations`; `Grievances` → `GrievanceComments`; `Employees` → `EmployeeAttendance` ← `BiometricSyncLogs`.
- **Many-to-Many:** `Users` ↔ `Roles` (`UserRoles`); `Roles` ↔ `Permissions` (`RolePermissions`); `Students` ↔ `Guardians` (`StudentGuardians`); `Employees` ↔ `Courses` ↔ `Sections` (`SubjectAllocations`); `Payments` ↔ `StudentFeeDemands` (`PaymentDetails`).
- **Privacy Separation (`FR-FAC-06`):** `FeedbackSubmissions` links `(CycleId, StudentId, CourseId, EmployeeId)` to enforce single submission per cycle/subject, while `FeedbackResponses` links only `(CycleId, CourseId, EmployeeId, SectionId)` with **zero foreign key** to `Students` or `FeedbackSubmissions`.

---

## 4. ER Diagram (Core & Extended Domains)

```mermaid
erDiagram
    Users ||--o{ UserRoles : has
    Roles ||--o{ UserRoles : grants
    Roles ||--o{ RolePermissions : has
    Permissions ||--o{ RolePermissions : in
    Users ||--o{ RefreshTokens : owns
    Users ||--o{ UserOtps : verifies

    AcademicYears ||--o{ Semesters : contains
    Departments ||--o{ Programs : offers
    Programs ||--o{ Courses : includes
    Programs ||--o{ Sections : has
    Programs ||--o{ Batches : has
    GradeSchemes ||--o{ Programs : applies

    Programs ||--o{ Applications : receives
    Applications ||--o{ ApplicationDocuments : has
    Applications ||--o{ ApplicationStatusHistory : tracks
    Applications ||--o| Students : becomes

    Programs ||--o{ Students : enrols
    Students ||--o{ StudentGuardians : has
    Guardians ||--o{ StudentGuardians : of
    Students ||--o{ StudentEnrollments : per_term
    Students ||--o{ Promotions : promoted
    Students ||--o{ ProfileUpdateRequests : requests

    Departments ||--o{ Employees : employs
    Employees ||--o{ SubjectAllocations : teaches
    Courses ||--o{ SubjectAllocations : allocated
    Sections ||--o{ SubjectAllocations : for
    Employees ||--o{ LeaveApplications : applies
    Employees ||--o{ EmployeeAttendance : logs
    BiometricSyncLogs ||--o{ EmployeeAttendance : syncs
    FeedbackCycles ||--o{ FeedbackSubmissions : tracks
    FeedbackCycles ||--o{ FeedbackResponses : aggregates

    Sections ||--o{ TimetableEntries : scheduled
    Periods ||--o{ TimetableEntries : slot
    Rooms ||--o{ TimetableEntries : in

    Sections ||--o{ AttendanceSessions : held
    AttendanceSessions ||--o{ AttendanceDetails : records
    Students ||--o{ AttendanceDetails : marked
    Students ||--o{ AttendanceCondonations : condones

    Exams ||--o{ ExamSchedules : schedules
    Exams ||--o{ HallTickets : issues
    Exams ||--o{ Marks : collects
    Students ||--o{ Marks : scores
    Exams ||--o{ Results : produces
    Results ||--o{ ResultDetails : breaks_into

    FeeStructures ||--o{ FeeStructureDetails : defines
    FeeHeads ||--o{ FeeStructureDetails : head
    Students ||--o{ StudentFeeDemands : owes
    Students ||--o{ Payments : pays
    Payments ||--o{ PaymentDetails : allocates
    StudentFeeDemands ||--o{ PaymentDetails : settled_by
    Payments ||--o{ Refunds : refunded
    StudentFeeDemands ||--o{ FeeReminders : triggers
    AcademicYears ||--o{ LateFeeRules : configures

    Books ||--o{ BookCopies : has
    BookCopies ||--o{ Issues : issued
    Members ||--o{ Issues : borrows
    Issues ||--o{ Fines : incurs

    Hostels ||--o{ HostelRooms : has
    HostelRooms ||--o{ HostelAllocations : houses
    Routes ||--o{ Stops : has
    Routes ||--o{ TransportAllocations : serves

    Notices ||--o{ NoticeTargets : targets
    Users ||--o{ Notifications : receives
    Grievances ||--o{ GrievanceComments : discusses
```

---

## 5. Indexes (High-Frequency Queries & Filtered Uniques)

Every business-key index on mutable tables includes `WHERE isDeleted = 0`.

| Query / Pattern | Index Definition |
|---|---|
| **Student search** | `UX_Students_EnrolmentNo ON CMS.Students(EnrolmentNo) WHERE isDeleted = 0`; `IX_Students_Search ON CMS.Students(ProgramId, BatchId, SectionId, Status) INCLUDE (FirstName, LastName, EnrolmentNo) WHERE isDeleted = 0` |
| **Login & 2FA OTP** | `UX_Users_UserName`; `UX_Users_Email` (`WHERE Email IS NOT NULL AND isDeleted = 0`); `UX_UserOtps_ChallengeTokenHash`; `IX_UserOtps_User_Active` |
| **Refresh token family** | `UX_RefreshTokens_TokenHash`; `IX_RefreshTokens_TokenFamilyId ON CMS.RefreshTokens(TokenFamilyId) INCLUDE (RevokedOn)` |
| **Timetable clash & view** | `UX_TT_Section`, `UX_TT_Faculty`, `UX_TT_Room` (`WHERE isDeleted = 0`) |
| **Attendance % & shortage** | `IX_AttendanceSessions_Lookup ON CMS.AttendanceSessions(SectionId, CourseId, SessionDate) INCLUDE (IsLocked) WHERE isDeleted = 0`; `IX_AttendanceDetails_Student ON CMS.AttendanceDetails(StudentId, SessionId) INCLUDE (Status)` |
| **Marks & results** | `UX_Marks_Composite`; `IX_Results_Student ON CMS.Results(StudentId, ExamId) INCLUDE (Sgpa, Cgpa, ResultStatus) WHERE isDeleted = 0` |
| **Dues, defaulters & demands** | `IX_StudentFeeDemands_Dues ON CMS.StudentFeeDemands(StudentId, Status) INCLUDE (Amount, ConcessionAmount, LateFee, PaidAmount, DueDate) WHERE isDeleted = 0`; `IX_StudentFeeDemands_DueDate ON CMS.StudentFeeDemands(DueDate, Status) WHERE isDeleted = 0` |
| **Payments & idempotency** | `UX_Payments_ReceiptNo`; `UX_Payments_GatewayTxnId`; `UX_Payments_IdempotencyKey`; `UX_IdempotencyKeys_Key_Scope` |
| **Library circulation** | `UX_BookCopies_Barcode`; `IX_Issues_Member_Open ON CMS.Issues(MemberId, ReturnDate) INCLUDE (CopyId, DueDate) WHERE isDeleted = 0` |
| **Notification outbox** | `UX_Notifications_DedupeKey`; `IX_Notifications_Queue ON CMS.Notifications(Status, NextRetryOn) INCLUDE (Channel, Attempts, MaxAttempts) WHERE Status = 'Queued' AND isDeleted = 0` |
| **Audit viewer** | `IX_AuditLog_Entity ON CMS.AuditLog(Entity, EntityId, Timestamp DESC)`; `IX_AuditLog_User ON CMS.AuditLog(UserId, Timestamp DESC)` |

---

## 6. Access Rules (Stored-Procedure Scoping & Optional RLS)

Row-level scoping is enforced **inside stored procedures** via `@RequestingUserId INT` and `@RequestingRole VARCHAR(10)` supplied by `CMS.Api` from verified JWT claims — never from client-sent parameters:
- **Student (`STU`):** Sees own profile, attendance, marks/results, fee demands, library issues, and grievances (`StudentId = @LinkedStudentId`).
- **Parent (`PAR`):** Sees linked ward records only (`EXISTS (SELECT 1 FROM CMS.StudentGuardians sg JOIN CMS.Guardians g ON g.GuardianId = sg.GuardianId WHERE sg.StudentId = s.StudentId AND g.UserId = @RequestingUserId)`).
- **Faculty (`FAC`):** Sees students/attendance/marks strictly for sections and courses assigned in `SubjectAllocations` for the active academic year.
- **HOD (`HOD`):** Sees students, faculty, timetable, attendance, and approvals strictly within `Departments.HodEmployeeId = @LinkedEmployeeId`.
- **Defence-in-Depth (`[Production-Grade Upgrade]`):** SQL Server Row-Level Security (`CREATE SECURITY POLICY`) using `SESSION_CONTEXT(N'UserId')` set on connection open by `SqlHelper` may be layered on `Students`, `Payments`, and `Results` without altering SP signatures.

---

## 7. Audit & Append-Only Governance

- Stored procedures performing Create, Update, Delete, Approve, Reject, Lock, Publish, or Export operations insert into `CMS.AuditLog` with `OldValue` and `NewValue` JSON (`FOR JSON PATH, WITHOUT_ARRAY_WRAPPER`) and `@CorrelationId` inside the same explicit SQL transaction.
- `CMS.LoginAudit` records all authentication attempts (success, wrong credentials, account lockout, 2FA OTP verification failures).
- `AuditLog`, `LoginAudit`, `ApplicationStatusHistory`, `PaymentWebhookEvents`, `BiometricSyncLogs`, and `FeeReminders` are strictly append-only (`cms_app` cannot execute `UPDATE` or `DELETE` on `AuditLog` or `LoginAudit`).

---

## 8. Sample Seed Data

- **Roles (`11` baseline roles):** `SA` (Super Admin), `MG` (Management / Principal), `RG` (Registrar / Admin Staff), `HOD` (Head of Department), `FAC` (Faculty), `EXC` (Exam Controller), `ACC` (Accountant), `LIB` (Librarian), `WRD` (Hostel / Transport Warden), `STU` (Student), `PAR` (Parent / Guardian).
- **Permissions (canonical codes):** `users.manage`, `roles.manage`, `master.manage`, `admissions.review`, `admissions.merit`, `students.view`, `students.promote`, `students.certificates`, `faculty.manage`, `leaves.approve`, `timetable.manage`, `attendance.mark`, `attendance.approve-edit`, `attendance.condone`, `exams.schedule`, `marks.enter`, `marks.approve`, `results.process`, `results.publish`, `fees.collect`, `fees.refund`, `library.issue`, `hostel.manage`, `transport.manage`, `notices.publish`, `grievances.manage`, `reports.view`, `reports.regulatory`, `audit.view`.
- **Bootstrap Admin User:** `admin` created with a deploy-time generated CSPRNG temporary password (hashed via `PBKDF2-HMAC-SHA256`, `600,000` iterations) and `MustChangePassword = 1` (zero hardcoded credentials committed to Git; removed/rotated before Production go-live).
- **Sample Masters:**
  - `AcademicYears`: `2026-27` (`IsActive = 1`); `Departments`: `CSE`, `ECE`, `MBA`; `Programs`: `BTECH-CSE` (`UG`, `8` semesters), `MBA` (`PG`, `4` semesters).
  - `Periods`: `1–8` (`09:00–16:30` including lunch break); `LeaveTypes`: `CL` (`12.0`), `SL` (`10.0`), `EL` (`15.0`); `FeeHeads`: `TUITION`, `EXAM`, `HOSTEL`, `TRANSPORT`, `LIBRARY-FINE`.
  - **Sample Baseline CBCS 10-Point Regulation Seed (Configurable via Admin Master UI `FR-MST-03`):** `GradeSchemes` row `CBCS-10PT` (`PassMarksPercent = 40.00`, `IsDefault = 1`) with `GradeSchemeDetails`: `O` (`10.00`, `90.00–100.00`, Pass), `A+` (`9.00`, `80.00–89.99`, Pass), `A` (`8.00`, `70.00–79.99`, Pass), `B+` (`7.00`, `60.00–69.99`, Pass), `B` (`6.00`, `50.00–59.99`, Pass), `C` (`5.00`, `40.00–49.99`, Pass), `F` (`0.00`, `0.00–39.99`, Fail).
  - `MessageTemplates`: `(ATT_SHORTAGE, Email/Sms)`, `(FEE_DUE, Email/Sms/InApp)`, `(FEE_RECEIPT, Email)`, `(OTP, Email/Sms)`, `(APP_STATUS, Email/Sms)`, `(RESULT_PUBLISHED, Email/InApp)`.

---

## 9. User-Defined Table Types / TVPs (`CMS` Schema)

Defined in `DB/CMS_tables.sql` (and mirrored in `CMS.Database/UserDefinedTypes/` if SSDT is added) and passed from `CMS.DataAccess` via `SqlDbType.Structured`:

```sql
CREATE TYPE CMS.AttendanceDetailType AS TABLE (
    StudentId INT NOT NULL,
    Status    CHAR(2) NOT NULL CHECK (Status IN ('P','A','L','OD')),
    Remarks   NVARCHAR(200) NULL,
    PRIMARY KEY (StudentId)
);

CREATE TYPE CMS.MarkEntryType AS TABLE (
    StudentId     INT NOT NULL,
    MarksObtained DECIMAL(6,2) NULL,
    IsAbsent      BIT NOT NULL DEFAULT 0,
    IsMalpractice BIT NOT NULL DEFAULT 0,
    PRIMARY KEY (StudentId)
);

CREATE TYPE CMS.IdListType AS TABLE (
    Id INT NOT NULL PRIMARY KEY
);

CREATE TYPE CMS.BigIntIdListType AS TABLE (
    Id BIGINT NOT NULL PRIMARY KEY
);
```

---

## 10. Core Stored Procedure Catalog (`usp_*`)

All **12 sample SPs from `CMS-PRD-BRD-001` v1.0 §10.2** appear verbatim below alongside 22 core module workflow SPs (`34` procedures total across all modules). Every SP uses `SET NOCOUNT ON`, `TRY...CATCH` + `THROW`, and explicit transactions for multi-table writes.

| # | Module | Stored Procedure Name | Purpose | Key Parameters (`SqlParameter`) |
|---|---|---|---|---|
| 1 | `AUTH` | **`usp_AUTH_User_ValidateLogin`** *(PDF §10.2)* | Fetch user, PBKDF2 hash, lock state, `SecurityStamp`, and active roles | `@UserName NVARCHAR(200)` |
| 2 | `AUTH` | `usp_AUTH_User_RecordLoginAttempt` | Reset or increment `FailedAttempts`, set `LockoutUntil`, insert `LoginAudit` | `@UserId INT NULL`, `@UserNameTried NVARCHAR(200)`, `@Success BIT`, `@FailureReason VARCHAR(50) NULL`, `@IpAddress NVARCHAR(45)`, `@UserAgent NVARCHAR(500)` |
| 3 | `AUTH` | `usp_AUTH_RefreshToken_Rotate` | Atomic rotation + reuse-detection chain revocation across `TokenFamilyId` | `@OldTokenHash NVARCHAR(128)`, `@NewTokenHash NVARCHAR(128)`, `@TokenFamilyId UNIQUEIDENTIFIER`, `@ExpiresOn DATETIME2(0)`, `@IpAddress NVARCHAR(45)`, `@IsReuseDetected BIT OUTPUT` |
| 4 | `AUTH` | `usp_AUTH_Otp_Create` | Store hashed 2FA/reset OTP and opaque challenge token in `UserOtps` | `@UserId INT`, `@Purpose VARCHAR(20)`, `@Channel VARCHAR(10)`, `@OtpHash NVARCHAR(128)`, `@ChallengeTokenHash NVARCHAR(128)`, `@ExpiresOn DATETIME2(0)`, `@CreatedByIp NVARCHAR(45)` |
| 5 | `AUTH` | `usp_AUTH_Otp_Verify` | Validate challenge expiry, `Attempts < MaxAttempts` (`5`), and OTP hash | `@ChallengeTokenHash NVARCHAR(128)`, `@OtpHash NVARCHAR(128)`, `@UserId INT OUTPUT`, `@IsValid BIT OUTPUT`, `@RemainingAttempts TINYINT OUTPUT` |
| 6 | `MST` | `usp_MST_AcademicYear_Activate` | Deactivate current active academic year and activate target in one transaction | `@AcademicYearId INT`, `@RequestingUserId INT`, `@CorrelationId UNIQUEIDENTIFIER` |
| 7 | `MST` | `usp_MST_Catalog_CRUD` | Paged `OFFSET/FETCH` listing, insert/update/soft-delete + `AuditLog` per master | `@Entity NVARCHAR(50)`, `@Action VARCHAR(15)`, `@PayloadJson NVARCHAR(MAX)`, `@PageNo INT`, `@PageSize INT`, `@SortBy NVARCHAR(50)`, `@SortDir VARCHAR(4)`, `@RequestingUserId INT`, `@CorrelationId UNIQUEIDENTIFIER`, `@TotalCount INT OUTPUT` |
| 8 | `ADM` | **`usp_ADM_Application_Insert`** *(PDF §10.2)* | Generate `ApplicationNo` (`Seq_ApplicationNo`), insert `PaymentPending`, store `ConsentGivenOn` & `TrackingTokenHash` | `@ProgramId INT`, `@AcademicYearId INT`, applicant fields, `@ConsentGivenOn DATETIME2(0)`, `@TrackingTokenHash NVARCHAR(128)`, `@ApplicationId INT OUTPUT`, `@ApplicationNo NVARCHAR(30) OUTPUT` |
| 9 | `ADM` | `usp_ADM_Application_TransitionStatus` | Enforce status state machine, insert `ApplicationStatusHistory` + `AuditLog` | `@ApplicationId INT`, `@ToStatus VARCHAR(20)`, `@Remarks NVARCHAR(500)`, `@RequestingUserId INT`, `@CorrelationId UNIQUEIDENTIFIER` |
| 10 | `ADM` | **`usp_ADM_MeritList_Generate`** *(PDF §10.2)* | Compute ranked `MeritLists` & `MeritListItems` by criteria & `Quotas` | `@ProgramId INT`, `@AcademicYearId INT`, `@Criteria NVARCHAR(MAX)`, `@RequestingUserId INT`, `@MeritListId INT OUTPUT` |
| 11 | `ADM` | `usp_ADM_Application_ConfirmToStudent` | Convert `Admitted` application to `Students` (`Seq_EnrolmentNo`) + `Users` + `Guardians` | `@ApplicationId INT`, `@BatchId INT`, `@SectionId INT`, `@RequestingUserId INT`, `@StudentId INT OUTPUT`, `@EnrolmentNo NVARCHAR(30) OUTPUT` |
| 12 | `STU` | **`usp_STU_Student_Search`** *(PDF §10.2)* | Paged search scoped by `@RequestingUserId`/`@RequestingRole` (`OFFSET/FETCH`) | `@Search NVARCHAR(100)`, `@ProgramId INT NULL`, `@BatchId INT NULL`, `@SectionId INT NULL`, `@Status VARCHAR(15) NULL`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@PageNo INT`, `@PageSize INT`, `@TotalCount INT OUTPUT` |
| 13 | `STU` | `usp_STU_Student_Get360` | Multi-resultset 360 view (profile, attendance %, results, dues, library, hostel) | `@StudentId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 14 | `STU` | `usp_STU_Promotion_Execute` | Bulk semester promotion (`IdListType` TVP) + `Promotions` + `StudentEnrollments` | `@FromYearId INT`, `@ToYearId INT`, `@ToSemesterNo TINYINT`, `@StudentIds CMS.IdListType READONLY`, `@RequestingUserId INT`, `@CorrelationId UNIQUEIDENTIFIER` |
| 15 | `STU` | `usp_STU_ProfileUpdateRequest_Decide` | Approve/reject `ProfileUpdateRequests` with `RowVer` check + update `Students` + `AuditLog` | `@RequestId INT`, `@Decision VARCHAR(20)`, `@ReviewRemarks NVARCHAR(500)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@CorrelationId UNIQUEIDENTIFIER` |
| 16 | `FAC` | `usp_FAC_Leave_Apply` | Validate available `LeaveBalances` and insert pending `LeaveApplications` | `@EmployeeId INT`, `@LeaveTypeId INT`, `@FromDate DATE`, `@ToDate DATE`, `@Days DECIMAL(4,1)`, `@Reason NVARCHAR(500)`, `@RequestingUserId INT`, `@LeaveId INT OUTPUT` |
| 17 | `FAC` | `usp_FAC_Leave_Decide` | Approve/reject `LeaveApplications` with `RowVer` check and deduct `LeaveBalances` | `@LeaveId INT`, `@Decision VARCHAR(20)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@CorrelationId UNIQUEIDENTIFIER` |
| 18 | `TT` | `usp_TT_Entry_Upsert` | 3-way clash check (Section/Faculty/Room) + upsert `TimetableEntries` + `AuditLog` | `@AcademicYearId INT`, `@SectionId INT`, `@DayOfWeek TINYINT`, `@PeriodId INT`, `@CourseId INT`, `@EmployeeId INT`, `@RoomId INT`, `@RequestingUserId INT`, `@CorrelationId UNIQUEIDENTIFIER` |
| 19 | `ATT` | **`usp_ATT_Attendance_SaveBulk`** *(PDF §10.2)* | Insert `AttendanceSessions` + `AttendanceDetails` (`TVP`), detect `<75%`, queue `AttendanceAlerts` & `Notifications` | `@SessionInfo NVARCHAR(MAX)` (`AcademicYearId`, `SectionId`, `CourseId`, `EmployeeId`, `PeriodId`, `SessionDate`, `TimetableEntryId`), `@Details CMS.AttendanceDetailType READONLY`, `@SessionId BIGINT OUTPUT`, `@AlertsQueued INT OUTPUT` |
| 20 | `ATT` | **`usp_ATT_Report_Shortage`** *(PDF §10.2)* | List students below threshold factoring approved `AttendanceCondonations` | `@SectionId INT`, `@CourseId INT NULL`, `@Threshold DECIMAL(5,2)`, `@FromDate DATE`, `@ToDate DATE` |
| 21 | `ATT` | `usp_ATT_Biometric_SyncBatch` | Upsert `EmployeeAttendance` + write `BiometricSyncLogs` idempotently (`FR-ATT-06`) | `@DeviceId NVARCHAR(50)`, `@SourceType VARCHAR(20)`, `@BatchRef NVARCHAR(100)`, `@RowsJson NVARCHAR(MAX)`, `@SyncLogId BIGINT OUTPUT` |
| 22 | `EXM` | `usp_EXM_HallTicket_Generate` | Check attendance % & fee dues; generate eligible + exception list (`Seq_HallTicketNo`) | `@ExamId INT`, `@ProgramId INT`, `@RequestingUserId INT` |
| 23 | `EXM` | **`usp_EXM_Marks_SaveBulk`** *(PDF §10.2)* | Validate `MaxMarks` & lock state; merge `Marks` (`TVP`, incl. `IsMalpractice`) + `AuditLog` | `@ExamId INT`, `@CourseId INT`, `@ExamTypeId INT`, `@Marks CMS.MarkEntryType READONLY`, `@RequestingUserId INT`, `@CorrelationId UNIQUEIDENTIFIER` |
| 24 | `EXM` | **`usp_EXM_Result_Process`** *(PDF §10.2)* | Verify all marks locked; compute weighted totals, grades, SGPA, CGPA, backlogs | `@ExamId INT`, `@ProgramId INT`, `@Semester TINYINT`, `@RequestingUserId INT`, `@ProcessedCount INT OUTPUT` |
| 25 | `FEE` | **`usp_FEE_Demand_Generate`** *(PDF §10.2)* | Bulk generate `StudentFeeDemands` for term from `FeeStructureDetails` | `@AcademicYearId INT`, `@ProgramId INT`, `@Term TINYINT`, `@RequestingUserId INT`, `@DemandsCreated INT OUTPUT` |
| 26 | `FEE` | **`usp_FEE_Payment_Insert`** *(PDF §10.2)* | Atomic payment + `PaymentDetails` + update `StudentFeeDemands` (`RowVer`) + `Seq_ReceiptNo` + `IdempotencyKeys` + queue receipt notification | `@StudentId INT`, `@Amount DECIMAL(12,2)`, `@Mode VARCHAR(15)`, `@TxnRef NVARCHAR(100)`, `@GatewayTxnId NVARCHAR(100) NULL`, `@IdempotencyKey NVARCHAR(100) NULL`, `@AllocationsJson NVARCHAR(MAX)`, `@RequestingUserId INT`, `@PaymentId BIGINT OUTPUT`, `@ReceiptNo NVARCHAR(30) OUTPUT` |
| 27 | `FEE` | `usp_FEE_Webhook_Process` | Dedupe `PaymentWebhookEvents.EventKey`, reconcile `Payments` & demands/applications | `@Provider VARCHAR(30)`, `@EventKey NVARCHAR(150)`, `@Payload NVARCHAR(MAX)`, `@SignatureValid BIT`, `@GatewayOrderId NVARCHAR(100)`, `@GatewayTxnId NVARCHAR(100)` |
| 28 | `LIB` | **`usp_LIB_Book_Issue`** *(PDF §10.2)* | `UPDLOCK` check `BookCopies.Status = 'Available'` & `Members.BorrowLimit`; insert `Issues` | `@CopyId INT`, `@MemberId INT`, `@DueDate DATE`, `@RequestingUserId INT`, `@IssueId INT OUTPUT` |
| 29 | `LIB` | `usp_LIB_Book_Return` | Compute overdue fine; insert `Fines` + linked `StudentFeeDemands` (`SourceType = 'LibraryFine'`) | `@IssueId INT`, `@ReturnDate DATE`, `@RequestingUserId INT`, `@FineAmount DECIMAL(12,2) OUTPUT` |
| 30 | `HST` | `usp_HST_Room_Allocate` | Check `HostelRooms.BedCapacity` (`UPDLOCK`), insert allocation + hostel/mess fee demand | `@StudentId INT`, `@RoomId INT`, `@FromDate DATE`, `@MessCharge DECIMAL(10,2)`, `@RequestingUserId INT` |
| 31 | `TRN` | `usp_TRN_Route_Allocate` | Check `Vehicles.Capacity` (`UPDLOCK`), insert transport allocation + stop fee demand | `@StudentId INT`, `@RouteId INT`, `@StopId INT`, `@FromDate DATE`, `@RequestingUserId INT` |
| 32 | `COM` | `usp_COM_Notifications_DequeueBatch` | `UPDLOCK, READPAST` claim queued notifications for background outbox worker | `@BatchSize INT`, `@WorkerId NVARCHAR(50)` |
| 33 | `RPT` | **`usp_RPT_Dashboard_Admin`** *(PDF §10.2)* | Role-scoped KPIs & chart series for Admin / Management dashboard | `@AcademicYearId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 34 | `AUD` | `usp_AUD_AuditLog_Search` | Paged read-only `AuditLog` search (`Entity`, `EntityId`, `UserId`, date range, `OFFSET/FETCH`) | `@Entity NVARCHAR(100)`, `@EntityId NVARCHAR(50)`, `@UserId INT NULL`, `@FromDate DATETIME2(0)`, `@ToDate DATETIME2(0)`, `@PageNo INT`, `@PageSize INT`, `@TotalCount INT OUTPUT` |

---

## 11. Concurrency, Sequences & 7-Year `AuditLog` Partitioning (`[Production-Grade Upgrade]`)

### 11.1 `ROWVERSION` Optimistic Concurrency
- `rowVersion ROWVERSION NOT NULL` is enforced on mutable tables (including high-contention tables: `StudentFeeDemands`, `Payments`, `Marks`, `BookCopies`, `HostelRooms`, `ProfileUpdateRequests`, `AttendanceCondonations`, `LeaveApplications`, `Revaluations`).
- Every update SP accepts `@RowVer BINARY(8)` and filters `WHERE <PK> = @Id AND rowVersion = @RowVer`. When `@@ROWCOUNT = 0`, the SP throws SQL error `50009` (`CONCURRENCY_CONFLICT`), which `CMS.DataAccess` / `CMS.Api` maps to HTTP `409 Conflict`.

### 11.2 SQL `SEQUENCE` Objects & Gap-Safe Sequential Numbering
- Define four schema sequences in `DB/CMS_tables.sql` (`START WITH 1 INCREMENT BY 1 NO CYCLE`):
  - `CMS.Seq_ApplicationNo` (e.g., `APP-2026-000001`)
  - `CMS.Seq_EnrolmentNo` (e.g., `ENR-2026-000001`)
  - `CMS.Seq_HallTicketNo` (e.g., `HT-2026-000001`)
  - `CMS.Seq_ReceiptNo` (e.g., `RCP-2627-000001`)
- **Trade-off Note:** `NEXT VALUE FOR CMS.Seq_*` provides high-throughput lock-free uniqueness under peak load (`1,500` concurrent users). If statutory accounting audit requires zero numeric gaps on `ReceiptNo` (even across rolled-back payments), maintain a `CMS.ReceiptCounters(AcademicYearId INT PK, LastNumber INT NOT NULL)` row updated with `UPDLOCK, HOLDLOCK` inside the payment commit transaction.

### 11.3 7-Year `AuditLog` Partitioning & Archival (`NFR-10`)
- Partition `CMS.AuditLog` on `Timestamp DATETIME2(0)` using yearly range boundaries (`PF_AuditLog_Yearly` + `PS_AuditLog_Yearly` — supported in SQL Server 2016 SP1+ Standard through **SQL Server 2019/2022/2025**).
- Enable **`DATA_COMPRESSION = PAGE`** on historical yearly partitions (`> 1 year` old), reducing storage footprint by ~`60–75%`.
- **Annual Retention & Purge Workflow:** Keep 7 active yearly partitions online (`NFR-10`). Annually, a scheduled DBA job executes `ALTER TABLE CMS.AuditLog SWITCH PARTITION 1 TO CMS.AuditLog_Archive_YYYY`, exports the switched staging table to immutable compressed Parquet/JSON in cold archive storage with SHA-256 verification, and `TRUNCATE`s the staging partition with **zero locking** on active transactions.

---

## 12. Migration & Deployment Order (`DB/CMS_tables.sql`, `DB/CMS_sample_data.sql`, `DB/CMS_Procedures_<module>.sql`)

0. Schema (`CMS`) & Database Options (`READ_COMMITTED_SNAPSHOT ON`)
1. Partition Functions & Schemes (`PF_AuditLog_Yearly`, `PS_AuditLog_Yearly`)
2. Sequences (`CMS.Seq_ApplicationNo`, `CMS.Seq_EnrolmentNo`, `CMS.Seq_HallTicketNo`, `CMS.Seq_ReceiptNo`)
3. User-Defined Table Types (`CMS.AttendanceDetailType`, `CMS.MarkEntryType`, `CMS.IdListType`, `CMS.BigIntIdListType`)
4. Security tables (`CMS.Users`, `CMS.Roles`, `CMS.Permissions`, `CMS.UserRoles`, `CMS.RolePermissions`, `CMS.RefreshTokens`, `CMS.LoginAudit`, `CMS.PasswordResetTokens`, `CMS.UserOtps`)
5. Master tables (`CMS.GradeSchemes`, `CMS.GradeSchemeDetails`, `CMS.AcademicYears`, `CMS.Semesters`, `CMS.Departments`, `CMS.Programs`, `CMS.Courses`, `CMS.Sections`, `CMS.Batches`, `CMS.Holidays`, `CMS.InstitutionProfile`)
6. Staff tables (`CMS.Employees`, `CMS.Qualifications`, `CMS.SubjectAllocations`, `CMS.LeaveTypes`, `CMS.LeaveApplications`, `CMS.LeaveBalances`, `CMS.FeedbackCycles`, `CMS.FeedbackSubmissions`, `CMS.FeedbackResponses`) — *alter `CMS.Departments.HodEmployeeId` FK afterwards*
7. Admissions & Fees foundation — *note circular/cross-reference: `CMS.Applications.ApplicationFeePaymentId` FK -> `CMS.Payments` and `CMS.Applications.ConvertedStudentId` FK -> `CMS.Students` are added via `ALTER TABLE` after `Students` and `Payments` are created* (`CMS.Applications`, `CMS.ApplicationDocuments`, `CMS.ApplicationStatusHistory`, `CMS.Quotas`, `CMS.MeritLists`, `CMS.MeritListItems`)
8. Student tables (`CMS.Students`, `CMS.Guardians`, `CMS.StudentGuardians`, `CMS.StudentDocuments`, `CMS.StudentAcademicHistory`, `CMS.StudentEnrollments`, `CMS.Promotions`, `CMS.ProfileUpdateRequests`)
9. Timetable tables (`CMS.Periods`, `CMS.Rooms`, `CMS.TimetableEntries`, `CMS.Substitutions`)
10. Attendance tables (`CMS.AttendanceSessions`, `CMS.AttendanceDetails`, `CMS.AttendanceEditRequests`, `CMS.AttendanceAlerts`, `CMS.AttendanceCondonations`, `CMS.BiometricSyncLogs`, `CMS.EmployeeAttendance`, `CMS.BiometricRawPunches`)
11. Exams tables (`CMS.ExamTypes`, `CMS.Exams`, `CMS.ExamSchedules`, `CMS.HallTickets`, `CMS.Marks`, `CMS.Results`, `CMS.ResultDetails`, `CMS.Revaluations`)
12. Communication & Notifications (`CMS.Notices`, `CMS.NoticeTargets`, `CMS.Notifications`, `CMS.MessageTemplates`, `CMS.Events`, `CMS.Grievances`, `CMS.GrievanceComments`) — *deployed before `CMS.FeeReminders` which references `CMS.Notifications`*
13. Fees tables (`CMS.FeeHeads`, `CMS.FeeStructures`, `CMS.FeeStructureDetails`, `CMS.StudentFeeDemands`, `CMS.Payments`, `CMS.PaymentDetails`, `CMS.Concessions`, `CMS.Refunds`, `CMS.PaymentWebhookEvents`, `CMS.LateFeeRules`, `CMS.FeeReminders`, `CMS.AccountingExports`, `CMS.IdempotencyKeys`) — *deployed before Library fines & Hostel/Transport fee linkages*
14. Library tables (`CMS.Books`, `CMS.BookCopies`, `CMS.Members`, `CMS.Issues`, `CMS.Reservations`, `CMS.Fines`)
15. Hostel & Transport tables (`CMS.Hostels`, `CMS.HostelRooms`, `CMS.HostelAllocations`, `CMS.Routes`, `CMS.Stops`, `CMS.Vehicles`, `CMS.TransportAllocations`)
16. Audit table (`CMS.AuditLog` on `PS_AuditLog_Yearly`)
17. Nonclustered FK & query indexes → 18. Modular Stored Procedures (`DB/CMS_Procedures_*.sql`) → 19. Seed & Sample Data (`DB/CMS_sample_data.sql`) → 20. Permissions (`GRANT EXECUTE ON SCHEMA::CMS TO cms_app`).
