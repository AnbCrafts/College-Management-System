# AcademixOne CMS — Final Theme & Landing Page Scroll Animations

> **Scope Rule:**
> - The **Day** and **Night** themes apply **globally** across the entire platform (`CMS.Web/wwwroot/css/theme.css`).
> - The **scroll animations (1, 2, and 3)** apply **strictly to the Landing Page** (`Views/Home/Index.cshtml`), each dedicated to a separate section. Dashboards and operational screens remain static and fast.

---

## 1. Day Theme CSS (`:root` — Indigo & Warm Amber)

Add this to `CMS.Web/wwwroot/css/theme.css`:

```css
:root {
  /* Light Mode (Day): Indigo & Warm Amber */
  --cms-primary: #3730A3;
  --cms-on-primary: #FFFFFF;
  --cms-primary-hover: color-mix(in srgb, var(--cms-primary) 90%, #000000);
  --cms-primary-soft: color-mix(in srgb, var(--cms-primary) 10%, transparent);
  --cms-primary-ring: color-mix(in srgb, var(--cms-primary) 22%, transparent);

  --cms-secondary: #57534E;
  --cms-accent: #D97706;
  --cms-accent-soft: color-mix(in srgb, var(--cms-accent) 12%, transparent);

  --cms-bg: #FAF9F7;
  --cms-surface: #FFFFFF;
  --cms-surface-2: #F5F3EF;
  --cms-sidebar-bg: #FFFFFF;
  --cms-border: #E7E5E4;

  --cms-text: #1C1917;
  --cms-text-muted: #78716C;

  --cms-success: #15803D;
  --cms-success-soft: color-mix(in srgb, var(--cms-success) 12%, transparent);
  --cms-warning: #B45309;
  --cms-warning-soft: color-mix(in srgb, var(--cms-warning) 13%, transparent);
  --cms-error: #DC2626;
  --cms-error-soft: color-mix(in srgb, var(--cms-error) 12%, transparent);
  --cms-info: #2563EB;
  --cms-info-soft: color-mix(in srgb, var(--cms-info) 12%, transparent);

  --cms-shadow-card: 0 1px 3px rgba(28, 25, 23, 0.05), 0 8px 24px -6px rgba(28, 25, 23, 0.06);
  --cms-shadow-elevated: 0 20px 50px -12px rgba(28, 25, 23, 0.14);
}
```

---

## 2. Night Theme CSS (`[data-theme="dark"]` — Electric Indigo & Mint)

Add this directly below `:root` in `CMS.Web/wwwroot/css/theme.css`:

```css
[data-theme="dark"] {
  /* Dark Mode (Night): Electric Indigo & Mint */
  --cms-primary: #818CF8;
  --cms-on-primary: #090B16;
  --cms-primary-hover: color-mix(in srgb, var(--cms-primary) 88%, #FFFFFF);
  --cms-primary-soft: color-mix(in srgb, var(--cms-primary) 14%, transparent);
  --cms-primary-ring: color-mix(in srgb, var(--cms-primary) 26%, transparent);

  --cms-secondary: #94A3B8;
  --cms-accent: #2DD4BF;
  --cms-accent-soft: color-mix(in srgb, var(--cms-accent) 14%, transparent);

  --cms-bg: #090B14;
  --cms-surface: #111525;
  --cms-surface-2: #181E33;
  --cms-sidebar-bg: #0E1220;
  --cms-border: #20273F;

  --cms-text: #F8FAFC;
  --cms-text-muted: #94A3B8;

  --cms-success: #34D399;
  --cms-success-soft: color-mix(in srgb, var(--cms-success) 14%, transparent);
  --cms-warning: #FBBF24;
  --cms-warning-soft: color-mix(in srgb, var(--cms-warning) 14%, transparent);
  --cms-error: #F87171;
  --cms-error-soft: color-mix(in srgb, var(--cms-error) 14%, transparent);
  --cms-info: #60A5FA;
  --cms-info-soft: color-mix(in srgb, var(--cms-info) 14%, transparent);

  --cms-shadow-card: 0 1px 3px rgba(0, 0, 0, 0.25), 0 10px 28px -8px rgba(0, 0, 0, 0.35);
  --cms-shadow-elevated: 0 24px 60px -12px rgba(0, 0, 0, 0.60);
}
```

---

## 3. Landing Page Scroll Animations (Sections 1, 2 & 3)

Each animation lives in its **own dedicated section** on the Landing Page (`data-cms-landing="true"`).

### Recommended Section Flow on the Landing Page
1. **Section 1 (Hero / Executive MIS Preview):** **Animation #2 — 3D Dashboard Unfold + Live Chart Draw**
2. **Section 2 (Why CMS / As-Is vs. To-Be):** **Animation #3 — Chaos → Unified Grid**
3. **Section 3 (Student Lifecycle / BR-02 Proof):** **Animation #1 — One Student 360 Storyline**

---

### 3A. Shared Animation CSS (Landing Page Only)

```css
/* ================= LANDING-ONLY SCROLL ANIMATIONS ================= */

/* Animation #2: 3D Dashboard Unfold */
.cms-perspective-wrap {
  perspective: 1300px;
}

.cms-unfold-card {
  box-shadow: var(--cms-shadow-elevated);
  transform-origin: center top;
  will-change: transform;
}

.cms-chart-draw-path {
  stroke-dasharray: 700;
  stroke-dashoffset: 700;
  transition: stroke-dashoffset 120ms linear;
}

/* Animation #3: Chaos -> Unified Grid */
.cms-chaos-stage {
  min-height: 760px;
}

.cms-chaos-sticky {
  position: sticky;
  top: 88px;
}

.cms-chaos-card {
  will-change: transform;
}

/* Animation #1: Student 360 Storyline */
.cms-timeline-col {
  position: relative;
  padding-left: 34px;
}

.cms-timeline-track {
  position: absolute;
  left: 11px;
  top: 12px;
  bottom: 12px;
  width: 3px;
  background: var(--cms-border);
  border-radius: 999px;
  overflow: hidden;
}

.cms-timeline-fill {
  width: 100%;
  height: 0%;
  background: linear-gradient(180deg, var(--cms-primary), var(--cms-accent));
  border-radius: 999px;
  transition: height 120ms linear;
}

.cms-story-step {
  position: relative;
  opacity: 0.55;
  transition: opacity 240ms ease, border-color 240ms ease, transform 240ms ease;
}

.cms-story-step.is-active {
  opacity: 1;
  border-color: var(--cms-primary);
  transform: translateX(4px);
}

.cms-step-node {
  position: absolute;
  left: -32px;
  top: 28px;
  width: 18px;
  height: 18px;
  border-radius: 999px;
  background: var(--cms-surface);
  border: 3px solid var(--cms-border);
  transition: border-color 200ms ease, background-color 200ms ease, transform 200ms ease;
}

.cms-story-step.is-active .cms-step-node {
  border-color: var(--cms-primary);
  background: var(--cms-accent);
  transform: scale(1.18);
}

.cms-sticky-360 {
  position: sticky;
  top: 88px;
}

.cms-s360-row {
  transition: border-color 220ms ease, background-color 220ms ease, transform 220ms ease;
}

.cms-s360-row.highlight {
  border-color: var(--cms-primary);
  background: var(--cms-primary-soft);
  transform: scale(1.015);
}

@media (prefers-reduced-motion: reduce) {
  .cms-unfold-card,
  .cms-chaos-card,
  .cms-story-step,
  .cms-s360-row {
    transform: none !important;
    transition: none !important;
  }
  .cms-chart-draw-path {
    stroke-dashoffset: 0 !important;
  }
}
```

---

### 3B. Section Markup Structure (`Views/Home/Index.cshtml`)

#### Section 1 — Animation #2: 3D Dashboard Unfold + Chart Draw
```html
<section id="section-unfold" class="cms-perspective-wrap py-12" data-anim-section="unfold">
  <div id="unfoldCard" class="cms-card cms-unfold-card p-6 sm:p-8">
    <div class="grid grid-cols-2 lg:grid-cols-4 gap-4 mb-6">
      <div class="p-4 rounded-xl border border-[var(--cms-border)] bg-[var(--cms-surface-2)]">
        <div class="text-xs text-[var(--cms-text-muted)]">Active Students</div>
        <div id="kpiStu" class="text-2xl font-bold tabular-nums mt-1">0</div>
      </div>
      <div class="p-4 rounded-xl border border-[var(--cms-border)] bg-[var(--cms-surface-2)]">
        <div class="text-xs text-[var(--cms-text-muted)]">Attendance Rate</div>
        <div id="kpiAtt" class="text-2xl font-bold tabular-nums mt-1">0%</div>
      </div>
      <div class="p-4 rounded-xl border border-[var(--cms-border)] bg-[var(--cms-surface-2)]">
        <div class="text-xs text-[var(--cms-text-muted)]">Fees Collected</div>
        <div id="kpiFee" class="text-2xl font-bold tabular-nums mt-1">₹0 Cr</div>
      </div>
      <div class="p-4 rounded-xl border border-[var(--cms-border)] bg-[var(--cms-surface-2)]">
        <div class="text-xs text-[var(--cms-text-muted)]">Result Turnaround</div>
        <div id="kpiRes" class="text-2xl font-bold tabular-nums mt-1">0 Days</div>
      </div>
    </div>

    <svg class="w-full h-48 block" viewBox="0 0 600 180" preserveAspectRatio="none" aria-label="Fee collection trend">
      <path id="unfoldLine" class="cms-chart-draw-path"
            d="M30,125 C110,95 160,40 230,52 C310,66 360,92 430,78 C500,64 535,34 575,28"
            fill="none" stroke="var(--cms-primary)" stroke-width="3.5" stroke-linecap="round" />
      <path id="unfoldLine2" class="cms-chart-draw-path"
            d="M30,138 C110,115 160,72 230,84 C310,96 360,114 430,104 C500,90 535,62 575,54"
            fill="none" stroke="var(--cms-accent)" stroke-width="2.4" stroke-dasharray="6 5" stroke-linecap="round" />
    </svg>
  </div>
</section>
```

#### Section 2 — Animation #3: Chaos → Unified Grid
```html
<section id="section-chaos" class="cms-chaos-stage py-12" data-anim-section="chaos">
  <div class="cms-chaos-sticky">
    <div class="flex flex-wrap items-center justify-between gap-3 mb-6">
      <div>
        <span id="chaosStateBadge" class="inline-flex px-3 py-1 rounded-full text-xs font-semibold bg-[var(--cms-accent-soft)] text-[var(--cms-accent)]">
          As-Is Legacy Chaos → Scroll to Unify
        </span>
        <h2 id="chaosTitle" class="text-2xl font-bold mt-2">Scattered spreadsheets &amp; paper registers</h2>
      </div>
      <span id="chaosMeter" class="text-xs font-semibold tabular-nums px-3 py-1 rounded-full bg-[var(--cms-primary-soft)] text-[var(--cms-primary)]">
        Alignment: 0%
      </span>
    </div>

    <div id="chaosGrid" class="grid grid-cols-1 md:grid-cols-3 gap-4">
      <div class="cms-card cms-chaos-card p-5" data-rx="-7" data-tx="-18" data-ty="28">
        <span class="text-xs font-semibold" data-before="Admissions" data-after="✓ FR-ADM-05">Admissions</span>
        <h3 class="font-semibold mt-2" data-before="2–3 Weeks for Merit List" data-after="Merit Lists in Minutes">2–3 Weeks for Merit List</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1" data-before="Manual paper forms & Excel sorting errors." data-after="Automated merit ranking & 1-click enrolment.">Manual paper forms &amp; Excel sorting errors.</p>
      </div>
      <div class="cms-card cms-chaos-card p-5" data-rx="6" data-tx="12" data-ty="-16">
        <span class="text-xs font-semibold" data-before="SIS Records" data-after="✓ BR-02">SIS Records</span>
        <h3 class="font-semibold mt-2" data-before="Duplicated Department Files" data-after="Single Student 360">Duplicated Department Files</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1" data-before="No unified student view across offices." data-after="0 duplicates — one record reused everywhere.">No unified student view across offices.</p>
      </div>
      <div class="cms-card cms-chaos-card p-5" data-rx="-5" data-tx="22" data-ty="22">
        <span class="text-xs font-semibold" data-before="Attendance" data-after="✓ BO-04">Attendance</span>
        <h3 class="font-semibold mt-2" data-before="Late Monthly Shortage Alerts" data-after="Real-Time &lt;75% Alerts">Late Monthly Shortage Alerts</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1" data-before="Paper registers consolidated weeks later." data-after="Period marking in <60s with instant SMS.">Paper registers consolidated weeks later.</p>
      </div>
      <div class="cms-card cms-chaos-card p-5" data-rx="8" data-tx="-14" data-ty="18">
        <span class="text-xs font-semibold" data-before="Examinations" data-after="✓ BO-02">Examinations</span>
        <h3 class="font-semibold mt-2" data-before="4–6 Weeks Result Delay" data-after="Results in &le; 7 Days">4–6 Weeks Result Delay</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1" data-before="Manual grade calculation mistakes." data-after="Automated CBCS SGPA/CGPA & moderation.">Manual grade calculation mistakes.</p>
      </div>
      <div class="cms-card cms-chaos-card p-5" data-rx="-6" data-tx="10" data-ty="30">
        <span class="text-xs font-semibold" data-before="Fee Counter" data-after="✓ BO-03">Fee Counter</span>
        <h3 class="font-semibold mt-2" data-before="Manual Ledgers & Leakage" data-after="Instant UPI & Tally Sync">Manual Ledgers &amp; Leakage</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1" data-before="Slow bank challan reconciliation." data-after="95% on-time collection & QuestPDF receipts.">Slow bank challan reconciliation.</p>
      </div>
      <div class="cms-card cms-chaos-card p-5" data-rx="5" data-tx="-16" data-ty="14">
        <span class="text-xs font-semibold" data-before="Audits" data-after="✓ BO-06">Audits</span>
        <h3 class="font-semibold mt-2" data-before="Weeks of NAAC Compilation" data-after="Reports in &lt; 1 Day">Weeks of NAAC Compilation</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1" data-before="Ad-hoc WhatsApp & spreadsheet hunts." data-after="1-click NAAC, AICTE & University exports.">Ad-hoc WhatsApp &amp; spreadsheet hunts.</p>
      </div>
    </div>
  </div>
</section>
```

#### Section 3 — Animation #1: One Student 360 Storyline
```html
<section id="section-story" class="py-12" data-anim-section="story">
  <div class="grid grid-cols-1 lg:grid-cols-12 gap-8 items-start">
    <div id="storyTimeline" class="lg:col-span-6 cms-timeline-col space-y-6">
      <div class="cms-timeline-track"><div id="storyLineFill" class="cms-timeline-fill"></div></div>

      <div class="cms-card cms-story-step is-active p-6" data-step="0">
        <span class="cms-step-node"></span>
        <div class="text-xs font-semibold text-[var(--cms-primary)]">Step 1 · FR-ADM-01</div>
        <h3 class="font-semibold text-lg mt-1">Online Application Submitted</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1">Applicant receives canonical ID <code>APP-2026-0842</code>.</p>
      </div>

      <div class="cms-card cms-story-step p-6" data-step="1">
        <span class="cms-step-node"></span>
        <div class="text-xs font-semibold text-[var(--cms-accent)]">Step 2 · FR-ADM-05</div>
        <h3 class="font-semibold text-lg mt-1">Merit Listed &amp; Auto-Enrolled</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1">Registrar confirms admission and generates <code>26CSE0014</code>.</p>
      </div>

      <div class="cms-card cms-story-step p-6" data-step="2">
        <span class="cms-step-node"></span>
        <div class="text-xs font-semibold text-[var(--cms-success)]">Step 3 · FR-ATT-01</div>
        <h3 class="font-semibold text-lg mt-1">Period Attendance Captured</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1">Faculty mark CS101 attendance in under 60 seconds.</p>
      </div>

      <div class="cms-card cms-story-step p-6" data-step="3">
        <span class="cms-step-node"></span>
        <div class="text-xs font-semibold text-[var(--cms-info)]">Step 4 · FR-EXM-06</div>
        <h3 class="font-semibold text-lg mt-1">CBCS Results Published</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1">Automated 10-point SGPA/CGPA grading within 7 days.</p>
      </div>

      <div class="cms-card cms-story-step p-6" data-step="4">
        <span class="cms-step-node"></span>
        <div class="text-xs font-semibold text-[var(--cms-success)]">Step 5 · FR-FEE-03</div>
        <h3 class="font-semibold text-lg mt-1">Online Fee Paid &amp; Receipt Issued</h3>
        <p class="text-sm text-[var(--cms-text-muted)] mt-1">Instant QuestPDF receipt reconciled for Tally.</p>
      </div>
    </div>

    <div class="lg:col-span-6 cms-card cms-sticky-360 p-6 space-y-3">
      <div class="flex justify-between items-start mb-2">
        <div>
          <div id="s360Id" class="cms-mono text-xs font-semibold text-[var(--cms-primary)]">APP-2026-0842</div>
          <h3 class="text-xl font-bold">Ananya Deshmukh</h3>
          <div class="text-xs text-[var(--cms-text-muted)]">B.Tech CSE · Sem 1-A</div>
        </div>
        <span id="s360TopBadge" class="text-xs font-semibold px-2.5 py-1 rounded-full bg-[var(--cms-primary-soft)] text-[var(--cms-primary)]">
          Application Submitted
        </span>
      </div>

      <div class="cms-s360-row highlight flex justify-between p-3 rounded-lg border border-[var(--cms-border)] bg-[var(--cms-surface-2)]" data-row="0">
        <span class="text-sm text-[var(--cms-text-muted)]">Admission Scrutiny</span>
        <strong id="s360Adm" class="text-sm">Documents Verified</strong>
      </div>
      <div class="cms-s360-row flex justify-between p-3 rounded-lg border border-[var(--cms-border)] bg-[var(--cms-surface-2)]" data-row="1">
        <span class="text-sm text-[var(--cms-text-muted)]">Enrolment Record</span>
        <strong id="s360Enrol" class="cms-mono text-sm">Pending Confirmation</strong>
      </div>
      <div class="cms-s360-row flex justify-between p-3 rounded-lg border border-[var(--cms-border)] bg-[var(--cms-surface-2)]" data-row="2">
        <span class="text-sm text-[var(--cms-text-muted)]">Odd Sem Attendance</span>
        <strong id="s360Att" class="tabular-nums text-sm">—</strong>
      </div>
      <div class="cms-s360-row flex justify-between p-3 rounded-lg border border-[var(--cms-border)] bg-[var(--cms-surface-2)]" data-row="3">
        <span class="text-sm text-[var(--cms-text-muted)]">CBCS Result Status</span>
        <strong id="s360Exm" class="tabular-nums text-sm">—</strong>
      </div>
      <div class="cms-s360-row flex justify-between p-3 rounded-lg border border-[var(--cms-border)] bg-[var(--cms-surface-2)]" data-row="4">
        <span class="text-sm text-[var(--cms-text-muted)]">Semester Fee Ledger</span>
        <strong id="s360Fee" class="tabular-nums text-sm">₹1,25,000.00 Due</strong>
      </div>
    </div>
  </div>
</section>
```

---

### 3C. Landing Page Scroll Controller JavaScript (Runs Only When `[data-cms-landing="true"]` Exists)

```javascript
document.addEventListener("DOMContentLoaded", () => {
  const landingRoot = document.querySelector("[data-cms-landing='true']");
  if (!landingRoot) return;
  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

  const lerp = (a, b, t) => a + (b - a) * t;
  const clamp01 = (v) => Math.max(0, Math.min(1, v));

  // Computes normalized 0..1 progress as each section scrolls through the viewport
  function sectionProgress(el) {
    if (!el) return 0;
    const rect = el.getBoundingClientRect();
    const total = Math.max(1, el.offsetHeight - window.innerHeight * 0.45);
    const passed = window.innerHeight * 0.65 - rect.top;
    return clamp01(passed / total);
  }

  const secUnfold = document.getElementById("section-unfold");
  const secChaos = document.getElementById("section-chaos");
  const secStory = document.getElementById("section-story");

  const storyStates = [
    { id: "APP-2026-0842", badge: "Application Submitted", adm: "Documents Verified", enrol: "Pending Confirmation", att: "—", exm: "—", fee: "₹1,25,000.00 Due" },
    { id: "26CSE0014", badge: "Admitted · CSE", adm: "Merit Rank #18", enrol: "26CSE0014 (Active)", att: "—", exm: "—", fee: "₹1,25,000.00 Due" },
    { id: "26CSE0014", badge: "Attending Classes", adm: "Merit Rank #18", enrol: "26CSE0014 (Active)", att: "92.5% (Eligible)", exm: "—", fee: "₹1,25,000.00 Due" },
    { id: "26CSE0014", badge: "Result Published", adm: "Merit Rank #18", enrol: "26CSE0014 (Active)", att: "92.5% (Eligible)", exm: "SGPA 8.85 · Pass", fee: "₹1,25,000.00 Due" },
    { id: "26CSE0014", badge: "All Cleared", adm: "Merit Rank #18", enrol: "26CSE0014 (Active)", att: "92.5% (Eligible)", exm: "SGPA 8.85 · Pass", fee: "₹0.00 (Paid)" }
  ];

  function updateUnfold(p) {
    const card = document.getElementById("unfoldCard");
    if (!card) return;
    const t = clamp01(p * 1.25);
    card.style.transform = `rotateX(${lerp(14, 0, t).toFixed(2)}deg) scale(${lerp(0.91, 1, t).toFixed(3)})`;

    const offset = lerp(700, 0, clamp01(p * 1.35)).toFixed(1);
    const l1 = document.getElementById("unfoldLine");
    const l2 = document.getElementById("unfoldLine2");
    if (l1) l1.style.strokeDashoffset = offset;
    if (l2) l2.style.strokeDashoffset = offset;

    const kt = clamp01(p * 1.3);
    document.getElementById("kpiStu").textContent = Math.round(lerp(0, 2480, kt)).toLocaleString("en-IN");
    document.getElementById("kpiAtt").textContent = `${lerp(0, 86.4, kt).toFixed(1)}%`;
    document.getElementById("kpiFee").textContent = `₹${lerp(0, 3.43, kt).toFixed(2)} Cr`;
    document.getElementById("kpiRes").textContent = `${Math.round(lerp(0, 7, kt))} Days`;
  }

  function updateChaos(p) {
    if (!secChaos) return;
    const t = clamp01(p * 1.35);
    const inv = 1 - t;
    const unified = t > 0.72;

    document.getElementById("chaosMeter").textContent = `Alignment: ${Math.round(t * 100)}%`;
    document.getElementById("chaosStateBadge").textContent = unified
      ? "✓ To-Be: Unified Campus ERP"
      : "As-Is Legacy Chaos → Scroll to Unify";
    document.getElementById("chaosTitle").textContent = unified
      ? "Every department aligned in one system of record"
      : "Scattered spreadsheets & paper registers";

    secChaos.querySelectorAll(".cms-chaos-card").forEach((card) => {
      const rx = parseFloat(card.dataset.rx || "0") * inv;
      const tx = parseFloat(card.dataset.tx || "0") * inv;
      const ty = parseFloat(card.dataset.ty || "0") * inv;
      card.style.transform = `translate3d(${tx.toFixed(1)}px, ${ty.toFixed(1)}px, 0) rotate(${rx.toFixed(2)}deg)`;

      card.querySelectorAll("[data-before][data-after]").forEach((el) => {
        el.textContent = unified ? el.dataset.after : el.dataset.before;
      });
    });
  }

  function updateStory(p) {
    if (!secStory) return;
    const fill = document.getElementById("storyLineFill");
    if (fill) fill.style.height = `${(p * 100).toFixed(1)}%`;

    const idx = Math.min(4, Math.floor(p * 4.99));
    secStory.querySelectorAll(".cms-story-step").forEach((el, i) => {
      el.classList.toggle("is-active", i === idx);
    });
    secStory.querySelectorAll(".cms-s360-row").forEach((row, i) => {
      row.classList.toggle("highlight", i === idx);
    });

    const s = storyStates[idx];
    document.getElementById("s360Id").textContent = s.id;
    document.getElementById("s360TopBadge").textContent = s.badge;
    document.getElementById("s360Adm").textContent = s.adm;
    document.getElementById("s360Enrol").textContent = s.enrol;
    document.getElementById("s360Att").textContent = s.att;
    document.getElementById("s360Exm").textContent = s.exm;
    document.getElementById("s360Fee").textContent = s.fee;
  }

  let rafId = null;
  function tick() {
    rafId = null;
    updateUnfold(sectionProgress(secUnfold));
    updateChaos(sectionProgress(secChaos));
    updateStory(sectionProgress(secStory));
  }

  window.addEventListener("scroll", () => {
    if (!rafId) rafId = requestAnimationFrame(tick);
  }, { passive: true });
  window.addEventListener("resize", () => {
    if (!rafId) rafId = requestAnimationFrame(tick);
  });

  tick();
});
```
