# CMS — Testing & Quality Assurance Plan

> **Document Location:** `docs/TESTING.md`  
> **Authoritative Sources:** `CMS-PRD-BRD-001` v1.0 (§4.2, §7, §8 `NFR-01`–`NFR-12`, §9.3, §12, §16, §18), `PRD.md`, `FEATURES.md`, `API.md`, `DATABASE.md`, `AUTH_SECURITY.md`, `TRACEABILITY_MATRIX.md`, `OPERATIONS_RUNBOOK.md`, `DATA_MIGRATION.md`, `SETUP.md`  
> **Release Quality Gates:** **100% Must-have RTM coverage** in `TRACEABILITY_MATRIX.md` (plus Sprint 7 Should/Could tracking) · **0 open Critical/High defects** · **NFR-01/02/03/05/08/11/12 verified** · **0 Critical/High VAPT vulnerabilities** · **100% Data Migration count & ledger reconciliation** · **Dual-toolchain verification** (`.NET Framework 4.8.1` `CMS.Web` + `.NET 10 LTS` `CMS.Api`) · **`OPERATIONS_RUNBOOK.md` handover readiness**  
> **Labeling Convention:** `[Baseline: CMS-PRD-BRD-001 v1.0]` denotes PDF baseline requirements; `[Production-Grade Upgrade]` denotes December 2026 verified GA tool versions and hardened QA gates.

---

## 1. Test Tools & Verified Stable Stack

`[Baseline: CMS-PRD-BRD-001 v1.0 §9.2–9.3]` specifies `MSTest/xUnit`, `Moq`, `Selenium/Playwright`, `Postman/Newman`, `JMeter`, `CMS.Tests`, `.NET Framework 4.8` (`CMS.Web`), `.NET 8 (LTS)` (`CMS.Api`/`Business`/`DataAccess`), and `SQL Server 2019/2022`.

`[Production-Grade Upgrade]` Because `.NET 8 (LTS)` reached **End of Support on `10-Nov-2026`**, all `.NET` Core application and test assemblies standardize on **`.NET 10 LTS` (`10.0.15`, SDK `10.0.404`, supported until `14-Nov-2028`)**, while `CMS.Web` tests target **`.NET Framework 4.8.1`** (`Microsoft.AspNet.Mvc 5.3.0`). Logically, `CMS.Tests` decomposes into four focused test projects under `<repo-root>/tests/`: `CMS.Tests.Unit` (`.NET 10`), `CMS.Tests.Web` (`.NET Framework 4.8.1`), `CMS.Tests.Integration` (`.NET 10` + `SQL Server 2025 CU11`), and `CMS.Tests.E2E` (`.NET 10` + Playwright).

### Verified December 2026 Test Toolchain Matrix (Zero Preview / Beta / RC)

| Layer | Primary / Recommended Tool & Verified Version | Baseline vs. Upgrade & Notes |
|---|---|---|
| **Unit Testing (API / Business / Web)** | **`xunit.v3 4.0.3`** (or **`MSTest.TestFramework 4.5.3`**) + `xunit.runner.visualstudio 4.0.1` + `Microsoft.NET.Test.Sdk 18.12.0` | `[Baseline + Production-Grade Upgrade]` — pinned Dec 2026 GA |
| **Mocking** | **`Moq 4.21.0`** | `[Baseline: CMS-PRD-BRD-001 v1.0 §9.2]` |
| **Fluent Assertions** | **`AwesomeAssertions 9.6.0`** (Apache-2.0) or xUnit built-in assertions | `[Production-Grade Upgrade]` — **License Warning:** Do **not** use `FluentAssertions 8.11.0`, which requires a paid commercial Xceed license for commercial/institutional use; `AwesomeAssertions 9.6.0` is an Apache-2.0 drop-in fork |
| **`CMS.Web` (`.NET Fx 4.8.1`) Runner** | **`msbuild`** + **`vstest.console.exe`** (Visual Studio 2026 `18.12.x` / VS 2022 `17.14.x` Test Platform) | `[Baseline + Production-Grade Upgrade]` — required because `dotnet test` does not build/execute classic `.NET Framework 4.8.1` MVC 5 assemblies alone |
| **DB / Stored Procedure Tests** | **`tSQLt V1.0.8083.3529`** + Integration harness via `Microsoft.Data.SqlClient 8.0.0` against Docker `mcr.microsoft.com/mssql/server:2025-CU11-ubuntu-24.04` (or `:2022-CU28-ubuntu-22.04`) / LocalDB | `[Baseline + Production-Grade Upgrade]` — exercises real `usp_*` SPs, TVPs, `SEQUENCE`, `ROWVERSION`, and `THROW` errors |
| **DB Isolation** | **`Respawn 7.0.0`** (via elevated test-cleanup login) or `TransactionScope` rollback | `[Production-Grade Upgrade]` — dual-credential pattern in §5 |
| **API Integration & Contract** | `WebApplicationFactory<Program>` (`.NET 10.0.15`) + **`Postman 12.x`** + **`postman-cli 1.94.0`** (or **`newman 6.2.3`** maintenance) | `[Baseline + Production-Grade Upgrade]` |
| **UI / E2E** | **`Microsoft.Playwright 1.65.1`** (primary) / **`Selenium.WebDriver 4.54.0`** (fallback) | `[Baseline + Production-Grade Upgrade]` |
| **Load & Stress** | **`Apache JMeter 5.6.3`** | `[Baseline: CMS-PRD-BRD-001 v1.0 §9.2]` |
| **Security (DAST / VAPT)** | **`OWASP ZAP 2.17.1`** (CI automated DAST) + independent pre-go-live VAPT + `gitleaks` + `dotnet list package --vulnerable` | `[Baseline §12, §17 R-07 + Production-Grade Upgrade]` |
| **Accessibility** | **`axe-core 4.14.1`** (`@axe-core/playwright 4.14.0` / **`Deque.AxeCore.Playwright 4.14.0`**) + manual keyboard/screen-reader pass | `[Baseline NFR-06 + Production-Grade Upgrade]` |
| **Code Coverage** | **`coverlet.collector 8.0.1`** + **`ReportGenerator 5.6.1`** (`dotnet-reportgenerator-globaltool 5.6.1`) | `[Production-Grade Upgrade]` (`NFR-09 >= 70%` business-logic coverage) |

### 1.1 `CMS.Web` (`.NET Framework 4.8.1` / `Microsoft.AspNet.Mvc 5.3.0`) Build & Unit Test Strategy

`WebApplicationFactory<Program>` covers `CMS.Api` (`.NET 10 LTS`) only; `CMS.Web` runs on `.NET Framework 4.8.1` / IIS and must be verified via `msbuild` + `vstest.console.exe` in `CMS.Tests.Web`:

1. **Controller & Action Filter Tests:** Automated reflection guard asserting that **100% of state-changing MVC actions** (`[HttpPost]`, `[HttpPut]`, `[HttpPatch]`, `[HttpDelete]`) carry `[ValidateAntiForgeryToken]` and explicit `[Authorize]`/policy metadata; verify `ModelState` validation and `RedirectToAction`/`ViewResult` contracts.
2. **ViewModel & Culture Helper Tests:** Verify `en-IN` date (`dd-MMM-yyyy`) and currency (`INR` / `₹`) formatting (`NFR-12`), `HtmlSanitizer 11.0.74` / Razor encoding guards, and Excel formula-injection neutralization (`=`, `+`, `-`, `@`).
3. **`ApiClient` DelegatingHandler & Cookie/Refresh Tests:** Mock `HttpMessageHandler` to test `HttpOnly` + `Secure` + `SameSite=Lax` cookie handling, `X-Correlation-Id` header propagation, `401` silent refresh serialization (`SemaphoreSlim` preventing concurrent refresh-token reuse revocation), and friendly fallback views when `CMS.Api` is unavailable (`503`/timeout).

---

## 2. Risk-Prioritized Test Matrix per Layer

| Priority | Area | Layer(s) |
|---|---|---|
| **P0** | Login, lockout (`423`), 2FA OTP, refresh rotation + `SemaphoreSlim` lock, `SameSite=Lax`, RBAC + 4-scope IDOR | `CMS.Tests.Web` + Unit + API + E2E |
| **P0** | Fee payment, `Idempotency-Key` replay/mismatch, webhook HMAC + idempotency, sequential receipts | Unit + API + SP (`tSQLt`) + E2E |
| **P0** | Result processing (SGPA/CGPA, backlogs, moderation) | Unit + SP (`tSQLt`) + Golden CSV |
| **P0** | Attendance bulk TVP save + % calculation + `<75%` alert (`<= 15 min` SLA) | Unit + SP + API + Worker |
| **P0** | Admission `PaymentPending` + `applicationToken` -> `Submitted` -> enrolment creation (`BO-05`) | API + SP + E2E |
| **P0** | **Data Migration Reconciliation (`DATA_MIGRATION.md`)** — 100% record counts, `INR 0.00` ledger parity, >5-yr archive checksums | SQL + PowerShell / xUnit Runner |
| **P1** | Marks entry/lock, hall-ticket eligibility, semester promotion | Unit + API + SP |
| **P1** | Timetable clash detection (faculty/room/section) & leave substitution | Unit + SP + API |
| **P1** | Notices targeting, notification outbox retries & `DedupeKey` | Unit + API + Worker |
| **P1/P2** | Library, **Hostel & Transport (`FR-HST-01/02`, `FR-TRN-01/02`, Sprint 7 Should)** | Unit + API + SP + E2E |
| **P2** | Dashboards, regulatory reports (NAAC/AICTE), PDF (`QuestPDF`) & Excel (`ClosedXML`) automated open/parse verification | API + SP + Unit + E2E |
| **P2** | UI states (loading/empty/error), WCAG 2.1 AA (`axe-core 4.14.1`), responsive (`360–1920 px`), print views | E2E + Manual QA |
| **P0/P1** | **NFR-03/05/08/11/12 & VAPT/DAST** (`/health/*`, DPDP consent & PII log masking, DR restore drill, `dd-MMM-yyyy`/`INR`, ZAP) | Integration + Ops Drill + Security |

---

## 3. Feature-by-Feature Test Case Catalogue (`TRACEABILITY_MATRIX.md` 1:1 Mapped)

Notation: **`TC-<Module>-nn`** mapped 1:1 in **`TRACEABILITY_MATRIX.md`** (100% Must-have coverage required for M4/M5 gates; Should-have and Could-have coverage tracked for Sprint 7).

### F1. Authentication, Authorization & RBAC

| ID | FR / NFR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-AUTH-01` | `FR-AUTH-01/02` (M) | Valid login | Correct credentials | `200 OK`, JWT + refresh token issued, `LoginAudit` success row written |
| `TC-AUTH-02` | `FR-AUTH-01` (M) | Wrong password | Invalid password | `401 Unauthorized` generic message (no user enumeration) |
| `TC-AUTH-03` | `FR-AUTH-05` (M) | Account lockout & unlock | 5 failed attempts then valid password; admin unlock | 6th attempt returns **`423 Locked`** (`ACCOUNT_LOCKED`), `Users.LockoutEndUtc` set; `POST /api/v1/users/{id}/unlock` restores login |
| `TC-AUTH-04` | `FR-AUTH-04` (M) | Force change on first login | Login with `MustChangePassword=1` | Access blocked on business endpoints until password changed |
| `TC-AUTH-05` | `FR-AUTH-02` (M) | Refresh token reuse detection | Replay rotated refresh token twice | 2nd use returns `401` and revokes entire token family |
| `TC-AUTH-06` | `FR-AUTH-03` (M) | RBAC permission check | `Faculty` calls `GET /api/v1/users` | `403 Forbidden` |
| `TC-AUTH-07` | `FR-AUTH-03` (M) | Record-level scope / IDOR | Student A requests Student B `/api/v1/students/{id}` | `403` / `404` |
| `TC-AUTH-08` | `FR-AUTH-02` (M) | Expired JWT | Expired access token | `401 Unauthorized` |
| `TC-AUTH-09` | `FR-AUTH-04` (M) | Forgot/reset password OTP/link | Request reset -> valid OTP/token vs expired (`>15 m`) / reused token | Valid resets password & revokes active refresh tokens; expired/reused returns `400`/`410` |
| `TC-AUTH-10` | `FR-AUTH-07` (S) | Privileged 2FA OTP challenge | Login as `SuperAdmin` / `Accountant` / `ExamController` | `200 { requiresTwoFactor: true, challengeToken }` -> `POST /auth/verify-otp` issues tokens; wrong OTP locks; `resend-otp` enforces cooldown |
| `TC-AUTH-11` | `FR-AUTH-08` (S) | Login history & logout all devices | `GET /auth/sessions`; `POST /auth/logout-all` | Lists IP/timestamp/device; `logout-all` increments `SecurityStamp` & revokes all refresh tokens (`401` on old tokens) |
| `TC-AUTH-12` | `FR-AUTH-02` / `NFR-04` (M) | MVC `SameSite=Lax` & refresh lock | Payment gateway cross-site callback + 5 parallel AJAX requests on expired JWT | Cookie preserved across gateway redirect (`SameSite=Lax`); `SemaphoreSlim` issues single refresh call without reuse revocation |

### F2. Master Data & Configuration

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-MST-01` | `FR-MST-01` (M) | Single active academic year | Activate `Y2` while `Y1` active | `Y1` deactivated, `Y2` active atomically |
| `TC-MST-02` | `FR-MST-02` (M) | Duplicate code guard | Existing program/course code | `409 Conflict` |
| `TC-MST-03` | `FR-MST-03` (M) | Overlapping grade bands | `80–90` and `85–95` in `GradeSchemes` | `400` / `422` validation failure |
| `TC-MST-04` | `FR-MST-02` (M) | Delete in-use master | Delete course referenced by `Marks` | `409 Conflict`, record preserved |
| `TC-MST-05` | `FR-MST-05` (S) | Bulk Excel master import | `.xlsx` with valid rows, duplicate code, missing FK, and `=CMD` cell | Row-level validation error report returned; valid rows processed per import mode; formulas escaped/rejected |

### F3. Admissions

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-ADM-01` | `FR-ADM-01` / `NFR-05` (M) | Submit public application | Full form + `ConsentGivenOn` timestamp | `201 Created`, generates **`ApplicationNo` immediately in `PaymentPending` state**, returns short-lived signed **`applicationToken`** |
| `TC-ADM-02` | `FR-ADM-02` (M) | Oversized document upload | `3 MB` PDF | `400 Bad Request` (`<= 2 MB` limit) |
| `TC-ADM-03` | `FR-ADM-02` (M) | Spoofed MIME / magic bytes | `.exe` renamed to `.pdf` | `400 Bad Request` (magic-byte inspection fails) |
| `TC-ADM-04` | `FR-ADM-04` (M) | Invalid scrutiny transition | `Submitted` -> `Admitted` (skipping `Verified`/`Shortlisted`) | `409 Conflict` |
| `TC-ADM-05` | `FR-ADM-05` (M) | Merit list generation | 20 sample applicants + category quotas | Ranking order & quota cutoffs match manual calculation 100% |
| `TC-ADM-06` | `FR-ADM-06` (M) | Idempotent admission confirmation | Confirm same shortlisted application twice | 2nd call returns `409 Conflict`; exactly one `Students` record + unique `EnrolmentNo` created |
| `TC-ADM-07` | `FR-ADM-03` (M) | Online application fee payment | `PaymentPending` app + `applicationToken` -> `POST /admissions/applications/{id}/payment` + signed webhook | Gateway order created -> signed webhook transitions `PaymentPending -> Submitted`, `ApplicationStatusHistory` audited |
| `TC-ADM-08` | `FR-ADM-07` (S) | Applicant tracking & stage alerts | Lookup via `ApplicationNo` + DOB/`applicationToken` across scrutiny stages | Portal displays exact current status; Email/SMS notifications queued on every `PATCH .../status` transition |
| `TC-ADM-09` | `FR-ADM-08` (S) | Admission analytics | Seeded apps across programs, sources, categories | `GET /admissions/analytics` aggregates counts and conversion rates accurately |

### F4. Student Information System (SIS)

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-STU-01` | `FR-STU-02` (M) | Paged student search | 10,000 students, page 3, filter by program/status | Exact slice + `totalCount` via SP `OFFSET/FETCH` in `< 500 ms` |
| `TC-STU-02` | `FR-STU-01` (M) | Duplicate `EnrolmentNo` guard | Manual insert with existing `EnrolmentNo` | `409 Conflict` (`BO-05` zero duplicates) |
| `TC-STU-03` | `FR-STU-03` (M) | Bulk semester promotion | Mix of pass, fail/backlog, detained students | Eligible promoted; detain/re-admit exception report accurate |
| `TC-STU-04` | `FR-STU-04` (M) | Student status lifecycle | `Active` -> `Detained` / `Transferred` / `Dropped` / `Alumni` | Valid transitions succeed & audit; invalid post-`Alumni` transitions return `409` |
| `TC-STU-05` | `FR-STU-05` (S) | PDF certificates (ID, Bonafide, TC, Character) | Request TC for student with unpaid dues vs cleared student | Unpaid dues blocked (`422`); cleared student generates valid `QuestPDF 2026.9.2` PDF with `dd-MMM-yyyy` dates |
| `TC-STU-06` | `FR-STU-06` (S) | Student 360 single-screen view | `GET /api/v1/students/{id}/360` | Returns unified attendance %, latest results, fee balance, library issues, hostel/transport in `< 500 ms` |

### F5–F6. Faculty, Staff & Timetable

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-FAC-01` | `FR-FAC-03` (M) | Overlapping leave dates | Apply leave overlapping approved dates | `409 Conflict` |
| `TC-FAC-02` | `FR-FAC-03` (M) | Insufficient leave balance | Request days `> LeaveBalances.Remaining` | `422 Unprocessable Entity` |
| `TC-FAC-03` | `FR-FAC-02` (M) | HOD department subject allocation scope | HOD A allocates subject in Dept B vs Dept A | Dept B returns `403 Forbidden`; Dept A returns `201 Created` |
| `TC-FAC-04` | `FR-FAC-04` (S) | Faculty workload report | Seeded timetable across faculty | Weekly hours summed accurately per faculty & department |
| `TC-FAC-05` | `FR-FAC-05` (S) | Monthly attendance/leave payroll export | Month + year + approved leaves/LOP | CSV/Excel export matches leave balances & working days (no statutory tax/PF calculation) |
| `TC-FAC-06` | `FR-FAC-06` **(C, Sprint 7)** | Anonymous student feedback on faculty | Enrolled student submits feedback; Faculty/HOD reads aggregate | Duplicate submission per student/subject/term blocked (`409`); aggregate report exposes zero student identifiers |
| `TC-TT-01` | `FR-TT-02` (M) | Faculty timetable clash | Same faculty, two sections, same slot | `409 Conflict` (`FACULTY_CLASH`) |
| `TC-TT-02` | `FR-TT-02` (M) | Room clash | Same room, same slot | `409 Conflict` (`ROOM_CLASH`) |
| `TC-TT-03` | `FR-TT-02` (M) | Section clash | Two subjects, same section & slot | `409 Conflict` (`SECTION_CLASH`) |
| `TC-TT-04` | `FR-TT-03` (M) | View & PDF export by section/faculty/room | Filter by section/faculty/room | Grid matches DB; print/PDF export renders cleanly |
| `TC-TT-05` | `FR-TT-04` (S) | Substitute assignment on leave | Faculty A on approved leave; assign busy vs free Faculty B | Busy Faculty B returns `409` clash; free Faculty B succeeds (`201`) & unlocks attendance marking |

### F7. Attendance

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-ATT-01` | `FR-ATT-01` (M) | Bulk TVP period save | 60 students (`dbo.udt_AttendanceDetail`) | `201 Created`; all 60 rows stored in single SP round-trip |
| `TC-ATT-02` | `FR-ATT-01` (M) | Duplicate attendance session | Same section/subject/period/date | `409 Conflict` |
| `TC-ATT-03` | `FR-ATT-01` (M) | Unallocated faculty guard | Faculty not allocated to section/subject | `403 Forbidden` |
| `TC-ATT-04` | `FR-ATT-04` (M) | Real-time `<75%` alert SLA (`CMS-PRD-BRD-001` §18.1) | Student at `76%` marked absent -> drops `< 75%` | Student & parent receive email/SMS/in-app alert **`<= 15 minutes`** |
| `TC-ATT-05` | `FR-ATT-02` (M) | Late edit & HOD condonation/approval | Edit after configurable window | Direct edit returns `422`; HOD approval flow updates & writes `AuditLog` |
| `TC-ATT-06` | `FR-ATT-03/05` (M) | Attendance % & shortage/condonation reports | Seeded attendance history | Per-subject & overall % exact; daily absentees, monthly register, shortage, and condonation lists accurate |
| `TC-ATT-07` | `FR-ATT-06` **(C, Sprint 7)** | Biometric staff attendance import | Punch CSV/DB batch with duplicates, valid in/out, unknown code | Valid punches saved to `EmployeeAttendance`, `BiometricSyncLogs` watermark updated, unknown codes reported |

### F8. Examinations & Results

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-EXM-01` | `FR-EXM-04` (M) | Marks exceed max marks | `52 / 50` in TVP / Excel upload | Row-level validation error `MAX_EXCEEDED` |
| `TC-EXM-02` | `FR-EXM-04` (M) | Edit after lock | Update locked mark without moderation | `409 Conflict` |
| `TC-EXM-03` | `FR-EXM-03` (M) | Hall ticket eligibility (`CMS-PRD-BRD-001` §18.1) | Student with fee dues or `< 75%` attendance | Hall ticket withheld and listed in exception report |
| `TC-EXM-04` | `FR-EXM-06` (M) | Result processing (`CMS-PRD-BRD-001` §18.1) | Locked semester marks vs COE golden CSV | Grades, SGPA, CGPA, pass/fail, and backlogs match 100% |
| `TC-EXM-05` | `FR-EXM-07` (M) | Publish without approval | Attempt publish before COE approval | `422` / `403` |
| `TC-EXM-06` | `FR-EXM-06/07` (M) | Reprocess after approved correction | Approved mark update -> reprocess | Results recalculated, `AuditLog` written, grade card PDF updated |
| `TC-EXM-07` | `FR-EXM-05` (S) | Moderation & re-evaluation workflow | Student applies -> COE approves updated mark | `Revaluations` status transitions audited; reprocessing updates SGPA/CGPA |
| `TC-EXM-08` | `FR-EXM-08` (S) | Result analytics | Published exam results across programs | Pass %, subject-wise performance, and toppers ranked accurately |

### F9. Fees & Finance

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-FEE-01` | `FR-FEE-05` (M) | Counter payment (cash/cheque/DD) | `INR 25,000.00` cash payment | Auto-numbered `ReceiptNo`, demand marked `Paid`, `QuestPDF` receipt generated |
| `TC-FEE-02` | `FR-FEE-02/05` (M) | Overpayment guard | Payment amount `> outstanding due` | `400 Bad Request` |
| `TC-FEE-03` | `FR-FEE-04` (M) | Online payment success webhook (`CMS-PRD-BRD-001` §18.1) | Valid HMAC-SHA256 signed webhook for `INR 25,000` | Demand marked `Paid`, PDF receipt generated & emailed |
| `TC-FEE-04` | `FR-FEE-04` (M) | Duplicate webhook replay (`CMS-PRD-BRD-001` §18.1) | Same `PaymentWebhookEvents.EventKey` sent twice | `200 OK`, single receipt & single ledger entry |
| `TC-FEE-05` | `FR-FEE-04` (M) | Tampered webhook signature | Modified raw JSON body | `401 Unauthorized`, zero DB mutation |
| `TC-FEE-06a` | `FR-FEE-04/05` (M) | `Idempotency-Key` identical replay | Repeat `POST /fees/payments` with same key + **identical payload** | Returns **cached original `200`/`201`** (`ReceiptNo` unchanged, single payment row) |
| `TC-FEE-06b` | `FR-FEE-04/05` (M) | `Idempotency-Key` payload mismatch | Reuse `Idempotency-Key` with **altered amount or studentId** | **`409 Conflict` / `422`** (`IDEMPOTENCY_PAYLOAD_MISMATCH`), zero side effects |
| `TC-FEE-07` | `FR-FEE-05` (M) | Concurrent receipt generation | 50 parallel payment requests | 50 unique gap-free sequential `ReceiptNo`s (`SEQUENCE` / `UPDLOCK`) |
| `TC-FEE-08` | `FR-FEE-06` (M) | Late fee rules & reminders | Demand past due date | `LateFeeRules` applied; `FeeReminders` queued via email/SMS |
| `TC-FEE-09` | `FR-FEE-07` (S) | Refunds & cancellations with approval | Request refund `> paid` vs valid approved refund | Over-refund rejected (`422`); approved refund writes reversing `Refunds` row without mutating original `Payments` receipt |
| `TC-FEE-10` | `FR-FEE-08` (M) | Tally accounting export | Date range of collections & concessions | `AccountingExports` batch logged; Excel/XML debits == credits; CSV cells formula-escaped |

### F10. Library

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-LIB-01` | `FR-LIB-02` (M) | Member borrowing limit | Issue book exceeding member-type quota | `422 Unprocessable Entity` |
| `TC-LIB-02` | `FR-LIB-03` (M) | Overdue / lost book fine | Return book past `DueDate` | Fine computed and linked into `StudentFeeDemands` |
| `TC-LIB-03` | `FR-LIB-04` (S) | OPAC search & book reservation | Search ISBN/title/author; reserve issued copy; return copy | Rack/barcode availability accurate; FIFO reservation hold triggers notification on return |

### F11. Communication, Notices & Events

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-COM-01` | `FR-COM-01` (M) | Targeted notice delivery | Notice targeted to `Program X` | Only `Program X` users see notice; other programs do not |
| `TC-COM-02` | `FR-COM-02` (M) | Notification retry & `DedupeKey` | SMS provider returns `500` twice then `200`; duplicate enqueue | Retried with exponential backoff; marked `Failed` after max attempts; `DedupeKey` prevents duplicate send |
| `TC-COM-03` | `FR-COM-03` (S) | Academic events calendar | Create/filter events by date range & audience | Events returned accurately in `dd-MMM-yyyy` / IST |
| `TC-COM-04` | `FR-COM-04` **(C, Sprint 7)** | Grievance / helpdesk ticket lifecycle | Student submits ticket -> staff updates status/resolution | Creator sees own tickets (peer IDOR blocked `403`); status changes audited |

### F12. Student & Parent Self-Service Portal

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-POR-01` | `FR-POR-03` (M) | Parent ward isolation | Parent requests unlinked student ID | `403 Forbidden` |
| `TC-POR-02` | `FR-POR-02` (M) | Self-service PDF downloads | Student A downloads own vs Student B's receipt/hall ticket/grade card/cert | Own returns `200 application/pdf`; Student B returns `403`/`404`; safe `Content-Disposition` |
| `TC-POR-03` | `FR-POR-04` (S) | Profile update request & approval | Student submits phone/address change -> Registrar approves/rejects | `ProfileUpdateRequests` `Pending` leaves `Students` unchanged; approval updates `Students` + writes `AuditLog` |

### F13. Dashboards, Reports & Audit

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-RPT-01` | `FR-RPT-01` (M) | Dashboard & report SLA (`NFR-01`) | 10,000 students dataset | Executes `< 10 s` (dashboard API `< 500 ms`); KPIs match DB aggregates |
| `TC-RPT-02` | `FR-RPT-02` (M) | Filtered PDF & Excel exports | Filter by dept/program/date (`?format=pdf` / `?format=xlsx`) | `QuestPDF`/`ClosedXML` output parses cleanly, totals match UI/DB, `= + - @` cells escaped |
| `TC-RPT-03` | `FR-RPT-03` (S) | Regulatory templates (NAAC / AICTE / University) | Academic year + institution dataset | Columns/aggregates match prescribed regulatory format; executes `< 10 s` (`BO-06` `< 1 day`) |
| `TC-AUD-01` | `FR-RPT-04` / `NFR-10` (M) | Immutable audit trail | Update any mutable entity | Single `AuditLog` row with `OldValue` JSON, `NewValue` JSON, `UserId`, `IP`, `CorrelationId`, `Timestamp`; `UPDATE`/`DELETE` on `AuditLog` blocked |

### F14. Hostel & Transport (`Should` — Sprint 7)

| ID | FR & Tier | Scenario | Input | Expected |
|---|---|---|---|---|
| `TC-HST-01` | `FR-HST-01` (S) | Hostel room capacity & allocate/vacate | Allocate student to full room vs open bed; vacate | Full room returns `409 CAPACITY_EXCEEDED`; filtered unique active allocation enforced; vacate frees bed |
| `TC-HST-02` | `FR-HST-02` (S) | Hostel & mess fee linkage | Allocate room + monthly mess charge | `StudentFeeDemands` auto-generated with matching hostel/mess `FeeHead` & `INR` amount |
| `TC-TRN-01` | `FR-TRN-01` (S) | Transport route/stop/vehicle capacity | Assign student to route/stop; exceed vehicle seats | Seat capacity enforced (`409`); unique active allocation per student |
| `TC-TRN-02` | `FR-TRN-02` (S) | Transport fee linkage by route/stop | Assign stop with configured slab fee | `StudentFeeDemands` auto-generated matching stop tariff |

---

## 4. Edge Cases, Negative Tests & Concrete NFR Verification

Apply these negative checks across **every** endpoint and form:
- **Invalid input:** Missing/oversized/malformed fields, wrong types, SQL/HTML payloads (`' OR 1=1--`, `<script>`), Unicode, negative/zero currency amounts.
- **Unauthorized:** Missing token, expired token, wrong role, cross-scope IDOR (Student/Parent/Faculty/HOD), deactivated user.
- **State & concurrency:** Double submit, parallel updates (`ROWVERSION` conflict `409`), replayed requests, locked marks/sessions.
- **Network/dependency failure:** Payment gateway/SMS/SMTP timeout or `5xx`, SQL deadlock/timeout, mid-transaction rollback, `CMS.Api` down while `CMS.Web` loads friendly error with `traceId`.
- **File security:** Wrong MIME/extension, zero-byte, `> 2 MB`, EICAR test virus pattern, path traversal (`../../`) filenames.
- **Time/calendar:** Academic-year boundary, holiday skip, UTC storage -> IST display, leap day (`29-Feb`).

### 4.1 Concrete NFR Verification Methods (`NFR-03`, `NFR-05`, `NFR-08`, `NFR-12`) `[Baseline + Upgrade]`

1. **`NFR-03` (Availability — 99.5% academic hours 7 AM–10 PM IST, 48h maintenance window):**
   - Integration/E2E tests verify `GET /health/live` (`200 OK`, no DB dependency) and `GET /health/ready` (`200 OK` when SQL Server + `D:\cms-files` + worker healthy; `503` without leaking connection strings when SQL is unreachable).
   - Verify synthetic uptime checks in `QA/SIT` & `UAT/Staging` and operational adherence to the 48-hour maintenance announcement workflow (`OPERATIONS_RUNBOOK.md` §4).
2. **`NFR-05` (Privacy — India DPDP Act 2023 consent & PII masking in logs):**
   - API/E2E tests assert `POST /api/v1/admissions/applications` rejects submissions missing explicit consent (`ConsentGivenOn` -> `400`).
   - Automated log-inspection test triggers login, password reset, payment, profile update, and unhandled exception, then scans `Serilog` JSON logs / `dbo.AppLogs` / `NLog` files / `Elmah.Mvc` output to confirm **zero occurrences** of plaintext passwords, JWTs, `RefreshToken`s, Aadhaar/national IDs, mobile numbers, email addresses, or card/UPI fields.
3. **`NFR-08` (Reliability / DR — Daily full + hourly log backups, `RPO <= 1 h`, `RTO <= 4 h`, quarterly restore drill):**
   - Pre-release QA gate executes `OPERATIONS_RUNBOOK.md` §5 DR restore script on isolated staging SQL Server using latest full + `.trn` log backup + TDE certificate + `D:\cms-files` snapshot; asserts restore completes `< 4 h` (`RTO`), point-in-time delta `<= 1 h` (`RPO`), and post-restore `/health/ready` + smoke tests pass 100%.
4. **`NFR-12` (Localization — `dd-MMM-yyyy`, `INR`, `.resx` readiness):**
   - Unit + Playwright E2E assertions verify dates format as `dd-MMM-yyyy` (e.g. `02-Dec-2026`, UTC stored -> IST displayed) and currency formats as `INR` / `₹` Indian grouping (`₹1,25,000.00` via `en-IN`) across MVC views, `QuestPDF` documents, and `ClosedXML` exports, plus static verification that MVC labels/messages are `.resx` resource-ready.

---

## 5. Test Data, Dual-Credential Isolation (`Respawn 7.0.0`), & Mocking Strategy

- **Synthetic Seed & Scale Set:** Deterministic seed from `DATABASE.md` plus a synthetic generator producing **10,000 students, 1,000 staff, and 2 years of attendance/fee ledgers** for `JMeter` performance runs (zero real PII).
- **Critical Dual-Credential Rule for `Respawn 7.0.0` `[Production-Grade Upgrade]`:**
  - The runtime login **`cms_app`** holds **`EXECUTE`-only permissions on `usp_*`** and **`DENY SELECT/INSERT/UPDATE/DELETE` on base tables**. Therefore, **`Respawn 7.0.0` fails with permission denied if given the `cms_app` connection string.**
  - **Standardized Dual-Connection Integration Pattern:**
    1. **System Under Test (`WebApplicationFactory<Program>` / `CMS.Api`):** Connects as **`cms_app`** (`EXECUTE`-only), proving stored-procedure-only compliance (`NFR-04`, `CMS-PRD-BRD-001` §9.5) on every integration test.
    2. **Test Cleanup Harness (`Respawn 7.0.0`):** Connects to the disposable local/Docker/CI test database using a separate elevated test-only credential (`CMS_TestCleanupConnection` / `db_owner` — never provisioned in `UAT`/`PROD`), excluding static seed tables (`Roles`, `Permissions`, `RolePermissions`, `MessageTemplates`, `AcademicYears`) or re-seeding immediately after reset.
    3. **`TransactionScope` Rollback Caveat:** Permitted for simple SP tests only when the SP does not issue an explicit `ROLLBACK TRANSACTION` on error or escalate to MSDTC; for multi-table transactional SPs, **`Respawn 7.0.0`** reset between tests is mandatory.
- **Mocks & Fakes:** `Moq 4.21.0` for repositories in `CMS.Tests.Unit`; deterministic fake implementations for `IPaymentGateway`, `ISmsSender`, `IEmailSender`, and `IFileStorage` (with `Rnwood.Smtp4dev 3.16.1` / `Azurite 3.38.0` for local integration verification). Real stored procedures are **always** executed in `CMS.Tests.Integration` (never mocked).
- **Time & COE Golden Files:** Inject `TimeProvider` (`IClock`) for late-fee, OTP expiry, and attendance-alert deadline tests; validate `FR-EXM-06` against COE-signed regulation golden CSV files (`R-04`).

---

## 6. Data Migration Reconciliation Test Plan (`CMS-PRD-BRD-001` §4.2, §16 Phase 9, §18)

Linked directly to **`DATA_MIGRATION.md`**, executed across **Mock Migration #1 (W20)**, **Mock Migration #2 (W23–W24)**, and **Final Cut-Over (W27)**:

1. **100% Record-Count Parity:** Automated SQL / PowerShell / xUnit reconciliation verifies `Source_Extract_Count == Staging_Valid_Count + Quarantine_Count`, `Quarantine_Count == 0` at final gate, and `Staging_Valid_Count == Target_Active_Count` across all migrated entities (`Students`, `Guardians`, `StudentEnrollments`, `StudentAcademicHistory`, `Employees`, `LeaveBalances`, `StudentFeeDemands`, `Payments`, `PaymentDetails`, `Books`, `BookCopies`, `Issues`, `Fines`, `HostelAllocations`, `TransportAllocations`). Verify zero duplicate `EnrolmentNo` (`BO-05`).
2. **100% Financial Ledger Parity (`INR 0.00` Tolerance):** Group by `AcademicYearId`, `ProgramId`, and `FeeHeadId` and assert `DECIMAL(12,2)` equality to the paisa for Demanded, Concessions, Paid (`Payments.Amount == SUM(PaymentDetails.AllocatedAmount)`), Refunds, and Net Outstanding.
3. **>5-Year Read-Only Archival Verification (`CMS-PRD-BRD-001` §4.2):** Verify `0` records older than 5 academic years exist in active OLTP tables, and verify immutable archive exports (`CSV/PDF/Parquet`) pass **`SHA-256` checksum** and manifest row-count checks.
4. **Post-Load `SEQUENCE` & Smoke Verification:** Assert `ApplicationNo`, `EnrolmentNo`, and `ReceiptNo` SQL `SEQUENCE`s are reseeded strictly above `MAX(migrated values)` and run API/UI smoke checks on migrated records.

---

## 7. Coverage Targets, CI Gates & Dual-Toolchain Commands

| Metric | Target |
|---|---|
| Business-logic unit test coverage | **`>= 70%`** (`NFR-09`); **`>= 85%`** for fees and result-processing engines |
| Must-have FR → test traceability (`TRACEABILITY_MATRIX.md`) | **100%** |
| API endpoints with `>= 1` positive and `>= 1` negative test | **100%** |
| Critical-path E2E flows | Login/2FA, Apply+Pay+Admit, Bulk Attendance+Alert, Marks→Result, Fee Payment+Receipt |
| Peak-load SLA (`NFR-01` / `NFR-02`) | 95% page loads `< 2 s`, API `< 500 ms`, reports `< 10 s` at **1,500 concurrent users** |

### CI Pipeline Test Gates `[Production-Grade Upgrade]`

1. **PR / Commit Gate:** `msbuild` (`CMS.Web` + `CMS.Database` `.dacpac`), `vstest.console.exe` (`CMS.Tests.Web`), `dotnet test` (`CMS.Tests.Unit` + `coverlet.collector 8.0.1` `>= 70%` gate + `ReportGenerator 5.6.1`), `gitleaks` secret scan, `dotnet list package --vulnerable`.
2. **Main Merge / `QA/SIT` Gate:** Deploy DACPAC via `Microsoft.SqlPackage 170.6.60` to SQL Server 2025 container (`mcr.microsoft.com/mssql/server:2025-CU11-ubuntu-24.04`), run `CMS.Tests.Integration` (`WebApplicationFactory<Program>` + `Respawn 7.0.0` + `tSQLt V1.0.8083.3529`), `postman-cli 1.94.0` (or `newman 6.2.3`), Playwright P0/P1 E2E (`Microsoft.Playwright 1.65.1`) + `Deque.AxeCore.Playwright 4.14.0` (`axe-core 4.14.1`), and `OWASP ZAP 2.17.1` baseline scan.
3. **Nightly / Milestone (`M4`/`M5`) Gate:** Full Playwright E2E regression, `Apache JMeter 5.6.3` 1,500-concurrent-user suite (result-day & fee-deadline profiles), and independent VAPT (`0` Critical/High findings).

### Exact Dual-Toolchain Commands

```powershell
# 1. Build & test .NET Framework 4.8.1 MVC UI + SSDT Database (.sqlproj)
msbuild CMS.sln /p:Configuration=Release /t:Restore,Build
vstest.console.exe tests\CMS.Tests.Web\bin\Release\CMS.Tests.Web.dll

# 2. .NET 10 LTS Unit & Integration tests + Cobertura coverage (coverlet.collector 8.0.1 + ReportGenerator 5.6.1)
dotnet test tests/CMS.Tests.Unit/CMS.Tests.Unit.csproj --collect:"XPlat Code Coverage"
dotnet test tests/CMS.Tests.Integration/CMS.Tests.Integration.csproj --collect:"XPlat Code Coverage"
reportgenerator -reports:"**/coverage.cobertura.xml" -targetdir:coverage-report -reporttypes:"Html;Cobertura"

# 3. API contract suite (Postman CLI 1.94.0 / Newman 6.2.3)
postman collection run tests/postman/cms.postman_collection.json -e tests/postman/qa.env.json
# Maintenance alternative: newman run tests/postman/cms.postman_collection.json -e tests/postman/qa.env.json

# 4. E2E & Accessibility (Microsoft.Playwright 1.65.1 + axe-core 4.14.1)
dotnet test tests/CMS.Tests.E2E/CMS.Tests.E2E.csproj

# 5. Load & Security (Apache JMeter 5.6.3 + OWASP ZAP 2.17.1)
jmeter -n -t tests/load/cms_1500_concurrent.jmx -l tests/load/results.jtl -e -o tests/load/report
zap-baseline.py -t https://qa-web.<college-domain> -r zap-report.html
```

---

## 8. Manual QA Checklist (Pre-Release) & Working Rule

- [ ] Login/logout/reset/2FA verified on latest two versions of Chrome, Edge, Firefox, and Safari (`NFR-07`).
- [ ] All 11 RBAC roles see only permitted menus/data; Student, Parent, Faculty, and HOD record isolation verified.
- [ ] Responsive layouts verified at `360`, `768`, `1280`, and `1920 px`; print views clean for receipts, hall tickets, grade cards, and certificates (`NFR-06`).
- [ ] Keyboard-only navigation and screen-reader spot checks pass WCAG 2.1 AA (`NFR-06`).
- [ ] Localization verified (`dd-MMM-yyyy` IST display, `INR` / `₹` Indian grouping) across UI, PDF, and Excel (`NFR-12`).
- [ ] DPDP Act 2023 consent capture and privacy notice verified on public admissions & portal (`NFR-05`).
- [ ] Admission `PaymentPending` -> `Submitted` -> merit list -> enrolment verified end-to-end with real-sized documents.
- [ ] Attendance `< 75%` triggers email/SMS/in-app alert within `15 minutes` (`CMS-PRD-BRD-001` §18.1).
- [ ] Marks -> results -> grade card matches Controller of Examinations manual calculation 100%.
- [ ] Online payment sandbox success/failure/abandon, `Idempotency-Key` replay, counter payment, and refund verified.
- [ ] Notices reach only targeted audiences; exports (`QuestPDF`, `ClosedXML`, Tally) open cleanly and match UI totals.
- [ ] DR restore drill executed per `OPERATIONS_RUNBOOK.md` (`RPO <= 1 h`, `RTO <= 4 h`); `/health/*` green; logs free of PII/secrets (`NFR-03`, `NFR-05`, `NFR-08`, `NFR-11`).
- [ ] Independent VAPT and `OWASP ZAP 2.17.1` reports clean (`0` open Critical/High).
- [ ] Data Migration reconciliation signed off per `DATA_MIGRATION.md` (`100%` record counts, `INR 0.00` ledger variance, >5-yr archive verified).

**Working Rule for AI-Assisted Test Writing:** Generate and run tests **one feature slice at a time** per `AGENTS.md`, confirm all tests pass across both toolchains, and update **`TRACEABILITY_MATRIX.md`** and **`PLAN.md`** before advancing.
