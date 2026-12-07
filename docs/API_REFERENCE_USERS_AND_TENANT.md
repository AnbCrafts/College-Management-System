# CMS Backend API Reference — Public SaaS, College & Users Side (`CMS.Web`)

> **Target Frontend:** `CMS.Web` (Public SaaS Landing/Onboarding + College Subdomain Portal `{slug}.yourcms.com`)  
> **Backend API Version:** `v1` (`CMS.Api` on `.NET 10 LTS`, updated `2026-12-07`)  
> **Serialization:** JSON `camelCase` (`System.Text.Json`, `JsonSerializerDefaults.Web`)  
> **Total Endpoints Covered:** `194` (`4` health paths + `5` Public SaaS/Upload + `185` College/Tenant endpoints across 16 domains; see SuperAdmin endpoints in companion doc)  
> **Companion SuperAdmin Doc:** See [API_REFERENCE_PLATFORM_SUPERADMIN.md](./API_REFERENCE_PLATFORM_SUPERADMIN.md) for `/api/v1/platform/*` endpoints.

---

## Table of Contents
- [0. Global Integration Conventions](#0-global-integration-conventions)
  - [0.1 Base URLs & CORS](#01-base-urls--cors)
  - [0.2 Tenant Resolution Rules](#02-tenant-resolution-rules)
  - [0.3 Standard Headers & Role Codes](#03-standard-headers--role-codes)
  - [0.4 Standard Response Envelope & Pagination](#04-standard-response-envelope--pagination)
  - [0.5 HTTP Status Codes & Domain Error Codes](#05-http-status-codes--domain-error-codes)
- [1. Health & Diagnostics](#1-health--diagnostics)
- [2. Public SaaS: Plans, Onboarding & Tenant Discovery](#2-public-saas-plans-onboarding--tenant-discovery)
- [3. Authentication, Password & Session Lifecycle](#3-authentication-password--session-lifecycle)
- [4. Users & RBAC Roles](#4-users--rbac-roles)
- [5. Academic Masters & Institution Branding](#5-academic-masters--institution-branding)
- [6. Admissions & Merit Lists](#6-admissions--merit-lists)
- [7. Students & Promotions](#7-students--promotions)
- [8. Faculty, Allocations & Leaves](#8-faculty-allocations--leaves)
- [9. Timetable, Periods & Rooms](#9-timetable-periods--rooms)
- [10. Attendance & Edit Requests](#10-attendance--edit-requests)
- [11. Examinations, Hall Tickets, Marks, Results & Revaluations](#11-examinations-hall-tickets-marks-results--revaluations)
- [12. Fees, Concessions, Payments, Refunds & Tally](#12-fees-concessions-payments-refunds--tally)
- [13. Library OPAC, Books, Copies, Issues, Fines & Reservations](#13-library-opac-books-copies-issues-fines--reservations)
- [14. Hostels & Mess Billing](#14-hostels--mess-billing)
- [15. Transport Routes, Stops, Vehicles & Passes](#15-transport-routes-stops-vehicles--passes)
- [16. Communication (Notices, Notifications, Templates, Events & Grievances)](#16-communication-notices-notifications-templates-events--grievances)
- [17. Student & Parent Portal](#17-student--parent-portal)
- [18. Executive Reports, Payroll CSV & Audit Logs](#18-executive-reports-payroll-csv--audit-logs)
- [19. Secure Binary File Uploads & Downloads](#19-secure-binary-file-uploads--downloads)

---

## 0. Global Integration Conventions

### 0.1 Base URLs & CORS
- **Local Dev Base URL:** `http://127.0.0.1:5189` or `https://localhost:7xxx` (configurable in `launchSettings.json`)
- **Production Base URL:** `https://api.yourcms.com`
- **All API paths below are relative to the Base URL** (e.g., `/api/v1/auth/login`).
- **CORS:** `Cors:AllowedOrigins` controls explicit browser origins, plus dynamic wildcard verification for `{slug}.<CMS:SaaS:RootDomain>` (and `http://*.localhost` in Development).

### 0.2 Tenant Resolution Rules
How `TenantResolutionMiddleware` identifies the college (`TenantId`) on every request:

| Endpoint Category | Tenant Context Source |
|---|---|
| `/health/*` & `/api/v1/public/*` | No tenant header required. |
| **Authenticated** `/api/v1/*` calls | Resolved automatically from JWT claims (`tid` + live status/expiry lookup in DB). If a mismatched `X-Tenant-Slug` header is also supplied, returns **`403 TENANT_MISMATCH`**. If the tenant is `Suspended`, `Expired`, or missing, **even existing valid JWTs immediately receive `403 TENANT_INACTIVE` / `SUBSCRIPTION_EXPIRED`**. |
| **Anonymous** tenant `/api/v1/*` calls (`auth/login`, `auth/forgot-password`, `institution-profile`, `masters/academic-years`, `masters/programs`, `admissions/*` public routes, `fees/payments/webhook/*`) | Send **`X-Tenant-Slug`** header (e.g. `academixone`), or **`X-College-Code`** header, or `?tenantSlug=` / `?collegeCode=` query param, or call via subdomain (`https://academixone.yourcms.com` / `http://academixone.localhost`). `POST /api/v1/auth/login` accepts either **CollegeCode or Slug** inside `collegeCode`; token-based auth calls (`verify-otp`, `resend-otp`, `refresh-token`, `reset-password`) resolve tenant scope from the token if the header is omitted. |

### 0.3 Standard Headers & Role Codes

**Request Headers:**
- `Content-Type: application/json` (for all JSON request bodies)
- `Authorization: Bearer <accessToken>` (required for all `[Authorize]` endpoints)
- `X-Tenant-Slug: <slug>` or `X-College-Code: <code>` (required on anonymous tenant routes when not using a college subdomain)
- `X-Correlation-Id: <uuid>` *(optional; echoed back in response headers for request tracing)*
- `Idempotency-Key: <unique-key>` *(optional/recommended on `POST /api/v1/fees/payments/collect` and `POST /api/v1/fees/payments/online/initiate`)*
- `X-Webhook-Signature` / `X-Razorpay-Signature` *(used by `POST /api/v1/fees/payments/webhook/{provider?}`)*

**Tenant Role Codes (`User.Roles[].roleCode`):**

| Code | Role Name |
|---|---|
| `SA` | College Super Admin |
| `MG` | Management / Principal |
| `RG` | Registrar |
| `HOD` | Head of Department |
| `FAC` | Faculty |
| `EXC` | Exam Controller |
| `ACC` | Accountant |
| `LIB` | Librarian |
| `WRD` | Hostel / Transport Warden |
| `STU` | Student |
| `PAR` | Parent / Guardian |

### 0.4 Standard Response Envelope & Pagination

Every JSON endpoint (except `GET /api/v1/reports/payroll-export/csv` which returns a binary CSV file) returns `ApiResponse<T>`:

```json
{
  "success": true,
  "message": "Human-readable summary message.",
  "data": {},
  "errors": [],
  "traceId": "0HN12345ABCDEF"
}
```

When `ApiResponse` has no payload (`ApiResponse`), `data` is `null`.

**Standard Paging Query Parameters (`PagedRequest`):**
- `page` (`int`, default `1`, min `1`)
- `pageSize` (`int`, default `20`, clamped `1..100`)
- `search` (`string?`)
- `sortBy` (`string?`)
- `sortDir` (`string`, default `"asc"`, `"asc" | "desc"`)

**Standard Paginated `data` Shape (`PagedResult<T>`):**

```json
{
  "items": [],
  "page": 1,
  "pageSize": 20,
  "totalCount": 42,
  "totalPages": 3,
  "hasPreviousPage": false,
  "hasNextPage": true
}
```

**Data Type Serialization Conventions:**
- `DateTime`: ISO-8601 UTC string (`"2026-12-04T05:30:00Z"`)
- `TimeSpan`: `"HH:mm:ss"` string (e.g. `"10:00:00"`)
- `Guid`: UUID string (`"3fa85f64-5717-4562-b3fc-2c963f66afa6"`)
- `byte[]? RowVersion`: Base64 string or `null` (`"AAAAAAAAB9E="`)

### 0.5 HTTP Status Codes & Domain Error Codes

On failure (`4xx` / `5xx`), `ExceptionMiddleware` returns `ApiResponse` with `"success": false`:

```json
{
  "success": false,
  "message": "College 'Demo College' is currently Suspended.",
  "data": null,
  "errors": [
    {
      "field": null,
      "code": "TENANT_INACTIVE",
      "message": "College 'Demo College' is currently Suspended."
    }
  ],
  "traceId": "0HN12345ABCDEF"
}
```

| HTTP Status | Meaning / Typical `code` |
|---|---|
| `200 OK` | Request succeeded |
| `201 Created` | Resource created (`Location` header set) |
| `400 Bad Request` | `VALIDATION_ERROR`, `INVALID_INPUT`, `WEAK_PASSWORD`, `AUTH_INVALID_ROLE`, `FILE_EMPTY`, `CATEGORY_NOT_ALLOWED`, invalid file signature |
| `401 Unauthorized` | `UNAUTHORIZED`, `INVALID_CREDENTIALS`, missing/invalid/expired JWT, or invalidated `SecurityStamp` |
| `403 Forbidden` | `FORBIDDEN`, `TENANT_REQUIRED`, `TENANT_MISMATCH`, `TENANT_INACTIVE`, `SUBSCRIPTION_EXPIRED`, `MODULE_NOT_IN_PLAN`, `PLAN_QUOTA_EXCEEDED`, `PLAN_STORAGE_QUOTA_EXCEEDED`, `ACCOUNT_INACTIVE`, role mismatch |
| `404 Not Found` | `NOT_FOUND` (entity missing or owned by another tenant) |
| `409 Conflict` | `CONFLICT` / concurrency `rowVersion` mismatch / duplicate key |
| `410 Gone` | `OTP_EXPIRED` |
| `422 Unprocessable Entity` | `FILE_MALWARE_DETECTED` or domain rule rejection |
| `423 Locked` | `ACCOUNT_LOCKED` (after 5 failed logins) |
| `429 Too Many Requests` | `RATE_LIMIT_EXCEEDED` (includes `Retry-After` header; `auth`: 20/min, `public-submit`: 10/min) |
| `500 Internal Server Error` | `INTERNAL_ERROR` |
| `503 Service Unavailable` | `DB_UNAVAILABLE` on readiness probe |

---

## 1. Health & Diagnostics

### 1.1 Liveness Probe
- **Method & URL:** `GET /health/live` *(alias: `GET /api/v1/health/live`)*
- **Auth:** Anonymous
- **Response (`200 OK`):**
```json
{
  "success": true,
  "message": "API process is live",
  "data": { "status": "Live", "utcNow": "2026-12-04T05:30:00Z" },
  "errors": [],
  "traceId": "..."
}
```

### 1.2 Readiness Probe
- **Method & URL:** `GET /health/ready` *(alias: `GET /api/v1/health/ready`)*
- **Auth:** Anonymous
- **Response (`200 OK`):**
```json
{
  "success": true,
  "message": "All dependencies ready",
  "data": { "status": "Ready", "dbUtcNow": "2026-12-04T05:30:00Z" },
  "errors": [],
  "traceId": "..."
}
```
- **Failure (`503 Service Unavailable`):** `"code": "DB_UNAVAILABLE"`.

---

## 2. Public SaaS: Plans, Onboarding & Tenant Discovery

Used on the root landing page (`yourcms.com`) before a college signs in.

### 2.1 List Public Subscription Plans
- **Method & URL:** `GET /api/v1/public/plans`
- **Auth:** Anonymous
- **Response (`200 OK` — `data: SubscriptionPlanDto[]`):**
```json
{
  "success": true,
  "message": "Public subscription plans loaded.",
  "data": [
    {
      "planId": 1,
      "code": "STARTER",
      "name": "Starter Campus",
      "description": "Core Admissions, SIS, Attendance, Timetable & Fees",
      "monthlyPriceInr": 9999.00,
      "annualPriceInr": 99999.00,
      "maxStudents": 1500,
      "maxStaff": 150,
      "maxStorageMb": 10240,
      "enabledModulesJson": "[\"AUTH\",\"MST\",\"ADM\",\"STU\",\"FAC\",\"TT\",\"ATT\",\"EXM\",\"FEE\",\"COM\",\"POR\",\"RPT\"]",
      "isPublic": true,
      "active": true,
      "createdAt": "2026-12-03T10:00:00Z",
      "rowVersion": "AAAAAAAAB9E="
    }
  ],
  "errors": [],
  "traceId": "..."
}
```

### 2.2 Submit College Onboarding / Purchase Request
- **Method & URL:** `POST /api/v1/public/onboarding-requests`
- **Auth:** Anonymous
- **Request Body (`OnboardingSubmitRequest`):**
```json
{
  "collegeName": "MIT Academy of Engineering",
  "desiredSlug": "mitaoe",
  "desiredCollegeCode": "MITAOE",
  "officialEmail": "admin@mitaoe.edu.in",
  "contactName": "Dr. Rajesh Kulkarni",
  "contactPhone": "9876543210",
  "address": "Alandi Road, Pune, Maharashtra",
  "planId": 2,
  "billingCycle": "Annual",
  "paymentReference": "UTR20261204001",
  "paymentProofPath": null
}
```
- **Response (`201 Created` — `data: OnboardingSubmitResult`):**
```json
{
  "success": true,
  "message": "College onboarding request submitted for verification.",
  "data": {
    "onboardingRequestId": 12,
    "requestNo": "ONB-2026-000012"
  },
  "errors": [],
  "traceId": "..."
}
```

### 2.3 Track Onboarding Request by Request No
- **Method & URL:** `GET /api/v1/public/onboarding-requests/{requestNo}`
- **Auth:** Anonymous
- **Route Params:** `requestNo` (`string`, e.g. `ONB-2026-000012`)
- **Response (`200 OK` — `data: OnboardingRequestDto`):**
```json
{
  "success": true,
  "message": "Onboarding request status loaded.",
  "data": {
    "onboardingRequestId": 12,
    "requestNo": "ONB-2026-000012",
    "collegeName": "MIT Academy of Engineering",
    "desiredSlug": "mitaoe",
    "desiredCollegeCode": "MITAOE",
    "officialEmail": "admin@mitaoe.edu.in",
    "contactName": "Dr. Rajesh Kulkarni",
    "contactPhone": "9876543210",
    "address": "Alandi Road, Pune, Maharashtra",
    "planId": 2,
    "planCode": "GROWTH",
    "planName": "Growth Campus",
    "billingCycle": "Annual",
    "quotedAmountInr": 99990.00,
    "paymentReference": "UTR20261204001",
    "paymentProofPath": null,
    "status": "PendingApproval",
    "reviewedByPlatformUserId": null,
    "reviewedOn": null,
    "reviewRemarks": null,
    "provisionedTenantId": null,
    "provisionedSlug": null,
    "createdAt": "2026-12-04T05:30:00Z",
    "rowVersion": "AAAAAAAAB9I="
  },
  "errors": [],
  "traceId": "..."
}
```

### 2.4 Resolve College Tenant by Slug or College Code
- **Method & URL:** `GET /api/v1/public/tenants/resolve?slug={slug}&collegeCode={code}`
- **Auth:** Anonymous
- **Query Params:** At least one of `slug` (`string?`) or `collegeCode` (`string?`) is required.
- **Response (`200 OK` — `data: TenantResolutionDto`):**
```json
{
  "success": true,
  "message": "College tenant resolved.",
  "data": {
    "tenantId": 1,
    "slug": "academixone",
    "collegeCode": "ACADEMIXONE",
    "name": "AcademixOne Institute of Technology",
    "status": "Active",
    "planId": 3,
    "planCode": "ENTERPRISE",
    "maxStudents": 25000,
    "maxStaff": 2500,
    "maxStorageMb": 102400,
    "enabledModulesJson": "[\"ADM\",\"SIS\",\"FAC\",\"TT\",\"ATT\",\"EXM\",\"FEE\",\"LIB\",\"HST\",\"TRN\",\"COM\",\"POR\",\"RPT\"]",
    "subscriptionStartsOn": "2026-01-01T00:00:00Z",
    "subscriptionEndsOn": "2027-06-30T00:00:00Z"
  },
  "errors": [],
  "traceId": "..."
}
```

---

## 3. Authentication, Password & Session Lifecycle

> Send `X-Tenant-Slug` / `X-College-Code` (or pass `collegeCode` in login body) for all anonymous `/api/v1/auth/*` endpoints.

### 3.1 Login (Tenant User)
- **Method & URL:** `POST /api/v1/auth/login`
- **Auth:** Anonymous
- **Request Body (`LoginRequest`):**
```json
{
  "userName": "registrar",
  "password": "Cms@12345",
  "collegeCode": "ACADEMIXONE"
}
```
*(Note: `collegeCode` is optional if `X-Tenant-Slug`, `X-College-Code`, or subdomain already identifies the tenant.)*
- **Response (`200 OK` — `data: AuthLoginResult`, Standard Login):**
```json
{
  "success": true,
  "message": "Login successful.",
  "data": {
    "requiresTwoFactor": false,
    "challengeToken": null,
    "maskedDestination": null,
    "devOtpPreview": null,
    "tokens": {
      "accessToken": "eyJhbGciOiJIUzI1NiIs...",
      "refreshToken": "d2F0ZXJtZWxvbjEyMzQ...",
      "expiresAtUtc": "2026-12-04T06:00:00Z",
      "tokenFamilyId": "a1b2c3d4-0000-0000-0000-000000000001"
    },
    "user": {
      "userId": 3,
      "tenantId": 1,
      "tenantSlug": "academixone",
      "isPlatformAdmin": false,
      "userName": "registrar",
      "email": "registrar@cms.edu.in",
      "displayName": "Registrar Office",
      "mustChangePassword": false,
      "twoFactorEnabled": false,
      "isActive": true,
      "securityStamp": "11111111-1111-1111-1111-111111111111",
      "linkedEntityType": "Employee",
      "linkedEntityId": 2,
      "lastLoginOn": "2026-12-04T05:30:00Z",
      "roles": [
        { "roleId": 3, "roleCode": "RG", "roleName": "Registrar" }
      ],
      "permissions": ["ADM.READ", "ADM.WRITE", "STU.READ", "STU.WRITE"],
      "enabledModules": ["ADM", "SIS", "FAC", "TT", "ATT", "EXM", "FEE", "LIB", "HST", "TRN", "COM", "POR", "RPT"],
      "wards": []
    }
  },
  "errors": [],
  "traceId": "..."
}
```
- **Response (`200 OK` — When 2FA Enabled):** `requiresTwoFactor: true`, `challengeToken`, `maskedDestination`, and `devOtpPreview` (in dev mode); `tokens` and `user` are `null`.

### 3.2 Verify 2FA OTP
- **Method & URL:** `POST /api/v1/auth/verify-otp`
- **Auth:** Anonymous
- **Request Body (`OtpVerifyRequest`):**
```json
{
  "challengeToken": "base64-challenge-token",
  "otp": "123456"
}
```
- **Response (`200 OK` — `data: AuthLoginResult`):** Same structure as `3.1` with `tokens` and `user` populated.

### 3.3 Resend 2FA OTP
- **Method & URL:** `POST /api/v1/auth/resend-otp`
- **Auth:** Anonymous
- **Request Body (`OtpResendRequest`):**
```json
{
  "challengeToken": "base64-challenge-token"
}
```
- **Response (`200 OK` — `data: AuthLoginResult`):** Returns refreshed `requiresTwoFactor: true`, `challengeToken`, `maskedDestination`, `devOtpPreview`.

### 3.4 Refresh Access Token
- **Method & URL:** `POST /api/v1/auth/refresh-token`
- **Auth:** Anonymous
- **Request Body (`RefreshTokenRequest`):**
```json
{
  "refreshToken": "current-refresh-token"
}
```
- **Response (`200 OK` — `data: TokenPairDto`):**
```json
{
  "success": true,
  "message": "Token refreshed.",
  "data": {
    "accessToken": "eyJhbGciOiJIUzI1NiIs...",
    "refreshToken": "new-rotated-refresh-token",
    "expiresAtUtc": "2026-12-04T06:20:00Z",
    "tokenFamilyId": "a1b2c3d4-0000-0000-0000-000000000001"
  },
  "errors": [],
  "traceId": "..."
}
```

### 3.5 Logout
- **Method & URL:** `POST /api/v1/auth/logout`
- **Auth:** `[Authorize]` (Any authenticated user)
- **Request Body (`LogoutRequest`):**
```json
{
  "refreshToken": "current-refresh-token",
  "allDevices": false
}
```
- **Response (`200 OK`):** `ApiResponse` (`data: null`).

### 3.6 Get Current Authenticated User Profile
- **Method & URL:** `GET /api/v1/auth/me`
- **Auth:** `[Authorize]`
- **Response (`200 OK` — `data: AuthenticatedUserDto`):** Same `user` object as `3.1`.

### 3.7 Forgot Password
- **Method & URL:** `POST /api/v1/auth/forgot-password`
- **Auth:** Anonymous
- **Request Body (`ForgotPasswordRequest`):**
```json
{
  "emailOrUserName": "ananya.s@cms.edu.in"
}
```
- **Response (`200 OK`):** `data` is `null` in production or `{ "devToken": "..." }` in dev mode.

### 3.8 Reset Password
- **Method & URL:** `POST /api/v1/auth/reset-password`
- **Auth:** Anonymous
- **Request Body (`ResetPasswordRequest`):**
```json
{
  "token": "reset-token-from-email",
  "newPassword": "NewStrong@Password1"
}
```
- **Response (`200 OK`):** `ApiResponse` (`data: null`).

### 3.9 Change Own Password
- **Method & URL:** `POST /api/v1/auth/change-password`
- **Auth:** `[Authorize]`
- **Request Body (`ChangePasswordRequest`):**
```json
{
  "currentPassword": "Temp@Password123",
  "newPassword": "NewStrong@Password1"
}
```
- **Response (`200 OK`):** `ApiResponse` (`data: null`).

### 3.10 List User Active Sessions
- **Method & URL:** `GET /api/v1/users/{id}/sessions?page=1&pageSize=20`
- **Auth:** `[Authorize]` (Own `id` or `SA`)
- **Route Params:** `id` (`int` userId)
- **Response (`200 OK` — `data: PagedResult<ActiveSessionDto>`):**
```json
{
  "success": true,
  "message": "Sessions retrieved.",
  "data": {
    "items": [
      {
        "refreshTokenId": 45,
        "tokenFamilyId": "a1b2c3d4-0000-0000-0000-000000000001",
        "createdByIp": "127.0.0.1",
        "issuedOn": "2026-12-04T05:30:00Z",
        "expiresOn": "2026-12-11T05:30:00Z"
      }
    ],
    "page": 1, "pageSize": 20, "totalCount": 1, "totalPages": 1, "hasPreviousPage": false, "hasNextPage": false
  },
  "errors": [],
  "traceId": "..."
}
```

### 3.11 List User Login History
- **Method & URL:** `GET /api/v1/users/{id}/login-history?page=1&pageSize=20`
- **Auth:** `[Authorize]` (Own `id` or `SA`)
- **Response (`200 OK` — `data: PagedResult<LoginHistoryItemDto>`):** Item fields: `loginAuditId` (`long`), `userNameTried`, `success` (`bool`), `failureReason` (`string?`), `ipAddress` (`string?`), `userAgent` (`string?`), `attemptedOn` (`DateTime`).

---

## 4. Users & RBAC Roles

### 4.1 Search Users
- **Method & URL:** `GET /api/v1/users`
- **Auth:** `[Authorize(Roles = "SA")]`
- **Query Params (`UserSearchFilter`):** `roleId` (`int?`), `isActive` (`bool?`), `isLocked` (`bool?`), plus `PagedRequest` (`page`, `pageSize`, `search`, `sortBy`, `sortDir`).
- **Response (`200 OK` — `data: PagedResult<UserListItemDto>`):** Item fields: `userId`, `userName`, `email`, `isActive`, `twoFactorEnabled`, `mustChangePassword`, `failedAttempts`, `lockoutUntil`, `linkedEntityType`, `linkedEntityId`, `lastLoginOn`, `rolesSummary`, `rowVersion`.

### 4.2 Create User
- **Method & URL:** `POST /api/v1/users`
- **Auth:** `[Authorize(Roles = "SA")]`
- **Request Body (`UserUpsertRequest`):**
```json
{
  "userName": "fac.priya",
  "email": "priya@academixone.edu",
  "temporaryPassword": "Temp@Password123",
  "twoFactorEnabled": false,
  "linkedEntityType": "Employee",
  "linkedEntityId": 12,
  "roleIds": [5]
}
```
- **Response (`201 Created`):** `data: { "userId": 24 }`.

### 4.3 Update User
- **Method & URL:** `PUT /api/v1/users/{id}`
- **Auth:** `[Authorize(Roles = "SA")]`
- **Request Body (`UserUpsertRequest`):** Same as `4.2` plus `"rowVersion": "AAAAAAAAB9E="`.
- **Response (`200 OK`):** `data: { "userId": 24 }`.

### 4.4 Apply Admin Action on User (Activate / Deactivate / Unlock / ForceReset)
- **Method & URL:** `PATCH /api/v1/users/{id}/action`
- **Auth:** `[Authorize(Roles = "SA")]`
- **Request Body (`UserAdminActionRequest`):**
```json
{
  "action": "ForceReset",
  "newTemporaryPassword": "Reset@Password123",
  "rowVersion": "AAAAAAAAB9E="
}
```
*(Allowed `action`: `"Activate" | "Deactivate" | "Unlock" | "ForceReset"`.)*
- **Response (`200 OK`):** `ApiResponse` (`data: null`).

### 4.5 Get Role-Permission Matrix
- **Method & URL:** `GET /api/v1/roles`
- **Auth:** `[Authorize(Roles = "SA")]`
- **Response (`200 OK` — `data: RoleMatrixDto`):**
```json
{
  "success": true,
  "message": "Role-permission matrix loaded.",
  "data": {
    "roles": [
      { "roleId": 1, "roleCode": "SA", "roleName": "Super Admin", "description": "..." }
    ],
    "permissions": [
      { "permissionId": 1, "code": "ADM.READ", "module": "ADM", "description": "..." }
    ],
    "rolePermissionMap": {
      "1": [1, 2, 3]
    }
  },
  "errors": [],
  "traceId": "..."
}
```

### 4.6 Update Permissions for a Role
- **Method & URL:** `PUT /api/v1/roles/{id}/permissions`
- **Auth:** `[Authorize(Roles = "SA")]`
- **Request Body (`UpdateRolePermissionsRequest`):**
```json
{
  "permissionIds": [1, 2, 5, 8]
}
```
- **Response (`200 OK`):** `ApiResponse` (`data: null`).

---

## 5. Academic Masters & Institution Branding

### 5.1 Academic Years
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/masters/academic-years` | Anonymous | `PagedRequest` | `PagedResult<AcademicYearDto>`: `{ academicYearId, name, startDate, endDate, isActive, active, rowVersion }` |
| `POST /api/v1/masters/academic-years` | `SA,RG` | `{ name, startDate, endDate, rowVersion? }` | `201`: `{ "academicYearId": 2 }` |
| `PUT /api/v1/masters/academic-years/{id}` | `SA,RG` | `{ name, startDate, endDate, rowVersion? }` | `200`: `null` |
| `PATCH /api/v1/masters/academic-years/{id}/activate` | `SA,RG` | *(none)* | `200`: `AcademicYearDto` |

### 5.2 Departments
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/masters/departments` | `[Authorize]` | `PagedRequest` | `PagedResult<DepartmentDto>`: `{ departmentId, code, name, hodEmployeeId, hodName, active, rowVersion }` |
| `POST /api/v1/masters/departments` | `SA,RG` | `{ code, name, hodEmployeeId?, rowVersion? }` | `201`: `{ "departmentId": 4 }` |
| `PUT /api/v1/masters/departments/{id}` | `SA,RG` | `{ code, name, hodEmployeeId?, rowVersion? }` | `200`: `null` |
| `DELETE /api/v1/masters/departments/{id}` | `SA,RG` | *(none)* | `200`: `null` |

### 5.3 Programs, Courses, Sections, Batches & Grade Schemes
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/masters/programs` | Anonymous | `departmentId?`, `PagedRequest` | `PagedResult<ProgramDto>`: `{ programId, departmentId, departmentCode, code, name, level, durationSemesters, gradeSchemeId, gradeSchemeCode, active, rowVersion }` |
| `POST /api/v1/masters/programs` | `SA,RG` | `{ departmentId, code, name, level="UG", durationSemesters=6, gradeSchemeId, rowVersion? }` | `201`: `{ "programId": 3 }` |
| `GET /api/v1/masters/courses` | `[Authorize]` | `programId?`, `PagedRequest` | `PagedResult<CourseDto>`: `{ courseId, programId, programCode, semesterNo, code, name, credits, courseType, maxInternalMarks, maxExternalMarks, passMarksPercent, isElective, active, rowVersion }` |
| `POST /api/v1/masters/courses` | `SA,RG` | `{ programId, semesterNo=1, code, name, credits=4, courseType="Theory", maxInternalMarks=30, maxExternalMarks=70, passMarksPercent=40, isElective=false, rowVersion? }` | `201`: `{ "courseId": 10 }` |
| `GET /api/v1/masters/sections` | `[Authorize]` | `programId?`, `PagedRequest` | `PagedResult<SectionDto>`: `{ sectionId, programId, programCode, academicYearId, academicYearName, semesterNo, name, capacity }` |
| `GET /api/v1/masters/batches` | `[Authorize]` | `programId?`, `PagedRequest` | `PagedResult<BatchDto>`: `{ batchId, programId, programCode, admissionYear, name }` |
| `GET /api/v1/masters/grade-schemes` | `[Authorize]` | *(none)* | `GradeSchemes[]`: `{ gradeSchemeId, code, name, regulation, passMarksPercent, minSubjectInternalPercent, minSubjectExternalPercent, isDefault, effectiveFromAcademicYearId, active, rowVersion, ... }` |

### 5.4 Institution Profile & Branding
- **`GET /api/v1/institution-profile`** (`[AllowAnonymous]` — requires tenant header/subdomain):
  - **Response (`200 OK` — `data: InstitutionProfile?`):** `{ institutionId, name, address, logoPath, email, phone, website, primaryColorHex, settings, active, rowVersion }`
- **`PUT /api/v1/institution-profile`** (`[Authorize(Roles = "SA")]`):
  - **Request Body (`InstitutionProfileUpdateRequest`):**
```json
{
  "name": "AcademixOne Institute of Technology",
  "address": "Tech Park Campus, Pune",
  "logoPath": "/uploads/logo.png",
  "email": "info@academixone.edu",
  "phone": "020-25551234",
  "website": "https://academixone.edu",
  "primaryColorHex": "#3730A3",
  "settings": "{\"allowOnlineFee\":true}",
  "rowVersion": "AAAAAAAAB9E="
}
```
  - **Response (`200 OK`):** Updated `InstitutionProfile`.
- **`GET /api/v1/institution-profile/usage`** (`[Authorize(Roles = "SA,MG,RG,HOD,ACC")]`):
  - **Response (`200 OK` — `data: TenantPlanUsageDto`):**
```json
{
  "tenantId": 1,
  "slug": "academixone",
  "collegeCode": "ACADEMIXONE",
  "collegeName": "AcademixOne Institute of Technology",
  "tenantStatus": "Active",
  "planId": 2,
  "planCode": "GROWTH",
  "planName": "Growth Campus",
  "subscriptionStartsOn": "2026-07-01T00:00:00Z",
  "subscriptionEndsOn": "2027-06-30T00:00:00Z",
  "enabledModules": ["AUTH", "MST", "ADM", "STU", "FAC", "TT", "ATT", "EXM", "FEE", "LIB", "HST", "TRN", "COM", "POR", "RPT"],
  "activeStudents": 102,
  "maxStudents": 5000,
  "activeStaff": 12,
  "maxStaff": 500,
  "usedStorageBytes": 245760,
  "maxStorageMb": 51200
}
```

---

## 6. Admissions & Merit Lists

### 6.1 Submit Public Admission Application
- **Method & URL:** `POST /api/v1/admissions/applications`
- **Auth:** Anonymous *(requires tenant header/subdomain)*
- **Request Body (`PublicApplicationRequest`):**
```json
{
  "academicYearId": 1,
  "programId": 1,
  "firstName": "Riya",
  "lastName": "Verma",
  "dob": "2007-05-14T00:00:00Z",
  "gender": "Female",
  "email": "riya.verma@example.com",
  "mobile": "9820012345",
  "category": "General",
  "guardianName": "Suresh Verma",
  "guardianMobile": "9820012340",
  "address": "12 MG Road, Pune",
  "previousMarksPercent": 91.50,
  "entranceScore": 88.00,
  "dpdpConsentGiven": true
}
```
- **Response (`201 Created` — `data: ApplicationCreatedResponse`):**
```json
{
  "success": true,
  "message": "Application submitted in PaymentPending state.",
  "data": {
    "applicationId": 5,
    "applicationNo": "APP-2026-00005",
    "status": "PaymentPending",
    "applicationToken": "tok_abc123"
  },
  "errors": [],
  "traceId": "..."
}
```

### 6.2 Pay / Record Public Application Fee
- **Method & URL:** `POST /api/v1/admissions/applications/{id}/payment`
- **Auth:** Anonymous *(requires tenant header/subdomain; no body required)*
- **Response (`200 OK` — `data: ApplicationDetailDto`):** `{ application, programCode, programName, academicYearName, documents[], history[] }`.

### 6.3 Track Public Application
- **Method & URL:** `GET /api/v1/admissions/track?applicationNo={no}&dob={yyyy-MM-dd}`
- **Auth:** Anonymous *(requires tenant header/subdomain)*
- **Response (`200 OK` — `data: PublicTrackDto`):** `{ applicationId, applicationNo, maskedName, programCode, programName, academicYearName, status, submittedOn, history[] }`.

### 6.4 Search Applications (Office)
- **Method & URL:** `GET /api/v1/admissions/applications`
- **Auth:** `[Authorize(Roles = "SA,RG,MG")]`
- **Query Params (`ApplicationSearchFilter`):** `academicYearId?`, `programId?`, `status?`, `category?`, plus `PagedRequest`.
- **Response (`200 OK` — `data: PagedResult<ApplicationListItemDto>`):** Item fields: `applicationId`, `applicationNo`, `academicYearId`, `academicYearName`, `programId`, `programCode`, `programName`, `firstName`, `lastName`, `email`, `mobile`, `category`, `previousMarksPercent`, `entranceScore`, `status`, `submittedOn`, `convertedStudentId`, `rowVersion`.

### 6.5 Get Application Detail
- **Method & URL:** `GET /api/v1/admissions/applications/{id}`
- **Auth:** `[Authorize(Roles = "SA,RG,MG")]`
- **Response (`200 OK` — `data: ApplicationDetailDto`):**
```json
{
  "success": true,
  "message": "Application detail loaded.",
  "data": {
    "application": {
      "applicationId": 5, "applicationNo": "APP-2026-00005", "academicYearId": 1, "programId": 1,
      "firstName": "Riya", "lastName": "Verma", "dob": "2007-05-14T00:00:00Z", "gender": "Female",
      "email": "riya.verma@example.com", "mobile": "9820012345", "category": "General",
      "guardianName": "Suresh Verma", "guardianMobile": "9820012340", "address": "...",
      "previousMarksPercent": 91.5, "entranceScore": 88.0, "sourceChannel": null, "status": "Submitted",
      "consentGivenOn": "2026-12-04T05:30:00Z", "submittedOn": "2026-12-04T05:32:00Z",
      "applicationFeePaymentId": 10, "convertedStudentId": null, "rowVersion": "..."
    },
    "programCode": "BTECH-CS",
    "programName": "B.Tech Computer Science",
    "academicYearName": "2026-27",
    "documents": [],
    "history": [
      { "historyId": 1, "applicationId": 5, "fromStatus": "PaymentPending", "toStatus": "Submitted", "remarks": "...", "changedBy": null, "changedOn": "2026-12-04T05:32:00Z" }
    ]
  },
  "errors": [],
  "traceId": "..."
}
```

### 6.6 Transition Application Status
- **Method & URL:** `PATCH /api/v1/admissions/applications/{id}/status`
- **Auth:** `[Authorize(Roles = "SA,RG")]`
- **Request Body (`ApplicationTransitionRequest`):** `{ "toStatus": "Verified", "remarks": "Docs OK", "rowVersion": "..." }`
- **Response (`200 OK`):** `ApiResponse` (`data: null`).

### 6.7 Merit Lists & Confirmation
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `POST /api/v1/admissions/merit-lists/generate` | `SA,RG` | `{ programId, academicYearId, marksWeight=0.70, entranceWeight=0.30, status="Published" }` | `201`: `{ "meritListId": 1 }` |
| `GET /api/v1/admissions/merit-lists` | `SA,RG,MG` | `programId?`, `academicYearId?` | `MeritListHeaderDto[]`: `{ meritListId, programId, programCode, programName, academicYearId, academicYearName, generatedOn, status }` |
| `GET /api/v1/admissions/merit-lists/{id}` | `SA,RG,MG` | *(none)* | `MeritListDetailDto`: `{ header: MeritListHeaderDto, items: MeritListRankItemDto[] }` |
| `POST /api/v1/admissions/applications/{id}/confirm` | `SA,RG` | `{ batchId, sectionId, temporaryPassword? }` | `ConfirmAdmissionResponse`: `{ studentId, enrolmentNo }` |

---

## 7. Students & Promotions

### 7.1 Search Students
- **Method & URL:** `GET /api/v1/students`
- **Auth:** `[Authorize]` *(filtered by role/tenant scope inside SP)*
- **Query Params (`StudentSearchFilter`):** `programId?`, `batchId?`, `sectionId?`, `status?`, plus `PagedRequest`.
- **Response (`200 OK` — `data: PagedResult<StudentListItemDto>`):** Item fields: `studentId`, `enrolmentNo`, `rollNo`, `firstName`, `lastName`, `email`, `mobile`, `programId`, `programCode`, `programName`, `departmentCode`, `batchId`, `batchName`, `sectionId`, `sectionName`, `currentSemesterNo`, `status`, `admissionDate`, `rowVersion`.

### 7.2 Get Student 360° Profile
- **Method & URL:** `GET /api/v1/students/{id}`
- **Auth:** `[Authorize]` *(Students/Parents restricted to self/linked wards; returns `404` across tenants)*
- **Response (`200 OK` — `data: Student360Dto`):**
```json
{
  "success": true,
  "message": "Student 360 loaded.",
  "data": {
    "profile": { "studentId": 1, "enrolmentNo": "26ENR0001", "firstName": "Ananya", "lastName": "Sharma", "..." : "..." },
    "dob": "2006-08-15T00:00:00Z",
    "gender": "Female",
    "address": "...",
    "departmentName": "Computer Science & Engineering",
    "guardians": [ { "guardianId": 1, "name": "Rajesh Sharma", "relation": "Father", "mobile": "...", "email": "...", "occupation": "..." } ],
    "academicHistory": [],
    "documents": [],
    "attendance": [ { "courseId": 1, "courseCode": "CS101", "courseName": "Programming", "totalClasses": 20, "attendedClasses": 18, "attendancePercent": 90.00 } ],
    "results": [ { "resultId": 1, "examId": 1, "examName": "...", "semesterNo": 1, "totalMarks": 450, "percentage": 90, "sgpa": 9.2, "cgpa": 9.2, "resultStatus": "Pass", "backlogCount": 0 } ],
    "feeDemands": [ { "demandId": 1, "term": "1", "feeHeadCode": "TUI", "feeHeadName": "Tuition", "amount": 50000, "balanceDue": 0, "dueDate": "...", "status": "Paid" } ]
  },
  "errors": [],
  "traceId": "..."
}
```

### 7.3 Execute or Preview Student Promotions
- **Method & URL:** `POST /api/v1/students/promotions`
- **Auth:** `[Authorize(Roles = "SA,RG")]`
- **Request Body (`PromotionExecuteRequest`):**
```json
{
  "fromYearId": 1,
  "toYearId": 2,
  "toSemesterNo": 2,
  "toSectionId": 2,
  "outcome": "Promoted",
  "maxAllowedBacklogs": 4,
  "requireClearDues": true,
  "previewOnly": true,
  "remarks": "End of Sem 1 evaluation",
  "studentIds": [1, 2]
}
```
- **Response (`200 OK` — `data: PromotionEvaluationRowDto[]`):** `{ studentId, enrolmentNo, fullName, fromSemesterNo, outstandingDues, latestBacklogs, isEligible, holdReason }`.

### 7.4 Update Student Status
- **Method & URL:** `PATCH /api/v1/students/{id}/status`
- **Auth:** `[Authorize(Roles = "SA,RG")]`
- **Request Body (`StudentStatusUpdateRequest`):** `{ "status": "Graduated", "remarks": "Convocation 2026" }`
- **Response (`200 OK`):** `ApiResponse` (`data: null`).

---

## 8. Faculty, Allocations & Leaves

### 8.1 Employees
- **`GET /api/v1/faculty/employees`** (`[Authorize(Roles = "SA,RG,MG,HOD,FAC,WRD,EXC")]`)
  - **Query:** `departmentId?`, `PagedRequest` (`search` supported).
  - **Response `data`:** `PagedResult<EmployeeListItemDto>`: `{ employeeId, employeeCode, firstName, lastName, email, mobile, departmentId, departmentCode, departmentName, designation, joiningDate, experienceYears, employeeType, status }`.
- **`POST /api/v1/faculty/employees`** (`[Authorize(Roles = "SA,RG")]`)
  - **Request (`EmployeeCreateRequest`):** `{ employeeCode, firstName, lastName, email, mobile, dob, gender, departmentId, designation, joiningDate, experienceYears, employeeType }`
  - **Response (`201 Created`):** `data: { "employeeId": 8 }`.

### 8.2 Subject Allocations
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/faculty/allocations` | `SA,RG,MG,HOD,FAC` | `academicYearId?`, `departmentId?` | `SubjectAllocationViewDto[]`: `{ allocationId, academicYearId, employeeId, employeeCode, facultyName, courseId, courseCode, courseName, sectionId, sectionName, programCode, semesterNo, weeklyHours }` |
| `POST /api/v1/faculty/allocations` | `SA,HOD` | `{ academicYearId, employeeId, courseId, sectionId, weeklyHours=4 }` | `201`: `{ "allocationId": 15 }` |
| `DELETE /api/v1/faculty/allocations/{id}` | `SA,HOD` | *(none)* | `200`: `null` |

### 8.3 Leave Types & Leave Applications
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/faculty/leave-types` | `[Authorize]` | *(none)* | `LeaveTypes[]`: `{ leaveTypeId, code, name, annualQuota, active, rowVersion }` |
| `GET /api/v1/faculty/leaves` | `SA,RG,MG,HOD,FAC` | `status?` | `LeaveApplicationViewDto[]`: `{ leaveId, employeeId, employeeCode, employeeName, departmentCode, leaveTypeId, leaveTypeCode, leaveTypeName, fromDate, toDate, days, reason, status, decisionOn }` |
| `POST /api/v1/faculty/leaves` | `SA,HOD,FAC` | `{ employeeId, leaveTypeId, fromDate, toDate, days, reason }` | `201`: `{ "leaveId": 4 }` |
| `PATCH /api/v1/faculty/leaves/{id}/decision` | `SA,MG,HOD` | `{ "decision": "Approved", "remarks": "Approved" }` *(Approved\|Rejected\|Cancelled)* | `200`: `null` |

---

## 9. Timetable, Periods & Rooms

| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/timetable/periods` | `[Authorize]` | *(none)* | `Periods[]`: `{ periodId, periodNo, startTime, endTime, isBreak, active }` |
| `GET /api/v1/timetable/rooms` | `[Authorize]` | *(none)* | `Rooms[]`: `{ roomId, code, name, capacity, roomType, active }` |
| `GET /api/v1/timetable` | `[Authorize]` | `academicYearId?`, `sectionId?`, `employeeId?`, `roomId?` | `TimetableSlotDto[]`: `{ entryId, academicYearId, sectionId, programCode, semesterNo, sectionName, dayOfWeek, periodId, periodNo, startTime, endTime, isBreak, courseId, courseCode, courseName, employeeId, employeeCode, facultyName, roomId, roomCode, roomName }` |
| `POST /api/v1/timetable` | `SA,RG,HOD` | `{ entryId?, academicYearId, sectionId, dayOfWeek, periodId, courseId, employeeId, roomId }` | `200`: `{ "entryId": 11 }` |
| `DELETE /api/v1/timetable/{id}` | `SA,RG,HOD` | *(none)* | `200`: `null` |

---

## 10. Attendance & Edit Requests

### 10.1 Mark Bulk Attendance Session
- **Method & URL:** `POST /api/v1/attendance/sessions`
- **Auth:** `[Authorize(Roles = "SA,HOD,FAC")]`
- **Request Body (`SaveBulkAttendanceRequest`):**
```json
{
  "academicYearId": 1,
  "sectionId": 1,
  "courseId": 1,
  "employeeId": 3,
  "periodId": 1,
  "sessionDate": "2026-12-04T00:00:00Z",
  "timetableEntryId": 1,
  "thresholdPercent": 75.00,
  "details": [
    { "studentId": 1, "status": "P", "remarks": null },
    { "studentId": 2, "status": "A", "remarks": "Absent" }
  ]
}
```
*(Allowed `status`: `"P" | "A" | "L" | "OD"`.)*
- **Response (`201 Created` — `data: SaveBulkAttendanceResult`):** `{ "sessionId": 18, "alertsQueued": 1 }`.

### 10.2 Attendance Shortage Report
- **Method & URL:** `GET /api/v1/attendance/shortage?sectionId=1&courseId=&threshold=75.00&fromDate=&toDate=`
- **Auth:** `[Authorize(Roles = "SA,MG,RG,HOD,FAC")]`
- **Response (`200 OK` — `data: AttendanceShortageRowDto[]`):** `{ studentId, enrolmentNo, rollNo, studentName, totalClasses, attendedClasses, actualPercent, condonedPercent, effectivePercent, isCondoned }`.

### 10.3 Attendance Edit Requests
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/attendance/edit-requests` | `SA,MG,HOD,FAC` | `status?` (default `"Pending"`) | `AttendanceEditRequestViewDto[]`: `{ requestId, sessionId, sessionDate, sectionId, sectionName, courseCode, requestedByUserName, reason, status, createdAt }` |
| `POST /api/v1/attendance/edit-requests` | `SA,FAC` | `{ "sessionId": 18, "reason": "Student was on official OD" }` | `201`: `{ "requestId": 3 }` |
| `PATCH /api/v1/attendance/edit-requests/{id}/decision` | `SA,MG,HOD` | `{ "decision": "Approved" }` *(Approved\|Rejected)* | `200`: `null` |

### 10.4 Biometric Sync (`[RequiresModule("BIO")]` — Enterprise Plan Only)
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `POST /api/v1/biometric/sync` | `SA,RG,HOD` | `{ "deviceId": "ANB-MAIN-GATE-01", "sourceType": "PushApi", "batchRef": "BATCH-01", "rows": [{ "employeeCode": "EMP-001", "punchTime": "2026-12-07T09:00:00Z" }] }` | `200`: `{ "syncLogId": 12 }` |
| `GET /api/v1/biometric/logs` | `SA,MG,RG,HOD` | *(none)* | `BiometricSyncLogDto[]`: `{ syncLogId, deviceId, sourceType, batchRef, watermarkTimestamp, recordsRead, recordsInserted, recordsSkippedDuplicate, recordsFailed, status, syncedOn }` |

---

## 11. Examinations, Hall Tickets, Marks, Results & Revaluations

### 11.1 Exam Types
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/exams/types` | `[Authorize]` | *(none)* | `ExamTypeDto[]`: `{ examTypeId, name, category, weightagePercent, active, rowVersion }` |
| `POST /api/v1/exams/types` | `SA,EXC` | `{ examTypeId?, name, category="SemesterEnd", weightagePercent=100, rowVersion? }` | `200`: `{ "examTypeId": 2 }` |
| `DELETE /api/v1/exams/types/{id}` | `SA,EXC` | *(none)* | `200`: `null` |

### 11.2 Exams & Schedules
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/exams` | `[Authorize]` | `academicYearId?`, `programId?`, `semesterNo?` | `ExamDto[]`: `{ examId, academicYearId, academicYearName, semesterNo, programId, programCode, programName, name, status, rowVersion }` |
| `POST /api/v1/exams` | `SA,EXC` | `{ examId?, academicYearId, semesterNo=1, programId, name, status="Draft", rowVersion? }` | `200`: `{ "examId": 1 }` |
| `DELETE /api/v1/exams/{id}` | `SA,EXC` | *(none)* | `200`: `null` |
| `GET /api/v1/exams/{examId}/schedules` | `[Authorize]` | *(none)* | `ExamScheduleDto[]`: `{ scheduleId, examId, courseId, courseCode, courseName, examTypeId, examTypeName, category, examDate, startTime, endTime, maxMarks, roomId, roomCode, invigilatorEmployeeId, invigilatorName, rowVersion }` |
| `POST /api/v1/exams/{examId}/schedules` | `SA,EXC` | `{ scheduleId?, courseId, examTypeId, examDate, startTime, endTime, maxMarks=100, roomId?, invigilatorEmployeeId?, rowVersion? }` *(server sets `examId`)* | `200`: `{ "scheduleId": 5 }` |
| `DELETE /api/v1/exams/schedules/{scheduleId}` | `SA,EXC` | *(none)* | `200`: `null` |

### 11.3 Hall Tickets
- **`POST /api/v1/exams/{examId}/hall-tickets/generate`** (`[Authorize(Roles = "SA,EXC")]`):
  - **Request (`HallTicketGenerateRequest`):** `{ "programId": 1, "requireClearDues": true, "requireMinAttendance": true, "minAttendancePercent": 75.00 }`
  - **Response (`200 OK` — `data: HallTicketGenerateResponse`):** `{ totalCandidates, eligibleCount, withheldCount, exceptions: HallTicketExceptionDto[] }`.
- **`GET /api/v1/exams/{examId}/hall-tickets/exceptions`** (`[Authorize(Roles = "SA,EXC,HOD,MG,RG")]`):
  - **Response `data`:** `HallTicketExceptionDto[]`: `{ hallTicketId, examId, studentId, enrolmentNo, rollNo, studentName, programCode, isEligible, withheldReason, generatedOn }`.
- **`GET /api/v1/exams/{examId}/hall-tickets/student?studentId={id}`** (`[Authorize(Roles = "SA,RG,EXC,MG,STU,PAR")]`):
  - *(Optional `studentId` for `STU`/`PAR`, uses linked student/ward.)*
  - **Response (`200 OK` — `data: StudentHallTicketDto`):** `{ header: { hallTicketId, hallTicketNo, isEligible, withheldReason, generatedOn, examId, examName, semesterNo, studentId, enrolmentNo, rollNo, studentName, photoPath, programCode, programName }, schedules: [{ scheduleId, courseCode, courseName, examDate, startTime, endTime, roomCode }] }`.

### 11.4 Marks Entry & Moderation Workflow
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/exams/{examId}/marks/grid` | `SA,EXC,HOD,FAC` | `courseId` (req), `examTypeId` (req), `sectionId?` | `MarksGridRowDto[]`: `{ studentId, enrolmentNo, rollNo, studentName, maxMarks, markId, marksObtained, isAbsent, isMalpractice, isLocked, approvedBy, approvedOn, rowVersion }` |
| `GET /api/v1/exams/{examId}/marks/status` | `SA,EXC,HOD,MG` | `departmentId?` | `MarksCompletionStatusDto[]`: `{ courseId, courseCode, courseName, examTypeId, examTypeName, enteredCount, lockedCount, approvedCount }` |
| `POST /api/v1/exams/marks` | `SA,EXC,HOD,FAC` | `{ examId, courseId, examTypeId, maxMarks?, entries: [{ studentId, marksObtained?, isAbsent, isMalpractice }] }` | `200`: `{ "rowsSaved": 40 }` |
| `POST /api/v1/exams/marks/lock` | `SA,EXC,HOD,FAC` | `{ examId, courseId, examTypeId, sectionId? }` | `200`: `null` |
| `POST /api/v1/exams/marks/approve` | `SA,EXC,HOD` | `{ examId, courseId, examTypeId, sectionId? }` | `200`: `null` |
| `POST /api/v1/exams/marks/unlock` | `SA,EXC,HOD` | `{ examId, courseId, examTypeId, sectionId? }` | `200`: `null` |

### 11.5 Results, Analytics & Revaluations
- **`POST /api/v1/exams/{examId}/results/process`** (`SA,EXC`): Body `{ "programId": 1, "semester": 1 }` -> `data: { "processedCount": 40 }`.
- **`POST /api/v1/exams/{examId}/results/publish`** (`SA,EXC`): *(no body)* -> `data: { "publishedCount": 40 }`.
- **`GET /api/v1/exams/results/student?studentId=&examId=`** (`SA,RG,EXC,MG,HOD,STU,PAR`):
  - **Response `data: StudentResultViewDto`:** `{ results: StudentResultHeaderDto[], details: StudentResultDetailDto[] }`:
    - Header: `{ resultId, examId, examName, semesterNo, enrolmentNo, rollNo, studentName, programCode, programName, totalMarks, percentage, sgpa, cgpa, resultStatus, backlogCount, publishedOn }`
    - Detail: `{ resultDetailId, courseId, courseCode, courseName, credits, internalMarks, externalMarks, totalMarks, grade, gradePoint, isPass }`
- **`GET /api/v1/exams/{examId}/analytics`** (`SA,RG,EXC,MG,HOD`):
  - **Response `data: ExamAnalyticsDto`:** `{ overview: { totalStudents, passedCount, failedCount, withheldCount, passPercent, averageSgpa }, gradeDistribution: [{ grade, subjectGradeCount }], subjectPerformance: [{ courseId, courseCode, courseName, appearedCount, passedCount, passPercent, averageMarks }], toppers: [{ studentId, enrolmentNo, studentName, totalMarks, percentage, sgpa, cgpa }] }`.
- **`GET /api/v1/exams/revaluations?examId=&status=`** (`SA,EXC,HOD,STU`):
  - **Response `data: RevaluationDto[]`:** `{ revaluationId, markId, examId, studentId, enrolmentNo, studentName, courseCode, courseName, oldMarks, newMarks, status, remarks, decisionBy, decisionOn, rowVersion }`.
- **`POST /api/v1/exams/revaluations`** (`SA,STU`): Body `{ "markId": 120, "remarks": "Please recheck Q4 total" }` -> `201`: `{ "revaluationId": 3 }`.
- **`PATCH /api/v1/exams/revaluations/{id}/decision`** (`SA,EXC`): Body `{ "decision": "Approved", "newMarks": 78.0, "remarks": "Rechecked", "rowVersion": "..." }` -> `200`: `null`.

---

## 12. Fees, Concessions, Payments, Refunds & Tally

### 12.1 Fee Heads & Fee Structures
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/fees/heads` | `SA,RG,MG,ACC` | `PagedRequest` | `PagedResult<FeeHeadDto>`: `{ feeHeadId, code, name, headType, active, rowVersion }` |
| `POST /api/v1/fees/heads` | `SA,ACC` | `{ feeHeadId?, code, name, headType="Tuition", rowVersion? }` | `200`: `{ "feeHeadId": 6 }` |
| `GET /api/v1/fees/structures` | `SA,RG,MG,ACC` | `programId?`, `academicYearId?` | `FeeStructureDto[]`: `{ feeStructureId, programId, programCode, programName, academicYearId, academicYearName, yearNo, category, name, rowVersion }` |
| `GET /api/v1/fees/structures/{id}` | `SA,RG,MG,ACC` | *(none)* | `FeeStructureWithDetailsDto`: `{ header: FeeStructureDto, details: [{ feeStructureDetailId, feeStructureId, feeHeadId, feeHeadCode, feeHeadName, term, amount, dueDate, rowVersion }] }` |
| `POST /api/v1/fees/structures` | `SA,ACC` | `{ feeStructureId?, programId, academicYearId, yearNo=1, category="GEN", name, rowVersion? }` | `200`: `{ "feeStructureId": 2 }` |
| `DELETE /api/v1/fees/structures/{id}` | `SA,ACC` | *(none)* | `200`: `null` |
| `POST /api/v1/fees/structures/details` | `SA,ACC` | `{ feeStructureDetailId?, feeStructureId, feeHeadId, term=1, amount, dueDate }` | `200`: `{ "feeStructureDetailId": 9 }` |
| `DELETE /api/v1/fees/structures/details/{detailId}` | `SA,ACC` | *(none)* | `200`: `null` |

### 12.2 Demands & Student Dues
- **`POST /api/v1/fees/demands/generate`** (`SA,ACC`): Body `{ "academicYearId": 1, "programId": 1, "term": 1 }` -> `200`: `{ "demandsCreated": 25 }`.
- **`GET /api/v1/fees/demands`** (`SA,RG,MG,ACC`): Query `academicYearId?`, `programId?`, `studentId?`, `status?`, `PagedRequest` -> `PagedResult<StudentFeeDemandItemDto>`: `{ demandId, studentId, enrolmentNo, studentName, programCode, academicYearId, academicYearName, term, feeHeadCode, feeHeadName, sourceType, amount, concessionAmount, lateFee, paidAmount, balanceDue, dueDate, status, rowVersion }`.
- **`GET /api/v1/fees/dues?studentId=`** (`SA,RG,MG,ACC,STU,PAR`):
  - **Response `data: StudentDuesSummaryDto`:** `{ totals: { totalGross, totalConcession, totalLateFee, totalPaid, totalBalanceDue }, items: StudentFeeDemandItemDto[] }`.

### 12.3 Concessions
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/fees/concessions` | `SA,RG,MG,ACC` | `studentId?`, `status?` | `ConcessionDto[]`: `{ concessionId, studentId, enrolmentNo, studentName, feeHeadId, feeHeadCode, feeHeadName, academicYearId, type, amountOrPercent, isPercent, reason, status, approvedBy, decisionOn, remarks }` |
| `POST /api/v1/fees/concessions` | `SA,ACC` | `{ studentId, feeHeadId, academicYearId, type="Scholarship", amountOrPercent, isPercent, reason }` | `201`: `{ "concessionId": 2 }` |
| `PATCH /api/v1/fees/concessions/{id}/decision` | `SA,MG,RG` | `{ "decision": "Approved", "remarks": "Merit scholarship" }` | `200`: `null` |

### 12.4 Payments, Online Checkout, Webhooks & Receipts
- **Counter Fee Collection — `POST /api/v1/fees/payments/collect`** (`SA,ACC`):
  - Optional header: `Idempotency-Key: <uuid>`
  - **Request (`CollectCounterPaymentRequest`):**
```json
{
  "studentId": 1,
  "amount": 50000.00,
  "mode": "Cash",
  "idempotencyKey": "optional-if-not-in-header",
  "allocations": [
    { "demandId": 1, "amount": 50000.00 }
  ]
}
```
  - **Response (`201 Created` — `data: PaymentCreatedDto`):** `{ "paymentId": 12, "receiptNo": "RCP-26-000012", "status": "Settled", "gatewayOrderId": null, "totalAmount": 50000.00 }`.

- **Online Payment Initiate — `POST /api/v1/fees/payments/online/initiate`** (`SA,ACC,STU,PAR`):
  - Optional header: `Idempotency-Key: <uuid>`
  - **Request (`OnlinePaymentInitiateRequest`):**
```json
{
  "studentId": 1,
  "applicationId": null,
  "amount": 25000.00,
  "idempotencyKey": null,
  "returnUrl": "/Fees/OnlinePayment/Callback",
  "customerName": "Ananya Sharma",
  "customerEmail": "ananya.s@cms.edu.in",
  "customerPhone": "9876543210",
  "allocations": [
    { "demandId": 2, "amount": 25000.00 }
  ]
}
```
  - **Response (`201 Created` — `data: OnlinePaymentInitiateResponse`):** `{ paymentId, receiptNo, status, gatewayOrderId, checkoutUrl, provider, totalAmount }`.

- **Payment Gateway Webhook — `POST /api/v1/fees/payments/webhook/{provider?}`** (`[AllowAnonymous]` — requires tenant header/subdomain; defaults `provider` to `"FakeSandbox"`):
  - **Headers:** `X-Webhook-Signature` or `X-Razorpay-Signature`
  - **Raw JSON Body (`PaymentWebhookPayload`):** `{ "eventId": "evt_1", "orderId": "order_123", "transactionId": "pay_123", "captureStatus": "Captured" }`
  - **Response (`200 OK` — `data: WebhookProcessResultDto`):** `{ eventId, outcome, paymentId, receiptNo }`.

- **Search Payments — `GET /api/v1/fees/payments`** (`SA,MG,ACC,STU,PAR`):
  - **Query:** `studentId?`, `mode?`, `status?`, `fromDate?`, `toDate?`, `PagedRequest`.
  - **Response `data: PagedResult<PaymentRegisterItemDto>`:** `{ paymentId, receiptNo, studentId, enrolmentNo, payerName, applicationId, mode, totalAmount, paymentDate, gatewayOrderId, gatewayTxnId, status }`.

- **Get Payment Receipt — `GET /api/v1/fees/payments/{id}/receipt`** (`SA,MG,ACC,STU,PAR`):
  - **Response `data: PaymentReceiptDto`:** `{ paymentId, receiptNo, mode, totalAmount, paymentDate, gatewayOrderId, gatewayTxnId, status, studentId, enrolmentNo, studentName, programCode, programName, applicationNo, lines: [{ paymentDetailId, demandId, feeHeadCode, feeHeadName, term, amount }] }`.

### 12.5 Late Fees, Refunds, Finance Reports & Tally Export
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/fees/late-fee-rules` | `SA,MG,ACC` | `academicYearId?` | `LateFeeRuleDto[]`: `{ lateFeeRuleId, academicYearId, programId, feeHeadId, graceDays, calculationType, rateValue, maxCapAmount, isActive, rowVersion }` |
| `POST /api/v1/fees/late-fee-rules` | `SA,ACC` | `{ lateFeeRuleId?, academicYearId, programId?, feeHeadId?, graceDays, calculationType="FixedPerDay", rateValue, maxCapAmount?, isActive=true }` | `200`: `{ "lateFeeRuleId": 1 }` |
| `POST /api/v1/fees/late-fee-rules/apply` | `SA,ACC` | Query `academicYearId?`, `asOfDate?` | `200`: `{ "demandsUpdated": 4 }` |
| `GET /api/v1/fees/refunds` | `SA,MG,ACC` | `studentId?`, `status?` | `RefundDto[]`: `{ refundId, paymentId, receiptNo, studentId, enrolmentNo, studentName, amount, reason, status, approvedBy, refundedOn, gatewayRefundId, createdAt }` |
| `POST /api/v1/fees/refunds` | `SA,ACC` | `{ paymentId, amount, reason }` | `201`: `{ "refundId": 1 }` |
| `PATCH /api/v1/fees/refunds/{id}/decision` | `SA,MG,ACC` | `{ decision="Approved", gatewayRefundId? }` | `200`: `null` |
| `GET /api/v1/fees/reports/daily-collection` | `SA,MG,ACC` | `fromDate?`, `toDate?` | `DailyCollectionReportRow[]`: `{ collectionDate, mode, receiptCount, totalCollected }` |
| `GET /api/v1/fees/reports/head-wise` | `SA,MG,ACC` | `fromDate?`, `toDate?` | `HeadWiseReportRow[]`: `{ feeHeadId, feeHeadCode, feeHeadName, headType, receiptCount, totalCollected }` |
| `GET /api/v1/fees/reports/defaulters` | `SA,MG,ACC,EXC` | `academicYearId?`, `overdueOnly=true` | `DefaulterReportRow[]`: `{ studentId, enrolmentNo, studentName, programCode, currentSemesterNo, mobile, totalOutstanding, earliestDueDate }` |
| `POST /api/v1/fees/export/tally` | `SA,ACC` | `{ fromDate, toDate, exportType="TallyXml", isReExport=false, reExportReason? }` | `TallyExportResultDto`: `{ exportBatchId, recordCount, totalAmount, payloadHash, fileName, xmlContent }` |

---

## 13. Library OPAC, Books, Copies, Issues, Fines & Reservations

| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/library/opac` | `[Authorize]` | `search?`, `category?`, `availableOnly=false`, `PagedRequest` | `PagedResult<LibraryBookOpacDto>`: `{ bookId, isbn, title, author, publisher, category, edition, type, totalCopies, availableCopies }` |
| `GET /api/v1/library/books/{id}` | `[Authorize]` | *(none)* | `LibraryBookDetailDto`: `{ book: Books, copies: [{ copyId, bookId, barcode, rackLocation, status, rowVersion }] }` |
| `POST /api/v1/library/books` | `SA,LIB` | `{ bookId?, isbn?, title, author, publisher?, category="Computer Science", edition?, type="Book" }` | `200`: `{ "bookId": 5 }` |
| `DELETE /api/v1/library/books/{id}` | `SA,LIB` | *(none)* | `200`: `null` |
| `POST /api/v1/library/copies` | `SA,LIB` | `{ copyId?, bookId, barcode, rackLocation, copyStatus="Available", rowVersion? }` | `200`: `{ "copyId": 12 }` |
| `GET /api/v1/library/issues` | `SA,MG,LIB,STU,FAC` | `memberId?` | `LibraryIssueDto[]`: `{ issueId, copyId, barcode, bookId, title, author, memberId, issueDate, dueDate, returnDate, renewCount }` |
| `POST /api/v1/library/issues` | `SA,LIB` | `{ copyId, memberId, dueDate }` | `201`: `{ issueId, dueDate }` |
| `POST /api/v1/library/issues/{id}/return` | `SA,LIB` | `{ returnDate?, isLost=false, isDamaged=false, dailyFineRate=5.00, penaltyAmount=0.00 }` | `200`: `{ issueId, fineAmount, demandId }` |
| `POST /api/v1/library/issues/{id}/renew` | `SA,LIB,STU,FAC` | *(none)* | `200`: `LibraryIssueDto` |
| `GET /api/v1/library/fines` | `SA,MG,ACC,LIB,STU,PAR` | `memberId?`, `status?` | `LibraryFineDto[]`: `{ fineId, issueId, bookTitle, memberId, memberType, studentId, reason, amount, demandId, status, createdAt }` |
| `GET /api/v1/library/reservations` | `SA,MG,LIB,STU,FAC` | `bookId?`, `memberId?` | `LibraryReservationDto[]`: `{ reservationId, bookId, title, author, memberId, memberType, reservedOn, status }` |
| `POST /api/v1/library/reservations` | `SA,LIB,STU,FAC` | `{ bookId, memberId }` | `201`: `{ "reservationId": 4 }` |
| `DELETE /api/v1/library/reservations/{id}` | `SA,LIB,STU,FAC` | *(none)* | `200`: `null` |

---

## 14. Hostels & Mess Billing

| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/hostels` | `SA,RG,MG,WRD,ACC` | *(none)* | `HostelDto[]`: `{ hostelId, name, gender, wardenEmployeeId, wardenName, active, rowVersion }` |
| `POST /api/v1/hostels` | `SA,WRD` | `{ hostelId?, name, gender="Male", wardenEmployeeId?, rowVersion? }` | `200`: `{ "hostelId": 1 }` |
| `GET /api/v1/hostels/rooms` | `SA,RG,MG,WRD,ACC` | `hostelId?` | `HostelRoomDto[]`: `{ roomId, hostelId, hostelName, block, roomNo, bedCapacity, monthlyFee, occupiedBeds, active, rowVersion }` |
| `POST /api/v1/hostels/rooms` | `SA,WRD` | `{ roomId?, hostelId, block="A", roomNo, bedCapacity=2, monthlyFee=4000, rowVersion? }` | `200`: `{ "roomId": 5 }` |
| `GET /api/v1/hostels/occupancy` | `SA,RG,MG,WRD,ACC` | `hostelId?` | `HostelOccupancySummaryDto[]`: `{ hostelId, hostelName, gender, totalRooms, totalBeds, occupiedBeds, vacantBeds }` |
| `GET /api/v1/hostels/allocations` | `SA,RG,MG,WRD,ACC,STU,PAR` | `studentId?`, `hostelId?`, `activeOnly=true` | `HostelAllocationDto[]`: `{ allocationId, studentId, enrolmentNo, studentName, hostelId, hostelName, roomId, block, roomNo, monthlyFee, messCharge, fromDate, toDate }` |
| `POST /api/v1/hostels/allocations` | `SA,WRD` | `{ studentId, roomId, fromDate, messCharge=2500, academicYearId? }` | `201`: `{ "allocationId": 3 }` |
| `POST /api/v1/hostels/allocations/{id}/vacate` | `SA,WRD` | Query `vacateDate?` | `200`: `null` |
| `POST /api/v1/hostels/mess-charges` | `SA,WRD,ACC` | `{ hostelId?, billingMonth, dueDate?, academicYearId? }` | `200`: `{ "demandsCreated": 20 }` |

---

## 15. Transport Routes, Stops, Vehicles & Passes

| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/transport/routes` | `SA,RG,MG,WRD,ACC,STU,PAR` | *(none)* | `TransportRouteDto[]`: `{ routeId, name, fare, active, stopCount, totalCapacity, activeRiders, rowVersion }` |
| `POST /api/v1/transport/routes` | `SA,WRD` | `{ routeId?, name, fare }` | `200`: `{ "routeId": 1 }` |
| `GET /api/v1/transport/stops` | `SA,RG,MG,WRD,ACC,STU,PAR` | `routeId?` | `TransportStopDto[]`: `{ stopId, routeId, name, sequence, fare, active, rowVersion }` |
| `POST /api/v1/transport/stops` | `SA,WRD` | `{ stopId?, routeId, name, sequence=1, fare=1500 }` | `200`: `{ "stopId": 2 }` |
| `GET /api/v1/transport/vehicles` | `SA,RG,MG,WRD` | *(none)* | `TransportVehicleDto[]`: `{ vehicleId, regNo, capacity, driverName, driverMobile, routeId, routeName, active, rowVersion }` |
| `POST /api/v1/transport/vehicles` | `SA,WRD` | `{ vehicleId?, regNo, capacity=40, driverName, driverMobile, routeId? }` | `200`: `{ "vehicleId": 1 }` |
| `GET /api/v1/transport/allocations` | `SA,RG,MG,WRD,ACC,STU,PAR` | `routeId?`, `studentId?`, `activeOnly=true` | `TransportAllocationDto[]`: `{ transportAllocationId, studentId, enrolmentNo, studentName, routeId, routeName, stopId, stopName, fare, fromDate, toDate }` |
| `POST /api/v1/transport/allocations` | `SA,WRD` | `{ studentId, routeId, stopId, fromDate, academicYearId? }` | `201`: `{ "transportAllocationId": 4 }` |
| `POST /api/v1/transport/allocations/{id}/vacate` | `SA,WRD` | Query `vacateDate?` | `200`: `null` |

---

## 16. Communication (Notices, Notifications, Templates, Events & Grievances)

### 16.1 Notices, Notifications, Templates & Events
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/communication/notices` | `[Authorize]` | *(none)* | `NoticeDto[]`: `{ noticeId, title, body, publishOn, expiresOn, attachmentPath, status, createdBy, createdAt }` |
| `POST /api/v1/communication/notices` | `SA,RG,MG,HOD,EXC` | `{ noticeId?, title, body, publishOn?, expiresOn?, attachmentPath?, status="Published", targets: [{ targetType="All", targetId? }], channels: ["InApp"] }` | `200`: `{ noticeId, notificationsQueued }` |
| `DELETE /api/v1/communication/notices/{id}` | `SA,RG,MG` | *(none)* | `200`: `null` |
| `GET /api/v1/communication/notifications` | `[Authorize]` | `unreadOnly=false` | `InAppNotificationDto[]`: `{ notificationId, channel, title, message, status, readOn, createdAt }` |
| `PATCH /api/v1/communication/notifications/{id}/read` | `[Authorize]` | *(none)* | `200`: `null` |
| `POST /api/v1/communication/notifications/read-all` | `[Authorize]` | *(none)* | `200`: `null` |
| `GET /api/v1/communication/templates` | `SA,RG,MG` | *(none)* | `MessageTemplateDto[]`: `{ templateId, code, channel, subject, body, dltTemplateId, active }` |
| `POST /api/v1/communication/templates` | `SA,RG` | `{ templateId?, code, channel="Email", subject?, body, dltTemplateId? }` | `200`: `{ "templateId": 1 }` |
| `GET /api/v1/communication/events` | `[Authorize]` | *(none)* | `CampusEventDto[]`: `{ eventId, title, description, startOn, endOn, audience, active }` |
| `POST /api/v1/communication/events` | `SA,RG,MG,HOD` | `{ eventId?, title, description?, startOn, endOn, audience="All" }` | `200`: `{ "eventId": 1 }` |

### 16.2 Grievances & Tickets
| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/communication/grievances` | `[Authorize]` | `status?`, `category?` | `GrievanceDto[]`: `{ ticketId, ticketNo, raisedByUserId, raisedByUserName, studentId, category, subject, description, priority, status, assignedToUserId, assignedToUserName, resolutionRemarks, resolvedOn, createdAt }` |
| `GET /api/v1/communication/grievances/{id}` | `[Authorize]` | *(none)* | `GrievanceDetailDto`: `{ ticket: GrievanceDto, comments: [{ commentId, ticketId, authorUserId, authorUserName, commentText, isInternalNote, attachmentPath, createdAt }] }` |
| `POST /api/v1/communication/grievances` | `[Authorize]` | `{ studentId?, category="Academic", subject, description, priority="Medium" }` | `201`: `GrievanceDto` |
| `POST /api/v1/communication/grievances/{id}/comments` | `[Authorize]` | `{ commentText, isInternalNote=false }` | `200`: `null` |
| `PATCH /api/v1/communication/grievances/{id}/status` | `SA,RG,MG,HOD,ACC,EXC,LIB,WRD` | `{ status="InProgress", assignedToUserId?, resolutionRemarks? }` | `200`: `null` |

---

## 17. Student & Parent Portal

| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/portal/wards` | `SA,STU,PAR` | *(none)* | `PortalWardDto[]`: `{ studentId, enrolmentNo, studentName, programCode, programName, currentSemesterNo, sectionName, isPrimary }` |
| `GET /api/v1/portal/dashboard` | `SA,RG,MG,STU,PAR` | `studentId?` | `PortalDashboardDto`: `{ student: PortalStudentSummaryDto?, todayTimetable: PortalTodaySlotDto[], courseAttendance: PortalCourseAttendanceDto[], latestResults: PortalLatestResultDto[], feeSummary: { totalBalanceDue, nextDueDate }, recentNotices: PortalNoticeItemDto[], overallAttendancePercent }` |
| `GET /api/v1/portal/downloads` | `SA,RG,MG,STU,PAR` | `studentId?` | `PortalDownloadsDto`: `{ receipts: PortalReceiptDownloadDto[], hallTickets: PortalHallTicketDownloadDto[], gradeCards: PortalGradeCardDownloadDto[] }` |
| `GET /api/v1/portal/profile-updates` | `SA,RG,MG,STU,PAR` | `studentId?` | `ProfileUpdateRequestDto[]`: `{ requestId, studentId, enrolmentNo, studentName, requestedByUserId, fieldName, oldValue, newValue, supportingDocPath, reason, status, reviewedBy, reviewedOn, reviewRemarks, createdAt, rowVersion }` |
| `POST /api/v1/portal/profile-updates` | `SA,STU,PAR` | `{ studentId?, fieldName, newValue, supportingDocPath?, reason? }` | `201`: `{ "requestId": 1 }` |
| `GET /api/v1/portal/profile-updates/queue` | `SA,RG` | `status="Pending"`, `PagedRequest` | `PagedResult<ProfileUpdateRequestDto>` |
| `PATCH /api/v1/portal/profile-updates/{id}/decision` | `SA,RG` | `{ decision="Approved", reviewRemarks?, rowVersion? }` | `200`: `null` |

---

## 18. Executive Reports, Payroll CSV & Audit Logs

| Endpoint | Auth | Request / Query | Response `data` |
|---|---|---|---|
| `GET /api/v1/reports/admin-dashboard` | `SA,RG,MG,HOD,ACC,EXC` | `academicYearId?` | `AdminDashboardDto`: `{ kpis: { activeStudents, activeEmployees, totalApplications, admittedApplications, totalFeeDemanded, totalFeeCollected, totalFeePending, overallAttendancePercent, publishedExams, openGrievances, availableBookCopies, hostelOccupiedBeds, transportActiveRiders }, programStats: [{ programId, programCode, programName, activeStudents, feeCollected, feePending }], monthlyCollectionTrend: [{ yearMonth, receiptCount, totalCollected }], admissionsFunnel: [{ status, applicationCount }] }` |
| `GET /api/v1/reports/student-strength` | `SA,RG,MG,HOD` | `academicYearId?`, `departmentId?`, `programId?` | `StudentStrengthReportRow[]`: `{ departmentCode, programCode, programName, currentSemesterNo, totalActive, maleCount, femaleCount, genCount, obcCount, scCount, stCount }` |
| `GET /api/v1/reports/attendance-compliance` | `SA,RG,MG,HOD` | `academicYearId?`, `departmentId?`, `programId?` | `AttendanceComplianceRow[]`: `{ programCode, semesterNo, sectionName, sessionsHeld, averageAttendancePercent }` |
| `GET /api/v1/reports/exam-performance` | `SA,RG,MG,EXC,HOD` | `academicYearId?`, `departmentId?`, `programId?`, `examId?` | `ExamPerformanceReportRow[]`: `{ examId, examName, programCode, semesterNo, status, totalResults, passedCount, failedCount, passPercent, averageSgpa }` |
| `GET /api/v1/reports/payroll-export` | `SA,RG,MG,ACC` | `academicYearId?`, `departmentId?`, `monthStart?` | `PayrollExportRow[]`: `{ employeeCode, employeeName, departmentCode, designation, employeeType, month, totalCalendarDays, workingDays, holidays, presentDays, paidLeaveDays, unpaidLopDays, payableDays }` |
| `GET /api/v1/reports/payroll-export/csv` | `SA,RG,MG,ACC` | `academicYearId?`, `departmentId?`, `monthStart?` | **Raw binary CSV file** (`Content-Type: text/csv`, filename `CMS_Payroll_YYYY_MM.csv`) — **not wrapped in `ApiResponse<T>`** |
| `GET /api/v1/audit-logs` | `SA,MG` | `entity?`, `entityId?`, `userId?`, `action?`, `fromDate?`, `toDate?`, `PagedRequest` | `PagedResult<AuditLogItemDto>`: `{ auditId, entity, entityId, action, oldValue, newValue, userId, actorUserName, correlationId, ipAddress, timestamp, createdBy, logs }` |

---

## 19. Secure Binary File Uploads & Downloads

All binary uploads run outside `wwwroot` under tenant-isolated `t-{tenantId}/` storage, validating extension allowlists, magic bytes (`FileSignatureValidator`), EICAR/malware signatures (`BasicSignatureMalwareScanner` -> `422 FILE_MALWARE_DETECTED`), and `MaxStorageMb` quota (`403 PLAN_STORAGE_QUOTA_EXCEEDED`).

| Endpoint | Auth | Request (`multipart/form-data` / Query) | Response |
|---|---|---|---|
| `POST /api/v1/files/upload` | `[Authorize]` | `?category=general` (default), `file` (`IFormFile`, request limit `12 MB`) | `201`: `FileUploadResult`: `{ storageKey, originalFileName, contentType, sizeBytes, sha256Hex, downloadUrl }` |
| `POST /api/v1/files/public-upload` | `[AllowAnonymous]` *(Rate limit: `public-submit`)* | `?category=admission\|onboarding`, `file` (`IFormFile`, request limit `5 MB`) | `201`: `FileUploadResult` |
| `GET /api/v1/files/{storageKey}` | `[Authorize]` | Path catch-all `storageKey` | Binary file stream with `X-Content-Type-Options: nosniff` |
| `DELETE /api/v1/files/{storageKey}` | `SA,PSA,RG,ACC,COM,LIB` | Path catch-all `storageKey` | `200`: `ApiResponse` (`data: null`) |
