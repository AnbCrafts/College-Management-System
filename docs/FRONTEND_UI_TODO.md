# Frontend & UI Integration TODO Handoff

This document tracks all **UI, Razor View, and Frontend API Integration** issues identified during our multi-tenant & end-to-end backend audit. The backend stored procedures and API endpoints supporting these flows are already complete and verified.

---

## 1. Navigation & Module Gating Bug (`CMS.Web`)
- **File:** [src/CMS.Web/Views/Shared/_Layout.cshtml](file:///d:/Anubhaw/Projects/CMS/src/CMS.Web/Views/Shared/_Layout.cshtml#L176-L188)
- **Issue:** Sidebar uses `HasMod("SIS")` to gate **Students 360°** and **Promotions & Certificates**, whereas all SaaS subscription plans (`STARTER`, `GROWTH`, `ENTERPRISE`) emit `"STU"` in `EnabledModulesJson`.
- **Fix:** Update checks from `HasMod("SIS")` to `HasMod("STU") || HasMod("SIS")` so college users see student management pages.

---

## 2. College User & Role Management UI (`CMS.Web`)
- **Files:**
  - [src/CMS.Web/Areas/Admin/Controllers/UsersController.cs](file:///d:/Anubhaw/Projects/CMS/src/CMS.Web/Areas/Admin/Controllers/UsersController.cs)
  - [src/CMS.Web/Areas/Admin/Views/Users/Index.cshtml](file:///d:/Anubhaw/Projects/CMS/src/CMS.Web/Areas/Admin/Views/Users/Index.cshtml)
- **Issues:**
  1. Role dropdown hardcodes Tenant #1 IDs `3..9` (`RG`..`WRD`), omits `SA`, `MG`, `STU`, and `PAR`, and breaks on newly provisioned tenants (`TenantId >= 2`) whose `RoleId` values are higher (backend now enforces strict tenant ownership on `POST /api/v1/users`).
  2. Users grid does not render assigned roles (`RolesSummary`).
  3. No Edit User / Reassign Roles UI wired to `PUT /api/v1/users/{id}`.
- **Fix:**
  - Fetch tenant-scoped roles dynamically from `GET /api/v1/roles` inside `UsersController.Index` and pass `Model.Roles` to the view.
  - Display `user.RolesSummary` in the users table and add an Edit modal/drawer calling `PUT /api/v1/users/{id}`.

---

## 3. College Admin Onboarding Approval Credential Summary (`CMS.SuperAdmin`)
- **File:** [src/CMS.SuperAdmin/Views/OnboardingQueue/Detail.cshtml](file:///d:/Anubhaw/Projects/CMS/src/CMS.SuperAdmin/Views/OnboardingQueue/Detail.cshtml)
- **Issue:** After clicking **Approve & Provision**, credentials are shown only in a transient `TempData` flash message without a persistent summary card or copy-to-clipboard button.
- **Fix:** Render an explicit credential handoff card when `Status == "Approved"` (and from the immediate approval response) displaying:
  - Tenant ID, Slug, and College Code
  - Login Portal URL (with slug)
  - Admin Username & temporary password (immediately after approval, with one-click Copy button and warning to rotate on first login)

---

## 4. SuperAdmin Tenants Directory Missing Staff Quota (`CMS.SuperAdmin`)
- **File:** [src/CMS.SuperAdmin/Views/Tenants/Index.cshtml](file:///d:/Anubhaw/Projects/CMS/src/CMS.SuperAdmin/Views/Tenants/Index.cshtml#L37)
- **Issue:** Tenants table renders `ActiveStudents / MaxStudents` but omits `ActiveStaff / MaxStaff` (already returned by `GET /api/v1/platform/tenants`).
- **Fix:** Display both `ActiveStudents / MaxStudents` and `ActiveStaff / MaxStaff` progress/badge columns, plus quick Plan Change modal calling `PATCH /api/v1/platform/tenants/{tenantId}`.

---

## 5. College Admin Dashboard Plan & Quota Usage Widget (`CMS.Web`)
- **File:** [src/CMS.Web/Areas/Dashboard/Views/Home/Index.cshtml](file:///d:/Anubhaw/Projects/CMS/src/CMS.Web/Areas/Dashboard/Views/Home/Index.cshtml)
- **New Backend API Available:** `GET /api/v1/institution-profile/usage` (authorized for `SA,MG,RG,HOD,ACC`, returns `TenantPlanUsageDto`: `PlanCode`, `PlanName`, `TenantStatus`, `SubscriptionEndsOn`, `EnabledModules`, `ActiveStudents`, `MaxStudents`, `ActiveStaff`, `MaxStaff`, `UsedStorageBytes`, `MaxStorageMb`).
- **Fix:** Add a **Subscription & Quotas** card on the College Admin dashboard showing current plan name/expiry, enabled modules chips, and Student / Staff / Storage usage progress bars with warning styling above 85% utilization.

---

## 6. File Upload Forms Multipart Integration (`CMS.Web`)
- **Files:** `Institution` settings view, `Admissions` application form, and `Communication/Notices` attachment view.
- **Backend API Available:**
  - Authenticated uploads: `POST /api/v1/files/upload?category=general|notice|document` (`IFormFile file` -> returns `filePath` & `downloadUrl`, enforces magic-bytes, EICAR/malware scan, and `MaxStorageMb`).
  - Public onboarding/admission uploads: `POST /api/v1/files/public-upload?category=admission|onboarding`.
- **Fix:** Replace plain text path `<input type="text">` controls with `<input type="file">` controls uploading via multipart `FormData` first, storing the returned `filePath` in the hidden/bound field.

---

## 7. Production Deployment Pre-Flight (`CMS.Web`)
- **Files:** [src/CMS.Web/Controllers/AccountController.cs](file:///d:/Anubhaw/Projects/CMS/src/CMS.Web/Controllers/AccountController.cs), [src/CMS.Web/Views/Account/Login.cshtml](file:///d:/Anubhaw/Projects/CMS/src/CMS.Web/Views/Account/Login.cshtml)
- **Reminder:** `DevQuickLogin` (`11-role` quick switcher) is gated by `IWebHostEnvironment.IsDevelopment()`. Ensure `ASPNETCORE_ENVIRONMENT=Production` is enforced in all staging/production deployments (or remove the dev quick-login card prior to production freeze).
