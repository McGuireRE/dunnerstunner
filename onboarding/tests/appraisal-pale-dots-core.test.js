// Pale dots for every suburb sale on the price evidence graph (089, look 13, Tim, December 2026), run in Node with no browser and
// invented homes only. Covers: (1) a copy sealed at look 12 or below draws EXACTLY as it did before this change, byte for byte, against
// the frozen drawing at 9f596e8 (tests/files/*-9f596e8.js), even with the suburb's sales in it and dots crowding each other; (2) look 13
// and a live page: every other home sold is a pale dot behind the numbered ones, from the same rows as the "Every home sold in" table; a
// sale that is also a comparable is drawn once; the scale holds them all; the key, the description, the figures; none when the table is
// off or empty; (3) a numbered dot is never moved more than 37 days from its true date, and never up or down; it overlaps by a third
// at most wherever that is possible; (4) the full-size graph draws the same dots.
const fs = require('fs'), path = require('path'), vm = require('vm');
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const SRC = path.join(__dirname, '..', 'src'), FILES = path.join(__dirname, 'files');
const load = (mk, core) => { const ctx = vm.createContext({ window: {}, console, Date, Math, JSON, Intl, Number, String, Array, Object, RegExp, isFinite, Set }); vm.runInContext(fs.readFileSync(mk, 'utf8'), ctx); vm.runInContext(fs.readFileSync(core, 'utf8'), ctx); return ctx.window; };
const NEW = load(path.join(SRC, 'market-core.js'), path.join(SRC, 'appraisal-core.js')), OLD = load(path.join(FILES, 'market-core-9f596e8.js'), path.join(FILES, 'appraisal-core-9f596e8.js'));
const A = NEW.APPR, M = NEW.MKT;
const rec = look => Object.assign({ title: 'RB', address: 'RB 4 Pale Road, Rbvale', prepared_on: '2026-12-16', setup: { v: 1 }, fields: { ranges: [{ key: 'A', option: 'Your home', low: 640000, high: 700000 }] }, sections: [{ type: 'para', text: 'RB.' }] }, look ? { look } : {});
const c = (id, address, price, on, o) => Object.assign({ id, position: 1, status: 'sold', address, suburb: 'Rbvale', price, sold_on: on, ring: 'suburb' }, o || {});
const comps = [c('a', 'RB 1 Dot Road, Rbvale', 650000, '2026-10-01'), c('b', 'RB 2 Dot Road, Rbvale', 652000, '2026-10-03'), c('d', 'RB 3 Dot Road, Rbvale', 655000, '2026-10-05'), c('e', 'RB 4 Dot Road, Rbvale', 648000, '2026-10-06'),
  c('f', 'RB 5 Dot Road, Rbvale', 690000, '2026-08-01', { status: 'context' }), c('l', 'RB 6 Dot Road, Rbvale', 699000, null, { status: 'listed', listed_on: '2026-11-20', method: 'Asking price' }), c('h', 'RB-HIDDEN 7 Dot Road, Rbvale', 700000, '2026-09-09', { shown: false })];
const row = (address, price, on) => ({ suburb: 'Rbvale', sold_on: on, price, address, source: 'reinz' });
const rows = [row('RB 1 Dot Road, Rbvale', 650000, '2026-10-01'), row('rb 2 Dot  Road, Rbvale', 652000, '2026-10-20'), row('RB 3 Dot Road, Rbvale', 641000, '2026-10-12'), row('RB 6 Dot Road, Rbvale', 512000, '2026-02-02'), row('RB 1 Dot Road, Rbvale', 455000, '2026-01-10'),
  row('RB 20 Far Street, Rbhill', 352000, '2026-03-03'), row('RB 21 Dear Street, Rbvale', 1240000, '2026-05-05'), row('RB-HIDDEN 7 Dot Road, Rbvale', 700000, '2026-09-09'), row('RB 22 <b>Odd</b> Street', 600000, '2025-12-20'), row('RB 23 Noprice', 0, '2026-04-04'), row('RB 24 Nodate', 500000, null)];
const SS = { suburb: 'Rbvale', suburbs: ['Rbvale', 'Rbhill'], area: 'Rbvale and Rbhill', from: '2025-12-16', to: '2026-12-16', rows };
const ev = (ss, list) => ({ comps: list || comps, photos: {}, months: [], market: false, suburbSales: ss });
const cut = (h, cls) => { const s = h.indexOf('<svg class="mk-v ' + cls); return s < 0 ? '' : h.slice(s, h.indexOf('</svg>', s)); };
const evPart = h => { const s = h.indexOf('<div class="apv-card">'); return h.slice(s, h.indexOf('</div>', s)); };
const pale = s => [...s.matchAll(/<circle class="mk-other" cx="([\d.-]+)" cy="([\d.-]+)" r="([\d.]+)"><title>([^<]*)<\/title>/g)].map(m => ({ x: +m[1], y: +m[2], r: +m[3], t: m[4] }));

// ── 1. look 12 and below, byte for byte ──
for (let look = 1; look <= 12; look++) for (const [k, ss] of [['sales', SS], ['none', undefined], ['empty', Object.assign({}, SS, { rows: [] })]]) {
  const a = OLD.APPR.render(rec(look), ev(ss)), b = A.render(rec(look), ev(ss)); expect(a === b, 'look ' + look + ' (' + k + ') draws exactly as before');
}
expect(A.LOOK === 20 && A.sealedLook({ look: 15 }) === 15 && A.sealedLook({ look: 14 }) === 14 && A.sealedLook({ look: 13 }) === 13 && A.sealedLook({ look: 12 }) === 12, 'the look is 18, and a copy sealed at 13 stays at 13');

// ── 2. look 13 and live ──
for (const look of [0, 13]) {
  const h = A.render(rec(look), ev(SS)), g = evPart(h), tag = look ? 'sealed at 13' : 'live';
  for (const cls of ['n', 'w']) { const s = cut(g, cls), p = pale(s); out[tag + cls] = p.map(x => x.t);
    expect(p.length === 6, tag + ' ' + cls + ': six pale dots: ' + JSON.stringify(p.map(x => x.t)));
    expect(!p.some(x => /RB [23] Dot/i.test(x.t)) && !p.some(x => /RB 1 Dot Road, Rbvale: \$650,000/.test(x.t)), tag + ': a sale that is also a comparable (the same address, by its price or a date near it) is drawn once');
    expect(p.some(x => x.t === 'RB 1 Dot Road, Rbvale: $455,000, sold 10 January 2026') && p.some(x => /^RB 6 Dot Road, Rbvale: \$512,000/.test(x.t)), tag + ': the same home\'s other sale is its own dot, and so is the last sale of a home for sale now');
    expect(p.some(x => /&lt;b&gt;/.test(x.t)) && !/<b>/.test(s), tag + ': the address is only ever words');
    expect(s.lastIndexOf('mk-other"') < s.indexOf('class="mk-dot') && s.indexOf('mk-range') < s.indexOf('mk-others') && s.indexOf('mk-range-lab') > s.lastIndexOf('mk-other"') && (s.match(/mk-range-lab/g) || []).length === 1 && (s.match(/class="mk-dot /g) || []).length === 6, tag + ': the pale dots behind the numbered ones and the range\'s label, no number on them');
    const L = cls === 'w' ? 58 : 50, R = (cls === 'w' ? 760 : 340) - 14, B = (cls === 'w' ? 300 : 236) - 30; expect(p.every(x => x.x > L + x.r && x.x < R - x.r && x.y > 12 + x.r && x.y < B - x.r && x.r <= 5), tag + ' ' + cls + ': the scale holds every one: ' + JSON.stringify(p)); }
  expect(/<span><i class="mk-key other"><\/i>Every other home sold in Rbvale and Rbhill in the past year<\/span>/.test(g) && /Every other home sold in Rbvale and Rbhill in the past year, 6 sales, is a small pale dot each/.test(g), tag + ': a line in the key and the description');
  expect((g.match(/<tbody>.*?<\/tbody>/)[0].match(/<tr>/g) || []).length === 6 && !/Far Street/.test(g.slice(g.indexOf('<details'))), tag + ': the figures under it are the comparables\'');
  expect(/Tap a numbered dot to see the home/.test(g) && /mk-tip no-print" role="status"/.test(g), tag + ': how to use it');
}
const none = [['off', undefined], ['empty', Object.assign({}, SS, { rows: [] })], ['no suburb', Object.assign({}, SS, { suburb: ' ' })], ['only the comparable', Object.assign({}, SS, { rows: rows.slice(0, 1) })]];
for (const [k, ss] of none) { const g = evPart(A.render(rec(0), ev(ss))); expect(/mk-scatter/.test(g) && !/mk-other|key other|mk-tip|pale/.test(g) && /Tap a dot to see the home/.test(g), 'no pale dots, no key, no tip (' + k + ')'); }
expect(A.render(rec(0), ev(SS)) === A.render(rec(0), ev(SS)) && !/apv-card/.test(A.render(rec(0), ev(SS, [])).replace(/<div class="apv-page[^>]*data-page="3"[\s\S]*$/, '')), 'no comparable to plot: no graph, as before');

// ── 3. never more than 37 days from its true date ──
const DAY = 864e5, days = d => Date.parse(d) / DAY;
function offs(pts, others, o, cls) {   // each numbered dot's distance from its true date, in days, and the smallest gap between two
  const h = M.scatter(pts, [], Object.assign({ others: { rows: others, area: 'Rbvale' } }, o)), s = cut(h, cls), wide = cls === 'w', L = wide ? 58 : 50, R = (wide ? 760 : 340) - 14, rad = wide ? 11 : 10;
  const all = pts.concat(others).map(p => days(p.date)); let d0 = Math.min(...all), d1 = Math.max(...all); const pad = Math.max((d1 - d0) * 0.06, 20); d0 -= pad; d1 += pad;
  const dots = [...s.matchAll(/data-n="(\d+)" data-price="(\d+)" data-date="([\d-]+)"[^>]*><circle class="mk-shape" cx="([\d.-]+)" cy="([\d.-]+)"/g)].map(m => ({ off: (+m[4] - L) / (R - L) * (d1 - d0) + d0 - days(m[3]), x: +m[4], y: +m[5] }));
  let gap = 1e9; dots.forEach((a, i) => dots.slice(i + 1).forEach(b => { gap = Math.min(gap, Math.max(Math.abs(a.x - b.x), Math.abs(a.y - b.y)) / (rad * 2)); }));
  return { n: dots.length, max: Math.max(...dots.map(d => Math.abs(d.off))), gap: Math.round(gap * 1000) / 1000 };
}
const others = [{ price: 400000, date: '2025-12-20', label: 'x' }, { price: 900000, date: '2026-12-10', label: 'y' }];
const crowd = n => Array.from({ length: n }, (_, i) => ({ n: i + 1, price: 650000 + i * 1000, status: 'sold', label: 'C' + i, date: '2026-10-0' + (1 + i % 9) }));
out.crowd = {};
for (const n of [2, 3, 5, 8, 14]) for (const cls of ['n', 'w']) { const r = out.crowd[n + cls] = offs(crowd(n), others, { near: true }, cls);
  expect(r.n === n && r.max <= 37.6, n + ' dots together (' + cls + '): every one drawn, none more than 37 days out: ' + JSON.stringify(r));
  if (n <= 3) expect(r.gap >= 0.66, n + ' dots together (' + cls + '): overlapping by a third at most: ' + JSON.stringify(r)); }
out.before = offs(crowd(8), others, {}, 'n'); expect(out.before.max > 37.6, 'the crowd is a real one: without the cap a dot goes further: ' + JSON.stringify(out.before));
expect(offs(crowd(5), others, { near: true }, 'w').gap >= 0.98, 'where there is room, the dots do not overlap at all');
{ const lone = offs([{ n: 1, price: 650000, status: 'sold', date: '2026-10-01' }, { n: 2, price: 450000, status: 'sold', date: '2026-10-01' }], others, { near: true }, 'n'); expect(lone.max < 0.5, 'dots that clear each other stay on their true dates: ' + JSON.stringify(lone)); }

// ── 4. full size: the same dots, by look ──
const f13 = A.evidenceFull(rec(13), ev(SS), {}), f12 = A.evidenceFull(rec(12), ev(SS), {});
expect(pale(cut(f13, 'n')).length === 6 && pale(cut(f13, 'w')).length === 6 && /viewBox="0 0 340 420"/.test(f13) && !/mk-other/.test(f12), 'full size: the same six at look 13, none on an older copy');
console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
