// The doors round a listing (LISTINGS-PLAN.md): given the house numbers on its street, the 20 or the 30 to knock, in walking order. Pure: no page, no
// database, no network. Who is left out is never decided here: the database says that (141, door_marks), when they are drawn and when a run opens.
//   DOORS.parse(text)       "40A Sample Street, Kenmure" or "2/40 Sample Street" -> { n: '40A', num, let, street }, or null when it has no number
//   DOORS.pick(home, doors, size)   home: '40A'. doors: [{ n, to?, flats? }]. size: 20 or 30. -> { own: [...], over: [...], walk: [...], home }
//        own    the 5 nearest each way on the home's own side (odd or even, as its own number is)
//        over   over the road, each way from the nearest number to it: 5 each way, or 10 each way for 30
//        walk   own in order of number, then over the road and back down: each { n, to?, flats?, side: 'own' | 'over' }. The home itself is never in it
//        home   its own door if it is on the list. Both sides are in order of number, for the drawing
//   DOORS.guess(home, size) the same from plain numbers counted out from the home's, for when the council didn't answer. No letters, none below 1
// A street's end gives fewer doors; the other way is never made longer to fill them. A side with no numbers (a park, water, or a street numbered in
// one run along the only side with homes on it: then odd and even are neighbours, and both groups are the nearest ones) simply gives none.
(function (root) {
  'use strict';
  const RE = /^(\d{1,6})([A-Z]?)$/, EACH = { 20: [5, 5], 30: [5, 10] };
  const read = n => { const m = RE.exec(String(n == null ? '' : n).trim().toUpperCase()); return m && +m[1] > 0 ? { n: +m[1] + m[2], num: +m[1], let: m[2] } : null; };
  const before = (a, b) => a.num - b.num || (a.let < b.let ? -1 : a.let > b.let ? 1 : 0);
  function parse(t) {
    let s = String(t == null ? '' : t).replace(/[\u2010-\u2015]/g, '-').replace(/\s+/g, ' ').trim();
    s = s.replace(/^(?:flat|unit|apartment|apt)\.?\s*[0-9]*[a-z]?\s*,?\s+(?=\d)/i, '').replace(/^[0-9]*[a-z]?\s*\/\s*(?=\d)/i, '');
    const m = /^(\d{1,6}[a-z]?)(?:\s*-\s*\d{1,6}[a-z]?)?\s+([^,]*[a-z][^,]*)/i.exec(s), r = m && read(m[1]);
    return r ? { n: r.n, num: r.num, let: r.let, street: m[2].trim() } : null;
  }
  function pick(home, doors, size) {
    const h = read(home), e = EACH[size]; if (!h || !e) return { own: [], over: [], walk: [], home: null };
    const seen = new Map();
    (doors || []).forEach(d => { const r = read(d && d.n), t = read(d && d.to); if (r && !seen.has(r.n)) seen.set(r.n, Object.assign(r, t && t.num > r.num ? { to: t.n } : {}, +d.flats > 1 ? { flats: +d.flats } : {})); });
    const all = [...seen.values()].sort(before), self = all.find(d => before(d, h) === 0) || null;
    // a home whose number sits inside another door's range ("36-38" for 38) is that door: it is not its own neighbour
    const inside = self || all.find(d => d.to && read(d.to).num >= h.num && d.num <= h.num && (h.num - d.num) % 2 === 0) || null, mid = inside || h;
    const side = (same, k) => { const A = all.filter(d => d !== inside && (Math.abs(d.num - h.num) % 2 === 0) === same); return A.filter(d => before(d, mid) < 0).slice(-k).concat(A.filter(d => before(d, mid) > 0).slice(0, k)); };
    const out = (d, s) => Object.assign({ n: d.n }, d.to ? { to: d.to } : {}, d.flats ? { flats: d.flats } : {}, { side: s });
    const own = side(true, e[0]).map(d => out(d, 'own')), over = side(false, e[1]).map(d => out(d, 'over'));
    return { own, over, walk: own.concat(over.slice().reverse()), home: inside ? out(inside, 'own') : null };
  }
  function guess(home, size) {
    const h = read(home); if (!h) return pick(null);
    const list = []; for (let i = Math.max(1, h.num - 20); i <= h.num + 20; i++) list.push({ n: String(i) });
    return pick(String(h.num), list, size);
  }
  const api = { parse, pick, guess };
  if (typeof module !== 'undefined' && module.exports) module.exports = api; else root.DOORS = api;
})(typeof window !== 'undefined' ? window : this);
