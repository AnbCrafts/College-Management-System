# CMS Backend API Reference — Platform SuperAdmin Side

> **Target Frontend:** Platform SuperAdmin UI (`CMS.SuperAdmin`, `https://localhost:7021` / `https://admin.academixone.com`)  
> **Backend API Version:** `v1` (`CMS.Api` on `.NET 10 LTS`)  
> **Serialization:** JSON `camelCase` (`System.Text.Json`, `JsonSerializerDefaults.Web`)  
> **Total Endpoints Covered:** `13` Platform SuperAdmin endpoints (`/api/v1/platform/*`) + `2` Health endpoints *(with Public SaaS Stripe Onboarding companion notes)*  
> **Companion Tenant/Public Doc:** See [API_REFERENCE_USERS_AND_TENANT.md](./API_REFERENCE_USERS_AND_TENANT.md) for `/api/v1/public/*` and tenant-scoped `/api/v1/*` endpoints.

---

## Table of Contents
- [0. Global Integration Conventions](#0-global-integration-conventions)
  - [0.1 Base URLs & CORS](#01-base-urls--cors)
  - [0.2 Authentication, Claims & Isolation Guardrails](#02-authentication-claims--isolation-guardrails)
  - [0.3 Standard Response Envelope & Pagination](#03-standard-response-envelope--pagination)
  - [0.4 HTTP Status Codes & Error Codes](#04-http-status-codes--error-codes)
- [1. Health & Diagnostics](#1-health--diagnostics)
- [2. Platform Authentication](#2-platform-authentication)
- [3. Platform Dashboard & Cross-Tenant Activity](#3-platform-dashboard--cross-tenant-activity)
- [4. Subscription Plans](#4-subscription-plans)
- [5. College Onboarding Verification, Stripe Payment & Provisioning](#5-college-onboarding-verification-stripe-payment--provisioning)
- [6. College Tenants & Lifecycle Management](#6-college-tenants--lifecycle-management)
- [Appendix A. Public Discovery, Onboarding Stripe Flow & Tenant Usage Endpoints](#appendix-a-public-discovery-onboarding-stripe-flow--tenant-usage-endpoints)

---

## 0. Global Integration Conventions

### 0.1 Base URLs & CORS
- **Local Dev API Base URL:** `https://localhost:7101` or `http://localhost:5101` (from `CMS.Api/Properties/launchSettings.json`)
- **Production API Base URL:** `https://api.academixone.com`
- **All API paths below are relative to the Base URL** (e.g., `/api/v1/platform/auth/login`).
- **CORS:** Server-side BFF calls from `CMS.SuperAdmin` (`HttpClient`) do not require browser CORS. For browser SPAs, ensure the frontend origin (e.g., `http://localhost:5174` / `https://admin.academixone.com`) is listed in `Cors:AllowedOrigins` in `CMS.Api` configuration.

### 0.2 Authentication, Claims & Isolation Guardrails
- **Auth Policy:** All protected `/api/v1/platform/*` endpoints enforce `[Authorize(Policy = "PlatformAdmin")]`, requiring:
  - Role claim = `"PSA"` (Platform SuperAdmin)
  - `"scope"` claim = `"platform"`
  - `"tid"` claim = `"0"`
- **Do NOT Send Tenant Headers:** Do not send `X-Tenant-Slug` or `X-College-Code` from the SuperAdmin UI; `TenantResolutionMiddleware` automatically puts authenticated `PSA` tokens into **Platform Mode** (`IsPlatformContext = true`, `TenantId = 0`).
- **Cross-Boundary Enforcement:**
  - Any tenant user (`SA`, `MG`, `RG`, etc.) calling `/api/v1/platform/*` immediately receives `403 Forbidden`.
  - Refresh tokens are not issued for `PSA` (`tokens.refreshToken` is `""` and `tokens.tokenFamilyId` is `"00000000-0000-0000-0000-000000000000"`). When `expiresAtUtc` approaches/expires, prompt the SuperAdmin to re-authenticate via `POST /api/v1/platform/auth/login`.
- **Optional Request Header:** `X-Correlation-Id: <uuid>` (echoed in response headers and logged to audit trail).

### 0.3 Standard Response Envelope & Pagination

Every endpoint returns `ApiResponse<T>`:

```json
{
  "success": true,
  "message": "Human-readable summary message.",
  "data": {},
  "errors": [],
  "traceId": "0HN12345ABCDEF"
}
```

When an endpoint returns `ApiResponse` without a payload (e.g., `DELETE`, `PATCH`, `reject`), `data` is `null`.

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
  "totalCount": 5,
  "totalPages": 1,
  "hasPreviousPage": false,
  "hasNextPage": false
}
```

**Data Type Serialization Conventions:**
- `DateTime`: ISO-8601 UTC string (`"2026-12-04T05:30:00Z"`)
- `byte[]? RowVersion`: Base64 string or `null` (pass back on updates/approvals/rejections for optimistic concurrency checks)

### 0.4 HTTP Status Codes & Error Codes

On failure (`4xx` / `5xx`), `ExceptionMiddleware` returns:

```json
{
  "success": false,
  "message": "Onboarding request has already been processed.",
  "data": null,
  "errors": [
    {
      "field": null,
      "code": "CONFLICT",
      "message": "Onboarding request has already been processed."
    }
  ],
  "traceId": "0HN12345ABCDEF"
}
```

| HTTP Status | Meaning / Typical `code` |
|---|---|
| `200 OK` | Request succeeded |
| `201 Created` | Resource created (`Location` header set) |
| `400 Bad Request` | `VALIDATION_ERROR`, `INVALID_INPUT`, `WEAK_PASSWORD`, `INVALID_STATUS`, `PAYMENT_NOT_COMPLETED`, `PLT_INVALID_PLAN` (invalid target plan or weak `adminTempPassword`) |
| `401 Unauthorized` | `INVALID_CREDENTIALS`, missing/expired JWT, or invalidated `SecurityStamp` |
| `403 Forbidden` | `ACCOUNT_INACTIVE`, `INVALID_WEBHOOK_SIGNATURE`, or non-`PSA` token attempting `/api/v1/platform/*` |
| `404 Not Found` | `NOT_FOUND` (plan, onboarding request, or tenant ID does not exist) |
| `409 Conflict` | Duplicate approval (`Onboarding request has already been processed`), duplicate slug/college code, duplicate plan code, or `rowVersion` concurrency conflict |
| `423 Locked` | `ACCOUNT_LOCKED` (after 5 failed platform login attempts) |
| `429 Too Many Requests` | `RATE_LIMIT_EXCEEDED` (auth login endpoint rate-limited; includes `Retry-After`) |
| `500 Internal Server Error` | `INTERNAL_ERROR` |
| `503 Service Unavailable` | `DB_UNAVAILABLE` |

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

---

## 2. Platform Authentication

### 2.1 Platform SuperAdmin Login
- **Method & URL:** `POST /api/v1/platform/auth/login`
- **Auth:** Anonymous
- **Request Body (`PlatformLoginRequest`):**
```json
{
  "userName": "platform.admin",
  "password": "Cms@12345"
}
```
- **Response (`200 OK` — `data: PlatformAuthResult`):**
```json
{
  "success": true,
  "message": "Platform administrator authenticated.",
  "data": {
    "tokens": {
      "accessToken": "eyJhbGciOiJIUzI1NiIs...",
      "refreshToken": "",
      "expiresAtUtc": "2026-12-04T06:00:00Z",
      "tokenFamilyId": "00000000-0000-0000-0000-000000000000"
    },
    "user": {
      "platformUserId": 1,
      "userName": "platform.admin",
      "email": "superadmin@academixone.com",
      "roleCode": "PSA"
    }
  },
  "errors": [],
  "traceId": "..."
}
```
- **Error Cases:**
  - `400 INVALID_INPUT` (missing username/password)
  - `401 INVALID_CREDENTIALS`
  - `403 ACCOUNT_INACTIVE`
  - `423 ACCOUNT_LOCKED` (after 5 failed attempts)

---

## 3. Platform Dashboard & Cross-Tenant Activity

### 3.1 Get Platform Overview Dashboard
- **Method & URL:** `GET /api/v1/platform/dashboard`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Response (`200 OK` — `data: PlatformDashboardDto`):**
```json
{
  "success": true,
  "message": "Platform overview loaded.",
  "data": {
    "activeColleges": 4,
    "suspendedColleges": 1,
    "pendingOnboardingApprovals": 2,
    "totalPlatformRevenueInr": 349960.00,
    "totalStudentsAcrossColleges": 1280,
    "totalStaffAcrossColleges": 95,
    "tenantsByPlan": [
      {
        "planId": 1,
        "planCode": "STARTER",
        "planName": "Starter Campus",
        "tenantCount": 1
      },
      {
        "planId": 2,
        "planCode": "GROWTH",
        "planName": "Growth Campus",
        "tenantCount": 2
      }
    ],
    "recentActivity": [
      {
        "auditId": 412,
        "tenantId": 1,
        "collegeName": "AcademixOne Institute of Technology",
        "slug": "academixone",
        "entity": "Students",
        "entityId": "42",
        "action": "ConfirmAdmission",
        "createdBy": "registrar",
        "timestamp": "2026-12-04T05:12:00Z"
      }
    ]
  },
  "errors": [],
  "traceId": "..."
}
```

---

## 4. Subscription Plans

### 4.1 List All Subscription Plans (Public & Private)
- **Method & URL:** `GET /api/v1/platform/plans`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Response (`200 OK` — `data: SubscriptionPlanDto[]`):**
```json
{
  "success": true,
  "message": "All subscription plans loaded.",
  "data": [
    {
      "planId": 1,
      "code": "STARTER",
      "name": "Starter Campus",
      "description": "Core SIS, Admissions & Fees",
      "monthlyPriceInr": 4999.00,
      "annualPriceInr": 49990.00,
      "maxStudents": 1000,
      "maxStaff": 100,
      "maxStorageMb": 5120,
      "enabledModulesJson": "[\"ADM\",\"SIS\",\"ATT\",\"FEE\",\"COM\"]",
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

### 4.2 Create Subscription Plan
- **Method & URL:** `POST /api/v1/platform/plans`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Request Body (`PlanUpsertRequest`):**
```json
{
  "code": "PRO_AI",
  "name": "Pro Campus",
  "description": "Full ERP suite for autonomous institutions",
  "monthlyPriceInr": 14999.00,
  "annualPriceInr": 149990.00,
  "maxStudents": 10000,
  "maxStaff": 1000,
  "maxStorageMb": 51200,
  "enabledModulesJson": "[\"ADM\",\"SIS\",\"FAC\",\"TT\",\"ATT\",\"EXM\",\"FEE\",\"LIB\",\"HST\",\"TRN\",\"COM\",\"POR\",\"RPT\"]",
  "isPublic": true
}
```
*(Note: `planId` is ignored and forced to `null` server-side on `POST`.)*
- **Response (`201 Created` — `data: SubscriptionPlanDto`):** Saved plan object (`Location: /api/v1/platform/plans/{planId}`).

### 4.3 Update Subscription Plan
- **Method & URL:** `PUT /api/v1/platform/plans/{planId}`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Route Params:** `planId` (`int`)
- **Request Body (`PlanUpsertRequest`):** Same fields as `4.2` plus `"rowVersion": "AAAAAAAAB9E="` *(recommended for optimistic concurrency)*. Server sets `planId` from route.
- **Response (`200 OK` — `data: SubscriptionPlanDto`):** Updated plan object.

### 4.4 Delete Subscription Plan
- **Method & URL:** `DELETE /api/v1/platform/plans/{planId}`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Route Params:** `planId` (`int`)
- **Response (`200 OK`):** `ApiResponse` (`data: null`).

---

## 5. College Onboarding Verification, Stripe Payment & Provisioning

### 5.1 List Onboarding Requests (Paged Queue)
- **Method & URL:** `GET /api/v1/platform/onboarding-requests`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Query Params:**
  - `status` (`string?`, e.g. `"PendingApproval" | "PaymentPending" | "Approved" | "Rejected"`)
  - `search` (`string?`)
  - `page` (`int`, default `1`)
  - `pageSize` (`int`, default `20`, max `100`)
- **Response (`200 OK` — `data: PagedResult<OnboardingRequestDto>`):**
```json
{
  "success": true,
  "message": "Onboarding requests loaded.",
  "data": {
    "items": [
      {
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
        "paymentReference": null,
        "paymentProofPath": null,
        "stripeSessionId": "cs_test_a1B2c3D4...",
        "paymentCheckoutUrl": "https://checkout.stripe.com/c/pay/cs_test_...",
        "paidOn": null,
        "status": "PaymentPending",
        "reviewedByPlatformUserId": 1,
        "reviewedOn": "2026-12-08T05:30:00Z",
        "reviewRemarks": "Institution details verified. Please complete Stripe subscription payment.",
        "provisionedTenantId": null,
        "provisionedSlug": null,
        "createdAt": "2026-12-08T05:25:00Z",
        "rowVersion": "AAAAAAAAB9I="
      }
    ],
    "page": 1,
    "pageSize": 20,
    "totalCount": 1,
    "totalPages": 1,
    "hasPreviousPage": false,
    "hasNextPage": false
  },
  "errors": [],
  "traceId": "..."
}
```
*(Note: On initial inquiry submission `status` is `"PendingApproval"` with `paymentReference`, `paymentProofPath`, `stripeSessionId`, `paymentCheckoutUrl`, and `paidOn` all `null`. After `verify`, `status` transitions to `"PaymentPending"` with `stripeSessionId` and `paymentCheckoutUrl` populated. Once Stripe payment succeeds, `paymentReference` stores the Stripe PaymentIntent/Session ID, `paidOn` is set, and `status` becomes `"Approved"` with `provisionedTenantId` and `provisionedSlug` populated.)*

### 5.2 Get Onboarding Request by ID
- **Method & URL:** `GET /api/v1/platform/onboarding-requests/{id}`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Route Params:** `id` (`long` onboardingRequestId)
- **Response (`200 OK` — `data: OnboardingRequestDto`):** Single `OnboardingRequestDto` object as shown in `5.1`.

### 5.3 Verify Onboarding Request & Issue Stripe Payment Link
- **Method & URL:** `POST /api/v1/platform/onboarding-requests/{id}/verify`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Route Params:** `id` (`long` onboardingRequestId)
- **Side Effects:** Validates that status is `"PendingApproval"` or `"PaymentPending"`, creates (or re-issues) a Stripe Checkout Session for `quotedAmountInr` INR (`success_url`: `{webBaseUrl}/Onboarding/PaymentSuccess?session_id={CHECKOUT_SESSION_ID}`, `cancel_url`: `{webBaseUrl}/Onboarding/Track?collegeName=...&collegeCode=...`), transitions status to `"PaymentPending"`, and emails the verification + Stripe Checkout URL to `officialEmail`. When Stripe payment completes (via `POST /api/v1/public/onboarding-requests/stripe/complete` or `stripe-webhook`), the tenant and initial `admin` user are automatically provisioned and invoices/credentials are dispatched.
- **Request Body (`OnboardingVerifyRequest`):**
```json
{
  "reviewRemarks": "Institution details verified. Please complete Stripe subscription payment.",
  "webBaseUrl": "https://localhost:7011",
  "rowVersion": "AAAAAAAAB9I="
}
```
*(Note: `reviewRemarks`, `webBaseUrl`, and `rowVersion` are all optional. If `webBaseUrl` is omitted or `null`, the API falls back to `CMS:SaaS:WebBaseUrl`.)*
- **Response (`200 OK` — `data: OnboardingVerifyResult`):**
```json
{
  "success": true,
  "message": "Onboarding request verified and Stripe payment link issued.",
  "data": {
    "onboardingRequestId": 12,
    "status": "PaymentPending",
    "stripeSessionId": "cs_test_a1B2c3D4...",
    "paymentCheckoutUrl": "https://checkout.stripe.com/c/pay/cs_test_..."
  },
  "errors": [],
  "traceId": "..."
}
```
- **Conflict Behavior:** Attempting to verify an already-`Approved` or `Rejected` request, or passing a stale `rowVersion`, returns **`409 Conflict`**.

### 5.4 Approve Onboarding Request & Provision College Tenant (Manual Offline Override)
- **Method & URL:** `POST /api/v1/platform/onboarding-requests/{id}/approve`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Route Params:** `id` (`long` onboardingRequestId)
- **Use Case:** Bypasses Stripe Checkout for offline/enterprise contracts directly from `"PendingApproval"`.
- **Side Effects (Atomic SQL Transaction):** Creates `Tenants`, `TenantSubscriptions`, paid `TenantInvoices`, `TenantSequences`, `InstitutionProfile`, default 11 `Roles` + `RolePermissions`, default `GradeScheme` (`CBCS-10PT`), initial `AcademicYear`, College Admin `Users` account (`MustChangePassword = 1`), and queues welcome email/notification.
- **Request Body (`OnboardingApproveRequest`):**
```json
{
  "adminUserName": "admin",
  "adminEmail": "admin@mitaoe.edu.in",
  "adminTempPassword": "Temp@Password123",
  "reviewRemarks": "Manually approved by SuperAdmin",
  "rowVersion": "AAAAAAAAB9I="
}
```
*(Validation: `adminTempPassword` must be `>= 8` chars and contain uppercase, lowercase, and numeric characters; otherwise returns `400 WEAK_PASSWORD`.)*
- **Response (`200 OK` — `data: OnboardingApproveResult`):**
```json
{
  "success": true,
  "message": "Onboarding approved and college tenant provisioned.",
  "data": {
    "onboardingRequestId": 12,
    "provisionedTenantId": 6,
    "adminUserName": "admin",
    "reviewRemarks": "Manually approved by SuperAdmin"
  },
  "errors": [],
  "traceId": "..."
}
```
- **Conflict Behavior:** Attempting to approve an already-approved or rejected request returns **`409 Conflict`**.

### 5.5 Reject Onboarding Request
- **Method & URL:** `POST /api/v1/platform/onboarding-requests/{id}/reject`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Route Params:** `id` (`long` onboardingRequestId)
- **Request Body (`OnboardingRejectRequest`):**
```json
{
  "reviewRemarks": "Institution domain could not be verified; please resubmit.",
  "rowVersion": "AAAAAAAAB9I="
}
```
*(Validation: `reviewRemarks` is required; `400 INVALID_INPUT` if empty. Works on `"PendingApproval"` and `"PaymentPending"`; returns `409` if already provisioned/rejected or `rowVersion` changed.)*
- **Response (`200 OK`):** `ApiResponse` (`data: null`, `"message": "Onboarding request rejected."`).

---

## 6. College Tenants & Lifecycle Management

### 6.1 List College Tenants & Activity Metrics
- **Method & URL:** `GET /api/v1/platform/tenants`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Query Params:**
  - `search` (`string?` — matches name, slug, or college code)
  - `status` (`string?` — `"Active" | "Suspended" | "Expired" | "Archived"`)
  - `planId` (`int?`)
  - `page` (`int`, default `1`)
  - `pageSize` (`int`, default `20`, max `100`)
- **Response (`200 OK` — `data: PagedResult<TenantSummaryDto>`):**
```json
{
  "success": true,
  "message": "College tenants loaded.",
  "data": {
    "items": [
      {
        "tenantId": 1,
        "slug": "academixone",
        "collegeCode": "ACADEMIXONE",
        "name": "AcademixOne Institute of Technology",
        "status": "Active",
        "planId": 3,
        "planCode": "ENTERPRISE",
        "planName": "Enterprise University",
        "maxStudents": 25000,
        "maxStaff": 2500,
        "subscriptionStartsOn": "2026-01-01T00:00:00Z",
        "subscriptionEndsOn": "2027-06-30T00:00:00Z",
        "activeStudents": 2,
        "activeStaff": 2,
        "activeUsers": 11,
        "collegeFeeCollectedInr": 65000.00,
        "lastUserActivityUtc": "2026-12-04T05:15:00Z",
        "createdAt": "2026-12-03T10:00:00Z",
        "rowVersion": "AAAAAAAAB9M="
      }
    ],
    "page": 1,
    "pageSize": 20,
    "totalCount": 1,
    "totalPages": 1,
    "hasPreviousPage": false,
    "hasNextPage": false
  },
  "errors": [],
  "traceId": "..."
}
```

### 6.2 Update Tenant Status, Subscription Plan or Renewal Date
- **Method & URL:** `PATCH /api/v1/platform/tenants/{tenantId}`
- **Auth:** `[Authorize(Policy = "PlatformAdmin")]`
- **Route Params:** `tenantId` (`int`)
- **Request Body (`TenantUpdateStatusRequest`):** All fields optional depending on action (suspend/activate/upgrade plan/extend expiry):
```json
{
  "newStatus": "Suspended",
  "newPlanId": null,
  "subscriptionEndsOn": null,
  "reason": "Subscription invoice overdue",
  "rowVersion": "AAAAAAAAB9M="
}
```
*(Allowed `newStatus`: `"Active" | "Suspended" | "Expired" | "Archived"`. Updating `newPlanId` or `subscriptionEndsOn` syncs the active `CMS.TenantSubscriptions` record and immediately evicts tenant cache; setting `"Suspended"` or past `subscriptionEndsOn` immediately blocks both new logins and already-issued active tenant JWTs with `403 TENANT_INACTIVE` / `SUBSCRIPTION_EXPIRED`.)*
- **Response (`200 OK`):** `ApiResponse` (`data: null`, `"message": "College tenant updated."`).

---

## Appendix A. Public Discovery, Onboarding Stripe Flow & Tenant Usage Endpoints

Available anonymously for college onboarding, status tracking, Stripe Checkout completion/webhook handling, and tenant discovery (companion doc: [API_REFERENCE_USERS_AND_TENANT.md](./API_REFERENCE_USERS_AND_TENANT.md#2-public-saas-plans-onboarding--tenant-discovery)):
- `GET /api/v1/public/plans` — Lists public `SubscriptionPlanDto[]` options.
- `POST /api/v1/files/public-upload?category=onboarding` — Optional anonymous onboarding file upload.
- `POST /api/v1/public/onboarding-requests` — Submits college inquiry (`OnboardingSubmitRequest` -> `OnboardingSubmitResult`), creating a `"PendingApproval"` record without requiring upfront payment details.
- `GET /api/v1/public/onboarding-requests/lookup?collegeName={collegeName}&collegeCode={collegeCode}` — Tracks onboarding status & payment link by exact College Name and College Code (`OnboardingRequestDto`).
- `GET /api/v1/public/onboarding-requests/{requestNo}` — Looks up onboarding request status by `requestNo` (`OnboardingRequestDto`).
- `POST /api/v1/public/onboarding-requests/{id}/refresh-checkout?webBaseUrl={webBaseUrl}` — Refreshes an expired Stripe Checkout Session for a `"PaymentPending"` request (`OnboardingVerifyResult`).
- `POST /api/v1/public/onboarding-requests/stripe/complete` — Verifies Stripe Checkout `sessionId` (`OnboardingStripeCompleteRequest`), provisions the tenant + invoice + temporary `admin` credentials if not yet provisioned via webhook, and returns `OnboardingPaymentReceiptDto` (revealing `tempPassword` once).
- `POST /api/v1/public/onboarding-requests/stripe-webhook` — Stripe webhook receiver (`Stripe-Signature` verified for `checkout.session.completed` and `checkout.session.async_payment_succeeded`; returns `{ "received": true }`).
- `GET /api/v1/public/tenants/resolve?slug={slug}&collegeCode={code}` — Resolves tenant metadata (`TenantResolutionDto`).
- Tenant-side live quota & expiry inspection (`SA,MG,RG,HOD,ACC`): `GET /api/v1/institution-profile/usage` (`TenantPlanUsageDto`).
