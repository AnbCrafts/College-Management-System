window.cmsUI = (() => {
  function renderThemeIcon(theme) {
    const host = document.getElementById('theme-toggle-icon');
    if (!host) return;
    host.innerHTML = theme === 'dark'
      ? '<i data-lucide="sun" class="w-4 h-4"></i>'
      : '<i data-lucide="moon" class="w-4 h-4"></i>';
    if (window.lucide) window.lucide.createIcons({ root: host });
  }

  function initTheme() {
    const saved = localStorage.getItem('cms-theme') || 'light';
    document.documentElement.setAttribute('data-theme', saved);
    renderThemeIcon(saved);
    if (window.lucide) window.lucide.createIcons();
  }

  function toggleTheme() {
    const current = document.documentElement.getAttribute('data-theme') || 'light';
    const next = current === 'dark' ? 'light' : 'dark';
    document.documentElement.setAttribute('data-theme', next);
    localStorage.setItem('cms-theme', next);
    renderThemeIcon(next);
  }

  function toggleSidebar() {
    const sidebar = document.getElementById('cms-sidebar');
    const backdrop = document.getElementById('cms-sidebar-backdrop');
    if (!sidebar) return;
    sidebar.classList.toggle('-translate-x-full');
    if (backdrop) backdrop.classList.toggle('hidden');
  }

  function toggleRail() {
    const sidebar = document.getElementById('cms-sidebar');
    if (!sidebar) return;
    if (sidebar.classList.contains('cms-glass-sidebar')) {
      sidebar.classList.toggle('is-pinned');
      return;
    }
    sidebar.classList.toggle('lg:w-[260px]');
    sidebar.classList.toggle('lg:w-[68px]');
    sidebar.querySelectorAll('.cms-nav-label').forEach(el => el.classList.toggle('lg:hidden'));
  }

  function toast(message, type = 'info') {
    const container = document.getElementById('cms-toast-container');
    if (!container) return;

    const borders = {
      success: 'var(--cms-success)',
      error: 'var(--cms-error)',
      warning: 'var(--cms-warning)',
      info: 'var(--cms-info)'
    };
    const lucideNames = {
      success: 'check-circle-2',
      error: 'x-circle',
      warning: 'alert-triangle',
      info: 'info'
    };

    const el = document.createElement('div');
    el.setAttribute('role', type === 'error' || type === 'warning' ? 'alert' : 'status');
    el.className = 'p-3.5 rounded-lg shadow-lg border flex items-start gap-3 text-sm';
    el.style.background = 'var(--cms-surface)';
    el.style.borderColor = 'var(--cms-border)';
    el.style.borderLeftWidth = '4px';
    el.style.borderLeftColor = borders[type] || borders.info;
    el.innerHTML = `
      <span class="mt-0.5 shrink-0" style="color:${borders[type] || borders.info}">
        <i data-lucide="${lucideNames[type] || 'info'}" class="w-4 h-4"></i>
      </span>
      <div class="flex-1">${message}</div>
      <button type="button" aria-label="Dismiss notification" class="opacity-60 hover:opacity-100 p-0.5" onclick="this.parentElement.remove()">
        <i data-lucide="x" class="w-3.5 h-3.5"></i>
      </button>
    `;
    container.appendChild(el);
    if (window.lucide) window.lucide.createIcons({ root: el });
    if (type === 'success' || type === 'info') {
      setTimeout(() => el.remove(), 4000);
    }
  }

  function confirmAction({ title, text, confirmText = 'Confirm', isDanger = false, onConfirm }) {
    if (typeof Swal === 'undefined') {
      if (window.confirm(`${title}\n\n${text}`)) onConfirm();
      return;
    }
    Swal.fire({
      title,
      text,
      icon: isDanger ? 'warning' : 'question',
      showCancelButton: true,
      confirmButtonText: confirmText,
      confirmButtonColor: isDanger ? '#DC2626' : '#3730A3',
      cancelButtonColor: '#57534E',
      reverseButtons: true
    }).then((res) => {
      if (res.isConfirmed && typeof onConfirm === 'function') onConfirm();
    });
  }

  function copyText(text) {
    navigator.clipboard?.writeText(text).then(() => toast(`Copied: ${text}`, 'info'));
  }

  document.addEventListener('DOMContentLoaded', initTheme);
  return { toggleTheme, toggleSidebar, toggleRail, toast, confirmAction, copyText };
})();
