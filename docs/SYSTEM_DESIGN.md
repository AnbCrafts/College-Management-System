# CMS — Production System Design & Open Issues Register

> **Document Location:** `docs/SYSTEM_DESIGN.md`  
> **Architecture Baseline:** Multi-Tenant SaaS `.NET 10 LTS` (`CMS-PRD-BRD-001` v1.0 + `MT-1`–`MT-5` Active Backend, `CMS.Web` & `CMS.SuperAdmin` Portals — Verified `2026-12-04`)  
> **Companion Specs:** `ARCHITECTURE.md`, `DATABASE.md`, `API_REFERENCE_USERS_AND_TENANT.md`, `API_REFERENCE_PLATFORM_SUPERADMIN.md`, `AUTH_SECURITY.md`, `INTEGRATIONS.md`, `OPERATIONS_RUNBOOK.md`, `LOCAL_SETUP_AND_CHANGES.md`  
> **Labeling Legend:** `[Implemented]` = verified in current `.NET 10` codebase · `[Partial]` = scaffolding/UI exists, backend hardening needed · `[Open Issue]` = required before Production (`MT-6`) · `[Resolved]` = closed in codebase

---

## Master System Design Index

| # | System Design Domain | Scenarios | Status |
|---|---|---|---|
| **1** | [Architecture, Multi-App Topology & API Boundary](#1-architecture-multi-app-topology--api-boundary) | `SD-01` – `SD-04` | `[Implemented]` |
| **2** | [Authentication, Token Lifecycle & Session Concurrency](#2-authentication-token-lifecycle--session-concurrency) | `SD-05` – `SD-10` | `[Implemented]` |
| **3** | [Authorization, 11+1 Role RBAC & Record-Level IDOR Protection](#3-authorization-111-role-rbac--record-level-idor-protection) | `SD-11` – `SD-14` | `[Implemented]` |
| **4** | [Database Architecture, Stored Procedures & Transaction Integrity](#4-database-architecture-stored-procedures--transaction-integrity) | `SD-15` – `SD-21` | `[Implemented]` |
| **5** | [Financial Consistency, Idempotency & Webhook Reconciliation](#5-financial-consistency-idempotency--webhook-reconciliation) | `SD-22` – `SD-26` | `[Implemented / Partial]` |
| **6** | [Scalability, Caching & Peak-Load Handling (1,500 Concurrent Users)](#6-scalability-caching--peak-load-handling-1500-concurrent-users) | `SD-27` – `SD-32` | `[Implemented / Partial]` |
| **7** | [Asynchronous Processing, Transactional Outbox & Scheduled Workers](#7-asynchronous-processing-transactional-outbox--scheduled-workers) | `SD-33` – `SD-36` | `[Implemented / Partial]` |
| **8** | [External Integrations, Vendor Isolation & Fault Resilience](#8-external-integrations-vendor-isolation--fault-resilience) | `SD-37` – `SD-41` | `[Partial]` |
| **9** | [File Upload Security, Malware Scanning & Tenant Storage Quotas](#9-file-upload-security-malware-scanning--tenant-storage-quotas) | `SD-42` – `SD-45` | `[Implemented]` |
| **10** | [Application Security, Cryptography & Privacy (OWASP & DPDP Act 2023)](#10-application-security-cryptography--privacy-owasp--dpdp-act-2023) | `SD-46` – `SD-51` | `[Implemented / Planned]` |
| **11** | [Core Academic & Administrative Rule Engines](#11-core-academic--administrative-rule-engines) | `SD-52` – `SD-56` | `[Implemented]` |
| **12** | [Observability, Structured Logging & Production Diagnostics](#12-observability-structured-logging--production-diagnostics) | `SD-57` – `SD-60` | `[Implemented]` |
| **13** | [High Availability, Backup/DR & Multi-Environment Promotion](#13-high-availability-backupdr--multi-environment-promotion) | `SD-61` – `SD-64` | `[Planned — MT-6]` |
| **14** | [Legacy Data Migration, Archival & Quality Assurance Gates](#14-legacy-data-migration-archival--quality-assurance-gates) | `SD-65` – `SD-68` | `[Planned — MT-6]` |
| **15** | [Multi-Tenant SaaS Isolation, Lifecycle & Quota Enforcement](#15-multi-tenant-saas-isolation-lifecycle--quota-enforcement) | `SD-69` – `SD-74` | `[Implemented]` |
| **16** | [Open System Design Issues & Action Register (Must Handle Before Prod)](#16-open-system-design-issues--action-register-must-handle-before-prod) | `ISSUE-01` – `ISSUE-14` | **Action Checklist (`10` Resolved, `4` Open)** |

---

## 1. Architecture, Multi-App Topology & API Boundary

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-01` | Decouple UI frontends from business logic and SQL Server across both College & SuperAdmin experiences | **1 Shared `CMS.Api` (`.NET 10 LTS`)** + **`CMS.Web`** (root SaaS + `{slug}` College UI) + **Standalone `CMS.SuperAdmin` UI** + `CMS.Models` | Strict API-first N-tier isolation: neither `CMS.Web` nor `CMS.SuperAdmin` references `CMS.DataAccess`/`CMS.Business` or holds SQL connection strings; all DB interaction goes exclusively through `/api/v1/*` and `/api/v1/platform/*`. | `[Implemented]` |
| `SD-02` | Enforce clean dependency direction and prevent data-access leakage across layers | `.NET 10` `CMS.slnx` (**`7` projects**: `CMS.Models`, `CMS.DataAccess`, `CMS.Business`, `CMS.Api`, `CMS.Web`, `CMS.SuperAdmin`, `CMS.Tests.Unit`) | Directed acyclic dependency graph (`Api → Business → DataAccess → Models`; `Web → Models`; `SuperAdmin → Models`), with `Directory.Build.props` (`EnableSourceControlManagerQueries=false` for SHA-256 Git repos). | `[Implemented]` |
| `SD-03` | Standardize API contracts, validation failures, and unexpected runtime errors across `17` controllers (`212` routes) | ASP.NET Core 10 `ExceptionMiddleware` + `CorrelationIdMiddleware` + `OpenApi` / `Scalar.AspNetCore` (Dev only) | Unified `ApiResponse<T>` envelope `{ success, message, data, errors[], traceId }` across `2xx`/`4xx`/`5xx`; OpenAPI/Scalar disabled automatically outside `Development`. | `[Implemented]` |
| `SD-04` | Support non-breaking evolution of REST contracts while two separate UIs consume them | URL segment versioning (`/api/v1/public/*`, `/api/v1/*`, `/api/v1/platform/*`) | Frozen V1 DTO contracts in `CMS.Models` (`MT-3.2` verified) with additive-only JSON evolution within `v1`. | `[Implemented]` |

---

## 2. Authentication, Token Lifecycle & Session Concurrency

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-05` | Secure credential storage resisting brute-force and GPU cracking | Native `.NET 10` `Rfc2898DeriveBytes.Pbkdf2` + `CryptographicOperations.FixedTimeEquals` | `PBKDF2-HMAC-SHA256` with `>= 600,000` iterations and per-user CSPRNG salt (`PBKDF2-SHA256$600000$<salt>$<hash>`), used identically for `CMS.Users` and `CMS.PlatformUsers`. | `[Implemented]` |
| `SD-06` | Prevent browser XSS token theft while supporting MVC frontends (`FR-AUTH-02`) | `JwtBearer` (`MapInboundClaims = false`) + `CMS.Web` & `CMS.SuperAdmin` `HttpOnly` cookie sessions (`cms.auth`, `cms.at`, `cms.rt`) | Short-lived JWT (`20 min`) + `7-day` hashed `RefreshTokens`; **`MapInboundClaims = false`** preserves raw `"tid"`, `"tslug"`, `"scope"` claims. Browser JS never accesses bearer tokens directly. | `[Implemented]` |
| `SD-07` | Prevent cross-site payment gateway POST/redirect callbacks from dropping the user's web session | Cookie `SameSite=Lax` in `CMS.Web` (`Program.cs` & `AuthSessionStore.cs`) | Set `SameSite=Lax` on `CMS.Web` auth/token cookies (`cms.auth` 30m sliding, `cms.at`/`cms.rt` HttpOnly) alongside `[ValidateAntiForgeryToken]` on all MVC POST actions. | `[Implemented]` |
| `SD-08` | Prevent parallel dashboard/library API calls from triggering duplicate refresh-token rotation or stale startup refreshes | Single-flight `SemaphoreSlim` lock + `HttpContext.Items` in-request token cache (`CmsApiClient` & `AuthSessionStore`) + local `DomainException` catch in `AuthController.Refresh` | Parallel calls (`Task.WhenAll`) share one in-flight `/api/v1/auth/refresh-token` call and see updated tokens immediately in `HttpContext.Items`; public/unauthenticated routes (`allowAnonymous` / `public/*` / `!IsAuthenticated`) skip token refresh; failed `401` refreshes auto-sign-out to clear stale cookies cleanly. | `[Implemented — ISSUE-09 Resolved]` |
| `SD-09` | Detect refresh-token theft and support instant logout / deactivation across devices (`FR-AUTH-08`) | `CMS.RefreshTokens` (`TokenFamilyId`) + `Users.SecurityStamp` + `OnTokenValidated` | Replay of any revoked refresh token revokes the entire `TokenFamilyId`; `OnTokenValidated` verifies live `SecurityStamp` on every authenticated call. | `[Implemented]` |
| `SD-10` | Protect privileged roles and block credential-stuffing / reset-token enumeration (`FR-AUTH-04/05/07`) | `CMS.UserOtps` + `CMS.PasswordResetTokens` + `5`-attempt `423 Locked` + `AddRateLimiter` (`auth` / `public-submit` policies) | Mandatory 2FA OTP (`5-min`) works for `SA`/`ACC`/`EXC`; `5`-failure lockout works in DB; IP + route `FixedWindowLimiter` enforces `429 Too Many Requests` (`RATE_LIMIT_EXCEEDED`) on auth and anonymous submission routes. *(Dev quick-role login on `AccountController` is strictly gated by `IWebHostEnvironment.IsDevelopment()`.)* | `[Implemented — ISSUE-03 Resolved]` |

---

## 3. Authorization, 11+1 Role RBAC & Record-Level IDOR Protection

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-11` | Enforce role & platform-vs-tenant separation (`11` College roles + `PSA`) cleanly | `[Authorize(Policy = "PlatformAdmin")]`, `[Authorize(Policy = "TenantUser")]`, `[Authorize(Roles = "...")]`, `Roles`/`Permissions` | Compact JWT claims (`sub`, `role`, `sec_stamp`, `tid`, `tslug`, `scope`). Note: Platform SuperAdmin (`PSA`, `scope="platform"`, `tid="0"`) gets `403` on tenant routes; tenant users get `403` on `/api/v1/platform/*`. | `[Implemented]` |
| `SD-12` | Prevent horizontal & vertical IDOR across student, parent, faculty, grievance domain owners, and library self-service | JWT claim extraction (`HttpContextUserExtensions`) + SQL SP parameters (`@RequestingUserId`, `@RequestingRole`) | SPs enforce linked `StudentId`, `GuardianId` (verified wards), `DepartmentId`, `AllocatedSections`, domain-scoped grievances (`Hostel`/`Transport`→`WRD`, `Library`→`LIB`, `Fees`→`ACC`, `Examination`→`EXC`, `Academic`→`HOD`/`FAC`), and Library self-service (`STU`/`FAC` own issues/reservations/dues; `PAR` ward fines). | `[Implemented]` |
| `SD-13` | Defense-in-depth multi-tenant row isolation across domain tables | SQL Server `SESSION_CONTEXT(N'TenantId')` + `SESSION_CONTEXT(N'IsPlatformContext')` + **`CMS.TenantIsolationPolicy` RLS** | `SqlHelper` executes `sys.sp_set_session_context` on every connection open alongside `@TenantId` predicates in every SP. | `[Implemented — See ISSUE-04]` |
| `SD-14` | Pre-enrolment applicant self-service before a student login account exists (`FR-ADM-02/03/07`) | `Applications.ApplicationToken` + `(ApplicationNo, DOB)` lookup | Scoped token + DOB verification lets anonymous applicants submit, pay application fee, and track timeline under resolved college tenant. | `[Implemented]` |

---

## 4. Database Architecture, Stored Procedures & Transaction Integrity

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-15` | Eliminate SQL injection and enforce strict ADO.NET + SP architecture | `Microsoft.Data.SqlClient` + **`116` Stored Procedures (`DB/CMS_Procedures_*.sql`)** | Zero EF Core, zero Dapper, zero inline SQL; `CommandType.StoredProcedure` only with typed `SqlParameter`s and mapped SQL `THROW 50001..50009` domain codes. | `[Implemented]` |
| `SD-16` | High-throughput bulk writes for attendance & exam marks (`FR-ATT-01`, `FR-EXM-04`) | SQL Table-Valued Parameters / structured bulk JSON/TVPs inside `BEGIN TRAN` | Send entire section roster in one round trip atomically with `SET NOCOUNT ON`, `XACT_ABORT ON`, `TRY...CATCH`. | `[Implemented]` |
| `SD-17` | Prevent reporting/dashboard queries from blocking live attendance & fee transactions | SQL Server `RCSI` + targeted `UPDLOCK, HOLDLOCK` on writes | Non-blocking reads (`admin-dashboard`, reports) alongside serialized locks for bed/seat allocation, book copy checkout, payment allocation, and onboarding approval (`409` on duplicate). | `[Implemented]` |
| `SD-18` | Prevent lost updates on concurrent edits (`rowVersion` concurrency) | SQL `ROWVERSION` columns + `THROW 50009 -> 409 Conflict` | Update SPs check `@RowVer IS NULL OR rowVersion = @RowVer`; UI must round-trip `rowVersion` Base64 tokens and handle `409 Conflict` reload prompts. | `[Implemented]` |
| `SD-19` | Generate conflict-free per-college human-readable IDs (`ApplicationNo`, `EnrolmentNo`, `HallTicketNo`, `ReceiptNo`) | **`CMS.TenantSequences` (`UPDLOCK, HOLDLOCK` per `(TenantId, SequenceName)`)** | Replaced global `SEQUENCE` objects so each provisioned college generates independent `APP-YYYY-*`, `26ENR*`, `HT-*`, `RCP-*` series with zero cross-tenant collisions. | `[Implemented]` |
| `SD-20` | Preserve compliance history & scoped uniqueness per college (`NFR-10`) | `isDeleted BIT` + audit columns + filtered `(TenantId, ...)` unique indexes (`WHERE isDeleted = 0`) | Scoped uniqueness lets multiple tenants independently use `"2026-27"`, `"CSE"`, `"CS101"`, and `"admin"` usernames. | `[Implemented]` |
| `SD-21` | Reproducible schema & SP deployments across environments | Idempotent `DB/CMS_tables.sql`, `14` `DB/CMS_Procedures_*.sql`, `DB/CMS_sample_data.sql`, dev `DB/CMS_seed_100_students.sql` | Require `sqlcmd -I` (`QUOTED_IDENTIFIER ON`) due to filtered unique indexes and RLS predicates; **placeholder seed password hashes & dev seeds must never run in PROD**. | `[Implemented — See ISSUE-14]` |

---

## 5. Financial Consistency, Idempotency & Webhook Reconciliation

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-22` | Prevent double-charging or duplicate receipts on network retries | `Idempotency-Key` header + `CMS.IdempotencyKeys` | Supported on `POST /api/v1/fees/payments/collect` and `online/initiate`; frontends must generate & reuse per-intent UUIDs on retries. | `[Implemented]` |
| `SD-23` | Handle duplicate or spoofed payment gateway webhooks | Raw-body signature validation + `CMS.PaymentWebhookEvents` | `/api/v1/fees/payments/webhook/{provider?}` reads raw UTF-8 body + signature headers (`X-Webhook-Signature`/`X-Razorpay-Signature`); currently uses dev/sandbox provider stub. | `[Partial — ISSUE-07]` |
| `SD-24` | Reconcile abandoned pending online checkouts where user closed browser | `PaymentReconciliationWorker` + `CMS.usp_PLT_Worker_RunScheduledJob` (`ExpireAbandonedPayments`) | Polls every `15 min` behind an exclusive SQL `sp_getapplock` lease to mark >24h abandoned `Pending` online checkouts `Failed` *(hook external gateway polling when live `ISSUE-07` adapter is wired)*. | `[Implemented — ISSUE-08 Resolved]` |
| `SD-25` | Prevent concurrent online + counter over-allocation on fee demands | `usp_FEE_Payment_Insert` + `UPDLOCK, HOLDLOCK` on `StudentFeeDemands` | Atomic balance checks prevent negative balances or double settlement. | `[Implemented]` |
| `SD-26` | Prevent silent double-export of accounting batches to Tally (`FR-FEE-08`) | `CMS.AccountingExports` (`IsReExport`, `ReExportReason`, `PayloadHash`) | Tracks exported date ranges and requires explicit re-export confirmation + reason. | `[Implemented]` |

---

## 6. Scalability, Caching & Peak-Load Handling (1,500 Concurrent Users)

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-27` | Support `10,000+` students per college & multi-college concurrency (`NFR-02`) | Stateless `CMS.Api` (`.NET 10`) + `Microsoft.Data.SqlClient` pooling + `IMemoryCache` | Async ADO.NET connections opened late and disposed immediately; auth & tenant resolution use short-TTL (`20s`) `IMemoryCache` with instant invalidation. | `[Implemented]` |
| `SD-28` | Avoid per-request DB bottleneck on `ValidateSecurityStampAsync` + `ResolveTenantAsync` | `IMemoryCache` (`20s` TTL) + `CancellationChangeToken` invalidation in `AuthService` & `PlatformService` | Caches user stamps & tenant resolution per key (`20s`) and evicts immediately on `LogoutAll`, `ChangePassword`, `ResetPassword`, `AdminAction`, `UpdateTenantStatus`, and `UpsertPlan`. *(Add Redis backplane if scaling horizontally beyond 1 API node.)* | `[Implemented — ISSUE-06 Resolved]` |
| `SD-29` | Keep list endpoints fast at high volume (`NFR-01`: API `< 500 ms`) | SQL Server `OFFSET/FETCH` paging (`PageSize <= 100`) | All list/search endpoints execute paging and sorting inside SPs. | `[Implemented]` |
| `SD-30` | Survive result-publication and fee-deadline traffic spikes | Read-only result/notice caching + `RCSI` | Output/response caching for immutable published results/notices not yet enabled on `CMS.Api`. | `[Open Issue — ISSUE-06]` |
| `SD-31` | Prevent IIS worker interference across 3 web units | Separate IIS App Pools / Hosts (`CMS.Api`, `CMS.Web`, `CMS.SuperAdmin`) | Isolated runtime pools, health probes (`/health/live`, `/health/ready`), `AlwaysRunning` for API/workers. | `[Planned — MT-6]` |
| `SD-32` | Minimize UI bundle weight on campus Wi-Fi (`NFR-01`: `< 2 s`) | Brotli/Gzip compression + minified Tailwind CSS + lazy-loaded charts | `CMS.Web` and `CMS.SuperAdmin` UIs are built with ASP.NET Core MVC + Tailwind; add response compression & production CSS minification in `MT-6`. | `[Partial — MT-6]` |

---

## 7. Asynchronous Processing, Transactional Outbox & Scheduled Workers

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-33` | Guarantee `< 75%` attendance, overdue fees & onboarding alerts dispatch reliably | `CMS.Notifications` outbox + `NotificationOutboxWorker` (`15s` poll, batch `50`, per-instance worker ID) | Atomic `Queued` inserts inside business SPs; unique instance IDs (`Outbox-<Machine>-<Guid>`) prevent worker identity collisions under `UPDLOCK, READPAST`. | `[Implemented — See ISSUE-07]` |
| `SD-34` | Prevent SMTP/SMS vendor latency from blocking HTTP requests | Async outbox retries (`Attempts`, `NextRetryOn`) | Delivery status recorded via `RecordNotificationDeliveryAsync`. **Needs live `MailKit`/SMS providers (`Fake` stub active)** and per-tenant sender config (`TenantIntegrations`). | `[Partial — ISSUE-07]` |
| `SD-35` | Offload heavy bulk PDFs/ZIPs (hundreds of hall tickets, NAAC bundles) | `202 Accepted` async job + `QuestPDF` / `ClosedXML` | Large batch jobs should not block HTTP request threads synchronously past reverse-proxy timeouts. | `[Planned — MT-4/6]` |
| `SD-36` | Prevent duplicate scheduled worker execution when scaling `CMS.Api` to `2+` instances | `SubscriptionExpiryWorker`, `FeeReminderAndLateFeeWorker`, `PaymentReconciliationWorker` + SQL `sp_getapplock` (`@LockOwner='Transaction'`) | Implemented via `CMS.usp_PLT_Worker_RunScheduledJob` (`ExpireSubscriptions`, `EvaluateLateFeesAndReminders`, `ExpireAbandonedPayments`) with exclusive non-blocking transaction locks and unique worker instance IDs. | `[Implemented — ISSUE-08 Resolved]` |

---

## 8. External Integrations, Vendor Isolation & Fault Resilience

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-37` | Prevent vendor lock-in across payment, SMS, email, storage, and AV providers | `IPaymentGateway`, `INotificationSender`, `IFileStorage`, `IMalwareScanner` (`CMS.Business/Abstractions`) | All 4 abstractions defined; `LocalTenantFileStorage` & `BasicSignatureMalwareScanner` implemented while live email/SMS/payment gateway adapters remain for vendor creds (`ISSUE-07`). | `[Partial — ISSUE-07]` |
| `SD-38` | Handle transient gateway/API failures without unhandled `500` cascades | `Microsoft.Extensions.Http.Resilience` / `Polly` | Needed both in `CMS.Api` outbound HTTP clients (payment/SMS) and in `CMS.Web` / `CMS.SuperAdmin` API clients. | `[Open Issue — ISSUE-07]` |
| `SD-39` | Comply with Indian TRAI DLT rules for OTP/SMS alerts | `MessageTemplates.DltTemplateId` + SMS adapter | Schema & template CRUD exist; live DLT provider binding + `DltTemplateId` pass-through in `NotificationOutboxWorker` needed before PROD. | `[Partial — ISSUE-07]` |
| `SD-40` | Support reliable transactional email & multi-tenant branding per college | `MailKit` + `CMS.TenantIntegrations` (not yet queried) | Currently `NotificationOutboxWorker` uses global stub sender (`null` DLT ID, no `TenantId`-based SMTP sender resolution). | `[Open Issue — ISSUE-07]` |
| `SD-41` | Export clean Tally XML vouchers, Payroll CSV, and regulatory datasets | `/api/v1/fees/export/tally`, `/api/v1/reports/payroll-export/csv` | Implemented and verified with formula-injection prefix sanitization (`SD-45`). | `[Implemented]` |

---

## 9. File Upload Security, Malware Scanning & Tenant Storage Quotas

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-42` | Block spoofed/polyglot uploads disguised as PDF/JPG/PNG (`FR-ADM-02`, logos, proofs) | `FilesController` (`/api/v1/files/upload`, `/public-upload`) + `FileSignatureValidator` | Validates `.pdf`, `.jpg`, `.jpeg`, `.png`, `.webp` against leading magic-byte signatures & file size limits (`FILE_SIGNATURE_MISMATCH`, `FILE_TYPE_NOT_ALLOWED`, `FILE_TOO_LARGE`). | `[Implemented — ISSUE-05 Resolved]` |
| `SD-43` | Quarantine infected files before persistence | `IMalwareScanner` (`BasicSignatureMalwareScanner`, swappable for ClamAV/Defender CLI) | Streams uploaded payloads through `IMalwareScanner` prior to disk write; rejects EICAR/PE/ELF/embedded scripts with HTTP `422 FILE_MALWARE_DETECTED`. | `[Implemented — ISSUE-05 Resolved]` |
| `SD-44` | Isolate uploaded files per tenant & block path traversal / direct web execution | `LocalTenantFileStorage` (`cms_uploads/t-{tenantId}/{cat}/{guid}{ext}` outside web root) + `FilesController.Download` | Enforces tenant folder isolation (`TENANT_FILE_ACCESS_DENIED`), blocks `..`/traversal, serves strictly via authenticated download with `Content-Disposition: attachment` & `X-Content-Type-Options: nosniff`, and enforces `MaxStorageMb`. | `[Implemented — ISSUE-05 Resolved]` |
| `SD-45` | Neutralize spreadsheet formula injection (`=`, `+`, `-`, `@`) on CSV/Excel exports | Output cell prefix sanitization (`'` prefix on formula triggers in `ReportsAuditService.Csv`) | Implemented on `PayrollExportCsv`: prefixing `'` whenever trimmed string values start with `=`, `+`, `-`, `@`, `\t`, or `\r`. *(Verified by unit test.)* | `[Implemented — ISSUE-12 Resolved]` |

---

## 10. Application Security, Cryptography & Privacy (OWASP & DPDP Act 2023)

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-46` | Mitigate XSS, CSRF, clickjacking, and browser security header gaps (`NFR-04`) | Security response headers middleware + `UseHsts` + `[ValidateAntiForgeryToken]` + dynamic subdomain CORS (`SetIsOriginAllowed`) | `CMS.Api` emits `X-Content-Type-Options: nosniff`, `Referrer-Policy`, `X-Frame-Options: DENY`, and `UseHsts()` outside Dev; dynamic CORS permits `{slug}.<rootDomain>` and `.localhost` (in Dev). | `[Implemented — ISSUE-02/10 Resolved]` |
| `SD-47` | Protect PII at rest & in transit (`NFR-04`, `NFR-05`) | SQL Server TDE + TLS `1.2+/1.3` + `Encrypt=True` | Enforce TLS/SQL encryption in `PROD` connection strings and IIS/reverse-proxy termination. | `[Planned — MT-6]` |
| `SD-48` | Eliminate hardcoded/development secrets (`Jwt:SigningKey`, DB creds) | `CMS_*` env vars / Key Vault / DPAPI (`dotnet user-secrets` in Dev) | `Program.cs` already loads `AddEnvironmentVariables("CMS_")`; ensure `appsettings.json` holds placeholders only before pushing/deploying. | `[Implemented — Verify MT-6]` |
| `SD-49` | Comply with India DPDP Act 2023 consent & log privacy | `dpdpConsentGiven` on admissions + `PiiMaskingDestructuringPolicy` & `PiiPropertyMaskingEnricher` | Captures `ConsentGivenOn`; Serilog destructuring & enricher mask `Password`, `Otp`, `Token`, `NationalId`, `Email`, and `Mobile` properties before writing logs. | `[Implemented — ISSUE-11 Resolved]` |
| `SD-50` | Maintain tamper-evident tenant-scoped compliance audit trails | `CMS.AuditLog` (filtered by `TenantId`) + `GET /api/v1/audit-logs` + `UseForwardedHeaders` | Captures `Entity`, `EntityId`, `Action`, `OldValue`, `NewValue`, `CorrelationId`, `IpAddress`, `Timestamp`; `UseForwardedHeaders` propagates real client IPs behind reverse proxies. | `[Implemented — ISSUE-10 Resolved]` |
| `SD-51` | Security & vulnerability verification before go-live | `OWASP ZAP` + package audit + independent VAPT (`W22–W24`) | Run full authenticated DAST across all 3 apps (`CMS.Api`, `CMS.Web`, `CMS.SuperAdmin`). | `[Planned — MT-6]` |

---

## 11. Core Academic & Administrative Rule Engines

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-52` | Configurable grading, marks lock -> HOD approve -> unlock -> process -> publish (`FR-EXM-04..08`) | `GradeSchemes` + `ExamTypes` + `ExamsRepository` + SP engines | Verified with CBCS 10-pt default scheme (`CBCS-10PT`) seeded automatically per newly provisioned college. | `[Implemented]` |
| `SD-53` | Prevent double-bookings across Faculty, Room, and Section | `usp_TT_Entry_Upsert` clash validation | Verified returning conflict errors cleanly per tenant. | `[Implemented]` |
| `SD-54` | Enforce attendance & fee clearance on Hall Tickets & Semester Promotions | `usp_EXM_HallTicket_Generate` + `usp_STU_Promotions_Execute` | Computes eligibility & withheld/hold reasons per student within tenant boundary. | `[Implemented]` |
| `SD-55` | Transparent weighted merit lists & atomic Student/User provisioning on admission confirm | `usp_ADM_MeritList_Generate` + `usp_ADM_ConfirmAdmission` | Generates tenant-scoped `EnrolmentNo` via `CMS.TenantSequences` and student login account atomically. | `[Implemented]` |
| `SD-56` | Cross-module fee posting & full Library circulation lifecycle | Shared `CMS.StudentFeeDemands` ledger per `TenantId` + `CMS.usp_LIB_*` (`Catalog`, `Member`, `Book_Issue`, `Book_Return`, `RenewAndQuery`, `Reservation`) | Library OPAC/copy inventory, member quota enforcement (`Auto-Enroll` + Librarian enrollment), student reservations/renewals, return/lost/damaged fine billing to `StudentFeeDemands`, fine settlement (`Paid`/`Waived` cancelling unpaid demands), hostel bed/mess charges, and transport passes all operate end-to-end across API & `CMS.Web`. | `[Implemented]` |

---

## 12. Observability, Structured Logging & Production Diagnostics

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-57` | Correlate browser -> UI -> API -> SQL failures cleanly (`NFR-11`) | `CorrelationIdMiddleware` (`X-Correlation-Id`) + `traceId` + `Serilog` | Every response envelope and audit row preserves `CorrelationId` and `traceId`. | `[Implemented]` |
| `SD-58` | Capture unhandled runtime faults securely without leaking stack traces | `ExceptionMiddleware` (`DomainException` vs `500 INTERNAL_ERROR`) | Returns clean JSON envelope with `traceId`; never exposes stack traces to clients. | `[Implemented]` |
| `SD-59` | Detect API or SQL Server degradation (`NFR-11`) | `HealthController` (`/health/live`, `/health/ready`, `/api/v1/health/*`) | `/ready` runs `usp_SYS_Ping`; expand in `MT-6` to include outbox worker lag & storage health. | `[Implemented]` |
| `SD-60` | Ensure reverse-proxy real client IP & HTTPS scheme propagation | `UseForwardedHeaders` (`XForwardedFor \| XForwardedProto`) registered first in `Program.cs` | Propagates original client IP & HTTPS scheme for `LoginAudit`/`AuditLog`, rate limiting, and TLS redirects behind reverse proxies. | `[Implemented — ISSUE-10 Resolved]` |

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
| `SD-67` | Automated regression coverage (`>= 70%` business logic + multi-tenant integration tests) | `CMS.Tests.Unit` (`43/43` passing) + `CMS.Tests.Integration` (`WebApplicationFactory` + SQL RLS passing) | Automated unit + HTTP/SQL Server multi-tenant integration suite verifying RLS, quotas, onboarding, and security headers. | `[Implemented — ISSUE-13 Resolved]` |
| `SD-68` | E2E UI regression, WCAG 2.1 AA, and 1,500-VU peak load validation | `Playwright` + `axe-core` + `JMeter` | Run full multi-tenant browser & load tests across all 3 apps in `MT-6`. | `[Planned — MT-6]` |

---

## 15. Multi-Tenant SaaS Isolation, Lifecycle & Quota Enforcement

| ID | System Design Problem / Scenario | Solution Tool / Tech Stack | Engineering Practice / Implementation Pattern | Status |
|---|---|---|---|---|
| `SD-69` | Isolate tenant data across `105` tables with zero cross-college leaks | `@TenantId` SP filters + SQL RLS `CMS.TenantIsolationPolicy` (`fn_TenantAccessPredicate`) + `ITenantContext` | Defense-in-depth at middleware, C# context, ADO.NET `SESSION_CONTEXT`, and SQL RLS predicate. | `[Implemented]` |
| `SD-70` | Isolate Platform SuperAdmin (`PSA`) from tenant portals | Distinct `/api/v1/platform/*` controller + `PlatformUsers` table + `scope="platform"` / `tid="0"` | Cross-boundary calls strictly return `403 Forbidden`; `PSA` does not issue refresh tokens. | `[Implemented]` |
| `SD-71` | Atomic new-college onboarding & idempotent approval | `CMS.usp_PLT_Onboarding_ApproveAndProvision` (`UPDLOCK, HOLDLOCK`) | Single SQL transaction provisions Tenant, Subscription, Paid Invoice, `4` `TenantSequences`, Branding Profile, `11` Roles with full baseline RolePermissions, `FeeHeads`, `LeaveTypes`, `ExamTypes`, `MessageTemplates`, `CBCS-10PT` GradeScheme, initial `AcademicYear`, College Admin (`MustChangePassword=1`), and Welcome Notification; duplicate approval returns `409 Conflict`. | `[Implemented]` |
| `SD-72` | Immediate lockout of suspended or expired colleges even for active sessions | `TenantResolutionMiddleware` live lookup + `EnsureActiveTenant` | Verified in `MT-3`: suspending a tenant immediately blocks **both** new logins and already-issued JWT calls with `403 TENANT_INACTIVE`. *(Needs automated `SubscriptionEndsOn` expiry background check too — see `ISSUE-08`.)* | `[Implemented]` |
| `SD-73` | Enforce plan quotas (`MaxStudents`, `MaxStaff`, `MaxStorageMb`) & module entitlements (`EnabledModules`) | `[RequiresModule]` (`RequiresModuleAttribute`) + atomic SQL checks (`MaxStudents`/`MaxStaff`) + `FileStorageService` (`MaxStorageMb`) + `GET /api/v1/institution-profile/usage` | `[RequiresModule]` enforces enabled modules (`403 MODULE_NOT_IN_PLAN`); SQL enforces `MaxStudents`/`MaxStaff` (`403 PLAN_QUOTA_EXCEEDED`); `FileStorageService` enforces `MaxStorageMb` (`403 PLAN_STORAGE_QUOTA_EXCEEDED`); `institution-profile/usage` exposes live tenant counts vs plan limits. | `[Implemented]` |
| `SD-74` | Resolve custom college subdomains (`{slug}.yourcms.com`) dynamically in browser CORS & auth redirects | `TenantResolutionMiddleware.ExtractSubdomainSlug` + `Program.cs` `SetIsOriginAllowed` CORS | Middleware parses subdomains (`academixone.localhost`, `academixone.yourcms.com`) and CORS validates `{slug}.<rootDomain>` dynamically without restarts. | `[Implemented — ISSUE-02 Resolved]` |

---

## 16. Open System Design Issues & Action Register (Must Handle Before Prod)

> **Important:** The items below reflect **verified gaps & resolved items** in the current codebase (`MT-1`–`MT-5` active; updated `2026-12-07`). See [FRONTEND_UI_TODO.md](file:///d:/Anubhaw/Projects/CMS/docs/FRONTEND_UI_TODO.md) for remaining frontend/UI integration tasks.

### P0 — Critical (Security, Billing & Multi-Tenant Enforcement)

| Issue ID | Title & Where Found | Exact Problem Risk | Recommended Solution |
|---|---|---|---|
| **`ISSUE-01`** *(Resolved `2026-12-04`)* | **Plan Quotas & Module Gating in `CMS.Api`** (`RequiresModuleAttribute`, `usp_ADM_Application_ConfirmToStudent`, `usp_FAC_Employee_Manage`, `FileStorageService`) | Previously, disabled plan modules and `MaxStudents`/`MaxStaff`/`MaxStorageMb` caps were not enforced server-side. | **Resolved:** Added `[RequiresModule]` across all `13` domain controllers (`403 MODULE_NOT_IN_PLAN`), atomic `MaxStudents`/`MaxStaff` `UPDLOCK` checks in SQL SPs (`403 PLAN_QUOTA_EXCEEDED`), and `MaxStorageMb` enforcement in `FileStorageService` (`403 PLAN_STORAGE_QUOTA_EXCEEDED`). |
| **`ISSUE-02`** *(Resolved `2026-12-04`)* | **Dynamic College Subdomain CORS** (`src/CMS.Api/Program.cs`) | Previously, static `WithOrigins(corsOrigins)` blocked newly provisioned college subdomains. | **Resolved:** Replaced static `WithOrigins` with `SetIsOriginAllowed` validating explicit allowlist + regex-checked `{slug}.<CMS:SaaS:RootDomain>` (and `.localhost` in Development). |
| **`ISSUE-03`** *(Resolved `2026-12-04`)* | **HTTP Rate Limiting on Auth & Public Submission Endpoints** (`src/CMS.Api/Program.cs`, `AuthController`, `PlatformController`, `AdmissionsController`) | Previously, distributed IP floods against `/auth/*` and anonymous submission forms lacked HTTP rate limiting. | **Resolved:** Wired `AddRateLimiter` (`auth`: 20/min per IP+route; `public-submit`: 10/min per IP by default) returning JSON `429 RATE_LIMIT_EXCEEDED` + `Retry-After`. |
| **`ISSUE-04`** *(Resolved `2026-12-07`)* | **SQL Connection Pooling, Auth Context & RLS Isolation** (`SqlHelper.cs`, `TenantResolutionMiddleware.cs`, `CMS_Procedures_auth.sql`, `CMS.Tests.Integration`) | Previously, connection pool `SESSION_CONTEXT` reuse, missing `X-Tenant-Slug` on OTP/Refresh/Reset, and header/JWT mismatches posed cross-tenant risks. | **Resolved:** `SqlHelper` resets `SESSION_CONTEXT`, auth procs derive `@TenantId` safely when `X-Tenant-Slug` is absent, `TenantResolutionMiddleware` rejects mismatched `X-Tenant-Slug` (`403 TENANT_MISMATCH`), `usp_AUTH_User_Upsert` validates tenant `RoleId` ownership, and `CMS.Tests.Integration` verifies SQL RLS blocks cross-tenant reads. |

### P1 — High (Reliability, Scale, Uploads & Integrations)

| Issue ID | Title & Where Found | Exact Problem Risk | Recommended Solution |
|---|---|---|---|
| **`ISSUE-05`** *(Resolved `2026-12-04`)* | **Secure Binary Upload, Off-Root Tenant Storage & Malware Scanning** (`FilesController`, `FileStorageService`, `LocalTenantFileStorage`, `FileSignatureValidator`, `BasicSignatureMalwareScanner`) | Previously, binary uploads were not supported and document paths lacked magic-byte, AV, and `MaxStorageMb` checks. | **Resolved:** Added `POST /api/v1/files/upload`, `POST /public-upload`, `GET/DELETE /api/v1/files/{storageKey}` storing under off-root `t-{tenantId}/`, enforcing magic-byte validation, `BasicSignatureMalwareScanner` (`422 FILE_MALWARE_DETECTED`), `MaxStorageMb`, and `nosniff` downloads *(verified by unit tests)*. |
| **`ISSUE-06`** *(Resolved `2026-12-04`)* | **`IMemoryCache` for Auth SecurityStamp & Tenant Resolution** (`AuthService.cs`, `PlatformService.cs`, `ServiceCollectionExtensions.cs`) | Previously, every authenticated request triggered 2 extra SQL round-trips (`ValidateSecurityStampAsync` + `ResolveTenantAsync`). | **Resolved:** Wired `20s` TTL `IMemoryCache` for user/platform security stamps and tenant resolution (`id`/`slug`/`code`) with immediate eviction on `LogoutAll`, `ChangePassword`, `ResetPassword`, `UpsertUser`, `AdminAction`, `UpdateTenantStatus`, and `UpsertPlan`. *(Swap to Redis if scaling to multi-instance API nodes.)* |
| **`ISSUE-07`** *(Adapter Ready `2026-12-07`)* | **Config-Driven Notification/Payment Adapters & Active Reconciliation** (`ConfigurableNotificationSender.cs`, `RazorpayPaymentGateway.cs`, `PaymentReconciliationWorker`, `ServiceCollectionExtensions.cs`) | Email/SMS alerts and Razorpay gateway require production merchant/SMTP/DLT secrets before live traffic. | **Implemented Config-Driven Adapters:** Added `MailKit` SMTP + DLT HTTP SMS (`ConfigurableNotificationSender`), HMAC-SHA256 `RazorpayPaymentGateway` + `AddStandardResilienceHandler()` Polly retries, and active pending-order polling in `PaymentReconciliationWorker` — automatically falling back to safe dev logging/sandbox when secrets in `appsettings.json` are blank. *(Populate `Notifications:*` and `Payments:Razorpay:*` secrets in Production KeyVault/env vars; optional per-tenant overrides via `CMS.TenantIntegrations` if distinct sender credentials per college are needed.)* |
| **`ISSUE-08`** *(Resolved `2026-12-04`)* | **Scheduled Workers & Multi-Instance Distributed Locking** (`ScheduledPlatformWorkers.cs`, `NotificationOutboxWorker.cs`, `CMS.usp_PLT_Worker_RunScheduledJob`) | Previously, scheduled expiry/late-fee/reconciliation jobs were missing and `NotificationOutboxWorker` used static `"OutboxWorker-1"`. | **Resolved:** Added `SubscriptionExpiryWorker`, `FeeReminderAndLateFeeWorker`, and `PaymentReconciliationWorker` backed by SQL transaction-scoped `sp_getapplock` (`@LockTimeout=0`) plus unique per-instance worker IDs (`WorkerInstanceIdentity.Create`). |

### P2 — Medium (Security Hardening, Frontend UX & Test Automation)

| Issue ID | Title & Where Found | Exact Problem Risk | Recommended Solution |
|---|---|---|---|
| **`ISSUE-09`** *(Resolved `2026-12-04`)* | **Single-Flight Refresh Token Concurrency & Stale Cookie Handling in `CMS.Web`** (`CmsApiClient.cs`, `AuthSessionStore.cs`, `AuthController.cs`) | Previously, parallel calls (`Task.WhenAll`) and public/unauthenticated routes could replay stale/revoked `cms.rt` cookies, triggering SQL token-family reuse revocation (`REFRESH_TOKEN_INVALID`) and pausing the VS debugger on unhandled `DomainException`. | **Resolved:** Added `HttpContext.Items` in-request token caching in `AuthSessionStore`, double-checked `SemaphoreSlim` single-flight refresh + `allowAnonymous`/unauthenticated route skipping + `401` auto sign-out in `CmsApiClient`, `401` bubble-up in `Dashboard/HomeController` (`ApiClientExceptionFilter`), and local `DomainException` catch in `AuthController.Refresh`. |
| **`ISSUE-10`** *(Resolved `2026-12-04`)* | **`UseForwardedHeaders` & API Security Response Headers** (`src/CMS.Api/Program.cs`) | Previously, proxy headers weren't unwrapped and API responses lacked `nosniff`, `Referrer-Policy`, `X-Frame-Options`, and `HSTS`. | **Resolved:** Registered `UseForwardedHeaders()` (`XForwardedFor \| XForwardedProto`), response security headers middleware (`nosniff`, `strict-origin-when-cross-origin`, `DENY`), and `UseHsts()` outside Dev. |
| **`ISSUE-11`** *(Resolved `2026-12-04`)* | **Serilog PII & Secret Masking** (`PiiMasking.cs`, `src/CMS.Api/Program.cs`) | Previously, structured logs could emit plain-text emails, phones, passwords, OTPs, or tokens (`DPDP Act 2023` risk). | **Resolved:** Added `PiiMaskingDestructuringPolicy` (`IDestructuringPolicy`) and `PiiPropertyMaskingEnricher` (`ILogEventEnricher`) wired into `Log.Logger` to mask emails, phones, passwords, OTPs, tokens, and national IDs *(verified by unit test)*. |
| **`ISSUE-12`** *(Resolved `2026-12-04`)* | **CSV / Excel Formula Injection Protection** (`ReportsAuditService.Csv`) | Previously, names/codes starting with `=`, `+`, `-`, `@`, `\t`, `\r` were exported unescaped into CSV cells. | **Resolved:** `ReportsAuditService.Csv` now prefixes `'` on formula-trigger values prior to quote escaping *(verified by `ExportPayrollCsv_NeutralizesFormulaInjection`)*. |
| **`ISSUE-13`** *(Resolved `2026-12-07`)* | **Automated `CMS.Tests.Integration` Suite** (`tests/CMS.Tests.Integration/`) | Previously, live HTTP + SQL Server multi-tenant verification required ad-hoc PowerShell scripts instead of repeatable tests. | **Resolved:** Added `tests/CMS.Tests.Integration` (`WebApplicationFactory<Program>` + SQL Server `CMS`) verifying onboarding, duplicate `409`, code/slug login, password change, no-header refresh, 11-role baseline permissions, foreign-role `400` block, SQL RLS isolation, header mismatch `403`, `[RequiresModule]` `403`, `institution-profile/usage`, plan upgrade cache eviction, malware/magic-byte file validation, and suspended tenant `403`. |
| **`ISSUE-14`** | **Seed Placeholder Hash Safety & Dev Quick-Login Guard** (`DB/CMS_sample_data.sql`, `DB/CMS_seed_100_students.sql`, `AccountController.cs`) | Global `ForcePasswordChangeFilter` (with `ClearMustChangePasswordClaimAsync()` on password update) is now **implemented** in `CMS.Web`; remaining item is ensuring dev SQL seeds and `DevQuickLogin` (`404` outside `Development`) stay out of Production (`ASPNETCORE_ENVIRONMENT=Production`). | Never run dev seed scripts in PROD and keep `ASPNETCORE_ENVIRONMENT=Production` in deployment. |
