// A shared photo and chart viewer (Tim, 30 November 2026: "click a photo to open a carousel overlay"), built once so any page can use it. Behaviour
// only: it reads photos already on the page and never changes what is saved or sealed. Its look is in styles.html (.lbx).
//
//   LBX.open({ items, start, label, opener, onClose })   opens full screen over the page at items[start]
//        items: [{ src, alt, caption }] for photos, or [{ title, sub, html }] for charts (Tim, December 2026: "charts open full size"):
//        html(wide) gives the chart's own drawing (market-core.js), shown on a panel in the page's own colours, its panelClass the class
//        that page's drawing is styled under; a wide panel on a laptop, the whole screen on a phone. label: the dialog's name for a screen reader; opener: where focus goes back to on close;
//        onClose(i): told the photo last shown
//   LBX.close()                                          closes it (focus goes back to the opener)
//   LBX.go(d)                                            moves d photos on (wraps round at either end)
//   LBX.attach(selector, group)                          a click on an image matching selector (or Enter or Space on a focusable
//        element matching it) opens the viewer with group(el, event), which returns the open() options, or null to leave it alone
//
// Inside: previous and next buttons, a count ("3 of 12"), a caption, and a close (X) button. Swipe left or right on a touch screen;
// the left and right arrow keys; Esc closes, as does a click or tap outside the photo. Focus stays inside while it is open, and the
// page behind does not scroll. In print it is never shown.
(function () {
  'use strict';
  if (typeof document === 'undefined') return;
  let box = null, st = null;
  function build() {
    box = document.createElement('div');
    box.className = 'lbx'; box.hidden = true;
    box.setAttribute('role', 'dialog'); box.setAttribute('aria-modal', 'true');
    box.innerHTML = '<div class="lbx-top"><span class="lbx-at" aria-live="polite"></span><button type="button" class="lbx-btn lbx-x" aria-label="Close">×</button></div>'
      + '<figure class="lbx-fig"><div class="lbx-stage"><img class="lbx-img" alt=""></div><figcaption class="lbx-cap"></figcaption></figure>'
      + '<div class="lbx-panel" hidden></div>'
      + '<button type="button" class="lbx-btn lbx-prev" aria-label="Previous photo">‹</button><button type="button" class="lbx-btn lbx-next" aria-label="Next photo">›</button>';
    document.body.appendChild(box);
    box.addEventListener('click', e => {
      const t = e.target;
      if (t.closest('.lbx-x')) return close();
      if (t.closest('.lbx-prev')) return go(-1);
      if (t.closest('.lbx-next')) return go(1);
      // a click outside the photo or the chart's panel (and outside its caption and controls) closes it
      if (!t.closest('.lbx-img, .lbx-cap, .lbx-at, .lbx-panel')) close();
    });
    // swipe: a mostly sideways move of 40 px or more moves one photo; a tap is left to the click above
    let x0 = null, y0 = null;
    box.addEventListener('touchstart', e => { if (e.touches.length !== 1) { x0 = null; return; } x0 = e.touches[0].clientX; y0 = e.touches[0].clientY; }, { passive: true });
    box.addEventListener('touchend', e => { if (x0 == null) return; const t = e.changedTouches[0], dx = t.clientX - x0, dy = t.clientY - y0; x0 = null;
      if (Math.abs(dx) >= 40 && Math.abs(dx) > Math.abs(dy) * 1.2) { e.preventDefault(); go(dx < 0 ? 1 : -1); } });
    box.addEventListener('keydown', e => {
      if (e.key === 'Escape') { e.preventDefault(); close(); return; }
      if (e.key === 'ArrowLeft') { e.preventDefault(); go(-1); return; }
      if (e.key === 'ArrowRight') { e.preventDefault(); go(1); return; }
      if (e.key === 'Tab') {   // focus stays inside: the buttons that show, and a chart's panel (so the arrow keys can scroll it) and its table, in order
        const f = [...box.querySelectorAll('.lbx-btn, .lbx-panel, .lbx-panel summary')].filter(b => !b.hidden && b.offsetParent !== null);
        if (!f.length) return; const i = f.indexOf(document.activeElement);
        e.preventDefault(); f[(i + (e.shiftKey ? -1 : 1) + f.length) % f.length].focus();
      }
    });
    // focus that somehow leaves the open viewer is brought back
    document.addEventListener('focusin', e => { if (st && !box.contains(e.target)) box.querySelector('.lbx-x').focus(); });
  }
  function show() {
    const it = st.items[st.i], n = st.items.length, img = box.querySelector('.lbx-img'), pan = box.querySelector('.lbx-panel'), ch = !!it.html, what = ch ? 'chart' : 'photo';
    box.classList.toggle('chart', ch); pan.hidden = !ch; box.querySelector('.lbx-fig').hidden = ch;
    if (ch) {
      img.removeAttribute('src'); img.alt = ''; pan.className = 'lbx-panel' + (st.panelClass ? ' ' + st.panelClass : ''); pan.tabIndex = 0; pan.innerHTML = '';
      const h = document.createElement('h2'); h.textContent = it.title || ''; pan.setAttribute('aria-label', it.title || 'Chart'); pan.setAttribute('role', 'region'); pan.appendChild(h);
      if (it.sub) { const s = document.createElement('p'); s.className = 'lbx-sub'; s.textContent = it.sub; pan.appendChild(s); }
      const d = document.createElement('div'); d.className = 'lbx-chart'; d.innerHTML = typeof it.html === 'function' ? it.html(window.innerWidth >= 700) : it.html; pan.appendChild(d); pan.scrollTop = 0;
    } else { pan.innerHTML = ''; img.src = it.src; img.alt = it.alt || ''; }
    box.querySelector('.lbx-prev').setAttribute('aria-label', 'Previous ' + what); box.querySelector('.lbx-next').setAttribute('aria-label', 'Next ' + what);
    box.querySelector('.lbx-cap').textContent = it.caption || '';
    box.querySelector('.lbx-at').textContent = n > 1 ? (st.i + 1) + ' of ' + n : '';
    box.querySelectorAll('.lbx-prev, .lbx-next').forEach(b => { b.hidden = n < 2; });
    box.dataset.i = String(st.i);
  }
  function open(o) {
    const items = ((o && o.items) || []).filter(x => x && (x.src || x.html)); if (!items.length) return false;
    if (!box) build();
    if (st) close(true);
    st = { items, i: Math.max(0, Math.min(items.length - 1, +o.start || 0)), panelClass: o.panelClass || '', opener: o.opener || document.activeElement, onClose: o.onClose, overflow: document.documentElement.style.overflow };
    box.setAttribute('aria-label', o.label || 'Photos');
    show(); box.hidden = false;
    document.documentElement.style.overflow = 'hidden';   // the page behind stays where it is
    document.documentElement.classList.add('lbx-on');
    box.querySelector('.lbx-x').focus();
    return true;
  }
  function go(d) { if (!st || st.items.length < 2) return; const n = st.items.length; st.i = ((st.i + d) % n + n) % n; show(); }
  function close(quiet) {
    if (!st) return; const s = st; st = null;
    box.hidden = true; box.querySelector('.lbx-panel').innerHTML = ''; document.documentElement.style.overflow = s.overflow || ''; document.documentElement.classList.remove('lbx-on');
    const img = box.querySelector('.lbx-img'); img.removeAttribute('src'); img.alt = ''; box.querySelector('.lbx-cap').textContent = box.querySelector('.lbx-at').textContent = ''; box.removeAttribute('aria-label');   // nothing of the photo stays behind
    if (!quiet && s.opener && s.opener.focus && document.contains(s.opener)) s.opener.focus({ preventScroll: true });
    if (typeof s.onClose === 'function') try { s.onClose(s.i); } catch (_) { }
  }
  function attach(selector, group) {
    const run = (el, e) => { const o = group(el, e); if (o && open(o)) e.preventDefault(); };
    document.addEventListener('click', e => { if (st) return; const el = e.target && e.target.closest ? e.target.closest(selector) : null; if (el) run(el, e); });
    document.addEventListener('keydown', e => { if (st || (e.key !== 'Enter' && e.key !== ' ')) return; const el = e.target && e.target.matches && e.target.matches(selector) ? e.target : null; if (el) run(el, e); });
  }
  window.LBX = { open, close, go, attach, get index() { return st ? st.i : -1; }, get isOpen() { return !!st; } };
})();
