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

        // React Bits Magnet physics engine applied to CardNav items
        initNavbarMagnet(nav);
    });

    function initNavbarMagnet(navRoot) {
        if (!navRoot) return;
        var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        if (reduce) return;

        var DEFAULT_SPRING = { stiffness: 170, damping: 16, mass: 1 };
        var registry = new Set();
        var field = { pointer: null, owner: null };

        function smoothstep(edge0, edge1, value) {
            var t = Math.min(1, Math.max(0, (value - edge0) / (edge1 - edge0)));
            return t * t * (3 - 2 * t);
        }

        function reach(rect, pointer) {
            var dx = pointer.x - (rect.left + rect.width / 2);
            var dy = pointer.y - (rect.top + rect.height / 2);
            var outside = Math.hypot(
                Math.max(0, Math.abs(dx) - rect.width / 2),
                Math.max(0, Math.abs(dy) - rect.height / 2)
            );
            return { dx: dx, dy: dy, outside: outside };
        }

        function arbitrate() {
            var winner = null;
            var nearest = Infinity;
            var closest = Infinity;
            registry.forEach(function (entry) {
                var s = entry.settings;
                var near = null;
                if (field.pointer) {
                    var rect = entry.wrapper.getBoundingClientRect();
                    if (rect.width > 0 && rect.height > 0) {
                        near = reach(rect, field.pointer);
                        if (near.outside > s.padding) near = null;
                    }
                }
                if (!s.exclusive) {
                    if (near || entry.active) entry.wake();
                    return;
                }
                if (!near) return;
                var center = Math.hypot(near.dx, near.dy);
                if (near.outside < nearest || (near.outside === nearest && center < closest)) {
                    winner = entry;
                    nearest = near.outside;
                    closest = center;
                }
            });
            var previous = field.owner;
            field.owner = winner;
            if (previous && previous !== winner) previous.wake();
            if (winner) winner.wake();
        }

        function mountMagnet(wrapper, inner, opts) {
            var s = {
                padding: opts.padding !== undefined ? opts.padding : 52,
                strength: opts.magnetStrength !== undefined ? opts.magnetStrength : 3.2,
                maxOffset: opts.maxOffset !== undefined ? opts.maxOffset : 10,
                exclusive: opts.exclusive !== undefined ? opts.exclusive : true,
                tilt: opts.tilt !== undefined ? opts.tilt : 4,
                scale: opts.scale !== undefined ? opts.scale : 1.04,
                stiffness: DEFAULT_SPRING.stiffness,
                damping: DEFAULT_SPRING.damping,
                mass: DEFAULT_SPRING.mass
            };

            inner.style.willChange = 'transform';

            var current = { x: 0, y: 0, tiltX: 0, tiltY: 0, scale: 1 };
            var velocity = { x: 0, y: 0, tiltX: 0, tiltY: 0, scale: 0 };
            var active = false;
            var raf = 0;
            var last = 0;

            function solve(target, dt) {
                var resting = true;
                var keys = ['x', 'y', 'tiltX', 'tiltY', 'scale'];
                for (var i = 0; i < keys.length; i++) {
                    var key = keys[i];
                    var force = s.stiffness * (target[key] - current[key]) - s.damping * velocity[key];
                    velocity[key] += (force / s.mass) * dt;
                    current[key] += velocity[key] * dt;
                    var epsilon = key === 'scale' ? 0.001 : 0.05;
                    if (Math.abs(target[key] - current[key]) > epsilon || Math.abs(velocity[key]) > epsilon) {
                        resting = false;
                    }
                }
                return resting;
            }

            function measure() {
                var target = { x: 0, y: 0, tiltX: 0, tiltY: 0, scale: 1 };
                if (!field.pointer) return { target: target, engaged: false };
                if (s.exclusive && field.owner !== entry) return { target: target, engaged: false };
                var rect = wrapper.getBoundingClientRect();
                var r = reach(rect, field.pointer);
                if (r.outside > s.padding) return { target: target, engaged: false };
                var pull = s.padding > 0 ? 1 - smoothstep(s.padding * 0.5, s.padding, r.outside) : 1;
                var x = (r.dx / s.strength) * pull;
                var y = (r.dy / s.strength) * pull;
                if (s.maxOffset) {
                    var len = Math.hypot(x, y);
                    if (len > s.maxOffset) {
                        x *= s.maxOffset / len;
                        y *= s.maxOffset / len;
                    }
                }
                var nx = Math.max(-1, Math.min(1, r.dx / Math.max(rect.width / 2, 1)));
                var ny = Math.max(-1, Math.min(1, r.dy / Math.max(rect.height / 2, 1)));
                target.x = x;
                target.y = y;
                target.tiltX = -ny * s.tilt * pull;
                target.tiltY = nx * s.tilt * pull;
                target.scale = 1 + (s.scale - 1) * pull;
                return { target: target, engaged: true };
            }

            function apply() {
                var turned = Math.abs(current.tiltX) > 0.01 || Math.abs(current.tiltY) > 0.01;
                inner.style.transform = 'translate3d(' + current.x.toFixed(2) + 'px, ' + current.y.toFixed(2) + 'px, 0)' +
                    (turned ? ' perspective(800px) rotateX(' + current.tiltX.toFixed(2) + 'deg) rotateY(' + current.tiltY.toFixed(2) + 'deg)' : '') +
                    (Math.abs(current.scale - 1) > 0.0005 ? ' scale(' + current.scale.toFixed(4) + ')' : '');
            }

            function frame(now) {
                raf = 0;
                var dt = last ? Math.min((now - last) / 1000, 1 / 30) : 1 / 60;
                last = now;
                var res = measure();
                if (res.engaged !== active) {
                    active = res.engaged;
                    entry.active = res.engaged;
                    if (res.engaged) wrapper.setAttribute('data-magnet-active', '');
                    else wrapper.removeAttribute('data-magnet-active');
                }
                var steps = Math.ceil(dt / (1 / 120));
                var resting = true;
                for (var i = 0; i < steps; i++) {
                    if (!solve(res.target, dt / steps)) resting = false;
                }
                if (resting) {
                    current.x = res.target.x; current.y = res.target.y;
                    current.tiltX = res.target.tiltX; current.tiltY = res.target.tiltY;
                    current.scale = res.target.scale;
                    velocity.x = 0; velocity.y = 0; velocity.tiltX = 0; velocity.tiltY = 0; velocity.scale = 0;
                }
                apply();
                if (!resting) raf = requestAnimationFrame(frame);
                else last = 0;
            }

            function wake() {
                if (!raf) raf = requestAnimationFrame(frame);
            }

            var entry = { wrapper: wrapper, settings: s, wake: wake, active: false };
            registry.add(entry);
        }

        // Attach to Menu, Brand Logo (wrapped inner to preserve center translate), Theme toggle, Sign In, Get Started, and dropdown links
        var directTargets = navRoot.querySelectorAll('.card-nav__menu, .card-nav__icon-btn, .card-nav__signin, .card-nav__cta');
        directTargets.forEach(function (el) {
            mountMagnet(el, el, { padding: 48, magnetStrength: 3.0, maxOffset: 10, tilt: 5, scale: 1.05 });
        });

        var logo = navRoot.querySelector('.card-nav__logo');
        if (logo) {
            var logoInner = document.createElement('span');
            logoInner.style.cssText = 'display:inline-flex;align-items:center;gap:inherit;will-change:transform;';
            while (logo.firstChild) logoInner.appendChild(logo.firstChild);
            logo.appendChild(logoInner);
            mountMagnet(logo, logoInner, { padding: 54, magnetStrength: 3.4, maxOffset: 9, tilt: 4, scale: 1.04 });
        }

        navRoot.querySelectorAll('.card-nav__link').forEach(function (link) {
            mountMagnet(link, link, { padding: 28, magnetStrength: 4.0, maxOffset: 6, tilt: 0, scale: 1.02 });
        });

        window.addEventListener('pointermove', function (e) {
            if (e.pointerType === 'touch') return;
            field.pointer = { x: e.clientX, y: e.clientY };
            arbitrate();
        }, { passive: true });
        window.addEventListener('scroll', arbitrate, { passive: true, capture: true });
        document.documentElement.addEventListener('pointerleave', function () {
            field.pointer = null;
            arbitrate();
        });
        window.addEventListener('blur', function () {
            field.pointer = null;
            arbitrate();
        });
    }
})();
