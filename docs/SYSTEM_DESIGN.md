# CMS — Production System Design & Open Issues Register

> **Document Location:** `docs/SYSTEM_DESIGN.md`  
> **Architecture Baseline:** Multi-Tenant SaaS `.NET 10 LTS` (`CMS-PRD-BRD-001` v1.0 + Multi-Tenant Upgrade `MT-1`–`MT-3` Verified `2026-12-04`)  
> **Companion Specs:** `ARCHITECTURE.md`, `DATABASE.md`, `API_REFERENCE_USERS_AND_TENANT.md`, `API_REFERENCE_PLATFORM_SUPERADMIN.md`, `AUTH_SECURITY.md`, `INTEGRATIONS.md`, `OPERATIONS_RUNBOOK.md`, `LOCAL_SETUP_AND_CHANGES.md`  
> **Labeling Legend:** `[Implemented]` = verified in current `.NET 10` codebase · `[Partial]` = scaffolding exists, hardening needed · `[Open Issue]` = required before Production (`MT-6`)

---

## Master System Design Index

| # | System Design Domain | Scenarios | Status |
|---|---|---|---|
| **1** | [Architecture, Multi-App Topology & API Boundary](#1-architecture-multi-app-topology--api-boundary) | `SD-01` – `SD-04` | `[Implemented]` |
| **2** | [Authentication, Token Lifecycle & Session Concurrency](#2-authentication-token-lifecycle--session-concurrency) | `SD-05` – `SD-10` | `[Implemented / Partial]` |
| **3** | [Authorization, 11+1 Role RBAC & Record-Level IDOR Protection](#3-authorization-111-role-rbac--record-level-idor-protection) | `SD-11` – `SD-14` | `[Implemented]` |
| **4** | [Database Architecture, Stored Procedures & Transaction Integrity](#4-database-architecture-stored-procedures--transaction-integrity) | `SD-15` – `SD-21` | `[Implemented]` |
| **5** | [Financial Consistency, Idempotency & Webhook Reconciliation](#5-financial-consistency-idempotency--webhook-reconciliation) | `SD-22` – `SD-26` | `[Implemented / Partial]` |
| **6** | [Scalability, Caching & Peak-Load Handling (1,500 Concurrent Users)](#6-scalability-caching--peak-load-handling-1500-concurrent-users) | `SD-27` – `SD-32` | `[Partial]` |
| **7** | [Asynchronous Processing, Transactional Outbox & Scheduled Workers](#7-asynchronous-processing-transactional-outbox--scheduled-workers) | `SD-33` – `SD-36` | `[Partial]` |
| **8** | [External Integrations, Vendor Isolation & Fault Resilience](#8-external-integrations-vendor-isolation--fault-resilience) | `SD-37` – `SD-41` | `[Partial]` |
| **9** | [File Upload Security, Malware Scanning & Tenant Storage Quotas](#9-file-upload-security-malware-scanning--tenant-storage-quotas) | `SD-42` – `SD-45` | `[Open Issue]` |
| **10** | [Application Security, Cryptography & Privacy (OWASP & DPDP Act 2023)](#10-application-security-cryptography--privacy-owasp--dpdp-act-2023) | `SD-46` – `SD-51` | `[Partial]` |
| **11** | [Core Academic & Administrative Rule Engines](#11-core-academic--administrative-rule-engines) | `SD-52` – `SD-56` | `[Implemented]` |
| **12** | [Observability, Structured Logging & Production Diagnostics](#12-observability-structured-logging--production-diagnostics) | `SD-57` – `SD-60` | `[Partial]` |
| **13** | [High Availability, Backup/DR & Multi-Environment Promotion](#13-high-availability-backupdr--multi-environment-promotion) | `SD-61` – `SD-64` | `[Planned — MT-6]` |
| **14** | [Legacy Data Migration, Archival & Quality Assurance Gates](#14-legacy-data-migration-archival--quality-assurance-gates) | `SD-65` – `SD-68` | `[Planned — MT-6]` |
| **15** | [Multi-Tenant SaaS Isolation, Lifecycle & Quota Enforcement](#15-multi-tenant-saas-isolation-lifecycle--quota-enforcement) | `SD-69` – `SD-74` | `[Implemented / Open Issues]` |
| **16** | [Open System Design Issues & Action Register (Must Handle Before Prod)](#16-open-system-design-issues--action-register-must-handle-before-prod) | `ISSUE-01` – `ISSUE-14` | **Action Checklist** |

---

## 1. Architecture, Multi-App Topology & API Boundary

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-01` | Decouple UI frontends from business logic and SQL Server across both College & SuperAdmin experiences | **1 Shared `CMS.Api` (`.NET 10 LTS`)** + **`CMS.Web`** (root SaaS + `{slug}` College UI) + **External `CMS.SuperAdmin` UI** + `CMS.Models` | Strict API-first N-tier isolation: neither frontend references `CMS.DataAccess`/`CMS.Business` or holds SQL connection strings; all DB interaction goes exclusively through `/api/v1/*` and `/api/v1/platform/*`. | `[Implemented]` |
| `SD-02` | Enforce clean dependency direction and prevent data-access leakage across layers | `.NET 10` `CMS.slnx` (`CMS.Models`, `CMS.DataAccess`, `CMS.Business`, `CMS.Api`, `CMS.Tests.Unit`, + upcoming `CMS.Web`) | Directed acyclic dependency graph (`Api → Business → DataAccess → Models`; `Web → Models`), with `Directory.Build.props` (`EnableSourceControlManagerQueries=false` for SHA-256 Git repos). | `[Implemented]` |
| `SD-03` | Standardize API contracts, validation failures, and unexpected runtime errors across 16 controllers | ASP.NET Core 10 `ExceptionMiddleware` + `CorrelationIdMiddleware` + `OpenApi` / `Scalar.AspNetCore` (Dev only) | Unified `ApiResponse<T>` envelope `{ success, message, data, errors[], traceId }` across `2xx`/`4xx`/`5xx`; OpenAPI/Scalar disabled automatically outside `Development`. | `[Implemented]` |
| `SD-04` | Support non-breaking evolution of REST contracts while two separate UIs consume them | URL segment versioning (`/api/v1/public/*`, `/api/v1/*`, `/api/v1/platform/*`) | Frozen V1 DTO contracts in `CMS.Models` (`MT-3.2` verified); additive JSON evolution only within `v1`. | `[Implemented]` |

---

## 2. Authentication, Token Lifecycle & Session Concurrency

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-05` | Secure credential storage resisting brute-force and GPU cracking | Native `.NET 10` `Rfc2898DeriveBytes.Pbkdf2` + `CryptographicOperations.FixedTimeEquals` | `PBKDF2-HMAC-SHA256` with `>= 600,000` iterations and per-user CSPRNG salt (`PBKDF2-SHA256$600000$<salt>$<hash>`), used identically for `CMS.Users` and `CMS.PlatformUsers`. | `[Implemented]` |
| `SD-06` | Prevent browser XSS token theft while supporting MVC/SPA frontends (`FR-AUTH-02`) | `Microsoft.AspNetCore.Authentication.JwtBearer` (`MapInboundClaims = false`) + `HttpOnly` server cookies / BFF | Short-lived JWT (`20 min`) + `7-day` hashed `RefreshTokens`; **`MapInboundClaims = false`** preserves raw `"tid"`, `"tslug"`, `"scope"` claims. UI must store tokens in `HttpOnly` Secure cookies (not `localStorage` if MVC/BFF). | `[Implemented / UI Pending]` |
| `SD-07` | Prevent cross-site payment gateway POST/redirect callbacks from dropping the user's web session | Cookie `SameSite=Lax` in `CMS.Web` | Set `SameSite=Lax` (not `Strict`) on `CMS.Web` auth cookies so gateway redirects preserve session state while CSRF protection validates state-changing posts. | `[Planned — MT-4]` |
| `SD-08` | Prevent parallel dashboard AJAX calls from triggering duplicate refresh-token rotation | Single-flight client lock (`SemaphoreSlim` in server `ApiClient` or JS Promise queue) | Multiple simultaneous `401` calls share one in-flight `/api/v1/auth/refresh-token` request so rotated tokens don't trigger false replay revocation. | `[Open Issue — ISSUE-09]` |
| `SD-09` | Detect refresh-token theft and support instant logout / deactivation across devices (`FR-AUTH-08`) | `CMS.RefreshTokens` (`TokenFamilyId`) + `Users.SecurityStamp` + `OnTokenValidated` | Replay of any revoked refresh token revokes the entire `TokenFamilyId`; `OnTokenValidated` verifies live `SecurityStamp` on every authenticated call. | `[Implemented]` |
| `SD-10` | Protect privileged roles and block credential-stuffing / reset-token enumeration (`FR-AUTH-04/05/07`) | `CMS.UserOtps` + `CMS.PasswordResetTokens` + `5`-attempt `423 Locked` + **`RateLimiter` (Missing!)** | Mandatory 2FA OTP (`5-min`) works for `SA`/`ACC`/`EXC`; `5`-failure lockout works in DB; **HTTP IP/route `RateLimiter` middleware is not yet wired in `Program.cs`**. | `[Partial — ISSUE-03]` |

---

## 3. Authorization, 11+1 Role RBAC & Record-Level IDOR Protection

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-11` | Enforce role & platform-vs-tenant separation (`11` College roles + `PSA`) cleanly | `[Authorize(Policy = "PlatformAdmin")]`, `[Authorize(Policy = "TenantUser")]`, `[Authorize(Roles = "...")]`, `Roles`/`Permissions` | Compact JWT claims (`sub`, `role`, `sec_stamp`, `tid`, `tslug`, `scope`). Note: Platform SuperAdmin (`PSA`, `scope="platform"`, `tid="0"`) gets `403` on tenant routes; tenant users get `403` on `/api/v1/platform/*`. | `[Implemented]` |
| `SD-12` | Prevent horizontal & vertical IDOR across student, parent, faculty, and HOD endpoints | JWT claim extraction (`HttpContextUserExtensions`) + SQL SP parameters (`@RequestingUserId`, `@RequestingRole`) | SPs enforce linked `StudentId`, `GuardianId` (verified wards), `DepartmentId`, or `AllocatedSections` — cross-tenant or unauthorized IDs return `403`/`404`. | `[Implemented]` |
| `SD-13` | Defense-in-depth multi-tenant row isolation across domain tables | SQL Server `SESSION_CONTEXT(N'TenantId')` + `SESSION_CONTEXT(N'IsPlatformContext')` + **`CMS.TenantIsolationPolicy` RLS** | `SqlHelper` executes `sys.sp_set_session_context` on every connection open alongside `@TenantId` predicates in every SP. | `[Implemented — See ISSUE-04]` |
| `SD-14` | Pre-enrolment applicant self-service before a student login account exists (`FR-ADM-02/03/07`) | `Applications.ApplicationToken` + `(ApplicationNo, DOB)` lookup | Scoped token + DOB verification lets anonymous applicants submit, pay application fee, and track timeline under resolved college tenant. | `[Implemented]` |

---

## 4. Database Architecture, Stored Procedures & Transaction Integrity

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-15` | Eliminate SQL injection and enforce strict ADO.NET + SP architecture | `Microsoft.Data.SqlClient` + **`114` Stored Procedures (`DB/CMS_Procedures_*.sql`)** | Zero EF Core, zero Dapper, zero inline SQL; `CommandType.StoredProcedure` only with typed `SqlParameter`s and mapped SQL `THROW 50001..50009` domain codes. | `[Implemented]` |
| `SD-16` | High-throughput bulk writes for attendance & exam marks (`FR-ATT-01`, `FR-EXM-04`) | SQL Table-Valued Parameters / structured bulk JSON/TVPs inside `BEGIN TRAN` | Send entire section roster in one round trip atomically with `SET NOCOUNT ON`, `XACT_ABORT ON`, `TRY...CATCH`. | `[Implemented]` |
| `SD-17` | Prevent reporting/dashboard queries from blocking live attendance & fee transactions | SQL Server `RCSI` + targeted `UPDLOCK, HOLDLOCK` on writes | Non-blocking reads (`admin-dashboard`, reports) alongside serialized locks for bed/seat allocation, payment allocation, and onboarding approval (`409` on duplicate). | `[Implemented]` |
| `SD-18` | Prevent lost updates on concurrent edits (`rowVersion` concurrency) | SQL `ROWVERSION` columns + `THROW 50009 -> 409 Conflict` | Update SPs check `@RowVer IS NULL OR rowVersion = @RowVer`; UI must round-trip `rowVersion` Base64 tokens and handle `409 Conflict` reload prompts. | `[Implemented]` |
| `SD-19` | Generate conflict-free per-college human-readable IDs (`ApplicationNo`, `EnrolmentNo`, `HallTicketNo`, `ReceiptNo`) | **`CMS.TenantSequences` (`UPDLOCK, HOLDLOCK` per `(TenantId, SequenceName)`)** | Replaced global `SEQUENCE` objects so each provisioned college generates independent `APP-YYYY-*`, `26ENR*`, `HT-*`, `RCP-*` series with zero cross-tenant collisions. | `[Implemented]` |
| `SD-20` | Preserve compliance history & scoped uniqueness per college (`NFR-10`) | `isDeleted BIT` + audit columns + filtered `(TenantId, ...)` unique indexes (`WHERE isDeleted = 0`) | Scoped uniqueness lets multiple tenants independently use `"2026-27"`, `"CSE"`, `"CS101"`, and `"admin"` usernames. | `[Implemented]` |
| `SD-21` | Reproducible schema & SP deployments across environments | Idempotent `DB/CMS_tables.sql`, `14` `DB/CMS_Procedures_*.sql`, `DB/CMS_sample_data.sql` (`QUOTED_IDENTIFIER ON`) | Require `sqlcmd -I` (`QUOTED_IDENTIFIER ON`) due to filtered unique indexes and RLS predicates; **placeholder seed password hashes must be rotated** post-deploy. | `[Implemented — See ISSUE-14]` |

---

## 5. Financial Consistency, Idempotency & Webhook Reconciliation

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-22` | Prevent double-charging or duplicate receipts on network retries | `Idempotency-Key` header + `CMS.IdempotencyKeys` | Supported on `POST /api/v1/fees/payments/collect` and `online/initiate`; frontends must generate & reuse per-intent UUIDs on retries. | `[Implemented]` |
| `SD-23` | Handle duplicate or spoofed payment gateway webhooks | Raw-body signature validation + `CMS.PaymentWebhookEvents` | `/api/v1/fees/payments/webhook/{provider?}` reads raw UTF-8 body + signature headers (`X-Webhook-Signature`/`X-Razorpay-Signature`); currently uses dev/sandbox provider stub. | `[Partial — ISSUE-07]` |
| `SD-24` | Recover payments where user closed browser before redirect and webhook stalled | Missing `PaymentReconciliationWorker` (`BackgroundService`) | **No scheduled worker currently polls `Payments WHERE Status = 'Pending'`** to reconcile abandoned/stalled online checkouts. | `[Open Issue — ISSUE-08]` |
| `SD-25` | Prevent concurrent online + counter over-allocation on fee demands | `usp_FEE_Payment_Insert` + `UPDLOCK, HOLDLOCK` on `StudentFeeDemands` | Atomic balance checks prevent negative balances or double settlement. | `[Implemented]` |
| `SD-26` | Prevent silent double-export of accounting batches to Tally (`FR-FEE-08`) | `CMS.AccountingExports` (`IsReExport`, `ReExportReason`, `PayloadHash`) | Tracks exported date ranges and requires explicit re-export confirmation + reason. | `[Implemented]` |

---

## 6. Scalability, Caching & Peak-Load Handling (1,500 Concurrent Users)

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-27` | Support `10,000+` students per college & multi-college concurrency (`NFR-02`) | Stateless `CMS.Api` (`.NET 10`) + `Microsoft.Data.SqlClient` pooling | Async ADO.NET connections opened late and disposed immediately; **however per-request auth/tenant DB lookups (`SD-28`) add 2 SQL hits per API call**. | `[Partial — ISSUE-06]` |
| `SD-28` | Avoid per-request DB bottleneck on `ValidateSecurityStampAsync` + `ResolveTenantAsync` and support multi-node API scale-out | **`IMemoryCache` (single-node) / Redis (multi-node) NOT YET WIRED** | Currently both `OnTokenValidated` and `TenantResolutionMiddleware` query SQL Server on **every authenticated HTTP request**. Needs short-TTL (`15–30s`) cache invalidated on status/security-stamp updates. | `[Open Issue — ISSUE-06]` |
| `SD-29` | Keep list endpoints fast at high volume (`NFR-01`: API `< 500 ms`) | SQL Server `OFFSET/FETCH` paging (`PageSize <= 100`) | All list/search endpoints execute paging and sorting inside SPs. | `[Implemented]` |
| `SD-30` | Survive result-publication and fee-deadline traffic spikes | Read-only result/notice caching + `RCSI` | Output/response caching for immutable published results/notices not yet enabled on `CMS.Api`. | `[Open Issue — ISSUE-06]` |
| `SD-31` | Prevent IIS worker interference across 3 web units | Separate IIS App Pools / Hosts (`CMS.Api`, `CMS.Web`, `CMS.SuperAdmin`) | Isolated runtime pools, health probes (`/health/live`, `/health/ready`), `AlwaysRunning` for API/workers. | `[Planned — MT-6]` |
| `SD-32` | Minimize UI bundle weight on campus Wi-Fi (`NFR-01`: `< 2 s`) | Brotli/Gzip compression + minified Tailwind CSS + lazy-loaded charts | Apply in `CMS.Web` & `CMS.SuperAdmin` (`MT-4`/`MT-5`). | `[Planned — MT-4/5]` |

---

## 7. Asynchronous Processing, Transactional Outbox & Scheduled Workers

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-33` | Guarantee `< 75%` attendance & onboarding welcome alerts dispatch reliably | `CMS.Notifications` outbox + `NotificationOutboxWorker` (`15s` poll, batch `50`) | Atomic `Queued` inserts inside business SPs; `NotificationOutboxWorker` runs in `SetPlatformMode()` across all tenants. | `[Implemented — See ISSUE-07/08]` |
| `SD-34` | Prevent SMTP/SMS vendor latency from blocking HTTP requests | Async outbox retries (`Attempts`, `NextRetryOn`) | Delivery status recorded via `RecordNotificationDeliveryAsync`. **Needs live `MailKit`/SMS providers (`Fake` stub active)** and per-tenant sender config (`TenantIntegrations`). | `[Partial — ISSUE-07]` |
| `SD-35` | Offload heavy bulk PDFs/ZIPs (hundreds of hall tickets, NAAC bundles) | `202 Accepted` async job + `QuestPDF` / `ClosedXML` | Large batch jobs should not block HTTP request threads synchronously past reverse-proxy timeouts. | `[Planned — MT-4/6]` |
| `SD-36` | Prevent duplicate scheduled worker execution when scaling `CMS.Api` to `2+` instances | Missing distributed lock (`sp_getapplock` / Hangfire) + missing scheduled workers | Currently **`NotificationOutboxWorker` uses `"OutboxWorker-1"` constant** and **scheduled workers (`FeeReminderAndLateFeeWorker`, `PaymentReconciliationWorker`, `SubscriptionExpiryWorker`) do not exist yet**. | `[Open Issue — ISSUE-08]` |

---

## 8. External Integrations, Vendor Isolation & Fault Resilience

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-37` | Prevent vendor lock-in across payment, SMS, email, storage, and AV providers | `IPaymentGateway`, `INotificationSender` (`CMS.Business/Abstractions`) | Interfaces exist; production adapters + `IFileStorage` + `IMalwareScanner` still need wiring (`T7.1`). | `[Partial — ISSUE-05/07]` |
| `SD-38` | Handle transient gateway/API failures without unhandled `500` cascades | `Microsoft.Extensions.Http.Resilience` / `Polly` | Needed both in `CMS.Api` outbound HTTP clients (payment/SMS) and in `CMS.Web` / `CMS.SuperAdmin` API clients. | `[Open Issue — ISSUE-07]` |
| `SD-39` | Comply with Indian TRAI DLT rules for OTP/SMS alerts | `MessageTemplates.DltTemplateId` + SMS adapter | Schema & template CRUD exist; live DLT provider binding + `DltTemplateId` pass-through in `NotificationOutboxWorker` needed before PROD. | `[Partial — ISSUE-07]` |
| `SD-40` | Support reliable transactional email & multi-tenant branding per college | `MailKit` + `CMS.TenantIntegrations` (not yet queried) | Currently `NotificationOutboxWorker` uses global stub sender (`null` DLT ID, no `TenantId`-based SMTP sender resolution). | `[Open Issue — ISSUE-07]` |
| `SD-41` | Export clean Tally XML vouchers, Payroll CSV, and regulatory datasets | `/api/v1/fees/export/tally`, `/api/v1/reports/payroll-export/csv` | Implemented and verified; ensure CSV/Excel formula injection escaping on arbitrary user strings (`SD-45`). | `[Implemented — See SD-45]` |

---

## 9. File Upload Security, Malware Scanning & Tenant Storage Quotas

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-42` | Block spoofed/polyglot uploads disguised as PDF/JPG/PNG (`FR-ADM-02`, logos, proofs) | `IFileStorage` upload controller + magic-byte signature validation | **No binary upload endpoints exist yet** (`LogoPath`, `PaymentProofPath`, `SupportingDocPath`, `AttachmentPath` currently accept string paths only). Must validate extension, MIME, size cap, and leading magic bytes (`%PDF-`, JPEG, PNG). | `[Open Issue — ISSUE-05]` |
| `SD-43` | Quarantine infected files before persistence | `IMalwareScanner` (`ClamAV` / Defender CLI) | Must stream uploaded bytes through AV before writing to storage; return `422 FILE_MALWARE_DETECTED`. | `[Open Issue — ISSUE-05]` |
| `SD-44` | Isolate uploaded files per tenant & block path traversal / direct web execution | Private off-root storage (`uploads/t-{tenantId}/<guid>.ext`) or tenant-prefixed Blob container | Serve files strictly through authenticated/authorized download endpoints with `Content-Disposition: attachment` and `X-Content-Type-Options: nosniff`; enforce `ITenantContext.MaxStorageMb`. | `[Open Issue — ISSUE-05]` |
| `SD-45` | Neutralize spreadsheet formula injection (`=`, `+`, `-`, `@`) on CSV/Excel exports | Output cell prefix sanitization (`'` prefix on formula triggers) | Needed in CSV export (`PayrollExportCsv` / future `.xlsx` exports) whenever user-entered names/remarks start with `=`, `+`, `-`, `@`, `\t`, `\r`. | `[Open Issue — ISSUE-12]` |

---

## 10. Application Security, Cryptography & Privacy (OWASP & DPDP Act 2023)

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-46` | Mitigate XSS, CSRF, clickjacking, and browser security header gaps (`NFR-04`) | Security Headers middleware + `HtmlSanitizer` + `[ValidateAntiForgeryToken]` + strict CORS | **`CMS.Api` currently lacks security header middleware** (`nosniff`, `X-Frame-Options`, `HSTS`) and **`Cors:AllowedOrigins` uses static exact origins only** (breaks dynamic `{slug}.yourcms.com` unless wildcard/origin validator added). | `[Open Issue — ISSUE-02/10]` |
| `SD-47` | Protect PII at rest & in transit (`NFR-04`, `NFR-05`) | SQL Server TDE + TLS `1.2+/1.3` + `Encrypt=True` | Enforce TLS/SQL encryption in `PROD` connection strings and IIS/reverse-proxy termination. | `[Planned — MT-6]` |
| `SD-48` | Eliminate hardcoded/development secrets (`Jwt:SigningKey`, DB creds) | `CMS_*` env vars / Key Vault / DPAPI (`dotnet user-secrets` in Dev) | `Program.cs` already loads `AddEnvironmentVariables("CMS_")`; ensure `appsettings.json` holds placeholders only before pushing/deploying. | `[Implemented — Verify MT-6]` |
| `SD-49` | Comply with India DPDP Act 2023 consent & log privacy | `dpdpConsentGiven` on admissions + Serilog destructuring/masking | Admissions captures `ConsentGivenOn`; **Serilog currently logs to console without PII masking destructurers** for emails/phones/national IDs. | `[Partial — ISSUE-11]` |
| `SD-50` | Maintain tamper-evident tenant-scoped compliance audit trails | `CMS.AuditLog` (filtered by `TenantId`) + `GET /api/v1/audit-logs` | Captures `Entity`, `EntityId`, `Action`, `OldValue`, `NewValue`, `CorrelationId`, `IpAddress`, `Timestamp`. Needs `ForwardedHeaders` (`ISSUE-10`) so real client IP is logged behind reverse proxies. | `[Implemented — See ISSUE-10]` |
| `SD-51` | Security & vulnerability verification before go-live | `OWASP ZAP` + package audit + independent VAPT (`W22–W24`) | Run full authenticated DAST across all 3 apps (`CMS.Api`, `CMS.Web`, `CMS.SuperAdmin`). | `[Planned — MT-6]` |

---

## 11. Core Academic & Administrative Rule Engines

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-52` | Configurable grading, marks lock -> HOD approve -> unlock -> process -> publish (`FR-EXM-04..08`) | `GradeSchemes` + `ExamTypes` + `ExamsRepository` + SP engines | Verified with CBCS 10-pt default scheme (`CBCS-10PT`) seeded automatically per newly provisioned college. | `[Implemented]` |
| `SD-53` | Prevent double-bookings across Faculty, Room, and Section | `usp_TT_Entry_Upsert` clash validation | Verified returning conflict errors cleanly per tenant. | `[Implemented]` |
| `SD-54` | Enforce attendance & fee clearance on Hall Tickets & Semester Promotions | `usp_EXM_HallTicket_Generate` + `usp_STU_Promotions_Execute` | Computes eligibility & withheld/hold reasons per student within tenant boundary. | `[Implemented]` |
| `SD-55` | Transparent weighted merit lists & atomic Student/User provisioning on admission confirm | `usp_ADM_MeritList_Generate` + `usp_ADM_ConfirmAdmission` | Generates tenant-scoped `EnrolmentNo` via `CMS.TenantSequences` and student login account atomically. | `[Implemented]` |
| `SD-56` | Cross-module fee posting (Library fines, Hostel/Mess billing, Transport fares) | Shared `CMS.StudentFeeDemands` ledger per `TenantId` | Library return fines, hostel bed/mess charges, and transport passes automatically post demand lines. | `[Implemented]` |

---

## 12. Observability, Structured Logging & Production Diagnostics

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-57` | Correlate browser -> UI -> API -> SQL failures cleanly (`NFR-11`) | `CorrelationIdMiddleware` (`X-Correlation-Id`) + `traceId` + `Serilog` | Every response envelope and audit row preserves `CorrelationId` and `traceId`. | `[Implemented]` |
| `SD-58` | Capture unhandled runtime faults securely without leaking stack traces | `ExceptionMiddleware` (`DomainException` vs `500 INTERNAL_ERROR`) | Returns clean JSON envelope with `traceId`; never exposes stack traces to clients. | `[Implemented]` |
| `SD-59` | Detect API or SQL Server degradation (`NFR-11`) | `HealthController` (`/health/live`, `/health/ready`, `/api/v1/health/*`) | `/ready` runs `usp_SYS_Ping`; expand in `MT-6` to include outbox worker lag & storage health. | `[Implemented]` |
| `SD-60` | Ensure reverse-proxy real client IP & HTTPS scheme propagation | **`UseForwardedHeaders` middleware MISSING in `Program.cs`** | Behind IIS/Nginx/Azure/Vercel, `HttpContext.Connection.RemoteIpAddress` will log `127.0.0.1`/proxy IP instead of the user's real IP until `UseForwardedHeaders` is registered first. | `[Open Issue — ISSUE-10]` |

---

## 13. High Availability, Backup/DR & Multi-Environment Promotion

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-61` | Achieve `99.5%` availability across multi-college tenant workloads | Redundant `CMS.Api`, `CMS.Web`, `CMS.SuperAdmin` + SQL Always On AG | Zero-downtime rolling upgrades behind load balancer; graceful cancellation token draining. | `[Planned — MT-6]` |
| `SD-62` | Meet `RPO <= 1 h`, `RTO <= 4 h` disaster recovery | Automated SQL full + hourly log backups + timed restore drills | Quarterly backup checksum & restore rehearsal into isolated test DB. | `[Planned — MT-6]` |
| `SD-63` | Prevent UAT/Staging from leaking real student PII | Separate `DEV`, `QA/SIT`, `UAT/Staging`, `PROD` + PII masking script | Masked staging dumps prior to UAT. | `[Planned — MT-6]` |
| `SD-64` | Clean CI/CD pipelines across `.NET 10` + frontend bundles | GitHub Actions / Azure DevOps (`dotnet build/test` + `sqlcmd` / `.dacpac` + frontend builds) | Enforce `dotnet test`, security checks, and automated SQL deployment verification per PR. | `[Planned — MT-6]` |

---

## 14. Legacy Data Migration, Archival & Quality Assurance Gates

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-65` | Onboard new colleges' legacy Excel/CSV students, staff, and fee balances safely | Tenant-scoped staging import SPs + `ClosedXML` validation | Must tag every imported row with `@TenantId` and validate uniqueness within tenant before commit. | `[Planned — MT-6]` |
| `SD-66` | Archive records `> 5` years per retention rules | Per-tenant read-only export bundle (`CSV`/`PDF` + `SHA-256` manifest) | Export per `TenantId` without affecting other tenants on the shared database. | `[Planned — MT-6]` |
| `SD-67` | Automated regression coverage (`>= 70%` business logic + multi-tenant integration tests) | `CMS.Tests.Unit` (`xUnit v3`, `Moq` — currently `32/32` passing) + Integration/E2E suites | Add automated `WebApplicationFactory` multi-tenant integration tests (`CMS.Tests.Integration`) to replace manual PowerShell smoke runs. | `[Partial — ISSUE-13]` |
| `SD-68` | E2E UI regression, WCAG 2.1 AA, and 1,500-VU peak load validation | `Playwright` + `axe-core` + `JMeter` | Run full multi-tenant browser & load tests across all 3 apps in `MT-6`. | `[Planned — MT-6]` |

---

## 15. Multi-Tenant SaaS Isolation, Lifecycle & Quota Enforcement

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-69` | Isolate tenant data across `105` tables with zero cross-college leaks | `@TenantId` SP filters + SQL RLS `CMS.TenantIsolationPolicy` (`fn_TenantAccessPredicate`) + `ITenantContext` | Defense-in-depth at middleware, C# context, ADO.NET `SESSION_CONTEXT`, and SQL RLS predicate. | `[Implemented]` |
| `SD-70` | Isolate Platform SuperAdmin (`PSA`) from tenant portals | Distinct `/api/v1/platform/*` controller + `PlatformUsers` table + `scope="platform"` / `tid="0"` | Cross-boundary calls strictly return `403 Forbidden`; `PSA` does not issue refresh tokens. | `[Implemented]` |
| `SD-71` | Atomic new-college onboarding & idempotent approval | `CMS.usp_PLT_Onboarding_ApproveAndProvision` (`UPDLOCK, HOLDLOCK`) | Single SQL transaction provisions Tenant, Subscription, Paid Invoice, `4` `TenantSequences`, Branding Profile, `11` Roles/Permissions, `CBCS-10PT` GradeScheme, initial `AcademicYear`, College Admin (`MustChangePassword=1`), and Welcome Notification; duplicate approval returns `409 Conflict`. | `[Implemented]` |
| `SD-72` | Immediate lockout of suspended or expired colleges even for active sessions | `TenantResolutionMiddleware` live lookup + `EnsureActiveTenant` | Verified in `MT-3`: suspending a tenant immediately blocks **both** new logins and already-issued JWT calls with `403 TENANT_INACTIVE`. *(Needs automated `SubscriptionEndsOn` expiry background check too — see `ISSUE-08`.)* | `[Implemented]` |
| `SD-73` | Enforce plan quotas (`MaxStudents`, `MaxStaff`, `MaxStorageMb`) & module entitlements (`EnabledModules`) | `ITenantContext.MaxStudents`, `MaxStaff`, `MaxStorageMb`, `HasModule()` | **`ITenantContext` already exposes these properties, but NO controller, filter, or service enforces them yet!** | `[Open Issue — ISSUE-01]` |
| `SD-74` | Resolve custom college subdomains (`{slug}.yourcms.com`) dynamically in browser CORS & auth redirects | `TenantResolutionMiddleware.ExtractSubdomainSlug` + **`Program.cs` CORS Policy** | Middleware parses subdomains (`anbcrafts.localhost`, `anbcrafts.yourcms.com`), **but `Program.cs` `WithOrigins(...)` only accepts static configured URLs**, blocking newly provisioned colleges from browser requests until wildcard origin matching is added. | `[Open Issue — ISSUE-02]` |

---

## 16. Open System Design Issues & Action Register (Must Handle Before Prod)

> **Important:** The items below are **real, verified architectural & engineering gaps** found in the current codebase (`MT-1`–`MT-3`). Plan to close **`P0 Critical`** and **`P1 High`** issues during `MT-4` / `MT-5` / `MT-6` before going live.

### P0 — Critical (Security, Billing & Multi-Tenant Enforcement)

| Issue ID | Title & Where Found | Exact Problem Risk | Recommended Solution |
|---|---|---|---|
| **`ISSUE-01`** | **Plan Quotas & Module Gating Not Enforced** (`ITenantContext.HasModule`, `MaxStudents`, `MaxStaff`, `MaxStorageMb` unused across controllers/services) | A college on the `STARTER` plan (`1,000` students, only `ADM/SIS/ATT/FEE/COM`) can still hit `/api/v1/exams/*`, `/api/v1/library/*`, `/api/v1/hostels/*` directly via API and exceed student/staff limits without restriction. | 1. Add `[RequiresModule("EXM")]` `ActionFilter`/`IAuthorizationFilter` checking `ITenantContext.HasModule(...)` -> `403 MODULE_NOT_IN_PLAN`.<br>2. Enforce `activeStudents < MaxStudents` inside `ConfirmAdmission` and `activeEmployees < MaxStaff` inside `CreateEmployee` (prefer atomic SQL count check inside SP -> `403 PLAN_QUOTA_EXCEEDED`). |
| **`ISSUE-02`** | **Static CORS List Breaks Newly Provisioned College Subdomains** (`src/CMS.Api/Program.cs#L90-L102`) | `policy.WithOrigins(corsOrigins)` uses a fixed array from config. When SuperAdmin approves a new college (`newcollege.yourcms.com`), browser SPA calls from that subdomain fail CORS preflight (`403`/blocked) until config is manually edited and API restarted. | Replace `WithOrigins` with `SetIsOriginAllowed(origin => ...)` checking an allowlist **plus** validated `{slug}.yourcms.com` / `{slug}.localhost` wildcard patterns (or terminate `CMS.Web` behind a BFF/reverse proxy so browser calls stay same-origin). |
| **`ISSUE-03`** | **Missing HTTP Rate Limiting on Anonymous & Auth Endpoints** (`src/CMS.Api/Program.cs`) | Only 5-attempt per-user DB lockout exists. Attackers can still flood `/api/v1/auth/login`, `/auth/forgot-password`, `/auth/verify-otp`, `/public/onboarding-requests`, and `/admissions/applications` from distributed IPs or exhaust OTP quotas/mail outboxes. | Register ASP.NET Core `AddRateLimiter` (`FixedWindowLimiter` / `SlidingWindowLimiter` partitioned by IP + route) on `/api/v1/auth/*` (`5–10/min`), `/api/v1/public/onboarding-requests` (`5/min`), `/api/v1/admissions/applications` (`10/min`) returning `429 Too Many Requests` (`Retry-After`). |
| **`ISSUE-04`** | **SQL Connection Pooling & `SESSION_CONTEXT` Hygiene Across Context Switches** (`SqlHelper.cs`, `NotificationOutboxWorker.cs`) | `SqlHelper` sets `SESSION_CONTEXT('TenantId')` and `SESSION_CONTEXT('IsPlatformContext')`. Any worker/code calling `.SetPlatformMode()` on a scoped `ITenantContext` or custom background task must never be reused by a tenant request, and `PlatformContext` queries rely on `sp_reset_connection`. | Keep `ITenantContext` strictly `Scoped`, assert `TenantId > 0 || IsPlatformContext` before opening DB connections (reject accidental `TenantId == 0 && !IsPlatformContext` on non-public/platform DB calls), and add an explicit integration test verifying RLS blocks cross-tenant queries even if a buggy SP omits `@TenantId`. |

### P1 — High (Reliability, Scale, Uploads & Integrations)

| Issue ID | Title & Where Found | Exact Problem Risk | Recommended Solution |
|---|---|---|---|
| **`ISSUE-05`** | **No Secure Binary Upload / Storage / AV Pipeline Yet** (`LogoPath`, `PaymentProofPath`, `SupportingDocPath`, `AttachmentPath` accept strings only) | Frontends (`CMS.Web` / onboarding) need real file uploads for applicant documents, student docs, notice PDFs, college logos, and payment proofs — without leaving files open to polyglot/XSS uploads, cross-tenant file guessing, or unbounded disk usage. | Implement `IFileStorage` (tenant-prefixed `uploads/t-{tenantId}/{uuid}.{ext}` outside web root) + `IMalwareScanner` + magic-byte validation (`%PDF-`, JPG, PNG), enforce `MaxStorageMb`, and serve files only through authorized API download endpoints (`nosniff`, `attachment`). |
| **`ISSUE-06`** | **Un-cached Auth SecurityStamp & Tenant Resolution DB Queries on Every Request** (`Program.cs#L80`, `TenantResolutionMiddleware.cs#L67`) | Every authenticated request triggers **2 extra SQL round-trips** (`ValidateSecurityStampAsync` + `ResolveTenantAsync`). Under 1,500+ concurrent users across multiple colleges, this becomes the #1 DB CPU bottleneck. | Cache `(UserId -> SecurityStamp)` and `(TenantId -> TenantResolutionDto)` in `IMemoryCache` / Redis with a short **`15–30s` sliding/absolute TTL**, plus explicit cache invalidation on `UpdateTenantStatus`, `Logout(allDevices)`, `ChangePassword`, `ResetPassword`, and `UserAdminAction`. |
| **`ISSUE-07`** | **Stubbed Notification/Payment Providers & Missing Tenant-Level SMTP/SMS Config** (`NotificationOutboxWorker.cs`, `CMS.TenantIntegrations`) | Email/SMS alerts and Razorpay/PayU gateways currently use development stubs; `NotificationOutboxWorker` ignores `TenantIntegrations` and passes `null` for `dltTemplateId`. | Wire `MailKit` (`IEmailSender`), DLT SMS (`ISmsSender`), and live/sandbox payment gateway (`IPaymentGateway`) with `Microsoft.Extensions.Http.Resilience` / `Polly` retries + circuit breakers, resolving per-tenant credentials from `CMS.TenantIntegrations` where configured. |
| **`ISSUE-08`** | **Missing Scheduled Workers & Multi-Instance Worker Locking** (`src/CMS.Api/Workers/`) | 1. `PaymentReconciliationWorker` (for abandoned `Pending` online fees), `FeeReminderAndLateFeeWorker`, and `SubscriptionExpiryWorker` do not exist yet.<br>2. `NotificationOutboxWorker` uses static `WorkerId = "OutboxWorker-1"` and runs inside the web host without distributed lease coordination if scaled to `2+` instances. | Use unique per-instance IDs (`$"{Environment.MachineName}-{Guid.NewGuid():N[..8]}"`), rely on `UPDLOCK, READPAST` for outbox dequeueing, and add `sp_getapplock` (or Hangfire SQL storage) for scheduled reconciliation/late-fee/expiry jobs. |

### P2 — Medium (Security Hardening, Frontend UX & Test Automation)

| Issue ID | Title & Where Found | Exact Problem Risk | Recommended Solution |
|---|---|---|---|
| **`ISSUE-09`** | **Single-Flight Refresh Token Concurrency in Upcoming `CMS.Web` Client** (Not yet built — `MT-4`) | College dashboards fire 4–6 parallel API fetches on page load (`dashboard`, `notifications`, `notices`, `wards`). If the 20-min access token expires simultaneously, parallel refreshes cause token-family replay detection (`SecurityStamp` / family revocation), logging the user out unexpectedly! | Implement a single-flight `SemaphoreSlim` / shared Promise lock around `/api/v1/auth/refresh-token` inside the `CMS.Web` HTTP client (`MT-4`). |
| **`ISSUE-10`** | **Missing `UseForwardedHeaders` & API Security Response Headers** (`src/CMS.Api/Program.cs`) | Behind IIS/Nginx/Azure/Cloudflare, `RemoteIpAddress` records the proxy IP instead of the real client IP in `LoginAudit`/`AuditLog`; direct API responses also lack `X-Content-Type-Options: nosniff` and `Referrer-Policy`. | Register `ForwardedHeadersOptions` (`XForwardedFor \| XForwardedProto` with trusted `KnownProxies`/`KnownNetworks`) before `CorrelationIdMiddleware`, plus security headers middleware and `UseHsts()` in non-Dev. |
| **`ISSUE-11`** | **Unmasked PII Risk in Structured Logs** (`Program.cs` Serilog setup) | Error/request logs or future verbose debug logging could inadvertently emit student emails, phone numbers, or sensitive fields into `stdout`/log files violating DPDP Act 2023 minimization (`NFR-05`). | Add Serilog masking destructuring policies (`Email`, `Mobile`, `NationalId`, `Password`, `Otp`, `Token`) before enabling persistent file/SQL log sinks (`CMS.AppLogs`). |
| **`ISSUE-12`** | **CSV / Excel Formula Injection Protection** (`ReportsAuditController.PayrollExportCsv`) | Exported student/employee names or grievance remarks starting with `=`, `+`, `-`, `@` can execute formulas if opened in Excel. | Sanitize CSV/Excel cell strings by prefixing `'` whenever the trimmed value starts with `=`, `+`, `-`, `@`, `\t`, or `\r`. |
| **`ISSUE-13`** | **No Automated `CMS.Tests.Integration` Suite Yet** (`tests/` has `CMS.Tests.Unit` only) | Live HTTP + SQL Server multi-tenant verification (like `MT-3`) currently requires ad-hoc PowerShell scripts instead of repeatable CI tests. | Add `tests/CMS.Tests.Integration` using `WebApplicationFactory<Program>` + disposable SQL DB/`Respawn` running the full `MT-3` isolation, duplicate-approval `409`, and active-JWT suspension `403` assertions automatically on every PR. |
| **`ISSUE-14`** | **Seed Placeholder Hash Safety & `MustChangePassword` Enforcement** (`DB/CMS_sample_data.sql`) | `CMS_sample_data.sql` intentionally seeds `DEV_SEED_HASH_PLACEHOLDER` (`PlatformUsers` + `Users`), requiring manual SQL hashing on new PCs; also ensure `CMS.Web`/`CMS.SuperAdmin` enforce `mustChangePassword` redirect without bypass (`MT-4`). | Document clear dev seed script (`DEV` only, never run in `PROD`) and enforce `mustChangePassword` route guard in `CMS.Web` before accessing any module route. |
