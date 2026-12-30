// The page Tim puts boxes on: one page of a PDF at a time, with zoom, and boxes he draws, drags, resizes and takes off, by finger, mouse or keyboard. One editor, used by the
// draft review (app.js, viewDraftReview: marks and moved places) and by any other document in Doc signer (doc-any.js: where each person signs). It knows nothing about
// what a box is for: the page using it keeps the boxes, in page points from the bottom left, and is asked for them by key.
//   const S = window.BOXUI(O)      S.paint(n)  S.cur()  S.sel()  S.select(k)  S.layer()  S.draw(on)  S.drawing()  S.label(k, text)  S.place(k)
//   O.holder, O.render (drRender), O.bytes (async), O.key, O.under (boxes drawn under these), O.zoom { out, in, say }, O.free (the page still scrolls with a box chosen)
//   O.list(n, sel)  what is on page n: [{ k, b, label, cls, text }]      O.get(k)  O.put(k, b)  O.min(k) { w, h }
//   O.make(n, pt)   a new box begun by drawing: its key, or null         O.keep(k)  a way back for a drag that is cancelled    O.remove(k)  true if it went
//   O.tap(id, n)    something drawn under was tapped: a key to choose, or null
//   O.done(kind, k) after a change: 'new' 'move' 'size' 'keys', or 'off' (a new one cancelled) 'back' (put back)     O.sync(sel)  the buttons follow     O.painted(cur, doc)
(function () {
  const HANDLES = ['nw', 'n', 'ne', 'e', 'se', 's', 'sw', 'w'], HOW = 'Arrow keys move it. Shift with an arrow key makes it bigger or smaller. Delete takes it off.';
  window.BOXUI = function (O) {
    const holder = O.holder, none = () => { }, call = (f, ...a) => (O[f] || none)(...a);
    let zoom = 1, cur = null, sel = null, drawOn = false, run = 0;
    const els = () => cur ? [...cur.wrapEl.querySelectorAll('.dr-mark')] : [], elOf = k => els().find(e => e.dataset.mk === k) || null;
    // a device that can be touched gets finger-sized handles (some phones don't report a coarse pointer to CSS)
    if (navigator.maxTouchPoints > 0 || 'ontouchstart' in window) document.documentElement.classList.add('dr-touch');
    // a box on the page; near an edge of the page its handles turn inwards, so they are never cut off
    const place = (el, b) => { const { W, H } = cur, m = 26 * W / Math.max(1, cur.wrapEl.clientWidth); el.style.left = (b.x / W * 100) + '%'; el.style.width = (b.w / W * 100) + '%'; el.style.top = ((H - b.y - b.h) / H * 100) + '%'; el.style.height = (b.h / H * 100) + '%';
      el.classList.toggle('dr-at-l', b.x < m); el.classList.toggle('dr-at-r', b.x + b.w > W - m); el.classList.toggle('dr-at-t', H - b.y - b.h < m); el.classList.toggle('dr-at-b', b.y < m); };
    const markEl = i => { const el = document.createElement('div'); el.className = 'dr-mark ' + (i.cls || '') + (sel === i.k ? ' dr-sel' : ''); el.dataset.mk = i.k; el.setAttribute('role', 'group'); el.setAttribute('aria-label', i.label); if (!O.fixed) { el.tabIndex = 0; el.setAttribute('aria-describedby', 'drMkHow'); }
      const t = document.createElement('span'); t.className = 'dr-mk-lbl'; t.textContent = i.text || i.label; el.appendChild(t);
      HANDLES.forEach(h => { const s = document.createElement('span'); s.className = 'dr-h dr-h-' + h; s.dataset.h = h; el.appendChild(s); }); place(el, i.b); cur.wrapEl.appendChild(el); return el; };
    const layer = () => { if (!cur) return; const at = document.activeElement, had = at && cur.wrapEl.contains(at) && at.dataset.mk; els().forEach(e => e.remove()); (O.list(cur.n, sel) || []).forEach(markEl); const back = had && elOf(had); if (back) back.focus({ preventScroll: true }); sync(); };
    // the toolbar and the page follow the choice (touch scrolling is off on the page while drawing, and while a box is being edited unless O.free)
    const sync = () => { if (cur) { cur.wrapEl.classList.toggle('dr-drawing', drawOn); cur.wrapEl.classList.toggle('dr-editing', !!sel && !O.free); cur.wrapEl.classList.toggle('dr-free', !!O.free); } call('sync', sel); };
    const mark = el => { els().forEach(x => x.classList.toggle('dr-sel', x === el)); sync(); };
    const paint = async n => { const me = ++run; try { holder.classList.toggle('dr-zoomed', zoom > 1); const r = await O.render(holder, n, O.under || [], { bytes: await O.bytes(), key: O.key }); if (me !== run) return;
      if (zoom > 1) { r.wrapEl.style.width = (parseFloat(r.wrapEl.style.width) * zoom) + 'px'; r.wrapEl.style.maxWidth = 'none'; }
      cur = Object.assign(r, { n }); const how = document.createElement('span'); how.className = 'sr'; how.id = 'drMkHow'; how.textContent = HOW; cur.wrapEl.appendChild(how); layer(); if (!O.fixed) wire(r.wrapEl); call('painted', cur, holder._docs && holder._docs[O.key]);
    } catch (e) { if (me === run) holder.innerHTML = `<p class="small err">${String(e.message || O.noLib).replace(/</g, '&lt;')}</p>`; } };
    if (O.zoom) { const zv = () => { O.zoom.say.textContent = Math.round(zoom * 100) + '%'; paint(cur ? cur.n : O.first()); }; O.zoom.in.addEventListener('click', () => { if (zoom < 3) { zoom = Math.min(3, zoom + 0.5); zv(); } }); O.zoom.out.addEventListener('click', () => { if (zoom > 1) { zoom = Math.max(1, zoom - 0.5); zv(); } }); }
    // page points from a pointer, kept inside the page
    const pt = e => { const r = cur.wrapEl.getBoundingClientRect(); return { x: Math.max(0, Math.min(cur.W, (e.clientX - r.left) / r.width * cur.W)), y: Math.max(0, Math.min(cur.H, cur.H - (e.clientY - r.top) / r.height * cur.H)) }; };
    const clamp = (b, m) => { const W = cur.W, H = cur.H; b.w = Math.max(m.w, Math.min(W, b.w)); b.h = Math.max(m.h, Math.min(H, b.h)); b.x = Math.max(0, Math.min(W - b.w, b.x)); b.y = Math.max(0, Math.min(H - b.h, b.y)); ['x', 'y', 'w', 'h'].forEach(k => { b[k] = Math.round(b[k] * 10) / 10; }); return b; };
    function wire(wrap) {
      wrap.addEventListener('pointerdown', e => {
        if (e.button > 0) return; const h = e.target.closest('.dr-h'), mk = e.target.closest('.dr-mark'), bx = e.target.closest('.dr-box'), start = pt(e);
        // the gesture keeps the element it started on: the layer is never rebuilt until the finger, mouse or pen lifts
        let kind = null, el = null;
        if (mk) { sel = mk.dataset.mk; kind = h ? h.dataset.h : 'move'; el = mk; mark(el); }
        else if (drawOn) { const k = O.make(cur.n, start); if (!k) return; sel = k; kind = 'new'; const i = (O.list(cur.n, sel) || []).find(x => x.k === k); el = markEl(i); mark(el); }
        else if (bx) { const k = call('tap', bx.dataset.id, cur.n); if (k) { sel = k; layer(); } return; }
        else { if (sel) { sel = null; layer(); } return; }
        e.preventDefault(); try { el.setPointerCapture(e.pointerId); } catch (_) { }
        const k = sel, m = O.min(k), b0 = Object.assign({}, O.get(k)), back = O.keep(k);
        const onMove = ev => { const p = pt(ev), dx = p.x - start.x, dy = p.y - start.y; let b = Object.assign({}, b0);
          if (kind === 'new') b = { x: Math.min(start.x, p.x), y: Math.min(start.y, p.y), w: Math.abs(p.x - start.x), h: Math.abs(p.y - start.y) };
          else if (kind === 'move') { b.x = b0.x + dx; b.y = b0.y + dy; }
          else { if (/w/.test(kind)) { b.x = Math.min(b0.x + dx, b0.x + b0.w - m.w); b.w = b0.w - (b.x - b0.x); } if (/e/.test(kind)) b.w = b0.w + dx;
            if (/s/.test(kind)) { b.y = Math.min(b0.y + dy, b0.y + b0.h - m.h); b.h = b0.h - (b.y - b0.y); } if (/n/.test(kind)) b.h = b0.h + dy; }
          b = clamp(b, m); O.put(k, b); place(el, b); };
        const onUp = ev => { el.removeEventListener('pointermove', onMove); el.removeEventListener('pointerup', onUp); el.removeEventListener('pointercancel', onUp);
          // a gesture the device cancelled (a scroll, a second finger): a new box goes; anything else goes back where it was
          if (ev && ev.type === 'pointercancel') { if (kind === 'new') { O.remove(k); sel = null; } else back(); layer(); return call('done', kind === 'new' ? 'off' : 'back', k); }
          if (kind === 'new') drawOn = false; layer(); const now = elOf(k); if (now) now.focus({ preventScroll: true }); call('done', kind === 'new' ? 'new' : kind === 'move' ? 'move' : 'size', k); };
        el.addEventListener('pointermove', onMove); el.addEventListener('pointerup', onUp); el.addEventListener('pointercancel', onUp);
      });
      // the same with keys: Tab goes from box to box
      wrap.addEventListener('focusin', e => { const mk = e.target.closest('.dr-mark'); if (mk && sel !== mk.dataset.mk) { sel = mk.dataset.mk; mark(mk); } });
      wrap.addEventListener('keydown', e => { const mk = e.target.closest('.dr-mark'); if (!mk || e.ctrlKey || e.metaKey || e.altKey) return; const k = mk.dataset.mk, d = { ArrowLeft: [-2, 0], ArrowRight: [2, 0], ArrowUp: [0, 2], ArrowDown: [0, -2] }[e.key];
        if (d) { e.preventDefault(); const b = Object.assign({}, O.get(k)); if (e.shiftKey) { b.w += d[0]; b.h -= d[1]; if (d[1]) b.y += d[1]; const m = O.min(k); if (b.h < m.h || b.y < 0) return; } else { b.x += d[0]; b.y += d[1]; } const c = clamp(b, O.min(k)); O.put(k, c); place(mk, c); return call('done', 'keys', k); }
        if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); if (call('remove', k)) { sel = null; layer(); const n = els()[0]; if (n) n.focus({ preventScroll: true }); } }
        else if (e.key === 'Escape') { sel = null; mk.blur(); layer(); } });
    }
    return { paint, layer, cur: () => cur, sel: () => sel, select: k => { sel = k; layer(); }, draw: on => { drawOn = !!on; sync(); }, drawing: () => drawOn, label: (k, t) => { const e = elOf(k), l = e && e.querySelector('.dr-mk-lbl'); if (l) l.textContent = t; }, el: elOf, place: k => { const e = elOf(k); if (e) place(e, O.get(k)); } };
  };
})();
