/* The look switch (Tim, 19 Dec 2026: "Less fun please", "More fun please"). One small script, one source, used by the front page
   (front/look.js, in the head) and built into the Dunedin Sales Report by onboarding/src/build.py.
   The look is an attribute on <html>: data-look="fun" or data-look="elegant". Each page names its own starting look in the script
   tag (data-default). A visitor's own choice wins and is remembered on their device only (localStorage "ds-look"; nothing is sent
   anywhere). The two pages are on different addresses, so storage does not cross: ?look=fun or ?look=elegant on arrival also wins
   (and is saved), and a link marked data-look-link carries the visitor's choice to the other page, once they have made one.
   Set in the head, before the first paint, so there is no flash of the wrong look. */
(function () {
  'use strict';
  var KEY = 'ds-look', LOOKS = ['fun', 'elegant'];
  var root = document.documentElement, me = document.currentScript;
  var base = me && me.getAttribute('data-default') === 'elegant' ? 'elegant' : 'fun';
  function ok(v) { v = String(v || '').toLowerCase(); return LOOKS.indexOf(v) >= 0 ? v : null; }
  function read() { try { return ok(localStorage.getItem(KEY)); } catch (e) { return null; } }
  function save(v) { try { localStorage.setItem(KEY, v); } catch (e) { } }
  var chosen = null;
  try { chosen = ok(new URLSearchParams(location.search).get('look')); } catch (e) { }
  if (chosen) save(chosen); else chosen = read();
  var look = chosen || base;
  root.setAttribute('data-look', look);

  function links() {
    var a = document.querySelectorAll('a[data-look-link]');
    for (var i = 0; i < a.length; i++) {
      if (!a[i].hasAttribute('data-look-href')) a[i].setAttribute('data-look-href', a[i].getAttribute('href'));
      var h = a[i].getAttribute('data-look-href');
      if (chosen) { try { var u = new URL(h, location.href); u.searchParams.set('look', chosen); h = u.href; } catch (e) { } }
      a[i].setAttribute('href', h);
    }
  }
  function apply(v) {
    look = v; chosen = v; save(v);
    root.setAttribute('data-look', v);
    links();
    try { document.dispatchEvent(new CustomEvent('ds-look', { detail: v })); } catch (e) { }
  }
  function wire() {
    var b = document.querySelectorAll('[data-look-btn]');
    for (var i = 0; i < b.length; i++) b[i].addEventListener('click', function () { apply(look === 'fun' ? 'elegant' : 'fun'); });
    links();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', wire); else wire();
  window.DS_LOOK = { get: function () { return look; }, chosen: function () { return chosen; }, set: function (v) { if (ok(v)) apply(ok(v)); } };
})();
