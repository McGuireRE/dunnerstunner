// A shared "drag to reorder" engine (Tim, 15 December 2026: "this is unworkable ... a drag and drop format"). Behaviour only: it moves
// the items of one container on screen and tells the page the new order; the page decides what to save. Its look is in styles.html
// (.ord-ghost, .ord-float, .ord-live).
//
//   DRAGORD.attach(container, { item, id, onOrder, onPreview, disabled, hold })   returns { destroy() }
//        container:  the element holding the items (a list or a grid)
//        item:       a selector for the draggable children (default '[data-ord]')
//        id(el):     the id of an item (default el.dataset.ord)
//        onOrder(ids): called once on a drop that changed the order, with every id in the new order
//        onPreview(els): called while dragging, each time the others shift (to renumber, for instance); optional
//        disabled:   true, or a function returning true, to switch dragging off (a sent, read-only page)
//        hold:       milliseconds a finger or pen must stay still before a drag starts (default 350)
//
// A mouse starts a drag by pressing and moving 4 px. A finger or pen must press and hold for `hold` ms without moving more than 10 px,
// and a finger that moves first is left to scroll the page as normal; once the drag has started the page does not scroll under it.
// Buttons, links and form fields inside an item are never a drag start. While dragging, the item's picture follows the pointer and the
// others shift to show where it will land. Dropping outside the container, Esc, or an interrupted touch puts everything back and
// calls nothing. The page keeps its own buttons for anyone who cannot drag; this engine does no keyboard work.
(function () {
  'use strict';
  if (typeof document === 'undefined') return;
  const NO_START = 'button, a, input, select, textarea, label, [contenteditable]';
  function attach(container, o) {
    o = o || {};
    const sel = o.item || '[data-ord]', idOf = o.id || (el => el.dataset.ord), hold = o.hold == null ? 350 : o.hold;
    const off = () => typeof o.disabled === 'function' ? !!o.disabled() : !!o.disabled;
    const items = () => Array.from(container.children).filter(c => c.matches(sel));
    let p = null;   // the press or drag in progress
    const clear = () => {
      if (!p) return; clearTimeout(p.timer); clearInterval(p.scroller);
      document.removeEventListener('pointermove', move, true); document.removeEventListener('pointerup', up, true); document.removeEventListener('pointercancel', cancel, true);
      document.removeEventListener('keydown', key, true); document.removeEventListener('touchmove', block, true); document.removeEventListener('contextmenu', block, true);
      if (p.fl) p.fl.remove(); if (p.el) p.el.classList.remove('ord-ghost'); container.classList.remove('ord-live'); p = null;
    };
    const block = e => { if (p && p.on && e.cancelable) e.preventDefault(); };   // while dragging: no page scroll, no long-press menu
    const restore = () => { if (!p || !p.start) return; p.start.forEach(el => container.appendChild(el)); if (o.onPreview) o.onPreview(items()); };
    const begin = () => {
      if (!p || p.on) return; p.on = true; const r = p.el.getBoundingClientRect();
      p.dx = p.x - r.left; p.dy = p.y - r.top; p.start = items();
      const fl = p.el.cloneNode(true); fl.removeAttribute('id'); fl.classList.add('ord-float'); fl.setAttribute('aria-hidden', 'true');
      fl.style.width = r.width + 'px'; document.body.appendChild(fl); p.fl = fl;
      p.el.classList.add('ord-ghost'); container.classList.add('ord-live'); place();
      try { p.el.setPointerCapture(p.pid); } catch (_) { }
      p.scroller = setInterval(() => { if (!p || !p.on) return; const h = window.innerHeight || 800; if (p.y < 50) window.scrollBy(0, -14); else if (p.y > h - 50) window.scrollBy(0, 14); shift(); }, 40);
    };
    const place = () => { if (p && p.fl) p.fl.style.transform = 'translate(' + (p.x - p.dx) + 'px,' + (p.y - p.dy) + 'px) scale(1.04)'; };
    // is the pointer over the container (a margin of 24 px round it counts)?
    const inside = () => { const b = container.getBoundingClientRect(); return p.x >= b.left - 24 && p.x <= b.right + 24 && p.y >= b.top - 24 && p.y <= b.bottom + 24; };
    const shift = () => {
      if (!p || !p.on) return; place();
      if (!inside()) { restore(); return; }
      const own = p.el.getBoundingClientRect();
      if (p.x >= own.left && p.x <= own.right && p.y >= own.top && p.y <= own.bottom) return;   // over its own gap: nothing to shift
      const L = items(); let best = null, bd = Infinity;
      L.forEach(el => { if (el === p.el) return; const b = el.getBoundingClientRect(), cx = b.left + b.width / 2, cy = b.top + b.height / 2;
        const d = (p.x >= b.left && p.x <= b.right && p.y >= b.top && p.y <= b.bottom) ? -1 : Math.hypot(p.x - cx, p.y - cy); if (d < bd) { bd = d; best = el; } });
      if (!best) return;
      if (L.indexOf(best) > L.indexOf(p.el)) best.after(p.el); else best.before(p.el);
      if (o.onPreview) o.onPreview(items());
    };
    const move = e => {
      if (!p || e.pointerId !== p.pid) return; p.x = e.clientX; p.y = e.clientY;
      if (!p.on) {
        const d = Math.hypot(p.x - p.x0, p.y - p.y0);
        if (p.mouse) { if (d > 4) begin(); } else if (d > 10) { clear(); return; }   // a finger that moves before the hold is a scroll
        if (!p || !p.on) return;
      }
      if (e.cancelable) e.preventDefault(); shift();
    };
    const up = e => {
      if (!p || e.pointerId !== p.pid) return;
      if (!p.on) { clear(); return; }
      p.x = e.clientX; p.y = e.clientY; const ok = inside(); if (ok) shift();
      const before = p.start.map(idOf), L = items(), after = L.map(idOf), changed = ok && before.join('|') !== after.join('|');
      if (!ok) restore();
      clear(); if (changed && o.onOrder) o.onOrder(after);
    };
    const cancel = e => { if (!p || e.pointerId !== p.pid) return; restore(); clear(); };
    const key = e => { if (p && p.on && e.key === 'Escape') { e.preventDefault(); restore(); clear(); } };
    const down = e => {
      if (off() || p || (e.pointerType === 'mouse' && e.button !== 0) || e.isPrimary === false) return;
      const el = e.target.closest && e.target.closest(sel); if (!el || el.parentNode !== container) return;
      const bad = e.target.closest(NO_START); if (bad && el.contains(bad)) return;   // a button, link or field inside the item
      const mouse = e.pointerType === 'mouse';
      p = { el, pid: e.pointerId, x: e.clientX, y: e.clientY, x0: e.clientX, y0: e.clientY, mouse, on: false };
      document.addEventListener('pointermove', move, true); document.addEventListener('pointerup', up, true); document.addEventListener('pointercancel', cancel, true);
      document.addEventListener('keydown', key, true); document.addEventListener('touchmove', block, { capture: true, passive: false }); document.addEventListener('contextmenu', block, true);
      if (!mouse) p.timer = setTimeout(begin, hold);
    };
    container.addEventListener('pointerdown', down);
    container.addEventListener('dragstart', e => { if (!off()) e.preventDefault(); });   // the browser's own picture drag must not start
    return { destroy() { clear(); container.removeEventListener('pointerdown', down); } };
  }
  window.DRAGORD = { attach };
})();
