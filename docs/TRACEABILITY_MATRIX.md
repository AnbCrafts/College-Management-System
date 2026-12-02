# CMS — Bidirectional Requirements Traceability Matrix (RTM)

> **Document Location:** `docs/TRACEABILITY_MATRIX.md`  
> **Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (`01 December 2026`, §§3, 6, 7, 8, 10, 11, 16, 18)  
> **Release Gate `[Baseline: CMS-PRD-BRD-001 v1.0 §18]`:** **100% of Must-have FRs (`55/55`)** implemented and traced to passed test cases (`M4` / `M5`), alongside full tracking of all **`21 Should (S)`** FRs and **`3 Could (C)`** FRs (**79 total FRs**), **`11 BRs`**, **`8 BOs`**, **`12 NFRs`**, and **`4 §18.1` Acceptance Scenarios**.  
> **Cross-References:** `PRD.md`, `FEATURES.md`, `API.md`, `DATABASE.md`, `PLAN.md`, `TESTING.md`, `SYSTEM_DESIGN.md`, `GOVERNANCE_RISK_CHANGE.md`

---

## 1. Business Objectives (`BO-01..08`) ↔ Business Requirements (`BR-01..11`)

| BO ID | Business Objective & Target (`§3`) | Mapped BR IDs (`§6`) | Primary Modules / FR Groups |
|---|---|---|---|
| `BO-01` | Reduce administrative effort (`-60%` manual data-entry hours within 6 months) | `BR-01`, `BR-09` | Admissions (`FR-ADM-*`), Library (`FR-LIB-*`), Hostel (`FR-HST-*`), Transport (`FR-TRN-*`), Fees (`FR-FEE-*`) |
| `BO-02` | Faster examination results (`<= 7 days` from last exam to publication) | `BR-04` | Examinations & Results (`FR-EXM-01..08`) |
| `BO-03` | Improve fee collection (`>= 95%` on-time; `>= 70%` online share) | `BR-05` | Fees & Finance (`FR-FEE-01..08`), Student & Parent Portal (`FR-POR-01..03`) |
| `BO-04` | Improve attendance compliance (`100%` daily alerting `< 75%`) | `BR-03`, `BR-08` | Attendance (`FR-ATT-01..05`), Communication & Notices (`FR-COM-02`) |
| `BO-05` | Single source of truth (`0` duplicate student records; unique enrolment no.) | `BR-01`, `BR-02` | Admissions (`FR-ADM-06`), Student Information System (`FR-STU-01..06`) |
| `BO-06` | Regulatory readiness (`< 1 day` NAAC / AICTE / University report compilation) | `BR-06`, `BR-07` | Reports, Dashboards & Audit (`FR-RPT-01..03`) |
| `BO-07` | Stakeholder satisfaction (`>= 4.0 / 5` survey score) | `BR-08`, `BR-11` | Student & Parent Portal (`FR-POR-01..04`), Communication (`FR-COM-01..04`), Responsive UI (`DESIGN.md`) |
| `BO-08` | System adoption (`>= 85%` active monthly users vs. provisioned by month 3) | `BR-11` | Authentication & RBAC (`FR-AUTH-*`), Portals (`FR-POR-*`), Faculty/Timetable (`FR-FAC-*`, `FR-TT-*`) |
| *(Compliance)* | Mandatory change auditability across all modules | `BR-10` | Security & Audit (`FR-RPT-04`, `AuditLog`, `NFR-10`) |

---

## 2. Full Functional Requirements Traceability (All 79 FRs: `55 M / 21 S / 3 C`)

### 2.1 Authentication, Authorization & User Management (`F1` — `6 M / 2 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-AUTH-01` | **M** | `BR-10` | Credential login; PBKDF2/BCrypt salted hash | `POST /api/v1/auth/login` | `Users`, `Roles`, `LoginAudit` · `usp_AUTH_User_ValidateLogin` | `T1.1` | `TC-AUTH-01`, `TC-AUTH-02` |
| `FR-AUTH-02` | **M** | `BR-11` | JWT (`15–30 min`) + rotating refresh token; MVC `HttpOnly` cookie | `POST /api/v1/auth/login`, `/auth/refresh-token`, `/auth/logout` | `RefreshTokens`, `Users` · `usp_AUTH_RefreshToken_Rotate` | `T1.1`, `T1.2`, `T1.4` | `TC-AUTH-04`, `TC-AUTH-05` |
| `FR-AUTH-03` | **M** | `BR-10` | Role & permission authorization on every page and API endpoint | All endpoints + `GET /api/v1/roles`, `PUT /roles/{id}/permissions` | `Roles`, `Permissions`, `UserRoles`, `RolePermissions` | `T1.3` | `TC-AUTH-06`, `TC-AUTH-07` |
| `FR-AUTH-04` | **M** | `BR-08` | Forgot/reset password via expiring email OTP/link; force change first login | `POST /api/v1/auth/forgot-password`, `/reset-password`, `/change-password` | `PasswordResetTokens`, `Users`, `Notifications` | `T1.6` | `TC-AUTH-08` |
| `FR-AUTH-05` | **M** | `BR-10` | Account lockout after 5 failed attempts; configurable password policy | `POST /api/v1/auth/login`, `POST /api/v1/users/{id}/unlock` | `Users`, `LoginAudit` · `usp_AUTH_User_RecordLoginAttempt` | `T1.1`, `T1.5` | `TC-AUTH-03`, `TC-AUTH-09` |
| `FR-AUTH-06` | **M** | `BR-10` | Admin user CRUD, role assignment, activate/deactivate, password reset | `GET/POST/PUT /api/v1/users`, `PATCH /users/{id}/status` | `Users`, `UserRoles`, `AuditLog` · `usp_MST_Catalog_CRUD` | `T1.5` | `TC-AUTH-10` |
| `FR-AUTH-07` | **S** | `BR-10` | Two-factor authentication (OTP) for `SA`, `ACC`, `EXC` roles | `POST /api/v1/auth/verify-otp`, `/auth/resend-otp` | `UserOtps`, `Notifications` · `usp_AUTH_Otp_Create`, `usp_AUTH_Otp_Verify` | `T1.7` | `TC-AUTH-11` |
| `FR-AUTH-08` | **S** | `BR-10` | Login history & session management (logout from all devices) | `GET /api/v1/users/{id}/sessions`, `POST /auth/logout-all` | `LoginAudit`, `RefreshTokens`, `Users.SecurityStamp` | `T1.8` | `TC-AUTH-12` |

### 2.2 Master Data & Configuration (`F2` — `4 M / 1 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-MST-01` | **M** | `BR-02` | Academic years & semesters; one active academic year at a time | `GET/POST /api/v1/masters/academic-years`, `PATCH /.../activate` | `AcademicYears`, `Semesters` · `usp_MST_AcademicYear_Activate` | `T2.1` | `TC-MST-01` |
| `FR-MST-02` | **M** | `BR-02` | Departments, programs (UG/PG), courses (theory/lab), sections, batches | `GET/POST/PUT/DELETE /api/v1/masters/{entity}` | `Departments`, `Programs`, `Courses`, `Sections`, `Batches` · `usp_MST_Catalog_CRUD` | `T2.2` | `TC-MST-02` |
| `FR-MST-03` | **M** | `BR-04` | Configurable grading schemes, grade points, pass criteria per regulation | `GET/POST/PUT /api/v1/masters/grade-schemes` | `GradeSchemes`, `GradeSchemeDetails` · `usp_MST_Catalog_CRUD` | `T2.3` | `TC-MST-03` |
| `FR-MST-04` | **M** | `BR-05` | Fee heads, holidays calendar, institution profile & logo | `GET/POST/PUT /api/v1/masters/fee-heads`, `/holidays`, `/institution` | `FeeHeads`, `Holidays`, `InstitutionProfile` · `usp_MST_Catalog_CRUD` | `T2.4` | `TC-MST-04` |
| `FR-MST-05` | **S** | `BR-01` | Bulk import masters from Excel templates with validation report | `POST /api/v1/masters/import` | Staging + `Departments`/`Courses`/`Sections` · `usp_MST_Catalog_CRUD` | `T2.5` | `TC-MST-05` |

### 2.3 Admissions (`F3` — `6 M / 2 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-ADM-01` | **M** | `BR-01` | Public online application form (program, personal, academic, guardian) | `POST /api/v1/admissions/applications` | `Applications` · `usp_ADM_Application_Insert` | `T3.1` | `TC-ADM-01` |
| `FR-ADM-02` | **M** | `BR-01` | Document upload (`PDF/JPG <= 2 MB`, magic-byte + AV scan) | `POST /api/v1/admissions/applications/{id}/documents` | `ApplicationDocuments` · `usp_ADM_Application_Insert` | `T3.2` | `TC-ADM-02`, `TC-ADM-03` |
| `FR-ADM-03` | **M** | `BR-01`, `BR-05` | Online application fee payment; canonical `ApplicationNo` generated | `POST /api/v1/admissions/applications/{id}/pay-fee` | `Applications`, `Payments`, `Seq_ApplicationNo` | `T3.3` | `TC-ADM-04` |
| `FR-ADM-04` | **M** | `BR-01` | Scrutiny workflow: `Submitted > Verified > Shortlisted > Admitted / Rejected` | `PATCH /api/v1/admissions/applications/{id}/status` | `Applications`, `ApplicationStatusHistory` · `usp_ADM_Application_TransitionStatus` | `T3.4` | `TC-ADM-05` |
| `FR-ADM-05` | **M** | `BR-01` | Merit list generation by configurable criteria (marks %, entrance, quota) | `POST /api/v1/admissions/merit-lists/generate`, `GET /.../merit-lists` | `MeritLists`, `Quotas`, `Applications` · `usp_ADM_MeritList_Generate` | `T3.5` | `TC-ADM-06` |
| `FR-ADM-06` | **M** | `BR-01`, `BR-02` | On admission confirmation, auto-create student record with unique `EnrolmentNo` | `POST /api/v1/admissions/applications/{id}/confirm` | `Students`, `Guardians`, `Users`, `Seq_EnrolmentNo` · `usp_ADM_Application_ConfirmToStudent` | `T3.6` | `TC-ADM-07` |
| `FR-ADM-07` | **S** | `BR-08` | Applicant status tracking portal & email/SMS notifications at each stage | `GET /api/v1/admissions/applications/track` | `ApplicationStatusHistory`, `Notifications` | `T6.7` | `TC-ADM-08` |
| `FR-ADM-08` | **S** | `BR-06` | Admission analytics (applications by program, source, category, conversion) | `GET /api/v1/admissions/analytics` | `Applications`, `Quotas` | `T6.7` | `TC-ADM-09` |

### 2.4 Student Information System (`F4` — `4 M / 2 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-STU-01` | **M** | `BR-02` | Maintain unified student profile (personal, guardian, history, docs, photo) | `GET/PUT /api/v1/students/{id}` | `Students`, `Guardians`, `StudentDocuments`, `StudentAcademicHistory` | `T3.7` | `TC-STU-01` |
| `FR-STU-02` | **M** | `BR-02` | Server-side paged search/filter by enrolment, name, program, batch, section, status | `GET /api/v1/students?search=&programId=&pageNo=` | `Students`, `StudentEnrollments` · `usp_STU_Student_Search` | `T3.7` | `TC-STU-02` |
| `FR-STU-03` | **M** | `BR-02` | Bulk semester promotion based on results/rules; detain/re-admit handling | `POST /api/v1/students/promotions/execute` | `StudentEnrollments`, `Promotions`, `Results` · `usp_STU_Promotion_Execute` | `T3.8` | `TC-STU-03` |
| `FR-STU-04` | **M** | `BR-02` | Student status lifecycle (`Active`, `Detained`, `Transferred`, `Dropped`, `Passed-out`) | `PATCH /api/v1/students/{id}/status` | `Students`, `AuditLog` · `usp_STU_Promotion_Execute` | `T3.8`, `T3.9` | `TC-STU-04` |
| `FR-STU-05` | **S** | `BR-02` | Generate ID card, bonafide, transfer (TC) and character certificates as PDF | `GET /api/v1/students/{id}/certificates/{type}` | `Students`, `StudentEnrollments`, `AuditLog` | `T3.10`, `T6.7` | `TC-STU-05` |
| `FR-STU-06` | **S** | `BR-02`, `BR-06` | Student 360 view (attendance, results, fees, library, hostel on one screen) | `GET /api/v1/students/{id}` | `Students` + cross-module summary · `usp_STU_Student_Get360` | `T3.10`, `T6.7` | `TC-STU-06` |

### 2.5 Faculty & Staff Management (`F5` — `3 M / 2 S / 1 C`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-FAC-01` | **M** | `BR-02` | Maintain employee profiles (personal, qualifications, experience, designation, dept) | `GET/POST/PUT /api/v1/staff` | `Employees`, `Qualifications` · `usp_MST_Catalog_CRUD` | `T4.1` | `TC-FAC-01` |
| `FR-FAC-02` | **M** | `BR-03` | Subject allocation to faculty per section/semester by HOD | `GET/POST/DELETE /api/v1/staff/subject-allocations` | `SubjectAllocations` | `T4.1` | `TC-FAC-02` |
| `FR-FAC-03` | **M** | `BR-10` | Leave management: apply, approve/reject (`HOD`/`Principal`), leave balance | `POST /api/v1/staff/leaves`, `PATCH /staff/leaves/{id}/decide` | `LeaveTypes`, `LeaveApplications`, `LeaveBalances` · `usp_FAC_Leave_Apply`, `usp_FAC_Leave_Decide` | `T4.2` | `TC-FAC-03` |
| `FR-FAC-04` | **S** | `BR-06` | Faculty workload report (hours per week) | `GET /api/v1/staff/workload-report` | `SubjectAllocations`, `TimetableEntries` | `T6.8` | `TC-FAC-04` |
| `FR-FAC-05` | **S** | `BR-07` | Monthly attendance/leave export for external payroll system | `GET /api/v1/staff/payroll-export` | `Employees`, `LeaveApplications`, `BiometricPunches` | `T6.8` | `TC-FAC-05` |
| `FR-FAC-06` | **C** | `BR-07` | Anonymous student feedback on faculty per subject | `POST /api/v1/feedback`, `GET /api/v1/feedback/summary` | `FacultyFeedback` (`S7` capacity-gated) | `T7.1` | `TC-FAC-06` |

### 2.6 Timetable (`F6` — `3 M / 1 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-TT-01` | **M** | `BR-03` | Define periods/slots, rooms/labs, and working days | `GET/POST/PUT /api/v1/timetable/periods`, `/rooms` | `Periods`, `Rooms` · `usp_MST_Catalog_CRUD` | `T4.3` | `TC-TT-01` |
| `FR-TT-02` | **M** | `BR-03` | Create class timetable per section with 3-way clash detection (faculty/room/section) | `POST/PUT /api/v1/timetable/entries` | `TimetableEntries` · `usp_TT_Entry_Upsert` | `T4.3` | `TC-TT-02`, `TC-TT-03` |
| `FR-TT-03` | **M** | `BR-11` | View timetable by section, faculty, and room; print/export PDF | `GET /api/v1/timetable`, `GET /api/v1/timetable/export-pdf` | `TimetableEntries`, `Periods`, `Rooms` | `T4.4` | `TC-TT-04` |
| `FR-TT-04` | **S** | `BR-03` | Substitute/arrangement assignment when faculty is on leave | `POST /api/v1/timetable/substitutions` | `Substitutions`, `LeaveApplications`, `TimetableEntries` | `T6.8` | `TC-TT-05` |

### 2.7 Attendance (`F7` — `5 M / 0 S / 1 C`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-ATT-01` | **M** | `BR-03` | Faculty marks subject-wise attendance per period (`P/A/L/OD`) from timetable | `POST /api/v1/attendance/sessions` | `AttendanceSessions`, `AttendanceDetails` (`TVP`) · `usp_ATT_Attendance_SaveBulk` | `T4.5` | `TC-ATT-01`, `TC-ATT-02` |
| `FR-ATT-02` | **M** | `BR-03`, `BR-10` | Configurable edit window; late edits require HOD approval and audit | `PUT /api/v1/attendance/sessions/{id}`, `POST /.../edit-requests` | `AttendanceSessions`, `AttendanceEditRequests`, `AuditLog` | `T4.6` | `TC-ATT-03` |
| `FR-ATT-03` | **M** | `BR-03` | Automatic calculation of attendance `%` per subject and overall | `GET /api/v1/attendance/students/{id}/summary` | `AttendanceSessions`, `AttendanceDetails` · `usp_ATT_Report_Shortage` | `T4.7` | `TC-ATT-04` |
| `FR-ATT-04` | **M** | `BR-04`, `BR-08` | Alerts to student/parent when attendance drops below threshold (`75%`, `<=15m`) | Worker + `GET /api/v1/notifications` | `Notifications`, `MessageTemplates` · `usp_COM_Notifications_DequeueBatch` | `T4.8`, `T4.12` | `TC-ATT-05` |
| `FR-ATT-05` | **M** | `BR-06` | Reports: daily absentees, monthly register, shortage list, condonation list | `GET /api/v1/attendance/reports`, `POST /attendance/condonations` | `AttendanceDetails`, `AttendanceCondonations` · `usp_ATT_Report_Shortage` | `T4.9` | `TC-ATT-06` |
| `FR-ATT-06` | **C** | `BR-03` | Staff attendance integration with biometric devices (scheduled CSV/DB import) | `POST /api/v1/attendance/biometric/import` | `BiometricPunches` · `usp_ATT_Biometric_SyncBatch` | `T7.2` | `TC-ATT-07` |

### 2.8 Examinations & Results (`F8` — `6 M / 2 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-EXM-01` | **M** | `BR-04` | Define exam types (CIA, Mid-term, Practical, Sem-end) & weightage | `GET/POST/PUT /api/v1/exams/types`, `/exams` | `ExamTypes`, `Exams` · `usp_MST_Catalog_CRUD` | `T5.5` | `TC-EXM-01` |
| `FR-EXM-02` | **M** | `BR-04` | Exam scheduling with date sheet, room, and invigilator allocation | `POST/GET /api/v1/exams/{examId}/schedules` | `ExamSchedules`, `Rooms`, `Employees` | `T5.5` | `TC-EXM-02` |
| `FR-EXM-03` | **M** | `BR-04` | Hall ticket generation with eligibility checks (attendance & fee dues) | `POST /api/v1/exams/{examId}/hall-tickets/generate` | `HallTickets`, `StudentFeeDemands`, `AttendanceDetails` · `usp_EXM_HallTicket_Generate` | `T5.6` | `TC-EXM-03`, `TC-EXM-04` |
| `FR-EXM-04` | **M** | `BR-04` | Marks entry with max-marks validation, bulk Excel upload, lock after submission | `POST /api/v1/exams/{examId}/marks`, `POST /.../lock` | `Marks` (`TVP`) · `usp_EXM_Marks_SaveBulk` | `T5.7` | `TC-EXM-05` |
| `FR-EXM-05` | **S** | `BR-04`, `BR-10` | Moderation / re-evaluation workflow with full audit trail | `POST /api/v1/exams/{examId}/revaluations`, `PATCH /.../decide` | `Revaluations`, `Marks`, `AuditLog` | `T6.9` | `TC-EXM-06` |
| `FR-EXM-06` | **M** | `BR-04` | Result processing: totals, grades, `SGPA/CGPA`, pass/fail, backlog tracking | `POST /api/v1/exams/{examId}/results/process` | `Results`, `ResultDetails`, `GradeSchemes` · `usp_EXM_Result_Process` | `T5.8` | `TC-EXM-07` |
| `FR-EXM-07` | **M** | `BR-04` | Result publishing with approval; student view & PDF grade card / mark sheet | `POST /api/v1/exams/{examId}/results/publish`, `GET /students/{id}/results` | `Results`, `ResultDetails`, `AuditLog` | `T5.9` | `TC-EXM-08` |
| `FR-EXM-08` | **S** | `BR-06` | Result analytics: pass %, toppers, subject-wise performance | `GET /api/v1/exams/{examId}/analytics` | `Results`, `ResultDetails` | `T6.9` | `TC-EXM-08` |

### 2.9 Fees & Finance (`F9` — `7 M / 1 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-FEE-01` | **M** | `BR-05` | Define fee structures by program, year, category (tuition/exam/hostel/transport) | `GET/POST/PUT /api/v1/fees/structures` | `FeeStructures`, `FeeStructureDetails`, `FeeHeads` | `T5.1` | `TC-FEE-01` |
| `FR-FEE-02` | **M** | `BR-05` | Generate student fee demands/invoices per term with due dates & installments | `POST /api/v1/fees/demands/generate`, `GET /fees/students/{id}/dues` | `StudentFeeDemands` · `usp_FEE_Demand_Generate` | `T5.1` | `TC-FEE-02` |
| `FR-FEE-03` | **M** | `BR-05`, `BR-10` | Concessions, scholarships, and waivers with approval workflow | `POST /api/v1/fees/concessions`, `PATCH /.../decide` | `Concessions`, `StudentFeeDemands`, `AuditLog` | `T5.2` | `TC-FEE-03` |
| `FR-FEE-04` | **M** | `BR-05` | Online payment via gateway (UPI/cards/netbanking) + signed webhook reconciliation | `POST /api/v1/fees/payments`, `POST /api/v1/fees/payments/webhook` | `Payments`, `PaymentDetails`, `PaymentWebhookEvents`, `IdempotencyKeys` · `usp_FEE_Webhook_Process` | `T5.3`, `T5.4` | `TC-FEE-04`, `TC-FEE-05`, `TC-FEE-06` |
| `FR-FEE-05` | **M** | `BR-05` | Counter collection (cash/cheque/DD) with `SEQUENCE`-numbered PDF receipts | `POST /api/v1/fees/payments`, `GET /fees/payments/{id}/receipt` | `Payments`, `PaymentDetails`, `Seq_ReceiptNo` · `usp_FEE_Payment_Insert` | `T5.3` | `TC-FEE-07` |
| `FR-FEE-06` | **M** | `BR-05`, `BR-08` | Late fee / fine rules; automated due reminders via email/SMS | Worker + `GET/POST /api/v1/fees/late-fee-rules` | `LateFeeRules`, `StudentFeeDemands`, `Notifications` | `T5.11` | `TC-FEE-08` |
| `FR-FEE-07` | **S** | `BR-05`, `BR-10` | Refunds and receipt cancellations with approval workflow | `POST /api/v1/fees/refunds`, `PATCH /.../decide` | `Refunds`, `Payments`, `AuditLog` | `T6.9` | `TC-FEE-09` |
| `FR-FEE-08` | **M** | `BR-06`, `BR-07` | Fee reports (daily collection, head-wise, defaulters) + Tally Excel/XML export | `GET /api/v1/fees/reports`, `POST /api/v1/fees/tally-export` | `Payments`, `AccountingExports`, `StudentFeeDemands` | `T5.12` | `TC-FEE-10` |

### 2.10 Library (`F10` — `3 M / 1 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-LIB-01` | **M** | `BR-09` | Catalogue books/journals (ISBN, author, publisher, copies, rack, barcode) | `GET/POST/PUT /api/v1/library/books` | `Books`, `BookCopies` · `usp_MST_Catalog_CRUD` | `T6.1` | `TC-LIB-01` |
| `FR-LIB-02` | **M** | `BR-09` | Issue/return/renew with borrowing limits by member type; due-date calculation | `POST /api/v1/library/issues`, `POST /.../return`, `POST /.../renew` | `Members`, `Issues`, `BookCopies` · `usp_LIB_Book_Issue`, `usp_LIB_Book_Return` | `T6.1` | `TC-LIB-02` |
| `FR-LIB-03` | **M** | `BR-09` | Fines for overdue/lost books linked directly to `StudentFeeDemands` | `POST /api/v1/library/issues/{id}/return` | `Fines`, `StudentFeeDemands` · `usp_LIB_Book_Return` | `T6.1` | `TC-LIB-02` |
| `FR-LIB-04` | **S** | `BR-09` | OPAC search for students/faculty; reservation of issued books | `GET /api/v1/library/opac`, `POST /api/v1/library/reservations` | `Books`, `BookCopies`, `Reservations` | `T6.6` | `TC-LIB-03` |

### 2.11 Hostel & Transport (`F11` — `0 M / 4 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-HST-01` | **S** | `BR-09` | Manage hostels, blocks, rooms, bed capacity; allocate/vacate students | `GET/POST /api/v1/hostel/allocations`, `PATCH /.../vacate` | `Hostels`, `HostelRooms`, `HostelAllocations` · `usp_HST_Room_Allocate` | `T6.2a` | `TC-HST-01` |
| `FR-HST-02` | **S** | `BR-09` | Hostel fee linkage and mess charges posted to student fee ledger | `POST /api/v1/hostel/charges/generate` | `HostelAllocations`, `StudentFeeDemands`, `FeeHeads` | `T6.2a` | `TC-HST-02` |
| `FR-TRN-01` | **S** | `BR-09` | Manage routes, stops, vehicles, drivers; assign students to route/stop | `GET/POST /api/v1/transport/allocations`, `PATCH /.../vacate` | `Routes`, `Stops`, `Vehicles`, `TransportAllocations` · `usp_TRN_Route_Allocate` | `T6.2b` | `TC-TRN-01` |
| `FR-TRN-02` | **S** | `BR-09` | Transport fee linkage by route/stop posted to student fee ledger | `POST /api/v1/transport/charges/generate` | `TransportAllocations`, `Stops`, `StudentFeeDemands` | `T6.2b` | `TC-TRN-02` |

### 2.12 Communication & Notices (`F12` — `2 M / 1 S / 1 C`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-COM-01` | **M** | `BR-08` | Publish notices/circulars targeted by role, department, program, batch | `GET/POST /api/v1/notices` | `Notices`, `NoticeTargets`, `Notifications` | `T4.10` | `TC-COM-01` |
| `FR-COM-02` | **M** | `BR-08` | Email & SMS notifications through configurable templates + in-app bell | `GET /api/v1/notifications`, `PATCH /notifications/{id}/read`, `/templates` | `MessageTemplates`, `Notifications` · `usp_COM_Notifications_DequeueBatch` | `T4.11`, `T4.12` | `TC-COM-02` |
| `FR-COM-03` | **S** | `BR-08` | Academic events calendar | `GET/POST/PUT /api/v1/events` | `Events` | `T6.6` | `TC-COM-03` |
| `FR-COM-04` | **C** | `BR-08` | Grievance / helpdesk tickets with status tracking | `GET/POST /api/v1/grievances`, `PATCH /grievances/{id}/status` | `GrievanceTickets` (`S7` capacity-gated) | `T7.3` | `TC-COM-04` |

### 2.13 Student & Parent Portal (`F13` — `3 M / 1 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-POR-01` | **M** | `BR-11` | Self-service dashboard: today's timetable, attendance %, results, fee dues, notices | `GET /api/v1/portal/dashboard` | Aggregates `Timetable`, `Attendance`, `Results`, `StudentFeeDemands`, `Notices` | `T6.3` | `TC-POR-01` |
| `FR-POR-02` | **M** | `BR-05`, `BR-11` | Download PDF receipts, hall tickets, grade cards, and certificates | `GET /api/v1/fees/payments/{id}/receipt`, `/exams/.../hall-ticket`, `/students/{id}/results` | `Payments`, `HallTickets`, `Results`, `Students` | `T6.3` | `TC-POR-02` |
| `FR-POR-03` | **M** | `BR-11` | Parent login linked to one or more wards (strict ward-scoped IDOR check) | `GET /api/v1/portal/wards`, `?wardId={id}` | `Guardians` (`ParentUserId`, `StudentId`) | `T6.3` | `TC-POR-02` |
| `FR-POR-04` | **S** | `BR-02`, `BR-10` | Profile update requests requiring admin approval | `POST /api/v1/students/{id}/profile-update-requests`, `PATCH /.../decide` | `ProfileUpdateRequests`, `Students`, `AuditLog` · `usp_STU_ProfileUpdateRequest_Decide` | `T6.7` | `TC-POR-03` |

### 2.14 Reports, Dashboards & Audit (`F14` — `3 M / 1 S`)

| FR ID | Priority | BR | Requirement Summary | API Endpoint(s) (`API.md`) | Tables & SPs (`DATABASE.md`) | Plan Task (`PLAN.md`) | Test Case (`TESTING.md`) |
|---|---|---|---|---|---|---|---|
| `FR-RPT-01` | **M** | `BR-06` | Role-based dashboards with KPIs & charts (admissions, attendance, results, finance) | `GET /api/v1/reports/dashboard` | Cross-module aggregations · `usp_RPT_Dashboard_Admin` | `T6.4` | `TC-RPT-01` |
| `FR-RPT-02` | **M** | `BR-06` | Standard MIS reports with filters; export to PDF (`QuestPDF`) & Excel (`ClosedXML`) | `GET /api/v1/reports/{reportCode}?format=pdf\|xlsx` | Cross-module SPs | `T6.4` | `TC-RPT-02` |
| `FR-RPT-03` | **S** | `BR-07` | Regulatory report templates (NAAC / AICTE / University) | `GET /api/v1/reports/regulatory/{templateCode}` | Cross-module SPs | `T6.6` | `TC-RPT-03` |
| `FR-RPT-04` | **M** | `BR-10` | Immutable audit log viewer: user, action, entity, old/new JSON, timestamp, IP | `GET /api/v1/audit-logs` | `AuditLog` · `usp_AUD_AuditLog_Search` | `T6.5` | `TC-AUD-01` |

---

## 3. Non-Functional Requirements (`NFR-01..12`) & Acceptance Scenarios (`§18.1`)

### 3.1 Non-Functional Requirements Traceability

| NFR ID | Category (`§8`) | Measurable Target | System Design Mapping (`SYSTEM_DESIGN.md`) | Verification Method (`TESTING.md` / `OPERATIONS_RUNBOOK.md`) |
|---|---|---|---|---|
| `NFR-01` | Performance | 95% page `< 2 s`, API `< 500 ms`, reports `< 10 s` | `SD-29`, `SD-30`, `SD-32` | Per-slice NFR check + `Apache JMeter 5.6.3` (`T8.2`) |
| `NFR-02` | Scalability | `10,000` students, `1,000` staff, `1,500` concurrent users; LB scale-out | `SD-27`, `SD-28`, `SD-31` | `JMeter` `1,500`-VU load test + Redis multi-node test (`T8.2`) |
| `NFR-03` | Availability | `99.5%` uptime (`7 AM–10 PM`); `>= 48 h` planned maintenance notice | `SD-61` | IIS/SQL Always On HA + uptime telemetry (`OPERATIONS_RUNBOOK.md`) |
| `NFR-04` | Security | OWASP Top 10, TLS 1.2+, JWT, anti-forgery, parameterized queries & SPs (`EF Core 10` + `Dapper`), TDE | `SD-05..15`, `SD-42..51` | `OWASP ZAP 2.17` CI scan + independent VAPT (`T8.3`) |
| `NFR-05` | Privacy | DPDP Act 2023 compliance; consent capture; PII masked in logs | `SD-49` | Log inspection + `UAT/Staging` PII masking audit (`T8.3`, `T9.2`) |
| `NFR-06` | Usability | Responsive `360–1920 px`; `<= 3` clicks to common tasks; WCAG 2.1 AA | `DESIGN.md` | Playwright viewport + `axe-core` + keyboard audit (`T8.4`) |
| `NFR-07` | Compatibility | Latest two versions of Chrome, Edge, Firefox, Safari | `DESIGN.md` | Cross-browser Playwright matrix (`T8.4`) |
| `NFR-08` | Reliability / DR | Daily full + hourly log backups; `RPO <= 1 h`, `RTO <= 4 h`; quarterly restore drill | `SD-62` | Timed backup/restore drill in `UAT/Staging` (`T8.5`) |
| `NFR-09` | Maintainability | Layered architecture, coding standards, Swagger/XML docs, `>= 70%` unit coverage | `SD-01..04`, `SD-67` | `coverlet` coverage gate (`>= 70%`) + CI build checks (`T0.6`, `T8.1`) |
| `NFR-10` | Auditability | All CUD operations audited; `>= 7 years` retention | `SD-20`, `SD-50` | `TC-AUD-01` + `AuditLog` yearly partition check (`T6.5`) |
| `NFR-11` | Logging & Monitoring | Structured logging (`Serilog`), correlation IDs, health checks, alerting | `SD-57..60` | End-to-end `traceId` check + `/health/ready` probe (`T0.2`, `T10.1`) |
| `NFR-12` | Localization | Configurable date (`dd-MMM-yyyy`) & currency (`INR`); resource-file ready | `DESIGN.md`, `DATA_MIGRATION.md` | UI formatting & resource-key inspection (`T8.4`) |

### 3.2 Sample Acceptance Scenarios Traceability (`CMS-PRD-BRD-001 v1.0 §18.1`)

| Scenario (`§18.1`) | Given / When / Then Summary | Mapped FRs & SPs | Mapped Task & Test Case |
|---|---|---|---|
| **Attendance alert** | `76%` → absent → drops `< 75%` → student & parent receive alert `<= 15 min` | `FR-ATT-01/03/04`, `FR-COM-02` · `usp_ATT_Attendance_SaveBulk`, `usp_COM_Notifications_DequeueBatch` | `T4.5`, `T4.8`, `T4.12` · `TC-ATT-05` |
| **Online fee payment** | Due `INR 25,000` → gateway success → demand paid, receipt PDF + email; duplicate callback creates no duplicate receipt | `FR-FEE-04`, `FR-COM-02` · `usp_FEE_Webhook_Process`, `usp_FEE_Payment_Insert` | `T5.3`, `T5.4` · `TC-FEE-04`, `TC-FEE-05`, `TC-FEE-06` |
| **Result processing** | All marks locked → Exam Controller runs processing → grades & `SGPA/CGPA` match regulation `100%` | `FR-EXM-04/06/07` · `usp_EXM_Result_Process` | `T5.7`, `T5.8`, `T5.9` · `TC-EXM-07` |
| **Hall ticket eligibility** | Fee dues or attendance `< 75%` → hall tickets generated → student withheld & listed in exception report | `FR-EXM-03`, `FR-ATT-03`, `FR-FEE-02` · `usp_EXM_HallTicket_Generate` | `T5.6` · `TC-EXM-03`, `TC-EXM-04` |

---

## 4. Coverage & Quality Gate Summary

| Metric | Count | Status |
|---|---|---|
| Business Objectives (`BO-01..08`) | **8 / 8** | 100% traced |
| Business Requirements (`BR-01..11`) | **11 / 11** | 100% traced |
| Functional Requirements — **Must (`M`)** | **55 / 55** | 100% mapped to API, SPs, `PLAN.md`, and `TESTING.md` |
| Functional Requirements — **Should (`S`)** | **21 / 21** | 100% mapped (`Sprint 7` / scheduled phases) |
| Functional Requirements — **Could (`C`)** | **3 / 3** | 100% mapped (`T7.1`–`T7.3`, capacity-gated) |
| **Total Functional Requirements** | **79 / 79** | **Zero orphan requirements** |
| Non-Functional Requirements (`NFR-01..12`) | **12 / 12** | 100% mapped to `SYSTEM_DESIGN.md` and verification gates |
| `§18.1` Acceptance Scenarios | **4 / 4** | 100% mapped to UAT / SIT tests |
