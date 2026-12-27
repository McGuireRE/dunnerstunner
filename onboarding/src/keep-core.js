// Pages that save as Tim types (Tim, 28 December 2026: "I don't want to lose information if the screen is lost, someone interjects or calls,
// or i forget to hit save. Maybe a confirm draft option so that i know that the work was interrupted").
// The rules of one page's record, with nothing about the page or the database in here, so they are tested alone (keep-core.test.js).
//
// A record is one page's boxes: a lead, a person, a home's facts, a draft appraisal. It lives on the device, and holds
//   srv    what the database is known to have in each box           open   what each box held when this visit began (for "Undo my changes")
//   v      what he has typed and the database hasn't said it has    base   what the database had when he began that (it refuses the save if
//   tried  words sent with no answer back: they may have landed            another device has changed it since)
//   other  the other device's words, where both changed one box     bad    why a box can't be used yet; its words are kept all the same
//   cut    { at, f }: he was cut off part way through, in box f. A reminder only: it never holds words back, and never stops him
(function (root) {
  'use strict';
  const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
  // the same content whatever order the database keeps its keys in; nothing and an empty box are one thing
  const norm = x => x == null ? '' : Array.isArray(x) ? x.map(norm) : typeof x === 'object' ? Object.keys(x).sort().reduce((o, k) => { const v = norm(x[k]); if (v !== '') o[k] = v; return o; }, {}) : typeof x === 'string' ? x.replace(/\r\n?/g, '\n').trim() : x;
  const same = (a, b) => JSON.stringify(norm(a)) === JSON.stringify(norm(b));
  // his own words come back: some boxes are kept by the database with their line breaks as spaces
  const echo = (a, b) => { const flat = x => typeof x === 'string' ? x.replace(/\s+/g, ' ') : x; return same(flat(a), flat(b)); };
  const blank = x => { const n = norm(x); return n === '' || typeof n === 'object' && !Object.keys(n).length; };
  const recNew = (key, meta) => Object.assign({ key, name: '', path: '' }, meta, { visit: '', srv: {}, open: {}, v: {}, base: {}, tried: {}, other: {}, bad: {}, cut: null, err: '', saved: null, at: null });
  const drop = (r, f) => ['v', 'base', 'tried', 'other', 'bad'].forEach(k => { delete r[k][f]; });
  // the page opens (or is read again): what the database has now. A box with words of his still waiting keeps them, and what they began from
  function opened(r, srv, visit) {
    Object.keys(srv).forEach(f => { r.srv[f] = srv[f]; if (has(r.v, f) && same(r.v[f], srv[f])) drop(r, f); });
    if (visit && visit !== r.visit) { r.visit = visit; r.open = {}; }
    return r;
  }
  const shown = (r, f) => has(r.v, f) ? r.v[f] : r.srv[f];
  function edit(r, f, value, now) {
    if (!has(r.open, f)) r.open[f] = shown(r, f) === undefined ? null : shown(r, f);
    r.err = ''; delete r.bad[f]; r.at = now || r.at;
    if (!has(r.v, f)) { if (same(value, r.srv[f])) return r; r.base[f] = r.srv[f]; }
    r.v[f] = value;
    // back to what the database has: nothing to save, unless words sent earlier may have landed or the other device's are still to settle
    if (same(value, r.base[f]) && !has(r.tried, f) && !has(r.other, f)) drop(r, f);
    return r;
  }
  const waiting = r => Object.keys(r.v);
  const pending = r => waiting(r).length > 0;
  const clashes = r => Object.keys(r.other);
  // what goes now: check(f, value, all) says why a box can't be used yet, or ''. null: nothing can go
  function next(r, check) {
    const p = {}, was = {}; r.bad = {};
    const all = Object.assign({}, r.srv, r.v);
    waiting(r).forEach(f => { if (has(r.other, f)) return; const no = check ? check(f, r.v[f], all) : ''; if (no) { r.bad[f] = no; return; } p[f] = r.v[f]; was[f] = r.base[f] === undefined ? null : r.base[f]; });
    const fs = Object.keys(p); if (!fs.length) return null;
    fs.forEach(f => { (r.tried[f] = r.tried[f] || []).push(p[f]); if (r.tried[f].length > 6) r.tried[f].shift(); });
    return { p, was, visit: r.visit };
  }
  // the database's answer. ok: what went is saved, and a box typed in since goes next. stale: { box: what it holds } for each that another
  // device changed, and nothing was saved; words of his own that landed with their answer lost are not another device's
  function sent(r, s, ans, now) {
    if (ans && ans.ok) {
      Object.keys(s.p).forEach(f => { const got = ans.now && has(ans.now, f) ? ans.now[f] : s.p[f]; r.srv[f] = got; delete r.tried[f];
        if (!has(r.v, f)) return; if (same(r.v[f], s.p[f])) drop(r, f); else r.base[f] = got; });
      r.saved = now || null; r.err = ''; return r;
    }
    const st = (ans && ans.stale) || {};
    Object.keys(st).forEach(f => { r.srv[f] = st[f]; if (!has(r.v, f)) return;
      if ((r.tried[f] || []).slice(0, -1).some(x => echo(x, st[f]))) { r.base[f] = st[f]; r.tried[f] = []; return; }
      if (echo(r.v[f], st[f])) return drop(r, f); r.other[f] = st[f]; });
    return r;
  }
  // refused by the database, or it couldn't be reached: the words stay. sure: it answered, so what went certainly did not land
  function failed(r, s, msg, sure) { if (sure) Object.keys(s.p).forEach(f => { if (r.tried[f]) { r.tried[f].pop(); if (!r.tried[f].length) delete r.tried[f]; } }); r.err = msg || ''; return r; }
  // his answer where two devices changed one box: 'mine', 'theirs', or 'both' (words only: this device's first)
  function pick(r, f, how) {
    if (!has(r.other, f)) return r; const t = r.other[f]; delete r.other[f]; delete r.tried[f]; r.srv[f] = t;
    if (how === 'theirs') { drop(r, f); return r; }
    r.base[f] = t; if (how === 'both') r.v[f] = [r.v[f], t].map(x => String(x == null ? '' : x).trim()).filter(Boolean).join('\n');
    if (same(r.v[f], t)) drop(r, f);
    return r;
  }
  // "Undo my changes": every box back to what it held when this visit began, saved like any other change. Gives what it took away, for "Put them back"
  const changed = r => Object.keys(r.open).filter(f => !same(shown(r, f), r.open[f]));
  function undo(r, now) { const took = {}; changed(r).forEach(f => { took[f] = shown(r, f); if (has(r.other, f)) pick(r, f, 'mine'); edit(r, f, r.open[f], now); }); return took; }
  const redo = (r, took, now) => { Object.keys(took).forEach(f => edit(r, f, took[f], now)); return r; };
  // cut off part way: a call, the screen locking, the page closing. The first time stands until he says it is finished
  function cut(r, at, f) { if (!r.cut) r.cut = { at, f: f || '' }; return r; }
  function finished(r) { r.cut = null; return r; }
  // nothing to keep on the device: all saved, and nothing marked
  const idle = r => !pending(r) && !r.cut;
  // the one line at the top of the page: [kind, words]. o: { off: no signal, busy, here: 'phone' or 'laptop', time(at) }
  function line(r, o) {
    const bad = Object.keys(r.bad)[0], where = 'this ' + (o.here || 'device');
    if (clashes(r).length) return ['warn', 'Two versions: choose one'];
    if (r.err) return ['err', 'Not saved: ' + r.err];
    if (pending(r) && o.local) return ['warn', `Kept on ${where} until you save`];
    if (pending(r) && o.off) return ['warn', `No signal. Kept on ${where}`];
    if (bad) return ['warn', 'Kept, not used yet'];
    if (pending(r) || o.busy) return ['busy', 'Saving...'];
    return r.saved ? ['ok', 'Saved ' + o.time(r.saved)] : ['ok', ''];
  }
  const API = { recNew, opened, shown, edit, pending, waiting, clashes, next, sent, failed, pick, changed, undo, redo, cut, finished, idle, line, same, blank };
  root.KEEPC = API;
  if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
