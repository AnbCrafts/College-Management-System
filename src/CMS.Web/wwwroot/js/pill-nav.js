/**
 * React Bits PillNav (JS-CSS) — Ported from @react-bits/PillNav-JS-CSS
 * Circle-fill hover animation, rolling label transition, and active dot indicator.
 */

export function initPillNav(rootOrSelector) {
  const root = typeof rootOrSelector === 'string'
    ? document.querySelector(rootOrSelector)
    : rootOrSelector;
  if (!root) return null;

  const track = root.querySelector('.pill-nav__track');
  const dot = root.querySelector('.pill-nav__dot');
  const slots = Array.from(root.querySelectorAll('.pill-nav__slot'));

  const syncFillSize = () => {
    slots.forEach(slot => {
      const item = slot.querySelector('.pill-nav__item');
      if (!item) return;
      const w = item.offsetWidth || 80;
      const h = item.offsetHeight || 32;
      const diameter = Math.ceil(Math.hypot(w, h) * 1.15);
      item.style.setProperty('--pn-fill', `${diameter}px`);
    });
  };

  const positionDot = targetSlot => {
    if (!dot || !track) return;
    const slot = targetSlot || slots.find(s => s.querySelector('[aria-current="page"]'));
    if (!slot) {
      dot.style.opacity = '0';
      return;
    }
    const trackRect = track.getBoundingClientRect();
    const slotRect = slot.getBoundingClientRect();
    const centerX = slotRect.left - trackRect.left + slotRect.width / 2;
    dot.style.transform = `translate3d(${centerX.toFixed(1)}px, 0, 0)`;
    dot.style.opacity = '1';
  };

  slots.forEach(slot => {
    slot.addEventListener('pointerenter', () => {
      slot.setAttribute('data-hover', '');
      positionDot(slot);
    });
    slot.addEventListener('pointerleave', () => {
      slot.removeAttribute('data-hover');
      positionDot(null);
    });
  });

  syncFillSize();
  requestAnimationFrame(() => positionDot(null));
  window.addEventListener('resize', () => {
    syncFillSize();
    positionDot(null);
  }, { passive: true });

  return { syncFillSize, positionDot };
}
