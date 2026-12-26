// Market and price charts (LW3 phase C, migration 034): one shared file for every chart the appraisal report draws, and for the
// Quarterly market update to reuse. Pure: no database, no page state. Each function takes plain rows and returns HTML (inline SVG
// that scales to its box, so nothing scrolls sideways at 390 px). Colours come from the page's own colour variables, so light and
// dark both work. Every mark has a hover title, and each chart has its figures as a table under "See the figures".
//
//   MKT.dots(points, ranges)        price evidence at a glance, as drawn up to look 3: each comparable a numbered dot along a price line
//   MKT.scatter(points, ranges)     price evidence at a glance from look 4: price up the side, date along the bottom, the range shaded
//   MKT.report(months, ranges, o)   the Dunedin market report: median with its spread, days to sell, sales per month, price bands.
//                                   The months come through the database reader market_report_months (064): the stored monthly figures,
//                                   with the middle half of sales and the price bands worked out from the Sales library's home sales
//                                   where a month has none of its own (marked spread_from / bands_from 'library'); the source line says so.
//   MKT.full(key, months, o)        one of the report's four charts at full size, for the viewer (lightbox-core.js): key median, days_to_sell,
//                                   sales or bands; o { area, open } (open: its figures table starts open)
//   MKT.pickArea(months, prefer)    the area to chart (Tim's choice, else Dunedin, else the area with most months)
//   MKT.lastYear(months, area)      that area's months, oldest first, the latest twelve
//   MKT.yearSales(rows, o)          a year of sales in an area (068, the Dunedin Sales Report): price up the side, date along the bottom,
//                                   the chosen sales picked out, the latest months or a price band shaded
(function () {
  'use strict';
  const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const dollars = n => '$' + Math.round(Number(n) || 0).toLocaleString('en-NZ');
  // "$540K", "$1.25M": short figures for axes and labels
  const short = n => { n = +n || 0; if (n >= 1e6) return '$' + (Math.round(n / 1e4) / 100).toString().replace(/\.?0+$/, '') + 'M'; if (n >= 1e3) return '$' + Math.round(n / 1e3) + 'K'; return '$' + Math.round(n); };
  const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  const ym = d => { const m = /^(\d{4})-(\d{2})/.exec(String(d || '')); return m ? { y: +m[1], m: +m[2] } : null; };
  const monthName = d => { const x = ym(d); return x ? MONTHS[x.m - 1] + ' ' + x.y : ''; };
  const monthShort = d => { const x = ym(d); return x ? MONTHS[x.m - 1].slice(0, 3) : ''; };
  const longDate = d => { if (!d) return ''; const x = new Date(String(d).length === 10 ? d + 'T12:00:00' : d); return isNaN(x) ? '' : x.toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Pacific/Auckland' }); };
  // tidy axis steps: 1, 2, 2.5 or 5 times a power of ten, about n ticks across the span
  function ticks(lo, hi, n) {
    const span = Math.max(1, hi - lo), raw = span / Math.max(1, n || 4), p = Math.pow(10, Math.floor(Math.log10(raw)));
    const step = [1, 2, 2.5, 5, 10].map(k => k * p).find(s => s >= raw) || 10 * p;
    const out = []; for (let v = Math.ceil(lo / step) * step; v <= hi + 1e-9; v += step) out.push(Math.round(v));
    return out;
  }
  // a bar with rounded top corners (4 px), standing on the baseline
  const bar = (x, y, w, h, cls, title) => { h = Math.max(0, h); const r = Math.min(4, w / 2, h);
    return '<path class="' + cls + '" d="M' + x + ',' + (y + h) + 'V' + (y + r) + 'Q' + x + ',' + y + ' ' + (x + r) + ',' + y + 'H' + (x + w - r) + 'Q' + (x + w) + ',' + y + ' ' + (x + w) + ',' + (y + r) + 'V' + (y + h) + 'Z"><title>' + esc(title) + '</title></path>'; };
  const table = (head, rows, open) => '<details class="mk-table"' + (open ? ' open' : '') + '><summary>See the figures</summary><table class="apv-tbl"><thead><tr>' + head.map(h => '<th scope="col">' + esc(h) + '</th>').join('') + '</tr></thead><tbody>'
    + rows.map(r => '<tr>' + r.map((c, j) => '<td data-h="' + esc(head[j]) + '">' + esc(c) + '</td>').join('') + '</tr>').join('') + '</tbody></table></details>';
  const W = 340;   // the drawing's own width; it scales to its box
  const dayMs = d => { const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(d || '')); return m ? Date.UTC(+m[1], +m[2] - 1, +m[3]) : null; };

  // <appraisal only> (build.py leaves each part marked so out of the Dunedin Sales Report's page, which never draws it)
  /* ───────── price evidence at a glance ───────── */
  // points: [{ n, price, status: sold|listed|context, label, when }]; ranges: [{ option, low, high }]
  const STATUS = { sold: 'Sold', listed: 'On the market', context: 'For context only, not comparable' };   // the same words as the cards
  const STATUS_W = STATUS;
  // o.oldWords: a copy sealed before 043 (look 1) keeps the key's old words, "My range, shaded" (the review of 64b8c24)
  function dots(points, ranges, o) {
    const old = !!(o && o.oldWords);
    const pts = (points || []).filter(p => p && +p.price > 0), rs = (ranges || []).filter(r => r && +r.low > 0 && +r.high > +r.low);
    if (!pts.length) return '';
    const vals = pts.map(p => +p.price).concat(...rs.map(r => [+r.low, +r.high]));
    let lo = Math.min(...vals), hi = Math.max(...vals); const pad = Math.max((hi - lo) * 0.08, hi * 0.02); lo = Math.max(0, lo - pad); hi += pad;
    // drawn twice, as the sample draws to its box: a narrow drawing for a phone and a wide one for a bigger screen and paper, so the
    // labels keep their size (CSS shows one). The dots, the shading and the figures are the same in both.
    const draw = (Wd, cls) => {
    const L = 14, R = Wd - 14, x = v => L + (v - lo) / (hi - lo) * (R - L), rad = 10;
    // stack dots that would overlap: each goes on the lowest level where it clears the dots already there
    const levels = [], placed = pts.slice().sort((a, b) => a.price - b.price).map(p => { const cx = x(p.price); let k = 0;
      while ((levels[k] || []).some(o => Math.abs(o - cx) < rad * 2 + 2)) k++; (levels[k] = levels[k] || []).push(cx); return { p, cx, k }; });
    const nl = Math.max(1, levels.length), top = rs.length ? 30 : 12, base = top + nl * (rad * 2 + 4), H = base + 30;
    // the label over the shading, as in the sample: "My range: $520,000 to $575,000", in full dollars (kept inside the drawing, however near the edge it sits)
    const labOf = (r, i) => rs.length > 1 ? (r.option || 'Range ' + (i + 1)) : 'My range: ' + dollars(r.low) + ' to ' + dollars(r.high);
    const labX = (r, i) => { const half = labOf(r, i).length * 3.1, mid = (x(r.low) + x(r.high)) / 2; return Math.max(L + half, Math.min(R - half, mid)); };
    const bands = rs.map((r, i) => '<g class="mk-range" data-range="' + esc(r.key || i) + '"><rect x="' + x(r.low).toFixed(1) + '" y="' + (top - 4) + '" width="' + Math.max(2, x(r.high) - x(r.low)).toFixed(1) + '" height="' + (base - top + 8) + '" rx="4"><title>' + esc((r.option || 'My range') + ': ' + dollars(r.low) + ' to ' + dollars(r.high)) + '</title></rect>'
      + '<text class="mk-range-lab" x="' + labX(r, i).toFixed(1) + '" y="' + (top - 10) + '" text-anchor="middle">' + esc(labOf(r, i)) + '</text></g>').join('');
    const tk = ticks(lo, hi, Wd > 500 ? 8 : 4).filter(v => v >= lo && v <= hi);
    const axis = '<line class="mk-axis" x1="' + L + '" x2="' + R + '" y1="' + (base + 4) + '" y2="' + (base + 4) + '"/>' + tk.map(v => '<text class="mk-tick" x="' + x(v).toFixed(1) + '" y="' + (base + 20) + '" text-anchor="middle">' + esc(short(v)) + '</text>').join('');
    const marks = placed.map(({ p, cx, k }) => { const cy = base - rad - 2 - k * (rad * 2 + 4), st = STATUS[p.status] ? p.status : 'sold';
      return '<g class="mk-dot ' + st + '" data-n="' + esc(p.n) + '" data-price="' + esc(p.price) + '"><circle cx="' + cx.toFixed(1) + '" cy="' + cy + '" r="' + rad + '"/><text x="' + cx.toFixed(1) + '" y="' + (cy + 3.5) + '" text-anchor="middle">' + esc(p.n) + '</text>'
        + '<title>' + esc(p.n + '. ' + (p.label || '') + ': ' + dollars(p.price) + ', ' + STATUS[st].toLowerCase() + (p.when ? ' (' + p.when + ')' : '')) + '</title></g>'; }).join('');
    return '<svg class="mk-v ' + cls + '" viewBox="0 0 ' + Wd + ' ' + H + '" width="100%" preserveAspectRatio="xMidYMid meet">' + bands + axis + marks + '</svg>';
    };
    const used = ['sold', 'listed', 'context'].filter(s => pts.some(p => (STATUS[p.status] ? p.status : 'sold') === s));
    const legend = '<p class="mk-legend">' + used.map(s => '<span><i class="mk-key ' + s + '"></i>' + esc(STATUS[s]) + '</span>').join('') + (rs.length ? '<span><i class="mk-key range"></i>' + (old ? (rs.length > 1 ? 'My ranges, shaded' : 'My range, shaded') : rs.length > 1 ? 'The ranges' : 'The range') + '</span>' : '') + '</p>';
    return '<figure class="mk-fig mk-dots" role="img" aria-label="Each comparable\'s price as a numbered dot' + (rs.length ? (old ? ', with my range shaded' : rs.length > 1 ? ', with the ranges shaded' : ', with the range shaded') : '') + '">'
      + draw(W, 'n') + draw(760, 'w') + legend
      + table(['No.', 'Comparable', 'Price', 'Status'], pts.map(p => [String(p.n), p.label || '', dollars(p.price), STATUS[STATUS[p.status] ? p.status : 'sold']]), o && o.open) + '</figure>';
  }

  /* ───────── price evidence as a scatter (look 4) ───────── */
  // Tim, 30 November 2026 (superseding the 28 November decision that the range stays off this chart): sale price up the side, sale date
  // along the bottom, one dot per shown comparable with the same number as its card, sold and on the market told apart by shape as well
  // as colour (sold a round dot, on the market a square, for context only a diamond), and the appraisal's range shaded across the full
  // width of the chart, labelled "The range" (two or more: each band by its part's name, and "The ranges" in the key). The cherry on top
  // sits within the range: the range is the market evidence, never "my range". No range set: no shading and no label.
  // points: [{ n, price, status: sold|listed|context, label, when, date: 'YYYY-MM-DD' }]; ranges: [{ key, option, low, high }]
  const SHAPE = { sold: 'round dots', listed: 'squares', context: 'diamonds' };
  // o.big: the same chart taller, with more price lines, for the viewer (lightbox-core.js); o.open: its figures table starts open.
  // o (065, appraisal look 11): { listed: 'For sale now' }, the words for a listed home in the key, the table and the descriptions. With
  // no o, every word is as before (a copy sealed at look 10 or below draws exactly as it did).
  // o (089, appraisal look 13): others { rows: [{ price, date, label }], area }: every other home sold in the suburb in the past year, each a
  // small pale dot with no number, behind the numbered ones, the scale widened to hold them all; the figures under the chart stay the
  // comparables' (the pale dots' own are the "Every home sold in" table). o.near: a numbered dot is never moved more than MAX_OFF days from
  // its true date to clear another; it overlaps by up to a third instead (and by more only when no place that near is any clearer).
  const MAX_OFF = 37;
  function scatter(points, ranges, o) {
    const pts = (points || []).filter(p => p && +p.price > 0 && dayMs(p.date) != null), rs = (ranges || []).filter(r => r && +r.low > 0 && +r.high > +r.low);
    if (!pts.length) return '';
    const STATUS = o && o.listed ? Object.assign({}, STATUS_W, { listed: o.listed }) : STATUS_W;
    const stOf = p => STATUS[p.status] ? p.status : 'sold', big = !!(o && o.big);
    const ot = ((o && o.others && o.others.rows) || []).filter(p => p && +p.price > 0 && dayMs(p.date) != null), otWords = 'Every other home sold in ' + ((o && o.others && o.others.area) || 'the suburb') + ' in the past year';
    const vals = pts.concat(ot).map(p => +p.price).concat(...rs.map(r => [+r.low, +r.high]));
    let lo = Math.min(...vals), hi = Math.max(...vals); const pad = Math.max((hi - lo) * 0.1, hi * 0.03); lo = Math.max(0, lo - pad); hi += pad;
    const ds = pts.concat(ot).map(p => dayMs(p.date)); let d0 = Math.min(...ds), d1 = Math.max(...ds);
    const dpad = Math.max((d1 - d0) * 0.06, 20 * 864e5); d0 -= dpad; d1 += dpad;
    const draw = (Wd, cls) => {
      const wide = Wd > 500, L = wide ? 58 : 50, R = Wd - 14, T = 12, H = big ? (wide ? 440 : 420) : wide ? 300 : 236, B = H - 30, rad = wide ? 11 : 10;
      const x = t => L + (t - d0) / (d1 - d0) * (R - L), y = v => B - (v - lo) / (hi - lo) * (B - T);
      // the price lines up the side
      const yt = ticks(lo, hi, big ? 7 : wide ? 5 : 4).filter(v => v >= lo && v <= hi);
      const grid = yt.map(v => '<line class="mk-grid" x1="' + L + '" x2="' + R + '" y1="' + y(v).toFixed(1) + '" y2="' + y(v).toFixed(1) + '"/><text class="mk-tick" x="' + (L - 6) + '" y="' + (y(v) + 4).toFixed(1) + '" text-anchor="end">' + esc(short(v)) + '</text>').join('');
      // the months along the bottom: every 1, 2, 3, 6 or 12 months, so the labels never collide
      const a = new Date(d0), b = new Date(d1), m0 = a.getUTCFullYear() * 12 + a.getUTCMonth() + 1, m1 = b.getUTCFullYear() * 12 + b.getUTCMonth();
      const most = wide ? 7 : 4, step = [1, 2, 3, 6, 12, 24].find(k => Math.floor((m1 - m0) / k) + 1 <= most) || 24, xt = [];
      for (let i = Math.ceil(m0 / step) * step; i <= m1; i += step) xt.push(i);
      const xlab = xt.map(i => { const t = Date.UTC(Math.floor(i / 12), i % 12, 1); return '<line class="mk-axis" x1="' + x(t).toFixed(1) + '" x2="' + x(t).toFixed(1) + '" y1="' + B + '" y2="' + (B + 4) + '"/><text class="mk-tick" x="' + x(t).toFixed(1) + '" y="' + (B + 18) + '" text-anchor="middle">' + esc(MONTHS[i % 12].slice(0, 3) + ' ' + Math.floor(i / 12)) + '</text>'; }).join('');
      const axis = '<line class="mk-axis" x1="' + L + '" x2="' + R + '" y1="' + B + '" y2="' + B + '"/>' + xlab;
      // the range across the full width, labelled inside its top left corner (above it when the band is too thin to hold the words)
      const over = [];   // with pale dots, the range's label is drawn over them, so its words stay clear
      const bands = rs.map((r, i) => { const yt0 = y(+r.high), yb0 = y(+r.low), lab = rs.length > 1 ? (r.option || 'Range ' + (i + 1)) : 'The range';
        const ly = yb0 - yt0 >= 17 ? yt0 + 13 : yt0 - 4, words = '<text class="mk-range-lab" x="' + (L + 6) + '" y="' + ly.toFixed(1) + '">' + esc(lab) + '</text>'; if (ot.length) over.push(words);
        return '<g class="mk-range" data-range="' + esc(r.key || i) + '" data-low="' + esc(r.low) + '" data-high="' + esc(r.high) + '"><rect x="' + L + '" y="' + yt0.toFixed(1) + '" width="' + (R - L) + '" height="' + Math.max(2, yb0 - yt0).toFixed(1) + '"><title>' + esc(lab + ': ' + dollars(r.low) + ' to ' + dollars(r.high)) + '</title></rect>'
          + (ot.length ? '' : words) + '</g>'; }).join('');
      // dots that would sit on top of each other are nudged sideways, never up or down (the price stays exact)
      const placed = [], cap = MAX_OFF * 864e5 / (d1 - d0) * (R - L);
      // look 13: the nearest place to its true date that clears the dots already there, else the nearest that overlaps them by a third at
      // most, else the clearest there is, all within the cap
      const nearest = (x0, cy) => {
        const spots = [0]; for (let s = 1; s <= cap; s++) spots.push(s, -s);
        const xs = spots.map(s => x0 + s).filter(v => v >= L + rad && v <= R - rad), room = v => Math.min(...placed.map(q => Math.max(Math.abs(q.cx - v), Math.abs(q.cy - cy))));
        if (!xs.length || !placed.length) return x0;
        for (const gap of [rad * 2, rad * 4 / 3]) { const v = xs.find(c => room(c) >= gap - 1e-9); if (v != null) return v; }
        return xs.reduce((a, c) => (room(c) > room(a) + 1e-9 ? c : a));
      };
      const pale = ot.length ? '<g class="mk-others">' + ot.map(p => '<circle class="mk-other" cx="' + x(dayMs(p.date)).toFixed(1) + '" cy="' + y(+p.price).toFixed(1) + '" r="' + (wide ? 5 : 4) + '"><title>' + esc((p.label ? p.label + ': ' : '') + dollars(p.price) + ', sold ' + longDate(p.date)) + '</title></circle>').join('') + '</g>' : '';
      const marks = pts.slice().sort((p, q) => dayMs(p.date) - dayMs(q.date) || p.price - q.price).map(p => {
        const cy = y(+p.price), x0 = x(dayMs(p.date)); let cx = x0;
        if (o && o.near) cx = nearest(x0, cy);
        else for (let k = 1; k < 12 && placed.some(o => Math.abs(o.cx - cx) < rad * 2 && Math.abs(o.cy - cy) < rad * 2); k++) cx = Math.max(L + rad, Math.min(R - rad, x0 + (k % 2 ? 1 : -1) * Math.ceil(k / 2) * (rad * 2 + 1)));
        placed.push({ cx, cy }); const st = stOf(p), X = cx.toFixed(1), Y = cy.toFixed(1), s = rad - 1;
        const shape = st === 'listed' ? '<rect class="mk-shape" x="' + (cx - s).toFixed(1) + '" y="' + (cy - s).toFixed(1) + '" width="' + 2 * s + '" height="' + 2 * s + '" rx="2"/>'
          : st === 'context' ? '<path class="mk-shape" d="M' + X + ',' + (cy - rad - 2).toFixed(1) + 'L' + (cx + rad + 2).toFixed(1) + ',' + Y + 'L' + X + ',' + (cy + rad + 2).toFixed(1) + 'L' + (cx - rad - 2).toFixed(1) + ',' + Y + 'Z"/>'
          : '<circle class="mk-shape" cx="' + X + '" cy="' + Y + '" r="' + rad + '"/>';
        return '<g class="mk-dot ' + st + '" data-n="' + esc(p.n) + '" data-price="' + esc(p.price) + '" data-date="' + esc(String(p.date).slice(0, 10)) + '" data-shape="' + (st === 'listed' ? 'square' : st === 'context' ? 'diamond' : 'circle') + '">' + shape
          + '<text x="' + X + '" y="' + (cy + 3.5).toFixed(1) + '" text-anchor="middle">' + esc(p.n) + '</text><title>' + esc(p.n + '. ' + (p.label || '') + ': ' + dollars(p.price) + ', ' + STATUS[st].toLowerCase() + (p.when ? ' (' + p.when + ')' : '')) + '</title></g>'; }).join('');
      return '<svg class="mk-v ' + cls + '" viewBox="0 0 ' + Wd + ' ' + H + '" width="100%" preserveAspectRatio="xMidYMid meet" role="img" aria-label="' + esc(desc) + '">' + bands + grid + axis + pale + over.join('') + marks + '</svg>';
    };
    const used = ['sold', 'listed', 'context'].filter(s => pts.some(p => stOf(p) === s));
    // the words a screen reader gives for the chart
    const desc = 'Price evidence: ' + (pts.length === 1 ? 'one comparable' : pts.length + ' comparables') + ', each placed by its price, up the side, and its date, along the bottom, and numbered as on its card. '
      + used.map((s, i) => { const w = (s === 'sold' ? 'sold homes' : s === 'listed' ? (o && o.listed ? 'homes ' + o.listed.toLowerCase() : 'homes on the market') : 'homes for context only') + ' are ' + SHAPE[s]; return i ? w : w.charAt(0).toUpperCase() + w.slice(1); }).join(', ') + '.'
      + (rs.length === 1 ? ' The range, ' + dollars(rs[0].low) + ' to ' + dollars(rs[0].high) + ', is shaded across the chart.' : rs.length ? ' The ranges are shaded across the chart: ' + rs.map((r, i) => (r.option || 'Range ' + (i + 1)) + ', ' + dollars(r.low) + ' to ' + dollars(r.high)).join('; ') + '.' : '')
      + (ot.length ? ' ' + otWords + ', ' + (ot.length === 1 ? 'one sale, is a small pale dot' : ot.length + ' sales, is a small pale dot each') + ', listed in the table of every home sold.' : '');
    const legend = '<p class="mk-legend">' + used.map(s => '<span><i class="mk-key ' + s + ' mk-shape-key"></i>' + esc(STATUS[s]) + '</span>').join('') + (ot.length ? '<span><i class="mk-key other"></i>' + esc(otWords) + '</span>' : '') + (rs.length ? '<span><i class="mk-key range"></i>' + (rs.length > 1 ? 'The ranges' : 'The range') + '</span>' : '') + '</p>';
    return '<figure class="mk-fig mk-dots mk-scatter">' + draw(W, 'n') + draw(760, 'w') + legend
      + (ot.length ? '<p class="apv-note mk-tip no-print" role="status">Tap a pale dot to see that sale.</p>' : '')
      + table(['No.', 'Comparable', 'Price', 'Date', 'Status'], pts.slice().sort((p, q) => (+p.n || 0) - (+q.n || 0)).map(p => [String(p.n), p.label || '', dollars(p.price), p.when || longDate(p.date), STATUS[stOf(p)]]), o && o.open) + '</figure>';
  }

  /* ───────── the market report ───────── */
  function pickArea(months, prefer) {
    const areas = {}; (months || []).forEach(m => { if (m && m.area) areas[m.area] = (areas[m.area] || 0) + 1; });
    const names = Object.keys(areas), low = s => String(s || '').trim().toLowerCase();
    return names.find(a => prefer && low(a) === low(prefer)) || names.find(a => low(a) === 'dunedin') || names.find(a => low(a) === 'dunedin city')
      || names.sort((a, b) => areas[b] - areas[a] || (a < b ? -1 : 1))[0] || '';
  }
  // the latest twelve calendar months of an area (or fewer, from its first month), oldest first. A month with no figures stays in
  // its place as { month, missing: true }, so the charts draw it as a gap rather than squeezing the months either side together.
  const mIndex = d => { const x = ym(d); return x ? x.y * 12 + x.m - 1 : null; };
  const mOf = i => Math.floor(i / 12) + '-' + String(i % 12 + 1).padStart(2, '0') + '-01';
  function lastYear(months, area) {
    const rows = (months || []).filter(m => m && m.area === area && ym(m.month)); if (!rows.length) return [];
    const by = {}; rows.forEach(m => { by[mIndex(m.month)] = m; });
    const idx = Object.keys(by).map(Number), hi = Math.max(...idx), lo = Math.max(Math.min(...idx), hi - 11), out = [];
    for (let i = lo; i <= hi; i++) out.push(by[i] || { area, month: mOf(i), missing: true });
    return out;
  }
  // consecutive runs of points (a gap ends a run), for lines and bands that break where a month is missing
  const runs = pts => pts.reduce((a, p) => { const r = a[a.length - 1]; if (r && p.i === r[r.length - 1].i + 1) r.push(p); else a.push([p]); return a; }, []);
  // the x positions for n months, and which months get a label (every one, or every second or third so they never collide)
  const xs = n => { const L = 56, R = W - 16, step = n > 1 ? (R - L) / (n - 1) : 0; return i => n > 1 ? L + i * step : (L + R) / 2; };
  const every = n => n > 8 ? 3 : n > 5 ? 2 : 1;
  function yAxis(lo, hi, y, fmt) { return ticks(lo, hi, 3).filter(v => v >= lo && v <= hi).map(v => '<line class="mk-grid" x1="44" x2="' + (W - 8) + '" y1="' + y(v).toFixed(1) + '" y2="' + y(v).toFixed(1) + '"/><text class="mk-tick" x="40" y="' + (y(v) + 4).toFixed(1) + '" text-anchor="end">' + esc(fmt(v)) + '</text>').join(''); }
  function xLabels(ms, X, yb) { const k = every(ms.length); return ms.map((m, i) => (i % k === (ms.length - 1) % k) ? '<text class="mk-tick" x="' + X(i).toFixed(1) + '" y="' + yb + '" text-anchor="middle">' + esc(monthShort(m.month)) + '</text>' : '').join(''); }
  // what the small charts and their full-size drawings (full) share: the key, the figures tables, the bar charts' titles and units
  const MEDIAN_KEY = '<p class="mk-legend"><span><i class="mk-key line"></i>Median</span><span><i class="mk-key spread"></i>Middle half of sales</span></p>';
  const medianTable = (ms, open) => table(['Month', 'Median', 'Lower end', 'Upper end'], ms.map(m => m.missing ? [monthName(m.month), 'No figures', '', ''] : [monthName(m.month), m.median ? dollars(m.median) : '', m.lower_quartile ? dollars(m.lower_quartile) : '', m.upper_quartile ? dollars(m.upper_quartile) : '']), open);
  const barTable = (ms, key, o, open) => table(['Month', o.title], ms.map(m => [monthName(m.month), m.missing ? 'No figures' : m[key] != null ? o.fmt(m[key]) : '']), open);
  const BARS = { days_to_sell: { title: 'Days to sell', fmt: v => Math.round(v) + ' days' }, sales: { title: 'Homes sold each month', fmt: v => Math.round(v) + ' sold' } };
  function medianChart(ms, ranges) {
    const pts = ms.map((m, i) => ({ i, m })).filter(o => +o.m.median > 0); if (pts.length < 2) return '';
    const H = 190, T = 14, B = H - 30, X = xs(ms.length);
    // the vendor's range as two dashed lines, as in the sample (one range only: with several parts the chart would say nothing clear)
    const rg = (ranges || []).filter(r => r && +r.low > 0 && +r.high > +r.low), ref = rg.length === 1 ? rg[0] : null;
    const vals = pts.flatMap(o => [+o.m.median, +o.m.lower_quartile || +o.m.median, +o.m.upper_quartile || +o.m.median]).concat(ref ? [+ref.low, +ref.high] : []);
    let lo = Math.min(...vals), hi = Math.max(...vals); const pad = (hi - lo) * 0.12 || hi * 0.05; lo = Math.max(0, lo - pad); hi += pad;
    const y = v => B - (v - lo) / (hi - lo) * (B - T);
    const spread = pts.filter(o => +o.m.lower_quartile > 0 && +o.m.upper_quartile > 0);
    const band = runs(spread).filter(r => r.length >= 2).map(r => '<path class="mk-spread" d="M' + r.map(o => X(o.i).toFixed(1) + ',' + y(+o.m.upper_quartile).toFixed(1)).join('L') + 'L' + r.slice().reverse().map(o => X(o.i).toFixed(1) + ',' + y(+o.m.lower_quartile).toFixed(1)).join('L') + 'Z"><title>The middle half of sales each month (the lower to the upper end)</title></path>').join('');
    const line = runs(pts).filter(r => r.length >= 2).map(r => '<path class="mk-line" d="M' + r.map(o => X(o.i).toFixed(1) + ',' + y(+o.m.median).toFixed(1)).join('L') + '"/>').join('');
    const marks = pts.map(o => '<circle class="mk-pt" cx="' + X(o.i).toFixed(1) + '" cy="' + y(+o.m.median).toFixed(1) + '" r="4"><title>' + esc(monthName(o.m.month) + ': median ' + dollars(o.m.median) + (spread.includes(o) ? ', middle half ' + dollars(o.m.lower_quartile) + ' to ' + dollars(o.m.upper_quartile) : '')) + '</title></circle>').join('');
    const last = pts[pts.length - 1];
    const lab = '<text class="mk-val" x="' + Math.min(W - 12, X(last.i)).toFixed(1) + '" y="' + (y(+last.m.median) - 10).toFixed(1) + '" text-anchor="end">' + esc(short(last.m.median)) + '</text>';
    const refs = ref ? [+ref.low, +ref.high].map(v => '<line class="mk-ref" x1="44" x2="' + (W - 8) + '" y1="' + y(v).toFixed(1) + '" y2="' + y(v).toFixed(1) + '"><title>' + esc('My range: ' + dollars(ref.low) + ' to ' + dollars(ref.high)) + '</title></line>').join('')
      + '<text class="mk-ref-lab" x="' + (W - 8) + '" y="' + (y(+ref.high) - 5).toFixed(1) + '" text-anchor="end">My range</text>' : '';
    const legend = ref ? MEDIAN_KEY.replace('</p>', '<span><i class="mk-key ref"></i>My range</span></p>') : MEDIAN_KEY;
    return '<figure class="mk-fig" data-chart="median"><figcaption><strong>Median sale price, and the spread around it</strong><span>The line is the median each month; the shading is the middle half of sales (the spread).</span></figcaption>'
      + '<svg viewBox="0 0 ' + W + ' ' + H + '" width="100%" role="img" aria-label="Median sale price by month, with the spread shaded">' + yAxis(lo, hi, y, short) + band + refs + line + marks + lab + xLabels(ms, X, H - 10) + '</svg>' + legend
      + medianTable(ms) + '</figure>';
  }
  function barChart(ms, key, o) {
    const pts = ms.map((m, i) => ({ i, m, v: m[key] })).filter(p => !p.m.missing && p.v != null && isFinite(+p.v)); if (pts.length < 2) return '';
    const H = 170, T = 16, B = H - 30, X = xs(ms.length), hi = Math.max(1, ...pts.map(p => +p.v)) * 1.12, y = v => B - v / hi * (B - T);
    const bw = Math.max(6, Math.min(22, (W - 60) / ms.length - 4));
    const bars = pts.map((p, j) => bar(+(X(p.i) - bw / 2).toFixed(1), +y(+p.v).toFixed(1), bw, +(B - y(+p.v)).toFixed(1), 'mk-bar' + (j === pts.length - 1 ? ' last' : ''), monthName(p.m.month) + ': ' + o.fmt(p.v))).join('');
    const last = pts[pts.length - 1];
    const lab = '<text class="mk-val" x="' + X(last.i).toFixed(1) + '" y="' + (y(+last.v) - 5).toFixed(1) + '" text-anchor="middle">' + esc(o.fmt(last.v)) + '</text>';
    return '<figure class="mk-fig" data-chart="' + esc(key) + '"><figcaption><strong>' + esc(o.title) + '</strong><span>' + esc(o.sub) + '</span></figcaption>'
      + '<svg viewBox="0 0 ' + W + ' ' + H + '" width="100%" role="img" aria-label="' + esc(o.title) + ' by month">' + yAxis(0, hi, y, v => String(Math.round(v))) + '<line class="mk-axis" x1="44" x2="' + (W - 8) + '" y1="' + B + '" y2="' + B + '"/>' + bars + lab + xLabels(ms, X, H - 10) + '</svg>'
      + barTable(ms, key, o) + '</figure>';
  }
  // price bands: how many homes sold in each band, latest month with bands; the bands the vendor's range touches are marked
  function bandsChart(m, ranges, open) {
    const bs = ((m && m.bands) || []).filter(b => b && isFinite(+b.count)); if (!bs.length) return '';
    const rs = (ranges || []).filter(r => r && +r.low > 0 && +r.high > +r.low), peak = Math.max(1, ...bs.map(b => +b.count));
    const lo = b => +b.from > 0, hi = b => b.to != null && +b.to > 0;
    const label = b => lo(b) && hi(b) ? short(b.from) + ' to ' + short(b.to) : hi(b) ? 'Under ' + short(b.to) : lo(b) ? short(b.from) + ' and over' : 'All prices';
    const touches = b => rs.some(r => (!hi(b) || +r.low < +b.to) && (!lo(b) || +r.high > +b.from));
    return '<figure class="mk-fig" data-chart="bands"><figcaption><strong>Where sales landed</strong><span>Homes sold in each price band, ' + esc(monthName(m.month)) + '.' + (rs.length ? ' My range is marked.' : '') + '</span></figcaption>'
      + '<div class="mk-bands">' + bs.map(b => { const on = touches(b); return '<div class="mk-band' + (on ? ' on' : '') + '" title="' + esc(label(b) + ': ' + b.count + ' sold') + '"><span class="mk-band-lab">' + esc(label(b)) + '</span><span class="mk-band-bar"><i style="width:' + Math.max(2, Math.round(+b.count / peak * 100)) + '%"></i></span><span class="mk-band-n">' + esc(b.count) + (on ? ' <em>My range</em>' : '') + '</span></div>'; }).join('') + '</div>'
      + table(rs.length ? ['Price band', 'Homes sold', 'My range'] : ['Price band', 'Homes sold'], bs.map(b => rs.length ? [label(b), String(b.count), touches(b) ? 'Yes' : ''] : [label(b), String(b.count)]), open) + '</figure>';
  }
  /* ───────── the report's charts at full size (the viewer, December 2026) ───────── */
  // Drawn twice, as the price evidence is: a tall narrow drawing for a phone and a wide one for a bigger screen (CSS shows one), so the
  // words keep their size. The median runs from $0 to at least $1.5M, higher only when a month's upper end (or median) passes it, and
  // the wide drawing labels every month and every figure. The small charts on the page stay close-up, exactly as they were.
  function full(key, months, o) {
    o = o || {}; const ms = lastYear(months, pickArea(months, o.area)); if (!ms.length) return '';
    if (key === 'bands') { const m = ms.slice().reverse().find(x => (x.bands || []).length); return m ? bandsChart(m, [], o.open) : ''; }
    const med = key === 'median', bars = med ? null : BARS[key]; if (!med && !bars) return '';
    const val = m => m.missing || m[key] == null || !isFinite(+m[key]) || (med && !(+m[key] > 0)) ? null : +m[key];
    const pts = ms.map((m, i) => ({ i, m, v: val(m) })).filter(p => p.v != null); if (pts.length < 2) return '';
    const spread = med ? pts.filter(p => +p.m.lower_quartile > 0 && +p.m.upper_quartile > 0) : [];
    const top = med ? Math.max(1500000, Math.ceil(Math.max(...pts.map(p => Math.max(p.v, +p.m.upper_quartile || 0))) / 250000) * 250000) : Math.max(1, ...pts.map(p => p.v)) * 1.12;
    const step = top > 3000000 ? 500000 : 250000, tk = med ? Array.from({ length: Math.floor(top / step) + 1 }, (_, i) => i * step) : ticks(0, top, 5).filter(v => v <= top);
    const fmt = med ? v => (v ? short(v) : '$0') : v => String(Math.round(v)), n = ms.length;
    const draw = (Wd, Ht, L, cls) => {
      const wide = cls === 'w', R = Wd - 12, T = 20, B = Ht - 34, y = v => B - v / top * (B - T), slot = (R - L) / n, X = i => L + slot * (i + 0.5), last = pts[pts.length - 1];
      const grid = tk.map(v => '<line class="mk-grid" x1="' + L + '" x2="' + R + '" y1="' + y(v).toFixed(1) + '" y2="' + y(v).toFixed(1) + '"/><text class="mk-tick" x="' + (L - 7) + '" y="' + (y(v) + 4).toFixed(1) + '" text-anchor="end">' + esc(fmt(v)) + '</text>').join('');
      // every month on the wide drawing (the year under the first and each January); every second one, counted from the latest, on a phone
      const labs = ms.map((m, i) => (wide || i % 2 === (n - 1) % 2) ? '<text class="mk-tick mk-month" x="' + X(i).toFixed(1) + '" y="' + (B + 18) + '" text-anchor="middle">' + esc(monthShort(m.month)) + '</text>'
        + (wide && (i === 0 || ym(m.month).m === 1) ? '<text class="mk-tick" x="' + X(i).toFixed(1) + '" y="' + (B + 32) + '" text-anchor="middle">' + ym(m.month).y + '</text>' : '') : '').join('');
      const at = (p, k) => X(p.i).toFixed(1) + ',' + y(k ? +p.m[k] : p.v).toFixed(1);
      let g;
      if (med) {
        g = runs(spread).filter(r => r.length >= 2).map(r => '<path class="mk-spread" d="M' + r.map(p => at(p, 'upper_quartile')).join('L') + 'L' + r.slice().reverse().map(p => at(p, 'lower_quartile')).join('L') + 'Z"><title>The middle half of sales each month (the lower to the upper end)</title></path>').join('')
          + runs(pts).filter(r => r.length >= 2).map(r => '<path class="mk-line" d="M' + r.map(p => at(p)).join('L') + '"/>').join('')
          + pts.map(p => '<circle class="mk-pt" cx="' + X(p.i).toFixed(1) + '" cy="' + y(p.v).toFixed(1) + '" r="' + (wide ? 5 : 4) + '"><title>' + esc(monthName(p.m.month) + ': median ' + dollars(p.v) + (spread.includes(p) ? ', middle half ' + dollars(p.m.lower_quartile) + ' to ' + dollars(p.m.upper_quartile) : '')) + '</title></circle>').join('');
      } else { const bw = +(slot * (wide ? 0.62 : 0.68)).toFixed(1); g = pts.map(p => bar(+(X(p.i) - bw / 2).toFixed(1), +y(p.v).toFixed(1), bw, +(B - y(p.v)).toFixed(1), 'mk-bar' + (p === last ? ' last' : ''), monthName(p.m.month) + ': ' + bars.fmt(p.v))).join(''); }
      const vals = pts.filter(p => wide || p === last).map(p => '<text class="mk-val" x="' + (wide ? X(p.i) : Math.min(R, X(p.i) + slot / 2)).toFixed(1) + '" y="' + (y(p.v) - (med ? 11 : 6)).toFixed(1) + '" text-anchor="' + (wide ? 'middle' : 'end') + '">' + esc(med ? short(p.v) : wide ? String(Math.round(p.v)) : bars.fmt(p.v)) + '</text>').join('');
      const words = med ? 'Median sale price by month, with the middle half of sales shaded, on a price scale from $0 to ' + short(top) : bars.title + ' by month';
      return '<svg class="mk-v ' + cls + '" viewBox="0 0 ' + Wd + ' ' + Ht + '" width="100%" preserveAspectRatio="xMidYMid meet" role="img" aria-label="' + esc(words) + '">' + grid + '<line class="mk-axis" x1="' + L + '" x2="' + R + '" y1="' + B + '" y2="' + B + '"/>' + g + vals + labs + '</svg>';
    };
    return '<figure class="mk-fig mk-big" data-chart="' + esc(key) + '">' + draw(360, 430, med ? 50 : 34, 'n') + draw(900, 470, med ? 62 : 44, 'w') + (med ? MEDIAN_KEY : '') + (med ? medianTable(ms, o.open) : barTable(ms, key, bars, o.open)) + '</figure>';
  }
  // months: rows of market_months; ranges: the appraisal's fields.ranges; o: { area, title }
  const SOURCES = { reinz: 'REINZ', other: 'other published figures' };
  // 064: the middle half of sales and the price bands may be worked out from the Sales library (the reader market_report_months marks
  // such a month spread_from / bands_from 'library'); the source line then says so, after its own sentence. Only what is drawn counts:
  // the bands are drawn from one month (withBands). A month with no mark (every copy sent before 064) adds nothing, so it draws as before.
  // The library holds more home sales than the published monthly totals (about a fifth more over a year on live, 16 December 2026), so
  // the bands add up to more homes than the "Homes sold" figure beside them: the sentence says so plainly (the review of 6ca24e4).
  function libNote(ms, withBands, area) {
    const fromLib = ms.some(m => m && m.spread_from === 'library'), bandsLib = !!(withBands && withBands.bands_from === 'library');
    // "keeps on file", not "own record": the library is Tim's copy of recorded sales, not only homes he sold (the second review)
    const rec = 'the ' + area + ' home sales McGuire Real Estate keeps on file.';
    const more = ' That list usually holds more sales than the monthly totals above, so the price bands can add up to more homes than the "Homes sold" figure.';
    if (fromLib && bandsLib) return esc(' The middle half of sales and the price bands are worked out from ' + rec + more);
    if (fromLib) return esc(' The middle half of sales is worked out from ' + rec);
    if (bandsLib) return esc(' The price bands are worked out from ' + rec + more);
    return '';
  }
  function report(months, ranges, o) {
    o = o || {}; const area = pickArea(months, o.area), ms = lastYear(months, area); if (!ms.length) return '';
    const latest = ms[ms.length - 1], withBands = ms.slice().reverse().find(m => (m.bands || []).length);
    const got = ms.map(m => m.gathered_at).filter(Boolean).sort().pop();
    // the source line follows the figures' own source (market_months.source)
    const srcs = Array.from(new Set(ms.filter(m => !m.missing).map(m => SOURCES[m.source] || SOURCES.other)));
    const lede = latest.median ? 'In ' + monthName(latest.month) + ' the median sale price in ' + area + ' was ' + dollars(latest.median)
      + (latest.sales != null ? ', from ' + latest.sales + ' sales' : '') + (latest.days_to_sell != null ? ', and homes took ' + latest.days_to_sell + ' days to sell at the median' : '') + '.' : '';
    const charts = medianChart(ms, ranges)
      + barChart(ms, 'days_to_sell', Object.assign({ sub: 'The median number of days from listing to sale.' }, BARS.days_to_sell))
      + barChart(ms, 'sales', Object.assign({ sub: 'How many homes sold in ' + area + '.' }, BARS.sales))
      + (withBands ? bandsChart(withBands, ranges) : '');
    if (!lede && !charts) return '';   // no figure to show: no report at all, not an empty one (Tim, 28 November 2026)
    // the sample's row of tiles: the latest month's figures, each only when it is there (the sample's year-on-year lines need two
    // years of months, which the report doesn't chart yet, so they are left out)
    const lastWith = k => ms.slice().reverse().find(m => !m.missing && m[k] != null && isFinite(+m[k]) && +m[k] > 0);
    const tl = [['median', 'Median sale price', m => dollars(m.median)], ['days_to_sell', 'Median days to sell', m => String(Math.round(m.days_to_sell))], ['sales', 'Homes sold', m => Math.round(m.sales).toLocaleString('en-NZ')]]
      .map(([k, label, fmt]) => { const m = lastWith(k); return m ? [label, fmt(m), monthName(m.month)] : null; }).filter(Boolean);
    const q = ms.slice().reverse().find(m => !m.missing && +m.lower_quartile > 0 && +m.upper_quartile > +m.lower_quartile);
    if (q) tl.push(['Middle half of sales', short(q.lower_quartile) + ' to ' + short(q.upper_quartile), monthName(q.month)]);
    const tiles = tl.length ? '<div class="mk-tiles">' + tl.map(([k, v, s]) => '<div class="mk-tile"><div class="k">' + esc(k) + '</div><div class="v">' + esc(v) + '</div><div class="s">' + esc(s) + '</div></div>').join('') + '</div>' : '';
    return '<div class="mk-report" data-area="' + esc(area) + '">' + (lede ? '<p class="mk-lede">' + esc(lede) + '</p>' : '') + tiles
      + '<div class="mk-grid">' + charts + '</div>'
      + '<p class="apv-note mk-src">Source: ' + esc(srcs.join(' and ')) + ', figures to ' + esc(monthName(latest.month)) + (got ? ', gathered ' + esc(longDate(got)) : '') + '.' + libNote(ms, withBands, area) + '</p></div>';
  }
  // </appraisal only>
  /* ───────── a year of sales (068, the Dunedin Sales Report) ───────── */
  // rows: [{ id, price, date ('YYYY-MM-DD'), label, on }]: every sale in an area over a year, price up the side and date along the
  // bottom; the chosen sales (on) in the accent, the rest quiet. o: { from, to } the window's first and last days; o.shade: { from }
  // shades from that day to the end (the latest sales), or { lo, hi } shades that price band. The scale runs from the 3rd to the 97th
  // percentile of prices, so one very dear sale doesn't squash the rest: a sale beyond it sits on the edge and says so in its title.
  // Each dot is a focusable mark with data-id, for the page to show the sale on a tap.
  function yearSales(rows, o) {
    o = o || {};
    const pts = (rows || []).filter(p => p && +p.price > 0 && dayMs(p.date) != null);
    if (!pts.length) return '';
    const ps = pts.map(p => +p.price).sort((a, b) => a - b), q = f => ps[Math.min(ps.length - 1, Math.max(0, Math.round(f * (ps.length - 1))))];
    let lo = q(0.03), hi = q(0.97); if (hi <= lo) { lo = lo * 0.9; hi = hi * 1.1 || 1; }
    const pad = (hi - lo) * 0.06; lo = Math.max(0, lo - pad); hi += pad;
    const d0 = dayMs(o.from) ?? Math.min(...pts.map(p => dayMs(p.date))), d1 = (dayMs(o.to) ?? Math.max(...pts.map(p => dayMs(p.date)))) + 864e5;
    const sh = o.shade || null;
    const draw = (Wd, cls) => {
      const wide = Wd > 500, L = wide ? 58 : 46, R = Wd - 10, T = 10, H = wide ? 330 : 260, B = H - 28, rad = wide ? 5 : 4;
      const x = t => L + (t - d0) / (d1 - d0) * (R - L), y = v => B - (Math.max(lo, Math.min(hi, v)) - lo) / (hi - lo) * (B - T);
      let g = '';
      if (sh && dayMs(sh.from) != null) { const xs = Math.max(L, x(dayMs(sh.from))); g += '<rect class="mk-shade" x="' + xs.toFixed(1) + '" y="' + T + '" width="' + Math.max(0, R - xs).toFixed(1) + '" height="' + (B - T) + '"/>'; }
      else if (sh && sh.lo != null) { const ya = y(Math.min(hi, +sh.hi || hi)), yb = y(Math.max(lo, +sh.lo || 0)); g += '<rect class="mk-shade" x="' + L + '" y="' + ya.toFixed(1) + '" width="' + (R - L) + '" height="' + Math.max(2, yb - ya).toFixed(1) + '"/>'; }
      g += ticks(lo, hi, wide ? 6 : 4).filter(v => v >= lo && v <= hi).map(v => '<line class="mk-grid" x1="' + L + '" x2="' + R + '" y1="' + y(v).toFixed(1) + '" y2="' + y(v).toFixed(1) + '"/><text class="mk-tick" x="' + (L - 6) + '" y="' + (y(v) + 4).toFixed(1) + '" text-anchor="end">' + esc(short(v)) + '</text>').join('');
      // a label at each month's start, every second month on a phone
      const a = new Date(d0); let i = 0;
      for (let t = Date.UTC(a.getUTCFullYear(), a.getUTCMonth() + 1, 1); t < d1; t = Date.UTC(new Date(t).getUTCFullYear(), new Date(t).getUTCMonth() + 1, 1), i++) {
        if (!wide && i % 2) continue; const xx = x(t); if (xx > R - 14) continue;
        g += '<line class="mk-axis" x1="' + xx.toFixed(1) + '" x2="' + xx.toFixed(1) + '" y1="' + B + '" y2="' + (B + 4) + '"/><text class="mk-tick" x="' + xx.toFixed(1) + '" y="' + (B + 18) + '" text-anchor="middle">' + esc(MONTHS[new Date(t).getUTCMonth()].slice(0, 3)) + '</text>';
      }
      g += '<line class="mk-axis" x1="' + L + '" x2="' + R + '" y1="' + B + '" y2="' + B + '"/>';
      // the chosen sales last, so they sit on top
      g += pts.slice().sort((p, q2) => (!!p.on - !!q2.on) || dayMs(p.date) - dayMs(q2.date)).map(p => {
        const v = +p.price, edge = v > hi ? ' (above the top of the chart)' : v < lo ? ' (below the bottom of the chart)' : '';
        return '<circle class="mk-sale' + (p.on ? ' on' : '') + '" data-id="' + esc(p.id) + '" tabindex="0" cx="' + x(dayMs(p.date)).toFixed(1) + '" cy="' + y(v).toFixed(1) + '" r="' + (p.on ? rad + 1.5 : rad) + '"><title>'
          + esc((p.label ? p.label + ': ' : '') + dollars(v) + ', ' + longDate(p.date) + edge) + '</title></circle>'; }).join('');
      return '<svg class="mk-v ' + cls + '" viewBox="0 0 ' + Wd + ' ' + H + '" width="100%" preserveAspectRatio="xMidYMid meet" role="img" aria-label="' + esc(desc) + '">' + g + '</svg>';
    };
    const n = pts.length, on = pts.filter(p => p.on).length;
    const desc = 'Every sale over the year: ' + (n === 1 ? 'one sale' : n + ' sales') + ', each placed by its price, up the side, and its date, along the bottom. '
      + (on ? (on === 1 ? 'One is' : on + ' are') + ' picked out in colour' + (o.onWords ? ': ' + o.onWords : '') + '.' : '');
    const legend = '<p class="mk-legend"><span><i class="mk-key on"></i>' + esc(o.onWords || 'Picked out') + '</span><span><i class="mk-key dot"></i>' + esc(o.restWords || 'Every other sale') + '</span><span>Tap a dot for the sale</span></p>';
    return '<figure class="mk-fig mk-dots mk-year">' + draw(W, 'n') + draw(760, 'w') + legend + '</figure>';
  }
  window.MKT = { ticks, short, monthName, longDate, yearSales };
  // <appraisal only>
  Object.assign(window.MKT, { dots, scatter, SHAPE, report, full, pickArea, lastYear, STATUS, SOURCES });
  // </appraisal only>
})();
