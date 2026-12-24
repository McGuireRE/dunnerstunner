// A shared "drag to reorder" engine (Tim, 15 December 2026: "this is unworkable ... a drag and drop format"). It moves
// the items of one container on screen and tells the page the new order; the page decides what to save. Its look is in styles.html
// (.ord-grid, .ord-tile and the rest, .ord-ghost, .ord-float, .ord-live). Beside the engine are the helpers so every place that holds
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
// 080 (Tim, 15 and 16 December 2026: one order for a home's photos, and choosing several at once), the same tiles do more when asked:
//   items may also carry    n: the number shown (a photo's place in the whole home, where one grid is one room of it); th and bk: a stored
//        preview the page opens itself (data-th, data-bk) instead of src, and full: the photo itself (data-full), shown when the preview won't open; tags: [{ t, ok }] small labels, green when ok; nosel: never ticked
//   tilesHTML o may carry   main: the id of the main photo when it isn't simply the grid's first (it carries the "Main" label and the outline,
//        and every other tile the make-first button); more: the text of a "more" button on each tile (data-ord-more); see: the text of an
//        "open" button (data-ord-see); sel: the name of the picker its tiles are ticked by; picking: true draws it already being ticked
//   DRAGORD.picker(o)       "Select": ticking several photos and acting on them, one for every place that shows these tiles.
//        o: { name (as sel above), one, many ('photo', 'photos'), word ('selected'), always (a chooser: ticks always show, the bar only once
//             something is ticked, and its last button clears), cls (the bar's own class), actions(ids) -> [{ key, label, primary, danger }],
//             onAct(key, ids, picker), onStart(), onStop() }
//        mount(root, slot)  after every draw. root holds the grids, any [data-ord-start] button (starts it) and any [data-ord-all="grid id"]
//             button ("Select all" of that grid); slot is where the bar goes. What is ticked is kept here, not in the page, so it outlives a
//             redraw; a photo no longer there is dropped from it
//        on, ids(), start(), stop(), clear(), paint(), busy(bool)
//        err(text)                                           why the last action wasn't done, in the bar, until the next tap (what is ticked stays)
//        ask({ title, options: [{ v, label, on }], note })   asks in the bar; answers the choice's v, or null
//        say(text, { label, fn, ms })                        a line in the bar's place, with one button (Undo), gone after ms (10 seconds)
//   While a picker is on, its grids can't be dragged and only the ticks answer. Esc, Done, or starting another picker ends it.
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
  const SEE = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" aria-hidden="true"><circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5 21 21M10.5 7.5v6M7.5 10.5h6"/></svg>';
  function tilesHTML(items, o) {
    o = o || {}; items = items || []; const ro = !!o.ro, f = o.first;
    const mid = o.main !== undefined;   // the main photo is named, not simply this grid's first
    return '<ol class="' + (o.cls ? esc(o.cls) + ' ' : '') + 'ord-grid' + (ro ? ' ord-ro' : '') + (mid ? ' ord-mid' : f || o.firstBadge ? ' ord-lead' : '') + (o.sel && o.picking ? ' ord-picking' : '') + '"' + (o.sel ? ' data-ord-sel="' + esc(o.sel) + '"' : '') + ' id="' + esc(o.id) + '" aria-label="' + esc(o.label) + '">' + items.map((x, i, L) => {
      const who = esc(x.who != null && x.who !== '' ? x.who : 'photo ' + (i + 1)), cap = esc(x.caption), first = mid ? x.id === o.main : !i;
      return '<li class="ord-tile' + (mid && first ? ' ord-main' : '') + '" data-ord="' + esc(x.id) + '"><div class="ord-pic"><span class="ord-n">' + (x.n || i + 1) + '</span>'
        + (o.rm && !ro ? '<button class="ord-x" type="button" data-ord-rm="' + esc(x.id) + '" aria-label="' + esc(o.rm) + ': ' + who + '" title="Remove"></button>' : '')
        + (x.src ? '<img src="' + esc(x.src) + '" alt="' + esc(x.alt) + '" draggable="false">' : x.th ? '<img data-th="' + esc(x.th) + '" data-bk="' + esc(x.bk) + '"' + (x.full ? ' data-full="' + esc(x.full) + '"' : '') + ' alt="' + esc(x.alt) + '" draggable="false">' : '<span class="ord-nopic">No picture</span>')
        + (x.badge ? '<span class="ord-badge">' + esc(x.badge) + '</span>' : '')
        + (x.tags && x.tags.length ? '<span class="ord-tags">' + x.tags.map(t => '<span class="ord-badge' + (t.ok ? ' ord-ok' : '') + '">' + esc(t.t) + '</span>').join('') + '</span>' : '')
        + (o.firstBadge ? '<span class="ord-badge ord-badge-first">' + esc(o.firstBadge) + '</span>' : '')
        + '</div><span class="ord-cap" title="' + cap + '">' + cap + '</span><span class="ord-bar">'
        + (f ? '<span class="ord-first" title="' + esc(f.title) + '">' + esc(f.tag) + '<span class="ord-vh">' + esc(f.more) + '</span></span>' : '')
        + (ro ? '' : '<button class="btn link" type="button" data-ord-mv="-1" aria-label="Move earlier: ' + who + '" title="Move earlier"' + (i ? '' : ' disabled') + '>&#8592;</button>'
          + '<button class="btn link" type="button" data-ord-mv="1" aria-label="Move later: ' + who + '" title="Move later"' + (i < L.length - 1 ? '' : ' disabled') + '>&#8594;</button>'
          + (f ? '<button class="btn link ord-mk" type="button" data-ord-first="' + esc(x.id) + '" aria-label="' + esc(f.make) + ': ' + who + '"' + (first ? ' disabled' : '') + ' title="' + esc(f.make) + '">' + esc(f.btn) + '</button>' : ''))
        + (o.see ? '<button class="btn link ord-see" type="button" data-ord-see="' + esc(x.id) + '" aria-label="' + esc(o.see) + ': ' + who + '" title="' + esc(o.see) + '">' + SEE + '</button>' : '')
        + (o.more ? '<button class="btn link ord-more" type="button" data-ord-more="' + esc(x.id) + '" aria-label="' + esc(o.more) + ': ' + who + '" title="' + esc(o.more) + '">&#8943;</button>' : '')
        + '</span>'
        + (o.sel && !x.nosel ? '<button class="ord-tick" type="button" role="checkbox" aria-checked="false" data-ord-tick="' + esc(x.id) + '" aria-label="' + who + '"></button>' : '') + '</li>';
    }).join('') + '</ol>';
  }
  function wireTiles(box, o) {
    if (!box) return null; o = o || {};
    const ids = () => Array.from(box.children).filter(c => c.matches('[data-ord]')).map(c => c.dataset.ord);
    const busy = () => !!o.ro || !!(o.busy && o.busy()) || box.classList.contains('ord-picking'), mid = box.classList.contains('ord-mid');
    const nums = Array.from(box.querySelectorAll('.ord-n')).map(n => n.textContent);   // the places this grid's photos hold, which stay where they are as the photos move
    const go = (list, how) => { if (!box.isConnected || busy() || !o.onOrder) return; o.onOrder(list, how); };
    const tileOf = el => el.closest('[data-ord]');
    box.querySelectorAll('[data-ord-mv]').forEach(b => b.addEventListener('click', () => {
      const t = tileOf(b), L = ids(), i = L.indexOf(t.dataset.ord), d = +b.dataset.ordMv, j = i + d; if (i < 0 || j < 0 || j >= L.length) return;
      L.splice(j, 0, L.splice(i, 1)[0]); go(L, { id: t.dataset.ord, by: d < 0 ? 'earlier' : 'later' });
    }));
    box.querySelectorAll('[data-ord-first]').forEach(b => b.addEventListener('click', () => {
      const id = b.dataset.ordFirst, L = ids(), i = L.indexOf(id); if (i < 0 || (!i && !mid)) return; L.unshift(L.splice(i, 1)[0]); go(L, { id, by: 'first' });
    }));
    box.querySelectorAll('[data-ord-rm]').forEach(b => b.addEventListener('click', () => { if (box.isConnected && !busy() && o.onRemove) o.onRemove(b.dataset.ordRm); }));
    if (o.ro) return null;
    return attach(box, { item: '[data-ord]', disabled: busy,
      onPreview: els => els.forEach((el, i) => { const n = el.querySelector('.ord-n'); if (n) n.textContent = nums[i] || i + 1; }),
      onOrder: list => go(list, { id: null, by: 'drag' }) });
  }
  function refocus(box, how) {
    if (!box || !how || !how.id || how.by === 'drag') return;
    const tile = Array.from(box.children).find(c => c.dataset && c.dataset.ord === how.id); if (!tile) return;
    const mv = d => tile.querySelector('[data-ord-mv="' + d + '"]');
    const want = how.by === 'first' && !box.classList.contains('ord-mid') ? [box.querySelector('[data-ord]:first-child [data-ord-mv="1"]')] : how.by === 'earlier' ? [mv(-1), mv(1)] : [mv(1), mv(-1)];
    const b = want.find(x => x && !x.disabled); if (b) b.focus();
  }
  // ── Select (080) ──
  let ACTIVE = null;   // the one picker that is on by its Select button (a chooser that is always on is not this)
  function picker(o) {
    const S = new Set(), one = o.one || 'photo', many = o.many || 'photos', word = o.word || 'selected'; let on = !!o.always, root = null, slot = null, bar = null, line = null, timer = 0, asking = null, working = false, sig = '', lastT = null;
    const grids = () => root ? Array.from(root.querySelectorAll('.ord-grid[data-ord-sel="' + o.name + '"]')) : [];
    const ticks = g => Array.from(g.querySelectorAll('[data-ord-tick]'));
    const ids = () => grids().flatMap(ticks).map(b => b.dataset.ordTick).filter((x, i, L) => S.has(x) && L.indexOf(x) === i);
    const el = (tag, cls, txt) => { const e = document.createElement(tag); if (cls) e.className = cls; if (tag === 'button') e.type = 'button'; if (txt != null) e.textContent = txt; return e; };
    function build() {
      bar = el('div', 'ord-selbar' + (o.cls ? ' ' + o.cls : '')); bar.setAttribute('role', 'region'); bar.setAttribute('aria-label', 'Selected ' + many); bar.hidden = true;
      const top = el('div', 'ord-selcnt'), n = el('span'); n.setAttribute('role', 'status'); n.setAttribute('aria-live', 'polite'); top.append(n, el('button', 'btn link ord-seldone', o.always ? 'Clear' : 'Done'));
      const er = el('p', 'ord-selerr'); er.setAttribute('role', 'alert'); bar.append(top, el('div', 'ord-selask'), er, el('div', 'ord-selbtns')); bar.querySelector('.ord-seldone').addEventListener('click', () => { if (working) return; if (asking) return asking(null); if (line) return hush(); if (o.always) { clear(); focusOn(); } else stop(true); });
    }
    const part = c => bar.querySelector(c);
    function paint() {
      if (!root) return; const L = ids(), n = L.length;
      grids().forEach(g => { g.classList.toggle('ord-picking', on); ticks(g).forEach(b => { const yes = S.has(b.dataset.ordTick); b.setAttribute('aria-checked', String(yes)); b.closest('.ord-tile').classList.toggle('ord-on', yes); }); });
      root.querySelectorAll('[data-ord-start]').forEach(b => { b.hidden = on; });
      root.querySelectorAll('[data-ord-all]').forEach(b => { const g = grids().find(x => x.id === b.dataset.ordAll), T = g ? ticks(g) : [], all = T.length > 0 && T.every(t => S.has(t.dataset.ordTick)); b.hidden = !on || !T.length; const w = all ? 'Clear all' : 'Select all', nm = b.dataset.name || ''; b.textContent = w; b.setAttribute('aria-label', w + (nm ? ': ' + nm : '')); });
      if (!bar) return;
      const show = !!line || (on && (!o.always || n > 0)); bar.hidden = !show; root.classList.toggle('ord-haspad', show); bar.classList.toggle('ord-saying', !!line);
      const say = working ? 'Saving...' : line ? line.text : n + ' ' + word, st = part('[role=status]'); if (st.textContent !== say) st.textContent = say;
      part('.ord-seldone').textContent = asking ? 'Cancel' : line ? 'Close' : o.always ? 'Clear' : 'Done'; part('.ord-seldone').disabled = working;
      const acts = line ? (line.fn ? [{ key: '\u0000line', label: line.label || 'Undo', primary: true }] : []) : asking ? [] : (o.actions ? o.actions(L) : []).filter(Boolean), s2 = JSON.stringify(acts), box = part('.ord-selbtns');
      if (s2 !== sig) { const had = box.contains(document.activeElement) ? document.activeElement.dataset.ordAct : null; sig = s2; box.replaceChildren(...acts.map(a => { const b = el('button', 'btn ' + (a.primary ? 'primary' : 'ghost') + (a.danger ? ' btn-danger' : ''), a.label); b.dataset.ordAct = a.key; b.addEventListener('click', () => act(a.key)); return b; })); if (had) { const f = Array.from(box.children).find(b => b.dataset.ordAct === had); if (f) f.focus({ preventScroll: true }); } }
      Array.from(box.children).forEach(b => { b.disabled = working || (!line && !n); });
      part('.ord-selask').hidden = !asking;
    }
    function act(key) {
      if (working) return;
      if (line) { const f = line.fn; hush(); if (f) f(); return; }
      const L = ids(); err(''); if (L.length && o.onAct) o.onAct(key, L, api);
    }
    const err = t => { if (bar) part('.ord-selerr').textContent = t || ''; };
    const focusOn = () => { const b = root && root.querySelector(on ? '[data-ord-tick]' : '[data-ord-start]'); if (b) b.focus({ preventScroll: true }); };
    const esckey = e => { if (root && !root.isConnected) { document.removeEventListener('keydown', esckey); return; } if (e.key !== 'Escape' || e.defaultPrevented || !on || !root || !root.isConnected || dragging() || document.querySelector('.lbx:not([hidden])')) return; if (/^(INPUT|TEXTAREA|SELECT)$/.test((e.target || {}).tagName || '')) return; if (working) return; e.preventDefault(); if (asking) asking(null); else if (o.always) { clear(); } else stop(true); };
    function start(focus) { if (on || working) return; if (ACTIVE && ACTIVE !== api) ACTIVE.stop(); ACTIVE = api; hush(true); err(''); on = true; S.clear(); document.addEventListener('keydown', esckey); paint(); if (focus) focusOn(); if (o.onStart) o.onStart(); }
    function stop(focus) { if (o.always) return clear(); if (!on) return; on = false; lastT = null; S.clear(); err(''); if (asking) asking(null); if (ACTIVE === api) ACTIVE = null; document.removeEventListener('keydown', esckey); paint(); if (focus) focusOn(); if (o.onStop) o.onStop(); }
    function clear() { S.clear(); err(''); if (asking) asking(null); paint(); }
    function hush(quiet) { clearTimeout(timer); if (!line) return; line = null; if (!quiet) paint(); }
    function say(text, x) { x = x || {}; clearTimeout(timer); line = { text, label: x.label, fn: x.fn }; paint(); const b = bar && part('[data-ord-act]'); if (b && x.fn) b.focus({ preventScroll: true }); timer = setTimeout(() => hush(), x.ms || 10000); }
    function ask(q) {
      return new Promise(res => {
        const box = part('.ord-selask'), from = document.activeElement && document.activeElement.dataset ? document.activeElement.dataset.ordAct : '';
        asking = v => { asking = null; box.replaceChildren(); paint(); const b = from && Array.from(part('.ord-selbtns').children).find(x => x.dataset.ordAct === from); if (b && on) b.focus({ preventScroll: true }); res(v); };
        const h = el('p', 'ord-selq', q.title), g = el('div', 'ord-selopts'); h.id = 'ordAsk-' + o.name; g.setAttribute('role', 'group'); g.setAttribute('aria-labelledby', h.id);
        q.options.forEach(x => { const b = el('button', 'cmp-chip', x.label); if (x.on) b.setAttribute('aria-pressed', 'true'); b.addEventListener('click', () => { if (asking) asking(x.v); }); g.append(b); });
        box.replaceChildren(h, g); if (q.note) box.append(el('p', 'small', q.note)); paint(); if (g.firstChild) g.firstChild.focus({ preventScroll: true });
      });
    }
    function onClick(e) {
      const t = e.target.closest && e.target.closest('[data-ord-tick],[data-ord-all],[data-ord-start]'); if (!t || !root || !root.contains(t) || working) return; err('');
      if (t.dataset.ordStart !== undefined) { if (!t.dataset.ordStart || t.dataset.ordStart === o.name) start(true); return; }
      if (!on || asking) return;
      if (t.dataset.ordAll) { const g = grids().find(x => x.id === t.dataset.ordAll); if (!g) return; const T = ticks(g).map(b => b.dataset.ordTick), all = T.every(x => S.has(x)); T.forEach(x => all ? S.delete(x) : S.add(x)); hush(true); return paint(); }
      if (!grids().some(g => g.contains(t))) return; const id = lastT = t.dataset.ordTick; if (S.has(id)) S.delete(id); else S.add(id); hush(true); paint();
    }
    function mount(r, s) {
      if (!r) return; if (r !== root) { if (root) root.removeEventListener('click', onClick); root = r; root.addEventListener('click', onClick); if (o.always) { document.removeEventListener('keydown', esckey); document.addEventListener('keydown', esckey); } }
      if (!bar) build(); slot = s || slot || root; if (bar.parentNode !== slot) slot.append(bar);
      const have = new Set(grids().flatMap(ticks).map(b => b.dataset.ordTick)); Array.from(S).forEach(x => { if (!have.has(x)) S.delete(x); });
      paint();
      // a redraw under someone ticking by keyboard: back to the photo they were on
      if (on && lastT && (!document.activeElement || document.activeElement === document.body)) { const b = grids().flatMap(ticks).find(x => x.dataset.ordTick === lastT); if (b) b.focus({ preventScroll: true }); }
    }
    const api = { get on() { return on; }, ids, mount, start: () => start(true), stop: () => stop(false), clear, paint, say, ask, err, busy: v => { working = !!v; paint(); } };
    return api;
  }
  // a picture is being dragged right now, so nothing should redraw the screen under it
  const dragging = () => !!document.querySelector('.ord-float');
  window.DRAGORD = { attach, tilesHTML, wireTiles, refocus, dragging, picker };
})();
