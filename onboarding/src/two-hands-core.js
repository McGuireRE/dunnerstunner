// An agreement that is out with its owners can be changed by Tim and by them at the same moment (Tim, 31 December 2026: "please schedule that fix").
// His Save writes only what he has changed, onto the agreement as it is now. What an owner changed and he didn't is kept, and comes onto his page. Where both
// changed the same thing, nothing is written until he has chosen. The rules alone, with nothing about the page or the database, so they are tested alone
// (two-hands-core.test.js).
//   base    what this page was opened on, or last saved       mine    what it holds now       theirs   what the database holds now
(function (root) {
  'use strict';
  const K = root.KEEPC || (typeof require === 'function' ? require('./keep-core.js') : null);
  const has = (o, k) => Object.prototype.hasOwnProperty.call(o || {}, k), at = (o, k) => has(o, k) && o[k] !== undefined ? o[k] : null;
  const same = (a, b) => K.same(a, b) || (K.blank(a) && K.blank(b));
  // the plain-English guide and "Before signing": each tick is its own, so ticks made on both are all kept, and one taken off is taken off
  const TICKS = ['a:guide', 'a:acks'], list = x => Array.isArray(x) ? x.map(String) : [];
  const ticks = (b, m, t) => { b = list(b); m = list(m); t = list(t); return [...new Set(t.filter(x => !(b.includes(x) && !m.includes(x))).concat(m.filter(x => !b.includes(x))))].sort((x, y) => (+x - +y) || (x < y ? -1 : 1)); };
  // answers that mean nothing apart (a Yes and its details, a price and what it is based on) are one thing: those that share an answer are joined
  function joined(pairs) { const out = []; (pairs || []).forEach(p => { const hit = out.filter(g => g.some(k => p.includes(k))), g = [...new Set(hit.flat().concat(p))]; hit.forEach(h => out.splice(out.indexOf(h), 1)); out.push(g); }); return out; }

  // the terms and answers, one key each ('c:ask', 'a:pBed', 'address', 'campaign'). o.auto: what the page put in by itself, never his. o.groups: what goes together.
  // o.theirs: keys that are never his to write from here. An answer whose name begins with _ is how far someone has got, never a term
  //   put: what the agreement should say now   took: what came from them   his: what he changed   two: [[keys]] changed by both, his choice
  function terms(base, mine, theirs, o) {
    o = o || {}; const auto = o.auto || {}, never = o.theirs || [], keys = [...new Set([base, mine, theirs].flatMap(x => Object.keys(x || {})))], put = {}, took = [], his = [], two = [];
    const quiet = k => /^[ac]:_/.test(k), plain = k => !quiet(k) && !TICKS.includes(k) && !never.includes(k), off = k => !same(at(mine, k), at(theirs, k));
    const byMe = k => !same(at(mine, k), at(base, k)) && !(has(auto, k) && same(at(mine, k), auto[k])), byThem = k => !same(at(theirs, k), at(base, k));
    const me = new Set(keys.filter(k => plain(k) && off(k) && byMe(k))), them = new Set(keys.filter(k => plain(k) && off(k) && byThem(k))), both = new Set();
    joined(o.groups).concat(keys.map(k => [k])).forEach(g => { const l = g.filter(k => !both.has(k) && (me.has(k) || them.has(k))); if (l.some(k => me.has(k)) && l.some(k => them.has(k))) { l.forEach(k => both.add(k)); two.push(l); } });
    keys.forEach(k => { let v = at(mine, k);
      if (TICKS.includes(k)) { v = same(at(theirs, k), at(base, k)) ? at(mine, k) : same(at(mine, k), at(base, k)) ? at(theirs, k) : ticks(at(base, k), at(mine, k), at(theirs, k)); if (!same(v, at(mine, k))) took.push(k); if (!same(v, at(theirs, k))) his.push(k); }
      else if (never.includes(k) || (quiet(k) && !byMe(k)) || (them.has(k) && !me.has(k) && !both.has(k))) { v = at(theirs, k); if (off(k)) took.push(k); }
      else if (quiet(k) ? off(k) : me.has(k)) his.push(k);
      else if (has(auto, k) && off(k) && !both.has(k) && !K.blank(at(theirs, k))) v = at(theirs, k);   // the page's own wording of an answer that is there already (a line break its box can't hold): left as it was
      if (v !== null) put[k] = v; });
    return { put, took, his, two };
  }

  // the owners. An owner is known by the id the database gave them; one he has just added here has none yet. del: the ids he has taken off here
  //   list: who is on it now   del: who is still to come off   took: [{ id, name, what }]   two: [{ id, f, name, mine, theirs }], f 'off' for one he took off and they changed
  const FIELDS = ['legal_name', 'pref_name', 'email', 'phone'], val = (p, f) => { const v = String((p || {})[f] || '').trim(); return f === 'email' ? v.toLowerCase() : v; }, who = p => val(p, 'legal_name') || val(p, 'email') || 'An owner';
  function people(base, mine, theirs, del) {
    base = base || []; const by = (l, id) => (l || []).find(p => p.id === id), out = [], took = [], two = [], off = [], left = new Set(), gone = del || [];
    // one he has just added, who is there already by the same name and email: his own Save whose answer never came back, or an owner added them too. The same person, never two.
    // With no email on either they must have the same phone as well. Neither page began from the other's, so what he left empty is filled, and what differs is asked
    (mine || []).filter(p => !p.id && val(p, 'legal_name')).forEach(p => { const t = (theirs || []).find(x => !by(base, x.id) && !by(mine, x.id) && !gone.includes(x.id) && val(x, 'legal_name') === val(p, 'legal_name') && val(x, 'email') === val(p, 'email') && (val(p, 'email') || val(x, 'phone') === val(p, 'phone'))); if (t) p.id = t.id; });
    (mine || []).filter(p => p.id).forEach(p => {
      const t = by(theirs, p.id), b = by(base, p.id) || {}; if (!t) { took.push({ id: p.id, name: who(p), what: 'off' }); return; } left.add(p.id);
      if (t.signed_at) { if (!p.signed_at && FIELDS.some(f => val(p, f) !== val(t, f))) took.push({ id: p.id, name: who(t), what: 'signed' }); out.push(Object.assign({}, t)); return; }   // who they are is theirs now
      const n = Object.assign({}, t); FIELDS.forEach(f => { const m = val(p, f), h = val(t, f), w = val(b, f); if (m === h) return; if (m === w) { took.push({ id: p.id, name: who(t), what: f }); return; }
        n[f] = p[f]; if (h !== w) two.push({ id: p.id, f, name: who(t), mine: p[f] || '', theirs: t[f] || '' }); }); out.push(n); });
    (theirs || []).filter(t => !left.has(t.id)).forEach(t => { const b = by(base, t.id);
      if (!gone.includes(t.id)) { out.push(Object.assign({}, t)); took.push({ id: t.id, name: who(t), what: 'new' }); return; }
      if (t.signed_at) { out.push(Object.assign({}, t)); took.push({ id: t.id, name: who(t), what: 'signed' }); return; }
      off.push(t.id); if (b && FIELDS.some(f => val(b, f) !== val(t, f))) two.push({ id: t.id, f: 'off', name: who(t), mine: '', theirs: FIELDS.map(f => t[f]).filter(Boolean).join(', ') }); });
    // one he has just added stays after everyone who has a place already. The empty row a page starts with is nobody
    (mine || []).filter(p => !p.id && FIELDS.some(f => val(p, f))).forEach(p => out.push(p));   // itself, so the id the database gives them reaches the page
    return { list: out, del: off, took, two };
  }
  // has anyone's name, email, phone or signature moved between two reads
  const moved = (a, b) => { const s = l => JSON.stringify((l || []).map(p => [p.id, !!p.signed_at].concat(FIELDS.map(f => val(p, f)))).sort()); return s(a) !== s(b); };
  const API = { terms, people, moved, joined, same, FIELDS };
  root.TWOH = API;
  if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
