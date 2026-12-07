# AcademixOne CMS — Complete Project Specification & UI Layout Generation Prompt

> **How to Use This Document:**  
> Feed this file as the **master specification prompt** to a UI architect, frontend engineer, or layout-generation AI tool to produce complete wireframes, route maps, navigation trees, component layouts, and responsive screen designs for both frontends (`CMS.Web` + External SuperAdmin UI).  
> Every endpoint, entity, role code, workflow, and visual token referenced here reflects the **verified Multi-Tenant `.NET 10` Backend** (`MT-1` – `MT-3` complete).  
> - Companion API Specs: [API_REFERENCE_USERS_AND_TENANT.md](./API_REFERENCE_USERS_AND_TENANT.md) (`187` endpoints) · [API_REFERENCE_PLATFORM_SUPERADMIN.md](./API_REFERENCE_PLATFORM_SUPERADMIN.md) (`12` platform + `2` health endpoints)  
> - Visual Tokens & Animations: [CMS_THEME_AND_ANIMATIONS.md](./CMS_THEME_AND_ANIMATIONS.md) · [DESIGN.md](./DESIGN.md)

---

## 1. Project Target, Vision & Core Focus

### 1.1 What Is AcademixOne CMS?
AcademixOne CMS is a **Multi-Tenant SaaS College Management System (ERP)** built on **1 shared backend REST API (`CMS.Api`, `.NET 10 LTS`, pure Stored Procedures + SQL Server Row-Level Security)** serving **2 independent web applications**:

1. **Application A — SaaS Landing & Multi-Tenant College Portal (`CMS.Web`):**
   - **Root Domain (`yourcms.com`):** Public SaaS marketing landing page, subscription plan comparison, self-service college purchase/onboarding request form, onboarding request status tracker, and college slug/code workspace finder.
   - **College Subdomains (`{slug}.yourcms.com` or `X-Tenant-Slug` header):** Dynamically branded college experience (custom institution name, logo, primary color `--cms-primary`), public online admission application + fee payment + application status tracker, tenant-scoped login (+ 2FA + force password reset), a **dedicated College Admin Dashboard (`SA`)**, and **10 distinct role-tailored operational dashboards & portals** (`MG`, `RG`, `HOD`, `FAC`, `EXC`, `ACC`, `LIB`, `WRD`, `STU`, `PAR`).
2. **Application B — External Platform SuperAdmin Console (`admin.yourcms.com`):**
   - Standalone SaaS operator portal isolated from college tenants (`PSA` role, `/api/v1/platform/*`), dedicated to cross-tenant KPI monitoring, subscription plan CRUD, college purchase/UTR verification + **atomic one-click tenant provisioning**, and tenant suspension/renewal controls.

### 1.2 Target Focus & Operational UX Principles
- **Audience:** Multi-campus / affiliated & autonomous higher-education institutions (Engineering, Degree, PG colleges) in India (`en-IN` INR `₹` lakh/crore grouping, `dd-MMM-yyyy` dates, CBCS 10-point grading, DLT SMS templates, Tally accounting XML).
- **Operational Speed (`<= 3 Clicks`):** High-frequency daily actions (marking 60 students present, counter fee receipt collection, library barcode issue/return, marks bulk grid entry) must stay fast, tabular-aligned (`tabular-nums`), keyboard-friendly, and free of distracting animations.
- **Role Discipline & Least Privilege:** Sidebar items, dashboard KPIs, action buttons, and API calls MUST strictly match the signed-in user's role (`Roles[].roleCode`) and plan-enabled modules (`enabledModules[]`), preventing `403` errors from unauthorized widgets.
- **Strict Tenant Isolation UX:**
  - Suspended or subscription-expired colleges are locked out immediately (both new logins and already-active JWT requests receive `403 TENANT_INACTIVE` / `SUBSCRIPTION_EXPIRED`) -> display a dedicated **Workspace Suspended / Subscription Expired** screen.
  - Multi-ward Parents (`PAR`) switch wards smoothly via a persistent **Ward Selector** in the top navbar without logging out.

---

## 2. Design System, Theme Tokens & Layout Shell

### 2.1 Theme Tokens (Global Day & Night Modes)
From [CMS_THEME_AND_ANIMATIONS.md](./CMS_THEME_AND_ANIMATIONS.md):
- **Day Mode (`:root` — Indigo & Warm Amber):** Primary `#3730A3` (overridden dynamically per college via `InstitutionProfile.primaryColorHex`), Accent `#D97706`, Background `#FAF9F7`, Surface `#FFFFFF`, Surface-2 `#F5F3EF`, Border `#E7E5E4`, Text `#1C1917`, Muted `#78716C`, Success `#15803D`, Warning `#B45309`, Error `#DC2626`, Info `#2563EB`.
- **Night Mode (`[data-theme="dark"]` — Electric Indigo & Mint):** Primary `#818CF8`, Accent `#2DD4BF`, Background `#090B14`, Surface `#111525`, Surface-2 `#181E33`, Sidebar `#0E1220`, Border `#20273F`, Text `#F8FAFC`, Muted `#94A3B8`.
- **Typography & Sizing:** `Inter` sans-serif (`ui-monospace` for receipt/application/enrolment numbers and `traceId`), responsive support `360px` to `1920px`, `4px` spacing grid, WCAG 2.1 AA contrast (`>= 4.5:1` text, `>= 3.0:1` UI borders).

### 2.2 Landing-Only Scroll Animations (Strictly `yourcms.com` Root Landing Page)
Operational dashboards remain static and instant. Only the public SaaS landing page uses these 3 section scroll animations:
1. **Hero Section (`Animation #2`):** 3D Dashboard Unfold + Live SVG Chart Draw previewing executive MIS metrics.
2. **Problem -> Solution Section (`Animation #3`):** Chaos-to-Unified Grid showing fragmented spreadsheets/ledgers snapping into a cohesive campus platform.
3. **Lifecycle Section (`Animation #1`):** One Student 360° Storyline tracing `Application -> Enrolment -> Attendance -> Exams -> Fees -> Hostel/Library -> Alumni`.

### 2.3 Four Shared Layout Shells
1. **Shell 1 — Public SaaS Marketing & Onboarding Shell (`yourcms.com`):** Sticky top header (Brand logo, Features, Pricing, Track Request, Find My College, Day/Night toggle, "Get Started" CTA), wide full-bleed sections, centered wizard/tracker cards, footer.
2. **Shell 2 — Tenant Auth & Public Admissions Shell (`{slug}.yourcms.com` anonymous):** College logo + name banner themed with `primaryColorHex`, zero left sidebar, centered `400px` cards for Login / 2FA OTP / Forgot-Reset / First-Login Change Password, or wide `960px` stepper container for Public Admissions Apply & Track.
3. **Shell 3 — Authenticated College Workspace Shell (`{slug}.yourcms.com` authenticated):**
   - **Left Collapsible Sidebar (`260px` expanded / `68px` icon rail / drawer `< 768px`):** Dynamically grouped by role + `enabledModules[]`.
   - **Top Sticky Header (`64px`):** Sidebar toggle, College Name + Plan Badge, Global Quick Search (where permitted), **Ward Switcher dropdown** (`PAR` only), **Live Notification Bell + Unread Badge dropdown** (`/api/v1/communication/notifications`), Day/Night theme toggle, User Avatar menu (My Profile, Security/Sessions, Change Password, Logout).
   - **Content Area:** Breadcrumb bar + Page Header (Title + Subtitle + Primary/Secondary CTAs) + Grid/Card/Tab canvas (`24px` desktop gutter, `16px` mobile).
4. **Shell 4 — Platform SuperAdmin Console Shell (`admin.yourcms.com`):** Operator-branded top bar & left rail (dark/indigo SaaS command aesthetic), environment badge, SuperAdmin profile/logout, zero tenant selector headers.

### 2.4 Standard Shared UI Patterns (Reused Across All Screens)
- **KPI Stat Card:** Label, big `tabular-nums` value, secondary badge/delta, crisp icon.
- **Server-Paged Data Grid:** Search box, filter chips/dropdowns, sort headers, sticky header, `Page` / `PageSize` controls, row action menu, loading skeleton (`5` rows), empty state illustration + CTA, error banner with copyable `traceId` + Retry button.
- **Form Modal / Slide-Over Drawer:** Validated inputs (`*` required marker), `rowVersion` concurrency field carried hidden for edits, inline server `errors[]` field binding.
- **Destructive / Irreversible Confirmation:** Blocking confirmation dialog naming the exact verb (`"Lock Marks"`, `"Approve & Provision"`, `"Suspend College"`, `"Revoke All Sessions"`).
- **Toast Stack:** Fixed top-right (`4s` auto-dismiss for success/info; persistent dismiss for warnings/errors).
- **Print / Export View (`@media print`):** Strips chrome/sidebars for clean Fee Receipts, Hall Tickets, Grade Cards, and Payroll CSV downloads.

---

## 3. Complete Entity Inventory (`105` Domain Entities Across `16` Domains)

> **Integration Note:** Entities marked **`[API]`** have live V1 REST endpoints documented in `API_REFERENCE_*.md`. Entities marked **`[Schema/Future]`** exist in `DB/CMS_tables.sql` for upcoming/extended workflows without dedicated V1 endpoints yet — design UI tabs/placeholders accordingly without wiring unbuilt calls.

### 3.1 SaaS Platform & Multi-Tenancy (`8` entities)
1. `PlatformUsers` `[API]` — Platform SuperAdmin accounts (`PSA`, 2FA flags, lockout, `SecurityStamp`)
2. `Plans` `[API]` — SaaS tiers (`Starter`, `Growth`, `Enterprise`: prices, `maxStudents`, `maxStaff`, `maxStorageMb`, `enabledModulesJson`, `isPublic`)
3. `Tenants` `[API]` — Provisioned colleges (`slug`, `collegeCode`, `name`, `status`, `planId`, subscription window)
4. `TenantOnboardingRequests` `[API]` — College signup/purchase requests (`requestNo`, `desiredSlug`, `quotedAmountInr`, `paymentReference`, `PendingApproval/Approved/Rejected`)
5. `TenantSubscriptions` `[API-Provisioned]` — Subscription cycle records per college (`Monthly/Annual`, amounts, dates)
6. `TenantInvoices` `[API-Provisioned]` — SaaS platform billing invoices (`invoiceNo`, `paymentStatus`, `paymentRef`)
7. `TenantSequences` `[API-Internal]` — Isolated per-tenant auto-numbering (`ApplicationNo`, `EnrolmentNo`, `HallTicketNo`, `ReceiptNo`)
8. `TenantIntegrations` `[Schema/Future]` — Per-tenant SMTP / SMS DLT / Payment Gateway config overrides

### 3.2 Identity, Security & RBAC (`9` entities)
9. `Users` `[API]` — College users (`userName`, `email`, `mustChangePassword`, `twoFactorEnabled`, `linkedEntityType`, `linkedEntityId`)
10. `Roles` `[API]` — 11 role definitions (`SA`, `MG`, `RG`, `HOD`, `FAC`, `EXC`, `ACC`, `LIB`, `WRD`, `STU`, `PAR`)
11. `Permissions` `[API]` — Module-grouped granular permission codes (`Code`, `Module`)
12. `UserRoles` `[API]` — User-to-role assignments
13. `RolePermissions` `[API]` — Role-permission matrix mapping
14. `RefreshTokens` `[API]` — Active session tracking with token-family rotation
15. `LoginAudit` `[API]` — Authentication attempt history (IP, UserAgent, success/failure)
16. `PasswordResetTokens` `[API]` — Forgot/reset password tokens
17. `UserOtps` `[API]` — 2FA OTP challenges (`ChallengeToken`, resend counts, expiry)

### 3.3 Academic Masters & Institution Branding (`11` entities)
18. `AcademicYears` `[API]` — Years (`2026-27`, `isActive` single-active toggle per tenant)
19. `GradeSchemes` `[API]` — CBCS / percentage regulation schemes
20. `GradeSchemeDetails` `[API]` — Grade letter bands (`O, A+, A, ..., F`, min/max %, grade points)
21. `Semesters` `[Schema/Future]` — Semester start/end definitions per academic year
22. `Departments` `[API]` — Academic departments (`code`, `name`, `hodEmployeeId`)
23. `Programs` `[API]` — Degree programs (`UG/PG`, `durationSemesters`, linked `Department` & `GradeScheme`)
24. `Courses` `[API]` — Subjects (`code`, `credits`, `Theory/Lab`, `maxInternalMarks`, `maxExternalMarks`, `passMarksPercent`, `isElective`)
25. `Sections` `[API]` — Class divisions per program/year/semester (`capacity`)
26. `Batches` `[API]` — Admission cohort years
27. `Holidays` `[Schema/Future]` — Campus holiday calendar
28. `InstitutionProfile` `[API]` — College name, address, logo, contact info, `primaryColorHex`, JSON `settings`

### 3.4 Faculty, HR & Leaves (`9` entities)
29. `Employees` `[API]` — Teaching & non-teaching staff (`employeeCode`, `designation`, `joiningDate`, `experienceYears`, `employeeType`, `status`)
30. `Qualifications` `[Schema/Future]` — Staff academic degrees & universities
31. `SubjectAllocations` `[API]` — Faculty -> Course -> Section -> Weekly hours mapping
32. `LeaveTypes` `[API]` — Leave categories (`CL`, `EL`, `ML`, `annualQuota`)
33. `LeaveApplications` `[API]` — Staff leave requests (`fromDate`, `toDate`, `days`, `status`, approval)
34. `LeaveBalances` `[Schema/Future]` — Per-year remaining leave balance
35. `FeedbackCycles` / 36. `FeedbackSubmissions` / 37. `FeedbackResponses` `[Schema/Future]` — Anonymous student-to-faculty evaluation

### 3.5 Admissions & Merit Lists (`6` entities)
38. `Applications` `[API]` — Applicant dossier (`applicationNo`, personal/guardian info, `previousMarksPercent`, `entranceScore`, `PaymentPending -> Submitted -> Verified -> Shortlisted -> Admitted/Rejected`, `dpdpConsentGiven`)
39. `ApplicationDocuments` `[API-Detail]` — Uploaded applicant documents
40. `ApplicationStatusHistory` `[API]` — Full audit timeline of status transitions
41. `Quotas` `[Schema/Future]` — Program seat reservation quotas by category
42. `MeritLists` `[API]` — Weighted merit list generation runs (`marksWeight`, `entranceWeight`, `Published`)
43. `MeritListItems` `[API]` — Ranked applicant scores & categories

### 3.6 Students, Guardians & Lifecycle (`8` entities)
44. `Students` `[API]` — Enrolled student records (`enrolmentNo`, `rollNo`, `program`, `batch`, `section`, `currentSemesterNo`, `Active/Graduated/Suspended/Dropped`)
45. `Guardians` `[API]` — Parent/guardian contact & portal `UserId` link
46. `StudentGuardians` `[API]` — Multi-ward student-to-guardian links (`isPrimary`)
47. `StudentDocuments` `[API-360]` — Verified student document records
48. `StudentAcademicHistory` `[API-360]` — Prior 10th/12th/diploma qualifications
49. `StudentEnrollments` `[API-Promotions]` — Per-year/semester enrollment history
50. `Promotions` `[API]` — Semester progression outcomes (`Promoted/Detained`)
51. `ProfileUpdateRequests` `[API]` — Student/parent self-service change requests queued for Registrar approval

### 3.7 Timetable (`4` entities)
52. `Periods` `[API]` — Daily bell timings (`periodNo`, `startTime`, `endTime`, `isBreak`)
53. `Rooms` `[API]` — Classrooms & labs (`code`, `name`, `capacity`, `roomType`)
54. `TimetableEntries` `[API]` — Clash-checked `Section × DayOfWeek × Period × Course × Employee × Room` slots
55. `Substitutions` `[Schema/Future]` — Daily ad-hoc faculty substitutions

### 3.8 Attendance & Staff Biometrics (`8` entities)
56. `AttendanceSessions` `[API]` — Held class sessions (`section`, `course`, `employee`, `period`, `sessionDate`)
57. `AttendanceDetails` `[API]` — Per-student status marks (`P / A / L / OD`, remarks)
58. `AttendanceEditRequests` `[API]` — Faculty requests to revise locked attendance + HOD/MG decision
59. `AttendanceAlerts` `[API-Triggered]` — Auto-queued notifications when attendance drops below threshold
60. `AttendanceCondonations` `[Schema/Future]` — Medical/OD shortage condonation grants
61. `EmployeeAttendance` / 62. `BiometricSyncLogs` / 63. `BiometricRawPunches` `[Schema/Future]` — Staff biometric attendance logs

### 3.9 Examinations & Results (`8` entities)
64. `ExamTypes` `[API]` — Internal, Mid-Term, Semester-End (`weightagePercent`)
65. `Exams` `[API]` — Examination cycles (`academicYear`, `program`, `semesterNo`, `Draft/Scheduled/Published`)
66. `ExamSchedules` `[API]` — Course date-sheets (`examDate`, `startTime`, `endTime`, `maxMarks`, `roomId`, `invigilatorEmployeeId`)
67. `HallTickets` `[API]` — Generated hall tickets with attendance + dues eligibility & `withheldReason`
68. `Marks` `[API]` — Student marks (`marksObtained`, `isAbsent`, `isMalpractice`, `isLocked`, `approvedBy/On`)
69. `Results` `[API]` — Processed student semester summary (`totalMarks`, `percentage`, `sgpa`, `cgpa`, `resultStatus`, `backlogCount`, `publishedOn`)
70. `ResultDetails` `[API]` — Subject-wise marks, credits, letter grade, grade point, pass flag
71. `Revaluations` `[API]` — Student mark recheck requests & COE decisions triggering result recomputation

### 3.10 Communication & Grievances (`7` entities)
72. `Notices` `[API]` — Circulars & announcements (`title`, `body`, `publishOn`, `expiresOn`, `attachmentPath`, `status`)
73. `NoticeTargets` `[API]` — Audience targeting (`All`, Role, Department, Program, etc.)
74. `Notifications` `[API]` — Multi-channel user alerts (`InApp/Email/SMS`, unread state `readOn`)
75. `MessageTemplates` `[API]` — Email/SMS templates with `dltTemplateId`
76. `Events` `[API]` — Campus events calendar (`startOn`, `endOn`, `audience`)
77. `Grievances` `[API]` — Helpdesk tickets (`ticketNo`, `category`, `priority`, `status`, `assignedToUserId`, `resolutionRemarks`)
78. `GrievanceComments` `[API]` — Public replies & staff-only internal notes (`isInternalNote`)

### 3.11 Fees & Accounting (`13` entities)
79. `FeeHeads` `[API]` — Fee categories (`Tuition`, `Hostel`, `Transport`, `Fine`, `Misc`)
80. `FeeStructures` `[API]` — Program × AcademicYear × YearNo × Category structures
81. `FeeStructureDetails` `[API]` — Term-wise head amounts & due dates
82. `StudentFeeDemands` `[API]` — Individual ledger dues (`amount`, `concessionAmount`, `lateFee`, `paidAmount`, `balanceDue`, `sourceType`)
83. `Payments` `[API]` — Immutable payment headers (`receiptNo`, `mode`, `totalAmount`, `gatewayOrderId`, `status`)
84. `PaymentDetails` `[API]` — Line-item demand allocations per receipt
85. `Concessions` `[API]` — Scholarship/waiver requests & MG/RG approvals
86. `Refunds` `[API]` — Refund requests & approval ledger (`gatewayRefundId`)
87. `PaymentWebhookEvents` `[API]` — Idempotent gateway webhook logs
88. `LateFeeRules` `[API]` — Grace days, fixed-per-day/slab rules, max caps
89. `FeeReminders` `[Schema/Future]` — Automated overdue reminder batches
90. `AccountingExports` `[API]` — Tally XML export batch log (`payloadHash`, `xmlContent`, re-export audit)
91. `IdempotencyKeys` `[API-Internal]` — Payment duplicate-submission protection

### 3.12 Library (`6` entities)
92. `Books` `[API]` — Bibliographic catalogue (`isbn`, `title`, `author`, `publisher`, `category`, `edition`, `type`)
93. `BookCopies` `[API]` — Physical barcoded items (`barcode`, `rackLocation`, `Available/Issued/Lost/Damaged`)
94. `Members` `[API]` — Student/faculty library memberships (`borrowLimit`)
95. `Issues` `[API]` — Active & historical circulation checkouts (`issueDate`, `dueDate`, `returnDate`, `renewCount`)
96. `Reservations` `[API]` — FIFO hold queue on books
97. `Fines` `[API]` — Late/lost/damage fines linked to `StudentFeeDemands`

### 3.13 Hostels (`3` entities)
98. `Hostels` `[API]` — Residential hostels (`name`, `gender`, `wardenEmployeeId`)
99. `HostelRooms` `[API]` — Blocks, room numbers, `bedCapacity`, `monthlyFee`, `occupiedBeds`
100. `HostelAllocations` `[API]` — Student bed assignments (`fromDate`, `toDate`, `messCharge`) + automated fee billing

### 3.14 Transport (`4` entities)
101. `Routes` `[API]` — Bus routes (`name`, `fare`, `stopCount`, `totalCapacity`, `activeRiders`)
102. `Stops` `[API]` — Ordered route pickup stops (`sequence`, `fare`)
103. `Vehicles` `[API]` — Fleet vehicles (`regNo`, `capacity`, `driverName`, `driverMobile`, `routeId`)
104. `TransportAllocations` `[API]` — Student route/stop pass assignments + fare demand billing

### 3.15 Audit (`1` entity)
105. `AuditLog` `[API]` — Immutable compliance trail (`entity`, `entityId`, `action`, `oldValue`, `newValue`, `actorUserName`, `correlationId`, `ipAddress`, `timestamp`)

---

## 4. Dashboards, Panels & Exact Panel Content Divided by Role

Every role gets its own **Home Dashboard** plus dedicated **Operational Panels / Screens**. Each panel specifies exact content, controls, and API data sources.

---

### 4.1 Public SaaS Root Domain (`yourcms.com` — Unauthenticated Visitor)

- **Panel 1: Hero & Interactive Product Showcase**
  - *Content:* Headline + value proposition for Indian colleges, primary CTAs (`Start Onboarding` -> Onboarding Wizard, `Find Your College` -> Slug lookup modal/bar), **Animation #2** (3D Dashboard Unfold + live SVG MIS chart draw).
- **Panel 2: Why AcademixOne CMS (Chaos -> Unified Platform)**
  - *Content:* **Animation #3** transitioning fragmented spreadsheets/paper receipts/registers into a unified 14-module SaaS grid; feature cards for Admissions, Fees, Exams, Attendance, Hostel/Transport, Library, Portals.
- **Panel 3: Student 360° Lifecycle Storyline**
  - *Content:* **Animation #1** tracing a student's journey from Admission -> Enrolment -> Attendance -> Exam Results -> Fee Receipt -> Convocation.
- **Panel 4: SaaS Pricing & Plan Comparison (`GET /api/v1/public/plans`)**
  - *Content:* Monthly / Annual billing cycle toggle, tier cards (`Starter`, `Growth`, `Enterprise`) displaying INR pricing, `maxStudents`, `maxStaff`, `maxStorageMb`, unlocked module badges (`enabledModulesJson`), and `"Select Plan & Onboard"` CTA pre-filling the onboarding form.
- **Panel 5: College Onboarding / Purchase Request Wizard (`POST /api/v1/public/onboarding-requests`)**
  - *Content:* Multi-section form: College Name, Desired Subdomain Slug (with live `{slug}.yourcms.com` preview), Desired College Code, Official Email, Contact Name & Phone, Campus Address, Plan & Billing Cycle selector, Payment / UTR Reference & Proof upload, Submit confirmation displaying generated `requestNo` (`ONB-YYYY-XXXXXX`).
- **Panel 6: Onboarding Request Status Tracker (`GET /api/v1/public/onboarding-requests/{requestNo}`)**
  - *Content:* Search bar for `requestNo` -> shows status stepper (`PendingApproval -> Approved / Rejected`), quoted INR amount, reviewer remarks, and `"Go to Your College Portal"` button linking to `https://{provisionedSlug}.yourcms.com` once approved.
- **Panel 7: College Workspace Finder (`GET /api/v1/public/tenants/resolve`)**
  - *Content:* Input for college slug or `collegeCode` -> verifies `status == Active` and redirects to the college's branded portal.

---

### 4.2 Public College Admissions & Authentication (`{slug}.yourcms.com` — Unauthenticated Visitor)

- **Panel 1: Tenant-Branded Header & Landing Banner (`GET /api/v1/institution-profile`, `GET /api/v1/public/tenants/resolve`)**
  - *Content:* Dynamically themed with `primaryColorHex`, institution logo, name, address, phone, email, and quick links (`Sign In`, `Apply for Admission`, `Track Application`).
- **Panel 2: Sign-In & Account Recovery Flow (`/api/v1/auth/*`)**
  - *Login Card (`POST /api/v1/auth/login`):* Username, Password, College Code badge (pre-filled from subdomain/header), Forgot Password link, `423 Locked` lockout notice banner.
  - *2FA OTP Challenge Card (`POST /api/v1/auth/verify-otp`, `resend-otp`):* Masked destination label, 6-digit OTP input, 5-minute countdown, 60s Resend cooldown button.
  - *Forgot & Reset Password Cards (`forgot-password`, `reset-password`):* Email/username lookup and token-based new password form.
  - *Mandatory First-Login Password Change (`change-password`):* Triggered automatically if `user.mustChangePassword == true` (including newly provisioned College Admins & newly confirmed students).
- **Panel 3: Public Online Admission Application Wizard (`POST /api/v1/admissions/applications`, `GET /api/v1/masters/academic-years`, `GET /api/v1/masters/programs`)**
  - *Content:* Multi-step form: Active Academic Year & Program selector -> Applicant Personal details (Name, DOB, Gender, Category, Email, Mobile) -> Prior Marks % & Entrance Score -> Guardian Name, Mobile & Address -> DPDP Consent checkbox -> Submit (`PaymentPending` + `applicationNo` + `applicationToken`).
- **Panel 4: Public Application Fee Payment (`POST /api/v1/admissions/applications/{id}/payment`)**
  - *Content:* Application summary + `"Pay Application Fee"` button moving application from `PaymentPending` to `Submitted`.
- **Panel 5: Public Application Tracker (`GET /api/v1/admissions/track?applicationNo=&dob=`)**
  - *Content:* Lookup by `applicationNo` + `DOB` -> displays masked applicant name, program, current status badge, and chronological `ApplicationStatusHistory` timeline.

---

### 4.3 Role `PSA` — Platform SuperAdmin *(External App: `admin.yourcms.com`)*

- **Panel 1: Platform Executive Dashboard (`GET /api/v1/platform/dashboard`)**
  - *KPI Row (6 Cards):* Active Colleges, Suspended Colleges, Pending Onboarding Approvals (clickable badge to queue), Total Platform Revenue (`₹`), Total Students Across All Colleges, Total Staff Across All Colleges.
  - *Charts & Feeds:* `TenantsByPlan` Doughnut/Bar chart (`Chart.js`) + **Cross-College Recent Activity Feed** (`tenantId`, College Name/Slug, Entity, Action, CreatedBy, Timestamp).
- **Panel 2: College Onboarding Approval Queue (`GET /api/v1/platform/onboarding-requests`, `{id}`, `approve`, `reject`)**
  - *Left/Main Grid:* Filterable by `Status` (`PendingApproval`, `Approved`, `Rejected`) + search (`RequestNo`, College, Slug, UTR). Shows quoted INR, billing cycle, payment ref.
  - *Inspection & Provisioning Drawer/Modal:*
    - Displays full college details, UTR/payment reference, and optimistic `rowVersion`.
    - **Approve & Provision Form:** Inputs for initial College Admin (`adminUserName`, `adminEmail`, `adminTempPassword` with complexity indicator, `reviewRemarks`) -> atomic confirmation modal -> shows newly minted `provisionedTenantId` and college URL (`409` banner if already processed).
    - **Reject Form:** Mandatory `reviewRemarks` input + confirm.
- **Panel 3: College Tenants Directory & Lifecycle Control (`GET /api/v1/platform/tenants`, `PATCH /api/v1/platform/tenants/{tenantId}`)**
  - *Data Grid:* Search + `Status` (`Active/Suspended/Expired/Archived`) + `Plan` filters. Shows Slug, College Code, Plan usage bars (`activeStudents / maxStudents`, `activeStaff / maxStaff`), `activeUsers`, `collegeFeeCollectedInr`, `subscriptionEndsOn`, `lastUserActivityUtc`.
  - *Lifecycle Drawer/Modal:* Suspend/Activate toggle (with mandatory `reason`), Change Plan dropdown, Extend `subscriptionEndsOn` date picker. Shows warning before suspending: *"Immediately revokes access for all logged-in users of this college."*
- **Panel 4: SaaS Subscription Plans Manager (`GET/POST/PUT/DELETE /api/v1/platform/plans`)**
  - *Plan Cards + Editor Modal:* Code, Name, Description, Monthly/Annual INR price, Student/Staff/Storage quotas, Public visibility switch, Multi-checkbox Module Picker (`ADM, SIS, FAC, TT, ATT, EXM, FEE, LIB, HST, TRN, COM, POR, RPT`).
- **Panel 5: Platform System Health (`GET /health/live`, `/health/ready`)**
  - *Content:* API process status and SQL DB readiness indicator with manual refresh.

---

### 4.4 Role `SA` — College Super Admin *(Separate Admin Governance Dashboard + Full Module Control)*

> **Important Layout Rule (`MT-4.2`):** `SA` has its own dedicated **College Admin Governance Dashboard** focusing on campus operations, plan quotas, users/roles, masters setup, branding, and audit compliance — separate from academic/departmental teaching views.

- **Panel 1: College Admin Dashboard (`/api/v1/reports/admin-dashboard`, `/api/v1/public/tenants/resolve`, `/api/v1/audit-logs`)**
  - *Top KPI Row:* Active Students (vs Plan `maxStudents` quota bar), Active Staff (vs Plan `maxStaff`), Pending Admissions / Total Applications, Total Fee Collected vs Pending (`₹`), Campus Overall Attendance %, Open Grievances.
  - *Charts Grid:* Monthly Fee Collection Trend (Line), Admissions Funnel (`PaymentPending -> Submitted -> Verified -> Shortlisted -> Admitted`), Program-Wise Enrolment & Fee Pending (Bar/Table).
  - *Admin Action Watchlists:* Locked/Inactive Users quick alert, Pending Profile Update Queue count, Pending Concessions/Refunds count, Recent `AuditLog` security events, Quick-Links to Masters & Branding.
- **Panel 2: Tenant Branding & Institution Profile (`/api/v1/institution-profile`)**
  - *Content:* Institution Name, Address, Email, Phone, Website, Logo path/upload, live Color Picker for `--cms-primary` (`primaryColorHex`) with real-time WCAG 2.1 contrast preview, JSON Settings editor.
- **Panel 3: User Management & RBAC Matrix (`/api/v1/users*`, `/api/v1/roles*`)**
  - *Users Grid:* Search + filter by Role, Active status, Locked status -> Create/Edit User modal (username, email, temp password, 2FA toggle, linked Employee/Student entity, multi-role checkboxes) -> Quick Row Actions (`Activate`, `Deactivate`, `Unlock`, `Force Password Reset`) -> User Sessions & Login History slide-over.
  - *Roles & Permissions Matrix:* Roles tabs/rows vs Module-grouped Permission checkboxes with `"Save Permissions"`.
- **Panel 4: Academic Masters Setup (`/api/v1/masters/*`)**
  - *Sub-tabs:* Academic Years (with single-active `"Activate"` toggle), Departments (with HOD selector), Programs (with `GradeScheme` & duration), Courses (credits, internal/external max marks, elective flag), Sections & Batches viewer, Grade Schemes table.
- **Panel 5: Compliance Audit Logs (`/api/v1/audit-logs`)**
  - *Content:* Multi-filter bar (`entity`, `entityId`, `userId`, `action`, date range) + Paged table with expandable **OldValue vs NewValue JSON Diff viewer** + `correlationId` & IP address.
- **Panel 6: Cross-Module Administrative Access**
  - *Content:* Full administrative override tabs into Admissions, Students, Faculty, Timetable, Attendance, Exams, Fees, Library, Hostel, Transport, Communication/Templates, Portal Profile Queue, and Executive Reports/Payroll CSV.

---

### 4.5 Role `MG` — Management / Principal

- **Panel 1: Principal Executive Dashboard (`/api/v1/reports/admin-dashboard`, `/api/v1/faculty/leaves`, `/api/v1/attendance/edit-requests`, `/api/v1/fees/concessions`, `/api/v1/fees/refunds`)**
  - *KPI Row:* Active Students, Active Faculty/Staff, Fee Collected vs Pending (`₹`), Campus Attendance %, Published Exams, Open Grievances.
  - *Executive Charts:* Monthly Collection Trend, Program-Wise Student Strength & Fee Recovery, Admissions Conversion Funnel.
  - *Executive Approval Inbox Card:* Counts & shortcuts for Pending Concessions, Pending Refunds, Pending Faculty Leaves, Pending Attendance Edit Requests, Open Grievances.
- **Panel 2: Institutional Analytics & Reports Hub (`/api/v1/reports/*`, `/api/v1/fees/reports/*`, `/api/v1/exams/{id}/analytics`)**
  - *Sub-tabs:* Student Strength (by Dept/Program/Sem/Gender/Category), Attendance Compliance (Section-wise avg %), Exam Performance (Pass % & avg SGPA across programs/exams), Daily & Head-Wise Fee Collection, Fee Defaulters list, Payroll Summary & CSV Download.
- **Panel 3: Approvals Workspace**
  - *Sub-tabs:* Fee Concessions (`PATCH concessions/{id}/decision`), Fee Refunds (`PATCH refunds/{id}/decision`), Faculty Leave Decisions (`PATCH leaves/{id}/decision`), Attendance Edit Decisions (`PATCH edit-requests/{id}/decision`).
- **Panel 4: Campus Communication, Events & Governance Oversight**
  - *Content:* Publish Notices (`POST notices`), Manage Campus Events (`events`), Review Grievances (`grievances`), Read-only Audit Logs (`GET audit-logs`), Read-only Student 360° & Library/Hostel/Transport KPIs.

---

### 4.6 Role `RG` — Registrar

- **Panel 1: Registrar Academic Operations Dashboard (`/api/v1/reports/admin-dashboard`, `/api/v1/admissions/applications`, `/api/v1/portal/profile-updates/queue`)**
  - *KPI Row:* Applications Pending Verification, Confirmed Admissions, Total Enrolled Active Students, Pending Student Profile Change Requests, Active Academic Year badge.
  - *Action Queues:* Top Pending Applications awaiting verification (`Submitted`/`Verified`), Pending Student Profile Update Requests (`FieldName`, `OldValue -> NewValue`), Admissions Funnel snapshot.
- **Panel 2: Admissions Office & Merit Lists (`/api/v1/admissions/*`)**
  - *Applications Grid:* Filter by Academic Year, Program, Status (`PaymentPending`, `Submitted`, `Verified`, `Shortlisted`, `Admitted`, `Rejected`), Category, Search.
  - *Application Review Drawer:* Full dossier + guardian info + Documents viewer + `StatusHistory` + Status Transition bar + **"Confirm Admission to Student"** modal (`batchId`, `sectionId`, optional `temporaryPassword` -> mints `EnrolmentNo`).
  - *Merit Lists Builder:* Pick Program + Year, set Marks vs Entrance weightage (`0.70 / 0.30`), Generate -> View Ranked Merit Table (`Rank`, `Score`, `Category`, `QuotaType`).
- **Panel 3: Student Records, 360° Profile & Semester Promotions (`/api/v1/students*`)**
  - *Student Directory:* Search by name/enrolment, filter Program/Batch/Section/Status -> **Student 360° Page** (`Profile`, `Guardians`, `Academic History`, `Documents`, `Attendance`, `Results`, `Fee Demands`).
  - *Status Control:* Update status (`Active`, `Graduated`, `Suspended`, `Dropped`) with remarks.
  - *Semester Promotion Wizard:* Select `FromYear -> ToYear`, `ToSemesterNo`, `ToSectionId`, Backlog/Dues rules -> **Preview Eligibility Table** (shows `IsEligible`, `HoldReason`, `OutstandingDues`, `LatestBacklogs`) -> **Confirm & Execute Promotion**.
- **Panel 4: Student Profile Update Approval Queue (`/api/v1/portal/profile-updates/queue`, `decision`)**
  - *Content:* Split diff view (`Old Value` vs `New Value`) + supporting document preview + Approve / Reject with remarks.
- **Panel 5: Academic Masters, Faculty & Timetable Administration**
  - *Content:* Academic Years (create/activate), Departments/Programs/Courses CRUD, Onboard Employees (`POST faculty/employees`), Manage Sections Timetable (`POST/DELETE timetable`), Create Notice/Message Templates & Events, Payroll dataset/CSV export.

---

### 4.7 Role `HOD` — Head of Department

- **Panel 1: Department Academic Dashboard (`/api/v1/reports/admin-dashboard`, `student-strength`, `attendance-compliance`, `exam-performance`)**
  - *KPI Row:* Department Students, Department Faculty Count, Avg Attendance Compliance %, Pending Leave Approvals, Pending Attendance Edit Requests, Pending Marks Subject Approvals.
  - *Department Watchlists:* Attendance Shortage classes (`<75%`), Marks Completion Status matrix (`Entered / Locked / Approved`), Pending Leave & Edit requests.
- **Panel 2: Faculty Workload & Subject Allocations (`/api/v1/faculty/employees`, `allocations`)**
  - *Content:* Department faculty list + Allocation Grid (`AcademicYear × Course × Section × Faculty × WeeklyHours`) with Assign/Remove actions.
- **Panel 3: Department Approvals (Leaves & Attendance Edits)**
  - *Faculty Leave Queue (`/api/v1/faculty/leaves` + `decision`):* Employee, Leave Type, Date Range, Days, Reason -> Approve/Reject/Cancel with remarks.
  - *Attendance Edit Requests (`/api/v1/attendance/edit-requests` + `decision`):* Session date, Section, Course, Requested By, Reason -> Approve/Reject.
- **Panel 4: Department Timetable & Attendance Shortage Oversight**
  - *Timetable Grid (`/api/v1/timetable`):* Weekly matrix with Section/Faculty/Room filters and clash-checked slot Create/Edit/Delete.
  - *Shortage Report (`/api/v1/attendance/shortage`):* Filter by Section/Course/Threshold (`75%`) -> highlights `EffectivePercent < threshold`.
- **Panel 5: Marks Moderation & Academic Analytics (`/api/v1/exams/{id}/marks/*`, `analytics`, `revaluations`)**
  - *Marks Completion Matrix:* Course × ExamType counts (`Entered`, `Locked`, `Approved`).
  - *Marks Review Grid:* View faculty-locked marks -> **Approve & Lock** (`marks/approve`) or **Unlock for Revision** (`marks/unlock`).
  - *Exam Analytics & Revaluations:* Exam pass %, toppers, subject averages, pending revaluation list.
- **Panel 6: Department Notices, Events & Grievances (`/api/v1/communication/*`)**
  - *Content:* Publish departmental notices/events; manage assigned grievances.

---

### 4.8 Role `FAC` — Faculty

- **Panel 1: Faculty Teaching Dashboard (`/api/v1/timetable`, `/api/v1/faculty/allocations`, `/api/v1/communication/notices`, `/api/v1/faculty/leaves`)**
  - *Today's Teaching Schedule Card:* Period timings, Course Code/Name, Section, Room + one-click **"Mark Attendance"** CTA for each slot.
  - *My Assigned Subjects & Weekly Load Card:* Allocated courses, sections, and `weeklyHours`.
  - *My Pending Actions Card:* Unlocked Marks courses needing submission, My Leave Requests status, Open Attendance Edit Requests, Recent Campus Notices.
- **Panel 2: Mark Class Attendance Workspace (`/api/v1/attendance/sessions`, `shortage`, `edit-requests`)**
  - *Session Header:* Academic Year, Section, Course, Period, Session Date, Shortage Threshold (`75%`).
  - *Student Roster Grid:* Enrolment/Roll No, Student Name, segmented **`P` / `A` / `L` / `OD`** pill selector, Remarks input, **"Mark All Present"** shortcut, live Present/Absent counters, sticky Save button (`AlertsQueued` feedback toast).
  - *Late Edit Request Modal:* Submit reason to reopen a locked session (`POST attendance/edit-requests`).
  - *Class Shortage View:* Per-student cumulative attendance % for taught sections.
- **Panel 3: Subject Marks Entry & Lock (`/api/v1/exams/{examId}/marks/grid`, `POST marks`, `POST marks/lock`)**
  - *Selector Bar:* Exam -> Course -> ExamType -> Section.
  - *Marks Entry Table:* Student Enrolment/Roll/Name, `MaxMarks`, numeric `MarksObtained` (validated `<= MaxMarks`), `IsAbsent` & `IsMalpractice` checkboxes, locked indicator -> **Save Draft** (`POST marks`) -> **Lock & Submit to HOD** (`POST marks/lock`, irreversible until HOD unlocks).
- **Panel 4: My Timetable, Leaves & Personal Library**
  - *My Timetable (`/api/v1/timetable`):* Weekly day×period grid filtered to self.
  - *My Leaves (`/api/v1/faculty/leaves`):* Leave types/quotas + Apply Leave modal + application history.
  - *Library Self-Service (`/api/v1/library/opac`, `issues`, `reservations`):* Search catalogue, reserve books, renew issued books.
- **Panel 5: Communication & Grievances**
  - *Content:* Read Notices & Events calendar, raise/comment on Grievances.

---

### 4.9 Role `EXC` — Exam Controller (Controller of Examinations)

- **Panel 1: Examination Control Dashboard (`/api/v1/exams`, `/api/v1/exams/{id}/marks/status`, `/api/v1/exams/revaluations`, `/api/v1/fees/reports/defaulters`)**
  - *KPI Row:* Active/Draft Exams, Published Exams, Subjects Pending Marks Approval, Open Revaluation Requests, Eligible vs Withheld Hall Ticket Candidates.
  - *Pre-Flight Exam Readiness Widget:* Per-exam progress bar showing Schedules complete %, Hall Tickets generated %, Marks Locked/Approved %, Ready-to-Publish status.
- **Panel 2: Exam Types, Cycles & Date Sheet Scheduler (`/api/v1/exams/types`, `/api/v1/exams`, `/api/v1/exams/{examId}/schedules`)**
  - *Exam Types Tab:* Configure categories (`Internal`, `MidTerm`, `SemesterEnd`) and weightage %.
  - *Exam Cycles Tab:* Create/Edit/Delete Exams (`AcademicYear`, `Program`, `SemesterNo`, `Status`).
  - *Date Sheet Builder:* Per Exam -> Course, ExamType, Date, Start/End Time, `MaxMarks`, Room, Invigilator Faculty assignment (`/api/v1/faculty/employees`).
- **Panel 3: Hall Ticket Eligibility & Generation (`/api/v1/exams/{examId}/hall-tickets/*`)**
  - *Generator Panel:* Toggle `RequireClearDues`, `RequireMinAttendance`, `MinAttendancePercent` (`75%`) -> Generate -> summary card (`TotalCandidates`, `EligibleCount`, `WithheldCount`).
  - *Withheld Exceptions Report Tab:* Table of blocked students showing exact `withheldReason` (attendance shortage / fee defaulters cross-link).
  - *Individual Student Hall Ticket Preview:* Printable A4 layout (`hallTicketNo`, student photo, exam date sheet table).
- **Panel 4: College-Wide Marks Governance & Moderation (`/api/v1/exams/{examId}/marks/*`)**
  - *Marks Completion Matrix:* Filter by Department -> tracks `EnteredCount`, `LockedCount`, `ApprovedCount` across every paper.
  - *Override Controls:* Enter/edit marks, Lock, Approve, or **Unlock** locked marks sheets for correction.
- **Panel 5: Result Processing, Publishing & Revaluations (`/api/v1/exams/{examId}/results/*`, `analytics`, `revaluations`)**
  - *Process & Publish Console:* Filter Program/Semester -> **Process Results** (computes SGPA/CGPA/Backlogs) -> Preview Student Results -> **Publish Results** (queues student/parent notifications).
  - *Exam Analytics Dashboard:* `Overview` KPIs (`Pass%`, `Avg SGPA`, `Passed/Failed/Withheld`), Grade Distribution Bar Chart, Subject Performance Table, Exam Toppers Table.
  - *Revaluation Queue:* Pending student requests -> view Old Marks, enter `NewMarks` & remarks -> Approve (recomputes result) or Reject.

---

### 4.10 Role `ACC` — Accountant / Finance

- **Panel 1: Finance & Revenue Dashboard (`/api/v1/reports/admin-dashboard`, `/api/v1/fees/reports/daily-collection`, `head-wise`, `defaulters`)**
  - *KPI Row:* Total Fee Demanded (`₹`), Total Collected (`₹`), Pending Dues (`₹`), Defaulter Students Count, Pending Refunds/Concessions.
  - *Finance Charts:* Daily/Monthly Collection Trend (`Chart.js`), Head-Wise Revenue Breakdown, Payment Mode split (`Cash / Online / Cheque / DD`).
  - *Watchlists:* Top Fee Defaulters (`earliestDueDate`, `totalOutstanding`), Pending Refunds queue.
- **Panel 2: Fee Counter Collection Desk (`/api/v1/fees/dues`, `payments/collect`, `payments/{id}/receipt`)**
  - *Split-Screen POS Layout:*
    - Left: Student Lookup (search by Enrolment/Name) -> Student Dues Summary (`TotalGross`, `Concession`, `LateFee`, `Paid`, `TotalBalanceDue`) + Demand Lines table with checkboxes & editable allocation amounts.
    - Right: Mode (`Cash`, `Cheque`, `DD`, `UPI`, `Online`), Idempotency-Key auto-UUID, Total Paying amount, **"Collect & Print Receipt"** -> renders printable `PaymentReceiptDto` (`receiptNo`, student/program info, line-item table).
- **Panel 3: Fee Heads, Fee Structures & Bulk Demand Generation (`/api/v1/fees/heads`, `structures`, `demands/generate`, `demands`)**
  - *Fee Heads CRUD:* Tuition, Hostel, Transport, Library Fine, Misc.
  - *Fee Structures Builder:* Program × AcademicYear × YearNo × Category -> add/remove Term-wise Fee Head line items (`amount`, `dueDate`).
  - *Bulk Demand Generator:* Select AcademicYear + Program + Term -> generate ledger demands across enrolled cohort.
  - *Demands Ledger:* Searchable paged ledger across all students (`Pending`, `Partial`, `Paid`, `Overdue`).
- **Panel 4: Concessions, Late Fees & Refunds (`/api/v1/fees/concessions`, `late-fee-rules`, `refunds`)**
  - *Concessions Tab:* Request Scholarship/Waiver (`IsPercent` toggle, amount/%, reason); track MG/RG approval status.
  - *Late Fee Rules Tab:* Configure `GraceDays`, `CalculationType`, `RateValue`, `MaxCapAmount` + one-click **"Apply Overdue Late Fees Now"** batch trigger.
  - *Refunds & Cancellations Tab:* Lookup Receipt -> Submit Refund -> Approve/Process Refunds (`gatewayRefundId`).
- **Panel 5: Payments Register, Tally XML Export & Payroll CSV (`/api/v1/fees/payments`, `export/tally`, `/api/v1/reports/payroll-export*`)**
  - *Payments Register:* Filter by student, mode, status, date range -> view/reprint receipt.
  - *Library Fines & Hostel/Transport Mess Check:* View Hostel Allocations (`GET hostels/allocations`), Generate Mess Charges (`POST hostels/mess-charges`), View Library Fines (`GET library/fines`).
  - *Tally Export Workbench:* Pick From/To Date, `IsReExport` guard + mandatory reason -> generate Tally XML batch (`recordCount`, `totalAmount`, `payloadHash`, downloadable `.xml`).
  - *Payroll Preview & CSV Download:* Filter Month/Department -> inspect `PresentDays`, `PaidLeaveDays`, `UnpaidLopDays`, `PayableDays` -> **"Download Payroll CSV"**.

---

### 4.11 Role `LIB` — Librarian

- **Panel 1: Library Circulation Dashboard (`/api/v1/library/opac`, `issues`, `fines`, `reservations`)**
  - *KPI Row:* Total Book Titles, Available Copies, Active Issued Books, Overdue Issues, Unpaid Fines (`₹`), Pending Book Reservations.
  - *Quick Desk Actions:* Barcode Issue modal, Quick Return scanner, Pending Reservation Hold Queue needing shelf pull.
- **Panel 2: OPAC & Book Catalogue / Physical Copies (`/api/v1/library/opac`, `books`, `copies`)**
  - *Books Master Table:* Filter by ISBN/Title/Author/Category + Availability -> Create/Edit/Delete Book.
  - *Book Detail & Copies Drawer (`/api/v1/library/books/{id}`):* Add/Edit barcoded physical copies (`barcode`, `rackLocation`, status `Available / Issued / Lost / Damaged`).
- **Panel 3: Circulation Desk — Issue, Return & Renew (`/api/v1/library/issues*`)**
  - *Issue Panel:* Scan/Select Available `CopyId` + Library `MemberId` + `DueDate` -> Issue (`POST issues`).
  - *Return & Fine Calculator Modal (`POST issues/{id}/return`):* Set Return Date, Lost/Damaged toggles, Daily Fine Rate (`₹5.00`), Penalty Amount -> auto-calculates fine & posts `DemandId` directly to student's fee ledger!
  - *Active Issues & Renewals:* List member issues with one-click Renew (`POST issues/{id}/renew`).
- **Panel 4: Fines Ledger & Reservation Queue (`/api/v1/library/fines`, `reservations`)**
  - *Fines Table:* Filter by Member or Status (`Unpaid / Paid`), linked `DemandId`.
  - *FIFO Reservations Table:* Filter by Book/Member, view queue order, cancel holds (`DELETE reservations/{id}`).

---

### 4.12 Role `WRD` — Hostel / Transport Warden

- **Panel 1: Campus Warden Dashboard (`/api/v1/hostels/occupancy`, `/api/v1/transport/routes`, `/api/v1/hostels/allocations`, `/api/v1/transport/allocations`)**
  - *KPI Row:* Total Hostels, Total Beds vs Occupied vs Vacant (`occupancy %`), Active Transport Riders vs Total Fleet Seat Capacity, Pending Hostel/Transport Grievances.
  - *Occupancy & Route Capacity Charts:* Hostel Bed Occupancy stacked bar (`Occupied` vs `Vacant`), Route Utilization bars (`activeRiders / totalCapacity`).
- **Panel 2: Hostels, Rooms & Bed Allocations (`/api/v1/hostels*`)**
  - *Hostels & Rooms Manager:* Create/Edit Hostels (`Male/Female`, Warden assignment from `/api/v1/faculty/employees`) -> Manage Rooms (`Block`, `RoomNo`, `BedCapacity`, `MonthlyFee`, live `OccupiedBeds`).
  - *Student Bed Allocations (`GET/POST hostels/allocations`, `vacate`):* Filter Active/Vacated -> Allocate Bed modal (`StudentId`, `RoomId`, `FromDate`, `MessCharge`, auto-bills initial fee demand!) -> Vacate action with vacate date.
  - *Monthly Mess Billing (`POST hostels/mess-charges`):* Select Hostel (or All), Billing Month, Due Date -> batch-generate student fee demands.
- **Panel 3: Transport Routes, Stops, Vehicles & Student Passes (`/api/v1/transport/*`)**
  - *Routes & Ordered Stops Manager:* Create/Edit Routes (`fare`) -> Add/Reorder Stops (`sequence`, stop `fare`).
  - *Fleet & Drivers Manager:* Create/Edit Vehicles (`regNo`, `capacity`, `driverName`, `driverMobile`, linked `RouteId`).
  - *Student Transport Passes (`GET/POST transport/allocations`, `vacate`):* Assign Student -> Route -> Stop + FromDate (auto-bills route fare!) or Vacate pass.
- **Panel 4: Warden Grievances & Notices (`/api/v1/communication/*`)**
  - *Content:* Read campus notices/events; manage Hostel/Transport category grievance tickets (`comments`, `status`).

---

### 4.13 Role `STU` — Student

- **Panel 1: Student Portal Dashboard (`/api/v1/portal/dashboard`, `/api/v1/communication/notifications`, `/api/v1/communication/events`)**
  - *Identity Banner:* Enrolment No, Roll No, Name, Program, Current Semester, Section, Academic Status.
  - *4-Widget Overview Grid:*
    1. **Today's Classes Card:** `todayTimetable` period timings, Course, Faculty, Room.
    2. **Attendance Ring & Per-Subject Bars:** `overallAttendancePercent` ring + subject breakdown (`75%` warning highlight if below threshold).
    3. **Fee Dues Alert Card:** `totalBalanceDue` (`₹`) + `nextDueDate` + **"Pay Fees Online"** CTA.
    4. **Latest Results Card:** Latest Semester `SGPA`, `CGPA`, `ResultStatus`, `BacklogCount` + **"View Grade Card"** link.
  - *Recent Notices & Upcoming Events Feed:* Clickable circulars + attachments.
- **Panel 2: My Timetable, Attendance & Student 360° (`/api/v1/timetable`, `/api/v1/students/{selfId}`)**
  - *Weekly Timetable Grid:* Monday–Saturday period view.
  - *Detailed Academic Record:* Attendance breakdown per subject, guardian info, enrolled history.
- **Panel 3: Exams, Hall Tickets, Results & Revaluation (`/api/v1/exams/{examId}/hall-tickets/student`, `results/student`, `revaluations`)**
  - *Hall Tickets:* Select Exam -> View eligibility status (or exact `withheldReason`), download/print A4 Hall Ticket with scheduled dates/rooms.
  - *Results & Revaluations:* View Semester Summary & Subject-Wise Marks (`Internal`, `External`, `Total`, `Grade`, `GradePoint`) -> **"Request Revaluation"** button on eligible marks (`POST exams/revaluations`).
- **Panel 4: Fee Dues, Online Payment & Receipts (`/api/v1/fees/dues`, `payments/online/initiate`, `payments`, `payments/{id}/receipt`)**
  - *Outstanding Demands Table:* Check demands -> **"Pay Online"** (`POST fees/payments/online/initiate` -> gateway checkout redirect -> callback confirmation).
  - *Payment History & Receipt Downloads:* Printable/PDF receipt view per transaction.
- **Panel 5: Downloads Hub (`/api/v1/portal/downloads`)**
  - *3 Categorized Download Lists:* Fee Receipts, Hall Tickets, Published Grade Cards.
- **Panel 6: Campus Services (Library OPAC, Hostel, Transport)**
  - *Library OPAC (`/api/v1/library/opac`, `issues`, `reservations`, `fines`):* Search/filter available books, Reserve book (`POST reservations`), view/Renew my issued books (`POST issues/{id}/renew`), view Library Fines.
  - *My Hostel & Transport Info (`/api/v1/hostels/allocations`, `/api/v1/transport/allocations`, `routes`, `stops`):* Read-only card showing allocated Room/Block or Bus Route/Stop/Vehicle.
- **Panel 7: Profile Update Requests & Grievances (`/api/v1/portal/profile-updates`, `/api/v1/communication/grievances`)**
  - *My Profile Change Requests:* View current fields vs submit change request (`fieldName`, `newValue`, `supportingDocPath`, `reason`) -> track Registrar `Pending/Approved/Rejected` status.
  - *Helpdesk / Grievances:* Raise ticket (`Academic`, `Fees`, `Hostel`, `Transport`, `Library`, `Other`), view timeline & reply comments.

---

### 4.14 Role `PAR` — Parent / Guardian

> **Key UX Feature:** Persistent **Ward Switcher** in the Top Navbar populated from `GET /api/v1/portal/wards` (or `user.wards[]`). Selecting a ward refreshes every widget with `?studentId={selectedWardId}`.

- **Panel 1: Parent Ward Overview Dashboard (`/api/v1/portal/wards`, `/api/v1/portal/dashboard?studentId=`)**
  - *Ward Summary Card:* Selected ward's Name, EnrolmentNo, Program, Semester, Section.
  - *Dashboard Cards:* Selected ward's Today's Timetable, Overall & Subject Attendance %, Fee Dues (`Pay Online` CTA), Latest SGPA/CGPA Results, Recent Campus Notices.
- **Panel 2: Ward Fee Dues & Online Payment (`/api/v1/fees/dues?studentId=`, `payments/online/initiate`, `payments?studentId=`, `payments/{id}/receipt`)**
  - *Content:* Inspect term-wise dues, concessions, late fees -> Pay Online on ward's behalf -> Download/Print payment receipts.
- **Panel 3: Ward Academic Progress & Downloads (`/api/v1/exams/{examId}/hall-tickets/student?studentId=`, `exams/results/student?studentId=`, `/api/v1/portal/downloads?studentId=`)**
  - *Content:* View Hall Ticket & Eligibility (including withheld warnings), Published Semester Grade Cards, and Unified Downloads hub (Receipts, Hall Tickets, Grade Cards). *(Note: Parents do NOT have Revaluation submission — `STU` & `SA` only.)*
- **Panel 4: Ward Hostel, Transport & Library Fines (`/api/v1/hostels/allocations?studentId=`, `/api/v1/transport/allocations?studentId=`, `/api/v1/library/fines?memberId=`)**
  - *Content:* Read-only overview of ward's hostel room allocation, bus route/stop details, and any library fines linked to fee dues.
- **Panel 5: Ward Profile Corrections, Notices & Grievances (`/api/v1/portal/profile-updates`, `/api/v1/communication/*`)**
  - *Content:* Submit/track profile correction requests for the selected ward, read campus Notices & Events, and raise/comment on Helpdesk Grievances.

---

## 5. Cross-Cutting Functional Workflows to Support in the UI

1. **Tenant Branding & Suspension Guard Flow:** Subdomain/header lookup on boot -> apply `primaryColorHex` & `logoPath` -> if any API call returns `403 TENANT_INACTIVE` or `SUBSCRIPTION_EXPIRED`, clear interactive state and display a clean lockout notice screen.
2. **MustChangePassword Gate:** After Login/OTP, if `user.mustChangePassword === true`, force navigation to `/Account/ChangePassword` before permitting dashboard access (covers newly provisioned College Admins and newly admitted Students).
3. **2FA Login Challenge Flow:** If `loginResult.requiresTwoFactor === true`, seamlessly transition to the OTP screen holding `challengeToken` (and rendering `devOtpPreview` helper badge only when non-null in development).
4. **In-App Notification Bell & Polling:** Topbar bell fetches `GET /api/v1/communication/notifications?unreadOnly=false`, badges unread count (`readOn == null`), allows single `PATCH /notifications/{id}/read` and `POST /notifications/read-all`.
5. **Optimistic Concurrency Handling (`rowVersion`):** Forms editing plans, onboarding requests, users, masters, exams, fees, or profile updates pass back `rowVersion`; UI handles `409 Conflict` cleanly with a `"Record modified by someone else — Reload"` banner.
6. **Payment Idempotency:** Counter & Online payment submit buttons generate a per-intent `Idempotency-Key` UUID and disable double-clicks until settled.

---

## 6. Prompt Instructions for Generating the UI Layout Plan

When generating the layout plan from this specification, produce:
1. **Two Distinct Application Sitemaps & Route Maps:**
   - App 1 (`CMS.Web`): Public SaaS routes (`yourcms.com/*`), Public College routes (`{slug}.yourcms.com/Admission/*`, `/Account/*`), and Authenticated Role Area/Module routes (`/Admin/*`, `/Principal/*`, `/Registrar/*`, `/Hod/*`, `/Faculty/*`, `/Exams/*`, `/Fees/*`, `/Library/*`, `/Campus/*`, `/Communication/*`, `/Portal/*`, `/Reports/*`).
   - App 2 (`PlatformSuperAdmin.Web`): External SuperAdmin routes (`/Auth/Login`, `/Dashboard`, `/Onboarding/*`, `/Tenants/*`, `/Plans/*`, `/Health`).
2. **Role-to-Sidebar & Role-to-Widget Permission Matrix:** Confirming zero cross-role leaked buttons or unauthorized API fetches across all `12` roles (`PSA`, `SA`, `MG`, `RG`, `HOD`, `FAC`, `EXC`, `ACC`, `LIB`, `WRD`, `STU`, `PAR`).
3. **Detailed Screen Wireframe Specifications (Grid, Hierarchy & Responsive Behaviour):**
   - Desktop (`1280px+`), Tablet (`768px–1023px`), Mobile (`360px–767px`) layouts for every Dashboard and high-density operational table/grid (especially Attendance Roster, Marks Entry Matrix, Counter Fee POS, Timetable Weekly Grid, Student 360 Tabs, and Onboarding Provisioning Drawer).
4. **Reusable Component & Design Token Checklist:** Mapping Day/Night CSS variables, shared data-table states (Skeleton, Empty, Error + `traceId`), modal vs confirmation dialog rules, and Landing-Page-only scroll animations (`#1`, `#2`, `#3`).
5. **API-to-Screen Binding Table:** Mapping every screen widget/action to its exact `HTTP METHOD + URL` from [API_REFERENCE_USERS_AND_TENANT.md](./API_REFERENCE_USERS_AND_TENANT.md) and [API_REFERENCE_PLATFORM_SUPERADMIN.md](./API_REFERENCE_PLATFORM_SUPERADMIN.md).
