# CMS — Operations, Deployment, Backup/DR & Support Runbook

> **Document Location:** `docs/OPERATIONS_RUNBOOK.md`  
> **Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (§8 `NFR-03`, `NFR-08`, `NFR-10`, `NFR-11`; §9.2; §12; §16 `W27–W31`, `M6–M7`; §17 `R-06`, `R-07`, `R-09`; §18 Operations Handover Gate; §19 Environments, Deployment & Support SLAs)  
> **Related Specifications:** `ARCHITECTURE.md`, `SETUP.md`, `DATABASE.md`, `DEBUGGING.md`, `TESTING.md`, `DATA_MIGRATION.md`, `GOVERNANCE_RISK_CHANGE.md`  
> **Intended Audience:** IT Operations / SysAdmin, DBA, DevOps / Release Engineer, Support Desk (L1/L2/L3), Solution Architect, Project Manager  
> **Labeling Convention:** `[Baseline: CMS-PRD-BRD-001 v1.0]` denotes PDF baseline requirements; `[Production-Grade Upgrade]` denotes December 2026 verified hosting versions, automation pipelines, and operational safeguards.

---

## 1. Document Control & Operational Scope

This runbook governs infrastructure provisioning, CI/CD release promotion, database `.dacpac` deployment, availability & planned maintenance (`NFR-03`), backup & quarterly disaster recovery drills (`NFR-08`), observability & alerting (`NFR-11`), post-hypercare support (`P1–P4` SLAs), and the W27–W31 go-live cut-over and hypercare transition (`M6–M7`).

---

## 2. Four-Environment Architecture & Infrastructure Topology (`CMS-PRD-BRD-001` §19 & §9.2)

### 2.1 Environment Matrix `[Baseline: CMS-PRD-BRD-001 v1.0 §19]`

| Environment | Purpose | Data & Configuration Standard | Deployment Trigger |
|---|---|---|---|
| **`DEV`** | Active development and unit testing | Local SQL Server Developer edition + shared `DEV` DB; localhost IIS Express / Kestrel; synthetic seed data | Developer local / feature build (`SETUP.md`) |
| **`QA / SIT`** | System integration, API contract, Playwright E2E, and automated DAST | Synthetic seeded dataset (zero real PII); fake/sandbox external gateways | Automated CI pipeline on merge to `main` |
| **`UAT / Staging`** | Business acceptance (`W25–W26`) and `JMeter` peak-load testing (`NFR-01/02`) | **Production-like topology with masked PII** (populated via Mock Migration #2 + masking pipeline per `DATA_MIGRATION.md`) | Release candidate promotion with QA gate pass |
| **`PROD`** | Live college operations (`M6` W27 onward) | **IIS 10.0 separate app pools for `CMS.Web` and `CMS.Api`**, SQL Server HA + backups + TDE, TLS 1.2+, WAF, `Swagger` disabled (`404`) | Manual CCB/Change approval + maintenance window (`NFR-03`) |

### 2.2 Verified Hosting & Infrastructure Stack (`[Production-Grade Upgrade]` — Dec 2026 GA)

- **Compute & OS:** **`IIS 10.0`** on **`Windows Server 2025 LTSC`** (or `Windows Server 2022`), or **Azure App Service** + **Azure SQL Database** (for cloud PaaS deployment).
- **Application Pools & Runtimes (`PROD` / `UAT`):**
  - **`CMS.Web` App Pool:** `.NET CLR Version v4.0` (`Integrated` pipeline) targeting **`.NET Framework 4.8.1`** + `Microsoft.AspNet.Mvc 5.3.0`. Configure shared `<machineKey>` if horizontally scaling `CMS.Web` across multiple IIS nodes.
  - **`CMS.Api` App Pool:** `No Managed Code` hosting **ASP.NET Core `.NET 10 LTS (10.0.15)` Hosting Bundle** (replacing EOL `.NET 8`). If scaled horizontally behind IIS ARR / Load Balancer (`NFR-02`, 1,500 concurrent users), configure Redis `IDistributedCache` backplane for permission maps and token revocation checks.
  - **Background Worker (`IHostedService` / Dedicated Windows Service):** Processes attendance `<75%` alerts (`<= 15 min` SLA), notification outbox retries, fee due reminders, biometric sync, and bulk PDF exports. Set IIS AppPool **`StartMode = AlwaysRunning`** and **`Idle Time-out = 0`** (or host as a Windows Service) so scheduled jobs never sleep.
- **Database Tier (`SQL Server 2025 (17.x) CU11` / `SQL Server 2022 CU28`):**
  - **High Availability:** **Always On Availability Groups** (or Azure SQL Zone-Redundant HA) with `MultiSubnetFailover=True` in `CMS_ConnectionStrings__Default`.
  - **Isolation & Security:** Enable `READ_COMMITTED_SNAPSHOT` (`RCSI`) to prevent report reads from blocking attendance/fee writes (`R-06`), enable **Transparent Data Encryption (TDE)** for PII at rest (`NFR-04`), and bind application access strictly to the **`cms_app`** login (`EXECUTE` on `SCHEMA::dbo` stored procedures only; `DENY SELECT/INSERT/UPDATE/DELETE` on base tables).
- **Document Storage (`CMS_Storage__RootPath`):** Dedicated UNC/SAN share (e.g., `\\fs01\cms-files` or `D:\cms-files` outside IIS `wwwroot`) or private Azure Blob container, scanned via server AV (Defender/ClamAV) prior to persistence (`CMS-PRD-BRD-001` §12).
- **Configuration & Secrets Management:** Standardized `CMS_*` environment variables (`CMS_ConnectionStrings__Default`, `CMS_Jwt__SigningKey`, `CMS_Smtp__*`, `CMS_Storage__*`, `CMS_Serilog__SqlSink__ConnectionString`), IIS encrypted configuration sections, or **Azure Key Vault** — zero plaintext secrets in `Web.config` or `appsettings.json`.

---

## 3. Deployment, Rollback & Promotion Runbook (`CI/CD` + `SqlPackage`)

### 3.1 Pre-Deployment Checklist `[Production-Grade Upgrade]`

1. Approved Change Ticket (and CCB sign-off if scope/schema impacts baseline per `GOVERNANCE_RISK_CHANGE.md`).
2. `QA/SIT` and `UAT/Staging` gates passed (`TESTING.md`: unit `>= 70%`, integration, Playwright E2E, ZAP clean).
3. Generate and review `SqlPackage /Action:DriftReport` / `/Action:DeployReport` for `CMS.Database.dacpac` (`Microsoft.SqlServer.DacFx 170.6.60` / `Microsoft.SqlPackage 170.6.60`) to verify zero unintended table drops or data-loss warnings.
4. Confirm pre-deployment SQL Server full/differential backup completed with `WITH CHECKSUM`.
5. For planned `PROD` releases, verify `>= 48 hours` advance stakeholder notice (`NFR-03`).

### 3.2 Step-by-Step Release Sequence

1. **Enter Maintenance Mode:** Place `app_offline.htm` in `CMS.Web` physical directory, drain active `CMS.Api` requests, and pause the Background Worker service cleanly.
2. **Deploy Database Schema (`CMS.Database.dacpac`):**
   ```powershell
   sqlpackage /Action:Publish `
     /SourceFile:artifacts\CMS.Database.dacpac `
     /TargetConnectionString:"$env:CMS_DEPLOY_SQL_CONN" `
     /p:BlockOnPossibleDataLoss=true `
     /p:BackupDatabaseBeforeChanges=true
   ```
   Verify idempotent post-deployment seed scripts completed and `cms_app` retains `EXECUTE`-only permissions.
3. **Deploy `CMS.Api` & Background Worker (`.NET 10.0.15`):**
   - Stop `CMS.Api` AppPool -> swap immutable build artifact -> verify `ASPNETCORE_ENVIRONMENT=Production` -> start AppPool & Background Worker.
   - Verify `GET https://api.<college-domain>/health/live` (`200 OK`), `GET /health/ready` (`200 OK`), and `GET /swagger` returns **`404 Not Found`** (`CMS-PRD-BRD-001` §11.1).
4. **Deploy `CMS.Web` (`.NET Framework 4.8.1` / `MVC 5.3.0`):**
   - Deploy MSBuild WebDeploy package (`debug="false"` in `Web.config` Release transform), confirm `HttpOnly` + `Secure` + `SameSite=Lax` auth cookie flags, `HSTS`, and `CSP` headers.
5. **Exit Maintenance & Post-Deploy Smoke Verification:**
   - Remove `app_offline.htm`.
   - Execute read/login/PDF smoke tests on a non-billable smoke verification account, inspect `dbo.AppLogs` and `D:\cms-logs\web\` for zero startup errors, and close the maintenance notice.

### 3.3 Rollback Procedure

- **Application-Only Defect (`CMS.Web` / `CMS.Api`):** Re-enable `app_offline.htm`, redeploy the prior verified build artifact (`N-1`), restart AppPools, and re-verify `/health/ready` and smoke tests.
- **Database Schema Regression:** Immediately halt traffic (`app_offline.htm`), restore the pre-deployment SQL Server backup (`WITH RECOVERY`), redeploy `N-1` application artifacts, and validate ledger/audit consistency. **Never** run ad-hoc manual DDL hotfixes directly in `PROD` without DBA + Solution Architect sign-off.

---

## 4. Availability & Planned Maintenance Policy (`NFR-03`)

- **Availability SLA (`[Baseline: CMS-PRD-BRD-001 v1.0 §8 NFR-03]`):** **99.5% uptime during academic hours (`7:00 AM – 10:00 PM IST`)** (maximum ~2.25 hours unplanned downtime per 30-day month within academic hours).
- **Planned Maintenance Window Protocol (`[Baseline + Production-Grade Upgrade]`):**
  - Schedule routine OS patching, SQL CU updates, and non-emergency releases strictly outside academic hours (**`10:30 PM – 5:30 AM IST`**, preferably Sundays/institutional holidays).
  - Freeze non-emergency changes during **Admissions Merit Publication**, **Semester Examinations**, **Result Publication Week**, and **Fee Due-Date Peaks**.
  - **Mandatory 48-Hour Advance Announcement (`NFR-03`):** Publish an in-app maintenance banner (`Notices`) and send email notification to staff/students **`>= 48 hours`** before any planned `PROD` downtime; publish completion confirmation afterward.

---

## 5. Backup, Disaster Recovery (`NFR-08`) & Quarterly Restore Drill

### 5.1 Backup Policy & Recovery Targets

| Asset | Frequency & Method | Retention & Storage | Target SLA |
|---|---|---|---|
| **`CMS` SQL Server Database** | **Daily Full Backup** (`01:00 AM IST`, `WITH CHECKSUM`) + **Hourly Transaction Log Backups** (`.trn`) `[Baseline NFR-08]` | 7 days fast local + 30 days daily + 12 months monthly in **immutable off-host / geo-redundant storage** `[Upgrade]` | **`RPO <= 1 hour`** · **`RTO <= 4 hours`** |
| **TDE Keys & Certificates** `[Upgrade]` | Backup **Service Master Key (SMK)**, **Database Master Key (DMK)**, and **TDE Certificate + Private Key** on every rotation | Offline HSM / Azure Key Vault + encrypted dual-custody vault *(a SQL backup cannot be restored without its TDE certificate!)* | Required before any DB restore |
| **File Store (`CMS_Storage__RootPath`)** | Hourly/daily incremental snapshot replication matching DB RPO | Off-host geo-redundant immutable storage | `RPO <= 1 hour` |
| **Audit Logs (`NFR-10`)** | `AuditLog`, `LoginAudit`, `PaymentWebhookEvents` retained **`>= 7 years`** `[Baseline NFR-10]` | Yearly table partitioning/compression + cold immutable archive | 7-year regulatory retention |

### 5.2 Step-by-Step Quarterly DR Restore Drill Procedure `[Baseline NFR-08 + Upgrade]`

Execute **once per quarter** against an isolated DR/Staging SQL Server and app host (never touching `PROD`):

1. **Start RTO Clock (`T-0`):** Select a random recovery timestamp `T_target` within the past 24 hours to prove `<= 1 h` RPO point-in-time recovery.
2. **Step 1 — Restore TDE Certificate:** Restore the DMK and TDE Certificate + Private Key on the isolated DR SQL Server instance.
3. **Step 2 — Restore Database Point-in-Time:**
   ```sql
   RESTORE DATABASE CMS_DR_Verify FROM DISK = '\\backup\CMS_Full.bak' WITH NORECOVERY, STATS = 10;
   RESTORE LOG CMS_DR_Verify FROM DISK = '\\backup\CMS_Log_01.trn' WITH NORECOVERY;
   -- Apply subsequent .trn files up to T_target:
   RESTORE LOG CMS_DR_Verify FROM DISK = '\\backup\CMS_Log_Latest.trn' WITH RECOVERY, STOPAT = '2026-12-01T14:15:00';
   ```
4. **Step 3 — Restore File Store Snapshot:** Restore `CMS_Storage__RootPath` snapshot matching `T_target`; verify sample `SHA-256` file checksums against `ApplicationDocuments` / `StudentDocuments`.
5. **Step 4 — Integrity & Permission Verification:** Run `DBCC CHECKDB ('CMS_DR_Verify') WITH NO_INFOMSGS;`, verify `cms_app` SID mapping (`ALTER USER cms_app WITH LOGIN = cms_app;`), and inspect `MAX(Timestamp)` in `AuditLog` / `Payments` vs `T_target` to prove `RPO <= 1 h`.
6. **Step 5 — App Connectivity & Smoke Verification:** Point DR `CMS.Api` + `CMS.Web` to `CMS_DR_Verify`, confirm `GET /health/ready == 200 OK`, and execute login, student lookup, and PDF receipt smoke checks.
7. **Stop RTO Clock & Record Sign-Off:** Log actual `RPO` (`<= 1 h`) and `RTO` (`<= 4 h`) below.

#### Quarterly DR Drill Sign-Off Log Template

| Field | Drill Record Entry |
|---|---|
| **Drill Date & Quarter** | `<dd-MMM-yyyy> / Q<1-4> <YYYY>` |
| **Participants (DBA / IT Ops / QA)** | `<names>` |
| **Backup Full + Log Timestamps** | `<dd-MMM-yyyy HH:mm IST>` |
| **Target `STOPAT` Timestamp (`T_target`)** | `<dd-MMM-yyyy HH:mm IST>` |
| **Actual `RPO` Achieved (`<= 1 h`)** | `<minutes>` |
| **Actual `RTO` Achieved (`<= 4 h`)** | `<hours / minutes>` |
| **`DBCC CHECKDB` & `/health/ready` Result** | `<PASS / FAIL>` |
| **Issues Found & Corrective Actions** | `<none or action items with due dates>` |
| **Sign-Off (DBA & IT Head)** | `<signatures & date>` |

---

## 6. Logging, Monitoring, Health Checks & Alerting (`NFR-11` & `NFR-05`)

- **Structured Logging Pipeline (aligned with `ARCHITECTURE.md` & `DEBUGGING.md`):**
  - **`CMS.Api` & Background Worker (`.NET 10 LTS`):** **`Serilog 4.4.1`** + **`Serilog.AspNetCore 11.0.0`** + **`Serilog.Sinks.File 7.0.0`** (daily rolling JSON files, 30-day hot retention) + **`Serilog.Sinks.MSSqlServer 8.1.0`** (`dbo.AppLogs` table).
  - **`CMS.Web` (`.NET Framework 4.8.1`):** **`NLog 6.2.2`** / **`NLog.Web 6.3.0`** + **`Elmah.Mvc 2.1.2`** (`/elmah` restricted strictly to `Super Admin` + internal admin IP).
  - **Correlation & Privacy (`NFR-05`, `NFR-11`):** Propagate `X-Correlation-Id` (`traceId`) across every hop. Custom Serilog destructuring and NLog layout filters redact passwords, JWTs, `RefreshToken`s, Aadhaar/national IDs, mobile numbers, emails, and payment card/UPI details before writing to any sink.
- **Health Endpoints (`NFR-11`):**
  - `GET /health/live` — Lightweight process heartbeat (`200 OK`).
  - `GET /health/ready` — Deep readiness probe verifying SQL Server connectivity (`SELECT 1` as `cms_app`), `CMS_Storage__RootPath` read/write access, and Background Worker heartbeat (`503 Service Unavailable` when degraded).

### Operational Alerting Thresholds `[Production-Grade Upgrade]`

| Signal | Warning Threshold | Critical Alert (Page On-Call) | Tied SLA / Requirement |
|---|---|---|---|
| **`/health/live` or `/health/ready`** | 1 failed probe | **2 consecutive failures (`60 s`)** | `NFR-03` / `P1` |
| **HTTP `5xx` Error Rate** | `> 1%` over 5 min | **`> 5%` over 5 min** | `NFR-11` / `P1–P2` |
| **API p95 Latency** | `> 500 ms` sustained 5 min | **`> 2,000 ms` sustained 5 min** | `NFR-01` |
| **Attendance `<75%` Alert Lag** | `> 10 min` queue age | **`> 15 min` queue age** | `CMS-PRD-BRD-001` §18.1 (`<= 15 min`) |
| **Payment Webhook / Pending Order Lag** | `> 15 min` `Pending` order | **Gateway `5xx` burst / HMAC fail spike** | `FR-FEE-04` / `P1` |
| **SQL Server CPU / Blocking / Disk** | CPU `> 75%` / Disk `< 20%` free | **CPU `> 90%` / Blocking `> 30 s` / Disk `< 10%`** | `R-06` / `NFR-08` |

---

## 7. Post-Hypercare Support Model (`P1`–`P4`) & Incident Playbooks

### 7.1 Support SLA Matrix `[Baseline: CMS-PRD-BRD-001 v1.0 §19]`

| Severity | Definition | Response SLA | Resolution SLA |
|---|---|---|---|
| **P1 - Critical** | System down / payments or results blocked | **30 min** | **4 hours** |
| **P2 - High** | Major function impaired, no workaround | **2 hours** | **1 business day** |
| **P3 - Medium** | Function impaired, workaround exists | **1 business day** | **5 business days** |
| **P4 - Low** | Cosmetic / enhancement request | **2 business days** | **Next release** |

**Escalation Path:** **L1 Helpdesk / IT Ops** (ticket triage, `traceId` capture per `DEBUGGING.md`, status page) → **L2 App Support & DBA** (within 15 min for P1; SP/log inspection, worker restart, SQL diagnostics) → **L3 Solution Architect / Engineering & Vendor** (code hotfix, gateway/SMS vendor escalation).

### 7.2 Mandatory Production Incident Playbooks `[Production-Grade Upgrade]`

1. **Payment Gateway Outage or Webhook Delay:**
   - Confirm gateway status page and `CMS.Api` outbound TLS/DNS health -> publish portal banner directing students to temporary counter/challan fallback (`R-05`) -> once gateway recovers, trigger/verify the background reconciliation job to poll ambiguous `Pending` orders -> verify zero duplicate receipts (`PaymentWebhookEvents.EventKey` + `Payments.IdempotencyKey`).
2. **Result-Day or Fee-Deadline Peak Load (`R-06`, 1,500 Concurrent Users):**
   - Check IIS AppPool queue length and `CMS.Api` horizontal instances -> inspect SQL Server `sys.dm_exec_requests` & Query Store for parameter sniffing or lock waits -> verify `IMemoryCache` / Redis hit ratio & `RCSI` -> if needed, tighten rate limit on heavy batch MIS exports (`10/min`) while preserving `/students/*/results`, `/fees/*`, and `/auth/*` throughput.
3. **SQL Server Always On AG Failover:**
   - Confirm AG primary role transition in SSMS -> verify `CMS.Api` (`Microsoft.Data.SqlClient 8.0.0` with `MultiSubnetFailover=True`) reconnects cleanly -> validate `GET /health/ready == 200` -> inspect Background Worker outbox for any interrupted retries -> verify zero data loss.
4. **TLS Certificate & JWT Signing Key (`kid`) Rotation:**
   - **JWT `kid` Rotation:** Add `kid_new` to `CMS.Api` token-validation key ring first -> wait `> AccessTokenMinutes + RefreshToken` grace window (or keep `kid_old` in validation-only mode until active tokens expire) -> switch token signing to `kid_new` -> retire `kid_old`.
   - **TLS Certificate Renewal:** Renew and bind IIS/WAF TLS 1.2+/1.3 certificates **`>= 14 days` prior to expiry**; verify zero downtime via external TLS probe.

---

## 8. Go-Live Cut-Over (W27), Hypercare (W28–W31) & Operations Handover Gate

### 8.1 Phase 11 Training & Go-Live Cut-Over Runbook (W27 — Milestone `M6`)

- **Entry Prerequisites:** `M5` UAT sign-off (`W26`), `0` open Critical/High defects, independent VAPT clean (`0` Critical/High), train-the-trainer sessions & role user manuals complete.
- **Cut-Over Timeline (`T-48h` to `T+4h`):**
  1. `T-48h`: Issue `PROD` cut-over & legacy system freeze announcement (`NFR-03`).
  2. `T-12h`: Freeze legacy spreadsheets/systems -> take final legacy backup & export final extracts (`DATA_MIGRATION.md`).
  3. `T-6h`: Take pre-cut-over `PROD` SQL snapshot -> deploy `CMS.Database.dacpac` (`SqlPackage 170.6.60`).
  4. `T-4h`: Execute Final Production Data Migration load -> run automated **100% record-count & `INR 0.00` financial ledger reconciliation** -> obtain Registrar, COE, Finance, DBA, and PM sign-off (`DATA_MIGRATION.md` §6).
  5. `T-1h`: Deploy `CMS.Api` & `CMS.Web` -> verify `/health/ready == 200`, Swagger `404`, and E2E smoke tests -> switch DNS/WAF live.
  6. `T+0`: Formal **Go/No-Go sign-off** per `CMS-PRD-BRD-001` §16.2 RACI (`Sponsor: A`, `PM: R`, `Architect/BA/QA/Business Owners: C`).

### 8.2 Phase 12 Hypercare Operations Cadence (W28–W31 — Milestone `M7`)

- 4-week intensive stabilization led by PM, L2/L3 devs, DBA, and BA:
  - Daily 15-minute war-room triage standup; immediate alerting on `P1` incidents and `<15 min` attendance alert SLA.
  - Daily audit of payment webhook reconciliation, notification outbox dead-letters, and `dbo.AppLogs` errors.
  - Weekly KPI & adoption tracking against `BO-01`–`BO-08` (`>= 85%` active provisioned users by month 3).

### 8.3 Operations Handover Gate Checklist (`CMS-PRD-BRD-001` §18 → `M7` Closure)

- [ ] Deployment guide and rollback procedure verified cleanly on `UAT/Staging` and `PROD`.
- [ ] Backup & DR runbook complete; initial baseline DR restore drill executed and signed off (`RPO <= 1 h`, `RTO <= 4 h`).
- [ ] Structured logging (`Serilog`/`NLog`), PII masking, `/health/live`, `/health/ready`, and `P1–P4` alerting dashboards active and tested.
- [ ] Post-hypercare `P1–P4` SLAs and L1/L2/L3 escalation contacts formally signed off by IT Head, PM, and Project Sponsor.
- [ ] All `P1`/`P2` hypercare defects closed; remaining `P3`/`P4` items formally transitioned to steady-state backlog.
