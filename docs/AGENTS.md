# AGENTS.md — Rulebook for AI Coding Assistants

> **Document Location:** `docs/AGENTS.md` (Planning & Engineering Rulebook for the CMS repository)  
> **Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (`01-Dec-2026`) — primary business & product source of truth.  
> **Labeling Convention:** Requirements originating in the PDF are tagged `[Baseline: CMS-PRD-BRD-001 v1.0]`. Verified December 2026 version upgrades and hardened engineering controls beyond the baseline text are tagged `[Production-Grade Upgrade]`.

---

## 1. Project Summary

1. **Scope — All 15 Release 1.0 Modules** `[Baseline: CMS-PRD-BRD-001 v1.0 §4.1]`:
   1. Authentication, Authorization & RBAC (`F1`)
   2. Master Data & Configuration (`F2`)
   3. Admissions (`F3`)
   4. Student Information System / SIS (`F4`)
   5. Faculty & Staff Management (`F5`)
   6. Timetable Management & Class Scheduling (`F6`)
   7. Attendance (`F7`)
   8. Examinations & Results (`F8`)
   9. Fees & Finance (`F9`)
   10. Library (`F10`)
   11. Hostel & Transport (`F14`, Should-tier in Release 1.0)
   12. Communication, Notices & Events (`F11`)
   13. Student & Parent Self-Service Portal (`F12`)
   14. Dashboards & Standard MIS / Regulatory Reports (`F13`)
   15. Audit Trail & System Administration (cross-cutting)
   *(Out of Scope for Release 1.0 per §4.2: Native mobile apps [Release 2.0], full LMS, full statutory payroll engine [export only], full general-ledger accounting [Tally export only], and migration of records > 5 academic years [read-only archival per `DATA_MIGRATION.md`].)*

2. **Mandated Architecture & Standardized Dec 2026 Tech Stack**:
   - `[Baseline: CMS-PRD-BRD-001 v1.0 §9.2–9.3]`: ASP.NET MVC 5 (`.NET Framework 4.8`) presentation UI → ASP.NET Core 8 REST API *(Note: `.NET 8` reached End of Support on `10-Nov-2026`)* → SQL Server (`2019/2022`), UI `Bootstrap 5.3` / `Tailwind CSS 3`.
   - `[Production-Grade Upgrade — Dec 2026 Verified Stable]`:
     - **Web UI (`CMS.Web`):** **ASP.NET MVC 5 (`Microsoft.AspNet.Mvc 5.3.0`) on `.NET Framework 4.8.1`** (IIS 10.0 on Windows Server 2025 LTSC or Windows Server 2022).
     - **API / Business / DataAccess / Worker / Tests:** **`.NET 10 LTS` (`10.0.15`, SDK `10.0.404`, supported until `14-Nov-2028`)** for `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, background worker, and `.NET` test projects (`CMS.Tests.Unit`, `CMS.Tests.Integration`, `CMS.Tests.E2E`).
     - **Shared Models (`CMS.Models`):** **`.NET Standard 2.0`** (`netstandard2.0` — compatible across `.NET Framework 4.8.1` and `.NET 10 LTS`).
     - **Database (`CMS.Database`):** **`SQL Server 2025 (17.x) CU11`** (or `SQL Server 2022 CU28`), accessed via **`Microsoft.Data.SqlClient 8.0.0`** and deployed via SSDT / **`Microsoft.SqlServer.DacFx 170.6.60`** / **`Microsoft.SqlPackage 170.6.60`**.
     - **Frontend UI (Decision D-01):** **`Bootstrap 5.3.9`** (primary admin & portal shell) | **`Tailwind CSS 4.3.5`** (optional public admissions site only; **never mixed on the same page**) | `jQuery 3.8.0` (final 3.x maintenance line paired with `jquery-validation 1.22.1` and `Microsoft.jQuery.Unobtrusive.Validation 4.0.0`; `jQuery 4.1.0` optional after validation verification) | `DataTables 3.1.6` | `Chart.js 4.6.2` | `SweetAlert2 11.26.26`.
     - **Reporting, Validation, Auth & Logging:** `QuestPDF 2026.9.2` (PDF) / `Microsoft.ReportingServices.ReportViewerControl.WebForms 150.1781.0` (optional RDLC), `ClosedXML 0.105.1` (MIT Excel), `FluentValidation 12.2.0`, `HtmlSanitizer 11.0.74`, `PBKDF2-HMAC-SHA256 (>= 600,000 iterations)` (or `BCrypt.Net-Next 4.2.0`), `Serilog 4.4.1` + `Serilog.AspNetCore 11.0.0` + `Serilog.Sinks.File 7.0.0` + `Serilog.Sinks.MSSqlServer 8.1.0` (`CMS.Api`), `NLog 6.2.2` / `NLog.Web 6.3.0` + `Elmah.Mvc 2.1.2` (`CMS.Web`).

3. **Data Access Rule** `[Baseline: CMS-PRD-BRD-001 v1.0 §9.5]`:
   - All database access uses **ADO.NET (`Microsoft.Data.SqlClient 8.0.0`) calling Stored Procedures (`usp_*`) only**. Zero ORM (no EF Core, EF6, or Dapper). Zero inline or dynamic SQL in application code.
4. **Tier Separation Rule** `[Baseline: CMS-PRD-BRD-001 v1.0 §9.1]`:
   - `CMS.Web` (MVC 5) is presentation/BFF only. It never connects directly to SQL Server and never holds a connection string; all operations go through `CMS.Api` via typed `HttpClient` services.
5. **Authoritative Precedence** `[Baseline: CMS-PRD-BRD-001 v1.0]`:
   - `CMS-PRD-BRD-001` v1.0 is the primary business and product authority and wins on any conflict.

---

## 2. Source-of-Truth Files (Priority Order)

Read the relevant specification files **before** designing or writing code. Follow `docs/AGENTS.md` and these files on every task:

0. **`CMS-PRD-BRD-001` v1.0** — Authoritative Business & Product Baseline (wins on any conflict)
1. `PRD.md` — Product & Business Requirements alignment
2. `DESIGN.md` — UI/UX design system, Decision D-01, screen layouts, print styles
3. `ARCHITECTURE.md` — Solution structure (`<repo-root>/src/...`), tier boundaries, resilience, logging
4. `DATABASE.md` — 3NF schema, TVPs, SP catalogue, indexing, partitioning, retention
5. `API.md` — REST v1 endpoints, envelopes, status codes, RFC 7807 mapping, idempotency

### Supporting Specifications & Engineering Guides (All in `docs/`)
- **Core Specs (read before coding):** `AUTH_SECURITY.md`, `INTEGRATIONS.md`, `FEATURES.md`, `PLAN.md`, `TESTING.md`
- **System Design, Governance & Traceability:** `SYSTEM_DESIGN.md`, `TRACEABILITY_MATRIX.md`, `GOVERNANCE_RISK_CHANGE.md`, `REVIEW_AND_CHANGE_SUMMARY.md`
- **Engineering Operations & Migration:** `SETUP.md`, `DEBUGGING.md`, `OPERATIONS_RUNBOOK.md`, `DATA_MIGRATION.md`, `README.md`
- **Local AI Dev-Tooling:** `MCP.md` *(**Non-Runtime Dev-Tooling Only** — strictly excluded from CMS production runtime, `QA/UAT/PROD` environments, and BRD functional scope)*

*(Path note: Peer documentation lives in `<repo-root>/docs/*.md`; database SQL scripts live in `<repo-root>/DB/` (`CMS_tables.sql`, `CMS_sample_data.sql`, `CMS_Procedures_<module>.sql`) under the `CMS` schema; web/application code lives under `<repo-root>/Web/` / `<repo-root>/src/` as coordinated across chats.)*

---

## 3. DO

- `[Baseline]` Follow the `<repo-root>/src/...` folder structure, project dependency rules in `ARCHITECTURE.md`, and catalogued patterns in `SYSTEM_DESIGN.md`.
- `[Baseline]` Reuse existing components, ViewModels, helpers, and partial views before creating new ones.
- `[Baseline]` Write small, focused functions; add comments only where non-obvious invariants or regulatory formulas require explanation.
- `[Baseline]` Handle error, loading, empty, and validation states on every screen (`DESIGN.md`).
- `[Baseline]` Use typed `SqlParameter`s (`CommandType.StoredProcedure`), User-Defined Table Types (`TVP`) for bulk attendance (`FR-ATT-01`) and bulk marks (`FR-EXM-04`), and perform paging (`OFFSET/FETCH`), sorting, and filtering inside stored procedures.
- `[Baseline]` Name stored procedures `CMS.usp_<Module>_<Entity>_<Action>`; include `SET NOCOUNT ON`, `TRY...CATCH` with `THROW`, `SET XACT_ABORT ON`, explicit transactions for multi-table writes, and the compulsory comment header (1. name & purpose, 2. parameters/fields, 3. creation/update timestamp & user `anb`/`avi`, 4. related tables used).
- `[Baseline + Reconciled]` All tables live in the **`CMS` schema** (`CMS.<TableName>`) with compulsory header comments (1. table name & purpose, 2. every field's name, type & use, 3. creation/update timestamp & user `anb`/`avi`) and carry standard columns (`createdBy`, `createdAt`, `updatedBy`, `updatedAt`, `active`, `isDeleted`, `logs`, `correlationId`, plus `rowVersion` on mutable tables). Append-only audit/log tables (`AuditLog`, `LoginAudit`, `ApplicationStatusHistory`, `PaymentWebhookEvents`, `BiometricSyncLogs`, `FeeReminders`) remain insert-only in SPs. Write `CMS.AuditLog` JSON-diff rows (`OldValue`, `NewValue`, `UserId`, `IP`, `CorrelationId`, `Timestamp`) from SPs.
- `[Baseline + Reconciled]` Enforce RBAC + policy authorization **and all 4 record-level ownership scopes** in `CMS.Api` (never trust client-supplied IDs):
  1. **Student:** sees own records only.
  2. **Parent / Guardian:** sees linked wards only (`WardId` verified server-side).
  3. **Faculty:** sees allocated sections/subjects only (`SubjectAllocations` / `TimetableEntries`).
  4. **HOD:** sees own department only (`DepartmentId` verified server-side).
- `[Baseline]` Use only colours, typography, spacing, and components defined in `DESIGN.md` (WCAG 2.1 AA, `dd-MMM-yyyy` dates, `INR` currency per `NFR-12`).
- `[Baseline]` Wrap every third-party integration (`IPaymentGateway`, `ISmsSender`, `IEmailSender`, `IFileStorage`, biometric/Tally adapters) behind an interface in `CMS.Api` / `CMS.Business` (`INTEGRATIONS.md`).
- `[Baseline]` Write or update unit and integration tests with every change (`TESTING.md`); maintain `>= 70%` business-logic coverage (`NFR-09`, `>= 85%` for fees and result-processing engines).
- `[Production-Grade Upgrade]` Propagate `X-Correlation-Id` / `traceId` end-to-end across `Browser → CMS.Web (NLog) → CMS.Api (Serilog) → Background Worker → SPs → AuditLog`.
- `[Production-Grade Upgrade]` Enforce `Idempotency-Key` (`IdempotencyKeys` table / filtered unique index on `Payments`) on payment POSTs and webhooks (`200`/`201` cached replay on identical payload; `409 Conflict`/`422` on payload mismatch), `ROWVERSION` optimistic concurrency on high-contention mutable tables (`StudentFeeDemands`, `Marks`, `BookCopies`, `HostelRooms`), and `SEQUENCE` / `UPDLOCK, HOLDLOCK` on sequential `ReceiptNo`, `ApplicationNo`, and `EnrolmentNo` generation.
- `[Production-Grade Upgrade]` Store MVC `HttpOnly`, `Secure`, `SameSite=Lax` auth cookies (preserving session across payment gateway redirects) and serialize silent JWT refresh per user/session using a `SemaphoreSlim` (or distributed lock) to prevent refresh-token reuse revocation races (`AUTH_SECURITY.md`).
- `[Production-Grade Upgrade]` Hash passwords with **`PBKDF2-HMAC-SHA256 (>= 600,000 iterations)`** (or `BCrypt.Net-Next 4.2.0` work factor `>= 12`), sanitize rich text with `HtmlSanitizer 11.0.74`, generate PDFs via `QuestPDF 2026.9.2`, and generate Excel exports via `ClosedXML 0.105.1` (escaping leading `=`, `+`, `-`, `@` cells against formula injection).
- `[Baseline]` Keep both `PLAN.md` and `TRACEABILITY_MATRIX.md` current after completing each task.

---

## 4. DO NOT

- `[Baseline]` Do not change the mandated tech stack or add NuGet/npm packages without explicit approval (`GOVERNANCE_RISK_CHANGE.md`).
- `[Baseline]` Do not use Entity Framework, Dapper, NHibernate, string-concatenated SQL, or `CommandType.Text`.
- `[Baseline]` Do not give `CMS.Web` a database connection string, SQL driver, or project reference to `CMS.DataAccess`.
- `[Baseline]` Do not modify schema objects without updating `DATABASE.md` (and `API.md` if contracts change).
- `[Baseline]` Do not delete or rewrite working code unless required by the task.
- `[Baseline]` Do not hardcode secrets, JWT signing keys, passwords, or connection strings; use `dotnet user-secrets`, `CMS_*` environment variables, or Azure Key Vault.
- `[Baseline]` Do not log passwords, JWTs, refresh tokens, Aadhaar/national IDs, card/UPI details, or unmasked PII (`NFR-05`).
- `[Baseline]` Do not mix `Bootstrap 5.3.9` and `Tailwind CSS 4.3.5` on the same page (`Decision D-01`).
- `[Baseline]` Do not expose Swagger/OpenAPI/Scalar in `PROD` (`ASPNETCORE_ENVIRONMENT=Production`) or return raw exception stack traces to clients (use RFC 7807 / standard envelope with `traceId`).
- `[Baseline]` Do not skip `[ValidateAntiForgeryToken]` on MVC state-changing POST/PUT/DELETE actions.
- `[Production-Grade Upgrade]` Do not run `dotnet build` on classic SSDT `.sqlproj` (`CMS.Database`) or `.NET Framework 4.8.1` (`CMS.Web`) — use `msbuild` (see `SETUP.md`), unless `.sqlproj` is explicitly migrated to SDK-style `Microsoft.Build.Sql 2.4.0`.
- `[Production-Grade Upgrade]` Do not add `UPDATE`/`DELETE` stored procedures to immutable audit/log tables (`CMS.AuditLog`, `CMS.LoginAudit`, `CMS.ApplicationStatusHistory`, `CMS.PaymentWebhookEvents`, `CMS.BiometricSyncLogs`).
- `[Production-Grade Upgrade]` Do not bypass `Idempotency-Key` verification on payment/webhook flows or mark a fee/application payment `Paid` from a browser redirect without signed server-to-server webhook verification.
- `[Baseline]` Do not start the next feature slice in `FEATURES.md` until the current slice passes verification and receives user/lead confirmation.

---

## 5. Standard Engineering Workflow

1. **Plan first:** State the requirement/FR ID, files to touch (`CMS.Database`, `CMS.Models`, `CMS.DataAccess`, `CMS.Business`, `CMS.Api`, `CMS.Web`, tests), and verification steps.
2. **Code:** Make the smallest, minimal-diff change that satisfies the requirement; keep both `.NET 10` and `.NET Framework 4.8.1` targets buildable.
3. **Verify:**
   - Build `CMS.Api` / `.NET 10` libraries (`dotnet build`) and `CMS.Web` / `CMS.Database` (`msbuild`).
   - Run unit, MVC web, integration (`Respawn 7.0.0` / `tSQLt V1.0.8083.3529`), and relevant E2E tests (`TESTING.md`), checking `>= 70%` business-logic coverage (`NFR-09`).
   - Confirm acceptance criteria in `FEATURES.md` and alignment in `TRACEABILITY_MATRIX.md`.
4. **Summarise:** Provide a concise summary of files touched, SPs/endpoints changed, tests run, and any open items.

---

## 6. Conflicts & Resolved Architectural Defaults

- **Conflict Escalation:** If a request conflicts with `CMS-PRD-BRD-001` v1.0 or any canonical contract in `PRD.md`, `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, `AUTH_SECURITY.md`, or `DESIGN.md`, **stop immediately and flag the conflict** through the Change Control Board (CCB) workflow in `GOVERNANCE_RISK_CHANGE.md`.
- **Resolved Defaults (Do NOT treat these as open questions):**
  1. **UI Framework (`Decision D-01`):** `Bootstrap 5.3.9` is primary for the admin and student/parent/staff portal; `Tailwind CSS 4.3.5` is optional only for the public admissions microsite and must never share a page with Bootstrap (`DESIGN.md`).
  2. **Grading Rules (`FR-MST-03`):** Configurable per program/regulation via `GradeSchemes` and `Course` credits (`DATABASE.md`).
  3. **Payment Gateway (`FR-FEE-04` / `FR-ADM-03`):** Abstracted behind `IPaymentGateway` with a deterministic fake/sandbox adapter in `DEV`/`QA` and Razorpay/PayU/CCAvenue adapters for `UAT`/`PROD` (`INTEGRATIONS.md`).
- **When to Ask:** Ask only when institution-specific regulatory formulas (e.g., university-mandated SGPA rounding or condonation rules) or CCB-level scope changes are unspecified in `CMS-PRD-BRD-001` v1.0.

---

## 7. Definition of Done (Per Task)

- [ ] Builds cleanly with zero new warnings (`dotnet build` for `.NET 10 LTS` projects; `msbuild` for `CMS.Web` `.NET Framework 4.8.1` and `CMS.Database` `.sqlproj`).
- [ ] Unit, MVC, and integration tests pass (`>= 70%` business-logic coverage per `NFR-09`; `>= 85%` for fees/results).
- [ ] `X-Correlation-Id` / `traceId` propagation verified in `Serilog`/`NLog` logs with zero PII or secrets logged (`NFR-05`, `NFR-11`).
- [ ] `Idempotency-Key` (`Payments`/webhooks) and concurrency controls (`ROWVERSION`/`SEQUENCE`/`UPDLOCK`) verified where applicable.
- [ ] RBAC policy + 4-scope record-level access control verified (`AUTH_SECURITY.md`).
- [ ] Security rules respected (`[ValidateAntiForgeryToken]`, `SameSite=Lax`, SP-only DB login `cms_app`, Swagger disabled in `PROD`).
- [ ] Affected planning docs (`DATABASE.md`, `API.md`, `DESIGN.md`, `PLAN.md`, `TRACEABILITY_MATRIX.md`) updated.
