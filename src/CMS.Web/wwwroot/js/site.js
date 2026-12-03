document.addEventListener("DOMContentLoaded", () => {
  const sidebarToggle = document.getElementById("cms-sidebar-toggle");
  const sidebar = document.getElementById("cms-sidebar");
  if (sidebarToggle && sidebar) {
    sidebarToggle.addEventListener("click", () => {
      sidebar.classList.toggle("hidden");
    });
  }

  const themeToggle = document.getElementById("cms-theme-toggle");
  const root = document.documentElement;
  const dayNightHost = document.querySelector("[data-cms-daynight='true']");

  const applySavedStaticTheme = () => {
    const savedTheme = localStorage.getItem("cms-theme");
    if (savedTheme === "dark") {
      root.setAttribute("data-theme", "dark");
    } else {
      root.removeAttribute("data-theme");
    }
  };

  if (!dayNightHost) {
    applySavedStaticTheme();
  }

  if (themeToggle) {
    themeToggle.addEventListener("click", () => {
      const next = root.getAttribute("data-theme") === "dark" ? "light" : "dark";
      if (next === "dark") {
        root.setAttribute("data-theme", "dark");
      } else {
        root.removeAttribute("data-theme");
      }
      localStorage.setItem("cms-theme", next);
      if (dayNightHost) {
        localStorage.setItem("cms-daynight-lock", next);
        window.dispatchEvent(new CustomEvent("cms:daynight-refresh"));
      }
    });
  }

  if (dayNightHost) {
    initDayNightScroll(root, dayNightHost);
  }

  document.querySelectorAll("[data-auto-dismiss]").forEach((el) => {
    const ms = parseInt(el.getAttribute("data-auto-dismiss") || "4000", 10);
    setTimeout(() => el.remove(), ms);
  });
});

function initDayNightScroll(root, host) {
  const STOPS = [
    {
      t: 0.0,
      label: "Morning · Day",
      bg: "#FAF9F7", surface: "#FFFFFF", surface2: "#F5F3EF",
      border: "#E7E5E4", text: "#1C1917", textMuted: "#78716C",
      primary: "#3730A3", onPrimary: "#FFFFFF", accent: "#D97706",
      success: "#15803D", warning: "#B45309", error: "#DC2626", info: "#2563EB",
      glow1: [217, 119, 6, 0.11], glow2: [55, 48, 163, 0.07],
      sunOp: 1, moonOp: 0, starOp: 0
    },
    {
      t: 0.36,
      label: "Afternoon · Golden Hour",
      bg: "#F3ECE2", surface: "#FDFBF7", surface2: "#ECE3D5",
      border: "#DDD3C5", text: "#1E1916", textMuted: "#6F645B",
      primary: "#4338CA", onPrimary: "#FFFFFF", accent: "#EA580C",
      success: "#15803D", warning: "#B45309", error: "#DC2626", info: "#2563EB",
      glow1: [234, 88, 12, 0.17], glow2: [99, 102, 241, 0.09],
      sunOp: 0.85, moonOp: 0, starOp: 0
    },
    {
      t: 0.64,
      label: "Evening · Twilight Dusk",
      bg: "#1D1934", surface: "#272244", surface2: "#312B54",
      border: "#3E3766", text: "#F5F3FF", textMuted: "#BCB5DC",
      primary: "#818CF8", onPrimary: "#0D0B1A", accent: "#F59E0B",
      success: "#34D399", warning: "#FBBF24", error: "#F87171", info: "#60A5FA",
      glow1: [168, 85, 247, 0.16], glow2: [245, 158, 11, 0.10],
      sunOp: 0.12, moonOp: 0.55, starOp: 0.45
    },
    {
      t: 1.0,
      label: "Midnight · Night",
      bg: "#090B14", surface: "#111525", surface2: "#181E33",
      border: "#20273F", text: "#F8FAFC", textMuted: "#94A3B8",
      primary: "#818CF8", onPrimary: "#090B16", accent: "#2DD4BF",
      success: "#34D399", warning: "#FBBF24", error: "#F87171", info: "#60A5FA",
      glow1: [45, 212, 191, 0.12], glow2: [129, 140, 248, 0.13],
      sunOp: 0, moonOp: 1, starOp: 1
    }
  ];

  const vars = [
    "--cms-bg", "--cms-surface", "--cms-surface-2", "--cms-border",
    "--cms-text", "--cms-text-muted", "--cms-primary", "--cms-on-primary",
    "--cms-accent", "--cms-success", "--cms-warning", "--cms-error", "--cms-info",
    "--cms-sky-glow-1", "--cms-sky-glow-2", "--cms-sun-opacity",
    "--cms-moon-opacity", "--cms-star-opacity"
  ];

  const hexToRgb = (hex) => {
    const n = parseInt(hex.slice(1), 16);
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
  };
  const lerp = (a, b, t) => a + (b - a) * t;
  const lerpHex = (a, b, t) => {
    const [r1, g1, b1] = hexToRgb(a);
    const [r2, g2, b2] = hexToRgb(b);
    const r = Math.round(lerp(r1, r2, t));
    const g = Math.round(lerp(g1, g2, t));
    const bl = Math.round(lerp(b1, b2, t));
    return `#${((1 << 24) + (r << 16) + (g << 8) + bl).toString(16).slice(1)}`;
  };
  const smoothstep = (e0, e1, x) => {
    const u = Math.max(0, Math.min(1, (x - e0) / (e1 - e0)));
    return u * u * (3 - 2 * u);
  };

  const phaseEl = document.getElementById("cms-phase-label");
  const sunOrb = document.getElementById("cms-sun-orb");
  const moonOrb = document.getElementById("cms-moon-orb");
  const modeButtons = host.querySelectorAll("[data-daynight-mode]");
  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  let rafId = null;

  const getMode = () => localStorage.getItem("cms-daynight-lock") || "auto";

  const applyProgress = (p) => {
    p = Math.max(0, Math.min(1, p));
    let s0 = STOPS[0];
    let s1 = STOPS[STOPS.length - 1];
    for (let i = 0; i < STOPS.length - 1; i++) {
      if (p >= STOPS[i].t && p <= STOPS[i + 1].t) {
        s0 = STOPS[i];
        s1 = STOPS[i + 1];
        break;
      }
    }

    const span = Math.max(0.0001, s1.t - s0.t);
    const localT = (p - s0.t) / span;
    const isDusk = s0.t === 0.36;
    const bgT = isDusk ? smoothstep(0.25, 0.75, localT) : localT;
    const textT = isDusk ? (localT < 0.48 ? 0 : 1) : localT;

    root.style.setProperty("--cms-bg", lerpHex(s0.bg, s1.bg, bgT));
    root.style.setProperty("--cms-surface", lerpHex(s0.surface, s1.surface, bgT));
    root.style.setProperty("--cms-surface-2", lerpHex(s0.surface2, s1.surface2, bgT));
    root.style.setProperty("--cms-border", lerpHex(s0.border, s1.border, bgT));
    root.style.setProperty("--cms-text", lerpHex(s0.text, s1.text, textT));
    root.style.setProperty("--cms-text-muted", lerpHex(s0.textMuted, s1.textMuted, textT));
    root.style.setProperty("--cms-primary", lerpHex(s0.primary, s1.primary, bgT));
    root.style.setProperty("--cms-on-primary", lerpHex(s0.onPrimary, s1.onPrimary, textT));
    root.style.setProperty("--cms-accent", lerpHex(s0.accent, s1.accent, localT));
    root.style.setProperty("--cms-success", lerpHex(s0.success, s1.success, textT));
    root.style.setProperty("--cms-warning", lerpHex(s0.warning, s1.warning, textT));
    root.style.setProperty("--cms-error", lerpHex(s0.error, s1.error, textT));
    root.style.setProperty("--cms-info", lerpHex(s0.info, s1.info, textT));

    const g1 = s0.glow1.map((v, i) => (i < 3 ? Math.round(lerp(v, s1.glow1[i], localT)) : lerp(v, s1.glow1[i], localT).toFixed(3)));
    const g2 = s0.glow2.map((v, i) => (i < 3 ? Math.round(lerp(v, s1.glow2[i], localT)) : lerp(v, s1.glow2[i], localT).toFixed(3)));
    root.style.setProperty("--cms-sky-glow-1", `rgba(${g1[0]}, ${g1[1]}, ${g1[2]}, ${g1[3]})`);
    root.style.setProperty("--cms-sky-glow-2", `rgba(${g2[0]}, ${g2[1]}, ${g2[2]}, ${g2[3]})`);
    root.style.setProperty("--cms-sun-opacity", lerp(s0.sunOp, s1.sunOp, localT).toFixed(2));
    root.style.setProperty("--cms-moon-opacity", lerp(s0.moonOp, s1.moonOp, localT).toFixed(2));
    root.style.setProperty("--cms-star-opacity", lerp(s0.starOp, s1.starOp, localT).toFixed(2));

    if (!reducedMotion) {
      if (sunOrb) sunOrb.style.transform = `translate3d(${(-p * 90).toFixed(1)}px, ${(p * 180).toFixed(1)}px, 0)`;
      if (moonOrb) moonOrb.style.transform = `translate3d(${((1 - p) * 60).toFixed(1)}px, ${((1 - p) * 140).toFixed(1)}px, 0)`;
    }

    if (phaseEl) {
      const mode = getMode();
      if (mode !== "auto") {
        phaseEl.textContent = mode === "light" ? "Locked · Day" : "Locked · Night";
      } else {
        phaseEl.textContent = p < 0.24 ? STOPS[0].label : p < 0.50 ? STOPS[1].label : p < 0.78 ? STOPS[2].label : STOPS[3].label;
      }
    }
  };

  const render = () => {
    rafId = null;
    const mode = getMode();
    modeButtons.forEach((b) => {
      const active = b.getAttribute("data-daynight-mode") === mode;
      b.classList.toggle("bg-[var(--cms-primary)]", active);
      b.classList.toggle("text-[var(--cms-on-primary)]", active);
    });

    if (mode === "light") {
      vars.forEach((v) => root.style.removeProperty(v));
      root.removeAttribute("data-theme");
      applyProgress(0);
      return;
    }
    if (mode === "dark") {
      vars.forEach((v) => root.style.removeProperty(v));
      root.setAttribute("data-theme", "dark");
      applyProgress(1);
      return;
    }

    const maxScroll = Math.max(1, document.documentElement.scrollHeight - window.innerHeight);
    const progress = Math.max(0, Math.min(1, window.scrollY / maxScroll));
    applyProgress(progress);
  };

  modeButtons.forEach((btn) => {
    btn.addEventListener("click", () => {
      const m = btn.getAttribute("data-daynight-mode") || "auto";
      if (m === "auto") {
        localStorage.removeItem("cms-daynight-lock");
      } else {
        localStorage.setItem("cms-daynight-lock", m);
        localStorage.setItem("cms-theme", m);
      }
      render();
    });
  });

  window.addEventListener("scroll", () => {
    if (!rafId) rafId = requestAnimationFrame(render);
  }, { passive: true });
  window.addEventListener("resize", () => {
    if (!rafId) rafId = requestAnimationFrame(render);
  });
  window.addEventListener("cms:daynight-refresh", render);

  render();
}

window.CmsAjax = (() => {
  const getToken = (scope) => {
    const el = (scope || document).querySelector('input[name="__RequestVerificationToken"]');
    return el ? el.value : "";
  };

  const escapeHtml = (v) =>
    String(v ?? "")
      .replaceAll("&", "&amp;")
      .replaceAll("<", "&lt;")
      .replaceAll(">", "&gt;")
      .replaceAll('"', "&quot;")
      .replaceAll("'", "&#39;");

  const debounce = (fn, ms = 300) => {
    let t;
    return (...args) => {
      clearTimeout(t);
      t = setTimeout(() => fn(...args), ms);
    };
  };

  const toast = (message, isError = false) => {
    const container = document.getElementById("cms-toast-container");
    if (!container) return;
    const div = document.createElement("div");
    div.setAttribute("role", isError ? "alert" : "status");
    div.className = `cms-toast flex items-start gap-2 px-4 py-3 rounded-lg border ${
      isError ? "border-[var(--cms-error)]" : "border-[var(--cms-success)]"
    } bg-[var(--cms-surface)] text-sm shadow-md`;
    div.innerHTML = `<span class="font-semibold ${
      isError ? "text-[var(--cms-error)]" : "text-[var(--cms-success)]"
    }">${isError ? "Error:" : "Success:"}</span><span class="flex-1">${escapeHtml(message)}</span><button type="button" class="text-xs text-[var(--cms-text-muted)]">&times;</button>`;
    div.querySelector("button").addEventListener("click", () => div.remove());
    container.appendChild(div);
    if (!isError) setTimeout(() => div.remove(), 4000);
  };

  const getJson = async (url) => {
    const res = await fetch(url, { headers: { "X-Requested-With": "XMLHttpRequest" } });
    if (!res.ok) throw new Error(`Request failed (${res.status})`);
    return res.json();
  };

  const postJson = async (url, body, scope) => {
    const token = getToken(scope);
    const res = await fetch(url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Requested-With": "XMLHttpRequest",
        ...(token ? { RequestVerificationToken: token } : {})
      },
      body: JSON.stringify(body ?? {})
    });
    if (!res.ok) throw new Error(`Request failed (${res.status})`);
    return res.json();
  };

  return { getJson, postJson, toast, escapeHtml, debounce };
})();

document.addEventListener("DOMContentLoaded", () => {
  const wrapper = document.getElementById("cms-notif-wrapper");
  const bell = document.getElementById("cms-notif-bell");
  const badge = document.getElementById("cms-notif-badge");
  const panel = document.getElementById("cms-notif-panel");
  const list = document.getElementById("cms-notif-list");
  if (!wrapper || !bell || !badge || !panel || !list) return;

  const renderNotifications = (items) => {
    const unread = items.filter((n) => !n.readOn).length;
    badge.textContent = unread > 9 ? "9+" : String(unread);
    badge.classList.toggle("hidden", unread === 0);

    if (items.length === 0) {
      list.innerHTML = '<div class="p-3 text-xs text-[var(--cms-text-muted)]">No notifications yet.</div>';
      return;
    }

    list.innerHTML = items.slice(0, 8).map((n) => `
      <div class="p-3 flex items-start justify-between gap-2 ${n.readOn ? "opacity-65" : ""}" data-notif-id="${n.notificationId}">
        <div class="min-w-0">
          <div class="text-xs font-medium truncate">${window.CmsAjax.escapeHtml(n.subject || "Notification")}</div>
          <div class="text-[11px] text-[var(--cms-text-muted)] line-clamp-2">${window.CmsAjax.escapeHtml(n.body || "")}</div>
        </div>
        ${n.readOn ? "" : `<button type="button" data-mark-read="${n.notificationId}" class="shrink-0 text-[11px] font-medium text-[var(--cms-primary)] hover:underline">Mark read</button>`}
      </div>
    `).join("");

    list.querySelectorAll("[data-mark-read]").forEach((btn) => {
      btn.addEventListener("click", async (e) => {
        e.stopPropagation();
        const id = Number(btn.getAttribute("data-mark-read"));
        try {
          await window.CmsAjax.postJson(`/Communication/Notices/MarkReadJson?id=${id}`, {}, wrapper);
          await refreshNotifications();
        } catch (err) {
          window.CmsAjax.toast(err.message, true);
        }
      });
    });
  };

  const refreshNotifications = async () => {
    try {
      const items = await window.CmsAjax.getJson("/Communication/Notices/NotificationsJson");
      if (Array.isArray(items)) renderNotifications(items);
    } catch {
      /* silent background poll failure */
    }
  };

  bell.addEventListener("click", (e) => {
    e.stopPropagation();
    panel.classList.toggle("hidden");
    if (!panel.classList.contains("hidden")) refreshNotifications();
  });

  document.addEventListener("click", (e) => {
    if (!wrapper.contains(e.target)) panel.classList.add("hidden");
  });

  refreshNotifications();
  setInterval(refreshNotifications, 60000);

  document.querySelectorAll("form.cms-ajax-mark-read").forEach((form) => {
    form.addEventListener("submit", async (e) => {
      e.preventDefault();
      const id = form.getAttribute("data-notif-id");
      try {
        await window.CmsAjax.postJson(`/Communication/Notices/MarkReadJson?id=${id}`, {}, form);
        const row = form.closest("div.flex") || form.parentElement;
        form.remove();
        if (row) row.classList.add("opacity-65");
        await refreshNotifications();
      } catch (err) {
        window.CmsAjax.toast(err.message, true);
      }
    });
  });

  const initAjaxFilters = () => {
    const main = document.querySelector("main[role='main']");
    if (!main) return;

    let activeController = null;

    const loadUrl = async (url, focusName, selStart, selEnd) => {
      if (activeController) activeController.abort();
      activeController = new AbortController();
      main.style.opacity = "0.65";
      try {
        const res = await fetch(url, {
          headers: { "X-Requested-With": "XMLHttpRequest" },
          signal: activeController.signal
        });
        if (!res.ok) throw new Error(`Filter failed (${res.status})`);
        const html = await res.text();
        const doc = new DOMParser().parseFromString(html, "text/html");
        const nextMain = doc.querySelector("main[role='main']");
        if (!nextMain) {
          window.location.assign(url);
          return;
        }
        main.innerHTML = nextMain.innerHTML;
        if (doc.title) document.title = doc.title;
        window.history.replaceState({}, "", url);

        if (focusName) {
          const restored = main.querySelector(`[name="${CSS.escape(focusName)}"]`);
          if (restored) {
            restored.focus({ preventScroll: true });
            if (typeof selStart === "number" && typeof restored.setSelectionRange === "function") {
              try { restored.setSelectionRange(selStart, selEnd ?? selStart); } catch { /* ignore */ }
            }
          }
        }
        bindMain();
        window.dispatchEvent(new CustomEvent("cms:ajax-updated"));
      } catch (err) {
        if (err.name !== "AbortError") window.CmsAjax.toast(err.message, true);
      } finally {
        main.style.opacity = "";
      }
    };

    const submitFormAjax = (form, activeEl) => {
      const action = form.getAttribute("action") || window.location.pathname;
      const params = new URLSearchParams(new FormData(form));
      const url = `${action.split("?")[0]}?${params.toString()}`;
      const focusName = activeEl?.getAttribute("name") || null;
      const selStart = activeEl && "selectionStart" in activeEl ? activeEl.selectionStart : null;
      const selEnd = activeEl && "selectionEnd" in activeEl ? activeEl.selectionEnd : null;
      loadUrl(url, focusName, selStart, selEnd);
    };

    const bindMain = () => {
      main.querySelectorAll("form[data-ajax-filter]").forEach((form) => {
        if (form.dataset.ajaxBound === "true") return;
        form.dataset.ajaxBound = "true";

        const debouncedSubmit = window.CmsAjax.debounce((el) => submitFormAjax(form, el), 320);

        form.addEventListener("submit", (e) => {
          e.preventDefault();
          submitFormAjax(form, document.activeElement);
        });

        form.querySelectorAll("input, select").forEach((el) => {
          if (el.dataset.ajaxSkip === "true") return;
          if (el.tagName === "SELECT" || el.type === "checkbox" || el.type === "radio" || el.type === "date") {
            el.addEventListener("change", () => submitFormAjax(form, el));
          } else if (el.type !== "hidden" && el.type !== "submit" && el.type !== "button") {
            el.addEventListener("input", () => debouncedSubmit(el));
          }
        });
      });

      if (main.querySelector("form[data-ajax-filter]")) {
        main.querySelectorAll("a[href*='page=']").forEach((a) => {
          if (a.dataset.ajaxBound === "true") return;
          a.dataset.ajaxBound = "true";
          a.addEventListener("click", (e) => {
            e.preventDefault();
            loadUrl(a.href, null, null, null);
          });
        });
      }
    };

    bindMain();
  };

  initAjaxFilters();
});
