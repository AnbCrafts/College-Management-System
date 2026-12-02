# CMS — Production System Design Table of Contents

> **Document Location:** `docs/SYSTEM_DESIGN.md`  
> **Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (`01 December 2026`, §§8–15, §§17–19)  
> **Companion Specs:** `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, `AUTH_SECURITY.md`, `INTEGRATIONS.md`, `OPERATIONS_RUNBOOK.md`, `DATA_MIGRATION.md`, `TESTING.md`  
> **Format:** Categorized System Design Table of Contents mapping every CMS platform problem/scenario to its recommended **Solution Tool / Tech Stack** and **Engineering Practice / Pattern**.  
> **Labeling Legend:** `[Baseline]` = mandated by `CMS-PRD-BRD-001 v1.0` · `[Upgrade]` = `[Production-Grade Upgrade]` verified Dec 2026 GA tooling/pattern.

---

## Master System Design Index

| # | System Design Domain | Scenarios | Primary Specs |
|---|---|---|---|
| **1** | [Architecture, Tier Isolation & API Boundary](#1-architecture-tier-isolation--api-boundary) | `SD-01` – `SD-04` | `ARCHITECTURE.md`, `AGENTS.md` |
| **2** | [Authentication, Token Lifecycle & Session Concurrency](#2-authentication-token-lifecycle--session-concurrency) | `SD-05` – `SD-10` | `AUTH_SECURITY.md`, `API.md` |
| **3** | [Authorization, 11-Role RBAC & Record-Level IDOR Protection](#3-authorization-11-role-rbac--record-level-idor-protection) | `SD-11` – `SD-14` | `AUTH_SECURITY.md`, `DATABASE.md` |
| **4** | [Database Architecture, Stored Procedures & Transaction Integrity](#4-database-architecture-stored-procedures--transaction-integrity) | `SD-15` – `SD-21` | `DATABASE.md`, `ARCHITECTURE.md` |
| **5** | [Financial Consistency, Idempotency & Webhook Reconciliation](#5-financial-consistency-idempotency--webhook-reconciliation) | `SD-22` – `SD-26` | `API.md`, `DATABASE.md`, `INTEGRATIONS.md` |
| **6** | [Scalability, Caching & Peak-Load Handling (1,500 Concurrent Users)](#6-scalability-caching--peak-load-handling-1500-concurrent-users) | `SD-27` – `SD-32` | `ARCHITECTURE.md`, `OPERATIONS_RUNBOOK.md` |
| **7** | [Asynchronous Processing, Transactional Outbox & Real-Time Alerts](#7-asynchronous-processing-transactional-outbox--real-time-alerts) | `SD-33` – `SD-36` | `INTEGRATIONS.md`, `DATABASE.md` |
| **8** | [External Integrations, Vendor Isolation & Fault Resilience](#8-external-integrations-vendor-isolation--fault-resilience) | `SD-37` – `SD-41` | `INTEGRATIONS.md`, `ARCHITECTURE.md` |
| **9** | [File Upload Security, Malware Scanning & Document Serving](#9-file-upload-security-malware-scanning--document-serving) | `SD-42` – `SD-45` | `AUTH_SECURITY.md`, `INTEGRATIONS.md` |
| **10** | [Application Security, Cryptography & Privacy (OWASP & DPDP Act 2023)](#10-application-security-cryptography--privacy-owasp--dpdp-act-2023) | `SD-46` – `SD-51` | `AUTH_SECURITY.md`, `DATABASE.md` |
| **11** | [Core Academic & Administrative Rule Engines](#11-core-academic--administrative-rule-engines) | `SD-52` – `SD-56` | `FEATURES.md`, `DATABASE.md` |
| **12** | [Observability, Structured Logging & Production Diagnostics](#12-observability-structured-logging--production-diagnostics) | `SD-57` – `SD-60` | `DEBUGGING.md`, `OPERATIONS_RUNBOOK.md` |
| **13** | [High Availability, Backup/DR & Multi-Environment Promotion](#13-high-availability-backupdr--multi-environment-promotion) | `SD-61` – `SD-64` | `OPERATIONS_RUNBOOK.md`, `SETUP.md` |
| **14** | [Legacy Data Migration, Archival & Quality Assurance Gates](#14-legacy-data-migration-archival--quality-assurance-gates) | `SD-65` – `SD-68` | `DATA_MIGRATION.md`, `TESTING.md` |

---

## 1. Architecture, Tier Isolation & API Boundary

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-01` | Decouple presentation UI from business rules and database so UI can later migrate off MVC 5 (`R-09`) | `CMS.Web` (`Microsoft.AspNet.Mvc 5.3.0`, `.NET Framework 4.8.1`) + `CMS.Api` (`.NET 10.0.15 LTS`) + `CMS.Models` (`.NET Standard 2.0`) | Strict API-first N-tier isolation: `CMS.Web` references `CMS.Models` only, holds zero SQL connection strings, and calls `CMS.Api` `/api/v1/*` via typed `ApiClient`. | `[Baseline + Upgrade]` |
| `SD-02` | Enforce clean dependency direction and prevent data-access leakage across layers | Visual Studio 7-project solution (`CMS.Web`, `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Models`, `CMS.Database`, `CMS.Tests.*`) | Directed acyclic dependency graph (`Api → Business → DataAccess → Models`; `Web → Models`), verified by CI project-reference checks and architecture tests. | `[Baseline]` |
| `SD-03` | Standardize API contracts, validation failures, and unexpected runtime errors across 15 modules | ASP.NET Core 10 Middleware + `FluentValidation 12.2.0` + `Swashbuckle.AspNetCore 11.0.1` / `Scalar.AspNetCore 2.16.20` (non-PROD) | Two-tier response contract: standard `{ success, message, data, errors[], traceId }` envelope for `2xx`/`4xx` domain errors; RFC 7807 `ProblemDetails` on unhandled `5xx` faults; Swagger/Scalar disabled in `PROD`. | `[Baseline + Upgrade]` |
| `SD-04` | Support non-breaking evolution of REST contracts without breaking `CMS.Web` or integrators | ASP.NET Core URL segment routing (`/api/v1/...`) | Path-based major versioning (`/api/v1`), additive-only JSON fields within a major version, and >= 1 academic term deprecation window with RFC 8594 `Deprecation`/`Sunset` headers. | `[Baseline]` |

---

## 2. Authentication, Token Lifecycle & Session Concurrency

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-05` | Secure credential storage resisting brute-force and GPU cracking | Native `.NET 10` `Rfc2898DeriveBytes.Pbkdf2` + `CryptographicOperations.FixedTimeEquals` (`BCrypt.Net-Next 4.2.0` compatible) | `PBKDF2-HMAC-SHA256` with `>= 600,000` iterations and 128-bit per-user CSPRNG salt (`PBKDF2-SHA256$600000$<salt>$<hash>`), constant-time comparison, and 5-password history check. | `[Baseline + Upgrade]` |
| `SD-06` | Prevent browser XSS token theft while keeping API stateless (`FR-AUTH-02`) | `Microsoft.AspNetCore.Authentication.JwtBearer 10.0.15` + `Microsoft.IdentityModel.Tokens 8.23.0` + MVC `HttpOnly` Cookies | Short-lived JWT (`15–30 min`, default `20 min`) + `7-day` opaque 256-bit refresh token stored hashed in `CMS.RefreshTokens`; `CMS.Web` stores tokens strictly in `HttpOnly`, `Secure` cookies (never `localStorage`). | `[Baseline]` |
| `SD-07` | Prevent cross-site payment gateway POST/redirect callbacks from dropping the user's MVC login session | MVC Cookie configuration (`SameSite=Lax`) | Set `SameSite=Lax` (not `Strict`) on `CMS.Web` auth cookies so Razorpay/PayU/CCAvenue return redirects preserve session state while `[ValidateAntiForgeryToken]` protects all POST/PUT/DELETE forms. | `[Upgrade]` |
| `SD-08` | Prevent parallel dashboard AJAX calls from triggering duplicate refresh-token rotation and false theft revocation | `ConcurrentDictionary<string, SemaphoreSlim>` (single-node) or Redis distributed lock (`StackExchange.Redis 3.4.35`) | Single-flight silent-refresh lock inside `CMS.Web` `ApiClient`: threads wait on the token-family lock, re-check if the cookie was already refreshed by the winning thread, and only then call `/auth/refresh-token`. | `[Upgrade]` |
| `SD-09` | Detect refresh-token theft and support instant logout / deactivation across devices (`FR-AUTH-08`) | `CMS.RefreshTokens` (`TokenFamilyId`) + `Users.SecurityStamp` + `CMS.usp_AUTH_RefreshToken_Rotate` | Rotating refresh tokens on every use; replay of any revoked token atomically revokes the entire `TokenFamilyId` chain; middleware validates cached `SecurityStamp` on every call for instant revocation. | `[Baseline + Upgrade]` |
| `SD-10` | Protect privileged roles and block credential-stuffing / password-reset enumeration (`FR-AUTH-04/05/07`) | ASP.NET Core `RateLimiter` + `CMS.UserOtps` + `CMS.PasswordResetTokens` + `MailKit 5.0.0` | Mandatory email/SMS 2FA OTP (`5-min` expiry) for `SA`/`ACC`/`EXC`; `5`-failure `423 Locked` account lockout; `5/min` rate limit on `/auth/*`; identical generic responses on login and forgot-password. | `[Baseline + Upgrade]` |

---

## 3. Authorization, 11-Role RBAC & Record-Level IDOR Protection

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-11` | Enforce fine-grained permissions across 11 roles without overflowing the 4 KB browser cookie limit | `Roles`, `Permissions`, `RolePermissions` + ASP.NET Core `IAuthorizationPolicyProvider` + `IMemoryCache` / Redis `3.4.35` | Compact JWT claims (`sub`, `role_id`, `sec_stamp`, `tfid` `< 1 KB`); API resolves `role_id` → permission codes from server-side cache invalidated immediately on role-permission edits. | `[Upgrade]` |
| `SD-12` | Prevent horizontal & vertical IDOR across student, parent, faculty, and HOD endpoints | ASP.NET Core Resource Handlers + SQL Stored Procedures (`@RequestingUserId`, `@RequestingRole`) | Never trust route/body IDs alone: API injects caller identity from validated JWT claims into every SP, which filters by `StudentId`, `GuardianId` (linked wards), `AllocatedSections`, or `DepartmentId`. | `[Baseline]` |
| `SD-13` | Defense-in-depth row isolation for high-sensitivity tables (`Students`, `Payments`, `Results`) | SQL Server `SESSION_CONTEXT('UserId')` + Row-Level Security (`SECURITY POLICY`) | Repository optionally sets `sp_set_session_context` on connection open so database-level predicates enforce ownership even across nested SP calls. | `[Upgrade]` |
| `SD-14` | Pre-enrolment applicant self-service before a student login account exists (`FR-ADM-02/03/07`) | Scoped short-lived `X-Application-Token` (HMAC/JWT) + `Applications` table | Issue an application-scoped token bound to `(ApplicationId, ApplicationNo)` so applicants can upload docs, pay application fees, and check status without full `STU` role access. | `[Upgrade]` |

---

## 4. Database Architecture, Stored Procedures & Transaction Integrity

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-15` | Eliminate SQL injection and enforce strict DBA/App contract (`CMS-PRD-BRD-001 §9.5`) | `Microsoft.Data.SqlClient 8.0.0` + `SQL Server 2025 (17.x) CU11` (`2022 CU28` compatible) + `cms_app` login | Zero ORM/dynamic SQL; `CommandType.StoredProcedure` (`usp_<Module>_<Entity>_<Action>`) with typed `SqlParameter` only; `cms_app` granted `EXECUTE` on SPs and `DENY` on base tables. | `[Baseline]` |
| `SD-16` | High-throughput bulk writes for period attendance and exam marks (`FR-ATT-01`, `FR-EXM-04`) | SQL Table-Valued Parameters (`TVP`: `AttendanceDetailType`, `MarkEntryType`) + `SqlCommand` | Send entire section roster (`60–120` rows) in a single round trip via TVP inside an explicit `BEGIN TRAN` with `SET NOCOUNT ON`, `TRY...CATCH`, and `THROW`. | `[Baseline]` |
| `SD-17` | Prevent reporting/dashboard queries from blocking live attendance and fee transactions | SQL Server `READ_COMMITTED_SNAPSHOT` (`RCSI`) + `UPDLOCK, HOLDLOCK` where serialized | Enable `RCSI` at database level so `SELECT` readers never block `INSERT/UPDATE` writers, while critical uniqueness/sequence checks use targeted locking hints. | `[Upgrade]` |
| `SD-18` | Prevent lost updates on concurrent edits (marks moderation, student profile, bed/route capacity) | SQL `ROWVERSION` (`timestamp`) columns + HTTP `If-Match` / `ETag` (`409 Conflict`) | Include `RowVersion` in mutable DTOs and `WHERE RowVersion = @RowVersion` inside update SPs; zero rows affected raises `409 Conflict` (`CONCURRENCY_CONFLICT`). | `[Upgrade]` |
| `SD-19` | Generate gapless/unique human-readable identifiers under concurrency (`EnrolmentNo`, `ReceiptNo`, `ApplicationNo`) | SQL `SEQUENCE` objects (`Seq_ReceiptNo`, `Seq_EnrolmentNo`, `Seq_ApplicationNo`, `Seq_HallTicketNo`) | Atomic `NEXT VALUE FOR` inside transactional SPs (or `UPDLOCK, HOLDLOCK` fiscal-year counter table for strict gapless receipts) ensuring zero duplicate numbers across replicas. | `[Upgrade]` |
| `SD-20` | Preserve referential & compliance history while supporting entity deletion (`NFR-10`) | `isDeleted BIT` soft-delete + `createdBy/At`, `updatedBy/At`, `active`, `logs`, `correlationId`, `rowVersion` + filtered `UNIQUE` indexes (`WHERE isDeleted = 0`) | Standard audit/lifecycle columns on every table in `CMS` schema; append-only audit tables (`CMS.AuditLog`, `CMS.LoginAudit`, `CMS.PaymentWebhookEvents`) remain strictly insert-only in SPs. | `[Baseline + Upgrade]` |
| `SD-21` | Deterministic, zero-drift database schema deployments across environments | SSDT `CMS.Database.sqlproj` + `Microsoft.SqlServer.DacFx 170.6.60` (`SqlPackage`) | Source-controlled tables, TVPs, `SEQUENCE`s, SPs, and idempotent post-deploy seed scripts compiled to versioned `.dacpac` artifacts and deployed via CI/CD. | `[Baseline]` |

---

## 5. Financial Consistency, Idempotency & Webhook Reconciliation

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-22` | Prevent double-charging or duplicate receipts on client retries (`FR-FEE-04`, `§11.1`) | `Idempotency-Key` UUID header + `CMS.IdempotencyKeys` (24-h TTL + request hash) | Require `Idempotency-Key` on payment/refund POSTs; replay with same key & body returns stored response (`200/201`); same key with different payload returns `422`. | `[Baseline + Upgrade]` |
| `SD-23` | Handle duplicate, out-of-order, or spoofed payment gateway webhooks (`§18.1`) | Raw-body HMAC-SHA256 verification + `CMS.PaymentWebhookEvents` (`UQ(Provider, EventKey)`) | Verify raw-body signature + `5-min` timestamp window first (`401` on invalid); insert `EventKey` atomically; duplicate callbacks short-circuit `200 OK` without creating duplicate receipts. | `[Baseline + Upgrade]` |
| `SD-24` | Recover payments where user closed browser before redirect and webhook was delayed/dropped | `PaymentReconciliationWorker` (`BackgroundService`) + `IPaymentGateway.FetchPaymentAsync` | Poll `CMS.Payments WHERE Status = 'Pending' AND createdAt < DATEADD(MINUTE, -10, SYSUTCDATETIME())` against gateway status API and atomically settle or mark `Failed`. | `[Upgrade]` |
| `SD-25` | Prevent concurrent online + counter payments or over-allocation on student fee demands | Atomic SP `usp_FEE_Payment_Insert` + `UPDLOCK, HOLDLOCK` on `StudentFeeDemands` | Lock target `StudentFeeDemands` rows inside transaction, verify `PaidAmount + PayAmount <= NetPayable`, update demand status, insert `PaymentDetails`, and allocate receipt number. | `[Upgrade]` |
| `SD-26` | Prevent double posting of daily/term fee collections to Tally (`FR-FEE-08`) | `CMS.AccountingExports` (`ExportBatchId`, date range, SHA-256 hash) + `ClosedXML 0.105.1` / `System.Xml.Linq` | Track exported payment batches in `CMS.AccountingExports` so re-exports require an explicit override flag and are fully audited. | `[Upgrade]` |

---

## 6. Scalability, Caching & Peak-Load Handling (1,500 Concurrent Users)

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-27` | Support `10,000` students, `1,000` staff, and `1,500` concurrent users without DB exhaustion (`NFR-02`) | `IIS 10.0` ARR / Azure Load Balancer + stateless `CMS.Api` (`.NET 10 LTS`) + `Microsoft.Data.SqlClient 8.0.0` pooling | Stateless horizontal scale-out of `CMS.Api`; open SQL connections late, close early via `using` blocks, async `ExecuteReaderAsync`, and right-sized connection pools. | `[Baseline + Upgrade]` |
| `SD-28` | Prevent cache/rate-limit/cookie drift across multi-node IIS/API instances | `StackExchange.Redis 3.4.35` + `Microsoft.Extensions.Caching.StackExchangeRedis 10.0.15` + `DataProtection.StackExchangeRedis 10.0.15` + shared IIS `<machineKey>` | Single-node R1 uses `IMemoryCache`; scale-out uses Redis for RBAC permission maps, master-data pub/sub invalidation, distributed rate limiting, and shared Data Protection / MVC `<machineKey>`. | `[Upgrade]` |
| `SD-29` | Keep list screens and Student 360 fast at 10,000+ rows (`NFR-01`: page `< 2 s`, API `< 500 ms`) | SQL Server `OFFSET/FETCH` paging + covering/filtered indexes (`IX_Students_Search`, etc.) + `DataTables 3.1.6` | All search, sort, and paging execute inside SQL SPs (`PageNo`, `PageSize <= 100`, `TotalCount` OUTPUT) — never load full tables into C# memory. | `[Baseline]` |
| `SD-30` | Survive result-day and fee-deadline traffic spikes (`R-06`) | Output caching / `ETag` on published read-only results & notices + `RCSI` + read-replica option | Cache immutable published results, active master catalogs, and notices; isolate heavy analytics/MIS queries via covering indexes and optional Always On read-only secondary routing. | `[Upgrade]` |
| `SD-31` | Prevent IIS worker-process interference between Web UI and REST API | Separate IIS 10 Application Pools (`CMS.Web` `.NET CLR v4.0` vs `CMS.Api` `No Managed Code`) | Isolate memory, recycling, and scaling policies for `CMS.Web` and `CMS.Api`; configure `StartMode = AlwaysRunning` and `Idle Time-out = 0` for API/worker hosts. | `[Baseline + Upgrade]` |
| `SD-32` | Minimize browser payload and meet `NFR-01` (`< 2 s` page load) on mobile/campus Wi-Fi | IIS Brotli/Gzip dynamic & static compression + bundled/minified CSS/JS + `Chart.js 4.6.2` | Enable HTTP compression, long-lived cache-busting asset hashes (`asp-append-version` / bundle versioning), and lazy-loaded dashboard widgets. | `[Upgrade]` |

---

## 7. Asynchronous Workflows, Transactional Outbox & Real-Time Alerts

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-33` | Guarantee `< 75%` attendance alerts fire reliably within `<= 15 min` (`§18.1`, `BO-04`) | `CMS.Notifications` Outbox table + `NotificationOutboxWorker` (`IHostedService` / `Hangfire 1.8.25`) | `CMS.usp_ATT_Attendance_SaveBulk` computes updated subject `%` atomically and inserts `Queued` alert rows in the same SQL transaction; worker polls every `30–60 s` with `DedupeKey`. | `[Baseline + Upgrade]` |
| `SD-34` | Prevent SMTP/SMS gateway slowness from blocking user-facing API requests | Transactional Outbox pattern (`Notifications`: `Status`, `Attempts`, `NextRetryOn`) | Enqueue email/SMS/in-app notifications in SQL inside the business transaction and dispatch asynchronously with exponential backoff and dead-letter (`Failed`) escalation. | `[Upgrade]` |
| `SD-35` | Offload heavy bulk operations (hall-ticket PDF batches, NAAC/regulatory reports, result processing) | `Prefer: respond-async` (`202 Accepted` + job status endpoint) + `QuestPDF 2026.9.2` / `ClosedXML 0.105.1` | Stream single receipts/grade cards synchronously (`< 10 s` `NFR-01`); offload multi-hundred-student PDF/ZIP generation to background jobs returning downloadable artifacts. | `[Upgrade]` |
| `SD-36` | Execute recurring daily/scheduled jobs (late-fee accrual, due reminders, biometric punch sync) | `FeeReminderAndLateFeeWorker` + `BiometricSyncWorker` (`BackgroundService` or `Hangfire.SqlServer 1.8.25`) | Idempotent scheduled workers using SQL distributed locks / Hangfire persistence so multiple API nodes never execute the same daily batch twice. | `[Upgrade]` |

---

## 8. External Integrations, Vendor Isolation & Fault Resilience

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-37` | Prevent vendor lock-in across payment, SMS, email, storage, and AV providers (`§14`) | Strategy/Adapter interfaces in `CMS.Business/Abstractions` (`IPaymentGateway`, `ISmsSender`, `IEmailSender`, `IFileStorage`, `IMalwareScanner`) | All external SDKs live in `CMS.Business/Integrations/<Vendor>`; `DEV`/`QA` switch cleanly to `Fake`/`Sandbox` implementations via `CMS_*` configuration. | `[Baseline + Upgrade]` |
| `SD-38` | Prevent cascading failures when external gateways or `CMS.Api` experience transient timeouts | `Microsoft.Extensions.Http.Resilience 11.0.1` (`CMS.Api`) + `Polly 8.9.1` (`CMS.Web` `ApiClient`) | Typed `HttpClient` pipelines with per-attempt timeouts, capped retries with exponential backoff + jitter (respecting `Retry-After`, idempotent/safe calls only), and circuit breakers. | `[Upgrade]` |
| `SD-39` | Comply with Indian telecom regulations for transactional OTP/alert SMS (`§15`) | `ISmsSender` (MSG91 / Textlocal / Twilio India) + `MessageTemplates.DltTemplateId` | Register Principal Entity ID + DLT Template IDs in `W2` (`R-05`/deps); pass `DltTemplateId` on every SMS dispatch and validate template variable lengths. | `[Baseline + Upgrade]` |
| `SD-40` | Support reliable transactional email delivery with modern TLS/auth (`§14`) | `MailKit 5.0.0` + `MimeKit 5.0.0` (SMTP / SendGrid / Office 365 OAuth/API) | Use `MailKit` behind `IEmailSender` (never legacy `SmtpClient`) with pooled connections, MIME sanitization, and attachment streaming for fee receipts/admit cards. | `[Upgrade]` |
| `SD-41` | Integrate smoothly with external Tally, Payroll, Biometric, and University portals (`§14`) | `ClosedXML 0.105.1` (MIT) + `System.Xml.Linq` + `BiometricPunchImport` SP | Produce deterministic Tally XML/Excel vouchers, monthly payroll attendance/leave CSV/XLSX, biometric punch de-duplication, and university-prescribed registration/result files. | `[Baseline]` |

---

## 9. File Upload Security, Malware Scanning & Document Serving

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-42` | Block spoofed executable/polyglot uploads disguised as PDF/JPG (`§12`, `FR-ADM-02`) | File extension whitelist + MIME check + magic-byte signature validator + size cap (`<= 2 MB` / `<= 5 MB`) | Inspect actual leading file header bytes (`%PDF-`, `FF D8 FF`, `89 50 4E 47`) before accepting upload; reject mismatches with HTTP `422`. | `[Baseline + Upgrade]` |
| `SD-43` | Quarantine infected uploads before persistence (`§12`) | `IMalwareScanner`: `nClam 9.0.0` (`ClamAV`) or Microsoft Defender CLI (`MpCmdRun.exe`) / Defender for Storage | Stream uploaded bytes through AV scanner prior to saving to permanent storage; reject infected payloads with `422 FILE_MALWARE_DETECTED` and log security event. | `[Baseline + Upgrade]` |
| `SD-44` | Prevent direct URL traversal or arbitrary execution of uploaded files (`§12`) | Outside-web-root disk (`CMS_Storage__RootPath = D:\cms-files`) or private `Azure.Storage.Blobs 12.30.2` container | Rename every upload to a random `GUID` + canonical extension; never store inside IIS `wwwroot`; serve exclusively via authorized API stream endpoint with `Content-Disposition: attachment` & `nosniff`. | `[Baseline + Upgrade]` |
| `SD-45` | Prevent spreadsheet formula injection (`=`, `+`, `-`, `@`) on Excel/CSV imports & exports | Input/output sanitizer in `ClosedXML 0.105.1` adapters | Prefix/neutralize leading formula trigger characters on exported user-entered text and reject/escape malicious cells during bulk master, marks, or migration imports. | `[Upgrade]` |

---

## 10. Application Security, Cryptography & Privacy (OWASP & DPDP Act 2023)

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-46` | Mitigate XSS, CSRF, clickjacking, and transport downgrade attacks (`NFR-04`, `§12`) | Razor encoding + `HtmlSanitizer 11.0.74` + `[ValidateAntiForgeryToken]` + Security Headers + TLS `1.2+/1.3` | Zero `@Html.Raw` on untrusted HTML; sanitize rich notice bodies via `HtmlSanitizer`; enforce HSTS, strict `CSP`, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`; disable `CMS.Api` CORS in `PROD`. | `[Baseline + Upgrade]` |
| `SD-47` | Protect PII columns and database backups at rest (`NFR-04`, `NFR-05`) | SQL Server Transparent Data Encryption (`TDE`) + `Always Encrypted` (selected national ID / bank columns) | Enable TDE on all databases/backups and Always Encrypted where key isolation is required; enforce `Encrypt=True` on SQL connection strings (`Microsoft.Data.SqlClient 8.0.0`). | `[Baseline]` |
| `SD-48` | Eliminate hardcoded secrets across repositories and servers (`§12`) | `Azure.Security.KeyVault.Secrets 4.12.0` + `Azure.Identity 1.21.0` / IIS DPAPI + `dotnet user-secrets` (`DEV`) | Bind all secrets via `CMS_*` environment variables or Key Vault / DPAPI encrypted config; `.env.example` holds key names only; CI secret scanning prevents accidental commits. | `[Baseline + Upgrade]` |
| `SD-49` | Comply with India DPDP Act 2023 consent, minimization, and log privacy (`NFR-05`) | Consent capture fields (`Admissions` / `Students`) + Serilog/NLog PII masking destructurers | Capture explicit timestamped consent at admission/portal onboarding; mask emails, phones, Aadhaar/IDs, and bank accounts in all application logs; never log passwords, JWTs, or OTPs. | `[Baseline + Upgrade]` |
| `SD-50` | Maintain tamper-evident 7-year compliance audit trails without slowing OLTP (`BR-10`, `NFR-10`) | `CMS.AuditLog` (yearly range-partitioned + `PAGE` compression) + `CMS.usp_AUD_AuditLog_Insert` | Capture `(Entity, EntityId, Action, OldValue JSON, NewValue JSON, UserId, IP, CorrelationId, Timestamp)` from SPs; partition by year for fast 7-year retention/purge management. | `[Baseline + Upgrade]` |
| `SD-51` | Continuous security verification before go-live (`§12`, `§18`) | `OWASP ZAP 2.17` (CI DAST) + dependency vulnerability audit + independent VAPT (`W22–W24`) | Run automated ZAP baseline/authenticated scans in CI/SIT and resolve 100% of Critical/High findings from independent VAPT prior to `M5`/`M6`. | `[Baseline]` |

---

## 11. Core Academic & Administrative Rule Engines

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-52` | Support varying university grading rules, moderation, and backlog/SGPA/CGPA calculations (`R-04`, `FR-EXM-06`) | Configurable `GradeSchemes` + `ExamTypes` weightages + `usp_EXM_Result_Process` + golden-file verification | Parameterize grade bands, credit weighting, rounding, and pass/grace rules in `GradeSchemes` (signed off with COE by `W4`); lock marks prior to processing; track arrears across semesters. | `[Baseline + Upgrade]` |
| `SD-53` | Prevent scheduling double-bookings across faculty, rooms/labs, and student sections (`FR-TT-02`) | `TimetableEntries` unique/filtered indexes + `usp_TT_Entry_Upsert` clash validator | Enforce 3-way conflict checks (`(AcademicYear, Term, Day, Period, FacultyId)`, `RoomId`, `SectionId`) transactionally in SQL, returning structured `409 Conflict` clash details. | `[Baseline]` |
| `SD-54` | Enforce attendance and fee-clearance gates on hall-ticket generation & semester promotion (`FR-EXM-03`, `FR-STU-03`) | `usp_EXM_HallTicket_Generate` + `usp_STU_BulkPromote` + `AttendanceCondonations` | Evaluate subject attendance `%` (including approved condonations) and overdue fee balance atomically; issue eligible hall tickets and output an auditable Exception Report for withheld students. | `[Baseline + Upgrade]` |
| `SD-55` | Generate transparent, auditable admission merit lists with category quotas (`FR-ADM-05/06`) | `Quotas` + `MeritLists` + `usp_ADM_MeritList_Generate` + `usp_ADM_ConfirmAdmission` | Deterministic SQL ranking by configured criteria (marks `%`, entrance score, tie-breakers, category seat matrix); admission confirmation atomically creates `Students`, `Users`, and `EnrolmentNo`. | `[Baseline]` |
| `SD-56` | Manage cross-module fee linkages (Library fines, Hostel/Mess charges, Transport routes) (`BR-09`) | Shared `StudentFeeDemands` ledger + `usp_FEE_Demand_Generate` / module-specific charge SPs | Library overdue/lost fines, hostel/mess allocations, and transport stop assignments post standardized `FeeHeads` demand lines into the unified student fee ledger. | `[Baseline]` |

---

## 12. Observability, Structured Logging & Production Diagnostics

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-57` | Correlate a single user failure across browser, Web, API, worker, and SQL Server (`NFR-11`) | W3C `Activity.Current` / `X-Correlation-Id` middleware + `Serilog 4.4.1` (`AspNetCore 11.0.0`, `MSSqlServer 8.1.0`) | Generate/propagate `X-Correlation-Id` and `traceId` on every request across `CMS.Web` and `CMS.Api`, include `traceId` in every error envelope/UI toast, and sink structured JSON logs to rolling files + `CMS.AppLogs`. | `[Baseline + Upgrade]` |
| `SD-58` | Capture unhandled Web & API pipeline exceptions securely | `UseExceptionHandler` / `IExceptionHandler` + `Serilog 4.4.1` + `ErrorController` | Route unhandled exceptions to friendly `Error` views (`CMS.Web`) or RFC 7807 `ProblemDetails` (`CMS.Api`) with `traceId` only (zero stack traces). | `[Tech Stack Upgrade v1.2]` |
| `SD-59` | Detect API, database, Redis, or worker degradation before users report outages (`NFR-11`) | ASP.NET Core HealthChecks (`/health/live`, `/health/ready`) + IIS / Azure Monitor alerts | `/health/live` checks process liveness (`200`); `/health/ready` runs `usp_SYS_Ping` (+ Redis/storage/worker heartbeat checks); alert ops on sustained `5xx` spikes or queue lag. | `[Baseline + Upgrade]` |
| `SD-60` | Provide deterministic root-cause triage for production incidents (`P1–P4`) | Structured triage playbooks (`DEBUGGING.md`) + `CMS.AppLogs` / `CMS.PaymentWebhookEvents` / `CMS.Notifications` queries | Standardize incident runbooks mapping error symptoms (`401` refresh loop, `500.30` IIS startup, duplicate webhook, PDF failure) to exact log queries and remediation steps. | `[Upgrade]` |

---

## 13. High Availability, Backup/DR & Multi-Environment Promotion

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-61` | Achieve `99.5%` availability (`7 AM–10 PM`) and zero-unplanned-downtime upgrades (`NFR-03`) | `Windows Server 2025 LTSC` / `IIS 10.0` (or Azure App Service) + SQL Server Always On AG (`MultiSubnetFailover=True`) | Redundant app nodes behind LB/ARR + Always On synchronous/asynchronous replicas; announce planned maintenance `>= 48 h` ahead outside academic hours. | `[Baseline + Upgrade]` |
| `SD-62` | Meet `RPO <= 1 h` and `RTO <= 4 h` disaster recovery SLA (`NFR-08`) | SQL Server Agent / Azure SQL automated backups (daily full + hourly transaction log) + off-site encrypted backup copy | Enforce verified backup retention, automated checksum verification, and **quarterly timed restore drills** into an isolated test instance (`OPERATIONS_RUNBOOK.md`). | `[Baseline]` |
| `SD-63` | Isolate environments while keeping UAT production-realistic without exposing real student PII (`§19`) | 4-tier pipeline (`DEV`, `QA/SIT`, `UAT/Staging`, `PROD`) + deterministic PII masking script | `DEV`/`QA` use synthetic seed data; `UAT/Staging` receives production-like volume from Mock Migration #2 followed immediately by automated PII anonymization before business UAT. | `[Baseline + Upgrade]` |
| `SD-64` | Automate build, test, and database deployment across dual .NET toolchains (`§9.2`, `§19`) | Azure DevOps / GitHub Actions CI/CD + `dotnet` CLI (`.NET 10 LTS`) + `msbuild` (`.NET Fx 4.8.1` + SSDT) + `SqlPackage` | Split CI steps cleanly (`dotnet build/test` for `.NET 10` projects; `msbuild` for `CMS.Web` & `.sqlproj`); promote immutable build + `.dacpac` artifacts across gates. | `[Baseline + Upgrade]` |

---

## 14. Legacy Data Migration, Archival & Quality Assurance Gates

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Tag |
|---|---|---|---|---|
| `SD-65` | Cleanse and load 5 academic years of messy departmental spreadsheets with zero corruption (`R-02`, `§18`) | `_MigrationStaging` SQL schema + `ClosedXML 0.105.1` profiling templates + 2 Mock Migrations (`W18–W25`) | Profile legacy data in `W18`, quarantine invalid rows with actionable error reports, execute Mock #1 (`W20`) & Mock #2 (`W23–W24`), and gate cut-over on `100%` count & `INR 0.00` ledger reconciliation. | `[Baseline + Upgrade]` |
| `SD-66` | Satisfy Out-of-Scope rule for records `> 5` academic years old without losing institutional audit access (`§4.2`) | Read-only archival bundle (`CSV` + `PDF` + optional `Parquet`) + `SHA-256` manifest | Export `> 5-year` legacy records into immutable WORM/read-only institutional archive storage with cryptographic manifest instead of polluting live OLTP tables. | `[Baseline + Upgrade]` |
| `SD-67` | Maintain `>= 70%` business-logic coverage, dual-framework testing, and fast SQL integration isolation (`NFR-09`) | `xunit.v3 4.0.3` / `MSTest.TestFramework 4.5.3` + `Moq 4.21.0` + `AwesomeAssertions 9.6.0` + `Respawn 7.0.0` + `coverlet` | Partition tests into `CMS.Tests.Unit` (`.NET 10`), `CMS.Tests.Web` (`.NET Fx 4.8.1`), `CMS.Tests.Integration` (disposable SQL + `Respawn`), and `CMS.Tests.E2E`; enforce `>= 70%` coverage gate in CI. | `[Baseline + Upgrade]` |
| `SD-68` | Verify UI E2E flows, API contracts, WCAG 2.1 AA accessibility, and `1,500`-VU load before UAT (`§18`) | `Microsoft.Playwright 1.65.1` (`axe-core`) + `postman-cli 1.94.0` (`newman 6.2.3`) + `Apache JMeter 5.6.3` | Automate critical-path Playwright E2E + accessibility checks and Postman contract suites per merge; run JMeter 1,500-VU peak-load tests in `UAT/Staging` during `W22–W24` (`P8`). | `[Baseline + Upgrade]` |
