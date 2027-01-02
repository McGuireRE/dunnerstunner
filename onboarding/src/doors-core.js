// The doors round a listing (LISTINGS-PLAN.md): given the house numbers on its street, the 20 or the 30 to knock, in walking order. Pure: no page, no
// database, no network. Who is left out is never decided here: the database says that (141, door_marks), when they are drawn and when a run opens.
//   DOORS.parse(text)       "40A Sample Street, Kenmure" or "2/40 Sample Street" -> { n: '40A', num, let, street, covers, clean }, or null when it has no number or no street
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
  // Read as the database reads it (141, door_read: one list of spellings holds both to it, tests/door-spellings.json). read(text) -> { toks: every door it covers ('14A'), street, clean,
  // unit: two numbers that are a flat and its building ("2, 14"), not two doors }. clean is false when something in it is left unread
  const ONE = '[0-9]{1,6}[a-z]?', LIST = `\\b${ONE}(?:(?:\\s*[-&+,;/]\\s*|\\s+(?:to|and|or|through|thru|till|til|until)\\s+|\\s+)${ONE}\\b|(?:\\s*[-&+,]\\s*|\\s+(?:to|and|or)\\s+)[a-z]\\b)*\\b`, UNIT = '\\b(?:flats?|units?|apartments?|apts?|villas?|suites?|shops?|levels?|lvl|floors?|studio|townhouse|block)\\.?\\s*';
  const KIND = new Set('st str strt street saint rd road ave av aven avenu avenue cres cr cresc crs crescent pl plc place tce ter terr terace terrace dr drv dve drive ln la lane hwy hway hiway highwy highway ct crt court gr grv grove pde parade sq square cl close esp esplande esplanade blvd boulevard hts heights trk track rise way row walk mews quay loop crest octagon mall steps path'.split(' '));
  const sub = (s, re, to) => s.replace(new RegExp(re, 'gi'), to), words = t => t.toLowerCase().replace(/['\u2018\u2019`\u00b4]/g, '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').split(/[^a-z0-9]+/).filter(Boolean), clip = t => t.replace(/^[ ,.;]+|[ ,.;]+$/g, '');
  function readAs(t) {
    let s = clip(String(t == null ? '' : t).replace(/[\u2010-\u2015\u2212]/g, '-').replace(/#/g, '').replace(/\u00bd/g, ' 1/2').replace(/\s+/g, ' ')), u, odd = false; const none = { toks: [], street: '', clean: false, unit: false };
    u = s.replace(/(,|\s)\s*r\.?\s?d\.?\s*[0-9]{1,2}\s*(?=,|$)/gi, ''); if (/[0-9]/.test(u)) s = u;
    s = sub(s, `\\bbetween\\s+(${ONE})\\s+(?:and|&)\\s+`, '$1 to ');
    if (/^[0-9]+\s+[13]\/[24]\s/.test(s)) s = s.replace(/^([0-9]+)\s+[13]\/[24]\s/, '$1 '); else if (/[0-9]\s+[13]\/[24]\b/.test(s)) odd = true;
    u = sub(s, `${UNIT}(?:${ONE}|[a-z])\\b\\s*[,/-]?\\s*`, ' '); s = /[0-9]/.test(u) ? u : sub(s, `${UNIT}(?=[0-9])`, '');
    s = sub(s, '\\b(?:no|nos|num|number|numbers|house)\\b\\.?\\s*(?=[0-9])', ''); s = sub(s, `\\b${ONE}\\s*-\\s*${ONE}/(?=[0-9])`, ''); s = sub(s, `\\b(${ONE})/(${ONE})/(?=[0-9])`, '$1, $2, '); s = sub(s, `\\b(?:${ONE}|[a-z])/(?=[0-9])`, '');
    s = clip(sub(s, '\\b([0-9]+)\\s+([a-z])\\s+(?=[a-z]+\\.?\\s+[a-z])', '$1$2 ').replace(/\s+/g, ' '));
    const L = [...s.matchAll(new RegExp(LIST, 'gi'))].map(m => {
      const pre = s.slice(0, m.index), post = s.slice(m.index + m[0].length), bef = clip(pre.replace(/^.*[,;]\s*(?=[^,;]*[a-z])/i, '')); let aft = clip(clip(post).split(',')[0]); if (!/^[a-z]/i.test(aft)) aft = ''; const a = words(aft), b = words(bef);
      return { list: m[0], pre, post, bef, aft, at: a.some((w, i) => KIND.has(w) && (i > 0 || (a.length === 1 && !/^(st|saint)$/.test(w)))), bt: b.length > 1 && KIND.has(b[b.length - 1]) && !/[0-9]/.test(bef) }; });
    let got = 1, x = L.find(y => y.at); if (!x) { got = 2; x = L.find(y => y.bt); } if (!x) { got = 3; x = L.find(y => y.aft); } if (!x) return none;
    const rest = `${x.pre} ${x.post}`.replace(/\b9[0-9]{3}\b/g, ''), clean = !odd && !(got !== 2 && x.bt) && !(got === 2 && x.aft && !/^\s*,/.test(x.post)) && !/[0-9]/.test(rest) && !/\b(cnr|corner|opposite|opp|behind|near|beside|between|next)\b/i.test(rest);
    const toks = [], up = (a, b) => { for (let c = a.charCodeAt(0) + 1; c < b.charCodeAt(0); c++) toks.push(prev + String.fromCharCode(c)); }; let prev = null, pl = '', run = false, count = 0;
    for (const e of x.list.toUpperCase().matchAll(/([0-9]{1,6})([A-Z]?)|\b([A-Z])\b|(-|\bTO\b|THROUGH|THRU|TILL|TIL|UNTIL)/g)) {
      if (e[4]) { run = true; continue; }
      if (e[3]) { if (run && pl && e[3] > pl) up(pl, e[3]); toks.push(prev + e[3]); pl = e[3]; }
      else { const n = +e[1]; count++; if (run && prev != null && n > prev && n - prev <= 100) for (let i = prev + 1; i < n; i++) toks.push(String(i)); else if (run && n === prev && pl && e[2] > pl) up(pl, e[2]); toks.push(n + e[2]); prev = n; pl = e[2]; }
      run = false;
    }
    const two = count === 2 && /^[0-9]+[a-z]?(\s*,\s*|\s+)[0-9]+[a-z]?$/i.test(x.list), [a, b] = two ? [parseInt(toks[0], 10), prev] : [0, 0];
    return { toks: [...new Set(toks)], street: got === 2 ? x.bef : x.aft, clean, unit: two && (!/,/.test(x.list) || Math.abs(b - a) > 6 || (b - a) % 2 !== 0) };
  }
  function parse(t) { const d = readAs(t), r = d.toks.length && d.street ? read(d.unit ? d.toks[d.toks.length - 1] : d.toks[0]) : null; return r ? { n: r.n, num: r.num, let: r.let, street: d.street, covers: d.toks, clean: d.clean } : null; }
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
  const api = { read: readAs, parse, pick, guess };
  if (typeof module !== 'undefined' && module.exports) module.exports = api; else root.DOORS = api;
})(typeof window !== 'undefined' ? window : this);
