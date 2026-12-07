/* ==========================================================================
   PushpinTearFooter — Vanilla ES Module Port for AcademixOne CMS
   Torn-poster footer with glossy pushpin, jagged fibre rim, curled flaps,
   live IST clock, copy-email toast, newsletter pill, and click-to-re-pin.
   ========================================================================== */

const RIDGE_N = 84;
const START = 1.06;
const FLAPS = 6;

const clamp01 = (v) => (Number.isFinite(v) ? (v < 0 ? 0 : v > 1 ? 1 : v) : 0);

function rng(seed) {
  let a = (Number.isFinite(seed) ? Math.floor(seed) : 0) >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const XS = (() => {
  const r = rng(911);
  const out = [];
  for (let i = 0; i < RIDGE_N; i++) {
    const u = i / (RIDGE_N - 1);
    const j = i > 0 && i < RIDGE_N - 1 ? (r() - 0.5) * (0.8 / RIDGE_N) : 0;
    out.push(-0.02 + u * 1.04 + j);
  }
  return out;
})();

function ridgeFloor(x) {
  const d = Math.abs(x - 0.5);
  if (d < 0.13) return 0.39;
  if (d < 0.25) return 0.43;
  return 0.5;
}

function makeTear(seed, n = RIDGE_N) {
  const r = rng(seed);
  const ph = [r() * 6.283, r() * 6.283, r() * 6.283];
  const ys = [];
  const rim = [];
  const lag = [];
  for (let i = 0; i < n; i++) {
    const x = XS[Math.min(i, XS.length - 1)];
    const d = Math.min(1, Math.abs(x - 0.5) * 2);
    const base = 0.43 + 0.3 * Math.pow(d, 1.35);
    const wander = (0.022 * Math.sin(x * 7 + ph[0]) + 0.016 * Math.sin(x * 13 + ph[1]) + 0.01 * Math.sin(x * 29 + ph[2])) * (0.45 + 0.55 * d);
    const spike = r() < 0.16 ? 2.3 : 1;
    const jag = (r() - 0.5) * 0.022 * spike;
    ys.push(Math.min(0.8, Math.max(ridgeFloor(x), base + wander + jag)));
    rim.push(1.2 + r() * 3.6);
    lag.push(Math.min(0.48, d * 0.4 + 0.04 + 0.03 * Math.sin(x * 23 + ph[1]) + r() * 0.012));
  }
  const slots = [0.05, 0.19, 0.33, 0.67, 0.81, 0.95];
  const up = r() < 0.5 ? [2, 4] : [1, 3];
  const flaps = slots.map((slot, k) => {
    const x = slot + (r() - 0.5) * 0.05;
    const span = 3 + Math.floor(r() * 5);
    const at = Math.max(0, Math.min(n - 1 - span, Math.round(x * (n - 1))));
    const dir = up.includes(k) ? -1 : 1;
    const outer = k === 0 || k === slots.length - 1;
    const len = dir < 0 ? 0.022 + r() * 0.022 : outer ? 0.085 + r() * 0.04 : 0.045 + r() * 0.05;
    return { at, span, len, skew: (r() - 0.5) * 1.1, dir, jag: [r() - 0.5, r() - 0.5, r() - 0.5, r() - 0.5] };
  });
  return { ys, rim, lag, flaps };
}

function easeTear(t) {
  const x = clamp01(t);
  if (x === 0 || x === 1) return x;
  const c1 = 0.9;
  return 1 + (c1 + 1) * Math.pow(x - 1, 3) + c1 * Math.pow(x - 1, 2);
}

const easeInOut = (t) => {
  const x = clamp01(t);
  return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
};

const introYs = (tear, t) => tear.ys.map((y, i) => START + (y - START) * easeTear((t - tear.lag[i]) / 0.5));
const morphYs = (from, to, t) => to.ys.map((y, i) => {
  const a = from[i] ?? y;
  return a + (y - a) * easeInOut((t - to.lag[i] * 0.6) / 0.6);
});
const flapOpen = (tear, f, t) => easeTear((t - tear.lag[f.at] - 0.18) / 0.32);

function flapPoly(ys, f, W, H, open) {
  const b = Math.min(ys.length - 1, f.at + f.span);
  const top = [];
  for (let k = f.at; k <= b; k++) top.push([XS[k] * W, ys[k] * H]);
  const A = top[0];
  const B = top[top.length - 1];
  const mx = (A[0] + B[0]) / 2;
  const my = (A[1] + B[1]) / 2;
  const L = f.len * H * Math.max(0, open);
  const tip = [mx + f.skew * L, my + f.dir * L];
  const side = (P, Q, j0, j1) => {
    const dx = Q[0] - P[0];
    const dy = Q[1] - P[1];
    const len = Math.hypot(dx, dy) || 1;
    const nx = -dy / len;
    const ny = dx / len;
    return [
      [P[0] + dx / 3 + nx * j0 * 0.22 * L, P[1] + dy / 3 + ny * j0 * 0.22 * L],
      [P[0] + (dx * 2) / 3 + nx * j1 * 0.22 * L, P[1] + (dy * 2) / 3 + ny * j1 * 0.22 * L]
    ];
  };
  return [...top, ...side(B, tip, f.jag[0], f.jag[1]), tip, ...side(tip, A, f.jag[2], f.jag[3])];
}

const n1 = (v) => Math.round(v * 10) / 10;
const polyD = (pts) => (pts.length ? 'M' + pts.map((p) => n1(p[0]) + ' ' + n1(p[1])).join('L') + 'Z' : '');

function sheetD(ys, W, H, off) {
  let d = 'M-20 -20L' + (W + 20) + ' -20';
  for (let i = ys.length - 1; i >= 0; i--) d += 'L' + n1(XS[i] * W) + ' ' + n1(ys[i] * H - (off ? off[i] : 0));
  return d + 'Z';
}

export function mountPushpinTearFooter(root, options = {}) {
  if (!root) return;

  const still = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const svg = root.querySelector('.tpf-stage');
  const sheetPath = root.querySelector('.tpf-sheet-path');
  const rimPath = root.querySelector('.tpf-rim');
  const flapPaths = Array.from(root.querySelectorAll('.tpf-flap-path'));
  const gradEls = Array.from(root.querySelectorAll('.tpf-flap-grad'));
  const pinBtn = root.querySelector('.tpf-pin');
  const grainImg = root.querySelector('.tpf-grain-img');

  const emailBtn = root.querySelector('.tpf-mail');
  const toastEl = root.querySelector('.tpf-toast');
  const topBtn = root.querySelector('.tpf-up');
  const form = root.querySelector('.tpf-news');
  const pill = root.querySelector('.tpf-pill');
  const input = form ? form.querySelector('input[type="email"]') : null;
  const clockEl = root.querySelector('.tpf-clock-val');

  const s = {
    W: 0,
    H: 0,
    tear: makeTear(options.seed ?? 7),
    prev: null,
    from: [],
    ys: [],
    mode: 'wait',
    t0: 0,
    dur: 1,
    raf: 0,
    px: -1e4,
    py: -1e4,
    lift: new Array(FLAPS).fill(0),
    still,
    busy: false,
    seed: options.seed ?? 7,
    stage: 0
  };

  function frame(now) {
    s.raf = 0;
    const { W, H, tear } = s;
    if (!W || !H) return;
    let busy = false;
    let ys;
    const open = new Array(FLAPS).fill(1);
    const openOld = new Array(FLAPS).fill(0);

    if (s.mode === 'wait') {
      ys = tear.ys.map(() => START);
      open.fill(0);
    } else if (s.mode === 'intro') {
      const p = (now - s.t0) / s.dur;
      ys = introYs(tear, Math.min(1, p));
      tear.flaps.forEach((f, k) => (open[k] = flapOpen(tear, f, Math.min(1, p))));
      if (p >= 1) s.mode = 'rest';
      else busy = true;
    } else if (s.mode === 'morph') {
      const p = (now - s.t0) / s.dur;
      ys = morphYs(s.from, tear, Math.min(1, p));
      open.fill(easeTear((p - 0.5) / 0.5));
      openOld.fill(1 - easeInOut(p / 0.35));
      if (p >= 1) s.mode = 'rest';
      else busy = true;
    } else {
      ys = tear.ys;
    }
    s.ys = ys;

    tear.flaps.forEach((f, k) => {
      const b = Math.min(ys.length - 1, f.at + f.span);
      const mx = ((XS[f.at] + XS[b]) / 2) * W;
      const my = ((ys[f.at] + ys[b]) / 2) * H;
      const target = s.still ? 0 : clamp01(1 - Math.hypot(s.px - mx, s.py - my) / (0.2 * Math.max(W, 520)));
      s.lift[k] += (target - s.lift[k]) * 0.14;
      if (Math.abs(target - s.lift[k]) > 0.003) busy = true;
      open[k] *= 1 + 0.32 * s.lift[k];
    });

    sheetPath?.setAttribute('d', sheetD(ys, W, H, tear.rim));
    rimPath?.setAttribute('d', sheetD(ys, W, H));

    const draw = (k, f, o) => {
      const el = flapPaths[k];
      const g = gradEls[k];
      if (!el || !g) return;
      if (!f || o < 0.01) {
        el.setAttribute('d', '');
        return;
      }
      const pts = flapPoly(ys, f, W, H, o);
      el.setAttribute('d', polyD(pts));
      const b = Math.min(ys.length - 1, f.at + f.span);
      const tip = pts[f.span + 3];
      g.setAttribute('x1', String(((XS[f.at] + XS[b]) / 2) * W));
      g.setAttribute('y1', String(((ys[f.at] + ys[b]) / 2) * H));
      g.setAttribute('x2', String(tip[0]));
      g.setAttribute('y2', String(tip[1]));
    };

    for (let k = 0; k < FLAPS; k++) {
      draw(k, tear.flaps[k], open[k]);
      draw(FLAPS + k, s.prev?.flaps[k], openOld[k]);
    }

    if (busy) s.raf = requestAnimationFrame(frame);
  }

  function kick() {
    if (!s.raf) s.raf = requestAnimationFrame(frame);
  }

  // Size observer
  const ro = new ResizeObserver(() => {
    s.W = root.clientWidth;
    s.H = root.clientHeight;
    if (svg) {
      svg.setAttribute('width', String(s.W));
      svg.setAttribute('height', String(s.H));
      svg.setAttribute('viewBox', `0 0 ${s.W} ${s.H}`);
    }
    kick();
  });
  ro.observe(root);

  // Paper grain canvas
  const gc = document.createElement('canvas');
  gc.width = gc.height = 160;
  const gctx = gc.getContext('2d');
  if (gctx && grainImg) {
    const img = gctx.createImageData(160, 160);
    const r = rng(42);
    for (let i = 0; i < img.data.length; i += 4) {
      const v = r() < 0.5 ? 0 : 255;
      img.data[i] = img.data[i + 1] = img.data[i + 2] = v;
      img.data[i + 3] = Math.floor(r() * 46);
    }
    gctx.putImageData(img, 0, 0);
    grainImg.setAttribute('href', gc.toDataURL());
  }

  // Intro tear sequence on scroll in
  function runIntro() {
    if (s.stage > 0) return;
    if (still) {
      s.stage = 3;
      root.classList.add('s1', 's2', 's3');
      s.mode = 'rest';
      kick();
      return;
    }
    s.stage = 1;
    root.classList.add('s1');
    setTimeout(() => {
      s.stage = 2;
      root.classList.add('s2');
    }, 640);
    setTimeout(() => {
      s.stage = 3;
      root.classList.add('s3', 'is-hit');
      s.mode = 'intro';
      s.t0 = performance.now();
      s.dur = 1550;
      kick();
    }, 1140);
    setTimeout(() => root.classList.remove('is-hit'), 1480);
  }

  if ('IntersectionObserver' in window) {
    const io = new IntersectionObserver((entries) => {
      if (entries.some((e) => e.isIntersecting)) {
        io.disconnect();
        runIntro();
      }
    }, { threshold: 0.2 });
    io.observe(root);
  } else {
    runIntro();
  }

  // Pointer & Repin
  root.addEventListener('pointermove', (e) => {
    if (s.still) return;
    const r = root.getBoundingClientRect();
    s.px = e.clientX - r.left;
    s.py = e.clientY - r.top;
    const tilt = Math.max(-9, Math.min(9, (s.px / r.width - 0.5) * 18));
    pinBtn?.style.setProperty('--tilt', tilt.toFixed(2) + 'deg');
    kick();
  });

  root.addEventListener('pointerleave', () => {
    s.px = s.py = -1e4;
    pinBtn?.style.setProperty('--tilt', '0deg');
    kick();
  });

  pinBtn?.addEventListener('click', () => {
    if (s.busy || s.stage < 3) return;
    const next = s.seed + 1;
    const swap = () => {
      s.seed = next;
      s.prev = s.tear;
      s.from = s.ys.length ? s.ys : s.tear.ys;
      s.tear = makeTear(next);
    };
    if (still) {
      swap();
      s.prev = null;
      s.mode = 'rest';
      kick();
      return;
    }
    s.busy = true;
    pinBtn.setAttribute('data-pin', 'lift');
    setTimeout(() => {
      swap();
      s.mode = 'morph';
      s.t0 = performance.now();
      s.dur = 1150;
      kick();
    }, 300);
    setTimeout(() => pinBtn.setAttribute('data-pin', 'stab'), 1280);
    setTimeout(() => {
      pinBtn.setAttribute('data-pin', 'idle');
      s.busy = false;
    }, 1720);
  });

  // Top bar & Newsletter & Clock
  function flash(msg) {
    if (!toastEl) return;
    toastEl.textContent = msg;
    toastEl.classList.add('on');
    setTimeout(() => toastEl.classList.remove('on'), 1600);
  }

  emailBtn?.addEventListener('click', () => {
    const email = options.email || 'hello@academixone.com';
    if (navigator.clipboard?.writeText) {
      navigator.clipboard.writeText(email).then(() => flash('email copied'), () => flash(email));
    } else {
      flash(email);
    }
  });

  topBtn?.addEventListener('click', () => {
    window.scrollTo({ top: 0, behavior: still ? 'auto' : 'smooth' });
  });

  form?.addEventListener('submit', (e) => {
    e.preventDefault();
    if (!input || !pill) return;
    const v = input.value.trim();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v)) {
      flash('check that email');
      return;
    }
    pill.setAttribute('data-sent', 'true');
    input.disabled = true;
  });

  if (clockEl) {
    const fmt = new Intl.DateTimeFormat('en-GB', { hour: '2-digit', minute: '2-digit', hourCycle: 'h23', timeZone: options.timeZone || 'Asia/Kolkata' });
    const tickClock = () => {
      const parts = fmt.format(new Date()).split(':');
      clockEl.innerHTML = `${parts[0]}<i aria-hidden="true">:</i>${parts[1]}`;
    };
    tickClock();
    setInterval(tickClock, 10000);
  }
}
