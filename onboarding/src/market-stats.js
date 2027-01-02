// Market statistics for the Dunedin market report. Pure: plain sale rows in, plain figures out. No page, no database, no library.
// A row: { m: month 0..12 (0 = the month before the year), p: price, s: suburb, b: bedrooms, ba: bathrooms, f: floor m2, l: land m2,
//          k: H house | T townhouse | U unit or flat | A apartment | O other, d: days to sell }
// How a home sold is never here: REINZ has no "deadline sale", so methods can't be compared (Tim, 3 January 2027).
//
//   MST.q(list, f)           a quantile, halfway between neighbours (so q(.5) is the usual median)
//   MST.model(rows)          the like-for-like model: log price explained by size, bedrooms, land, kind, suburb and month, fitted so that odd
//                            sales count for less (Huber), with ranges that allow for uneven scatter (sandwich errors)
//   model.index              each month against the year's average, like for like, with its 95% range
//   model.effects            what goes with each feature, everything else the same
//   model.places             the same home in each suburb, against the average Dunedin sale
//   MST.shift(rows, model)   first half against second half of the year, like for like, for any slice of sales
(function () {
  'use strict';
  const q = (a, f) => { const s = a.filter(v => v != null && isFinite(v)).sort((x, y) => x - y); if (!s.length) return null; const i = f * (s.length - 1), j = Math.floor(i); return s[j] + (s[Math.min(j + 1, s.length - 1)] - s[j]) * (i - j); };
  const med = a => q(a, 0.5), mean = a => a.reduce((x, y) => x + y, 0) / a.length;
  const pct = v => 100 * (Math.exp(v) - 1);

  // the inverse of a symmetric positive matrix (Gauss-Jordan with pivoting)
  function inv(A) {
    const n = A.length, M = A.map((r, i) => Float64Array.from([...r, ...r.map((_, j) => i === j ? 1 : 0)]));
    for (let c = 0; c < n; c++) {
      let p = c; for (let r = c + 1; r < n; r++) if (Math.abs(M[r][c]) > Math.abs(M[p][c])) p = r;
      if (Math.abs(M[p][c]) < 1e-9) throw new Error('The model has a column it cannot tell apart: ' + c);
      const t = M[p]; M[p] = M[c]; M[c] = t; const d = M[c][c];
      for (let j = c; j < 2 * n; j++) M[c][j] /= d;
      for (let r = 0; r < n; r++) if (r !== c) { const k = M[r][c]; if (k) for (let j = c; j < 2 * n; j++) M[r][j] -= k * M[c][j]; }
    }
    return M.map(r => Array.from(r.slice(n)));
  }
  // X'WX and X'Wy, skipping the zeros (most columns are yes or no)
  function gram(X, w, y) {
    const n = X[0].length, G = Array.from({ length: n }, () => new Float64Array(n)), v = new Float64Array(n);
    X.forEach((r, i) => { const nz = []; for (let j = 0; j < n; j++) if (r[j]) nz.push(j);
      for (const a of nz) { const k = w[i] * r[a]; if (y) v[a] += k * y[i]; const g = G[a]; for (const b of nz) g[b] += k * r[b]; } });
    return { G, v };
  }
  const mul = (A, v) => A.map(r => { let s = 0; for (let j = 0; j < v.length; j++) s += r[j] * v[j]; return s; });
  function huber(X, y, k) {
    k = k || 1.5; const n = X.length, P = X[0].length; let w = new Array(n).fill(1), b, e, s;
    for (let it = 0; it < 60; it++) {
      const { G, v } = gram(X, w, y); b = mul(inv(G), v);
      e = X.map((r, i) => y[i] - r.reduce((t, x, j) => t + x * b[j], 0));
      const c = med(e); s = med(e.map(x => Math.abs(x - c))) / 0.6745;
      let gap = 0; w = w.map((o, i) => { const z = Math.min(1, k * s / Math.max(Math.abs(e[i]), 1e-9)); gap = Math.max(gap, Math.abs(z - o)); return z; });
      if (gap < 1e-5) break;
    }
    const psi = e.map(x => Math.max(-k * s, Math.min(k * s, x)));
    const A = inv(gram(X, e.map(x => Math.abs(x) <= k * s ? 1 : 0)).G), B = gram(X, psi.map(x => x * x)).G, f = n / (n - P);
    const AB = A.map(r => Array.from({ length: P }, (_, j) => { let t = 0; for (let l = 0; l < P; l++) t += r[l] * B[l][j]; return t; }));
    const V = AB.map(r => Array.from({ length: P }, (_, j) => { let t = 0; for (let l = 0; l < P; l++) t += r[l] * A[l][j]; return t * f; }));
    return { b, V, e, s, psi };
  }
  // what can go in: the facts the model needs, within the sizes it is fair for
  const fits = r => 'HTUA'.includes(r.k) && r.f >= 40 && r.f <= 450 && r.b >= 1 && r.b <= 7 && r.p >= 150000;
  const ownLand = r => (r.k === 'H' || r.k === 'T') && r.l >= 80 && r.l <= 5000;
  const LAND = [['l1', 'Under 400 m² of land', 0, 400], ['l3', '700 to 1,000 m² of land', 700, 1000], ['l4', 'Over 1,000 m² of land', 1000, 1e9]];   // against 400 to 700 m2

  function model(all, o) {
    o = o || {}; const rows = all.filter(r => fits(r) && (!o.baths || r.ba >= 1)), min = o.min || 15, cnt = {};
    rows.forEach(r => { cnt[r.s] = (cnt[r.s] || 0) + 1; });
    const subs = Object.keys(cnt).filter(s => cnt[s] >= min).sort(), base = subs.slice().sort((a, b) => cnt[b] - cnt[a])[0], rest = subs.filter(s => s !== base);
    const months = Array.from(new Set(rows.map(r => r.m))).sort((a, b) => a - b), ms = months.slice(1);
    const terms = [['c', () => 1], ['size', r => Math.log(r.f / 125)], ['size2', r => Math.log(r.f / 125) ** 2], ['b12', r => +(r.b <= 2)], ['b4', r => +(r.b === 4)], ['b5', r => +(r.b >= 5)],
      ...LAND.map(([k, , lo, hi]) => [k, r => +(ownLand(r) && r.l >= lo && r.l < hi)]), ['lx', r => +(!ownLand(r) && (r.k === 'H' || r.k === 'T'))],
      ['T', r => +(r.k === 'T')], ['U', r => +(r.k === 'U')], ['A', r => +(r.k === 'A')],
      ...(o.baths ? [['bath2', r => +(r.ba >= 2)]] : []), ...rest.map(s => ['s:' + s, r => +(r.s === s)]), ['s:*', r => +!(cnt[r.s] >= min)], ...ms.map(m => ['m' + m, r => +(r.m === m)])];
    const seen = new Set(), keep = terms.filter(([, f], i) => { if (i < 3) return true; const c = rows.map(r => f(r)).join(''); if (!/1/.test(c) || seen.has(c)) return false; seen.add(c); return true; });   // a yes-or-no nobody has, or the same as another, is left out
    const names = keep.map(t => t[0]), X = rows.map(r => keep.map(t => t[1](r))), y = rows.map(r => Math.log(r.p)), h = huber(X, y), at = n => names.indexOf(n);
    // any sum of the model's terms, as a percentage with its 95% range
    const say = list => { let b = 0, v = 0; const L = list.filter(([n]) => at(n) >= 0).map(([n, k]) => [at(n), k]); L.forEach(([i, k]) => { b += k * h.b[i]; L.forEach(([j, g]) => { v += k * g * h.V[i][j]; }); }); const s = Math.sqrt(v); return { v: pct(b), lo: pct(b - 1.96 * s), hi: pct(b + 1.96 * s), b, se: s }; };
    const nM = {}; rows.forEach(r => { nM[r.m] = (nM[r.m] || 0) + 1; });
    const avgM = months.map(m => ['m' + m, -1 / months.length]), index = months.map(m => Object.assign({ m, n: nM[m] }, say([['m' + m, 1], ...avgM].reduce((a, [n, k]) => { const x = a.find(t => t[0] === n); if (x) x[1] += k; else a.push([n, k]); return a; }, []))));
    const has = L => L.filter(m => months.includes(m)).length;   // a month with no sale yet doesn't count as one that stood still
    const grp = (A, B) => say(months.map(m => ['m' + m, (B.includes(m) ? 1 / has(B) : 0) - (A.includes(m) ? 1 / has(A) : 0)]).filter(t => t[1]));
    // the month taken out, for comparing slices over time
    const like = rows.map((r, i) => ({ r, z: h.e[i] + (at('m' + r.m) >= 0 ? h.b[at('m' + r.m)] : 0) }));
    const n = f => rows.filter(f).length, sz = (a, b) => { const l = Math.log(a / 125), g = Math.log(b / 125); return [['size', g - l], ['size2', g * g - l * l]]; };
    const effects = [
      { k: 'size', t: '20 m² more, smaller home', s: '120 m² against 100 m²', n: rows.length, ...say(sz(100, 120)) }, { k: 'size', t: '20 m² more, bigger home', s: '200 m² against 180 m²', n: rows.length, ...say(sz(180, 200)) },
      { k: 'b2', t: 'A third bedroom', s: 'against two, same floor area', n: n(r => r.b <= 3), ...say([['b12', -1]]) }, { k: 'b4', t: 'A fourth bedroom', s: 'against three, same floor area', n: n(r => r.b === 3 || r.b === 4), ...say([['b4', 1]]) },
      ...LAND.map(([k, t, lo, hi]) => ({ k, t, s: 'against 400 to 700 m², same house', n: n(r => ownLand(r) && r.l >= lo && r.l < hi), ...say([[k, 1]]) })),
      { k: 'T', t: 'A townhouse', s: 'against a house the same size', n: n(r => r.k === 'T'), ...say([['T', 1]]) }, { k: 'U', t: 'A unit or flat', s: 'against a house the same size', n: n(r => r.k === 'U'), ...say([['U', 1]]) },
      ...(o.baths ? [{ k: 'bath2', t: 'A second bathroom', s: 'against one, same floor area', n: n(r => r.ba >= 2), ...say([['bath2', 1]]) }] : [])].filter(e => at(e.k === 'b2' ? 'b12' : e.k) >= 0);   // one left out of the model is left out here
    const tot = rows.length, avgS = [...rest.map(s => ['s:' + s, -cnt[s] / tot]), ['s:*', -rows.filter(r => !(cnt[r.s] >= min)).length / tot]];
    const places = subs.map(s => Object.assign({ s, n: cnt[s] }, say(avgS.map(([n, k]) => [n, k + (n === 's:' + s ? 1 : 0)])))).sort((a, b) => b.v - a.v);
    const my = mean(y), r2 = 1 - h.e.reduce((t, x) => t + x * x, 0) / y.reduce((t, v) => t + (v - my) ** 2, 0);
    return { n: rows.length, r2, off: med(h.e.map(x => Math.abs(pct(x)))), index, effects, places, group: grp, like, say, s: h.s, names, b: h.b, V: h.V };
  }
  // the year's first half (months 1 to 6) against its second (7 to 12), like for like, for the sales a test picks. Odd sales are held in.
  function shift(M, pick) {
    const k = 1.5 * M.s, side = f => { const z = M.like.filter(x => f(x.r) && pick(x.r)).map(x => x.z); if (z.length < 15) return null; let c = med(z); for (let i = 0; i < 30; i++) c += mean(z.map(v => Math.max(-k, Math.min(k, v - c)))) / Math.max(0.2, mean(z.map(v => +(Math.abs(v - c) <= k)))); const ps = z.map(v => Math.max(-k, Math.min(k, v - c))), d = mean(z.map(v => +(Math.abs(v - c) <= k))); return { c, v: mean(ps.map(x => x * x)) / (d * d) / (z.length - 1), n: z.length }; };
    const a = side(r => r.m >= 1 && r.m <= 6), b = side(r => r.m >= 7 && r.m <= 12); if (!a || !b) return null;
    const d = b.c - a.c, s = Math.sqrt(a.v + b.v); return { v: pct(d), lo: pct(d - 1.96 * s), hi: pct(d + 1.96 * s), n1: a.n, n2: b.n };
  }
  const api = { q, med, mean, model, shift, fits, ownLand };
  if (typeof module !== 'undefined') module.exports = api; else window.MST = api;
})();
