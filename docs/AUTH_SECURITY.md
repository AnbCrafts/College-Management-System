# CMS — Authentication & Security Plan

**Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (`01-Dec-2026`, §§5.2, 7.1, 12, NFR-04/05/10)  
**Companion Specifications:** `PRD.md`, `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, `INTEGRATIONS.md`, `TESTING.md`

> **Labeling Convention (`R1` / `R2`):**
> - **`[Baseline: CMS-PRD-BRD-001 v1.0]`** denotes security controls, 11-role RBAC scope, authentication flows, DPDP privacy, and VAPT/ZAP gates mandated by `CMS-PRD-BRD-001` v1.0.
> - **`[Production-Grade Upgrade]`** denotes verified December 2026 cryptographic standards, compact JWT + `SecurityStamp` revocation, `SameSite=Lax` + silent refresh concurrency locking, concrete AV scanner implementations (`nClam 9.0.0` / Microsoft Defender), scoped Always Encrypted, and Key Vault package pins.
> - **Core Rule:** Follow OWASP ASVS Level 2 / OWASP Top 10. Never store plain-text passwords, OTPs, refresh tokens, or secrets in code or logs.

---

## 1. Authentication & Token Flows (`FR-AUTH-01`, `FR-AUTH-04..08`)

**Primary Method (`[Baseline: FR-AUTH-01]`):** Username/email + password. External IdPs (OAuth/OIDC) and passwordless magic links are out of scope for Release 1.0. Two-factor authentication (2FA) via OTP for privileged roles is **`Should` in Release 1.0 (`FR-AUTH-07`)**.

### 1.1 Standard Login, Lockout, First-Login & Session Flows
- **Login (`POST /api/v1/auth/login`):** Calls `usp_AUTH_User_ValidateLogin` returning user record, `PBKDF2-HMAC-SHA256` hash, lock state, `SecurityStamp`, `TwoFactorEnabled`, and role IDs. On valid password: resets `FailedAttempts`, writes `LoginAudit`, and either issues tokens directly OR initiates the 2FA OTP challenge (§1.2). On invalid password: increments `FailedAttempts`, writes `LoginAudit`, and after **5 failed attempts** (`FR-AUTH-05`) sets `LockoutUntil` (`15 min` default, configurable in `InstitutionProfile.Settings`) and returns **`423 Locked`** (`ACCOUNT_LOCKED`). Never reveal whether username or password was wrong (`"Invalid credentials"`). Super Admin can unlock manually via `POST /api/v1/users/{id}/unlock`.
- **First Login (`FR-AUTH-04`):** When `Users.MustChangePassword = 1`, all endpoints except `POST /api/v1/auth/change-password` are blocked (`403 PASSWORD_CHANGE_REQUIRED`) until the user sets a compliant password.
- **Logout & Session Management (`FR-AUTH-08`, `Should`):** `POST /api/v1/auth/logout` revokes the current refresh token; `POST /api/v1/auth/logout?all=true` revokes all active refresh tokens for the user and rotates `Users.SecurityStamp` (immediately invalidating outstanding access tokens). Users can view active sessions (`GET /api/v1/users/{id}/sessions`) and login history (`GET /api/v1/users/{id}/login-history`). `CMS.Web` clears auth cookies on logout.
- **Forgot / Reset Password (`FR-AUTH-04`):** Generates a 256-bit CSPRNG token (or 6-digit OTP in `UserOtps` with `Purpose = 'PasswordReset'`), stores only its hash, expires in `30 min`, enforces single use, and returns an identical generic response regardless of whether the email exists (prevents account enumeration).
- **No Public Self-Signup:** Student, parent, and staff accounts are provisioned automatically on admission confirmation (`FR-ADM-06`) or by Super Admin (`FR-AUTH-06`). Public applicants track applications using `ApplicationNo` + DOB (`FR-ADM-07`), and upload documents/pay fees using a short-lived signed `applicationToken` (`FR-ADM-01..03`).
- **Parent Accounts (`FR-POR-03`):** Linked to one or more wards via `Guardians` + `StudentGuardians`; ward selection is strictly validated server-side against `@RequestingUserId` on every request.

### 1.2 Complete 2FA OTP Technical Flow (`FR-AUTH-07`, `[Baseline: Release 1.0 Should]`)
Harmonized across `DATABASE.md` (`CMS.UserOtps`), `API.md`, `DESIGN.md`, and `INTEGRATIONS.md`:
1. **Trigger Scope:** Mandatory for **`Super Admin` (`SA`)**, **`Accountant` (`ACC`)**, and **`Exam Controller` (`EXC`)**, and configurable per user (`Users.TwoFactorEnabled = 1`) or via `InstitutionProfile.Settings.twoFactorRequiredRoles`.
2. **Step 1 — Credential Check (`POST /api/v1/auth/login`):**
   - Validates username/password and lockout state. If 2FA is required:
     - Generates a 6-digit OTP via `RandomNumberGenerator.GetInt32(100000, 1000000)` and a 256-bit opaque `challengeToken`.
     - Stores **HMAC-SHA256 / SHA-256 hashes** (`OtpHash`, `ChallengeTokenHash`) in `CMS.UserOtps` with `Purpose = 'TwoFactor'`, **`ExpiresOn = +5 min` (`300` seconds)**, and **`MaxAttempts = 5`** (harmonized with the 5-attempt lockout policy `FR-AUTH-05`).
     - Enqueues OTP delivery via Email (`MailKit 5.0.0`) or SMS (`ISmsSender`, DLT template `OTP`) — **OTPs are never logged in plaintext**.
     - Returns HTTP `200`: `{ requiresTwoFactor: true, challengeToken: "ct_9f8a7b6c5d4e3f2a1b0c9d8e7f6a5b4c", expiresInSeconds: 300, channel: "Email", maskedDestination: "a***@college.edu" }`. **Zero JWT or refresh tokens are issued at Step 1.**
3. **Step 2 — OTP Verification (`POST /api/v1/auth/verify-otp`):**
   - Rate-limited (`5 requests / minute / IP + challenge`).
   - Validates `ChallengeTokenHash`, `ExpiresOn > SYSUTCDATETIME()`, `VerifiedOn IS NULL`, and `Attempts < MaxAttempts` (`5`).
   - Compares OTP hashes in constant time (`CryptographicOperations.FixedTimeEquals`):
     - On mismatch: increments `Attempts` (`usp_AUTH_Otp_Verify`); upon reaching `5` failed attempts, invalidates the challenge, records `LoginAudit` failure, and increments account lockout counter (`FR-AUTH-05`).
     - On match: stamps `VerifiedOn`, logs `LoginAudit` success, and issues JWT + Refresh Token (`TokenFamilyId`).
4. **Step 3 — OTP Resend (`POST /api/v1/auth/resend-otp`):**
   - Enforces a `60-second` cooldown and maximum `3` resends per `challengeToken`; invalidates the prior OTP hash and issues a new 6-digit OTP with a fresh `5-minute` TTL (`ExpiresOn`).

---

## 2. JWT Design, Cookie Storage & Refresh Concurrency Lock (`FR-AUTH-02`)

| Item | Decision | Rationale (`[Baseline]` / `[Production-Grade Upgrade]`) |
|---|---|---|
| **Access Token** | JWT (`Microsoft.AspNetCore.Authentication.JwtBearer 10.0.15` + `Microsoft.IdentityModel.Tokens 8.23.0`), `HS256` or `RS256` (prefer `RS256` when multiple verifiers exist), **`15–30 min`** (default `20`) | `[Baseline: FR-AUTH-02]` Short exposure window. |
| **Compact JWT Claims (`< 1 KB`)** | `sub` (`UserId`), `role_id` (compact numeric/short role IDs), `sec_stamp` (`Users.SecurityStamp` GUID), `tfid` (`TokenFamilyId`), `jti`, `iat`, `exp`, `iss`, `aud`. **Do NOT embed raw `perm` string arrays inside the JWT.** | `[Production-Grade Upgrade]` Prevents `SA` role (50+ permissions) from bloating `CMS.Web` auth cookies past the 4 KB browser cookie limit. |
| **Server-Side Permission Map** | `CMS.Api` resolves `role_id` → permission codes from `IMemoryCache` (single node) or **`Microsoft.Extensions.Caching.StackExchangeRedis 10.0.15`** (`StackExchange.Redis 3.4.35`, multi-node), invalidating immediately when `PUT /api/v1/roles/{id}/permissions` executes. | `[Production-Grade Upgrade]` Zero cookie bloat with immediate permission updates. |
| **Instant Revocation (`SecurityStamp`)** | On every API request (via short-TTL cached `SecurityStamp` invalidated on user deactivation, password change, role reassignment, or logout-all), `CMS.Api` verifies `jwt.sec_stamp == currentUser.SecurityStamp`. | `[Production-Grade Upgrade]` Achieves near-instant session revocation instead of waiting 20–30 minutes for token expiry. |
| **Refresh Token** | Opaque 256-bit CSPRNG token stored **hashed** in `CMS.RefreshTokens`, `7-day` sliding expiry (configurable). | `[Baseline]` Revocable, non-guessable. |
| **Rotation & Chain Revocation** | Every refresh issues a new refresh token and revokes the old one (`RevokedReason = 'Rotated'`); **reuse of any revoked token immediately revokes the entire `TokenFamilyId` chain** (`RevokedReason = 'ReuseDetected'`). | `[Baseline]` + `[Upgrade]` Detects token theft atomically via `usp_AUTH_RefreshToken_Rotate`. |
| **Cookie Storage (`CMS.Web`)** | `CMS.Web` stores tokens in **`HttpOnly`, `Secure`, `SameSite=Lax`** cookies — never in `localStorage`, sessionStorage, or URL query strings. | **`[Production-Grade Upgrade]` Mandatory `SameSite=Lax`:** Payment gateways (Razorpay/PayU/CCAvenue) redirect users back to `CMS.Web` via cross-site navigation; `SameSite=Strict` strips cookies on return and logs students out right after payment. CSRF remains blocked by `[ValidateAntiForgeryToken]`. |
| **Silent Refresh Concurrency Lock** | `CMS.Web` `ApiClient` guards `401` silent refresh with a per-session/token-family lock (`ConcurrentDictionary<string, SemaphoreSlim>` on single-node IIS, or Redis distributed lock on multi-IIS-node). Inside the lock, re-check if the cookie was already refreshed by the winning thread before calling `/auth/refresh-token`. | **`[Production-Grade Upgrade]`** Prevents two simultaneous AJAX/MVC requests hitting an expired 20-min JWT from replaying the same refresh token and triggering false `TokenFamilyId` theft revocation. |
| **Transport & Validation** | Bearer header `CMS.Web` → `CMS.Api` over TLS 1.2+ / 1.3; validate `iss`, `aud`, `exp` (`clock skew <= 1 min`), and pinned signature algorithm (`alg` confusion blocked). | `[Baseline: NFR-04]` |

---

## 3. Roles & Permissions Matrix (11 Roles — `FR-AUTH-03`)

Permissions are granted to roles via `RolePermissions`; `CMS.Api` enforces `[Authorize(Policy = "<perm>")]` policies, while stored procedures enforce record-level ownership via `@RequestingUserId` and `@RequestingRole`. **Deny by default.**

**Legend:** `✔` = full module access · `view` = read-only · `(own)` = own records only · `(ward)` = linked wards only · `(dept)` = own department only · `(alloc)` = allocated sections/subjects only · `(scope)` = scoped to role domain · `—` = no access.

| Capability / Module (PRD Ref) | SA | MG | RG | HOD | FAC | EXC | ACC | LIB | WRD | STU | PAR |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Users, roles, config, master data (`FR-AUTH-06`, `FR-MST-01..05`) | ✔ | view | — | — | — | — | — | — | — | — | — |
| Dashboards (`FR-RPT-01`) | ✔ | ✔ | (adm) | (dept) | — | (exam) | (fees) | (lib) | (hst/trn) | (own) | (ward) |
| Approvals: concessions & leaves (`FR-FAC-03`, `FR-FEE-03`) | — | ✔ | — | (leave, dept) | — | — | — | — | — | — | — |
| Admissions (`FR-ADM-01..08`) | — | view | ✔ | — | — | — | — | — | — | — | — |
| Student records (`FR-STU-01/02/06`) | view | view | ✔ | (dept) | (alloc) | view (exam/elig) | view (dues) | — | view (alloc) | (own) | (ward) |
| Promotions (`FR-STU-03`) | view | view | ✔ | (dept) | — | — | — | — | — | — | — |
| Alumni / Certificates (`FR-STU-04/05`) | view | view | ✔ | — | — | — | — | — | — | (own download) | (ward download) |
| Profile update requests (`FR-POR-04`) | — | — | ✔ (approve) | — | — | — | — | — | — | (own request) | — |
| Faculty feedback (`FR-FAC-06`, Could-R1) | config | view (anon agg) | — | (dept anon agg) | (own anon agg) | — | — | — | — | (own submit) | — |
| Timetable (`FR-TT-01..04`) | config (periods/rooms) | view | view | ✔ (dept) | (own) | view | — | — | — | (own) | (ward) |
| Mark attendance (`FR-ATT-01/02`) | — | — | — | (approve edit, dept) | (alloc) | — | — | — | — | — | — |
| View attendance & condonations (`FR-ATT-03..05`) | ✔ | ✔ | ✔ | ✔ (dept, condone) | (alloc) | view (elig) | — | — | — | (own) | (ward) |
| Biometric / Staff attendance & Payroll export (`FR-ATT-06`, `FR-FAC-05`) | ✔ | view | ✔ | (dept view) | (own view) | — | view (payroll) | — | — | — | — |
| Enter / approve marks (`FR-EXM-04/05`) | — | — | — | (approve, dept) | (alloc enter) | (moderate) | — | — | — | — | — |
| Schedule exams, hall tickets, process/publish results (`FR-EXM-01..03/06/07`) | — | view | — | — | — | ✔ | — | — | — | — | — |
| View results & grade cards (`FR-EXM-07/08`) | ✔ | ✔ | ✔ | (dept) | (alloc) | ✔ | — | — | — | (own) | (ward) |
| Fee structures, demands, counter collection, refunds (`FR-FEE-01..08`) | — | view (approve refund/conc) | — | — | — | — | ✔ | — | — | — | — |
| Pay fees online (`FR-FEE-04`) | — | — | — | — | — | — | — | — | — | (own) | (ward) |
| Library (`FR-LIB-01..04`) | — | view | — | — | (opac/borrow) | — | — | ✔ | — | (own) | — |
| Hostel / Transport (`FR-HST-01..02`, `FR-TRN-01..02`) | config | view | — | — | — | — | view (dues) | — | ✔ | (own) | (ward) |
| Notices — publish (`FR-COM-01`) | ✔ | ✔ | ✔ | (dept) | — | (exam) | — | (library) | (hostel/trn) | view | view |
| Events calendar (`FR-COM-03`) | ✔ | ✔ | ✔ | (dept) | view | view | view | view | view | view | view |
| Grievances (`FR-COM-04`, Could-R1) | ✔ | view | ✔ | (dept) | — | — | — | — | — | (own raise/track) | (ward raise/track) |
| Reports & Regulatory Exports (`FR-RPT-02/03`) | ✔ | ✔ | ✔ | (dept) | (alloc) | (exam) | (fees/Tally) | (library) | (hostel/trn) | — | — |
| Audit log viewer (`FR-RPT-04`) | ✔ | ✔ | — | — | — | — | — | — | — | — | — |

---

## 4. Password Hashing, Rate Limiting & Web Protections

| Control | Decision & Specification | Baseline / Upgrade & Rationale |
|---|---|---|
| **Password Hashing** | **Standardized on `PBKDF2-HMAC-SHA256` (`>= 600,000` iterations)** with 128-bit (16-byte) CSPRNG per-user salt via native .NET 10 **`Rfc2898DeriveBytes.Pbkdf2`** and constant-time **`CryptographicOperations.FixedTimeEquals`**. Stored format: `PBKDF2-SHA256$600000$<base64-salt>$<base64-hash>`. **`BCrypt.Net-Next 4.2.0` (cost >= 12)** is documented as an approved compatible alternative for legacy hash migration. | `[Baseline: FR-AUTH-01]` + `[Production-Grade Upgrade]` Eliminates algorithm ambiguity, uses FIPS-validated native .NET crypto, and supports seamless iteration bumps. |
| **Password Policy** | Configurable via `InstitutionProfile.Settings`; default `>= 10` characters, uppercase + lowercase + digit + special symbol, common-password blocklist, and no reuse of last `5` password hashes. | `[Baseline: FR-AUTH-05]` |
| **Rate Limiting** | Auth endpoints (`/auth/login`, `/auth/verify-otp`, `/auth/forgot-password`): `5 / minute` per IP + username/challenge; public admissions: `10 / hour / IP`; global per-user limit (`API.md`). Use ASP.NET Core `RateLimiter` (`IMemoryCache` single-node, **`StackExchange.Redis 3.4.35`** distributed sliding window multi-node). | `[Baseline]` + `[Production-Grade Upgrade]` Prevents brute-force bypass across load-balanced API replicas. |
| **CORS** | **Disabled in `Production`** on `CMS.Api` (deny all cross-origin browser requests; `CMS.Web` → `CMS.Api` is server-to-server). In `Development`/`Staging`, `CMS_Cors__AllowedOrigins` permits local Swagger/Scalar test tooling only. | `[Production-Grade Upgrade]` Reconciled with server-to-server call model (`ARCHITECTURE.md` §3.1). |
| **CSRF** | `[ValidateAntiForgeryToken]` on all `CMS.Web` POST/PUT/DELETE actions paired with `SameSite=Lax` cookies. `CMS.Api` accepts JWT Bearer tokens (never cookies), eliminating browser CSRF at the API tier. | `[Baseline: §12]` |
| **XSS & Headers** | Razor auto-encoding (`@`), zero `@Html.Raw` on user-supplied data, strict `Content-Security-Policy` header, rich-text sanitization via **`HtmlSanitizer 11.0.74`**, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin`, `Strict-Transport-Security` (HSTS), and stripped `Server` header. | `[Baseline: §12]` + `[R2 Pinned]` |
| **TLS & SQL Injection** | TLS `1.2+` / `1.3` enforced; HTTPS redirection; **`Microsoft.Data.SqlClient 8.0.0`** with `CommandType.StoredProcedure` + typed `SqlParameter` only; zero dynamic SQL; `cms_app` has `EXECUTE`-only permissions. | `[Baseline: NFR-04, §12]` |
| **Broken Access Control** | Policy-based `[Authorize]` on every API endpoint + record-level ownership verification in SPs (`@RequestingUserId`, `@RequestingRole`) + automated horizontal/vertical IDOR tests (`TESTING.md`). | `[Baseline: §12]` |
| **File Uploads & Antivirus Scanning** | Whitelist extensions + MIME + magic-byte signature validation; size caps (`<= 2 MB` admissions/student docs, `<= 5 MB` notice attachments, `<= 512 KB` institution logo); random GUID filenames stored strictly outside IIS web root (`CMS_Storage__RootPath = D:\cms-files` or private `Azure.Storage.Blobs 12.30.2` container); served only via authorized API download endpoints. **`IAntivirusScanner` (`[Production-Grade Upgrade]`):** On-prem/cross-platform streams bytes to **ClamAV (`clamd`)** via **`nClam 9.0.0`** prior to persistence; Windows/Azure hosts may use **Microsoft Defender (`MpCmdRun.exe -Scan -ScanType 3 -DisableRemediation -File <path>`)** or **Microsoft Defender for Storage**. Infected uploads are quarantined/rejected with HTTP `422` (`FILE_MALWARE_DETECTED`). | `[Baseline: §12]` + `[Production-Grade Upgrade]` |
| **Webhooks** | Raw-body HMAC-SHA256 signature verification, timestamp replay-window check (`<= 5 min`), `CMS.PaymentWebhookEvents` unique `(Provider, EventKey)` deduplication, and optional gateway IP allow-listing. | `[Baseline]` + `[Production-Grade Upgrade]` |
| **Error Handling & Session Timeout** | RFC 7807 `ProblemDetails` with `traceId` only (zero stack traces); `CMS.Web` idle timeout `30 min` (`CMS_AuthCookie__IdleMinutes`); absolute 7-day refresh expiry; logout-all (`FR-AUTH-08`). | `[Baseline]` |

---

## 5. Input Validation & Output Encoding

- **Defense-in-Depth Validation Pipeline:** Client UX validation (`jquery-validation 1.22.1` + `Microsoft.jQuery.Unobtrusive.Validation 4.0.0`) → MVC model state binding → **Authoritative server-side `FluentValidation 12.2.0`** in `CMS.Business` → SQL Server `CHECK` / `FOREIGN KEY` / `UNIQUE` constraints.
- **Validation Rules:** Strict type, length, range, format, and allow-list enforcement; reject invalid input rather than silently mutating; normalize Unicode and trim whitespace; enforce allow-listed `sortBy` columns on every paged SP/endpoint.
- **Output & Export Escaping:** Context-aware Razor and `System.Text.Json` encoding. Excel exports (`ClosedXML 0.105.1`) neutralize spreadsheet formula-injection prefixes (`=`, `+`, `-`, `@`, `\t`, `\r`) at cell start.
- **Bulk Imports (`FR-MST-05`, `FR-EXM-04`):** Validate every row before commit; return row-level validation error reports with zero partial silent corruption.

---

## 6. Secrets Management, Key Vault & Always Encrypted Scope

- **Secrets Storage (`[Baseline: §12]` + `[Production-Grade Upgrade]`):** Database connection strings, JWT signing keys, SMTP/SMS credentials, and payment gateway/webhook secrets reside in **Azure Key Vault** (**`Azure.Security.KeyVault.Secrets 4.12.0`**, **`Azure.Identity 1.21.0`**, **`Azure.Extensions.AspNetCore.Configuration.Secrets 1.5.2`**) or DPAPI/IIS encrypted configuration — never committed to Git.
- **Local Development:** Use `dotnet user-secrets` (`CMS.Api`) and local encrypted/untracked `Web.config` overrides (`CMS.Web`); `.env.example` holds variable names only; `.gitignore` blocks `.env`, `*.pfx`, and `appsettings.*.local.json`.
- **Key Rotation:** Separate secrets per environment (`DEV`, `QA`, `UAT`, `PROD`). Rotate JWT signing keys (`CMS_Jwt__SigningKey` + `CMS_Jwt__SecondarySigningKey` via `kid` header) and gateway secrets at least annually and immediately upon suspected compromise.
- **Database Encryption Scope (`[Production-Grade Upgrade]`):**
  - **TDE (Transparent Data Encryption)** protects the entire SQL Server database, backups, and `tempdb` at rest.
  - **Always Encrypted** is strictly scoped to **non-searchable high-sensitivity identifiers** (`Students.NationalIdEncrypted`, `Payments.RefundBankAccountEncrypted` if collected) using Column Encryption Keys in Azure Key Vault or Windows Certificate Store.
  - **Explicitly Excluded from Always Encrypted:** `FirstName`, `LastName`, `Email`, `Mobile`, `EnrolmentNo`, and `ApplicationNo` MUST remain queryable via `LIKE`/prefix/index seeks in stored procedures and are protected by TDE + TLS + RBAC/SP scoping.
- **CI Secret Scanning:** Enforce `gitleaks` on every PR; redact secrets from all CI/runtime logs.

---

## 7. Privacy & Logging (India DPDP Act 2023 — `NFR-05`, `NFR-10`)

- **Consent & Purpose Limitation:** Capture explicit consent timestamp (`Applications.ConsentGivenOn`, `Students.ConsentGivenOn`) during public application and student enrolment (`FR-ADM-01`). Collect only data necessary for academic and statutory operations; maintain a documented Data Principal access, correction (`FR-POR-04`), and post-statutory-retention erasure process.
- **Log Masking (`Serilog 4.4.1` / `NLog 6.2.2`):** Mask PII (email, mobile, Aadhaar/national ID, bank accounts) and never log passwords, JWTs, refresh tokens, or 2FA OTPs.
- **Security Telemetry & 7-Year Retention (`NFR-10`):** Log authentication successes/failures, account lockouts, 2FA OTP failures, permission denials (`403`), refresh-token reuse detections, malware upload rejections, and invalid webhook signatures with `X-Correlation-Id` / `traceId`. Retain insert-only `CMS.AuditLog` for **7 years** (`DATABASE.md` §11.3).

---

## 8. Pre-Launch Security Checklist (Go-Live Gate)

- [ ] Passwords hashed with `PBKDF2-HMAC-SHA256` (`>= 600,000` iterations) + per-user salt (`Rfc2898DeriveBytes.Pbkdf2`); password policy and 5-attempt `423 Locked` lockout verified.
- [ ] JWT lifetime (`15–30 min`), `iss`/`aud`, pinned algorithm, compact claims (no bloated `perm` array), and `SecurityStamp` near-instant revocation verified.
- [ ] Refresh-token rotation, `TokenFamilyId` reuse revocation, and `CMS.Web` per-session `SemaphoreSlim`/Redis silent refresh lock load-tested.
- [ ] Tokens stored exclusively in `HttpOnly`, `Secure`, `SameSite=Lax` cookies in `CMS.Web`; payment gateway return redirect preserves authenticated session; zero tokens in `localStorage` or URLs.
- [ ] 2FA OTP (`UserOtps`: `MaxAttempts = 5`, `5-min` TTL, `60-sec` resend cooldown) enforced for `SA`, `ACC`, `EXC` (`FR-AUTH-07`).
- [ ] Every API endpoint enforces authorization policy + SP record-level scoping; horizontal/vertical IDOR tests pass across all 11 roles.
- [ ] Zero dynamic/inline SQL; `cms_app` holds `EXECUTE`-only permission verified by negative table-access test.
- [ ] `[ValidateAntiForgeryToken]` on all MVC POST/PUT/DELETE actions; CSP, HSTS, `X-Frame-Options: DENY`, `nosniff`, and `HtmlSanitizer 11.0.74` verified.
- [ ] File upload whitelist, magic-byte validation, size caps, **`nClam 9.0.0` / Defender AV scan**, and out-of-web-root storage (`D:\cms-files` / private Azure Blob) verified.
- [ ] Payment webhook HMAC-SHA256 signature, `<= 5 min` replay window, `PaymentWebhookEvents` dedupe, and `IdempotencyKeys` verified.
- [ ] Rate limiting (`5/min` auth, `10/hr` public admissions) verified; CORS disabled in `Production` on `CMS.Api`; Swagger/Scalar disabled in `Production`.
- [ ] Secrets stored in Azure Key Vault / DPAPI config only; `gitleaks` CI scan clean; dev keys rotated prior to go-live.
- [ ] TDE enabled; scoped Always Encrypted verified; encrypted backups + restore drill passed (`RPO <= 1 h`, `RTO <= 4 h`).
- [ ] PII/secrets masked in Serilog/NLog; 7-year partitioned `AuditLog` capturing all CUD/Approve/Lock/Publish/Export actions.
- [ ] NuGet/npm vulnerability scan clean (zero Critical/High); **`OWASP ZAP 2.17.1`** CI scan clean; **independent VAPT** signed off with zero open Critical/High findings.
- [ ] DPDP Act 2023 consent (`ConsentGivenOn`) and data-retention procedures documented; bootstrap `admin` temporary password rotated/removed in `Production`.
