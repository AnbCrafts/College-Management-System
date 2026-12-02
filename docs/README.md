# College Management System (CMS)

Centralized, API-first web platform for admissions, student records, academics, timetable, attendance, examinations, fees, library, hostel, transport, and communication, with self-service portals for students and parents.

> **Project Status — Authoritative Planning Baseline:** This `<repo-root>/docs/` directory holds the complete 21-document planning and system-design suite aligned to **`CMS-PRD-BRD-001` v1.0** (`01 December 2026`, `Internal - Confidential`). Application source code (`<repo-root>/CMS.sln`, `<repo-root>/src/`, `<repo-root>/tests/`) is intentionally not scaffolded yet and begins in Phase 3 / Slice 0 (`PLAN.md`). UI wireframes and layout specifications are defined in `DESIGN.md` (runtime screenshots are captured after Sprint 1 UI implementation).

---

## Release Scope & Key Capabilities `[Baseline: CMS-PRD-BRD-001 v1.0 §§4, 7]`

- **Release 1.0 — Must (`55 FRs`, Core Mandatory):**
  - **Auth & RBAC:** 11 user roles, `PBKDF2-HMAC-SHA256` hashing, JWT (`15–30 min`) + rotating refresh tokens in `HttpOnly` `SameSite=Lax` cookies, 5-attempt lockout (`423 Locked`), user administration.
  - **Master Data:** Academic years (single active enforced), departments, programs, courses/subjects, sections, batches, configurable grading schemes, fee heads, holidays, institution profile.
  - **Admissions:** Public online form, document upload (`PDF/JPG <= 2 MB`), online application fee (`ApplicationNo` generated in `PaymentPending` + `applicationToken` -> `Submitted` on payment), scrutiny workflow, category/quota merit lists, auto-creation of `Student` + unique `EnrolmentNo`.
  - **Student Information System (SIS):** Unified student profile, server-side paged search, bulk promotion, status lifecycle (`Active`, `Detained`, `Transferred`, `Dropped`, `Passed-out`).
  - **Faculty & Timetable:** Employee profiles, HOD subject allocation, leave balance/approvals, clash-free timetable builder (faculty/room/section) + PDF export.
  - **Attendance:** Per-period marking from timetable (TVP bulk save), configurable edit window + HOD approval, `< 75%` real-time shortage alerts (`<= 15 min`), daily/monthly/shortage/condonation reports.
  - **Examinations & Results:** Exam types/schedules, eligibility-gated hall tickets (dues/attendance), TVP/Excel marks entry + lock, regulation-driven `SGPA`/`CGPA` processing, approved result publishing + PDF grade cards.
  - **Fees & Finance:** Fee structures, term demands, concessions/scholarships, online gateway payments (HMAC webhook + idempotency), `SEQUENCE`-numbered counter PDF receipts, late fees/reminders, Tally export.
  - **Library & Communication:** Catalogue/barcode circulation, fines linked to student dues, targeted notices, email/SMS/in-app Outbox notifications.
  - **Portals, Dashboards & Audit:** Student & multi-ward Parent portals, role KPI dashboards, PDF/Excel reports, immutable 7-year `AuditLog` viewer.
- **Release 1.0 — Should (`21 FRs`, Sprint 7 `W20–W21` / as scheduled):** 2FA OTP (`Super Admin`, `Accountant`, `Exam Controller`), login history & logout-all-devices, bulk Excel master import, applicant status tracker & admission analytics, PDF certificates (ID card, bonafide, TC, character) & Student 360, faculty workload report & monthly payroll export, substitute assignment, exam moderation/re-evaluation & result analytics, fee refunds, library OPAC & reservations, **Hostel & Transport allocation with fee/mess linkage**, academic events calendar, profile update approvals, and NAAC/AICTE/University regulatory templates.
- **Release 1.0 — Could (`3 FRs`, Sprint 7 capacity-gated):** Anonymous student feedback on faculty (`FR-FAC-06`), biometric staff attendance import (`FR-ATT-06`), and grievance/helpdesk tickets (`FR-COM-04`).
- **Release 2.0 / Out of Scope (`§§4.2–4.3`):** Native Android/iOS mobile apps (`Release 2.0`), full LMS, proctored online exams, full statutory payroll engine, full GL accounting, and migration of records older than 5 academic years (archived read-only).

---

## Standardized Technology Stack (Verified Dec 2026 Stable — R2)

| Layer | `[Baseline: CMS-PRD-BRD-001 v1.0]` | Standardized Production Stack (`[Production-Grade Upgrade]` where updated) |
|---|---|---|
| **Web UI Runtime** | ASP.NET MVC 5 (`.NET Fx 4.8`), Razor | **`.NET Framework 4.8.1`** + `Microsoft.AspNet.Mvc 5.3.0` (`CMS.Web`, Windows/IIS only) |
| **UI & Client Scripting** | Bootstrap 5 / Tailwind CSS, jQuery, DataTables, Chart.js, SweetAlert2 | `Bootstrap 5.3.9` (primary) \| `Tailwind CSS 4.3.5` (optional public admissions only; Decision `D-01`, never mixed on same page) · `jQuery 3.8.0` + `jquery-validation 1.22.1` + `Microsoft.jQuery.Unobtrusive.Validation 4.0.0` · `DataTables 3.1.6` · `Chart.js 4.6.2` · `SweetAlert2 11.26.26` |
| **API & Core Libraries** | ASP.NET Core 8 Web API (LTS) *(EOS `10-Nov-2026`)* | **`.NET 10 LTS` (`10.0.15`, SDK `10.0.404`, supported to `14-Nov-2028`)** (`CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Tests`) · `.NET Standard 2.0` (`CMS.Models`) |
| **API Docs, Auth & Security** | Swagger, JWT Bearer, FluentValidation, HtmlSanitizer | `Swashbuckle.AspNetCore 11.0.1` + `Microsoft.AspNetCore.OpenApi 10.0.15` + `Scalar.AspNetCore 2.16.20` · `JwtBearer 10.0.15` + `Microsoft.IdentityModel.Tokens 8.23.0` · `FluentValidation 12.2.0` · `HtmlSanitizer 11.0.74` · `PBKDF2-HMAC-SHA256 (>= 600,000 iterations)` (`BCrypt.Net-Next 4.2.0` noted compatible) |
| **Data Access & Database** | ADO.NET + SPs only (`no ORM`), SQL Server 2019/2022 | **`SQL Server 2025 (17.x) CU11`** (`SQL Server 2022 CU28` compatible) · `Microsoft.SqlServer.DacFx 170.6.60` · `Microsoft.Data.SqlClient 8.0.0` · `usp_*` Stored Procedures & TVPs only |
| **Reporting & Exports** | RDLC / QuestPDF / ClosedXML | `QuestPDF 2026.9.2` / `Microsoft.ReportingServices.ReportViewerControl.WebForms 150.1781.0` (optional RDLC) · `ClosedXML 0.105.1` (MIT) |
| **Logging & Monitoring** | Serilog (file + SQL), NLog/ELMAH | `Serilog 4.4.1` (`AspNetCore 11.0.0`, `File 7.0.0`, `MSSqlServer 8.1.0`) · `NLog 6.2.2` / `NLog.Web 6.3.0` + `Elmah.Mvc 2.1.2` (`CMS.Web`) |
| **Testing & Security QA** | xUnit/MSTest, Moq, Playwright/Selenium, Postman/Newman, JMeter, ZAP | `xunit.v3 4.0.3` / `MSTest.TestFramework 4.5.3` · `Moq 4.21.0` · `Microsoft.Playwright 1.65.1` · `Selenium.WebDriver 4.54.0` · `Postman 12.x` + `postman-cli 1.94.0` (`newman 6.2.3`) · `Apache JMeter 5.6.3` · `OWASP ZAP 2.17.1` |
| **Hosting & Tooling** | IIS 10 (WS 2022) or Azure; VS 2022 | `IIS 10.0` on `Windows Server 2025 LTSC` (or `WS 2022`) / `Azure App Service + Azure SQL` · `Visual Studio 2026 (18.12.x / LTSC 18.11)` or `VS 2022 (17.14.x)` |

---

## Quick Start (Planned — See `SETUP.md`)

1. **Install Prerequisites:** Windows 10/11 or Windows Server 2025/2022, **Visual Studio 2026 (`18.12.x`)** or **VS 2022 (`17.14.x`)** (with ASP.NET, .NET Desktop / `.NET Framework 4.8.1` Targeting Pack, and SQL Server Data Tools workloads), **`.NET 10 SDK (10.0.404)`**, **`SQL Server 2025`** (or `2022` Developer Edition) + SSMS + `SqlPackage`.
2. **Clone & Open Solution:** Clone repository and open `<repo-root>/CMS.sln` in Visual Studio.
3. **Configure Secrets:** Copy `<repo-root>/.env.example` / configure `dotnet user-secrets` (`CMS.Api`) and `Web.config` local overrides (`CMS.Web`) with `CMS_*` keys below. Never commit secrets.
4. **Build (Dual-Toolchain Reminder):**
   - `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Models`, and `CMS.Tests.*` (`.NET 10 LTS` / `.NET Standard 2.0`) build via `dotnet build`.
   - `CMS.Web` (`.NET Framework 4.8.1`) and `CMS.Database` (classic SSDT `.sqlproj`) require **Visual Studio / `msbuild`** (never `dotnet build` for `.NET Fx 4.8.1`).
5. **Deploy DB & Run:** Publish `<repo-root>/src/CMS.Database/CMS.Database.sqlproj` via SSDT / `sqlpackage`, run seed scripts, start `CMS.Api` and `CMS.Web` (IIS Express / IIS), and sign in with the seeded Super Admin account.

---

## Environment Variables (`CMS_` Standard — Aligned with `ARCHITECTURE.md` & `SETUP.md`)

| Variable Name | Purpose | Example Value (Dev / Local) |
|---|---|---|
| `ASPNETCORE_ENVIRONMENT` | ASP.NET Core runtime environment (`Development`, `Staging`, `Production`) | `Development` |
| `CMS_ConnectionStrings__Default` | SQL Server connection for `cms_app` (`EXECUTE`-only on SPs) | `Server=.;Database=CMS;User Id=cms_app;Password=REPLACE_WITH_LOCAL_APP_SECRET;TrustServerCertificate=True` |
| `CMS_Jwt__SigningKey` | Symmetric HS256 signing key (`>= 32` chars; Key Vault / Secrets Manager in PROD) | `REPLACE_WITH_LOCAL_MIN_32_CHAR_SIGNING_KEY` |
| `CMS_Jwt__Issuer` / `CMS_Jwt__Audience` | Token issuer & audience validation | `cms-api` / `cms-web` |
| `CMS_Jwt__AccessTokenMinutes` / `CMS_Jwt__RefreshTokenDays` | Token lifetime bounds (`15–30 min` access, `7 days` refresh) | `20` / `7` |
| `CMS_Api__BaseUrl` | Core API base URL consumed by `CMS.Web` `ApiClient` | `https://localhost:7001/api/v1/` |
| `CMS_Cors__AllowedOrigin` | Exact `CMS.Web` origin permitted by `CMS.Api` CORS policy | `https://localhost:44300` |
| `CMS_Smtp__Host`, `Port`, `User`, `Password`, `From`, `UseSsl` | Outbound email SMTP / `MailKit` configuration | `smtp.college.edu.example` / `587` / `noreply@college.edu.example` / `true` |
| `CMS_Email__Provider` / `CMS_Email__ApiKey` | Optional transactional email API provider (`SendGrid` / `Office365`) | `Smtp` / `REPLACE_WITH_DEV_KEY` |
| `CMS_Sms__Provider`, `ApiUrl`, `ApiKey`, `SenderId`, `DltEntityId` | SMS gateway & TRAI DLT compliance identifiers | `Msg91` / `https://sms.provider.example/send` / `COLLEG` / `110100000000` |
| `CMS_Payment__Provider`, `KeyId`, `KeySecret`, `WebhookSecret` | Payment gateway (`Razorpay` / `PayU` / `CCAvenue`) sandbox/live keys & HMAC secret | `Razorpay` / `rzp_test_example` / `REPLACE_WITH_TEST_SECRET` |
| `CMS_Storage__Provider`, `RootPath`, `AzureConnectionString`, `ContainerName` | Outside-web-root upload storage (`Local` or `AzureBlob`) | `Local` / `D:\cms-files` |
| `CMS_Serilog__SqlSink__ConnectionString` | Dedicated Serilog SQL sink connection string | `Server=.;Database=CMS;User Id=cms_log;Password=REPLACE_WITH_LOG_SECRET;TrustServerCertificate=True` |

---

## Target Repository Layout (`<repo-root>` vs. `<repo-root>/docs/`)

`README.md` resides inside **`<repo-root>/docs/README.md`** alongside the other 20 planning files. Target application code (created during Phase 3 / Sprint 1) resides at `<repo-root>/`:

```text
<repo-root>/
├── CMS.sln                                 # Solution (created in Phase 3 T0.1)
├── docs/                                   # This 21-document planning & design suite
├── src/
│   ├── CMS.Web/                            # ASP.NET MVC 5.3.0 (.NET Fx 4.8.1) — areas per module
│   ├── CMS.Api/                            # ASP.NET Core 10 LTS REST API (/api/v1)
│   ├── CMS.Business/                       # .NET 10 LTS services, domain rules, FluentValidation
│   ├── CMS.DataAccess/                     # .NET 10 LTS ADO.NET repositories (usp_* SPs only)
│   ├── CMS.Models/                         # .NET Standard 2.0 shared DTOs & envelopes
│   └── CMS.Database/                       # SSDT .sqlproj (3NF tables, SPs, TVPs, seed scripts)
└── tests/
    ├── CMS.Tests.Unit/                     # .NET 10 LTS unit tests + CMS.Web Fx unit suite
    ├── CMS.Tests.Integration/              # SQL + API integration tests
    ├── CMS.Tests.E2E/                      # Playwright 1.65.1 + postman-cli suites
    └── load/                               # Apache JMeter 5.6.3 1,500-VU test plans
```

---

## Complete Documentation Map (All 21 Files in `<repo-root>/docs/`)

### Product, Scope & Governance

| Document | Purpose |
|---|---|
| `README.md` | Project overview, R2 stack baseline, `CMS_` env vars, scripts, and 21-doc index |
| `PRD.md` | Business context, `BO-01..08`, `BR-01..11`, 11-role RBAC, all 79 FRs (`55 M / 21 S / 3 C`), `NFR-01..12`, `§18.1` scenarios |
| `FEATURES.md` | Vertical-slice engineering build & NFR acceptance checklists (`F1`–`F14`) + Release 2.0 backlog |
| `PLAN.md` | 31-week hybrid delivery roadmap (`W1–W31`, `P1–P12`, `M1–M7`), RACI, and build tasks |
| `GOVERNANCE_RISK_CHANGE.md` | Document control, 6-role approval matrix, 8-group stakeholders, 10-FTE RACI, `R-01..09`, CCB, `OD-01..06` |
| `TRACEABILITY_MATRIX.md` | Bidirectional RTM (`BO` → `BR` → `FR`/`NFR` → `API` → `DB/SP` → `Plan` → `TC`) |

### Architecture, Schema, Security & Integrations

| Document | Purpose |
|---|---|
| `SYSTEM_DESIGN.md` | Categorized production System Design Table of Contents mapping problems → tools → stack → engineering practices |
| `ARCHITECTURE.md` | N-tier API-first architecture, project dependency rules, caching, Polly resilience, `CMS_` env vars |
| `DATABASE.md` | 3NF schema, ERD, constraints, indexes, TVPs, `usp_*` SP catalog, concurrency & lifecycle rules |
| `API.md` | REST `/api/v1` contract, `{ success, message, data, errors[], traceId }`, 2FA OTP, idempotency, module endpoints |
| `AUTH_SECURITY.md` | `PBKDF2`/BCrypt, JWT + rotation, 2FA OTP, 11-role RBAC, IDOR checks, OWASP Top 10, DPDP Act 2023 |
| `DESIGN.md` | UI design system (`D-01`), master layout, shared `theme.css`, components, print CSS, WCAG 2.1 AA |
| `INTEGRATIONS.md` | Payment gateway, SMS (DLT), Email (`MailKit`), storage, Tally, Payroll export, Biometric, University exports |

### QA, Operations, Migration & Developer Tooling

| Document | Purpose |
|---|---|
| `SETUP.md` | Windows / Visual Studio / SSDT / SQL Server local setup, `user-secrets`, `cms_app`, troubleshooting |
| `TESTING.md` | Test pyramid, `CMS.Web` & `.NET 10` test strategy, `TC-*` matrix, migration reconciliation, JMeter, OWASP ZAP |
| `DEBUGGING.md` | Structured triage protocol, MVC/API logging (`NLog`/`Serilog`), auth/payment/worker/PDF failure playbooks |
| `OPERATIONS_RUNBOOK.md` | `DEV`/`QA-SIT`/`UAT`/`PROD` topologies, IIS/SQL HA, `NFR-08` DR drills (`RPO<=1h/RTO<=4h`), monitoring, `P1–P4` SLAs |
| `DATA_MIGRATION.md` | Legacy CSV/Excel profiling, 2 mock migrations (`W18–W25`), `100%` count/financial reconciliation, >5-yr read-only archival |
| `AGENTS.md` | Coding standards, stored-procedure rules, and guardrails for AI engineering assistants |
| `MCP.md` | **`[Non-Runtime Dev Tooling]`** Local AI-assistant MCP server setup (strictly excluded from CMS runtime/deployments) |
| `REVIEW_AND_CHANGE_SUMMARY.md` | Structured review & change summary: legacy strengths, gaps/rationale, per-file updates, system design aspects |

---

## Available Scripts (Planned — Confirmed After `T0.1` Scaffold)

| Task | Planned Command (Run from `<repo-root>/`) |
|---|---|
| **Build API, Libs & `.NET 10` Tests** | `dotnet build src/CMS.Api/CMS.Api.csproj` (or `.NET 10` solution filter) |
| **Build Web UI (`.NET Fx 4.8.1`)** | `msbuild src/CMS.Web/CMS.Web.csproj /t:Restore;Build` (or Visual Studio) |
| **Build DB DACPAC (SSDT)** | `msbuild src/CMS.Database/CMS.Database.sqlproj /p:Configuration=Release` |
| **Publish DB Local** | `sqlpackage /Action:Publish /SourceFile:src/CMS.Database/bin/Release/CMS.Database.dacpac /TargetServerName:. /TargetDatabaseName:CMS` |
| **Run API** | `dotnet run --project src/CMS.Api` |
| **Run Web UI** | IIS Express from Visual Studio (`CMS.Web`) or `iisexpress` |
| **Run Unit Tests** | `dotnet test tests/CMS.Tests.Unit` (plus VS Test / `vstest.console.exe` for `CMS.Web` Fx tests) |
| **Run E2E & API SIT** | `dotnet test tests/CMS.Tests.E2E` (`Playwright 1.65.1`) & `postman collection run` (`postman-cli 1.94.0` / `newman 6.2.3`) |

---

## Environments & Support SLAs (`[Baseline: CMS-PRD-BRD-001 v1.0 §19]`)

| Environment | Purpose & Configuration |
|---|---|
| `DEV` | Local development & unit testing (`SQL Server 2025/2022 Developer`, shared DEV DB) |
| `QA / SIT` | Automated CI deployment on merge to `main`; integration, regression & `OWASP ZAP` scans |
| `UAT / Staging` | Production-like topology with masked PII; Business Owner UAT, `JMeter` load tests & `DR` drills |
| `PROD` | Live operations: `IIS 10.0` (separate MVC & API app pools), SQL Server HA/TDE/backups, TLS 1.2+, WAF |

Post-hypercare support SLAs (`OPERATIONS_RUNBOOK.md`): **`P1 Critical`** (`30 min` response / `4 h` resolution), **`P2 High`** (`2 h` / `1 business day`), **`P3 Medium`** (`1 business day` / `5 business days`), **`P4 Low`** (`2 business days` / next release).

---

## Contributing & Change Control

Read `AGENTS.md` and `SETUP.md` before writing code. Work one vertical slice/task from `PLAN.md` and `FEATURES.md` at a time, keep documentation synchronized with implementation, and submit pull requests with test evidence. Any scope, requirement, or architectural constraint change follows the Change Control Board (CCB) workflow in `GOVERNANCE_RISK_CHANGE.md` §7 (`CMS-PRD-BRD-001` §20).

## Classification & Ownership

`Internal - Confidential — Proprietary to the College (per CMS-PRD-BRD-001 v1.0)`.
