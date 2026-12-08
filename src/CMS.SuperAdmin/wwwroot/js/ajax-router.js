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
  const SCRIPTS_SELECTOR = '#cms-page-scripts';
  let activeController = null;
  let liveTimer = null;

  function captureFocusState() {
    const el = document.activeElement;
    if (!el || !el.closest || !el.closest(MAIN_SELECTOR)) return null;
    if (!(el instanceof HTMLInputElement || el instanceof HTMLTextAreaElement || el instanceof HTMLSelectElement)) return null;
    const form = el.form;
    return {
      name: el.name || null,
      id: el.id || null,
      formAction: form ? (form.getAttribute('action') || '') : '',
      selStart: typeof el.selectionStart === 'number' ? el.selectionStart : null,
      selEnd: typeof el.selectionEnd === 'number' ? el.selectionEnd : null
    };
  }

  function restoreFocusState(state) {
    if (!state) return;
    const currMain = document.querySelector(MAIN_SELECTOR);
    if (!currMain) return;
    let target = state.id ? currMain.querySelector('#' + CSS.escape(state.id)) : null;
    if (!target && state.name) {
      const candidates = currMain.querySelectorAll('[name="' + CSS.escape(state.name) + '"]');
      target = Array.from(candidates).find(c => !state.formAction || (c.form && (c.form.getAttribute('action') || '') === state.formAction)) || candidates[0] || null;
    }
    if (!target) return;
    target.focus({ preventScroll: true });
    if (state.selStart !== null && typeof target.setSelectionRange === 'function') {
      try { target.setSelectionRange(state.selStart, state.selEnd ?? state.selStart); } catch {}
    }
  }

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
      if (p.startsWith('/account/logout') || p.startsWith('/account/login') || p.startsWith('/account/filepreview') || p.startsWith('/auth/logout') || p.startsWith('/auth/login')) return false;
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

  function swapContent(htmlText, finalUrl, options = {}) {
    const { pushState = true, skipScroll = false, preserveFocus = false } = options;
    const focusState = preserveFocus ? captureFocusState() : null;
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

    const nextPageScripts = doc.querySelector(SCRIPTS_SELECTOR);
    const currPageScripts = document.querySelector(SCRIPTS_SELECTOR);

    currMain.innerHTML = nextMain.innerHTML;
    if (currPageScripts && nextPageScripts) {
      currPageScripts.innerHTML = nextPageScripts.innerHTML;
    }

    if (!preserveFocus) {
      currMain.classList.add('cms-ajax-fade-in');
      setTimeout(() => currMain.classList.remove('cms-ajax-fade-in'), 260);
    }

    if (pushState) {
      window.history.pushState({ cmsAjax: true }, doc.title || '', finalUrl);
    }

    const parsedUrl = new URL(finalUrl, window.location.origin);
    updateSidebarActive(parsedUrl.pathname);

    if (window.lucide) {
      window.lucide.createIcons({ root: currMain });
    }

    runInlineScripts(currMain);
    if (currPageScripts) {
      runInlineScripts(currPageScripts);
    }
    bodyScripts.forEach(s => {
      try {
        // eslint-disable-next-line no-new-func
        new Function(s.textContent)();
      } catch (e) {
        console.warn('[cmsAjax] Toast script error:', e);
      }
    });

    if (typeof window.cmsRefreshNotifications === 'function') {
      window.cmsRefreshNotifications();
    }

    if (preserveFocus) {
      restoreFocusState(focusState);
    }

    window.dispatchEvent(new CustomEvent('cms:page-loaded', { detail: { url: finalUrl, container: currMain } }));
    if (!skipScroll) {
      if (typeof currMain.scrollTo === 'function') {
        currMain.scrollTo({ top: 0, behavior: 'smooth' });
      }
      window.scrollTo({ top: 0, behavior: 'smooth' });
    }
  }

  async function navigate(url, options = {}) {
    const { pushState = true, fetchOptions = {}, skipScroll = false, preserveFocus = false } = options;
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
      swapContent(html, res.url || url, { pushState, skipScroll, preserveFocus });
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
    const submitter = event.submitter instanceof HTMLElement ? event.submitter : null;
    const submitBtn = submitter || form.querySelector('button[type="submit"], input[type="submit"]');
    if (submitBtn) submitBtn.setAttribute('aria-busy', 'true');

    let data;
    try {
      data = submitter ? new FormData(form, submitter) : new FormData(form);
    } catch {
      data = new FormData(form);
      if (submitter && submitter.name) data.append(submitter.name, submitter.value || '');
    }

    if (method === 'GET') {
      const url = new URL(action, window.location.origin);
      for (const [k, v] of data.entries()) {
        if (typeof v === 'string') url.searchParams.set(k, v);
      }
      navigate(url.toString(), { pushState: true }).finally(() => {
        if (submitBtn) submitBtn.removeAttribute('aria-busy');
      });
    } else {
      navigate(action, {
        pushState: true,
        fetchOptions: { method: 'POST', body: data }
      }).finally(() => {
        if (submitBtn) submitBtn.removeAttribute('aria-busy');
      });
    }
  });

  function buildGetUrlFromForm(form) {
    const action = form.getAttribute('action') || window.location.href;
    const url = new URL(action, window.location.origin);
    const data = new FormData(form);
    for (const [k, v] of data.entries()) {
      if (typeof v === 'string') {
        if (v === '') url.searchParams.delete(k);
        else url.searchParams.set(k, v);
      }
    }
    if (url.searchParams.has('page')) url.searchParams.set('page', '1');
    return url.toString();
  }

  function submitGetFormLive(form) {
    if (!form || form.hasAttribute('data-no-ajax') || form.hasAttribute('data-no-live-ajax')) return;
    if (!form.closest(MAIN_SELECTOR)) return;
    const method = (form.getAttribute('method') || 'GET').toUpperCase();
    if (method !== 'GET') return;
    const targetUrl = buildGetUrlFromForm(form);
    if (!isInternalNavigableUrl(targetUrl)) return;
    navigate(targetUrl, { pushState: true, skipScroll: true, preserveFocus: true });
  }

  // Live debounced search on text/search/number inputs inside GET forms
  document.addEventListener('input', event => {
    const el = event.target;
    if (!(el instanceof HTMLInputElement)) return;
    if (el.type === 'checkbox' || el.type === 'radio' || el.type === 'file' || el.type === 'hidden') return;
    const form = el.form;
    if (!form || (form.getAttribute('method') || 'GET').toUpperCase() !== 'GET') return;
    if (!form.closest(MAIN_SELECTOR) || form.hasAttribute('data-no-ajax') || form.hasAttribute('data-no-live-ajax')) return;
    clearTimeout(liveTimer);
    liveTimer = setTimeout(() => submitGetFormLive(form), 320);
  });

  // Instant AJAX filter on select/date/checkbox changes inside GET forms
  document.addEventListener('change', event => {
    const el = event.target;
    if (!(el instanceof HTMLSelectElement || el instanceof HTMLInputElement)) return;
    if (el instanceof HTMLInputElement && el.type !== 'date' && el.type !== 'checkbox' && el.type !== 'radio') return;
    const form = el.form;
    if (!form || (form.getAttribute('method') || 'GET').toUpperCase() !== 'GET') return;
    if (!form.closest(MAIN_SELECTOR) || form.hasAttribute('data-no-ajax') || form.hasAttribute('data-no-live-ajax')) return;
    clearTimeout(liveTimer);
    submitGetFormLive(form);
  });

  // Handle browser back/forward
  window.addEventListener('popstate', () => {
    navigate(window.location.href, { pushState: false });
  });

  window.cmsAjax = { navigate };
})(window, document);
