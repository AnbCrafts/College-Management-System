# Local Setup, Changes & Multi-PC Handoff Guide

This document records every code fix, database action, and machine-specific configuration made during local bring-up so that **another developer or Antigravity instance on a different PC** knows exactly **what to change**, **what was already fixed**, and **what NOT to change**.

---

## 1. Code Changes Already Applied (Do NOT Revert)

| File | Change Made | Why |
|---|---|---|
| `src/CMS.DataAccess/Core/SqlHelper.cs` | Added optional `ConnectionStrings:Fallback` support via `OpenConnectionWithFallbackAsync`. | Tries `ConnectionStrings:Default` first and automatically falls back to `ConnectionStrings:Fallback` if opening the primary connection throws a `SqlException`. |
| `src/CMS.Web/Filters/ApiClientExceptionFilter.cs` | Created global `IAsyncExceptionFilter` for `ApiClientException`. | Converts unhandled `401 Unauthorized` from `CMS.Api` into `SignOutAsync()` + redirect to `/Account/Login`, and `403 Forbidden` into redirect to `/Account/AccessDenied`. |
| `src/CMS.Web/Program.cs` | Registered `ApiClientExceptionFilter` and added `CookieAuthenticationEvents.OnValidatePrincipal`. | Prevents stale `cms.auth` cookies from entering controllers when `cms.at` and `cms.rt` API token cookies are missing. |
| `src/CMS.Api/Controllers/V1/MastersController.cs` | Added `[AllowAnonymous]` to `ListAcademicYears` and `ListPrograms`. | `CMS.Web`'s public `/Admission/PublicApply` page (`[AllowAnonymous]`) loads academic year and program dropdowns without authentication. |
| `src/CMS.Web/Areas/Academic/Controllers/TimetableController.cs` | Restricted editor dropdown API calls (`periods`, `rooms`, `academic-years`, `sections`, `courses`, `faculty/employees`) to `SA`, `RG`, and `HOD` roles. | Previously called `GET /api/v1/faculty/employees` unconditionally, causing `403 Forbidden` when `STU`, `PAR`, or `FAC` opened **Timetable**. |

---

## 2. What to Change on a New PC (Machine-Specific Steps)

### A. SQL Server Connection String (`src/CMS.Api/appsettings.Development.json`)
Currently configured for the original local machine in `src/CMS.Api/appsettings.Development.json`:
```json
"ConnectionStrings": {
  "Default": "Data Source=.;Initial Catalog=CMS;Persist Security Info=True;User ID=sa;Password=mcc#1234;Encrypt=True;Trust Server Certificate=True",
  "Fallback": "Data Source=.;Initial Catalog=CMS;Integrated Security=True;TrustServerCertificate=True;"
}
```
**On a new PC:**
- Update `Data Source` if your SQL Server uses a named instance (e.g., `.\SQLEXPRESS` or `(localdb)\MSSQLLocalDB`) and update `User ID` / `Password` (or use `dotnet user-secrets set "ConnectionStrings:Default" "..." --project src/CMS.Api`).
- Keep `CMS.Web` **without** any SQL connection string (it communicates only with `CMS.Api` via `CMS:Api:BaseUrl` in `src/CMS.Web/appsettings.Development.json`).

### B. Database Deployment (`DB/*.sql`)
On a fresh SQL Server instance, execute the scripts in `DB/` in this order against the `CMS` database:
1. `DB/CMS_tables.sql` (creates the `CMS` schema and all 97 tables)
2. All `DB/CMS_Procedures_*.sql` files — **make sure `DB/CMS_Procedures_rpt_aud.sql` is executed**, as it contains `CMS.usp_SYS_Ping` used by `/api/v1/health/ready` (missing it causes `Could not find stored procedure 'CMS.usp_SYS_Ping'`).
3. `DB/CMS_sample_data.sql` (seeds roles, permissions, master data, and 11 sample users).

### C. Replace Sample User Placeholder Passwords
`DB/CMS_sample_data.sql` seeds all 11 users with a **placeholder** `PasswordHash` (`PBKDF2-SHA256$600000$DEV_SEED_SALT_ROTATE_ME$DEV_SEED_HASH_PLACEHOLDER`), which `Pbkdf2PasswordHasher` rejects on login.

Before signing in on a new PC's database:
1. Generate a valid `PBKDF2-SHA256$600000$<base64-salt>$<base64-subkey>` hash (16-byte salt, 32-byte key, 600,000 iterations, SHA-256) for your dev password (e.g., `Cms@12345`).
2. Update `CMS.Users` with `SET QUOTED_IDENTIFIER ON` (required due to filtered indexes, e.g., `sqlcmd -I`):
   ```sql
   SET QUOTED_IDENTIFIER ON;
   UPDATE CMS.Users
   SET PasswordHash = N'<GENERATED_PBKDF2_HASH>',
       updatedBy = N'dev-seed',
       updatedAt = SYSUTCDATETIME()
   WHERE PasswordHash LIKE '%PLACEHOLDER%' AND isDeleted = 0;
   ```

---

## 3. What NOT to Change (Guardrails for Antigravity / Developers)

- **Do NOT** add EF Core, Dapper, inline SQL, or a SQL connection string to `CMS.Web` (`CMS.Web` must only call `CMS.Api` via `ICmsApiClient`).
- **Do NOT** remove `[AllowAnonymous]` from `MastersController.ListAcademicYears`, `MastersController.ListPrograms`, or `AdmissionsController`'s public endpoints (`SubmitPublic`, `PayFee`, `Track`)—otherwise `/Admission/PublicApply` will redirect to `/Account/Login`.
- **Do NOT** remove `ApiClientExceptionFilter` or `CookieAuthenticationEvents.OnValidatePrincipal` from `src/CMS.Web/Program.cs`.
- **Do NOT** call `faculty/employees` in `TimetableController.Index` for non-editor roles (`STU`, `PAR`, `FAC`).
- **Do NOT** commit real production secrets to `src/CMS.Api/appsettings.json`.
- **Note for Visual Studio Debugger:** If you keep a breakpoint on `throw new ApiClientException(...)` in `src/CMS.Web/Services/ApiClient/CmsApiClient.cs` or have **"Break when this exception type is user-unhandled"** enabled, VS will pause on `401`/`403` before `ApiClientExceptionFilter` runs. Click **Continue (`F5`)** or uncheck that setting.

---

## 4. How to Run & Verify

1. **Start Both Projects:**
   - In Visual Studio, select **`New Profile`** (`CMS.slnLaunch.user`) and press **F5**.
   - Starts `CMS.Api` (`https://localhost:7101`, Scalar UI at `https://localhost:7101/scalar`) and `CMS.Web` (`https://localhost:7011`).
2. **Verify Public Admission Flow:**
   - Open `https://localhost:7011/` → confirm `API & DB: Connected`.
   - Click **Apply for Admission** (`https://localhost:7011/Admission/PublicApply`) → submit unique applicant details → redirects to `Payment` with `ApplicationNo` in `PaymentPending` state.
3. **Sample Login Accounts (after Step 2C password setup):**
   - Sign in at `https://localhost:7011/Account/Login` using `UserName` (e.g. `principal`, `registrar`, `hod.cse`, `fac.arjun`, `stu.ananya`, `par.rajesh`, `lib.karan`, `warden.ravi`, or 2FA accounts `admin`, `exam.ctrl`, `acc.neha`).
   - 2FA accounts redirect to `/Account/VerifyOtp` (shows `DevOtpPreview` in `Development`).
   - Accounts with `MustChangePassword = 1` redirect to `/Account/ChangePassword` on first login.
