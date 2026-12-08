(function () {
    'use strict';

    document.addEventListener('DOMContentLoaded', function () {
        initLandingDefaultTheme();
        initLaptopScrollReveal();
        initCosmicParticles();
        initWorkspaceTabs();
        initIsoStack();
        initStatsBand();
        initPricing13();
        initFaq9();
        initFaqAccordion();
    });

    function initLandingDefaultTheme() {
        // On the public outer dashboard, default to dark cosmic unless the user explicitly picked light
        var saved = null;
        try { saved = localStorage.getItem('cms-theme'); } catch (e) { }
        if (!saved && document.body.dataset.cmsLanding === 'true') {
            document.documentElement.setAttribute('data-theme', 'dark');
            var host = document.getElementById('theme-toggle-icon');
            if (host) {
                host.innerHTML = '<i data-lucide="sun" class="w-4 h-4"></i>';
                if (window.lucide) window.lucide.createIcons({ root: host });
            }
        }
    }

    function initLaptopScrollReveal() {
        var stage = document.getElementById('cosmicLaptopStage');
        var wrapper = document.getElementById('cosmicLaptopWrapper');
        var lid = document.getElementById('cosmicLaptopLid');
        var screen = document.getElementById('cosmicLaptopScreen');
        var deck = document.querySelector('.cosmic-laptop-deck');
        if (!wrapper || !lid) return;

        var reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        if (reduceMotion) {
            lid.style.transform = 'rotateX(0deg) scale(1)';
            if (screen) screen.style.opacity = '1';
            if (deck) { deck.style.opacity = '1'; deck.style.transform = 'rotateX(52deg) scaleY(1)'; }
            return;
        }

        var hinge = document.querySelector('.cosmic-laptop-hinge');

        function updateLaptop() {
            var progress = 0;
            if (stage && window.innerWidth >= 1024) {
                var stageRect = stage.getBoundingClientRect();
                var scrollable = Math.max(1, stage.offsetHeight - window.innerHeight);
                // Stay closed (0) until stage pins near top, then open smoothly over the sticky range
                var raw = (-stageRect.top + 88) / (scrollable * 0.85);
                progress = Math.max(0, Math.min(1, raw));
            } else {
                var rect = wrapper.getBoundingClientRect();
                var vh = window.innerHeight || document.documentElement.clientHeight;
                var rawMob = (vh * 0.55 - rect.top) / (vh * 0.45);
                progress = Math.max(0, Math.min(1, rawMob));
            }

            var eased = progress < 0.5
                ? 2 * progress * progress
                : 1 - Math.pow(-2 * progress + 2, 2) / 2;
            var angle = -176 * (1 - eased);
            var rad = (angle * Math.PI) / 180;
            var scale = 0.92 + 0.08 * eased;
            var lidHeight = lid.offsetHeight || 440;
            var offsetY = -(lidHeight * 0.90) * ((1 - Math.cos(rad)) / 2);

            wrapper.style.transform = 'translateY(' + offsetY.toFixed(1) + 'px) scale(' + scale.toFixed(3) + ')';
            lid.style.transform = 'rotateX(' + angle.toFixed(2) + 'deg)';
            if (screen) {
                screen.style.opacity = angle > -90 ? '1' : '0';
            }

            var deckProg = angle > -95 ? Math.max(0, Math.min(1, (angle + 95) / 95)) : 0;
            if (hinge) {
                hinge.style.opacity = deckProg > 0.02 ? Math.min(1, deckProg * 1.6).toFixed(2) : '0';
            }
            if (deck) {
                if (deckProg > 0) {
                    deck.style.opacity = Math.min(1, deckProg * 1.35).toFixed(2);
                    deck.style.transform = 'rotateX(' + (78 - 26 * deckProg).toFixed(1) + 'deg) scaleY(' + (0.2 + 0.8 * deckProg).toFixed(3) + ')';
                } else {
                    deck.style.opacity = '0';
                    deck.style.transform = 'rotateX(78deg) scaleY(0.15)';
                }
            }
        }

        updateLaptop();
        window.addEventListener('scroll', updateLaptop, { passive: true });
        window.addEventListener('resize', updateLaptop, { passive: true });

        // Smooth scroll for hero/footer anchor links
        document.querySelectorAll('a[href^="#"]').forEach(function (anchor) {
            anchor.addEventListener('click', function (e) {
                var id = anchor.getAttribute('href');
                if (!id || id.length < 2) return;
                var target = document.querySelector(id);
                if (target) {
                    e.preventDefault();
                    target.scrollIntoView({ behavior: 'smooth', block: 'start' });
                }
            });
        });
    }

    function initCosmicParticles() {
        var canvas = document.getElementById('cosmicParticles');
        if (!canvas) return;

        var ctx = canvas.getContext('2d');
        if (!ctx) return;

        var reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        var filaments = [];
        var motes = [];
        var filamentCount = 16;
        var moteCount = 28;
        var time = 0;

        var mouse = { x: 0.5, y: 0.45, targetX: 0.5, targetY: 0.45, active: false };

        function resize() {
            var dpr = Math.min(window.devicePixelRatio || 1, 2);
            var w = canvas.parentElement.offsetWidth || window.innerWidth;
            var h = canvas.parentElement.offsetHeight || 760;
            canvas.width = Math.floor(w * dpr);
            canvas.height = Math.floor(h * dpr);
            canvas.style.width = w + 'px';
            canvas.style.height = h + 'px';
            ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        }

        function seed() {
            var w = canvas.parentElement.offsetWidth || window.innerWidth;
            var h = canvas.parentElement.offsetHeight || 760;
            filaments = [];
            for (var i = 0; i < filamentCount; i++) {
                var ratio = i / Math.max(1, filamentCount - 1);
                filaments.push({
                    baseY: h * (0.14 + ratio * 0.62),
                    amp1: 28 + Math.random() * 54,
                    amp2: 18 + Math.random() * 38,
                    freq1: 0.0022 + Math.random() * 0.0018,
                    freq2: 0.0042 + Math.random() * 0.0025,
                    phase: Math.random() * Math.PI * 2,
                    speed: (0.008 + Math.random() * 0.01) * (i % 2 === 0 ? 1 : -1),
                    width: 1.0 + Math.random() * 1.6,
                    alpha: 0.14 + Math.random() * 0.28,
                    hueShift: i % 3 // 0: blue, 1: cyan, 2: indigo
                });
            }

            motes = [];
            for (var j = 0; j < moteCount; j++) {
                motes.push({
                    x: Math.random() * w,
                    y: Math.random() * h * 0.82,
                    r: 0.8 + Math.random() * 1.6,
                    vx: 0.15 + Math.random() * 0.35,
                    vy: (Math.random() - 0.5) * 0.18,
                    alpha: 0.18 + Math.random() * 0.45
                });
            }
        }

        function getStrokeColor(hueShift, alpha, isLight) {
            if (isLight) {
                if (hueShift === 1) return 'rgba(2, 132, 199, ' + (alpha * 0.65) + ')';
                if (hueShift === 2) return 'rgba(79, 70, 229, ' + (alpha * 0.6) + ')';
                return 'rgba(37, 99, 235, ' + (alpha * 0.7) + ')';
            }
            if (hueShift === 1) return 'rgba(34, 211, 238, ' + alpha + ')';
            if (hueShift === 2) return 'rgba(129, 140, 248, ' + alpha + ')';
            return 'rgba(96, 165, 250, ' + alpha + ')';
        }

        function drawFrame() {
            var w = canvas.parentElement.offsetWidth || window.innerWidth;
            var h = canvas.parentElement.offsetHeight || 760;
            ctx.clearRect(0, 0, w, h);

            var isLight = document.documentElement.getAttribute('data-theme') === 'light';
            mouse.x += (mouse.targetX - mouse.x) * 0.05;
            mouse.y += (mouse.targetY - mouse.y) * 0.05;

            var mx = mouse.x * w;
            var my = mouse.y * h;

            // Draw luminous filaments
            for (var i = 0; i < filaments.length; i++) {
                var f = filaments[i];
                var breathe = 0.78 + 0.22 * Math.sin(time * 0.9 + f.phase);
                var step = 28;

                // Soft outer glow pass
                ctx.beginPath();
                for (var x = -20; x <= w + 20; x += step) {
                    var wave = Math.sin(x * f.freq1 + time * f.speed * 60 + f.phase) * f.amp1
                             + Math.cos(x * f.freq2 - time * f.speed * 40 + f.phase) * f.amp2;
                    var y = f.baseY + wave;

                    if (mouse.active) {
                        var dx = x - mx;
                        var dy = y - my;
                        var dist = Math.sqrt(dx * dx + dy * dy);
                        if (dist < 260) {
                            var pull = (1 - dist / 260);
                            y += (my - y) * pull * 0.24;
                        }
                    }

                    if (x === -20) ctx.moveTo(x, y);
                    else ctx.lineTo(x, y);
                }

                ctx.strokeStyle = getStrokeColor(f.hueShift, f.alpha * 0.35 * breathe, isLight);
                ctx.lineWidth = f.width * 4.5;
                ctx.lineCap = 'round';
                ctx.stroke();

                // Crisp luminous core pass
                ctx.strokeStyle = getStrokeColor(f.hueShift, f.alpha * breathe, isLight);
                ctx.lineWidth = f.width;
                ctx.stroke();
            }

            // Draw subtle drifting light motes
            for (var j = 0; j < motes.length; j++) {
                var m = motes[j];
                ctx.fillStyle = getStrokeColor(j % 3, m.alpha, isLight);
                ctx.beginPath();
                ctx.arc(m.x, m.y, m.r, 0, Math.PI * 2);
                ctx.fill();

                if (!reduceMotion) {
                    m.x += m.vx;
                    m.y += m.vy;
                    if (m.x > w + 10) m.x = -10;
                    if (m.y < 0 || m.y > h) m.vy *= -1;
                }
            }

            if (!reduceMotion) {
                time += 0.016;
                window.requestAnimationFrame(drawFrame);
            }
        }

        var hero = canvas.parentElement;
        if (hero) {
            hero.addEventListener('mousemove', function (e) {
                var rect = hero.getBoundingClientRect();
                mouse.targetX = (e.clientX - rect.left) / Math.max(1, rect.width);
                mouse.targetY = (e.clientY - rect.top) / Math.max(1, rect.height);
                mouse.active = true;
            });
            hero.addEventListener('mouseleave', function () {
                mouse.active = false;
            });
        }

        resize();
        seed();
        drawFrame();
        window.addEventListener('resize', function () {
            resize();
            seed();
            if (reduceMotion) drawFrame();
        });
    }

    function initWorkspaceTabs() {
        var section = document.getElementById('section-workspace');
        var steps = document.querySelectorAll('.workspace-step-item');
        var rotor = document.getElementById('workspaceCubeRotor');
        var cards = document.querySelectorAll('.workspace-cube-card');
        if (!steps.length || !rotor || !cards.length) return;

        var activeIdx = 0;

        function setStep(idx) {
            idx = Math.max(0, Math.min(cards.length - 1, idx));
            activeIdx = idx;
            steps.forEach(function (s, i) {
                s.classList.toggle('active', i === idx);
            });
        }

        function setCubeAngle(angleDeg) {
            rotor.style.transform = 'translateZ(-215px) rotateX(' + angleDeg.toFixed(2) + 'deg)';
        }

        steps.forEach(function (step, i) {
            step.addEventListener('click', function () {
                if (section && window.innerWidth >= 1024) {
                    var rect = section.getBoundingClientRect();
                    var sectionTop = window.scrollY + rect.top;
                    var scrollable = Math.max(1, section.offsetHeight - window.innerHeight);
                    var targetY = sectionTop + (i / Math.max(1, cards.length - 1)) * scrollable * 0.94;
                    window.scrollTo({ top: targetY, behavior: 'smooth' });
                } else {
                    setStep(i);
                    setCubeAngle(i * 90);
                }
            });
        });

        function onScroll() {
            if (!section || window.innerWidth < 1024) return;
            var rect = section.getBoundingClientRect();
            var scrollable = section.offsetHeight - window.innerHeight;
            if (scrollable <= 0) return;

            var progress = Math.max(0, Math.min(1, -rect.top / scrollable));
            // Continuous 3D dice rotation from 0deg -> 270deg across the 4 faces
            setCubeAngle(progress * 270);

            var idx = Math.min(cards.length - 1, Math.round(progress * (cards.length - 1)));
            if (idx !== activeIdx) {
                setStep(idx);
            }
        }

        setStep(0);
        setCubeAngle(0);
        window.addEventListener('scroll', onScroll, { passive: true });
        window.addEventListener('resize', onScroll, { passive: true });
    }

    function initIsoStack() {
        var layers = document.querySelectorAll('.iso-layer-card');
        var archSteps = document.querySelectorAll('.arch-step-item');
        if (!layers.length || !archSteps.length) return;

        function selectLayer(idx) {
            layers.forEach(function (l) { l.classList.toggle('active', l.getAttribute('data-layer') === idx); });
            archSteps.forEach(function (a) { a.classList.toggle('active', a.getAttribute('data-layer') === idx); });
        }

        layers.forEach(function (l) {
            l.addEventListener('click', function () { selectLayer(l.getAttribute('data-layer')); });
        });
        archSteps.forEach(function (a) {
            a.addEventListener('click', function () { selectLayer(a.getAttribute('data-layer')); });
        });
    }

    function initFaqAccordion() {
        var items = document.querySelectorAll('.cosmic-faq-item');
        if (!items.length) return;

        items.forEach(function (item) {
            var btn = item.querySelector('.cosmic-faq-btn');
            if (!btn) return;
            btn.addEventListener('click', function () {
                var wasOpen = item.classList.contains('open');
                items.forEach(function (other) {
                    other.classList.remove('open');
                    var ic = other.querySelector('.cosmic-faq-icon');
                    if (ic) ic.textContent = '+';
                });
                if (!wasOpen) {
                    item.classList.add('open');
                    var ic = item.querySelector('.cosmic-faq-icon');
                    if (ic) ic.textContent = '−';
                }
            });
        });
    }

    function initStatsBand() {
        var nums = document.querySelectorAll('.stats-band-num');
        if (!nums.length) return;
        var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        if (reduce || !('IntersectionObserver' in window)) return;

        var band = document.getElementById('section-stats-band');
        if (!band) return;

        var io = new IntersectionObserver(function (entries) {
            if (!entries.some(function (e) { return e.isIntersecting; })) return;
            io.disconnect();

            nums.forEach(function (el) {
                var target = parseFloat(el.dataset.target || '0');
                var decimals = parseInt(el.dataset.decimals || '0', 10);
                var prefix = el.dataset.prefix || '';
                var suffix = el.dataset.suffix || '';
                var start = performance.now();
                var dur = 900;

                function step(now) {
                    var p = Math.min(1, (now - start) / dur);
                    var eased = 1 - Math.pow(1 - p, 3);
                    var val = (target * eased).toFixed(decimals);
                    el.textContent = prefix + val + suffix;
                    if (p < 1) requestAnimationFrame(step);
                }
                requestAnimationFrame(step);
            });
        }, { threshold: 0.25 });
        io.observe(band);
    }

    function initFaq9() {
        var tabs = document.querySelectorAll('.faq9-tab');
        var groups = document.querySelectorAll('.faq9-group');
        if (!tabs.length || !groups.length) return;

        tabs.forEach(function (tab) {
            tab.addEventListener('click', function () {
                var cat = tab.getAttribute('data-faq-cat');
                tabs.forEach(function (t) {
                    var on = t === tab;
                    t.classList.toggle('is-active', on);
                    t.setAttribute('aria-selected', on ? 'true' : 'false');
                });
                groups.forEach(function (g) {
                    g.classList.toggle('is-active', g.getAttribute('data-faq-group') === cat);
                });
            });
        });

        document.querySelectorAll('.faq9-item').forEach(function (item) {
            var btn = item.querySelector('.faq9-trigger');
            if (!btn) return;
            btn.addEventListener('click', function () {
                var group = item.closest('.faq9-group');
                var wasOpen = item.classList.contains('open');
                if (group) {
                    group.querySelectorAll('.faq9-item').forEach(function (other) {
                        other.classList.remove('open');
                    });
                }
                if (!wasOpen) item.classList.add('open');
            });
        });
    }

    function initPricing13() {
        var options = document.querySelectorAll('.pricing13-option');
        if (!options.length) return;

        var nameEl = document.getElementById('p13Name');
        var recEl = document.getElementById('p13RecBadge');
        var descEl = document.getElementById('p13Desc');
        var priceEl = document.getElementById('p13Price');
        var cycleEl = document.getElementById('p13Cycle');
        var stuEl = document.getElementById('p13Students');
        var staffEl = document.getElementById('p13Staff');
        var storEl = document.getElementById('p13Storage');
        var modsEl = document.getElementById('p13Modules');
        var ctaEl = document.getElementById('p13Cta');

        options.forEach(function (opt) {
            opt.addEventListener('click', function () {
                options.forEach(function (o) { o.classList.remove('is-selected'); });
                opt.classList.add('is-selected');

                var cycle = window.currentBillingCycle || 'Annual';
                var isAnnual = cycle === 'Annual';

                if (nameEl) nameEl.textContent = opt.dataset.planName || '';
                if (recEl) recEl.classList.toggle('hidden', opt.dataset.planRecommended !== 'true');
                if (descEl) descEl.textContent = opt.dataset.planDesc || '';
                if (priceEl) priceEl.textContent = isAnnual ? opt.dataset.planAnnual : opt.dataset.planMonthly;
                if (cycleEl) cycleEl.textContent = isAnnual ? '/ year' : '/ month';
                if (stuEl) stuEl.textContent = opt.dataset.planStudents || '';
                if (staffEl) staffEl.textContent = opt.dataset.planStaff || '';
                if (storEl) storEl.textContent = opt.dataset.planStorage || '';

                if (modsEl) {
                    var mods = [];
                    var labels = window.CMS_MODULE_LABELS || {};
                    try { mods = JSON.parse(opt.dataset.planModules || '[]'); } catch (e) { }
                    modsEl.innerHTML = mods.map(function (m) {
                        var text = labels[m] || labels[String(m).toUpperCase()] || m;
                        return '<li class="flex items-center gap-2"><span class="text-emerald-500 font-bold">&#10003;</span><span class="text-xs font-medium"></span></li>';
                    }).join('');
                    var items = modsEl.querySelectorAll('li span:last-child');
                    for (var idx = 0; idx < items.length; idx++) {
                        var code = mods[idx];
                        items[idx].textContent = labels[code] || labels[String(code).toUpperCase()] || code;
                    }
                }

                if (ctaEl) {
                    ctaEl.textContent = 'Start with ' + (opt.dataset.planName || 'Plan');
                    ctaEl.href = '/Onboarding?planId=' + encodeURIComponent(opt.dataset.planId) + '&cycle=' + encodeURIComponent(cycle);
                }
            });
        });
    }
})();
