# CMS — REST API Specification (v1)

**Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (§7, §8, §9.2, §10.2, §11)  
**Cross-References:** `PRD.md`, `FEATURES.md`, `ARCHITECTURE.md`, `DATABASE.md`, `AUTH_SECURITY.md`, `INTEGRATIONS.md`  
**Status:** Release 1.0 Design Baseline (M2 Sign-off Ready)

> **Baseline vs. Upgrade Labeling (`R1`):** Requirements directly mandated by `CMS-PRD-BRD-001` v1.0 are tagged **`[Baseline: CMS-PRD-BRD-001 v1.0]`** (with FR/NFR/section references). Recommended production enhancements beyond the PDF baseline are explicitly tagged **`[Production-Grade Upgrade]`**. Where any conflict existed in earlier drafts, `CMS-PRD-BRD-001` v1.0 takes precedence.
>
> **Runtime & Package Baseline (`R2`):** `CMS.Api` targets **`.NET 10.0.15 LTS`** (`net10.0`, SDK `10.0.404`, supported until `14-Nov-2028`) — a **`[Production-Grade Upgrade]`** replacing the `[Baseline: CMS-PRD-BRD-001 v1.0]` `.NET 8 LTS` target (which reached End of Support on `10-Nov-2026`). API documentation and validation use `Swashbuckle.AspNetCore 11.0.1`, `Microsoft.AspNetCore.OpenApi 10.0.15`, `Scalar.AspNetCore 2.16.20` (non-production only), `FluentValidation 12.2.0`, `Microsoft.AspNetCore.Authentication.JwtBearer 10.0.15`, `Microsoft.IdentityModel.Tokens 8.23.0`, and `HtmlSanitizer 11.0.74`.

---

## 1. Conventions & Cross-Cutting Contracts

- **Base URL `[Baseline: CMS-PRD-BRD-001 §11.1]`:** `https://api.college.edu/api/v1/` (college domain configurable per deployment) — resource-oriented, plural nouns, kebab-case paths, JSON `camelCase` properties.
- **HTTP Verbs `[Baseline: CMS-PRD-BRD-001 §11.1]`:** `GET` (read) · `POST` (create / state-changing action) · `PUT` (full update) · `PATCH` (partial update / workflow transition) · `DELETE` (soft delete via `isDeleted = 1`, except session revocation).
- **Authentication & Content Types `[Baseline: CMS-PRD-BRD-001 §11.1]`:**
  - `Authorization: Bearer <jwt>` for authenticated users; role and permission policies enforced on every endpoint, plus record-level ownership checks (e.g., `Student` self-only, `Parent` linked wards only, `HOD` own department, `Faculty` allocated sections/subjects).
  - `X-Application-Token: <applicationToken>` (or `Authorization: Bearer <applicationToken>`) for short-lived applicant self-service calls (`FR-ADM-02`, `FR-ADM-03`) prior to student account creation.
  - `Content-Type: application/json` for JSON payloads; `multipart/form-data` for document/Excel uploads.
- **Common Headers:**
  - `X-Correlation-Id` (optional inbound W3C/GUID trace ID; always echoed outbound).
  - `Idempotency-Key` (`<uuid-v4>`, **mandatory** on payment and refund initiation POSTs per `CMS-PRD-BRD-001 §11.1`).
  - `If-Match` (`"<base64-rowVersion>"`, **`[Production-Grade Upgrade]`** optional/supported on high-contention `PUT`/`PATCH` mutations).
  - `Prefer: respond-async` (**`[Production-Grade Upgrade]`** optional on heavy export/batch operations).
  - `Accept-Language` (reserved for `NFR-12` multi-language readiness; default `en-IN`).
- **API Versioning `[Baseline: CMS-PRD-BRD-001 §11.1]`:** URL segment (`/api/v1`). Breaking changes increment the major version (`/api/v2`); prior major version remains supported for at least 1 academic term with RFC 8594 `Deprecation` and `Sunset` response headers. Additive response fields are non-breaking.
- **Interactive API Docs `[Baseline: CMS-PRD-BRD-001 §11.1]`:** Swagger UI (`Swashbuckle.AspNetCore 11.0.1`) and OpenAPI/Scalar (`Microsoft.AspNetCore.OpenApi 10.0.15` + `Scalar.AspNetCore 2.16.20`) are enabled **only** in `DEV` and `QA/SIT` (`!app.Environment.IsProduction()`).

### 1.1 Standard Response Envelope vs. RFC 7807 ProblemDetails

`CMS-PRD-BRD-001 §11.1` mandates both a standard `{ success, message, data, errors[], traceId }` envelope and RFC 7807 ProblemDetails from the global exception middleware. `CMS.Api` enforces a clean two-tier contract:

1. **Standard Envelope (`application/json` — `2xx` successes and handled `4xx` domain/validation responses):**

```json
{
  "success": true,
  "message": "OK",
  "data": {},
  "errors": [],
  "traceId": "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"
}
```

```json
{
  "success": false,
  "message": "Validation failed",
  "data": null,
  "errors": [
    {
      "field": "marksObtained",
      "code": "MAX_EXCEEDED",
      "message": "Must be <= 50"
    }
  ],
  "traceId": "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"
}
```

2. **Global Exception & Infrastructure Middleware (`application/problem+json` — RFC 7807 `[Baseline: CMS-PRD-BRD-001 §11.1]`):**
   - Unhandled `500` exceptions and framework-level rejections prior to controller execution (`401`, `403`, `415`) are serialized by ASP.NET Core `IExceptionHandler` / `UseExceptionHandler` as **RFC 7807 `ProblemDetails`** (`type`, `title`, `status`, `detail`, `instance`) **with mandatory extension members** `traceId`, `success: false`, and `errors: []`:

```json
{
  "type": "https://api.college.edu/errors/internal-server-error",
  "title": "An unexpected error occurred",
  "status": 500,
  "detail": "Contact support with the traceId.",
  "instance": "/api/v1/fees/payments",
  "success": false,
  "errors": [],
  "traceId": "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"
}
```

   - `CMS.Web`'s `ApiClient` parses both `application/json` envelopes and `application/problem+json` responses consistently using `traceId` for support diagnostics.

### 1.2 Canonical HTTP Status Codes

| Status | Meaning | Tag | Contract Notes |
|---|---|---|---|
| `200` | OK | `[Baseline]` | Standard read, update, or action success |
| `201` | Created | `[Baseline]` | Resource created; includes `Location` header |
| `202` | Accepted | `[Production-Grade Upgrade]` | Heavy batch/export job queued; includes `Location: /api/v1/jobs/{jobId}` |
| `204` | No Content | `[Baseline]` | Soft delete or read-acknowledgment with empty body |
| `400` | Bad Request | `[Baseline]` | Schema/type validation failure or missing `Idempotency-Key` |
| `401` | Unauthenticated | `[Baseline]` | Missing, malformed, expired, or invalid JWT / signature / OTP |
| `403` | Forbidden | `[Baseline]` | Valid identity lacks role, permission, or record-level ownership |
| `404` | Not Found | `[Baseline]` | Target ID does not exist or is soft-deleted (`isDeleted = 1`) |
| `409` | Conflict | `[Baseline]` | Duplicate key, timetable clash, invalid state transition, idempotency payload/in-flight conflict, or optimistic concurrency mismatch |
| `410` | Gone | `[Production-Grade Upgrade]` | Expired single-use OTP / challenge token (`OTP_EXPIRED`) |
| `412` | Precondition Failed | `[Production-Grade Upgrade]` | `If-Match` ETag header does not match current SQL `ROWVERSION` |
| `422` | Unprocessable Entity | `[Baseline]` | Business rule violation (e.g., borrow limit, insufficient leave balance, marks unlocked, malware detected) |
| `423` | Locked | `[Baseline: FR-AUTH-05]` | Canonical account lockout code (`ACCOUNT_LOCKED`) after 5 failed logins; returns `lockedUntil` in `data` |
| `429` | Too Many Requests | `[Baseline]` | Rate limit or resend cooldown exceeded; includes `Retry-After` header |
| `500` | Internal Server Error | `[Baseline]` | Unexpected failure; RFC 7807 `ProblemDetails` with `traceId` only (never stack traces) |

### 1.3 Canonical Idempotency Contract (`[Baseline §11.1]` + `[Production-Grade Upgrade]`)

Applies to `POST /api/v1/fees/payments`, `POST /api/v1/fees/payments/online/initiate`, `POST /api/v1/admissions/applications/{id}/payment`, and `POST /api/v1/fees/refunds`:

1. Client MUST supply `Idempotency-Key: <uuid-v4>` (missing header → `400 IDEMPOTENCY_KEY_REQUIRED`).
2. Server computes `RequestHash = SHA-256(HTTPMethod + Route + UserId + CanonicalJsonBody)` and queries `IdempotencyKeys` (`DATABASE.md`):
   - **New key:** Inserts `InProgress` lock row → executes stored procedure → persists `StatusCode` and `ResponseJson` → returns `201` / `200`.
   - **Matching key + identical `RequestHash` + `Completed`:** Returns the **exact cached original `200` or `201` response** with header `X-Idempotency-Replayed: true` (**never** HTTP `409`).
   - **Matching key + different `RequestHash`:** Returns **`409 Conflict`** with code `IDEMPOTENCY_KEY_REUSED_WITH_DIFFERENT_PAYLOAD`.
   - **Matching key + `InProgress` (concurrent duplicate request in flight):** Returns **`409 Conflict`** with code `IDEMPOTENCY_REQUEST_IN_PROGRESS` and `Retry-After: 2`.

### 1.4 Optimistic Concurrency (`ETag` / `RowVersion`) `[Production-Grade Upgrade]`

- High-contention mutable resources (`StudentFeeDemands`, `Marks`, `BookCopies`, `HostelRooms`, `Applications`) return `rowVersion` (Base64-encoded SQL `ROWVERSION`) in `GET` payloads and an `ETag: "<base64>"` response header.
- `PUT` / `PATCH` accepts either `If-Match: "<base64>"` header or `rowVersion` body property. The stored procedure checks `WHERE RowVersion = @RowVersion`; `0` affected rows returns `412 Precondition Failed` (when `If-Match` is supplied) or `409 Conflict` (`CONCURRENCY_CONFLICT`).

### 1.5 Async Long-Running Jobs (`202 Accepted`) `[Production-Grade Upgrade]`

- Heavy operations (`POST /students/promotions/execute` > 500 students, `POST /admissions/merit-lists`, `POST /exams/{examId}/results/process`, `POST /masters/{resource}/import` > 1,000 rows, or `GET /reports/{reportCode}` when `Prefer: respond-async` is sent) may execute asynchronously via the background worker (`ARCHITECTURE.md`, `INTEGRATIONS.md`) and return **`202 Accepted`** with `Location: /api/v1/jobs/{jobId}`:

```json
{
  "success": true,
  "message": "Job queued",
  "data": { "jobId": "job_01JEC9K2...", "status": "Queued", "pollAfterSeconds": 3 },
  "errors": [],
  "traceId": "..."
}
```

### 1.6 Pagination, Filtering, Sorting `[Baseline: CMS-PRD-BRD-001 §9.5, §11.1]`

Query parameters: `?pageNo=1&pageSize=20&sortBy=name&sortDir=asc&search=...` plus module-specific filters. `pageSize` is capped at `100` (default `20`). Paging, sorting, and filtering run inside stored procedures (`OFFSET/FETCH`), and `sortBy` is strictly whitelisted per resource to prevent dynamic SQL.

```json
{
  "success": true,
  "message": "OK",
  "data": {
    "items": [],
    "pageNo": 1,
    "pageSize": 20,
    "totalCount": 134
  },
  "errors": [],
  "traceId": "..."
}
```

### 1.7 Rate Limits `[Baseline: CMS-PRD-BRD-001 §11.1]` + `[Production-Grade Upgrade]`

| Scope | Limit | Key / Notes |
|---|---|---|
| `/auth/login`, `/auth/forgot-password`, `/auth/reset-password`, `/auth/verify-otp`, `/auth/resend-otp` | `5 / minute` | Client IP + normalized `userName` (plus 60s OTP resend cooldown) |
| Public `POST /admissions/applications`, `GET /admissions/applications/track` | `10 / hour` | Client IP |
| Authenticated standard endpoints | `300 / minute` | `UserId` (sliding window; Redis-backed in multi-node `PROD`) |
| Report & bulk export endpoints (`/reports/*`, `/fees/export/tally`) | `10 / minute` | `UserId` |
| Payment gateway webhook (`POST /fees/payments/webhook`) | `600 / minute` | Allow-listed gateway IPs + raw-body HMAC signature |

Exceeded rate limits return `429 Too Many Requests` with `Retry-After` (seconds).

### 1.8 Standardized Error Code Catalog `[Production-Grade Upgrade]`

| Code | Typical HTTP | Meaning |
|---|---|---|
| `VALIDATION_ERROR` | `400` | Input schema, type, or regex failure |
| `INVALID_CREDENTIALS` | `401` | Bad username/password (uniform non-enumerating message) |
| `ACCOUNT_LOCKED` | `423` | Account locked after 5 failed login attempts |
| `PASSWORD_CHANGE_REQUIRED` | `403` | Must call `/auth/change-password` before accessing other endpoints |
| `OTP_INVALID` | `401` | Incorrect 2FA/reset OTP (invalidated after 5 failed attempts) |
| `OTP_EXPIRED` | `410` / `422` | OTP challenge expired (> 5 min) or max resends (3) reached |
| `OTP_RESEND_LIMIT_EXCEEDED` | `422` / `429` | Cooldown active or max 3 resends exhausted |
| `TOKEN_REUSE_DETECTED` | `401` | Refresh token replay detected; entire `TokenFamilyId` revoked |
| `FORBIDDEN_SCOPE` | `403` | Role lacks permission or record-level ownership check failed |
| `DUPLICATE_RESOURCE` | `409` | Uniqueness constraint violation (code, email, enrolment, duplicate allocation) |
| `TIMETABLE_CLASH` | `409` | Faculty, room, or section double-booked in same period |
| `INVALID_STATE_TRANSITION` | `409` | Disallowed workflow transition (e.g., `PaymentPending -> Verified`) |
| `EDIT_WINDOW_EXPIRED` | `422` | Attendance edit outside configured window; requires HOD edit request |
| `MAX_EXCEEDED` | `400` | Marks exceed subject maximum or file/quantity cap exceeded |
| `MARKS_LOCKED` | `409` | Marks already locked/approved; modification requires revaluation flow |
| `NOT_ELIGIBLE` | `422` | Hall ticket or promotion eligibility rule failed (attendance/dues/arrears) |
| `INSUFFICIENT_BALANCE` | `422` | Insufficient leave balance or refundable fee balance |
| `BORROW_LIMIT_EXCEEDED` | `422` | Library member active issue cap reached |
| `CONCURRENCY_CONFLICT` | `409` / `412` | Stale `RowVersion` / `ETag` mismatch |
| `IDEMPOTENCY_KEY_REQUIRED` | `400` | Missing `Idempotency-Key` header on payment/refund POST |
| `IDEMPOTENCY_KEY_REUSED_WITH_DIFFERENT_PAYLOAD` | `409` | Same `Idempotency-Key` sent with modified payload |
| `IDEMPOTENCY_REQUEST_IN_PROGRESS` | `409` | Concurrent duplicate request with same `Idempotency-Key` still running |
| `FILE_TOO_LARGE` | `400` | Upload exceeds per-type byte limit |
| `UNSUPPORTED_MEDIA_TYPE` | `400` / `415` | Disallowed extension, MIME type, or magic-byte signature |
| `MALWARE_DETECTED` | `422` | `IMalwareScanner` flagged uploaded file |

---

## 2. Endpoints by Module

**Role Codes:** **SA** Super Admin · **MG** Management / Principal · **RG** Registrar / Admin Staff · **HOD** Head of Department · **FAC** Faculty · **EXC** Exam Controller · **ACC** Accountant · **LIB** Librarian · **WRD** Hostel / Transport Warden · **STU** Student · **PAR** Parent / Guardian · **PUB** Public (unauthenticated) · **APP_TOK** Applicant (`X-Application-Token`) · **GW** Payment Gateway (HMAC verified) · **Auth** Any authenticated user.

### 2.0 Baseline 17 Endpoints Cross-Reference (`[Baseline: CMS-PRD-BRD-001 §11.2]`)

All 17 baseline endpoints from `CMS-PRD-BRD-001 §11.2` are preserved verbatim below and detailed in §§2.1–2.14:

| # | Method | Exact Endpoint (`CMS-PRD-BRD-001 §11.2`) | Section |
|---|---|---|---|
| 1 | `POST` | `/auth/login` | §2.1 |
| 2 | `POST` | `/auth/refresh-token` | §2.1 |
| 3 | `GET` | `/students?search=&programId=` | §2.4 |
| 4 | `GET` | `/students/{id}` | §2.4 |
| 5 | `POST` | `/admissions/applications` | §2.3 |
| 6 | `PATCH` | `/admissions/applications/{id}/status` | §2.3 |
| 7 | `POST` | `/attendance/sessions` | §2.7 |
| 8 | `GET` | `/attendance/students/{id}/summary` | §2.7 |
| 9 | `POST` | `/exams/{examId}/marks` | §2.8 |
| 10 | `POST` | `/exams/{examId}/results/process` | §2.8 |
| 11 | `GET` | `/students/{id}/results` | §2.8 |
| 12 | `GET` | `/fees/students/{id}/dues` | §2.9 |
| 13 | `POST` | `/fees/payments` | §2.9 |
| 14 | `POST` | `/fees/payments/webhook` | §2.9 |
| 15 | `POST` | `/library/issues` | §2.10 |
| 16 | `POST` | `/notices` | §2.12 |
| 17 | `GET` | `/reports/dashboard` | §2.14 |

---

### 2.1 Auth & User Management (`FR-AUTH-01`..`08`)

**Tables (`DATABASE.md`):** `Users`, `Roles`, `Permissions`, `UserRoles`, `RolePermissions`, `RefreshTokens`, `LoginAudit`, `PasswordResetTokens`, `UserOtps`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `POST` | `/auth/login` | Authenticate credentials; returns JWT + refresh token OR 2FA OTP challenge | `PUB` | `FR-AUTH-01, 02, 05, 07` |
| `POST` | `/auth/verify-otp` | Verify 6-digit 2FA OTP for `challengeToken` (max 5 attempts); returns JWT + refresh token | `PUB` (`challengeToken`) | `FR-AUTH-07` |
| `POST` | `/auth/resend-otp` | Resend 2FA OTP for active `challengeToken` (60s cooldown, max 3 resends) | `PUB` (`challengeToken`) | `FR-AUTH-07` |
| `POST` | `/auth/refresh-token` | Rotate opaque refresh token; replay revokes entire `TokenFamilyId` | `Auth` (refresh body) | `FR-AUTH-02` |
| `POST` | `/auth/logout` | Revoke current refresh token (`?all=true` revokes all active user sessions) | `Auth` | `FR-AUTH-02, 08` |
| `GET` | `/auth/me` | Current user profile, roles, effective `permissions[]`, `mustChangePassword`, parent `wards[]` | `Auth` | `FR-AUTH-02, 03` |
| `POST` | `/auth/forgot-password` | Initiate reset OTP/link via email (uniform `200` response prevents enumeration) | `PUB` | `FR-AUTH-04` |
| `POST` | `/auth/reset-password` | Complete reset with single-use hashed token/OTP | `PUB` | `FR-AUTH-04` |
| `POST` | `/auth/change-password` | Change password (mandatory on first login when `mustChangePassword=true`) | `Auth` | `FR-AUTH-04` |
| `GET` | `/users` | Paged user list (`?search=&roleId=&isActive=&isLocked=`) | `SA` | `FR-AUTH-06` |
| `GET` | `/users/{id}` | Get user detail and assigned roles | `SA` | `FR-AUTH-06` |
| `POST` | `/users` | Create user and assign roles (sets `MustChangePassword=1`) | `SA` | `FR-AUTH-06` |
| `PUT` | `/users/{id}` | Update user profile and role assignments | `SA` | `FR-AUTH-06` |
| `PATCH` | `/users/{id}/status` | Activate/deactivate user (deactivation immediately revokes all refresh tokens & bumps `SecurityStamp`) | `SA` | `FR-AUTH-06` |
| `POST` | `/users/{id}/unlock` | Admin unlock locked account (resets `FailedLoginCount=0`, `LockedUntil=NULL`) | `SA` | `FR-AUTH-05, 06` |
| `POST` | `/users/{id}/reset-password` | Admin force password reset (sets `MustChangePassword=1`) | `SA` | `FR-AUTH-06` |
| `GET` | `/roles` | List roles and permission definitions | `SA` | `FR-AUTH-03` |
| `PUT` | `/roles/{id}/permissions` | Update role permission matrix | `SA` | `FR-AUTH-03` |
| `GET` | `/users/{id}/login-history` | Paged `LoginAudit` history | `SA`, `self` | `FR-AUTH-08` |
| `GET` | `/users/{id}/sessions` | List active `RefreshTokens` sessions (device, IP, issued/expiry) | `SA`, `self` | `FR-AUTH-08` |
| `DELETE` | `/users/{id}/sessions/{sessionId}` | Revoke a specific active session | `SA`, `self` | `FR-AUTH-08` |

#### `POST /auth/login` Contracts

Request:
```json
{ "userName": "faculty01", "password": "ExamplePassword#2026" }
```

`200 OK` (Standard user, or 2FA not required for role):
```json
{
  "success": true,
  "message": "OK",
  "data": {
    "requiresTwoFactor": false,
    "accessToken": "eyJhbGciOiJSUzI1NiIs...",
    "expiresIn": 1200,
    "refreshToken": "r1_opaque_token...",
    "mustChangePassword": false,
    "user": {
      "userId": 12,
      "userName": "faculty01",
      "name": "Dr. Anita",
      "roles": ["Faculty"],
      "permissions": ["attendance.mark", "marks.enter"],
      "linkedEntityType": "Employee",
      "linkedEntityId": 45
    }
  },
  "errors": [],
  "traceId": "00-..."
}
```
> *JWT Claim Design (`AUTH_SECURITY.md`):* `permissions[]` is returned in `/auth/login` and `/auth/me` JSON payloads for `CMS.Web` menu caching and is **not** embedded into the JWT (`perm` claims omitted from JWT to prevent 4 KB cookie bloat). The JWT carries compact `sub`, `role` IDs, `security_stamp`, `jti`, `exp`, `iss`, and `aud`; `CMS.Api` resolves effective permissions from its cached server-side policy map.

`200 OK` (2FA Challenge Required — `Super Admin`, `Accountant`, `Exam Controller` per `FR-AUTH-07`):
```json
{
  "success": true,
  "message": "OTP verification required",
  "data": {
    "requiresTwoFactor": true,
    "challengeToken": "otp_ch_8f91c2a0...",
    "expiresInSeconds": 300,
    "deliveryChannel": "Email",
    "maskedDestination": "a***@college.edu"
  },
  "errors": [],
  "traceId": "00-..."
}
```

- **Login Errors:** `400` (`VALIDATION_ERROR`) · `401` (`INVALID_CREDENTIALS` — uniform message) · **`423 Locked`** (`ACCOUNT_LOCKED`, returns `{ "lockedUntil": "2026-12-02T07:05:00Z" }` in `data` after 5 consecutive failures per `FR-AUTH-05`) · `429` (`Retry-After`).

#### `POST /auth/verify-otp` & `POST /auth/resend-otp` Contracts (`FR-AUTH-07`)

- `POST /auth/verify-otp` request: `{ "challengeToken": "otp_ch_8f91c2a0...", "otp": "482910" }`
  - `200 OK`: returns identical token + `user` payload as standard login (`requiresTwoFactor: false`).
  - Errors: `400` (`VALIDATION_ERROR`) · `401` (`OTP_INVALID` — enforces **`MaxAttempts = 5`** in `UserOtps`; 5th failure invalidates challenge) · `410` / `422` (`OTP_EXPIRED`) · `429` rate limit.
- `POST /auth/resend-otp` request: `{ "challengeToken": "otp_ch_8f91c2a0..." }`
  - `200 OK`: `{ "challengeToken": "otp_ch_9a14d5...", "expiresInSeconds": 300, "retryAfterSeconds": 60 }`
  - Errors: `422` (`OTP_EXPIRED` or `OTP_RESEND_LIMIT_EXCEEDED` after max 3 resends) · `429` (`Retry-After: 60` during cooldown).

#### `POST /auth/refresh-token` Contract (`FR-AUTH-02`)

- Request: `{ "refreshToken": "r1_opaque_token..." }` → `200 OK` returns rotated `accessToken` + new `refreshToken` (previous token marked revoked).
- Replay of an already-revoked token returns `401` (`TOKEN_REUSE_DETECTED`) and revokes every token in that `TokenFamilyId` chain.

---

### 2.2 Master Data & Configuration (`FR-MST-01`..`05`)

**Tables (`DATABASE.md`):** `AcademicYears`, `Semesters`, `Departments`, `Programs`, `Courses`, `Sections`, `Batches`, `GradeSchemes`, `GradeSchemeDetails`, `FeeHeads`, `Holidays`, `InstitutionProfile`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET / POST / PUT / DELETE` | `/academic-years`, `/academic-years/{id}` | Manage academic years | `SA` write, `Auth` read | `FR-MST-01` |
| `PATCH` | `/academic-years/{id}/activate` | Set active academic year (atomically deactivates previous active year) | `SA` | `FR-MST-01` |
| `GET / POST / PUT / DELETE` | `/semesters`, `/semesters/{id}` | Manage semesters / terms | `SA` write, `Auth` read | `FR-MST-01` |
| `GET / POST / PUT / DELETE` | `/departments`, `/departments/{id}` | Manage academic departments | `SA` write, `Auth` read | `FR-MST-02` |
| `GET / POST / PUT / DELETE` | `/programs`, `/programs/{id}` | Manage UG/PG programs | `SA` write, `Auth` read | `FR-MST-02` |
| `GET / POST / PUT / DELETE` | `/courses`, `/courses/{id}` | Manage courses/subjects (credits, `Theory|Practical|Project|Elective`) | `SA` write, `Auth` read | `FR-MST-02` |
| `GET / POST / PUT / DELETE` | `/sections`, `/sections/{id}` | Manage class sections | `SA` write, `Auth` read | `FR-MST-02` |
| `GET / POST / PUT / DELETE` | `/batches`, `/batches/{id}` | Manage admission batches | `SA` write, `Auth` read | `FR-MST-02` |
| `GET / POST / PUT / DELETE` | `/grade-schemes`, `/grade-schemes/{id}` | Manage grading schemes & pass rules | `SA`, `EXC` write; `Auth` read | `FR-MST-03` |
| `GET / POST / PUT / DELETE` | `/grade-schemes/{id}/details`, `/grade-schemes/{id}/details/{detailId}` | Manage grade bands, grade points, min/max % | `SA`, `EXC` write; `Auth` read | `FR-MST-03` |
| `GET / POST / PUT / DELETE` | `/fee-heads`, `/fee-heads/{id}` | Manage fee head catalog (Tuition, Exam, Hostel, Transport, Library, Misc.) | `SA`, `ACC` write; `Auth` read | `FR-MST-04` |
| `GET / POST / PUT / DELETE` | `/holidays`, `/holidays/{id}` | Manage academic/public holidays calendar | `SA` write, `Auth` read | `FR-MST-04` |
| `GET / PUT` | `/institution-profile` | View/update institution branding, logo path, theme CSS overrides (WCAG validated), locale settings JSON | `SA` write, `PUB`/`Auth` read | `FR-MST-04` |
| `GET` | `/masters/{resource}/import-template` | Download `.xlsx` template (`ClosedXML`) with headers, sample row, validation notes (`departments\|programs\|courses\|sections\|batches\|holidays\|fee-heads`) | `SA` | `FR-MST-05` |
| `POST` | `/masters/{resource}/import` | Bulk import `.xlsx` (`<= 10 MB`); validates all rows before atomic commit; returns row-level error report (`202` if > 1,000 rows) | `SA` | `FR-MST-05` |

Example `POST /programs`:
```json
{ "departmentId": 1, "code": "BTECH-CSE", "name": "B.Tech CSE", "level": "UG", "durationSemesters": 8, "gradeSchemeId": 1 }
```
Response: `201 Created` `{ "success": true, "message": "Program created", "data": { "programId": 5 }, "errors": [], "traceId": "..." }` · Errors: `409 DUPLICATE_RESOURCE` · `400 VALIDATION_ERROR`.

Example `POST /masters/{resource}/import` (`?strict=true`):
```json
{
  "success": true,
  "message": "Import validated",
  "data": {
    "totalRows": 120,
    "validRows": 118,
    "insertedRows": 0,
    "updatedRows": 0,
    "errorCount": 2,
    "errors": [
      { "rowNumber": 14, "column": "DepartmentCode", "code": "VALIDATION_ERROR", "message": "Unknown department code 'BIO'" }
    ],
    "errorReportToken": "imp_err_7c21..."
  },
  "errors": [],
  "traceId": "..."
}
```
When `strict=true` and `errorCount > 0`, returns `422 Unprocessable Entity` with zero partial writes; when `errorCount == 0`, commits all rows atomically and populates `insertedRows`/`updatedRows`.

---

### 2.3 Admissions (`FR-ADM-01`..`08`)

**Tables (`DATABASE.md`):** `Applications`, `ApplicationDocuments`, `ApplicationStatusHistory`, `MeritLists`, `Quotas`, `Payments`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `POST` | `/admissions/applications` | Submit public application; validates DPDP consent; generates `ApplicationNo` immediately in `PaymentPending` + returns `applicationToken` | `PUB` | `FR-ADM-01, 03` |
| `POST` | `/admissions/applications/{id}/documents` | Upload applicant document (PDF/JPG/PNG `<= 2 MB`, magic-byte + AV scan) | `APP_TOK`, `RG` | `FR-ADM-02` |
| `GET` | `/admissions/applications/{id}/documents/{docId}` | Download/stream applicant document via authorized API endpoint | `APP_TOK`, `RG`, `MG` | `FR-ADM-02` |
| `POST` | `/admissions/applications/{id}/payment` | Initiate application fee payment order (`Idempotency-Key` required); webhook moves `PaymentPending -> Submitted` | `APP_TOK`, `RG` | `FR-ADM-03` |
| `GET` | `/admissions/applications` | Paged applications list (`?status=&programId=&academicYearId=&category=&search=`) | `RG`, `MG` | `FR-ADM-04` |
| `GET` | `/admissions/applications/{id}` | Full application detail, documents, payment status, and status history | `RG`, `MG` | `FR-ADM-04` |
| `PATCH` | `/admissions/applications/{id}/status` | Scrutiny workflow transition (`Submitted -> Verified -> Shortlisted -> Admitted \| Rejected`) | `RG` | `FR-ADM-04` |
| `GET` | `/admissions/applications/track?applicationNo=&dob=` | Public applicant status tracker (rate-limited, masked PII) | `PUB` | `FR-ADM-07` |
| `POST` | `/admissions/merit-lists` | Generate merit list by configurable criteria & category quotas (`202` for large batches) | `RG` | `FR-ADM-05` |
| `GET` | `/admissions/merit-lists/{id}` | View generated merit list (`?format=json\|pdf\|xlsx`) | `RG`, `MG` | `FR-ADM-05` |
| `POST` | `/admissions/applications/{id}/confirm` | Confirm `Admitted` application → creates `Students` + `StudentEnrollments` + unique `EnrolmentNo` | `RG` | `FR-ADM-06` |
| `GET` | `/admissions/analytics` | Applications by program, source, category, and conversion funnel metrics | `RG`, `MG` | `FR-ADM-08` |
| `GET / PUT` | `/admissions/quotas` | View/update category reservation percentages per program & academic year | `RG`, `SA` | `FR-ADM-05` |

#### `POST /admissions/applications` Lifecycle (`FR-ADM-01`..`04`)

1. Validates `consent: true` (`DPDP Act 2023`, `NFR-05`, persisted to `Applications.ConsentGivenOn`).
2. Executes `usp_ADM_Application_Insert`, generating `ApplicationNo` immediately via SQL `SEQUENCE` in initial status **`PaymentPending`** (or `Submitted` if the program's configured application fee is `0`).
3. Issues a short-lived HMAC-signed `applicationToken` (`expiresInSeconds: 7200`) scoped strictly to `applicationId` and `purpose: "applicant_submit"`, sent in `X-Application-Token` for `FR-ADM-02` document upload/download and `FR-ADM-03` fee payment.

Request:
```json
{
  "programId": 5,
  "academicYearId": 1,
  "firstName": "Priya",
  "lastName": "Sharma",
  "dob": "2008-04-12",
  "gender": "F",
  "email": "priya.sharma@example.com",
  "mobile": "9876543210",
  "category": "General",
  "previousMarksPercent": 88.4,
  "entranceScore": null,
  "guardianName": "R. Sharma",
  "guardianMobile": "9876543211",
  "consent": true
}
```

`201 Created`:
```json
{
  "success": true,
  "message": "Application created; complete document upload and fee payment to submit.",
  "data": {
    "applicationId": 301,
    "applicationNo": "APP-2627-000301",
    "status": "PaymentPending",
    "applicationToken": "app_tok_eyJ...",
    "expiresInSeconds": 7200
  },
  "errors": [],
  "traceId": "00-..."
}
```
Errors: `400 VALIDATION_ERROR` (incl. `consent: false`) · `409 DUPLICATE_RESOURCE` (same email + program + academic year) · `429`.

- `POST /admissions/applications/{id}/payment`: Requires `Idempotency-Key` + `X-Application-Token` (or `RG`). Calls `IPaymentGateway.CreateOrderAsync` and returns `{ paymentId, gatewayOrderId, provider, amount, currency: "INR", checkoutPayload }`. Verified `POST /fees/payments/webhook` callback transitions `Applications.Status` from `PaymentPending` to `Submitted`, sets `SubmittedOn`, and triggers `FR-ADM-07` notification.
- `PATCH /admissions/applications/{id}/status`: Body `{ "toStatus": "Verified", "remarks": "Docs verified" }` → `200 OK`; `409 INVALID_STATE_TRANSITION` if still `PaymentPending` or transition disallowed (`Submitted -> Verified -> Shortlisted -> Admitted | Rejected`).
- `POST /admissions/applications/{id}/confirm`: `201 Created` `{ "data": { "studentId": 1001, "enrolmentNo": "2026BTCS0001" } }` · `409 DUPLICATE_RESOURCE` (already converted) · `422 INVALID_STATE_TRANSITION` (status not `Admitted`).

---

### 2.4 Students (SIS) (`FR-STU-01`..`06`, `FR-POR-04`)

**Tables (`DATABASE.md`):** `Students`, `Guardians`, `StudentDocuments`, `StudentAcademicHistory`, `StudentEnrollments`, `Promotions`, `ProfileUpdateRequests`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET` | `/students?search=&programId=` | Paged student search (also supports `&batchId=&sectionId=&status=&pageNo=&pageSize=&sortBy=&sortDir=`) | `SA`, `RG`, `MG`, `HOD(dept)`, `FAC(alloc)`, `EXC` | `FR-STU-02` |
| `GET` | `/students/{id}` | Student 360 view: profile, guardians, academic history, docs, attendance %, results, fee dues, library, hostel/transport | `SA`, `RG`, `MG`, `HOD(dept)`, `EXC`, `STU(self)`, `PAR(ward)` | `FR-STU-01, 06` |
| `POST` | `/students` | Manual student creation (exceptional/lateral entry) | `RG` | `FR-STU-01` |
| `PUT` | `/students/{id}` | Update student master profile | `RG` | `FR-STU-01` |
| `PATCH` | `/students/{id}/status` | Transition lifecycle status (`Active`, `Detained`, `Transferred`, `Dropped`, `PassedOut`) | `RG` | `FR-STU-04` |
| `POST` | `/students/{id}/guardians` | Add or link guardian (`StudentGuardians` / `Guardians`) | `RG` | `FR-STU-01` |
| `POST` | `/students/{id}/documents` | Upload student document (`<= 2 MB`) or photo (`<= 1 MB`) | `RG`, `STU(self)` | `FR-STU-01` |
| `GET` | `/students/{id}/documents/{docId}` | Download/stream student document | `RG`, `HOD(dept)`, `STU(self)`, `PAR(ward)` | `FR-STU-01` |
| `POST` | `/students/promotions/preview` | Dry-run semester promotion eligibility rules (credits, arrears) | `RG` | `FR-STU-03` |
| `POST` | `/students/promotions/execute` | Bulk semester promotion + detain/re-admit execution (`202` if > 500 students) | `RG` | `FR-STU-03` |
| `GET` | `/students/{id}/certificates/{type}` | Generate PDF (`id-card`, `bonafide`, `transfer`, `character`) via `QuestPDF 2026.9.2` | `RG`, `STU(self for bonafide)` | `FR-STU-05` |
| `POST` | `/students/{id}/profile-update-requests` | Submit profile change request with supporting attachment (`ProfileUpdateRequests`) | `STU(self)`, `PAR(ward)` | `FR-POR-04` |
| `GET` | `/students/{id}/profile-update-requests` | View student's profile update request history | `STU(self)`, `PAR(ward)`, `RG` | `FR-POR-04` |
| `GET` | `/profile-update-requests?status=Pending` | Registrar pending profile change approval queue | `RG` | `FR-POR-04` |
| `PATCH` | `/profile-update-requests/{id}` | Approve or reject profile update request (remarks required on reject) | `RG` | `FR-POR-04` |

---

### 2.5 Staff & Faculty (`FR-FAC-01`..`06`)

**Tables (`DATABASE.md`):** `Employees`, `Qualifications`, `SubjectAllocations`, `LeaveTypes`, `LeaveApplications`, `LeaveBalances`, `FeedbackCycles`, `FeedbackSubmissions`, `FeedbackResponses`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET` | `/employees` | Paged staff list (`?departmentId=&employeeType=&status=&search=`) | `SA`, `RG`, `MG`, `HOD(dept)` | `FR-FAC-01` |
| `GET` | `/employees/{id}` | Employee profile & qualifications | `SA`, `RG`, `MG`, `HOD(dept)`, `FAC(self)` | `FR-FAC-01` |
| `POST` | `/employees` | Create employee record | `SA`, `RG` | `FR-FAC-01` |
| `PUT` | `/employees/{id}` | Update employee profile | `SA`, `RG` | `FR-FAC-01` |
| `PATCH` | `/employees/{id}/status` | Activate/deactivate/relieve employee | `SA`, `RG` | `FR-FAC-01` |
| `GET / POST / DELETE` | `/employees/{id}/qualifications`, `/employees/{id}/qualifications/{qualId}` | Manage academic/professional qualifications | `SA`, `RG`, `FAC(self read)` | `FR-FAC-01` |
| `GET` | `/subject-allocations` | List subject-faculty allocations (`?academicYearId=&departmentId=&sectionId=&employeeId=`) | `SA`, `RG`, `HOD(dept)`, `FAC(own)` | `FR-FAC-02` |
| `POST / DELETE` | `/subject-allocations`, `/subject-allocations/{id}` | Assign/remove faculty to course + section (`409` duplicate) | `HOD(dept)`, `SA` | `FR-FAC-02` |
| `GET / POST / PUT / DELETE` | `/leave-types`, `/leave-types/{id}` | Configure leave types, annual quotas, paid vs LOP flags | `SA` | `FR-FAC-03` |
| `GET` | `/leaves` | List leave applications (`?status=&employeeId=&departmentId=&from=&to=`) | `FAC(own)`, `HOD(dept)`, `MG`, `SA`, `RG` | `FR-FAC-03` |
| `POST` | `/leaves` | Apply for leave (`422 INSUFFICIENT_BALANCE` or overlapping dates) | `FAC`, `Auth(staff)` | `FR-FAC-03` |
| `PATCH` | `/leaves/{id}/decision` | Approve or reject leave (`409` already decided) | `HOD(dept)`, `MG` | `FR-FAC-03` |
| `GET` | `/leaves/balance/{employeeId}` | Leave balances by leave type for current academic/calendar year | `FAC(self)`, `HOD(dept)`, `MG`, `SA`, `RG` | `FR-FAC-03` |
| `GET` | `/reports/faculty-workload` | Weekly scheduled hours per faculty (`?academicYearId=&departmentId=&format=json\|pdf\|xlsx`) | `HOD(dept)`, `MG`, `SA`, `RG` | `FR-FAC-04` |
| `GET` | `/reports/payroll-export` | Monthly payroll attendance/leave export (`?month=YYYY-MM&departmentId=&format=xlsx\|csv`) | `SA`, `ACC`, `RG` | `FR-FAC-05` |
| `POST / GET` | `/feedback/cycles`, `/feedback/cycles/{id}` | Open/close anonymous student feedback cycle (`Could — R1`) | `SA`, `MG`, `HOD(dept)` | `FR-FAC-06` |
| `GET` | `/feedback/my-pending` | Pending subject-faculty feedback forms for logged-in student (`Could — R1`) | `STU(self)` | `FR-FAC-06` |
| `POST` | `/feedback/responses` | Submit anonymous ratings + comments (`FeedbackResponses` stores **no `StudentId`**; `FeedbackSubmissions` tracks completion only) | `STU(self)` | `FR-FAC-06` |
| `GET` | `/reports/faculty-feedback` | Aggregated anonymous scores & anonymized comments (`?employeeId=&academicYearId=`) | `MG`, `HOD(dept)`, `SA` | `FR-FAC-06` |

- `GET /reports/payroll-export?month=2026-11&format=xlsx` exports `EmployeeCode`, `EmployeeName`, `DepartmentCode`, `Designation`, `EmployeeType`, `Month`, `TotalCalendarDays`, `WorkingDays`, `Holidays`, `PresentDays` (from `EmployeeAttendance` if `FR-ATT-06` active, else `WorkingDays - UnpaidLopDays`), `PaidLeaveDays`, `UnpaidLopDays`, `PayableDays`, `Remarks` (`INTEGRATIONS.md` §8).

---

### 2.6 Timetable (`FR-TT-01`..`04`)

**Tables (`DATABASE.md`):** `Periods`, `Rooms`, `TimetableEntries`, `Substitutions`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET / POST / PUT / DELETE` | `/periods`, `/periods/{id}` | Define daily period slots and start/end timings | `SA` write, `Auth` read | `FR-TT-01` |
| `GET / POST / PUT / DELETE` | `/rooms`, `/rooms/{id}` | Define classrooms and labs (capacity, building, room type) | `SA` write, `Auth` read | `FR-TT-01` |
| `GET` | `/timetable` | View timetable (`?academicYearId=&sectionId=&employeeId=&roomId=`) | `SA`, `RG`, `MG`, `HOD`, `FAC`, `STU(own section)`, `PAR(ward)` | `FR-TT-03` |
| `GET` | `/timetable/pdf` | Export timetable to A4 PDF (`QuestPDF 2026.9.2`) | `Auth` (same scope as `GET /timetable`) | `FR-TT-03` |
| `POST` | `/timetable/entries` | Create class timetable entry with 3-way clash detection (Faculty, Room, Section) | `HOD(dept)`, `SA` | `FR-TT-02` |
| `PUT / DELETE` | `/timetable/entries/{id}` | Update or remove timetable entry (same 3-way clash check on `PUT`) | `HOD(dept)`, `SA` | `FR-TT-02` |
| `GET` | `/timetable/substitutions` | List substitute/arrangement assignments (`?date=&employeeId=&sectionId=`) | `HOD(dept)`, `SA`, `FAC(own)` | `FR-TT-04` |
| `POST / DELETE` | `/timetable/substitutions`, `/timetable/substitutions/{id}` | Assign or cancel substitute faculty when regular faculty is on leave (`409` clash) | `HOD(dept)`, `SA` | `FR-TT-04` |

`409 Conflict` Clash Payload (`POST /timetable/entries`):
```json
{
  "success": false,
  "message": "Timetable clash detected",
  "data": null,
  "errors": [
    {
      "field": "periodId",
      "code": "TIMETABLE_CLASH",
      "message": "Faculty already scheduled in Section B for Period 3 on Monday",
      "clashType": "Faculty",
      "conflictingEntryId": 112
    }
  ],
  "traceId": "00-..."
}
```
(`clashType` is `"Faculty"`, `"Room"`, or `"Section"`).

---

### 2.7 Attendance (`FR-ATT-01`..`06`)

**Tables (`DATABASE.md`):** `AttendanceSessions`, `AttendanceDetails`, `AttendanceEditRequests`, `AttendanceAlerts`, `AttendanceCondonations`, `EmployeeAttendance`, `BiometricSyncLogs`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET` | `/attendance/my-sessions?date=` | Faculty's scheduled timetable periods for marking on `date` | `FAC` | `FR-ATT-01` |
| `POST` | `/attendance/sessions` | Save attendance for a period (bulk TVP via `usp_ATT_Attendance_SaveBulk`) | `FAC(alloc)` | `FR-ATT-01, 04` |
| `GET` | `/attendance/sessions/{id}` | Fetch session header and student attendance grid | `FAC(alloc)`, `HOD(dept)`, `RG`, `SA` | `FR-ATT-01, 02` |
| `PUT` | `/attendance/sessions/{id}` | Edit session within configured edit window (e.g., same day) | `FAC(alloc)` | `FR-ATT-02` |
| `POST` | `/attendance/sessions/{id}/edit-requests` | Request late edit after edit window expires | `FAC(alloc)` | `FR-ATT-02` |
| `GET` | `/attendance/edit-requests?status=Pending&departmentId=` | View HOD approval queue / own edit requests | `HOD(dept)`, `FAC(own)`, `SA` | `FR-ATT-02` |
| `PATCH` | `/attendance/edit-requests/{id}` | Approve or reject late attendance edit request (audited) | `HOD(dept)` | `FR-ATT-02` |
| `GET` | `/attendance/students/{id}/summary` | Attendance % by subject and overall (`?academicYearId=&semesterId=`) | `STU(self)`, `PAR(ward)`, `FAC(alloc)`, `HOD(dept)`, `SA`, `RG` | `FR-ATT-03` |
| `GET` | `/attendance/alerts` | Shortage alert log (`?studentId=&courseId=&from=&to=`) | `STU(self)`, `PAR(ward)`, `FAC(alloc)`, `HOD(dept)`, `MG` | `FR-ATT-04` |
| `GET` | `/attendance/reports/daily-absentees`, `/monthly-register`, `/shortage`, `/condonation` | Attendance reports (`?format=json\|pdf\|xlsx`; `usp_ATT_Report_Shortage`) | `FAC(alloc)`, `HOD(dept)`, `RG`, `MG` | `FR-ATT-05` |
| `POST` | `/attendance/condonations` | Record approved attendance shortage condonation (`AttendanceCondonations`) | `HOD(dept)`, `MG`, `RG` | `FR-ATT-05` |
| `POST` | `/attendance/biometric/sync` | Trigger DB/CSV biometric sync batch via `IBiometricImporter` (`Could — R1`) | `SA`, internal worker | `FR-ATT-06` |
| `POST` | `/attendance/biometric/import` | Manual fallback CSV upload (`multipart/form-data`, `Could — R1`) | `SA`, `RG` | `FR-ATT-06` |
| `GET` | `/attendance/biometric/sync-logs` | View `BiometricSyncLogs` history and unmatched punch errors (`Could — R1`) | `SA`, `RG` | `FR-ATT-06` |
| `GET` | `/attendance/staff` | Staff daily punch/attendance summary (`?employeeId=&from=&to=`, `Could — R1`) | `SA`, `RG`, `MG`, `HOD(dept)`, `FAC(self)` | `FR-ATT-06` |

`POST /attendance/sessions` Request:
```json
{
  "sectionId": 7,
  "courseId": 21,
  "periodId": 3,
  "sessionDate": "2026-12-01",
  "timetableEntryId": 440,
  "details": [
    { "studentId": 1001, "status": "P" },
    { "studentId": 1002, "status": "A" }
  ]
}
```
(`status` in `P` Present, `A` Absent, `L` Leave, `OD` On Duty).  
`201 Created`: `{ "success": true, "message": "Attendance saved", "data": { "sessionId": 9001, "alertsQueued": 1 }, "errors": [], "traceId": "..." }` · Errors: `400 VALIDATION_ERROR` · `403 FORBIDDEN_SCOPE` · `409 DUPLICATE_RESOURCE` · `422 EDIT_WINDOW_EXPIRED`.

---

### 2.8 Examinations & Results (`FR-EXM-01`..`08`)

**Tables (`DATABASE.md`):** `ExamTypes`, `Exams`, `ExamSchedules`, `HallTickets`, `Marks` (`IsMalpractice`), `Results`, `ResultDetails`, `Revaluations`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET / POST / PUT / DELETE` | `/exam-types`, `/exam-types/{id}` | Define CIA, Mid-term, Practical, Semester-end types & weightages | `EXC` write, `Auth` read | `FR-EXM-01` |
| `GET / POST / PUT / DELETE` | `/exams`, `/exams/{id}` | Define exam cycles per academic year & semester | `EXC` write, `Auth` read | `FR-EXM-01` |
| `GET` | `/exams/{examId}/schedules` | View exam date sheet, rooms, and invigilators | `EXC`, `HOD`, `FAC`, `STU`, `PAR`, `SA` | `FR-EXM-02` |
| `POST / PUT / DELETE` | `/exams/{examId}/schedules`, `/exams/{examId}/schedules/{scheduleId}` | Create/update exam date sheet, room, and invigilator assignments | `EXC` | `FR-EXM-02` |
| `POST` | `/exams/{examId}/hall-tickets/generate` | Generate hall tickets after attendance (`>=75%` or condoned) & fee-due checks | `EXC` | `FR-EXM-03` |
| `GET` | `/exams/{examId}/hall-tickets/exceptions` | View withheld students and exclusion reasons | `EXC`, `HOD(dept)` | `FR-EXM-03` |
| `GET` | `/students/{id}/hall-tickets/{examId}` | Download student hall ticket PDF (`QuestPDF 2026.9.2`) | `STU(self)`, `PAR(ward)`, `EXC`, `RG` | `FR-EXM-03` |
| `GET` | `/exams/{examId}/marks` | Fetch marks entry grid (`?courseId=&sectionId=&examTypeId=`) incl. `isMalpractice`, `isLocked`, `rowVersion` | `FAC(alloc)`, `HOD(dept)`, `EXC` | `FR-EXM-04` |
| `GET` | `/exams/{examId}/marks/status` | Submission, lock, and HOD-approval completion matrix (`?departmentId=`) | `EXC`, `HOD(dept)` | `FR-EXM-04` |
| `POST` | `/exams/{examId}/marks` | Bulk marks entry (TVP via `usp_EXM_Marks_SaveBulk`) | `FAC(alloc)` | `FR-EXM-04` |
| `POST` | `/exams/{examId}/marks/import` | Bulk marks Excel upload (`.xlsx <= 10 MB`) | `FAC(alloc)` | `FR-EXM-04` |
| `POST` | `/exams/{examId}/marks/lock` | Lock submitted marks for a course/section | `FAC(alloc)` | `FR-EXM-04` |
| `PATCH` | `/exams/{examId}/marks/approval` | HOD approve or unlock marks prior to result processing | `HOD(dept)` | `FR-EXM-04` |
| `GET` | `/exams/{examId}/revaluations` | List re-evaluation / moderation requests (`?status=`) | `EXC`, `HOD(dept)`, `STU(self)` | `FR-EXM-05` |
| `POST` | `/exams/{examId}/revaluations` | Student submit re-evaluation request | `STU(self)` | `FR-EXM-05` |
| `PATCH` | `/revaluations/{id}` | Approve/update re-evaluated marks & recompute result (audited) | `EXC`, `HOD(dept)` | `FR-EXM-05` |
| `POST` | `/exams/{examId}/results/process` | Compute totals, grades, SGPA/CGPA, backlogs (`usp_EXM_Result_Process`; `202` if large batch) | `EXC` | `FR-EXM-06` |
| `POST` | `/exams/{examId}/results/publish` | Publish approved results and queue notifications | `EXC` | `FR-EXM-07` |
| `GET` | `/students/{id}/results` | View published semester results & backlog summary | `STU(self)`, `PAR(ward)`, `EXC`, `HOD(dept)` | `FR-EXM-07` |
| `GET` | `/students/{id}/results/{examId}/grade-card` | Download official A4 PDF grade card / mark sheet | `STU(self)`, `PAR(ward)`, `EXC`, `RG` | `FR-EXM-07` |
| `GET` | `/exams/{examId}/analytics` | Pass %, grade distribution, toppers, and subject-wise performance | `EXC`, `MG`, `HOD(dept)` | `FR-EXM-08` |

`POST /exams/{examId}/marks` Request:
```json
{
  "courseId": 21,
  "sectionId": 7,
  "examTypeId": 2,
  "marks": [
    { "studentId": 1001, "marksObtained": 42.5, "isAbsent": false, "isMalpractice": false, "rowVersion": "AAAAAAAAB9E=" }
  ]
}
```
Errors: `400 MAX_EXCEEDED` (per-row errors in `errors[]`) · `403 FORBIDDEN_SCOPE` · `409 MARKS_LOCKED` / `CONCURRENCY_CONFLICT` · `422 VALIDATION_ERROR` (malpractice rules require `marksObtained = 0` or withheld per regulation).

`POST /exams/{examId}/results/process` → `200 OK` `{ "data": { "processed": 480, "failed": 0 } }` (or `202 Accepted` with `Location: /api/v1/jobs/{jobId}`) · `422 MARKS_LOCKED` (not all marks locked/approved) · `409 INVALID_STATE_TRANSITION` (already published).

---

### 2.9 Fees & Finance (`FR-FEE-01`..`08`)

**Tables (`DATABASE.md`):** `FeeStructures`, `FeeStructureDetails`, `StudentFeeDemands`, `Concessions`, `Payments`, `PaymentDetails`, `PaymentWebhookEvents`, `Refunds`, `LateFeeRules`, `FeeReminders`, `AccountingExports`, `IdempotencyKeys`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET / POST / PUT / DELETE` | `/fees/structures`, `/fees/structures/{id}`, `/fees/structures/{id}/details` | Manage fee structures and head-wise amounts | `ACC` write; `MG`, `SA` read | `FR-FEE-01` |
| `GET` | `/fees/demands` | Paged fee demands (`?academicYearId=&programId=&studentId=&status=`) | `ACC`, `MG`, `SA` | `FR-FEE-02` |
| `POST` | `/fees/demands/generate` | Generate student fee demands for term/installments (`usp_FEE_Demand_Generate`) | `ACC` | `FR-FEE-02` |
| `GET` | `/fees/students/{id}/dues` | Outstanding demands, late fees, and paid summary for a student | `STU(self)`, `PAR(ward)`, `ACC`, `MG` | `FR-FEE-02, 04` |
| `GET` | `/fees/concessions` | List concessions/waivers (`?status=&studentId=`) | `ACC`, `MG` | `FR-FEE-03` |
| `POST` | `/fees/concessions` | Request student concession/scholarship/waiver | `ACC` | `FR-FEE-03` |
| `PATCH` | `/fees/concessions/{id}` | Approve/reject concession (`409` already decided) | `MG` (or configured `ACC` limit) | `FR-FEE-03` |
| `GET` | `/fees/payments` | Paged payment register (`?from=&to=&mode=&status=&studentId=`) | `ACC`, `MG`, `STU(self)`, `PAR(ward)` | `FR-FEE-04, 05` |
| `POST` | `/fees/payments` | **Unified payment endpoint (`CMS-PRD-BRD-001 §11.2`):** Counter (`Cash\|Cheque\|DD` by `ACC`) OR Online initiation (`mode: "Online"` by `STU/PAR/ACC`). **`Idempotency-Key` required.** | `ACC`, `STU(self)`, `PAR(ward)` | `FR-FEE-04, 05` |
| `POST` | `/fees/payments/online/initiate` | Explicit alias for `POST /fees/payments` with `mode: "Online"` (identical contract & idempotency) | `STU(self)`, `PAR(ward)`, `ACC` | `FR-FEE-04` |
| `POST` | `/fees/payments/webhook` | Payment gateway callback (raw-body HMAC + timestamp replay window + `PaymentWebhookEvents` dedupe); settles both student fees & admission fees | `GW` | `FR-FEE-04`, `FR-ADM-03` |
| `GET` | `/fees/payments/{id}/receipt` | Download auto-numbered A4 PDF receipt | `STU(self)`, `PAR(ward)`, `ACC`, `MG` | `FR-FEE-05` |
| `GET / POST / PUT / DELETE` | `/fees/late-fee-rules`, `/fees/late-fee-rules/{id}` | Configure slab/per-day late fee rules | `ACC` | `FR-FEE-06` |
| `POST` | `/fees/late-fees/apply` | Evaluate `LateFeeRules` against overdue `StudentFeeDemands` | `ACC`, internal worker | `FR-FEE-06` |
| `POST` | `/fees/reminders` | Queue due/overdue email & SMS reminders (`FeeReminders` + `Notifications`) | `ACC`, internal worker | `FR-FEE-06` |
| `GET` | `/fees/refunds` | List fee refund requests (`?status=&studentId=`) | `ACC`, `MG` | `FR-FEE-07` |
| `POST` | `/fees/refunds` | Submit refund/cancellation request (`Idempotency-Key` required) | `ACC` | `FR-FEE-07` |
| `PATCH` | `/fees/refunds/{id}` | Approve/reject refund and trigger `IPaymentGateway.RefundAsync` if online | `MG`, `ACC` | `FR-FEE-07` |
| `GET` | `/fees/reports/daily-collection`, `/head-wise`, `/defaulters`, `/outstanding` | Financial reports (`?format=json\|pdf\|xlsx`) | `ACC`, `MG` | `FR-FEE-08` |
| `GET` | `/fees/export/tally` | Export Tally XML or Excel (`?from=&to=&format=xml\|xlsx&reexport=false`); logs batch in `AccountingExports` (`409` if duplicate range unless `reexport=true`) | `ACC` | `FR-FEE-08` |

#### Reconciled `POST /fees/payments` Payloads

1. **Counter Payment (`mode: "Cash" | "Cheque" | "DD"` — `ACC` only):**
```json
{
  "studentId": 1001,
  "mode": "Cash",
  "txnRef": null,
  "items": [ { "demandId": 5001, "amount": 25000.00 } ]
}
```
`201 Created`: `{ "success": true, "message": "Payment recorded", "data": { "paymentId": 7001, "receiptNo": "RCP-2627-000123", "status": "Success" }, "errors": [], "traceId": "..." }`

2. **Online Initiation (`mode: "Online"` — `STU(self)`, `PAR(ward)`, `ACC`; identical to `POST /fees/payments/online/initiate`):**
```json
{
  "studentId": 1001,
  "mode": "Online",
  "items": [ { "demandId": 5001, "amount": 25000.00 } ]
}
```
`201 Created`: `{ "success": true, "message": "Gateway order created", "data": { "paymentId": 7002, "gatewayOrderId": "order_P9xK...", "provider": "Razorpay", "amount": 25000.00, "currency": "INR", "status": "Pending", "checkoutPayload": { "key": "...", "orderId": "order_P9xK..." } }, "errors": [], "traceId": "..." }`

- **Idempotency & Errors:** Replaying the same `Idempotency-Key` with identical payload returns the cached `201` response (`X-Idempotency-Replayed: true`). Different payload or in-flight duplicate → `409 Conflict` (§1.3). Amount `<= 0` or `> balanceDue` → `400 VALIDATION_ERROR`. Unowned student or non-`ACC` counter mode → `403 FORBIDDEN_SCOPE`.
- **Webhook (`POST /fees/payments/webhook`):** Invalid HMAC signature or stale timestamp (> 5 min) → `401`; duplicate `EventKey`/`GatewayTxnId` → `200` no-op; valid capture → atomic SP marks demands paid (or application `Submitted`), generates `ReceiptNo`, and queues receipt email/SMS (`Notifications.DedupeKey = RCP:{PaymentId}`).

---

### 2.10 Library (`FR-LIB-01`..`04`)

**Tables (`DATABASE.md`):** `Books`, `BookCopies`, `Members`, `Issues`, `Reservations`, `Fines`, `StudentFeeDemands`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET / POST / PUT / DELETE` | `/library/books`, `/library/books/{id}` | Catalogue and search books/journals (ISBN, author, publisher, category) | `LIB` write, `Auth` read | `FR-LIB-01` |
| `GET / POST / PUT / DELETE` | `/library/books/{id}/copies`, `/library/books/{id}/copies/{copyId}` | Manage physical book copies, barcode, rack location, status | `LIB` write, `Auth` read | `FR-LIB-01` |
| `POST` | `/library/issues` | Issue a book copy (`usp_LIB_Book_Issue`; `409` copy unavailable, `422 BORROW_LIMIT_EXCEEDED`) | `LIB` | `FR-LIB-02` |
| `POST` | `/library/issues/{id}/return` | Return/report lost copy; computes overdue/lost fine → creates `Fines` + `StudentFeeDemands` if `> 0` | `LIB` | `FR-LIB-02, 03` |
| `POST` | `/library/issues/{id}/renew` | Renew active issue (`422` max renewals reached or active reservation exists) | `LIB`, `STU(own)`, `FAC(own)` | `FR-LIB-02` |
| `GET` | `/library/members/{id}/issues` | View member's active and historical book issues | `LIB`, `STU(self)`, `FAC(self)` | `FR-LIB-02` |
| `GET` | `/library/fines` | List library fines (`?memberId=&status=`) | `LIB`, `ACC`, `STU(self)`, `PAR(ward)` | `FR-LIB-03` |
| `GET` | `/library/opac` | OPAC availability search (`?search=&category=&availableOnly=`) | `Auth` | `FR-LIB-04` |
| `GET / POST / DELETE` | `/library/reservations`, `/library/reservations/{id}` | Reserve an issued book copy or cancel reservation | `LIB`, `STU(self)`, `FAC(self)` | `FR-LIB-04` |

`POST /library/issues` Request: `{ "copyId": 412, "memberId": 88, "dueDate": "2026-12-16" }` → `201 Created` `{ "data": { "issueId": 1205, "dueDate": "2026-12-16" } }`.

---

### 2.11 Hostel & Transport (`FR-HST-01`..`02`, `FR-TRN-01`..`02`)

**Tables (`DATABASE.md`):** `Hostels`, `HostelRooms`, `HostelAllocations`, `Routes`, `Stops`, `Vehicles`, `TransportAllocations`, `StudentFeeDemands`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET / POST / PUT / DELETE` | `/hostels`, `/hostels/{id}` | Manage hostels and blocks | `WRD`, `SA` write; `MG`, `STU` read | `FR-HST-01` |
| `GET / POST / PUT / DELETE` | `/hostels/{id}/rooms`, `/hostels/{id}/rooms/{roomId}` | Manage `HostelRooms` (room no, floor, bed capacity, fee) | `WRD`, `SA` write; `MG`, `STU` read | `FR-HST-01` |
| `GET` | `/hostels/occupancy?hostelId=` | Bed occupancy summary by hostel/block/room | `WRD`, `SA`, `MG` | `FR-HST-01` |
| `GET` | `/hostels/allocations` | List allocations (`?studentId=&hostelId=&activeOnly=`) | `WRD`, `SA`, `ACC`, `STU(self)`, `PAR(ward)` | `FR-HST-01` |
| `POST` | `/hostels/allocations` | Allocate student bed (`409` room full or active allocation exists); auto-creates hostel `StudentFeeDemands` | `WRD`, `SA` | `FR-HST-01, 02` |
| `POST` | `/hostels/allocations/{id}/vacate` | Vacate bed allocation and settle/adjust pro-rata dues | `WRD`, `SA` | `FR-HST-01` |
| `POST` | `/hostels/mess-charges/generate` | Generate monthly/term mess fee demands for active residents | `WRD`, `ACC` | `FR-HST-02` |
| `GET / POST / PUT / DELETE` | `/routes`, `/routes/{id}`, `/routes/{id}/stops`, `/vehicles` | Manage transport routes, stops (fare), vehicles, and drivers | `WRD`, `SA` write; `Auth` read | `FR-TRN-01` |
| `GET` | `/transport/allocations` | List transport allocations (`?routeId=&studentId=&activeOnly=`) | `WRD`, `SA`, `ACC`, `STU(self)`, `PAR(ward)` | `FR-TRN-01` |
| `POST` | `/transport/allocations` | Assign student to route/stop; creates stop-fare `StudentFeeDemands` | `WRD`, `SA` | `FR-TRN-01, 02` |
| `POST` | `/transport/allocations/{id}/vacate` | Cancel/vacate transport allocation | `WRD`, `SA` | `FR-TRN-01` |

---

### 2.12 Communication & Notices (`FR-COM-01`..`04`)

**Tables (`DATABASE.md`):** `Notices`, `NoticeTargets`, `Notifications` (`DedupeKey`), `MessageTemplates`, `Events`, `Grievances`, `GrievanceComments`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET` | `/notices` | Audience-filtered notices for current user's role/dept/program/batch | `Auth` | `FR-COM-01` |
| `POST` | `/notices` | Publish notice/circular (sanitizes HTML via `HtmlSanitizer 11.0.74`; optional attachment `<= 5 MB`) | `SA`, `RG`, `HOD(dept)`, `MG`, `EXC`, `LIB`, `WRD` | `FR-COM-01` |
| `PUT / DELETE` | `/notices/{id}` | Update or soft-delete notice (author or `SA`/`RG`) | `SA`, `RG`, author | `FR-COM-01` |
| `GET` | `/notices/{id}/attachment` | Download notice attachment (audience-verified) | `Auth` | `FR-COM-01` |
| `GET` | `/notifications` | Current user's in-app notification bell items (`?unreadOnly=true`) | `Auth` (own only) | `FR-COM-02` |
| `PATCH` | `/notifications/{id}/read`, `/notifications/read-all` | Mark notification(s) read | `Auth` (own only) | `FR-COM-02` |
| `GET / POST / PUT / DELETE` | `/message-templates`, `/message-templates/{id}` | Manage email/SMS templates (`UQ(Code, Channel)`, `DltTemplateId`) | `SA` | `FR-COM-02` |
| `GET / POST / PUT / DELETE` | `/events`, `/events/{id}` | Academic events calendar (Academic, Exam, Holiday, Cultural) | `SA`, `RG`, `MG`, `HOD` write; `Auth` read | `FR-COM-03` |
| `GET / POST` | `/grievances` | Raise or list helpdesk/grievance tickets (`Could — R1`; users see own; admins see assigned/all) | `STU`, `PAR`, `FAC` (own); `RG`, `SA`, `MG`, `HOD` | `FR-COM-04` |
| `GET / PATCH` | `/grievances/{id}` | View ticket timeline, assign owner, add comment, or update status (`Open -> InProgress -> Resolved -> Closed`) | `STU(own)`, `PAR(own)`, `FAC(own)`, `RG`, `SA`, `MG`, `HOD` | `FR-COM-04` |

`POST /notices` Request:
```json
{
  "title": "Mid-Term Exam Schedule Released",
  "body": "<p>Please check the exam timetable in the portal.</p>",
  "targets": [ { "targetType": "Program", "targetId": 5 } ],
  "channels": ["InApp", "Email"]
}
```
`201 Created`: `{ "success": true, "message": "Notice published", "data": { "noticeId": 512, "notificationsQueued": 240 }, "errors": [], "traceId": "..." }`.

---

### 2.13 Student & Parent Portal (`FR-POR-01`..`04`)

**Tables (`DATABASE.md`):** Cross-module views over `TimetableEntries`, `AttendanceSessions`, `Results`, `StudentFeeDemands`, `Notices`, `Guardians`, `ProfileUpdateRequests`.

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET` | `/portal/dashboard?studentId=` | Consolidated dashboard: today's timetable, attendance %, latest results, fee dues, recent notices | `STU(self)`, `PAR(linked ward via Guardians)` | `FR-POR-01, 03` |
| `GET` | `/portal/wards` | List linked wards for logged-in parent (`StudentId`, `EnrolmentNo`, `Name`, `Program`, `Semester`) | `PAR` | `FR-POR-03` |
| `GET` | `/portal/downloads?studentId=` | Index of downloadable receipts, hall tickets, grade cards, and certificates with API URLs | `STU(self)`, `PAR(ward)` | `FR-POR-02` |
| `POST / GET` | `/students/{id}/profile-update-requests` | Submit/list profile change requests (cross-ref §2.4) | `STU(self)`, `PAR(ward)`, `RG` | `FR-POR-04` |
| `GET / PATCH` | `/profile-update-requests`, `/profile-update-requests/{id}` | Registrar approval queue (cross-ref §2.4) | `RG` | `FR-POR-04` |

---

### 2.14 Reports, Dashboards & Audit (`FR-RPT-01`..`04`)

**Tables (`DATABASE.md`):** `AuditLog`, `AccountingExports`, plus module tables via reporting SPs (`usp_RPT_Dashboard_Admin`, etc.).

| Method | URL | Purpose | Auth | FR ID |
|---|---|---|---|---|
| `GET` | `/reports/dashboard?academicYearId=` | Role-scoped KPIs & chart series (Admissions, Attendance, Results, Fee Collections) | `MG`, `SA`, `HOD(dept)`, `EXC`, `ACC`, `RG`, `LIB`, `WRD` | `FR-RPT-01` |
| `GET` | `/reports/{reportCode}` | Standard reports (`?format=json\|pdf\|xlsx&academicYearId=&departmentId=&programId=&from=&to=`; `< 10 s` SLA; `Prefer: respond-async` supported) | Role-gated per `reportCode` | `FR-RPT-02` |
| `GET` | `/reports/regulatory/{standard}` | Regulatory templates (`standard` in `naac\|aicte\|university`; `?academicYearId=&format=pdf\|xlsx`) | `MG`, `SA`, `RG`, `EXC` | `FR-RPT-03` |
| `GET` | `/reports/university-export` | University portal export (`?exportType=Registration\|ExamForm\|Results&academicYearId=&programId=&examId=&format=csv\|xlsx\|xml`; `INTEGRATIONS.md` §7) | `EXC`, `RG`, `SA` | `FR-RPT-03` |
| `GET` | `/audit-logs` | Immutable audit trail viewer (`?entity=&entityId=&userId=&action=&from=&to=`) showing old/new JSON diffs | `SA`, `MG` (read-only) | `FR-RPT-04` |

---

### 2.15 Operations & Async Jobs (`NFR-11` + `[Production-Grade Upgrade]`)

| Method | URL | Purpose | Auth | Tag |
|---|---|---|---|---|
| `GET` | `/health/live` | Process liveness probe (`200 OK`) | `PUB` | `[Baseline: NFR-11]` |
| `GET` | `/health/ready` | Readiness probe checking SQL Server, `IFileStorage`, and optional Redis; returns `{ status: "Healthy\|Degraded\|Unhealthy" }` with zero connection strings or PII | `PUB` | `[Baseline: NFR-11]` |
| `GET` | `/jobs/{jobId}` | Poll status of `202 Accepted` background jobs (`{ jobId, status: "Queued\|Running\|Completed\|Failed", progressPercent, resultUrl, error }`) | `Auth` (creator or `SA`) | `[Production-Grade Upgrade]` |

---

## 3. Traceability Verification Summary

Every traceability gap from earlier drafts is resolved in `CMS-PRD-BRD-001` v1.0 and `DATABASE.md`:

| Status | Item | Resolution & Authoritative Reference |
|---|---|---|
| Verified | `ProfileUpdateRequests` (`FR-POR-04`) | Defined in `DATABASE.md` Student module; exposed via `/students/{id}/profile-update-requests` and `/profile-update-requests/{id}` (§2.4, §2.13). |
| Verified | `AttendanceCondonations` (`FR-ATT-05`) | Defined in `DATABASE.md` Attendance module; exposed via `POST /attendance/condonations` and `GET /attendance/reports/condonation` (§2.7). |
| Verified | Extended Auth endpoints (`/auth/forgot-password`, `/reset-password`, `/change-password`, `/logout`, `/verify-otp`, `/resend-otp`, `/auth/me`, `/users/{id}/unlock`, `/users/{id}/sessions`) | Derived directly from `CMS-PRD-BRD-001` §7.1 `FR-AUTH-02..08` (PRD §7 supersedes the condensed 17-row summary in §11.2). Backed by `UserOtps`, `PasswordResetTokens`, `RefreshTokens`, and `LoginAudit`. |
| Verified | Portal, Health, Users, Master CRUD, and Async Jobs (`/portal/*`, `/health/*`, `/users/*`, `/masters/*`, `/jobs/*`) | Derived from `FR-POR-01..04`, `NFR-11`, `FR-AUTH-06`, `FR-MST-01..05`; `/jobs/{jobId}` tagged `[Production-Grade Upgrade]`. |
| Verified | All 17 `CMS-PRD-BRD-001 §11.2` endpoints & all 79 FRs (`54 M`, `22 S`, `3 C`) | 100% mapped across §§2.1–2.15 with explicit FR IDs, roles, payloads, and error codes. |
