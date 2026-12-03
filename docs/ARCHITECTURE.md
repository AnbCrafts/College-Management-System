# CMS — Solution Architecture

**Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (`01-Dec-2026`, §§8–9, §15, §18–19)  
**Companion Specifications:** `PRD.md`, `SYSTEM_DESIGN.md`, `DATABASE.md`, `API.md`, `AUTH_SECURITY.md`, `DESIGN.md`, `INTEGRATIONS.md`, `SETUP.md`, `DEBUGGING.md`, `TESTING.md`, `OPERATIONS_RUNBOOK.md`

> **Labeling Convention (`R1` / `R2`):**
> - **`[Baseline: CMS-PRD-BRD-001 v1.0]`** denotes requirements, architectural boundaries, NFRs, and baseline technology references mandated by `CMS-PRD-BRD-001` v1.0. Wherever any conflict arises between planning documents and `CMS-PRD-BRD-001` v1.0, `CMS-PRD-BRD-001` v1.0 takes precedence.
> - **`[Production-Grade Upgrade]`** denotes verified December 2026 stable runtime/package upgrades (replacing EOL `.NET 8`), operational hardening, HTTP resilience, background worker orchestration, and scale-out controls added for production readiness.

---

## 1. Tech Stack (`[Baseline: CMS-PRD-BRD-001 v1.0 §9.2]` vs. `[Production-Grade Upgrade]`)

All technology versions below are verified December 2026 stable GA releases (zero preview, beta, release-candidate, or unpinned references).

| Layer | `[Baseline: CMS-PRD-BRD-001 v1.0]` | `[Production-Grade Upgrade / Pinned Stable GA (Dec 2026)]` | Purpose & Architectural Rationale |
|---|---|---|---|
| **Front End (Web UI)** | `ASP.NET MVC 5` (`.NET Framework 4.8`), Razor | **ASP.NET Core MVC / Razor Pages (`.NET 10.0.15 LTS`)** (`CMS.Web`) | Cross-platform presentation-only tier (zero DB connection), native Tag Helpers & DI. |
| **UI Framework (`D-01`)** | `Bootstrap 5.3` primary; `Tailwind CSS 3` optional for public admissions site; HTML5, CSS3 | **`Tailwind CSS v4`** (primary across all portals & public admissions; `Bootstrap 5.3.9` optional if standardized — **never mixed on same page**) | Finalizes Decision `D-01` cleanly (`DESIGN.md`). |
| **Client Scripts** | `jQuery`, `jQuery Validation (unobtrusive)`, `DataTables`, `Chart.js`, `SweetAlert2` | **`aspnet-client-validation`** (vanilla JS, zero jQuery) + **`Chart.js 4.6.2`** + **`SweetAlert2 11.26.26`** + **`@microsoft/signalr`** | Modern lightweight validation and real-time notification bell without jQuery dependency. |
| **API / Business / DataAccess Runtime** | `ASP.NET Core 8 Web API (LTS)`, versioned `/api/v1` | **`.NET 10.0.15 LTS`** (SDK **`10.0.404`**, supported to `14-Nov-2028`) for `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Tests` | **Critical R2 Upgrade:** `.NET 8 (LTS)` reached End of Support on `10-Nov-2026`; `.NET 10 LTS` restores active security patching through Nov 2028. |
| **Shared Contracts** | `CMS.Models` (`.NET Standard 2.0`) | **`.NET 10 LTS`** (`net10.0`) | Unified target framework shared cleanly by `CMS.Web` and `CMS.Api`. |
| **API Docs / OpenAPI** | `Swagger / OpenAPI (Swashbuckle)`, non-prod only | **`Swashbuckle.AspNetCore 11.0.1`** + **`Microsoft.AspNetCore.OpenApi 10.0.15`** (+ optional **`Scalar.AspNetCore 2.16.20`**), non-prod only | Verified `net10.0`-compatible stable OpenAPI packages; strictly disabled in `Production`. |
| **Auth & Security** | `JWT Bearer + Refresh tokens`, `Policy-based auth`, `HtmlSanitizer`, `PBKDF2/BCrypt` | **`Microsoft.AspNetCore.Authentication.JwtBearer 10.0.15`** + **`Microsoft.IdentityModel.Tokens 8.23.0`** + **`HtmlSanitizer 11.0.74`** + native **`PBKDF2-HMAC-SHA256`** (>= 600,000 iterations via `Rfc2898DeriveBytes.Pbkdf2`; **`BCrypt.Net-Next 4.2.0`** cost >= 12 noted as compatible alternative) | Eliminates unpinned security packages and standardizes password hashing (`AUTH_SECURITY.md`). |
| **Data Access** | `ADO.NET (Microsoft.Data.SqlClient)`, stored procedures only | **`Microsoft.Data.SqlClient 8.0.0`** (`CommandType.StoredProcedure` only, typed `SqlParameter` + TVPs, zero ORM/dynamic SQL) | Latest stable GA ADO.NET driver with TDS 8.0 / TLS 1.3 and Always Encrypted support. |
| **Database** | `Microsoft SQL Server 2019 / 2022` (Standard) | **`SQL Server 2025 (17.x) CU11`** (GA `18-Nov-2025`, supported to `07-Jan-2036`; **`SQL Server 2022 CU28`** also supported) | Latest GA SQL Server release supporting TDE, Always On, RCSI, native JSON, table partitioning, `SEQUENCE`, and TVPs. |
| **DB Tooling (SSDT)** | `SSDT Database Project (DACPAC)` | **`Visual Studio 2026 (18.12.x / LTSC 18.11)`** or **`VS 2022 (17.14.x)`** + **`Microsoft.SqlServer.DacFx 170.6.60`** (`SqlPackage`) | Deterministic schema-as-code DACPAC deployments (`SETUP.md`). |
| **Validation** | `FluentValidation` (business layer) | **`FluentValidation 12.2.0`** + **`FluentValidation.DependencyInjectionExtensions 12.2.0`** | Authoritative server-side rule validation in `CMS.Business`. |
| **Reporting & Exports** | `RDLC / QuestPDF / ClosedXML (EPPlus)` | **`QuestPDF 2026.9.2`** (API-side PDF; note commercial license tier if org annual revenue > $1M) + **`ClosedXML 0.105.1`** (MIT Excel; preferred over EPPlus Polyform license) + optional **`Microsoft.ReportingServices.ReportViewerControl.WebForms 150.1781.0`** (`RDLC`) | Eliminates EPPlus commercial licensing risk while pinning PDF/Excel engines. |
| **Logging** | `Serilog (file + SQL sink)`; `NLog / ELMAH` for MVC | **`Serilog 4.4.1`** + **`Serilog.AspNetCore 11.0.0`** + **`Serilog.Sinks.File 7.0.0`** + **`Serilog.Sinks.MSSqlServer 8.1.0`** (API/Worker); **`NLog 6.2.2`** / **`NLog.Web 6.3.0`** + **`Elmah.Mvc 2.1.2`** (`CMS.Web`) | Reconciles API and MVC structured logging stacks (`DEBUGGING.md`). |
| **HTTP Resilience & Caching** | `HttpClient`, `IMemoryCache` (*Redis if scaled out*) | **[Production-Grade Upgrade]:** **`Polly 8.9.1`** (`netstandard2.0` in `CMS.Web` `ApiClient`); **`Microsoft.Extensions.Http.Resilience 11.0.1`** (`10.4.0` on strict `10.x` train, in `CMS.Api`; replacing deprecated `Microsoft.Extensions.Http.Polly`); **`Microsoft.Extensions.Caching.StackExchangeRedis 10.0.15`** + **`StackExchange.Redis 3.4.35`** + **`Microsoft.AspNetCore.DataProtection.StackExchangeRedis 10.0.15`** | Prevents socket exhaustion, cascading failures, and multi-node cache/rate-limit drift (`NFR-02`, `R-06`). |
| **Background Processing** | Implied by §14 Biometric sync & §18.1 15-min alert SLA | **[Production-Grade Upgrade]:** Native `.NET 10` **`IHostedService` / `BackgroundService`** inside `CMS.Api` (single-node R1) + optional **`Hangfire.Core` / `Hangfire.SqlServer` / `Hangfire.AspNetCore 1.8.25`** (multi-node scale-out) | Executes `Notifications` outbox, `<75%` attendance alerts, fee reminders, payment reconciliation, and biometric sync. |
| **Integrations & Secrets** | SMTP/SMS/Payment/Storage/AV/Key Vault | **`MailKit 5.0.0`** (`MimeKit 5.0.0`), **`Azure.Storage.Blobs 12.30.2`**, **`nClam 9.0.0`** (or Defender `MpCmdRun.exe`), **`Azure.Security.KeyVault.Secrets 4.12.0`**, **`Azure.Identity 1.21.0`**, **`Azure.Extensions.AspNetCore.Configuration.Secrets 1.5.2`** | Pinned external adapter and secrets management packages (`INTEGRATIONS.md`, `AUTH_SECURITY.md`). |
| **Hosting** | `IIS 10` on `Windows Server 2022` (or Azure App Service + Azure SQL) | **`IIS 10.0`** on **`Windows Server 2025 LTSC`** (or `Windows Server 2022`) / **`Azure App Service`** + **`Azure SQL Database`**; separate app pools for `CMS.Web` & `CMS.Api` | Active LTSC OS support; MVC 5 requires Windows/IIS app pool isolation. |
| **Testing & Security QA** | `xUnit / MSTest`, `Moq`, `Playwright / Selenium`, `Postman / Newman`, `JMeter`, `OWASP ZAP` | **`xunit.v3 4.0.3`** (or **`MSTest.TestFramework 4.5.3`**), **`Moq 4.21.0`**, **`AwesomeAssertions 9.6.0`** (Apache 2.0 drop-in alternative to commercial FluentAssertions >= 8.0), **`Respawn 7.0.0`**, **`Microsoft.Playwright 1.65.1`** (**`Selenium.WebDriver 4.54.0`** fallback), **`Postman 12.x`** + **`postman-cli 1.94.0`** (**`newman 6.2.3`**), **`Apache JMeter 5.6.3`**, **`OWASP ZAP 2.17.1`** | Pinned CI/QA verification suite (`TESTING.md`). |

---

## 2. Folder / Solution Structure

All 21 planning markdown deliverables live strictly inside `<repo-root>/docs/`. Application source code and tests live under `<repo-root>/src/` and `<repo-root>/tests/` once Phase 1 scaffolding (`T0.1` in `PLAN.md`) begins.

```text
CMS/                                  # Repository root (d:\Anubhaw\Projects\CMS\)
├── CMS.sln
├── .env.example                      # Variable names only (zero secrets)
├── .mcp.json                         # Dev-only AI MCP config (non-runtime; see docs/MCP.md)
├── docs/                             # All 21 planning & design markdown deliverables
│   ├── README.md  PRD.md  FEATURES.md  PLAN.md  GOVERNANCE_RISK_CHANGE.md
│   ├── ARCHITECTURE.md  SYSTEM_DESIGN.md  DATABASE.md  API.md  AUTH_SECURITY.md
│   ├── DESIGN.md  INTEGRATIONS.md  AGENTS.md  SETUP.md  DEBUGGING.md  MCP.md
│   ├── TESTING.md  OPERATIONS_RUNBOOK.md  DATA_MIGRATION.md
│   └── TRACEABILITY_MATRIX.md  REVIEW_AND_CHANGE_SUMMARY.md
├── src/
│   ├── CMS.Web/                      # ASP.NET Core MVC (.NET 10 LTS)
│   │   ├── Areas/                    # 10 MVC Areas covering all 15 R1 scopes (see §2.1 Area Map)
│   │   │   ├── Admin/  Admission/  Academic/  Exam/  Fees/
│   │   │   ├── Library/  Hostel/  Transport/  Communication/  Portal/
│   │   │   └── <Area>/{Controllers,Views,ViewModels}
│   │   ├── Controllers/              # AccountController, HomeController, ErrorController
│   │   ├── Services/ApiClient/       # Pooled HttpClient + Http.Resilience + refresh lock
│   │   ├── Views/Shared/             # _Layout, _Sidebar, _Breadcrumb, _Toasts, _ValidationScripts
│   │   ├── wwwroot/css/              # theme.css, app.css (Tailwind CSS v4), print.css
│   │   ├── wwwroot/js/               # site.js, aspnet-validation, chart.js, sweetalert2
│   │   └── appsettings*.json         # CMS:Api:BaseUrl, AuthCookie settings; zero DB connection strings
│   ├── CMS.Api/                      # ASP.NET Core 10.0.15 LTS Web API
│   │   ├── Controllers/V1/           # Versioned /api/v1 resource controllers
│   │   ├── Middleware/               # ExceptionMiddleware (RFC 7807), CorrelationId, RequestLogging
│   │   ├── Auth/                     # JWT setup, SecurityStamp validator, policy/permission handlers
│   │   ├── Workers/                  # [Upgrade] BackgroundService (Outbox, Alerts, Reminders, Biometric, PG Recon)
│   │   ├── Extensions/               # DI, OpenAPI/Swagger (non-PROD), RateLimiter, HealthChecks, Redis
│   │   └── Program.cs  appsettings*.json
│   ├── CMS.Business/                 # Class library (.NET 10 LTS) — Services, FluentValidation, QuestPDF/ClosedXML
│   │   ├── Abstractions/             # IPaymentGateway, ISmsSender, IEmailSender, IFileStorage, IAntivirusScanner, etc.
│   │   ├── Integrations/             # Razorpay/PayU, DLT SMS, MailKit, LocalDisk/AzureBlob, ClamAV/Defender, Tally, Biometric
│   │   └── Modules/{Auth,Master,Admissions,Students,Staff,Timetable,Attendance,Exams,Fees,Library,HostelTransport,Communication,Reports}/
│   ├── CMS.DataAccess/               # Class library (.NET 10 LTS) — ADO.NET Repositories, SqlHelper, TVP builders
│   │   ├── Core/                     # SqlHelper.cs, StoredProcedures.cs, TvpBuilder.cs
│   │   └── Repositories/             # <Module>Repository.cs (CommandType.StoredProcedure only)
│   ├── CMS.Models/                   # Class library (.NET 10 LTS) — Shared DTOs, ViewModels, ApiResponse<T>
│   └── CMS.Database/                 # Optional SSDT SQL Server Database Project (active scripts in DB/)
│       ├── UserDefinedTypes/         # AttendanceDetailType, MarkEntryType, IdListType, BigIntIdListType
│       ├── Sequences/                # Seq_ApplicationNo, Seq_ReceiptNo, Seq_EnrolmentNo, Seq_HallTicketNo
│       ├── Tables/  Views/  Functions/  StoredProcedures/  Storage/ (Partition schemes)  Seed/
└── tests/                            # Logical PDF §9.3 `CMS.Tests` decomposed into physical test projects
    ├── CMS.Tests.Unit/               # .NET 10 (CMS.Business / CMS.Api / CMS.Web unit tests; xunit.v3 + Moq)
    ├── CMS.Tests.Integration/        # .NET 10 (WebApplicationFactory + SQL Server + Respawn 7.0.0)
    ├── CMS.Tests.E2E/                # .NET 10 (Microsoft.Playwright 1.65.1 UI & axe-core accessibility tests)
    └── load/                         # Apache JMeter 5.6.3 test plans (1,500 concurrent users)
```

> **Solution Layout Note (`DB/` & `src/`):** SQL DDL, stored procedures, and seed scripts live in `<repo-root>/DB/` (`CMS_tables.sql`, `CMS_Procedures_*.sql`, `CMS_sample_data.sql`) and are optionally packaged into `src/CMS.Database/` for SSDT DACPAC CI/CD. Application projects live in `<repo-root>/src/` (`CMS.Web`, `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Models`) with root `<repo-root>/CMS.slnx`.

**Strict Project Dependency Rule (`[Baseline: CMS-PRD-BRD-001 v1.0 §9.1, §9.3]`):**
- `CMS.Web` depends ONLY on `CMS.Models`. **`CMS.Web` NEVER references `CMS.DataAccess` or `CMS.Business`, and NEVER holds a SQL Server connection string.**
- `CMS.Api` → `CMS.Business` → `CMS.DataAccess` → `CMS.Models`.

**Solution Test Decomposition Note (`[Baseline: §9.3]` vs. `[Production-Grade Upgrade]`):**
- `[Baseline: CMS-PRD-BRD-001 v1.0 §9.3]` specifies 7 logical Visual Studio projects (`CMS.Web`, `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Models`, `CMS.Database`, `CMS.Tests`).
- `[Production-Grade Upgrade]` physically decomposes `CMS.Tests` under `<repo-root>/tests/` into `CMS.Tests.Unit` (`.NET 10`), `CMS.Tests.Web` (`.NET Framework 4.8.1`), `CMS.Tests.Integration` (`.NET 10`), and `CMS.Tests.E2E` (`.NET 10`), plus `tests/load/` for JMeter plans, so `dotnet test` and `vstest.console.exe` execute cleanly without target-framework conflicts.

### 2.1 Complete Mapping of All Release 1.0 Modules to `CMS.Web` MVC Areas

All 15 Release 1.0 module scopes (`79 FRs`: `55 Must`, `21 Should`, `3 Could` across `CMS-PRD-BRD-001 v1.0 §4.1` and `§§7.1–7.14`) map deterministically to root controllers and 10 MVC Areas in `CMS.Web` (and matching module folders in `CMS.Business`):

| # | MVC Area (`CMS.Web/Areas/<AreaName>`) | PRD Modules & FR Scope Mapped | Primary Controllers in Area | Primary Roles |
|---|---|---|---|---|
| *(Root)* | *(Root Controllers)* | `FR-AUTH-01..08` (Login, 2FA OTP, Reset Password, Session), Home Landing, Errors (`403`/`404`/`500`) | `AccountController`, `HomeController`, `ErrorController` | Public, All Authenticated |
| 1 | `Admin` | `FR-AUTH-03/06/08` (User/Role Mgmt), `FR-MST-01..05` (Master Data & Bulk Import), `FR-RPT-01..04` (Executive/MIS Dashboards, Reports Hub, Regulatory Exports, Audit Log Viewer), Biometric Sync Logs | `UsersController`, `RolesController`, `MasterDataController`, `InstitutionController`, `ReportsController`, `AuditLogsController`, `SystemHealthController` | `SA`, `MG`, `RG`, `EXC`, `ACC`, `HOD` (scoped reports) |
| 2 | `Admission` | `FR-ADM-01..08` (Public Application Site [Tailwind CSS 4.3.5 optional per `D-01`], Scrutiny, Merit List, Confirmation, Tracking, Analytics, Quotas) | `PublicApplyController`, `ApplicationsController`, `MeritListController`, `QuotasController`, `AdmissionAnalyticsController` | `PUB`, `RG`, `MG` |
| 3 | `Academic` | **4 Sub-modules:** `FR-STU-01..06` (SIS, 360 View, Promotions, Certificates), `FR-FAC-01..06` (Faculty Profiles, Subject Allocation, Leaves, Workload, Payroll Export, Feedback), `FR-TT-01..04` (Periods/Rooms, Timetable Builder, Substitutions), `FR-ATT-01..06` (Period Attendance, Edit Requests, Condonation, Alerts, Biometric Staff Attendance) | `StudentsController`, `PromotionsController`, `CertificatesController`, `ProfileRequestsController`, `StaffController`, `LeavesController`, `SubjectAllocationsController`, `TimetableController`, `AttendanceController`, `AttendanceCondonationController`, `BiometricAttendanceController` | `RG`, `HOD`, `FAC`, `MG` |
| 4 | `Exam` | `FR-EXM-01..08` (Exam Types, Schedules, Hall Tickets, Marks Entry/Import/Lock, Moderation/Re-evaluation, Result Processing/Publishing, Analytics) | `ExamSetupController`, `SchedulesController`, `HallTicketsController`, `MarksController`, `RevaluationsController`, `ResultsController`, `ExamAnalyticsController` | `EXC`, `HOD`, `FAC`, `MG` |
| 5 | `Fees` | `FR-FEE-01..08` (Structures, Demands, Concessions, Counter Collection, Online Payment Initiation/Callback, Late Fees/Reminders, Refunds, Tally Export) | `FeeStructuresController`, `DemandsController`, `ConcessionsController`, `CounterCollectionController`, `OnlinePaymentController`, `RefundsController`, `TallyExportController` | `ACC`, `MG`, `STU`, `PAR` |
| 6 | `Library` | `FR-LIB-01..04` (Catalogue, Copies, Members, Issue/Return/Renew, Fines, OPAC, Reservations) | `BooksController`, `CirculationController`, `MembersController`, `FinesController`, `OpacController` | `LIB`, `STU`, `FAC` |
| 7 | `Hostel` | `FR-HST-01..02` (Hostels, Blocks/Rooms, Bed Allocation/Vacate, Hostel & Mess Fee Linkage) | `HostelsController`, `RoomsController`, `HostelAllocationsController` | `WRD`, `SA` |
| 8 | `Transport` | `FR-TRN-01..02` (Routes, Stops, Vehicles/Drivers, Student Transport Allocations, Fee Linkage) | `RoutesController`, `VehiclesController`, `TransportAllocationsController` | `WRD`, `SA` |
| 9 | `Communication` | `FR-COM-01..04` (Notices & Targeting, Email/SMS Templates, Notification Bell/Queue Monitor, Events Calendar, Grievances [`C`]) | `NoticesController`, `TemplatesController`, `NotificationsController`, `EventsController`, `GrievancesController` | `SA`, `MG`, `RG`, `HOD`, `EXC`, `LIB`, `WRD`, `STU`, `PAR` |
| 10 | `Portal` | `FR-POR-01..04` (Student & Parent Self-Service Dashboard, Ward Switcher, Downloads Hub, Profile Update Requests) | `DashboardController`, `DownloadsController`, `WardController`, `MyProfileController`, `MyAttendanceController`, `MyResultsController`, `MyFeesController` | `STU`, `PAR` |

---

## 3. Data Flow, Resilience & Background Processing

```text
Browser (360-1920 px)
  │  HTTPS (TLS 1.2+ / 1.3), HttpOnly + Secure + SameSite=Lax Auth Cookie, [ValidateAntiForgeryToken]
  ▼
CMS.Web (ASP.NET Core MVC on .NET 10 LTS)
  │  Server-to-Server ApiClient (IHttpClientFactory + Http.Resilience + Per-Session Refresh Lock)
  │  HTTPS/JSON + JWT Bearer + X-Correlation-Id
  ▼
CMS.Api (.NET 10.0.15 LTS)
  ├── Controllers/V1 ──► [Authorize(Policy)] + SecurityStamp Check ──► CMS.Business (FluentValidation 12.2.0)
  ├── Workers/ [Upgrade] (IHostedService / Hangfire 1.8.25)                 │
  │                                                                         ▼
  └── Integrations (via Abstractions/)                            CMS.DataAccess (SqlHelper)
        ├── Payment Gateway (+ signed inbound webhook)                      │ TDS 8.0 / EXEC usp_*
        ├── Email (MailKit 5.0.0) & SMS (DLT HTTP API)                      ▼
        ├── File Storage (D:\cms-files or Azure Blob 12.30.2)     SQL Server 2025 CU11 / 2022 CU28
        └── Antivirus (nClam 9.0.0 / Defender) & Biometric        (Stored Procedures + TVPs + TDE)
```

### 3.1 Server-to-Server MVC → API Call Model & CORS Policy
- Browsers communicate **exclusively** with `CMS.Web` (`https://cms.<college-domain>`). Browsers **never** call `CMS.Api` directly.
- `CMS.Web` calls `CMS.Api` (`https://api.<college-domain>`) **server-to-server** via `ApiClient` (`HttpClient`). Server-to-server calls do not send browser `Origin` headers and do not trigger CORS preflight.
- **CORS Policy:** In `Production`, CORS on `CMS.Api` MUST remain **disabled** (deny all cross-origin browser requests). In `Development`/`Staging`, `CMS_Cors__AllowedOrigins` may optionally permit local Swagger/Scalar test tooling only.

### 3.2 `HttpClient` Pooling & Polly Resilience (`[Production-Grade Upgrade]`)
- **`CMS.Web` → `CMS.Api` (`ApiClient` on `.NET 10 LTS`):**
  - Use typed `IHttpClientFactory` + `AddStandardResilienceHandler()` (`Microsoft.Extensions.Http.Resilience`) with per-request timeout (`15 s` standard, `60 s` report export), circuit breaker, and retries **strictly on idempotent `GET`/`HEAD` requests or `POST` requests carrying an `Idempotency-Key`**. Never blind-retry non-idempotent `POST` requests.
  - Guard `401` silent token refresh with a per-session/token-family lock (`ConcurrentDictionary<string, SemaphoreSlim>` on single-node IIS, or Redis distributed lock on multi-IIS-node) so concurrent requests do not trigger refresh-token replay revocation (`AUTH_SECURITY.md` §2).
- **`CMS.Api` → External Providers (Payment Gateway, SMS, ClamAV):**
  - Use `.NET 10` `IHttpClientFactory` paired with **`Microsoft.Extensions.Http.Resilience 11.0.1`** (`10.4.0` on strict `10.x` train; do **not** use deprecated `Microsoft.Extensions.Http.Polly`) via `AddStandardResilienceHandler()` enforcing total/attempt timeouts, jittered retries honoring `Retry-After` on `429`/`503`, and circuit breakers.

### 3.3 Background Worker Architecture (`[Production-Grade Upgrade]` Supporting Baseline SLAs)
- **Jobs Required by Baseline SLAs:**
  1. `NotificationOutboxWorker`: Polls `CMS.Notifications` (`Status = 'Queued' AND (NextRetryOn IS NULL OR NextRetryOn <= SYSUTCDATETIME())`) every `10–15 s` using `UPDLOCK, READPAST` (prevents multi-instance double-send); dispatches Email (`MailKit 5.0.0`) and SMS (`HttpClient`), enforces `DedupeKey`, applies exponential backoff up to `MaxAttempts = 5`, and meets the `< 15 min` SLA for `<75%` attendance alerts (`CMS-PRD-BRD-001 §18.1`).
  2. `PaymentReconciliationWorker`: Runs every `10 min` + nightly; queries gateway status for `Payments` stuck in `Pending` > `10 min` and reconciles idempotently.
  3. `FeeReminderAndLateFeeWorker`: Daily scheduled job evaluating `LateFeeRules` and enqueueing `FeeReminders` + `Notifications` (deduped via `UX_FeeReminders_Dedupe`).
  4. `BiometricSyncWorker` (`FR-ATT-06`, Could-R1): Scheduled CSV/DB poll via `IBiometricImporter` writing `BiometricSyncLogs` and `EmployeeAttendance`.
  5. `IdempotencyCleanupWorker`: Daily purge of expired `IdempotencyKeys` (`ExpiresOn < SYSUTCDATETIME()`).
- **Hosting Model:** Hosted as `.NET 10` `IHostedService` / `BackgroundService` inside `CMS.Api` for single-node R1 deployments (using SQL `sp_getapplock` / `UPDLOCK, READPAST` for concurrency safety), with a clean scale-out path to **`Hangfire.* 1.8.25`** (`Hangfire.Core`, `Hangfire.SqlServer`, `Hangfire.AspNetCore`) or a dedicated `.NET 10` Worker Service across multi-node deployments.
- **External Integrations Boundary:** Third-party providers are accessed strictly from `CMS.Api` / `CMS.Business` behind interfaces in `CMS.Business/Abstractions/` (`INTEGRATIONS.md`).

---

## 4. State Management, Error Handling & Transactions

- **State (`[Baseline]`):** Server-rendered Razor views; per-user auth tokens in `HttpOnly`, `Secure`, `SameSite=Lax` cookies (`CMS.Web`); page-level state in ViewModels; minimal DOM/jQuery state; zero SPA client state store.
- **Auth Flow (`[Baseline]` + `[Upgrade]`):** `CMS.Api` issues `15–30 min` (default `20 min`) JWT + `7-day` opaque rotating refresh token; `CMS.Web` keeps tokens in `HttpOnly`, `Secure`, **`SameSite=Lax`** cookies (mandatory so payment gateway cross-site return redirects preserve the user session) and performs concurrency-locked silent refresh on `401`.
- **API Error Handling:** Global exception middleware emits RFC 7807 `ProblemDetails` aligned with the standard envelope `{ success, message, data, errors[], traceId }`. Validation/domain failures return `400`/`409`/`422`/`423`; unhandled exceptions return `500` with `traceId` only (zero stack traces).
- **DB Errors & Concurrency:** Stored procedures use `SET NOCOUNT ON`, `TRY...CATCH` + `THROW`, and explicit transactions for multi-table writes. High-contention tables use `ROWVERSION` optimistic concurrency (SQL error `50009` → HTTP `409 Conflict`).
- **MVC Errors:** `ApiClient` translates non-success envelopes into `ModelState` errors or typed exceptions; friendly `403`/`404`/`500` pages render `traceId`; AJAX actions use Bootstrap 5 toasts (`DESIGN.md`).
- **Idempotency:** Payment and webhook endpoints require `Idempotency-Key` backed by `CMS.IdempotencyKeys` (`API.md` & `DATABASE.md`).

---

## 5. Coding & Naming Conventions

- **C# (`.NET 10 LTS`):** `PascalCase` types/methods, `_camelCase` private fields, `I` prefix on interfaces, async methods suffixed `Async` accepting `CancellationToken`, nullable reference types enabled across all `.NET 10` projects, XML doc comments on public API/service contracts (`NFR-09`).
- **Stored Procedures (`[Baseline: §9.5]`):** `usp_<Module>_<Entity>_<Action>` (e.g., `usp_STU_Student_Search`); module codes: `AUTH`, `MST`, `ADM`, `STU`, `FAC`, `TT`, `ATT`, `EXM`, `FEE`, `LIB`, `HST`, `TRN`, `COM`, `RPT`, `AUD`.
- **Tables & Columns:** `CMS` schema (`CMS.<TableName>`, `PascalCase` plural tables like `CMS.Students`, `CMS.StudentFeeDemands`). Standard audit/lifecycle columns on every table: `createdBy`, `createdAt`, `updatedBy`, `updatedAt`, `active`, `isDeleted`, `logs`, `correlationId`, plus `rowVersion` on mutable tables; append-only audit/event tables (`CMS.AuditLog`, `CMS.LoginAudit`, `CMS.ApplicationStatusHistory`, `CMS.PaymentWebhookEvents`, `CMS.BiometricSyncLogs`, `CMS.FeeReminders`) remain strictly insert-only in SPs (`DATABASE.md` §1).
- **API:** `/api/v1/<resource>`, plural kebab-case resources, `camelCase` JSON (`API.md`).
- **Views:** One MVC Area per module group; ViewModels suffixed `VM`; partial views prefixed `_`.
- **Git:** Trunk-based workflow with short-lived feature branches and Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`).

---

## 6. Environment Variables & Configuration

Secrets reside in Azure Key Vault (`Azure.Security.KeyVault.Secrets 4.12.0` + `Azure.Identity 1.21.0`) or DPAPI/IIS encrypted configuration — never in source control. `.env.example` documents variable names only.

| Variable / Config Key | Used By | Purpose & Canonical Rule |
|---|---|---|
| `ASPNETCORE_ENVIRONMENT` | `CMS.Api` | `Development` / `Staging` / `Production` (Swagger/Scalar strictly OFF in `Production`) |
| `CMS_ConnectionStrings__Default` | `CMS.Api` | SQL Server connection (`cms_app` `EXECUTE`-only login; `TrustServerCertificate=False` in UAT/PROD) |
| `CMS_Jwt__Issuer`, `CMS_Jwt__Audience` | `CMS.Api` | JWT issuer and audience validation |
| `CMS_Jwt__SigningKey`, `CMS_Jwt__SecondarySigningKey` | `CMS.Api` | Primary + fallback signing keys (`kid` zero-downtime rotation) |
| `CMS_Jwt__AccessTokenMinutes`, `CMS_Jwt__RefreshTokenDays` | `CMS.Api` | Defaults: `20` min access, `7` days refresh |
| `CMS_Api__BaseUrl` | `CMS.Web` | Base URL of `CMS.Api` (mapped to `Web.config` `<appSettings>` key `CMS:Api:BaseUrl`) |
| `CMS_AuthCookie__SameSite`, `CMS_AuthCookie__IdleMinutes` | `CMS.Web` | `Lax` (required for payment gateway return redirect), `30` min idle timeout |
| `CMS_Cors__AllowedOrigins` | `CMS.Api` | Empty/disabled in `Production`; non-prod Swagger/dev origin only |
| `CMS_Smtp__Host`, `__Port`, `__User`, `__Password`, `__From`, `__EnableSsl`, `__Provider`, `__ApiKey` | `CMS.Api` | Standardized email SMTP / API provider keys (unifies SMTP `MailKit 5.0.0` and optional API email adapters like SendGrid/O365) |
| `CMS_Sms__Provider`, `__ApiUrl`, `__ApiKey`, `__SenderId`, `__DltEntityId` | `CMS.Api` | DLT-compliant SMS gateway |
| `CMS_Payment__Provider`, `__KeyId`, `__KeySecret`, `__WebhookSecret`, `__ReturnUrl`, `__BaseUrl` | `CMS.Api` | Payment gateway (`Razorpay`/`PayU`/`CCAvenue`) + HMAC webhook secret |
| `CMS_Storage__Provider` | `CMS.Api` | `LocalDisk` (IIS on-prem) or `AzureBlob` (Azure PaaS) |
| `CMS_Storage__RootPath` | `CMS.Api` | **Mandatory outside IIS web root**, e.g., `D:\cms-files` (when `Provider=LocalDisk`; never inside `CMS.Web` or `wwwroot`) |
| `CMS_Storage__ConnectionString`, `CMS_Storage__Container` | `CMS.Api` | Private Azure Blob container (`Azure.Storage.Blobs 12.30.2`, when `Provider=AzureBlob`) |
| `CMS_Antivirus__Provider`, `__Host`, `__Port`, `__ExecutablePath` | `CMS.Api` | `ClamAV` (`nClam 9.0.0` + `clamd` host/port) or `WindowsDefender` (`MpCmdRun.exe`) |
| `CMS_Redis__ConnectionString` | `CMS.Api`, `CMS.Web` | `[Upgrade]` Optional for single-node DEV; required for multi-node PROD cache & distributed rate limiting |
| `CMS_Serilog__SqlSink__ConnectionString` | `CMS.Api` | Dedicated log-writer connection (`Serilog.Sinks.MSSqlServer 8.1.0`) |

---

## 7. Scalability, Performance & High Availability

- **Capacity & Latency Targets (`[Baseline: NFR-01, NFR-02]`):** `10,000` students, `1,000` staff, `1,500` concurrent users; 95% of MVC page loads `< 2 s`, API responses `< 500 ms`, reports `< 10 s`.
- **Stateless API & Scale-Out (`[Production-Grade Upgrade]`):**
  - Single-node R1 baseline uses `IMemoryCache` and ASP.NET Core in-memory `RateLimiter`.
  - When horizontally scaling `CMS.Api` behind an IIS ARR / Azure Load Balancer, enable **Redis (`Microsoft.Extensions.Caching.StackExchangeRedis 10.0.15` + `StackExchange.Redis 3.4.35` + `Microsoft.AspNetCore.DataProtection.StackExchangeRedis 10.0.15`)** as `IDistributedCache` + backplane for: (a) RBAC `RolePermissions` cache & `SecurityStamp` revocation invalidation across all API nodes, (b) Master data cache invalidation pub/sub, (c) **Distributed Rate Limiting** (preventing brute-force bypass of `/auth/login` `5/min` limit across replicas), and (d) shared Data Protection keys.
  - Multi-node `CMS.Web` IIS scale-out requires a shared `<machineKey>` across IIS servers so encrypted auth cookies and anti-forgery tokens validate on every node.
- **Database Performance:** Paging, sorting, and filtering execute inside SPs (`OFFSET/FETCH`); bulk attendance/marks use TVPs; `READ COMMITTED SNAPSHOT` (`RCSI`) prevents dashboard/report reads from blocking active fee/attendance writes (`DATABASE.md`).
- **Peak Events (Result Day, Fee Deadlines):** Load test to `1,500` concurrent users with `Apache JMeter 5.6.3`; offload heavy notification bursts to `NotificationOutboxWorker`.
- **Reliability & DR (`[Baseline: NFR-08, NFR-11]`):** Health-check endpoints (`/health/live`, `/health/ready`), structured logging with `X-Correlation-Id`, daily full + hourly transaction log backups (`RPO <= 1 h`, `RTO <= 4 h`, quarterly restore drills per `OPERATIONS_RUNBOOK.md`).
- **Long-Term UI Migration Mitigation (`[Baseline: Risk R-09]`):** `CMS.Web` on `.NET Framework 4.8.1` / MVC 5 is isolated strictly as a thin API consumer; the API-first boundary allows future migration of the UI tier to ASP.NET Core MVC without modifying `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, or `CMS.Database`.

---

## 8. Multi-Tenant SaaS & Dual-Frontend Split (`[Multi-Tenant Upgrade — Phase MT-2+]`)

- **Shared Backend (`CMS.Api` + `CMS.Business` + `CMS.DataAccess` + `CMS.Models`):** Single REST API (`https://api.yourcms.com/api/v1`) serving two independent MVC frontends with strict isolation:
  1. **College & Users UI (`CMS.Web` — `yourcms.com` & `{slug}.yourcms.com`):** Public SaaS landing page, plan catalog, purchase/onboarding request form, per-college branding, College Admin dashboard, and the 10 role-based portals.
  2. **Platform SuperAdmin UI (Separate External Project/Repo — `admin.yourcms.com`):** Dedicated SuperAdmin portal consuming `/api/v1/platform/*` to approve payments, provision college tenants & Admin credentials, manage plans, and inspect cross-college activity.
- **API Route & Auth Scope Separation:**
  - `/api/v1/public/*` (`[AllowAnonymous]`): SaaS plans, onboarding submission, and tenant-slug-resolved public login/admissions/webhooks.
  - `/api/v1/*` (`[Authorize(Policy = "TenantUser")]`): Requires `scope = "tenant"` + `tid` (`TenantId`) JWT claim; blocked automatically if `Tenants.Status != 'Active'` or subscription is expired.
  - `/api/v1/platform/*` (`[Authorize(Policy = "PlatformAdmin")]`): Authenticates against `CMS.PlatformUsers` (`PSA` role, `scope = "platform"`, distinct JWT audience/signing validation); sets `SESSION_CONTEXT(N'IsPlatformContext', 1)`.
- **Tenant Resolution & Storage Isolation:**
  - `TenantResolutionMiddleware` binds `ITenantContext` from verified JWT `tid` for authenticated requests, or from host subdomain / `X-Tenant-Slug` header on public endpoints.
  - `SqlHelper` injects `SESSION_CONTEXT(N'TenantId')` per connection for SQL Server Row-Level Security (`CMS.TenantIsolationPolicy`).
  - Uploaded files (`IFileStorage`), `InstitutionProfile` theme caches, and `NotificationOutboxWorker` templates are partitioned by `TenantId`.
- **Dual-Origin CORS Policy:** In `Production`, `CMS.Api` allows only explicit configured frontend origins (`CMS.Web` root/wildcard college subdomains + the separate `SuperAdmin` UI origin) when browser-to-API calls are used, keeping server-to-server `ApiClient` as the default transport.
