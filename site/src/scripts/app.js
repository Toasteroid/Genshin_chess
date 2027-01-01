// app.js — splash control, fixed header state, hero slider, chapter showcase, filters, lightbox, mobile nav
(function () {
  var doc = document.documentElement;
  var body = document.body;

  // ---- splash ----
  var splash = document.getElementById('boot-splash');
  function finishSplash() {
    if (!splash) return;
    splash.classList.add('splash-leaving');
    var s = splash;
    setTimeout(function () { if (s.parentNode) s.parentNode.removeChild(s); }, 360);
    doc.classList.remove('splash-on', 'splash-static');
    try {
      var prevBehavior = doc.style.scrollBehavior;
      doc.style.scrollBehavior = 'auto';
      window.scrollTo(0, 0);
      doc.style.scrollBehavior = prevBehavior;
    } catch (e) {}
    splash = null;
  }
  if (splash) {
    var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    var timer = setTimeout(finishSplash, reduce ? 600 : 2550);
    var skip = function () { clearTimeout(timer); finishSplash(); };
    splash.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.splash-skip')) { e.preventDefault(); } skip(); });
    document.addEventListener('keydown', function (e) { if (splash && (e.key === 'Escape' || e.key === 'Enter' || e.key === ' ' || e.key.length === 1)) skip(); }, { once: true });
  }
  document.addEventListener('click', function (e) {
    var btn = e.target.closest && e.target.closest('.splash-skip');
    if (btn) { var sp = document.getElementById('boot-splash'); if (sp) sp.click(); }
  });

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
      heroTimer = setInterval(function () { show(cur + 1); }, 7200);
    }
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
})();
