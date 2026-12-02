# CMS — Third-Party Integrations & Background Workers

**Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (§14, §15, §17, §18.1)  
**Cross-References:** `PRD.md`, `FEATURES.md`, `ARCHITECTURE.md`, `API.md`, `DATABASE.md`, `AUTH_SECURITY.md`  
**Status:** Release 1.0 Design Baseline (M2 Sign-off Ready)

> **Baseline vs. Upgrade Labeling (`R1`):** Integration scopes mandated by `CMS-PRD-BRD-001` v1.0 (§14) are tagged **`[Baseline: CMS-PRD-BRD-001 v1.0]`**. Concrete resilience, security, worker-hosting, and verified library choices beyond the PDF baseline are explicitly tagged **`[Production-Grade Upgrade]`**.

---

## 0. Integration Rules, Pinned Packages & Background Worker Hosting

### 0.1 Architectural Rules (`[Baseline: CMS-PRD-BRD-001 §9.1, §14]`)

- Every integration lives in `CMS.Api` / `CMS.Business` behind a focused interface in `CMS.Business/Abstractions`, with the concrete adapter in `CMS.Business/Integrations/<Service>` (or `CMS.Api/Workers`).
- **Never** call external providers from the browser or directly from `CMS.Web` (MVC 5).
- Keep all credentials and signing secrets in Azure Key Vault or DPAPI/environment configuration (`CMS_*` env vars, see `AUTH_SECURITY.md`).
- Common adapter pattern:
  1. Interface + real adapter + `Fake`/`Sandbox` implementation selected by configuration.
  2. Typed `IOptions<T>` class bound from `CMS_*` configuration; explicit per-request timeouts; retries with exponential backoff + jitter for transient network/`5xx`/`429` errors only; honour `Retry-After`; circuit breaker (`Microsoft.Extensions.Http.Resilience` / `Polly`).
  3. Structured logging (provider name, correlation `traceId`, outcome, latency); **never** log secrets, card/UPI details, OTPs, or unmasked PII (`NFR-05`).
  4. Asynchronous outbound notifications queue through the SQL `Notifications` outbox table with retry scheduling (`MaxAttempts`, `NextRetryOn`, `DedupeKey`).

### 0.2 Pinned Integration Packages (`R2` — Verified Dec 2026 Stable GA) `[Production-Grade Upgrade]`

| Capability | Pinned Package & Version | Target / Notes |
|---|---|---|
| **HTTP Resilience (API / Business)** | `Microsoft.Extensions.Http.Resilience 11.0.1` (`10.4.0` on strict `10.x` train; built on `Polly 8.9.1`) | Typed `HttpClient` adapters on `.NET 10 LTS` (`AddStandardResilienceHandler()`). Do **not** use deprecated `Microsoft.Extensions.Http.Polly`. |
| **HTTP Resilience (`CMS.Web`)** | `Polly 8.9.1` | Direct `ResiliencePipelineBuilder<HttpResponseMessage>` for `CMS.Web` (`.NET Fx 4.8.1`) `ApiClient` calls. |
| **Email (SMTP)** | `MailKit 5.0.0` + `MimeKit 5.0.0` | Behind `IEmailSender` (note v5.0 breaking API updates vs v4.x). |
| **Blob Storage** | `Azure.Storage.Blobs 12.30.2` | Behind `IFileStorage` (`AzureBlobStorage`); local testing via `Azurite`. |
| **Excel & XML Exports** | `ClosedXML 0.105.1` (MIT) + `System.Xml.Linq` | Tally XML/Excel, University exports, Payroll exports, Bulk imports. |
| **Malware / AV Scanning** | `nClam 9.0.0` (ClamAV TCP client) or Windows Defender CLI (`MpCmdRun.exe`) | Behind `IMalwareScanner`; Azure Blob deployments may pair with Azure Defender for Storage. |
| **Background Scheduling (Optional)** | `Hangfire.Core 1.8.25`, `Hangfire.SqlServer 1.8.25`, `Hangfire.AspNetCore 1.8.25` | Optional persistent SQL-backed recurring job scheduler & dashboard alongside native `.NET 10` `IHostedService` / `BackgroundService`. |

### 0.3 Background Worker Hosting `[Production-Grade Upgrade]`

Hosted as `BackgroundService` workers inside `CMS.Api` (or an independent `CMS.Worker` host / Hangfire `1.8.25` server sharing `CMS.Business`):

1. **`NotificationOutboxWorker`:** Polls `Notifications WHERE Status = 'Queued' AND (NextRetryOn IS NULL OR NextRetryOn <= SYSUTCDATETIME())` in bounded batches with exponential backoff; ensures `< 15 min` attendance shortage alert SLA (`CMS-PRD-BRD-001 §18.1`).
2. **`PaymentReconciliationWorker`:** Periodically calls `IPaymentGateway.FetchPaymentAsync` for `Payments` in `Pending` older than `10 minutes`.
3. **`FeeReminderAndLateFeeWorker`:** Daily scheduled run evaluating `LateFeeRules` and queuing `FeeReminders` (`FR-FEE-06`).
4. **`BiometricSyncWorker`:** Scheduled staff punch ingestion for `FR-ATT-06` (`Could — R1`).

---

## 1. Payment Gateway (`[Baseline: CMS-PRD-BRD-001 §14]`, `FR-ADM-03`, `FR-FEE-04`)

- **Why:** Online student fee payments (`FR-FEE-04`, target `>= 70%` online share per `BO-03`) and online admission application fee payments (`FR-ADM-03`).
- **Provider Selection Governance:** Provider-agnostic behind `IPaymentGateway` (`RazorpayGateway`, `PayUGateway`, `CCAvenueGateway`). Merchant KYC starts in **Week 2** (`R-05` mitigation); final production provider is locked by **Milestone M2 (End Week 7)**.
- **Env Vars:** `CMS_Payment__Provider`, `CMS_Payment__KeyId`, `CMS_Payment__KeySecret`, `CMS_Payment__WebhookSecret`, `CMS_Payment__ReturnUrl`, `CMS_Payment__BaseUrl` (sandbox/live), `CMS_Payment__WebhookTimestampToleranceSeconds` (default `300`).
- **SDK / Package:** Provider REST API via typed `HttpClient` hardened with `Microsoft.Extensions.Http.Resilience 11.0.1` (`Polly 8.9.1`), or vendor's official `.NET`-compatible SDK wrapped inside the adapter.
- **Service Layer & Reconciled Endpoints (`API.md` §2.3, §2.9):**
  - `IPaymentGateway` (`CreateOrderAsync`, `VerifySignature`, `FetchPaymentAsync`, `RefundAsync`) consumed by `FeePaymentService` and `AdmissionPaymentService`:
    - **Student Fees (`FR-FEE-04`):** `POST /api/v1/fees/payments` with `mode: "Online"` (canonical `CMS-PRD-BRD-001 §11.2` route; `POST /api/v1/fees/payments/online/initiate` is retained as an explicit alias delegating to the exact same `FeePaymentService` method).
    - **Admission Application Fees (`FR-ADM-03`):** `POST /api/v1/admissions/applications/{id}/payment` (authenticated via short-lived `applicationToken` issued by `POST /api/v1/admissions/applications`), creating a `Payments` row (`PaymentPurpose = 'ApplicationFee'`) and gateway order.
    - **Unified Webhook (`FR-FEE-04` & `FR-ADM-03`):** `POST /api/v1/fees/payments/webhook` settles both student fee payments and admission application fee payments in a single transactional stored-procedure flow (marking `Applications.Status = 'Submitted'` and setting `SubmittedOn` when `PaymentPurpose = 'ApplicationFee'`).
- **Setup Steps:** (1) Start merchant KYC in Week 2 (`R-05`); (2) obtain sandbox keys; (3) configure webhook endpoint `https://api.college.edu/api/v1/fees/payments/webhook` and secret; (4) store keys in secrets manager; (5) implement real adapter + `FakePaymentGateway`; (6) verify all sandbox scenarios.
- **Webhook Security & Replay Protection (`[Production-Grade Upgrade]`):**
  - Verify HMAC-SHA256 signature on the **raw HTTP request body** using constant-time comparison (`CryptographicOperations.FixedTimeEquals`) prior to JSON deserialization.
  - Validate provider webhook timestamp freshness (`|UtcNow - WebhookTimestamp| <= 300 seconds`); reject stale replays with `401` and log a security alert.
  - Insert `EventKey` into `PaymentWebhookEvents` (unique constraint) inside the settlement transaction; duplicate callbacks return `200 OK` no-op with zero duplicate receipts (`CMS-PRD-BRD-001 §18.1`).
- **Idempotency:** Mandatory `Idempotency-Key` header backed by `IdempotencyKeys` (`API.md` §1.3) plus filtered unique index on `Payments.IdempotencyKey` and `Payments.GatewayTxnId`.
- **Retries, Reconciliation & Dead-Letter Alerting:**
  - Order creation retries transient errors only; never mark a payment `Success` from the browser redirect alone — rely solely on verified webhook or server-side `FetchPaymentAsync`.
  - `PaymentReconciliationWorker` polls orders in `Pending` > 10 minutes. If a `Pending` order remains unresolved after **3 reconciliation cycles**, raise a **dead-letter alert** on the Accountant dashboard and operations alert channel (`[Production-Grade Upgrade]`).
- **Cost / Limits:** Per-transaction MDR per merchant agreement; amounts transmitted in smallest currency unit (`paise`, integer `Amount * 100`) per provider rules.
- **Fallback:** Display *"Online payment temporarily unavailable"*, accept counter payment (`Cash/Cheque/DD` per `R-05`), and reconcile queued `Pending` orders once gateway connectivity recovers.
- **Sandbox Testing:** Test cards/UPI IDs covering success, failure, user abandonment, duplicate webhook, delayed webhook, tampered signature, stale timestamp, and partial amount mismatch.

---

## 2. SMS Gateway (`[Baseline: CMS-PRD-BRD-001 §14]`, `FR-COM-02`, `FR-ATT-04`, `FR-FEE-06`)

- **Why:** OTP delivery (`FR-AUTH-07`), `< 75%` attendance shortage alerts (`FR-ATT-04`, `<= 15 min`), fee due reminders (`FR-FEE-06`), and application status updates (`FR-ADM-07`).
- **Env Vars:** `CMS_Sms__Provider`, `CMS_Sms__ApiUrl`, `CMS_Sms__ApiKey`, `CMS_Sms__SenderId`, `CMS_Sms__DltEntityId`.
- **SDK / Package:** Provider HTTP API via typed `HttpClient` + `Microsoft.Extensions.Http.Resilience 11.0.1`.
- **Service Layer:** `ISmsSender.SendAsync(to, templateCode, variables, ct)` reading approved `MessageTemplates` (`UQ(Code, Channel)`, `DltTemplateId`), executed asynchronously by `NotificationOutboxWorker`.
- **Setup & Regulatory Dependency (`CMS-PRD-BRD-001 §15`):** Register DLT Entity ID, Header/Sender ID, and every SMS template early (long regulatory lead time) before UAT.
- **Retries & `Notifications.DedupeKey` (`DATABASE.md`):**
  - `Notifications` table enforces a filtered unique index on `DedupeKey` (`WHERE DedupeKey IS NOT NULL`) and tracks `MaxAttempts`, `NextRetryOn`, and `ProviderMessageId`:
    - Attendance shortage alert: `ATT:{StudentId}:{CourseId}:{yyyy-MM-dd}`
    - Fee receipt confirmation: `RCP:{PaymentId}`
    - Fee due reminder: `FEE_DUE:{DemandId}:{yyyy-MM-dd}`
    - Application stage update: `APP:{ApplicationId}:{ToStatus}`
  - Worker retries transient failures up to `MaxAttempts` (default `5`) with exponential backoff.
- **Fallback & Testing:** In-app notification + email still delivered if SMS fails; failed SMS rows marked `Failed` and surfaced in Admin/Ops monitoring. `FakeSmsSender` logs to DB/console in `DEV`; provider sandbox numbers in `QA/SIT`.

---

## 3. Email — SMTP / SendGrid / Office 365 (`[Baseline: CMS-PRD-BRD-001 §14]`, `FR-AUTH-04`, `FR-COM-02`)

- **Why:** Payment receipt PDF attachments (`FR-FEE-05`), password reset & 2FA OTPs (`FR-AUTH-04, 07`), admission stage emails (`FR-ADM-07`), and notices (`FR-COM-01`).
- **Unified Env Vars (Standardized across all docs):**
  - `CMS_Smtp__Provider` (`MailKit` | `SendGrid` | `Office365` | `Fake`)
  - `CMS_Smtp__Host`, `CMS_Smtp__Port`, `CMS_Smtp__User`, `CMS_Smtp__Password`, `CMS_Smtp__From`, `CMS_Smtp__EnableSsl`
  - `CMS_Smtp__ApiKey` (optional, used only when `CMS_Smtp__Provider = SendGrid` REST API; SendGrid SMTP relay also works directly via `MailKit 5.0.0` using `User = apikey` and `Password = <key>`, keeping a single unified `CMS_Smtp__*` hierarchy).
- **SDK / Package:** **`MailKit 5.0.0`** + **`MimeKit 5.0.0`** (`IEmailSender.SendAsync(to, subject, htmlBody, attachments, ct)`).
- **Retries & Idempotency:** Queued via `Notifications` outbox (`DedupeKey = RCP:{PaymentId}` guarantees exactly one receipt email per payment).
- **Deliverability & Fallback:** SPF, DKIM, and DMARC records configured on the college sending domain. Provider switchable via `CMS_Smtp__Provider` config; password-reset/OTP delivery failures raise immediate operational alerts (`NFR-11`).
- **Testing:** `smtp4dev` or `Papercut` in `DEV`; provider sandbox in `QA/SIT`.

---

## 4. File Storage & Malware Scanning (`[Baseline: CMS-PRD-BRD-001 §12, §14]`, `FR-ADM-02`, `FR-STU-01`, `FR-MST-04`, `FR-COM-01`)

- **Why:** Admission documents, student documents/photos, institution logo, notice attachments, bulk Excel imports, and archived/generated PDFs.
- **Env Vars:** `CMS_Storage__Provider` (`LocalDisk` | `AzureBlob`), `CMS_Storage__RootPath` (e.g., `D:\cms-files`, strictly outside web root) OR `CMS_Storage__ConnectionString` + `CMS_Storage__Container`, plus `CMS_Malware__Provider` (`ClamAv` | `DefenderCli` | `AzureDefender` | `NoOpDevOnly`), `CMS_Malware__ClamHost`, `CMS_Malware__ClamPort` (`3310`).
- **SDK / Package:** Native `System.IO` for `LocalDiskStorage`; **`Azure.Storage.Blobs 12.30.2`** for `AzureBlobStorage`.
- **Service Layer:** `IFileStorage` (`SaveAsync`, `OpenReadAsync`, `DeleteAsync`). Database stores metadata and relative storage key only; downloads stream exclusively through authorized `CMS.Api` endpoints with `Content-Disposition: attachment` and `X-Content-Type-Options: nosniff` (zero direct public storage URLs).

### 4.1 Per-Upload-Type Validation Matrix (`[Baseline]` + `[Production-Grade Upgrade]`)

| Upload Type | FR ID | Allowed Extensions & Magic Bytes | Max Size | Storage Key Pattern |
|---|---|---|---|---|
| Admissions documents (photo, marksheets, ID, caste cert) | `FR-ADM-02` | `.pdf`, `.jpg`, `.jpeg`, `.png` | **2 MB** (`2,097,152` bytes, PDF baseline) | `admissions/{year}/{appId}/{uuid}.{ext}` |
| Student profile documents | `FR-STU-01` | `.pdf`, `.jpg`, `.jpeg`, `.png` | **2 MB** | `students/{studentId}/docs/{uuid}.{ext}` |
| Student / employee profile photo | `FR-STU-01`, `FR-FAC-01` | `.jpg`, `.jpeg`, `.png` | **1 MB** | `students/{studentId}/photo/{uuid}.{ext}` |
| Notice / event attachments | `FR-COM-01`, `FR-COM-03` | `.pdf`, `.jpg`, `.jpeg`, `.png`, `.docx`, `.xlsx` | **5 MB** | `notices/{noticeId}/{uuid}.{ext}` |
| Institution logo | `FR-MST-04` | `.png`, `.jpg`, `.jpeg` (raster recommended; SVG disallowed unless sanitized) | **1 MB** | `branding/{uuid}.{ext}` |
| Bulk import Excel (masters / marks) | `FR-MST-05`, `FR-EXM-04` | `.xlsx` (PKZip magic bytes + `ClosedXML 0.105.1` structural open) | **10 MB** | Transient `imports/{uuid}.xlsx` (purged post-import) |

### 4.2 Malware Scanning Hook (`IMalwareScanner`) `[Production-Grade Upgrade]`

Every uploaded stream undergoes extension + MIME + magic-byte validation followed by `IMalwareScanner.ScanAsync(Stream content, string fileName, CancellationToken ct)` **before** persisting to `IFileStorage` or writing DB metadata:

- **On-prem Windows / Linux (`ClamAvScanner`):** Streams bytes via **`nClam 9.0.0`** to ClamAV daemon (`clamd`, TCP `3310`).
- **On-prem Windows Server 2025/2022 (`DefenderCliScanner`):** Writes to an isolated non-executable quarantine temp path and executes `MpCmdRun.exe -Scan -ScanType 3 -DisableRemediation -File <path>`.
- **Azure Hosting:** Quarantine staging blob container scanned by **Microsoft Defender for Storage** before promoting to the production container.
- **`DEV` Only:** `NoOpMalwareScanner` (logs a warning; startup check blocks `NoOpMalwareScanner` in `UAT`/`PROD`).
- **Infected File Behaviour:** Immediately deletes temp stream, logs security alert to `AuditLog`/Serilog, and returns `422 Unprocessable Entity` (`MALWARE_DETECTED`).
- **Transactional Ordering & DR:** Persist validated blob first -> insert DB metadata row -> if DB commit fails, delete orphaned blob. File store backups are included in daily DR snapshots (`NFR-08`).

---

## 5. Accounting — Tally Export (`[Baseline: CMS-PRD-BRD-001 §14]`, `FR-FEE-08`)

- **Why:** Automated export of daily/periodic fee collections, concessions, and refunds to Tally (full general-ledger accounting is out of scope per `CMS-PRD-BRD-001 §4.2`).
- **Endpoint & Format:** `GET /api/v1/fees/export/tally?from=&to=&format=xml|xlsx&reexport=false` (`ACC`).
- **Service Layer:** `IAccountingExporter` -> `TallyXmlExporter` (`System.Xml.Linq` generating `ENVELOPE > BODY > IMPORTDATA > REQUESTDATA > TALLYMESSAGE > VOUCHER` for Receipt/Contra/CreditNote vouchers) and `TallyExcelExporter` (`ClosedXML 0.105.1`).
- **Idempotency & Audit (`AccountingExports` in `DATABASE.md`):**
  - Every export batch is persisted in **`AccountingExports`** (`ExportBatchId PK`, `ExportType = 'Tally'`, `FromDate`, `ToDate`, `RecordCount`, `TotalAmount`, `FileHash` SHA-256, `FileName`, `ExportedBy`, `ExportedOn`, `IsReexport`).
  - Re-requesting an already exported date range returns `409 Conflict` (`DUPLICATE_RESOURCE`) unless the Accountant explicitly passes `reexport=true` after SweetAlert2 confirmation.
- **Security & Testing:** Escape leading Excel formula characters (`=`, `+`, `-`, `@`, `\t`, `\r`) on all text cells. Validate exported XML/Excel files by importing into a Tally test company during `QA/SIT` and `UAT`.

---

## 6. Biometric Attendance Devices (`[Baseline: CMS-PRD-BRD-001 §14]`, `FR-ATT-06` — `Could` in Release 1.0)

- **Why:** Automated ingestion of daily **staff** attendance punches (`FR-ATT-06`, `Could` in Release 1.0). Student classroom attendance remains faculty-marked per timetable period (`FR-ATT-01`).
- **Interface & Adapters:** `IBiometricImporter` (`FetchPunchesAsync(DateTime sinceWatermark, CancellationToken ct)`):
  - `BiometricDbAdapter` — polls a read-only vendor staging SQL view/table using `Microsoft.Data.SqlClient 8.0.0`.
  - `BiometricCsvAdapter` — ingests scheduled CSV drops from a configured watch folder OR manual CSV upload via `POST /api/v1/attendance/biometric/import`.
  - `FakeBiometricImporter` — deterministic test adapter for `DEV` and unit tests.
- **Env Vars:** `CMS_Biometric__Mode` (`DbSync` | `CsvFolder` | `ManualOnly`), `CMS_Biometric__ConnectionString`, `CMS_Biometric__WatchFolder`, `CMS_Biometric__PollIntervalMinutes` (default `30`), `CMS_Biometric__GraceMinutes` (default `15`).
- **Endpoints (`API.md` §2.7):** `POST /api/v1/attendance/biometric/sync`, `POST /api/v1/attendance/biometric/import`, `GET /api/v1/attendance/biometric/sync-logs`, `GET /api/v1/attendance/staff`.
- **Schema & Deduplication (`DATABASE.md`):**
  - `BiometricSyncLogs` (`SyncLogId`, `SourceMode`, `WatermarkFrom`, `WatermarkTo`, `RecordsRead`, `InsertedCount`, `SkippedDuplicateCount`, `UnmatchedCount`, `Status`, `ErrorDetails`, `StartedOn`, `CompletedOn`).
  - `EmployeeAttendance` (`EmployeeAttendanceId`, `EmployeeId FK`, `AttendanceDate`, `FirstInTime`, `LastOutTime`, `WorkMinutes`, `Status` `'Present'|'HalfDay'|'Absent'|'Leave'|'Holiday'|'NeedsReview'`, `Source` `'Biometric'|'Manual'`, `UQ(EmployeeId, AttendanceDate)`).
  - Raw punch deduplication key: `(DeviceId, BiometricUserCode, PunchTimestamp)`.
- **Shift / Punch Rules & Error Handling:**
  - Maps `BiometricUserCode` to `Employees.EmployeeCode` (or `BiometricCode`). Unmatched codes are recorded in `BiometricSyncLogs.ErrorDetails` and surfaced in the Admin Biometric Sync screen without aborting valid employee rows.
  - Earliest punch of the day = `FirstInTime`; latest punch = `LastOutTime`; single punch on a working day is flagged `NeedsReview`; approved `LeaveApplications` and `Holidays` are cross-checked before marking `Absent`.

---

## 7. University Portal Exports (`[Baseline: CMS-PRD-BRD-001 §14]`, `FR-RPT-03` — `Should`)

- **Why:** Generate affiliating-university prescribed registration, exam nomination, and semester result upload files (`FR-RPT-03`). File-based export only (no live external university API assumed in Release 1.0).
- **Interface & Adapters:** `IUniversityExporter` (`ExportRegistrationsAsync`, `ExportExamEntriesAsync`, `ExportResultsAsync`) -> `UniversityCsvExporter`, `UniversityExcelExporter` (`ClosedXML 0.105.1`), and `UniversityXmlExporter` (`System.Xml.Linq`), driven by declarative column-mapping profiles.
- **Endpoint (`API.md` §2.14):** `GET /api/v1/reports/university-export?exportType=Registration|ExamForm|Results&academicYearId=&programId=&examId=&format=csv|xlsx|xml` (`EXC`, `RG`, `SA`).
- **Standard Output Contracts (Customizable Column Mapping):**
  - **Registration Export:** `UniversityCode`, `AcademicYear`, `ProgramCode`, `EnrolmentNo`, `StudentName`, `DOB (dd-MMM-yyyy)`, `Gender`, `Category`, `PreviousQualification`, `MarksPercent`, `AdmissionDate`.
  - **Results Export:** `UniversityCode`, `ExamCode`, `EnrolmentNo`, `CourseCode`, `InternalMarks`, `ExternalMarks`, `TotalMarks`, `Grade`, `GradePoint`, `SGPA`, `CGPA`, `ResultStatus`.
- **Controls, Audit & Pre-UAT Governance:**
  - Every export batch is logged in `AccountingExports` (`ExportType = 'University'`, `FileHash`, `RecordCount`, `ExportedBy`, `ExportedOn`) and `AuditLog`.
  - CSV/Excel formula-injection characters (`=`, `+`, `-`, `@`, `\t`, `\r`) are escaped; pre-flight validation blocks export with `422` if mandatory university fields (e.g., `EnrolmentNo`) are missing or exam marks are unapproved.
  - **Governance Gate:** Exact affiliating-university column order/headers are confirmed with the Controller of Examinations & Registrar by **M2 (End W7)** / prior to Sprint 7 (`W20`) via template config without modifying `IUniversityExporter` code.

---

## 8. Payroll System Export (`[Baseline: CMS-PRD-BRD-001 §4.2, FR-FAC-05]` — `Should`)

- **Why:** `CMS-PRD-BRD-001 §4.2` explicitly excludes a full statutory payroll engine from Release 1.0; `FR-FAC-05` requires exporting monthly staff attendance and leave summaries to the college's existing payroll software.
- **Endpoint (`API.md` §2.5):** `GET /api/v1/reports/payroll-export?month=YYYY-MM&departmentId=&format=xlsx|csv` (`SA`, `ACC`, `RG`).
- **Service Layer:** `IPayrollExporter` (`GenerateMonthlyExportAsync(int year, int month, int? departmentId, ExportFormat format, CancellationToken ct)`) -> `PayrollExcelExporter` (`ClosedXML 0.105.1`) and `PayrollCsvExporter`.
- **Data Sources & Computation Rules:**
  - Aggregates active `Employees` for the target month, `Holidays`, approved `LeaveApplications` (grouped by `LeaveTypes` paid vs unpaid LOP), and `EmployeeAttendance` (when `FR-ATT-06` biometric is enabled; otherwise `PresentDays = WorkingDays - UnpaidLopDays`).
  - **Standard Export Columns:** `EmployeeCode`, `EmployeeName`, `DepartmentCode`, `Designation`, `EmployeeType`, `Month`, `TotalCalendarDays`, `WorkingDays`, `Holidays`, `PresentDays`, `PaidLeaveDays`, `UnpaidLopDays`, `PayableDays`, `Remarks`.
- **Idempotency, Audit & Privacy:**
  - Finalized monthly exports are recorded in `AccountingExports` (`ExportType = 'Payroll'`, `FromDate`/`ToDate` = month boundaries, `FileHash`) and `AuditLog` (`NFR-10`).
  - Formula-injection escaping (`=`, `+`, `-`, `@`, `\t`, `\r`) applied to all string cells; sensitive bank/PAN fields outside CMS scope are excluded.

---

## 9. AI Providers (Not in Release 1.0)

`CMS-PRD-BRD-001` v1.0 contains no AI features in Release 1.0 (AI-based dropout prediction is deferred to Future Enhancements Backlog §4.3). If introduced in a future release, it must follow the same pattern: `IAiService` abstraction, credentials in Key Vault, strict timeouts/retries/fallback, and zero PII transmitted without explicit DPDP consent and a Data Processing Agreement.

---

## 10. Integration Test Matrix

| Integration | Unit (`Fake*` / Mock) | Sandbox / Integration (`QA/SIT`) | Manual / UAT Sign-off |
|---|---|---|---|
| **Payment Gateway (`FR-ADM-03, FR-FEE-04`)** | Raw-body HMAC verify, replay timestamp window, idempotency cache/conflict, state machine | Provider sandbox: success, failure, abandon, duplicate/delayed webhook, stale timestamp, amount mismatch | UAT with test cards/UPI + reconciliation job check |
| **SMS Gateway (`FR-COM-02, FR-ATT-04`)** | Template rendering, `DedupeKey` uniqueness | Provider sandbox test numbers + outbox retry/backoff | DLT Entity ID, Sender ID, and template approval audit |
| **Email (`MailKit 5.0.0`)** | Template rendering, `RCP:{PaymentId}` dedupe, attachment binding | `smtp4dev` / `Papercut` locally; provider sandbox in QA | Real inbox delivery + SPF/DKIM/DMARC spam check |
| **File Storage & Malware (`nClam 9.0.0`)** | Extension/MIME/magic-byte validator, size limits (`1/2/5/10 MB`), EICAR virus mock | `Azurite` blob emulator + local `clamd` / Defender CLI | Large file rejection, disguised `.exe` rejection, AV block (`422`) |
| **Accounting — Tally (`FR-FEE-08`)** | XML voucher schema, Excel formula escaping, duplicate-batch guard | Sample batch export + `AccountingExports` hash check | Import test XML/Excel into Tally test company with Accountant |
| **Biometric (`FR-ATT-06`)** | Punch parser, `(DeviceId, UserCode, Timestamp)` dedupe, single-punch `NeedsReview` | Sample vendor CSV + staging DB view watermark sync + `BiometricSyncLogs` | Sample device export reconciliation with HR/Admin |
| **University Export (`FR-RPT-03`)** | Column mapping, formula escaping, `422` missing-field guard | Seeded student/result export + `AccountingExports` hash | Test upload against affiliating university validator/template |
| **Payroll Export (`FR-FAC-05`)** | Working-day, holiday, paid leave, and LOP arithmetic | Monthly `.xlsx`/`.csv` generation from seeded `LeaveApplications` + `Holidays` | Finance/Payroll team import verification |
