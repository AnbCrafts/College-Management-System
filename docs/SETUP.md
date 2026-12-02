# CMS — Local Setup Guide

> **Document Location & Path Convention:** This guide resides at `docs/SETUP.md`. All solution and project paths below (`<repo-root>/CMS.sln`, `<repo-root>/src/CMS.Api`, `<repo-root>/src/CMS.Web`, `<repo-root>/src/CMS.Database`, `<repo-root>/tests/...`) are relative to `<repo-root>` (`d:\Anubhaw\Projects\CMS\`). Pre-existing `DB\` and `Web\` directories at `<repo-root>` are superseded by the target `<repo-root>/src/` layout defined in `ARCHITECTURE.md` during Phase 3 / Slice 0 (`T0.1`).  
> **Greenfield Verification Notice:** Because source code scaffolding begins in `PLAN.md` Phase 0/P4, re-verify commands against the generated `.csproj`/`.sqlproj` and `appsettings*.json` files once created and update any drift here.  
> **Environment Scope:** This guide covers local **`DEV`** setup. For **`QA/SIT`**, **`UAT/Staging`**, and **`PROD`** provisioning, IIS configuration, SQL Always On, and deployment pipelines (`CMS-PRD-BRD-001` v1.0 §19), see **`OPERATIONS_RUNBOOK.md`**.  
> **Labeling Convention:** `[Baseline: CMS-PRD-BRD-001 v1.0]` denotes PDF baseline requirements; `[Production-Grade Upgrade]` denotes December 2026 verified stable versions and hardened engineering controls.

---

## 1. Prerequisites

### 1.1 Core Development Toolchain

| Tool | `[Baseline: CMS-PRD-BRD-001 v1.0]` | `[Production-Grade Upgrade]` Verified Dec 2026 Stable | Notes |
|---|---|---|---|
| **Operating System** | Windows 10/11 or Windows Server 2022 | **Windows 10/11** or **Windows Server 2025 LTSC** (or WS 2022) | **Required for `CMS.Web`** (`.NET Framework 4.8.1` + IIS 10.0). macOS/Linux can build/run `CMS.Api`, unit tests, and Docker SQL Server only. |
| **Visual Studio** | Visual Studio 2022 (17.8+) | **Visual Studio 2026 (`18.12.x` / LTSC `18.11`)** or **VS 2022 (`17.14.x`)** | Required workloads: *ASP.NET and web development*, *.NET desktop development* (includes `.NET Framework 4.8.1` targeting pack), *Data storage and processing (SSDT)*. |
| **.NET SDK** | `.NET 8 (LTS)` *(reached EOS `10-Nov-2026`)* | **`.NET 10 LTS SDK 10.0.404`** (runtime **`10.0.15`**, supported to `14-Nov-2028`) | Used by `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Models` (`netstandard2.0`), worker, and `.NET` test projects. |
| **.NET Framework Dev Pack** | `.NET Framework 4.8` | **`.NET Framework 4.8.1 Developer Pack`** | Required by `CMS.Web` (`Microsoft.AspNet.Mvc 5.3.0`). |
| **SQL Server** | SQL Server 2019 / 2022 | **`SQL Server 2025 (17.x) CU11`** Developer/Express *(or `SQL Server 2022 CU28`)* | Enable Mixed Mode Authentication (Windows + SQL Auth) for `cms_app`. |
| **SQL Admin / Query IDE** | SSMS 19+ | **`SSMS 22.12.1`** and/or **VS Code + `ms-mssql.mssql 1.48.0`** | Replaces Microsoft's retired standalone SQL desktop tool (retired `28-Feb-2026`). Install extension: `code --install-extension ms-mssql.mssql@1.48.0`. |
| **IIS Express / IIS 10** | Included with VS / Windows | **IIS Express** (dev) or **IIS 10.0** + **.NET 10.0.15 Hosting Bundle** | Local IIS testing requires Hosting Bundle for `CMS.Api` (`No Managed Code` App Pool). |
| **Git** | Git 2.40+ | **`Git for Windows 2.56.1.windows.2`** | Enable long paths (`git config --system core.longpaths true`). |
| **Node.js** | Node 20 LTS (optional) | **`Node.js v26.13.1` Active LTS** *(or `v24` Maintenance LTS)* | Required for optional `Tailwind CSS 4.3.5`, `Azurite 3.38.0`, Playwright tooling, and local MCP dev servers (`MCP.md`). |
| **SqlPackage CLI** | Unpinned CLI | **`Microsoft.SqlPackage 170.6.60`** (pairs with `DacFx 170.6.60`) | Install pinned version: `dotnet tool install -g Microsoft.SqlPackage --version 170.6.60`. |

### 1.2 QA & Local Integration Prerequisites `[Production-Grade Upgrade]`

| Tool | Pinned Stable Version | Install / Purpose |
|---|---|---|
| **Local SMTP Catcher** | **`Rnwood.Smtp4dev 3.16.1`** | `dotnet tool install -g Rnwood.Smtp4dev --version 3.16.1` (or `docker pull rnwood/smtp4dev:3.16.1`) — listens on SMTP `localhost:2525`, Web UI `http://localhost:5000` for `FR-COM-02` / OTP testing. |
| **Local Blob Emulator** | **`Azurite 3.38.0`** | `npm install -g azurite@3.38.0` (or `docker pull mcr.microsoft.com/azure-storage/azurite:3.38.0`) — only needed when testing `CMS_Storage__Provider=AzureBlob`. |
| **Playwright Browsers** | **`Microsoft.Playwright 1.65.1`** | After building E2E project: `pwsh tests/CMS.Tests.E2E/bin/Debug/net10.0/playwright.ps1 install`. |
| **API Contract CLI** | **`Postman 12.x`** + **`postman-cli 1.94.0`** *(or `newman 6.2.3`)* | `npm install -g postman-cli@1.94.0` (or `newman@6.2.3`) for local API collection verification. |
| **Coverage Report CLI** | **`ReportGenerator 5.6.1`** | `dotnet tool install -g dotnet-reportgenerator-globaltool --version 5.6.1`. |
| **Load & DAST (Optional Local)** | **`Apache JMeter 5.6.3`**, **`OWASP ZAP 2.17.1`** | Required for local NFR-01/02 load and DAST runs (`TESTING.md`). |

---

## 2. Clone and Restore (Dual-Toolchain)

`CMS.sln` mixes `.NET 10 LTS` SDK-style projects with `.NET Framework 4.8.1` (`CMS.Web`) and SSDT (`CMS.Database`). Use **both** toolchains explicitly:

```powershell
git clone <repo-url> CMS
cd CMS

# 1. Restore & build .NET 10 LTS API, Business, DataAccess, Worker, Models (netstandard2.0), and .NET 10 tests
dotnet restore src/CMS.Api/CMS.Api.csproj
dotnet build src/CMS.Api/CMS.Api.csproj

# 2. Restore & build .NET Framework 4.8.1 MVC Web UI (from Developer PowerShell / Developer Command Prompt for VS)
msbuild src\CMS.Web\CMS.Web.csproj /t:Restore,Build /p:Configuration=Debug
```

*(Alternatively, opening `<repo-root>/CMS.sln` in Visual Studio 2026 / 2022 restores and builds all 7+ projects together, or run `msbuild CMS.sln /t:Restore,Build /p:Configuration=Debug` from Developer Command Prompt.)*

---

## 3. Configure Environment & Local Storage

### 3.1 Canonical Configuration & `CMS_` Prefix Mapping `[Baseline + Production-Grade Upgrade]`

`CMS.Api` loads `appsettings.json`, `appsettings.{Environment}.json`, `dotnet user-secrets` (in `Development`), and OS/IIS environment variables via `.AddEnvironmentVariables("CMS_")`, which strips the `CMS_` prefix and maps `__` to `:`:

| Config Mechanism | Target Project | Canonical Keys / Environment Variables |
|---|---|---|
| **`dotnet user-secrets` / `appsettings.Development.json`** | `CMS.Api` (`.NET 10 LTS`) | `ConnectionStrings:Default`, `Jwt:SigningKey`, `Jwt:Issuer`, `Jwt:Audience`, `Jwt:AccessTokenMinutes`, `Smtp:Host`, `Smtp:Port`, `Smtp:User`, `Smtp:Password`, `Smtp:From`, `Storage:Provider`, `Storage:RootPath`, `Serilog:SqlSink:ConnectionString` |
| **OS / IIS / Docker Env Vars (`CMS_` prefix)** | `CMS.Api` & Background Worker | `CMS_ConnectionStrings__Default`, `CMS_Jwt__SigningKey`, `CMS_Jwt__Issuer`, `CMS_Jwt__Audience`, `CMS_Jwt__AccessTokenMinutes`, `CMS_Smtp__Host`, `CMS_Smtp__Port`, `CMS_Smtp__User`, `CMS_Smtp__Password`, `CMS_Smtp__From`, `CMS_Storage__Provider` (`LocalDisk` \| `AzureBlob`), `CMS_Storage__RootPath` (`D:\cms-files`), `CMS_Serilog__SqlSink__ConnectionString`, `CMS_Cors__AllowedOrigin` (non-prod only), `ASPNETCORE_ENVIRONMENT=Development` |
| **`Web.config` / `Web.Debug.config` `<appSettings>`** | `CMS.Web` (`.NET Fx 4.8.1`) | `CMS_Api__BaseUrl`, `CMS_Api__TimeoutSeconds`, `CMS_Auth__CookieName`, `CMS_Env`, plus `<machineKey>` for multi-node IIS. **Never** store a SQL connection string in `CMS.Web`. |

### 3.2 Create Required Out-of-Root Storage & Log Directories `[Production-Grade Upgrade]`

Upload storage **must** reside outside the IIS web root (`wwwroot` / `CMS.Web`) per `CMS-PRD-BRD-001` v1.0 §12:

```powershell
New-Item -ItemType Directory -Path "D:\cms-files" -Force
New-Item -ItemType Directory -Path "D:\cms-logs\api", "D:\cms-logs\web" -Force
```

Grant `Modify` NTFS permissions on `D:\cms-files` and `D:\cms-logs\` to your local developer account (or the IIS AppPool identity when hosting locally on IIS).

### 3.3 Initialize `CMS.Api` User Secrets (Windows PowerShell)

```powershell
cd src\CMS.Api
dotnet user-secrets init

$signingKey = [Convert]::ToBase64String((1..48 | ForEach-Object { Get-Random -Max 256 }))
dotnet user-secrets set "ConnectionStrings:Default" "Server=localhost;Database=CMS;User Id=cms_app;Password=<strong-dev-password>;Encrypt=True;TrustServerCertificate=True;"
dotnet user-secrets set "Jwt:SigningKey" $signingKey
dotnet user-secrets set "Jwt:Issuer" "cms-api"
dotnet user-secrets set "Jwt:Audience" "cms-web"
dotnet user-secrets set "Jwt:AccessTokenMinutes" "20"
dotnet user-secrets set "Smtp:Host" "localhost"
dotnet user-secrets set "Smtp:Port" "2525"
dotnet user-secrets set "Smtp:From" "no-reply@cms-dev.local"
dotnet user-secrets set "Storage:Provider" "LocalDisk"
dotnet user-secrets set "Storage:RootPath" "D:\cms-files"
dotnet user-secrets set "Serilog:SqlSink:ConnectionString" "Server=localhost;Database=CMS;User Id=cms_app;Password=<strong-dev-password>;Encrypt=True;TrustServerCertificate=True;"
```

*(On macOS/Linux for `CMS.Api` only, generate the signing key with `openssl rand -base64 48` and run the same `dotnet user-secrets set` commands with `Storage:RootPath` pointing to e.g. `/var/cms-files`.)*  
Never commit `.env`, `secrets.json`, `*.pfx`, or real connection strings.

---

## 4. Database Setup (`SQL Server 2025 CU11` & SSDT `.dacpac`)

### 4.1 Create Database & Least-Privilege App Login

Run once as SQL Server admin (`sysadmin`) in SSMS `22.12.1` or `sqlcmd`:

```sql
CREATE DATABASE CMS;
GO
ALTER DATABASE CMS SET READ_COMMITTED_SNAPSHOT ON;
GO

CREATE LOGIN cms_app WITH PASSWORD = '<strong-dev-password>';
GO
USE CMS;
CREATE USER cms_app FOR LOGIN cms_app;
GO
```

*(Note: Integration tests that use `Respawn 7.0.0` require a separate elevated test-only credential against a disposable local/Docker test database — never reuse `cms_app` for table truncation; see `TESTING.md` §5.)*

### 4.2 Build & Publish `CMS.Database` SSDT Project

- **Visual Studio:** Right-click `CMS.Database` → **Publish** → target `CMS` on `localhost`.
- **CLI (Classic SSDT `.sqlproj` requires `msbuild` — do NOT use `dotnet build` on classic SSDT `.sqlproj`):**

```powershell
# From Developer Command Prompt / Developer PowerShell for VS
msbuild src\CMS.Database\CMS.Database.sqlproj /p:Configuration=Debug /p:Platform=AnyCPU

sqlpackage /Action:Publish `
  /SourceFile:src\CMS.Database\bin\Debug\CMS.Database.dacpac `
  /TargetConnectionString:"Server=localhost;Database=CMS;Integrated Security=True;Encrypt=True;TrustServerCertificate=True" `
  /p:BlockOnPossibleDataLoss=true
```

> **`[Production-Grade Upgrade]` Cross-Platform SDK-Style `.sqlproj` Note:** If the team opts to migrate `CMS.Database.sqlproj` to `<Sdk Name="Microsoft.Build.Sql" Version="2.4.0" />`, `dotnet build src/CMS.Database` works natively on Windows, macOS, and Linux CI agents and produces the identical `.dacpac` artifact.

### 4.3 Post-Deployment Seed & Permission Verification

1. Seed data (11 RBAC roles, permissions, master data, notification templates, initial Super Admin) executes via the DACPAC post-deployment script. The initial Super Admin password is supplied via SQLCMD publish variable and must be changed on first login (`FR-AUTH-04`).
2. Confirm `cms_app` holds **execute-only** rights (`CMS-PRD-BRD-001` v1.0 §9.5):

```sql
GRANT EXECUTE ON SCHEMA::dbo TO cms_app;
DENY SELECT, INSERT, UPDATE, DELETE ON SCHEMA::dbo TO cms_app;
-- Note: Serilog.Sinks.MSSqlServer writes to dbo.AppLogs via a dedicated log-writer SP or restricted INSERT grant on dbo.AppLogs only.
```

---

## 5. Start the Apps & Smoke Verification

### 5.1 Start Supporting Dev Emulators (Optional)

```powershell
# Terminal 1: Local SMTP catcher (port 2525, UI at http://localhost:5000)
smtp4dev --smtpport 2525 --urls http://localhost:5000

# Terminal 2 (only if testing AzureBlob storage mode):
azurite --silent --location D:\cms-azurite
```

### 5.2 Start `CMS.Api` and `CMS.Web`

```powershell
# Start CMS.Api (.NET 10 LTS + Background Worker; Swagger enabled in Development only)
dotnet run --project src/CMS.Api
```

On Windows, open `<repo-root>/CMS.sln` in Visual Studio 2026 / 2022, set **`CMS.Api`** and **`CMS.Web`** as multiple startup projects, and press **F5**.

### 5.3 Post-Setup Smoke Verification Checklist `[Production-Grade Upgrade]`

1. **Liveness Probe:** `GET https://localhost:<api-port>/health/live` → `200 OK` (`Healthy`).
2. **Readiness Probe:** `GET https://localhost:<api-port>/health/ready` → `200 OK` (confirms SQL Server `cms_app` connectivity and `D:\cms-files` writability).
3. **OpenAPI / Swagger (DEV only):** `GET https://localhost:<api-port>/swagger` → `200 OK` (confirm `ASPNETCORE_ENVIRONMENT=Development`; returns `404` in `PROD`).
4. **MVC End-to-End Sign-In:** Open `CMS.Web` login URL → sign in as seeded Super Admin → verify forced first-login password rotation (`FR-AUTH-04`), cookie flags (`HttpOnly`, `Secure`, `SameSite=Lax`), and structured log creation under `D:\cms-logs\api\` and `D:\cms-logs\web\`.

---

## 6. Run Tests

Full test strategy, test-case tables, and CI gates are defined in **`TESTING.md`**:

```powershell
# 1. .NET Framework 4.8.1 MVC Web Unit Tests (via VS Test Platform)
msbuild tests\CMS.Tests.Web\CMS.Tests.Web.csproj /t:Restore,Build /p:Configuration=Debug
vstest.console.exe tests\CMS.Tests.Web\bin\Debug\CMS.Tests.Web.dll

# 2. .NET 10 LTS Unit & Integration Tests + Cobertura Coverage (coverlet.collector 8.0.1)
dotnet test tests/CMS.Tests.Unit/CMS.Tests.Unit.csproj --collect:"XPlat Code Coverage"
dotnet test tests/CMS.Tests.Integration/CMS.Tests.Integration.csproj --collect:"XPlat Code Coverage"
reportgenerator -reports:"**/coverage.cobertura.xml" -targetdir:coverage-report -reporttypes:Html

# 3. E2E Playwright Tests (Microsoft.Playwright 1.65.1) & Postman Contract Suite
dotnet test tests/CMS.Tests.E2E/CMS.Tests.E2E.csproj
postman collection run tests/postman/cms.postman_collection.json -e tests/postman/dev.env.json
```

---

## 7. Common Setup Errors and Fixes

| # | Symptom | Cause | Fix |
|---|---|---|---|
| 1 | `CMS.Web` fails to load / targeting pack for `.NET Framework 4.8.1` not found | `.NET Framework 4.8.1` Developer Pack missing | Install `.NET Framework 4.8.1` Developer Pack via VS Installer and reload solution. |
| 2 | `error NETSDK1045` or `CMS.Api` fails to build | `.NET 10 LTS SDK (10.0.404)` missing | Install `.NET 10.0.404` SDK; verify with `dotnet --list-sdks`. |
| 3 | `MSB4019` / unsupported `.sqlproj` error on `dotnet build src/CMS.Database` | Classic SSDT `.sqlproj` is not supported by `dotnet build` | Build using `msbuild src\CMS.Database\CMS.Database.sqlproj` (or upgrade project to `Microsoft.Build.Sql 2.4.0`). |
| 4 | `Login failed for user 'cms_app'` | Wrong password or SQL Server Mixed Mode disabled | Enable *SQL Server and Windows Authentication mode* in SSMS Server Properties, restart SQL Server, reset password. |
| 5 | `A connection was successfully established... certificate chain not trusted` | SQL Server TLS self-signed cert in local dev | Dev only: add `TrustServerCertificate=True` to connection string; `UAT`/`PROD` must use a CA-trusted certificate. |
| 6 | `The EXECUTE permission was denied` / `SELECT permission denied` | Missing SP grant or accidental inline SQL | Re-run `GRANT EXECUTE ON SCHEMA::dbo TO cms_app`; move any inline query into a stored procedure (`usp_*`). |
| 7 | `CMS.Web` shows 401 loops or invalid JWT | `Jwt:SigningKey`, `Issuer`, `Audience` mismatch or OS clock skew | Align `Jwt:*` configuration; synchronize system clock; verify `SameSite=Lax` cookie settings. |
| 8 | CORS error in browser console during local Swagger / non-prod JS test | `CMS_Cors__AllowedOrigin` mismatches origin | Set exact origin (`scheme://host:port`). Note: server-to-server `CMS.Web → CMS.Api` calls do **not** trigger browser CORS; CORS applies only to non-prod Swagger/browser tools. |
| 9 | `CMS.Web` cannot reach `CMS.Api` (`HttpRequestException`) / SSL trust error | API not running or dev HTTPS cert untrusted | Start `CMS.Api` first; run `dotnet dev-certs https --trust`. |
| 10 | Port already in use / IIS Express bind failure | Port occupied by another process | Update port in `launchSettings.json` / `CMS.Web` properties or stop conflicting process. |
| 11 | DACPAC publish fails on SQLCMD variables | Missing `/v:` arguments | Supply `/v:` publish variables or pass a `.publish.xml` profile to `sqlpackage`. |
| 12 | `Cannot open database "CMS" requested by the login` | Database not created or DACPAC not published | Create `CMS` database (§4.1) and publish `CMS.Database.dacpac` (§4.2). |
| 13 | NuGet restore fails for `CMS.Web` | Classic `packages.config` / `.NET Fx` references need MSBuild/VS restore | Run `msbuild src\CMS.Web\CMS.Web.csproj /t:Restore` or build once in Visual Studio. |
| 14 | File upload fails (`500` or access denied) | `D:\cms-files` (`CMS_Storage__RootPath`) missing or read-only | Create `D:\cms-files` (§3.2) and grant Modify permissions to dev user / IIS AppPool. |
| 15 | Emails/SMS not observed in dev | SMTP catcher not running or stub provider unconfigured | Start `smtp4dev` on `localhost:2525` (§5.1) and enable the DEV SMS stub in `appsettings.Development.json`. |
| 16 | IIS `500.30` / `502.5` when hosting `CMS.Api` locally in IIS | Missing `.NET 10.0.15` Hosting Bundle or missing `CMS_*` env var | Install **ASP.NET Core 10.0.15 Hosting Bundle**, restart IIS (`iisreset`), inspect `logs\stdout_*.log` and Windows Event Viewer. |

---

## 8. Platform Notes (Windows vs. macOS / Linux)

- **Windows:** Full stack supported (`CMS.Web`, `CMS.Api`, `CMS.Database` SSDT, IIS 10.0, `SSMS 22.12.1`). Run Visual Studio as Administrator only when binding to local IIS (not required for IIS Express/Kestrel).
- **macOS / Linux:** Can build and run `CMS.Api`, `.NET 10` tests, `SqlPackage 170.6.60`, VS Code + `ms-mssql.mssql 1.48.0`, and containerized SQL Server using the pinned Dec 2026 image:
  ```bash
  docker run -e "ACCEPT_EULA=Y" -e "MSSQL_SA_PASSWORD=<StrongDevPass!>" -p 1433:1433 \
    --name cms-sql2025 -d mcr.microsoft.com/mssql/server:2025-CU11-ubuntu-24.04
  ```
  *(Supported alternative image: `mcr.microsoft.com/mssql/server:2022-CU28-ubuntu-22.04`. Never use floating `:latest` or preview tags.)*  
  **Cannot run `CMS.Web`** (`.NET Framework 4.8.1` is Windows-only) — use a Windows VM/runner for UI compilation and MVC verification.

---

## 9. Non-Local Environments (`QA/SIT`, `UAT/Staging`, `PROD`)

Per `CMS-PRD-BRD-001` v1.0 §19, promotion beyond `DEV` targets three controlled environments:
- **`QA / SIT`:** Automated CI deployment on merge to `main`, synthetic seed data (zero real PII).
- **`UAT / Staging`:** Production-like IIS/SQL topology with masked PII data (`DATA_MIGRATION.md` Mock Migration #2) for W25–W26 acceptance & JMeter performance runs.
- **`PROD`:** Separate IIS 10.0 app pools for `CMS.Web` and `CMS.Api`, SQL Server Always On + TDE + automated backups (`NFR-08`), TLS 1.2+, WAF, and `ASPNETCORE_ENVIRONMENT=Production` (Swagger disabled).

Refer to **`OPERATIONS_RUNBOOK.md`** for full infrastructure topology, `SqlPackage` CI/CD deployment, rollback, DR restore drills, and P1–P4 support SLAs.
