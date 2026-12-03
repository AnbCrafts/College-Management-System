# College Management System (CMS) — Product Requirements Document

## Document Control `[Baseline: CMS-PRD-BRD-001 v1.0]`

| Attribute | Value |
|---|---|
| **Document ID** | `CMS-PRD-BRD-001` (Engineering PRD Distillation — `docs/PRD.md`) |
| **Baseline Version** | `1.2 (02-Dec-2026)` — aligned to `CMS_PRD_BRD_v1.0.pdf` + Updated `.NET 10 LTS` Tech Stack |
| **Classification** | Internal - Confidential |
| **Status** | Baseline for Stakeholder Approval & Build |
| **Prepared By** | Project Manager, PMO (with Solution Architect & Business Analyst alignment) |
| **Primary Authority** | `CMS-PRD-BRD-001` v1.0 is the authoritative business and product baseline. Wherever any planning document disagrees with `CMS-PRD-BRD-001` v1.0, `CMS-PRD-BRD-001` v1.0 takes precedence (except where superseded by approved tech-stack modernization in `v1.2`). |

### Revision History `[Baseline: CMS-PRD-BRD-001 v1.0]`

| Version | Date | Author | Description |
|---|---|---|---|
| `0.1` | `10-Nov-2026` | Project Manager | Initial draft from discovery workshops |
| `0.5` | `20-Nov-2026` | PM / Business Analyst | Module requirements, NFRs, architecture added |
| `1.0` | `01-Dec-2026` | Project Manager | Baseline version issued for stakeholder sign-off |
| `1.1 (Doc-Suite Sync)` | `02-Dec-2026` | PMO / Architecture Team | `[Production-Grade Upgrade]` Full alignment of all 79 FRs, BR-01..11, NFR-01..12, §18.1 acceptance scenarios, canonical `ApplicationNo` flow, and R2 Dec 2026 LTS stack standardization |
| `1.2 (Tech Stack Modernization)` | `02-Dec-2026` | Architecture Team | `[Tech Stack Upgrade]` Upgraded `CMS.Web` to **ASP.NET Core MVC / Razor Pages (`.NET 10 LTS`)**, `CMS.Models` to **`.NET 10 LTS`**, UI to **Tailwind CSS v4**, Data Access strictly retained as **pure ADO.NET (`Microsoft.Data.SqlClient 8.0.0`) + Stored Procedures only** (zero ORM), PDF/Excel to **QuestPDF + ClosedXML**, Background Jobs to **`IHostedService` / Hangfire**, and Testing to **xUnit + Playwright** |

### Approval & Sign-Off Summary `[Baseline: CMS-PRD-BRD-001 v1.0]` (§2, §22)

Formal sign-off attestation and PMO signatory tracking live in `GOVERNANCE_RISK_CHANGE.md` §2 across the 6 mandatory governance roles: **Project Sponsor (Principal / Director)**, **Registrar / Head of Administration**, **Head / Controller of Examinations**, **Finance Controller**, **IT Head / Solution Architect**, and **Project Manager**.

### Labeling Legend & Release Tier Scheme `[Baseline + Production-Grade Upgrade]`

- **`[Baseline: CMS-PRD-BRD-001 v1.0]`**: Requirements, KPIs, architecture constraints, NFRs, risks, and schedules originating directly from `CMS-PRD-BRD-001` v1.0.
- **`[Production-Grade Upgrade]`**: Engineering, security, resilience, operational, and `.NET 10 LTS` stack standardizations added beyond the baseline PDF text to make the specification production-ready.
- **Release Tier Scheme (`MoSCoW` per PDF §§4.1–4.3, §7, §16):**
  - **Release 1.0 — Must (`M`)**: **55 FRs** — Mandatory for Milestone `M4` (Feature Complete) and `M6` (Go-Live).
  - **Release 1.0 — Should (`S`)**: **21 FRs** — In Release 1.0 scope, scheduled in Phase 7 / Sprint 7 (`W20–W21`) or earlier sprints where capacity permits.
  - **Release 1.0 — Could (`C`)**: **3 FRs** (`FR-FAC-06`, `FR-ATT-06`, `FR-COM-04`) — In Release 1.0 Sprint 7 if capacity permits without jeopardizing `M4`.
  - **Release 2.0 / Future Enhancements Backlog**: Native Android/iOS mobile apps and PDF §4.3 backlog items (LMS, online proctored exams, AI dropout prediction, placement cell, alumni portal, research tracking).

**Related Planning Documents:** `FEATURES.md`, `PLAN.md`, `GOVERNANCE_RISK_CHANGE.md`, `TRACEABILITY_MATRIX.md`, `SYSTEM_DESIGN.md`, `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, `AUTH_SECURITY.md`, `DESIGN.md`, `INTEGRATIONS.md`, `OPERATIONS_RUNBOOK.md`, `DATA_MIGRATION.md`, `TESTING.md`, `README.md`.

---

## 1. Business Context, As-Is Pain Points & Problem Statement `[Baseline: CMS-PRD-BRD-001 v1.0 §§1–2]`

### 1.1 Problem Statement

The college lacks an integrated system of record. Admissions, student records, attendance, timetable, examinations, fees, library, hostel, transport, and communication currently run on disconnected spreadsheets, paper registers, and standalone tools. This fragmentation increases administrative cost, creates duplicate data entry, delays merit lists (`2–3 weeks`) and examination results (`4–6 weeks`), causes fee revenue leakage, delays attendance-shortage alerts, leaves management without a unified real-time view, and consumes weeks of manual compilation per NAAC/AICTE/University audit cycle.

> **Scope Clarification on "HR/Payroll" (`[Baseline: CMS-PRD-BRD-001 v1.0 §4.2]`):** While §1 Executive Summary references HR/payroll in the broad institutional context, §4.2 and §7.5 explicitly scope Release 1.0 Faculty & Staff Management to employee profiles, subject allocation, workload reporting, leave management (`FR-FAC-01..04`), and monthly attendance/leave export to an external payroll system (`FR-FAC-05`). A full statutory payroll calculation engine is **Out of Scope** for Release 1.0.

### 1.2 Current State (As-Is) vs. Future State (To-Be)

| Area | Current Practice (As-Is) | Pain Point / Impact |
|---|---|---|
| **Admissions** | Paper forms, manual merit lists in Excel | `2–3 weeks` to publish merit list; data entry errors |
| **Student records** | Files per department, multiple spreadsheets | No single student view; duplicated data |
| **Attendance** | Paper registers, monthly consolidation | Shortage alerts reach students too late |
| **Examinations** | Marks collected on paper/Excel | Result publication takes `4–6 weeks`; errors in grade calculation |
| **Fees** | Cash counter + bank challans, manual ledger | Leakage, slow reconciliation, no due alerts |
| **Library** | Manual card system | Lost books, no fine tracking |
| **Communication** | Notice boards, ad-hoc WhatsApp groups | Parents not informed; no audit trail |
| **Reporting** | Manually compiled for NAAC/AICTE/University | Weeks of effort per audit cycle |

**Future State (To-Be):** A single, role-based web application in which every student, faculty, and staff record is created once and reused across modules; transactions (attendance, marks, fees) are captured at source; and dashboards give real-time visibility to management, with self-service portals for students and parents.

---

## 2. Stakeholders, Personas & 11-Role RBAC Matrix `[Baseline: CMS-PRD-BRD-001 v1.0 §5]`

### 2.1 Primary Developer Personas `[Production-Grade Upgrade]`

- **P1 — Ramesh, Registrar / Admin Office (Business Owner):** Handles admissions, student records, and certificates. Wants one student record created once and reused across modules, merit lists generated in minutes, and PDF certificates on demand.
- **P2 — Dr. Anita, Faculty / HOD:** Teaches 3–4 subjects, marks attendance each period from her timetable, and enters marks. Wants attendance entry in under a minute, validated marks entry with Excel upload, and zero re-keying.
- **P3 — Priya, Student (and Parent Mr. Sharma):** Wants one self-service dashboard for today's timetable, attendance %, results, fee dues, and notices; wants to pay fees online and download instant receipts; parent sees ward attendance and dues and can pay online.

*Secondary roles represented in the RBAC matrix:* Exam Controller, Accountant, Management / Principal, Librarian, Hostel / Transport Warden, Super Admin, and IT Department (full 8-group Stakeholder Register with engagement cadence in `GOVERNANCE_RISK_CHANGE.md` §3).

### 2.2 Complete 11-Role RBAC Summary `[Baseline: CMS-PRD-BRD-001 v1.0 §5.2]`

| # | Role | Key Permissions Summary |
|---|---|---|
| 1 | **Super Admin (`SA`)** | Full system configuration, user & role management, master data, audit logs |
| 2 | **Management / Principal (`MGT`)** | Read-only dashboards across all modules, approvals (concessions, leave) |
| 3 | **Registrar / Admin Staff (`REG`)** | Admissions, student records, certificates, notices |
| 4 | **HOD (`HOD`)** | Department timetable, subject allocation, attendance & marks approval, department reports |
| 5 | **Faculty (`FAC`)** | Own timetable, mark attendance, enter marks, view class lists, apply leave |
| 6 | **Exam Controller (`EXC`)** | Exam schedule, hall tickets, moderation, result processing and publishing |
| 7 | **Accountant (`ACC`)** | Fee structures, invoices, collections, refunds, fee reports |
| 8 | **Librarian (`LIB`)** | Catalogue, issue/return/renew, reservations, fines |
| 9 | **Hostel / Transport Warden (`WRD`)** | Room/route allocation, related hostel/mess/transport fees |
| 10 | **Student (`STU`)** | Profile, timetable, attendance, results, fee payment, library OPAC/status, notices |
| 11 | **Parent / Guardian (`PAR`)** | Ward's attendance, results, fees, notices (read-only + online fee payment) |

*(Endpoint-level permissions and record-level ownership policies are specified in `AUTH_SECURITY.md` §3 and `API.md`.)*

---

## 3. Business Objectives (`BO-01..08`), Business Requirements (`BR-01..11`) & Project Scope `[Baseline: CMS-PRD-BRD-001 v1.0 §§3, 4, 6]`

### 3.1 Business Objectives (`BO-01..08`)

| ID | Business Objective | KPI / Success Metric | Target |
|---|---|---|---|
| `BO-01` | Reduce administrative effort | Manual data-entry hours per month | `-60%` within 6 months of go-live |
| `BO-02` | Faster examination results | Days from last exam to result publication | `<= 7 days` |
| `BO-03` | Improve fee collection | On-time fee collection rate | `>= 95%`; online share `>= 70%` |
| `BO-04` | Improve attendance compliance | Students below `75%` identified in real time | `100%` daily alerting |
| `BO-05` | Single source of truth | Duplicate student records | `0` duplicates (unique enrolment no.) |
| `BO-06` | Regulatory readiness | Time to compile NAAC / University reports | `< 1 day` (system-generated) |
| `BO-07` | Stakeholder satisfaction | User satisfaction survey (students, parents, staff) | `>= 4.0 / 5` |
| `BO-08` | System adoption | Active monthly users vs. provisioned | `>= 85%` by month 3 |

### 3.2 Business Requirements (`BR-01..11`)

| ID | Business Requirement | Priority | Mapped Objectives |
|---|---|---|---|
| `BR-01` | The college shall operate admissions online, from application to enrolment. | Must | `BO-01, BO-05` |
| `BR-02` | Every student shall have one unique record reused across all modules. | Must | `BO-05` |
| `BR-03` | Attendance shall be captured per subject per period by faculty at source. | Must | `BO-04` |
| `BR-04` | Examination marks, grading and results shall be computed by the system per university rules. | Must | `BO-02` |
| `BR-05` | Students/parents shall be able to pay fees online and receive instant receipts. | Must | `BO-03` |
| `BR-06` | Management shall have real-time dashboards for admissions, attendance, results and finance. | Must | `BO-06` |
| `BR-07` | The system shall generate regulatory reports (NAAC/AICTE/University formats). | Should | `BO-06` |
| `BR-08` | The system shall notify stakeholders automatically via email/SMS. | Should | `BO-04, BO-07` |
| `BR-09` | Library, hostel and transport shall be managed and linked to student fees. | Should | `BO-01` |
| `BR-10` | All data changes shall be auditable (who, what, when). | Must | Compliance |
| `BR-11` | The system shall be accessible on desktop and mobile browsers. | Must | `BO-07, BO-08` |

### 3.3 Project Scope (Release 1.0 vs. Out of Scope vs. Release 2.0 Backlog)

**In Scope (Release 1.0 — §4.1):**
- Authentication, authorization and role-based access control (RBAC) across 11 roles
- Master data: academic years, departments, programs, courses/subjects, sections, batches, grading schemes, fee heads, holidays
- Admissions: online application, document upload, merit list, admission confirmation, auto-enrolment
- Student Information System (SIS): profile, guardian details, documents, promotion, transfer, alumni flag, certificates, Student 360
- Faculty & staff management: profiles, subject allocation, workload, leave management, payroll export
- Timetable management, clash detection, substitutions, and class scheduling
- Attendance: subject-wise daily attendance, edit window/HOD approval, shortage alerts (`< 75%`), reports
- Examinations: exam schedule, hall tickets, marks entry, moderation/re-evaluation, grading (`CGPA`/`SGPA`), results, mark sheets, analytics
- Fees: fee structures, invoices/demands, concessions/scholarships, online & counter payments, receipts, late fees, refunds, dues, Tally export
- Library: catalogue, issue/return/renew, OPAC & reservations, fines linked to dues
- Hostel and Transport: room/route allocation and fees/mess linkage
- Notices, events, grievances (capacity-gated), and notifications (email/SMS/in-app)
- Student and Parent self-service portal
- Dashboards and standard/regulatory MIS reports (`PDF`/`Excel` export)
- Audit trail and system administration

**Out of Scope (Release 1.0 — §4.2):**
- Native Android / iOS mobile apps (responsive web only; mobile apps planned for Release 2.0)
- Full Learning Management System (LMS) / online classes and proctored online exams
- Full payroll statutory compliance engine (monthly attendance/leave export to existing payroll system only)
- Full general-ledger accounting (integration/export to Tally or equivalent instead)
- Migration of records older than 5 academic years (archived as read-only files per `DATA_MIGRATION.md`, distinct from forward `7-year` post-go-live audit retention under `NFR-10`)

**Future Enhancements (Release 2.0 / Backlog — §4.3):**
- Native Android / iOS mobile apps (`Release 2.0`)
- LMS integration (Moodle) and online classes
- Online proctored examinations
- AI-based student dropout prediction
- Placement cell & campus recruitment module
- Dedicated alumni portal
- Research & publication tracking

---

## 4. Functional Requirements by Release Tier & Complete 79-FR Catalog `[Baseline: CMS-PRD-BRD-001 v1.0 §7]`

### 4.1 Release Tier Summary

| Release Tier | Priority Tag | FR Count | Delivery Window (`PLAN.md`) | Gate Status |
|---|---|---|---|---|
| **Release 1.0 — Core Mandatory** | `Must (M)` | **55** | Sprints 1–6 (`W8–W19`) + Sprint 7 polish | Mandatory for `M4` Feature Complete & `M6` Go-Live |
| **Release 1.0 — High-Value Included** | `Should (S)` | **21** | Sprint 7 (`W20–W21`) or earlier sprints | In Release 1.0 scope; prioritized per Sprint 7 order (`OD-06`) |
| **Release 1.0 — Capacity-Gated** | `Could (C)` | **3** | Sprint 7 (`W20–W21`) if capacity permits | Built only if `M`/`S` gates remain green |
| **Total Release 1.0 Catalog** | `M + S + C` | **79** | **Sprints 1–7 (`W8–W21`)** | **100% traced in `TRACEABILITY_MATRIX.md`** |

### 4.2 Complete 79 Functional Requirements (`§7.1`–`§7.14`)

#### 7.1 Authentication, Authorization & User Management (`6 M, 2 S, 0 C = 8 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-AUTH-01` | Login with username/email and password; passwords hashed (PBKDF2/BCrypt/Argon2) with salt. | M | `BR-10, BR-11` | `F1` |
| `FR-AUTH-02` | JWT access token (15–30 min) + refresh token issued by Core API; ASP.NET Core MVC web app stores token in secure `HttpOnly` cookie. | M | `BR-11` | `F1` |
| `FR-AUTH-03` | Role-based and permission-based authorization on every page and API endpoint. | M | `BR-02, BR-10` | `F1` |
| `FR-AUTH-04` | Forgot/reset password via email OTP/link with expiry; force password change on first login. | M | `BR-11` | `F1` |
| `FR-AUTH-05` | Account lockout after 5 failed attempts; configurable password policy. | M | `BR-10` | `F1` |
| `FR-AUTH-06` | Admin can create users, assign roles, activate/deactivate, and reset passwords. | M | `BR-10` | `F1` |
| `FR-AUTH-07` | Two-factor authentication (OTP) for Admin, Accountant and Exam Controller roles. | S | `BR-10` | `F1` |
| `FR-AUTH-08` | Login history and session management (logout from all devices). | S | `BR-10` | `F1` |

#### 7.2 Master Data & Configuration (`4 M, 1 S, 0 C = 5 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-MST-01` | Manage academic years and semesters/terms; one active academic year at a time. | M | `BR-02` | `F2` |
| `FR-MST-02` | Manage departments, programs (UG/PG), courses/subjects (credits, type: theory/lab), sections and batches. | M | `BR-02` | `F2` |
| `FR-MST-03` | Configure grading schemes, grade points, pass criteria per program/regulation. | M | `BR-04` | `F2` |
| `FR-MST-04` | Configure fee heads, holidays calendar, institution profile and logo. | M | `BR-05` | `F2` |
| `FR-MST-05` | Bulk import masters from Excel templates with validation report. | S | `BR-02` | `F2` |

#### 7.3 Admissions (`6 M, 2 S, 0 C = 8 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-ADM-01` | Public online application form with program selection, personal, academic and guardian details. | M | `BR-01` | `F3` |
| `FR-ADM-02` | Document upload (photo, marksheets, ID, category certificates); type/size validation (PDF/JPG `<= 2 MB`). | M | `BR-01` | `F3` |
| `FR-ADM-03` | Application fee payment online; application number generated. *(Canonical workflow: `ApplicationNo` created in `PaymentPending` with `applicationToken` -> `Submitted` upon payment confirmation.)* | M | `BR-01, BR-05` | `F3` |
| `FR-ADM-04` | Application scrutiny workflow: `Submitted > Verified > Shortlisted > Admitted / Rejected`. | M | `BR-01, BR-10` | `F3` |
| `FR-ADM-05` | Merit list generation by configurable criteria (marks %, entrance score, category quota). | M | `BR-01` | `F3` |
| `FR-ADM-06` | On admission confirmation, auto-create student record with unique Enrolment/Roll No. | M | `BR-01, BR-02` | `F3` |
| `FR-ADM-07` | Applicant status tracking portal and email/SMS notifications at each stage. | S | `BR-01, BR-08` | `F3` |
| `FR-ADM-08` | Admission analytics: applications by program, source, category, conversion rate. | S | `BR-01, BR-06` | `F3` |

#### 7.4 Student Information System (`4 M, 2 S, 0 C = 6 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-STU-01` | Maintain student profile: personal, contact, guardian, academic history, documents, photo. | M | `BR-02` | `F4` |
| `FR-STU-02` | Search/filter students by enrolment no., name, program, batch, section, status. | M | `BR-02` | `F4` |
| `FR-STU-03` | Semester promotion (bulk) based on results and rules; detain/re-admit handling. | M | `BR-02, BR-04` | `F4` |
| `FR-STU-04` | Student status lifecycle: `Active`, `Detained`, `Transferred`, `Dropped`, `Passed-out (Alumni)`. | M | `BR-02, BR-10` | `F4` |
| `FR-STU-05` | Generate ID card, bonafide, transfer (TC) and character certificates as PDF. | S | `BR-02` | `F4` |
| `FR-STU-06` | Student 360 view: attendance, results, fees, library, hostel on one screen. | S | `BR-02, BR-06` | `F4` |

#### 7.5 Faculty & Staff Management (`3 M, 2 S, 1 C = 6 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-FAC-01` | Maintain employee profiles: personal, qualifications, experience, designation, department. | M | `BR-02` | `F5` |
| `FR-FAC-02` | Subject allocation to faculty per section/semester by HOD. | M | `BR-03` | `F5` |
| `FR-FAC-03` | Leave management: apply, approve/reject (HOD/Principal), leave balance. | M | `BR-10` | `F5` |
| `FR-FAC-04` | Faculty workload report (hours per week). | S | `BR-06` | `F5` |
| `FR-FAC-05` | Monthly attendance/leave export for the payroll system. | S | `BR-07` | `F5` |
| `FR-FAC-06` | Student feedback on faculty (anonymous, per subject). | C | `BR-06` | `F5` |

#### 7.6 Timetable (`3 M, 1 S, 0 C = 4 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-TT-01` | Define periods/slots, rooms/labs and working days. | M | `BR-03` | `F6` |
| `FR-TT-02` | Create class timetable per section with clash detection (faculty, room, section). | M | `BR-03` | `F6` |
| `FR-TT-03` | View timetable by section, faculty and room; print/export PDF. | M | `BR-03, BR-11` | `F6` |
| `FR-TT-04` | Substitute/arrangement assignment when faculty is on leave. | S | `BR-03` | `F6` |

#### 7.7 Attendance (`5 M, 0 S, 1 C = 6 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-ATT-01` | Faculty marks subject-wise attendance per period (`Present`/`Absent`/`Leave`/`OD`) from timetable. | M | `BR-03` | `F7` |
| `FR-ATT-02` | Edit window configurable (e.g., same day); later edits require HOD approval and are audited. | M | `BR-03, BR-10` | `F7` |
| `FR-ATT-03` | Automatic calculation of attendance % per subject and overall. | M | `BR-03` | `F7` |
| `FR-ATT-04` | Alerts to student/parent when attendance falls below threshold (default `75%`). | M | `BR-03, BR-08` | `F7` |
| `FR-ATT-05` | Reports: daily absentees, monthly register, shortage list, condonation list. | M | `BR-03, BR-06` | `F7` |
| `FR-ATT-06` | Staff attendance integration with biometric devices (import). | C | `BR-07` | `F7` |

#### 7.8 Examinations & Results (`6 M, 2 S, 0 C = 8 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-EXM-01` | Define exam types (`Internal`/`CIA`, `Mid-term`, `Practical`, `Semester-end`) and weightage. | M | `BR-04` | `F8` |
| `FR-EXM-02` | Exam scheduling with date sheet, room and invigilator allocation. | M | `BR-04` | `F8` |
| `FR-EXM-03` | Hall ticket generation with eligibility checks (attendance, fee dues). | M | `BR-04` | `F8` |
| `FR-EXM-04` | Marks entry by faculty with max-marks validation; bulk Excel upload; lock after submission. | M | `BR-04, BR-10` | `F8` |
| `FR-EXM-05` | Moderation/re-evaluation workflow with audit trail. | S | `BR-04, BR-10` | `F8` |
| `FR-EXM-06` | Result processing: totals, grades, `SGPA`/`CGPA`, pass/fail, backlog (arrears) tracking. | M | `BR-04` | `F8` |
| `FR-EXM-07` | Result publishing with approval; student view and PDF grade card / mark sheet. | M | `BR-04` | `F8` |
| `FR-EXM-08` | Result analytics: pass %, toppers, subject-wise performance. | S | `BR-04, BR-06` | `F8` |

#### 7.9 Fees & Finance (`7 M, 1 S, 0 C = 8 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-FEE-01` | Define fee structures by program, year, category (tuition, exam, hostel, transport, misc.). | M | `BR-05` | `F9` |
| `FR-FEE-02` | Generate student fee demands/invoices per term with due dates and installments. | M | `BR-05` | `F9` |
| `FR-FEE-03` | Concessions, scholarships and waivers with approval workflow. | M | `BR-05, BR-10` | `F9` |
| `FR-FEE-04` | Online payment via payment gateway (UPI/cards/net banking) with webhook reconciliation. | M | `BR-05` | `F9` |
| `FR-FEE-05` | Counter collection (cash/cheque/DD) with auto-numbered PDF receipts. | M | `BR-05` | `F9` |
| `FR-FEE-06` | Late fee / fine rules; due reminders via email/SMS. | M | `BR-05, BR-08` | `F9` |
| `FR-FEE-07` | Refunds and cancellations with approval. | S | `BR-05, BR-10` | `F9` |
| `FR-FEE-08` | Reports: daily collection, head-wise, defaulters, outstanding; export to accounting (Tally). | M | `BR-05, BR-06` | `F9` |

#### 7.10 Library (`3 M, 1 S, 0 C = 4 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-LIB-01` | Catalogue books/journals (ISBN, author, publisher, copies, rack location, barcode). | M | `BR-09` | `F10` |
| `FR-LIB-02` | Issue/return/renew with borrowing limits by member type; due-date calculation. | M | `BR-09` | `F10` |
| `FR-LIB-03` | Fines for overdue/lost books, linked to student dues. | M | `BR-09, BR-05` | `F10` |
| `FR-LIB-04` | OPAC search for students/faculty; reservation of issued books. | S | `BR-09` | `F10` |

#### 7.11 Hostel & Transport (`0 M, 4 S, 0 C = 4 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-HST-01` | Manage hostels, blocks, rooms, bed capacity; allocate/vacate students. | S | `BR-09` | `F14` |
| `FR-HST-02` | Hostel fee linkage and mess charges. | S | `BR-09, BR-05` | `F14` |
| `FR-TRN-01` | Manage routes, stops, vehicles, drivers; assign students to route/stop. | S | `BR-09` | `F14` |
| `FR-TRN-02` | Transport fee linkage by route/stop. | S | `BR-09, BR-05` | `F14` |

#### 7.12 Communication & Notices (`2 M, 1 S, 1 C = 4 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-COM-01` | Publish notices/circulars targeted by role, department, program, batch. | M | `BR-08` | `F11` |
| `FR-COM-02` | Email and SMS notifications through configurable templates; in-app notification bell. | M | `BR-08` | `F11` |
| `FR-COM-03` | Academic events calendar. | S | `BR-08` | `F11` |
| `FR-COM-04` | Grievance/helpdesk tickets with status tracking. | C | `BR-08` | `F11` |

#### 7.13 Student & Parent Portal (`3 M, 1 S, 0 C = 4 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-POR-01` | Dashboard: today's timetable, attendance %, latest results, fee dues, notices. | M | `BR-11` | `F12` |
| `FR-POR-02` | Download receipts, hall tickets, grade cards, certificates. | M | `BR-11` | `F12` |
| `FR-POR-03` | Parent login linked to one or more wards. | M | `BR-11` | `F12` |
| `FR-POR-04` | Profile update requests requiring admin approval. | S | `BR-02, BR-10` | `F12` |

#### 7.14 Reports, Dashboards & Audit (`3 M, 1 S, 0 C = 4 FRs`)

| Req. ID | Requirement Description | Priority | Mapped BR | Slice |
|---|---|---|---|---|
| `FR-RPT-01` | Role-based dashboards with KPIs and charts (admissions, attendance, results, collections). | M | `BR-06` | `F13` |
| `FR-RPT-02` | Standard reports with filters; export to PDF and Excel. | M | `BR-06` | `F13` |
| `FR-RPT-03` | Regulatory report templates (NAAC/AICTE/University). | S | `BR-07` | `F13` |
| `FR-RPT-04` | Audit log viewer: user, action, entity, old/new value, timestamp, IP address. | M | `BR-10` | `F13` |

*(Full end-to-end mapping from `BO-01..08` → `BR-01..11` → `FR-*` → `API.md` → `DATABASE.md` → `PLAN.md` → `TESTING.md` is maintained in `TRACEABILITY_MATRIX.md`.)*

---

## 5. Non-Functional Requirements (`NFR-01..12`) `[Baseline: CMS-PRD-BRD-001 v1.0 §8]`

| ID | Category | Requirement |
|---|---|---|
| `NFR-01` | **Performance** | `95%` of page loads `< 2 s` and API responses `< 500 ms` under normal load; reports `< 10 s`. |
| `NFR-02` | **Scalability** | Support `10,000` students, `1,000` staff and `1,500` concurrent users; horizontal scaling of API & Web behind load balancer. |
| `NFR-03` | **Availability** | `99.5%` uptime during academic hours (`7 AM - 10 PM`); planned maintenance windows announced `48 h` ahead. |
| `NFR-04` | **Security** | OWASP Top 10 mitigations; HTTPS/TLS 1.2+; JWT; anti-forgery tokens; parameterized queries and stored procedures only (`EF Core 10` + `Dapper`); encryption at rest (`TDE`) for PII. |
| `NFR-05` | **Privacy** | Compliance with applicable data protection law (India DPDP Act 2023); explicit consent capture; PII masked in logs. |
| `NFR-06` | **Usability** | Responsive (`Tailwind CSS v4` / `Bootstrap 5.3`) UI on `360 px` to `1920 px`; max 3 clicks to common tasks; WCAG 2.1 AA. |
| `NFR-07` | **Compatibility** | Latest two versions of Chrome, Edge, Firefox, Safari. |
| `NFR-08` | **Reliability / DR** | Daily full + hourly log backups; `RPO <= 1 h`, `RTO <= 4 h`; quarterly restore drill. |
| `NFR-09` | **Maintainability** | Layered architecture, coding standards, OpenAPI/Scalar docs, unit test coverage `>= 70%` for business logic. |
| `NFR-10` | **Auditability** | All create/update/delete operations audited; audit retained `7 years`. |
| `NFR-11` | **Logging & Monitoring** | Structured logging (`Serilog`), correlation IDs, health-check endpoints, alerting on errors. |
| `NFR-12` | **Localization** | Date/currency formats configurable (default `dd-MMM-yyyy`, `INR`); English UI, `.resx` localization ready. |

### 5.1 Updated `.NET 10 LTS` Technology Stack & Engineering Alignment `[Tech Stack Upgrade]`

All solution projects standardize on **`.NET 10 LTS`** (supported through `14-Nov-2028`), eliminating the legacy `.NET Framework 4.8.1` + `ASP.NET MVC 5.3.0` + `.NET Standard 2.0` bridge and enabling cross-platform deployment (Linux/Docker, Azure App Service, or Windows IIS):

| Layer | Standardized Technology (`v1.2`) | Notes & Engineering Rationale |
|---|---|---|
| **Web Frontend (`CMS.Web`)** | **ASP.NET Core MVC / Razor Pages (`.NET 10 LTS`)** | Cross-platform, native DI, built-in Data Protection, `HttpOnly`/`Secure`/`SameSite=Lax` auth cookies, SignalR client integration |
| **UI Styling** | **Tailwind CSS v4** *(or **Bootstrap 5.3**)* | Utility-first responsive UI (`360 px`–`1920 px`, WCAG 2.1 AA); never mix Bootstrap and Tailwind on the same page (`D-01`) |
| **Shared Models (`CMS.Models`)** | **`.NET 10 LTS`** (C# 14) | Full C# 14 features (`required`, records, primary constructors); no `.NET Standard 2.0` bridge needed |
| **Core API (`CMS.Api`)** | **`.NET 10 LTS`** (ASP.NET Core Web API + OpenAPI/Scalar + SignalR) | Built-in `.NET 10` OpenAPI + Scalar UI, `HybridCache` / `OutputCache`, rate limiting, and real-time SignalR hubs |
| **Data Access (`CMS.DataAccess`)** | **ADO.NET (`Microsoft.Data.SqlClient 8.0.0`) — Stored Procedures & TVPs only** | Zero ORM (`EF Core`/`Dapper` prohibited per `CMS-PRD-BRD-001 §9.5`); `CommandType.StoredProcedure` only against `CMS.usp_*` |
| **Database** | **`SQL Server 2025 (17.x) CU11`** (`SQL Server 2022 CU28` compatible) + **SSDT (`DacFx 170.6.60`) / DbUp** | `SEQUENCE`, `TVP`, `TDE`, `ROWVERSION`, `UPDLOCK/HOLDLOCK` for receipt/enrolment concurrency |
| **PDF / Reports / Excel** | **QuestPDF** + **ClosedXML** | Pure `.NET 10` cross-platform PDF generation (receipts, hall tickets, grade cards, certificates) and Excel bulk import/export; replaces legacy `wkhtmltopdf`/`Rotativa` |
| **Background Jobs & Outbox** | **`IHostedService` / Hangfire** (or **Quartz.NET**) | Reliable Outbox worker for async email/SMS, `< 75%` attendance alerts, and payment webhook retries |
| **Testing (`CMS.Tests`)** | **xUnit + FluentAssertions / Shouldly + Testcontainers (SQL Server) + Playwright** | Real SQL Server integration tests via Testcontainers + automated E2E and WCAG 2.1 AA (`axe-core`) checks |

- **Auth, Resilience & Concurrency:** Web auth cookie uses `HttpOnly`, `Secure`, `SameSite=Lax` (preventing cross-site payment gateway POST/redirect cookie loss) paired with a per-session silent-refresh lock (`SemaphoreSlim`/distributed lock). High-contention tables use `ROWVERSION`, receipt/enrolment numbers use `SEQUENCE` / `UPDLOCK, HOLDLOCK`, and notifications/attendance alerts dispatch via the Outbox background worker (`ARCHITECTURE.md`, `SYSTEM_DESIGN.md`).

---

## 6. User Stories & Key End-to-End Flows `[Baseline + Production-Grade Upgrade]`

### 6.1 Core User Stories

1. **Applicant:** As an applicant, I want to fill the admission form, upload documents, and pay the fee online, so I don't visit campus (`FR-ADM-01..03`).
2. **Registrar:** As a Registrar, I want to verify applications, generate a merit list by category/marks, and convert admitted applicants into students in one action (`FR-ADM-04..06`).
3. **Registrar:** As a Registrar, I want to search any student and promote whole batches per rules, so student data stays clean (`FR-STU-02, FR-STU-03`).
4. **Registrar:** As a Registrar, I want to generate PDF ID cards, bonafide, transfer, and character certificates on demand (`FR-STU-05`). `[Should]`
5. **HOD:** As an HOD, I want to allocate subjects and build a clash-free timetable, so no room or faculty is double-booked (`FR-FAC-02, FR-TT-02`).
6. **Faculty:** As a faculty member, I want to mark attendance per period from my timetable in under a minute, so I don't waste class time (`FR-ATT-01`).
7. **Faculty / HOD:** As a faculty member, I want late attendance edits to go to my HOD for approval, so changes are accountable (`FR-ATT-02`).
8. **Exam Controller:** As an Exam Controller, I want hall tickets blocked for unpaid dues or low attendance, and marks locked before SGPA/CGPA processing, so results are fair (`FR-EXM-03, 04, 06`).
9. **Student / Parent:** As a student/parent, I want an immediate alert if attendance drops below 75%, so I can act before exams (`FR-ATT-04`).
10. **Student / Parent:** As a student/parent, I want to pay fees online, get an instant PDF receipt, and download grade cards and hall tickets (`FR-FEE-04, FR-POR-02`).
11. **Accountant:** As an Accountant, I want counter receipts auto-numbered, webhooks reconciled without duplicates, and collections exported to Tally (`FR-FEE-04, 05, 08`).
12. **Librarian:** As a Librarian, I want overdue fines computed automatically and added to student fee dues (`FR-LIB-02, 03`).
13. **Hostel / Transport Warden:** As a Hostel/Transport Warden, I want room and route allocations linked automatically to student fee demands, so occupancy and dues stay reconciled (`FR-HST-01, 02, FR-TRN-01, 02`). `[Should]`
14. **Admin / HOD:** As an Admin/HOD, I want to send targeted notices via in-app, email, and SMS, so only relevant people get them (`FR-COM-01, 02`).
15. **Principal:** As a Principal, I want live dashboards for admissions, attendance, results, and fee collections (`FR-RPT-01`).
16. **Super Admin:** As a Super Admin, I want 2FA OTP protection on privileged logins, active-session logout controls, and a searchable audit log (`FR-AUTH-07, 08, FR-RPT-04`).
17. **Student:** As a student, I want one dashboard with my timetable, attendance %, results, fee dues, and downloadable receipts/certificates (`FR-POR-01, 02`).

### 6.2 Canonical End-to-End Flows

1. **Admission (`FR-ADM-01..06`):** Applicant fills online form (`ConsentGivenOn` recorded for DPDP Act 2023) → `POST /api/v1/admissions/applications` generates `ApplicationNo` immediately in `PaymentPending` state and issues a short-lived signed `applicationToken` → uploads documents (`PDF/JPG <= 2 MB`, magic-byte + AV validated) → pays application fee online → payment confirmation / verified webhook transitions status to `Submitted` → Registrar verifies → `Shortlisted` → Merit list generated → `Admitted` / `Rejected` → `Student` record + unique `EnrolmentNo` auto-created.
2. **Attendance (`FR-ATT-01..04`):** Faculty opens today's timetable → marks period (`Present`/`Absent`/`Leave`/`OD`) via TVP bulk save → attendance % recalculated → if any student drops below threshold (`75%`), Outbox notification queued and sent to student + parent within `15 minutes` (deduplicated per day/subject).
3. **Marks → Result (`FR-EXM-04..07`):** Faculty enters marks / uploads Excel → `IsMalpractice`/absent validated → marks locked → Exam Controller runs SGPA/CGPA processing SP → moderation/re-evaluation (if any, audited) → Exam Controller approves and publishes → QuestPDF grade card / mark sheet available in Student/Parent portal.
4. **Fee Payment (`FR-FEE-02..05`):** Fee demand generated → Student/Parent initiates online payment with `Idempotency-Key` → gateway checkout → signed webhook reconciled (`PaymentWebhookEvents` dedupe) → demand marked `Paid` + QuestPDF receipt generated + email/SMS sent; counter payments use `SEQUENCE`-backed receipt numbering.
5. **Hall Ticket (`FR-EXM-03`):** Exam Controller triggers generation → SP checks attendance (`>= 75%` or approved condonation) + unpaid dues (`= 0`) → eligible students get downloadable QuestPDF hall tickets; ineligible students are withheld and listed in the exception report.

---

## 7. Release Acceptance Criteria, Quality Gates & §18.1 Scenarios `[Baseline: CMS-PRD-BRD-001 v1.0 §18]`

### 7.1 Release Acceptance Quality Gates

1. All `Must-have` functional requirements (`55 FRs`) implemented and traced to passed test cases (`TRACEABILITY_MATRIX.md` `100%`).
2. Zero open Critical/High defects; Medium defects have agreed workarounds and fix dates.
3. `NFR-01` and `NFR-02` targets met in performance test report (`1,500` concurrent users; API `< 500 ms`, pages `< 2 s`, reports `< 10 s`).
4. Independent VAPT report with no open Critical/High vulnerabilities.
5. Data migration reconciliation: `100%` record counts and financial totals match source (`DATA_MIGRATION.md`).
6. UAT sign-off by each business owner; user manuals and train-the-trainer sessions completed.
7. Operations handover completed: deployment guide, backup/DR runbook (`RPO <= 1 h, RTO <= 4 h` drill verified), and `P1–P4` support SLAs agreed (`OPERATIONS_RUNBOOK.md`).

### 7.2 Sample Acceptance Scenarios (`§18.1` Given / When / Then)

| Feature | Given / When / Then Scenario |
|---|---|
| **Attendance alert** | **Given** a student's attendance in a subject is `76%`, **when** faculty marks the student absent and it drops below `75%`, **then** the student and parent receive an alert within `15 minutes`. |
| **Online fee payment** | **Given** a student has a due of `INR 25,000`, **when** the payment succeeds at the gateway, **then** the demand is marked paid, a receipt PDF is generated and an email is sent; duplicate callbacks do not create duplicate receipts. |
| **Result processing** | **Given** all marks for a semester are locked, **when** the Exam Controller runs processing, **then** grades and SGPA/CGPA match the configured regulation for `100%` of sample records. |
| **Hall ticket eligibility** | **Given** a student has fee dues or attendance below threshold, **when** hall tickets are generated, **then** that student's hall ticket is withheld and listed in the exception report. |

`[Production-Grade Upgrade]` **Additional Verification Gates:** Privileged roles (`Super Admin`, `Accountant`, `Exam Controller`) pass 2FA OTP challenge (`FR-AUTH-07`), IDOR negative tests return `403` across all student/parent/dept-scoped endpoints, and WCAG 2.1 AA / `axe-core` passes with zero critical violations (`TESTING.md`).

---

## 8. Risks, Assumptions, Constraints, Dependencies & Open Questions `[Baseline: CMS-PRD-BRD-001 v1.0 §§15, 17]`

- **Risks (`R-01`–`R-09`):** Scope creep (`R-01`, High/High), poor legacy data (`R-02`, High/Med), user resistance (`R-03`, Med/High), exam rule ambiguity (`R-04`, Med/High), payment gateway delays (`R-05`, Med/Med), peak-load performance (`R-06`, Med/High), security breach/leak (`R-07`, Low/High), attrition (`R-08`, Med/Med). *(`R-09` MVC 5 LTS risk is retired by upgrading `CMS.Web` to ASP.NET Core MVC / Razor Pages on `.NET 10 LTS`.)* Full triggers, mitigations, and contingency plans are governed in `GOVERNANCE_RISK_CHANGE.md` §6.
- **Constraints (`C-01..05`):** Stored procedures only via **`Microsoft.Data.SqlClient 8.0.0`** (zero ORM / zero inline SQL), all projects standardized on **`.NET 10 LTS`** (`CMS.Web`, `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Models`, `CMS.Tests`), go-live before next admission cycle (`W27`), Decision `D-01` prohibiting Bootstrap + Tailwind mixing on the same page, and least-privilege `cms_app` DB login (`EXECUTE`-only on `SCHEMA::CMS`).

### 8.1 Open Questions & Bound Closure Dates

| ID | Open Question | Owner | Target Closure | Baseline Recommendation & Blocked Work |
|---|---|---|---|---|
| `Q1` (`OD-01` / `D-01`) | UI framework: Tailwind CSS v4 vs. Bootstrap 5.3 | **Solution Architect** | `M1` (`End W4`) / `M2` (`End W7` wireframe sign-off) | Standardize **Tailwind CSS v4** primary (or Bootstrap 5.3 if preferred — never mixed on the same page). |
| `Q2` (`OD-02`) | Payment gateway selection: Razorpay, PayU, or CCAvenue | **Finance Controller & PM** | `M1` (`End W4`); KYC starts `W2` | Select single primary gateway behind `IPaymentGateway` abstraction (`INTEGRATIONS.md`). |
| `Q3` (`OD-03`) | Governing university grading regulations & pass criteria | **Controller of Examinations & BA** | `M1` (`End W4`); workshop `W3` | Replace sample 10-point seed with COE-signed regulation & golden test datasets (`R-04`). |
| `Q4` (`OD-04`) | SMS provider selection & TRAI DLT Entity/Template registration | **IT Head & Registrar** | `M1` (`End W4`) submit / `M2` (`End W7`) approved | Initiate DLT registration in `W2` ahead of Sprint 3–4 alerting (`W12`). |
| `Q5` (`OD-05`) | Hosting topology: On-prem / Linux Containers / Azure App Service + SQL Server 2025/2022 | **IT Head / Solution Architect & Sponsor** | `M2` (`End W7`) | Cross-platform `.NET 10 LTS` supports Linux Docker, Azure App Service, or Windows IIS; evaluate campus bandwidth, HA, and WAF cost (`OPERATIONS_RUNBOOK.md`). |
| `Q6` (`OD-06`) | Release 1.0 `Should` scope confirmation (Hostel, Transport, Library OPAC, Sprint 7 items) | **Project Sponsor & Business Owners** | `M1` (`End W4`) | Confirm all 21 `Should` FRs remain in Release 1.0 Sprint 7 (`W20–W21`) with priority order; `Release 2.0` remains native mobile apps. |

---

## 9. Glossary `[Baseline: CMS-PRD-BRD-001 v1.0 §21]`

| Term | Definition |
|---|---|
| **ADO.NET (`SqlClient`)** | Data-access stack (`Microsoft.Data.SqlClient 8.0.0`) executing `CommandType.StoredProcedure` and TVPs only (zero ORM) |
| **API** | Application Programming Interface — here, the ASP.NET Core `.NET 10` REST service (`/api/v1`) |
| **BRD / PRD** | Business Requirements Document / Product Requirements Document |
| **CGPA / SGPA** | Cumulative / Semester Grade Point Average |
| **CIA** | Continuous Internal Assessment |
| **COE** | Controller of Examinations |
| **JWT** | JSON Web Token — signed token used for stateless API authentication |
| **MoSCoW** | Prioritization: Must, Should, Could, Won't |
| **MVC / Razor Pages** | ASP.NET Core Model-View-Controller / Razor Pages web application pattern on `.NET 10 LTS` |
| **RBAC** | Role-Based Access Control |
| **RTM** | Requirements Traceability Matrix (`TRACEABILITY_MATRIX.md`) |
| **SP / `usp_`** | Stored Procedure / user stored procedure naming prefix |
| **TVP** | Table-Valued Parameter — passes a set of rows to a stored procedure in one call |
| **UAT / SIT** | User Acceptance Testing / System Integration Testing |
| **VAPT** | Vulnerability Assessment and Penetration Testing |

**Supplemental Engineering & Compliance Terms `[Production-Grade Upgrade]`:** `DACPAC` (versioned SSDT deployment package), `DLT` (TRAI telecom template/sender registry), `DPDP Act 2023` (India Digital Personal Data Protection Act governing consent & PII protection), `IDOR` (Insecure Direct Object Reference prevented by server-side record ownership checks), `Outbox Pattern` (transactional queue for reliable async email/SMS/alert dispatch), `RPO / RTO` (`<= 1 h` recovery point / `<= 4 h` recovery time under `NFR-08`).
