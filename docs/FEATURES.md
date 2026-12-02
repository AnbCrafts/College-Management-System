# CMS — Release 1.0 Feature Build Guide

**Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (`01-Dec-2026`)  
**Companion Specifications:** `PRD.md`, `PLAN.md`, `TRACEABILITY_MATRIX.md`, `SYSTEM_DESIGN.md`, `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, `AUTH_SECURITY.md`, `DESIGN.md`, `INTEGRATIONS.md`, `TESTING.md`

> **Execution Rule:** Build one feature slice at a time (`F1` → `F14`, aligned with `PLAN.md`). After finishing a slice, verify every item in its acceptance checklist (including the Per-Slice NFR Verification Gate) and tick the matching tasks in `PLAN.md`.

## Priority & Release Policy `[Baseline: CMS-PRD-BRD-001 v1.0 §§4, 7, 16]`

- **Release 1.0 Coverage:** All **79 Functional Requirements** (`55 Must [M]`, `21 Should [S]`, `3 Could [C]`) are mapped across slices **`F1`–`F14`**.
- **Sprint Sequencing:** Build **`Must (M)`** capabilities across Sprints 1–6 (`W8–W19`, Milestone `M4` core gate); deliver **`Should (S)`** capabilities in Sprint 7 (`W20–W21`, or earlier sprints where capacity allows); deliver **`Could (C)`** capabilities (`FR-FAC-06`, `FR-ATT-06`, `FR-COM-04`) in Sprint 7 only if capacity permits without risking `M4`.
- **Global Baseline Per Feature `[Baseline]`:** Loading skeleton, empty state, dual client + server inline validation (`*` on required fields), CMS Toast on success/error (`DESIGN.md`), CUD `AuditLog` entry, RBAC/policy check, `360–1920 px` responsive layout, keyboard accessibility.

### Per-Slice NFR Verification Gate `[Production-Grade Upgrade]`

Every slice `F1`–`F14` MUST pass these 4 verification checks before marking its `PLAN.md` tasks complete:
1. **Latency (`NFR-01`):** API `p95 < 500 ms`; MVC page load `p95 < 2 s` (reports `< 10 s`).
2. **Accessibility (`NFR-06`):** Full keyboard navigation (`Tab`/`Enter`/`Esc`, visible focus indicator) and `axe-core` zero critical violations.
3. **Authorization / IDOR (`NFR-04`):** Role permission check + record-level ownership negative test (`403 Forbidden` on forged `studentId` / `wardId` / `departmentId`).
4. **Observability & Privacy (`NFR-05`, `NFR-11`):** W3C `traceId` / `X-Correlation-Id` propagated MVC → API → SQL logs, with PII and tokens masked.

---

## F1 — Authentication & RBAC (`FR-AUTH-01..06 [M]; FR-AUTH-07..08 [S]`)

- **FR Coverage:** `FR-AUTH-01 (M)` credential login + salted hash · `FR-AUTH-02 (M)` JWT + HttpOnly refresh cookie · `FR-AUTH-03 (M)` RBAC + permission checks · `FR-AUTH-04 (M)` forgot/reset password + first-login change · `FR-AUTH-05 (M)` 5-attempt lockout + policy · `FR-AUTH-06 (M)` user/role admin · `FR-AUTH-07 (S)` 2FA OTP (`SA`/`ACC`/`EXC`) · `FR-AUTH-08 (S)` login history + logout-all-devices.
- **What / Story:** Secure login with 11 roles, token rotation, 2FA OTP for privileged roles, session management, and admin user lifecycle. *As a Super Admin, I want to manage users, roles, and active sessions, so access is strictly controlled.*
- **Screens (`DESIGN.md`):** Login, `[S]` 2FA OTP Challenge, Forgot/Reset Password, First-Login Change Password, `[S]` Login History & Active Sessions, User List, User Form Modal, Role–Permission Matrix.
- **Tables / Endpoints:** `Users, Roles, Permissions, UserRoles, RolePermissions, RefreshTokens, LoginAudit, PasswordResetTokens, UserOtps, AuditLog` · `/api/v1/auth/login`, `/auth/verify-otp`, `/auth/resend-otp`, `/auth/refresh-token`, `/auth/logout`, `/auth/forgot-password`, `/auth/reset-password`, `/auth/change-password`, `/auth/me`, `/users/*`, `/users/{id}/unlock`, `/users/{id}/sessions`, `/roles/*`.
- **Build Order:** 1) security tables + `UserOtps` + SPs → 2) `PBKDF2-HMAC-SHA256 (>= 600,000 iterations)` hashing (`BCrypt.Net-Next 4.2.0` noted compatible) + login API → 3) refresh rotation + reuse-family revocation → 4) authorization policies + server-side cached permission map + `SecurityStamp` → 5) MVC login + `HttpOnly`/`Secure`/`SameSite=Lax` cookie + `SemaphoreSlim` silent-refresh lock → 6) user/role admin UI + unlock → 7) password reset + first-login forced change → 8) `[S]` 2FA OTP challenge (`SA`, `ACC`, `EXC`) + login history / logout-all-devices.
- **Edge Cases / Validation:** 5 failed attempts → `423 Locked` (`ACCOUNT_LOCKED`); generic `"Invalid credentials"` message; configurable password policy; expired reset links rejected; deactivated users blocked; refresh-token reuse revokes entire token family; JWT carries compact Role IDs + `SecurityStamp` (never bloated `perm` claim arrays); OTP expires in `5 min` with max retry cap.
- **States:** Login button spinner; locked-account banner with admin unlock notice; OTP countdown/resend cooldown; expired-session redirect preserving safe local `returnUrl`.
- **Acceptance Checklist:**
  - [ ] `[M]` Valid login issues JWT (`15–30 min`) + rotating refresh token in `HttpOnly`, `Secure`, `SameSite=Lax` MVC cookie; invalid login never reveals which field failed
  - [ ] `[M]` Lockout after 5 failures (`423 Locked`); admin can unlock/reset; forced password change on first login
  - [ ] `[M]` Menus and API endpoints hidden/denied (`403`) without permission; all attempts recorded in `LoginAudit`
  - [ ] `[S]` Privileged roles (`Super Admin`, `Accountant`, `Exam Controller`) complete 2FA OTP (`UserOtps`) before full session issuance (`FR-AUTH-07`)
  - [ ] `[S]` User can inspect login history and trigger logout from all devices, revoking refresh tokens and rotating `SecurityStamp` (`FR-AUTH-08`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed (latency, keyboard/axe, IDOR, masked `traceId`)

---

## F2 — Master Data (`FR-MST-01..04 [M]; FR-MST-05 [S]`)

- **FR Coverage:** `FR-MST-01 (M)` academic years/semesters (one active) · `FR-MST-02 (M)` departments/programs/courses/sections/batches · `FR-MST-03 (M)` grading schemes/pass criteria · `FR-MST-04 (M)` fee heads/holidays/institution profile & logo · `FR-MST-05 (S)` bulk Excel import with validation report.
- **What / Story:** Configure foundational academic, grading, fee-head, holiday, and institutional structure. *As a Super Admin, I want to define programs, courses, grading, and bulk-import masters, so every module shares one validated structure.*
- **Screens (`DESIGN.md`):** List + modal CRUD for each master; Institution Profile page; `[S]` Bulk Excel Import Wizard + Validation Error Report.
- **Tables / Endpoints:** `AcademicYears, Semesters, Departments, Programs, Courses, Sections, Batches, GradeSchemes, GradeSchemeDetails, FeeHeads, Holidays, InstitutionProfile` · `/api/v1/masters/*`, `/masters/{resource}/import-template`, `/masters/{resource}/import`.
- **Build Order:** 1) academic years/semesters → 2) departments/programs → 3) courses/sections/batches → 4) grade schemes + boundary validation → 5) fee heads/holidays + institution profile/logo → 6) `[S]` `ClosedXML 0.105.1` template download & bulk import with row-level error report.
- **Edge Cases / Validation:** Only one active academic year at a time; unique codes (`409` on duplicate); non-overlapping grade percentage bands; soft delete blocked (`409`) when child records reference master; logo MIME/size limits (`<= 2 MB`); Excel formula-injection sanitization (`=`, `+`, `-`, `@` neutralized).
- **States:** Active-year switch confirmation modal; import dry-run summary (valid vs. rejected rows).
- **Acceptance Checklist:**
  - [ ] `[M]` CRUD with server-side `OFFSET/FETCH` paging, sorting, and search in SPs
  - [ ] `[M]` Activating an academic year atomically deactivates the previous active year
  - [ ] `[M]` Grade bands validated non-overlapping; referenced masters return `409` on delete
  - [ ] `[S]` Excel bulk import downloads valid template, rejects invalid rows with downloadable error report, and commits valid batches (`FR-MST-05`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F3 — Admissions (`FR-ADM-01..06 [M]; FR-ADM-07..08 [S]`)

- **FR Coverage:** `FR-ADM-01 (M)` public online application form · `FR-ADM-02 (M)` document upload (`PDF/JPG <= 2 MB`) · `FR-ADM-03 (M)` online application fee + `ApplicationNo` (`PaymentPending` -> `Submitted`) · `FR-ADM-04 (M)` scrutiny workflow · `FR-ADM-05 (M)` configurable merit list + quotas · `FR-ADM-06 (M)` auto-create `Student` + `EnrolmentNo` · `FR-ADM-07 (S)` applicant tracking portal + stage alerts · `FR-ADM-08 (S)` admission analytics.
- **What / Story:** Online application to enrolled student record. *As an applicant, I want to apply, upload documents, pay online, and track my status without visiting campus.*
- **Screens (`DESIGN.md`):** Public Stepper Application Form (`Tailwind CSS v4` / `Bootstrap 5.3` per Decision `D-01`), Payment Result Page, `[S]` Public Applicant Status Tracker, Back-Office Application List/Detail, Merit List Generator, Admission Confirmation, `[S]` Admissions Analytics Dashboard.
- **Tables / Endpoints:** `Applications` (incl. `ConsentGivenOn`), `ApplicationDocuments, ApplicationStatusHistory, Quotas, MeritLists, MeritListItems, Payments, PaymentWebhookEvents, IdempotencyKeys` · `/api/v1/admissions/applications`, `/admissions/applications/{id}/documents`, `/admissions/applications/{id}/payment`, `/admissions/applications/{id}/status`, `/admissions/merit-lists/generate`, `/admissions/applications/{id}/confirm`, `/admissions/track`, `/admissions/analytics`.
- **Build Order:** 1) schema/SPs → 2) `POST /api/v1/admissions/applications` generating `ApplicationNo` immediately in `PaymentPending` state + short-lived signed `applicationToken` → 3) document upload (using `applicationToken`) → 4) online application-fee payment via `IPaymentGateway` + webhook transitioning `PaymentPending` → `Submitted` → 5) scrutiny workflow → 6) merit list engine → 7) confirmation auto-creating `Student` + `EnrolmentNo` → 8) `[S]` public status tracking portal + stage notifications → 9) `[S]` admission analytics.
- **Edge Cases / Validation:** `PDF/JPG <= 2 MB`, extension + magic-byte MIME validation, antivirus scan hook (`AUTH_SECURITY.md`), random GUID filename outside web root; DPDP `ConsentGivenOn` required; duplicate application blocked (`409`); merit-list tie-breaking by configured rule & quota exhaustion; payment succeeded but browser closed (reconciled via webhook); double confirmation blocked (`409`).
- **States:** `PaymentPending` → `Submitted` → `Verified` → `Shortlisted` → `Admitted` / `Rejected`.
- **Acceptance Checklist:**
  - [ ] `[M]` `POST /api/v1/admissions/applications` returns `ApplicationNo` immediately in `PaymentPending` + `applicationToken`; payment confirmation/webhook moves status to `Submitted`
  - [ ] `[M]` Document upload enforces `PDF/JPG <= 2 MB`, magic-byte check, AV scan, and outside-web-root storage
  - [ ] `[M]` Scrutiny transitions follow allowed state graph and write `ApplicationStatusHistory`; merit list matches criteria/quotas
  - [ ] `[M]` Admission confirmation creates exactly one `Student` + unique `EnrolmentNo` + portal `User`
  - [ ] `[S]` Applicant status tracker and stage email/SMS alerts operate (`FR-ADM-07`); admission analytics filter by program/source/category (`FR-ADM-08`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F4 — Student Information System (`FR-STU-01..04 [M]; FR-STU-05..06 [S]`)

- **FR Coverage:** `FR-STU-01 (M)` student profile & documents · `FR-STU-02 (M)` multi-filter paged student search · `FR-STU-03 (M)` bulk semester promotion/detain/re-admit · `FR-STU-04 (M)` status lifecycle · `FR-STU-05 (S)` PDF ID card/bonafide/TC/character certificates · `FR-STU-06 (S)` Student 360 unified view.
- **What / Story:** Single authoritative student record across the entire academic lifecycle. *As a Registrar, I want to search students, manage lifecycle status, run promotions, and issue PDF certificates, so records are never duplicated.*
- **Screens (`DESIGN.md`):** Student List with multi-filter bar, Student Profile Tabs, Status Change Dialog, Bulk Promotion Wizard, `[S]` Certificate Generator (ID Card, Bonafide, TC, Character), `[S]` Student 360 Unified View.
- **Tables / Endpoints:** `Students, Guardians, StudentGuardians, StudentDocuments, StudentAcademicHistory, StudentEnrollments, Promotions` · `/api/v1/students`, `/students/{id}`, `/students/{id}/status`, `/students/promotions/preview`, `/students/promotions/execute`, `/students/{id}/certificates/{type}`, `/students/{id}/360`.
- **Build Order:** 1) paged search SP + API → 2) list UI → 3) profile + guardians/documents → 4) status lifecycle (`Active`, `Detained`, `Transferred`, `Dropped`, `Passed-out`) → 5) bulk promotion preview/execute → 6) `[S]` `QuestPDF 2026.9.2` certificate templates (ID/bonafide/TC/character) → 7) `[S]` Student 360 view aggregating attendance, results, fees, library, and hostel.
- **Edge Cases / Validation:** Unique `EnrolmentNo`; issuing Transfer Certificate (`TC`) requires fee/library clearance and transitions student status to `Transferred`; promotion rules evaluate detained/backlog/dues thresholds; record-level scoping limits Faculty/HOD to assigned classes/departments.
- **States:** Promotion preview (eligible vs. exceptions list) before atomic commit.
- **Acceptance Checklist:**
  - [ ] `[M]` Server-side paged search by enrolment no./name/program/batch/section/status responds `< 500 ms` on `10,000` rows
  - [ ] `[M]` Bulk promotion enforces rules and outputs clear exceptions; status lifecycle enforced and audited
  - [ ] `[S]` PDF ID card, bonafide, TC, and character certificates render cleanly with institutional branding (`FR-STU-05`)
  - [ ] `[S]` Student 360 consolidates attendance, results, fees, library, and hostel on one screen (`FR-STU-06`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F5 — Faculty & Staff (`FR-FAC-01..03 [M]; FR-FAC-04..05 [S]; FR-FAC-06 [C]`)

- **FR Coverage:** `FR-FAC-01 (M)` employee profiles · `FR-FAC-02 (M)` HOD subject allocation · `FR-FAC-03 (M)` leave apply/approve/balance · `FR-FAC-04 (S)` weekly workload report · `FR-FAC-05 (S)` monthly attendance/leave payroll export · `FR-FAC-06 (C)` anonymous student feedback on faculty per subject.
- **What / Story:** Employee records, HOD subject allocation, leave approvals, workload/payroll exports, and optional anonymous feedback. *As an HOD, I want to allocate subjects and approve leave within my department, so timetables and attendance follow allocations.*
- **Screens (`DESIGN.md`):** Employee List/Profile, Subject Allocation Matrix, Leave Apply/Approve, Leave Balance, `[S]` Workload Report, `[S]` Monthly Payroll Export, `[C]` Anonymous Student Feedback Form & Summary.
- **Tables / Endpoints:** `Employees, Qualifications, SubjectAllocations, LeaveTypes, LeaveApplications, LeaveBalances, AccountingExports, FacultyFeedback` · `/api/v1/employees/*`, `/subject-allocations/*`, `/leaves/*`, `/employees/workload`, `/employees/payroll-export`, `/faculty-feedback`.
- **Build Order:** 1) employees + qualifications → 2) HOD subject allocations → 3) leave types/balances + apply/approve → 4) `[S]` weekly workload report (`FR-FAC-04`) → 5) `[S]` `IPayrollExporter` monthly attendance/leave `ClosedXML`/`CSV` export (`FR-FAC-05`) → 6) `[C]` anonymous student feedback on faculty (`FacultyFeedback`, `FR-FAC-06`, Sprint 7 capacity permitting).
- **Edge Cases / Validation:** Overlapping leave dates rejected; insufficient leave balance blocked; HOD approval scoped strictly to own department; duplicate subject allocation blocked (`409`); `FR-FAC-06` feedback masks `StudentId` from faculty reports and enforces minimum response threshold before displaying aggregates.
- **States:** Leave `Pending` → `Approved` / `Rejected` / `Cancelled`.
- **Acceptance Checklist:**
  - [ ] `[M]` Subject allocation restricted to HOD's department; leave balance updates atomically on approval and rejects overlaps
  - [ ] `[S]` Weekly workload hours report matches timetable/allocations (`FR-FAC-04`); monthly payroll export generates clean file logged in `AccountingExports` (`FR-FAC-05`)
  - [ ] `[C]` Student feedback on faculty stores submission without exposing student identity (`FR-FAC-06`, distinct from biometric attendance `FR-ATT-06`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F6 — Timetable (`FR-TT-01..03 [M]; FR-TT-04 [S]`)

- **FR Coverage:** `FR-TT-01 (M)` periods/rooms/working days · `FR-TT-02 (M)` clash-free section timetable builder · `FR-TT-03 (M)` section/faculty/room viewers + PDF export · `FR-TT-04 (S)` substitute/arrangement assignment when faculty on leave.
- **What / Story:** Clash-free class scheduling and substitute arrangement. *As an HOD, I want a clash-free timetable and substitute assignment when faculty take leave, so classes run smoothly.*
- **Screens (`DESIGN.md`):** Periods/Rooms Setup, Weekly Grid Builder, Viewers (Section / Faculty / Room) + PDF, `[S]` Substitute Assignment Screen.
- **Tables / Endpoints:** `Periods, Rooms, TimetableEntries, Substitutions` · `/api/v1/periods`, `/rooms`, `/timetable/*`, `/timetable/substitutions`.
- **Build Order:** 1) periods/rooms → 2) timetable entry create with 3-way clash checks → 3) weekly grid UI → 4) section/faculty/room viewers + PDF → 5) `[S]` substitute faculty arrangement linked to approved leaves (`Substitutions`, `FR-TT-04`).
- **Edge Cases / Validation:** Faculty/room/section clash returns explicit conflict type (`409`); faculty on approved leave flagged during scheduling/substitution; lab sessions spanning 2 consecutive periods validated atomically; break periods non-assignable; substitute faculty checked for clashes and qualification/department availability.
- **Acceptance Checklist:**
  - [ ] `[M]` Faculty, room, and section clashes all blocked (`409`) with exact conflict details; printable PDF per section/faculty/room
  - [ ] `[S]` Substitute assignment assigns available faculty for leave dates without introducing clashes (`FR-TT-04`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F7 — Attendance (`FR-ATT-01..05 [M]; FR-ATT-06 [C]`)

- **FR Coverage:** `FR-ATT-01 (M)` per-period marking from timetable · `FR-ATT-02 (M)` edit window + HOD approval & audit · `FR-ATT-03 (M)` subject & overall % calculation · `FR-ATT-04 (M)` `< 75%` alerts to student/parent · `FR-ATT-05 (M)` daily absentees/monthly register/shortage/condonation reports · `FR-ATT-06 (C)` biometric staff attendance import.
- **What / Story:** Per-period attendance marking, late-edit governance, real-time `< 75%` alerts, condonation tracking, and optional biometric staff sync. *As a Faculty member, I want to mark attendance from my timetable in under a minute.*
- **Screens (`DESIGN.md`):** My Periods (Today), Marking Grid (`P`/`A`/`L`/`OD`, mark-all-present), Edit-Request Dialog, HOD Approval Queue, Attendance Reports (Absentees, Register, Shortage, Condonation), `[C]` Biometric Sync Status/Import Screen.
- **Tables / Endpoints:** `AttendanceSessions, AttendanceDetails, AttendanceEditRequests, AttendanceAlerts, AttendanceCondonations, EmployeeAttendance, BiometricSyncLogs, Notifications` · `/api/v1/attendance/*`, `/attendance/condonations`, `/attendance/biometric-import`.
- **Build Order:** 1) schema + TVP SP (`usp_ATT_Attendance_SaveBulk`) → 2) marking API → 3) grid UI → 4) % calculation SP → 5) Outbox `< 75%` shortage alert worker (`Notifications.DedupeKey`) → 6) edit window + HOD approval + condonation tracking (`AttendanceCondonations`) → 7) reports (PDF/Excel) → 8) `[C]` scheduled biometric staff attendance CSV/DB import (`EmployeeAttendance`, `BiometricSyncLogs`, `FR-ATT-06`, Sprint 7 capacity permitting).
- **Edge Cases / Validation:** Duplicate session for same section/period/date → `409`; unallocated faculty → `403`; student not in section rejected; holiday check; edit after configurable window requires HOD approval (`AttendanceEditRequests`); concurrent edit protection (`ROWVERSION`); configurable threshold (default `75%`); alert deduplication via `DedupeKey` prevents spam on re-saves.
- **Acceptance Checklist:**
  - [ ] `[M]` Given `76%` attendance, marking Absent drops below `75%` → student and parent alerted via Outbox within `15 minutes` (`§18.1`)
  - [ ] `[M]` Late edits require HOD approval and write `AuditLog`; duplicate session returns `409`
  - [ ] `[M]` Subject-wise and overall % match hand calculation; daily absentees, monthly register, shortage, and condonation reports export to PDF/Excel
  - [ ] `[C]` Biometric import parses CSV/DB feed idempotently into `EmployeeAttendance` and logs outcomes in `BiometricSyncLogs` (`FR-ATT-06`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F8 — Examinations & Results (`FR-EXM-01..04, 06, 07 [M]; FR-EXM-05, 08 [S]`)

- **FR Coverage:** `FR-EXM-01 (M)` exam types & weightage · `FR-EXM-02 (M)` date sheets/rooms/invigilators · `FR-EXM-03 (M)` eligibility-gated hall tickets · `FR-EXM-04 (M)` TVP/Excel marks entry + lock · `FR-EXM-05 (S)` moderation/re-evaluation workflow · `FR-EXM-06 (M)` SGPA/CGPA/backlog processing · `FR-EXM-07 (M)` approved publishing + PDF grade card · `FR-EXM-08 (S)` result analytics.
- **What / Story:** End-to-end exam lifecycle from setup and eligibility-gated hall tickets to locked marks, SGPA/CGPA processing, moderation/re-evaluation, and analytics. *As an Exam Controller, I want system-computed results per university regulation, so publication takes `<= 7 days`.*
- **Screens (`DESIGN.md`):** Exam Setup & Schedule, Hall Ticket Generation + Exception Report, Marks Entry Grid / Excel Upload, Lock & Approval, `[S]` Moderation / Re-evaluation Queue, Result Processing & Publish, Student Grade Card PDF, `[S]` Result Analytics Dashboard.
- **Tables / Endpoints:** `ExamTypes, Exams, ExamSchedules, HallTickets, Marks` (incl. `IsMalpractice`), `Results, ResultDetails, Revaluations` · `/api/v1/exams/*`, `/exams/{examId}/revaluations`, `/exams/{examId}/analytics`, `/students/{id}/results`.
- **Build Order:** 1) exam types/exams → 2) schedules/rooms/invigilators → 3) hall tickets with attendance & fee-due eligibility checks → 4) marks entry / Excel upload (TVP) + lock → 5) `[S]` moderation/re-evaluation (`Revaluations`) → 6) result processing SP (`SGPA`/`CGPA`/backlogs) → 7) approved publish + `QuestPDF` grade card → 8) `[S]` result analytics (pass %, toppers, subject-wise distribution).
- **Edge Cases / Validation:** Marks `> max` rejected; Absent/`IsMalpractice` flags handled explicitly in grading; Excel upload with unknown student rejected with row report; edits blocked after lock (`409` unless re-opened via audited Exam Controller moderation/re-evaluation); backlog (`arrears`) tracking; rounding rules matched to `GradeSchemes`; withheld results hidden from portal.
- **Acceptance Checklist:**
  - [ ] `[M]` Hall ticket withheld for fee dues or attendance `< 75%` (without approved condonation) and listed in exception report (`§18.1`)
  - [ ] `[M]` Marks entry validates rows and blocks edits once locked; `SGPA`/`CGPA` matches COE golden test dataset for `100%` of records (`§18.1`)
  - [ ] `[M]` Published results visible to student/parent with downloadable PDF grade card
  - [ ] `[S]` Moderation/re-evaluation updates marks with `AuditLog` trail and triggers clean result recalculation (`FR-EXM-05`); analytics show pass %, toppers, and subject breakdown (`FR-EXM-08`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F9 — Fees & Payments (`FR-FEE-01..06, 08 [M]; FR-FEE-07 [S]`)

- **FR Coverage:** `FR-FEE-01 (M)` fee structures · `FR-FEE-02 (M)` term demands & installments · `FR-FEE-03 (M)` concessions/scholarships workflow · `FR-FEE-04 (M)` online PG payment + webhook · `FR-FEE-05 (M)` counter collection + auto-numbered PDF receipt · `FR-FEE-06 (M)` late fee rules & due reminders · `FR-FEE-07 (S)` refunds/cancellations with approval · `FR-FEE-08 (M)` fee reports & Tally export.
- **What / Story:** Fee structures, term demands, concessions, online gateway & counter collections, late fees, refunds, and Tally accounting export. *As a parent, I want to pay fees online and get an instant PDF receipt.*
- **Screens (`DESIGN.md`):** Fee Structures, Demand Generation, Concession Queue, Counter Collection, Portal Dues & Pay, Receipt PDF, `[S]` Refund Request & Approval Queue, Fee Reports & Tally Export.
- **Tables / Endpoints:** `FeeHeads, FeeStructures, FeeStructureDetails, StudentFeeDemands, Payments, PaymentDetails, Concessions, Refunds, LateFeeRules, FeeReminders, AccountingExports, PaymentWebhookEvents, IdempotencyKeys` · `/api/v1/fees/*`, `/fees/payments` (with `/fees/payments/online/initiate` flow), `/fees/payments/webhook`, `/fees/refunds`, `/fees/reports/*`, `/fees/export/tally`.
- **Build Order:** 1) fee structures → 2) demand generation (fixing `StudentFeeDemands` unique constraint to allow multiple library fines per term) → 3) counter payment + `SEQUENCE`-numbered PDF receipt → 4) concessions → 5) gateway initiate (`POST /fees/payments/online/initiate` / `POST /fees/payments`) + raw-body HMAC webhook + `IdempotencyKeys` & filtered unique `Payments.IdempotencyKey` (`WHERE IdempotencyKey IS NOT NULL AND IsDeleted = 0`) → 6) late-fee rules + scheduled reminders (`FeeReminders`) → 7) `[S]` refunds & cancellations with approval (`Refunds`, `FR-FEE-07`) → 8) reports + Tally XML/Excel export (`AccountingExports`).
- **Edge Cases / Validation:** Partial payments supported; overpayment rejected; `Idempotency-Key` with identical payload returns cached original response (`200`/`201`), while key reuse with different payload returns `409`/`422`; duplicate/replayed webhook creates zero duplicate receipts (`PaymentWebhookEvents`); delayed callback reconciled; counter fallback when gateway unavailable; concurrent receipt numbers never collide (`SEQUENCE`); immutable ledger entries (refunds create reversal/refund rows, never delete settled payments).
- **Acceptance Checklist:**
  - [ ] `[M]` `INR 25,000` due paid online → demand marked paid, PDF receipt generated, email sent; duplicate webhook creates zero duplicate receipts (`§18.1`)
  - [ ] `[M]` Invalid webhook HMAC signature returns `401` and is logged; concurrent counter receipts never share a receipt number
  - [ ] `[M]` Daily collection, head-wise, defaulters, outstanding reports and Tally export match ledger `100%`
  - [ ] `[S]` Refund/cancellation workflow requires Accountant/Finance approval, updates demand/ledger cleanly, and records audit trail (`FR-FEE-07`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F10 — Library (`FR-LIB-01..03 [M]; FR-LIB-04 [S]`)

- **FR Coverage:** `FR-LIB-01 (M)` book/journal catalogue & barcode · `FR-LIB-02 (M)` issue/return/renew + borrowing limits · `FR-LIB-03 (M)` overdue/lost fines linked to student dues · `FR-LIB-04 (S)` OPAC search & book reservations.
- **What / Story:** Book cataloguing, barcode circulation, OPAC search & holds, and automatic fine linkage to student dues. *As a Librarian, I want overdue and lost-book fines linked directly to student fee dues.*
- **Screens (`DESIGN.md`):** Catalogue & Copies, Issue/Return/Renew, Fines & Clearance, Member History, `[S]` OPAC Search & Hold Queue.
- **Tables / Endpoints:** `Books, BookCopies, Members, Issues, Reservations, Fines, StudentFeeDemands` · `/api/v1/library/*`, `/library/opac`, `/library/reservations`.
- **Build Order:** 1) catalogue + copies → 2) members → 3) issue/return/renew + borrowing limits → 4) overdue/lost-book fines → fee demand linkage → 5) `[S]` OPAC search + FIFO reservation queue (`Reservations`, `FR-LIB-04`).
- **Edge Cases / Validation:** Member borrowing limit by type; copy already issued (`409`); lost-book status & replacement fine; renewal limit and active-reservation block (cannot renew if another member holds a reservation); barcode scanner keyboard input; multiple library fines per term supported in `StudentFeeDemands`.
- **Acceptance Checklist:**
  - [ ] `[M]` Borrowing/renewal limits enforced by member type; overdue/lost fines compute accurately and appear in `StudentFeeDemands`
  - [ ] `[S]` Students/faculty can search OPAC and reserve issued copies with FIFO hold expiry (`FR-LIB-04`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F11 — Communication & Notices (`FR-COM-01, 02 [M]; FR-COM-03 [S]; FR-COM-04 [C]`)

- **FR Coverage:** `FR-COM-01 (M)` targeted notices/circulars · `FR-COM-02 (M)` templated email/SMS & in-app bell · `FR-COM-03 (S)` academic events calendar · `FR-COM-04 (C)` grievance/helpdesk tickets.
- **What / Story:** Targeted institutional notices, multi-channel templated notifications, academic events calendar, and optional grievance helpdesk. *As an Admin, I want targeted notices and automated alerts delivered reliably across in-app, email, and SMS.*
- **Screens (`DESIGN.md`):** Notice Composer (audience + channels), Notice Board, Notification Bell, Template Admin, `[S]` Academic Events Calendar, `[C]` Grievance / Helpdesk Tickets.
- **Tables / Endpoints:** `Notices, NoticeTargets, Notifications` (with `DedupeKey`, `MaxAttempts`, `NextRetryOn`, `ProviderMessageId`), `MessageTemplates` (`UQ(Code, Channel)`), `Events, Grievances` · `/api/v1/notices`, `/notifications`, `/message-templates`, `/events`, `/grievances`.
- **Build Order:** 1) templates (`UQ(Code, Channel)`) → 2) Outbox queue worker + retry/backoff (`MaxAttempts`, `NextRetryOn`) → 3) in-app bell → 4) email (`MailKit`/SMTP) + SMS (TRAI DLT) → 5) targeted notices → 6) `[S]` academic events calendar (`Events`, `FR-COM-03`) → 7) `[C]` grievance/helpdesk tickets (`Grievances`, `FR-COM-04`, Sprint 7 capacity permitting).
- **Edge Cases / Validation:** DLT-approved template IDs enforced for SMS; failed sends retry with exponential backoff before marking `Failed`; DPDP opt-out/consent checks; `DedupeKey` prevents duplicate alerts; large target audiences batched asynchronously.
- **Acceptance Checklist:**
  - [ ] `[M]` Only targeted roles/departments/programs/batches see targeted notices; failed deliveries retry and record status; unread bell count accurate
  - [ ] `[S]` Academic events calendar displays holidays, exam dates, and campus events by role (`FR-COM-03`)
  - [ ] `[C]` Grievance tickets track `Open > InProgress > Resolved > Closed` with SLA timestamps (`FR-COM-04`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F12 — Student & Parent Portal (`FR-POR-01..03 [M]; FR-POR-04 [S]`)

- **FR Coverage:** `FR-POR-01 (M)` self-service dashboard · `FR-POR-02 (M)` receipt/hall-ticket/grade-card/certificate downloads · `FR-POR-03 (M)` parent multi-ward linkage · `FR-POR-04 (S)` profile update requests requiring admin approval.
- **What / Story:** Unified self-service portal for students and linked parents, including document downloads and moderated profile updates. *As a student/parent, I want one portal to view academics, pay fees, download documents, and request profile corrections.*
- **Screens (`DESIGN.md`):** Portal Dashboard, Ward Switcher (Parent), Document Downloads Center, `[S]` Profile Update Request Form & Registrar Approval Queue.
- **Tables / Endpoints:** Composes existing tables + `ProfileUpdateRequests` · `/api/v1/portal/*`, `/portal/profile-update-requests`.
- **Build Order:** 1) portal summary API → 2) dashboard UI cards → 3) secure document downloads (receipts, hall tickets, grade cards, certificates) → 4) parent multi-ward switcher → 5) `[S]` profile update requests + admin approval workflow (`ProfileUpdateRequests`, `FR-POR-04`).
- **Edge Cases / Validation:** Parent with multiple wards; ward status change (`Transferred`/`Passed-out`); empty initial state; IDOR prevention (`studentId` / `wardId` validated server-side against authenticated JWT user claims, never trusted from query/body).
- **Acceptance Checklist:**
  - [ ] `[M]` Student sees only own data; parent sees only linked wards; forged `studentId` returns `403`
  - [ ] `[M]` Receipts, hall tickets, grade cards, and issued certificates download securely
  - [ ] `[S]` Profile update requests route through Registrar approval before updating `Students` and emit `AuditLog` (`FR-POR-04`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F13 — Dashboards, Reports & Audit (`FR-RPT-01, 02, 04 [M]; FR-RPT-03 [S]`)

- **FR Coverage:** `FR-RPT-01 (M)` role-based KPI dashboards · `FR-RPT-02 (M)` filtered standard reports (PDF/Excel) · `FR-RPT-03 (S)` NAAC/AICTE/University regulatory templates · `FR-RPT-04 (M)` audit log viewer.
- **What / Story:** Real-time management KPIs, PDF/Excel MIS reports, regulatory templates, and immutable 7-year audit trail. *As a Principal, I want real-time KPIs and < 1-day NAAC/AICTE/University reporting.*
- **Screens (`DESIGN.md`):** Role Dashboards (`Chart.js 4.6.2`), Reports Hub, `[S]` Regulatory Report Templates (NAAC/AICTE/University), Audit Log Viewer.
- **Tables / Endpoints:** Read-model SPs (`usp_RPT_*`), `AuditLog`, `LoginAudit` · `/api/v1/reports/dashboard`, `/reports/*`, `/reports/regulatory/*`, `/audit-logs`.
- **Build Order:** 1) KPI read-model SPs + `IMemoryCache` short TTL → 2) role dashboard UI → 3) PDF (`QuestPDF 2026.9.2`) & Excel (`ClosedXML 0.105.1`) export framework → 4) `[S]` NAAC/AICTE/University regulatory templates (`FR-RPT-03`) → 5) read-only `AuditLog` viewer with filters and before/after JSON diff.
- **Edge Cases / Validation:** Streaming large Excel exports to avoid IIS/API memory spikes; mandatory date-range bounds; strict role restrictions; `AuditLog` & `LoginAudit` are append-only (exempt from `IsDeleted`/`Modified*`, retained `>= 7 years` per `NFR-10`).
- **Acceptance Checklist:**
  - [ ] `[M]` Dashboards load `< 2 s` and reports `< 10 s` on `10,000`-student dataset (`NFR-01`, `NFR-02`)
  - [ ] `[M]` Audit viewer filters by user, action, entity, date range and displays old/new JSON, timestamp, and IP (`FR-RPT-04`)
  - [ ] `[S]` Regulatory templates generate NAAC/AICTE/University reports accurately in `< 10 s` (`FR-RPT-03`)
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## F14 — Hostel & Transport (`FR-HST-01, 02 [S]; FR-TRN-01, 02 [S]`)

- **FR Coverage:** `FR-HST-01 (S)` hostel/block/room/bed allocation & vacate · `FR-HST-02 (S)` hostel & mess fee linkage · `FR-TRN-01 (S)` routes/stops/vehicles/drivers & student assignment · `FR-TRN-02 (S)` transport fee linkage by route/stop.
- **What / Story:** Manage hostel rooms/beds and campus transport routes/vehicles with automatic student fee demand linkage (`BR-09`). *As a Hostel/Transport Warden, I want to allocate rooms and transport routes with automatic fee billing, so occupancy and dues stay accurate.*
- **Screens (`DESIGN.md`):** Hostel/Block/Room & Bed Capacity Manager, Room Allocation & Vacate Dialog, Mess Charge Posting, Transport Routes/Stops/Vehicles/Drivers Manager, Student Route Assignment, Occupancy & Route Reports.
- **Tables / Endpoints:** `Hostels, Rooms, HostelAllocations, Routes, Stops, Vehicles, TransportAllocations, StudentFeeDemands` · `/api/v1/hostels/*`, `/hostel-allocations/*`, `/routes/*`, `/vehicles/*`, `/transport-allocations/*`.
- **Build Order:** 1) hostel/block/room masters → 2) bed allocation/vacate + `ROWVERSION` & filtered active unique index (`WHERE ToDate IS NULL AND IsDeleted = 0`) → 3) hostel & mess fee linkage (`StudentFeeDemands`) → 4) routes/stops/vehicles/drivers → 5) student route assignment + filtered active unique index → 6) route/stop fee linkage → 7) occupancy & route reports.
- **Edge Cases / Validation:** Bed capacity concurrency (`ROWVERSION` / `UPDLOCK`) prevents over-allocation; duplicate active hostel or transport allocation for same student blocked (`409`); vacate date earlier than allocation date rejected (`400`); pro-rata/monthly mess charge posting; vehicle seating capacity check; Warden RBAC scoping (`WRD`).
- **Acceptance Checklist:**
  - [ ] `[S]` Concurrent allocation cannot exceed room bed capacity or vehicle seat capacity (`FR-HST-01`, `FR-TRN-01`)
  - [ ] `[S]` Duplicate active hostel or transport allocation for the same student is blocked (`409`)
  - [ ] `[S]` Hostel, mess, and transport fees automatically create/update `StudentFeeDemands` and appear in Student/Parent Portal dues (`FR-HST-02`, `FR-TRN-02`)
  - [ ] `[S]` Vacating/unassigning records `ToDate` and updates live occupancy/route counts
  - [ ] `[Upgrade]` Per-Slice NFR Gate passed

---

## Release 2.0 & Future Enhancements Backlog (Out of Release 1.0 Scope)

Per `CMS-PRD-BRD-001` v1.0 §§4.2–4.3, the following capabilities are explicitly **excluded from Release 1.0** and tracked in the Release 2.0 / Future Enhancements backlog:

1. **Native Android / iOS Mobile Applications (`Release 2.0`)** — Release 1.0 serves mobile users via responsive web (`360–1920 px`, `BR-11`, `NFR-06`).
2. **Full LMS / Moodle Integration & Online Classes** — Course delivery/video lectures outside Release 1.0 scope.
3. **Online Proctored Examinations** — Remote proctoring and browser lockdown deferred beyond Release 1.0.
4. **AI-Based Student Dropout Prediction** — Predictive ML analytics deferred until multi-year historical data accumulates.
5. **Placement Cell & Campus Recruitment Module** — Corporate drives, resumes, and offer tracking.
6. **Dedicated Alumni Portal** — Beyond the `Passed-out (Alumni)` SIS status flag (`FR-STU-04`).
7. **Research & Publication Tracking** — Faculty publications, patents, and grant management.

**Backlog Promotion & Slice Entry Gate (`[Production-Grade Upgrade]`):** No item above may enter development until approved via formal Change Request (`GOVERNANCE_RISK_CHANGE.md` §7 CCB), added to `PRD.md`, `TRACEABILITY_MATRIX.md`, `DATABASE.md`, `API.md`, and `DESIGN.md`, and expanded into a full `F15+` slice in this guide.
