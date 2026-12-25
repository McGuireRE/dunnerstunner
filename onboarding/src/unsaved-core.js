// What has been typed on the page and not saved yet (Tim, 26 December 2026: "Site wide, I get a notification that says that I have not saved
// something ... even when I have"). The page used to remember only that something had been typed at some time since it was drawn, so any
// screen that saved without being drawn afresh still asked. This keeps each box that was changed, and lets it go once it is saved.
//
//   UNSAVED.make({ root })   one keeper; root() is the element whose boxes count. It gives:
//     .typed(e)           a box was changed (an input event)
//     .before(e)          a box is about to be changed (a beforeinput event), so typing that is undone again is not counted
//     .pressed(button)    a button was pressed
//     .changed(e)         a box was left, or a choice made (a change event): a box that saves by itself does so just after
//     .watch(answer, sent, name)   a call to the database that may save something: sent is what went with it. Gives answer back
//     .clear()            everything on the page is saved, or the page has gone
//     .any()              whether anything typed is still on the page and not saved
// A box is saved when a call succeeds and: what is in the box went with it; or a Save (or Done, Send, Add) button in the same card, or one for
// the whole page, was pressed after it was changed; or the box saves by itself and the call followed straight on. A call that fails under
// the same press puts back what an earlier one let go. In doubt the box stays, so the page asks: nothing typed is lost without a word.
(function (root_) {
  'use strict';
  const CARD = 'form, details, li, .card, dialog';
  const PAGE_SAVE = /\b(save|done|send|confirm|finish|publish)\b/i, CARD_SAVE = /\b(save|done|send|confirm|finish|publish|add|create|make|keep|use|record|update|mark|ok|yes)\b/i;
  const READS = /_(get|list|read|near|needs|status|usage|cached|library|medians|months|signups|runs|brief|doubles|reports|suburbs|for)$|^(is_agent|agent_leads|agent_people|agent_doubles)$/;
  const READ_FNS = /^(doc-prefill|appraisal-fetch|property-lookup)$/;   // these read, look up or draft: nothing is saved by them
  const flat = s => String(s == null ? '' : s).toLowerCase().replace(/[^\p{L}\p{N}]+/gu, '');
  const isChoice = el => el.type === 'checkbox' || el.type === 'radio' || el.tagName === 'SELECT';
  const valueOf = el => el.type === 'checkbox' ? !!el.checked : el.isContentEditable ? el.textContent : el.value;
  function leaves(x, out, depth) {
    if (x == null || depth > 8) return out;
    if (Array.isArray(x)) x.forEach(v => leaves(v, out, depth + 1));
    else if (typeof x === 'object') { const p = Object.getPrototypeOf(x); if (p === Object.prototype || p === null) Object.values(x).forEach(v => leaves(v, out, depth + 1)); }
    else if (typeof x !== 'boolean') { const f = flat(x); if (f) out.push(f); }
    return out;
  }
  // whether these words went with a call: as one value, inside a longer one, or line by line
  function went(value, sent) {
    if (typeof value !== 'string') return false;
    const f = flat(value); if (!f) return false;
    const has = t => sent.some(s => s === t || (t.length > 3 && s.includes(t)));
    if (has(f)) return true;
    const lines = value.split('\n').map(flat).filter(Boolean); return lines.length > 1 && lines.every(has);
  }
  function make(o) {
    const recs = new Map(), pre = new WeakMap(); let n = 0, press = null;
    const root = () => o.root();
    const keyOf = el => el.type === 'radio' && el.name ? 'radio:' + el.name : el.id ? '#' + el.id : el;
    // the box as it stands on the page now: itself, or the one drawn in its place. null: what was typed is no longer there to lose
    function now(r) {
      const R = root(); if (!R) return null;
      if (r.radio) { const on = Array.from(R.querySelectorAll('input[type="radio"]')).filter(x => x.name === r.radio && x.checked); return on[0] || null; }
      if (r.el.isConnected) return R.contains(r.el) ? r.el : null;
      if (r.el.id) { const x = document.getElementById(r.el.id); return x && R.contains(x) && valueOf(x) === r.value ? x : null; }
      if (isChoice(r.el)) return null;
      return Array.from(R.querySelectorAll('input, textarea')).find(x => x.type === r.el.type && x.value === r.value) || null;
    }
    // a box the page has emptied since (a note just added, a form put away) holds nothing to lose
    const live = r => { const el = now(r); if (!el) return false; const v = valueOf(el); return !(r.hasBase && v === r.base) && !(v === '' && r.value !== '' && !isChoice(el)); };
    function typed(e) {
      const el = e.target, key = keyOf(el), old = recs.get(key), r = { el, key, radio: el.type === 'radio' && el.name ? el.name : '', value: valueOf(el), at: ++n, when: Date.now(), left: 0, hasBase: false, base: null };
      if (old) { r.hasBase = old.hasBase; r.base = old.base; }
      else if (el.type === 'checkbox') { r.hasBase = true; r.base = !el.checked; }
      else if (pre.has(el)) { r.hasBase = true; r.base = pre.get(el); }
      pre.delete(el); recs.set(key, r);
    }
    function before(e) { const el = e.target; if (!recs.has(keyOf(el)) && !isChoice(el)) pre.set(el, valueOf(el)); }
    function changed(e) { const r = recs.get(keyOf(e.target)); if (r) r.left = Date.now(); }
    function pressed(b) { press = { at: ++n, words: (b.textContent || '') + ' ' + (b.getAttribute('aria-label') || ''), card: b.closest(CARD), gone: [], failed: false }; }
    // which boxes a call that starts now will have saved, if it succeeds
    function covers(sent) {
      const out = [], p = press, last = Math.max(0, ...Array.from(recs.values(), r => r.at)), R = root(), card = p && p.card && R && R.contains(p.card) ? p.card : null;
      recs.forEach(r => {
        const el = now(r), v = el ? valueOf(el) : r.value;
        const mine = p && p.at > r.at && (card ? CARD_SAVE.test(p.words) && (card.contains(el || r.el) || (isChoice(r.el) && PAGE_SAVE.test(p.words))) : PAGE_SAVE.test(p.words));
        const itself = r.at === last && !(p && p.at > r.at) && r.left && Date.now() - r.left < 2500;
        if (mine || itself || went(v, sent)) out.push({ r, v });
      });
      return out;
    }
    function saved(list, p) {
      list.forEach(({ r, v }) => {
        if (recs.get(r.key) !== r) { const newer = recs.get(r.key); if (newer) { newer.hasBase = true; newer.base = v; } return; }   // changed again while it saved: only that is unsaved
        const el = now(r); if (el && valueOf(el) !== v) { r.hasBase = true; r.base = v; return; }
        recs.delete(r.key); if (p) p.gone.push(r);
      });
    }
    function failed(p) { if (!p) return; p.failed = true; p.gone.splice(0).forEach(r => { const newer = recs.get(r.key); if (newer) { newer.hasBase = r.hasBase; newer.base = r.base; } else recs.set(r.key, r); }); }
    function watch(answer, sent, name) {
      if (!answer || typeof answer.then !== 'function' || READS.test(name || '') || READ_FNS.test(name || '')) return answer;
      const words = leaves(sent, [], 0);
      const start = () => { const p = press, list = recs.size ? covers(words) : []; let told = false;
        return res => { if (told) return; told = true; const bad = !res || res.error || (res.data && res.data.ok === false); if (bad) failed(p); else if (!(p && p.failed)) saved(list, p); }; };
      if (answer instanceof Promise) { const end = start(); answer.then(end, () => end(null)); return answer; }
      const then = answer.then.bind(answer);   // a query is sent when it is awaited
      answer.then = (ok, no) => { const end = start(); return then(v => { end(v); return ok ? ok(v) : v; }, e => { end(null); if (no) return no(e); throw e; }); };
      return answer;
    }
    // a table's insert, update and upsert, watched like a call
    function table(q) { ['insert', 'update', 'upsert'].forEach(k => { if (q && typeof q[k] === 'function') { const f = q[k].bind(q); q[k] = (sent, ...x) => watch(f(sent, ...x), sent, ''); } }); return q; }
    return { typed, before, changed, pressed, watch, table, clear: () => { recs.clear(); if (press) press.gone = []; }, any: () => Array.from(recs.values()).some(live) };
  }
  root_.UNSAVED = { make, went, leaves };
  if (typeof module !== 'undefined' && module.exports) module.exports = root_.UNSAVED;
})(typeof window !== 'undefined' ? window : globalThis);
