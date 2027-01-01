// app.js — splash control, fixed header state, hero slider, chapter showcase, filters, lightbox, mobile nav
(function () {
  var doc = document.documentElement;
  var body = document.body;

  // ---- preloader (silent cinematic title sequence) ----
  var splash = document.getElementById('boot-splash');
  if (splash && doc.classList.contains('splash-on')) {
    window.__lfsSplashReady = true;
    var splashRoot = document.documentElement;
    var splashReduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    var splashStatic = splashRoot.classList.contains('splash-static') || splashReduce;
    var SPLASH_KEY = 'lfs_preloader_v1';
    var SPLASH_SEQ_MS = 3600;
    var splashEnter = splash.querySelector('.splash-enter');
    var splashSkip = splash.querySelector('.splash-skip');
    var splashGrain = splash.querySelector('.splash-grain');
    var splashSnow = splash.querySelector('.splash-snow');
    var splashState = 'gate';
    var splashSeqTimer = null;
    var splashRemoveTimer = null;
    var stopSnow = null;
    var inertNodes = [];

    function setBackgroundInert(on) {
      if (!('inert' in HTMLElement.prototype)) return;
      if (on) {
        if (inertNodes.length) return;
        var nodes = document.querySelectorAll('.site-header, main > :not(#boot-splash), .site-footer');
        Array.prototype.forEach.call(nodes, function (el) { inertNodes.push(el); el.inert = true; });
      } else {
        inertNodes.forEach(function (el) { el.inert = false; });
        inertNodes = [];
      }
    }
    function markPreloaderSeen() {
      try { localStorage.setItem(SPLASH_KEY, '1'); } catch (e) {
        try { sessionStorage.setItem(SPLASH_KEY, '1'); } catch (e2) {}
      }
    }
    function startGrain() {
      if (splashStatic || !splashGrain) return;
      var canvas = document.createElement('canvas');
      canvas.width = 160; canvas.height = 160;
      var ctx = canvas.getContext && canvas.getContext('2d');
      if (!ctx) return;
      var img = ctx.createImageData(160, 160);
      for (var i = 0; i < img.data.length; i += 4) {
        var v = Math.random() < 0.5 ? 255 : 0;
        img.data[i] = v; img.data[i + 1] = v; img.data[i + 2] = v;
        img.data[i + 3] = Math.floor(Math.random() * 34);
      }
      ctx.putImageData(img, 0, 0);
      try { splashGrain.style.backgroundImage = 'url("' + canvas.toDataURL('image/png') + '")'; } catch (e) {}
    }
    function startSnow() {
      if (splashStatic || !splashSnow || !splashSnow.getContext) return;
      var ctx = splashSnow.getContext('2d');
      if (!ctx) return;
      var star = getComputedStyle(splashRoot).getPropertyValue('--star-0').trim() || 'rgb(244, 251, 255)';
      var vw = 0, vh = 0, dpr = 1, flakes = [], raf = 0, running = true, last = 0;
      function resize() {
        vw = window.innerWidth || 1; vh = window.innerHeight || 1;
        dpr = Math.min(window.devicePixelRatio || 1, 2);
        splashSnow.width = Math.round(vw * dpr); splashSnow.height = Math.round(vh * dpr);
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      }
      resize();
      window.addEventListener('resize', resize, { passive: true });
      var count = vw < 700 ? 24 : 52;
      for (var i = 0; i < count; i++) {
        flakes.push({ x: Math.random() * vw, y: Math.random() * vh, r: 0.5 + Math.random() * 1.7, vx: -0.22 + Math.random() * 0.44, vy: 0.2 + Math.random() * 0.55, a: 0.14 + Math.random() * 0.36, phase: Math.random() * Math.PI * 2 });
      }
      function frame(now) {
        if (!running) return;
        var t = now || 0;
        var dt = last ? Math.min(48, t - last) / 16.67 : 1;
        last = t;
        ctx.clearRect(0, 0, vw, vh);
        ctx.fillStyle = star;
        for (var j = 0; j < flakes.length; j++) {
          var f = flakes[j];
          f.x += (f.vx + Math.sin(t * 0.00045 + f.phase) * 0.16) * dt;
          f.y += f.vy * dt;
          if (f.y > vh + 8) { f.y = -8; f.x = Math.random() * vw; }
          if (f.x < -8) f.x = vw + 8;
          if (f.x > vw + 8) f.x = -8;
          ctx.globalAlpha = f.a;
          ctx.beginPath();
          ctx.arc(f.x, f.y, f.r, 0, Math.PI * 2);
          ctx.fill();
        }
        ctx.globalAlpha = 1;
        raf = requestAnimationFrame(frame);
      }
      raf = requestAnimationFrame(frame);
      stopSnow = function () {
        running = false;
        cancelAnimationFrame(raf);
        ctx.clearRect(0, 0, vw, vh);
        window.removeEventListener('resize', resize);
        stopSnow = null;
      };
    }
    function finishPreloader() {
      if (!splash || splashState === 'leaving' || splashState === 'done') return;
      splashState = 'leaving';
      window.clearTimeout(splashSeqTimer);
      window.clearTimeout(splashRemoveTimer);
      if (stopSnow) stopSnow();
      markPreloaderSeen();
      splash.classList.add('splash-leaving');
      splashRoot.classList.remove('splash-on', 'splash-static');
      setBackgroundInert(false);
      document.removeEventListener('keydown', onPreloaderKey);
      try {
        var prevBehavior = splashRoot.style.scrollBehavior;
        splashRoot.style.scrollBehavior = 'auto';
        window.scrollTo(0, 0);
        splashRoot.style.scrollBehavior = prevBehavior;
      } catch (e) {}
      if (typeof window.__lfsStartHero === 'function') window.__lfsStartHero();
      splashRemoveTimer = window.setTimeout(function () {
        if (splash && splash.parentNode) splash.parentNode.removeChild(splash);
        splash = null;
        splashState = 'done';
      }, 380);
    }
    function startSequence() {
      if (!splash || splashState !== 'gate') return;
      splashState = 'sequence';
      markPreloaderSeen();
      splash.setAttribute('data-state', 'sequence');
      if (splashSkip) { window.setTimeout(function () { try { splashSkip.focus({ preventScroll: true }); } catch (e) {} }, 0); }
      splashSeqTimer = window.setTimeout(function () { finishPreloader(); }, SPLASH_SEQ_MS);
    }
    function onPreloaderKey(e) {
      if (!splash) return;
      if (e.key === 'Escape') { e.preventDefault(); finishPreloader(); return; }
      if (splashState === 'sequence' && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); finishPreloader(); return; }
      if (splashState === 'gate' && (e.key === 'Enter' || e.key === ' ')) {
        var active = document.activeElement;
        if (active && active.closest && active.closest('a')) return;
        e.preventDefault();
        if (active === splashSkip) finishPreloader();
        else if (splashStatic) finishPreloader();
        else startSequence();
        return;
      }
      if (e.key === 'Tab') {
        var focusables = [];
        if (splashState === 'gate' && splashEnter) focusables.push(splashEnter);
        if (splashSkip) focusables.push(splashSkip);
        if (!focusables.length) { e.preventDefault(); return; }
        var idx = focusables.indexOf(document.activeElement);
        e.preventDefault();
        if (e.shiftKey) focusables[(idx <= 0 ? focusables.length : idx) - 1].focus();
        else focusables[(idx + 1) % focusables.length].focus();
      }
    }
    if (splashEnter) {
      splashEnter.addEventListener('click', function (e) {
        e.preventDefault();
        if (splashStatic) finishPreloader(); else startSequence();
      });
    }
    if (splashSkip) {
      splashSkip.addEventListener('click', function (e) { e.preventDefault(); finishPreloader(); });
    }
    document.addEventListener('keydown', onPreloaderKey);
    setBackgroundInert(true);
    startGrain();
    startSnow();
    window.setTimeout(function () {
      if (splash && splashState === 'gate') {
        try { splash.focus({ preventScroll: true }); } catch (e) {}
      }
    }, 60);
  }

  // ---- header on scroll ----
  var header = document.querySelector('.site-header');
  function onScroll() { if (header) header.classList.toggle('scrolled', window.scrollY > 24); }
  onScroll();
  window.addEventListener('scroll', onScroll, { passive: true });

  // ---- mobile nav ----
  var toggle = document.querySelector('.nav-toggle');
  if (toggle) {
    toggle.addEventListener('click', function () {
      var open = body.classList.toggle('nav-open');
      toggle.setAttribute('aria-expanded', open ? 'true' : 'false');
    });
    document.querySelectorAll('#site-nav a').forEach(function (a) {
      a.addEventListener('click', function () { body.classList.remove('nav-open'); toggle.setAttribute('aria-expanded', 'false'); });
    });
  }

  // ---- hero slider ----
  var hero = document.querySelector('[data-hero]');
  if (hero) {
    var slides = Array.prototype.slice.call(hero.querySelectorAll('[data-hero-slide]'));
    var dots = Array.prototype.slice.call(hero.querySelectorAll('[data-hero-dot]'));
    var idxEl = hero.querySelector('[data-hero-index]');
    var titleEl = hero.querySelector('[data-hero-title]');
    var enEl = hero.querySelector('[data-hero-en]');
    var subEl = hero.querySelector('[data-hero-sub]');
    var linkEl = hero.querySelector('[data-hero-link]');
    var cur = 0, heroTimer = null;
    var reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    function show(n) {
      cur = (n + slides.length) % slides.length;
      slides.forEach(function (s, i) { s.classList.toggle('is-active', i === cur); s.setAttribute('aria-hidden', i === cur ? 'false' : 'true'); });
      dots.forEach(function (d, i) { d.classList.toggle('is-active', i === cur); d.setAttribute('aria-current', i === cur ? 'true' : 'false'); });
      var a = slides[cur];
      if (idxEl) idxEl.textContent = ('0' + (cur + 1)) + ' / 0' + slides.length;
      if (titleEl) titleEl.textContent = a.getAttribute('data-title') || '';
      if (enEl) enEl.textContent = a.getAttribute('data-en') || '';
      if (subEl) subEl.textContent = a.getAttribute('data-sub') || '';
      if (linkEl) linkEl.setAttribute('href', a.getAttribute('data-href') || '#');
    }
    function schedule() {
      if (reduced) return;
      clearInterval(heroTimer);
      if (document.documentElement.classList.contains('splash-on')) return;
      heroTimer = setInterval(function () { show(cur + 1); }, 7200);
    }
    window.__lfsStartHero = schedule;
    hero.querySelectorAll('[data-hero-prev]').forEach(function (b) { b.addEventListener('click', function () { show(cur - 1); schedule(); }); });
    hero.querySelectorAll('[data-hero-next]').forEach(function (b) { b.addEventListener('click', function () { show(cur + 1); schedule(); }); });
    dots.forEach(function (d, i) { d.addEventListener('click', function () { show(i); schedule(); }); });
    show(0);
    schedule();
  }

  // ---- chapter showcase ----
  var showcase = document.querySelector('[data-showcase]');
  if (showcase) {
    var tabs = Array.prototype.slice.call(showcase.querySelectorAll('[data-chapter-tab]'));
    var art = showcase.querySelector('[data-c-art]');
    var num = showcase.querySelector('[data-c-num]');
    var title = showcase.querySelector('[data-c-title]');
    var en = showcase.querySelector('[data-c-en]');
    var desc = showcase.querySelector('[data-c-desc]');
    var kind = showcase.querySelector('[data-c-kind]');
    var size = showcase.querySelector('[data-c-size]');
    var waves = showcase.querySelector('[data-c-waves]');
    var diff = showcase.querySelector('[data-c-diff]');
    var linkEl = showcase.querySelector('[data-c-link]');
    var set = function (el, text) { if (el) el.textContent = text; };
    tabs.forEach(function (t) {
      t.addEventListener('click', function () {
        tabs.forEach(function (x) { x.classList.remove('is-active'); x.setAttribute('aria-pressed', 'false'); });
        t.classList.add('is-active'); t.setAttribute('aria-pressed', 'true');
        set(num, t.getAttribute('data-num'));
        set(title, t.getAttribute('data-title'));
        set(en, t.getAttribute('data-en'));
        set(desc, t.getAttribute('data-desc'));
        set(kind, t.getAttribute('data-kind'));
        set(size, t.getAttribute('data-size'));
        set(waves, t.getAttribute('data-waves'));
        set(diff, t.getAttribute('data-diff'));
        if (linkEl) linkEl.setAttribute('href', t.getAttribute('data-href'));
        if (art) {
          art.setAttribute('src', t.getAttribute('data-img'));
          art.setAttribute('alt', t.getAttribute('data-imgalt'));
          art.classList.remove('is-swap');
          void art.offsetWidth;
          art.classList.add('is-swap');
        }
      });
    });
  }

  // ---- filters (gallery, units) ----
  document.querySelectorAll('[data-filter-group]').forEach(function (group) {
    var buttons = Array.prototype.slice.call(group.querySelectorAll('[data-filter]'));
    var items = Array.prototype.slice.call(group.querySelectorAll('[data-tag-list]'));
    buttons.forEach(function (btn) {
      btn.addEventListener('click', function () {
        var f = btn.getAttribute('data-filter');
        buttons.forEach(function (b) { b.classList.toggle('active', b === btn); b.setAttribute('aria-pressed', b === btn ? 'true' : 'false'); });
        items.forEach(function (it) {
          var tags = it.getAttribute('data-tag-list') || '';
          var show = f === 'all' || tags.split(' ').indexOf(f) !== -1;
          it.hidden = !show;
        });
      });
    });
  });

  // ---- lightbox ----
  var lb = document.getElementById('lightbox');
  if (lb) {
    var lbImg = lb.querySelector('img');
    var lbCap = lb.querySelector('.lb-cap');
    document.querySelectorAll('.gallery-trigger').forEach(function (btn) {
      btn.addEventListener('click', function () {
        lbImg.src = btn.getAttribute('data-full');
        lbImg.alt = btn.getAttribute('data-alt') || '';
        lbCap.textContent = btn.getAttribute('data-caption') || '';
        if (lb.showModal) lb.showModal(); else lb.setAttribute('open', '');
      });
    });
    lb.addEventListener('click', function (e) { if (e.target === lb) lb.close(); });
    lb.querySelector('.lb-close').addEventListener('click', function () { lb.close(); });
  }

  // ---- constellation pointer layer ----
  (function initConstellation() {
    if (!document.body) return;
    if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    if (!window.requestAnimationFrame) return;
    var root = document.documentElement;
    function readVar(name) { return getComputedStyle(root).getPropertyValue(name).trim(); }
    var palette = {
      light: readVar('--ink-3') || 'rgb(18, 49, 77)',
      dark: readVar('--star-0') || 'rgb(244, 251, 255)'
    };
    var canvas = document.createElement('canvas');
    canvas.className = 'constellation-layer';
    canvas.setAttribute('aria-hidden', 'true');
    document.body.appendChild(canvas);
    var ctx = canvas.getContext && canvas.getContext('2d');
    if (!ctx) { canvas.parentNode.removeChild(canvas); return; }
    var dpr = 1, vw = 0, vh = 0;
    function resize() {
      vw = window.innerWidth || root.clientWidth || 1;
      vh = window.innerHeight || root.clientHeight || 1;
      dpr = Math.min(window.devicePixelRatio || 1, 2);
      canvas.width = Math.round(vw * dpr);
      canvas.height = Math.round(vh * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    }
    resize();
    window.addEventListener('resize', resize, { passive: true });

    var darkSel = '.site-header, .hero, .dark, .cta-sec, .ticker, .unit-stage, .site-footer, .ph-band, .gallery-cap, pre, .lightbox';
    function themeAt(x, y) {
      var stack = document.elementsFromPoint ? document.elementsFromPoint(x, y) : (function () {
        var el = document.elementFromPoint(x, y), arr = [];
        while (el) { arr.push(el); el = el.parentElement; }
        return arr;
      })();
      for (var i = 0; i < stack.length; i++) {
        var el = stack[i];
        if (!el || el.nodeType !== 1 || (el.classList && el.classList.contains('constellation-layer'))) continue;
        if (el.closest && el.closest(darkSel)) return 'dark';
        if (el.closest && el.closest('.paper, .page-header, .inner')) return 'light';
      }
      return document.body.classList.contains('home') ? 'dark' : 'light';
    }

    var parts = [];
    var lastX = null, lastY = null;
    var MAX = 120, LINK = 104;
    function rand(a, b) { return a + Math.random() * (b - a); }
    function spawn(x, y, theme, burst) {
      if (parts.length >= MAX) parts.shift();
      var ang = Math.random() * Math.PI * 2;
      var sp = rand(4, 22) * (burst ? 1.6 : 1);
      parts.push({
        x: x, y: y,
        vx: Math.cos(ang) * sp,
        vy: Math.sin(ang) * sp - rand(2, 10),
        age: 0,
        ttl: rand(0.85, 1.75) * 1000,
        r: rand(0.9, 2.1),
        star: Math.random() < 0.24,
        theme: theme,
        phase: Math.random() * Math.PI * 2
      });
    }
    function emit(x, y) {
      if (root.classList.contains('splash-on')) return;
      var theme = themeAt(x, y);
      if (lastX === null) { lastX = x; lastY = y; spawn(x, y, theme, false); start(); return; }
      var dx = x - lastX, dy = y - lastY;
      var dist = Math.sqrt(dx * dx + dy * dy);
      if (dist < 7) return;
      var steps = Math.min(6, Math.max(1, Math.floor(dist / 15)));
      for (var i = 1; i <= steps; i++) {
        var t = i / steps;
        var px = lastX + dx * t + rand(-7, 7);
        var py = lastY + dy * t + rand(-7, 7);
        if (px < 0 || py < 0 || px > vw || py > vh) continue;
        spawn(px, py, theme, false);
      }
      lastX = x; lastY = y;
      start();
    }
    window.addEventListener('pointermove', function (e) {
      if (e.pointerType === 'touch') return;
      emit(e.clientX, e.clientY);
    }, { passive: true });
    window.addEventListener('pointerdown', function (e) {
      if (e.pointerType === 'touch' || root.classList.contains('splash-on')) return;
      var theme = themeAt(e.clientX, e.clientY);
      for (var i = 0; i < 6; i++) spawn(e.clientX + rand(-10, 10), e.clientY + rand(-10, 10), theme, true);
      start();
    }, { passive: true });
    window.addEventListener('blur', function () { lastX = null; lastY = null; });

    var running = false, prev = 0;
    function frame(now) {
      var dt = Math.min(48, now - prev || 16);
      prev = now;
      ctx.clearRect(0, 0, vw, vh);
      var i, j, p, q;
      for (i = parts.length - 1; i >= 0; i--) {
        p = parts[i];
        p.age += dt;
        if (p.age >= p.ttl || p.x < -30 || p.y < -30 || p.x > vw + 30 || p.y > vh + 30) { parts.splice(i, 1); continue; }
        var s = dt / 16.67;
        p.x += p.vx * s * 0.4;
        p.y += p.vy * s * 0.4;
        p.vx *= 0.985;
        p.vy = p.vy * 0.985 - 0.012 * s;
      }
      if (!parts.length) { running = false; ctx.clearRect(0, 0, vw, vh); return; }
      ctx.lineCap = 'round';
      for (i = 0; i < parts.length; i++) {
        p = parts[i];
        var pa = p.age / p.ttl;
        p._a = Math.max(0, Math.min(1, p.age / 140) * Math.min(1, (1 - pa) / 0.42));
        for (j = i + 1; j < parts.length; j++) {
          q = parts[j];
          if (p.theme !== q.theme) continue;
          var lx = p.x - q.x, ly = p.y - q.y;
          var d2 = lx * lx + ly * ly;
          if (d2 > LINK * LINK || d2 < 9) continue;
          var qa = Math.min(1, q.age / 140) * Math.min(1, (1 - q.age / q.ttl) / 0.42);
          var alpha = (1 - Math.sqrt(d2) / LINK) * 0.44 * p._a * Math.max(0, qa);
          if (alpha <= 0.01) continue;
          ctx.globalAlpha = Math.min(0.6, alpha);
          ctx.strokeStyle = palette[p.theme];
          ctx.lineWidth = 0.72;
          ctx.beginPath();
          ctx.moveTo(p.x, p.y);
          ctx.lineTo(q.x, q.y);
          ctx.stroke();
        }
      }
      for (i = 0; i < parts.length; i++) {
        p = parts[i];
        var a = p._a * (0.78 + 0.22 * Math.sin(p.phase + p.age * 0.008));
        if (a <= 0.01) continue;
        ctx.globalAlpha = Math.min(0.9, a);
        ctx.fillStyle = palette[p.theme];
        ctx.strokeStyle = palette[p.theme];
        ctx.beginPath();
        ctx.arc(p.x, p.y, p.r * (0.7 + 0.3 * a), 0, Math.PI * 2);
        ctx.fill();
        if (p.star) {
          var len = p.r * 3.2;
          ctx.globalAlpha = Math.min(0.65, a * 0.7);
          ctx.lineWidth = 0.8;
          ctx.beginPath();
          ctx.moveTo(p.x - len, p.y); ctx.lineTo(p.x + len, p.y);
          ctx.moveTo(p.x, p.y - len); ctx.lineTo(p.x, p.y + len);
          ctx.stroke();
        }
      }
      ctx.globalAlpha = 1;
      requestAnimationFrame(frame);
    }
    function start() {
      if (running) return;
      running = true;
      prev = performance.now ? performance.now() : Date.now();
      requestAnimationFrame(frame);
    }
  })();
})();
