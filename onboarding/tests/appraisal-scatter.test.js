// The price evidence as a scatter (Tim, 30 November 2026, superseding the 28 November decision that the range stays off this chart),
// against the mock database, with invented data only. Sale price up the side, sale date along the bottom, one dot per shown comparable
// carrying its card's number; sold a round dot, on the market a square, for context only a diamond; the appraisal's range shaded
// across the full width and labelled "The range" (two ranges: "The ranges" in the key, each band by its part's name); no range, no
// shading. A hidden comparable is never drawn. Send seals look 4 and the copy draws exactly as the live page did, on Tim's look and the
// vendor's page; a copy sealed at look 3 or before keeps its old chart. 390 px, light and dark, no sideways scroll.
// Screenshots: tests/out/appraisal_scatter_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const AV = '11111111-aaaa-4aaa-8aaa-0000000000s1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000s1';
const C1 = '33333333-cccc-4ccc-8ccc-0000000000s1', C2 = '33333333-cccc-4ccc-8ccc-0000000000s2', C3 = '33333333-cccc-4ccc-8ccc-0000000000s3', C4 = '33333333-cccc-4ccc-8ccc-0000000000s0';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const C5 = '33333333-cccc-4ccc-8ccc-0000000000s5', C6 = '33333333-cccc-4ccc-8ccc-0000000000s6';
const HIDDEN = 'RB-HIDDEN 7 Ghost Lane, Rbvale';
const fv = (id, key, value, source) => ({ id, property_id: P1, key, value, display: null, source, source_name: source, source_ref: null, as_of: null, recorded_at: now, recorded_by: 'agent' });
const pr = (key, vid) => ({ property_id: P1, key, value_id: vid, chosen_by: 'tim', chosen_at: now, ticked: false });
const comp = (id, pos, address, price, o) => Object.assign({ id, appraisal_id: AV, position: pos, shown: true, status: 'sold', address, suburb: 'Rbvale', price, sold_on: day(20 + pos), listed_on: null,
  method: 'Private treaty', days_to_sell: 20, bedrooms: 3, bathrooms: 1, floor_m2: 120, land_m2: 640, cv: 520000, agency: 'RB Test Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false,
  private_note: 'TIM-ONLY ' + id, ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const sale = (i, on, price, address) => ({ id: 'MS' + i, suburb: 'Rbvale', sold_on: on, price, address, bedrooms: 3, bathrooms: 1, floor_m2: 110 + i, land_m2: 600 + i, property_type: 'house', days_to_sell: 10 + i, source: 'reinz', source_ref: 'R' + i, gathered_at: now });
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: P1, address: 'RB 4 Scatter Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000s1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  property_rooms: [1, 2, 3, 4].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: 'bedroom', archived_at: null })),
  property_fact_values: [fv('F1', 'pBath', '2', 'tim'), fv('F2', 'pLand', '760', 'council')],
  property_profile: [pr('pBath', 'F1'), pr('pLand', 'F2')],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 4 Scatter Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  // five comparables: two sold, one on the market, one for context only, one hidden (never drawn), and one sold with no date (not on
  // the chart, and said so)
  appraisal_comps: [comp(C1, 1, 'RB 12 Dot Road, Rbvale', 560000, { sold_on: day(120) }),
    comp(C2, 2, 'RB 14 Square Road, Rbvale', 579000, { status: 'listed', sold_on: null, listed_on: day(15), days_to_sell: null }),
    comp(C3, 3, HIDDEN, 999000, { shown: false, sold_on: day(30) }),
    comp(C4, 4, 'RB 9 Diamond Road, Rbvale', 530000, { status: 'context', sold_on: day(200) }),
    comp(C5, 5, 'RB 30 Dot Road, Rbvale', 601000, { sold_on: day(45) }),
    comp(C6, 6, 'RB 2 Nodate Road, Rbvale', 570000, { sold_on: null })],
  appraisal_media: [], storage_objects: {},
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [],
  market_sales: [] });

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `appraisal_scatter_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  // 118: on a sent copy Tim only reads what is in a plan, so those buttons say so and "Build your own" is away (checked in appraisal-before-you-sell.test.js)
  const drawn = p => p.evaluate(() => { const d0 = document.querySelector('#apvDoc'); if (!d0) return ''; const d = d0.cloneNode(true); d.querySelectorAll('[data-plan-box]').forEach(x => { x.innerHTML = ''; }); d.querySelectorAll('.qa-box, [data-fee-line], #apvBuild, #bn-apvBuild').forEach(x => x.remove()); d.querySelectorAll('[data-ways] input').forEach(x => { x.disabled = false; if (!x.getAttribute('style')) x.removeAttribute('style'); }); d.querySelectorAll('[data-plan-build]').forEach(x => { x.hidden = false; if (x.dataset.planBuild !== 'custom') x.textContent = 'PLAN'; }); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  // what the page draws from the comparables, read off the page
  const read = p => p.evaluate(() => { const D = document.querySelector('#apvDoc');
    return { cards: [...D.querySelectorAll('.apv-comp')].map(c => c.dataset.n + ':' + c.querySelector('h3').textContent), nums: [...D.querySelectorAll('.apv-comp .apv-comp-n')].map(x => x.textContent),
      yours: [...D.querySelectorAll('.apv-comp')].map(c => [...c.querySelectorAll('.apv-cmp-tbl tbody tr')].map(r => r.textContent).join('/')),
      chips: [...D.querySelectorAll('.apv-comp .apv-dtag')].map(x => x.textContent), dots: [...D.querySelectorAll('.mk-dots svg.mk-v.n .mk-dot')].map(x => x.dataset.n + '=' + x.dataset.price).sort(),
      figures: [...D.querySelectorAll('.mk-dots .mk-table tbody tr')].map(r => r.textContent), suburbTags: [...D.querySelectorAll('.apv-suburb tbody tr')].filter(r => r.dataset.compN).map(r => r.dataset.compN + ':' + r.children[1].textContent),
      lede: (D.querySelector('.apv-evidence .apv-lede') || {}).textContent || '' }; });


  const shotEl = async (p, sel, n) => { const el = await p.$(sel); if (el) { await el.scrollIntoViewIfNeeded(); await el.screenshot({ path: path.join(__dirname, 'out', `appraisal_scatter_${n}.png`) }); } };
  const setRanges = (p, rs) => edit(p, `d.appraisal_views[0].fields.ranges = ${JSON.stringify(rs)};`);
  // the chart as drawn on the phone (the narrow drawing), read off the page
  const chart = p => p.evaluate(() => { const D = document.querySelector('#apvDoc'), f = D.querySelector('.mk-dots'); if (!f) return null;
    const sv = [...f.querySelectorAll('svg.mk-v')].find(v => getComputedStyle(v).display !== 'none'), axis = sv.querySelector('line.mk-axis');
    const dots = [...sv.querySelectorAll('.mk-dot')].map(g => { const s = g.querySelector('.mk-shape'), bb = s.getBBox();
      return { n: g.dataset.n, price: +g.dataset.price, date: g.dataset.date, st: g.classList[1], shape: g.dataset.shape, tag: s.tagName, cx: bb.x + bb.width / 2, cy: bb.y + bb.height / 2, title: g.querySelector('title').textContent, fill: getComputedStyle(s).fill }; });
    const bands = [...sv.querySelectorAll('.mk-range')].map(g => { const r = g.querySelector('rect'); return { low: +g.dataset.low, high: +g.dataset.high, x: +r.getAttribute('x'), y: +r.getAttribute('y'), w: +r.getAttribute('width'), h: +r.getAttribute('height'), lab: g.querySelector('.mk-range-lab').textContent }; });
    const cards = Object.fromEntries([...D.querySelectorAll('.apv-comp')].map(c => [c.dataset.n, c.querySelector('h3').textContent]));
    const card = f.closest('.apv-card') || f, cs = getComputedStyle(card);
    return { scatter: f.classList.contains('mk-scatter'), cls: sv.getAttribute('class'), aria: sv.getAttribute('aria-label'), role: sv.getAttribute('role'), dots, bands, cards,
      axis: { x1: +axis.getAttribute('x1'), x2: +axis.getAttribute('x2') }, key: [...f.querySelectorAll('.mk-legend span')].map(s => s.textContent),
      figures: [...f.querySelectorAll('.mk-table tbody tr')].map(r => [...r.children].map(td => td.textContent)), head: [...f.querySelectorAll('.mk-table thead th')].map(t => t.textContent),
      note: [...D.querySelectorAll('.apv-evidence .apv-card .apv-note')].map(x => x.textContent).join(' | '), tick: getComputedStyle(sv.querySelector('.mk-tick')).fill, bg: cs.backgroundColor,
      lab: sv.querySelector('.mk-range-lab') ? getComputedStyle(sv.querySelector('.mk-range-lab')).fill : '', ink: getComputedStyle(D).color,
      wide: Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth }; });
  // WCAG contrast of two computed colours
  const contrast = (a, b) => { const L = c => { const m = String(c).match(/[\d.]+/g).slice(0, 3).map(Number).map(v => { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }); return 0.2126 * m[0] + 0.7152 * m[1] + 0.0722 * m[2]; };
    const x = L(a), y = L(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); };
  // the price of a height on the chart, from two dots (the scale is a straight line), to check where the band sits
  const scaleOf = ds => { const [a, b] = ds.slice().sort((p, q) => p.price - q.price); const k = (b.cy - a.cy) / (b.price - a.price); return v => a.cy + (v - a.price) * k; };
  const checkChart = (c, tag, ranges) => {
    expect(c && c.scatter && c.cls === 'mk-v n' && c.role === 'img', tag + ': the scatter, the phone drawing showing: ' + JSON.stringify(c && [c.scatter, c.cls, c.role]));
    expect(c.dots.length === 4 && c.dots.map(d => d.n).sort().join() === '1,2,3,5', tag + ': (look 11: sold and context first, so the home for sale is number 5) one dot per shown comparable with a price and a date (not the hidden one, not the one with no date): ' + JSON.stringify(c.dots.map(d => d.n)));
    expect(c.dots.every(d => c.cards[d.n] && d.title.startsWith(d.n + '. ' + c.cards[d.n] + ':')), tag + ': each dot carries the number of its card: ' + JSON.stringify(c.dots.map(d => [d.n, d.title, c.cards[d.n]])));
    const by = Object.fromEntries(c.dots.map(d => [d.n, d]));
    expect(by[1].st === 'sold' && by[1].tag === 'circle' && by[3].tag === 'circle' && by[5].st === 'listed' && by[5].tag === 'rect' && by[5].shape === 'square' && by[2].st === 'context' && by[2].tag === 'path' && by[2].shape === 'diamond', tag + ': sold round, on the market square, context a diamond: ' + JSON.stringify(c.dots.map(d => [d.n, d.st, d.tag])));
    expect(by[1].fill !== by[5].fill, tag + ': sold and on the market differ in colour as well as shape');
    // price up the side (higher price, higher up) and date along the bottom (later, further right)
    expect(by[3].cy < by[1].cy && by[5].cy < by[1].cy && by[1].cy < by[2].cy, tag + ': price up the side: ' + JSON.stringify(c.dots.map(d => [d.n, d.price, Math.round(d.cy)])));
    expect(by[2].cx < by[1].cx && by[1].cx < by[3].cx && by[3].cx < by[5].cx, tag + ': date along the bottom: ' + JSON.stringify(c.dots.map(d => [d.n, d.date, Math.round(d.cx)])));
    expect(c.figures.length === 4 && c.head.join() === 'No.,Comparable,Price,Date,Status' && c.figures.map(r => r[0] + ':' + r[1]).join('|') === [1, 2, 3, 5].map(n => n + ':' + c.cards[n]).join('|') && !c.figures.some(r => /RB-HIDDEN/.test(r.join())), tag + ': "See the figures" stays underneath, numbered as the cards: ' + JSON.stringify(c.figures));
    expect(/no price or date to show/.test(c.note), tag + ': the one with no date is said to be off the chart: ' + c.note);
    expect(/Sold homes are round dots, homes for context only are diamonds, homes for sale now are squares|Sold homes are round dots, homes for sale now are squares, homes for context only are diamonds/.test(c.aria), tag + ': a screen-reader description: ' + c.aria);
    const y = scaleOf(c.dots);
    if (!ranges.length) { expect(!c.bands.length && !c.key.some(k => /range/i.test(k)) && !/range/i.test(c.aria), tag + ': no range: no shading and no label: ' + JSON.stringify([c.bands, c.key])); return; }
    expect(c.bands.length === ranges.length && c.bands.every((b, i) => b.low === ranges[i].low && b.high === ranges[i].high && Math.abs(b.y - y(b.high)) < 1.5 && Math.abs(b.y + b.h - y(b.low)) < 1.5),
      tag + ': each band from its high to its low, on the same scale as the dots: ' + JSON.stringify(c.bands.map(b => [b.y, b.h, y(b.high), y(b.low)])));
    expect(c.bands.every(b => b.x === c.axis.x1 && Math.abs(b.x + b.w - c.axis.x2) < 0.5), tag + ': shaded across the full width of the chart: ' + JSON.stringify([c.bands.map(b => [b.x, b.w]), c.axis]));
    if (ranges.length === 1) expect(c.bands[0].lab === 'The range' && c.key.includes('The range') && /The range, \$555,000 to \$595,000, is shaded/.test(c.aria), tag + ': labelled "The range": ' + JSON.stringify([c.bands, c.key]));
    else expect(c.key.includes('The ranges') && !c.key.includes('The range') && c.bands.map(b => b.lab).join('|') === ranges.map(r => r.option).join('|') && /The ranges are shaded/.test(c.aria), tag + ': two ranges: "The ranges" in the key, each band by its name: ' + JSON.stringify([c.bands.map(b => b.lab), c.key]));
    expect(!/my range/i.test(c.key.join() + c.aria + c.bands.map(b => b.lab).join()), tag + ': never "my range": the range is the market evidence');
  };

  // ── Tim writes it (one range), and reads his live page, light and dark ──
  const X = await mk(390); const p = X.p;
  await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals'); await wait(p, 600);
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
    const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
    Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800);
  const one = await chart(p); out.one = one; checkChart(one, 'one range, light', [{ low: 555000, high: 595000 }]);
  expect(!one.wide, 'no sideways scroll at 390 px');
  expect(contrast(one.tick, one.bg) >= 4.5 && contrast(one.lab, one.bg) >= 4.5, 'light: the axis words and the range label are readable: ' + JSON.stringify([one.tick, one.lab, one.bg]));
  await shotEl(p, '.apv-evidence .apv-card', '390_light_one_range');
  // a tap on a dot opens its home's card
  await p.evaluate(() => window.scrollTo(0, 0)); await p.click('.mk-v.n .mk-dot[data-n="2"]'); await wait(p, 900);
  out.tap = await p.evaluate(() => { const c = document.querySelector('#apvDoc .apv-comp[data-n="2"]').getBoundingClientRect(); return c.top < innerHeight && c.bottom > 0; });
  expect(out.tap, 'a tap on dot 2 brings card 2 into view');
  const live = await drawn(p);

  const K = await mk(390, 'dark'); await signIn(K.p, TIM, await db(p)); await K.p.goto(PB + 'appraisals/' + AV); await wait(K.p, 1800);
  const dk = await chart(K.p); out.dark = { tick: dk.tick, lab: dk.lab, bg: dk.bg }; checkChart(dk, 'one range, dark', [{ low: 555000, high: 595000 }]);
  expect(contrast(dk.tick, dk.bg) >= 4.5 && contrast(dk.lab, dk.bg) >= 4.5 && dk.bg !== one.bg, 'dark: the axis words and the range label are readable on the dark card: ' + JSON.stringify(out.dark));
  await shotEl(K.p, '.apv-evidence .apv-card', '390_dark_one_range');

  // ── two ranges: "The ranges", each band by its name (screenshots, light and dark); then none ──
  const TWO = [{ key: 'A', option: 'As it is', low: 555000, high: 595000 }, { key: 'B', option: 'Renovated', low: 585000, high: 625000 }];
  await setRanges(K.p, TWO); await K.p.reload(); await wait(K.p, 1800);
  checkChart(await chart(K.p), 'two ranges, dark', TWO); await shotEl(K.p, '.apv-evidence .apv-card', '390_dark_two_ranges');
  await K.ctx.close();
  await setRanges(p, TWO); await p.reload(); await wait(p, 1800);
  const two = await chart(p); checkChart(two, 'two ranges, light', TWO); await shotEl(p, '.apv-evidence .apv-card', '390_light_two_ranges');
  expect(!two.wide, 'two ranges: no sideways scroll at 390 px');
  await setRanges(p, []); await p.reload(); await wait(p, 1800);
  checkChart(await chart(p), 'no range', []);
  await setRanges(p, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }]); await p.reload(); await wait(p, 1800);
  expect((await drawn(p)) === live, 'back to one range: drawn as before');

  // ── Send: sealed at look 4, drawn exactly as the live page did, on Tim's look and the vendor's page ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  const S = ((await db(p)).appraisal_snapshots || [])[0];
  expect(S && S.content.look >= 5 && S.content.fields.ranges.length === 1, 'sealed at look 5 or later (046 and 047; 045 brought look 4), with the range: ' + JSON.stringify(S && [S.content.look, S.content.fields]));
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  const copy = await drawn(p); out.same = copy === live;
  if (!out.same) { let i = 0; while (i < copy.length && copy[i] === live[i]) i++; out.firstDiff = { at: i, live: live.slice(Math.max(0, i - 120), i + 200), copy: copy.slice(Math.max(0, i - 120), i + 200) }; }
  expect(out.same, 'Tim\'s look at the sealed copy draws exactly as his live page did at Send');
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p));
  await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 2000);
  expect((await drawn(Y.p)) === live, 'the vendor\'s page draws exactly the same');
  checkChart(await chart(Y.p), 'the vendor\'s page', [{ low: 555000, high: 595000 }]);
  await shotEl(Y.p, '.apv-evidence .apv-card', '390_vendor');
  // a bigger screen (and paper) draws the wide drawing: the same dots and band
  await Y.p.setViewportSize({ width: 1280, height: 900 }); await wait(Y.p, 500);
  const wideC = await chart(Y.p); out.wide = wideC && wideC.cls;
  expect(wideC && wideC.cls === 'mk-v w' && wideC.dots.length === 4 && wideC.bands.length === 1 && wideC.bands[0].x === wideC.axis.x1 && Math.abs(wideC.bands[0].x + wideC.bands[0].w - wideC.axis.x2) < 0.5, 'at 1280 px the wide drawing, the same four dots and the band across it: ' + JSON.stringify(wideC && [wideC.cls, wideC.dots.length, wideC.bands]));
  await shotEl(Y.p, '.apv-evidence .apv-card', '1280_vendor');

  // ── a copy sealed at look 3 (before 045) keeps its old chart: the dots along one price line, no range, the old words ──
  await edit(p, `d.appraisal_snapshots[0].content.look = 3;`);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1800);
  out.old = await p.evaluate(() => { const f = document.querySelector('#apvDoc .mk-dots'); return f && { scatter: f.classList.contains('mk-scatter'), role: f.getAttribute('role'), aria: f.getAttribute('aria-label'), bands: f.querySelectorAll('.mk-range').length,
    shapes: [...f.querySelectorAll('svg.mk-v.n .mk-dot > :first-child')].map(x => x.tagName).join(), vb: f.querySelector('svg.mk-v.n').getAttribute('viewBox'), head: [...f.querySelectorAll('.mk-table thead th')].map(t => t.textContent).join(),
    note: [...document.querySelectorAll('#apvDoc .apv-evidence .apv-card .apv-note')].map(x => x.textContent).join(' | '), html: f.outerHTML }; });
  expect(out.old && !out.old.scatter && out.old.role === 'img' && out.old.aria === 'Each comparable\'s price as a numbered dot' && out.old.bands === 0 && /^circle(,circle)*$/.test(out.old.shapes) && out.old.head === 'No.,Comparable,Price,Status' && !/no price|or date/.test(out.old.note) && /^circle(,circle){4}$/.test(out.old.shapes),
    'a look 3 copy: the old dots (every one with a price, the one with no date included, as before), no range, no date column, no note about dates: ' + JSON.stringify(out.old && Object.assign({}, out.old, { html: undefined })));
  // and it is exactly what the drawing at 5fef8ee gave: MKT.dots with no range
  const Z = await mk(390); await signIn(Z.p, OWNER, await db(p));
  await Z.p.goto(OB + '?appraisal=' + AV); await wait(Z.p, 2000);
  out.oldVendor = await Z.p.evaluate(() => (document.querySelector('#apvDoc .mk-dots') || {}).outerHTML || '');
  expect(out.oldVendor === out.old.html, 'the vendor\'s page draws the look 3 copy\'s old chart too');
  await Z.ctx.close(); await Y.ctx.close();

  // ── the shared drawing on its own ──
  out.core = await p.evaluate(() => { const M = window.MKT, A = window.APPR;
    const c = (id, n, st, price, on) => ({ id, position: n, status: st, address: 'RB core ' + n, price, sold_on: st === 'listed' ? null : on, listed_on: st === 'listed' ? on : null });
    const comps = [c('a', 1, 'sold', 500000, '2026-06-01'), c('b', 2, 'listed', 520000, null), c('h', 3, 'sold', 900000, '2026-07-01')]; comps[2].shown = false;
    const rec = l => ({ address: 'RB', setup: { v: 1 }, look: l, prepared_on: '2026-11-20', fields: { ranges: [{ key: 'A', low: 505000, high: 515000 }] }, sections: [{ type: 'para', text: 'RB.' }] });
    // 118 (look 16): live is two pages, so the evidence itself is what is compared
    const evid = h => (/<svg[\s\S]*?<\/svg>/.exec(h) || [''])[0] + (h.match(/<article class="apv-comp[\s\S]*?<\/article>/g) || []).join('');
    const h4 = A.render(rec(4), { comps, photos: {} }), h3 = A.render(rec(3), { comps, photos: {} }), hLive = A.render(rec(undefined), { comps, photos: {} });
    // an on-the-market home with no listing date sits at the appraisal's own (sealed) date
    const listedAt = (/data-n="2"[^>]*data-date="([^"]*)"/.exec(h4) || [])[1];
    // the old drawing, as 5fef8ee drew it: MKT.dots with no range
    const oldExpected = M.dots([{ n: 1, price: 500000, status: 'sold', label: 'RB core 1', when: '1 June 2026' }, { n: 2, price: 520000, status: 'listed', label: 'RB core 2', when: '' }], [], { oldWords: false });
    // from look 5 (046) the wording changed too, so live is compared with a look 5 copy; look 4 still draws the scatter
    // 049 (look 7): live also draws Key documents, so live is compared with a look 7 copy sealed with the standard list
    // 065 (look 11): live groups sales then homes for sale now, so live is compared with a look 11 copy
    const r7 = rec(11); r7.sections = r7.sections.concat([{ type: 'docs', items: A.docsDefault().map(d => Object.assign({}, d, d.std === 'packages' ? { url: A.DOC_STD.packages.url } : { file: A.DOC_STD[d.std].file }, A.DOC_STD[d.std].version ? { version: A.DOC_STD[d.std].version } : {})) }, { type: 'closer', button: A.CLOSER.button }]);   // 098 (look 13): the closing button's new standard words
    return { live4: evid(hLive) === evid(A.render(r7, { comps, photos: {} })) && evid(hLive).length > 200 && /mk-scatter/.test(hLive), scatter4: /mk-scatter/.test(h4), hidden: /900,000|RB core 3/.test(h4), listedAt, old3: h3.includes(oldExpected) && !/mk-scatter/.test(h3),
      empty: M.scatter([], [{ low: 1, high: 2 }]), noDate: M.scatter([{ n: 1, price: 5, status: 'sold' }], []), bad: M.scatter([{ n: 1, price: 500000, date: '2026-01-01' }], [{ low: 600000, high: 590000 }]).includes('mk-range'), sealed: A.sealedLook({ look: 4 }) };
  });
  expect(out.core.live4 && out.core.scatter4 && !out.core.hidden && out.core.listedAt === '2026-11-20' && out.core.old3 && out.core.empty === '' && out.core.noDate === '' && !out.core.bad && out.core.sealed === 4,
    'the shared drawing: live draws as look 5, look 4 the scatter, the hidden one never drawn, a listing with no date at the appraisal\'s date, look 3 exactly the old dots, nothing to plot draws nothing, a back-to-front range is not drawn: ' + JSON.stringify(out.core));
  await X.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message + ' ' + (e.stack || '').split('\n')[1]] })); process.exit(1); });
