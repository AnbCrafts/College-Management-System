/**
 * Interactive Schedule Timeline (Ported from timeline.tsx)
 * Supports Weekdays (Classes), Labs, Break, and Weekends, Zoom slider,
 * Mouse time indicator, Current time marker, and optional Drag-and-Drop.
 */
(function (window, document) {
  'use strict';

  function timeToMinutes(time) {
    const parts = String(time || '09:00').split(':').map(Number);
    return (parts[0] || 0) * 60 + (parts[1] || 0);
  }

  function minutesToTime(minutes) {
    const h = Math.floor(minutes / 60);
    const m = minutes % 60;
    return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
  }

  function escapeHtml(str) {
    return String(str || '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function mountTimeline(host) {
    if (!host || host.__tlMounted) return;
    host.__tlMounted = true;

    const dataScript = host.querySelector('script[type="application/json"]');
    if (!dataScript) return;

    let payload;
    try {
      payload = JSON.parse(dataScript.textContent || '{}');
    } catch (e) {
      console.error('[Timeline] Invalid JSON payload:', e);
      return;
    }

    const startHour = payload.startHour ?? 8;
    const endHour = payload.endHour ?? 18;
    const colWidth = payload.columnWidth ?? 150;
    const editable = Boolean(payload.editable);
    const rows = Array.isArray(payload.rows) ? payload.rows : [];
    let slots = Array.isArray(payload.slots) ? payload.slots : [];
    let zoomPct = 100;

    const gridWrap = host.querySelector('[data-tl-grid-wrap]');
    const container = host.querySelector('[data-tl-container]');
    const slider = host.querySelector('[data-tl-zoom]');
    const zoomLabel = host.querySelector('[data-tl-zoom-label]');

    if (!gridWrap || !container) return;

    function render() {
      const wrapWidth = Math.max(600, gridWrap.clientWidth || 900);
      const totalMinutes = (endHour - startHour) * 60;
      const basePpm = (wrapWidth - colWidth) / totalMinutes;
      const ppm = Math.max(1.2, basePpm * (100 / zoomPct));
      const timelineWidth = Math.round(totalMinutes * ppm);

      container.style.setProperty('--tl-col-w', `${colWidth}px`);
      container.style.width = `${colWidth + timelineWidth}px`;

      let html = '';

      // Header
      html += `<div class="cms-timeline-header">`;
      html += `<div class="cms-timeline-col-head">Day / Type</div>`;
      html += `<div class="cms-timeline-markers" style="width:${timelineWidth}px;">`;
      for (let h = startHour; h < endHour; h++) {
        const left = (h - startHour) * 60 * ppm;
        html += `<div class="cms-timeline-hour" style="left:${left.toFixed(1)}px;">${String(h).padStart(2, '0')}:00</div>`;
      }
      html += `</div></div>`;

      // Rows
      rows.forEach(row => {
        const rowSlots = slots.filter(s => String(s.rowId) === String(row.id));
        const isWeekend = Boolean(row.isWeekend);
        const badgeText = isWeekend ? 'Weekend' : 'Weekday';
        const badgeColor = isWeekend ? 'var(--cms-warning)' : 'var(--cms-primary)';
        const badgeBg = isWeekend ? 'var(--cms-warning-soft)' : 'var(--cms-primary-soft)';

        html += `<div class="cms-timeline-row ${isWeekend ? 'cms-timeline-row--weekend' : ''}" data-row-id="${escapeHtml(row.id)}">`;
        html += `<div class="cms-timeline-row-label">`;
        html += `<div class="text-sm font-semibold">${escapeHtml(row.label)}</div>`;
        html += `<div class="flex items-center gap-1.5 mt-0.5"><span class="px-1.5 py-0.5 rounded text-[10px] font-semibold" style="background:${badgeBg};color:${badgeColor};">${badgeText}</span><span class="text-[11px] text-[var(--cms-text-muted)]">${rowSlots.length} slot${rowSlots.length === 1 ? '' : 's'}</span></div>`;
        html += `</div>`;

        html += `<div class="cms-timeline-row-grid" style="width:${timelineWidth}px;">`;
        for (let m = 15; m < totalMinutes; m += 15) {
          if (m % 60 !== 0) {
            html += `<div class="cms-timeline-line-quarter" style="left:${(m * ppm).toFixed(1)}px;"></div>`;
          }
        }
        for (let h = startHour; h <= endHour; h++) {
          const left = (h - startHour) * 60 * ppm;
          html += `<div class="cms-timeline-line-hour" style="left:${left.toFixed(1)}px;"></div>`;
        }

        rowSlots.forEach(slot => {
          const startMin = timeToMinutes(slot.startTime);
          const left = Math.max(0, (startMin - startHour * 60) * ppm);
          const width = Math.max(64, (slot.duration || 50) * ppm);
          const cat = slot.category || 'class';
          html += `<div class="cms-timeline-slot cms-timeline-slot--${escapeHtml(cat)}" style="left:${left.toFixed(1)}px;width:${width.toFixed(1)}px;" data-slot-id="${escapeHtml(slot.id)}" ${editable && cat !== 'break' ? 'draggable="true"' : ''} title="${escapeHtml(slot.title)} (${escapeHtml(slot.startTime)} · ${escapeHtml(slot.subtitle || '')})">`;
          html += `<div class="cms-timeline-slot__title">${escapeHtml(slot.title)}</div>`;
          html += `<div class="cms-timeline-slot__meta">${escapeHtml(slot.startTime)} · ${escapeHtml(slot.subtitle || '')}</div>`;
          html += `</div>`;
        });

        html += `</div></div>`;
      });

      // Mouse indicator + Current Time marker
      html += `<div class="cms-timeline-mouse" data-tl-mouse><div class="cms-timeline-mouse__pill" data-tl-mouse-pill>09:00</div></div>`;

      const now = new Date();
      const nowMin = now.getHours() * 60 + now.getMinutes();
      if (nowMin >= startHour * 60 && nowMin <= endHour * 60) {
        const nowLeft = colWidth + (nowMin - startHour * 60) * ppm;
        html += `<div class="cms-timeline-now" style="left:${nowLeft.toFixed(1)}px;"><div class="cms-timeline-now__pill">Now ${minutesToTime(nowMin)}</div></div>`;
      }

      container.innerHTML = html;

      // Mouse hover time indicator
      const mouseEl = container.querySelector('[data-tl-mouse]');
      const mousePill = container.querySelector('[data-tl-mouse-pill]');
      container.onmousemove = e => {
        if (!mouseEl || !mousePill) return;
        const rect = container.getBoundingClientRect();
        const x = e.clientX - rect.left;
        if (x < colWidth) {
          mouseEl.style.display = 'none';
          return;
        }
        const mins = Math.round((x - colWidth) / ppm) + startHour * 60;
        const snapped = Math.round(mins / 15) * 15;
        mouseEl.style.display = 'block';
        mouseEl.style.left = `${x.toFixed(1)}px`;
        mousePill.textContent = minutesToTime(Math.max(startHour * 60, Math.min(endHour * 60, snapped)));
      };
      container.onmouseleave = () => {
        if (mouseEl) mouseEl.style.display = 'none';
      };

      // Drag-and-Drop (if editable)
      if (editable) {
        let draggedId = null;
        container.querySelectorAll('.cms-timeline-slot[draggable="true"]').forEach(el => {
          el.addEventListener('dragstart', e => {
            draggedId = el.getAttribute('data-slot-id');
            if (e.dataTransfer) e.dataTransfer.setData('text/plain', draggedId || '');
          });
        });
        container.querySelectorAll('.cms-timeline-row').forEach(rowEl => {
          rowEl.addEventListener('dragover', e => {
            e.preventDefault();
            rowEl.classList.add('is-drop-over');
          });
          rowEl.addEventListener('dragleave', () => rowEl.classList.remove('is-drop-over'));
          rowEl.addEventListener('drop', e => {
            e.preventDefault();
            rowEl.classList.remove('is-drop-over');
            const targetRowId = rowEl.getAttribute('data-row-id');
            if (!draggedId || !targetRowId) return;
            const rect = container.getBoundingClientRect();
            const x = e.clientX - rect.left;
            const mins = Math.max(startHour * 60, Math.min((endHour - 1) * 60, Math.round(((x - colWidth) / ppm + startHour * 60) / 15) * 15));
            const newTime = minutesToTime(mins);
            slots = slots.map(s => (String(s.id) === String(draggedId) ? { ...s, rowId: targetRowId, startTime: newTime } : s));
            render();
            if (window.cmsUI?.toast) {
              window.cmsUI.toast(`Moved slot to Day ${targetRowId} at ${newTime}`, 'info');
            }
          });
        });
      }
    }

    if (slider) {
      slider.addEventListener('input', () => {
        zoomPct = Number(slider.value) || 100;
        if (zoomLabel) zoomLabel.textContent = `${zoomPct}%`;
        render();
      });
    }

    window.addEventListener('resize', render, { passive: true });
    render();
  }

  function initTimelines(root = document) {
    root.querySelectorAll('[data-cms-timeline]').forEach(mountTimeline);
  }

  window.initTimelines = initTimelines;
  document.addEventListener('DOMContentLoaded', () => initTimelines());
  window.addEventListener('cms:page-loaded', e => initTimelines(e.detail?.container || document));
})(window, document);
