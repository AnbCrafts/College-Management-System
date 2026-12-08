/**
 * React Bits ProfileCard (JS-CSS) — 3D Perspective Tilt & Holographic Sheen
 */
(function (window, document) {
  'use strict';

  function mountProfileCard(card) {
    if (!card || card.__pcMounted) return;
    card.__pcMounted = true;

    const reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (reduced) return;

    let raf = 0;
    let targetX = 50;
    let targetY = 50;
    let currX = 50;
    let currY = 50;
    let active = 0;
    let targetActive = 0;

    function tick() {
      raf = 0;
      currX += (targetX - currX) * 0.14;
      currY += (targetY - currY) * 0.14;
      active += (targetActive - active) * 0.14;

      const rotY = ((currX - 50) / 50) * 10;
      const rotX = -((currY - 50) / 50) * 10;

      card.style.setProperty('--pc-light-x', currX.toFixed(2) + '%');
      card.style.setProperty('--pc-light-y', currY.toFixed(2) + '%');
      card.style.setProperty('--pc-pointer-x', currX.toFixed(2) + '%');
      card.style.setProperty('--pc-pointer-y', currY.toFixed(2) + '%');
      card.style.setProperty('--pc-band-x', (100 - currX).toFixed(2) + '%');
      card.style.setProperty('--pc-band-y', (100 - currY).toFixed(2) + '%');
      card.style.setProperty('--pc-rotate-x', (rotX * active).toFixed(2) + 'deg');
      card.style.setProperty('--pc-rotate-y', (rotY * active).toFixed(2) + 'deg');
      card.style.setProperty('--pc-active', active.toFixed(3));

      const settled =
        Math.abs(targetX - currX) < 0.08 &&
        Math.abs(targetY - currY) < 0.08 &&
        Math.abs(targetActive - active) < 0.01;
      if (!settled) raf = requestAnimationFrame(tick);
    }

    function wake() {
      if (!raf) raf = requestAnimationFrame(tick);
    }

    card.addEventListener('pointerenter', () => {
      targetActive = 1;
      wake();
    });

    card.addEventListener('pointermove', e => {
      const rect = card.getBoundingClientRect();
      targetX = Math.max(0, Math.min(100, ((e.clientX - rect.left) / Math.max(1, rect.width)) * 100));
      targetY = Math.max(0, Math.min(100, ((e.clientY - rect.top) / Math.max(1, rect.height)) * 100));
      targetActive = 1;
      wake();
    });

    card.addEventListener('pointerleave', () => {
      targetX = 50;
      targetY = 50;
      targetActive = 0;
      wake();
    });
  }

  function initProfileCards(root = document) {
    root.querySelectorAll('[data-profile-card]').forEach(mountProfileCard);
  }

  window.initProfileCards = initProfileCards;
  document.addEventListener('DOMContentLoaded', () => initProfileCards());
  window.addEventListener('cms:page-loaded', e => initProfileCards(e.detail?.container || document));
})(window, document);
