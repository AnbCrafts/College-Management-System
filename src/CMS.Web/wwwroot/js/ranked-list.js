/**
 * React Bits Pro List 11 Style — Ranked Leaderboard & Filterable Table List
 */
(function (window, document) {
  'use strict';

  function mountRankedList(container) {
    if (!container || container.__rlMounted) return;
    container.__rlMounted = true;

    const searchInput = container.querySelector('[data-ranked-search]');
    const rows = Array.from(container.querySelectorAll('[data-ranked-row]'));
    const emptyMsg = container.querySelector('[data-ranked-empty]');

    if (searchInput && rows.length) {
      searchInput.addEventListener('input', () => {
        const q = searchInput.value.trim().toLowerCase();
        let shown = 0;
        rows.forEach(row => {
          const text = (row.getAttribute('data-search-text') || row.textContent || '').toLowerCase();
          const match = !q || text.includes(q);
          row.style.display = match ? '' : 'none';
          if (match) shown++;
        });
        if (emptyMsg) emptyMsg.classList.toggle('hidden', shown > 0);
      });
    }
  }

  function initRankedLists(root = document) {
    root.querySelectorAll('[data-ranked-list]').forEach(mountRankedList);
  }

  window.initRankedLists = initRankedLists;
  document.addEventListener('DOMContentLoaded', () => initRankedLists());
  window.addEventListener('cms:page-loaded', e => initRankedLists(e.detail?.container || document));
})(window, document);
