# CMS — Solution Architecture

**Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (`01-Dec-2026`, §§8–9, §15, §18–19) + `PRD.md v1.2`  
**Companion Specifications:** `PRD.md`, `SYSTEM_DESIGN.md`, `DATABASE.md`, `API.md`, `AUTH_SECURITY.md`, `DESIGN.md`, `INTEGRATIONS.md`, `SETUP.md`, `DEBUGGING.md`, `TESTING.md`, `OPERATIONS_RUNBOOK.md`

> **Labeling Convention (`R1` / `R2` / `v1.2`):**
> - **`[Baseline: CMS-PRD-BRD-001 v1.0]`** denotes requirements, architectural boundaries, NFRs, and baseline functional rules mandated by `CMS-PRD-BRD-001` v1.0.
> - **`[Production-Grade Upgrade]`** / **`[Tech Stack Upgrade]`** denotes the modernized **`.NET 10 LTS`** end-to-end architecture (`PRD.md v1.2`), operational hardening, HTTP resilience, background worker orchestration, and scale-out controls.

---

## 1. Tech Stack (`[Baseline: CMS-PRD-BRD-001 v1.0 §9.2]` vs. `[Tech Stack Upgrade v1.2]`)

All technology versions below are unified on **`.NET 10 LTS`** (supported through `14-Nov-2028`), eliminating the legacy `.NET Framework 4.8.1` / `MVC 5` / `.NET Standard 2.0` split.

| Layer | `[Baseline: CMS-PRD-BRD-001 v1.0]` | `[Updated Stack v1.2 (.NET 10 LTS)]` | Purpose & Architectural Rationale |
|---|---|---|---|
| **Front End (Web UI)** | `ASP.NET MVC 5` (`.NET Framework 4.8`), Razor | **ASP.NET Core MVC / Razor Pages (`.NET 10.0.15 LTS`)** | Cross-platform presentation-only tier (zero DB connection), native DI, Tag Helpers, Data Protection, and SignalR client. |
| **UI Framework (`D-01`)** | `Bootstrap 5.3` primary; `Tailwind CSS 3` optional | **`Tailwind CSS v4`** (primary across all portals & public admissions) *(or **`Bootstrap 5.3.9`** if preferred — **never mixed on same page**)* | Modern utility-first responsive UI (`DESIGN.md`). |
| **Client Scripts** | `jQuery`, `jQuery Validation`, `DataTables`, `Chart.js`, `SweetAlert2` | **`aspnet-client-validation`** (vanilla JS, zero jQuery) + **`Chart.js 4.6.2`** + **`SweetAlert2 11.26.26`** + **`@microsoft/signalr`** + server-paged grids | Eliminates legacy jQuery dependency while preserving unobtrusive validation and adding real-time SignalR updates. |
| **API / Business / DataAccess Runtime** | `ASP.NET Core 8 Web API (LTS)`, versioned `/api/v1` | **`.NET 10.0.15 LTS`** (SDK **`10.0.404`**, supported to `14-Nov-2028`) across all projects | Unified LTS runtime with active security patching through Nov 2028. |
| **Shared Contracts (`CMS.Models`)** | `CMS.Models` (`.NET Standard 2.0`) | **`.NET 10 LTS` (`net10.0`)** | Full C# 14 features (`required`, records, primary constructors); no `.NET Standard 2.0` bridge needed. |
| **API Docs / OpenAPI** | `Swagger / OpenAPI (Swashbuckle)`, non-prod only | **`Microsoft.AspNetCore.OpenApi 10.0.15`** + **`Scalar.AspNetCore 2.16.20`** (or **`Swashbuckle.AspNetCore 11.0.1`**), non-prod only | Native `.NET 10` OpenAPI + Scalar UI; strictly disabled in `Production`. |
| **Auth & Security** | `JWT Bearer + Refresh tokens`, `Policy-based auth`, `HtmlSanitizer`, `PBKDF2/BCrypt` | **`Microsoft.AspNetCore.Authentication.JwtBearer 10.0.15`** + **`Microsoft.IdentityModel.Tokens 8.23.0`** + **`HtmlSanitizer 11.0.74`** + native **`PBKDF2-HMAC-SHA256`** (>= 600,000 iterations; or **`BCrypt.Net-Next 4.2.0`** cost >= 12) | Standardized password hashing and token validation (`AUTH_SECURITY.md`). |
| **Data Access (`CMS.DataAccess`)** | `ADO.NET (Microsoft.Data.SqlClient)`, stored procedures only | **`EF Core 10`** + **`Dapper`** (**`Microsoft.Data.SqlClient 8.0.0`**) | `EF Core 10` for domain CRUD/migrations + `Dapper` for high-throughput stored procedures, TVPs, and complex MIS reports (`NFR-04` parameterized only). |
| **Database** | `Microsoft SQL Server 2019 / 2022` (Standard) | **`SQL Server 2025 (17.x) CU11`** (`SQL Server 2022 CU28` compatible) + **SSDT (`DacFx 170.6.60`) / DbUp** | Supports TDE, Always On, RCSI, native JSON, table partitioning, `SEQUENCE`, and TVPs. |
| **Validation** | `FluentValidation` (business layer) | **`FluentValidation 12.2.0`** + **`FluentValidation.DependencyInjectionExtensions 12.2.0`** | Authoritative server-side rule validation in `CMS.Business`. |
| **Reporting & Exports** | `RDLC / QuestPDF / ClosedXML (EPPlus)` | **`QuestPDF 2026.9.2`** (A4 PDFs: receipts, hall tickets, grade cards, certificates) + **`ClosedXML 0.105.1`** (MIT `.xlsx` imports/exports) | Pure `.NET 10` cross-platform PDF/Excel generation; removes legacy WebForms RDLC / `wkhtmltopdf`. |
| **Logging** | `Serilog (file + SQL sink)`; `NLog / ELMAH` for MVC | **`Serilog 4.4.1`** + **`Serilog.AspNetCore 11.0.0`** + **`Serilog.Sinks.File 7.0.0`** + **`Serilog.Sinks.MSSqlServer 8.1.0`** (unified across `CMS.Api` and `CMS.Web`) | Single structured logging pipeline with correlation IDs across Web and API (`DEBUGGING.md`). |
| **HTTP Resilience & Caching** | `HttpClient`, `IMemoryCache` (*Redis if scaled out*) | **`Microsoft.Extensions.Http.Resilience 11.0.1`** (`10.4.0` on strict `10.x` train, used by both `CMS.Web` and `CMS.Api`) + **`HybridCache` / `OutputCache`** + **`Microsoft.Extensions.Caching.StackExchangeRedis 10.0.15`** + **`Microsoft.AspNetCore.DataProtection.StackExchangeRedis 10.0.15`** | Prevents socket exhaustion, cascading failures, and multi-node cache/rate-limit/cookie drift (`NFR-02`, `R-06`). |
| **Background Processing** | Implied by §14 Biometric sync & §18.1 15-min alert SLA | **`.NET 10` `IHostedService` / `BackgroundService`** (single-node R1) + optional **`Hangfire.* 1.8.25`** (or **Quartz.NET**) for multi-node scale-out | Executes `Notifications` outbox, `<75%` attendance alerts, fee reminders, payment reconciliation, and biometric sync. |
| **Integrations & Secrets** | SMTP/SMS/Payment/Storage/AV/Key Vault | **`MailKit 5.0.0`** (`MimeKit 5.0.0`), **`Azure.Storage.Blobs 12.30.2`**, **`nClam 9.0.0`** (or Defender `MpCmdRun.exe`), **`Azure.Security.KeyVault.Secrets 4.12.0`**, **`Azure.Identity 1.21.0`**, **`Azure.Extensions.AspNetCore.Configuration.Secrets 1.5.2`** | Pinned external adapter and secrets management packages (`INTEGRATIONS.md`, `AUTH_SECURITY.md`). |
| **Hosting** | `IIS 10` on `Windows Server 2022` (or Azure App Service + Azure SQL) | **Cross-platform `.NET 10 LTS`**: **Linux/Docker containers**, **Azure App Service (Linux/Windows)**, or **IIS 10.0 on Windows Server 2025/2022** + **Azure SQL / SQL Server 2025/2022** | Eliminates Windows-only MVC 5 lock-in; supports container and PaaS deployments. |
| **Testing & Security QA** | `xUnit / MSTest`, `Moq`, `Playwright / Selenium`, `Postman`, `JMeter`, `OWASP ZAP` | **`xunit.v3 4.0.3`**, **`Moq 4.21.0`**, **`AwesomeAssertions 9.6.0`** (or `Shouldly`), **`Testcontainers.MsSql` + `Respawn 7.0.0`**, **`Microsoft.Playwright 1.65.1`** (+ `axe-core`), **`Postman` + `postman-cli 1.94.0`**, **`Apache JMeter 5.6.3`**, **`OWASP ZAP 2.17.1`** | Unified `dotnet test` across Unit, Web, Integration (real SQL via Testcontainers), and E2E/WCAG (`TESTING.md`). |

---

## 2. Folder / Solution Structure

All 21 planning markdown deliverables live inside `<repo-root>/docs/`. Application source code and tests live under `<repo-root>/src/` and `<repo-root>/tests/` once Phase 1 scaffolding (`T0.1` in `PLAN.md`) begins.

```text
CMS/                                  # Repository root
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
│   ├── CMS.Web/                      # ASP.NET Core MVC / Razor Pages (.NET 10 LTS)
│   │   ├── Areas/                    # 10 MVC Areas covering all 15 R1 scopes (see §2.1 Area Map)
│   │   │   ├── Admin/  Admission/  Academic/  Exam/  Fees/
│   │   │   ├── Library/  Hostel/  Transport/  Communication/  Portal/
│   │   │   └── <Area>/{Controllers,Views,ViewModels}
│   │   ├── Controllers/              # AccountController, HomeController, ErrorController
│   │   ├── Services/ApiClient/       # IHttpClientFactory + Microsoft.Extensions.Http.Resilience + refresh lock
│   │   ├── Views/Shared/             # _Layout, _Sidebar, _Breadcrumb, _Toasts, _ValidationScriptsPartial
│   │   ├── wwwroot/                  # css/{theme.css,app.css,print.css}, js/site.js, lib/
│   │   └── Program.cs  appsettings*.json   # Zero DB connection strings
│   ├── CMS.Api/                      # ASP.NET Core 10.0.15 LTS Web API
│   │   ├── Controllers/V1/           # Versioned /api/v1 resource controllers
│   │   ├── Hubs/                     # SignalR NotificationHub (live bell & async job progress)
│   │   ├── Middleware/               # ExceptionMiddleware (RFC 7807), CorrelationId, RequestLogging
│   │   ├── Auth/                     # JWT setup, SecurityStamp validator, policy/permission handlers
│   │   ├── Workers/                  # BackgroundService (Outbox, Alerts, Reminders, Biometric, PG Recon)
│   │   ├── Extensions/               # DI, OpenAPI/Scalar (non-PROD), RateLimiter, HealthChecks, Redis
│   │   └── Program.cs  appsettings*.json
│   ├── CMS.Business/                 # Class library (.NET 10 LTS) — Services, FluentValidation, QuestPDF/ClosedXML
│   │   ├── Abstractions/             # IPaymentGateway, ISmsSender, IEmailSender, IFileStorage, IAntivirusScanner, etc.
│   │   ├── Integrations/             # Razorpay/PayU, DLT SMS, MailKit, LocalDisk/AzureBlob, ClamAV/Defender, Tally, Biometric
│   │   └── Modules/{Auth,Master,Admissions,Students,Staff,Timetable,Attendance,Exams,Fees,Library,HostelTransport,Communication,Reports}/
│   ├── CMS.DataAccess/               # Class library (.NET 10 LTS) — EF Core 10 DbContext + Dapper/SqlHelper Repositories
│   │   ├── Core/                     # CmsDbContext.cs, SqlHelper.cs, StoredProcedures.cs, TvpBuilder.cs
│   │   └── Repositories/             # <Module>Repository.cs (EF Core 10 + Dapper/SPs)
│   ├── CMS.Models/                   # Class library (.NET 10 LTS) — Shared DTOs, ViewModels, ApiResponse<T>
│   └── CMS.Database/                 # SSDT SQL Server Database Project (DacFx 170.6.60)
│       ├── UserDefinedTypes/         # AttendanceDetailType, MarkEntryType, IdListType, BigIntIdListType
│       ├── Sequences/                # Seq_ApplicationNo, Seq_ReceiptNo, Seq_EnrolmentNo, Seq_HallTicketNo
│       ├── Tables/  Views/  Functions/  StoredProcedures/  Storage/ (Partition schemes)  Seed/
└── tests/                            # All test projects unified on .NET 10 LTS (`dotnet test`)
    ├── CMS.Tests.Unit/               # .NET 10 (CMS.Business / CMS.Api unit tests; xunit.v3 + Moq)
    ├── CMS.Tests.Web/                # .NET 10 (CMS.Web controller/filter tests)
    ├── CMS.Tests.Integration/        # .NET 10 (WebApplicationFactory + Testcontainers.MsSql + Respawn 7.0.0)
    ├── CMS.Tests.E2E/                # .NET 10 (Microsoft.Playwright 1.65.1 UI & axe-core accessibility tests)
    └── load/                         # Apache JMeter 5.6.3 test plans (1,500 concurrent users)
```

**Strict Project Dependency Rule (`[Baseline: CMS-PRD-BRD-001 v1.0 §9.1, §9.3]`):**
- `CMS.Web` depends ONLY on `CMS.Models`. **`CMS.Web` NEVER references `CMS.DataAccess` or `CMS.Business`, and NEVER holds a SQL Server connection string.**
- `CMS.Api` → `CMS.Business` → `CMS.DataAccess` → `CMS.Models`.

**Solution Test Decomposition Note:**
- All test projects (`CMS.Tests.Unit`, `CMS.Tests.Web`, `CMS.Tests.Integration`, `CMS.Tests.E2E`) target **`.NET 10 LTS`**, so `dotnet test` executes the entire suite uniformly in CI/CD without `.NET Framework` / `vstest.console.exe` splits.

### 2.1 Complete Mapping of All Release 1.0 Modules to `CMS.Web` MVC Areas

All 15 Release 1.0 module scopes (`79 FRs`: `55 Must`, `21 Should`, `3 Could` across `CMS-PRD-BRD-001 v1.0 §4.1` and `§§7.1–7.14`) map deterministically to root controllers and 10 MVC Areas in `CMS.Web` (and matching module folders in `CMS.Business`):

| # | MVC Area (`CMS.Web/Areas/<AreaName>`) | PRD Modules & FR Scope Mapped | Primary Controllers in Area | Primary Roles |
|---|---|---|---|---|
| *(Root)* | *(Root Controllers)* | `FR-AUTH-01..08` (Login, 2FA OTP, Reset Password, Session), Home Landing, Errors (`403`/`404`/`500`) | `AccountController`, `HomeController`, `ErrorController` | Public, All Authenticated |
| 1 | `Admin` | `FR-AUTH-03/06/08` (User/Role Mgmt), `FR-MST-01..05` (Master Data & Bulk Import), `FR-RPT-01..04` (Executive/MIS Dashboards, Reports Hub, Regulatory Exports, Audit Log Viewer), Biometric Sync Logs | `UsersController`, `RolesController`, `MasterDataController`, `InstitutionController`, `ReportsController`, `AuditLogsController`, `SystemHealthController` | `SA`, `MG`, `RG`, `EXC`, `ACC`, `HOD` (scoped reports) |
| 2 | `Admission` | `FR-ADM-01..08` (Public Application Site, Scrutiny, Merit List, Confirmation, Tracking, Analytics, Quotas) | `PublicApplyController`, `ApplicationsController`, `MeritListController`, `QuotasController`, `AdmissionAnalyticsController` | `PUB`, `RG`, `MG` |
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
CMS.Web (ASP.NET Core MVC / Razor Pages on .NET 10.0.15 LTS)
  │  Server-to-Server ApiClient (IHttpClientFactory + Http.Resilience + Per-Session Refresh Lock)
  │  HTTPS/JSON + JWT Bearer + X-Correlation-Id
  ▼
CMS.Api (.NET 10.0.15 LTS)
  ├── Controllers/V1 + SignalR ──► [Authorize(Policy)] + SecurityStamp Check ──► CMS.Business (FluentValidation, QuestPDF, ClosedXML)
  ├── Workers/ (IHostedService / Hangfire 1.8.25)                                       │
  │                                                                                     ▼
  └── Integrations (via Abstractions/)                                        CMS.DataAccess (EF Core 10 + Dapper)
        ├── Payment Gateway (+ signed inbound webhook)                                  │ TDS 8.0 / Parameterized & SPs
        ├── Email (MailKit 5.0.0) & SMS (DLT HTTP API)                                  ▼
        ├── File Storage (LocalDisk outside web root or Azure Blob)           SQL Server 2025 CU11 / 2022 CU28
        └── Antivirus (nClam 9.0.0 / Defender) & Biometric                    (Stored Procedures + TVPs + TDE)
```

### 3.1 Server-to-Server MVC → API Call Model & CORS Policy
- Browsers communicate **exclusively** with `CMS.Web` (`https://cms.<college-domain>`). Browsers **never** call `CMS.Api` directly (except SignalR hub proxied/authenticated via `CMS.Web` or dedicated token endpoint).
- `CMS.Web` calls `CMS.Api` (`https://api.<college-domain>`) **server-to-server** via `ApiClient` (`IHttpClientFactory`). Server-to-server calls do not send browser `Origin` headers and do not trigger CORS preflight.
- **CORS Policy:** In `Production`, CORS on `CMS.Api` MUST remain **disabled** (deny all cross-origin browser requests). In `Development`/`Staging`, `CMS_Cors__AllowedOrigins` may optionally permit local OpenAPI/Scalar test tooling only.

### 3.2 `HttpClient` Pooling & Resilience (`[Tech Stack Upgrade]`)
- **`CMS.Web` → `CMS.Api` (`ApiClient` on `.NET 10 LTS`):**
  - Register typed `ApiClient` via `IHttpClientFactory` with `SocketsHttpHandler` (`PooledConnectionLifetime = TimeSpan.FromSeconds(60)`) so connections are pooled without SNAT exhaustion while respecting DNS/load-balancer updates.
  - Attach **`Microsoft.Extensions.Http.Resilience`** (`AddStandardResilienceHandler()`): per-request timeout (`15 s` standard, `60 s` report export), circuit breaker (`5` consecutive 5xx/network failures → `30 s` open), and exponential backoff + jitter retries **strictly on idempotent `GET`/`HEAD` requests or `POST` requests carrying an `Idempotency-Key`**. Never blind-retry non-idempotent `POST` requests.
  - Guard `401` silent token refresh with a per-session/token-family lock (`ConcurrentDictionary<string, SemaphoreSlim>` on single-node, or Redis distributed lock on multi-node) so concurrent requests do not trigger refresh-token replay revocation (`AUTH_SECURITY.md` §2).
- **`CMS.Api` → External Providers (Payment Gateway, SMS, ClamAV):**
  - Use `.NET 10` `IHttpClientFactory` paired with **`Microsoft.Extensions.Http.Resilience`** via `AddStandardResilienceHandler()` enforcing total/attempt timeouts, jittered retries honoring `Retry-After` on `429`/`503`, and circuit breakers.

### 3.3 Background Worker Architecture (`[Production-Grade Upgrade]` Supporting Baseline SLAs)
- **Jobs Required by Baseline SLAs:**
  1. `NotificationOutboxWorker`: Polls `dbo.Notifications` (`Status = 'Queued' AND (NextRetryOn IS NULL OR NextRetryOn <= SYSUTCDATETIME())`) every `10–15 s` using `UPDLOCK, READPAST` (prevents multi-instance double-send); dispatches Email (`MailKit 5.0.0`) and SMS (`HttpClient`), enforces `DedupeKey`, applies exponential backoff up to `MaxAttempts = 5`, and meets the `< 15 min` SLA for `<75%` attendance alerts (`CMS-PRD-BRD-001 §18.1`).
  2. `PaymentReconciliationWorker`: Runs every `10 min` + nightly; queries gateway status for `Payments` stuck in `Pending` > `10 min` and reconciles idempotently.
  3. `FeeReminderAndLateFeeWorker`: Daily scheduled job evaluating `LateFeeRules` and enqueueing `FeeReminders` + `Notifications` (deduped via `UX_FeeReminders_Dedupe`).
  4. `BiometricSyncWorker` (`FR-ATT-06`, Could-R1): Scheduled CSV/DB poll via `IBiometricImporter` writing `BiometricSyncLogs` and `EmployeeAttendance`.
  5. `IdempotencyCleanupWorker`: Daily purge of expired `IdempotencyKeys` (`ExpiresOn < SYSUTCDATETIME()`).
- **Hosting Model:** Hosted as `.NET 10` `IHostedService` / `BackgroundService` inside `CMS.Api` for single-node R1 deployments (using SQL `sp_getapplock` / `UPDLOCK, READPAST` for concurrency safety), with a clean scale-out path to **`Hangfire.* 1.8.25`** (or **Quartz.NET**) or a dedicated `.NET 10` Worker Service across multi-node deployments.
- **External Integrations Boundary:** Third-party providers are accessed strictly from `CMS.Api` / `CMS.Business` behind interfaces in `CMS.Business/Abstractions/` (`INTEGRATIONS.md`).

---

## 4. State Management, Error Handling & Transactions

- **State:** Server-rendered Razor views; per-user auth tokens in `HttpOnly`, `Secure`, `SameSite=Lax` cookies (`CMS.Web`); page-level state in ViewModels; minimal vanilla JS DOM state; zero SPA client state store.
- **Auth Flow:** `CMS.Api` issues `15–30 min` (default `20 min`) JWT + `7-day` opaque rotating refresh token; `CMS.Web` keeps tokens in `HttpOnly`, `Secure`, **`SameSite=Lax`** cookies (mandatory so payment gateway cross-site return redirects preserve the user session) and performs concurrency-locked silent refresh on `401`.
- **API Error Handling:** Global exception middleware emits RFC 7807 `ProblemDetails` aligned with the standard envelope `{ success, message, data, errors[], traceId }`. Validation/domain failures return `400`/`409`/`422`/`423`; unhandled exceptions return `500` with `traceId` only (zero stack traces).
- **DB Errors & Concurrency:** Stored procedures use `SET NOCOUNT ON`, `TRY...CATCH` + `THROW`, and explicit transactions for multi-table writes. High-contention tables use `ROWVERSION` optimistic concurrency (SQL error `50009` → HTTP `409 Conflict`).
- **MVC Errors:** `ApiClient` translates non-success envelopes into `ModelState` errors or typed exceptions; friendly `403`/`404`/`500` pages render `traceId`; AJAX actions use the standardized CMS Toast component (`DESIGN.md`).
- **Idempotency:** Payment and webhook endpoints require `Idempotency-Key` backed by `dbo.IdempotencyKeys` (`API.md` & `DATABASE.md`).

---

## 5. Coding & Naming Conventions

- **C# (`.NET 10 LTS`, C# 14):** `PascalCase` types/methods, `_camelCase` private fields, `I` prefix on interfaces, async methods suffixed `Async` accepting `CancellationToken`, nullable reference types enabled across all projects, XML doc comments on public API/service contracts (`NFR-09`).
- **Stored Procedures (`[Baseline: §9.5]`):** `usp_<Module>_<Entity>_<Action>` (e.g., `usp_STU_Student_Search`); module codes: `AUTH`, `MST`, `ADM`, `STU`, `FAC`, `TT`, `ATT`, `EXM`, `FEE`, `LIB`, `HST`, `TRN`, `COM`, `RPT`, `AUD`.
- **Tables & Columns:** `PascalCase` plural tables (`Students`, `StudentFeeDemands`). Mutable tables carry `IsDeleted BIT`, `CreatedBy`, `CreatedOn`, `ModifiedBy`, `ModifiedOn`; append-only audit/event tables (`AuditLog`, `LoginAudit`, `ApplicationStatusHistory`, `PaymentWebhookEvents`, `BiometricSyncLogs`, `FeeReminders`) omit `IsDeleted` and `Modified*` (`DATABASE.md` §1).
- **API:** `/api/v1/<resource>`, plural kebab-case resources, `camelCase` JSON (`API.md`).
- **Views:** One MVC Area per module group; ViewModels suffixed `VM`; partial views prefixed `_`.
- **Git:** Trunk-based workflow with short-lived feature branches and Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`).

---

## 6. Environment Variables & Configuration

Secrets reside in Azure Key Vault (`Azure.Security.KeyVault.Secrets 4.12.0` + `Azure.Identity 1.21.0`) or User Secrets / encrypted environment config — never in source control. `.env.example` documents variable names only.

| Variable / Config Key | Used By | Purpose & Canonical Rule |
|---|---|---|
| `ASPNETCORE_ENVIRONMENT` | `CMS.Web`, `CMS.Api` | `Development` / `Staging` / `Production` (OpenAPI/Scalar strictly OFF in `Production`) |
| `CMS_ConnectionStrings__Default` | `CMS.Api` | SQL Server connection (`cms_app` least-privilege login; `TrustServerCertificate=False` in UAT/PROD) |
| `CMS_Jwt__Issuer`, `CMS_Jwt__Audience` | `CMS.Api` | JWT issuer and audience validation |
| `CMS_Jwt__SigningKey`, `CMS_Jwt__SecondarySigningKey` | `CMS.Api` | Primary + fallback signing keys (`kid` zero-downtime rotation) |
| `CMS_Jwt__AccessTokenMinutes`, `CMS_Jwt__RefreshTokenDays` | `CMS.Api` | Defaults: `20` min access, `7` days refresh |
| `CMS_Api__BaseUrl` | `CMS.Web` | Base URL of `CMS.Api` (mapped in `appsettings.json` as `CMS:Api:BaseUrl`) |
| `CMS_AuthCookie__SameSite`, `CMS_AuthCookie__IdleMinutes` | `CMS.Web` | `Lax` (required for payment gateway return redirect), `30` min idle timeout |
| `CMS_Cors__AllowedOrigins` | `CMS.Api` | Empty/disabled in `Production`; non-prod OpenAPI/dev origin only |
| `CMS_Smtp__Host`, `__Port`, `__User`, `__Password`, `__From`, `__EnableSsl`, `__Provider`, `__ApiKey` | `CMS.Api` | Standardized email SMTP / API provider keys (unifies SMTP `MailKit 5.0.0` and optional API email adapters like SendGrid/O365) |
| `CMS_Sms__Provider`, `__ApiUrl`, `__ApiKey`, `__SenderId`, `__DltEntityId` | `CMS.Api` | DLT-compliant SMS gateway |
| `CMS_Payment__Provider`, `__KeyId`, `__KeySecret`, `__WebhookSecret`, `__ReturnUrl`, `__BaseUrl` | `CMS.Api` | Payment gateway (`Razorpay`/`PayU`/`CCAvenue`) + HMAC webhook secret |
| `CMS_Storage__Provider` | `CMS.Api` | `LocalDisk` (on-prem) or `AzureBlob` (Azure PaaS) |
| `CMS_Storage__RootPath` | `CMS.Api` | **Mandatory outside web root**, e.g., `D:\cms-files` or `/var/cms-files` (when `Provider=LocalDisk`; never inside `CMS.Web` or `wwwroot`) |
| `CMS_Storage__ConnectionString`, `CMS_Storage__Container` | `CMS.Api` | Private Azure Blob container (`Azure.Storage.Blobs 12.30.2`, when `Provider=AzureBlob`) |
| `CMS_Antivirus__Provider`, `__Host`, `__Port`, `__ExecutablePath` | `CMS.Api` | `ClamAV` (`nClam 9.0.0` + `clamd` host/port) or `WindowsDefender` (`MpCmdRun.exe`) |
| `CMS_Redis__ConnectionString` | `CMS.Api`, `CMS.Web` | Optional for single-node DEV; required for multi-node PROD cache, Data Protection keys, & distributed rate limiting |
| `CMS_Serilog__SqlSink__ConnectionString` | `CMS.Api`, `CMS.Web` | Dedicated log-writer connection (`Serilog.Sinks.MSSqlServer 8.1.0`) |

---

## 7. Scalability, Performance & High Availability

- **Capacity & Latency Targets (`[Baseline: NFR-01, NFR-02]`):** `10,000` students, `1,000` staff, `1,500` concurrent users; 95% of MVC page loads `< 2 s`, API responses `< 500 ms`, reports `< 10 s`.
- **Stateless API & Web Scale-Out (`[Production-Grade Upgrade]`):**
  - Single-node R1 baseline uses `HybridCache` / `IMemoryCache` and ASP.NET Core in-memory `RateLimiter`.
  - When horizontally scaling `CMS.Api` and `CMS.Web` behind a load balancer (NGINX, Azure App Service, or IIS ARR), enable **Redis (`Microsoft.Extensions.Caching.StackExchangeRedis 10.0.15` + `StackExchange.Redis 3.4.35` + `Microsoft.AspNetCore.DataProtection.StackExchangeRedis 10.0.15`)** as `IDistributedCache` + backplane for: (a) RBAC `RolePermissions` cache & `SecurityStamp` revocation invalidation across all API nodes, (b) Master data cache invalidation pub/sub, (c) **Distributed Rate Limiting** (preventing brute-force bypass of `/auth/login` `5/min` limit across replicas), and (d) shared ASP.NET Core Data Protection keys so encrypted auth cookies and anti-forgery tokens validate on every `CMS.Web` node.
- **Database Performance:** Paging, sorting, and filtering execute inside SPs/queries (`OFFSET/FETCH`); bulk attendance/marks use TVPs; `READ COMMITTED SNAPSHOT` (`RCSI`) prevents dashboard/report reads from blocking active fee/attendance writes (`DATABASE.md`).
- **Peak Events (Result Day, Fee Deadlines):** Load test to `1,500` concurrent users with `Apache JMeter 5.6.3`; offload heavy notification bursts to `NotificationOutboxWorker`.
- **Reliability & DR (`[Baseline: NFR-08, NFR-11]`):** Health-check endpoints (`/health/live`, `/health/ready`), structured logging with `X-Correlation-Id`, daily full + hourly transaction log backups (`RPO <= 1 h`, `RTO <= 4 h`, quarterly restore drills per `OPERATIONS_RUNBOOK.md`).
- **Risk `R-09` Retired (`[Tech Stack Upgrade]`):** Upgrading `CMS.Web` directly to **ASP.NET Core MVC / Razor Pages (`.NET 10 LTS`)** eliminates the legacy `.NET Framework 4.8.1` / MVC 5 LTS risk and Windows-only IIS dependency from day one.
