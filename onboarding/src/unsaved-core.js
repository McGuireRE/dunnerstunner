// What has been typed on the page and not saved yet (Tim, 26 December 2026: "Site wide, I get a notification that says that I have not saved
// something ... even when I have"). The page used to remember only that something had been typed at some time since it was drawn, so any
// screen that saved without being drawn afresh still asked. This keeps each box that was changed, and lets it go once it is saved.
//
//   UNSAVED.make({ root, done, who })   one keeper; root() is the element whose boxes count; who(box) says whose record its form is for, '' if it doesn't say; done(box) is told of each let go because it was saved (or put
//                       away by his own Close). It gives:
//     .typed(e)           a box was changed (an input event)
//     .before(e)          a box is about to be changed (focused, or a beforeinput event: a date picker sends none), so typing that is undone again is not counted
//     .pressed(button)    a button was pressed
//     .refused(button)    the page has said that press came to nothing (a detail to put right, no signal): what is sent later isn't its doing
//     .changed(e)         a box was left, or a choice made (a change event): a box that saves by itself does so just after
//     .watch(answer, sent, name, quiet)   a call to the database that may save something: sent is what went with it. Gives answer back as it
//                         was. quiet: background work (the upload queue, a tap sent late), which no press or box is behind: it lets go of nothing here,
//                         as its words may be another record's. A page whose own boxes it carries says so with carried()
//     .last(), .box(id), .kept(box)   for a page that keeps each change itself: the box just changed, or one by its id, and that it has been kept
//     .sofar(which)       everything typed up to now (of the boxes which() says yes to), for a page's own Save outside it (the bar at the foot):
//                         call what it gives back once that has saved
//     .carried(sent)      the same, for the boxes whose words are in what a page's own background save sends
//     .gone(part)         a part of the page is about to be put away unsaved, by his own Close: what was typed in it goes with it
//     .clear()            everything on the page is saved, or the page has gone
//     .list()             those boxes themselves, for keeping their words on the device (keep-ui.js)
//     .any()              whether anything typed is still on the page and not saved
// A box is saved when a call succeeds and: what is in the box went with it, whole; or a Save (or Done, Send, Add) button for that part of the page,
// or for the whole page, was pressed after it was changed, and the call is that press's; or it is a tick, a choice or a figure that saves by itself
// and the call followed straight on. A call that fails under the same press puts back what an earlier one let go. In doubt the box stays, so
// the page asks: nothing typed is lost without a word. Nothing here can stop or change a call: a fault in the keeper only leaves it asking.
(function (root_) {
  'use strict';
  const BOXES = 'input:not([type="hidden"]):not([type="file"]), textarea, select, [contenteditable="true"]';
  const PAGE_SAVE = /\b(save|done|send|confirm|finish|publish)\b/i, PART_SAVE = /\b(save|done|send|confirm|finish|publish|add|create|make|keep|use|record|update|mark|apply|approve|accept|ok|yes)\b/i;
  const READS = /_(get|list|read|near|needs|status|usage|cached|library|medians|months|signups|runs|brief|doubles|reports|suburbs|for)$|^(is_agent|agent_leads|agent_people|agent_doubles|agent_people_cards|agent_pipeline|agent_home_timelines|agent_lead_tracks|agent_lead_updates|agent_agreement_appraisal|vendor_kicker_beside|agent_home_ties|agent_lockedon|agent_lockedon_check|agent_lockedon_mark|agent_tags|agent_met_about|agent_met_doubts|agent_met_tidy|agent_home_profile|agent_home_cards|agent_person_reach|agent_profile_kept|agent_profile_pics|agent_profile_circles|agent_claude_home|agent_claude_about|agent_claude_state)$/;
  const READ_FNS = /^(doc-prefill|appraisal-fetch|property-lookup)$/;   // these read, look up or draft: nothing is saved by them
  const DRAFTS = /^(write_clause|draft)$/;   // nor by these, asked of a function that does other things too
  const TABLE = 'table';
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
  // whether these words went with a call: as one value, line by line, or (a longer piece of writing) inside one. A word or figure too short to
  // be told from another is never taken as sent
  function went(value, sent) {
    if (typeof value !== 'string') return false;
    const f = flat(value); if (f.length < 4) return false;
    if (sent.some(s => s === f || (f.length > 11 && s.includes(f)))) return true;
    const lines = value.split('\n').map(flat).filter(Boolean); return lines.length > 1 && lines.every(t => sent.includes(t));
  }
  function make(o) {
    const recs = new Map(), pre = new WeakMap(), told = r => safe(() => { if (o.done) o.done(r.el); }), whoOf = el => (o.who && safe(() => o.who(el))) || ''; let n = 0, press = null;
    const root = () => o.root();
    const keyOf = el => el.type === 'radio' && el.name ? 'radio:' + el.name : el.id ? '#' + el.id : el;
    // the box as it stands on the page now: itself, or the one drawn in its place. LOST: it was drawn again and can't be told which it is now.
    // null: a choice that has been taken back
    const LOST = {};
    function now(r) {
      const R = root(); if (!R) return LOST;
      if (r.radio) { const all = Array.from(R.querySelectorAll('input[type="radio"]')).filter(x => x.name === r.radio); return all.length ? all.find(x => x.checked) || null : LOST; }
      if (R.contains(r.el)) return r.el;
      if (r.el.id) { const x = document.getElementById(r.el.id); return x && R.contains(x) ? x : LOST; }
      return (!isChoice(r.el) && Array.from(R.querySelectorAll('input, textarea')).find(x => x.type === r.el.type && x.value === r.value)) || LOST;
    }
    // a box the page has emptied since (a note just added) holds nothing to lose, nor does one put away with Cancel
    const live = r => { const el = now(r); if (!el) return false; if (r.cancelled && (el === LOST || !el.getClientRects().length)) return false; if (el === LOST) return true; const v = valueOf(el); return !(r.hasBase && v === r.base) && !(v === '' && r.value !== '' && !isChoice(el)); };
    function typed(e) {
      const el = e.target, key = keyOf(el), old = recs.get(key), r = { el, key, radio: el.type === 'radio' && el.name ? el.name : '', value: valueOf(el), who: whoOf(el), at: ++n, when: Date.now(), left: 0, hasBase: false, base: null };
      if (old && !(old.el !== el && pre.has(el))) { r.hasBase = old.hasBase; r.base = old.base; }
      else if (el.type === 'checkbox') { r.hasBase = true; r.base = !el.checked; }
      else if (pre.has(el)) { r.hasBase = true; r.base = pre.get(el); }
      pre.delete(el); recs.delete(key); recs.set(key, r);   // the newest last
    }
    // a form that serves several records is drawn again for each: a box by the same name is another record's when it says so (who), or holds other
    // words. What happens to that record (saved, closed, typed over) says nothing about what he typed for this one
    const other = (r, el) => el !== r.el && !r.radio && (valueOf(el) !== r.value || whoOf(el) !== r.who);
    // whether that box is another record's by now, or his own that the page has tidied as it drew it again (650 for "650 "): who it says it is for
    // settles it, and where neither says, the words do
    const alike = (a, b) => a === b || (!!flat(a) && flat(a) === flat(b)), foreign = (r, x) => x !== r.el && !r.radio && (whoOf(x) !== r.who || (!r.who && !alike(valueOf(x), r.value)));
    const here = r => { const x = now(r); return x && x !== LOST && !foreign(r, x) ? x : null; }, taken = r => { const x = now(r); return !!x && x !== LOST && foreign(r, x); };
    function before(e) { const el = e.target, r = recs.get(keyOf(el)); if ((!r || other(r, el)) && !isChoice(el)) pre.set(el, valueOf(el)); }
    function changed(e) { const r = recs.get(keyOf(e.target)); if (r) r.left = Date.now(); }
    function pressed(b) {
      const R = root(); if (!R || !R.contains(b)) { press = null; return; }   // a button over the page or in a bar is not the page's own Save
      press = { el: b, at: ++n, seen: Date.now(), words: (b.textContent || '') + ' ' + (b.getAttribute('aria-label') || ''), part: b, gone: [], failed: false };
      while (press.part !== R && !press.part.querySelector(BOXES)) { if (press.part.matches('.card')) press.off = true; press.part = press.part.parentElement; }   // the smallest part of the page that holds the button and a box
      press.whole = press.part === R || press.part.parentElement === R;
      if (/^\s*(cancel|discard|never mind)\b/i.test(press.words)) recs.forEach(r => { if (press.part.contains(r.el)) r.cancelled = true; });
    }
    const refused = b => { if (press && b && (b === press.el || (b.id && b.id === press.el.id))) press.failed = true; };
    // a press has 3 seconds to send something, and 3 more after each call of its own is answered: a Save the page turned down is soon over
    // two forms can share one part of the page: a box with another Save button between it and the one pressed belongs to that other one
    const own = (p, el) => { if (!el || !el.isConnected || !p.el.isConnected) return true; const F = Node.DOCUMENT_POSITION_FOLLOWING, after = (a, b) => !!(a.compareDocumentPosition(b) & F), [a, b] = after(el, p.el) ? [el, p.el] : [p.el, el];
      return !Array.from(p.part.querySelectorAll('button')).some(x => x !== p.el && /\bsave\b/i.test(x.textContent || '') && after(a, x) && after(x, b)); };
    const alive = p => !!p && !p.failed && Date.now() - p.seen < 3000;
    // words that went with a call may be another form's: the same line typed for two records, or on two pages' keepers, is two things. They are this
    // box's when it is in the form whose button was pressed, or when nothing else he typed holds them (a box the page filled in by itself, copying
    // his, doesn't count, unless it is in the form he pressed), or, among boxes of one record, when they went as many times as he typed them. In doubt they stay
    const kin = (a, b) => !a || !b || a === b || a.endsWith('/' + b) || b.endsWith('/' + a);
    function its(r, el, v, p, sent) {
      if (el && p && !p.whole && p.part.contains(el) && own(p, el)) return true;
      if (p && !kin(r.who, whoOf(p.el))) return false;
      const f = flat(v), has = x => x !== el && x !== r.el && !isChoice(x) && flat(valueOf(x)).includes(f);
      if (Array.from(document.querySelectorAll('[data-keep]')).some(has) || (p && !p.whole && Array.from(p.part.querySelectorAll('textarea, input')).some(has))) return false;
      const L = Array.from(recs.values()).filter(q => q !== r && !isChoice(q.el) && flat(q.value).includes(f)), times = s => s.split(f).length - 1, all = l => l.reduce((n, s) => n + times(s), 0);
      return !L.length || (L.every(q => q.who === r.who) && all(sent) > all(L.map(q => flat(q.value))));
    }
    // which boxes a call that starts now will have saved, if it succeeds
    function covers(sent, p, quiet) {
      const out = []; if (quiet || document.querySelector('.bd-over')) return out;   // nor does a page standing over this one (pageOver) save what is on it
      const last = Math.max(0, ...Array.from(recs.values(), r => r.at)), page = p && PAGE_SAVE.test(p.words), inPart = p && PART_SAVE.test(p.words);
      recs.forEach(r => {
        const el = here(r), v = el ? valueOf(el) : r.value, mineYet = !taken(r);
        const mine = mineYet && p && p.at > r.at && (p.whole ? page : inPart && (page || !p.off) && p.part.contains(el || r.el) && own(p, el));   // "Make an owner" on a card of its own, with no box in it, isn't the Save of the boxes beyond it
        const itself = mineYet && r.at === last && !(press && press.at > r.at) && r.left && Date.now() - r.left < 2500 && (isChoice(r.el) || !/\p{L}{3}/u.test(String(v)));
        if (mine || itself || (went(v, sent) && its(r, el, v, p, sent))) out.push({ r, v });
      });
      return out;
    }
    function saved(list, p) {
      list.forEach(({ r, v }) => {
        if (recs.get(r.key) !== r) { const newer = recs.get(r.key); if (newer && (newer.el === r.el || newer.who === r.who)) { newer.hasBase = true; newer.base = v; } else told(r); return; }   // changed again while it saved: only that is unsaved
        const el = here(r); if (el && !other(r, el) && valueOf(el) !== v) { r.hasBase = true; r.base = v; return; }
        recs.delete(r.key); told(r); if (p) p.gone.push(r);
      });
    }
    function failed(p) { if (!p) return; p.failed = true; p.gone.splice(0).forEach(r => { const newer = recs.get(r.key); if (newer) { newer.hasBase = r.hasBase; newer.base = r.base; } else recs.set(r.key, r); }); }
    const safe = f => { try { return f(); } catch (_) { return undefined; } };
    function watch(answer, sent, name, quiet) {
      if (!answer || typeof answer.then !== 'function' || READ_FNS.test(name || '') || (sent && DRAFTS.test(sent.action || sent.mode || ''))) return answer;
      const reads = READS.test(name || '');
      const start = () => safe(() => { const p = !quiet && alive(press) ? press : null; if (p) p.seen = Infinity;   // its call is out: the press lasts until the answer
        const list = !reads && recs.size ? covers(leaves(sent, [], 0), p, quiet) : [], out = p ? (p.out = (p.out || 0) + 1) : 0; let told = false;
        return res => { if (told) return; told = true; if (out && !--p.out) p.seen = Date.now(); if (reads) return;
          const d = res && res.data, bad = !res || res.error || (d && (d.ok === false || d.stale)) || (name === TABLE && Array.isArray(d) && !d.length);
          if (bad) failed(p); else if (!(p && p.failed)) saved(list, p); }; }) || (() => { });
      if (answer instanceof Promise) { const end = start(); answer.then(v => safe(() => end(v)), () => safe(() => end(null))); return answer; }
      const then = answer.then.bind(answer);   // a query is sent when it is awaited
      answer.then = (ok, no) => { const end = start(); return then(v => { safe(() => end(v)); return ok ? ok(v) : v; }, e => { safe(() => end(null)); if (no) return no(e); throw e; }); };
      return answer;
    }
    // for a page that keeps each change itself, on the phone (the First visit): last() is the box changed just now, kept(it) lets it go once kept
    const last = () => { const r = Array.from(recs.values()).pop(); return r && Date.now() - r.when < 100 ? r : null; };
    const box = id => recs.get('#' + id) || null;
    const kept = r => { if (r && recs.get(r.key) === r) { recs.delete(r.key); told(r); } };
    // a box typed in since is a new record, and stays
    const sofar = which => { const L = Array.from(recs.values()).filter(r => !which || which(here(r) || r.el)); return () => L.forEach(kept); };
    const carried = sent => { const S = leaves(sent, [], 0); return sofar(el => !isChoice(el) && went(valueOf(el), S)); };
    // a table's insert, update and upsert, watched like a call
    function table(q) { ['insert', 'update', 'upsert'].forEach(k => { if (q && typeof q[k] === 'function') { const f = q[k].bind(q); q[k] = (sent, ...x) => watch(f(sent, ...x), sent, TABLE); } }); return q; }
    // a part of the page put away for good (a sheet closed without saving), before it is taken off the page
    const gone = part => { safe(() => recs.forEach((r, k) => { if (part.contains(here(r) || r.el)) { recs.delete(k); told(r); } })); };
    // each box still unsaved: el is null when it has been drawn away. off: true for one he has put back as it was, or cancelled, or the page has
    // emptied; a box drawn again without his words is neither, and is left out. turning: the page is about to be drawn again, so what he cancelled goes
    const list = turning => Array.from(recs.values()).map(r => { const x = now(r), el = x && x !== LOST ? x : null;
      if ((turning && r.cancelled) || !live(r)) return r.cancelled || !x || el === r.el ? { first: r.el, off: true } : null; if (el && other(r, el)) return r.cancelled ? { first: r.el, off: true } : { el: null, first: r.el }; return { el, first: r.el, choice: isChoice(r.el), value: el ? valueOf(el) : r.value, base: r.hasBase ? r.base : null, when: r.when }; }).filter(Boolean);
    return { list, typed, before, changed, pressed, gone, refused, last, box, kept, sofar, carried, watch, table, clear: () => { recs.clear(); if (press) press.gone = []; }, any: () => Array.from(recs.values()).some(live) };
  }
  root_.UNSAVED = { make, went, leaves };
  if (typeof module !== 'undefined' && module.exports) module.exports = root_.UNSAVED;
})(typeof window !== 'undefined' ? window : globalThis);
