// CMS Shared UI Helpers (Toast, Theme Toggle, Sidebar, SweetAlert2 Confirm)
window.cmsUI = (() => {
    function initTheme() {
        const saved = localStorage.getItem('cms-theme') || 'light';
        document.documentElement.setAttribute('data-theme', saved);
        const icon = document.getElementById('theme-toggle-icon');
        if (icon) icon.textContent = saved === 'dark' ? '☀️' : '🌙';
    }

    function toggleTheme() {
        const current = document.documentElement.getAttribute('data-theme') || 'light';
        const next = current === 'dark' ? 'light' : 'dark';
        document.documentElement.setAttribute('data-theme', next);
        localStorage.setItem('cms-theme', next);
        const icon = document.getElementById('theme-toggle-icon');
        if (icon) icon.textContent = next === 'dark' ? '☀️' : '🌙';
    }

    function toggleSidebar() {
        const sidebar = document.getElementById('cms-sidebar');
        const backdrop = document.getElementById('cms-sidebar-backdrop');
        if (!sidebar) return;
        sidebar.classList.toggle('-translate-x-full');
        if (backdrop) backdrop.classList.toggle('hidden');
    }

    function toast(message, type = 'info') {
        const container = document.getElementById('cms-toast-container');
        if (!container) return;

        const colors = {
            success: 'border-l-4 border-[var(--cms-success)] bg-[var(--cms-surface)] text-[var(--cms-text)]',
            error: 'border-l-4 border-[var(--cms-error)] bg-[var(--cms-surface)] text-[var(--cms-text)]',
            warning: 'border-l-4 border-[var(--cms-warning)] bg-[var(--cms-surface)] text-[var(--cms-text)]',
            info: 'border-l-4 border-[var(--cms-info)] bg-[var(--cms-surface)] text-[var(--cms-text)]'
        };
        const icons = { success: '✓', error: '✕', warning: '⚠', info: 'ℹ' };

        const el = document.createElement('div');
        el.setAttribute('role', type === 'error' || type === 'warning' ? 'alert' : 'status');
        el.className = `p-3.5 rounded-lg shadow-lg border border-[var(--cms-border)] flex items-start gap-3 text-sm ${colors[type] || colors.info}`;
        el.innerHTML = `
            <span class="font-bold text-base leading-none mt-0.5">${icons[type] || 'ℹ'}</span>
            <div class="flex-1">${message}</div>
            <button type="button" aria-label="Dismiss notification" class="opacity-60 hover:opacity-100 text-xs font-semibold px-1" onclick="this.parentElement.remove()">✕</button>
        `;
        container.appendChild(el);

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
            confirmButtonColor: isDanger ? '#C0392B' : '#1F4E8C',
            cancelButtonColor: '#5B6B7F',
            reverseButtons: true
        }).then((res) => {
            if (res.isConfirmed && typeof onConfirm === 'function') {
                onConfirm();
            }
        });
    }

    document.addEventListener('DOMContentLoaded', initTheme);
    return { toggleTheme, toggleSidebar, toast, confirmAction };
})();
