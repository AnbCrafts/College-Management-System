/**
 * AcademixOne Global AJAX Router (Internal Workspace Only)
 * - Smooth partial navigation of #main-content without reloading LightRays/Header/Sidebar
 * - Intercepts internal links, GET filter/search forms, and POST action forms
 * - Re-executes inline page scripts and refreshes Lucide icons + active nav state
 */
(function (window, document) {
  'use strict';

  const MAIN_SELECTOR = '#main-content';
  const SIDEBAR_SELECTOR = '#cms-sidebar';
  let activeController = null;

  function ensureProgressBar() {
    let bar = document.getElementById('cms-ajax-progress');
    if (!bar) {
      bar = document.createElement('div');
      bar.id = 'cms-ajax-progress';
      bar.setAttribute('aria-hidden', 'true');
      document.body.appendChild(bar);
    }
    return bar;
  }

  function startProgress() {
    const bar = ensureProgressBar();
    bar.classList.remove('is-done');
    bar.classList.add('is-loading');
  }

  function doneProgress() {
    const bar = ensureProgressBar();
    bar.classList.remove('is-loading');
    bar.classList.add('is-done');
    setTimeout(() => bar.classList.remove('is-done'), 320);
  }

  function isInternalNavigableUrl(urlStr) {
    try {
      const url = new URL(urlStr, window.location.origin);
      if (url.origin !== window.location.origin) return false;
      const p = url.pathname.toLowerCase();
      if (p.startsWith('/account/logout') || p.startsWith('/account/login') || p.startsWith('/account/filepreview')) return false;
      if (p.includes('/export') || p.includes('/download') || p.includes('/pdf') || p.includes('/receipt')) return false;
      return true;
    } catch {
      return false;
    }
  }

  function updateSidebarActive(targetPath) {
    const sidebar = document.querySelector(SIDEBAR_SELECTOR);
    if (!sidebar) return;
    const links = sidebar.querySelectorAll('a[href]');
    const normalized = targetPath.toLowerCase().replace(/\/$/, '') || '/';
    let bestMatch = null;
    let bestLen = -1;

    links.forEach(a => {
      try {
        const href = new URL(a.href, window.location.origin).pathname.toLowerCase().replace(/\/$/, '') || '/';
        if (normalized === href || (href !== '/' && normalized.startsWith(href + '/'))) {
          if (href.length > bestLen) {
            bestLen = href.length;
            bestMatch = a;
          }
        }
      } catch {}
    });

    links.forEach(a => {
      if (a === bestMatch) {
        a.classList.add('font-semibold', 'border-l-4');
        a.classList.remove('font-medium');
        a.style.background = 'var(--cms-primary-soft)';
        a.style.color = 'var(--cms-primary)';
        a.style.borderColor = 'var(--cms-primary)';
      } else {
        a.classList.remove('font-semibold', 'border-l-4');
        a.classList.add('font-medium');
        a.style.background = '';
        a.style.color = 'var(--cms-text)';
        a.style.borderColor = '';
      }
    });
  }

  function runInlineScripts(container) {
    const scripts = Array.from(container.querySelectorAll('script'));
    scripts.forEach(oldScript => {
      const newScript = document.createElement('script');
      Array.from(oldScript.attributes).forEach(attr => newScript.setAttribute(attr.name, attr.value));
      if (oldScript.textContent) newScript.textContent = oldScript.textContent;
      oldScript.parentNode.replaceChild(newScript, oldScript);
    });
  }

  function swapContent(htmlText, finalUrl, pushState) {
    const parser = new DOMParser();
    const doc = parser.parseFromString(htmlText, 'text/html');
    const nextMain = doc.querySelector(MAIN_SELECTOR);
    const currMain = document.querySelector(MAIN_SELECTOR);

    if (!nextMain || !currMain) {
      window.location.href = finalUrl;
      return;
    }

    if (doc.title) document.title = doc.title;

    // Extract any toast scripts rendered outside #main-content
    const bodyScripts = Array.from(doc.body.querySelectorAll(':scope > script'))
      .filter(s => s.textContent && s.textContent.includes('cmsUI.toast'));

    currMain.innerHTML = nextMain.innerHTML;
    currMain.classList.add('cms-ajax-fade-in');
    setTimeout(() => currMain.classList.remove('cms-ajax-fade-in'), 260);

    if (pushState) {
      window.history.pushState({ cmsAjax: true }, doc.title || '', finalUrl);
    }

    const parsedUrl = new URL(finalUrl, window.location.origin);
    updateSidebarActive(parsedUrl.pathname);

    if (window.lucide) {
      window.lucide.createIcons({ root: currMain });
    }

    runInlineScripts(currMain);
    bodyScripts.forEach(s => {
      try {
        // eslint-disable-next-line no-new-func
        new Function(s.textContent)();
      } catch (e) {
        console.warn('[cmsAjax] Toast script error:', e);
      }
    });

    window.dispatchEvent(new CustomEvent('cms:page-loaded', { detail: { url: finalUrl, container: currMain } }));
    if (typeof currMain.scrollTo === 'function') {
      currMain.scrollTo({ top: 0, behavior: 'smooth' });
    }
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  async function navigate(url, options = {}) {
    const { pushState = true, fetchOptions = {} } = options;
    if (!isInternalNavigableUrl(url)) {
      window.location.href = url;
      return;
    }

    if (activeController) activeController.abort();
    activeController = new AbortController();
    startProgress();

    try {
      const headers = new Headers(fetchOptions.headers || {});
      headers.set('X-Requested-With', 'XMLHttpRequest');
      headers.set('X-CMS-Ajax', '1');

      const res = await fetch(url, {
        ...fetchOptions,
        headers,
        signal: activeController.signal,
        credentials: 'same-origin'
      });

      const contentType = res.headers.get('content-type') || '';
      if (!contentType.includes('text/html')) {
        window.location.href = res.url || url;
        return;
      }

      const html = await res.text();
      swapContent(html, res.url || url, pushState);
    } catch (err) {
      if (err.name !== 'AbortError') {
        console.error('[cmsAjax] Navigation failed, falling back:', err);
        window.location.href = url;
      }
    } finally {
      doneProgress();
    }
  }

  // Intercept link clicks
  document.addEventListener('click', event => {
    if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    const anchor = event.target.closest('a[href]');
    if (!anchor) return;
    if (anchor.hasAttribute('download') || anchor.hasAttribute('data-no-ajax') || anchor.target === '_blank') return;
    if (!anchor.closest(MAIN_SELECTOR) && !anchor.closest(SIDEBAR_SELECTOR) && !anchor.closest('#cms-internal-header')) return;

    const href = anchor.getAttribute('href');
    if (!href || href.startsWith('#') || href.startsWith('javascript:')) return;
    if (!isInternalNavigableUrl(anchor.href)) return;

    event.preventDefault();
    navigate(anchor.href, { pushState: true });
  });

  // Intercept form submissions inside #main-content
  document.addEventListener('submit', event => {
    const form = event.target;
    if (!(form instanceof HTMLFormElement)) return;
    if (form.hasAttribute('data-no-ajax')) return;
    if (!form.closest(MAIN_SELECTOR)) return;

    const action = form.getAttribute('action') || window.location.href;
    if (!isInternalNavigableUrl(action)) return;

    event.preventDefault();
    const method = (form.getAttribute('method') || 'GET').toUpperCase();
    const submitBtn = form.querySelector('button[type="submit"], input[type="submit"]');
    if (submitBtn) submitBtn.setAttribute('aria-busy', 'true');

    if (method === 'GET') {
      const url = new URL(action, window.location.origin);
      const data = new FormData(form);
      for (const [k, v] of data.entries()) {
        if (typeof v === 'string') url.searchParams.set(k, v);
      }
      navigate(url.toString(), { pushState: true }).finally(() => {
        if (submitBtn) submitBtn.removeAttribute('aria-busy');
      });
    } else {
      const body = new FormData(form);
      navigate(action, {
        pushState: true,
        fetchOptions: { method: 'POST', body }
      }).finally(() => {
        if (submitBtn) submitBtn.removeAttribute('aria-busy');
      });
    }
  });

  // Handle browser back/forward
  window.addEventListener('popstate', () => {
    navigate(window.location.href, { pushState: false });
  });

  window.cmsAjax = { navigate };
})(window, document);
