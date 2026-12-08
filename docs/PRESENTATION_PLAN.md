# AcademixOne — Stakeholder Presentation Master Plan

**Positioning:** **SaaS Product Pitch & Showcase** *(80% Product, Business Value & Live Experience · 20% Technical Credibility & Roadmap)*  
**Product Name:** **AcademixOne** — Multi-Tenant Cloud Campus ERP  
**Target Audience:** Company Stakeholders (Leadership, Product, Business & Technical Reviewers)  
**Recommended Duration:** **18–20 Minutes** *(10 min slides + 5 min live demo + 5 min Q&A)*  
**Total Slides:** **14 Core Slides** (+ **2 Appendix Slides** for Q&A deep-dives)

---

## 1. Strategic Framing & Pacing

### Golden Rule for Speaking
- Present as a **product owner showcasing a commercial SaaS platform**, **not** a developer explaining code files or database tables.
- Say *"When a college onboards onto AcademixOne..."* instead of *"This controller calls a stored procedure..."*.
- Anchor every feature to one of four stakeholder outcomes: **Faster College Onboarding**, **Zero Data Leakage Between Campuses**, **Operational Automation**, and **Recurring SaaS Revenue**.

### Time & Slide Pacing Map

| Section | Slides | Time | Purpose |
|---|---|---|---|
| **Act 1 — The Opportunity & Product** | Slides 1–4 | 3.5 min | Hook stakeholders on the market problem, product vision, and multi-tenant SaaS model |
| **Act 2 — End-to-End Product Capabilities** | Slides 5–8 | 4.5 min | Walk through the complete campus lifecycle by user persona (Admin, Faculty, Finance, Student) |
| **Act 3 — Live Product Walkthrough** | Slide 9 (+ Live App) | 5.0 min | Prove it works in real time: Onboarding -> Bulk Setup -> Daily Operations -> Student View |
| **Act 4 — Trust, Architecture & Business Case** | Slides 10–14 | 3.5 min | Prove enterprise security (RLS + RBAC), clean `.NET 10` architecture, commercial tiers, and Phase 2 roadmap |
| **Q&A Buffer (+ Appendix)** | Slides A1–A2 | 3.5 min | Handle security, scaling, onboarding, and roadmap questions with backup slides |

---

## 2. Visual & Design Guidelines for the PPT

- **Aspect Ratio:** `16:9` widescreen.
- **Color Palette (Aligned with AcademixOne UI):**
  - Primary Canvas (Dark Executive): Deep Slate/Navy `#0B1120` / `#0F172A` *(or clean Light `#F8FAFC` with Dark `#0F172A` Hero/Demo slides if presenting in a bright conference room)*.
  - Accent Brand Color: Indigo `#6366F1` / Blue `#3B82F6`.
  - Success / Live Metric Badges: Emerald `#10B981`.
  - Text: Crisp White `#F8FAFC` + Muted Slate `#94A3B8` on dark slides.
- **Slide Density Rules:**
  - Maximum **1 core message per slide**, **3–4 cards** or **4–6 short bullets**.
  - Avoid paragraphs on slides; keep slide text scannable in 5 seconds while you deliver the narrative verbally.
  - Pair UI screenshots with 2–3 numbered callout badges (`[1]`, `[2]`, `[3]`) highlighting business value.

---

## 3. Slide-by-Slide Content Plan (14 Core Slides)

---

### Slide 1 — Title Slide: AcademixOne
- **Goal:** Establish immediate **product identity** — this is a commercial multi-tenant Campus SaaS platform, not a student assignment.
- **Visual Layout:** Full-bleed dark hero background with subtle spotlight gradient, product logo/badge on top-left, clean hero screenshot of the `AcademixOne` dashboard angled on the right.
- **On-Slide Content:**
  - **Eyebrow Badge:** `MULTI-TENANT CAMPUS ERP PLATFORM`
  - **Title:** **AcademixOne**
  - **Subtitle:** One Unified Cloud Platform for Every College — From Online Admissions to Convocation
  - **Tagline Strip:** `SaaS Multi-Tenancy` · `Role-Based Portals` · `Zero-Touch Onboarding` · `Enterprise Security`
  - **Footer:** Presented by `[Your Name / Team]` · `[Date]`
- **Speaker Notes:**
  > *"Good morning everyone. Today I'm walking you through **AcademixOne** — our multi-tenant SaaS Campus ERP product designed to run an entire college or university group from a single cloud platform, where every institution gets its own isolated branded workspace in minutes."*

---

### Slide 2 — The Problem We Solve
- **Goal:** Frame why colleges buy ERPs and why existing solutions fail them.
- **Visual Layout:** 3 pain-point cards on the left + 1 "Cost to the Institution" summary bar on the bottom.
- **On-Slide Content:**
  - **Headline:** **Colleges Run on Fragmented Tools & Manual Spreadsheets**
  - **Card 1 — Disconnected Silos:** Admissions, attendance, exams, fees, library, and hostels live in separate tools or Excel sheets with duplicated student data.
  - **Card 2 — Painful Onboarding:** Traditional ERPs take months to configure — IT teams must manually enter thousands of students, faculty, and subjects.
  - **Card 3 — Weak Governance & Privacy:** Shared spreadsheets expose sensitive student/financial records, lack audit trails, and delay results and fee reconciliation.
  - **Bottom Callout:** *Institutions don't want another database UI — they want an out-of-the-box operating system for campus life.*
- **Speaker Notes:**
  > *"If you walk into most mid-sized colleges today, admissions are in Google Forms or Excel, attendance is on paper or a separate tool, fee receipts are in Tally, and hostel records are in registers. Worse, legacy ERP vendors take weeks just to provision one college and struggle when an education group manages multiple institutes. AcademixOne was built to eliminate that gap."*

---

### Slide 3 — Introducing AcademixOne (The SaaS Solution)
- **Goal:** Show the "Aha!" product shift: **1 Platform -> N Branded Colleges**, each isolated and ready on Day 1.
- **Visual Layout:** Hub-and-Spoke diagram showing `AcademixOne Platform (SuperAdmin)` at the center provisioning branded subdomains (`abc.academixone.com`, `academixone.academixone.com`, `mitpune.academixone.com`) with an icon strip of integrated modules below.
- **On-Slide Content:**
  - **Headline:** **One Cloud Platform. Unlimited Isolated Campuses.**
  - **3 Value Pillars:**
    1. **Subdomain-Branded Workspaces:** Every college operates on its own workspace URL (`<college>.academixone.com`) with isolated data.
    2. **Automated Day-0 Provisioning:** Approving/paying an onboarding plan automatically provisions the college, admin credentials, roles, default academic structures, and invoice.
    3. **Unified Campus Lifecycle:** 8 functional workspaces covering Admissions, Academics, Finance, Campus Operations, Communication, and Student Self-Service.
- **Speaker Notes:**
  > *"Here is our core product shift: instead of deploying separate software copies per college, AcademixOne runs as a true SaaS product. From our Platform SuperAdmin console, we manage plans, approve onboarding requests, and launch an isolated college workspace automatically — complete with default academic periods, rooms, roles, and admin login."*

---

### Slide 4 — Who Uses AcademixOne? (11+ Persona Architecture)
- **Goal:** Demonstrate breadth across **every campus stakeholder**, showing why sticky adoption happens across the whole institution.
- **Visual Layout:** 4-column Persona Grid grouped by user tier (`Platform`, `Leadership & Admin`, `Academics`, `Operations & Self-Service`).
- **On-Slide Content:**
  - **Headline:** **Designed Around Every Role on Campus**
  - **Platform Tier:** `Platform SuperAdmin (PSA)` — SaaS plans, tenant onboarding queue, billing & quota control
  - **Governance & Admin:** `Super Admin (SA)` · `Principal / Mgmt (MG)` · `Registrar (RG)` — master setup, admissions, certificates, MIS & audit logs
  - **Academic Core:** `HOD (HOD)` · `Faculty (FAC)` · `Exam Controller (EXC)` — subject allocation, clash-free timetables, period attendance, marks & SGPA/CGPA
  - **Operations & Self-Service:** `Accountant (ACC)` · `Librarian (LIB)` · `Warden (WRD)` · `Student (STU)` · `Parent (PAR)` — fees/receipts, OPAC circulation, hostel/transport, self-service portal
- **Speaker Notes:**
  > *"An ERP only sticks when every stakeholder actually uses it. AcademixOne ships with 11 dedicated college roles plus the Platform SuperAdmin role. Each user sees only the modules and records belonging to their department, role, and institution."*

---

### Slide 5 — Commercial Onboarding & Day-1 Bulk Setup (Product Differentiator)
- **Goal:** Highlight what makes onboarding **fast and scalable** (the exact friction point that kills traditional ERP deals).
- **Visual Layout:** 3-step horizontal flow (`Step 1: Self-Serve Signup & Payment` -> `Step 2: Platform Approval & Auto-Provisioning` -> `Step 3: Smart Bulk CSV/Excel Import`) + callout box on Duplicate & Error Handling.
- **On-Slide Content:**
  - **Headline:** **From Signup to Live Campus in Minutes — Not Months**
  - **Step 1 — Onboarding & Billing:** College submits onboarding inquiry -> verifies details -> completes plan payment (Stripe checkout flow) -> receives instant invoice & one-time portal credentials.
  - **Step 2 — Auto-Seeded Foundation:** Tenant workspace auto-initializes roles, active academic year, standard class periods, and rooms so there is no blank-screen paralysis.
  - **Step 3 — Smart Bulk Import (CSV / `.xlsx`):**
    - One-click **Sample CSV & Excel templates** across Departments, Programs, Courses, Sections, Faculty, Subject Allocations, and Students.
    - **Partial-Success Engine:** Valid rows import immediately; duplicates and invalid rows are skipped cleanly with an explicit row-by-row error report.
    - **Synced Logins:** Importing Faculty (`FAC`/`HOD`) or Students (`STU`) automatically creates/links their active login accounts.
- **Speaker Notes:**
  > *"Most ERPs stall during data entry because colleges have 2,000 students and 150 faculty in spreadsheets. In AcademixOne, onboarding triggers automated tenant setup, and our built-in CSV and Excel bulk importer lets an admin upload departments, courses, faculty, and students with downloadable sample templates — importing valid rows immediately, catching duplicates cleanly, and auto-provisioning user logins."*

---

### Slide 6 — Product Journey Part 1: Admissions to Student Lifecycle (SIS)
- **Goal:** Show how an applicant seamlessly turns into a tracked, promoted student without re-keying data.
- **Visual Layout:** Left-to-right pipeline graphic (`Public Apply` -> `Online Fee` -> `Scrutiny & Merit List` -> `Enrollment & Student 360` -> `Semester Promotion`) paired with a screenshot of the Student 360 / Promotions screen.
- **On-Slide Content:**
  - **Headline:** **Seamless Pipeline: Applicant to Graduate**
  - **Public Admissions Portal:** Mobile-friendly online application, document upload (`PDF/JPG`), application fee payment, and public application status tracker.
  - **Quota-Aware Merit & Scrutiny:** Application review trail, quota configuration, merit list generation, and one-click confirmation generating an official `EnrolmentNo` and Student portal login.
  - **Student 360 & Lifecycle:** Unified student record (`Active`, `Detained`, `Transferred`, `Dropped`, `Passed-out`), guardian links, and **Bulk Semester Promotion** with live eligibility preview.
- **Speaker Notes:**
  > *"Once the campus is set up, our Admissions funnel handles public applications, document uploads, online fee payments, scrutiny, and merit lists. Confirming an applicant generates a single authoritative Student 360 profile and enrolment number — which carries all the way through semester eligibility checks and bulk promotions."*

---

### Slide 7 — Product Journey Part 2: Academic Engine (Faculty, Timetable, Attendance & Exams)
- **Goal:** Show how **interconnected workflows** eliminate manual clashes, shortage surprises, and exam delays.
- **Visual Layout:** 2x2 Connected Workflow Grid showing how Master Data flows automatically into Faculty Allocation -> Timetable -> Attendance -> Exams.
- **On-Slide Content:**
  - **Headline:** **Connected Academics With Built-In Guardrails**
  - **1. Faculty & Subject Allocation:** HODs assign courses to faculty by academic year & section; integrated staff leave balance & approval workflow.
  - **2. Clash-Free Timetable Builder:** Real-time 3-way conflict prevention (Faculty, Room, Section) + schedule viewers.
  - **3. Per-Period Attendance & Alerts:** Fast grid marking (`Present`/`Absent`/`Late`/`On-Duty`) directly from scheduled periods, HOD-approved late edits, and `< 75%` shortage tracking.
  - **4. Examinations & Results:** Exam scheduling, eligibility-gated hall tickets, bulk marks entry & locking, and automated grade/SGPA/CGPA computation.
- **Speaker Notes:**
  > *"Notice how every academic module feeds the next automatically: courses and faculty flow into Subject Allocations; allocations feed the Timetable builder, which enforces zero faculty, room, or section clashes; faculty mark attendance straight from today's timetable; and exam eligibility checks attendance and dues before generating hall tickets and results."*

---

### Slide 8 — Product Journey Part 3: Finance, Campus Services & Student Portal
- **Goal:** Show complete **revenue capture** (Fees) and **sticky daily campus utility** (Library, Hostel, Transport, Communication, Student Portal).
- **Visual Layout:** Screenshot mosaic (2–3 clean UI snapshots: Fee Collection POS / Receipt, Student Portal, Campus Operations).
- **On-Slide Content:**
  - **Headline:** **Complete Financial Control & Campus Self-Service**
  - **Fees & Finance (`Finance` Area):** Configurable fee structures, term demands, concessions, counter POS collection, online payment gateway support, sequential receipt generation, and late-fee automation.
  - **Campus Operations (`Campus` Area):**
    - **Library:** Book catalog, copies/barcodes, issue/return circulation, and overdue fine linkage.
    - **Hostel & Transport:** Room/bed allocation, mess charges, bus routes/stops/vehicles, and student passes linked to fee demands.
  - **Communication & Portals (`Communication` + `Portal`):** Targeted campus notices, grievance tracking, and dedicated **Student / Parent Portal** for schedules, academics, attendance, results, and fee receipts.
- **Speaker Notes:**
  > *"Beyond academics, AcademixOne manages campus revenue and daily services. Accountants collect fees via counter POS or online payments with sequence-numbered receipts, wardens allocate hostel rooms and transport passes tied to billing, librarians manage circulation, and students check their schedule, results, and notices directly in the self-service portal."*

---

### Slide 9 — Live Product Walkthrough (Demo Anchor Slide)
- **Goal:** Transition smoothly from slides to the **live running application** (and keep context visible if someone asks questions).
- **Visual Layout:** Clean 4-step visual agenda card on dark canvas (`Demo Flow: 5 Minutes`).
- **On-Slide Content:**
  - **Headline:** **Live Product Walkthrough**
  - **Scene 1 — Platform SuperAdmin (`CMS.SuperAdmin`):** Plans (`Starter`, `Growth`, `Enterprise`), Onboarding Queue & Tenant provisioning.
  - **Scene 2 — College Workspace (`abc.academixone.com`):** Multi-tenant login, Academic Masters & Bulk CSV/XLSX Import (Departments / Faculty / Students).
  - **Scene 3 — Academic & Finance Flow:** Faculty Directory -> Subject Allocation -> Promotions / Fee Collection & Receipt.
  - **Scene 4 — Audit & Student View:** Student Portal & immutable Audit Trail.
- **Speaker Notes:**
  > *"Now let's look at the live product. I'll switch to the browser and walk you through a real tenant workspace (`abc.academixone.com`) alongside the Platform SuperAdmin console in about five minutes."*
  *(See Section 4 below for the exact click-by-click demo script.)*

---

### Slide 10 — Security, Isolation & Compliance Architecture
- **Goal:** Give leadership and technical stakeholders **confidence** that multi-tenancy is secure and audit-ready.
- **Visual Layout:** 3-Layer Security Shield Diagram (`Layer 1: Edge & Auth` -> `Layer 2: Application & RBAC` -> `Layer 3: Database Row-Level Security`).
- **On-Slide Content:**
  - **Headline:** **Enterprise-Grade Tenant Isolation by Design**
  - **Database Row-Level Security (`CMS.fn_TenantAccessPredicate`):** Every tenant-scoped SQL query is filtered at the database engine level via `SESSION_CONTEXT('TenantId')` — preventing cross-college data leaks even if an application query misses a `WHERE` clause.
  - **Zero Direct DB Access from UI:** `CMS.Web` and `CMS.SuperAdmin` communicate strictly through authenticated `/api/v1` REST APIs — zero SQL connection strings in the presentation tier.
  - **Strict Auth & RBAC:** JWT Bearer tokens + `HttpOnly` refresh cookies, account lockout protection, 11-role permission policies, HTML sanitization, and immutable `AuditLog` tracking every critical change.
- **Speaker Notes:**
  > *"The #1 question for any multi-tenant SaaS is: 'Can College A ever accidentally see College B's data?' In AcademixOne, isolation doesn't just rely on C# if-statements — it is enforced directly inside SQL Server via Row-Level Security and session context. Even the web frontend holds zero database credentials and only communicates over authenticated APIs."*

---

### Slide 11 — Technical Credibility & Engineering Scale *(The "Project" Proof)*
- **Goal:** Briefly give technical stakeholders proof of clean engineering, maintainability, and performance without turning the talk into a code review.
- **Visual Layout:** Clean 4-stat KPI strip on top + Layered N-Tier Architecture diagram below (`Web / SuperAdmin` -> `CMS.Api (/api/v1)` -> `CMS.Business` -> `CMS.DataAccess` -> `SQL Server`).
- **On-Slide Content:**
  - **KPI Strip:**
    - **`.NET 10 LTS`** *(Modern Long-Term Support Stack)*
    - **`6` Core Applications/Libraries** *(`Web`, `SuperAdmin`, `Api`, `Business`, `DataAccess`, `Models`)*
    - **`18` REST API Controllers** *(Scalar OpenAPI documented)*
    - **`105` 3NF Tables · `121` Stored Procedures** *(Pure ADO.NET + TVPs, zero ORM overhead)*
  - **Engineering Highlights:**
    - Strict separation of concerns (`CMS.Web` -> `CMS.Models` only; business rules & FluentValidation in `CMS.Business`; pure ADO.NET stored-proc calls in `CMS.DataAccess`).
    - Resilience policies (`Microsoft.Extensions.Http.Resilience`), structured logging (`Serilog`), and transactional email (`MailKit`).
    - Dedicated automated unit & integration test suites validating multi-tenant onboarding, RLS isolation, and payment flows.
- **Speaker Notes:**
  > *"Under the hood, this is built on `.NET 10 LTS` using a clean layered architecture: a 105-table normalized SQL Server database with 121 stored procedures executed via pure ADO.NET and Table-Valued Parameters for predictable high-load performance — backed by 18 versioned API controllers, structured Serilog telemetry, and automated unit and integration tests."*

---

### Slide 12 — Business Model & Commercial SaaS Tiers
- **Goal:** Show stakeholders **how AcademixOne is packaged and monetized** right out of the database seed/plans engine.
- **Visual Layout:** 3-column Pricing / Tier Comparison Table matching `CMS.Plans` (`Starter`, `Growth`, `Enterprise` highlighted).
- **On-Slide Content:**
  - **Headline:** **Ready-to-Sell SaaS Packaging & Quota Enforcement**
  - | Plan | Monthly / Annual | Capacity Limits | Modules Unlocked |
    |---|---|---|---|
    | **Starter Campus** (`STARTER`) | **₹9,999/mo** · ₹99,999/yr | Up to **1,500** Students · **150** Staff · **10 GB** | Core Admissions, SIS, Attendance, Timetable, Exams, Fees, Portals & Reports |
    | **Growth Campus** (`GROWTH`) | **₹19,999/mo** · ₹199,999/yr | Up to **5,000** Students · **500** Staff · **50 GB** | Everything in Starter **+ Library, Hostel, Transport & Regulatory Exports** |
    | **University Suite** (`ENTERPRISE`) | **₹39,999/mo** · ₹399,999/yr | Up to **20,000** Students · **2,000** Staff · **200 GB** | Everything in Growth **+ Biometric Sync & Priority SLA** |
  - **Bottom Note:** Feature access (`EnabledModulesJson`) and student/staff quotas are enforced dynamically per tenant subscription.
- **Speaker Notes:**
  > *"Commercially, AcademixOne already supports tiered SaaS packaging inside the platform. Plans control student/staff capacity, storage quotas, and module feature flags — so a smaller college can start on Starter Campus and seamlessly unlock Library, Hostel, Transport, or Biometric sync as they upgrade."*

---

### Slide 13 — Current Readiness & Product Roadmap
- **Goal:** Be transparent and strategic about what is **ready for pilot today** vs. what **Phase 2** unlocks.
- **Visual Layout:** 2-column "Now (Pilot Ready)" vs. "Next (Scale & Expansion)" timeline.
- **On-Slide Content:**
  - **Headline:** **Ready for Pilot Deployment — Clear Path to Scale**
  - **Ready Today (Release 1.0 Core):**
    - Multi-tenant platform console, plan billing/Stripe onboarding & automated tenant provisioning
    - End-to-end campus modules across 8 web areas & 18 API controllers
    - Bulk CSV/Excel onboarding across Masters, Faculty, Allocations & Students
    - Row-Level Security isolation, RBAC & Audit Logs
  - **Next Phase (Pilot Hardening & Growth Roadmap):**
    - First pilot college deployment + full Playwright E2E / JMeter load benchmarking
    - Live production SMTP/SMS DLT & localized payment gateway keys (Razorpay/PayU/Stripe live mode)
    - Mobile-ready Student/Faculty experience, automated NAAC/AICTE regulatory report packs, and multi-campus executive analytics
- **Speaker Notes:**
  > *"Today, the core multi-tenant platform, onboarding workflow, bulk data engine, and campus modules are built and working locally. Our immediate next step is hardening for a pilot college deployment — wiring live gateway/SMTP credentials, finishing end-to-end load & browser testing, and rolling out deeper analytics and mobile enhancements in Phase 2."*

---

### Slide 14 — Summary & Next Steps (Ask to Stakeholders)
- **Goal:** End on a clear decision / action item instead of a weak "Thank You / Any Questions?" slide.
- **Visual Layout:** 3 crisp takeaway callouts on top + "Recommended Next Decision" box at the bottom.
- **On-Slide Content:**
  - **Headline:** **Why AcademixOne Wins — And What We Recommend Next**
  - **1. True SaaS Product:** Multi-tenant architecture + built-in plans & automated onboarding — built to sell to many institutions, not one.
  - **2. Fast Adoption:** Bulk CSV/Excel imports + synced user accounts solve the hardest part of college onboarding.
  - **3. Enterprise Trust:** SQL Server Row-Level Security + 11-role RBAC + pure API separation.
  - **Proposed Next Steps:**
    1. Approve **Pilot Institution Onboarding** target (`1–2 pilot colleges`).
    2. Finalize **Go-to-Market Tier Pricing & Live Payment/SMTP Config**.
    3. Sign off on **UAT / Pilot Readiness Sprint**.
- **Speaker Notes:**
  > *"To wrap up: AcademixOne gives us a scalable, secure, multi-tenant Campus ERP ready for pilot customers. What we'd love from this group today is alignment on selecting our first 1–2 pilot colleges and greenlighting the UAT & deployment hardening sprint. Thank you — I'd love to open the floor for questions."*

---

## 4. Appendix Slides (Optional — Keep Hidden Unless Asked)

### Appendix A — Detailed Architecture & Tech Stack Matrix
- Full breakdown of `.NET 10 LTS` solution projects (`CMS.Web`, `CMS.SuperAdmin`, `CMS.Api`, `CMS.Business`, `CMS.DataAccess`, `CMS.Models`), packages (`Microsoft.Data.SqlClient 8.0.0`, `FluentValidation 12.2.0`, `HtmlSanitizer 11.0.74`, `MailKit 5.0.0`, `Microsoft.Extensions.Http.Resilience`, `Serilog`, `Scalar.AspNetCore`), and 105-table / 121-SP SQL Server design.

### Appendix B — Complete Module & Database Coverage Map
- Breakdown of all 8 `CMS.Web` areas (`Dashboard`, `Admin`, `Admission`, `Academic`, `Finance`, `Campus`, `Communication`, `Portal`), all 18 `CMS.Api` v1 controllers, and the 11 campus RBAC roles + `PSA`.

---

## 5. Five-Minute Live Demo Runbook

Use this exact sequence during **Slide 9** so the demo tells a crisp **product story**:

1. **Part 1 — Platform SuperAdmin Console (`CMS.SuperAdmin`, ~60 sec)**
   - Show **Plans** (`Starter Campus`, `Growth Campus`, `University Suite`).
   - Show **Tenants / Onboarding Queue** (`academixone`, `abc`, etc.) to prove multiple independent colleges run on one platform.
2. **Part 2 — College Workspace Onboarding & Bulk Setup (`abc.academixone.com`, ~90 sec)**
   - Log in as college `admin` (`SA`).
   - Open **Admin -> Academic Masters**: briefly show seeded `Departments`, `Programs`, `Courses`, `Sections`, and the **Sample CSV / Excel + Bulk Upload** bar.
   - Open **Academic -> Students** (or **Faculty & Staff**): show how bulk upload syncs student/faculty records and creates login accounts automatically, skipping duplicates cleanly.
3. **Part 3 — Connected Academic & Finance Flow (~90 sec)**
   - Open **Academic -> Staff & Subject Allocations**: show faculty directory + subject assignment dropdowns populated from Masters.
   - Open **Academic -> Promotions**: show eligibility preview (`Eligible`) for semester promotion.
   - Open **Finance -> Fees**: select student, show live fee demand / POS collection & receipt view.
4. **Part 4 — Governance & Self-Service (~60 sec)**
   - Open **Admin -> Users & RBAC** (show role assignments for `SA`, `HOD`, `FAC`, `STU`) and **Admin -> Audit Logs**.
   - *(Optional if pre-logged in an Incognito window)*: Show the **Student Portal** view (`Portal/StudentPortal`) so stakeholders see the student-facing experience.

---

## 6. Stakeholder Q&A Cheat Sheet

| Likely Stakeholder Question | Recommended Product-Focused Answer |
|---|---|
| **"How do we know one college can never see another college's data?"** | Isolation is enforced at **two** levels: authenticated API tenant resolution from subdomain/JWT claims, and **SQL Server Row-Level Security (`CMS.fn_TenantAccessPredicate`)** bound to `SESSION_CONTEXT('TenantId')`. Even if an application query omitted a filter, SQL Server blocks cross-tenant rows. |
| **"How long does it take to onboard a new college?"** | Provisioning the workspace, default academic setup, and admin credentials happens automatically upon onboarding approval/payment. Uploading departments, courses, faculty, and students takes minutes via our downloadable CSV/Excel templates with automatic login syncing. |
| **"What if a college uploads a messy Excel file with duplicates?"** | Our bulk importer validates row-by-row: valid rows are committed immediately, existing duplicates or invalid references are safely skipped without crashing the batch, and the admin receives a clear summary of exactly which rows succeeded or failed. |
| **"Can a small college buy only core features and upgrade later?"** | Yes. Plans (`Starter`, `Growth`, `Enterprise`) store enabled module keys (`EnabledModulesJson`) and student/staff quotas. Upgrading a tenant's plan unlocks Campus modules (`Library`, `Hostel`, `Transport`) or `Biometric` sync immediately without migrating databases. |
| **"Why ADO.NET + Stored Procedures instead of Entity Framework?"** | For campus-wide workloads like bulk attendance, result processing, fee ledgers, and report generation across 105 tables, stored procedures with Table-Valued Parameters give predictable query plans, strict RLS enforcement, and zero ORM overhead. |
| **"What is left before we deploy this to our first real college?"** | Configuring production hosting/SSL wildcards (`*.academixone.com`), plugging in the college's live SMTP/SMS DLT & payment gateway keys, running final end-to-end UAT/load checks, and completing minor test-cleanup polish. |

---

## 7. Pre-Presentation Checklist (Tonight & 30 Min Before)

- [ ] **Check Local Demo State:** Verify `CMS.Api`, `CMS.Web`, and `CMS.SuperAdmin` start cleanly and `abc.academixone.com` loads with seeded courses, sections, faculty (`DsaFac`, `CseHod`), and student (`Aarav Sharma`).
- [ ] **Prepare Clean Sample Files:** Keep 1 small valid `students_demo.csv` and 1 mixed `students_with_duplicate.csv` on hand if you want to show live bulk upload error reporting.
- [ ] **Take Backup Screenshots:** Capture screenshots of every demo screen in Slides 6, 7, 8, and 9 in case Wi-Fi/projector resolution acts up.
- [ ] **Dual Browser Windows:** Keep `CMS.SuperAdmin` in one window, `abc.academixone.com` (`admin`) in the main window, and `Student Portal` ready in an InPrivate/Incognito tab.
