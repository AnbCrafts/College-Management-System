# Local Setup, Post-`anb`-Pull Changes & Multi-PC Handoff Guide

This document lists **every code, config, and database change made after pulling/merging branch `anb` (`7341080` on `2026-12-03 12:24 IST`)**, so that another PC's Antigravity instance knows **what was done**, **what to configure locally**, and **what NOT to change**.

---

## 1. Exact Code & File Changes Since `anb` Merge (`7341080..HEAD`)

| File | Change Made | Why |
|---|---|---|
| `src/CMS.Api/appsettings.Development.json` | Set `ConnectionStrings:Default` (`sa` / `mcc#1234`) and `ConnectionStrings:Fallback` (`Integrated Security=True`). | Local SQL Server rejected Windows Auth (`MCCIT\avijitpakhira`), so SQL Auth was set as primary and Windows Auth kept as fallback. |
| `src/CMS.DataAccess/Core/SqlHelper.cs` | Added `ConnectionStrings:Fallback` support via `OpenConnectionWithFallbackAsync`. | Automatically tries `Default` first and falls back to `Fallback` if opening the primary connection throws `SqlException`. |
| `src/CMS.Web/Filters/ApiClientExceptionFilter.cs` | Created global `IAsyncExceptionFilter` for `ApiClientException`. | Converts unhandled `401` from `CMS.Api` into `SignOutAsync()` + redirect to `/Account/Login`, and `403` into redirect to `/Account/AccessDenied`. |
| `src/CMS.Web/Program.cs` | Registered `ApiClientExceptionFilter` and added `CookieAuthenticationEvents.OnValidatePrincipal`. | Rejects stale `cms.auth` cookies when both `cms.at` and `cms.rt` API token cookies are missing. |
| `src/CMS.Api/Controllers/V1/MastersController.cs` | Added `[AllowAnonymous]` to `ListAcademicYears` and `ListPrograms`. | Public `/Admission/PublicApply` (`[AllowAnonymous]`) loads academic years & programs without a JWT token. |
| `src/CMS.Web/Areas/Academic/Controllers/TimetableController.cs` | Restricted editor dropdown calls (`periods`, `rooms`, `academic-years`, `sections`, `courses`, `faculty/employees`) to `SA`, `RG`, and `HOD`. | Prevents `403 Forbidden` when `STU`, `PAR`, or `FAC` clicks **Timetable**. |
| `tests/CMS.Tests.Unit/UnitTest1.cs` | Added `using Xunit;`. | Fixes `[Fact]` compilation in unit test project. |
| `docs/CMS_THEME_AND_ANIMATIONS.md` | Added AnbCrafts CMS Day/Night theme & landing page scroll animation spec. | Reference spec for `CMS.Web/wwwroot/css/theme.css` and `Views/Home/Index.cshtml`. |
| `docs/LOCAL_SETUP_AND_CHANGES.md` | Added this handoff guide. | Multi-PC setup & Antigravity guardrails. |

---

## 2. Database Actions Performed Locally (Repeat on a New PC)

These two steps were executed directly against the local SQL Server `CMS` database after pulling `anb`:

1. **Executed `DB/CMS_Procedures_rpt_aud.sql`:**
   - Creates `CMS.usp_SYS_Ping` (used by `GET /api/v1/health/ready`).
   - Without this SP, `CMS.Web` / `CMS.Api` throws `SqlException: Could not find stored procedure 'CMS.usp_SYS_Ping'`.
   - On a fresh PC, run `DB/CMS_tables.sql`, all `DB/CMS_Procedures_*.sql` files, and `DB/CMS_sample_data.sql`.
2. **Replaced Sample User Placeholder Passwords in `CMS.Users`:**
   - `DB/CMS_sample_data.sql` seeds 11 users with `DEV_SEED_HASH_PLACEHOLDER`, which `Pbkdf2PasswordHasher` rejects.
   - Updated all 11 rows (`PasswordHash LIKE '%PLACEHOLDER%'`) with a valid `PBKDF2-SHA256$600000$<base64-salt>$<base64-subkey>` hash for **`Cms@12345`** (using `SET QUOTED_IDENTIFIER ON` / `sqlcmd -I` due to filtered indexes).

---

## 3. What to Change on a New PC

- **Connection String (`src/CMS.Api/appsettings.Development.json`):**
  Update `ConnectionStrings:Default` (and `Fallback`) to match the new PC's SQL Server instance (e.g., `.`, `.\SQLEXPRESS`, or `(localdb)\MSSQLLocalDB`) and SQL login/password (or use `dotnet user-secrets`).
- **Keep `CMS.Web` DB-free:**
  `CMS.Web` must **not** have any SQL connection string; it only uses `CMS:Api:BaseUrl` (`https://localhost:7101/api/v1/`) in `src/CMS.Web/appsettings.Development.json`.
- **Run DB Scripts & Password Hash Update:**
  Follow Section 2 on the new PC's SQL Server before signing in.

---

## 4. What NOT to Change (Guardrails)

- **Do NOT** add EF Core, Dapper, inline SQL, or a SQL connection string to `CMS.Web`.
- **Do NOT** remove `[AllowAnonymous]` from `MastersController.ListAcademicYears` / `ListPrograms` or `AdmissionsController`'s public endpoints (`SubmitPublic`, `PayFee`, `Track`), or `/Admission/PublicApply` will redirect to `/Account/Login`.
- **Do NOT** remove `ApiClientExceptionFilter` or `CookieAuthenticationEvents.OnValidatePrincipal` in `src/CMS.Web/Program.cs`.
- **Do NOT** call `faculty/employees` in `TimetableController.Index` for `STU`, `PAR`, or `FAC` roles.
- **Do NOT** remove `Directory.Build.props` (`EnableSourceControlManagerQueries=false`), which prevents `.NET 10` SourceLink errors on SHA-256 Git hashes.
- **Do NOT** commit real production secrets to `src/CMS.Api/appsettings.json`.
- **Visual Studio Debugger Note:** If a breakpoint is on `throw new ApiClientException(...)` in `CmsApiClient.cs` or **"Break when this exception type is user-unhandled"** is checked, VS pauses on `401`/`403` before `ApiClientExceptionFilter` runs. Click **Continue (`F5`)** or uncheck that setting.

---

## 5. How to Run & Verify

1. In Visual Studio, select **`New Profile`** (`CMS.slnLaunch.user`) and press **F5** (`CMS.Api` on `https://localhost:7101`, `CMS.Web` on `https://localhost:7011`).
2. Open `https://localhost:7011/` → confirm `API & DB: Connected`.
3. Test public admission at `https://localhost:7011/Admission/PublicApply`.
4. Test login at `https://localhost:7011/Account/Login` with any sample `UserName` (`admin`, `principal`, `registrar`, `hod.cse`, `fac.arjun`, `exam.ctrl`, `acc.neha`, `lib.karan`, `warden.ravi`, `stu.ananya`, `par.rajesh`) and password **`Cms@12345`** (note: `admin`, `exam.ctrl`, `acc.neha` use 2FA via `DevOtpPreview`; `MustChangePassword = 1` prompts for a new password on first login).
