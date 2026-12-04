document.addEventListener("DOMContentLoaded", () => {
  const landingRoot = document.querySelector("[data-cms-landing='true']");
  if (!landingRoot) return;
  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

  const lerp = (a, b, t) => a + (b - a) * t;
  const clamp01 = (v) => Math.max(0, Math.min(1, v));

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
    const elStu = document.getElementById("kpiStu");
    const elAtt = document.getElementById("kpiAtt");
    const elFee = document.getElementById("kpiFee");
    const elRes = document.getElementById("kpiRes");
    if (elStu) elStu.textContent = Math.round(lerp(0, 2480, kt)).toLocaleString("en-IN");
    if (elAtt) elAtt.textContent = `${lerp(0, 86.4, kt).toFixed(1)}%`;
    if (elFee) elFee.textContent = `₹${lerp(0, 3.43, kt).toFixed(2)} Cr`;
    if (elRes) elRes.textContent = `${Math.round(lerp(0, 7, kt))} Days`;
  }

  function updateChaos(p) {
    if (!secChaos) return;
    const t = clamp01(p * 1.35);
    const inv = 1 - t;
    const unified = t > 0.72;

    const meter = document.getElementById("chaosMeter");
    const badge = document.getElementById("chaosStateBadge");
    const title = document.getElementById("chaosTitle");
    if (meter) meter.textContent = `Alignment: ${Math.round(t * 100)}%`;
    if (badge) badge.textContent = unified ? "✓ To-Be: Unified Campus ERP" : "As-Is Legacy Chaos → Scroll to Unify";
    if (title) title.textContent = unified ? "Every department aligned in one system of record" : "Scattered spreadsheets & paper registers";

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
    secStory.querySelectorAll(".cms-story-step").forEach((el, i) => el.classList.toggle("is-active", i === idx));
    secStory.querySelectorAll(".cms-s360-row").forEach((row, i) => row.classList.toggle("highlight", i === idx));

    const s = storyStates[idx];
    const set = (id, v) => { const el = document.getElementById(id); if (el) el.textContent = v; };
    set("s360Id", s.id);
    set("s360TopBadge", s.badge);
    set("s360Adm", s.adm);
    set("s360Enrol", s.enrol);
    set("s360Att", s.att);
    set("s360Exm", s.exm);
    set("s360Fee", s.fee);
  }

  let rafId = null;
  function tick() {
    rafId = null;
    updateUnfold(sectionProgress(secUnfold));
    updateChaos(sectionProgress(secChaos));
    updateStory(sectionProgress(secStory));
  }

  window.addEventListener("scroll", () => { if (!rafId) rafId = requestAnimationFrame(tick); }, { passive: true });
  window.addEventListener("resize", () => { if (!rafId) rafId = requestAnimationFrame(tick); });
  tick();
});
