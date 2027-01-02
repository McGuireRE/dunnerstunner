// The dunnerstunner sales analysis (140, onboarding/MARKET-REPORT-PLAN.md): market-report/index.html, built by build-market-report.py. Three ways in:
//   /market/<code>          the link Tim sends to the sellers he chooses. The shell brings it here with the code after #; its own address is put back
//   /market-report/         part two of the dunnerstunner report, for someone whose phone holds their report (sales-report.js keeps the link, or
//                           the tag of one of Tim's emails). Anyone else is sent to the report's own page
//   /market-report/#write   Tim, signed in to the portal on this phone: his words, and the two switches (market-write.js)
// The figures come from the market-report door (Tim: agent_market_report). market-stats.js works them out and market-deep.js draws them.
(function () {
  'use strict';
  const C = window.MR_CONF;
  const $ = i => document.getElementById(i), K = MKT, q = MST.q, med = MST.med, esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const full = n => '$' + Math.round(n / 1000).toLocaleString('en-NZ') + ',000', num = n => Math.round(n).toLocaleString('en-NZ'), days = v => Math.round(v) + ' days';
  const KIND = { H: ['House', 'houses'], T: ['Townhouse', 'townhouses'], U: ['Unit or flat', 'units and flats'], A: ['Apartment', 'apartments'] };
  // the city in eight parts (for a wider net when a suburb has few sales alike)
  const AREAS = { 'Hill suburbs': 'Roslyn,Maori Hill,Belleknowes,Kaikorai,Mornington,Maryhill,Kenmure,Wakari,Halfway Bush,Helensburgh,Brockville,Bradford,Balaclava,Glenross,Clyde Hill', 'Central and north': 'Dunedin Central,North Dunedin,North East Valley,Opoho,Normanby,Pine Hill suburbs,Glenleith,Woodhaugh,Mt Cargill,Mt Grand,Dunedin',
    'South Dunedin flat': 'South Dunedin,Saint Kilda,Forbury,Kensington,Musselburgh,Tainui,The Glen', 'Saint Clair and the south': 'Saint Clair,Corstorphine,Kew,Calton Hill,Caversham,Concord,Lookout Point', 'Andersons Bay and peninsula': 'Andersons Bay,Shiel Hill,Waverley,Vauxhall,Ocean Grove,Highcliff,Macandrew Bay,Broad Bay,Portobello,Company Bay,Harington Point,Harwood,Otakou,The Cove,Lower Portobello',
    'Green Island to Brighton': 'Green Island,Abbotsford,Fairfield,Waldronville,Westwood,Ocean View,Brighton,Blackhead,Kuri Bush,Scroggs Hill,Saddle Hill,Burnside', 'Mosgiel and the Taieri': 'Mosgiel,East Taieri,North Taieri,Riverside,Kinmont Park,Outram,Allanton,Henley,Woodside,Momona,Berwick,Taieri Plain,Chain Hills,Middlemarch,Hyde,Pukerangi,Mt Stoker,Hindon', 'Harbour and north coast': 'Ravensbourne,Maia,Saint Leonards,Roseneath,Sawyers Bay,Port Chalmers,Careys Bay,Aramoana,Long Beach,Purakaunui,Osborne,Waitati,Upper Waitati,Warrington,Evansdale,Seacliff,Karitane,Waikouaiti' };
  const SAY = { 'Hill suburbs': 'the hill suburbs', 'Central and north': 'central and north Dunedin', 'South Dunedin flat': 'the South Dunedin flat', 'Saint Clair and the south': 'Saint Clair and the southern suburbs', 'Andersons Bay and peninsula': 'Andersons Bay and the peninsula', 'Harbour and north coast': 'the harbour and north coast' }, say = a => SAY[a] || a;
  const areaOf = {}; for (const a in AREAS) AREAS[a].split(',').forEach(s => { areaOf[s] = a; });
  const B = (k, t, f) => ({ k, t, f }), between = (k, a, b) => r => r[k] != null && r[k] >= a && r[k] < b;
  const DIMS = {
    kind: ['Kind', Object.keys(KIND).map(k => B(k, KIND[k][0], r => r.k === k))],
    beds: ['Bedrooms', [1, 2, 3, 4, 5].map(n => B(n, n === 5 ? '5 or more' : n + (n === 1 ? ' bedroom' : ' bedrooms'), r => n === 5 ? r.b >= 5 : r.b === n))],
    floor: ['Floor area', [[0, 80, 'Under 80 m²'], [80, 110, '80 to 110 m²'], [110, 140, '110 to 140 m²'], [140, 180, '140 to 180 m²'], [180, 240, '180 to 240 m²'], [240, 1e9, 'Over 240 m²']].map(x => B(x[0], x[2], between('f', x[0], x[1])))],
    land: ['Land', [[80, 300, 'Under 300 m²'], [300, 500, '300 to 500 m²'], [500, 700, '500 to 700 m²'], [700, 1000, '700 to 1,000 m²'], [1000, 5001, '1,000 to 5,000 m²']].map(x => B(x[0], x[2], r => MST.ownLand(r) && r.l >= x[0] && r.l < x[1]))],
    area: ['Part of town', Object.keys(AREAS).map(a => B(a, a, r => areaOf[r.s] === a))],
    price: ['Price', [[0, 4e5, 'Under $400K'], [4e5, 5e5, '$400K to $500K'], [5e5, 6e5, '$500K to $600K'], [6e5, 7e5, '$600K to $700K'], [7e5, 8e5, '$700K to $800K'], [8e5, 1e6, '$800K to $1M'], [1e6, 1e12, '$1M and over']].map(x => B(x[0], x[2], between('p', x[0], x[1])))]
  };
  const MEAS = { p: ['Price', r => r.p, K.short, 'Sale price'], m: ['Price per m²', r => r.f >= 40 ? r.p / r.f : null, v => '$' + num(v), 'Price for each square metre of floor'], d: ['Days to sell', r => r.d, v => String(Math.round(v)), 'Days from listing to sale'] };
  let R = [], M, MB, months = [], dim = 'kind', mea = 'p', tp = 'home', allPlaces = false, allRows = false, sort = ['n', -1], sz = null, like = [], isLike = () => false;
  let D = null, home = { s: 'Saint Kilda', k: 'H', b: 3, f: 120, l: 500 };
  try { home = Object.assign(home, JSON.parse(localStorage.getItem('mreMarketHome') || '{}')); } catch (_) { }
  // the look a reader has chosen, fun or elegant (front/look.js). The sky of the hour and its scene are the sales report's own lines, put in here when this is built
  /* the scene script */
  heroScene(); wxLoad();
  document.addEventListener('ds-look', () => { heroScene(); wxLoad(); if (R.length) drawAll(); });
  const width = e => Math.max(280, Math.floor(e.clientWidth)), pressed = (box, v) => box.querySelectorAll('button').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.v) === String(v)));
  const buttons = (box, list, on) => { box.innerHTML = list.map(([v, t]) => `<button type="button" data-v="${esc(v)}">${esc(t)}</button>`).join(''); box.addEventListener('click', e => { const b = e.target.closest('button'); if (b) on(b.dataset.v); }); };
  const span = (a, b) => K.NAMES[a] + ' to ' + K.NAMES[b];
  const own = k => k === 'H' || k === 'T';
  const bedWord = b => b >= 5 ? 'five or more' : ['', 'one', 'two', 'three', 'four'][b];

  /* homes like yours: the closest net that holds eight or more sales, said in words */
  function findLike() {
    const h = home, a = areaOf[h.s], near = (d, x) => r => r.k === h.k && (h.b >= 5 ? r.b >= 5 - d : Math.abs(r.b - h.b) <= d && r.b > 0) && r.f && Math.abs(r.f / h.f - 1) <= x, inS = r => r.s === h.s, inA = r => areaOf[r.s] === a;
    const nets = [[inS, near(0, .2), 'in ' + h.s], [inS, near(1, .25), 'in ' + h.s], [inA, near(0, .2), 'across ' + say(a)], [inA, near(1, .25), 'across ' + say(a)], [() => 1, near(0, .2), 'across Dunedin'], [() => 1, near(1, .35), 'across Dunedin'], [() => 1, r => r.k === h.k, 'across Dunedin']];
    for (const [pl, n, where] of nets) { const L = R.filter(r => pl(r) && n(r)); if (L.length < 8) continue;
      if (own(h.k) && h.l) { const T = L.filter(r => r.l && Math.abs(r.l / h.l - 1) <= .35); if (T.length >= 8) return { L: T, where, land: true }; }
      return { L, where, land: false }; }
    return { L: [], where: '', land: false };
  }
  function drawHome() {
    const o = findLike(), L = like = o.L, set = new Set(L), h = home; isLike = r => set.has(r);
    $('hfo').textContent = h.f + ' m²'; $('hlo').textContent = h.l ? num(h.l) + ' m²' : 'Any'; $('lw').hidden = !own(h.k); pressed($('hk'), h.k); pressed($('hb'), h.b);
    $('hres').hidden = !L.length; const ps = L.map(r => r.p), ds = L.map(r => r.d).filter(v => v != null), fl = L.map(r => r.f).filter(Boolean), bs = L.map(r => r.b).filter(Boolean);
    if (!L.length) $('hsay').textContent = `Too few ${KIND[h.k][1]} have sold across Dunedin in the last 13 months to compare with yours.`;
    else { const nb = Math.min(...bs), xb = Math.max(...bs), size = fl.length ? ', from ' + Math.min(...fl) + ' to ' + Math.max(...fl) + ' m²' : '', rooms = bs.length ? ' with ' + (nb === xb ? bedWord(nb) + (nb === 1 ? ' bedroom' : ' bedrooms') : nb + ' to ' + xb + ' bedrooms') : '';
      $('hsay').textContent = L.length + ' ' + KIND[h.k][1] + ' like yours sold ' + o.where + size + rooms + (o.land ? ' and a similar section.' : own(h.k) && h.l ? '. Too few match on land as well.' : '.'); }
    $('hres').innerHTML = [[full(q(ps, .25)) + ' to ' + full(q(ps, .75)), 'the middle half of their prices'], [full(med(ps)), 'the median'], ds.length >= 5 ? [days(med(ds)), 'the median time to sell'] : null].filter(Boolean).map(x => `<div><b>${esc(x[0])}</b><span>${esc(x[1])}</span></div>`).join('');
    const C = $('csky'), sk = K.sky(R, { w: width(C), h: innerWidth > 860 ? 360 : 290, on: isLike }); C.innerHTML = sk.html; C._pts = sk.pts;
    // four facts about this home
    const F = [], sub = R.filter(r => r.s === h.s && r.f), pool = sub.length >= 20 ? sub : R.filter(r => r.f), where = sub.length >= 20 ? h.s : 'Dunedin', big = pool.filter(r => r.f < h.f).length / pool.length;
    F.push(`At ${h.f} m², your home is bigger than ${Math.round(big * 100)}% of the homes sold in ${where}.`);
    const every = 365 / (L.filter(r => r.m >= 1).length || 1); if (L.length) F.push(every < 1.6 ? 'A home like yours sells almost every day.' : `A home like yours sells about every ${Math.round(every)} days.`);
    const sh = MST.shift(M, r => r.k === h.k && areaOf[r.s] === areaOf[h.s]); if (sh && (clearOf(sh) || steady(sh))) F.push(`Like for like, prices for ${KIND[h.k][1]} across ${say(areaOf[h.s])} ${sh.lo > 0 ? 'rose about ' + Math.abs(sh.v).toFixed(0) + '%' : sh.hi < 0 ? 'eased about ' + Math.abs(sh.v).toFixed(0) + '%' : 'held steady'} in the second half of the year.`);
    const pl = M.places.find(p => p.s === h.s); if (pl) F.push(pl.lo > 0 || pl.hi < 0 ? `The same home sells for about ${Math.abs(pl.v).toFixed(0)}% ${pl.v > 0 ? 'more' : 'less'} in ${h.s} than it would on average across Dunedin.` : `The same home in ${h.s} shows no clear difference from the Dunedin average.`);
    $('hfacts').innerHTML = F.map(x => `<li>${esc(x)}</li>`).join('');
    $('endsay').textContent = (L.length ? `${L.length} homes like yours have sold ${o.where} over the last 13 months. ` : '') + `Sale records can’t show what makes yours different. A visit can.`;
    sz = h.f; $('szr').value = h.f;
  }

  // clear: the whole likely range is on one side. steady: the whole range is within 3%. Anything else is too few sales to say, and isn't called steady
  const clearOf = r => r.lo > 0 || r.hi < 0, steady = r => r.lo > -3 && r.hi < 3;
  function drawYear() {
    const mid = med(R.map(r => r.p)), raw = m => 100 * (med(R.filter(r => r.m === m).map(r => r.p)) / mid - 1), E = $('cindex');
    E.innerHTML = K.index(M.index.map(i => Object.assign({ raw: raw(i.m) }, i)), { w: width(E) });
    const g = M.group([1, 2, 3], [10, 11, 12]), lo = Math.min(...M.index.map(i => i.v)), hi = Math.max(...M.index.map(i => i.v));
    $('ysay').textContent = `Like for like, no month strayed more than ${Math.ceil(Math.max(-lo, hi))}% from the year’s average. ${span(10, 12)} came in ${Math.abs(g.v).toFixed(1)}% ${g.v < 0 ? 'below' : 'above'} ${span(1, 3)}, ${clearOf(g) ? 'a clear change' : 'too small a gap to call a change'}.`;
    $('creport').innerHTML = K.report(months, [], { area: 'Dunedin' });
  }
  function drawKinds() {
    const [dn, bs] = DIMS[dim], [mn, f, fmt, title] = MEAS[mea]; pressed($('dim'), dim); pressed($('mea'), mea); $('sph').textContent = title;
    const mineK = b => like.length && b.f(Object.assign({ w: '', p: med(like.map(r => r.p)), d: null }, home, { m: 1 }));
    const rows = bs.map(b => { const v = R.filter(r => b.f(r) && f(r) != null).map(f); return v.length < 15 ? null : { t: b.t, n: v.length, q1: q(v, .25), q2: med(v), q3: q(v, .75), mine: mineK(b) }; }).filter(Boolean);
    const E = $('cspan'); E.innerHTML = K.spans(rows, { w: width(E), fmt, zero: mea === 'd', label: title + ' by ' + dn.toLowerCase() });
    const showShift = dim !== 'price'; $('shbox').hidden = $('mibox').hidden = !showShift; E.parentElement.parentElement.style.gridTemplateColumns = showShift ? '' : 'minmax(0,1fr)';
    let sh = [];
    if (showShift) {
      sh = bs.map(b => { const s = MST.shift(M, b.f); return s ? Object.assign({ t: b.t, n: s.n1 + s.n2, mine: mineK(b) }, s) : null; }).filter(Boolean);
      const S = $('cshift'); S.innerHTML = K.forest(sh, { w: width(S), rh: 50, zero: 'Same', label: 'Change in like-for-like price, second half against first', words: ['A clear change', 'Too close to call'] });
      $('cmini').innerHTML = K.minis(bs.map(b => { const v = R.filter(r => b.f(r) && r.m >= 1); if (v.length < 60) return null; const Q = [0, 1, 2, 3].map(i => v.filter(r => Math.floor((r.m - 1) / 3) === i).map(r => r.p)); return { t: b.t, mid: med(v.map(r => r.p)), qs: Q.map(a => a.length >= 10 ? med(a) : null), ns: Q.map(a => a.length), mine: mineK(b) }; }).filter(Boolean), {});
    } else { E.innerHTML = K.spans(rows, { w: width(E), fmt, zero: mea === 'd', label: title + ' by price' }); }
    const by = k => rows.slice().sort((a, b) => a[k] - b[k]), top = by('q2'), lo = top[0], hi = top[top.length - 1], mv = sh.filter(clearOf);
    const a = mea === 'd' ? `${lo.t}: the quickest, at ${days(lo.q2)}. ${hi.t}: the slowest, at ${days(hi.q2)}.` : mea === 'm' ? `${hi.t}: the most for each square metre, at ${fmt(hi.q2)}. ${lo.t}: the least, at ${fmt(lo.q2)}.` : dim === 'price' ? `${rows.slice().sort((x, y) => y.n - x.n)[0].t} is the busiest price band, with ${rows.slice().sort((x, y) => y.n - x.n)[0].n} sales.` : `${hi.t}: the highest median, at ${fmt(hi.q2)}. ${lo.t}: the lowest, at ${fmt(lo.q2)}.`;
    $('stand').textContent = a + (showShift ? ' ' + (mv.length ? mv.map(r => `${r.t}: ${r.v > 0 ? 'up' : 'down'} about ${Math.abs(r.v).toFixed(0)}% in the second half, a clear move.`).join(' ') : 'None of these groups moved clearly in price over the year.') : '');
  }
  let RUN = null;
  const nearF = (f, k) => R.filter(r => k.includes(r.k) && r.f && Math.abs(Math.log(r.f / f)) < .1).map(r => r.p);
  function drawFeatures() {
    const E = $('ceff'), ef = M.effects.concat(MB ? MB.effects.filter(e => e.k === 'bath2') : []);
    const rows = ef.map(e => ({ t: e.t, sub: e.s, v: e.v, lo: e.lo, hi: e.hi, n: e.n })).sort((a, b) => b.v - a.v);
    E.innerHTML = K.forest(rows, { w: width(E), label: 'What goes with each feature', words: ['A clear difference', 'Too close to call'] });
    const g = k => ef.find(e => e.k === k), s = g('size'), b4 = g('b4') || { lo: 0, hi: 1 }, l = ef.filter(e => /^l\d/.test(e.k));
    $('fsay').textContent = `Floor area counts most: 20 m² more goes with about ${s.v.toFixed(0)}% on the price of a 100 m² home. ` + (clearOf(b4) || !g('b4') ? '' : 'A fourth bedroom in the same floor area makes no clear difference. ') + (l.some(clearOf) ? '' : clearOf(b4) || !g('b4') ? 'A bigger section, on its own, makes no clear difference.' : 'Nor does a bigger section, on its own.');
    drawSize();
  }
  function drawSize() {
    const k = own(home.k) ? 'H' : 'UA', E = $('csize'); if (!RUN || RUN.k !== k) { RUN = []; for (let f = 50; f <= 300; f += 5) { const p = nearF(f, k); if (p.length >= 12) RUN.push({ f, q1: q(p, .25), q2: med(p), q3: q(p, .75), n: p.length }); } RUN.k = k; }
    const at = RUN.reduce((a, c) => Math.abs(c.f - sz) < Math.abs(a.f - sz) ? c : a), o = K.size(R.filter(r => k.includes(r.k) && r.f), { w: width(E), on: isLike, run: RUN, at });
    E.innerHTML = o.html; E._pts = o.pts; $('szo').textContent = at.f + ' m²'; $('szsay').textContent = `Around ${at.f} m², half of ${k === 'H' ? 'houses' : 'units, flats and apartments'} sold between ${full(at.q1)} and ${full(at.q3)}.`;
  }
  function drawPlaces() {
    const P = M.places, E = $('cplace'), mine = P.findIndex(p => p.s === home.s); let L = P;
    if (!allPlaces) { const keep = new Set([0, 1, 2, 3, 4, 5, P.length - 1, P.length - 2, P.length - 3, mine].filter(i => i >= 0)); L = P.filter((_, i) => keep.has(i)); }
    E.innerHTML = K.forest(L.map(p => ({ t: p.s, sub: p.n + ' sales', v: p.v, lo: p.lo, hi: p.hi, n: p.n, mine: p.s === home.s })), { w: width(E), rh: 46, one: 1, zero: 'Average', label: 'The same home in each suburb against the Dunedin average' });
    $('pmore').textContent = allPlaces ? 'Show fewer' : 'Show all ' + P.length + ' suburbs';
    $('psay').textContent = `Put the same home in a different suburb and the price changes. ${P[0].s} sits about ${P[0].v.toFixed(0)}% above the average Dunedin sale` + (mine >= 0 && mine ? `. ${home.s} sits ${clearOf(P[mine]) ? 'about ' + Math.abs(P[mine].v).toFixed(0) + '% ' + (P[mine].v > 0 ? 'above' : 'below') : 'too close to the average to call'}.` : '.');
    const by = {}; R.forEach(r => { (by[r.s] = by[r.s] || []).push(r); });
    const T = Object.keys(by).filter(s => by[s].length >= 10).map(s => { const a = by[s], d = a.map(r => r.d).filter(v => v != null), m = a.filter(r => r.f >= 40).map(r => r.p / r.f); return { s, n: a.length, p: med(a.map(r => r.p)), q1: q(a.map(r => r.p), .25), q3: q(a.map(r => r.p), .75), m: m.length >= 8 ? med(m) : null, d: d.length >= 8 ? med(d) : null }; });
    const [c, dr] = sort; T.sort((x, y) => c === 's' ? dr * x.s.localeCompare(y.s) : (x[c] == null) - (y[c] == null) || dr * (x[c] - y[c]));
    $('ptab').innerHTML = '<thead><tr>' + [['s', 'Suburb'], ['n', 'Sales'], ['p', 'Median'], ['q1', 'Middle half'], ['m', 'Per m²'], ['d', 'Days']].map(([k, t]) => `<th scope="col"${k === c ? ` aria-sort="${dr > 0 ? 'ascending' : 'descending'}"` : ''}><button type="button" data-k="${k}">${t}</button></th>`).join('') + '</tr></thead><tbody>'
      + T.filter((r, i) => allRows || i < 12 || r.s === home.s).map(r => `<tr${r.s === home.s ? ' class="mine"' : ''}><td>${esc(r.s)}</td><td>${r.n}</td><td>${K.short(r.p)}</td><td>${K.short(r.q1)} to ${K.short(r.q3)}</td><td>${r.m ? '$' + num(r.m) : ''}</td><td>${r.d ? Math.round(r.d) : ''}</td></tr>`).join('') + '</tbody>'; $('tmore').textContent = allRows ? 'Show fewer' : 'Show all ' + T.length + ' suburbs';
  }
  const TP = { home: ['Homes like yours', r => isLike(r)], H: ['Houses', r => r.k === 'H'], T: ['Townhouses', r => r.k === 'T'], U: ['Units and flats', r => r.k === 'U'], lo: ['Under $500K', r => r.p < 5e5], hi: ['$1M and over', r => r.p >= 1e6] };
  function drawTime() {
    const E = $('ccurve'), all = R.filter(r => r.m >= 1).map(r => r.d).filter(v => v != null), [t, f] = TP[tp], d = R.filter(f).map(r => r.d).filter(v => v != null), ok = d.length >= 8; pressed($('tpick'), tp);
    E.innerHTML = K.curve([{ t: 'All homes', d: all, c: 'cv-all' }].concat(ok ? [{ t, d, c: 'cv-on' }] : []), { w: width(E) });
    $('tk1t').textContent = ok ? t + ', ' + d.length + ' sales' : 'Too few with a listing date to draw';
    $('tsay').textContent = `Half of all homes sold within ${days(med(all))} of listing, and a quarter within ${days(q(all, .25))}.` + (ok ? ` ${t}: half sold within ${days(med(d))}.` : '');
  }
  const drawRest = () => { drawKinds(); drawFeatures(); drawPlaces(); drawTime(); }, drawAll = () => { drawHome(); drawYear(); drawRest(); };
  let wait; const changed = () => { drawHome(); try { localStorage.setItem('mreMarketHome', JSON.stringify(home)); } catch (_) { } clearTimeout(wait); wait = setTimeout(drawRest, 120); };

  /* a tap or a hover on any mark says what it is */
  const tip = $('tip'); let ring = null;
  const hide = () => { tip.hidden = true; if (ring) { ring.setAttribute('visibility', 'hidden'); ring = null; } };
  function show(e) {
    const s = e.target.closest && e.target.closest('svg'); if (!s) return hide(); let words = '';
    const box = s.parentElement; if (box._pts) { const b = s.getBoundingClientRect(), k = s.viewBox.baseVal.width / b.width, x = (e.clientX - b.left) * k, y = (e.clientY - b.top) * k; let best = null, bd = 22 * 22; for (const p of box._pts) { const d = (p.x - x) ** 2 + (p.y - y) ** 2 - (p.on ? 60 : 0); if (d < bd) { bd = d; best = p; } }
      if (ring) ring.setAttribute('visibility', 'hidden'); if (best) { ring = s.querySelector('.sk-at'); ring.setAttribute('cx', best.x); ring.setAttribute('cy', best.y); ring.setAttribute('visibility', 'visible'); const r = best.r; words = `${r.s}, ${K.LONG[r.m]}: ${full(r.p)}. ${[r.b ? r.b + ' bed' : '', r.f ? r.f + ' m² floor' : '', r.l && own(r.k) ? num(r.l) + ' m² land' : '', r.d != null ? 'sold in ' + days(r.d) : ''].filter(Boolean).join(', ')}`; } }
    else { let n = e.target; while (n && n !== s && !(n.querySelector && n.querySelector(':scope > title'))) n = n.parentElement; if (n && n !== s) words = n.querySelector(':scope > title').textContent; }
    if (!words) return hide(); tip.textContent = words; tip.hidden = false; const w = tip.offsetWidth, h = tip.offsetHeight;
    tip.style.transform = `translate(${Math.max(8, Math.min(innerWidth - w - 8, e.clientX - w / 2))}px,${e.clientY - h - 18 < 8 ? e.clientY + 22 : e.clientY - h - 18}px)`;
  }
  document.addEventListener('pointermove', e => { if (e.pointerType === 'mouse') show(e); }); document.addEventListener('click', show); addEventListener('scroll', hide, { passive: true });

  /* what Tim says, one place at a time. For readers only the words he has shown; his own view is market-write.js */
  const PIC = k => /^profile\/[A-Za-z0-9._-]{1,80}$/.test(String((k || {}).photo_path || '')) ? C.pub + k.photo_path : '';
  function drawNotes(notes) {
    document.querySelectorAll('[data-note]').forEach(box => { const n = notes[box.dataset.note] || {}, v = String(n.text || '').trim(), pic = PIC(D.contact); box.hidden = !v; if (box.parentElement.hasAttribute('data-wrapnote')) box.parentElement.hidden = !v;
      box.innerHTML = v ? `<div class="note${pic ? '' : ' nopic'}">${pic ? `<img src="${esc(pic)}" alt="" width="64" height="64">` : ''}<div><p class="who">${esc(first())}’s view${n.on ? `, <span>${esc(new Date(n.on + 'T12:00:00').toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric' }))}</span>` : ''}</p><p class="txt"></p></div></div>` : ''; if (v) box.querySelector('.txt').textContent = v; });
  }
  const first = () => String((D.contact || {}).name || 'Tim').split(' ')[0];

  function draw(d) {
    D = d; const F = d.figures, from = Date.UTC(+F.from.slice(0, 4), +F.from.slice(5, 7) - 1, 1); K.months(F.from); months = F.months;
    R = F.rows.map(x => { const at = new Date(from + x[0] * 864e5); return { t: x[0], m: (at.getUTCFullYear() - +F.from.slice(0, 4)) * 12 + at.getUTCMonth() - (+F.from.slice(5, 7) - 1), p: x[1], s: x[2], b: x[3], ba: x[4], f: x[5], l: x[6], k: x[7], d: x[8] }; });
    M = MST.model(R); try { MB = MST.model(R, { baths: true }); } catch (_) { MB = null; }   // too few with bathrooms recorded: that one line is left out
    const y = R.filter(r => r.m >= 1), g = M.group([1, 2, 3], [10, 11, 12]), N = K.NAMES, cal = N[1] === 'January', when = cal ? 'in ' + K.LONG[12].slice(-4) : 'over the year to ' + K.LONG[12];
    $('h1').textContent = clearOf(g) ? `Dunedin prices ${g.v > 0 ? 'rose' : 'eased'} ${when}` : steady(g) ? 'Dunedin prices held steady ' + when : `Dunedin ${when}: a balanced market`;   // Tim's words (3 Jan 2027), for a year with no clear rise or fall. The year's own section says so plainly
    $('h1s').textContent = (clearOf(g) || steady(g) ? '' : 'Plenty of opportunity. ') + 'Every recorded home sale, compared like with like, so you can see what the year means for yours.';
    $('figs').innerHTML = [[num(y.length), 'homes sold'], [full(med(y.map(r => r.p))), 'median price'], [days(med(y.map(r => r.d))), 'median time to sell']].map(x => `<div><b>${x[0]}</b><span>${x[1]}</span></div>`).join('');
    $('shsay').textContent = `${span(7, 12)} against ${span(1, 6)}, like for like.`;
    $('about1').textContent = `This report draws on ${num(R.length)} home sales across Dunedin from 1 ${K.LONG[0]} to the end of ${K.LONG[12]}. Bare land, lifestyle blocks and farms are left out. The like-for-like figures use the ${num(M.n)} sales with the floor area and bedrooms recorded, and explain ${Math.round(M.r2 * 100)}% of the difference in price between homes.${MB ? ` The second bathroom figure uses ${num(MB.n)} sales.` : ''} The monthly figures are REINZ’s own.`;
    $('about2').textContent = `Areas and floor sizes are as recorded at sale or by the council. ${N[12]} can still be filling in, as late sales are recorded.`;
    const c = d.contact || {}; $('tim').textContent = first(); $('foot').textContent = `Sale figures from REINZ, as held in McGuire Real Estate’s records. Prepared by ${c.name || 'Tim McGuire'}, McGuire Real Estate Limited${c.licence ? ', ' + String(c.licence).replace(/\.$/, '') : ''}.`;
    const tel = String(c.phone || '').replace(/[^0-9+]/g, ''); if (tel) { $('tel').href = 'tel:' + tel; $('tel').textContent = 'Call ' + c.phone; $('tel').hidden = false; }
    // part two: the suburb they were looking at in part one
    let was = ''; try { was = sessionStorage.getItem('mreMarketSuburb') || ''; sessionStorage.removeItem('mreMarketSuburb'); } catch (_) { }
    const subs = Array.from(new Set(R.map(r => r.s))).filter(s => areaOf[s]).sort(); $('hs').innerHTML = subs.map(s => `<option>${esc(s)}</option>`).join(''); if (subs.includes(was)) home.s = was; if (!subs.includes(home.s)) home.s = subs.includes('Saint Kilda') ? 'Saint Kilda' : subs[0]; $('hs').value = home.s;
    buttons($('hk'), Object.entries(KIND).map(([k, v]) => [k, v[0]]), v => { home.k = v; changed(); }); buttons($('hb'), [1, 2, 3, 4, 5].map(n => [n, n === 5 ? '5+' : n]), v => { home.b = +v; changed(); });
    $('hs').addEventListener('change', e => { home.s = e.target.value; changed(); }); $('hfl').value = home.f; $('hl').value = home.l;
    $('hfl').addEventListener('input', e => { home.f = +e.target.value; changed(); }); $('hl').addEventListener('input', e => { home.l = +e.target.value; changed(); });
    buttons($('dim'), Object.entries(DIMS).map(([k, v]) => [k, v[0]]), v => { dim = v; drawKinds(); }); buttons($('mea'), Object.entries(MEAS).map(([k, v]) => [k, v[0]]), v => { mea = v; drawKinds(); }); buttons($('tpick'), Object.entries(TP).map(([k, v]) => [k, v[0]]), v => { tp = v; drawTime(); });
    $('szr').addEventListener('input', e => { sz = +e.target.value; drawSize(); }); $('pmore').addEventListener('click', () => { allPlaces = !allPlaces; drawPlaces(); }); $('tmore').addEventListener('click', () => { allRows = !allRows; drawPlaces(); });
    $('ptab').addEventListener('click', e => { const b = e.target.closest('button'); if (!b) return; const k = b.dataset.k; sort = [k, sort[0] === k ? -sort[1] : k === 's' || k === 'd' ? 1 : -1]; drawPlaces(); });
    $('kick').hidden = !$('parts').hidden; $('plain').hidden = true; $('page').hidden = false; placeScene(); drawAll(); let W = innerWidth; addEventListener('resize', () => { if (innerWidth !== W) { W = innerWidth; clearTimeout(wait); wait = setTimeout(drawAll, 150); } });
    const spy = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) document.querySelectorAll('#jump a').forEach(x => x.classList.toggle('on', x.hash === '#' + e.target.id)); }), { rootMargin: '-30% 0px -65% 0px' }); document.querySelectorAll('main section[id]').forEach(s => spy.observe(s));
  }

  /* ───────── the way in ───────── */
  const keep = k => { try { return localStorage.getItem(k) || ''; } catch (_) { return ''; } };
  const raw = (/\/market\/([^/?#]+)\/?$/.exec(location.pathname) || [])[1] || location.hash.replace(/^#/, ''), code = /^[A-Za-z0-9]{14}$/.test(raw) ? raw : '', write = !code && location.hash === '#write';
  if (code && !/\/market\//.test(location.pathname)) try { history.replaceState(null, '', '/market/' + code); } catch (_) { }
  const linked = !!raw && !write && !document.getElementById(raw), T = keep('mreSalesReport'), token = /^[A-Za-z0-9_-]{43}$/.test(T) ? T : '', tag = keep('mreSalesReader').slice(0, 40);   // the sales report's own: sale-texts-form.js and sales-report.js keep them
  const plain = (h, p, act) => { $('page').hidden = true; $('plain').hidden = false; $('plain').innerHTML = `<h1>${esc(h)}</h1><p>${esc(p)}</p>` + (act === 'again' ? '<p><button class="btn" type="button" id="again">Try again</button></p>' : act || ''); if (act === 'again') $('again').addEventListener('click', open); };
  const post = async (door, body) => { try { const r = await fetch(C.fn + door, { method: 'POST', headers: { 'Content-Type': 'application/json', apikey: C.key }, body: JSON.stringify(body), referrerPolicy: 'no-referrer' }); return await r.json(); } catch (_) { return null; } };
  const pass = code ? { code } : { report: token, from: tag };
  let going = false;
  async function open() {
    if (going) return; going = true; const j = await post('market-report', Object.assign({ action: 'open' }, pass)); going = false;
    if (!j || j.reason === 'error' || j.error) return plain('Something went wrong', 'Check your connection, then try again.', 'again');
    if (j.reason === 'busy_network') return plain('Very busy just now', 'Please try again in ten minutes.', 'again');
    if (j.ok !== true || !j.figures) return code ? plain('This link isn’t working', 'Ask Tim for a new one.') : plain('This part isn’t open just now', 'The rest of your report is still here.', '<p><a class="btn" href="/sales-report/">Open your report</a></p>');
    if ((j.figures.rows || []).length < 200) return plain('The figures aren’t ready', 'Please try again in a few minutes.', 'again');
    if (!code) { $('parts').hidden = false; $('suball').hidden = false; }
    try { draw(j); } catch (e) { console.error(e); return plain('The figures aren’t ready', 'Please try again in a few minutes.', 'again'); }
    drawNotes(j.notes || {}); askWire(j.stamp);
    const k = j.contact || {}, name = k.name || 'Tim McGuire'; window.CBAR.show({ name, company: 'McGuire Real Estate', phone: k.phone, email: k.email, pic: PIC(k), href: window.CBAR.href(C.fn.replace(/\/$/, ''), name) });
  }

  /* ───────── "Ask Tim to call me" ───────── */
  // from the link: their name, mobile and email (the sales report's own sign-up, by this report's door). From part two their report knows them, so it is
  // the report's own ask, with their mobile
  const WHY = { name: 'Please give your first and last name.', email: 'Please check your email address.', mobile: 'Please check your mobile number.', busy_network: 'Very busy just now. Please try again in an hour, or call.', busy: 'That didn’t go just now. Please try again.', closed: 'This link isn’t working any more. Please call instead.' };
  // a stamp is good from 3 seconds to a day old: a page left open gets a new one before it sends
  const ASKED = 'mreMarketAsked';
  function askWire(stamp) {
    let at = Date.now(); const fresh = async force => { if (force || Date.now() - at > 12 * 3600e3) { const j = await post('market-report', Object.assign({ action: 'open' }, pass)); if (j && j.ok === true) { stamp = j.stamp; at = Date.now(); } } const w = at + 3500 - Date.now(); if (w > 0) await new Promise(z => setTimeout(z, w)); return stamp; };
    const done = () => { $('askf').hidden = $('ask').hidden = true; $('asked').innerHTML = `Thanks. ${esc(first())} will call you soon. <button type="button" class="lnk" id="reask">Wrong number? Ask again</button>`; $('asked').hidden = false;
      $('reask').addEventListener('click', () => { try { localStorage.removeItem(ASKED); } catch (_) { } $('asked').hidden = true; const b = $('ago'); b.disabled = false; b.textContent = `Ask ${first()} to call me`; $('ask').hidden = true; $('askf').hidden = false; $('amo').focus(); }); };
    const own = !code && !!token, f = $('askf'), fld = (id, label, more) => `<div class="fld"><label class="f" for="${id}">${label}</label><input class="t" id="${id}" ${more}></div>`;
    f.innerHTML = (own ? '' : '<div class="row">' + fld('afn', 'First name', 'autocomplete="given-name" maxlength="60"') + fld('aln', 'Last name', 'autocomplete="family-name" maxlength="60"') + '</div>') + fld('amo', 'Your mobile', 'type="tel" inputmode="tel" autocomplete="tel" maxlength="20" placeholder="021 123 4567"')
      + (own ? '' : fld('aem', 'Email', 'type="email" inputmode="email" autocomplete="email" maxlength="254"') + '<div class="hp" aria-hidden="true"><label for="aweb">Leave this empty</label><input type="text" id="aweb" tabindex="-1" autocomplete="off"></div>')
      + `<p class="err" id="aerr" role="alert" hidden></p><button class="btn" type="submit" id="ago">Ask ${esc(first())} to call me</button>${own ? '' : `<p class="small" style="margin:10px 0 0">${esc((D.contact || {}).name || 'Tim McGuire')} at McGuire Real Estate keeps your details to call you about your home.</p>`}`;
    $('ask').addEventListener('click', () => { $('ask').hidden = true; f.hidden = false; f.querySelector('input').focus(); });
    f.addEventListener('submit', async e => {
      e.preventDefault(); const v = i => $(i).value.trim(), no = w => { $('aerr').textContent = w; $('aerr').hidden = false; }; $('aerr').hidden = true;
      if (!own && (v('afn').length < 2 || v('aln').length < 2)) return no(WHY.name); if (v('amo').replace(/\D/g, '').length < 8) return no(WHY.mobile); if (!own && !/^\S+@\S+\.\S{2,}$/.test(v('aem'))) return no(WHY.email);
      const b = $('ago'); b.disabled = true; b.textContent = 'One moment…';
      const body = own ? { action: 'more', token, call: true, mobile: v('amo') } : Object.assign({ action: 'call', first_name: v('afn'), last_name: v('aln'), mobile: v('amo'), email: v('aem'), website: $('aweb').value, stamp: await fresh(), home: { s: home.s, k: home.k, b: home.b, f: home.f, l: home.l } }, pass);
      const go = () => post(own ? 'sales-report' : 'market-report', body); let j = await go(); if (j && j.reason === 'busy') { await new Promise(z => setTimeout(z, 1500)); j = await go(); }
      if (j && j.reason === 'again') { body.stamp = await fresh(true); j = await go(); }
      if (j && j.ok === true) { try { localStorage.setItem(ASKED, String(Date.now())); } catch (_) { } done(); $('asked').focus(); return; }
      b.disabled = false; b.textContent = `Ask ${first()} to call me`; no((j && (WHY[j.reason] || (own && typeof j.error === 'string' && j.error))) || 'That didn’t go. Check your connection and try again.');
    });
    if (Date.now() - (+keep(ASKED) || 0) < 3 * 864e5) done();   // asked from this phone in the last three days: a second ask only if the number was wrong, or it is someone else
  }

  if (write) window.MRW.start({ C, $, esc, plain, draw, drawNotes, pic: PIC });
  else if (!code && linked) plain('This link isn’t working', 'Ask Tim for a new one.');
  else if (!code && !token && !tag) location.replace('/sales-report/');
  else if (document.prerendering) document.addEventListener('prerenderingchange', open, { once: true }); else open();
})();
