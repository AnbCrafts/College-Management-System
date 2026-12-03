# Local Setup, Post-`anb`-Pull Changes & Multi-PC Handoff Guide

This document is the authoritative handoff guide for **any AI coding tool (Antigravity, Copilot, Cursor) or developer** running this repository on another PC. It records **everything changed after pulling `anb` (`a0a3817` / `c843c65` on `2026-12-03`)**, **what you must set up on a new PC**, and **what you must NOT change**.

---

## 1. Summary of Changes Made After Last Pull from `anb` (`c843c65`)

### A. Removed Legacy Template & Root Day-2 Demo Files
- **Deleted `CMS.Api` template leftovers:**
  - `src/CMS.Api/Controllers/WeatherForecastController.cs`
  - `src/CMS.Api/WeatherForecast.cs`
- **Deleted root-level Day-2 demo store & duplicate controllers/views** (all UI now runs exclusively through `src/CMS.Web/Areas/*` backed by `CMS.Api`):
  - `src/CMS.Web/Services/Day2DemoStore.cs`
  - `src/CMS.Web/Controllers/`: `AdmissionsController.cs`, `AttendanceController.cs`, `FacultyController.cs`, `StudentsController.cs`, `TimetableController.cs`
  - `src/CMS.Web/Views/`: `Admissions/*`, `Attendance/*`, `Faculty/*`, `Students/*`, `Timetable/*`

### B. Added `_ViewStart.cshtml` to All 9 MVC Areas
Added `_ViewStart.cshtml` (`Layout = "_Layout";`) to every Area so all Area pages inherit the shared shell, theme, and notification bell:
- `src/CMS.Web/Areas/Academic/Views/_ViewStart.cshtml`
- `src/CMS.Web/Areas/Admin/Views/_ViewStart.cshtml`
- `src/CMS.Web/Areas/Admission/Views/_ViewStart.cshtml`
- `src/CMS.Web/Areas/Campus/Views/_ViewStart.cshtml`
- `src/CMS.Web/Areas/Communication/Views/_ViewStart.cshtml`
- `src/CMS.Web/Areas/Exam/Views/_ViewStart.cshtml`
- `src/CMS.Web/Areas/Fees/Views/_ViewStart.cshtml`
- `src/CMS.Web/Areas/Portal/Views/_ViewStart.cshtml`
- `src/CMS.Web/Areas/Reports/Views/_ViewStart.cshtml`

### C. API, DataAccess & Unit Test Fixes
| File | Change Made | Why |
|---|---|---|
| `src/CMS.Api/Controllers/V1/HealthController.cs` | Added `[HttpGet("/api/v1/health/live")]` route alias. | Supports both `/health/live` and `/api/v1/health/live`. |
| `src/CMS.Api/Controllers/V1/FacultyController.cs` | Updated `ListEmployees` to `[Authorize(Roles = "SA,RG,MG,HOD,FAC,WRD,EXC")]`. | Allows Warden (`WRD`) and Exam Controller (`EXC`) screens to load staff lists without `403`. |
| `src/CMS.DataAccess/Repositories/AuthRepository.cs` | Guarded `RolesSummary` read with `reader.HasColumn("RolesSummary")`. | Prevents `IndexOutOfRangeException` when SP result sets omit `RolesSummary`. |
| `src/CMS.DataAccess/Repositories/ExamsRepository.cs` | Changed `IsAbsent`, `IsMalpractice`, `IsLocked` reads to `Convert.ToBoolean(r.GetValue(...))`. | Handles SQL `BIT`/`INT` returns safely without `InvalidCastException`. |
| `tests/CMS.Tests.Unit/Modules/*.cs` | Updated `AuthServiceTests`, `Day2ServiceTests`, `Day3ServiceTests`, `Day4ServiceTests`, `MastersServiceTests`. | Aligned tests with updated service/repository contracts. |

### D. Role-Scoped MVC Controllers, Notification Bell & Live UI Polish
- **Role-gated API calls in Area controllers** (prevents `403 Forbidden` when lower-privilege roles open shared pages):
  - `Academic/Controllers/AttendanceController.cs` (`edit-requests` only for `SA,MG,HOD,FAC`)
  - `Campus/Controllers/HostelController.cs` (`faculty/employees` only for `SA,WRD`)
  - `Campus/Controllers/LibraryController.cs` (`issues`/`reservations`/`fines` gated by role + added `OpacJson` endpoint)
  - `Campus/Controllers/TransportController.cs` (role-gated admin/warden lookups)
  - `Exam/Controllers/ExamSetupController.cs` & `MarksController.cs` (role-gated calls)
  - `Fees/Controllers/ConcessionsController.cs`, `FeeStructuresController.cs`, `CounterCollectionController.cs` (`refunds`/`daily-collection`/`defaulters`/`late-fee-rules` gated to `SA,MG,ACC`; added `SearchStudentsJson`)
  - `Portal/Controllers/MyProfileController.cs` (profile update requests gated cleanly)
  - `Communication/Controllers/NoticesController.cs` (added notification bell JSON/mark-read actions)
- **Global Notification Bell & Client Interactions:**
  - `src/CMS.Web/Views/Shared/_Layout.cshtml`: Added `#cms-notif-wrapper` bell, unread badge, and dropdown panel for signed-in users.
  - `src/CMS.Web/wwwroot/js/site.js`: Added notification polling/dropdown logic and client-side interactivity across Area views (`Attendance`, `Promotions`, `Students`, `Timetable`, `Users`, `Applications`, `Library`, `Notices`, `HallTickets`, `Marks`, `Results`, `Concessions`, `CounterCollection`, `FeeStructures`, `OnlinePayment`, `Dashboard`, `Downloads`, `AuditLogs`, `Executive`).

### E. Earlier Post-`7341080` Fixes Still Active
- `src/CMS.Api/appsettings.Development.json` + `src/CMS.DataAccess/Core/SqlHelper.cs`: `ConnectionStrings:Default` (`sa`) + `ConnectionStrings:Fallback` (`Integrated Security=True`) with `OpenConnectionWithFallbackAsync`.
- `src/CMS.Web/Filters/ApiClientExceptionFilter.cs` + `src/CMS.Web/Program.cs`: Global `401` → `/Account/Login` and `403` → `/Account/AccessDenied` handling + `OnValidatePrincipal` stale-cookie check.
- `src/CMS.Api/Controllers/V1/MastersController.cs`: `[AllowAnonymous]` on `ListAcademicYears` and `ListPrograms` for `/Admission/PublicApply`.
- `src/CMS.Web/Areas/Academic/Controllers/TimetableController.cs`: Editor dropdowns restricted to `SA,RG,HOD`.

---

## 2. What to Do on a New PC

1. **SQL Server Connection String (`src/CMS.Api/appsettings.Development.json`):**
   Update `ConnectionStrings:Default` (and `Fallback`) to match the new PC's SQL Server instance (`.`, `.\SQLEXPRESS`, or `(localdb)\MSSQLLocalDB`) and credentials. Keep `CMS.Web` **free of any SQL connection string**.
2. **Deploy Database Scripts (`DB/*.sql`):**
   Run against the `CMS` database in order:
   1. `DB/CMS_tables.sql` (97 tables in `CMS` schema)
   2. All `DB/CMS_Procedures_*.sql` files (all **102** SPs in `StoredProcedures.cs`, including `DB/CMS_Procedures_rpt_aud.sql` for `CMS.usp_SYS_Ping`)
   3. `DB/CMS_sample_data.sql`
3. **Set Sample User Passwords in `CMS.Users`:**
   `CMS_sample_data.sql` seeds 11 users (`admin`..`par.rajesh`) with `DEV_SEED_HASH_PLACEHOLDER`. Replace with a real `PBKDF2-SHA256$600000$<base64-salt>$<base64-subkey>` hash (e.g., for `Cms@12345`) and optionally `MustChangePassword = 0` using `SET QUOTED_IDENTIFIER ON` (`sqlcmd -I`).
4. **Build & Run:**
   - Stop any running debug session in Visual Studio first so `bin/` DLLs are not locked.
   - Run `dotnet build CMS.slnx` and `dotnet test --solution CMS.slnx`.
   - In Visual Studio, select **`New Profile`** (`CMS.slnLaunch.user`) and press **F5** (`CMS.Api` on `https://localhost:7101`, `CMS.Web` on `https://localhost:7011`).

---

## 3. What NOT to Do (Critical Guardrails for Any Tool)

- **Do NOT** re-create `Day2DemoStore.cs` or root-level demo controllers (`Controllers/StudentsController.cs`, etc.)—all modules live in `src/CMS.Web/Areas/*`.
- **Do NOT** delete the `_ViewStart.cshtml` files inside `src/CMS.Web/Areas/*/Views/`.
- **Do NOT** remove role checks (`User.IsInRole(...)`) before admin/staff API calls in Area controllers—doing so causes `403 Forbidden` crashes for `STU`, `PAR`, `FAC`, or `WRD`.
- **Do NOT** remove `[AllowAnonymous]` from `MastersController.ListAcademicYears`, `MastersController.ListPrograms`, `AdmissionsController` public actions, or `FeesController.Webhook`.
- **Do NOT** add EF Core, Dapper, inline SQL, or a SQL connection string to `CMS.Web`—use `Microsoft.Data.SqlClient` + `CMS.usp_*` stored procedures in `CMS.DataAccess` only.
- **Do NOT** remove `[ValidateAntiForgeryToken]` on state-changing MVC actions (`ControllerSecurityTests` enforces this) or `Directory.Build.props` (`EnableSourceControlManagerQueries=false`).
- **Do NOT** commit production secrets to `appsettings.json`, and remember to remove `DevQuickLogin` (`AccountController.cs` / `Login.cshtml`) before final production release.
