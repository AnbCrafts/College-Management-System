# CMS — UI Design System

**Authoritative Baseline:** `CMS-PRD-BRD-001` v1.0 (§9.4, §13, `NFR-06`, `NFR-12`) + `PRD.md v1.2`  
**Cross-References:** `PRD.md`, `FEATURES.md`, `ARCHITECTURE.md`, `API.md`, `AUTH_SECURITY.md`, `INTEGRATIONS.md`  
**Status:** Release 1.0 Design Baseline (`v1.2` — `.NET 10 LTS` Tech Stack Aligned)

> **Baseline vs. Upgrade Labeling (`R1`):** Requirements directly mandated by `CMS-PRD-BRD-001` v1.0 are tagged **`[Baseline: CMS-PRD-BRD-001 v1.0]`**. Recommended engineering refinements and pinned library versions beyond the PDF baseline are explicitly tagged **`[Production-Grade Upgrade]`** / **`[Tech Stack Upgrade]`**. Every screen built in `CMS.Web` must adhere to this specification; do not invent ad-hoc colours, fonts, or components outside it.

---

## Decision D-01: UI Framework & Client Stack (Updated `v1.2`)

> **Decision D-01 (Updated `v1.2` — `[Tech Stack Upgrade]`):**
> - **Web Framework (`CMS.Web`):** **ASP.NET Core MVC / Razor Pages (`.NET 10 LTS`)** — replacing legacy `.NET Framework 4.8.1` + `ASP.NET MVC 5.3.0`. Uses native ASP.NET Core Tag Helpers (`asp-for`, `asp-action`, `asp-validation-for`), `wwwroot/` static assets, and cross-platform hosting.
> - **Primary UI Styling (All Portals & Public Admissions):** **`Tailwind CSS v4`** (compiled to `CMS.Web/wwwroot/css/app.css`) *(with **`Bootstrap 5.3.9`** as an optional alternative if standardized across all pages)*.
> - **Hard Rule:** Mixing Tailwind CSS and Bootstrap 5 on the same Razor layout or page is **strictly prohibited** (`AGENTS.md`). All design tokens in §2 are defined as CSS custom properties in `CMS.Web/wwwroot/css/theme.css` (`~/css/theme.css`) so college branding applies uniformly across every layout.
> - **Client Libraries (`[Tech Stack Upgrade]`):**
>   - **Validation:** `aspnet-client-validation` (vanilla JS unobtrusive validation for ASP.NET Core Tag Helpers — zero jQuery dependency) + server-side `ModelState`
>   - **Charts:** `Chart.js 4.6.2`
>   - **Destructive Confirmations:** `SweetAlert2 11.26.26`
>   - **Real-Time Notifications:** `@microsoft/signalr` (`.NET 10` SignalR client for live notification bell & job-progress updates)
>   - **Data Grids:** Server-paged Razor partials / `DataTables` (or vanilla JS fetch grid) backed by API `OFFSET/FETCH` endpoints
>   - **Server-Side PDF & Excel Exports:** **QuestPDF** (official A4 receipts, hall tickets, grade cards, certificates) + **ClosedXML** (`.xlsx` imports/exports)

---

## 1. Brand Feel and Principles (`[Baseline: CMS-PRD-BRD-001 §13]`)

Calm, trustworthy, institutional; efficient for daily high-volume staff operations; clear and approachable for applicants, students, and parents.

1. **Clarity over decoration** — dense academic and financial screens stay scannable; one primary action per view.
2. **Same pattern everywhere** — data grids, filter bars, modal forms, toasts, and confirmations behave identically across all 15 modules.
3. **Accessible by default** — WCAG 2.1 AA compliant, keyboard-first navigation, never relying on colour alone to convey state.

Institution branding (logo and optional primary/accent colour overrides from `FR-MST-04` via `InstitutionProfile`) is injected exclusively through CSS custom properties in `CMS.Web/wwwroot/css/theme.css` (referenced in Razor layouts as `~/css/theme.css`).

---

## 2. Colour Palette & Custom Theme Contrast Rules

Defined as CSS custom properties in **`CMS.Web/wwwroot/css/theme.css`** (served via `~/css/theme.css`, following standard ASP.NET Core `wwwroot/` static asset conventions). Dark mode uses `[data-theme="dark"]` (and Tailwind `dark:` variant / `[data-bs-theme="dark"]` if Bootstrap is used).

| Token | Light | Dark | Use |
|---|---|---|---|
| `--cms-primary` | `#1F4E8C` | `#6FA3E0` | Primary actions, active nav bar, focus ring |
| `--cms-secondary` | `#5B6B7F` | `#9AA7B8` | Secondary buttons, muted UI labels |
| `--cms-accent` | `#0E8F8A` | `#3CC4BE` | Highlights, chart secondary series |
| `--cms-bg` | `#F4F6F9` | `#0F141B` | Page canvas background |
| `--cms-surface` | `#FFFFFF` | `#18202B` | Cards, modals, tables |
| `--cms-border` | `#D9DFE7` | `#2B3645` | Dividers, input borders |
| `--cms-text` | `#1B2430` | `#E6EBF2` | Body text |
| `--cms-text-muted` | `#5B6B7F` | `#9AA7B8` | Helper text, table captions |
| `--cms-success` | `#1E7B4B` | `#4CC38A` | Paid, Present, Passed, Admitted |
| `--cms-warning` | `#B7791F` | `#E6B450` | Pending, Shortage warning, Due |
| `--cms-error` | `#C0392B` | `#F0786C` | Errors, Absent, Failed, Rejected |
| `--cms-info` | `#2B6CB0` | `#6FB1F0` | Informational toasts and badges |

- **Contrast Baseline (`[Baseline: CMS-PRD-BRD-001 §13]`):** Body text contrast `>= 4.5:1`; large text (`>= 18 pt` or `14 pt` bold) and UI component/focus borders `>= 3.0:1` against their background. Semantic status colours always pair with an icon or explicit text label (e.g., `"Present"`, `"Absent"`, `"Paid"`).
- **Custom Institution Theme Validation (`FR-MST-04`, `[Production-Grade Upgrade]`):**
  - When Super Admin customizes `--cms-primary` or `--cms-accent` in Institution Profile (`FR-MST-04`), both the live client preview and `CMS.Api` (`PUT /api/v1/institution-profile`) MUST compute WCAG 2.1 relative luminance contrast against `--cms-surface` (`#FFFFFF` light / `#18202B` dark) and primary-button foreground (`#FFFFFF`).
  - Save is **blocked** (`422 VALIDATION_ERROR`) if normal text/button contrast `< 4.5:1` or UI border/icon contrast `< 3.0:1`.
  - Derived state tokens are auto-computed in CSS using `color-mix(in srgb, ...)` with safe fallbacks: `--cms-primary-hover` (8% darker) and `--cms-primary-soft` (12% tint).

---

## 3. Typography & Indian Locale Formatting (`[Baseline: NFR-12]` + `[Production-Grade Upgrade]`)

- **Font Family:** `Inter`, fallback `system-ui, "Segoe UI", Roboto, Arial, sans-serif`. Headings use the same family. Monospace `ui-monospace, Consolas, monospace` for receipt numbers, application numbers, enrolment numbers, and `traceId` values.
- **Type Scale (`rem`):** `0.75` (caption) · `0.875` (small/table) · `1` (body) · `1.125` (lead) · `1.25` (h5) · `1.5` (h4) · `1.875` (h3) · `2.25` (h2) · `3` (h1, public admissions pages only).
- **Weights & Line Heights:** `400` body, `500` labels/nav, `600` headings/buttons. Line heights: `1.5` body, `1.25` headings, `1.4` tables.
- **Indian Locale (`en-IN`) & Numeric Alignment (`NFR-12`, `[Production-Grade Upgrade]`):**
  - **Currency:** `en-IN` lakh/crore digit grouping with `₹` symbol and 2 decimals — e.g., **`₹1,25,000.00`** in UI (`INR 1,25,000.00` in plain-text/CSV/Tally exports). Configurable via `InstitutionProfile.Settings`.
  - **Dates & Timestamps:** **`dd-MMM-yyyy`** (e.g., `02-Dec-2026`); timestamps **`dd-MMM-yyyy HH:mm`**.
  - **Tabular Alignment:** `font-variant-numeric: tabular-nums` applied to all fee amounts, marks, attendance percentages, and counts so columns align cleanly.

---

## 4. Spacing, Radius, Shadow & Breakpoints

- **Spacing (4 px base):** `4, 8, 12, 16, 24, 32, 48, 64` px (`--cms-space-1`..`8`).
- **Border Radius:** `4 px` (inputs, badges) · `8 px` (cards, buttons) · `12 px` (modals) · `999 px` (pills).
- **Shadows:** `sm` `0 1px 2px rgba(16,24,40,.06)` · `md` `0 4px 12px rgba(16,24,40,.10)` · `lg` `0 12px 32px rgba(16,24,40,.16)` (modals only).
- **Responsive Breakpoints (`Tailwind CSS v4`):** `360` (minimum supported viewport) · `640` (`sm`) · `768` (`md`) · `1024` (`lg`) · `1280` (`xl`) · `1536` (`2xl`); supported range `360–1920 px` (`NFR-06`).

---

## 5. Component Specifications & Razor Partials

All interactive components define **default, hover, focus, disabled, loading, error** states where applicable. Focus ring: `2 px` `--cms-primary` outline with `2 px` offset — never suppressed.

| Component | Specification |
|---|---|
| **Button** | Primary (filled `--cms-primary`), Secondary (outline), Danger (filled `--cms-error`), Link. Height `40 px` (`32 px` compact). Hover: 8% darken. Disabled: 50% opacity, `aria-disabled="true"`. Loading: inline spinner replaces label, button disabled, width preserved. |
| **Input / Select / Textarea** | Label above (`<label asp-for>`), required fields marked `*` and `aria-required="true"`, helper text below. Border `--cms-border`; focus border primary + ring; error border `--cms-error` + inline message with icon linked via `aria-describedby` (`aspnet-client-validation` + ASP.NET Core `asp-validation-for` + server `ModelState`). |
| **Card** | Surface background, `8 px` radius, `16–24 px` padding, optional header with title + actions. KPI card: label, large tabular value, delta indicator, icon. |
| **Modal & Destructive Confirm** | **Form modals:** Accessible `<dialog>` / Tailwind modal centered, max `560 px` (`720 px` wide forms), focus trapped, `Esc` closes, focus returns to trigger. **Destructive / irreversible confirmations (`[Production-Grade Upgrade]`):** Standardized exclusively on **SweetAlert2 `11.26.26`** (themed via CSS variables) with explicit action verbs (`"Delete Student"`, `"Lock Marks"`, `"Approve Refund"`, `"Revoke All Sessions"` — never generic `"OK"`). |
| **Toast Notifications** | **`[Production-Grade Upgrade]` Standardized CMS Toast Container** (fixed top-right `.cms-toast-container`, `z-50`) for all non-blocking status feedback. Success/info toasts auto-dismiss after `4000 ms` (`role="status"`); error/warning toasts persist until manually dismissed (`role="alert"`). (SweetAlert2 is never used as a toast.) |
| **Navbar (Top)** | College logo/name left, optional global search, ward switcher (Parent role), notification bell with live SignalR unread badge (`FR-COM-02`), profile & logout menu. Sticky top. |
| **Sidebar (Left)** | Collapsible; menu items filtered server-side from user's effective `permissions[]`; active item highlighted with `--cms-primary` bar; collapses to icon rail `< 1024 px` and off-canvas drawer `< 768 px`. Breadcrumb rendered directly below navbar. |
| **Data Table** | Server-side paging, sorting, and filtering (backed by `OFFSET/FETCH` endpoints). Sticky header, row hover, column visibility toggle, PDF (`QuestPDF`) / Excel (`ClosedXML`) export buttons, `_EmptyState` on zero rows, `_TableSkeleton` while loading, `_ErrorAlert` with retry on failure. Mobile (`< 768 px`): horizontal scroll wrapper or stacked card summary for `<= 4` key columns. |
| **Badge / Status Chip** | Soft-tinted semantic colours paired with explicit status text and/or icon. |
| **Tabs, Pagination, Breadcrumb, Dropdown, Date Picker** | Shared Tailwind/Razor components themed via `theme.css`; date picker displays and parses `dd-MMM-yyyy`. |
| **File Upload** | Drag-and-drop + browse button; client-side pre-check displays per-type rules (`<= 2 MB` PDF/JPG/PNG for admissions/student docs, `<= 1 MB` photo/logo, `<= 5 MB` notice attachments, `<= 10 MB` bulk `.xlsx`), progress bar, and per-file inline error. |
| **Charts (`Chart.js 4.6.2`)** | Series palette drawn from `--cms-primary`, `--cms-accent`, `--cms-success`, `--cms-warning`, `--cms-error`; always includes legend, data labels, and an accessible HTML data-table fallback for screen readers. |

### 5.1 Reusable Razor Partial Conventions (`CMS.Web/Views/Shared/`) `[Production-Grade Upgrade]`

Every module area in `CMS.Web` MUST reuse these shared partials (or Tag Helpers / ViewComponents) rather than duplicating state markup:

- `_EmptyState.cshtml` — centred icon, concise title, explanatory description, and optional primary CTA button.
- `_ErrorAlert.cshtml` — accessible error banner displaying the user-friendly message, copyable `traceId` for support, and a Retry button.
- `_TableSkeleton.cshtml` — 5-row animated placeholder skeleton matching column counts (animation disabled under `prefers-reduced-motion: reduce`).
- `_ConfirmDeleteModal.cshtml` — binds declarative `data-cms-confirm-*` attributes to a unified `cmsConfirm(...)` SweetAlert2 `11.26.26` helper.
- `_Pagination.cshtml` — server/AJAX pagination bar bound to `pageNo`, `pageSize`, and `totalCount`.

---

## 6. Page Layouts (Complete Release 1.0 Screen Inventory)

**Shared Master Shell (`[Baseline: CMS-PRD-BRD-001 §13]`):** Top sticky navbar + permission-filtered collapsible left sidebar + breadcrumb + fluid content area (`24 px` gutter; `16 px` `< 640 px`). Page header = Title + Primary Action + Secondary Actions. Common workflows complete in `<= 3` clicks (`NFR-06`).

> **Design Sign-off Gate (`[Baseline: CMS-PRD-BRD-001 §13]`):** Wireframes for every module screen below must be reviewed and approved by the respective business owners prior to sprint development (Milestone `M2` — End `W7`).

| # | Screen | FR ID | Layout Specification |
|---|---|---|---|
| 1 | **Login / Forgot / Reset / First-Login Password Change** | `FR-AUTH-01, 04, 05` | Centered `400 px` card on `--cms-bg`, college logo above, no sidebar; inline validation & lockout countdown banner (`423 Locked`). |
| 2 | **2FA OTP Challenge** | `FR-AUTH-07` | Centered `400 px` card after login for SA/ACC/EXC: masked email/phone indicator, 6-digit OTP input (`autocomplete="one-time-code"`, `inputmode="numeric"`), 5-min countdown timer, Resend button (60s cooldown), Back to Login link. |
| 3 | **Login History & Active Sessions** | `FR-AUTH-08` | Profile Security tab + Admin User Detail tab: active sessions table (Device/User-Agent, IP, Login/Expiry time, "Revoke" button, "Logout from All Devices" SweetAlert2 action) + paged `LoginAudit` history table (Success/Failed badges). |
| 4 | **User & Role Admin** | `FR-AUTH-03, 06` | Paged user table (with Unlock & Force Reset Password actions) + Role-Permission matrix with module-grouped checkboxes. |
| 5 | **Role Dashboards** (`SA`, `MG`, `HOD`, `FAC`, `ACC`, `EXC`, `LIB`, `WRD`, `RG`) | `FR-RPT-01` | 4 KPI cards row + 2-column `Chart.js 4.6.2` chart grid + recent-activity / pending-approvals table. |
| 6 | **Student & Parent Portal Dashboard** | `FR-POR-01..03` | Cards: today's timetable, attendance % (overall ring + per-subject bars), latest results, fee dues (with "Pay Now"), recent notices, and downloads shortcut. Parent has ward switcher in top navbar. |
| 7 | **Master Data & Bulk Import** (Years, Semesters, Depts, Programs, Courses, Sections, Batches, Grading, Fee Heads, Holidays, Institution Branding) | `FR-MST-01..05` | List DataTable + "Add/Edit" modal form; Institution Branding page includes live `--cms-primary` preview + WCAG contrast pass/fail indicator; Bulk Import page provides `.xlsx` template download + row-level validation error report. |
| 8 | **Public Admission Application Site** | `FR-ADM-01..03` | Wide hero + 6-step wizard (`Program -> Personal -> Academic -> Guardian -> Documents -> Pay Fee`), DPDP consent checkbox. |
| 9 | **Public Applicant Status Tracker** | `FR-ADM-07` | Public card (no sidebar): `ApplicationNo` + DOB lookup -> timeline stepper (`PaymentPending -> Submitted -> Verified -> Shortlisted -> Admitted/Rejected`), payment/document status, and "Download Receipt / Pay Pending Fee" CTA. |
| 10 | **Admissions Back-Office & Merit Lists** | `FR-ADM-04..06` | Applications table with status filter chips (`Submitted`, `Verified`, `Shortlisted`, `Admitted`, `Rejected`); detail view with embedded document viewer, scrutiny workflow bar, and "Confirm Admission" action; Merit List generator form + ranked result table + Quota config. |
| 11 | **Admissions Analytics** | `FR-ADM-08` | Academic year & program filter bar + 4 KPI cards (Total Apps, Verified, Admitted, Conversion %) + `Chart.js 4.6.2` charts (Applications by Program bar, Category distribution doughnut, Conversion Funnel) + exportable table. |
| 12 | **Student List, Profile & Student 360** | `FR-STU-01, 02, 04, 06` | Filter bar + paged table; Student 360 uses tabs (`Personal`, `Guardian`, `Academic`, `Documents`, `Attendance`, `Results`, `Fees`, `Library`, `Hostel/Transport`) + lifecycle status action. |
| 13 | **Student Profile Update Request & Approval** | `FR-POR-04` | **Portal:** "Request Profile Change" modal comparing current vs proposed value + supporting document upload. **Registrar Queue:** Split diff view (`Old Value` vs `Proposed Value`), attachment preview, Approve/Reject with mandatory remarks on reject. |
| 14 | **Semester Promotion Wizard & Certificates** | `FR-STU-03, 05` | Promotion 3-step wizard (`Select Program/Semester -> Eligibility Preview & Exceptions -> Execute Confirm`); Certificates screen generates print-ready A4 PDF via **QuestPDF** (`ID Card`, `Bonafide`, `Transfer`, `Character`). |
| 15 | **Employee List, Profile, Subject Allocation & Leaves** | `FR-FAC-01..04` | Staff DataTable + tabbed employee profile; HOD Subject Allocation matrix; Leave Calendar + Apply modal + HOD/Management Approve/Reject queue; Faculty Workload report view. |
| 16 | **Payroll Export** | `FR-FAC-05` | Month/Year + Department selector -> preview grid (`EmployeeCode`, `Name`, `WorkingDays`, `PresentDays`, `Leave Breakdown`, `LOP Days`, `PayableDays`) -> "Export Excel / CSV" button (`ClosedXML`) + `AccountingExports` batch history log. |
| 17 | **Faculty Feedback (Anonymous)** (`Could — R1`) | `FR-FAC-06` | **Student:** Pending subject-faculty rating cards (Likert 1–5 + comment, explicit anonymity guarantee banner). **HOD/Management:** Aggregated average scores & anonymized comments table (never exposes respondent identity). |
| 18 | **Timetable Builder, Viewer & Substitutions** | `FR-TT-01..04` | Weekly grid (`Days x Periods`); click/drag cell -> assign modal; 3-way clash highlighted inline in `--cms-error`; view toggle (`Section / Faculty / Room`); Substitute assignment modal; Print/PDF export (`QuestPDF`). |
| 19 | **Attendance Marking & Edit Approvals** | `FR-ATT-01..03` | Header (subject, section, period, date) + student list with segmented `P / A / L / OD` control, "Mark All Present", sticky Save bar, live summary counts; HOD Late-Edit Request approval queue. |
| 20 | **Attendance Reports & Condonation** | `FR-ATT-04, 05` | Filter bar + Daily Absentees / Monthly Register / Shortage tabs + export; Shortage table includes "Condone" action modal (`AttendanceCondonations`) + Alerts log tab. |
| 21 | **Biometric / Staff Attendance & Sync** (`Could — R1`) | `FR-ATT-06` | Staff attendance calendar/grid (`FirstInTime`, `LastOutTime`, `Status`, `NeedsReview` badge) + Admin Biometric Sync panel: Last Sync status card, "Run Sync Now" & "Upload CSV" buttons, `BiometricSyncLogs` table with unmatched-punch error download. |
| 22 | **Exam Setup, Schedules & Hall Tickets** | `FR-EXM-01..03` | Exam type/cycle setup + Date Sheet/Room/Invigilator scheduler + Hall Ticket generator (`QuestPDF`) with Eligibility Exceptions tab (`<75%` attendance or fee dues). |
| 23 | **Marks Entry & HOD Approval** | `FR-EXM-04` | Tabular marks grid with per-cell max-marks validation, `Absent` & `Malpractice` toggles, bulk `.xlsx` upload modal (`ClosedXML`), "Lock & Submit" confirmation, and HOD Approval/Unlock banner. |
| 24 | **Re-evaluation Request & Workflow** | `FR-EXM-05` | **Student Portal:** Published subjects list + "Apply for Re-evaluation" modal. **COE/HOD Queue:** Request table -> side-by-side Old Marks vs Re-evaluated Marks input, remarks, audit trail, "Approve & Recompute Result" action. |
| 25 | **Result Processing & Publishing** | `FR-EXM-06, 07` | Pre-flight lock-status checklist card, "Process Results" button (with async job progress bar via SignalR/`202`), preview table (`SGPA/CGPA/Backlogs`), approval & "Publish Results" confirmation. |
| 26 | **Exam Result Analytics** | `FR-EXM-08` | Exam & program filter -> 3 KPI cards (`Pass %`, `Highest SGPA`, `Backlog Count`) + `Chart.js 4.6.2` charts (Grade distribution histogram, Subject-wise pass % bar) + Toppers & Subject Summary tables (`QuestPDF`/`ClosedXML` export). |
| 27 | **Printable A4 Outputs** (Grade Card, Receipt, Hall Ticket, Certificates) | `FR-EXM-07, FR-FEE-05, FR-EXM-03, FR-STU-05` | Server-generated A4 PDFs via **QuestPDF** plus browser `@media print` CSS fallback (navbar/sidebar hidden, high-contrast black-on-white typography, crisp page breaks, official header/signature blocks). |
| 28 | **Fee Structures, Demands & Concessions** | `FR-FEE-01..03` | Structure list + head-wise detail modal; Bulk Demand Generator wizard; Concessions request modal + Management approval queue. |
| 29 | **Fee Counter Collection** | `FR-FEE-05` | Student lookup -> outstanding demands table with checkboxes & partial/full amounts -> payment mode (`Cash/Cheque/DD` + ref) -> instant `QuestPDF` receipt preview/print. |
| 30 | **Online Fee Payment (Portal)** | `FR-FEE-04` | Dues summary -> select demands -> "Pay Online" -> gateway checkout redirect -> verified success/failure landing page with `QuestPDF` receipt download. |
| 31 | **Late Fee Rules & Due Reminders** | `FR-FEE-06` | **Rules:** Slab/per-day late fee configuration table + "Apply Late Fees Now" preview/run modal. **Reminders:** Overdue filter + target count preview + channel selector (`Email/SMS/InApp`) + `FeeReminders` send log. |
| 32 | **Fee Refunds & Cancellations** | `FR-FEE-07` | Receipt lookup -> Refund Request modal (validates `<= refundableBalance`, reason) -> Accountant/Management Approval Queue -> Refunded ledger table with credit-note `QuestPDF`. |
| 33 | **Tally Accounting Export** | `FR-FEE-08` | Date range picker + format toggle (`Tally XML` / `Excel`) + batch preview (head-wise totals, voucher count) + `AccountingExports` batch history table with duplicate-range guard & explicit "Re-export" SweetAlert2 confirmation. |
| 34 | **Library Catalogue, Issue/Return, Fines & OPAC** | `FR-LIB-01..04` | Books & Copies inventory table; Issue/Return barcode-ready split screen (copy + member lookup -> confirm); Fines ledger; Student/Faculty OPAC search with one-click Reserve button. |
| 35 | **Hostel & Transport Management** | `FR-HST-01..02, FR-TRN-01..02` | Hostel -> Block -> `HostelRooms` bed occupancy hierarchy + Allocate/Vacate modal + Mess Charges batch run; Transport Routes -> Stops -> Vehicles manager + Student Stop Allocation modal. |
| 36 | **Notices & Message Templates** | `FR-COM-01, 02` | Rich-text Notice Composer with role/dept/program/batch audience selectors, attachment upload (`<= 5 MB`), and preview; Notice Reader list; Email/SMS `MessageTemplates` editor with `DltTemplateId`. |
| 37 | **Academic Events Calendar** | `FR-COM-03` | Month / Week / List toggle calendar colour-coded by event category (`Academic`, `Exam`, `Holiday`, `Cultural`) + "Add/Edit Event" modal for SA/RG/MG/HOD. |
| 38 | **Grievance / Helpdesk** (`Could — R1`) | `FR-COM-04` | **Student/Parent/Staff:** "Raise Ticket" form + status timeline. **Admin/Staff:** Queue with category/status filters, assignee selector, resolution comments, SLA age badge. |
| 39 | **Reports Hub & Regulatory Reports** | `FR-RPT-02, 03` | Categorized standard report cards + filter bar + `QuestPDF`/`ClosedXML` export; dedicated **Regulatory Reports** tab (`NAAC SSR`, `AICTE`, `University Export`) with pre-flight completeness check and formatted download. |
| 40 | **Audit Log Viewer** | `FR-RPT-04` | Filter bar (`user`, `entity`, `action`, `date range`, `IP`) + read-only DataTable; expandable row displays side-by-side `OldValue` vs `NewValue` JSON diff. |
| 41 | **Error Pages (`403`, `404`, `500`)** | `NFR-06, NFR-11` | Centered accessible status card with friendly explanation, copyable `traceId`, and "Return to Dashboard" link. |

---

## 7. Accessibility Rules (WCAG 2.1 AA) & Print CSS (`[Baseline: CMS-PRD-BRD-001 §13]`)

- **Contrast & Semantics:** Enforce §2 contrast ratios (including automated `FR-MST-04` custom theme validation); never convey status by colour alone.
- **Keyboard & Focus:** Visible `2 px` `--cms-primary` focus ring on every interactive control; logical DOM tab order; "Skip to main content" link as first focusable element; modals trap focus and restore focus on `Esc`/close.
- **Labels & ARIA:** Every input has an explicit `<label>`; inline errors bind via `aria-describedby`; required fields carry `*` and `aria-required="true"`; icon-only buttons require `aria-label`; images require meaningful `alt` text; data tables use `<th scope="col|row">` and `<caption>`.
- **Live Regions & Motion:** CMS Toasts and async grid updates announce via `aria-live="polite"` / `aria-live="assertive"`; respect `@media (prefers-reduced-motion: reduce)` and `@media (prefers-color-scheme: dark)`.
- **Touch & Landmarks:** Touch targets `>= 44x44 px` on mobile viewports (`360–767 px`); semantic HTML5 landmarks (`<header>`, `<nav>`, `<main>`, `<aside>`, `<footer>`).
- **Print CSS (`@media print`):** Dedicated print stylesheet strips navbar, sidebar, breadcrumbs, and interactive buttons, forces high-contrast monochrome borders, and formats browser-printed views cleanly alongside server-generated **QuestPDF** A4 documents.
