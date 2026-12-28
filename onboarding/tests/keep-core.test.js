// The rules for a page that saves as Tim types (onboarding/src/keep-core.js), with a stand-in for the database that saves or refuses as
// agent_keep does (migration 113): a box is saved only if the database still holds what he began from.
const assert = require('assert'), K = require('../src/keep-core.js'), out = {}, errs = [];
const t = (name, f) => { try { f(); out[name] = 'ok'; } catch (e) { errs.push(name + ': ' + e.message); } };
const db = init => { const d = Object.assign({}, init); return { d, take: s => { const stale = {}; Object.keys(s.p).forEach(f => { if (!K.same(d[f], s.was[f]) && !K.same(d[f], s.p[f])) stale[f] = d[f] == null ? '' : d[f]; });
  if (Object.keys(stale).length) return { ok: false, stale }; Object.assign(d, s.p); return { ok: true }; } }; };
const page = d => K.opened(K.recNew('lead:1', { name: 'A lead' }), Object.assign({}, d.d), 'v1');
const send = (r, d, check) => { const s = K.next(r, check); if (s) K.sent(r, s, d.take(s), 5); return s; };

t('typing is kept, sent with what it began from, then saved', () => { const d = db({ notes: 'one' }), r = page(d); K.edit(r, 'notes', 'one two'); assert(K.pending(r));
  const s = send(r, d); assert.deepStrictEqual(s.was, { notes: 'one' }); assert(!K.pending(r)); assert.strictEqual(d.d.notes, 'one two'); assert.strictEqual(K.shown(r, 'notes'), 'one two'); assert.strictEqual(r.saved, 5); });
t('typed back to what it was: nothing to save', () => { const d = db({ notes: 'one' }), r = page(d); K.edit(r, 'notes', 'on'); K.edit(r, 'notes', 'one'); assert(!K.pending(r)); assert.strictEqual(K.next(r), null); });
t('typed while it saves: the newer words go next and nothing is lost', () => { const d = db({ notes: '' }), r = page(d); K.edit(r, 'notes', 'ab'); const s = K.next(r), a = d.take(s); K.edit(r, 'notes', 'abc'); K.sent(r, s, a, 1);
  assert(K.pending(r)); send(r, d); assert.strictEqual(d.d.notes, 'abc'); assert(!K.pending(r)); });
t('put back to the start while it saves: the start is saved', () => { const d = db({ notes: 'x' }), r = page(d); K.edit(r, 'notes', 'xy'); const s = K.next(r), a = d.take(s); K.edit(r, 'notes', 'x'); K.sent(r, s, a, 1); send(r, d); assert.strictEqual(d.d.notes, 'x'); assert(!K.pending(r)); });
t('the answer was lost: his own words are never shown as another device\'s', () => { const d = db({ notes: '' }), r = page(d); K.edit(r, 'notes', 'one'); const s = K.next(r); d.take(s); K.failed(r, s, '');
  K.edit(r, 'notes', 'one two'); send(r, d); assert.deepStrictEqual(K.clashes(r), []); assert(K.pending(r)); send(r, d); assert.strictEqual(d.d.notes, 'one two'); assert(!K.pending(r)); });
t('refused outright: those words did not land, so the same words elsewhere are a clash', () => { const d = db({ notes: '' }), r = page(d); K.edit(r, 'notes', 'a'); const s = K.next(r); K.failed(r, s, 'too long', true); assert.strictEqual(K.line(r, {})[0], 'err');
  K.edit(r, 'notes', 'ab'); assert.strictEqual(r.err, ''); d.d.notes = 'a'; send(r, d); assert.deepStrictEqual(K.clashes(r), ['notes']); });
const clash = () => { const d = db({ notes: 'start', said: 's' }), r = page(d); d.d.notes = 'laptop'; K.edit(r, 'notes', 'phone'); K.edit(r, 'said', 'more'); send(r, d); return { d, r }; };
t('another device changed the same box: nothing written over, he is asked, the other boxes still save', () => { const { d, r } = clash(); assert.strictEqual(d.d.notes, 'laptop'); assert.strictEqual(r.other.notes, 'laptop'); assert.strictEqual(K.shown(r, 'notes'), 'phone');
  assert.strictEqual(K.line(r, {})[1], 'Two versions: choose one'); send(r, d); assert.strictEqual(d.d.said, 'more'); assert.strictEqual(d.d.notes, 'laptop'); });
t('keep this one', () => { const { d, r } = clash(); K.pick(r, 'notes', 'mine'); send(r, d); assert.strictEqual(d.d.notes, 'phone'); assert(!K.pending(r)); });
t('use the other one', () => { const { d, r } = clash(); K.pick(r, 'notes', 'theirs'); assert.strictEqual(K.shown(r, 'notes'), 'laptop'); send(r, d); assert.strictEqual(d.d.notes, 'laptop'); });
t('keep both', () => { const { d, r } = clash(); K.pick(r, 'notes', 'both'); send(r, d); assert.strictEqual(d.d.notes, 'phone\nlaptop'); });
t('another device changed a different box: no question', () => { const d = db({ notes: '', said: '' }), r = page(d); d.d.said = 'theirs'; K.edit(r, 'notes', 'mine'); send(r, d); assert.deepStrictEqual(d.d, { notes: 'mine', said: 'theirs' }); });
t('a box that can\'t be used yet keeps its words, and the rest saves', () => { const d = db({ low: '1', notes: '' }), r = page(d), check = (f, v) => f === 'low' && !/^\d*$/.test(v) ? 'Use numbers only.' : ''; K.edit(r, 'low', '65o'); K.edit(r, 'notes', 'n'); send(r, d, check);
  assert.deepStrictEqual(d.d, { low: '1', notes: 'n' }); assert.strictEqual(K.shown(r, 'low'), '65o'); assert.strictEqual(K.line(r, {})[1], 'Kept, not used yet'); K.edit(r, 'low', '650'); send(r, d, check); assert.strictEqual(d.d.low, '650'); });
t('undo puts back every box as the visit found it, even after it saved, and can be put back again', () => { const d = db({ notes: 'a', said: 'b' }), r = page(d); K.edit(r, 'notes', 'a1'); send(r, d); K.edit(r, 'notes', 'a2'); K.edit(r, 'said', 'b1'); send(r, d);
  const took = K.undo(r); send(r, d); assert.deepStrictEqual(d.d, { notes: 'a', said: 'b' }); K.redo(r, took); send(r, d); assert.deepStrictEqual(d.d, { notes: 'a2', said: 'b1' }); });
t('closed before it saved: opening again keeps his words, and undo starts from the new visit', () => { const d = db({ notes: 'a' }), r0 = page(d); K.edit(r0, 'notes', 'ab'); const r = K.opened(JSON.parse(JSON.stringify(r0)), { notes: 'a' }, 'v2'); assert.strictEqual(K.shown(r, 'notes'), 'ab'); send(r, d); assert.strictEqual(d.d.notes, 'ab'); });
t('opened again after another device changed it: still a question, never written over', () => { const d = db({ notes: 'a' }), r = page(d); K.edit(r, 'notes', 'ab'); d.d.notes = 'zz'; K.opened(r, { notes: 'zz' }, 'v2'); send(r, d); assert.strictEqual(r.other.notes, 'zz'); assert.strictEqual(d.d.notes, 'zz'); });
t('it had saved after all: nothing waits when the page opens', () => { const d = db({ notes: 'a' }), r = page(d); K.edit(r, 'notes', 'ab'); const s = K.next(r); d.take(s); K.failed(r, s, ''); K.opened(r, { notes: 'ab' }, 'v2'); assert(!K.pending(r)); });
t('interrupted: marked with the first time and box until he says it is finished, and it holds nothing back', () => { const d = db({ notes: '' }), r = page(d); K.edit(r, 'notes', 'half'); K.cut(r, 10, 'notes'); K.cut(r, 20, 'said'); assert.deepStrictEqual(r.cut, { at: 10, f: 'notes' });
  send(r, d); assert.strictEqual(d.d.notes, 'half'); assert(!K.idle(r)); K.finished(r); assert(K.idle(r)); });
t('no signal and saved lines', () => { const d = db({ notes: '' }), r = page(d); K.edit(r, 'notes', 'x'); assert.strictEqual(K.line(r, { off: true, here: 'phone' })[1], 'No signal. Kept on this phone'); assert.strictEqual(K.line(r, {})[1], 'Saving...'); send(r, d); assert.strictEqual(K.line(r, { time: () => '10:52am' })[1], 'Saved 10:52am'); });
t('lists and choices compare whatever order their parts are in', () => { assert(K.same({ a: 1, b: [1, 'x'] }, { b: [1, 'x '], a: 1 })); assert(K.same(null, '')); assert(!K.same(['a', 'b'], ['b', 'a'])); });
// anything typed, sent, lost or refused in any order on two devices: once settled, nothing typed was ever written over without a question
t('two devices at random', () => { let seed = 7; const R = n => (seed = (seed * 1103515245 + 12345) % 2147483648) % n;
  for (let run = 0; run < 400; run++) { const d = db({ a: '', b: '' }), L = [page(d), page(d)], fly = [null, null]; let n = 0;
    for (let i = 0; i < 40; i++) { const k = R(2), r = L[k], f = R(2) ? 'a' : 'b'; switch (R(5)) {
      case 0: case 1: K.edit(r, f, 'w' + (++n)); break;
      case 2: if (!fly[k]) { const s = K.next(r); if (s) fly[k] = { s, a: R(4) ? d.take(s) : null, lost: R(3) === 0 }; } break;
      case 3: if (fly[k]) { const x = fly[k]; fly[k] = null; if (!x.a || x.lost) K.failed(r, x.s, ''); else K.sent(r, x.s, x.a, i); } break;
      default: if (K.clashes(r).length) { const c = K.clashes(r)[0], theirs = r.other[c]; assert(!K.same(theirs, K.shown(r, c)), 'asked about the same words'); K.pick(r, c, ['mine', 'theirs', 'both'][R(3)]); } } }
    L.forEach((r, k) => { if (fly[k]) K.failed(r, fly[k].s, ''); for (let g = 0; g < 20 && K.pending(r); g++) { K.clashes(r).forEach(c => K.pick(r, c, 'mine')); const s = K.next(r); if (s) K.sent(r, s, d.take(s), 9); } assert(!K.pending(r), 'never settled'); });
    } });
out.errs = errs; console.log(JSON.stringify(out, null, 1));
