// A shared "drag to reorder" engine (Tim, 15 December 2026: "this is unworkable ... a drag and drop format"). It moves
// the items of one container on screen and tells the page the new order; the page decides what to save. Its look is in styles.html
// (.ord-grid, .ord-tile and the rest, .ord-ghost, .ord-float, .ord-live). Beside the engine are two helpers so every place that holds
// several pictures draws and wires the same tiles:
//
//   DRAGORD.tilesHTML(items, o)   the markup of one grid of tiles. items: [{ id, src, alt, caption, who, badge }].
//        o: { id, label, cls, ro, rm, first, firstBadge }. cls: the page's own extra class on the grid. ro: nothing movable (numbers and
//        badges only). A grid whose first place means something (first or firstBadge) is marked ord-lead, and only there is the first
//        tile outlined. rm: the text of the x button
//        ("Remove this photo"), none when absent. first: { tag, more, title, btn, make } adds the "Main" label on the first tile and a
//        make-first button on the others. firstBadge: a pill shown only on whichever tile is first, so it follows the first place.
//   DRAGORD.wireTiles(box, o)     wires that grid: dragging, the two arrows, make-first and the x. o: { ro, busy, onOrder(ids, how),
//        onRemove(id) }; how is { id, by } with by one of 'drag', 'earlier', 'later', 'first'. It saves nothing itself.
//   DRAGORD.refocus(box, how)     after the page has redrawn the grid, puts focus back on the moved tile's same arrow.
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
  // plain text for the markup the helpers write (this file does not depend on app.js)
  const esc = v => v == null ? '' : String(v).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  function tilesHTML(items, o) {
    o = o || {}; items = items || []; const ro = !!o.ro, f = o.first;
    return '<ol class="' + (o.cls ? esc(o.cls) + ' ' : '') + 'ord-grid' + (ro ? ' ord-ro' : '') + (f || o.firstBadge ? ' ord-lead' : '') + '" id="' + esc(o.id) + '" aria-label="' + esc(o.label) + '">' + items.map((x, i, L) => {
      const who = esc(x.who != null && x.who !== '' ? x.who : 'photo ' + (i + 1)), cap = esc(x.caption);
      return '<li class="ord-tile" data-ord="' + esc(x.id) + '"><div class="ord-pic"><span class="ord-n">' + (i + 1) + '</span>'
        + (o.rm && !ro ? '<button class="ord-x" type="button" data-ord-rm="' + esc(x.id) + '" aria-label="' + esc(o.rm) + ': ' + who + '" title="Remove"></button>' : '')
        + (x.src ? '<img src="' + esc(x.src) + '" alt="' + esc(x.alt) + '" draggable="false">' : '<span class="ord-nopic">No picture</span>')
        + (x.badge ? '<span class="ord-badge">' + esc(x.badge) + '</span>' : '')
        + (o.firstBadge ? '<span class="ord-badge ord-badge-first">' + esc(o.firstBadge) + '</span>' : '')
        + '</div><span class="ord-cap" title="' + cap + '">' + cap + '</span><span class="ord-bar">'
        + (f ? '<span class="ord-first" title="' + esc(f.title) + '">' + esc(f.tag) + '<span class="ord-vh">' + esc(f.more) + '</span></span>' : '')
        + (ro ? '' : '<button class="btn link" type="button" data-ord-mv="-1" aria-label="Move earlier: ' + who + '" title="Move earlier"' + (i ? '' : ' disabled') + '>&#8592;</button>'
          + '<button class="btn link" type="button" data-ord-mv="1" aria-label="Move later: ' + who + '" title="Move later"' + (i < L.length - 1 ? '' : ' disabled') + '>&#8594;</button>'
          + (f ? '<button class="btn link ord-mk" type="button" data-ord-first="' + esc(x.id) + '" aria-label="' + esc(f.make) + ': ' + who + '"' + (i ? '' : ' disabled') + ' title="' + esc(f.make) + '">' + esc(f.btn) + '</button>' : ''))
        + '</span></li>';
    }).join('') + '</ol>';
  }
  function wireTiles(box, o) {
    if (!box) return null; o = o || {};
    const ids = () => Array.from(box.children).filter(c => c.matches('[data-ord]')).map(c => c.dataset.ord);
    const busy = () => !!o.ro || !!(o.busy && o.busy());
    const go = (list, how) => { if (!box.isConnected || busy() || !o.onOrder) return; o.onOrder(list, how); };
    const tileOf = el => el.closest('[data-ord]');
    box.querySelectorAll('[data-ord-mv]').forEach(b => b.addEventListener('click', () => {
      const t = tileOf(b), L = ids(), i = L.indexOf(t.dataset.ord), d = +b.dataset.ordMv, j = i + d; if (i < 0 || j < 0 || j >= L.length) return;
      L.splice(j, 0, L.splice(i, 1)[0]); go(L, { id: t.dataset.ord, by: d < 0 ? 'earlier' : 'later' });
    }));
    box.querySelectorAll('[data-ord-first]').forEach(b => b.addEventListener('click', () => {
      const id = b.dataset.ordFirst, L = ids(), i = L.indexOf(id); if (i < 1) return; L.unshift(L.splice(i, 1)[0]); go(L, { id, by: 'first' });
    }));
    box.querySelectorAll('[data-ord-rm]').forEach(b => b.addEventListener('click', () => { if (box.isConnected && !(o.busy && o.busy()) && o.onRemove) o.onRemove(b.dataset.ordRm); }));
    if (o.ro) return null;
    return attach(box, { item: '[data-ord]', disabled: () => !!o.ro || !!(o.busy && o.busy()),
      onPreview: els => els.forEach((el, i) => { const n = el.querySelector('.ord-n'); if (n) n.textContent = i + 1; }),
      onOrder: list => go(list, { id: null, by: 'drag' }) });
  }
  function refocus(box, how) {
    if (!box || !how || !how.id || how.by === 'drag') return;
    const tile = Array.from(box.children).find(c => c.dataset && c.dataset.ord === how.id); if (!tile) return;
    const mv = d => tile.querySelector('[data-ord-mv="' + d + '"]');
    const want = how.by === 'first' ? [box.querySelector('[data-ord]:first-child [data-ord-mv="1"]')] : how.by === 'earlier' ? [mv(-1), mv(1)] : [mv(1), mv(-1)];
    const b = want.find(x => x && !x.disabled); if (b) b.focus();
  }
  // is something being dragged now? For a page whose own Escape would otherwise close it part way through a drag
  const dragging = () => !!document.querySelector('.ord-float');
  window.DRAGORD = { attach, tilesHTML, wireTiles, refocus, dragging };
})();
