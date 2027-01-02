// The deeper market charts: they extend market-core.js (window.MKT) in its own style. Plain rows in, SVG out, the page's own colour variables,
// a title on every mark (the page shows it on a tap) and the same class names. Each takes o.w, the width it is drawn at.
//   MKT.months(from)     first of all: which 13 months the rows are about
//   MKT.sky(rows, o)     every sale as a dot, date along, price up, the chosen ones lit
//   MKT.spans(rows, o)   the middle half and the median, a row for each slice
//   MKT.forest(rows, o)  a percentage with its 95% range, a row each, against a zero line
//   MKT.index(list, o)   month by month against the year's average: like for like, and the plain median beside it
//   MKT.size(rows, o)    floor area against price, with the running middle half
//   MKT.curve(lines, o)  the share of homes sold by each week on the market
//   MKT.minis(rows, o)   one small quarter-by-quarter chart for each slice, all on one scale
(function () {
  'use strict';
  const K = window.MKT, esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const F = (v, d) => (+v).toFixed(d == null ? 1 : d), sgn = v => (Math.abs(v) < 0.05 ? '0' : (v > 0 ? '+' : '−') + Math.abs(v).toFixed(Math.abs(v) < 9.95 ? 1 : 0)) + '%';
  const pt = (lo, hi, n) => { const st = [1, 2, 5, 10, 20, 25, 50, 100].find(k => (hi - lo) / k <= n) || 100, a = []; for (let v = Math.ceil(lo / st) * st; v <= hi; v += st) a.push(v || 0); return a; };   // whole percentages
  const svg = (w, h, label, g) => '<svg viewBox="0 0 ' + w + ' ' + h + '" width="' + w + '" height="' + h + '" role="img" aria-label="' + esc(label) + '">' + g + '</svg>';
  const dot = (x, y, r) => 'M' + F(x - r) + ' ' + F(y) + 'a' + r + ' ' + r + ' 0 1 0 ' + 2 * r + ' 0a' + r + ' ' + r + ' 0 1 0 ' + -2 * r + ' 0';
  const txt = (x, y, s, c, a) => '<text class="' + (c || 'mk-tick') + '" x="' + F(x) + '" y="' + F(y) + '"' + (a ? ' text-anchor="' + a + '"' : '') + '>' + esc(s) + '</text>';
  const ln = (x1, y1, x2, y2, c) => '<line class="' + c + '" x1="' + F(x1) + '" y1="' + F(y1) + '" x2="' + F(x2) + '" y2="' + F(y2) + '"/>';
  // the 13 months the rows cover, from the first of the first (MKT.months sets them): 0 is the month before the year, 1 to 12 the year
  let MON = [], LONG = [], START = [], NAMES = [];
  function months(from) {
    const y = +from.slice(0, 4), m = +from.slice(5, 7) - 1, d0 = Date.UTC(y, m, 1), at = i => new Date(Date.UTC(y, m + i, 1)), nm = (i, o) => at(i).toLocaleDateString('en-NZ', Object.assign({ timeZone: 'UTC' }, o));
    const all = Array.from({ length: 13 }, (_, i) => i); START = all.map(i => (at(i) - d0) / 864e5);
    NAMES = all.map(i => nm(i, { month: 'long' })); MON = NAMES.map(n => n.slice(0, 3)); LONG = all.map(i => nm(i, { month: 'long', year: 'numeric' }));
    Object.assign(K, { MON, LONG, NAMES, START }); return K;
  }

  function sky(rows, o) {
    const w = o.w, h = o.h || 340, L = 44, R = w - 8, T = 10, B = h - 24, lo = Math.log(200000), hi = Math.log(2200000), d1 = Math.max(...rows.map(r => r.t));
    const x = t => L + t / d1 * (R - L), y = p => B - (Math.max(lo, Math.min(hi, Math.log(p))) - lo) / (hi - lo) * (B - T);
    const pts = rows.map(r => ({ r, x: x(r.t), y: y(r.p), on: o.on ? o.on(r) : false })), rad = w > 560 ? 2.1 : 1.6;
    const g = [300000, 500000, 750000, 1000000, 1500000].map(v => ln(L, y(v), R, y(v), 'mk-grid') + txt(L - 6, y(v) + 4, K.short(v), 'mk-tick', 'end')).join('')
      + MON.map((m, i) => { const t = START[i]; return i % (w > 560 ? 1 : 3) ? '' : txt(x(t) + 2, h - 6, m, 'mk-tick'); }).join('')
      + '<path class="sk-all" d="' + pts.filter(p => !p.on).map(p => dot(p.x, p.y, rad)).join('') + '"/><path class="sk-on" d="' + pts.filter(p => p.on).map(p => dot(p.x, p.y, rad + 2.4)).join('') + '"/><circle class="sk-at" r="8" visibility="hidden"/>';
    return { html: svg(w, h, 'Every home sold in Dunedin, ' + rows.length + ' sales, by date and price' + (o.on ? '. ' + pts.filter(p => p.on).length + ' are like yours and lit' : ''), g), pts };
  }

  function spans(rows, o) {
    const w = o.w, L = 2, R = w - 4, rh = 50, f = o.fmt, H = rows.length * rh + 26, hi = Math.max(...rows.map(r => r.q3)) * 1.04, lo0 = Math.min(...rows.map(r => r.q1)), lo = o.zero ? 0 : Math.max(0, lo0 - (hi - lo0) * 0.12);
    const x = v => L + (v - lo) / (hi - lo) * (R - L), tk = K.ticks(lo, hi, w > 520 ? 6 : 3).filter(v => x(v) > 16 && x(v) < R - 12);
    let g = tk.map(v => ln(x(v), 0, x(v), H - 22, 'mk-grid') + txt(x(v), H - 6, f(v), 'mk-tick', 'middle')).join('');
    rows.forEach((r, i) => { const y = i * rh + 33, c = r.mine ? ' mine' : '';
      g += txt(L, y - 15, r.t, 'sp-lab' + c) + txt(R, y - 15, f(r.q2) + (r.note ? ' ' + r.note : ''), 'sp-val' + c, 'end')
        + '<g class="sp' + c + '"><rect x="' + F(x(r.q1)) + '" y="' + (y - 5) + '" width="' + F(Math.max(2, x(r.q3) - x(r.q1))) + '" height="10" rx="5"/><circle cx="' + F(x(r.q2)) + '" cy="' + y + '" r="6.5"/><rect class="hit" x="0" y="' + (y - 28) + '" width="' + w + '" height="' + rh + '"><title>' + esc(r.t + ': median ' + f(r.q2) + ', middle half ' + f(r.q1) + ' to ' + f(r.q3) + ', from ' + r.n + ' sales') + '</title></rect></g>'; });
    return svg(w, H, o.label, g);
  }

  function forest(rows, o) {
    const w = o.w, L = 2, R = w - 4, two = w <= 430 && rows.some(r => r.sub) && !o.one, rh = two ? 66 : o.rh || 52, H = rows.length * rh + 26, vs = rows.flatMap(r => [r.lo, r.hi]).concat(0); let lo = Math.min(...vs), hi = Math.max(...vs); const pad = (hi - lo) * 0.05; lo -= pad; hi += pad;
    const x = v => L + (v - lo) / (hi - lo) * (R - L), tk = pt(lo, hi, w > 520 ? 8 : 5).filter(v => x(v) > 14 && x(v) < R - 14);
    let g = tk.map(v => ln(x(v), 0, x(v), H - 22, v === 0 ? 'mk-axis' : 'mk-grid') + txt(x(v), H - 6, v === 0 ? (o.zero || '0%') : (v > 0 ? '+' : '−') + Math.abs(v) + '%', 'mk-tick', 'middle')).join('');
    rows.forEach((r, i) => { const y = i * rh + rh - 14, clear = r.lo > 0 || r.hi < 0, c = (r.mine ? ' mine' : '') + (clear ? ' clear' : '');
      g += '<text class="sp-lab' + c + '" x="' + L + '" y="' + (y - (two ? 31 : 14)) + '">' + esc(r.t) + (r.sub && w > 430 ? '<tspan class="sub" dx="8">' + esc(r.sub) + '</tspan>' : '') + '</text>' + (two && r.sub ? txt(L, y - 14, r.sub, 'mk-tick halo') : '') + txt(R, y - (two ? 31 : 14), sgn(r.v), 'sp-val' + c, 'end')
        + '<g class="fo' + c + '"><line x1="' + F(x(r.lo)) + '" x2="' + F(x(r.hi)) + '" y1="' + y + '" y2="' + y + '"/><circle cx="' + F(x(r.v)) + '" cy="' + y + '" r="6"/><rect class="hit" x="0" y="' + (y - 30) + '" width="' + w + '" height="' + rh + '"><title>' + esc(r.t + (r.sub ? ' (' + r.sub + ')' : '') + ': ' + sgn(r.v) + ', likely between ' + sgn(r.lo) + ' and ' + sgn(r.hi) + (r.n ? ', from ' + r.n + ' sales' : '') + (o.words ? '. ' + (clear ? o.words[0] : o.words[1]) : '')) + '</title></rect></g>'; });
    return svg(w, H, o.label, g);
  }

  function index(list, o) {
    const w = o.w, h = w > 560 ? 300 : 250, L = 42, R = w - 12, T = 12, B = h - 28, vs = list.flatMap(r => [r.lo, r.hi, r.raw]), lim = Math.ceil(Math.max(...vs.map(Math.abs)) / 2) * 2 + 0.5, x = i => L + 8 + i / (list.length - 1) * (R - L - 16), y = v => B - (v + lim) / (2 * lim) * (B - T);
    const path = k => list.map((r, i) => (i ? 'L' : 'M') + F(x(i)) + ' ' + F(y(r[k]))).join('');
    let g = pt(-lim, lim, 8).map(v => ln(L, y(v), R, y(v), v === 0 ? 'mk-axis' : 'mk-grid') + txt(L - 6, y(v) + 4, v === 0 ? '0%' : (v > 0 ? '+' : '−') + Math.abs(v) + '%', 'mk-tick', 'end')).join('')
      + list.map((r, i) => i % (w > 560 ? 1 : 3) ? '' : txt(x(i), h - 8, MON[r.m], 'mk-tick', 'middle')).join('')
      + '<path class="mk-spread" d="' + path('hi') + 'L' + list.slice().reverse().map((r, j) => F(x(list.length - 1 - j)) + ' ' + F(y(r.lo))).join('L') + 'Z"/><path class="ix-raw" d="' + path('raw') + '"/><path class="mk-line" d="' + path('v') + '"/>'
      + list.map((r, i) => '<circle class="mk-pt" cx="' + F(x(i)) + '" cy="' + F(y(r.v)) + '" r="4.5"/><rect class="hit" x="' + F(x(i) - (R - L) / 26) + '" y="0" width="' + F((R - L) / 13) + '" height="' + h + '"><title>' + esc(LONG[r.m] + ': like for like ' + sgn(r.v) + ' against the year\'s average (likely ' + sgn(r.lo) + ' to ' + sgn(r.hi) + '). The plain median was ' + sgn(r.raw)) + '</title></rect>').join('');
    return svg(w, h, 'Dunedin prices each month against the average, like for like and as the plain median', g);
  }

  function size(rows, o) {
    const w = o.w, h = w > 560 ? 430 : 330, L = 46, R = w - 8, T = 10, B = h - 30, x0 = 40, x1 = 320, yhi = 1600000, x = f => L + (f - x0) / (x1 - x0) * (R - L), y = p => B - Math.min(yhi, p) / yhi * (B - T);
    const pts = rows.filter(r => r.f >= x0 && r.f <= x1 && r.p <= yhi).map(r => ({ r, x: x(r.f), y: y(r.p), on: o.on ? o.on(r) : false })), c = o.run;
    const P = (k) => c.map((q, i) => (i ? 'L' : 'M') + F(x(q.f)) + ' ' + F(y(q[k]))).join('');
    const g = [0, 400000, 800000, 1200000, 1600000].map(v => ln(L, y(v), R, y(v), v ? 'mk-grid' : 'mk-axis') + txt(L - 6, y(v) + 4, v ? K.short(v) : '$0', 'mk-tick', 'end')).join('')
      + [50, 100, 150, 200, 250, 300].map(v => txt(x(v), h - 8, v + ' m²', 'mk-tick', 'middle')).join('')
      + '<path class="sz-all" d="' + pts.filter(p => !p.on).map(p => dot(p.x, p.y, 2)).join('') + '"/><path class="mk-spread" d="' + P('q3') + 'L' + c.slice().reverse().map(q => F(x(q.f)) + ' ' + F(y(q.q1))).join('L') + 'Z"/><path class="sz-on" d="' + pts.filter(p => p.on).map(p => dot(p.x, p.y, 4)).join('') + '"/><path class="mk-line" d="' + P('q2') + '"/>'
      + (o.at ? ln(x(o.at.f), T, x(o.at.f), B, 'sz-at') + '<circle class="mk-pt" r="6" cx="' + F(x(o.at.f)) + '" cy="' + F(y(o.at.q2)) + '"/>' : '') + '<circle class="sk-at" r="8" visibility="hidden"/>';
    return { html: svg(w, h, 'Floor area against sale price, ' + pts.length + ' homes', g), pts };
  }

  function curve(lines, o) {
    const w = o.w, h = w > 560 ? 320 : 270, L = 42, R = w - 12, T = 12, B = h - 30, M = 26, x = k => L + k / M * (R - L), y = s => B - s * (B - T);
    let g = [0, 0.25, 0.5, 0.75, 1].map(v => ln(L, y(v), R, y(v), v ? 'mk-grid' : 'mk-axis') + txt(L - 6, y(v) + 4, v * 100 + '%', 'mk-tick', 'end')).join('') + [0, 4, 8, 12, 16, 20, 24].map(k => txt(x(k), h - 8, k ? k + (w > 560 ? ' weeks' : '') : 'Listed', 'mk-tick', k ? 'middle' : 'start')).join('');
    const at = (d, k) => d.filter(v => v <= k * 7).length / d.length;
    lines.forEach(l => { g += '<path class="' + l.c + '" d="' + Array.from({ length: M + 1 }, (_, k) => (k ? 'L' : 'M') + F(x(k)) + ' ' + F(y(at(l.d, k)))).join('') + '"/>'; });
    for (let k = 1; k <= M; k++) g += '<rect class="hit" x="' + F(x(k - 0.5)) + '" y="0" width="' + F((R - L) / M) + '" height="' + h + '"><title>' + esc('By week ' + k + ': ' + lines.map(l => l.t + ' ' + Math.round(100 * at(l.d, k)) + '%').join(', ') + ' had sold') + '</title></rect>';
    return svg(w, h, 'The share of homes sold by each week after listing', g);
  }

  function minis(rows, o) {
    const w = 150, h = 84, vs = rows.flatMap(r => r.qs.filter(Boolean).map(v => Math.log(v / r.mid))), lim = Math.max(0.08, ...vs.map(Math.abs)) * 1.15, x = i => 10 + i * (w - 20) / 3, y = v => h / 2 - v / lim * (h / 2 - 8);
    return rows.map(r => { const p = r.qs.map((v, i) => v ? [x(i), y(Math.log(v / r.mid)), v, i] : null).filter(Boolean);
      return '<div class="mini' + (r.mine ? ' mine' : '') + '"><b>' + esc(r.t) + '</b>' + svg(w, h, r.t + ', the median each quarter: ' + r.qs.map(v => v ? K.short(v) : 'too few').join(', '), ln(4, h / 2, w - 4, h / 2, 'mk-grid') + '<path class="mn-l" d="' + p.map((a, i) => (i ? 'L' : 'M') + F(a[0]) + ' ' + F(a[1])).join('') + '"/>'
        + p.map(a => '<circle class="mn-p" cx="' + F(a[0]) + '" cy="' + F(a[1]) + '" r="4"/><rect class="hit" x="' + F(a[0] - 18) + '" y="0" width="36" height="' + h + '"><title>' + esc(r.t + ', ' + NAMES[1 + a[3] * 3] + ' to ' + NAMES[3 + a[3] * 3] + ': median ' + K.short(a[2]) + ' from ' + r.ns[a[3]] + ' sales') + '</title></rect>').join('')) + '<span>' + esc((r.qs[0] ? K.short(r.qs[0]) : 'Few') + ' to ' + (r.qs[3] ? K.short(r.qs[3]) : 'few')) + '</span></div>'; }).join('');
  }
  Object.assign(K, { sky, spans, forest, index, size, curve, minis, sgn, months });
})();
