# Local Setup, Multi-Tenant Changes & Multi-PC Handoff Guide

This document is the authoritative handoff guide for **any AI coding tool (Antigravity, Copilot, Cursor) or developer** running or continuing this repository on another PC. It reflects the current **Multi-Tenant SaaS Verified Backend (`MT-1` – `MT-3` complete)** on branch `anb` as of `2026-12-04`.

---

## 1. Current Solution Topology & Repository State

- **Active Solution (`CMS.slnx`):** `.NET 10 LTS` (`5` projects)
  - `src/CMS.Models` (DTOs, envelopes, `ITenantContext` / `TenantContext`)
  - `src/CMS.DataAccess` (Pure `Microsoft.Data.SqlClient` + Stored Procedures only, `sp_set_session_context`)
  - `src/CMS.Business` (Domain services, PBKDF2-SHA256 hashing, JWT issuance, outbox worker)
  - `src/CMS.Api` (`16` V1 controllers exposing `199` distinct endpoints / `201` route attributes)
  - `tests/CMS.Tests.Unit` (`xUnit v3` + `Moq`, **`32/32` passing**)
- **Legacy `src/CMS.Web` Status:** Intentionally removed in commit `16935e2` (`Updated to multi tenant`) ahead of building the clean multi-tenant **`CMS.Web`** (Phase `MT-4`) and separate external **Platform SuperAdmin UI** (Phase `MT-5`).
- **Database (`DB/` — 16 SQL Scripts, 114 Stored Procedures):**
  - `DB/CMS_tables.sql` (schema with `TenantId`, scoped unique indexes, `CMS.Plans`, `CMS.Tenants`, `CMS.TenantOnboardingRequests`, `CMS.TenantSubscriptions`, `CMS.TenantInvoices`, `CMS.TenantSequences`, `CMS.TenantIntegrations`, `CMS.PlatformUsers`, and SQL Server RLS `CMS.TenantIsolationPolicy`)
  - `DB/CMS_Procedures_*.sql` (`14` SP files, including `DB/CMS_Procedures_plt.sql`)
  - `DB/CMS_sample_data.sql` (SaaS `Plans`, `PlatformUsers`, Tenant `1` `academixone`, `11` sample college users)

---

## 2. Summary of Changes Made Since `fe03259` → `16935e2` → Current (`MT-3` + API Docs)

### A. Multi-Tenant Backend & `16935e2` (`Updated to multi tenant`)
- Converted database schema, unique constraints, and `13` existing module SP files + new `CMS_Procedures_plt.sql` to `@TenantId`-isolated multi-tenancy with `SESSION_CONTEXT` RLS (`sp_set_session_context`) and per-tenant `CMS.TenantSequences`.
- Added `PlatformController` (`/api/v1/public/*` anonymous onboarding/plans/tenant-resolution and `/api/v1/platform/*` `PlatformAdmin`-only routes), `TenantResolutionMiddleware`, and `ITenantContext` / `PlatformService` / `PlatformRepository`.

### B. `MT-3` Backend Verification Fixes (Modified Files)
| File | Change Made | Why |
|---|---|---|
| `DB/CMS_Procedures_auth.sql` | Added `u.TenantId` to Resultset 1 of `CMS.usp_AUTH_User_GetProfile` (re-deployed to local `CMS` DB). | Previously omitted `TenantId`, causing newly provisioned tenant users to receive `"tid": "1"` in JWTs. |
| `src/CMS.DataAccess/Repositories/AuthRepository.cs` | Changed missing-column `TenantId` fallback default from `1` to `0` in `ValidateLoginAsync` and `GetProfileAsync`. | Prevents defaulting unmapped/invalid tenant reads to Tenant `1`. |
| `src/CMS.Api/Program.cs` | Set `options.MapInboundClaims = false`, `NameClaimType = ClaimTypes.Name`, and `RoleClaimType = ClaimTypes.Role` on `AddJwtBearer`. | Prevented ASP.NET Core from remapping JWT `"tid"` to Microsoft's long URI claim type (which caused `GetTenantId()` to return `0` and `403 TENANT_REQUIRED`). |
| `src/CMS.Api/Extensions/HttpContextUserExtensions.cs` | Added fallback lookup in `GetTenantId()` for Microsoft tenant-id claim URI alongside `"tid"`. | Defense-in-depth for token claim reading. |
| `src/CMS.Api/Middleware/TenantResolutionMiddleware.cs` | Removed conditional skip before `ResolveTenantAsync`; authenticated tenant requests now ALWAYS look up live tenant status and run `EnsureActiveTenant(resolved)` (throwing `403 TENANT_NOT_FOUND` if missing). | Fixed security gap where pre-seeded `OnTokenValidated` claims skipped suspension/expiry checks, allowing already-issued JWTs to work (`200`) after suspending a tenant. |
| `DB/CMS_Procedures_plt.sql` | Changed `THROW 50003` to `THROW 50002` in `CMS.usp_PLT_Onboarding_ApproveAndProvision` when `@CurrentStatus <> 'PendingApproval'` (re-deployed to local `CMS` DB). | Duplicate onboarding approvals now properly return `409 Conflict` instead of `403 Forbidden`. |
| `tests/CMS.Tests.Unit/Modules/PlatformAndTenantTests.cs` | Added `TenantResolutionMiddleware_AuthenticatedToken_AlwaysEnforcesLiveTenantStatus` and `TenantResolutionMiddleware_AuthenticatedToken_ActiveTenantPopulatesModulesAndContinues`. | Pins active-JWT suspension lockout (`403 TENANT_INACTIVE`) and module hydration (`32/32` unit tests passing). |
| `docs/PLAN.md` | Checked off `MT-3.1` and `MT-3.2`; marked `MT-4` as Next Up. | Tracks completion of Backend Verification Gate. |

### C. Frontend Integration & UI Architecture Docs Added (New Files)
| File | Contents |
|---|---|
| `docs/API_REFERENCE_USERS_AND_TENANT.md` | Complete integration reference for **`187` endpoints** (`2` Health / `4` health paths, `4` `/api/v1/public/*`, `181` tenant-scoped `/api/v1/*` across all 14 modules), categorized by entity with URLs, role requirements, tenant header/subdomain rules, camelCase request/response JSON, and error codes. |
| `docs/API_REFERENCE_PLATFORM_SUPERADMIN.md` | Complete integration reference for all **`12` `/api/v1/platform/*` endpoints** + **`2` Health endpoints** (plus Appendix links to `/api/v1/public/*`) for the external SuperAdmin UI (`PlatformAdmin` policy / `PSA` role). |
| `docs/PROJECT_UI_LAYOUT_PROMPT.md` | Complete project & UI specification prompt covering the multi-tenant topology, design tokens & landing animations, all `105` domain entities, cross-cutting UX flows, and role-by-role dashboard & panel breakdowns across all `12` roles (`PSA`, `SA`, `MG`, `RG`, `HOD`, `FAC`, `EXC`, `ACC`, `LIB`, `WRD`, `STU`, `PAR`) + public portals. |

---

## 3. Verified State (As of `2026-12-04`)

- **Build & Unit Tests:** `dotnet build CMS.slnx --no-restore` (`0` warnings, `0` errors) and `dotnet test --solution CMS.slnx --no-build` (`32/32` passed).
- **Live `CMS.Api` + Local SQL Server `CMS` Checks Passed:**
  - Public routes (`public/plans`, `public/tenants/resolve`, `public/onboarding-requests` submit + track).
  - Platform SuperAdmin login (`platform.admin`), dashboard, atomic college provisioning, and `409 Conflict` on duplicate approval.
  - Cross-tenant isolation (new tenant cannot read Tenant `1` records -> `404`; can independently create scoped codes like `CSE` -> `201`), privilege boundary (`403` when tenant calls `/api/v1/platform/*`).
  - Suspended tenant lockout: suspending a tenant immediately returns `403` for **both** already-issued active JWTs and new logins, while Tenant `1` (`academixone`) Day 1–4 endpoints + portal/admin dashboards continue working cleanly (`200`).

---

## 4. What to Do on a New PC

1. **SQL Server Connection String (`src/CMS.Api/appsettings.Development.json`):**
   Update `ConnectionStrings:Default` (`sa` or SQL auth) and `ConnectionStrings:Fallback` (`Integrated Security=True;TrustServerCertificate=True`) to match the new PC's SQL Server instance.
2. **Deploy Database Scripts (`DB/*.sql`) with `QUOTED_IDENTIFIER ON` (`sqlcmd -I` / SSMS):**
   Run in order against database `CMS`:
   1. `DB/CMS_tables.sql`
   2. All `14` `DB/CMS_Procedures_*.sql` files (including `DB/CMS_Procedures_plt.sql`)
   3. `DB/CMS_sample_data.sql`
3. **Replace Placeholder Password Hashes (Both Tenant & Platform Users):**
   `CMS_sample_data.sql` seeds placeholder hashes (`DEV_SEED_HASH_PLACEHOLDER`) in **two** tables:
   - `CMS.Users` (`admin`, `principal`, `registrar`, `hod.cse`, `fac.arjun`, `exam.ctrl`, `acc.neha`, `lib.karan`, `warden.ravi`, `stu.ananya`, `par.rajesh` — Tenant `1`, slug `academixone`)
   - `CMS.PlatformUsers` (`platform.admin`, role `PSA`)
   Replace `PasswordHash` with a valid `PBKDF2-SHA256$600000$<base64-salt>$<base64-subkey>` hash (e.g., for `Cms@12345`) via `sqlcmd -I` before testing logins locally.
4. **Build, Test & Run API:**
   ```powershell
   dotnet build CMS.slnx
   dotnet test --solution CMS.slnx
   dotnet run --project src\CMS.Api\CMS.Api.csproj --urls http://127.0.0.1:5189
   ```
   Open `/swagger` in Development or follow the endpoint specs in `docs/API_REFERENCE_USERS_AND_TENANT.md` and `docs/API_REFERENCE_PLATFORM_SUPERADMIN.md`.

---

## 5. What NOT to Do (Critical Guardrails for Any Tool)

- **Do NOT** add EF Core, Dapper, inline SQL, or a direct SQL connection string to any frontend (`CMS.Web` or external SuperAdmin UI). All DB access goes strictly through `Microsoft.Data.SqlClient` + `CMS.usp_*` stored procedures in `CMS.DataAccess`.
- **Do NOT** remove `options.MapInboundClaims = false` in `src/CMS.Api/Program.cs` — doing so renames JWT `"tid"` and breaks tenant resolution on every authenticated request.
- **Do NOT** skip `ResolveTenantAsync` + `EnsureActiveTenant` inside `TenantResolutionMiddleware` for authenticated tokens — doing so lets suspended/expired tenants keep using existing JWTs.
- **Do NOT** send `X-Tenant-Slug` / `X-College-Code` headers when authenticating as Platform SuperAdmin (`/api/v1/platform/*`), and **do NOT** use tenant JWTs on `/api/v1/platform/*`.
- **Do NOT** remove `[AllowAnonymous]` from `PlatformController` public routes, `MastersController` (`academic-years`, `programs`, `institution-profile`), `AdmissionsController` public actions, or `FeesController.Webhook`.
- **Do NOT** commit production secrets to `appsettings.json`, and ensure any dev-only quick-login helpers added during UI Phases `MT-4`/`MT-5` are removed prior to final production release (`MT-6`).
