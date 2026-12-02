# College Management System (CMS) — Governance, Risk & Change Management

**Companion Document ID:** `CMS-GOV-001`  
**Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (`01 December 2026`, `Internal - Confidential`)  
**Cross-References:** `PRD.md`, `FEATURES.md`, `PLAN.md`, `TRACEABILITY_MATRIX.md`, `OPERATIONS_RUNBOOK.md`, `DATA_MIGRATION.md`, `ARCHITECTURE.md`, `DESIGN.md`, `INTEGRATIONS.md`, `TESTING.md`

> **Authority & Labeling Rule:** Per Requirement R1, `CMS-PRD-BRD-001` v1.0 is the primary authoritative baseline. All content originating directly from the PDF is tagged **`[Baseline: CMS-PRD-BRD-001 v1.0]`**; production-ready governance enhancements beyond the PDF text are explicitly tagged **`[Production-Grade Upgrade]`**.

---

## 1. Document Control & Revision History

### 1.1 Authoritative Baseline Metadata `[Baseline: CMS-PRD-BRD-001 v1.0]`

| Attribute | Value |
|---|---|
| **Document ID** | `CMS-PRD-BRD-001` |
| **Document Title** | Product & Business Requirements Document (PRD / BRD) — College Management System |
| **Baseline Version** | `1.0 (Baseline for Sign-off)` |
| **Baseline Date** | `01 December 2026` |
| **Prepared By** | Project Manager, PMO |
| **Baseline Status** | Draft for Stakeholder Review |
| **Classification** | Internal - Confidential |
| **Document Purpose** | Defines the business need, product scope, functional and non-functional requirements (`79 FRs`: `55 Must / 21 Should / 3 Could`, `NFR-01..12`), architecture, and delivery plan; single source of truth for design, estimation, development, testing, and UAT (PDF Cover, §1.1). |

### 1.2 Intended Audience `[Baseline: CMS-PRD-BRD-001 v1.0 §1.2]`

- **College management and business owners** — to validate scope and priorities.
- **Solution architects, developers, and DBAs** — to design and build the system.
- **QA / test team** — to derive test cases and traceability (`TRACEABILITY_MATRIX.md`).
- **PMO** — to plan, track, and control change.

### 1.3 Baseline Revision History `[Baseline: CMS-PRD-BRD-001 v1.0 §2]`

| Version | Date | Author | Description |
|---|---|---|---|
| `0.1` | `10-Nov-2026` | Project Manager | Initial draft from discovery workshops |
| `0.5` | `20-Nov-2026` | PM / Business Analyst | Module requirements, NFRs, architecture added |
| `1.0` | `01-Dec-2026` | Project Manager | Baseline version issued for stakeholder sign-off |

### 1.4 Governance Companion Document Control `[Production-Grade Upgrade]`

| Attribute | Value |
|---|---|
| **Companion Document ID** | `CMS-GOV-001` |
| **File Path** | `docs/GOVERNANCE_RISK_CHANGE.md` |
| **Aligned Baseline** | `CMS-PRD-BRD-001` v1.0 (`01-Dec-2026`) |
| **Version** | `1.0` (`02-Dec-2026`) — Production-grade governance extraction & upgrade |
| **Owner** | Project Manager, PMO |
| **Classification** | Internal - Confidential |
| **Status** | Ready for Milestone M1 Stakeholder Sign-off |
| **Synchronization Rule** | Any approved Change Request (CR) under §7 increments the `CMS-PRD-BRD-001` / `PRD.md` version and requires synchronized updates to `GOVERNANCE_RISK_CHANGE.md`, `PLAN.md`, and `TRACEABILITY_MATRIX.md`. |

---

## 2. Distribution & Approval Sign-Off Table

### 2.1 Sign-Off Attestation `[Baseline: CMS-PRD-BRD-001 v1.0 §22]`

> *"By signing below, stakeholders confirm that this document accurately captures the business and product requirements for Release 1.0 of the College Management System and approve it as the baseline for design and development."*  
> **PMO Governance Rule (PDF §2):** Signatory names and execution dates are intentionally unpopulated prior to the Milestone M1 sign-off ceremony and are recorded by the PMO upon formal approval.

### 2.2 Formal Approval & Distribution Matrix `[Baseline: CMS-PRD-BRD-001 v1.0 §§2, 22]` + `[Production-Grade Upgrade]`

| # | Governance Role | Governance Responsibility (PDF §2) | Gate Authority `[Production-Grade Upgrade]` | Designated Signatory (PMO Entry at Sign-Off) | Signature | Approval Date |
|---|---|---|---|---|---|---|
| 1 | **Project Sponsor (Principal / Director)** | Approves scope, budget and release | Accountable (`A`) for `M1` Requirements, CCB Chair, `M6` Go-live decision, `M7` Closure | Principal / Director — recorded by PMO at `M1` gate | *Pending M1 Sign-off* | *Target: End W4* |
| 2 | **Registrar / Head of Administration** | Business owner — admissions, records | Business acceptance for Admissions, SIS, Certificates, Notices, Hostel/Transport; `M1` & `M5` UAT sign-off | Registrar / Head of Administration — recorded by PMO at `M1` gate | *Pending M1 Sign-off* | *Target: End W4* |
| 3 | **Head / Controller of Examinations** | Business owner — exams and results | Business acceptance for Grading Regulations, Hall Tickets, Marks, `SGPA`/`CGPA` Results; `M1` & `M5` UAT sign-off | Controller of Examinations — recorded by PMO at `M1` gate | *Pending M1 Sign-off* | *Target: End W4* |
| 4 | **Finance Controller** | Business owner — fees and accounts | Business acceptance for Fee Structures, Concessions, Payment Gateway KYC/Webhooks, Refunds, Tally Export; `M1` & `M5` UAT sign-off | Finance Controller — recorded by PMO at `M1` gate | *Pending M1 Sign-off* | *Target: End W4* |
| 5 | **IT Head / Solution Architect** | Technical approval | Responsible (`R`) for Architecture, Security/VAPT compliance, Hosting/DR, and R2 stack standards; `M2` Design sign-off | IT Head / Solution Architect — recorded by PMO at `M1` gate | *Pending M1 Sign-off* | *Target: End W4* |
| 6 | **Project Manager** | Document owner | Accountable (`A`) for delivery plan (`W1–W31`), Risk/CR tracking, and `M1–M7` gate readiness | Project Manager (PMO) — recorded by PMO at `M1` gate | *Pending M1 Sign-off* | *Target: End W4* |

---

## 3. Stakeholder Register `[Baseline: CMS-PRD-BRD-001 v1.0 §5.1]` + `[Production-Grade Upgrade]`

| # | Stakeholder Group (PDF §5.1) | Core Interest (PDF §5.1) | Influence (PDF §5.1) | Engagement Forum (PDF §5.1) | Power/Interest Strategy `[Upgrade]` | Primary Communication Channels & Cadence `[Upgrade]` | Mapped RBAC Roles (PDF §5.2) |
|---|---|---|---|---|---|---|---|
| 1 | **Principal / Management** | ROI, compliance, visibility | High | Steering committee, monthly | Manage Closely (High Power / High Interest) | Monthly Steering Committee deck, milestone gate briefings (`M1–M7`), live KPI dashboard preview | `Management / Principal` |
| 2 | **Registrar / Admin office** | Admissions, records, certificates | High | Workshops, UAT | Manage Closely (High Power / High Interest) | Bi-weekly requirements/sprint demos, workflow wireframe reviews, UAT test-execution portal | `Registrar / Admin Staff`, `Librarian`, `Hostel / Transport Warden` |
| 3 | **Controller of Examinations** | Exam process and results | High | Workshops, UAT | Manage Closely (High Power / High Interest) | Grading regulation workshops (`W2–W4`), golden-file sign-off reviews, Sprint 5–6 demo, `M5` UAT sign-off | `Exam Controller` |
| 4 | **Accounts / Finance** | Fee collection and reconciliation | High | Workshops, UAT | Manage Closely (High Power / High Interest) | Payment gateway KYC sync (`W2`), Tally export format review, Sprint 5–6 demo, mock migration ledger check | `Accountant` |
| 5 | **HODs & Faculty** | Attendance, marks, timetable | Medium | Demos, training | Keep Informed / Engage (Med Influence / High Op Interest) | Sprint 3–6 end-of-sprint demos, department change champions (`R-03`), train-the-trainer (`W27`) | `HOD`, `Faculty` |
| 6 | **Students** | Self-service, results, fee payment | Medium | Surveys, pilot group | Keep Informed (Med Influence / High End-User Interest) | Pilot UAT usability group (`W25`), pre-launch orientation guides, in-app/email/SMS announcements | `Student` |
| 7 | **Parents** | Visibility of attendance, results, dues | Low | Communication, portal | Keep Informed (Low Influence / Med Interest) | Circular/email/SMS onboarding notifications, self-service portal user guide | `Parent / Guardian` |
| 8 | **IT Department** | Hosting, security, support | High | Technical reviews | Manage Closely (High Power / High Tech Interest) | Weekly architecture/infra reviews, CI/CD & SSDT/IIS security reviews, VAPT (`W22–W24`), Ops handover (`W27–W31`) | `Super Admin` (with PMO/IT Ops) |

---

## 4. 10-FTE Team Structure & RACI Matrix

### 4.1 10-FTE Delivery Team Composition `[Baseline: CMS-PRD-BRD-001 v1.0 §16.2]` + `[Production-Grade Upgrade]`

| # | Role (PDF §16.2) | Headcount (FTE) | RACI Group | Primary Responsibilities & Owned Artifacts `[Production-Grade Upgrade]` |
|---|---|---|---|---|
| 1 | **Project Manager (PM)** | 1 | `PM` | Owns `PLAN.md`, `GOVERNANCE_RISK_CHANGE.md`, `W1–W31` schedule, sprint governance, risk tracking (`R-01..09`), CCB coordination, `M1–M7` gate reporting. |
| 2 | **Business Analyst (BA)** | 1 | `BA` | Leads requirements workshops (`W2–W4`), maintains `PRD.md`, `FEATURES.md`, `TRACEABILITY_MATRIX.md`, COE grading rules (`R-04`), legacy templates (`R-02`), UAT coordination. |
| 3 | **Solution Architect** | 1 | `Architect` | Owns `ARCHITECTURE.md`, `SYSTEM_DESIGN.md`, `API.md`, `AUTH_SECURITY.md`, Decision `D-01` (`DESIGN.md`), R2 stack compliance (`.NET 10 LTS` / `.NET Fx 4.8.1`), peak-load design (`R-06`), CR technical impact. |
| 4 | **DBA / SQL Developer** | 1 | `Dev Team` | Owns `DATABASE.md`, `CMS.Database` SSDT `.sqlproj`, 3NF schema, `usp_*` stored procedures, TVPs, indexes, query tuning, `DATA_MIGRATION.md` mock/final migrations (`R-02`), backup/DR scripts. |
| 5 | **.NET Developers (MVC + API)** | 3 | `Dev Team` | Build `CMS.Web` (`.NET Fx 4.8.1` / MVC `5.3.0`), `CMS.Api` (`.NET 10 LTS`), `CMS.Business`, `CMS.DataAccess`, `CMS.Models`, `INTEGRATIONS.md` adapters, unit tests (`>= 70%` coverage). |
| 6 | **UI Developer** | 1 | `Dev Team` | Implements `DESIGN.md` master layout, shared `theme.css`, Bootstrap `5.3.9` / Tailwind CSS `4.3.5` views, jQuery unobtrusive validation, DataTables, Chart.js, print CSS, WCAG 2.1 AA compliance. |
| 7 | **QA Engineers** | 2 | `QA` | Own `TESTING.md`, RTM test mapping, Playwright `1.65.1` E2E, `postman-cli`/Newman API suites, JMeter `5.6.3` `1,500`-VU load tests, OWASP ZAP `2.17.1` CI gates, `axe-core` accessibility audits, UAT defect triage. |
| — | **Total Team** | **10 FTE** | — | Hybrid delivery: Waterfall baseline (`W1–W7`) + 7 Agile sprints (`W8–W21`) + SIT/Migration/UAT/Go-live/Hypercare (`W22–W31`). |

### 4.2 Baseline RACI Matrix `[Baseline: CMS-PRD-BRD-001 v1.0 §16.2]`

Legend: **R** = Responsible (executes), **A** = Accountable (single final owner/approver), **C** = Consulted (provides input), **I** = Informed (updated on outcome).

| Activity (PDF §16.2) | Sponsor | PM | BA | Architect | Dev Team | QA | Business Owners |
|---|---|---|---|---|---|---|---|
| **Requirements** | A | R | R | C | I | C | C |
| **Architecture & design** | I | A | C | R | C | I | I |
| **Development** | I | A | C | C | R | I | I |
| **Testing (SIT)** | I | A | C | I | C | R | I |
| **UAT** | I | A | R | I | C | C | R |
| **Go-live decision** | A | R | C | C | I | C | C |

### 4.3 Extended Governance, Migration, Security & Operations RACI `[Production-Grade Upgrade]`

| Activity | Sponsor | PM | BA | Architect | Dev Team (incl. DBA) | QA | Business Owners | IT Dept / Ops |
|---|---|---|---|---|---|---|---|---|
| **Data Migration & 100% Reconciliation (`W18–W25`, §16/§18)** | I | A | R | C | R *(DBA lead)* | C | R *(data sign-off)* | C |
| **Security Audit, OWASP ZAP & Independent VAPT (`W22–W24`, §12/§18)** | I | A | I | R | R *(fixes)* | R *(ZAP/retest)* | I | C *(IT Head)* |
| **Change Request (CR) & CCB Approval (§20)** | A *(CCB)* | R *(CCB)* | C | C *(impact)* | I | C | A/C *(Relevant BO)* | I |
| **Production Cut-over & Hypercare (`W27–W31`, §16/§18)** | I | A | C | C | R | C | I | R |
| **Operations Handover & Post-Hypercare SLAs (§18/§19)** | I | A | I | C | C | I | I | R *(Support Team)* |

---

## 5. Assumptions, Constraints & Dependencies

### 5.1 Assumptions

| ID | Category / Source | Statement | Governance Impact & Validation Checkpoint |
|---|---|---|---|
| `A-01` | `[Baseline: CMS-PRD-BRD-001 v1.0 §15]` | The college provides Windows Server / SQL Server licences (or Azure subscription) and domain/SSL certificate. | Validated under Open Decision `OD-05` by **`M2` (`End W7`)**; required before `QA/SIT` & `UAT` environment provisioning. |
| `A-02` | `[Baseline: CMS-PRD-BRD-001 v1.0 §15]` | Business owners are available for workshops, reviews and UAT as per plan. | Requires dedicated calendar commitment in `W2–W4` (Requirements), sprint-end demos (`W9–W21`), and `W25–W26` (UAT). |
| `A-03` | `[Baseline: CMS-PRD-BRD-001 v1.0 §15]` | Legacy data is provided in Excel/CSV in agreed templates for migration. | BA & DBA issue agreed CSV/Excel templates in `W2–W4` / `W10–W14` (`DATA_MIGRATION.md`) ahead of Mock Migration #1 (`W18`). |
| `A-04` | `[Baseline: CMS-PRD-BRD-001 v1.0 §15]` | University grading and examination rules are documented and stable for Release 1.0. | COE signs off grading formulas & golden test datasets by **`M1` (`End W4`)** (`OD-03`, Risk `R-04`). |
| `A-05` | `[Production-Grade Upgrade]` (§4.2 & `NFR-10` reconciliation) | Historical records older than 5 academic years are archived as read-only files rather than migrated into transactional tables (§4.2), while post-go-live transactional audit logs are retained `>= 7 years` (`NFR-10`). | Confirmed in `DATA_MIGRATION.md` and `OPERATIONS_RUNBOOK.md` to eliminate scope ambiguity between §4.2 and `NFR-10`. |

### 5.2 Constraints (Including R2 `.NET 10 LTS` Standardization)

| ID | Category / Source | Constraint Specification | Rationale / Upgrade Alignment |
|---|---|---|---|
| `C-01` | `[Baseline: CMS-PRD-BRD-001 v1.0 §§9.5, 15]` | **Mandated architecture & data-access stack:** ASP.NET MVC 5, ASP.NET Core REST API, SQL Server, Stored Procedures (`usp_*`), ADO.NET (**no ORM**). | Enforces predictable query performance, zero inline/dynamic SQL, and strict app/DB separation. |
| `C-02` | `[Baseline: CMS-PRD-BRD-001 v1.0 §§9.2, 15]` | **Baseline runtime & OS constraint:** MVC 5 runs on `.NET Framework 4.8` (**Windows/IIS only**); the API runs on `.NET 8`. | **`[Production-Grade Upgrade]` — R2 Stack Standardization (Verified `02-Dec-2026`):** `.NET 8 (LTS)` reached End of Support on **`10-Nov-2026`**. To satisfy R2 (verified stable, supported production releases only) while preserving the PDF's LTS intent, `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, and `CMS.Tests` standardize on **`.NET 10 LTS` (`10.0.15`, SDK `10.0.404`, supported until `14-Nov-2028`)**; `CMS.Web` standardizes on **`.NET Framework 4.8.1`** + `Microsoft.AspNet.Mvc 5.3.0` (preserving the **Windows/IIS-only** hosting constraint); and the database standardizes on **`SQL Server 2025 (17.x) CU11`** (`SQL Server 2022 CU28` compatible). `CMS.Models` remains `netstandard2.0`. |
| `C-03` | `[Baseline: CMS-PRD-BRD-001 v1.0 §15]` | **Hard schedule constraint:** Go-live must be before the start of the next admission cycle. | Locks critical path through `M6` Go-live (`W27`) and `M7` Project closure (`W31`); any CR threatening `W27` requires Sponsor CCB approval or deferral to Release 2.0. |
| `C-04` | `[Production-Grade Upgrade]` (PDF §9.4 Decision `D-01`) | **UI framework hard rule:** Bootstrap `5.3.9` primary; Tailwind CSS `4.3.5` permitted only on public-facing admissions/portal pages if chosen; mixing Bootstrap and Tailwind on the same page is strictly prohibited. | Prevents CSS specificity conflicts, bundle bloat, and broken MVC 5 unobtrusive validation. |
| `C-05` | `[Production-Grade Upgrade]` (PDF §§9.5, 12) | **Least-privilege DB execution:** Application SQL login (`cms_app`) holds `EXECUTE` permission on stored procedures only, with explicit `DENY` on direct table `SELECT/INSERT/UPDATE/DELETE`. | Enforced via SSDT post-deployment verification scripts (`SETUP.md`, `AUTH_SECURITY.md`). |

### 5.3 Dependencies

| ID | Category / Source | Dependency | Blocking Impact & Required Lead Time |
|---|---|---|---|
| `Dep-01` | `[Baseline: CMS-PRD-BRD-001 v1.0 §15]` | Payment gateway merchant account approval and SMS sender ID (DLT) registration. | KYC & TRAI DLT entity/template registration carry multi-week vendor/telecom lead times. Initiate by **`W2`** (`R-05`, `OD-02`, `OD-04`); blocks Sprint 3–4 notifications (`W12`) and Sprint 5–6 live PG testing (`W16`). |
| `Dep-02` | `[Baseline: CMS-PRD-BRD-001 v1.0 §15]` | Network/Wi-Fi availability in classrooms for faculty attendance entry. | Campus IT must verify classroom Wi-Fi coverage ahead of Sprint 3–4 demos (`W15`) and UAT (`W25`). |
| `Dep-03` | `[Baseline: CMS-PRD-BRD-001 v1.0 §15]` | Timely sign-off of requirements and wireframes. | Blocks Design start (`M1` End `W4`) and Development start (`M2` End `W7`). |
| `Dep-04` | `[Production-Grade Upgrade]` (PDF §§12, 18) | Independent third-party VAPT vendor engagement and test-window scheduling. | Must be contracted by `W16` so VAPT executes during Phase 8 (`W22–W24`) with remediation time before `M5` UAT. |
| `Dep-05` | `[Production-Grade Upgrade]` (PDF §§7.9, 7.14, 14) | Prescribed University Portal export formats (NAAC/AICTE/University) and college Tally ledger/voucher schema. | Registrar & Finance Controller must supply sample prescribed formats by `W14` ahead of Sprint 5–7 builds (`FR-FEE-08`, `FR-RPT-03`). |
| `Dep-06` | `[Production-Grade Upgrade]` (PDF §§7.7, 14) | Biometric attendance device export specification (CSV schema or intermediate DB view) if `FR-ATT-06` (`Could`) is activated in Sprint 7. | Campus IT supplies device vendor specification by `W16` if `FR-ATT-06` is scheduled. |

---

## 6. Full Risk Register (`R-01`–`R-09`)

### 6.1 Risk Rating Matrix `[Production-Grade Upgrade]`

- **Critical:** High Probability × High Impact (`R-01`)
- **High:** High × Medium (`R-02`) or Medium × High (`R-03`, `R-04`, `R-06`)
- **Medium:** Medium × Medium (`R-05`, `R-08`) or Low × High (`R-07`)
- **Low-Medium:** Low × Medium (`R-09`)

### 6.2 Risk Register `R-01`–`R-09` `[Baseline: CMS-PRD-BRD-001 v1.0 §17]` + `[Production-Grade Upgrade]`

| Risk ID | Risk Description (PDF §17) | Prob. | Impact | Severity `[Upgrade]` | Owner (PDF §17) | Early Trigger / Checkpoint `[Production-Grade Upgrade]` | Baseline Mitigation Plan (PDF §17) | Contingency Plan `[Production-Grade Upgrade]` |
|---|---|---|---|---|---|---|---|---|
| **R-01** | Scope creep from many departments | High | High | Critical | **PM** | More than 3 unbudgeted enhancement requests raised during `W2–W4` workshops or any post-`M1` scope change bypassing CR log. | Change control board (CCB), MoSCoW prioritization, baseline sign-off at `M1` (`End W4`). | Freeze Release 1.0 `Must (55 FRs)` scope; route new requests to formal CR process (§7) and defer non-critical items to Sprint 7 (`Should`/`Could`) or Release 2.0 backlog. |
| **R-02** | Poor quality legacy data | High | Medium | High | **BA / DBA** | Legacy sample extract in `W12–W14` exhibits `> 5%` missing enrolment keys, duplicate student records, or unbalanced fee ledgers; Mock Migration #1 (`W18`) fails `100%` reconciliation. | Early data profiling, standardized Excel/CSV cleansing templates, 2 mock migrations (`W18–W25`). | Quarantine invalid records in staging exception tables for Registrar/Finance cleanup; utilize `W25` buffer while running automated reconciliation scripts (`DATA_MIGRATION.md`). |
| **R-03** | User resistance to change | Medium | High | High | **Sponsor** | `< 70%` department attendance at Sprint 3–6 demos (`W12–W19`) or slow UAT engagement in `W25`. | Change champions per department, structured training (`W27`), phased roll-out. | Sponsor issues formal adoption mandate; conduct targeted role coaching and deploy department super-users during 4-week Hypercare (`W28–W31`). |
| **R-04** | Exam rules complexity / ambiguity | Medium | High | High | **BA** | University grading regulation (`OD-03`) or COE-signed golden sample dataset not received by `M1` (`End W4`). | Rule workshops with COE, configurable grading engine (`GradeSchemes`), sample-data validation against golden files (`TESTING.md`). | Freeze regulation rules per active batch/program version; isolate edge-case moderation adjustments behind audited Exam Controller workflow (`FR-EXM-05`). |
| **R-05** | Payment gateway onboarding delays | Medium | Medium | Medium | **PM / Finance** | Gateway merchant KYC not submitted by **`W2`** or sandbox credentials/webhook secrets unavailable by **`W6`**. | Start KYC in `W2`; counter collection (`FR-FEE-05`) as operational fallback. | Develop and SIT-test `IPaymentGateway` against `FakePaymentGateway` & sandbox stubs in Sprint 5–6; launch fee/admission collection with counter mode (`FR-FEE-05`) active until live PG credentials pass smoke verification. |
| **R-06** | Peak-load performance (results, fee deadlines) | Medium | High | High | **Architect** | JMeter `1,500`-VU load test in `W22–W24` shows API `p95 > 500 ms`, page load `> 2 s`, or report generation `> 10 s` (`NFR-01`/`NFR-02` breach). | Load testing, SP tuning & covering/filtered indexing, `IMemoryCache` caching, stateless horizontal scale-out of `CMS.Api`. | Scale out `CMS.Api` nodes behind load balancer/ARR, enable read-only reporting optimization, throttle heavy PDF exports (`10/min` per user), and pre-warm cached grade/master datasets before result day. |
| **R-07** | Security breach / data leak | Low | High | Medium | **IT Head** | Any Critical/High finding in CI OWASP ZAP scan, pre-go-live VAPT (`W22–W24`), or unmasked PII detected in Serilog/NLog logs. | Independent VAPT, secure coding (SPs only, CSRF, CSP, `HtmlSanitizer`), least-privilege DB (`cms_app`), TDE/TLS 1.2+, monitoring. | Block `M5`/`M6` Go-live gate until all Critical/High vulnerabilities are remediated and re-tested; rotate compromised keys/tokens immediately and invoke incident response (`OPERATIONS_RUNBOOK.md`). |
| **R-08** | Key resource attrition | Medium | Medium | Medium | **PM** | Key developer/architect/DBA notice period or single-person ownership detected on critical module (`Exams`, `Fees`, `Database`). | Up-to-date planning/technical documentation, mandatory PR code reviews, cross-module knowledge sharing. | Pair-program critical paths (`Exams` SGPA engine, `Fees` webhook/ledger, SSDT SPs) across the 3 .NET devs and DBA; activate vendor/IT bench backfill within 5 business days. |
| **R-09** | MVC 5 / .NET Framework long-term support | Low | Medium | Low-Med | **Architect** | Microsoft lifecycle or IIS OS security baseline change impacting `.NET Framework 4.8.1` / `MVC 5.3.0`. | API-first design (`CMS.Web` presentation-only calling `CMS.Api` via `CMS.Models`) allows future UI migration to ASP.NET Core MVC without rewriting business logic or SPs. | Standardize Web UI on `.NET Framework 4.8.1` (OS-bound active support on Windows Server 2025/2022) and API/Business/DataAccess on **`.NET 10 LTS`** (R2 upgrade over EOL `.NET 8`), confining MVC 5 to thin Razor views so UI replacement can occur module-by-module post-Release 1.0. |

---

## 7. Change Management & CCB Process

### 7.1 Baseline Change Control Policy `[Baseline: CMS-PRD-BRD-001 v1.0 §20]`

- Any change to the baselined scope (requirements, architecture constraints, release milestones, or acceptance criteria) MUST be raised as a formal **Change Request (CR)** describing: (1) business need / rationale, (2) impacted requirements (`BO` / `BR` / `FR` / `NFR` IDs), and (3) effort, cost, and schedule impact.
- **Assessment:** Assessed jointly by the **Project Manager** (schedule, cost, capacity, risk) and **Solution Architect** (technical, schema, API, security, performance impact).
- **Approval Authority (Change Control Board — CCB):** **Project Sponsor**, **Project Manager**, and the **Relevant Business Owner** (Registrar, Controller of Examinations, Finance Controller, or IT Head depending on impacted module).
- **Mandatory Traceability Update:** Every approved CR MUST increment the `CMS-PRD-BRD-001` / `PRD.md` document version and update `TRACEABILITY_MATRIX.md` (RTM).

### 7.2 Operational Change Control Workflow `[Production-Grade Upgrade]`

1. **Step 1 — CR Submission (`CR-YYYY-NNN`):** Originator logs CR using the standard CR schema (§7.4) with target release (`Release 1.0` vs. `Release 2.0`).
2. **Step 2 — PM Screening (`1 business day`):** PM confirms whether the item is a scope change (CR) or an implementation defect against existing baseline (handled as a defect in sprint/SIT/UAT without CCB).
3. **Step 3 — Impact Assessment (`<= 3 business days`):** PM, Solution Architect, BA, and QA complete effort/cost, `W1–W31` schedule/critical-path impact (`M6` admission-cycle constraint `C-03`), NFR/security impact, and RTM/test impact.
4. **Step 4 — CCB Decision:** Weekly CCB review votes `Approved`, `Approved for Release 2.0 Backlog`, `Deferred`, or `Rejected`. Unanimous Sponsor + Relevant Business Owner concurrence is required if `C-03` Go-live (`W27`) or budget is impacted.
5. **Step 5 — Mandatory Documentation & Baseline Synchronization:** Before development starts on an approved CR, BA/Architect/PM update `PRD.md` (version bump), `TRACEABILITY_MATRIX.md`, `PLAN.md`, `GOVERNANCE_RISK_CHANGE.md`, and affected technical specs (`FEATURES.md`, `ARCHITECTURE.md`, `DATABASE.md`, `API.md`, `DESIGN.md`, `INTEGRATIONS.md`, `TESTING.md`).
6. **Step 6 — Verification & Closure:** QA executes updated RTM test cases; PM closes CR upon passing verification.

### 7.3 Fast-Track Emergency Change Path `[Production-Grade Upgrade]`

For `P1`/Critical security vulnerabilities (e.g., VAPT/ZAP critical finding) or statutory regulatory mandates, the **Project Sponsor**, **IT Head / Solution Architect**, and **PM** may issue expedited written approval within **`24 hours`**, followed by formal CCB ratification and full documentation/RTM synchronization within 3 business days.

### 7.4 Standard Change Request Record Schema `[Production-Grade Upgrade]`

| Field | Description |
|---|---|
| `CR ID` | Sequential identifier (`CR-2026-001`, etc.) |
| `Title & Originator` | Concise summary, submitting stakeholder/role, submission date |
| `Baseline Reference` | Impacted `CMS-PRD-BRD-001` section, FR/NFR IDs, and module(s) |
| `Need & Business Value` | Problem solved, regulatory or operational driver |
| `Technical & Schema Impact` | Impact on `CMS.Web`, `CMS.Api`, `CMS.Database` (tables/SPs), `INTEGRATIONS.md`, security/DPDP |
| `Effort, Cost & Schedule Impact` | Person-days by role, Sprint/Phase target, impact on `M4`/`M5`/`M6 (W27)` |
| `Recommendation & CCB Decision` | PM/Architect recommendation; CCB vote (`Sponsor`, `PM`, `Business Owner`) & decision date |
| `Synchronized Artifacts` | Version bump recorded across `PRD.md`, `TRACEABILITY_MATRIX.md`, `PLAN.md`, and affected specs |

---

## 8. Open Decisions Governance Tracker

### 8.1 Reconciled Open Questions (`OD-01`–`OD-06`)

| Decision ID | Source Reference | Open Question / Decision Required | Options & Baseline Guidance | Decision Owner | Target Date | Blocked `PLAN.md` / Delivery Items | Recommended Governance Path `[Upgrade]` |
|---|---|---|---|---|---|---|---|
| **OD-01** *(Decision `D-01`)* | PDF §9.4, `PRD.md` §8.1 | **UI Framework selection:** Bootstrap 5 vs. Tailwind CSS | `Bootstrap 5.3.9` (primary admin/portal) + optional `Tailwind CSS 4.3.5` (public admissions/portal only); mixing on same page prohibited. | **Solution Architect** | **`M1` (`End W4`)** *(ratified in `DESIGN.md` at `M2` End `W7`)* | Phase 3 Design wireframes (`W5–W7`), `T0.5` MVC shell | Ratify **Bootstrap `5.3.9` primary** across internal portals and **Tailwind CSS `4.3.5` optional** strictly for public admissions site. |
| **OD-02** | `PRD.md` §8.1, `INTEGRATIONS.md` | **Payment Gateway provider:** Razorpay, PayU, or CCAvenue | Vendor contract, transaction fee schedule, REST API + HMAC webhook support. | **Finance Controller & PM** *(Architect technical review)* | **`M1` (`End W4`)** *(KYC initiated in **`W2`** per `R-05`)* | `T3.3` (Admissions fee via stub then live), `T5.4` (Fee PG), `T7.1` | Select primary gateway and initiate merchant KYC in **`W2`**; implement behind `IPaymentGateway` abstraction. |
| **OD-03** | `PRD.md` §8.1, `DATABASE.md` | **University grading regulation:** Governing university rules, `SGPA`/`CGPA` formulas, backlog & pass criteria | Replace placeholder 10-point seed with exact university grading table, rounding, moderation, and condonation rules. | **Head / Controller of Examinations** *(BA facilitating)* | **`M1` (`End W4`)** | `T2.3` (`GradeSchemes` seed), `T5.8` (Result engine & golden CSVs) | Conduct COE workshop in `W2–W3`; capture signed-off regulation spec and hand-computed golden-file dataset by **End `W4` (`M1`)**. |
| **OD-04** | `PRD.md` §8.1, `INTEGRATIONS.md` | **SMS provider & DLT registration:** Vendor selection and TRAI DLT Entity/Sender-ID/Template approval status | HTTP API provider with DLT Entity ID, Sender ID, and approved template IDs (`ATT_SHORTAGE`, `FEE_DUE`, `FEE_RECEIPT`, `OTP`, `APP_STATUS`). | **IT Head & Registrar / Head of Administration** | **`M1` (`End W4`)** *(submit)* / **`M2` (`End W7`)** *(approved IDs)* | `T4.4` (Notification Outbox), `T7.1` (SMS hardening) | Select SMS vendor and submit DLT templates by **`W4` (`M1`)**; complete DLT approval before **`W7` (`M2`)**. |
| **OD-05** | `PRD.md` §8.1, PDF §§9.2, 15, 19 | **Production hosting topology:** On-premises IIS 10 (`Windows Server 2025/2022` + `SQL Server 2025/2022`) vs. Azure App Service + Azure SQL | Compare institutional Windows/SQL licensing (`A-01`), campus bandwidth, HA/backup SLA (`NFR-03/08`), and WAF cost. | **IT Head / Solution Architect & Project Sponsor** | **`M2` (`End W7`)** | `QA/SIT`, `UAT/Staging`, and `PROD` provisioning (`OPERATIONS_RUNBOOK.md`) | Finalize hosting procurement/subscription at Design sign-off (`M2 End W7`); both topologies preserve the `C-02` Windows/IIS MVC 5 + `.NET 10 LTS` API split. |
| **OD-06** | `PRD.md` §8.1, PDF §§4.1, 7, 16 | **Release 1.0 `Should` scope confirmation:** Confirm Hostel, Transport, Library OPAC/reservations, and Sprint 7 `Should` items | PDF §4.1 & §16 schedule **`Should (21 FRs)`** in Release 1.0 Sprint 7 (`W20–W21`), while `M4` & §18 strictly gate **`Must (55 FRs)`**. | **Project Sponsor & Business Owners** *(PM coordinating)* | **`M1` (`End W4`)** | Phase 7 / Sprint 7 backlog (`W20–W21`) & `TRACEABILITY_MATRIX.md` | Confirm all **`21 Should` FRs** remain targeted for Release 1.0 Sprint 7 (`W20–W21`) with explicit priority order; `Release 2.0` remains native mobile apps. |

### 8.2 Ratified Technical Governance Decisions `[Production-Grade Upgrade]`

| Decision ID | Topic | Ratified Choice | Owner | Alignment Target |
|---|---|---|---|---|
| **TD-01** | API/Lib Runtime Lifecycle (R2) | Upgrade PDF `.NET 8` (EOS `10-Nov-2026`) to **`.NET 10 LTS` (`10.0.15`, SDK `10.0.404`, supported to `14-Nov-2028`)**; Web UI on **`.NET Framework 4.8.1`** + `Microsoft.AspNet.Mvc 5.3.0`; DB on **`SQL Server 2025 (17.x) CU11`** (`SQL Server 2022 CU28` compatible) + `DacFx 170.6.60`. | IT Head / Solution Architect | `M2` (`End W7`) — pre-aligned across all 21 docs |
| **TD-02** | Password Hashing Standard | Standardize on **`PBKDF2-HMAC-SHA256 (>= 600,000 iterations)`** via native .NET `Rfc2898DeriveBytes` (`BCrypt.Net-Next 4.2.0` cost `>= 12` noted as compatible alternative). | Solution Architect | `M2` (`End W7`) — `AUTH_SECURITY.md` |
| **TD-03** | Excel & PDF Reporting Libraries | Standardize on **`ClosedXML 0.105.1`** (MIT license) and **`QuestPDF 2026.9.2`** (noting commercial license tier above `$1M` annual revenue) / optional `RDLC 150.1781.0`. | Solution Architect | `M2` (`End W7`) — `ARCHITECTURE.md` |

---

## 9. Glossary

### 9.1 Baseline Glossary `[Baseline: CMS-PRD-BRD-001 v1.0 §21]`

| Term | Definition (PDF §21) |
|---|---|
| **ADO.NET** | Microsoft data-access library used to execute SQL commands/stored procedures against SQL Server |
| **API** | Application Programming Interface — here, the ASP.NET Core REST service |
| **BRD / PRD** | Business Requirements Document / Product Requirements Document |
| **CGPA / SGPA** | Cumulative / Semester Grade Point Average |
| **CIA** | Continuous Internal Assessment |
| **COE** | Controller of Examinations |
| **JWT** | JSON Web Token — signed token used for stateless API authentication |
| **MoSCoW** | Prioritization: Must, Should, Could, Won't |
| **MVC** | Model-View-Controller web application pattern |
| **RBAC** | Role-Based Access Control |
| **RTM** | Requirements Traceability Matrix |
| **SP / `usp_`** | Stored Procedure / user stored procedure naming prefix |
| **TVP** | Table-Valued Parameter — passes a set of rows to a stored procedure in one call |
| **UAT / SIT** | User Acceptance Testing / System Integration Testing |
| **VAPT** | Vulnerability Assessment and Penetration Testing |

### 9.2 Supplemental Governance, Compliance & Engineering Terms `[Production-Grade Upgrade]`

| Term | Definition |
|---|---|
| **AICTE** | All India Council for Technical Education — statutory regulatory body requiring prescribed institutional reports (`BR-07`, `FR-RPT-03`). |
| **CCB** | Change Control Board — governance body (`Sponsor`, `PM`, relevant `Business Owner`) approving CRs against baselined scope (PDF §20). |
| **CR** | Change Request — formal proposal documenting scope need, impacted requirements, effort, cost, and schedule impact (PDF §20). |
| **DACPAC** | Data-tier Application Component Package — versioned SQL Server SSDT deployment artifact for `CMS.Database`. |
| **DLT** | Distributed Ledger Technology — TRAI-mandated Indian telecom registration framework for SMS Entity ID, Sender ID, and approved message templates. |
| **DPDP Act 2023** | India Digital Personal Data Protection Act, 2023 — statutory privacy framework governing consent capture and PII protection (`NFR-05`). |
| **FTE** | Full-Time Equivalent — staffing unit for the 10-FTE CMS delivery team (PDF §16.2). |
| **IDOR** | Insecure Direct Object Reference — access-control vulnerability prevented via server-side record-level ownership checks (`FR-AUTH-03`, PDF §12). |
| **LTS** | Long-Term Support — Microsoft runtime support channel (e.g., `.NET 10 LTS`, supported through `14-Nov-2028`). |
| **NAAC** | National Assessment and Accreditation Council — accreditation body requiring structured institutional metrics and reports (`BR-07`, `BO-06`). |
| **NFR** | Non-Functional Requirement — quality attribute covering performance, scalability, availability, security, privacy, DR, and auditability (`NFR-01`–`NFR-12`). |
| **OPAC** | Online Public Access Catalogue — library search and book reservation interface (`FR-LIB-04`). |
| **RACI** | Responsibility Assignment Matrix mapping roles as Responsible (`R`), Accountable (`A`), Consulted (`C`), and Informed (`I`) (PDF §16.2). |
| **RPO / RTO** | Recovery Point Objective (`<= 1 hour` max data loss) / Recovery Time Objective (`<= 4 hours` max restore time) (`NFR-08`). |
| **SIS** | Student Information System — core module managing student profiles, lifecycle statuses, documents, and promotions (`FR-STU-01`–`06`). |
| **SLA** | Service Level Agreement — post-hypercare incident response and resolution targets (`P1`–`P4`, PDF §19). |
| **TDE** | Transparent Data Encryption — SQL Server encryption at rest protecting PII and financial data (`NFR-04`, PDF §12). |
| **WCAG 2.1 AA** | Web Content Accessibility Guidelines 2.1 Level AA — mandated UI accessibility standard (`NFR-06`, PDF §13). |
