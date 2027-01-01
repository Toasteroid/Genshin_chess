(function () {
  'use strict';
  var doc = document;
  var root = doc.documentElement;
  root.classList.add('js');

  // ---------- splash ----------
  var splash = doc.getElementById('boot-splash');
  if (splash) {
    if (!root.classList.contains('splash-on')) {
      splash.remove();
    } else {
      var staticMode = root.classList.contains('splash-static');
      var done = false;
      var timer = null;
      var onKey = function (e) {
        if (e.key === 'Escape' || e.key === 'Enter' || e.key === ' ' || e.key.length === 1) {
          e.preventDefault();
          e.stopPropagation();
          finish();
        }
      };
      var onPointer = function (e) {
        e.preventDefault();
        e.stopPropagation();
        finish();
      };
      var finish = function () {
        if (done) return;
        done = true;
        if (timer) clearTimeout(timer);
        window.removeEventListener('keydown', onKey, true);
        window.removeEventListener('pointerdown', onPointer, true);
        splash.classList.add('splash-leaving');
        splash.remove();
        root.classList.remove('splash-on', 'splash-static');
      };
      timer = setTimeout(finish, staticMode ? 620 : 2550);
      window.addEventListener('keydown', onKey, true);
      window.addEventListener('pointerdown', onPointer, true);
    }
  }

  // ---------- mobile nav ----------
  var navToggle = doc.querySelector('.nav-toggle');
  if (navToggle) {
    navToggle.addEventListener('click', function () {
      var open = doc.body.classList.toggle('nav-open');
      navToggle.setAttribute('aria-expanded', open ? 'true' : 'false');
    });
    doc.addEventListener('keydown', function (e) {
      if (e.key === 'Escape' && doc.body.classList.contains('nav-open')) {
        doc.body.classList.remove('nav-open');
        navToggle.setAttribute('aria-expanded', 'false');
      }
    });
  }
  var navDetails = doc.querySelectorAll('.nav details');
  navDetails.forEach(function (d) {
    d.addEventListener('toggle', function () {
      if (d.open) navDetails.forEach(function (o) { if (o !== d) o.open = false; });
    });
  });
  doc.addEventListener('click', function (e) {
    if (!e.target.closest('.nav details')) navDetails.forEach(function (d) { d.open = false; });
  });

  // ---------- generic filter groups ----------
  doc.querySelectorAll('[data-filter-group]').forEach(function (group) {
    var buttons = group.querySelectorAll('.btn-filter');
    var items = group.querySelectorAll('[data-tag-list]');
    buttons.forEach(function (btn) {
      btn.addEventListener('click', function () {
        var key = btn.getAttribute('data-filter') || 'all';
        buttons.forEach(function (b) { b.classList.toggle('active', b === btn); });
        items.forEach(function (item) {
          var tags = ' ' + (item.getAttribute('data-tag-list') || '') + ' ';
          var show = key === 'all' || tags.indexOf(' ' + key + ' ') !== -1;
          item.hidden = !show;
        });
      });
    });
  });

  // ---------- lightbox ----------
  var dialog = doc.getElementById('lightbox');
  if (dialog) {
    var lbImg = dialog.querySelector('img');
    var lbCap = dialog.querySelector('.lb-cap');
    var closeBtn = dialog.querySelector('.lb-close');
    doc.querySelectorAll('.gallery-trigger').forEach(function (trigger) {
      trigger.addEventListener('click', function () {
        if (!lbImg || !lbCap) return;
        lbImg.src = trigger.getAttribute('data-full') || '';
        lbImg.alt = trigger.getAttribute('data-alt') || '';
        lbCap.textContent = trigger.getAttribute('data-caption') || '';
        if (typeof dialog.showModal === 'function') dialog.showModal();
      });
    });
    if (closeBtn) closeBtn.addEventListener('click', function () { dialog.close(); });
    dialog.addEventListener('click', function (e) { if (e.target === dialog) dialog.close(); });
  }

  // ---------- reveal on scroll ----------
  var reveals = doc.querySelectorAll('.reveal');
  if (reveals.length) {
    if (!('IntersectionObserver' in window)) {
      reveals.forEach(function (el) { el.classList.add('in'); });
    } else {
      var io = new IntersectionObserver(function (entries) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            entry.target.classList.add('in');
            io.unobserve(entry.target);
          }
        });
      }, { rootMargin: '0px 0px -8% 0px', threshold: 0.05 });
      reveals.forEach(function (el) { io.observe(el); });
    }
  }
})();
