# CMS — Debugging & Triage Protocol

> **Document Location:** `docs/DEBUGGING.md`  
> **Related Specifications:** `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, `AUTH_SECURITY.md`, `OPERATIONS_RUNBOOK.md`, `AGENTS.md`  
> **Labeling Convention:** `[Baseline: CMS-PRD-BRD-001 v1.0]` denotes PDF baseline requirements; `[Production-Grade Upgrade]` denotes December 2026 operational diagnostics, resilience fixes, and hardened triage procedures.

Use this protocol whenever something breaks. **Do not guess. Do not rewrite large parts of the code.** Change only what the root cause requires, and verify every fix against `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, and `AUTH_SECURITY.md`.

---

## 1. Fill-In Incident Debugging Prompt Template (User Input Fields)

> **Template Notice:** Bracketed `<...>` and `[...]` fields below are **runtime incident-input fields** intended to be populated by an engineer when triaging a live defect or outage — they are not unfinished documentation placeholders.

```text
My CMS application has an issue. Help me debug it systematically. Do NOT guess and do NOT rewrite unrelated code.

Error message / logs: [PASTE FULL ERROR HERE, including X-Correlation-Id / traceId if present]
What I was doing: [STEPS TO REPRODUCE] | What I expected: [EXPECTED] | What happened: [ACTUAL]
Layer (if known): <CMS.Web (MVC 5) / CMS.Api (.NET 10) / Background Worker / Stored Procedure / SQL Server 2025 / External Gateway>

Follow this process:
1. Read the error and the relevant files, and explain in plain language what is going wrong.
2. List the 3 most likely root causes, ranked by probability.
3. Tell me how to confirm the top cause (log query, SSMS SP run, or test) before changing anything.
4. Propose the smallest possible fix and show only the changed lines.
5. Explain why it broke and how to prevent recurrence.

Rules: Verify against ARCHITECTURE.md, DATABASE.md, API.md, and AUTH_SECURITY.md. Do not change anything outside the bug's scope. Mask all PII, secrets, and tokens before pasting logs.
```

---

## 2. Systematic Debugging Process `[Baseline + Production-Grade Upgrade]`

1. **Reproduce** with minimal deterministic steps; record environment (`DEV` / `QA` / `UAT` / `PROD`), user role (masked), and synthetic/masked input data.
2. **Locate the failing layer via `traceId` / `X-Correlation-Id`:** Trace end-to-end across **`Browser → CMS.Web (Serilog 4.4.1) → CMS.Api (Serilog 4.4.1) → Background Worker → EF Core 10 / Dapper / Stored Procedure (CMS.usp_*) → SQL Server 2025 (CMS.AppLogs / CMS.AuditLog) → External Gateway`**. Search `CMS.AppLogs` and rolling JSON/text logs by `TraceId` / `CorrelationId` to pinpoint where execution stopped.
3. **Read, then hypothesize:** Inspect the exact controller, service, repository, and `usp_*` definition; rank up to 3 likely root causes.
4. **Confirm before changing:** Inspect logs, execute the `usp_*` in `SSMS 22.12.1` (or VS Code `ms-mssql.mssql 1.48.0`) with identical `SqlParameter`s inside a rolled-back test transaction on `DEV`, invoke the API via Swagger (`DEV`/`QA` only) or Postman, or write a failing unit/integration test.
5. **Apply minimal fix & regression test:** Change only the defective lines; add a test (`TESTING.md`) that fails before the fix and passes after.
6. **Document & prevent:** Record root cause, why existing tests missed it, and any doc/validation update needed (`DATABASE.md`, `API.md`, `TRACEABILITY_MATRIX.md`).
7. **Escalate or gather evidence when unsure:** Request exact log entries, SP definition, or masked request/response payloads rather than guessing.

---

## 3. Quick Triage Table (CMS Failure Modes)

| # | Symptom | Check First | Typical Root Cause |
|---|---|---|---|
| 1 | MVC page `500` / friendly error with `traceId` | `CMS.Web` `Serilog` log + `CMS.Api` `Serilog` log (`CMS.AppLogs`) for `traceId` | `CMS.Api` returned `success=false` / RFC 7807 error and MVC `ApiClient` threw; or null ViewModel passed to Razor view |
| 2 | `401` immediately after login | `Jwt:Issuer`/`Audience`/`SigningKey` alignment; OS clock skew; MVC cookie flags (`HttpOnly`, `Secure`, `SameSite=Lax`) | Config mismatch between `CMS.Api` and `CMS.Web`; HTTP instead of HTTPS dropping `Secure` cookie |
| 3 | **Student/parent logged out or `401` on payment gateway return redirect** `[Production-Grade Upgrade]` | `Set-Cookie` `SameSite` attribute on MVC auth cookie; payment callback controller & webhook logs | Auth cookie configured as `SameSite=Strict` is dropped by browser on cross-site redirect back from Razorpay/PayU/CCAvenue — must use **`SameSite=Lax` + `HttpOnly` + `Secure`**, and finalize fee ledger exclusively via signed server-to-server webhook (`POST /api/v1/fees/payments/webhook`), never redirect state |
| 4 | **Intermittent `401` or forced logout on pages firing parallel AJAX calls** `[Production-Grade Upgrade]` | `LoginAudit` & Serilog security logs (`TOKEN_REUSE_DETECTED`); `RefreshTokens.TokenFamilyId` & `RevokedReason` | Concurrent browser/MVC requests sent the same expiring refresh token simultaneously, triggering reuse-detection token-family revocation — serialize silent refresh per user/session in `CMS.Web` via `SemaphoreSlim` (or distributed lock) with short grace window (`AUTH_SECURITY.md`) |
| 5 | `403` for a valid authenticated user | Role/permission claims in `CMS.Api` policy map (`RolePermissions`), `SecurityStamp`, and record-ownership scope (`Student`/`Parent`/`Faculty`/`HOD`) | Permission missing in `RolePermissions` seed, token issued prior to role edit, or cross-ward/cross-department IDOR guard triggered |
| 6 | `400` with `errors[]` | `FluentValidation 12.2.0` validator rules & JSON/form payload | Client sent wrong field name/format (`dd-MMM-yyyy` vs ISO), missing `ConsentGivenOn`, or stale form model |
| 7 | `409 Conflict` or `423 Locked` | Unique/filtered index, `ROWVERSION`, state-machine rules, or `Users.LockoutEndUtc` | Duplicate business key (`EnrolmentNo`, `Idempotency-Key` payload mismatch), invalid status move, stale `ROWVERSION`, or 5 failed logins (`423 ACCOUNT_LOCKED`) |
| 8 | `500` from `CMS.Api`, SQL SP error | SQL error number/message in `CMS.AppLogs`; run `CMS.usp_*` in SSMS on `DEV` | Missing `SqlParameter`, `CHECK`/FK violation, `NULL` into `NOT NULL`, TVP schema mismatch, or missing `GRANT EXECUTE` to `cms_app` |
| 9 | `Conversion failed` / type errors | `SqlParameter` `SqlDbType`/size/precision vs SQL column | String passed to `INT`/`DATE`/`DECIMAL(12,2)`, or missing explicit `DECIMAL` precision/scale |
| 10 | TVP bulk save fails (`FR-ATT-01`, `FR-EXM-04`) | User-Defined Table Type column order/types vs `DataTable` column order | `CMS.<TypeName>` updated in `DB/CMS_tables.sql` without matching `CMS.DataAccess` `DataTable` builder |
| 11 | Slow list screen / report `> 10 s` (`NFR-01`) | SSMS Actual Execution Plan, Query Store, missing covering/filtered index | Missing index on `WHERE isDeleted = 0`, `SELECT *`, or non-indexed `ORDER BY` in `OFFSET/FETCH` SP |
| 12 | Deadlocks or lock timeouts on fees/attendance | `sys.dm_exec_requests`, Extended Events deadlock graph, `RCSI` status | Long transaction holding locks, inconsistent table lock order, or `READ_COMMITTED_SNAPSHOT` disabled |
| 13 | Duplicate receipt or payment ledger mismatch | `Payments.IdempotencyKey` filtered UQ, `PaymentWebhookEvents.EventKey`, `SEQUENCE` | Missing `Idempotency-Key` persistence (`IdempotencyKeys`) or non-transactional webhook insert |
| 14 | Payment webhook rejected (`401`) | Raw request body hashing vs re-serialized JSON; webhook HMAC secret per env | Middleware/controller read & re-serialized JSON before HMAC-SHA256 verification; wrong environment webhook secret |
| 15 | **Background worker stalled / biometric sync failing / attendance `<75%` alert `>15 min` (`CMS-PRD-BRD-001` §18.1 SLA breach)** `[Production-Grade Upgrade]` | Worker `IHostedService` heartbeat & `GET /health/ready`; `Notifications` (`Status`, `Attempts`, `NextRetryOn`, `LastError`, `DedupeKey`); `BiometricSyncLogs`; `smtp4dev`/SMS logs | Worker crashed or IIS AppPool idled out (enforce `AlwaysRunning` / `Idle Time-out = 0` or dedicated Windows Service), DLT SMS template ID mismatch, or biometric CSV/DB watermark stall |
| 16 | **QuestPDF / ClosedXML export OOM, missing glyphs, or timeout** `[Production-Grade Upgrade]` | IIS AppPool private bytes, Serilog elapsed ms on `/reports/*`, `QuestPDF 2026.9.2` `FontManager` registration, `ClosedXML 0.105.1` row count | Buffering 10,000+ rows in memory instead of streaming `FileStreamResult` / SP `OFFSET/FETCH` batching, missing server font file, or hitting the 10/min report rate limit |
| 17 | Upload rejected (`400`/`500`) | Extension/magic-byte validation (`PDF`/`JPG` `<= 2 MB`), AV scanner status, `D:\cms-files` ACL | File `> 2 MB`, spoofed extension, EICAR/AV quarantine hit, or IIS AppPool lacks Modify permission on `CMS_Storage__RootPath` |
| 18 | Works in `DEV`, fails in `QA`/`UAT` | Config transforms, `CMS_*` env vars, `cms_app` `EXECUTE`-only grants | Inline SQL accidentally added (blocked by `DENY SELECT` on `cms_app`), missing `GRANT EXECUTE`, or wrong `CMS_*` secret |
| 19 | **IIS `500.30` / `502.5` on `CMS.Api`, or `CMS.Web` TLS handshake failure** `[Production-Grade Upgrade]` | Windows Event Viewer (`Application`), IIS `logs\stdout_*.log`, `dotnet --info`, `Web.config` `targetFramework="4.8.1"` & OS `SchUseStrongCrypto` | Missing **ASP.NET Core 10.0.15 Hosting Bundle**, missing required `CMS_*` env var or unreadable Key Vault/DPAPI cert (`500.30`), or `.NET Fx` TLS 1.2+ registry flag disabled |

---

## 4. Where to Find Evidence `[Baseline + Production-Grade Upgrade]`

- **`CMS.Web` Logs (`.NET Framework 4.8.1` / `Microsoft.AspNet.Mvc 5.3.0`):**
  - **`NLog 6.2.2` / `NLog.Web 6.3.0`:** Rolling files at `D:\cms-logs\web\cms-web-${shortdate}.log`, enriched with `X-Correlation-Id` (`traceId`).
  - **`Elmah.Mvc 2.1.2`:** Exception log at `/elmah` (strictly restricted to `Super Admin` + internal network/admin IP; auth cookies, tokens, and PII filtered).
- **`CMS.Api` & Background Worker Logs (`.NET 10 LTS`):**
  - **`Serilog 4.4.1` + `Serilog.AspNetCore 11.0.0` + `Serilog.Sinks.File 7.0.0`:** Rolling JSON files at `D:\cms-logs\api\cms-api-.json`.
  - **`Serilog.Sinks.MSSqlServer 8.1.0`:** Structured rows in **`CMS.AppLogs`**, queryable by `TraceId`, `CorrelationId`, `RequestPath`, `Level`, and `TimeStamp`.
  - **PII Masking (`NFR-05`):** Custom Serilog destructuring and NLog layout filters automatically redact passwords, JWTs, `RefreshToken`s, Aadhaar/national IDs, phone numbers, email addresses, and bank/card fields.
- **Database Evidence (`SQL Server 2025 CU11`):** Execute `usp_*` with exact parameters in `SSMS 22.12.1` (inside a rolled-back transaction in `DEV`); inspect `sys.dm_exec_requests`, Query Store, execution plans, `AuditLog`, `LoginAudit`, `BiometricSyncLogs`, and `PaymentWebhookEvents`.
- **HTTP & Contract Evidence:** Browser DevTools Network tab, Swagger/Scalar (`DEV`/`QA` only — disabled in `PROD`), Postman/Newman requests.
- **Health Probes (`NFR-11`):** `GET /health/live` (process liveness) and `GET /health/ready` (SQL `cms_app`, `D:\cms-files` storage, worker heartbeat).
- **Security Events:** Account lockouts (`423`), `TOKEN_REUSE_DETECTED`, invalid `Idempotency-Key` replays, and webhook HMAC verification failures in `CMS.AppLogs` and `CMS.LoginAudit`.

---

## 5. Rules for Fixes

- Stay strictly inside the defect's scope; perform zero drive-by refactors (`AGENTS.md`).
- Never introduce inline SQL, ORMs, or unapproved NuGet/npm packages; update `DATABASE.md` and `API.md` if schema or contracts change.
- Always add or update a regression test (`TESTING.md`) that fails before the fix and passes after.
- Verify `traceId` logging and PII masking (`NFR-05`) on any touched error path.
- Never paste real secrets, JWTs, connection strings, or student/staff PII into bug tickets or AI prompts; mask first.
- If the defect reveals a requirement or traceability gap, update `TRACEABILITY_MATRIX.md` in the same change.

---

## 6. Post-Hypercare Support SLAs & Fill-In Bug Report Template

### 6.1 Support Severity & SLA Reference `[Baseline: CMS-PRD-BRD-001 v1.0 §19]`

| Severity | Definition | Response SLA | Resolution SLA |
|---|---|---|---|
| **P1 - Critical** | System down / payments or results blocked | **30 min** | **4 hours** |
| **P2 - High** | Major function impaired, no workaround | **2 hours** | **1 business day** |
| **P3 - Medium** | Function impaired, workaround exists | **1 business day** | **5 business days** |
| **P4 - Low** | Cosmetic / enhancement request | **2 business days** | **Next release** |

*(For L1 → L2 → L3 escalation contacts, hypercare war-room cadence, and incident playbooks, see `OPERATIONS_RUNBOOK.md` §7–§8.)*

### 6.2 Fill-In Incident Bug Report Template (Input Fields for Ticket Creation)

```text
Title: <concise defect summary>
Environment / Build / Date: <DEV | QA/SIT | UAT/Staging | PROD> / <build-version> / <dd-MMM-yyyy>
Role & User (Masked): <role-name> / <masked-user-id>
Steps to Reproduce:
1. <step 1>
2. <step 2>
Expected: <expected behavior per PRD / API / DESIGN>
Actual: <actual behavior & HTTP status>
X-Correlation-Id / traceId / Logs: <traceId and masked log excerpt>
Layer Suspected: <CMS.Web | CMS.Api | Worker | usp_* | SQL Server | External Gateway>
Severity (P1–P4 per CMS-PRD-BRD-001 §19): <P1 | P2 | P3 | P4>
Fix PR / Regression Test Added: <PR link / test method name>
Root Cause & Prevention: <root cause summary and guard added>
```
