(function () {
    'use strict';

    document.addEventListener('DOMContentLoaded', function () {
        var wrap = document.querySelector('.card-nav-wrap');
        var nav = document.getElementById('anbCardNav');
        var panel = document.getElementById('anbCardNavPanel');
        var menuBtn = document.getElementById('anbCardNavMenuBtn');
        var content = document.getElementById('anbCardNavContent');
        if (!nav || !panel || !menuBtn || !content) return;

        var BAR_H = 62;
        var isOpen = false;
        var closeTimer = null;
        var lastScrollY = window.scrollY || 0;

        function setOpen(next) {
            isOpen = !!next;
            if (closeTimer) {
                clearTimeout(closeTimer);
                closeTimer = null;
            }

            menuBtn.setAttribute('aria-expanded', isOpen ? 'true' : 'false');
            content.setAttribute('aria-hidden', isOpen ? 'false' : 'true');

            if (isOpen) {
                if (wrap) wrap.classList.remove('is-hidden');
                nav.setAttribute('data-shown', '');
                var totalH = BAR_H + content.scrollHeight;
                nav.setAttribute('data-open', '');
                panel.style.height = totalH + 'px';
            } else {
                nav.removeAttribute('data-open');
                panel.style.height = BAR_H + 'px';
                closeTimer = setTimeout(function () {
                    if (!isOpen) nav.removeAttribute('data-shown');
                }, 460);
            }
        }

        window.addEventListener('scroll', function () {
            if (!wrap || isOpen) return;
            var currentY = window.scrollY || 0;
            if (currentY <= 40) {
                wrap.classList.remove('is-hidden');
            } else if (currentY > lastScrollY + 6 && currentY > 70) {
                wrap.classList.add('is-hidden');
            } else if (currentY < lastScrollY - 6) {
                wrap.classList.remove('is-hidden');
            }
            lastScrollY = currentY;
        }, { passive: true });

        menuBtn.addEventListener('click', function (e) {
            e.stopPropagation();
            setOpen(!isOpen);
        });

        content.querySelectorAll('a').forEach(function (link) {
            link.addEventListener('click', function () {
                setOpen(false);
            });
        });

        document.addEventListener('click', function (e) {
            if (isOpen && !nav.contains(e.target)) {
                setOpen(false);
            }
        });

        document.addEventListener('keydown', function (e) {
            if (e.key === 'Escape' && isOpen) {
                setOpen(false);
            }
        });

        window.addEventListener('resize', function () {
            if (isOpen) {
                panel.style.height = (BAR_H + content.scrollHeight) + 'px';
            }
        });
    });
})();
