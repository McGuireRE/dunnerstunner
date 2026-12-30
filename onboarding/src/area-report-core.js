// The area report itself (086, onboarding/AREA-REPORTS-PLAN.md): one shared drawing of a sealed copy, used by the public page
// (area-report/index.html) and by Tim's preview in the portal, so what he checks is what they see. It draws only what the copy holds
// (area_report_build in migration 086 names every field) and never reads anything else. The look is Tim's own area report template.
//
//   AREA.css                    its styles, all under .arp; the colours, fonts, photo viewer and chart styles are the page's own
//   AREA.html(content, o)       the whole report. o: { header: {video, still, credit}, logos: {light, dark}, pub: the site-public address }
//   AREA.wire(root, content, o) the chart's buttons and dots, the header's pause button, and the photos. o.photos(tiles) gives
//                               { tile: [addresses] } for up to 24 tiles at a time, asked as they come near
(function () {
  'use strict';
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const money = n => '$' + Math.round(Number(n) || 0).toLocaleString('en-NZ');
  const num = n => Number(n).toLocaleString('en-NZ');
  const land = v => v == null ? 'n/a' : +v >= 10000 ? (v / 10000).toFixed(2).replace(/\.?0+$/, '') + ' ha' : num(v) + ' m²';
  const day = (d, o) => { const x = new Date(String(d).slice(0, 10) + 'T12:00:00Z'); return isNaN(x) ? '' : x.toLocaleDateString('en-NZ', Object.assign({ timeZone: 'UTC' }, o || { day: 'numeric', month: 'short', year: 'numeric' })); };
  const long = d => day(d, { day: 'numeric', month: 'long', year: 'numeric' });
  const list = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1];
  const n1 = (n, one, many) => n === 1 ? '1 ' + one : num(n) + ' ' + many;
  const KIND = { acre: 'Home on more than half a hectare', section: 'Bare section', lifestyle: 'Lifestyle block', other: 'Rural or other property' };
  // content.rows, as area_report_build writes them
  const row = (r, i) => ({ i, a: r[0], s: r[1], d: r[2], p: r[3], b: r[4], f: r[5], l: r[6], t: r[7], k: r[8], ph: +r[9] || 0, old: !!r[10] });

  const css = `
.arp { background: var(--bg); color: var(--ink); font: 17px/1.55 var(--body); -webkit-font-smoothing: antialiased; overflow-x: clip; }
.arp *, .arp *::before, .arp *::after { box-sizing: border-box; min-width: 0; }
.arp img { max-width: 100%; }
.arp a { color: var(--accent); }
.arp .ab { padding: clamp(24px, 4vw, 48px) max(16px, 5vw, env(safe-area-inset-right, 0px)) clamp(24px, 4vw, 48px) max(16px, 5vw, env(safe-area-inset-left, 0px)); }
.arp .ab.alt { background: var(--surface); }
.arp .aw { max-width: 1040px; margin: 0 auto; }
.arp h1, .arp h2 { font-family: var(--display); font-weight: 500; text-wrap: balance; color: inherit; }
.arp h1 { font-size: clamp(34px, 6vw, 50px); line-height: 1.06; letter-spacing: -.01em; margin: 0; max-width: 16em; }
.arp h2 { font-size: clamp(26px, 4vw, 32px); line-height: 1.12; margin: 0 0 6px; }
.arp p { margin: 0 0 12px; }
.arp .asm { font-size: 14.5px; color: var(--muted); max-width: 44em; }
.arp .atop { border-bottom: 1px solid var(--line); }
.arp .atop .aw { display: flex; justify-content: space-between; align-items: center; gap: 8px 14px; flex-wrap: wrap; }
.arp .atop.ab { padding-top: 12px; padding-bottom: 12px; }
.arp .abrand { display: flex; align-items: center; gap: 12px; }
.arp .aname { font: 500 23px/1.1 var(--display); letter-spacing: .01em; white-space: nowrap; border-left: 1px solid var(--line); padding: 1px 0 4px 12px; }
@media (max-width: 359px) { .arp .aname { font-size: 19px; } }
.arp .alogo { height: 30px; width: auto; display: block; }
.arp .alogo.dk { display: none; }
@media (prefers-color-scheme: dark) { :root:not([data-theme="light"]) .arp .alogo.lt { display: none; } :root:not([data-theme="light"]) .arp .alogo.dk { display: block; } }
:root[data-theme="dark"] .arp .alogo.lt { display: none; } :root[data-theme="dark"] .arp .alogo.dk { display: block; }
.arp .awho { font-size: 14.5px; color: var(--muted); }
.arp .ahero { position: relative; overflow: hidden; background: #1d2a33; color: #fff; min-height: clamp(300px, 44vw, 480px); display: flex; align-items: flex-end; }
.arp .ahero video, .arp .ahero img { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; max-width: none; }
.arp .ahero::after { content: ""; position: absolute; inset: 0; background: linear-gradient(180deg, rgba(0,0,0,.05) 35%, rgba(0,0,0,.62)); }
.arp .ahero .in { position: relative; z-index: 1; width: 100%; max-width: 1040px; margin: 0 auto; padding: 28px max(16px, 5vw) 26px; box-sizing: content-box; }
.arp .ahero .kick { font-size: 12.5px; letter-spacing: .09em; text-transform: uppercase; font-weight: 600; color: rgba(255,255,255,.88); margin: 0 0 6px; }
.arp .ahero .credit { position: absolute; z-index: 1; right: 10px; top: 8px; font-size: 11.5px; color: rgba(255,255,255,.85); }
.arp .ahero .vbtn { position: absolute; z-index: 2; right: 10px; bottom: 10px; font: inherit; font-size: 12.5px; background: rgba(0,0,0,.45); color: #fff; border: 1px solid rgba(255,255,255,.4); border-radius: 999px; padding: 6px 12px; cursor: pointer; min-height: 36px; }
.arp .atq { margin: 0; max-width: 46em; border-left: 3px solid var(--accent); padding-left: clamp(14px, 2vw, 22px); }
.arp .atq .stars { color: var(--accent); font-size: 17px; letter-spacing: 3px; }
.arp .atq blockquote { margin: 4px 0 10px; padding: 0; border: 0; font-family: var(--display); font-weight: 500; font-size: clamp(21px, 3vw, 28px); line-height: 1.3; text-wrap: pretty; }
.arp .atq figcaption { font-size: 14.5px; color: var(--muted); }
.arp .atq figcaption strong { color: var(--ink); font-weight: 600; }
.arp .alede { font-size: 18.5px; color: var(--muted); max-width: 38em; }
.arp .aact { border: 1px solid var(--line); border-left: 3px solid var(--accent); border-radius: 8px; padding: 12px 14px; max-width: 44em; margin: 16px 0 0; }
.arp .afigs { display: grid; grid-template-columns: repeat(auto-fit, minmax(8.5em, 1fr)); gap: 14px; margin: 22px 0 0; }
.arp .afg { border-top: 2px solid var(--ink); padding-top: 8px; }
.arp .afg .v { font-family: var(--display); font-size: clamp(30px, 4vw, 38px); line-height: 1.05; white-space: nowrap; }
.arp .afg .k { font-size: 14.5px; color: var(--muted); }
.arp .aseg { display: inline-flex; border: 1px solid var(--line); border-radius: 999px; padding: 3px; gap: 2px; margin: 26px 0 10px; flex-wrap: wrap; }
.arp .aseg button { font: 500 14.5px var(--body); color: var(--muted); background: none; border: 0; border-radius: 999px; padding: 7px 14px; cursor: pointer; min-height: 40px; }
.arp .aseg button[aria-pressed="true"] { background: var(--ink); color: var(--bg); }
.arp button:focus-visible, .arp a:focus-visible, .arp summary:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
.arp .achart .mk-sale.oth { fill: var(--bg); fill-opacity: 1; stroke: var(--muted); stroke-width: 2; }
.arp .achart .mk-sale.oth.on { stroke: var(--accent-fill); }
.arp .achart .mk-sale.at { stroke: var(--ink); stroke-width: 3; }
.arp .mk-key.oth { background: var(--bg); border: 2px solid var(--muted); border-radius: 50%; }
.arp .aat { min-height: 1.6em; font-size: 15px; margin: 6px 0 0; }
.arp .atiles { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 250px), 1fr)); gap: 14px; margin-top: 16px; }
.arp .atile { background: var(--bg); border: 1px solid var(--line); border-top: 3px solid var(--accent); border-radius: 10px; overflow: hidden; }
.arp .aph { position: relative; display: block; width: 100%; aspect-ratio: 3 / 2; border: 0; padding: 0; margin: 0; background: var(--line); cursor: pointer; overflow: hidden; }
.arp .aph img { display: block; width: 100%; height: 100%; object-fit: cover; }
.arp .aph span { position: absolute; bottom: 8px; background: rgba(0,0,0,.6); color: #fff; font: 12.5px var(--body); padding: 2px 9px; border-radius: 10px; }
.arp .aph .ct { right: 8px; } .arp .aph .old { left: 8px; }
.arp .aph.none { cursor: default; display: grid; place-items: center; color: var(--muted); font-size: 14.5px; background: var(--surface); }
.arp .atile .in { padding: 14px 16px 16px; }
.arp .atile h3 { font: 600 17px/1.3 var(--body); margin: 0; }
.arp .atile .p { font-family: var(--display); font-size: 32px; line-height: 1.1; margin: 8px 0 2px; }
.arp .atile .kind { display: inline-block; margin-top: 6px; font-size: 12.5px; color: var(--muted); border: 1px solid var(--line); border-radius: 999px; padding: 1px 9px; }
.arp .atile dl { display: grid; grid-template-columns: auto auto auto; gap: 2px 10px; margin: 12px 0 0; font-size: 14.5px; }
.arp .atile dl.two { grid-template-columns: auto auto; }
.arp .atile dt { color: var(--muted); font-weight: 400; }
.arp .atile dd { margin: 0; text-align: right; font-variant-numeric: tabular-nums; white-space: nowrap; }
.arp .atile dd.y, .arp .atile .hd { color: var(--muted); }
.arp .atile .hd { font-size: 12.5px; }
.arp .atile .diff { margin: 10px 0 0; font-size: 14.5px; }
.arp .atwo { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); gap: 28px; align-items: start; }
@media (max-width: 700px) { .arp .atwo { grid-template-columns: minmax(0, 1fr); } }
.arp .ascroll { overflow-x: auto; }
.arp .ascroll table { width: 100%; border-collapse: collapse; font-size: 15.5px; margin: 0; }
.arp .ascroll th, .arp .ascroll td { text-align: left; padding: 8px 10px 8px 0; border: 0; border-bottom: 1px solid var(--line); vertical-align: top; background: none; }
.arp .ascroll th { font-size: 13.5px; color: var(--muted); font-weight: 500; }
.arp .ascroll td.n, .arp .ascroll th.n { text-align: right; white-space: nowrap; font-variant-numeric: tabular-nums; }
.arp .ascroll tr.hl td:first-child { box-shadow: inset 3px 0 0 var(--accent); padding-left: 10px; }
.arp .ascroll tr.oth td { color: var(--muted); }
.arp .ascroll tr.me td { font-weight: 600; }
.arp details summary { cursor: pointer; font-weight: 600; margin: 14px 0 4px; min-height: 32px; }
@media (max-width: 600px) { .arp .ascroll table { font-size: 13.5px; } .arp .ascroll th, .arp .ascroll td { padding: 6px 6px 6px 0; } .arp .hide-s { display: none; } }
.arp .anote { border-left: 3px solid var(--line); padding-left: 14px; }
.arp .ame { width: 84px; height: 84px; border-radius: 50%; object-fit: cover; float: right; margin: 0 0 8px 12px; }
.arp .acta { display: inline-block; margin-top: 4px; padding: 11px 18px; border-radius: 999px; background: var(--accent-fill); color: var(--on-accent); text-decoration: none; font-weight: 600; }
.arp .afoot { font-size: 14.5px; color: var(--muted); }
.arp .afoot.ab { padding-top: 0; }
@media (prefers-reduced-motion: reduce) { .arp *, .arp *::before, .arp *::after { animation: none !important; transition: none !important; } }
@media print { .arp .vbtn, .arp .aseg, .arp .ahero video { display: none !important; } }
`;

  // the words that depend on who it is for
  function words(c) {
    const s = c.subject || {}, A = c.areas || [], main = A[0] || { words: 'Dunedin', name: 'Dunedin' }, seller = c.kind === 'seller';
    const no = /^\s*([0-9]+[A-Za-z]?(?:\/[0-9]+[A-Za-z]?)?)\s/.exec(s.short || '');
    const range = c.range ? money(c.range.low) + ' and ' + money(c.range.high) : '';
    const tol = c.floor_tol, f = +s.floor_m2;
    return {
      main, others: A.slice(1), seller,
      home: seller ? 'your home' + (s.short ? ' at ' + s.short : '') : s.short || '',
      col: seller ? 'Yours' : no ? 'No. ' + no[1] : 'The home',
      than: seller ? 'yours' : no ? 'No. ' + no[1] : 'the home',
      pickedWords: c.choose_by === 'price' ? 'Sold between ' + range : 'Floor area within ' + tol + '% of ' + (s.short || 'the home'),
      pickedShort: c.choose_by === 'price' ? 'sold between ' + range : 'with a floor area within ' + tol + '% of ' + (s.short || 'the home') + '\'s ' + num(f) + ' m²',
      pickedHead: c.choose_by === 'price' ? 'Sales between ' + range : 'Sales of a similar size to ' + (s.short || 'the home'),
      floors: c.choose_by === 'floor' && f ? num(Math.ceil(f * (100 - tol) / 100)) + ' m² to ' + num(Math.floor(f * (100 + tol) / 100)) + ' m²' : '',
    };
  }
  const reach = c => { const t = String(c.phone || '').replace(/[^0-9+]/g, ''), out = [];
    if (t) out.push('call or text me on <a href="tel:' + esc(t) + '"><strong>' + esc(c.phone) + '</strong></a>');
    if (c.email) out.push('email <a href="mailto:' + esc(c.email) + '">' + esc(c.email) + '</a>');
    const j = out.join(' or '); return j ? j.charAt(0).toUpperCase() + j.slice(1) : ''; };
  const areaOf = (c, r) => (c.areas || []).findIndex(a => (a.suburbs || []).some(s => String(s).toLowerCase() === String(r.s || '').toLowerCase()));

  function tile(c, W, r) {
    const s = c.subject || {}, cmp = ['bedrooms', 'floor_m2', 'land_m2'].some(k => s[k] != null), sec = r.k === 'section';
    const ph = r.ph ? '<button class="aph" type="button" data-aph="' + r.i + '" aria-label="Photos of ' + esc(r.a) + '"><span class="ct">' + n1(r.ph, 'photo', 'photos') + '</span>' + (r.old ? '<span class="old">From an earlier listing</span>' : '') + '</button>'
      : '<div class="aph none">No listing photos on record</div>';
    const line = (k, v, y) => '<dt>' + k + '</dt><dd>' + esc(v) + '</dd>' + (cmp ? '<dd class="y">' + esc(y) + '</dd>' : '');
    const m2 = v => v == null ? 'n/a' : num(v) + ' m²';
    const df = (a, b, w) => a == null || b == null ? '' : +a === +b ? 'The same ' + w + ' as ' + W.than : num(Math.round(Math.abs(a - b) * 100) / 100) + ' m² ' + (+a > +b ? 'more ' : 'less ') + w + ' than ' + W.than;
    const diff = [sec ? '' : df(r.f, s.floor_m2, 'floor area'), r.k === 'home' || sec ? df(r.l, s.land_m2, 'land') : ''].filter(Boolean).join(' · ');
    return '<article class="atile" data-tile="' + r.i + '">' + ph + '<div class="in"><h3 translate="no">' + esc(r.a) + '</h3><div class="asm">' + esc(r.s) + ' · sold ' + esc(day(r.d)) + '</div><div class="p">' + money(r.p) + '</div>'
      + '<div class="asm">' + (r.t != null ? 'Sold in ' + n1(r.t, 'day', 'days') : 'Days to sell not recorded') + '</div>' + (KIND[r.k] ? '<div class="kind">' + KIND[r.k] + '</div>' : '')
      + '<dl' + (cmp ? '' : ' class="two"') + '>' + (cmp ? '<dt></dt><dd class="hd">This one</dd><dd class="hd">' + esc(W.col) + '</dd>' : '')
      + (sec ? '' : line('Bedrooms', r.b ?? 'n/a', s.bedrooms ?? 'n/a') + line('Floor', m2(r.f), m2(s.floor_m2))) + line('Land', land(r.l), land(s.land_m2)) + '</dl>' + (diff ? '<p class="diff">' + esc(diff) + '</p>' : '') + '</div></article>';
  }

  function chart(c, only) {
    const W = words(c), on = new Set(c.picked || []), R = (c.rows || []).map(row).filter(r => !only || areaOf(c, r) === 0), oth = new Set(R.filter(r => r.k !== 'home').map(r => String(r.i)));
    const svg = window.MKT.yearSales(R.map(r => ({ id: r.i, price: r.p, date: r.d, label: r.a + ', ' + r.s, on: on.has(r.i) })),
      { from: c.from, to: c.to, shade: c.range ? { lo: c.range.low, hi: c.range.high } : null, onWords: W.pickedWords, restWords: 'Every other home sold' });
    return svg.replace(/class="mk-sale( on)?" data-id="([0-9]+)"/g, (m, x, i) => oth.has(i) ? 'class="mk-sale' + (x || '') + ' oth" data-id="' + i + '"' : m)
      .replace('<span>Tap a dot', () => (oth.size ? '<span><i class="mk-key oth"></i>Sections, lifestyle blocks and homes on more than half a hectare</span>' : '') + '<span>Tap a dot');
  }

  function html(c, o) {
    o = o || {}; const W = words(c), s = c.subject || {}, R = (c.rows || []).map(row), on = new Set(c.picked || []), m = W.main, k = c.contact || {}, h = o.header || null, L = o.logos || {};
    const wide = W.others.length > 0, oWords = list(W.others.map(a => a.words)), name = k.name || 'Tim McGuire', facts = ['bedrooms', 'floor_m2', 'land_m2'].some(x => s[x] != null);
    const top = '<header class="atop ab"><div class="aw"><div class="abrand">' + (L.light ? '<img class="alogo lt" src="' + esc(L.light) + '" alt="McGuire Real Estate"><img class="alogo dk" src="' + esc(L.dark) + '" alt="McGuire Real Estate">' : '<strong>McGuire Real Estate</strong>') + '<span class="aname" translate="no">dunnerstunner report</span></div>'
      + '<div class="awho">' + (c.for ? 'Prepared for <span translate="no">' + esc(c.for) + '</span> · ' : '') + esc(long(c.made_on)) + '</div></div></header>';
    const hero = '<div class="ahero">' + (h && h.video ? (h.still ? '<img src="' + esc(h.still) + '" alt="">' : '') + '<video data-avid src="' + esc(h.video) + '"' + (h.still ? ' poster="' + esc(h.still) + '"' : '') + ' muted loop playsinline preload="metadata" aria-hidden="true"></video><span class="credit">Video: ' + esc(h.credit || 'DunedinNZ') + '</span>' : '')
      + '<div class="in"><p class="kick">Area report · ' + esc(m.name) + '</p><h1>A year of property sales in ' + esc(m.words) + '</h1></div>' + (h && h.video ? '<button class="vbtn" type="button" data-avbtn>Pause video</button>' : '') + '</div>';
    const v = c.review, review = v && v.body ? '<section class="ab" style="padding-bottom:0"><div class="aw"><figure class="atq"><div class="stars" role="img" aria-label="Rated ' + esc(v.rating) + ' out of 5">' + '★'.repeat(Math.max(1, Math.min(5, +v.rating || 5))) + '</div><blockquote translate="no">“' + esc(v.body) + '”</blockquote><figcaption><strong>' + esc(v.reviewer) + '</strong> · Google review'
      + (v.on ? ', ' + esc(day(v.on, { month: 'long', year: 'numeric' })) : '') + '</figcaption></figure></div></section>' : '';
    const lede = 'Every property that sold in ' + m.words + ' over the past year' + (wide ? ', with ' + oWords + ' alongside for context' : '') + '. The ' + (c.choose_by === 'price' ? 'sales between ' + money(c.range.low) + ' and ' + money(c.range.high) : 'homes ' + W.pickedShort) + ' are picked out' + (W.home && facts ? ', each set beside ' + W.home : '') + '.';
    const act = c.own_listing ? '<p class="aact" data-act>I act for the sellers' + (s.short ? ' of ' + esc(s.short) : '') + ', so this report gives facts only. A lawyer, lender or registered valuer can advise you independently.</p>' : '';
    const fig = (x, y) => '<div class="afg"><div class="v">' + x + '</div><div class="k">' + esc(y) + '</div></div>';
    const figs = [fig(num(m.sold), (m.sold === 1 ? 'property' : 'properties') + ' sold in ' + m.words), m.median != null ? fig(money(m.median), 'home median in ' + m.words) : '',
      fig(num((c.picked || []).length), W.pickedShort + (wide ? ', across all of these suburbs' : '')), m.days != null ? fig(n1(m.days, 'day', 'days'), 'median time to sell in ' + m.words) : ''].join('');
    const also = [m.sections ? n1(m.sections, 'bare section', 'bare sections') : '', m.acreage ? n1(m.acreage, 'lifestyle, rural or larger property', 'lifestyle, rural or larger properties') : ''].filter(Boolean);
    const others = (m.median != null ? 'The home median counts the ' + num(m.homes) + ' homes in ' + m.words + ' on residential sections.' : 'Fewer than three homes on residential sections sold in ' + m.words + ', so no median is given.') + (also.length ? ' Also sold there: ' + also.join(' and ') + '.' : '');
    const first = '<section class="ab"><div class="aw"><p class="alede">' + esc(lede) + '</p>' + act + '<div class="afigs">' + figs + '</div><p class="asm" style="margin:12px 0 0">' + esc(others) + '</p>'
      + (wide ? '<div class="aseg" role="group" aria-label="Which sales the chart shows"><button type="button" data-aview="all" aria-pressed="true">' + esc(m.name) + ' and its neighbours</button><button type="button" data-aview="main" aria-pressed="false">' + esc(m.name) + ' only</button></div>' : '')
      + '<div class="achart" data-achart style="margin-top:' + (wide ? 0 : 26) + 'px">' + chart(c, false) + '</div><p class="aat" data-aat role="status"></p></div></section>';
    const T = (c.tiles || []).map(i => R[i]).filter(Boolean);
    const tiles = '<section class="ab alt" data-atiles><div class="aw"><h2>' + esc(W.pickedHead) + '</h2><p class="asm">' + esc(T.length
      ? (c.choose_by === 'price' ? 'Properties that sold for between ' + money(c.range.low) + ' and ' + money(c.range.high) + ' in the past year' : 'Homes with a floor area of ' + W.floors + ' that sold in the past year')
        + (wide ? ', ' + m.name + ' first' : '') + '.' + (facts && W.home ? ' Each is set beside ' + (W.seller ? 'the details on record for ' + (s.short || 'your home') : W.home) + ', so you can see how the size and the land compare.' : '')
        + ' Tap a picture to see the photos from the listing. Bathrooms, garaging, outlook, condition and layout all differ from one home to the next, and sale records don\'t show them.'
      : 'No sale in the past year is set out here. Every sale is in the chart above and the full list below.') + '</p><div class="atiles">' + T.map(r => tile(c, W, r)).join('') + '</div></div></section>';
    const sell = [m.timed >= 3 ? 'Half of the ' + m.words + ' homes with a recorded selling time sold within ' + n1(m.days, 'day', 'days') + ' of being listed, and ' + num(m.quick) + ' of those ' + num(m.timed) + ' sold within three weeks.' : '',
      m.low != null ? 'Homes on residential sections there sold for between ' + money(m.low) + ' and ' + money(m.high) + '.' : ''].filter(Boolean);
    const sub = '<section class="ab"><div class="aw' + (sell.length ? ' atwo' : '') + '">' + (sell.length ? '<div><h2>How ' + esc(m.words) + (m.suburbs && m.suburbs.length > 1 ? ' have' : ' has') + ' been selling</h2>' + sell.map(t => '<p>' + esc(t) + '</p>').join('') + '</div>' : '')
      + '<div><h2>Suburb by suburb</h2><p class="asm">Homes on residential sections only. A median is shown once three or more homes have sold.</p><div class="ascroll"><table data-asub><thead><tr><th>Suburb</th><th class="n">Homes sold</th><th class="n">Median</th><th class="n">Days to sell</th></tr></thead><tbody>'
      + (c.areas || []).map((a, i) => '<tr' + (i ? '' : ' class="me"') + '><td>' + esc(a.name) + '</td><td class="n">' + num(a.homes) + '</td><td class="n">' + (a.median != null ? money(a.median) : 'n/a') + '</td><td class="n">' + (a.days ?? 'n/a') + '</td></tr>').join('') + '</tbody></table></div></div></div></section>';
    const head = '<thead><tr><th>Address</th><th class="n">Sold</th><th class="n">Price</th><th class="n">Floor</th><th class="n hide-s">Land</th><th class="n hide-s">Beds</th><th class="n hide-s">Days</th></tr></thead>';
    const tr = r => '<tr class="' + (on.has(r.i) ? 'hl' : r.k !== 'home' ? 'oth' : '') + '" data-row="' + r.i + '"><td><span translate="no">' + esc(r.a) + '</span><div class="asm">' + esc(r.s) + (KIND[r.k] ? ' · ' + KIND[r.k] : '') + '</div></td><td class="n">' + esc(day(r.d)) + '</td><td class="n">' + money(r.p) + '</td><td class="n">' + (r.f != null ? num(r.f) + ' m²' : 'n/a') + '</td><td class="n hide-s">' + land(r.l) + '</td><td class="n hide-s">' + (r.b ?? 'n/a') + '</td><td class="n hide-s">' + (r.t ?? 'n/a') + '</td></tr>';
    const mine = R.filter(r => areaOf(c, r) === 0), rest = R.filter(r => areaOf(c, r) !== 0);
    const tbl = (t, a, open) => a.length ? '<details' + (open ? ' open' : '') + '><summary>' + esc(t) + ': ' + (a.length === 1 ? '1 sale' : 'all ' + num(a.length) + ' sales') + '</summary><div class="ascroll"><table>' + head + '<tbody>' + a.map(tr).join('') + '</tbody></table></div></details>' : '';
    const all = '<section class="ab alt" data-aall><div class="aw"><h2>Every property sold in the past year</h2><p class="asm">Every sale is here, including bare sections, lifestyle blocks and homes on more than half a hectare, each marked. Those are left out of the home medians above. The sales picked out carry a red edge.</p>'
      + tbl(m.name, mine, true) + tbl(oWords, rest, false) + '</div></section>';
    const ab = k.about || {}, pic = o.pub && /^(profile|about)\/[A-Za-z0-9._-]{1,80}$/.test(String(ab.image_path || k.photo_path || '')) ? o.pub + (ab.image_path || k.photo_path) : '', rc = reach(k);
    const book = W.seller && /^https:\/\//.test(c.booking || '') ? c.booking : '';
    const about = '<section class="ab"><div class="aw atwo"><div class="anote"><h2>About this report</h2><p>This is a snapshot of what has sold, not an appraisal' + (s.short ? ' of ' + esc(s.short) : '') + '. Sale records don\'t show condition, outlook or sun, or the work someone has put into a home.</p>'
      + (W.seller ? '<p>When the time suits you, I\'d be glad to walk through your home with you and put a considered written appraisal in your hands.</p>' : '') + '</div>'
      + '<div class="anote" data-aabout><h2>' + esc(W.seller ? ab.heading || 'A bit about me' : 'Questions?') + '</h2>' + (pic ? '<img class="ame" src="' + esc(pic) + '" alt="' + esc(name) + '" width="84" height="84">' : '')
      + (W.seller ? String(ab.body || '').split(/\n\s*\n/).map(t => t.trim()).filter(Boolean).map(t => '<p>' + esc(t) + '</p>').join('') : '<p>I\'m ' + esc(name) + ', from McGuire Real Estate, an independent Dunedin agency.</p>')
      + (rc ? '<p>' + rc + (book ? ', or book a time with me:' : '.') + '</p>' : '') + (book ? '<p><a class="acta" data-abook href="' + esc(book) + '" target="_blank" rel="noopener noreferrer">Book a chat</a></p>' : '') + '</div></div></section>';
    const foot = '<footer class="afoot ab"><div class="aw">Sale figures from REINZ, as held in McGuire Real Estate\'s records to ' + esc(long(c.to)) + '. Floor and land areas are as recorded at sale or by the council, and some were not recorded. Listing photos are from REINZ records and McGuire Real Estate\'s files.'
      + (h && h.video ? ' Header video: ' + esc(h.credit || 'DunedinNZ') + '.' : '') + ' Prepared' + (c.for ? ' for <span translate="no">' + esc(c.for) + '</span>' : '') + ' by ' + esc(name) + ', McGuire Real Estate Limited' + (k.licence ? ', ' + esc(String(k.licence).replace(/\.$/, '').replace(/^Licensed/, 'licensed')) : '') + '.</div></footer>';
    return top + hero + review + first + tiles + sub + all + about + foot;
  }

  function wire(root, c, o) {
    o = o || {}; const R = (c.rows || []).map(row), q = s => root.querySelector(s);
    const v = q('[data-avid]'), vb = q('[data-avbtn]');
    if (v && vb) {
      const lab = () => { vb.textContent = v.paused ? 'Play video' : 'Pause video'; };
      vb.addEventListener('click', () => { if (v.paused) { const p = v.play(); if (p) p.catch(() => { }); } else v.pause(); });
      v.addEventListener('play', lab); v.addEventListener('pause', lab);
      if (!matchMedia('(prefers-reduced-motion: reduce)').matches) { const p = v.play(); if (p) p.catch(() => { }); }
      lab();
    }
    const at = q('[data-aat]'), ch = q('[data-achart]');
    const show = el => { const r = R[+el.dataset.id]; if (!r) return; ch.querySelectorAll('.mk-sale.at').forEach(x => x.classList.remove('at')); ch.querySelectorAll('.mk-sale[data-id="' + r.i + '"]').forEach(x => x.classList.add('at'));
      at.innerHTML = '<strong translate="no">' + esc(r.a) + '</strong>, ' + esc(r.s) + ': ' + money(r.p) + ', ' + esc(day(r.d)) + (KIND[r.k] ? ', ' + KIND[r.k].toLowerCase() : '') + (r.k === 'section' ? ', ' + land(r.l) : r.f != null ? ', ' + num(r.f) + ' m² floor' : ''); };
    ch.addEventListener('click', e => { const d = e.target.closest && e.target.closest('.mk-sale'); if (d) show(d); });
    ch.addEventListener('focusin', e => { if (e.target.classList && e.target.classList.contains('mk-sale')) show(e.target); });
    root.querySelectorAll('[data-aview]').forEach(b => b.addEventListener('click', () => { root.querySelectorAll('[data-aview]').forEach(x => x.setAttribute('aria-pressed', String(x === b))); ch.innerHTML = chart(c, b.dataset.aview === 'main'); at.textContent = ''; }));
    // the photos: asked for as the tiles come near, up to 24 at a time; a tap opens the shared viewer
    const got = {}, asked = new Set(); let wait = new Set(), timer = null;
    const put = i => { const b = q('[data-aph="' + i + '"]'), u = got[i]; if (!b || !u || !u.length || b.querySelector('img')) return; const im = document.createElement('img'); im.src = u[0]; im.alt = R[i].a + ', the first photo'; im.loading = 'lazy'; im.decoding = 'async'; b.prepend(im); };
    const ask = async () => {
      timer = null; const go = [...wait].slice(0, 24); go.forEach(i => { wait.delete(i); asked.add(i); }); if (wait.size) timer = setTimeout(ask, 50);
      if (!go.length) return;
      let r = null; try { r = await o.photos(go); } catch (_) { r = null; }
      if (!r) { go.forEach(i => asked.delete(i)); return; }   // no answer: asked again on a tap
      go.forEach(i => { got[i] = Array.isArray(r[i]) ? r[i] : []; put(i); });
    };
    const want = i => { if (!o.photos || asked.has(i) || wait.has(i)) return; wait.add(i); if (!timer) timer = setTimeout(ask, 60); };
    const tiles = [...root.querySelectorAll('[data-aph]')];
    if ('IntersectionObserver' in window) { const io = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) { io.unobserve(e.target); want(+e.target.dataset.aph); } }), { rootMargin: '700px 0px' }); tiles.forEach(b => io.observe(b)); } else tiles.forEach(b => want(+b.dataset.aph));
    tiles.forEach(b => b.addEventListener('click', () => { const i = +b.dataset.aph, r = R[i]; if (!got[i]) return want(i); window.LBX.open({ items: got[i].map((src, n) => ({ src, alt: r.a + ', photo ' + (n + 1), caption: r.a + (r.old ? '. From an earlier listing' : '') })), start: 0, label: 'Photos of ' + r.a, opener: b }); }));
  }
  window.AREA = { css, html, wire, words, KIND, money, land };
})();
