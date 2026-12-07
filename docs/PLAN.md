# College Management System (CMS) — Delivery & Implementation Plan

**Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (`01 December 2026`, `Internal - Confidential`)  
**Companion Specifications:** `PRD.md`, `FEATURES.md`, `GOVERNANCE_RISK_CHANGE.md`, `TRACEABILITY_MATRIX.md`, `SYSTEM_DESIGN.md`, `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, `AUTH_SECURITY.md`, `DESIGN.md`, `INTEGRATIONS.md`, `OPERATIONS_RUNBOOK.md`, `DATA_MIGRATION.md`, `TESTING.md`, `SETUP.md`, `AGENTS.md`

**Goal `[Baseline: CMS-PRD-BRD-001 v1.0 §§4, 16, 18]`:** Deliver Release 1.0 of the CMS across a 31-week hybrid delivery roadmap (`W1–W31`, Phases `P1–P12`, Milestones `M1–M7`): all **`55 Must (M)`** FRs and scheduled **`21 Should (S)`** FRs working end-to-end, verified against `TRACEABILITY_MATRIX.md` and `§18.1` acceptance scenarios, with capacity-gated **`3 Could (C)`** FRs (`FR-FAC-06`, `FR-ATT-06`, `FR-COM-04`) evaluated in Sprint 7 (`W20–W21`).

**Architecture `[Baseline + Production-Grade Upgrade]`:** API-first N-tier architecture. `CMS.Web` (ASP.NET Core MVC `.NET 10 LTS`, presentation only, `Tailwind CSS v4`) → `CMS.Api` (ASP.NET Core `.NET 10 LTS`) → `CMS.Business` → `CMS.DataAccess` (pure ADO.NET `Microsoft.Data.SqlClient` + stored procedures only, no ORM/Dapper) → `SQL Server 2025 (17.x) CU11` (`SQL Server 2022 CU28` compatible). Vertical slices per module keep the platform runnable after every build phase.

**Verified Dec 2026 Tech Stack (R2 + `v1.2` Standardization):**
- `[Baseline: CMS-PRD-BRD-001 v1.0]` ASP.NET MVC 5 (`.NET Fx 4.8`), ASP.NET Core 8 (note: reached End of Support `10-Nov-2026`), ADO.NET + SPs, SQL Server 2019/2022, Bootstrap 5 / Tailwind CSS, jQuery, Serilog, Swagger, xUnit/MSTest, Playwright, IIS 10 / Azure.
- `[Production-Grade Upgrade / v1.2]` **`.NET 10 LTS` (`10.0.15`, SDK `10.0.404`, supported to `14-Nov-2028`)** unified across `CMS.Web` (ASP.NET Core MVC / Razor), `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Models`, and `CMS.Tests.*`; **`SQL Server 2025 (17.x) CU11`** (`2022 CU28` compatible) + **`Microsoft.Data.SqlClient 8.0.0`** (SPs only); **`Tailwind CSS v4`** (`D-01`) + `aspnet-client-validation` + `Chart.js 4.6.2` + `SweetAlert2 11.26.26` + `@microsoft/signalr`; `Swashbuckle.AspNetCore 11.0.1` + `Microsoft.AspNetCore.OpenApi 10.0.15` + `Scalar.AspNetCore 2.16.20`; `FluentValidation 12.2.0`; `HtmlSanitizer 11.0.74`; `QuestPDF 2026.9.2`; `ClosedXML 0.105.1`; `Serilog 4.4.1` (`AspNetCore 11.0.0`, `File 7.0.0`, `MSSqlServer 8.1.0`); `xunit.v3 4.0.3` + `Moq 4.21.0` + `Microsoft.Playwright 1.65.1` + `postman-cli 1.94.0` / `newman 6.2.3` + `Apache JMeter 5.6.3` + `OWASP ZAP 2.17.1`.

---

## Global Engineering Constraints `[Baseline + Production-Grade Upgrade]`

- No ORM (`EF`/`Dapper` prohibited); stored procedures only (`usp_<Module>_<Entity>_<Action>`); application SQL login `cms_app` has `EXECUTE`-only permission on stored procedures (`DENY` on direct table reads/writes).
- Standard audit/lifecycle columns (`createdBy`, `createdAt`, `updatedBy`, `updatedAt`, `active`, `isDeleted`, `logs`, `correlationId`, plus `rowVersion` on mutable tables) in the `CMS` schema; **append-only audit tables** (`CMS.AuditLog`, `CMS.LoginAudit`, `CMS.ApplicationStatusHistory`, `CMS.PaymentWebhookEvents`) are strictly insert-only in SPs (`DATABASE.md`).
- Unified `.NET 10 LTS` toolchain: use `dotnet build` / `dotnet test` across all C# projects (`CMS.Web`, `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Models`, `CMS.Tests.*`), and `sqlcmd` / SSDT (`msbuild`) for `DB/*.sql` / `CMS.Database`.
- Standard API envelope `{ success, message, data, errors[], traceId }`; base route `/api/v1`; RFC 7807 `ProblemDetails` on unhandled/domain errors.
- JWT access token (`15–30 min`, compact Role IDs + `SecurityStamp`) + rotating refresh token; `PBKDF2-HMAC-SHA256 (>= 600,000 iterations)` password hashing (`BCrypt.Net-Next 4.2.0` noted compatible); account lockout (`423 Locked`) after `5` failed attempts; MVC auth cookie `HttpOnly`, `Secure`, `SameSite=Lax` with `SemaphoreSlim` silent-refresh concurrency lock.
- NFR targets: `95%` page loads `< 2 s`, API `< 500 ms`, reports `< 10 s`; WCAG 2.1 AA; `360–1920 px`; unit test coverage `>= 70%` for business logic.
- `CMS.Web` never references `CMS.DataAccess`; UI follows `DESIGN.md` only (`D-01`: never mix Bootstrap and Tailwind on the same page).
- Attendance alert threshold default `75%` (`<= 15 min` alert SLA); admission document upload limit `PDF/JPG <= 2 MB` (magic-byte + AV check).

---

## Review Focus (High-Risk Edge-Case Pinning Tests)

1. **Duplicate Payment-Gateway Webhook:** Replayed callback for the same transaction creates exactly one receipt (`PaymentWebhookEvents` + `IdempotencyKeys`, Phase 6 / `T5.4`).
2. **Duplicate Attendance Session:** Saving attendance twice for the same section/period/date returns `409 Conflict`, never a duplicate session (Phase 5 / `T4.5`).
3. **Marks Validation & Locking:** Marks `> max`, absent/malpractice students (`IsMalpractice`), and edits after lock are blocked (Phase 6 / `T5.7`).
4. **IDOR Prevention:** Student or parent requesting another student's ID returns `403 Forbidden` across every portal/academic/fee endpoint (Phase 4 / `T1.3` + `F1`–`F14`).
5. **Promotion & Hall-Ticket Eligibility:** Unpaid dues, detained status, or backlogs enforce eligibility holds and produce exception reports (Phases 4 & 6 / `T3.8`, `T5.6`).
6. **Payment Redirect Cookie & Refresh Race `[Production-Grade Upgrade]`:** Cross-site payment gateway return preserves `SameSite=Lax` MVC session cookie, and parallel dashboard AJAX calls serialize silent refresh via `SemaphoreSlim` without revoking the refresh family (Phase 3–4 / `T0.5`, `T1.4`).

*Reminder: Verify every task with a build and test run before checking its box.*

---

## 31-Week Hybrid Delivery Schedule, Milestones (`M1`–`M7`) & Team RACI `[Baseline: CMS-PRD-BRD-001 v1.0 §16]`

Delivery follows a hybrid model: Waterfall-style Requirements and Design baselines (`W1–W7`), followed by 7 Agile two-week sprints (`W8–W21`) delivering vertical technical slices (`Slice 0`–`Slice 7`), parallel Data Migration (`W18–W25`), SIT/Performance/VAPT (`W22–W24`), UAT (`W25–W26`), Training & Go-Live (`W27`), and Hypercare (`W28–W31`).

### Phase Reconciliation Map (`P1`–`P12` ↔ Vertical Technical Slices)

| PDF §16 Phase | Weeks | Duration | Milestone | Mapped Technical Slice(s) | Primary Scope & Deliverables |
|---|---|---|---|---|---|
| **Phase 1: Initiation** | `W1` | 1w | — | Governance Initiation | Charter, Stakeholder Register (`GOVERNANCE_RISK_CHANGE.md`), kick-off, tooling baseline |
| **Phase 2: Requirements** | `W2–W4` | 3w | **M1** (End W4) | Requirements + Risk Early Starts | Discovery workshops, `PRD.md`, `FEATURES.md`, `TRACEABILITY_MATRIX.md` baseline, **W2 PG KYC (`R-05`)**, **W2 SMS DLT**, **W3 COE grading workshop (`R-04`)**, **W2–W4 legacy data profiling (`R-02`)**, Business Owner sign-off |
| **Phase 3: Design** | `W5–W7` | 3w | **M2** (End W7) | **Slice 0: Foundation (`T0.1`–`T0.6`, started W6–W7)** | `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, `DESIGN.md` wireframes & `D-01`, `SYSTEM_DESIGN.md`, runnable solution + CI + SSDT baseline (`T0.1`–`T0.6`) |
| **Phase 4: Sprint 1–2** | `W8–W11` | 4w | — | **Slice 1 (`T1.*`), Slice 2 (`T2.*`), Slice 3 (`T3.*`)** | Auth/RBAC (`FR-AUTH-01..06`, `IPaymentGateway` stub from `T0.2`), Masters (`FR-MST-01..04`, `05` if capacity), Admissions (`FR-ADM-01..06`), SIS (`FR-STU-01..04`) |
| **Phase 5: Sprint 3–4** | `W12–W15` | 4w | **M3** (End W15) | **Slice 4 (`T4.*`)** | Faculty/Leave (`FR-FAC-01..03`), Timetable (`FR-TT-01..03`), Attendance TVP + `<75%` `<=15m` alert (`FR-ATT-01..05`), Notices & Outbox (`FR-COM-01..02`); Core modules demo |
| **Phase 6: Sprint 5–6** | `W16–W19` | 4w | — | **Slice 5 (`T5.*`)** + PG Sandbox | Exams/Hall Tickets/Marks TVP/SGPA-CGPA/Results (`FR-EXM-01..04, 06, 07`), Fees/Demands/Concessions/Counter/PG Webhook/Tally (`FR-FEE-01..06, 08`); **Data Migration Mock #1 starts W18** |
| **Phase 7: Sprint 7** | `W20–W21` | 2w | **M4** (End W21) | **Slice 6 (`T6.*`) + Slice 7 (`T7.*`) + All `Should`/`Could` FRs** | Library (`FR-LIB-01..04`), Hostel (`FR-HST-01..02`), Transport (`FR-TRN-01..02`), Portals (`FR-POR-01..04`), Dashboards/Reports/Audit (`FR-RPT-01..04`), remaining `Should` FRs + capacity-gated `Could` (`FR-FAC-06`, `FR-ATT-06`, `FR-COM-04`), Polly/DLT/PG/University hardening; **Feature Complete** |
| **Phase 8: SIT & Performance** | `W22–W24` | 3w | — | **Slice 8 (`T8.*`)** | Playwright + `postman-cli`/Newman SIT, JMeter `1,500`-VU load tests, OWASP ZAP + independent VAPT, WCAG 2.1 AA + cross-browser (`NFR-06/07`), **DR restore drill (`NFR-08`)** |
| **Phase 9: Data Migration** | `W18–W25` | Parallel | — | **Slice 5 (`T5.10`) + Slice 9 (`T9.1`)** | Cleansing templates, Mock #1 (`W18–W20`), Mock #2 (`W22–W23`), Final Cut-over (`W25`), `100%` count & financial reconciliation (`DATA_MIGRATION.md`), >5-yr read-only archival |
| **Phase 10: UAT** | `W25–W26` | 2w | **M5** (End W26) | **Slice 9 (`T9.2`)** | Business Owner UAT in masked UAT/Staging (`§18.1` scenarios), defect burn-down (`0` Critical/High), **UAT sign-off** |
| **Phase 11: Training & Go-live** | `W27` | 1w | **M6** (W27) | **Slice 9 (`T9.3`) + Slice 10 (`T10.1`)** | User manuals & train-the-trainer, **Operations Handover Gate (`§18`)**, PROD deploy (IIS 10, SQL HA, SSL/WAF, backups, monitoring), cut-over |
| **Phase 12: Hypercare** | `W28–W31` | 4w | **M7** (End W31) | **Slice 10 (`T10.2`)** | 4-week stabilization support, `P1–P4` SLA handover (`OPERATIONS_RUNBOOK.md`), lessons learned, formal project closure |

### Key Milestones (`M1`–`M7`) `[Baseline: CMS-PRD-BRD-001 v1.0 §16.1]`

| Milestone | Target | Exit Criteria |
|---|---|---|
| `M1` — Requirements sign-off | End `W4` | `PRD.md` / `CMS-PRD-BRD-001` v1.0 approved by all business owners (`GOVERNANCE_RISK_CHANGE.md` §2) |
| `M2` — Design sign-off | End `W7` | Architecture, DB design, API contract, wireframes (`D-01`), and Foundation Slice 0 (`T0.1`–`T0.6`) approved |
| `M3` — Core modules demo | End `W15` | Admissions to Attendance flows demonstrated end-to-end |
| `M4` — Feature complete | End `W21` | All `55 Must-have` FRs (plus scheduled Sprint 7 `21 Should` FRs) developed and unit tested (`>= 70%` coverage) |
| `M5` — UAT sign-off | End `W26` | Zero open Critical/High defects; UAT report signed by all business owners |
| `M6` — Go-live | `W27` | Production deployed, `100%` data migrated/reconciled, Operations Handover signed, users trained |
| `M7` — Project closure | End `W31` | 4-week Hypercare complete, lessons learned archived, support SLA handover complete |

### 10-FTE Team & RACI Summary `[Baseline: CMS-PRD-BRD-001 v1.0 §16.2]`

**Team Composition (10 FTE):** `1 PM`, `1 BA`, `1 Solution Architect`, `1 DBA / SQL Developer`, `3 .NET Developers (MVC + API)`, `1 UI Developer`, `2 QA Engineers`.

| Activity | Sponsor | PM | BA | Architect | Dev Team | QA | Business Owners |
|---|---|---|---|---|---|---|---|
| Requirements (`P2`) | **A** | R | R | C | I | C | C |
| Architecture & Design (`P3`) | I | **A** | C | R | C | I | I |
| Development (`P4–P7`) | I | **A** | C | C | R | I | I |
| Testing SIT (`P8`) | I | **A** | C | I | C | R | I |
| UAT (`P10`) | I | **A** | R | I | C | C | R |
| Go-live Decision (`P11`) | **A** | R | C | C | I | C | C |

*(Extended Governance, Migration, VAPT, CCB, and Operations Handover RACI is maintained in `GOVERNANCE_RISK_CHANGE.md` §4.3.)*

---

## Detailed Phase & Task Breakdown (`P1`–`P12`)

### Phase 1 & Phase 2 — Initiation & Requirements (`W1–W4`, Milestone `M1`)

**Definition of Done:** Charter, Stakeholder Register, `PRD.md`, `FEATURES.md`, and `TRACEABILITY_MATRIX.md` signed off; early external/domain risk gates initiated (`R-02`, `R-04`, `R-05`).

- [ ] **T-INIT.1 Project charter, 8-group stakeholder register & kick-off** (`W1`). Files: `GOVERNANCE_RISK_CHANGE.md`. Verify: Kick-off minutes and stakeholder cadence ratified.
- [ ] **T-REQ.1 Discovery workshops & `PRD.md` / `TRACEABILITY_MATRIX.md` baseline** (`W2–W4`). Verify: All 79 FRs (`55 M / 21 S / 3 C`) and `NFR-01..12` signed off (`M1`).
- [ ] **T-REQ.2 Early Risk Checkpoint — Payment Gateway KYC (`R-05`, `OD-02`)** (`W2`). Verify: Merchant KYC submitted and gateway vendor selected by End `W4`.
- [ ] **T-REQ.3 Early Risk Checkpoint — SMS Provider & TRAI DLT Registration (`OD-04`)** (`W2`). Verify: Entity ID and templates submitted ahead of `W7`.
- [ ] **T-REQ.4 Early Risk Checkpoint — COE Grading Regulation Workshop (`R-04`, `OD-03`)** (`W3`). Verify: Signed SGPA/CGPA specification and golden sample dataset delivered by End `W4`.
- [ ] **T-REQ.5 Early Risk Checkpoint — Legacy Data Profiling & Cleansing Templates (`R-02`)** (`W2–W4`). Verify: Excel/CSV migration templates issued to Registrar & Finance (`DATA_MIGRATION.md`).

### Phase 3 — Design & Technical Foundation (`W5–W7`, Milestone `M2` — Includes Slice 0 `T0.1`–`T0.6`)

**Definition of Done:** Architecture, DB schema, API contract, and `D-01` wireframes signed off (`M2`); solution compiles via dual toolchain (`dotnet` + `msbuild`), empty MVC page calls API `/health/live` through `ApiClient`, SSDT DB publishes, CI green.

- [ ] **T-DES.1 Finalize `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, `SYSTEM_DESIGN.md` & `AUTH_SECURITY.md`** (`W5–W7`). Verify: Zero unresolved conflicts across specs.
- [ ] **T-DES.2 Approve module wireframes & Decision `D-01` (`Bootstrap 5.3.9` primary / `Tailwind CSS 4.3.5` public admissions only)** (`W5–W7`). Files: `DESIGN.md`. Verify: Business owner wireframe sign-off.
- [ ] **T0.1 Create 7-project baseline solution** (`CMS.Web`, `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Models`, `CMS.Database`, and `CMS.Tests` logically organized as `tests/CMS.Tests.Unit`, `tests/CMS.Tests.Integration`, `tests/CMS.Tests.E2E`). Files: `CMS.sln`, `.csproj`/`.sqlproj` files. Verify: `dotnet build` succeeds for `.NET 10` projects AND `msbuild src/CMS.Web/CMS.Web.csproj /t:Restore;Build` succeeds for `.NET Framework 4.8.1`; dependency boundaries enforced (`CMS.Web` has zero ref to `CMS.DataAccess`). *Depends: T-DES.1*
- [ ] **T0.2 Common API plumbing & Foundation abstractions** — `ApiResponse<T>`, RFC 7807 `ExceptionMiddleware`, `CorrelationIdMiddleware`, `Serilog 4.4.1`, `Swashbuckle 11.0.1` + `Scalar 2.16.20` (non-prod only), restricted CORS, `/health/live`, `/health/ready`, plus **`IPaymentGateway` & `INotificationSender` interfaces with `Fake` stubs** (eliminating backward dependency from Slice 3). Files: `src/CMS.Api/Middleware/*`, `Program.cs`, `src/CMS.Models/ApiResponse.cs`. Verify: Forced exception returns standard envelope + `traceId`. *Depends: T0.1*
- [ ] **T0.3 `SqlHelper`, `StoredProcedures` constants & TVP builder** (`Microsoft.Data.SqlClient 8.0.0`, `ExecuteReaderAsync`, `ExecuteNonQueryAsync`, output params, `using` blocks). Files: `src/CMS.DataAccess/Core/*`. Verify: Unit/integration check against `usp_SYS_Ping`. *Depends: T0.1*
- [ ] **T0.4 SSDT `CMS.Database` baseline** — user-defined types, `AuditLog`, `IdempotencyKeys`, `InstitutionProfile`, `usp_SYS_Ping`, `cms_app` `EXECUTE`-only post-deploy script. Verify: `msbuild src/CMS.Database/CMS.Database.sqlproj` builds DACPAC and `sqlpackage /Action:Publish` succeeds on local SQL Server 2025/2022. *Depends: T0.1*
- [ ] **T0.5 MVC shell** — `_Layout`, navbar, permission-filtered sidebar, `~/Content/theme.css` from `DESIGN.md`, `ApiClient` (with `HttpOnly`/`Secure`/`SameSite=Lax` auth cookie & `SemaphoreSlim` refresh lock), custom error pages. Verify: Renders cleanly at `360 px` and `1920 px`; calls `/health/live`. *Depends: T0.2, T-DES.2*
- [ ] **T0.6 CI pipeline** — dual `dotnet` + `msbuild` build, unit tests, DACPAC build, and OWASP ZAP `2.17.1` smoke stage. Verify: Pipeline passes on clean branch. *Depends: T0.1–T0.4*

### Phase 4 — Sprint 1–2: Auth/RBAC, Masters, Admissions & SIS (`W8–W11`)

#### Slice 1 — Auth & RBAC (`FR-AUTH-01..06 [M]; FR-AUTH-07..08 [S]`)
**DoD:** Users log in, rotate refresh tokens, log out, reset passwords, enforce RBAC/IDOR checks, lock after 5 failures; `(S)` OTP/session controls scoped for Sprint 1–2 or Sprint 7.

- [ ] **T1.1 Security tables & SPs** (`Users, Roles, Permissions, UserRoles, RolePermissions, RefreshTokens, LoginAudit, PasswordResetTokens, UserOtps`; `usp_AUTH_User_ValidateLogin`, etc.). Verify: SP tests pass; 11 roles and permissions seeded. *Depends: T0.4*
- [ ] **T1.2 Login/refresh/logout API** with `PBKDF2-HMAC-SHA256 (>= 600,000 iterations)`, lockout (`423 Locked` after 5 failures), refresh-token rotation + reuse-family revocation, compact JWT Role IDs + `SecurityStamp`. Verify: 5 wrong passwords → `423`; reused refresh token → entire family revoked. *Depends: T1.1*
- [ ] **T1.3 Policy-based authorization & record-level ownership helper** (server-side cached permission map). Verify: Student A requesting Student B → `403`. *Depends: T1.2*
- [ ] **T1.4 MVC login flow** — `HttpOnly`/`Secure`/`SameSite=Lax` cookie, `SemaphoreSlim` silent refresh, `[ValidateAntiForgeryToken]`, first-login forced password change, forgot/reset password. Verify: Manual + Playwright `1.65.1` login & concurrent-refresh test pass. *Depends: T1.2, T0.5*
- [ ] **T1.5 User & role admin screens** (Super Admin: create/edit/deactivate/unlock/reset). Verify: Create user → login works → deactivate → login blocked. *Depends: T1.3, T1.4*
- [ ] **T1.6 Audit logging infra & read viewer** — SP pattern for `CMS.AuditLog` old/new JSON (strictly insert-only in SPs). Verify: Update emits one `CMS.AuditLog` row. *Depends: T1.1*
- [ ] **T1.7 `[S]` 2FA OTP (`FR-AUTH-07`)** — `UserOtps`, `POST /auth/verify-otp`, `POST /auth/resend-otp` for `Super Admin`, `Accountant`, `Exam Controller` (target Sprint 1–2 if capacity permits, mandatory by Sprint 7 `W20–W21`). Verify: Privileged login requires valid 5-min OTP before full JWT issuance. *Depends: T1.2*
- [ ] **T1.8 `[S]` Login history & logout-all-devices (`FR-AUTH-08`)** — `GET /auth/me`, `/users/{id}/sessions`, revoke all refresh tokens + bump `SecurityStamp`. Verify: Logout-all invalidates active sessions immediately. *Depends: T1.2*

#### Slice 2 — Master Data (`FR-MST-01..04 [M]; FR-MST-05 [S]`)
**DoD:** All masters CRUD with server-side paging and validation; single active academic year enforced.

- [ ] **T2.1 Academic years, semesters, departments, programs** (tables, SPs, API, UI). Verify: Activating a year atomically deactivates the previous year. *Depends: T1.3*
- [ ] **T2.2 Courses, sections, batches** (CRUD, `OFFSET/FETCH` paging). Verify: Duplicate code → `409`. *Depends: T2.1*
- [ ] **T2.3 Grade schemes & details** (configurable; COE-signed regulation seed from `OD-03`). Verify: Non-overlapping grade bands validated; referenced delete → `409`. *Depends: T2.1*
- [ ] **T2.4 Fee heads, holidays, institution profile + logo upload**. Verify: Uploaded logo renders in `_Layout` navbar. *Depends: T2.1*
- [ ] **T2.5 `[S]` Bulk Excel import for masters (`FR-MST-05`)** using `ClosedXML 0.105.1` with downloadable templates, formula-injection sanitization, and row-level validation report (*Release 1.0 scope: build in Sprint 1–2 if capacity permits, otherwise mandatory in Sprint 7 `W20–W21`*). Verify: Invalid rows reported accurately; valid rows committed atomically. *Depends: T2.2*

#### Slice 3 — Admissions & SIS (`FR-ADM-01..06 [M], 07..08 [S]; FR-STU-01..04 [M], 05..06 [S]`)
**DoD:** Online application → immediate `ApplicationNo` (`PaymentPending`) → document upload + fee payment → `Submitted` → scrutiny → merit list → auto-created `Student` (`EnrolmentNo`); students searchable and promotable.

- [ ] **T3.1 Admissions tables, SPs & public application API** (`Applications` incl. `ConsentGivenOn`, `ApplicationDocuments`, `ApplicationStatusHistory`, `Quotas`, `MeritLists`). Verify: `POST /api/v1/admissions/applications` generates `ApplicationNo` immediately in `PaymentPending` state + short-lived signed `applicationToken`; duplicate application → `409`. *Depends: T2.1*
- [ ] **T3.2 Public application form UI** (stepper with `Tailwind CSS 4.3.5` permitted per `D-01`, document upload via `applicationToken`, DPDP consent). Verify: `> 2 MB` or invalid magic-byte file rejected (`400`/`422`). *Depends: T3.1, T0.5*
- [ ] **T3.3 Application fee payment (`FR-ADM-03`)** using Foundation **`IPaymentGateway` stub (`T0.2`)** + `applicationToken`; payment confirmation/webhook moves status `PaymentPending` → `Submitted`. Verify: Webhook idempotency + state transition to `Submitted`. *Depends: T3.1, T0.2*
- [ ] **T3.4 Scrutiny workflow, status history & stage notifications**. Verify: Invalid status transition → `409`. *Depends: T3.3*
- [ ] **T3.5 Merit list generator** (marks %, entrance score, category quota, tie-breakers). Verify: Ranking matches hand-calculated golden sample. *Depends: T3.4*
- [ ] **T3.6 Confirm admission → auto-create `Student` + unique `EnrolmentNo` (`SEQUENCE`) + Guardian + Portal `User`**. Verify: Confirming twice → `409`, zero duplicate student records. *Depends: T3.5*
- [ ] **T3.7 Student search, profile tabs & status lifecycle** (`Active`, `Detained`, `Transferred`, `Dropped`, `Passed-out`). Verify: Paged search responds `< 500 ms` on `10,000` seeded student rows. *Depends: T3.6*
- [ ] **T3.8 Bulk semester promotion with rules & exceptions list**. Verify: Detained/ineligible student excluded and listed in exceptions. *Depends: T3.7*
- [ ] **T3.9 `[S]` Public applicant status tracker & admission analytics (`FR-ADM-07, 08`)** *(Sprint 7 if not pulled into Sprint 2)*. Verify: Tracker displays stage history; analytics match program/category counts. *Depends: T3.4*
- [ ] **T3.10 `[S]` PDF certificates (`QuestPDF 2026.9.2`: ID card, bonafide, TC, character) & Student 360 view (`FR-STU-05, 06`)** *(Sprint 7 if not pulled into Sprint 2)*. Verify: TC issuance clears dues check and sets status `Transferred`; Student 360 aggregates all modules `< 2 s`. *Depends: T3.7*

### Phase 5 — Sprint 3–4: Faculty, Timetable, Attendance & Notices (`W12–W15`, Milestone `M3`)

**Definition of Done:** Faculty mark period attendance from timetable; `< 75%` alerts reach students/parents `<= 15 min`; targeted notices + Outbox run; leave & timetable work cleanly; **M3 Core Modules Demo** passed (`End W15`).

- [ ] **T4.1 Employee profiles, HOD subject allocation & leave workflow** (`Employees`, `Qualifications`, `SubjectAllocations`, `LeaveTypes`, `LeaveApplications`, `LeaveBalances`). Verify: Approval decrements leave balance; overlap rejected; HOD scoped to own department. *Depends: T2.2*
- [ ] **T4.2 Periods, rooms & clash-free timetable builder** (`Periods`, `Rooms`, `TimetableEntries`). Verify: Faculty, room, and section clashes each return `409` with clash type. *Depends: T4.1*
- [ ] **T4.3 Timetable viewers (section/faculty/room) & PDF export**. Verify: Printable PDF matches grid. *Depends: T4.2*
- [ ] **T4.4 Notification Outbox engine** (`MessageTemplates` `UQ(Code, Channel)`, `Notifications` with `DedupeKey` & retry fields, in-app bell, email/`MailKit` & SMS/DLT via `INotificationSender`). Verify: Failed send retries with backoff, then marks `Failed`; `DedupeKey` blocks duplicates. *Depends: T0.2*
- [ ] **T4.5 Attendance marking (TVP `usp_ATT_Attendance_SaveBulk`)** from timetable; edit window + HOD approval (`AttendanceEditRequests`). Verify: Duplicate session → `409`; unallocated faculty → `403`. *Depends: T4.2*
- [ ] **T4.6 Attendance % calculation & `< 75%` shortage alert worker** (`AttendanceAlerts`). Verify: `76%` → Marked Absent → `< 75%` → Outbox alert queued & dispatched `<= 15 min` (`§18.1`). *Depends: T4.4, T4.5*
- [ ] **T4.7 Attendance reports & condonation tracking** (`AttendanceCondonations`: daily absentees, monthly register, shortage, condonation PDF/Excel). Verify: Reports `< 10 s` on `10k`-student dataset. *Depends: T4.6*
- [ ] **T4.8 Targeted notices & circulars (`FR-COM-01`)** (`Notices`, `NoticeTargets`). Verify: Only targeted roles/departments/programs/batches see notice. *Depends: T4.4*
- [ ] **T4.9 `[S]` Faculty weekly workload report (`FR-FAC-04`)** *(Sprint 3–4 or Sprint 7)*. Verify: Weekly hours reconcile with `TimetableEntries`. *Depends: T4.2*
- [ ] **T4.10 `[S]` Monthly attendance/leave payroll export (`FR-FAC-05`)** (`IPayrollExporter`, `AccountingExports`). Verify: Export file reconciled against `LeaveApplications` & employee roster. *Depends: T4.1*
- [ ] **T4.11 `[S]` Substitute faculty arrangement (`FR-TT-04`)** (`Substitutions`). Verify: Substitute checked for timetable clashes and approved leave status. *Depends: T4.2*
- [ ] **T4.12 `[S]` Academic events calendar (`FR-COM-03`)** (`Events`). Verify: Events filter by role and academic calendar. *Depends: T4.8*

### Phase 6 — Sprint 5–6: Examinations, Fees & Data Migration Mock #1 (`W16–W19`)

**Definition of Done:** Marks → locked → SGPA/CGPA processed → published; fees demanded → paid online (gateway + webhook) / counter → receipted → Tally exported; hall tickets enforce eligibility; Migration Mock #1 started (`W18`).

- [ ] **T5.1 Exam types, exams, date sheets, rooms & invigilators**. Verify: Schedule clash checks pass. *Depends: T4.2*
- [ ] **T5.2 Fee structures, term demands & concessions** (`StudentFeeDemands` supporting multiple library fines per term). Verify: Demand totals match `FeeStructures`. *Depends: T2.4, T3.6*
- [ ] **T5.3 Counter collection & `SEQUENCE`-numbered PDF receipts (`QuestPDF`)**. Verify: Concurrent payments never collide on `ReceiptNo`. *Depends: T5.2*
- [ ] **T5.4 Payment gateway integration (sandbox) + webhook + idempotency** (`Payments.IdempotencyKey` filtered UQ, `IdempotencyKeys`, `PaymentWebhookEvents`, raw-body HMAC verification). Verify: Duplicate callback → 1 receipt; invalid HMAC → `401`; identical `Idempotency-Key` returns cached `200`/`201`, conflicting payload → `409`/`422`. *Depends: T5.3, T0.2*
- [ ] **T5.5 Late fee rules (`LateFeeRules`), scheduled due reminders (`FeeReminders`), fee reports & Tally XML/Excel export (`AccountingExports`)**. Verify: Totals reconcile `100%` with payments ledger. *Depends: T5.4*
- [ ] **T5.6 Hall tickets with eligibility checks (`dues = 0`, attendance `>= 75%` or approved condonation) + exception report**. Verify: Ineligible students withheld and listed in exception report (`§18.1`). *Depends: T5.1, T4.6, T5.2*
- [ ] **T5.7 Marks entry (TVP), Excel upload (`ClosedXML`), max-marks/`IsMalpractice` validation, lock & HOD approval**. Verify: Edits after lock blocked (`409`); unknown student in Excel rejected. *Depends: T5.6*
- [ ] **T5.8 Result processing engine (`usp_EXM_Result_Process`: grades, `SGPA`/`CGPA`, backlogs)** validated against COE golden dataset (`OD-03`). Verify: `100%` match against hand-computed COE sample records (`§18.1`). *Depends: T5.7, T2.3*
- [ ] **T5.9 Result publishing with Exam Controller approval + PDF grade card + student/parent view**. Verify: Unpublished results hidden (`403`/`404`). *Depends: T5.8*
- [ ] **T5.10 Start Parallel Data Migration Mock #1 (`W18–W20`)**. Verify: Cleansing templates validated and staging reconciliation script run (`DATA_MIGRATION.md`). *Depends: T3.6, T5.2*
- [ ] **T5.11 `[S]` Moderation & re-evaluation workflow (`FR-EXM-05`)** (`Revaluations`). Verify: Audited change triggers deterministic recalculation of `Results`. *Depends: T5.8*
- [ ] **T5.12 `[S]` Result analytics (`FR-EXM-08`: pass %, toppers, subject-wise performance)**. Verify: Aggregates match `Results` `100%`. *Depends: T5.9*
- [ ] **T5.13 `[S]` Fee refunds & cancellations with approval (`FR-FEE-07`)** (`Refunds`, immutable reversal ledger). Verify: Settled payment rows remain immutable; refund reflected in outstanding/net collection reports. *Depends: T5.4*

### Phase 7 — Sprint 7: Library, Hostel, Transport, Portals, Dashboards, `Should`/`Could` & Hardening (`W20–W21`, Milestone `M4`)

**Definition of Done:** **Milestone `M4` Feature Complete** — all `55 Must` FRs and scheduled `21 Should` FRs developed and unit tested (`>= 70%` business logic coverage); all external adapters hardened with Polly resilience policies.

- [ ] **T6.1 Library catalogue, issue/return/renew & fines linked to `StudentFeeDemands` (`FR-LIB-01..03`)**. Verify: Overdue/lost fines appear in portal dues; multiple fines per term permitted. *Depends: T5.2*
- [ ] **T6.2a `[S]` Hostel blocks, rooms, bed capacity, allocation/vacate & hostel/mess fee linkage (`FR-HST-01, 02`)**. Verify: Concurrent allocation respects bed capacity (`ROWVERSION`); duplicate active allocation blocked (`409`); fees auto-posted to `StudentFeeDemands`. *Depends: T5.2*
- [ ] **T6.2b `[S]` Transport routes, stops, vehicles, drivers, student route assignment & fee linkage (`FR-TRN-01, 02`)**. Verify: Vehicle capacity and duplicate active route check enforced; route fees auto-posted to `StudentFeeDemands`. *Depends: T5.2*
- [ ] **T6.3 Student & Parent portal (`FR-POR-01..03`: dashboard, downloads, multi-ward switch)**. Verify: Parent sees only linked wards; forged `studentId` returns `403`. *Depends: T4.6, T5.9, T5.4*
- [ ] **T6.4 Role dashboards (`Chart.js 4.6.2`) & standard PDF/Excel reports (`FR-RPT-01, 02`)**. Verify: Dashboards `< 2 s`, reports `< 10 s` on `10k`-student dataset. *Depends: T5.9, T5.5*
- [ ] **T6.5 `[S]` Audit log viewer polish (`FR-RPT-04`) & NAAC/AICTE/University regulatory templates (`FR-RPT-03`)**. Verify: Regulatory exports match prescribed templates (`< 1 day` compilation target `BO-06`). *Depends: T1.6, T6.4*
- [ ] **T6.6 Cross-module regression pass** against every `FEATURES.md` acceptance checklist and `TRACEABILITY_MATRIX.md`.
- [ ] **T6.7 `[S]` Library OPAC search & FIFO book reservations (`FR-LIB-04`)** (`Reservations`). Verify: Reserved copy blocks renewal and notifies next member in queue. *Depends: T6.1*
- [ ] **T6.8 `[S]` Portal profile update requests with Registrar approval (`FR-POR-04`)** (`ProfileUpdateRequests`). Verify: Unapproved request does not alter `Students`; approval emits `AuditLog`. *Depends: T6.3*
- [ ] **T6.9 `[C]` Capacity-gated Could FRs (`FR-FAC-06`, `FR-ATT-06`, `FR-COM-04`)** — Anonymous student feedback on faculty (`FacultyFeedback`), biometric staff attendance sync (`EmployeeAttendance`, `BiometricSyncLogs`), grievance/helpdesk tickets (`Grievances`). Verify: Executed in Sprint 7 only if `M4` Must/Should schedule remains green. *Depends: T4.1, T4.8*
- [ ] **T7.1 Replace `Fake` stubs with live/sandbox Payment Gateway, SMS (DLT), and Email (`MailKit`) providers (`INTEGRATIONS.md`)**. Verify: End-to-end sandbox webhook and DLT SMS dispatch succeed. *Depends: T4.4, T5.4*
- [ ] **T7.2 Polly resilience policies (timeouts, exponential retry, circuit breaker) & operational fallbacks** (counter fee collection, email-only when SMS down). Verify: Simulated gateway timeout triggers fallback without unhandled `500`. *Depends: T7.1*
- [ ] **T7.3 University portal export files (`FR-RPT-03`) & final `Should` integration verification**. Verify: Prescribed export files validate cleanly. *Depends: T6.5*

### Phase 8 & Phase 9 — SIT, Performance, VAPT & Data Migration (`W18–W25`)

**Definition of Done:** All `NFR-01..12` verified; `0` Critical/High SIT defects or VAPT vulnerabilities; DR restore drill passed (`RPO <= 1 h, RTO <= 4 h`); `100%` record-count and financial reconciliation complete.

- [ ] **T8.1 End-to-end SIT & API regression suite** (`Microsoft.Playwright 1.65.1` + `postman-cli 1.94.0` / `newman 6.2.3`). Verify: All `79` FRs / `TC-*` mapped in `TRACEABILITY_MATRIX.md` pass. *Depends: M4*
- [ ] **T8.2 Load testing (`Apache JMeter 5.6.3`: `1,500` concurrent users; result publication + fee deadline scenarios) & SP/index tuning**. Verify: `NFR-01` & `NFR-02` met (`p95 < 500 ms` API, `< 2 s` pages, `< 10 s` reports). *Depends: T8.1*
- [ ] **T8.3 Security testing (`OWASP ZAP 2.17.1` in CI + independent third-party VAPT) & remediation**. Verify: `0` open Critical/High vulnerabilities. *Depends: T8.1*
- [ ] **T8.4 Accessibility (`WCAG 2.1 AA` / `axe-core`) & cross-browser pass** (latest 2 versions Chrome, Edge, Firefox, Safari). Verify: Zero critical `axe-core` failures. *Depends: T8.1*
- [ ] **T8.5 Backup & DR Restore Drill (`NFR-08`)** in Staging/UAT. Verify: Full + hourly log backup restore achieves `RPO <= 1 h` and `RTO <= 4 h`. *Depends: T8.1*
- [ ] **T9.1 Data Migration Mock #2 (`W22–W23`), Final Migration (`W25`), >5-yr read-only archival (`§4.2`) & 100% Reconciliation (`DATA_MIGRATION.md`)**. Verify: `100%` student/staff counts and fee ledger totals match source; Business Owners sign reconciliation report. *Depends: T5.10*

### Phase 10, 11 & 12 — UAT, Training, Go-Live & Hypercare (`W25–W31`, Milestones `M5`, `M6`, `M7`)

- [ ] **T9.2 Business Owner UAT (`W25–W26`, Milestone `M5`)** in masked UAT/Staging executing all `§18.1` Given/When/Then scenarios. Verify: Zero open Critical/High defects; formal `M5` UAT sign-off signed by all business owners. *Depends: T8.1–T8.5, T9.1*
- [ ] **T9.3 Role-based user manuals & train-the-trainer workshops (`W27`)**. Verify: All 11 role manuals published and department champions trained (`R-03`). *Depends: T9.2*
- [ ] **T11.2 Operations Handover Gate (`W27`, `§18`)** — Deployment guide, backup/DR runbook, monitoring/alerting rules, and `P1–P4` support SLAs signed off by IT Dept / Support Team (`OPERATIONS_RUNBOOK.md`). Verify: Support runbook walkthrough passed. *Depends: T8.5, T9.2*
- [ ] **T10.1 Production Deployment & Cut-over (`W27`, Milestone `M6`)** — IIS 10 separate app pools (`CMS.Web` `.NET Fx 4.8.1` + `CMS.Api` `.NET 10 LTS`), `ASPNETCORE_ENVIRONMENT=Production` (Swagger disabled), SQL Server HA/TDE/backups, TLS 1.2+/WAF, rollback rehearsal, smoke verification. Verify: Health checks (`/health/live`, `/health/ready`) green and smoke flows pass. *Depends: T9.2, T9.3, T11.2*
- [ ] **T10.2 Hypercare & Project Closure (`W28–W31`, Milestone `M7`)** — 4-week daily war-room stabilization, alert threshold tuning, formal transition to post-hypercare `P1–P4` SLAs, lessons learned, `M7` closure sign-off. Verify: Zero unresolved P1/P2 incidents at `W31`. *Depends: T10.1*

---

## Production Environment Promotion Gates `[Production-Grade Upgrade]`

| Gate | Trigger | Automated & Manual Entry Criteria |
|---|---|---|
| `DEV` → `QA/SIT` | Merge to `main` | Dual build (`dotnet` + `msbuild`) green, unit tests `>= 70%` coverage, SSDT DACPAC valid, `OWASP ZAP` baseline scan green |
| `QA/SIT` → `UAT/Staging` | Release candidate tag | Full SIT regression (`Playwright` + `postman-cli`) green, PII masking verified, `JMeter` load test & `DR` drill passed |
| `UAT/Staging` → `PROD` | Go-live window (`W27`) | `M5` UAT sign-off, `0` Critical/High defects & VAPT findings, `100%` migration reconciliation, pre-cutover DB backup snapshot, CCB/PM/Sponsor approval |

---

## Open Decisions Governance (Bound to Milestones)

| Decision | Owner | Target Gate | Blocked Scope & Alignment |
|---|---|---|---|
| `D-01` (`OD-01`) UI Framework (`Bootstrap 5.3.9` primary / `Tailwind 4.3.5` public admissions only) | **Solution Architect** | `M1` (`End W4`) / `M2` (`End W7`) | `T-DES.2`, `T0.5`, `T3.2` (`DESIGN.md`) |
| `OD-02` Payment Gateway (`Razorpay` / `PayU` / `CCAvenue`) | **Finance Controller & PM** | `M1` (`End W4`); KYC `W2` | `T-REQ.2`, `T5.4`, `T7.1` (`INTEGRATIONS.md`) |
| `OD-03` University Grading Regulations & Golden Test Dataset | **Controller of Examinations & BA** | `M1` (`End W4`); workshop `W3` | `T-REQ.4`, `T2.3`, `T5.8` (`TESTING.md`) |
| `OD-04` SMS Provider & TRAI DLT Registration | **IT Head & Registrar** | `M1` (`End W4`) / `M2` (`End W7`) | `T-REQ.3`, `T4.4`, `T7.1` |
| `OD-05` Hosting Topology (On-Prem IIS 10 + SQL 2025/2022 vs. Azure) | **IT Head / Architect & Sponsor** | `M2` (`End W7`) | `QA/SIT`, `UAT`, `PROD` (`OPERATIONS_RUNBOOK.md`) |
| `OD-06` Release 1.0 `Should` Scope Priority Order (`21 Should FRs`) | **Project Sponsor & Business Owners** | `M1` (`End W4`) | Phase 7 / Sprint 7 (`W20–W21`) |

---

## Task Execution Template `[Production-Grade Upgrade]`

Every engineering task executed from this plan should follow:
**Files:** exact repo paths (`<repo-root>/src/...`) · **Interfaces:** exact SP/API signatures · **Steps:** 1) write failing test (`CMS.Tests.*`) → 2) run & confirm failure → 3) implement minimal SP/API/MVC code → 4) run build (`dotnet` + `msbuild` where applicable) & tests → pass → 5) update `FEATURES.md` checkboxes & commit with PR evidence.

## Self-Review Notes

- Every FR across all 14 PDF §7 modules (`55 Must + 21 Should + 3 Could = 79 FRs`) maps cleanly to Phases `P4`–`P7`: `AUTH/MST/ADM/STU` → `P4`, `FAC/TT/ATT/COM` → `P5`, `EXM/FEE` → `P6`, `LIB/HST/TRN/POR/RPT` + remaining `Should`/`Could` + Hardening → `P7`.
- Leaf tasks sized to ~1–2 hours when decomposed; complex engines (`T5.8`, `T5.4`, `T4.5`) split into SP, Service, API, and MVC sub-tasks before coding.
- Verified fix: `T0.5` MVC shell (replacing earlier typo) and `T3.3` Foundation `IPaymentGateway` dependency (eliminating circular dependency on `P7`).

---

## Multi-Tenant SaaS Transformation Roadmap `[Multi-Tenant Upgrade — Active Execution Plan]`

> **Target Product Topology:**
> - **1 Shared Backend API (`CMS.Api` + `CMS.Business` + `CMS.DataAccess` + `CMS.Models` + `DB/`)** serving two independent frontends.
> - **College & Users Frontend (`CMS.Web`, inside this repo):** Public SaaS Landing Page (with 3 section scroll animations) + Subscription Plans & Purchase/Onboarding Request Form (`yourcms.com`), plus per-college Admin Dashboard and 10 Role Dashboards (`{slug}.yourcms.com`).
> - **Platform SuperAdmin Frontend (Separate External Project/Repo, `admin.yourcms.com`):** Consumes `/api/v1/platform/*` on the shared `CMS.Api` to view all colleges & their activities, review purchase/payment requests, approve & provision College Admin credentials, manage plans, and suspend/renew tenants.
> - **Execution Strategy:** **DB first (`MT-1`) → Shared Backend & Auth Split (`MT-2`) → Backend Verification Gate (`MT-3`) → College UI (`MT-4`) → External SuperAdmin UI (`MT-5`) → Hosting & E2E (`MT-6`).**

### Multi-Tenant High-Risk Edge-Case Pinning Tests

1. **Cross-Tenant Data Isolation:** College A's JWT or forged `TenantId`/header querying College B's student, fee, or exam IDs is blocked by both `@TenantId` filtering and SQL Server RLS (`403`/`404`).
2. **Scoped Uniqueness & Per-Tenant Sequences:** Two colleges can both activate `2026-27`, create department `CSE` / course `CS101` / user `admin`, and generate independent `ReceiptNo`/`ApplicationNo`/`EnrolmentNo` sequences without colliding.
3. **Platform vs. Tenant Privilege Boundary:** A College Admin (`CA`/`SA`) JWT calling `/api/v1/platform/*` receives `403 Forbidden`; a Platform SuperAdmin (`PSA`) token is rejected by tenant-scoped endpoints unless using explicit platform monitoring endpoints.
4. **Atomic College Provisioning:** Approving an onboarding request executes `usp_PLT_Onboarding_ApproveAndProvision` once—atomically creating `Tenants`, `TenantSubscriptions`, `InstitutionProfile`, default roles/permissions, `CBCS-10PT` grade scheme, initial `AcademicYear`, and the College Admin account (`MustChangePassword = 1`). Duplicate approval returns `409 Conflict`.
5. **Suspended / Expired Tenant Lockout:** Suspending a college in Platform SuperAdmin blocks logins and API calls for that college immediately without impacting any other tenant.

### Phase Breakdown (`MT-0` – `MT-6`)

#### Phase `MT-0` — Git Sync & Clean Baseline
- [x] **MT-0.1 Pull/merge `anb` branch (`fe03259`), push baseline, and verify `dotnet test --solution CMS.slnx` passes (`29/29`).**

#### Phase `MT-1` — Multi-Tenant Database Foundation (`DB/`)
**Definition of Done:** All `DB/` scripts run idempotently on SQL Server; `TenantId` + scoped unique indexes + RLS + `TenantSequences` + `CMS_Procedures_plt.sql` deployed and verified with multi-tenant seed data.

- [x] **MT-1.1 Platform, Billing & Sequence Tables (`DB/CMS_tables.sql`):** Add `CMS.Plans`, `CMS.TenantOnboardingRequests`, `CMS.Tenants`, `CMS.TenantSubscriptions`, `CMS.TenantInvoices`, `CMS.TenantSequences`, `CMS.TenantIntegrations`, and `CMS.PlatformUsers`.
- [x] **MT-1.2 Add `TenantId` Across All Domain Tables (`DB/CMS_tables.sql`):** Add `TenantId INT NOT NULL FK -> CMS.Tenants(TenantId)` to all tenant-owned tables (including `Users`, `Roles`, `AuditLog`, `LoginAudit`, `Notifications`, `InstitutionProfile`, `AcademicYears`, `Students`, etc.).
- [x] **MT-1.3 Scope Unique Indexes & Replace Global Sequences (`DB/CMS_tables.sql`):** Convert global unique indexes (`UX_AcademicYears_SingleActive`, `UX_Users_UserName`, `UX_Users_Email`, `UX_Roles_RoleCode`, `UX_Departments_Code`, `UX_Programs_Code`, `UX_Courses_Code`, `UX_GradeSchemes_Code`, `UX_Students_EnrolmentNo`, `UX_Applications_No`, `UX_Payments_ReceiptNo`, etc.) to `(TenantId, ...)`; replace global `CMS.Seq_*` usage with `CMS.TenantSequences` (`UPDLOCK, HOLDLOCK` per tenant).
- [x] **MT-1.4 SQL Server Row-Level Security (`DB/CMS_tables.sql`):** Create `CMS.fn_TenantAccessPredicate(@TenantId)` and `CMS.TenantIsolationPolicy` reading `SESSION_CONTEXT(N'TenantId')` and `SESSION_CONTEXT(N'IsPlatformContext')` for defense-in-depth.
- [x] **MT-1.5 Platform Stored Procedures (`DB/CMS_Procedures_plt.sql`):** Implement `usp_PLT_Plan_CRUD`, `usp_PLT_Onboarding_Submit`, `usp_PLT_Onboarding_ApproveAndProvision`, `usp_PLT_Tenant_ListAndActivity`, `usp_PLT_Tenant_UpdateStatus`, `usp_PLT_Dashboard_Overview`, and `usp_PLT_User_ValidateLogin`.
- [x] **MT-1.6 Refactor Existing 13 Procedure Files (`DB/CMS_Procedures_*.sql`):** Add `@TenantId INT` to every tenant-scoped SP, filter all reads/writes by `TenantId`, write `TenantId` on inserts, and switch numbering calls to `CMS.TenantSequences`.
- [x] **MT-1.7 Multi-Tenant Seed Data (`DB/CMS_sample_data.sql`):** Seed SaaS `Plans` (Starter/Growth/Enterprise), default `PlatformUsers` superadmin, and sample `TenantId = 1` + `TenantId = 2` for isolation testing.

#### Phase `MT-2` — Shared Backend API Split (`CMS.Models`, `CMS.DataAccess`, `CMS.Business`, `CMS.Api`)
**Definition of Done:** `CMS.Api` cleanly separates `/api/v1/public/*`, `/api/v1/*` (tenant-scoped), and `/api/v1/platform/*` (SuperAdmin-scoped), compiles and passes unit + API isolation tests.

- [x] **MT-2.1 Shared Contracts (`CMS.Models`):** Added `ITenantContext`/`TenantContext`, `Platform/*` DTOs (`PlatformUserDto`, `SubscriptionPlanDto`, `TenantResolutionDto`, `TenantSummaryDto`, `OnboardingRequestDto`, `PlatformDashboardDto`, request/response contracts), and `TenantId`/`TenantSlug`/`CollegeCode`/`IsPlatformAdmin` to Auth & Notification DTOs.
- [x] **MT-2.2 Tenant-Aware ADO.NET Layer (`CMS.DataAccess`):** Injected `ITenantContext` into `SqlHelper.cs` (`sp_set_session_context` via `CommandType.StoredProcedure` per opened connection); added `PlatformRepository.cs` + `StoredProcedures.cs` constants; updated `AuthRepository.cs` & `AttendanceRepository.cs` for `TenantId`.
- [x] **MT-2.3 Auth Split & Provisioning (`CMS.Business`):** Implemented `PlatformService.cs`; updated `JwtTokenService.cs` & `AuthService.cs` for `PlatformAdmin` (`PSA`, `scope="platform"`) vs. `TenantUser` (`tid`, `tslug`, `scope="tenant"`) tokens + `CollegeCode`/active/expiry verification; switched `SqlHelper` to `Scoped`; updated `NotificationOutboxWorker.cs` to `SetPlatformMode()`. *(Note: per-tenant quota enforcement guards inside academic/fee create flows and future `IFileStorage` path scoping (`uploads/t-{tenantId}/...`) will attach directly to `ITenantContext` when file upload adapters are added.)*
- [x] **MT-2.4 Tenant Middleware, Platform Controller & Dual CORS (`CMS.Api`):** Added `TenantResolutionMiddleware` (JWT `tid`/`scope` for authenticated calls; `X-Tenant-Slug`, `X-College-Code`, query, or host subdomain for public/tenant calls; blocks suspended/expired tenants), `PlatformController` (`[Authorize(Policy = "PlatformAdmin")]` + `[AllowAnonymous]` onboarding/plans routes), and `Program.cs` `OnTokenValidated` + `PlatformAdmin`/`TenantUser` policies + `Cors:AllowedOrigins`.

#### Phase `MT-3` — Backend Verification Gate (Before Touching Any UI) *(Completed & Verified)*
- [x] **MT-3.1 API & Isolation Verification:** `dotnet build CMS.slnx` (`0` warnings/errors) & `dotnet test --solution CMS.slnx` (`32/32` passing) + live `CMS.Api` + local SQL Server `CMS` E2E verification confirmed: (a) cross-tenant isolation & scoped uniqueness (College B cannot read College A rows `404` and independently creates `CSE`), (b) College user calling `/api/v1/platform/*` returns `403`, (c) `Submit Onboarding → Approve & Provision → College Admin Login` succeeds and duplicate approval returns `409 Conflict`, (d) suspending a tenant immediately blocks both new logins and already-issued active JWT calls (`403 TENANT_INACTIVE`) while leaving other tenants unaffected, and (e) Day 1–4 Tenant 1 (`academixone`) modules + portal/admin dashboards pass under `@TenantId = 1`.
- [x] **MT-3.2 Freeze `/api/v1` Contracts & Package `CMS.Models`:** Backend `/api/v1/public/*`, `/api/v1/*`, and `/api/v1/platform/*` routes and shared DTO contracts in `src/CMS.Models` verified stable and ready for `MT-4` (`CMS.Web`) and `MT-5` (external SuperAdmin UI).

#### Phase `MT-4` — College & Users UI (`CMS.Web`) *(Next Up)*
- [ ] **MT-4.1 SaaS Landing, Plans & Onboarding Request (`CMS.Web` Root Domain):** Update `Home/Index.cshtml` with finalized theme (`Indigo & Warm Amber` / `Electric Indigo & Mint`), the 3 landing-only scroll animations (`CMS_THEME_AND_ANIMATIONS.md`), Pricing Plans view, and Purchase/Onboarding Request + Status Tracker (`OnboardingController`).
- [ ] **MT-4.2 Tenant-Aware Login, College Admin Dashboard & Role Portals (`CMS.Web` `{slug}.yourcms.com`):** Load `InstitutionProfile` branding dynamically per `TenantId`; separate College Admin Dashboard (`Students`, `Employees`, `Teachers`, `Exams`, `Fees`, `Users`, `Roles`, `Plan Usage`) from the 10 sub-role dashboards.

#### Phase `MT-5` — Separate External SuperAdmin UI Project (New Repo/Project)
- [ ] **MT-5.1 Create External SuperAdmin MVC Project:** Reference `CMS.Models` and connect strictly to `CMS.Api` (`/api/v1/platform/*`).
- [ ] **MT-5.2 SuperAdmin Modules:** Build Platform Login (+ 2FA), Cross-College KPI & Activity Monitor, Purchase Request & Payment Approval Queue (creates College Admin credentials), Plans CRUD, and Suspend/Renew controls.

#### Phase `MT-6` — Integration, Security & Multi-App Hosting
- [ ] **MT-6.1 Hosting & CORS Lockdown:** Deploy `CMS.Api` (`api.yourcms.com`), `CMS.Web` (`yourcms.com` + `*.yourcms.com`), and external SuperAdmin UI (`admin.yourcms.com`) with strict origin policies, TLS, and E2E Playwright/VAPT regression across all 3 units.
