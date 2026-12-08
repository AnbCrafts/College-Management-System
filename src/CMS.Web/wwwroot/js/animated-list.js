/**
 * React Bits AnimatedList (JS-CSS) — Staggered Entrance & Keyboard/Hover Selection
 */
(function (window, document) {
  'use strict';

  function mountAnimatedList(root) {
    if (!root || root.__alMounted) return;
    root.__alMounted = true;

    const items = Array.from(root.querySelectorAll('.animated-list__item'));
    if (!items.length) return;

    const reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (reduced) {
      items.forEach(item => item.classList.add('is-visible'));
      return;
    }

    items.forEach((item, idx) => {
      item.style.transitionDelay = `${Math.min(idx, 10) * 45}ms`;
    });

    if ('IntersectionObserver' in window) {
      const observer = new IntersectionObserver(entries => {
        entries.forEach(entry => {
          if (entry.isIntersecting) {
            entry.target.classList.add('is-visible');
            observer.unobserve(entry.target);
          }
        });
      }, { threshold: 0.05 });
      items.forEach(item => observer.observe(item));
    } else {
      items.forEach(item => item.classList.add('is-visible'));
    }

    let selectedIdx = -1;
    items.forEach((item, idx) => {
      item.addEventListener('pointerenter', () => {
        items.forEach(i => i.removeAttribute('data-selected'));
        item.setAttribute('data-selected', 'true');
        selectedIdx = idx;
      });
    });

    root.addEventListener('keydown', e => {
      if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
      e.preventDefault();
      selectedIdx = e.key === 'ArrowDown'
        ? Math.min(items.length - 1, selectedIdx + 1)
        : Math.max(0, selectedIdx - 1);
      items.forEach((it, i) => {
        if (i === selectedIdx) {
          it.setAttribute('data-selected', 'true');
          it.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
        } else {
          it.removeAttribute('data-selected');
        }
      });
    });
  }

  function initAnimatedLists(root = document) {
    root.querySelectorAll('[data-animated-list]').forEach(mountAnimatedList);
  }

  window.initAnimatedLists = initAnimatedLists;
  document.addEventListener('DOMContentLoaded', () => initAnimatedLists());
  window.addEventListener('cms:page-loaded', e => initAnimatedLists(e.detail?.container || document));
})(window, document);
