# Local Setup, Post-Pull Changes (Up Through Day 4) & Multi-PC Handoff Guide

This document is the authoritative handoff reference for developers and AI coding assistants. It covers **every code, UI, test, configuration, and database change made since merging branch `anb` (`7341080`)**, including **Avi's post-pull fixes (`c4892cf`, `5545723`)** and the complete **Day 3 + Day 4 + Theme/Dev-Login implementation (`a0a3817`)**.

---

## 1. Timeline Summary Since `7341080`

| Commit | Author | Scope |
|---|---|---|
| `7341080` | Merge | Baseline Day 1 & Day 2 codebase (`Auth`, `Masters`, `Admissions`, `Students`, `Faculty`, `Timetable`, `Attendance`, `NotificationOutboxWorker`). |
| `c4892cf`, `5545723` | `AVIJIT PAKHIRA` | SQL `Fallback` connection string, `ApiClientExceptionFilter` (`401`/`403` handling), `OnValidatePrincipal` stale-cookie check, `[AllowAnonymous]` on public `MastersController` endpoints, role-scoped `TimetableController` dropdowns, `UnitTest1.cs` fix, initial `CMS_THEME_AND_ANIMATIONS.md` & `LOCAL_SETUP_AND_CHANGES.md`. |
| `a0a3817` | `Anubhaw Gupta` | Day 3 (`Fees`, `Exams`, `Student/Parent Portal`), Day 4 (`Hostel & Transport`, `Library`, `Notices/Events/Grievances`, `Executive MIS & Audit Trail`), Development-only `DevQuickLogin` across 11 sample roles, AnbCrafts Day/Night theme & landing page polish, compiled Tailwind v4 CSS bundle, and Day 3/4 unit + controller security tests. |

---

## 2. Modified Files Since `7341080`

| File | Summary of Changes | Why It Matters |
|---|---|---|
| `src/CMS.Api/appsettings.Development.json` | Configured `ConnectionStrings:Default` (`sa` / `mcc#1234`) and `ConnectionStrings:Fallback` (`Integrated Security=True`). | Supports both SQL Auth and Windows Auth seamlessly on local SQL Server. |
| `src/CMS.DataAccess/Core/SqlHelper.cs` | Added `OpenConnectionWithFallbackAsync`, `InOutParam`, `HasColumn`, and nullable `SqlDataReader` extensions (`GetInt64OrNull`, `GetInt16OrNull`, `GetDecimalOrNull`, `GetInt32OrNull`, `GetStringOrNull`, `GetDateTimeOrNull`, `GetBytesOrNull`). | Fallback DB connectivity plus clean `IN/OUT` `SqlParameter` support for upsert stored procedures (`@FeeStructureId`, `@ExamId`, `@HostelId`, etc.). |
| `src/CMS.DataAccess/Core/StoredProcedures.cs` | Added all stored procedure name constants for `Fees`, `Exams`, `Portal`, `SysIdempotencyKeyCheckAndSave`, `HostelTransport`, `Library`, `Communication`, and `RptStandardAndRegulatoryGet`. | Enforces centralized stored-procedure-only naming across all 4 days of modules. |
| `src/CMS.DataAccess/Core/TvpBuilder.cs` | Fixed `CreateMarkEntries` schema to `(StudentId, MarksObtained, IsAbsent, IsMalpractice)` matching SQL type `CMS.MarkEntryType`. | Prevents TVP schema mismatch errors when calling `CMS.usp_EXM_Marks_SaveBulk`. |
| `src/CMS.Business/ServiceCollectionExtensions.cs` | Registered all Day 3 & Day 4 repositories and domain services (`Fees`, `Exams`, `Portal`, `HostelTransport`, `Library`, `Communication`, `ReportsAudit`). | Wires full DI graph in `CMS.Api`. |
| `src/CMS.Api/Controllers/V1/MastersController.cs` | Added `[AllowAnonymous]` to `ListAcademicYears` and `ListPrograms`. | Allows unauthenticated `/Admission/PublicApply` form to load dropdowns. |
| `src/CMS.Web/Program.cs` | Registered `ApiClientExceptionFilter`, `CookieAuthenticationEvents.OnValidatePrincipal`, and named `HttpClient` `"CmsApiPublic"` pointing to `CMS:Api:BaseUrl`. | Handles `401`/`403` globally, rejects stale cookies lacking `cms.at`/`cms.rt`, and lets `OnlinePaymentController.SimulateWebhook` post signed sandbox callbacks directly to the API webhook route. |
| `src/CMS.Web/Areas/Academic/Controllers/TimetableController.cs` | Restricted staff/editor dropdown queries (`periods`, `rooms`, `academic-years`, `sections`, `courses`, `faculty/employees`) to roles `SA`, `RG`, and `HOD`. | Prevents `403 Forbidden` when `STU`, `PAR`, or `FAC` views Timetable. |
| `src/CMS.Web/Areas/Admin/Controllers/InstitutionController.cs` | Adjusted handling aligned with `CMS_THEME_AND_ANIMATIONS.md`. | Theme / institution profile alignment. |
| `src/CMS.Web/Controllers/AccountController.cs` & `src/CMS.Web/Views/Account/Login.cshtml` | Added `// TODO(pre-prod-cleanup)` **Development-only** `DevQuickLogin` (`_env.IsDevelopment()` guarded) with 11 clickable role cards (`admin`..`par.rajesh`, password `Cms@12345`, auto-verifies `DevOtpPreview` when 2FA is enabled). | Enables instant QA switching across all 11 roles in Development; returns `404 NotFound` in Production (must be removed before final production release). |
| `src/CMS.Web/Views/Shared/_Layout.cshtml` | Preserved Day/Night theme styling (`theme.css`) and appended role-gated sidebar links for `Fees & Finance`, `Examinations`, `Self-Service Portal`, `Profile Approvals`, `Campus Services` (`Hostel`, `Transport`, `Library`), `Communication` (`Notices`, `Helpdesk`), and `MIS & Audit`. | Complete single-shell navigation across all 4 days of MVC areas. |
| `src/CMS.Web/Views/Home/Index.cshtml`, `wwwroot/css/theme.css`, `wwwroot/css/app.css`, `wwwroot/js/site.js` | Implemented AnbCrafts Day/Night palette (`#3730A3` Indigo / `#D97706` Amber), landing page scroll animations, and compiled Tailwind CSS v4.3.5 output (`app.css`). | Production-ready styling without Bootstrap or jQuery. |
| `tests/CMS.Tests.Unit/UnitTest1.cs` & `tests/CMS.Tests.Unit/Web/ControllerSecurityTests.cs` | Added `using Xunit;`; added `DevQuickLogin_OutsideDevelopment_ReturnsNotFound` while verifying `[ValidateAntiForgeryToken]` via reflection across every mutating MVC action in all Day 1–4 areas. | Guarantees zero CSRF gaps and confirms `DevQuickLogin` is disabled outside `Development`. |

---

## 3. Complete List of Added / Created Files Since `7341080`

### Documentation (`docs/`)
- `docs/CMS_THEME_AND_ANIMATIONS.md`
- `docs/LOCAL_SETUP_AND_CHANGES.md` *(this file)*

### Models & DTO Contracts (`src/CMS.Models/`)
- `src/CMS.Models/Finance/FeesContracts.cs` (`FeeHeadDto`, `FeeStructureDto`, `StudentDuesSummaryDto`, `CollectCounterPaymentRequest`, `OnlinePaymentInitiateRequest/Response`, `PaymentWebhookPayload`, `PaymentReceiptDto`, `ConcessionDto`, `LateFeeRuleDto`, `RefundDto`, `TallyExportRequest/ResultDto`, etc.)
- `src/CMS.Models/Academics/ExamsContracts.cs` (`ExamTypeDto`, `ExamDto`, `ExamScheduleDto`, `HallTicketGenerateResponse`, `StudentHallTicketDto`, `MarksGridRowDto`, `MarksSaveBulkRequest`, `StudentResultViewDto`, `ExamAnalyticsDto`, `RevaluationDto`)
- `src/CMS.Models/Portal/PortalContracts.cs` (`PortalWardDto`, `PortalDashboardDto`, `PortalDownloadsDto`, `ProfileUpdateRequestDto`, `SubmitProfileUpdateRequestDto`, `DecideProfileUpdateRequestDto`)
- `src/CMS.Models/Campus/HostelTransportContracts.cs` (`HostelDto`, `HostelRoomDto`, `HostelOccupancySummaryDto`, `HostelAllocationDto`, `TransportRouteDto`, `TransportStopDto`, `TransportVehicleDto`, `TransportAllocationDto`)
- `src/CMS.Models/Campus/LibraryContracts.cs` (`LibraryBookOpacDto`, `LibraryBookDetailDto`, `BookIssueRequest`, `BookReturnRequest/ResultDto`, `LibraryIssueDto`, `LibraryFineDto`, `LibraryReservationDto`)
- `src/CMS.Models/Communication/CommunicationContracts.cs` (`NoticeDto`, `NoticeUpsertRequest`, `InAppNotificationDto`, `MessageTemplateDto`, `CampusEventDto`, `GrievanceDto`, `GrievanceDetailDto`)
- `src/CMS.Models/Audit/ReportsAuditContracts.cs` (`AdminDashboardDto`, `StudentStrengthReportRow`, `AttendanceComplianceRow`, `ExamPerformanceReportRow`, `PayrollExportRow`, `AuditLogItemDto`)

### DataAccess Repositories (`src/CMS.DataAccess/Repositories/` — Pure `Microsoft.Data.SqlClient` + Stored Procedures)
- `src/CMS.DataAccess/Repositories/FeesRepository.cs`
- `src/CMS.DataAccess/Repositories/ExamsRepository.cs`
- `src/CMS.DataAccess/Repositories/PortalRepository.cs`
- `src/CMS.DataAccess/Repositories/HostelTransportRepository.cs`
- `src/CMS.DataAccess/Repositories/LibraryRepository.cs`
- `src/CMS.DataAccess/Repositories/CommunicationRepository.cs`
- `src/CMS.DataAccess/Repositories/ReportsAuditRepository.cs`

### Business Services (`src/CMS.Business/Modules/`)
- `src/CMS.Business/Modules/Fees/FeesService.cs` *(includes SHA-256 `Idempotency-Key` enforcement, raw-body HMAC/signature verification via `IPaymentGateway`, and Tally XML voucher builder)*
- `src/CMS.Business/Modules/Exams/ExamsService.cs` *(max-marks, Absent/Malpractice validation, `STU`/`PAR` student-ID resolution via `IPortalRepository`)*
- `src/CMS.Business/Modules/Portal/PortalService.cs` *(ward resolution + field allow-list validation for profile update requests)*
- `src/CMS.Business/Modules/HostelTransport/HostelTransportService.cs`
- `src/CMS.Business/Modules/Library/LibraryService.cs`
- `src/CMS.Business/Modules/Communication/CommunicationService.cs`
- `src/CMS.Business/Modules/ReportsAudit/ReportsAuditService.cs` *(includes `ExportPayrollCsvAsync` + `CMS.usp_AUD_AuditLog_Insert`)*

### Web API Controllers (`src/CMS.Api/Controllers/V1/`)
- `src/CMS.Api/Controllers/V1/FeesController.cs` (`/api/v1/fees/*`)
- `src/CMS.Api/Controllers/V1/ExamsController.cs` (`/api/v1/exams/*`)
- `src/CMS.Api/Controllers/V1/PortalController.cs` (`/api/v1/portal/*`)
- `src/CMS.Api/Controllers/V1/HostelTransportController.cs` (`/api/v1/hostels/*`, `/api/v1/transport/*`)
- `src/CMS.Api/Controllers/V1/LibraryController.cs` (`/api/v1/library/*`)
- `src/CMS.Api/Controllers/V1/CommunicationController.cs` (`/api/v1/communication/*`)
- `src/CMS.Api/Controllers/V1/ReportsAuditController.cs` (`/api/v1/reports/*`, `/api/v1/audit-logs`)

### Web MVC Filter & Areas (`src/CMS.Web/`)
- `src/CMS.Web/Filters/ApiClientExceptionFilter.cs`
- **Area `Fees` (`src/CMS.Web/Areas/Fees/`):**
  - `Controllers/`: `FeeStructuresController.cs`, `CounterCollectionController.cs`, `OnlinePaymentController.cs`, `ConcessionsController.cs`
  - `Views/`: `_ViewImports.cshtml`, `FeeStructures/Index.cshtml`, `CounterCollection/Index.cshtml`, `CounterCollection/Receipt.cshtml`, `OnlinePayment/Index.cshtml`, `OnlinePayment/SandboxCheckout.cshtml`, `OnlinePayment/Callback.cshtml`, `Concessions/Index.cshtml`
- **Area `Exam` (`src/CMS.Web/Areas/Exam/`):**
  - `Controllers/`: `ExamSetupController.cs`, `HallTicketsController.cs`, `MarksController.cs`, `ResultsController.cs`
  - `Views/`: `_ViewImports.cshtml`, `ExamSetup/Index.cshtml`, `HallTickets/Index.cshtml`, `HallTickets/Print.cshtml`, `Marks/Index.cshtml`, `Results/Index.cshtml`, `Results/GradeCard.cshtml`
- **Area `Portal` (`src/CMS.Web/Areas/Portal/`):**
  - `Controllers/`: `DashboardController.cs`, `DownloadsController.cs`, `MyProfileController.cs`
  - `Views/`: `_ViewImports.cshtml`, `Dashboard/Index.cshtml`, `Downloads/Index.cshtml`, `MyProfile/Index.cshtml`, `MyProfile/Queue.cshtml`
- **Area `Campus` (`src/CMS.Web/Areas/Campus/`):**
  - `Controllers/`: `HostelController.cs`, `TransportController.cs`, `LibraryController.cs`
  - `Views/`: `_ViewImports.cshtml`, `Hostel/Index.cshtml`, `Transport/Index.cshtml`, `Library/Index.cshtml`
- **Area `Communication` (`src/CMS.Web/Areas/Communication/`):**
  - `Controllers/`: `NoticesController.cs`, `GrievancesController.cs`
  - `Views/`: `_ViewImports.cshtml`, `Notices/Index.cshtml`, `Grievances/Index.cshtml`, `Grievances/Detail.cshtml`
- **Area `Reports` (`src/CMS.Web/Areas/Reports/`):**
  - `Controllers/`: `ExecutiveController.cs`, `AuditLogsController.cs`
  - `Views/`: `_ViewImports.cshtml`, `Executive/Index.cshtml`, `AuditLogs/Index.cshtml`

### Tests (`tests/CMS.Tests.Unit/`)
- `tests/CMS.Tests.Unit/Modules/Day3ServiceTests.cs`
- `tests/CMS.Tests.Unit/Modules/Day4ServiceTests.cs`

---

## 4. Database Setup Required on Any New PC

1. Execute **`DB/CMS_tables.sql`**, then all **`DB/CMS_Procedures_*.sql`** scripts (must include `DB/CMS_Procedures_rpt_aud.sql` so `CMS.usp_SYS_Ping` exists for `/health/ready`), then **`DB/CMS_sample_data.sql`**.
2. Replace `DEV_SEED_HASH_PLACEHOLDER` in `CMS.Users` with a valid PBKDF2-SHA256 (600,000 iterations) hash for **`Cms@12345`** (and optionally set `MustChangePassword = 0` for local testing). Run with `SET QUOTED_IDENTIFIER ON` / `sqlcmd -I` due to filtered unique indexes on `CMS.Users`.
3. Update `src/CMS.Api/appsettings.Development.json` (`ConnectionStrings:Default` and `ConnectionStrings:Fallback`) to match the local SQL Server instance and credentials.

---

## 5. Architecture & Security Guardrails (What NOT to Break)

- **Pure `Microsoft.Data.SqlClient` + Stored Procedures Only:** Do **NOT** introduce EF Core, Dapper, inline SQL strings, or SQL connection strings in `CMS.Web`. Every database call must invoke a `CMS.usp_*` stored procedure via `SqlHelper`.
- **TVP Exact Schemas:** `CMS.MarkEntryType` has 4 columns (`StudentId`, `MarksObtained`, `IsAbsent`, `IsMalpractice`) — do not alter `TvpBuilder.CreateMarkEntries` column count/order without altering `DB/CMS_tables.sql`.
- **DTO Property Names in Razor Views:** Remember `StudentListItemDto` and `EmployeeListItemDto` expose `FirstName` + `LastName` (no `FullName` property). `PortalDashboardDto` exposes `CourseAttendance` (per-course list) + computed `OverallAttendancePercent`.
- **CSRF Anti-Forgery:** Every `[HttpPost]`, `[HttpPut]`, `[HttpPatch]`, and `[HttpDelete]` action in `CMS.Web` must carry `[ValidateAntiForgeryToken]` (automatically enforced by `ControllerSecurityTests.AllMvcStateChangingActions_MustHaveValidateAntiForgeryToken`).
- **Tailwind CSS v4 Rebuild on Windows PowerShell:** Run inside `src/CMS.Web/` using **`npx.cmd`** (avoid `npx` ExecutionPolicy failure):
  ```powershell
  npx.cmd --no-install @tailwindcss/cli -i ./Styles/app.css -o ./wwwroot/css/app.css --minify
  ```
- **Public & Sandbox Routes:** Keep `[AllowAnonymous]` on `MastersController.ListAcademicYears`, `MastersController.ListPrograms`, `AdmissionsController` public endpoints, and `FeesController.Webhook`. Keep `ApiClientExceptionFilter`, `OnValidatePrincipal`, `"CmsApiPublic"` HTTP client, and `Directory.Build.props` (`EnableSourceControlManagerQueries=false`) intact.
- **Pre-Production Cleanup Reminder:** Before final production deployment/handoff, remove `DevQuickLogin` (`AccountController.cs`), the dev quick-login role panel (`Views/Account/Login.cshtml`), and `DevQuickLogin_OutsideDevelopment_ReturnsNotFound` (`ControllerSecurityTests.cs`), or verify `ASPNETCORE_ENVIRONMENT=Production`.

---

## 6. Verification Checklist (Verified Passing on `2026-12-03`)

1. **Build Solution:** `dotnet build CMS.slnx` → `0` Errors across all 6 projects (`CMS.Models`, `CMS.DataAccess`, `CMS.Business`, `CMS.Api`, `CMS.Web`, `CMS.Tests.Unit`).
2. **Unit & Security Tests:** `dotnet test --solution CMS.slnx` → **`29 / 29` passed** (`0` failed, `0` skipped).
3. **Run Solution in Visual Studio / CLI:**
   - Start `CMS.Api` (`https://localhost:7101` / `http://localhost:5101`) and `CMS.Web` (`https://localhost:7011`).
   - Confirm `https://localhost:7101/health/ready` returns `200 OK` (`success: true`) and `https://localhost:7011/` shows `API & DB: Connected`.
   - Sign in at `/Account/Login` with any of the 11 roles (`admin`, `principal`, `registrar`, `hod.cse`, `fac.arjun`, `exam.ctrl`, `acc.neha`, `lib.karan`, `warden.ravi`, `stu.ananya`, `par.rajesh` — password `Cms@12345` or Dev Quick Login) and verify every module area (`/Admission/*`, `/Academic/*`, `/Fees/*`, `/Exam/*`, `/Portal/*`, `/Campus/*`, `/Communication/*`, `/Reports/*`).
