// The kicker drawn (Tim, 7:24am and 7:45am, 29 December 2026: "a line graph illustration showing 2 lines - what they get, and my fee", with "the base fee
// as part of the graph", and the table's rows "in the appraisal range" highlighted). Two plots over the same sale prices, each on its own dollars, because
// a fee is too small to see beside a price: what the sellers keep, and the whole fee, its first part in a lighter shade than the climb above it.
//   FEEG.html(fee, { lo, hi }, own)   the graph, what it says at one price, and the table. own: Tim's own page ("they"), otherwise the sellers' ("you")
//                                     beside: { fee, name }, another fee offered with it, shown small under each amount in the table, and as a dashed line on the
//                                     fee's own plot (Tim, 5:44pm, 1 January 2027: "a line showing what" his usual percentage "compares to"). On his own page that is his usual
//                                     percentage when no other is offered, and on the sellers' too (his card, 5:58pm)
//   FEEG.wire(host)                   sliding along the graph, or the left and right keys, moves the price
// Every figure comes from fee-core.js. No figure of Tim's is here
(function (root) {
  'use strict';
  const F = root.FEE || (typeof require === 'function' ? require('./fee-core.js') : null), num = v => parseFloat(String(v == null ? '' : v).replace(/[^0-9.]/g, '')) || 0;
  const W = 332, H = 372, L = 58, R = 10, A = [26, 128], B = [182, 322];
  const cash = n => { const v = Math.round(n) || 0; return (v < 0 ? '-$' : '$') + Math.abs(v).toLocaleString('en-NZ'); }, brief = v => v < 0 ? '-' + brief(-v) : !v ? '$0' : v >= 1e6 ? '$' + v / 1e6 + 'm' : '$' + (v / 1e3).toLocaleString('en-NZ') + 'k';
  const step = (span, most) => { for (let p = 1; p < 1e9; p *= 10) for (const m of [1, 2, 2.5, 5]) if (span / (m * p * 100) <= most) return m * p * 100; return 1e11; };
  // the prices drawn: from below the amount, to above the range and the amount both, whatever is typed
  function frame(f, r) {
    const cut = num(f.thr), lo = r && r.lo > 0 ? r.lo : cut, hi = r && r.hi >= lo ? r.hi : lo, from = Math.floor(Math.min(cut, lo) * 0.9 / 10000) * 10000, gap = Math.max(hi - lo, Math.round(cut * 0.05 / 10000) * 10000, 10000);
    return { cut, lo, hi, from: Math.max(0, from), to: Math.max(hi, cut) + gap, range: !!(r && r.lo > 0 && r.hi >= r.lo) };
  }
  // drawn only where two rising lines make sense: a rate that leaves them less the more it sells for, or a slip of the finger, gets the table alone
  const draws = (f, X) => X.to <= 1e8 && num(f.min) <= 1e7 && num(f.pct) <= 50 && num(f.pct2) <= 50;
  const other = o => o && o.fee && !F.missing(o.fee) && num(o.fee.pct) <= 50 ? o : null;
  const say = (f, X, p, own, o) => { const s = F.shown(f, p), b = F.at(f, X.cut); return `At <strong>${cash(p)}</strong> the whole fee is <strong>${cash(s.fee)}</strong> plus GST${p > X.cut && s.fee > b ? `: ${cash(b)} up to ${cash(X.cut)}, then ${cash(s.fee - b)} on the part above` : ''}. ${own ? 'They keep' : 'You keep'} <strong>${cash(s.keep)}</strong>.${o ? ` ${o.name.replace(/^a/, 'A')} of the whole price, the fee would be <strong>${cash(F.at(o.fee, p))}</strong> plus GST.` : ''}`; };
  function svg(f, X, at, own, o) {
    const { cut, lo, hi, from, to } = X, fee = p => F.at(f, p), keep = p => F.shown(f, p).keep, x = p => +(L + (p - from) / (to - from) * (W - L - R)).toFixed(1), p = Math.min(to, Math.max(from, at)), least = num(f.min), base = fee(cut);
    // where the minimum stops counting: a corner in both lines
    const r1 = num(f.pct), r2 = num(f.pct2), raw = cut * r1 / 100, bite = !least ? 0 : raw < least ? cut + (least - raw) / r2 * 100 : r1 ? least / r1 * 100 : 0, pts = [...new Set([from, cut, bite, to])].filter(q => q >= from && q <= to).sort((a, b) => a - b);
    const s1 = step(keep(to) - keep(from), 2.6), a0 = Math.floor(keep(from) / s1) * s1, a1 = Math.ceil(keep(to) / s1) * s1, fee2 = q => F.at(o.fee, q), most = Math.max(fee(to), o ? fee2(to) : 0), s2 = step(most, 3.4), b1 = Math.ceil(most / s2) * s2, ya = v => +(A[1] - (v - a0) / (a1 - a0) * (A[1] - A[0])).toFixed(1), yb = v => +(B[1] - v / b1 * (B[1] - B[0])).toFixed(1);
    const t = (X1, Y, an, s, c) => `<text x="${X1}" y="${Y}" text-anchor="${an}"${c ? ` class="${c}"` : ''}>${s}</text>`, line = (g, y, q) => q.map(z => x(z) + ',' + y(g(z))).join(' '); let s = '', cmp = '';
    if (X.range) s += `<rect class="fg-r" x="${x(lo)}" y="${A[0]}" width="${Math.max(1, x(hi) - x(lo))}" height="${B[1] - A[0]}"/>`;
    s += t(L, 14, 'start', own ? 'What they keep' : 'What you keep', 'fg-k') + t(L, B[0] - 13, 'start', own ? 'Your whole fee, plus GST' : 'The whole fee, plus GST', 'fg-k');
    for (let v = a0; v <= a1; v += s1) s += `<path class="fg-g" d="M${L} ${ya(v)}H${W - R}"/>` + t(L - 7, ya(v) + 5, 'end', brief(v)); for (let v = 0; v <= b1; v += s2) s += `<path class="fg-g" d="M${L} ${yb(v)}H${W - R}"/>` + t(L - 7, yb(v) + 5, 'end', brief(v));
    s += `<polygon class="fg-a" points="${x(from)},${yb(0)} ${line(z => Math.min(fee(z), base), yb, pts)} ${x(to)},${yb(0)}"/><polygon class="fg-b" points="${x(cut)},${yb(base)} ${line(fee, yb, pts.filter(z => z >= cut))} ${x(to)},${yb(base)}"/>`;
    // the other fee: dashed, with its name beside the heading, where no line can cross it. Its own corner is where the minimum stops counting for it
    if (o) { const k = `At ${num(o.fee.pct)}%`, c2 = num(o.fee.min) / num(o.fee.pct) * 100, w = 4 + k.length * 7; s += `<path class="fg-o2" d="M${(W - R - w - 24).toFixed(1)} ${B[0] - 17.5}h22"/>` + t(W - R, B[0] - 13, 'end', k, 'fg-k'); cmp = `<polyline class="fg-o2" points="${line(fee2, yb, [...new Set([from, c2, to])].filter(q => q >= from && q <= to).sort((a, b) => a - b))}"/>`; }
    const xs = step(to - from, 3.2); for (let v = Math.ceil(from / xs) * xs; v <= to; v += xs) s += t(x(v), B[1] + 19, x(v) > W - 32 ? 'end' : x(v) < L + 18 ? 'start' : 'middle', brief(v)); s += t((L + W) / 2, H - 6, 'middle', 'Sale price');
    s += `<path class="fg-c" d="M${x(cut)} ${B[0]}V${B[1]}"/><path class="fg-p" d="M${x(p)} ${A[0]}V${A[1]}M${x(p)} ${B[0]}V${B[1]}"/><polyline class="fg-l fg-keep" points="${line(keep, ya, pts)}"/>${cmp}<polyline class="fg-l fg-fee" points="${line(fee, yb, pts)}"/>`;
    [[keep, ya, 'fg-keep', A[0]], [fee, yb, 'fg-fee', B[0]]].forEach(([g, y, c, top]) => [lo, p].filter((q, i, z) => z.indexOf(q) === i && (q === p || (X.range && Math.abs(x(q) - x(p)) > 26))).forEach(q => { const e = x(q) > (L + W) / 2 - 20;
      s += `<circle class="${c}" cx="${x(q)}" cy="${y(g(q))}" r="5"/>` + (q === p ? t(x(q) + (e ? -8 : 8), Math.max(y(g(q)) - (e ? 9 : 16), top + 15), e ? 'end' : 'start', cash(g(q)), 'fg-k') : t(x(q), y(g(q)) + 21, 'middle', cash(g(q)), 'fg-k')); }));
    return s;
  }
  function html(f, r, own, beside) {
    if (F.type(f) !== 'split' || F.missing(f)) return ''; const X = frame(f, r), o = other(beside), at = X.hi, mid = Math.round((X.lo + X.hi) / 2), rows = [...new Map([[mid, X.range && X.hi > X.lo ? 'middle' : ''], [X.cut, 'your amount'], [X.lo, X.range ? 'low' : 'your amount'], [X.hi, X.range ? 'high' : 'your amount'], [X.to, 'above']])].sort((a, b) => a[0] - b[0]);
    if (!own) rows.forEach(w => { if (w[1] === 'your amount') w[1] = 'changes here'; });
    return `<div class="fg" data-fg='${JSON.stringify({ f: F.pick(f), r: X.range ? { lo: X.lo, hi: X.hi } : null, own: !!own, ...(o ? { o: { fee: F.pick(o.fee), name: o.name } } : {}) }).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/'/g, '&#39;')}'>${draws(f, X) ? `<svg viewBox="0 0 ${W} ${H}" role="slider" tabindex="0" aria-label="The sale price on the graph" aria-valuemin="${X.from}" aria-valuemax="${X.to}" aria-valuenow="${at}" aria-valuetext="${say(f, X, at, own, o).replace(/<[^>]+>/g, '')}">${svg(f, X, at, own, o)}</svg><p class="small" data-fg-say>${say(f, X, at, own, o)}</p><p class="small no-print">${X.range ? 'The grey band is the appraisal range. ' : ''}Slide along the graph to change the price.</p>` : ''}
      <table class="fg-t"><thead><tr><th scope="col">Sells for</th><th scope="col">Fee + GST</th><th scope="col">${own ? 'They keep' : 'You keep'}</th></tr></thead><tbody>${rows.map(([p, w]) => { const s = F.shown(f, p); return `<tr${X.range && p >= X.lo && p <= X.hi ? ' class="fg-in"' : ''}><th scope="row">${cash(p)}${w ? `<span>${w}</span>` : ''}</th><td>${cash(s.fee)}${beside ? `<span class="fg-o">${cash(F.at(beside.fee, p))}</span>` : ''}</td><td>${cash(s.keep)}</td></tr>`; }).join('')}</tbody></table>
      <p class="small">${beside ? `The small figure is the fee ${beside.name}. ` : ''}What ${own ? 'they' : 'you'} keep is after the fee and its GST, before marketing, ${own ? 'their' : 'your'} lawyer and any mortgage.</p></div>`;
  }
  function wire(host) {
    host.querySelectorAll('[data-fg]').forEach(b => { if (b.dataset.fgOn) return; b.dataset.fgOn = '1'; const d = JSON.parse(b.dataset.fg), X = frame(d.f, d.r), g = b.querySelector('svg'), out = b.querySelector('[data-fg-say]'); if (!g) return; let at = X.hi;
      const put = p => { at = Math.min(X.to, Math.max(X.from, Math.round(p / 1000) * 1000)); g.innerHTML = svg(d.f, X, at, d.own, d.o); out.innerHTML = say(d.f, X, at, d.own, d.o); g.setAttribute('aria-valuenow', at); g.setAttribute('aria-valuetext', out.textContent); };
      const move = e => { const q = g.getBoundingClientRect(); put(X.from + ((e.clientX - q.left) / q.width * W - L) / (W - L - R) * (X.to - X.from)); };
      g.addEventListener('pointerdown', move); g.addEventListener('pointermove', move); g.addEventListener('keydown', e => { const k = { ArrowLeft: -5000, ArrowDown: -5000, ArrowRight: 5000, ArrowUp: 5000 }[e.key]; if (k) { e.preventDefault(); put(at + k); } }); });
  }
  const API = { html, wire, frame }; root.FEEG = API; if (typeof module !== 'undefined' && module.exports) module.exports = API;
})(typeof window !== 'undefined' ? window : globalThis);
