// The charts open full size (Tim, December 2026), in the shared viewer (lightbox-core.js LBX) with the drawings of market-core.js
// (MKT.full, MKT.scatter's big drawing), against the mock database with invented data only. Checks: a tap on any of the four Dunedin
// market charts, or its corner button, opens it over the page in the page's own colours; the arrows, the arrow keys and a swipe step
// through the four; the X, Esc and a tap outside close, and focus returns to the chart; the median from $0 to at least $1.5M, higher only
// when a month's upper end passes it, with every month labelled on a wide screen and the figures table underneath; the small charts stay
// exactly as they were; the price evidence graph opens from its corner button only, and a tap on a numbered dot opens that home, on the
// page and full size; it works on Tim's draft, presenting, the vendor's page and a sent copy at every look; never on paper and never in
// the saved sealed file. 390 px light and dark, and 1280 px. Screenshots: tests/out/chart_viewer_* (or CHART_SHOTS=<folder>).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const read = f => fs.readFileSync(f, 'utf8');
const bundle = read(path.join(__dirname, '..', 'portal.js')), shell = read(path.join(ROOT, 'portal', 'index.html')), html = read(path.join(__dirname, '..', 'index.html')), cat = read(path.join(ROOT, 'catalogue.js')), mock = read(path.join(__dirname, 'mock.js'));
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/', FONTS = path.join(__dirname, '..', 'assets', 'fonts');
const SHOTS = process.env.CHART_SHOTS || '';
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString(), TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const mon = k => { const t = day(0); return new Date(Date.UTC(+t.slice(0, 4), +t.slice(5, 7) - 1 - k, 1)).toISOString().slice(0, 10); };
const AV = '11111111-aaaa-4aaa-8aaa-0000000000c1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000c1', cid = n => '33333333-cccc-4ccc-8ccc-0000000000c' + n;
const comp = (n, address, price, o) => Object.assign({ id: cid(n), appraisal_id: AV, position: n, shown: true, status: 'sold', address, suburb: 'Rbvale', price, sold_on: day(30 + n * 25), listed_on: null, method: 'Private treaty', days_to_sell: 20, bedrooms: 3, bathrooms: 1,
  floor_m2: 120, land_m2: 640, cv: 520000, agency: 'RB Test Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false, private_note: '', ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const MONTHS = [612, 640, 655, 610, 601, 630, 625, 660, 648, 615, 638, 652].map((v, i) => ({ id: 'MM' + i, area: 'Dunedin', month: mon(12 - i), median: v * 1000, lower_quartile: (v - 110) * 1000, upper_quartile: (v + 150) * 1000, sales: 130 + (i % 4) * 20, days_to_sell: 40 - i, source: 'reinz', gathered_at: now,
  bands: i === 11 ? [{ to: 400000, count: 12 }, { from: 400000, to: 500000, count: 30 }, { from: 500000, to: 600000, count: 56 }, { from: 600000, to: 700000, count: 44 }, { from: 700000, to: 1000000, count: 31 }, { from: 1000000, count: 9 }] : [] }));
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'own', tabs: { reinz: true }, market: true };
const SEED = () => ({ properties: [{ id: P1, address: 'RB 4 Chart Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000c1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 4 Chart Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [comp(1, 'RB 12 Dot Road, Rbvale', 560000), comp(2, 'RB 30 Dot Road, Rbvale', 601000), comp(3, 'RB 9 Diamond Road, Rbvale', 530000, { status: 'context' }), comp(4, 'RB 14 Square Road, Rbvale', 619000, { status: 'listed', sold_on: null, listed_on: day(15), method: 'Enquiries over', days_to_sell: null })],
  appraisal_media: [], storage_objects: {}, site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [], updated_at: now }],
  suburb_groups: [], market_months: MONTHS, market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [] });

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const phone = w < 500, ctx = await b.newContext({ viewport: { width: w, height: phone ? 844 : 860 }, colorScheme: scheme || 'light', hasTouch: phone, isMobile: phone, deviceScaleFactor: SHOTS ? 2 : 1, acceptDownloads: true }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(OB + 'portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(OB + 'assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(OB + 'assets/fonts/**', r => { const f = path.join(FONTS, path.basename(new URL(r.request().url()).pathname)); return fs.existsSync(f) ? r.fulfill({ contentType: 'font/woff2', headers: { 'Access-Control-Allow-Origin': '*' }, body: fs.readFileSync(f) }) : r.fulfill({ status: 404, body: '' }); });
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('dialog', d => d.accept());
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 400);
  const shot = (p, n) => p.screenshot({ path: SHOTS ? path.join(SHOTS, `charts-${n}.png`) : path.join(__dirname, 'out', `chart_viewer_${n}.png`) });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed, email, TIM]); };
  const writeIt = async p => { await p.goto(PB + 'appraisals'); await wait(p, 600);
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
      const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 555000, high: 595000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
      Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); }); };
  // the viewer as it stands
  const st = p => p.evaluate(() => { const b = document.querySelector('.lbx'); if (!b || b.hidden) return { open: false, scroll: document.documentElement.style.overflow, left: b ? b.querySelector('.lbx-panel').innerHTML : '' };
    const pn = b.querySelector('.lbx-panel'), r = pn.getBoundingClientRect(), sv = [...pn.querySelectorAll('svg.mk-v')].find(x => getComputedStyle(x).display !== 'none'), t = pn.querySelector('details'), a = document.activeElement, cs = getComputedStyle(pn), f = pn.querySelector('.mk-fig');
    const v = sv && sv.getBoundingClientRect();
    return { open: true, title: pn.querySelector('h2').textContent, sub: (pn.querySelector('.lbx-sub') || {}).textContent || '', at: b.querySelector('.lbx-at').textContent, chart: f && f.dataset.chart || '', cls: f ? f.className : '', photo: b.querySelector('.lbx-fig').offsetParent !== null || getComputedStyle(b.querySelector('.lbx-fig')).display !== 'none',
      l: r.left, r: r.right, w: r.width, bg: cs.backgroundColor, ink: cs.color, page: getComputedStyle(document.body).backgroundColor, focusIn: b.contains(a), focus: a && a.getAttribute('aria-label'), svg: sv ? sv.getAttribute('class') : '', sw: v ? v.width : 0, sh: v ? v.height : 0,
      ticks: sv ? [...sv.querySelectorAll('.mk-tick[text-anchor="end"]')].map(x => x.textContent) : [], months: sv ? [...sv.querySelectorAll('.mk-month')].map(x => x.textContent) : [], vals: sv ? sv.querySelectorAll('.mk-val').length : 0,
      table: !!t, tableOpen: !!t && t.open, rows: t ? t.querySelectorAll('tbody tr').length : 0, tableBelow: !!(t && sv) && t.getBoundingClientRect().top >= sv.getBoundingClientRect().bottom, side: pn.scrollWidth > pn.clientWidth + 1 || Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > innerWidth,
      labels: ['.lbx-prev', '.lbx-next'].map(s => { const x = b.querySelector(s); return x.hidden ? '' : x.getAttribute('aria-label'); }), btns: [...b.querySelectorAll('.lbx-btn')].filter(x => !x.hidden).every(x => { const q = x.getBoundingClientRect(); return q.width >= 44 && q.height >= 44 && q.left >= 0 && q.right <= innerWidth && q.top >= 0 && q.bottom <= innerHeight; }) }; });
  const F = k => `#apvDoc .mk-report .mk-fig[data-chart="${k}"]`;
  const swipe = (p, dx) => p.evaluate(dx => { const b = document.querySelector('.lbx-panel'), T = x => new Touch({ identifier: 1, target: b, clientX: x, clientY: 400 });
    b.dispatchEvent(new TouchEvent('touchstart', { touches: [T(200)], changedTouches: [T(200)], bubbles: true, cancelable: true })); b.dispatchEvent(new TouchEvent('touchend', { touches: [], changedTouches: [T(200 + dx)], bubbles: true, cancelable: true })); }, dx);
  const inView = (p, n) => p.evaluate(n => { const r = document.querySelector('#apvDoc .apv-comp[data-n="' + n + '"]').getBoundingClientRect(); return r.top < innerHeight && r.bottom > 0; }, n);
  const NAMES = ['Median sale price, and the spread around it', 'Days to sell', 'Homes sold each month', 'Where sales landed'];

  // ── Tim's draft on a phone ──
  const X = await mk(390), p = X.p; await signIn(p, TIM, SEED()); await writeIt(p);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1500);
  // the small charts are exactly what the shared drawing gives (the buttons are added beside the drawing, never in it)
  out.small = await p.evaluate(() => { const d = document.querySelector('#apvDoc .mk-report').cloneNode(true); d.querySelectorAll('.mk-open').forEach(x => x.remove()); d.querySelectorAll('.mk-canopen').forEach(x => x.classList.remove('mk-canopen'));
    const t = document.createElement('div'); t.innerHTML = window.MKT.report(JSON.parse(localStorage.getItem('mockdb')).market_months, [], {}); const A = d.outerHTML.replace(/<span translate="no">([^<]*)<\/span>/g, '$1'), B = t.innerHTML;   // the page marks figures as not for translation
     let i = 0; while (i < A.length && A[i] === B[i]) i++; return { same: A === B, diff: A === B ? '' : [A.slice(i - 60, i + 80), B.slice(i - 60, i + 80)], btns: [...document.querySelectorAll('#apvDoc .mk-open')].map(x => { const r = x.getBoundingClientRect(); return [x.getAttribute('aria-label'), r.width, r.height]; }) }; });
  expect(out.small.same, 'the small charts are drawn exactly as before: ' + JSON.stringify(out.small.diff));
  expect(out.small.btns.length === 5 && out.small.btns.every(x => /^Open full size: /.test(x[0]) && x[1] >= 44 && x[2] >= 44), 'a 44 px corner button on the price evidence and each of the four charts: ' + JSON.stringify(out.small.btns));
  // a tap on the chart itself opens it
  await p.click(F('median') + ' svg[role="img"]'); let s = await st(p); out.median = s;
  expect(s.open && !s.photo && s.title === NAMES[0] && s.at === '1 of 4' && s.chart === 'median' && /starts at \$0/.test(s.sub), 'a tap on the median chart opens it, 1 of 4: ' + JSON.stringify([s.title, s.at, s.sub]));
  expect(s.l === 0 && s.w === 390 && s.svg === 'mk-v n' && s.sw >= 350 && s.sh > 380 && !s.side && s.btns, '390 px: full width, the tall drawing, no sideways scroll, full-size buttons on screen: ' + JSON.stringify([s.l, s.w, s.svg, s.sw, s.sh, s.side, s.btns]));
  expect(s.ticks[0] === '$0' && s.ticks[s.ticks.length - 1] === '$1.5M' && s.ticks.length === 7, 'the median runs from $0 to $1.5M: ' + s.ticks);
  expect(s.table && s.rows === 12 && s.tableBelow, 'the figures table underneath, twelve months: ' + JSON.stringify([s.rows, s.tableBelow]));
  expect(s.bg === s.page && s.focusIn && s.focus === 'Close', 'the page\'s own colours, focus on Close: ' + JSON.stringify([s.bg, s.page, s.focus]));
  expect(s.labels.join() === 'Previous chart,Next chart', 'the arrows are named for charts: ' + s.labels);
  await shot(p, 'median-phone-light');
  // step through: button, keys, swipe; wrapping
  await p.click('.lbx-next'); s = await st(p); expect(s.title === NAMES[1] && s.at === '2 of 4' && s.ticks[0] === '0', 'next: ' + s.title);
  await p.keyboard.press('ArrowRight'); s = await st(p); expect(s.title === NAMES[2] && s.at === '3 of 4', 'right arrow key: ' + s.title);
  await swipe(p, -120); s = await st(p); expect(s.title === NAMES[3] && s.at === '4 of 4' && s.chart === 'bands' && s.rows === 6 && !s.side, 'a swipe left: ' + JSON.stringify([s.title, s.chart, s.rows]));
  await swipe(p, -120); s = await st(p); expect(s.at === '1 of 4', 'and round to the first: ' + s.at);
  await p.keyboard.press('ArrowLeft'); s = await st(p); expect(s.at === '4 of 4', 'left arrow key: ' + s.at);
  await p.click('.lbx-prev'); s = await st(p); expect(s.at === '3 of 4', 'previous: ' + s.at);
  // focus stays inside, the figures table reachable
  const tabs = []; for (let i = 0; i < 6; i++) { await p.keyboard.press('Tab'); tabs.push(await p.evaluate(() => { const a = document.activeElement; return document.querySelector('.lbx').contains(a) && (a.tagName === 'SUMMARY' ? 'summary' : a.getAttribute('aria-label')); })); }
  out.tabs = tabs; expect(tabs.every(Boolean) && tabs.includes('summary') && new Set(tabs).size === 5, 'Tab stays inside, and reaches the figures: ' + JSON.stringify(tabs));
  await p.click('.lbx-panel h2'); s = await st(p); expect(s.open, 'a tap on the panel leaves it open');
  await p.click('.lbx-panel summary'); s = await st(p); expect(s.open && s.tableOpen, '"See the figures" opens in the viewer');
  // Esc: closed, the page scrolls, focus back on the chart opened, nothing left behind
  await p.keyboard.press('Escape'); s = await st(p); const foc = () => p.evaluate(() => { const a = document.activeElement; return a.classList.contains('mk-open') ? (a.closest('.mk-fig') || { dataset: { chart: 'evidence' } }).dataset.chart : a.tagName; });
  expect(!s.open && s.scroll === '' && s.left === '' && (await foc()) === 'median', 'Esc closes; focus returns to the chart: ' + (await foc()));
  // the button, by the keyboard; the X
  await p.focus(F('sales') + ' .mk-open'); await p.keyboard.press('Enter'); s = await st(p); expect(s.open && s.title === NAMES[2] && s.at === '3 of 4', 'the corner button, by Enter: ' + s.title);
  await p.click('.lbx-x'); s = await st(p); expect(!s.open && (await foc()) === 'sales', 'the X closes; focus back on its chart');
  // "See the figures" on the page still only opens the table
  await p.click(F('days_to_sell') + ' summary'); s = await st(p); expect(!s.open && await p.evaluate(q => document.querySelector(q + ' details').open, F('days_to_sell')), '"See the figures" on the page opens the table, not the viewer');

  // the price evidence: the corner button only
  await p.click('#apvDoc .mk-scatter .mk-v.n .mk-grid', { force: true }); s = await st(p); expect(!s.open, 'a tap on the graph itself opens nothing');
  await p.click('#apvDoc .mk-v.n .mk-dot[data-n="2"]'); await wait(p, 900); s = await st(p); expect(!s.open && await inView(p, 2), 'a tap on numbered dot 2 still opens that home');
  await p.click('#apvDoc .apv-card .mk-open'); s = await st(p); out.ev = s;
  expect(s.open && s.title === 'The price evidence at a glance' && s.at === '' && s.labels.join('') === '' && /mk-scatter/.test(s.cls) && s.svg === 'mk-v n' && s.sh > 380 && s.rows === 4 && !s.side, 'its corner button opens the graph, alone, taller, with its figures: ' + JSON.stringify([s.title, s.at, s.svg, s.sh, s.rows]));
  await shot(p, 'price-graph-phone-light');
  await p.click('.lbx-panel .mk-v.n .mk-dot[data-n="3"]'); await wait(p, 900); s = await st(p); expect(!s.open && await inView(p, 3), 'a numbered dot in the full-size graph closes it and goes to that home');
  // never on paper
  await p.click(F('median') + ' .mk-open'); await p.emulateMedia({ media: 'print' });
  out.print = await p.evaluate(() => ({ lbx: getComputedStyle(document.querySelector('.lbx')).display, btns: [...document.querySelectorAll('#apvDoc .mk-open')].filter(x => getComputedStyle(x).display !== 'none').length, pad: getComputedStyle(document.querySelector('#apvDoc .apv-card.mk-canopen')).paddingTop, cap: getComputedStyle(document.querySelector('#apvDoc .mk-canopen figcaption')).paddingRight }));
  await p.emulateMedia({ media: 'screen' }); await p.keyboard.press('Escape');
  expect(out.print.lbx === 'none' && out.print.btns === 0 && out.print.pad !== '54px' && out.print.cap === '0px', 'on paper: no viewer, no buttons, no room left for them: ' + JSON.stringify(out.print));

  // the scale goes higher only when a month's upper end (or median) passes $1.5M; a month with no figures is a gap; the units
  out.core = await p.evaluate(() => { const M = window.MKT, m = (i, o) => Object.assign({ area: 'Dunedin', month: '2026-' + String(i).padStart(2, '0') + '-01', median: 600000, lower_quartile: 500000, upper_quartile: 700000, sales: 100, days_to_sell: 30 }, o || {});
    const top = ms => /\$0 to ([^"]*)"/.exec(M.full('median', ms, {}))[1], a = [1, 2, 3, 4, 5];
    const gap = M.full('median', [m(1), m(2), m(4), m(5)], {});
    return { low: top(a.map(i => m(i))), at: top(a.map(i => m(i, i === 3 ? { upper_quartile: 1500000 } : {}))), over: top(a.map(i => m(i, i === 3 ? { upper_quartile: 1500001 } : {}))), med: top(a.map(i => m(i, { median: 1900000, lower_quartile: null, upper_quartile: null }))),
      lines: (gap.split('class="mk-v w"')[1].match(/class="mk-line"/g) || []).length, gapRow: /March 2026<\/td><td[^>]*>No figures/.test(gap), one: M.full('median', [m(1)], {}), none: M.full('days_to_sell', [], {}), odd: M.full('nonsense', a.map(i => m(i)), {}), open: /<details class="mk-table" open>/.test(M.full('sales', a.map(i => m(i)), { open: true })) }; });
  expect(out.core.low === '$1.5M' && out.core.at === '$1.5M' && out.core.over === '$1.75M' && out.core.med === '$2M', 'at least $1.5M, higher only when passed: ' + JSON.stringify(out.core));
  expect(out.core.lines === 2 && out.core.gapRow && out.core.one === '' && out.core.none === '' && out.core.odd === '' && out.core.open, 'a gap breaks the line and reads "No figures"; nothing to draw draws nothing: ' + JSON.stringify(out.core));

  // presenting
  await p.goto(PB + 'appraisals/' + AV + '/present'); await wait(p, 1400); await p.click(F('sales') + ' svg[role="img"]'); s = await st(p); expect(s.open && s.at === '3 of 4', 'presenting: the same'); await p.keyboard.press('Escape');

  // ── dark, 390 px ──
  const D = await mk(390, 'dark'); await signIn(D.p, TIM, await db(p)); await D.p.goto(PB + 'appraisals/' + AV); await wait(D.p, 1500);
  await D.p.click(F('median') + ' .mk-open'); s = await st(D.p); out.dark = [s.bg, s.ink]; const lum = c => c.match(/\d+/g).slice(0, 3).map(Number).reduce((a, b) => a + b, 0);
  expect(s.open && s.bg === s.page && lum(s.bg) < 200 && lum(s.ink) > 550, 'dark: the panel is dark with light words: ' + JSON.stringify(out.dark)); await shot(D.p, 'median-phone-dark'); await D.p.keyboard.press('Escape');
  await D.p.click('#apvDoc .apv-card .mk-open'); await shot(D.p, 'price-graph-phone-dark'); await D.ctx.close();

  // ── a laptop: a large panel, every month labelled, the table open ──
  const W = await mk(1280); await signIn(W.p, TIM, await db(p)); await W.p.goto(PB + 'appraisals/' + AV); await wait(W.p, 1500);
  await W.p.click(F('median') + ' svg[role="img"]'); s = await st(W.p); out.wide = s;
  expect(s.open && s.w > 1000 && s.w < 1240 && Math.abs((s.l + s.r) / 2 - 640) < 2 && s.svg === 'mk-v w' && s.btns && !s.side, '1280 px: a large panel, centred: ' + JSON.stringify([s.w, s.l, s.r, s.svg, s.btns]));
  expect(s.months.length === 12 && s.vals === 12 && s.tableOpen && s.tableBelow, 'every month labelled, with its figure, and the table open underneath: ' + JSON.stringify([s.months, s.vals, s.tableOpen]));
  await shot(W.p, 'median-laptop');
  await W.p.mouse.click(40, 700); s = await st(W.p); expect(!s.open, 'a click outside the panel closes it');
  await W.p.click('#apvDoc .apv-card .mk-open'); s = await st(W.p); expect(s.open && s.svg === 'mk-v w' && s.sh > 500, 'the price graph, wide: ' + JSON.stringify([s.svg, s.sh])); await shot(W.p, 'price-graph-laptop'); await W.ctx.close();

  // ── Send; Tim's copy, the saved sealed file, the vendor's page, and every look ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1500);
  await p.click(F('bands') + ' .mk-bands'); s = await st(p); expect(s.open && s.at === '4 of 4', 'Tim\'s look at the sent copy: a tap opens the chart: ' + s.at);
  const [dl] = await Promise.all([p.waitForEvent('download'), (async () => { await p.keyboard.press('Escape'); await p.click('#apvSealDown'); })()]);
  const file = read(await dl.path()).replace(/<style>[\s\S]*?<\/style>/, ''); out.file = file.length;
  expect(/mk-report/.test(file) && !/mk-open|mk-canopen|class="lbx/.test(file), 'the saved sealed file has the charts, with no buttons and no viewer');
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p)); await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 1800);
  await Y.p.click(F('median') + ' svg[role="img"]'); s = await st(Y.p); expect(s.open && s.at === '1 of 4' && s.ticks[0] === '$0', 'the vendor\'s page: the same: ' + JSON.stringify([s.at, s.ticks])); await Y.p.keyboard.press('Escape');
  await Y.p.click('#apvDoc .apv-card .mk-open'); s = await st(Y.p); expect(s.open && /mk-scatter/.test(s.cls), 'and the price graph'); await Y.p.keyboard.press('Escape'); await Y.ctx.close();
  out.looks = [];
  for (const look of [1, 3, 4, 7, 11, 12]) {
    await p.evaluate(l => { const d = JSON.parse(localStorage.getItem('mockdb')); d.appraisal_snapshots[0].content.look = l; localStorage.setItem('mockdb', JSON.stringify(d)); }, look);
    await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1300);
    await p.click(F('median') + ' .mk-open'); const a = await st(p); await p.keyboard.press('Escape'); await p.click('#apvDoc .apv-card .mk-open'); const c = await st(p); await p.keyboard.press('Escape');
    out.looks.push([look, a.at, c.cls, c.rows]);
    expect(a.open && a.at === '1 of 4' && c.open && /mk-dots/.test(c.cls) && /mk-scatter/.test(c.cls) === (look >= 4) && c.rows === 4, 'a copy sealed at look ' + look + ': both open, the graph in that look\'s own drawing: ' + JSON.stringify([a.at, c.cls, c.rows]));
  }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: errs.concat(['crash: ' + e.message + ' ' + (e.stack || '').split('\n')[1]]) })); process.exit(1); });
