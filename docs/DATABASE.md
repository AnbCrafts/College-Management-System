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
| **ProfileUpdateRequests** *(NEW — `FR-POR-04`)* | `RequestId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `RequestedByUserId INT NOT NULL FK->Users`; `FieldName NVARCHAR(50) NOT NULL CHECK IN ('Mobile','Email','Address','PhotoPath','GuardianMobile','GuardianEmail')`; `OldValue NVARCHAR(500) NULL`; `NewValue NVARCHAR(500) NOT NULL`; `SupportingDocPath NVARCHAR(500) NULL`; `Reason NVARCHAR(500) NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected','Cancelled')`; `ReviewedBy INT NULL FK->Users`; `ReviewedOn DATETIME2(0) NULL`; `ReviewRemarks NVARCHAR(500) NULL`; `rowVersion ROWVERSION NOT NULL`; `IX_ProfileUpdateRequests_Student_Status` (`WHERE IsDeleted = 0`); `IX_ProfileUpdateRequests_Pending` (`WHERE Status = 'Pending' AND IsDeleted = 0`) |

### 2.5 Faculty & Staff (Including `FR-FAC-06` Anonymous Feedback `[Could-R1]`)

| Table | Columns, Types & Constraints |
|---|---|
| **Employees** | `EmployeeId INT IDENTITY(1,1) PK`; `EmployeeCode NVARCHAR(30) NOT NULL`; `FirstName NVARCHAR(100) NOT NULL`; `LastName NVARCHAR(100) NOT NULL`; `Email NVARCHAR(200) NOT NULL`; `Mobile NVARCHAR(20) NOT NULL`; `DOB DATE NOT NULL`; `Gender VARCHAR(15) NOT NULL`; `DepartmentId INT NOT NULL FK->Departments`; `Designation NVARCHAR(100) NOT NULL`; `JoiningDate DATE NOT NULL`; `ExperienceYears DECIMAL(4,1) NOT NULL DEFAULT 0`; `EmployeeType VARCHAR(15) NOT NULL CHECK IN ('Teaching','NonTeaching')`; `Status VARCHAR(20) NOT NULL DEFAULT 'Active'`; `UX_Employees_Code` (`WHERE IsDeleted = 0`) |
| **Qualifications** | `QualificationId INT IDENTITY(1,1) PK`; `EmployeeId INT NOT NULL FK->Employees`; `Degree NVARCHAR(100) NOT NULL`; `University NVARCHAR(150) NOT NULL`; `Year SMALLINT NOT NULL` |
| **SubjectAllocations** | `AllocationId INT IDENTITY(1,1) PK`; `EmployeeId INT NOT NULL FK->Employees`; `CourseId INT NOT NULL FK->Courses`; `SectionId INT NOT NULL FK->Sections`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `WeeklyHours TINYINT NOT NULL`; `UX_SubjectAllocations` on `(CourseId, SectionId, AcademicYearId, EmployeeId) WHERE IsDeleted = 0` |
| **LeaveTypes** | `LeaveTypeId INT IDENTITY(1,1) PK`; `Code NVARCHAR(15) NOT NULL`; `Name NVARCHAR(80) NOT NULL`; `AnnualQuota DECIMAL(4,1) NOT NULL`; `UX_LeaveTypes_Code` (`WHERE IsDeleted = 0`) |
| **LeaveApplications** | `LeaveId INT IDENTITY(1,1) PK`; `EmployeeId INT NOT NULL FK->Employees`; `LeaveTypeId INT NOT NULL FK->LeaveTypes`; `FromDate DATE NOT NULL`; `ToDate DATE NOT NULL`; `Days DECIMAL(4,1) NOT NULL`; `Reason NVARCHAR(500) NOT NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected','Cancelled')`; `ApprovedBy INT NULL FK->Users`; `DecisionOn DATETIME2(0) NULL`; `rowVersion ROWVERSION NOT NULL`; `CHECK (ToDate >= FromDate)` |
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
| **AttendanceCondonations** *(NEW — `FR-ATT-05`)* | `CondonationId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `SemesterNo TINYINT NOT NULL`; `CourseId INT NULL FK->Courses` *(`NULL` = overall semester condonation)*; `RecordedPercent DECIMAL(5,2) NOT NULL`; `CondonedPercent DECIMAL(5,2) NOT NULL CHECK (CondonedPercent > 0 AND CondonedPercent <= 100)`; `Reason NVARCHAR(500) NOT NULL`; `SupportingDocPath NVARCHAR(500) NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected')`; `RequestedBy INT NOT NULL FK->Users`; `ApprovedBy INT NULL FK->Users`; `DecisionOn DATETIME2(0) NULL`; `Remarks NVARCHAR(500) NULL`; `rowVersion ROWVERSION NOT NULL`; `UX_AttendanceCondonations_Course` (`WHERE CourseId IS NOT NULL AND Status = 'Approved' AND IsDeleted = 0`); `UX_AttendanceCondonations_Overall` (`WHERE CourseId IS NULL AND Status = 'Approved' AND IsDeleted = 0`); `IX_AttendanceCondonations_Lookup` |
| **BiometricSyncLogs** *(NEW — `[Baseline: Release 1.0 Could (C), FR-ATT-06]`, append-only)* | `SyncLogId BIGINT IDENTITY(1,1) PK`; `DeviceId NVARCHAR(50) NOT NULL`; `SourceType VARCHAR(20) NOT NULL CHECK IN ('CsvUpload','DbPoll','PushApi')`; `BatchRef NVARCHAR(100) NOT NULL`; `WatermarkTimestamp DATETIME2(0) NULL`; `RecordsRead INT NOT NULL DEFAULT 0`; `RecordsInserted INT NOT NULL DEFAULT 0`; `RecordsSkippedDuplicate INT NOT NULL DEFAULT 0`; `RecordsFailed INT NOT NULL DEFAULT 0`; `Status VARCHAR(20) NOT NULL CHECK IN ('Started','Completed','PartialSuccess','Failed')`; `ErrorSummary NVARCHAR(MAX) NULL`; `SyncedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `createdBy NVARCHAR(100) NOT NULL`; `createdAt DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()` *(exempt from `IsDeleted`/`Modified*`)*; `IX_BiometricSyncLogs_Device_Time` |
| **EmployeeAttendance** *(NEW — `FR-ATT-06`, `FR-FAC-05`)* | `EmployeeAttendanceId BIGINT IDENTITY(1,1) PK`; `EmployeeId INT NOT NULL FK->Employees`; `AttendanceDate DATE NOT NULL`; `InTime DATETIME2(0) NULL`; `OutTime DATETIME2(0) NULL`; `WorkMinutes AS DATEDIFF(MINUTE, InTime, OutTime) PERSISTED`; `Status VARCHAR(15) NOT NULL CHECK IN ('Present','Absent','HalfDay','OnLeave','Holiday','WeekOff')`; `Source VARCHAR(20) NOT NULL CHECK IN ('Biometric','ManualCsv','LeaveSync')`; `DeviceId NVARCHAR(50) NULL`; `LastSyncLogId BIGINT NULL FK->BiometricSyncLogs`; `UX_EmployeeAttendance_Emp_Date` (`WHERE IsDeleted = 0`); `IX_EmployeeAttendance_Date` (`INCLUDE (EmployeeId, Status, WorkMinutes) WHERE IsDeleted = 0`) |
| **BiometricRawPunches** *(NEW Optional Staging — `FR-ATT-06`)* | `PunchId BIGINT IDENTITY(1,1) PK`; `DeviceId NVARCHAR(50) NOT NULL`; `DeviceEmployeeCode NVARCHAR(50) NOT NULL`; `EmployeeId INT NULL FK->Employees`; `PunchTime DATETIME2(0) NOT NULL`; `SyncLogId BIGINT NOT NULL FK->BiometricSyncLogs`; `UX_BiometricRawPunches_Device_Emp_Time` on `(DeviceId, DeviceEmployeeCode, PunchTime)` *(for multi-punch IN/OUT pairing prior to daily rollup into `EmployeeAttendance`)* |

### 2.8 Examinations & Results

| Table | Columns, Types & Constraints |
|---|---|
| **ExamTypes** | `ExamTypeId INT IDENTITY(1,1) PK`; `Name NVARCHAR(60) NOT NULL`; `Category VARCHAR(20) NOT NULL CHECK IN ('Internal','MidTerm','Practical','SemesterEnd')`; `WeightagePercent DECIMAL(5,2) NOT NULL CHECK (WeightagePercent > 0 AND WeightagePercent <= 100)` |
| **Exams** | `ExamId INT IDENTITY(1,1) PK`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `SemesterNo TINYINT NOT NULL`; `ProgramId INT NOT NULL FK->Programs`; `Name NVARCHAR(120) NOT NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Draft' CHECK IN ('Draft','Scheduled','MarksOpen','MarksLocked','Processed','Published')` |
| **ExamSchedules** | `ScheduleId INT IDENTITY(1,1) PK`; `ExamId INT NOT NULL FK->Exams`; `CourseId INT NOT NULL FK->Courses`; `ExamTypeId INT NOT NULL FK->ExamTypes`; `ExamDate DATE NOT NULL`; `StartTime TIME(0) NOT NULL`; `EndTime TIME(0) NOT NULL`; `MaxMarks DECIMAL(6,2) NOT NULL CHECK (MaxMarks > 0)`; `RoomId INT NULL FK->Rooms`; `InvigilatorEmployeeId INT NULL FK->Employees`; `UX_ExamSchedules` on `(ExamId, CourseId, ExamTypeId) WHERE IsDeleted = 0` |
| **HallTickets** | `HallTicketId INT IDENTITY(1,1) PK`; `ExamId INT NOT NULL FK->Exams`; `StudentId INT NOT NULL FK->Students`; `HallTicketNo NVARCHAR(30) NOT NULL`; `IsEligible BIT NOT NULL`; `WithheldReason NVARCHAR(300) NULL`; `GeneratedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `UX_HallTickets_No` (`WHERE IsDeleted = 0`); `UX_HallTickets_Exam_Student` on `(ExamId, StudentId) WHERE IsDeleted = 0` |
| **Marks** | `MarkId BIGINT IDENTITY(1,1) PK`; `ExamId INT NOT NULL FK->Exams`; `CourseId INT NOT NULL FK->Courses`; `ExamTypeId INT NOT NULL FK->ExamTypes`; `ExamScheduleId INT NULL FK->ExamSchedules`; `StudentId INT NOT NULL FK->Students`; `MarksObtained DECIMAL(6,2) NULL`; `IsAbsent BIT NOT NULL DEFAULT 0`; `IsMalpractice BIT NOT NULL DEFAULT 0`; `IsLocked BIT NOT NULL DEFAULT 0`; `EnteredBy INT NULL FK->Users`; `EnteredOn DATETIME2(0) NULL`; `ApprovedBy INT NULL FK->Users`; `ApprovedOn DATETIME2(0) NULL`; `rowVersion ROWVERSION NOT NULL`; `UX_Marks_Composite` on `(ExamId, CourseId, ExamTypeId, StudentId) WHERE IsDeleted = 0` *(max-marks checked in SP against `ExamSchedules.MaxMarks`)* |
| **Results** | `ResultId INT IDENTITY(1,1) PK`; `ExamId INT NOT NULL FK->Exams`; `StudentId INT NOT NULL FK->Students`; `TotalMarks DECIMAL(8,2) NOT NULL`; `Percentage DECIMAL(5,2) NOT NULL`; `Sgpa DECIMAL(4,2) NOT NULL`; `Cgpa DECIMAL(4,2) NOT NULL`; `ResultStatus VARCHAR(15) NOT NULL CHECK IN ('Pass','Fail','Withheld')`; `BacklogCount INT NOT NULL DEFAULT 0`; `PublishedOn DATETIME2(0) NULL`; `UX_Results_Exam_Student` on `(ExamId, StudentId) WHERE IsDeleted = 0` |
| **ResultDetails** | `ResultDetailId INT IDENTITY(1,1) PK`; `ResultId INT NOT NULL FK->Results`; `CourseId INT NOT NULL FK->Courses`; `Credits DECIMAL(4,1) NOT NULL`; `InternalMarks DECIMAL(6,2) NOT NULL DEFAULT 0`; `ExternalMarks DECIMAL(6,2) NOT NULL DEFAULT 0`; `TotalMarks DECIMAL(6,2) NOT NULL`; `Grade NVARCHAR(4) NOT NULL`; `GradePoint DECIMAL(4,2) NOT NULL`; `IsPass BIT NOT NULL` |
| **Revaluations** | `RevaluationId INT IDENTITY(1,1) PK`; `MarkId BIGINT NOT NULL FK->Marks`; `RequestedBy INT NOT NULL FK->Users`; `OldMarks DECIMAL(6,2) NOT NULL`; `NewMarks DECIMAL(6,2) NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected')`; `Remarks NVARCHAR(500) NULL`; `DecisionBy INT NULL FK->Users`; `DecisionOn DATETIME2(0) NULL`; `rowVersion ROWVERSION NOT NULL` |

### 2.9 Fees & Finance (Including Exports & Idempotency)

| Table | Columns, Types & Constraints |
|---|---|
| **FeeHeads** | `FeeHeadId INT IDENTITY(1,1) PK`; `Code NVARCHAR(25) NOT NULL`; `Name NVARCHAR(100) NOT NULL`; `HeadType VARCHAR(20) NOT NULL CHECK IN ('Tuition','Exam','Hostel','Transport','Library','Misc')`; `UX_FeeHeads_Code` (`WHERE IsDeleted = 0`) |
| **FeeStructures** | `FeeStructureId INT IDENTITY(1,1) PK`; `ProgramId INT NOT NULL FK->Programs`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `YearNo TINYINT NOT NULL`; `Category NVARCHAR(30) NOT NULL`; `Name NVARCHAR(120) NOT NULL` |
| **FeeStructureDetails** | `FeeStructureDetailId INT IDENTITY(1,1) PK`; `FeeStructureId INT NOT NULL FK->FeeStructures`; `FeeHeadId INT NOT NULL FK->FeeHeads`; `Term TINYINT NOT NULL`; `Amount DECIMAL(12,2) NOT NULL CHECK (Amount >= 0)`; `DueDate DATE NOT NULL` |
| **StudentFeeDemands** | `DemandId BIGINT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `FeeStructureDetailId INT NULL FK->FeeStructureDetails`; `FeeHeadId INT NOT NULL FK->FeeHeads`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `Term TINYINT NOT NULL`; `SourceType VARCHAR(20) NOT NULL DEFAULT 'FeeStructure' CHECK IN ('FeeStructure','LibraryFine','HostelMess','Transport','LateFee','Misc')`; `SourceEntityId BIGINT NULL`; `Amount DECIMAL(12,2) NOT NULL`; `ConcessionAmount DECIMAL(12,2) NOT NULL DEFAULT 0`; `LateFee DECIMAL(12,2) NOT NULL DEFAULT 0`; `PaidAmount DECIMAL(12,2) NOT NULL DEFAULT 0`; `DueDate DATE NOT NULL`; `Status VARCHAR(15) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Partial','Paid','Cancelled')`; `rowVersion ROWVERSION NOT NULL`; `UX_StudentFeeDemands_Structure` on `(StudentId, FeeHeadId, AcademicYearId, Term) WHERE FeeStructureDetailId IS NOT NULL AND IsDeleted = 0`; `UX_StudentFeeDemands_Source` on `(SourceType, SourceEntityId) WHERE SourceEntityId IS NOT NULL AND IsDeleted = 0` *(permits multiple library fines or misc charges in the same term)* |
| **Payments** | `PaymentId BIGINT IDENTITY(1,1) PK`; `ReceiptNo NVARCHAR(30) NOT NULL`; `StudentId INT NULL FK->Students`; `ApplicationId INT NULL FK->Applications`; `Mode VARCHAR(15) NOT NULL CHECK IN ('Cash','Cheque','DD','Online')`; `TotalAmount DECIMAL(12,2) NOT NULL CHECK (TotalAmount > 0)`; `PaymentDate DATETIME2(0) NOT NULL`; `GatewayOrderId NVARCHAR(100) NULL`; `GatewayTxnId NVARCHAR(100) NULL`; `IdempotencyKey NVARCHAR(100) NULL`; `Status VARCHAR(15) NOT NULL CHECK IN ('Pending','Success','Failed','Refunded')`; `CollectedBy INT NULL FK->Users`; `RefundBankAccountEncrypted VARBINARY(256) NULL` *(Always Encrypted scope)*; `rowVersion ROWVERSION NOT NULL`; `UX_Payments_ReceiptNo` (`WHERE IsDeleted = 0`); `UX_Payments_GatewayTxnId` (`WHERE GatewayTxnId IS NOT NULL AND IsDeleted = 0`); `UX_Payments_IdempotencyKey` (`WHERE IdempotencyKey IS NOT NULL AND IsDeleted = 0`) |
| **PaymentDetails** | `PaymentDetailId BIGINT IDENTITY(1,1) PK`; `PaymentId BIGINT NOT NULL FK->Payments`; `DemandId BIGINT NOT NULL FK->StudentFeeDemands`; `Amount DECIMAL(12,2) NOT NULL CHECK (Amount > 0)` |
| **Concessions** | `ConcessionId INT IDENTITY(1,1) PK`; `StudentId INT NOT NULL FK->Students`; `FeeHeadId INT NOT NULL FK->FeeHeads`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `Type VARCHAR(20) NOT NULL CHECK IN ('Scholarship','Waiver','Concession')`; `AmountOrPercent DECIMAL(10,2) NOT NULL CHECK (AmountOrPercent > 0)`; `IsPercent BIT NOT NULL`; `Reason NVARCHAR(500) NOT NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected')`; `ApprovedBy INT NULL FK->Users`; `DecisionOn DATETIME2(0) NULL`; `Remarks NVARCHAR(500) NULL` |
| **Refunds** | `RefundId INT IDENTITY(1,1) PK`; `PaymentId BIGINT NOT NULL FK->Payments`; `Amount DECIMAL(12,2) NOT NULL CHECK (Amount > 0)`; `Reason NVARCHAR(500) NOT NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Approved','Rejected','Processed')`; `ApprovedBy INT NULL FK->Users`; `RefundedOn DATETIME2(0) NULL`; `GatewayRefundId NVARCHAR(100) NULL` |
| **PaymentWebhookEvents** *(append-only)* | `EventId BIGINT IDENTITY(1,1) PK`; `Provider VARCHAR(30) NOT NULL`; `EventKey NVARCHAR(150) NOT NULL`; `Payload NVARCHAR(MAX) NOT NULL CHECK (ISJSON(Payload) = 1)`; `SignatureValid BIT NOT NULL`; `ProcessingStatus VARCHAR(20) NOT NULL DEFAULT 'Received' CHECK IN ('Received','Processed','Ignored','Failed')`; `ProcessedOn DATETIME2(0) NULL`; `CreatedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()` *(exempt from `IsDeleted`/`Modified*`)*; `UX_PaymentWebhookEvents_Provider_Key` on `(Provider, EventKey)` |
| **LateFeeRules** *(NEW — `FR-FEE-06`)* | `LateFeeRuleId INT IDENTITY(1,1) PK`; `AcademicYearId INT NOT NULL FK->AcademicYears`; `ProgramId INT NULL FK->Programs`; `FeeHeadId INT NULL FK->FeeHeads`; `GraceDays TINYINT NOT NULL DEFAULT 0`; `CalculationType VARCHAR(20) NOT NULL CHECK IN ('FixedPerDay','FixedFlat','PercentPerMonth')`; `RateValue DECIMAL(10,2) NOT NULL CHECK (RateValue >= 0)`; `MaxCapAmount DECIMAL(12,2) NULL`; `IsActive BIT NOT NULL DEFAULT 1`; `IX_LateFeeRules_Active` (`INCLUDE (ProgramId, FeeHeadId) WHERE IsDeleted = 0`) |
| **FeeReminders** *(NEW — `FR-FEE-06`, append-only)* | `ReminderId BIGINT IDENTITY(1,1) PK`; `DemandId BIGINT NOT NULL FK->StudentFeeDemands`; `StudentId INT NOT NULL FK->Students`; `ReminderType VARCHAR(20) NOT NULL CHECK IN ('PreDue','OnDue','Overdue7','Overdue15','Overdue30','Manual')`; `Channel VARCHAR(10) NOT NULL CHECK IN ('InApp','Email','Sms')`; `NotificationId BIGINT NULL FK->Notifications`; `SentOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `createdBy NVARCHAR(100) NOT NULL`; `createdAt DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()` *(exempt from `IsDeleted`/`Modified*`)*; `UX_FeeReminders_Dedupe` on `(DemandId, ReminderType, Channel) WHERE ReminderType <> 'Manual'`; `IX_FeeReminders_Student` |
| **AccountingExports** *(NEW — `FR-FEE-08`, `FR-FAC-05`)* | `ExportBatchId INT IDENTITY(1,1) PK`; `ExportType VARCHAR(25) NOT NULL CHECK IN ('TallyXml','TallyExcel','PayrollCsv','PayrollExcel','UniversityPortal')`; `FromDate DATE NOT NULL`; `ToDate DATE NOT NULL`; `RecordCount INT NOT NULL`; `TotalAmount DECIMAL(14,2) NULL`; `PayloadHash CHAR(64) NOT NULL` (SHA-256 hex); `FilePath NVARCHAR(500) NOT NULL`; `IsReExport BIT NOT NULL DEFAULT 0`; `ReExportReason NVARCHAR(300) NULL`; `ExportedBy INT NOT NULL FK->Users`; `ExportedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `UX_AccountingExports_Batch` on `(ExportType, FromDate, ToDate) WHERE IsReExport = 0 AND IsDeleted = 0`; `IX_AccountingExports_ExportedOn` |
| **IdempotencyKeys** *(NEW — `[Production-Grade Upgrade]`)* | `IdempotencyKeyId BIGINT IDENTITY(1,1) PK`; `IdempotencyKey NVARCHAR(100) NOT NULL`; `Scope VARCHAR(80) NOT NULL`; `RequestUserId INT NULL`; `RequestHash CHAR(64) NOT NULL`; `Status VARCHAR(15) NOT NULL DEFAULT 'InProgress' CHECK IN ('InProgress','Completed','Failed')`; `ResponseStatusCode SMALLINT NULL`; `ResponseBody NVARCHAR(MAX) NULL CHECK (ResponseBody IS NULL OR ISJSON(ResponseBody) = 1)`; `LockedUntil DATETIME2(0) NOT NULL`; `ExpiresOn DATETIME2(0) NOT NULL`; `CreatedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `UX_IdempotencyKeys_Key_Scope` on `(IdempotencyKey, Scope)`; `IX_IdempotencyKeys_ExpiresOn` |

### 2.10 Library

| Table | Columns, Types & Constraints |
|---|---|
| **Books** | `BookId INT IDENTITY(1,1) PK`; `Isbn NVARCHAR(20) NULL`; `Title NVARCHAR(250) NOT NULL`; `Author NVARCHAR(200) NOT NULL`; `Publisher NVARCHAR(150) NULL`; `Category NVARCHAR(80) NOT NULL`; `Edition NVARCHAR(30) NULL`; `Type VARCHAR(15) NOT NULL CHECK IN ('Book','Journal')` |
| **BookCopies** | `CopyId INT IDENTITY(1,1) PK`; `BookId INT NOT NULL FK->Books`; `Barcode NVARCHAR(50) NOT NULL`; `RackLocation NVARCHAR(50) NOT NULL`; `Status VARCHAR(15) NOT NULL DEFAULT 'Available' CHECK IN ('Available','Issued','Lost','Reserved')`; `rowVersion ROWVERSION NOT NULL`; `UX_BookCopies_Barcode` (`WHERE IsDeleted = 0`) |
| **Members** | `MemberId INT IDENTITY(1,1) PK`; `MemberType VARCHAR(15) NOT NULL CHECK IN ('Student','Faculty')`; `StudentId INT NULL FK->Students`; `EmployeeId INT NULL FK->Employees`; `BorrowLimit INT NOT NULL CHECK (BorrowLimit > 0)`; `CHECK ((MemberType = 'Student' AND StudentId IS NOT NULL AND EmployeeId IS NULL) OR (MemberType = 'Faculty' AND EmployeeId IS NOT NULL AND StudentId IS NULL))` |
| **Issues** | `IssueId INT IDENTITY(1,1) PK`; `CopyId INT NOT NULL FK->BookCopies`; `MemberId INT NOT NULL FK->Members`; `IssueDate DATE NOT NULL`; `DueDate DATE NOT NULL`; `ReturnDate DATE NULL`; `RenewCount TINYINT NOT NULL DEFAULT 0` |
| **Reservations** | `ReservationId INT IDENTITY(1,1) PK`; `BookId INT NOT NULL FK->Books`; `MemberId INT NOT NULL FK->Members`; `ReservedOn DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `Status VARCHAR(20) NOT NULL DEFAULT 'Active' CHECK IN ('Active','Fulfilled','Cancelled','Expired')` |
| **Fines** | `FineId INT IDENTITY(1,1) PK`; `IssueId INT NOT NULL FK->Issues`; `Reason VARCHAR(15) NOT NULL CHECK IN ('Overdue','Lost','Damaged')`; `Amount DECIMAL(12,2) NOT NULL CHECK (Amount >= 0)`; `DemandId BIGINT NULL FK->StudentFeeDemands`; `Status VARCHAR(15) NOT NULL DEFAULT 'Pending' CHECK IN ('Pending','Billed','Paid','Waived')` |

### 2.11 Hostel & Transport

| Table | Columns, Types & Constraints |
|---|---|
| **Hostels** | `HostelId INT IDENTITY(1,1) PK`; `Name NVARCHAR(100) NOT NULL`; `Gender VARCHAR(10) NOT NULL CHECK IN ('Male','Female','CoEd')`; `WardenEmployeeId INT NULL FK->Employees`; `UX_Hostels_Name` (`WHERE IsDeleted = 0`) |
| **HostelRooms** | `RoomId INT IDENTITY(1,1) PK`; `HostelId INT NOT NULL FK->Hostels`; `Block NVARCHAR(20) NOT NULL`; `RoomNo NVARCHAR(20) NOT NULL`; `BedCapacity TINYINT NOT NULL CHECK (BedCapacity > 0)`; `MonthlyFee DECIMAL(10,2) NOT NULL DEFAULT 0`; `rowVersion ROWVERSION NOT NULL`; `UX_HostelRooms_Composite` on `(HostelId, Block, RoomNo) WHERE IsDeleted = 0` *(distinct from Timetable `Rooms`)* |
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
| **GrievanceComments** *(NEW — `[Baseline: Release 1.0 Could (C), FR-COM-04]`)* | `CommentId BIGINT IDENTITY(1,1) PK`; `TicketId INT NOT NULL FK->Grievances`; `AuthorUserId INT NOT NULL FK->Users`; `CommentText NVARCHAR(2000) NOT NULL`; `IsInternalNote BIT NOT NULL DEFAULT 0`; `AttachmentPath NVARCHAR(500) NULL`; `IX_GrievanceComments_Ticket` on `(TicketId, createdAt)` |

### 2.13 Audit

| Table | Columns, Types & Constraints |
|---|---|
| **AuditLog** *(append-only, partitioned yearly)* | `AuditId BIGINT IDENTITY(1,1)`; `Entity NVARCHAR(100) NOT NULL`; `EntityId NVARCHAR(50) NOT NULL`; `Action VARCHAR(20) NOT NULL CHECK IN ('Create','Update','Delete','Approve','Reject','Lock','Unlock','Publish','Export')`; `OldValue NVARCHAR(MAX) NULL CHECK (OldValue IS NULL OR ISJSON(OldValue) = 1)`; `NewValue NVARCHAR(MAX) NULL CHECK (NewValue IS NULL OR ISJSON(NewValue) = 1)`; `UserId INT NULL`; `correlationId UNIQUEIDENTIFIER NULL`; `IpAddress NVARCHAR(45) NULL`; `Timestamp DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()`; `PK(AuditId, Timestamp)` aligned to `PS_AuditLog_Yearly` *(exempt from `IsDeleted`/`Modified*`)* |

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

## 10. Stored Procedure Catalog (`usp_*`)

All **12 sample SPs from `CMS-PRD-BRD-001` v1.0 (Section 10.2)** and all module workflow/CRUD/analytics SPs implemented across `DB/CMS_Procedures_*.sql` (**101 procedures total**). Every SP uses `SET NOCOUNT ON`, `TRY...CATCH` + `THROW`, and explicit transactions for multi-table writes.

| # | Module | Stored Procedure Name | Source File | Purpose | Parameters (`SqlParameter`) |
|---|---|---|---|---|---|
| 1 | `AUTH` | `usp_AUTH_LoginHistory_ListByUser` | `CMS_Procedures_auth.sql` | Returns paged authentication history from CMS.LoginAudit for a user (GET /users/{id}/login-history). | `@UserId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@PageNo INT`, `@PageSize INT`, `@TotalCount INT OUTPUT` |
| 2 | `AUTH` | `usp_AUTH_Otp_Create` | `CMS_Procedures_auth.sql` | Soft-invalidates prior open OTP challenges for the user and purpose, then inserts a hashed 2FA/reset OTP record. | `@UserId INT`, `@Purpose VARCHAR(20)`, `@Channel VARCHAR(10)`, `@OtpHash NVARCHAR(128)`, `@ChallengeTokenHash NVARCHAR(128)`, `@ExpiresOn DATETIME2(0)`, `@CreatedByIp NVARCHAR(45)`, `@CorrelationId UNIQUEIDENTIFIER`, `@CreatedBy NVARCHAR(100)`, `@OtpId BIGINT OUTPUT` |
| 3 | `AUTH` | `usp_AUTH_Otp_Resend` | `CMS_Procedures_auth.sql` | Enforces 60-second resend cooldown and max 3 resends per challenge, replacing OTP/challenge hashes and TTL. | `@ChallengeTokenHash NVARCHAR(128)`, `@NewChallengeTokenHash NVARCHAR(128)`, `@NewOtpHash NVARCHAR(128)`, `@NewExpiresOn DATETIME2(0)`, `@CooldownSeconds INT`, `@MaxResends TINYINT`, `@CorrelationId UNIQUEIDENTIFIER`, `@UpdatedBy NVARCHAR(100)`, `@UserId INT OUTPUT`, `@Channel VARCHAR(10) OUTPUT`, `@ResendStatus VARCHAR(30) OUTPUT`, `@RetryAfterSeconds INT OUTPUT` |
| 4 | `AUTH` | `usp_AUTH_Otp_Verify` | `CMS_Procedures_auth.sql` | Validates OTP challenge expiry, attempt limit (max 5), and hash match; marks verified or increments Attempts. | `@ChallengeTokenHash NVARCHAR(128)`, `@OtpHash NVARCHAR(128)`, `@Purpose VARCHAR(20)`, `@CorrelationId UNIQUEIDENTIFIER`, `@UpdatedBy NVARCHAR(100)`, `@UserId INT OUTPUT`, `@IsValid BIT OUTPUT`, `@RemainingAttempts TINYINT OUTPUT`, `@FailureCode VARCHAR(30) OUTPUT` |
| 5 | `AUTH` | `usp_AUTH_Password_ResetOrChange` | `CMS_Procedures_auth.sql` | Handles forgot-password token creation, single-use reset-by-token completion, and authenticated password changes whil... | `@Action VARCHAR(20)`, `@UserId INT`, `@EmailOrUserName NVARCHAR(200)`, `@TokenHash NVARCHAR(128)`, `@ExpiresOn DATETIME2(0)`, `@NewPasswordHash NVARCHAR(255)`, `@CorrelationId UNIQUEIDENTIFIER`, `@ActingUserName NVARCHAR(100)`, `@OutUserId INT OUTPUT`, `@IsSuccess BIT OUTPUT` |
| 6 | `AUTH` | `usp_AUTH_RefreshToken_Rotate` | `CMS_Procedures_auth.sql` | Atomically issues an initial refresh token (@OldTokenHash NULL) or rotates an existing refresh token with theft reuse... | `@OldTokenHash NVARCHAR(128)`, `@NewTokenHash NVARCHAR(128)`, `@TokenFamilyId UNIQUEIDENTIFIER`, `@ExpiresOn DATETIME2(0)`, `@IpAddress NVARCHAR(45)`, `@InputUserId INT`, `@CorrelationId UNIQUEIDENTIFIER`, `@ActingUserName NVARCHAR(100)`, `@IsReuseDetected BIT OUTPUT`, `@UserId INT OUTPUT` |
| 7 | `AUTH` | `usp_AUTH_Role_PermissionsManage` | `CMS_Procedures_auth.sql` | Lists all RBAC roles, permissions, and mappings (List), or replaces a role's RolePermissions matrix and records an Au... | `@Action VARCHAR(20)`, `@RoleId INT`, `@PermissionIds CMS.IdListType READONLY`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@Logs NVARCHAR(MAX)` |
| 8 | `AUTH` | `usp_AUTH_Session_ListByUser` | `CMS_Procedures_auth.sql` | Returns paged active (unrevoked, unexpired) refresh token sessions for a user (GET /users/{id}/sessions). | `@UserId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@PageNo INT`, `@PageSize INT`, `@TotalCount INT OUTPUT` |
| 9 | `AUTH` | `usp_AUTH_Session_Revoke` | `CMS_Procedures_auth.sql` | Revokes a single refresh token session (by hash or ID) or revokes all active sessions for a user and rotates Security... | `@UserId INT`, `@TokenHash NVARCHAR(128)`, `@RefreshTokenId BIGINT`, `@RevokeAll BIT`, `@RevokedReason VARCHAR(30)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@CorrelationId UNIQUEIDENTIFIER`, `@ActingUserName NVARCHAR(100)` |
| 10 | `AUTH` | `usp_AUTH_User_AdminAction` | `CMS_Procedures_auth.sql` | Executes Super Admin user lifecycle actions: Activate, Deactivate (revoking refresh tokens & rotating stamp), Unlock ... | `@TargetUserId INT`, `@Action VARCHAR(20)`, `@NewTempPasswordHash NVARCHAR(255)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@Logs NVARCHAR(MAX)` |
| 11 | `AUTH` | `usp_AUTH_User_GetProfile` | `CMS_Procedures_auth.sql` | Returns the authenticated user's profile, roles, effective permissions, and linked parent wards for GET /auth/me. | `@UserId INT` |
| 12 | `AUTH` | `usp_AUTH_User_RecordLoginAttempt` | `CMS_Procedures_auth.sql` | Records every login outcome in append-only CMS.LoginAudit and resets or increments FailedAttempts / LockoutUntil on C... | `@UserId INT`, `@UserNameTried NVARCHAR(200)`, `@Success BIT`, `@FailureReason VARCHAR(50)`, `@IpAddress NVARCHAR(45)`, `@UserAgent NVARCHAR(500)`, `@MaxFailedAttempts INT`, `@LockoutMinutes INT`, `@CorrelationId UNIQUEIDENTIFIER`, `@CreatedBy NVARCHAR(100)` |
| 13 | `AUTH` | `usp_AUTH_User_Search` | `CMS_Procedures_auth.sql` | Returns paged user search (GET /users) or single user detail with assigned roles (GET /users/{id}). | `@UserId INT`, `@Search NVARCHAR(100)`, `@RoleId INT`, `@IsActive BIT`, `@IsLocked BIT`, `@PageNo INT`, `@PageSize INT`, `@SortBy NVARCHAR(50)`, `@SortDir VARCHAR(4)`, `@TotalCount INT OUTPUT` |
| 14 | `AUTH` | `usp_AUTH_User_Upsert` | `CMS_Procedures_auth.sql` | Creates a new user (with MustChangePassword = 1) or updates an existing user (with RowVersion check), syncs UserRoles... | `@UserId INT`, `@UserName NVARCHAR(100)`, `@Email NVARCHAR(200)`, `@PasswordHash NVARCHAR(255)`, `@TwoFactorEnabled BIT`, `@LinkedEntityType VARCHAR(20)`, `@LinkedEntityId INT`, `@RoleIds CMS.IdListType READONLY`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@Logs NVARCHAR(MAX)` |
| 15 | `AUTH` | **`usp_AUTH_User_ValidateLogin`** *(PDF 10.2)* | `CMS_Procedures_auth.sql` | Fetches user authentication state, PBKDF2 password hash, lockout status, SecurityStamp, assigned active roles, and ef... | `@UserName NVARCHAR(200)` |
| 16 | `MST` | `usp_MST_AcademicYear_Activate` | `CMS_Procedures_mst.sql` | Atomically deactivates the currently active AcademicYear and activates the target AcademicYear, writing AuditLog. | `@AcademicYearId INT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@Logs NVARCHAR(MAX)` |
| 17 | `MST` | `usp_MST_Catalog_BulkImport` | `CMS_Procedures_mst.sql` | Validates and atomically imports master rows from JSON (Departments, Programs, Courses, FeeHeads); in strict mode abo... | `@Entity NVARCHAR(50)`, `@RowsJson NVARCHAR(MAX)`, `@Strict BIT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 18 | `MST` | `usp_MST_Catalog_CRUD` | `CMS_Procedures_mst.sql` | Unified paged list, detail lookup, create, update (with RowVersion check), and soft-delete + AuditLog for 9 master ta... | `@Entity NVARCHAR(50)`, `@Action VARCHAR(15)`, `@RecordId INT`, `@ParentId INT`, `@Search NVARCHAR(100)`, `@PayloadJson NVARCHAR(MAX)`, `@RowVer BINARY(8)`, `@PageNo INT`, `@PageSize INT`, `@SortBy NVARCHAR(50)`, `@SortDir VARCHAR(4)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@Logs NVARCHAR(MAX)`, `@TotalCount INT` |
| 19 | `MST` | `usp_MST_GradeScheme_Manage` | `CMS_Procedures_mst.sql` | Manages GradeSchemes and GradeSchemeDetails bands with overlap validation, default toggle, RowVersion check, and Audi... | `@Action VARCHAR(20)`, `@GradeSchemeId INT`, `@GradeSchemeDetailId INT`, `@Code NVARCHAR(30)`, `@Name NVARCHAR(100)`, `@Regulation NVARCHAR(100)`, `@PassMarksPercent DECIMAL(5,2)`, `@MinSubjectInternalPercent DECIMAL(5,2)`, `@MinSubjectExternalPercent DECIMAL(5,2)`, `@IsDefault BIT`, `@EffectiveFromAcademicYearId INT`, `@Grade NVARCHAR(4)`, `@MinPercent DECIMAL(5,2)`, `@MaxPercent DECIMAL(5,2)`, `@GradePoint DECIMAL(4,2)`, `@IsPassGrade BIT`, `@Description NVARCHAR(50)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@Logs NVARCHAR(MAX)` |
| 20 | `MST` | `usp_MST_InstitutionProfile_GetUpdate` | `CMS_Procedures_mst.sql` | Reads or updates the active CMS.InstitutionProfile branding, contact metadata, and Settings JSON (FR-MST-04). | `@Action VARCHAR(10)`, `@Name NVARCHAR(200)`, `@Address NVARCHAR(500)`, `@LogoPath NVARCHAR(500)`, `@Email NVARCHAR(200)`, `@Phone NVARCHAR(30)`, `@Website NVARCHAR(200)`, `@PrimaryColorHex CHAR(7)`, `@Settings NVARCHAR(MAX)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@Logs NVARCHAR(MAX)` |
| 21 | `ADM` | `usp_ADM_Analytics_Get` | `CMS_Procedures_adm.sql` | Returns admission conversion funnel, program-wise counts, category distribution, and source-channel metrics for GET /... | `@AcademicYearId INT` |
| 22 | `ADM` | `usp_ADM_ApplicationDocument_Manage` | `CMS_Procedures_adm.sql` | Inserts, retrieves, lists, or soft-deletes applicant document metadata (<= 2 MB limit enforced) + AuditLog. | `@Action VARCHAR(20)`, `@DocumentId INT`, `@ApplicationId INT`, `@DocType VARCHAR(30)`, `@FileName NVARCHAR(255)`, `@StoredPath NVARCHAR(500)`, `@MimeType VARCHAR(80)`, `@SizeBytes INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 23 | `ADM` | `usp_ADM_Application_ConfirmToStudent` | `CMS_Procedures_adm.sql` | Converts an Admitted application into an enrolled Student (with Seq_EnrolmentNo), StudentEnrollment, Guardian link, o... | `@ApplicationId INT`, `@BatchId INT`, `@SectionId INT`, `@StudentTempPasswordHash NVARCHAR(255)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@StudentId INT OUTPUT`, `@EnrolmentNo NVARCHAR(30) OUTPUT` |
| 24 | `ADM` | `usp_ADM_Application_GetDetail` | `CMS_Procedures_adm.sql` | Returns full application detail (header, documents, payment, status history) for staff, OR masked public tracker stat... | `@ApplicationId INT`, `@ApplicationNo NVARCHAR(30)`, `@DOB DATE` |
| 25 | `ADM` | **`usp_ADM_Application_Insert`** *(PDF 10.2)* | `CMS_Procedures_adm.sql` | Inserts a new admission application with DPDP consent, generates unique ApplicationNo via CMS.Seq_ApplicationNo, reco... | `@AcademicYearId INT`, `@ProgramId INT`, `@FirstName NVARCHAR(100)`, `@LastName NVARCHAR(100)`, `@DOB DATE`, `@Gender VARCHAR(15)`, `@Email NVARCHAR(200)`, `@Mobile NVARCHAR(20)`, `@Category VARCHAR(20)`, `@GuardianName NVARCHAR(150)`, `@GuardianMobile NVARCHAR(20)`, `@Address NVARCHAR(500)`, `@PreviousMarksPercent DECIMAL(5,2)`, `@EntranceScore DECIMAL(6,2)`, `@SourceChannel VARCHAR(30)`, `@InitialStatus VARCHAR(20)`, `@ConsentGivenOn DATETIME2(0)`, `@TrackingTokenHash NVARCHAR(128)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@ApplicationId INT OUTPUT`, `@ApplicationNo NVARCHAR(30) OUTPUT` |
| 26 | `ADM` | `usp_ADM_Application_Search` | `CMS_Procedures_adm.sql` | Paged search over admission applications with filters for status, program, academic year, category, and text. | `@AcademicYearId INT`, `@ProgramId INT`, `@Status VARCHAR(20)`, `@Category VARCHAR(20)`, `@Search NVARCHAR(100)`, `@PageNo INT`, `@PageSize INT`, `@SortBy NVARCHAR(50)`, `@SortDir VARCHAR(4)`, `@TotalCount INT OUTPUT` |
| 27 | `ADM` | `usp_ADM_Application_TransitionStatus` | `CMS_Procedures_adm.sql` | Enforces the admission scrutiny state machine (PaymentPending -> Submitted -> Verified -> Shortlisted -> Admitted \| ... | `@ApplicationId INT`, `@ToStatus VARCHAR(20)`, `@Remarks NVARCHAR(500)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 28 | `ADM` | **`usp_ADM_MeritList_Generate`** *(PDF 10.2)* | `CMS_Procedures_adm.sql` | Computes ranked MeritLists and MeritListItems for a Program and AcademicYear using weighted criteria JSON and categor... | `@ProgramId INT`, `@AcademicYearId INT`, `@CriteriaJson NVARCHAR(MAX)`, `@Status VARCHAR(20)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@MeritListId INT OUTPUT` |
| 29 | `ADM` | `usp_ADM_MeritList_Get` | `CMS_Procedures_adm.sql` | Retrieves a MeritList header and its ranked MeritListItems, or lists MeritLists by program/year. | `@MeritListId INT`, `@ProgramId INT`, `@AcademicYearId INT` |
| 30 | `ADM` | `usp_ADM_Quota_GetUpdate` | `CMS_Procedures_adm.sql` | Lists or updates category seat quotas per Program and AcademicYear with AuditLog tracking (FR-ADM-05). | `@Action VARCHAR(15)`, `@ProgramId INT`, `@AcademicYearId INT`, `@QuotasJson NVARCHAR(MAX)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 31 | `STU` | `usp_STU_Document_Manage` | `CMS_Procedures_stu.sql` | Inserts, retrieves, lists, or soft-deletes Student documents (<= 2 MB) with AuditLog tracking (FR-STU-01). | `@Action VARCHAR(20)`, `@StudentDocumentId INT`, `@StudentId INT`, `@DocType VARCHAR(30)`, `@FileName NVARCHAR(255)`, `@StoredPath NVARCHAR(500)`, `@MimeType VARCHAR(80)`, `@SizeBytes INT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 32 | `STU` | `usp_STU_Guardian_Link` | `CMS_Procedures_stu.sql` | Lists, creates/links, or unlinks Guardians for a Student with optional portal UserId linkage and AuditLog. | `@Action VARCHAR(15)`, `@StudentId INT`, `@GuardianId INT`, `@Name NVARCHAR(150)`, `@Relation VARCHAR(30)`, `@Mobile NVARCHAR(20)`, `@Email NVARCHAR(200)`, `@Occupation NVARCHAR(100)`, `@GuardianUserId INT`, `@IsPrimary BIT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 33 | `STU` | `usp_STU_ProfileUpdateRequest_Decide` | `CMS_Procedures_stu.sql` | Approves or rejects a pending student/parent ProfileUpdateRequest with RowVersion concurrency check, applies approved... | `@RequestId INT`, `@Decision VARCHAR(20)`, `@ReviewRemarks NVARCHAR(500)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 34 | `STU` | `usp_STU_ProfileUpdateRequest_SubmitList` | `CMS_Procedures_stu.sql` | Submits a student/parent profile change request (with automatic OldValue snapshot & ownership verification) or lists ... | `@Action VARCHAR(20)`, `@StudentId INT`, `@FieldName NVARCHAR(50)`, `@NewValue NVARCHAR(500)`, `@SupportingDocPath NVARCHAR(500)`, `@Reason NVARCHAR(500)`, `@StatusFilter VARCHAR(20)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@PageNo INT`, `@PageSize INT`, `@TotalCount INT`, `@RequestId INT` |
| 35 | `STU` | `usp_STU_Promotion_Execute` | `CMS_Procedures_stu.sql` | Previews eligibility holds (unpaid dues, detained status, excess backlogs) or atomically executes bulk semester promo... | `@FromYearId INT`, `@ToYearId INT`, `@ToSemesterNo TINYINT`, `@ToSectionId INT`, `@Outcome VARCHAR(15)`, `@MaxAllowedBacklogs INT`, `@RequireClearDues BIT`, `@PreviewOnly BIT`, `@Remarks NVARCHAR(500)`, `@StudentIds CMS.IdListType READONLY`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 36 | `STU` | `usp_STU_Student_Get360` | `CMS_Procedures_stu.sql` | Returns role-scoped Student 360 multi-resultset profile (core profile, guardians, academic history, documents, attend... | `@StudentId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 37 | `STU` | **`usp_STU_Student_Search`** *(PDF 10.2)* | `CMS_Procedures_stu.sql` | Paged search across Students strictly scoped by @RequestingUserId and @RequestingRole (SA/RG/MG/EXC/ACC all; HOD own ... | `@Search NVARCHAR(100)`, `@ProgramId INT`, `@BatchId INT`, `@SectionId INT`, `@Status VARCHAR(15)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@PageNo INT`, `@PageSize INT`, `@SortBy NVARCHAR(50)`, `@SortDir VARCHAR(4)`, `@TotalCount INT OUTPUT` |
| 38 | `STU` | `usp_STU_Student_UpsertAndStatus` | `CMS_Procedures_stu.sql` | Supports manual/lateral Student creation (using CMS.Seq_EnrolmentNo + StudentEnrollments), master profile updates (Ro... | `@Action VARCHAR(15)`, `@StudentId INT`, `@RollNo NVARCHAR(30)`, `@FirstName NVARCHAR(100)`, `@LastName NVARCHAR(100)`, `@DOB DATE`, `@Gender VARCHAR(15)`, `@Email NVARCHAR(200)`, `@Mobile NVARCHAR(20)`, `@Address NVARCHAR(500)`, `@ProgramId INT`, `@BatchId INT`, `@SectionId INT`, `@CurrentSemesterNo TINYINT`, `@AcademicYearId INT`, `@AdmissionDate DATE`, `@Status VARCHAR(15)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@Logs NVARCHAR(MAX)` |
| 39 | `FAC` | `usp_FAC_Employee_Manage` | `CMS_Procedures_fac.sql` | Role-scoped paged employee list, profile + qualifications detail, employee create (seeding LeaveBalances), update, st... | `@Action VARCHAR(25)`, `@EmployeeId INT`, `@QualificationId INT`, `@DepartmentId INT`, `@EmployeeType VARCHAR(15)`, `@Status VARCHAR(20)`, `@Search NVARCHAR(100)`, `@EmployeeCode NVARCHAR(30)`, `@FirstName NVARCHAR(100)`, `@LastName NVARCHAR(100)`, `@Email NVARCHAR(200)`, `@Mobile NVARCHAR(20)`, `@DOB DATE`, `@Gender VARCHAR(15)`, `@Designation NVARCHAR(100)`, `@JoiningDate DATE`, `@ExperienceYears DECIMAL(4,1)`, `@Degree NVARCHAR(100)`, `@University NVARCHAR(150)`, `@GradYear SMALLINT`, `@RowVer BINARY(8)`, `@PageNo INT`, `@PageSize INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@TotalCount INT` |
| 40 | `FAC` | `usp_FAC_FeedbackCycle_Manage` | `CMS_Procedures_fac.sql` | Lists, creates/updates/closes FeedbackCycles, or returns pending subject-faculty feedback forms for a student (FR-FAC... | `@Action VARCHAR(20)`, `@CycleId INT`, `@AcademicYearId INT`, `@SemesterNo TINYINT`, `@Name NVARCHAR(120)`, `@StartDate DATE`, `@EndDate DATE`, `@IsActive BIT`, `@QuestionsJson NVARCHAR(MAX)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 41 | `FAC` | `usp_FAC_Feedback_Submit` | `CMS_Procedures_fac.sql` | Atomically records completion in FeedbackSubmissions and stores anonymous ratings in FeedbackResponses with zero Stud... | `@CycleId INT`, `@CourseId INT`, `@EmployeeId INT`, `@RatingsJson NVARCHAR(MAX)`, `@OverallRating DECIMAL(3,2)`, `@Comments NVARCHAR(1000)`, `@RequestingUserId INT`, `@CorrelationId UNIQUEIDENTIFIER` |
| 42 | `FAC` | `usp_FAC_Leave_Apply` | `CMS_Procedures_fac.sql` | Validates date range, overlapping leave dates, and available LeaveBalances, then inserts a Pending leave application ... | `@EmployeeId INT`, `@LeaveTypeId INT`, `@FromDate DATE`, `@ToDate DATE`, `@Days DECIMAL(4,1)`, `@Reason NVARCHAR(500)`, `@AcademicYearId INT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@LeaveId INT OUTPUT` |
| 43 | `FAC` | `usp_FAC_Leave_Decide` | `CMS_Procedures_fac.sql` | Approves or rejects a pending LeaveApplication with RowVersion concurrency check, HOD department scoping, atomic Leav... | `@LeaveId INT`, `@Decision VARCHAR(20)`, `@AcademicYearId INT`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@Remarks NVARCHAR(500)` |
| 44 | `FAC` | `usp_FAC_Leave_QueryAndTypes` | `CMS_Procedures_fac.sql` | Queries leave applications (role-scoped), retrieves LeaveBalances, and manages LeaveTypes CRUD (FR-FAC-03). | `@Action VARCHAR(25)`, `@LeaveTypeId INT`, `@EmployeeId INT`, `@DepartmentId INT`, `@AcademicYearId INT`, `@Status VARCHAR(20)`, `@FromDate DATE`, `@ToDate DATE`, `@Code NVARCHAR(15)`, `@Name NVARCHAR(80)`, `@AnnualQuota DECIMAL(4,1)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 45 | `FAC` | `usp_FAC_SubjectAllocation_Manage` | `CMS_Procedures_fac.sql` | Lists, assigns (preventing duplicate allocations), or soft-deletes SubjectAllocations with AuditLog (FR-FAC-02). | `@Action VARCHAR(15)`, `@AllocationId INT`, `@EmployeeId INT`, `@CourseId INT`, `@SectionId INT`, `@AcademicYearId INT`, `@DepartmentId INT`, `@WeeklyHours TINYINT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 46 | `FAC` | `usp_FAC_WorkloadAndFeedback_Report` | `CMS_Procedures_fac.sql` | Returns faculty weekly teaching workload summary (FR-FAC-04) or aggregated anonymous feedback scores and anonymized c... | `@ReportType VARCHAR(20)`, `@AcademicYearId INT`, `@DepartmentId INT`, `@EmployeeId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 47 | `TT` | `usp_TT_Entry_Upsert` | `CMS_Procedures_tt.sql` | Creates, updates (with RowVersion check), or soft-deletes a TimetableEntry while enforcing non-break period validatio... | `@Action VARCHAR(10)`, `@EntryId INT`, `@AcademicYearId INT`, `@SectionId INT`, `@DayOfWeek TINYINT`, `@PeriodId INT`, `@CourseId INT`, `@EmployeeId INT`, `@RoomId INT`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@ClashType VARCHAR(20)`, `@ConflictingEntryId INT` |
| 48 | `TT` | `usp_TT_Reference_CRUD` | `CMS_Procedures_tt.sql` | Manages Timetable reference masters CMS.Periods and CMS.Rooms (List, Upsert with RowVersion, Delete) with AuditLog tr... | `@Entity VARCHAR(15)`, `@Action VARCHAR(15)`, `@RecordId INT`, `@PeriodNo TINYINT`, `@StartTime TIME(0)`, `@EndTime TIME(0)`, `@IsBreak BIT`, `@Code NVARCHAR(20)`, `@Name NVARCHAR(100)`, `@Capacity INT`, `@RoomType VARCHAR(10)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 49 | `TT` | `usp_TT_Substitution_Manage` | `CMS_Procedures_tt.sql` | Lists, assigns (checking substitute faculty slot clashes and approved leave conflicts), or cancels faculty substituti... | `@Action VARCHAR(15)`, `@SubstitutionId INT`, `@EntryId INT`, `@SubstitutionDate DATE`, `@SubstituteEmployeeId INT`, `@Reason NVARCHAR(300)`, `@SectionId INT`, `@EmployeeId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 50 | `TT` | `usp_TT_Timetable_Get` | `CMS_Procedures_tt.sql` | Returns role-scoped weekly timetable entries joined with Periods, Courses, Faculty, Rooms, and Sections (FR-TT-03). | `@AcademicYearId INT`, `@SectionId INT`, `@EmployeeId INT`, `@RoomId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 51 | `ATT` | **`usp_ATT_Attendance_SaveBulk`** *(PDF 10.2)* | `CMS_Procedures_att.sql` | Inserts an AttendanceSession and bulk AttendanceDetails via TVP, rejects duplicate slot sessions (409), detects stude... | `@SessionInfo NVARCHAR(MAX)`, `@Details CMS.AttendanceDetailType READONLY`, `@ThresholdPercent DECIMAL(5,2)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@SessionId BIGINT OUTPUT`, `@AlertsQueued INT OUTPUT` |
| 52 | `ATT` | `usp_ATT_Biometric_SyncBatch` | `CMS_Procedures_att.sql` | Idempotently ingests biometric device/CSV punches into BiometricRawPunches, rolls up daily InTime/OutTime into Employ... | `@DeviceId NVARCHAR(50)`, `@SourceType VARCHAR(20)`, `@BatchRef NVARCHAR(100)`, `@RowsJson NVARCHAR(MAX)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@SyncLogId BIGINT OUTPUT` |
| 53 | `ATT` | `usp_ATT_Condonation_Manage` | `CMS_Procedures_att.sql` | Lists, creates, or approves/rejects student attendance shortage condonations with RowVersion check and AuditLog (FR-A... | `@Action VARCHAR(15)`, `@CondonationId INT`, `@StudentId INT`, `@AcademicYearId INT`, `@SemesterNo TINYINT`, `@CourseId INT`, `@RecordedPercent DECIMAL(5,2)`, `@CondonedPercent DECIMAL(5,2)`, `@Reason NVARCHAR(500)`, `@SupportingDocPath NVARCHAR(500)`, `@Decision VARCHAR(20)`, `@Remarks NVARCHAR(500)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 54 | `ATT` | `usp_ATT_EditRequest_Manage` | `CMS_Procedures_att.sql` | Submits late attendance edit requests, lists HOD/faculty queues, and approves/rejects requests (unlocking the session... | `@Action VARCHAR(15)`, `@RequestId INT`, `@SessionId BIGINT`, `@Reason NVARCHAR(500)`, `@Decision VARCHAR(20)`, `@StatusFilter VARCHAR(20)`, `@DepartmentId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 55 | `ATT` | **`usp_ATT_Report_Shortage`** *(PDF 10.2)* | `CMS_Procedures_att.sql` | Lists students whose attendance % is below Threshold (factoring approved AttendanceCondonations) for a Section, optio... | `@SectionId INT`, `@CourseId INT`, `@Threshold DECIMAL(5,2)`, `@FromDate DATE`, `@ToDate DATE` |
| 56 | `ATT` | `usp_ATT_ReportsAndStaffQuery` | `CMS_Procedures_att.sql` | Returns daily absentees, monthly attendance register, biometric sync logs, or role-scoped staff attendance history (F... | `@ReportType VARCHAR(25)`, `@SectionId INT`, `@CourseId INT`, `@EmployeeId INT`, `@FromDate DATE`, `@ToDate DATE`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 57 | `ATT` | `usp_ATT_Session_GetAndEdit` | `CMS_Procedures_att.sql` | Fetches faculty scheduled periods for a date, fetches an attendance session grid, or edits an unlocked session within... | `@Action VARCHAR(20)`, `@SessionId BIGINT`, `@SessionDate DATE`, `@EditWindowHours INT`, `@Details CMS.AttendanceDetailType READONLY`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 58 | `ATT` | `usp_ATT_StudentSummaryAndAlerts` | `CMS_Procedures_att.sql` | Returns role-scoped student attendance % by course and overall (factoring approved condonations), or lists Attendance... | `@Action VARCHAR(20)`, `@StudentId INT`, `@CourseId INT`, `@AcademicYearId INT`, `@FromDate DATE`, `@ToDate DATE`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 59 | `EXM` | `usp_EXM_Analytics_Get` | `CMS_Procedures_exm.sql` | Returns exam pass %, grade distribution, subject-wise performance, and top-10 SGPA toppers for an Exam (FR-EXM-08). | `@ExamId INT` |
| 60 | `EXM` | `usp_EXM_ExamAndSchedule_Manage` | `CMS_Procedures_exm.sql` | Manages CRUD for ExamTypes, Exams, and ExamSchedules (date sheet, MaxMarks, room, invigilator) + AuditLog. | `@Action VARCHAR(25)`, `@ExamTypeId INT`, `@ExamId INT`, `@ScheduleId INT`, `@AcademicYearId INT`, `@SemesterNo TINYINT`, `@ProgramId INT`, `@Name NVARCHAR(120)`, `@Category VARCHAR(20)`, `@WeightagePercent DECIMAL(5,2)`, `@Status VARCHAR(20)`, `@CourseId INT`, `@ExamDate DATE`, `@StartTime TIME(0)`, `@EndTime TIME(0)`, `@MaxMarks DECIMAL(6,2)`, `@RoomId INT`, `@InvigilatorEmployeeId INT`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 61 | `EXM` | `usp_EXM_HallTicket_Generate` | `CMS_Procedures_exm.sql` | Evaluates attendance (>=75% or condoned) and fee-due eligibility for students in an Exam, issues HallTickets via CMS.... | `@ExamId INT`, `@ProgramId INT`, `@RequireClearDues BIT`, `@RequireMinAttendance BIT`, `@MinAttendancePercent DECIMAL(5,2)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 62 | `EXM` | `usp_EXM_HallTicket_Query` | `CMS_Procedures_exm.sql` | Retrieves a student's hall ticket + exam timetable (role-scoped for STU/PAR/EXC/RG) or lists withheld hall ticket exc... | `@Action VARCHAR(25)`, `@ExamId INT`, `@StudentId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 63 | `EXM` | `usp_EXM_Marks_QueryAndLock` | `CMS_Procedures_exm.sql` | Fetches marks entry grid, completion/lock status matrix, locks marks by faculty, or HOD-approves/unlocks marks prior ... | `@Action VARCHAR(25)`, `@ExamId INT`, `@CourseId INT`, `@SectionId INT`, `@ExamTypeId INT`, `@DepartmentId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 64 | `EXM` | **`usp_EXM_Marks_SaveBulk`** *(PDF 10.2)* | `CMS_Procedures_exm.sql` | Validates faculty allocation scope, ExamSchedules.MaxMarks, malpractice rules, and lock state, then merges bulk stude... | `@ExamId INT`, `@CourseId INT`, `@ExamTypeId INT`, `@Marks CMS.MarkEntryType READONLY`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 65 | `EXM` | `usp_EXM_Result_GetStudent` | `CMS_Procedures_exm.sql` | Returns role-scoped published examination results and subject-wise ResultDetails grade card dataset for a student (FR... | `@StudentId INT`, `@ExamId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 66 | `EXM` | **`usp_EXM_Result_Process`** *(PDF 10.2)* | `CMS_Procedures_exm.sql` | Verifies all exam marks are locked, computes course internal/external totals, letter grades & grade points via GradeS... | `@ExamId INT`, `@ProgramId INT`, `@Semester TINYINT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@ProcessedCount INT OUTPUT` |
| 67 | `EXM` | `usp_EXM_Result_Publish` | `CMS_Procedures_exm.sql` | Publishes processed Results for an Exam, updates Exams.Status to Published, queues deduplicated InApp notifications f... | `@ExamId INT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 68 | `EXM` | `usp_EXM_Revaluation_Manage` | `CMS_Procedures_exm.sql` | Lists, submits, or approves/rejects student revaluation requests with RowVersion concurrency check, updating CMS.Mark... | `@Action VARCHAR(15)`, `@RevaluationId INT`, `@ExamId INT`, `@MarkId BIGINT`, `@NewMarks DECIMAL(6,2)`, `@Decision VARCHAR(20)`, `@StatusFilter VARCHAR(20)`, `@Remarks NVARCHAR(500)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 69 | `FEE` | `usp_FEE_Concession_Manage` | `CMS_Procedures_fee.sql` | Lists, requests, and approves/rejects student fee concessions/waivers, applying approved concession amounts onto Stud... | `@Action VARCHAR(15)`, `@ConcessionId INT`, `@StudentId INT`, `@FeeHeadId INT`, `@AcademicYearId INT`, `@Type VARCHAR(20)`, `@AmountOrPercent DECIMAL(10,2)`, `@IsPercent BIT`, `@Reason NVARCHAR(500)`, `@Decision VARCHAR(20)`, `@Remarks NVARCHAR(500)`, `@StatusFilter VARCHAR(20)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 70 | `FEE` | `usp_FEE_DemandAndDues_Query` | `CMS_Procedures_fee.sql` | Searches paged fee demands for finance staff or returns role-scoped student dues summary and line items (FR-FEE-02). | `@Action VARCHAR(20)`, `@AcademicYearId INT`, `@ProgramId INT`, `@StudentId INT`, `@Status VARCHAR(15)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@PageNo INT`, `@PageSize INT`, `@TotalCount INT` |
| 71 | `FEE` | **`usp_FEE_Demand_Generate`** *(PDF 10.2)* | `CMS_Procedures_fee.sql` | Bulk generates StudentFeeDemands for active students in a Program, AcademicYear, and Term from FeeStructureDetails, s... | `@AcademicYearId INT`, `@ProgramId INT`, `@Term TINYINT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@DemandsCreated INT OUTPUT` |
| 72 | `FEE` | `usp_FEE_LateFee_ManageAndApply` | `CMS_Procedures_fee.sql` | Manages LateFeeRules CRUD and evaluates active rules to apply overdue penalties onto StudentFeeDemands + AuditLog (FR... | `@Action VARCHAR(20)`, `@LateFeeRuleId INT`, `@AcademicYearId INT`, `@ProgramId INT`, `@FeeHeadId INT`, `@GraceDays TINYINT`, `@CalculationType VARCHAR(20)`, `@RateValue DECIMAL(10,2)`, `@MaxCapAmount DECIMAL(12,2)`, `@IsActive BIT`, `@AsOfDate DATE`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 73 | `FEE` | **`usp_FEE_Payment_Insert`** *(PDF 10.2)* | `CMS_Procedures_fee.sql` | Atomically records a counter (Cash/Cheque/DD) or online Pending payment order, validates ownership & allocations agai... | `@StudentId INT`, `@ApplicationId INT`, `@Amount DECIMAL(12,2)`, `@Mode VARCHAR(15)`, `@GatewayOrderId NVARCHAR(100)`, `@GatewayTxnId NVARCHAR(100)`, `@IdempotencyKey NVARCHAR(100)`, `@AllocationsJson NVARCHAR(MAX)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@PaymentId BIGINT OUTPUT`, `@ReceiptNo NVARCHAR(30) OUTPUT` |
| 74 | `FEE` | `usp_FEE_Payment_QueryAndReceipt` | `CMS_Procedures_fee.sql` | Searches paged payment register or fetches role-scoped payment receipt header and PaymentDetails breakdown for PDF re... | `@Action VARCHAR(20)`, `@PaymentId BIGINT`, `@StudentId INT`, `@Mode VARCHAR(15)`, `@Status VARCHAR(15)`, `@FromDate DATE`, `@ToDate DATE`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@PageNo INT`, `@PageSize INT`, `@TotalCount INT` |
| 75 | `FEE` | `usp_FEE_Refund_Manage` | `CMS_Procedures_fee.sql` | Lists, submits (validating against Payment.TotalAmount), and approves/processes fee Refunds + AuditLog (FR-FEE-07). | `@Action VARCHAR(15)`, `@RefundId INT`, `@PaymentId BIGINT`, `@StudentId INT`, `@Amount DECIMAL(12,2)`, `@Reason NVARCHAR(500)`, `@Decision VARCHAR(20)`, `@GatewayRefundId NVARCHAR(100)`, `@StatusFilter VARCHAR(20)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 76 | `FEE` | `usp_FEE_Reminder_QueueBatch` | `CMS_Procedures_fee.sql` | Queues deduplicated pre-due, on-due, and overdue fee reminder Notifications and logs append-only FeeReminders records... | `@Channel VARCHAR(10)`, `@AsOfDate DATE`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 77 | `FEE` | `usp_FEE_ReportsAndTallyExport` | `CMS_Procedures_fee.sql` | Returns financial MIS reports (DailyCollection, HeadWise, Defaulters, Outstanding) or validates/records Tally/ Accoun... | `@ReportType VARCHAR(25)`, `@FromDate DATE`, `@ToDate DATE`, `@AcademicYearId INT`, `@ExportType VARCHAR(25)`, `@RecordCount INT`, `@TotalAmount DECIMAL(14,2)`, `@PayloadHash CHAR(64)`, `@FilePath NVARCHAR(500)`, `@IsReExport BIT`, `@ReExportReason NVARCHAR(300)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 78 | `FEE` | `usp_FEE_Structure_Manage` | `CMS_Procedures_fee.sql` | Manages FeeStructures and FeeStructureDetails line items (List, GetDetail, UpsertStructure, DeleteStructure, UpsertDe... | `@Action VARCHAR(20)`, `@FeeStructureId INT`, `@FeeStructureDetailId INT`, `@ProgramId INT`, `@AcademicYearId INT`, `@YearNo TINYINT`, `@Category NVARCHAR(30)`, `@Name NVARCHAR(120)`, `@FeeHeadId INT`, `@Term TINYINT`, `@Amount DECIMAL(12,2)`, `@DueDate DATE`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 79 | `FEE` | `usp_FEE_Webhook_Process` | `CMS_Procedures_fee.sql` | Deduplicates payment gateway callbacks via CMS.PaymentWebhookEvents(Provider, EventKey), settles Pending online Payme... | `@Provider VARCHAR(30)`, `@EventKey NVARCHAR(150)`, `@Payload NVARCHAR(MAX)`, `@SignatureValid BIT`, `@GatewayOrderId NVARCHAR(100)`, `@GatewayTxnId NVARCHAR(100)`, `@CaptureStatus VARCHAR(20)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 80 | `SYS` | `usp_SYS_IdempotencyKey_CheckAndSave` | `CMS_Procedures_fee.sql` | Enforces API Idempotency-Key deduplication via CMS.IdempotencyKeys (Begin lock/replay check and Complete cached respo... | `@Action VARCHAR(15)`, `@IdempotencyKey NVARCHAR(100)`, `@Scope VARCHAR(80)`, `@RequestUserId INT`, `@RequestHash CHAR(64)`, `@LockSeconds INT`, `@TtlHours INT`, `@Status VARCHAR(15)`, `@ResponseStatusCode SMALLINT`, `@ResponseBody NVARCHAR(MAX)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 81 | `LIB` | **`usp_LIB_Book_Issue`** *(PDF 10.2)* | `CMS_Procedures_lib.sql` | Atomically issues a physical BookCopy to a library Member using UPDLOCK to verify availability (and fulfill matching ... | `@CopyId INT`, `@MemberId INT`, `@DueDate DATE`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@IssueId INT OUTPUT` |
| 82 | `LIB` | `usp_LIB_Book_Return` | `CMS_Procedures_lib.sql` | Processes book return or lost/damaged reporting, updates Issues.ReturnDate & BookCopies.Status, computes overdue or r... | `@IssueId INT`, `@ReturnDate DATE`, `@IsLost BIT`, `@IsDamaged BIT`, `@DailyFineRate DECIMAL(10,2)`, `@PenaltyAmount DECIMAL(12,2)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@FineAmount DECIMAL(12,2) OUTPUT` |
| 83 | `LIB` | `usp_LIB_Catalog_Manage` | `CMS_Procedures_lib.sql` | Provides paged OPAC availability search, book + copy detail lookup, and CRUD for CMS.Books & CMS.BookCopies with Audi... | `@Action VARCHAR(20)`, `@BookId INT`, `@CopyId INT`, `@Search NVARCHAR(100)`, `@Category NVARCHAR(80)`, `@AvailableOnly BIT`, `@Isbn NVARCHAR(20)`, `@Title NVARCHAR(250)`, `@Author NVARCHAR(200)`, `@Publisher NVARCHAR(150)`, `@Edition NVARCHAR(30)`, `@Type VARCHAR(15)`, `@Barcode NVARCHAR(50)`, `@RackLocation NVARCHAR(50)`, `@CopyStatus VARCHAR(15)`, `@RowVer BINARY(8)`, `@PageNo INT`, `@PageSize INT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@TotalCount INT` |
| 84 | `LIB` | `usp_LIB_Issue_RenewAndQuery` | `CMS_Procedures_lib.sql` | Renews an open book issue (checking max renewals and active reservation queue), lists member issues, or lists library... | `@Action VARCHAR(20)`, `@IssueId INT`, `@MemberId INT`, `@StatusFilter VARCHAR(15)`, `@MaxRenewals TINYINT`, `@ExtendDays INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 85 | `LIB` | `usp_LIB_Reservation_Manage` | `CMS_Procedures_lib.sql` | Lists, creates (preventing duplicate active holds), or cancels library book Reservations + AuditLog (FR-LIB-04). | `@Action VARCHAR(15)`, `@ReservationId INT`, `@BookId INT`, `@MemberId INT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 86 | `HST` | `usp_HST_Allocation_QueryVacateMess` | `CMS_Procedures_hst_trn.sql` | Lists role-scoped hostel allocations, vacates an active bed allocation, or generates monthly mess/hostel fee demands ... | `@Action VARCHAR(25)`, `@AllocationId INT`, `@StudentId INT`, `@HostelId INT`, `@ActiveOnly BIT`, `@VacateDate DATE`, `@BillingMonth DATE`, `@DueDate DATE`, `@AcademicYearId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 87 | `HST` | `usp_HST_HostelAndRoom_Manage` | `CMS_Procedures_hst_trn.sql` | Manages Hostels and HostelRooms CRUD and returns live bed occupancy summary by hostel/block/room (FR-HST-01). | `@Action VARCHAR(20)`, `@HostelId INT`, `@RoomId INT`, `@Name NVARCHAR(100)`, `@Gender VARCHAR(10)`, `@WardenEmployeeId INT`, `@Block NVARCHAR(20)`, `@RoomNo NVARCHAR(20)`, `@BedCapacity TINYINT`, `@MonthlyFee DECIMAL(10,2)`, `@RowVer BINARY(8)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 88 | `HST` | `usp_HST_Room_Allocate` | `CMS_Procedures_hst_trn.sql` | Checks HostelRooms.BedCapacity using UPDLOCK and ensures no active allocation exists for the student, inserts HostelA... | `@StudentId INT`, `@RoomId INT`, `@FromDate DATE`, `@MessCharge DECIMAL(10,2)`, `@AcademicYearId INT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@AllocationId INT` |
| 89 | `TRN` | `usp_TRN_Allocation_QueryAndVacate` | `CMS_Procedures_hst_trn.sql` | Lists role-scoped transport pass allocations or vacates an active pass + AuditLog (FR-TRN-01). | `@Action VARCHAR(20)`, `@TransportAllocationId INT`, `@RouteId INT`, `@StudentId INT`, `@ActiveOnly BIT`, `@VacateDate DATE`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 90 | `TRN` | `usp_TRN_Network_Manage` | `CMS_Procedures_hst_trn.sql` | Manages CRUD for transport Routes, Stops, and Vehicles + AuditLog (FR-TRN-01). | `@Action VARCHAR(20)`, `@RouteId INT`, `@StopId INT`, `@VehicleId INT`, `@Name NVARCHAR(100)`, `@Fare DECIMAL(10,2)`, `@Sequence SMALLINT`, `@RegNo NVARCHAR(30)`, `@Capacity SMALLINT`, `@DriverName NVARCHAR(100)`, `@DriverMobile NVARCHAR(20)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 91 | `TRN` | `usp_TRN_Route_Allocate` | `CMS_Procedures_hst_trn.sql` | Checks route vehicle seating capacity (UPDLOCK) and ensures no active transport pass exists for the student, inserts ... | `@StudentId INT`, `@RouteId INT`, `@StopId INT`, `@FromDate DATE`, `@AcademicYearId INT`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER`, `@TransportAllocationId INT` |
| 92 | `COM` | `usp_COM_Grievance_Manage` | `CMS_Procedures_com_por.sql` | Manages helpdesk/grievance tickets (List, GetDetail, Raise, AddComment, UpdateStatusAndAssign) enforcing complainant ... | `@Action VARCHAR(25)`, `@TicketId INT`, `@StudentId INT`, `@Category VARCHAR(30)`, `@Subject NVARCHAR(200)`, `@Description NVARCHAR(MAX)`, `@Priority VARCHAR(10)`, `@Status VARCHAR(20)`, `@AssignedToUserId INT`, `@ResolutionRemarks NVARCHAR(MAX)`, `@CommentText NVARCHAR(2000)`, `@IsInternalNote BIT`, `@AttachmentPath NVARCHAR(500)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 93 | `COM` | `usp_COM_Notice_Manage` | `CMS_Procedures_com_por.sql` | Returns audience-filtered notices for the caller, gets notice detail + targets, publishes/updates notices with outbox... | `@Action VARCHAR(20)`, `@NoticeId INT`, `@Title NVARCHAR(200)`, `@Body NVARCHAR(MAX)`, `@PublishOn DATETIME2(0)`, `@ExpiresOn DATETIME2(0)`, `@AttachmentPath NVARCHAR(500)`, `@Status VARCHAR(15)`, `@TargetsJson NVARCHAR(MAX)`, `@ChannelsJson NVARCHAR(MAX)`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 94 | `COM` | `usp_COM_Notification_QueryAndRead` | `CMS_Procedures_com_por.sql` | Returns the authenticated user's InApp notifications, marks single/all notifications as read, or records outbox worke... | `@Action VARCHAR(20)`, `@NotificationId BIGINT`, `@UnreadOnly BIT`, `@DeliverySuccess BIT`, `@ProviderMessageId NVARCHAR(120)`, `@Error NVARCHAR(500)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)` |
| 95 | `COM` | `usp_COM_Notifications_DequeueBatch` | `CMS_Procedures_com_por.sql` | Atomically claims up to @BatchSize queued outbox Notifications using UPDLOCK, READPAST for background Email/SMS deliv... | `@BatchSize INT`, `@WorkerId NVARCHAR(50)` |
| 96 | `COM` | `usp_COM_TemplateAndEvent_Manage` | `CMS_Procedures_com_por.sql` | Manages CRUD for CMS.MessageTemplates (Email/SMS/InApp with DltTemplateId) and campus CMS.Events (FR-COM-02/03). | `@Action VARCHAR(20)`, `@TemplateId INT`, `@EventId INT`, `@Code NVARCHAR(50)`, `@Channel VARCHAR(10)`, `@Subject NVARCHAR(200)`, `@Body NVARCHAR(MAX)`, `@DltTemplateId NVARCHAR(50)`, `@Title NVARCHAR(200)`, `@Description NVARCHAR(1000)`, `@StartOn DATETIME2(0)`, `@EndOn DATETIME2(0)`, `@Audience VARCHAR(30)`, `@RequestingUserId INT`, `@ActingUserName NVARCHAR(100)`, `@CorrelationId UNIQUEIDENTIFIER` |
| 97 | `POR` | `usp_POR_Dashboard_Get` | `CMS_Procedures_com_por.sql` | Consolidated Student & Parent self-service portal endpoint: Dashboard (today's timetable, attendance %, latest result... | `@Action VARCHAR(15)`, `@StudentId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 98 | `RPT` | **`usp_RPT_Dashboard_Admin`** *(PDF 10.2)* | `CMS_Procedures_rpt_aud.sql` | Returns role-scoped KPI summary and chart datasets (Admissions funnel, Program strength & fee collections, and Monthl... | `@AcademicYearId INT`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 99 | `RPT` | `usp_RPT_StandardAndRegulatory_Get` | `CMS_Procedures_rpt_aud.sql` | Generates MIS, NAAC/AICTE regulatory, University portal export, and monthly HR Payroll attendance/leave export datase... | `@ReportCode VARCHAR(30)`, `@AcademicYearId INT`, `@DepartmentId INT`, `@ProgramId INT`, `@ExamId INT`, `@ExportType VARCHAR(20)`, `@MonthStart DATE`, `@RequestingUserId INT`, `@RequestingRole VARCHAR(10)` |
| 100 | `AUD` | `usp_AUD_AuditLog_Insert` | `CMS_Procedures_rpt_aud.sql` | Appends an application-level audit record into immutable CMS.AuditLog (e.g., PDF export, document access, or manual a... | `@Entity NVARCHAR(100)`, `@EntityId NVARCHAR(50)`, `@Action VARCHAR(20)`, `@OldValue NVARCHAR(MAX)`, `@NewValue NVARCHAR(MAX)`, `@UserId INT`, `@CorrelationId UNIQUEIDENTIFIER`, `@IpAddress NVARCHAR(45)`, `@ActingUserName NVARCHAR(100)`, `@Logs NVARCHAR(MAX)`, `@AuditId BIGINT` |
| 101 | `AUD` | `usp_AUD_AuditLog_Search` | `CMS_Procedures_rpt_aud.sql` | Provides paged read-only search over the yearly partitioned immutable CMS.AuditLog table (FR-RPT-04). | `@Entity NVARCHAR(100)`, `@EntityId NVARCHAR(50)`, `@UserId INT`, `@Action VARCHAR(20)`, `@FromDate DATETIME2(0)`, `@ToDate DATETIME2(0)`, `@PageNo INT`, `@PageSize INT`, `@TotalCount INT` |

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

---

## 13. Multi-Tenant SaaS Schema & Isolation Upgrade (`[Multi-Tenant Upgrade — Phase MT-1]`)

> **Upgrade Purpose:** Converts the single-college database baseline (§§1–12) into a **shared-database multi-tenant SaaS schema** supporting multiple purchasing colleges (`Tenants`), public plan-purchase requests (`TenantOnboardingRequests`), a separate Platform SuperAdmin portal (`PlatformUsers` + `DB/CMS_Procedures_plt.sql`), and SQL Server Row-Level Security (`RLS`).

### 13.1 New Platform, Billing & Tenancy Tables (`DB/CMS_tables.sql`)

| Table | Columns, Types & Constraints |
|---|---|
| **PlatformUsers** | `PlatformUserId INT IDENTITY(1,1) PK`; `UserName NVARCHAR(100) NOT NULL`; `Email NVARCHAR(200) NOT NULL`; `PasswordHash NVARCHAR(255) NOT NULL` (`PBKDF2-SHA256$600000$...`); `RoleCode VARCHAR(10) NOT NULL DEFAULT 'PSA'`; `TwoFactorEnabled BIT NOT NULL DEFAULT 1`; `FailedAttempts INT NOT NULL DEFAULT 0`; `LockoutUntil DATETIME2(0) NULL`; `SecurityStamp UNIQUEIDENTIFIER NOT NULL DEFAULT NEWID()`; `LastLoginOn DATETIME2(0) NULL`; `UX_PlatformUsers_UserName` (`WHERE isDeleted = 0`); `UX_PlatformUsers_Email` (`WHERE isDeleted = 0`) |
| **Plans** | `PlanId INT IDENTITY(1,1) PK`; `Code NVARCHAR(30) NOT NULL`; `Name NVARCHAR(100) NOT NULL`; `Description NVARCHAR(500) NULL`; `MonthlyPriceInr DECIMAL(12,2) NOT NULL`; `AnnualPriceInr DECIMAL(12,2) NOT NULL`; `MaxStudents INT NOT NULL`; `MaxStaff INT NOT NULL`; `MaxStorageMb INT NOT NULL`; `EnabledModulesJson NVARCHAR(MAX) NOT NULL CHECK (ISJSON(EnabledModulesJson) = 1)`; `IsPublic BIT NOT NULL DEFAULT 1`; `UX_Plans_Code` (`WHERE isDeleted = 0`) |
| **Tenants** | `TenantId INT IDENTITY(1,1) PK`; `Slug NVARCHAR(60) NOT NULL`; `CollegeCode NVARCHAR(20) NOT NULL`; `Name NVARCHAR(200) NOT NULL`; `PlanId INT NOT NULL FK->Plans`; `Status VARCHAR(20) NOT NULL DEFAULT 'Active' CHECK IN ('Active','Suspended','Expired','Archived')`; `SubscriptionStartsOn DATE NOT NULL`; `SubscriptionEndsOn DATE NOT NULL`; `OnboardingRequestId BIGINT NULL`; `UX_Tenants_Slug` (`WHERE isDeleted = 0`); `UX_Tenants_CollegeCode` (`WHERE isDeleted = 0`) |
| **TenantOnboardingRequests** | `OnboardingRequestId BIGINT IDENTITY(1,1) PK`; `RequestNo NVARCHAR(30) NOT NULL`; `CollegeName NVARCHAR(200) NOT NULL`; `DesiredSlug NVARCHAR(60) NOT NULL`; `OfficialEmail NVARCHAR(200) NOT NULL`; `ContactName NVARCHAR(150) NOT NULL`; `ContactPhone NVARCHAR(30) NOT NULL`; `Address NVARCHAR(500) NOT NULL`; `PlanId INT NOT NULL FK->Plans`; `BillingCycle VARCHAR(15) NOT NULL CHECK IN ('Monthly','Annual')`; `QuotedAmountInr DECIMAL(12,2) NOT NULL`; `PaymentReference NVARCHAR(120) NULL`; `PaymentProofPath NVARCHAR(500) NULL`; `Status VARCHAR(20) NOT NULL DEFAULT 'PendingApproval' CHECK IN ('PendingApproval','Approved','Rejected')`; `ReviewedByPlatformUserId INT NULL FK->PlatformUsers`; `ReviewedOn DATETIME2(0) NULL`; `ReviewRemarks NVARCHAR(500) NULL`; `ProvisionedTenantId INT NULL FK->Tenants`; `UX_Onboarding_RequestNo` (`WHERE isDeleted = 0`) |
| **TenantSubscriptions** | `SubscriptionId BIGINT IDENTITY(1,1) PK`; `TenantId INT NOT NULL FK->Tenants`; `PlanId INT NOT NULL FK->Plans`; `BillingCycle VARCHAR(15) NOT NULL`; `AmountInr DECIMAL(12,2) NOT NULL`; `StartsOn DATE NOT NULL`; `EndsOn DATE NOT NULL`; `Status VARCHAR(20) NOT NULL CHECK IN ('Active','Expired','Cancelled')` |
| **TenantInvoices** | `InvoiceId BIGINT IDENTITY(1,1) PK`; `TenantId INT NOT NULL FK->Tenants`; `SubscriptionId BIGINT NOT NULL FK->TenantSubscriptions`; `InvoiceNo NVARCHAR(40) NOT NULL`; `AmountInr DECIMAL(12,2) NOT NULL`; `PaymentStatus VARCHAR(20) NOT NULL CHECK IN ('Pending','Paid','Void')`; `PaymentRef NVARCHAR(120) NULL`; `PaidOn DATETIME2(0) NULL`; `UX_TenantInvoices_No` (`WHERE isDeleted = 0`) |
| **TenantSequences** | `TenantId INT NOT NULL FK->Tenants`; `SequenceName VARCHAR(40) NOT NULL CHECK IN ('ApplicationNo','EnrolmentNo','HallTicketNo','ReceiptNo')`; `CurrentValue BIGINT NOT NULL DEFAULT 0`; `Prefix NVARCHAR(20) NOT NULL`; `PK(TenantId, SequenceName)` — replaces global `CMS.Seq_*` objects using `UPDLOCK, HOLDLOCK` per tenant |
| **TenantIntegrations** | `IntegrationId INT IDENTITY(1,1) PK`; `TenantId INT NOT NULL FK->Tenants`; `IntegrationType VARCHAR(30) NOT NULL CHECK IN ('PaymentGateway','Smtp','Sms','Biometric')`; `ConfigEncrypted NVARCHAR(MAX) NOT NULL`; `IsEnabled BIT NOT NULL DEFAULT 1`; `UX_TenantIntegrations_Type` on `(TenantId, IntegrationType) WHERE isDeleted = 0` |

### 13.2 `TenantId` Rollout & Scoped Unique Indexes
- **Every tenant-owned table** across Security (`Users`, `Roles`, `UserRoles`, `RolePermissions`, `RefreshTokens`, `LoginAudit`, `PasswordResetTokens`, `UserOtps`), Master (`AcademicYears`..`InstitutionProfile`), Admissions, SIS, Faculty, Timetable, Attendance, Exams, Fees, Library, Hostel/Transport, Communication, and Audit (`AuditLog`) receives `TenantId INT NOT NULL FK -> CMS.Tenants(TenantId)` (with `Permissions` kept as global permission catalog or tenant-mapped).
- **Scoped Unique Indexes (Replacing Global Uniqueness):**
  - `UX_AcademicYears_SingleActive` → `(TenantId, IsActive) WHERE IsActive = 1 AND isDeleted = 0`
  - `UX_Users_UserName` → `(TenantId, UserName) WHERE isDeleted = 0`
  - `UX_Users_Email` → `(TenantId, Email) WHERE Email IS NOT NULL AND isDeleted = 0`
  - `UX_Roles_RoleCode` → `(TenantId, RoleCode) WHERE isDeleted = 0`
  - `UX_Departments_Code`, `UX_Programs_Code`, `UX_Courses_Code`, `UX_GradeSchemes_Code`, `UX_Students_EnrolmentNo`, `UX_Applications_No`, `UX_Payments_ReceiptNo` → all prefixed with `TenantId`.

### 13.3 SQL Server Row-Level Security (`RLS`) & Session Context
- `CMS.DataAccess.Core.SqlHelper` sets `SESSION_CONTEXT(N'TenantId', @TenantId)` (or `SESSION_CONTEXT(N'IsPlatformContext', 1)` for Platform SuperAdmin operations) on every opened connection.
- `CMS.fn_TenantAccessPredicate(@TenantId INT)` returns `1` when `@TenantId = CAST(SESSION_CONTEXT(N'TenantId') AS INT)` **or** `CAST(SESSION_CONTEXT(N'IsPlatformContext') AS BIT) = 1`.
- `CREATE SECURITY POLICY CMS.TenantIsolationPolicy` binds `ADD FILTER PREDICATE` and `ADD BLOCK PREDICATE` to every tenant-owned table as defense-in-depth alongside `@TenantId` stored-procedure parameters.

### 13.4 New Platform Stored Procedures (`DB/CMS_Procedures_plt.sql`)

| # | Procedure | Purpose |
|---|---|---|
| 1 | `CMS.usp_PLT_User_ValidateLogin` | Authenticates `CMS.PlatformUsers` (`PSA`) separately from college `CMS.Users`. |
| 2 | `CMS.usp_PLT_Plan_CRUD` | Lists public/all subscription `Plans`, creates/updates plans, and toggles visibility. |
| 3 | `CMS.usp_PLT_Onboarding_Submit` | Public endpoint handler saving a college's plan-purchase request & payment reference into `CMS.TenantOnboardingRequests`. |
| 4 | `CMS.usp_PLT_Onboarding_ApproveAndProvision` | Atomically approves payment, creates `CMS.Tenants`, `TenantSubscriptions`, `TenantInvoices`, `TenantSequences`, `InstitutionProfile`, default college `Roles`/`RolePermissions`, `CBCS-10PT` `GradeScheme`, initial `AcademicYear`, and the College Admin `Users` account (`MustChangePassword = 1`), and queues welcome email. |
| 5 | `CMS.usp_PLT_Onboarding_Reject` | Marks a pending onboarding request `Rejected` with remarks + audit record. |
| 6 | `CMS.usp_PLT_Tenant_ListAndActivity` | Cross-college listing with student/staff counts, fee/storage usage, last activity timestamp, and plan status for Platform SuperAdmin. |
| 7 | `CMS.usp_PLT_Tenant_UpdateStatus` | Suspends, reactivates, renews, or upgrades/downgrades a college's plan & `SubscriptionEndsOn`. |
| 8 | `CMS.usp_PLT_Dashboard_Overview` | Platform-wide KPIs (active colleges, pending approvals, MRR/revenue, total students/staff across tenants). |
| 9 | `CMS.usp_SYS_NextSequenceValue` | Atomically increments `CMS.TenantSequences` (`UPDLOCK, HOLDLOCK`) for `ApplicationNo`, `EnrolmentNo`, `HallTicketNo`, and `ReceiptNo` scoped by `@TenantId`. |

### 13.5 Multi-Tenant Deployment Order Delta
- Deploy `CMS.PlatformUsers`, `CMS.Plans`, `CMS.Tenants`, `CMS.TenantOnboardingRequests`, `CMS.TenantSubscriptions`, `CMS.TenantInvoices`, `CMS.TenantSequences`, `CMS.TenantIntegrations` **before** `CMS.Users` and Master tables.
- Deploy `CMS.fn_TenantAccessPredicate` + `CMS.TenantIsolationPolicy` **after** all tables and indexes are created, and deploy `DB/CMS_Procedures_plt.sql` alongside the refactored `DB/CMS_Procedures_*.sql` files.
