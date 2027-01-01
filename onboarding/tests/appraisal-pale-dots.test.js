// Pale dots for every suburb sale on the price evidence graph (089, look 13, Tim, December 2026), on the page, against the mock database
// with invented data only. Checks: Tim's draft draws every other home sold in the suburb as a small pale dot, from the same rows as the
// "Every home sold in" table, a comparable's own sale once; a tap on or near one says its address, price and date, on the page and full
// size, and a numbered dot still opens its home; Send seals look 13 and Tim's copy and the vendor's page draw exactly as his draft did; a
// copy sealed at look 12 has none; the dots print, the "tap" words do not; the saved file has neither the words nor a chosen dot; no
// sideways scroll at 390 px, light and dark. Screenshots: tests/out/pale_dots_* (or CHART_SHOTS=<folder>). The drawing itself is checked
// in appraisal-pale-dots-core.test.js.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const read = f => fs.readFileSync(f, 'utf8');
const bundle = read(path.join(__dirname, '..', 'portal.js')), shell = read(path.join(ROOT, 'portal', 'index.html')), html = read(path.join(__dirname, '..', 'index.html')), cat = read(path.join(ROOT, 'catalogue.js')), mock = read(path.join(__dirname, 'mock.js'));
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/', FONTS = path.join(__dirname, '..', 'assets', 'fonts');
const SHOTS = process.env.CHART_SHOTS || '';
const out = {}, errs = []; const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString(), TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const AV = '11111111-aaaa-4aaa-8aaa-0000000000d1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000d1', cid = n => '33333333-cccc-4ccc-8ccc-0000000000d' + n;
const comp = (n, address, price, o) => Object.assign({ id: cid(n), appraisal_id: AV, position: n, shown: true, status: 'sold', address, suburb: 'Rbvale', price, sold_on: day(30 + n * 25), listed_on: null, method: 'Private treaty', days_to_sell: 20, bedrooms: 3, bathrooms: 1,
  floor_m2: 120, land_m2: 640, cv: 520000, agency: 'RB Test Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false, private_note: '', ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
// the suburb's year of home sales, invented: most of them other homes, three of them the comparables themselves
const SALES = [], rnd = (() => { let x = 7; return () => (x = (x * 48271) % 2147483647) / 2147483647; })();
const sale = (on, price, address, o) => SALES.push(Object.assign({ id: 'MS' + SALES.length, suburb: 'Rbvale', sold_on: on, price, address, bedrooms: 3, bathrooms: 1, floor_m2: 110, land_m2: 600, property_type: 'house', days_to_sell: 20, source: 'reinz', source_ref: 'R' + SALES.length, gathered_at: now }, o || {}));
for (let k = 0; k < 42; k++) sale(day(12 + Math.floor(rnd() * 340)), 380000 + Math.round((rnd() + rnd()) * 230) * 1000, `RB ${k + 40} Other Street, Rbvale`);
const COMPS = [[34, 648000], [38, 655000], [41, 651000], [60, 690000], [95, 612000], [140, 671000], [170, 702000]].map(([d, p], i) => comp(i + 1, `RB ${i + 1} Dot Road, Rbvale`, p, { id: cid(i + 1), sold_on: day(d) }));
COMPS.slice(0, 3).forEach(x => sale(x.sold_on, x.price, x.address));
COMPS.push(comp(8, 'RB 8 Square Road, Rbvale', 699000, { status: 'listed', sold_on: null, listed_on: day(15), method: 'Enquiries over', days_to_sell: null }));
const N = 42;
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'own', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: P1, address: 'RB 4 Pale Road, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000d1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: 'RB 4 Pale Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: COMPS,
  appraisal_media: [], storage_objects: {}, site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [], updated_at: now }],
  suburb_groups: [], market_months: [], market_sales: SALES, appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [] });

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
  const shot = (p, n) => p.screenshot({ path: SHOTS ? path.join(SHOTS, `charts-${n}.png`) : path.join(__dirname, 'out', `pale_dots_${n}.png`) });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed, email, TIM]); };
  const writeIt = async p => { await p.goto(PB + 'appraisals'); await wait(p, 600);
    await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), r = d.appraisal_views[0];
      const w = window.APPR.writeStandard(r.setup, [{ key: 'A', option: 'Your home', low: 640000, high: 690000 }], { address: r.address, preparedOn: r.prepared_on, cat: { PACKAGES, ITEMS, CATALOGUE } });
      Object.assign(r, { sections: w.sections, fields: w.fields, title: w.title }); localStorage.setItem('mockdb', JSON.stringify(d)); }); };
  const drawn = p => p.evaluate(() => { const d = document.querySelector('#apvDoc .apv-evidence').cloneNode(true); return d.innerHTML.replace(/(src|href|poster)="(blob:|data:|https:\/\/[^"]*token)[^"]*"/g, '$1="LINK"'); });
  const st = p => p.evaluate(() => { const f = document.querySelector('#apvDoc .mk-scatter'), sv = [...f.querySelectorAll('svg.mk-v')].find(x => getComputedStyle(x).display !== 'none'), o = [...sv.querySelectorAll('.mk-other')], cs = o[0] && getComputedStyle(o[0]), tip = f.querySelector('.mk-tip');
    return { n: o.length, comps: sv.querySelectorAll('.mk-dot').length, fill: cs && cs.fill, op: cs && +cs.fillOpacity, key: [...f.querySelectorAll('.mk-legend span')].map(x => x.textContent), tip: tip ? tip.textContent : null, on: f.querySelectorAll('.mk-other.on').length, rows: document.querySelectorAll('#apvDoc .apv-sub-tbl tbody tr').length,
      side: Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > innerWidth }; });
  // tap beside the nth pale dot that has no other mark near it, dx px off its centre; gives its title
  const tapPale = async (p, root, dx) => { const t = await p.evaluate(([root, dx]) => { const sv = [...document.querySelectorAll(root + ' svg.mk-v')].find(x => getComputedStyle(x).display !== 'none'); sv.scrollIntoView({ block: 'center' });
      const mid = c => { const r = c.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; }, os = [...sv.querySelectorAll('.mk-other')], ds = [...sv.querySelectorAll('.mk-dot .mk-shape')];
      const lone = os.find(c => { const [x, y] = mid(c); return os.every(q => { if (q === c) return true; const [a, b] = mid(q); return Math.hypot(a - x, b - y) > 2 * dx + 4; }) && ds.every(q => { const [a, b] = mid(q); return Math.hypot(a - x, b - y) > dx + 16; }); });
      if (!lone) return null; const [x, y] = mid(lone); return { x: x + dx, y, title: lone.querySelector('title').textContent }; }, [root, dx]); if (!t) return null; await p.mouse.click(t.x, t.y); return t.title; };

  // ── Tim's draft on a phone ──
  const X = await mk(390), p = X.p; await signIn(p, TIM, SEED()); await writeIt(p); await p.goto(PB + 'appraisals/' + AV); await wait(p, 1500);
  let s = await st(p); out.draft = s;
  expect(s.n === N && s.rows === N + 3 && s.comps === 8 && !s.side, 'every other home sold is a pale dot, the same rows as the table, the three comparables\' own sales drawn once: ' + JSON.stringify(s));
  expect(s.op < 0.5 && s.key.includes('Every other home sold in Rbvale in the past year') && s.tip === 'Tap a pale dot to see that sale.', 'pale, with a line in the key: ' + JSON.stringify([s.op, s.key, s.tip]));
  const live = await drawn(p);
  let t = await tapPale(p, '#apvDoc .mk-scatter', 6); s = await st(p); out.tap = [t, s.tip];
  expect(t && s.tip === t && /^RB \d+ Other Street, Rbvale: \$[\d,]+, sold \d+ \w+ \d{4}$/.test(t) && s.on === 1, 'a tap beside a pale dot says that sale\'s address, price and date: ' + JSON.stringify(out.tap));
  await (await p.$('#apvDoc .apv-evidence .apv-card')).scrollIntoViewIfNeeded(); await p.evaluate(() => document.querySelector('#apvDoc .apv-evidence h2').scrollIntoView()); await shot(p, 'pale-dots-phone-light');
  await p.click('#apvDoc .mk-v.n .mk-dot[data-n="7"]'); await wait(p, 900);
  expect(await p.evaluate(() => { const r = document.querySelector('#apvDoc .apv-comp[data-n="7"]').getBoundingClientRect(); return r.top < innerHeight && r.bottom > 0; }), 'a numbered dot still opens its home');
  await p.click('#apvDoc .apv-card .mk-open'); t = await tapPale(p, '.lbx-panel', 6); out.full = await p.evaluate(() => { const b = document.querySelector('.lbx'); return { open: !b.hidden, n: b.querySelectorAll('svg.mk-v.n .mk-other').length, tip: (b.querySelector('.mk-tip') || {}).textContent }; });
  expect(out.full.open && out.full.n === N && t && out.full.tip === t, 'full size: the same dots, a tap says the sale there too: ' + JSON.stringify([out.full, t])); await shot(p, 'pale-dots-full-phone-light');
  await p.keyboard.press('Escape');
  await p.emulateMedia({ media: 'print' }); out.print = await p.evaluate(() => ({ dots: [...document.querySelectorAll('#apvDoc .mk-scatter svg.mk-v.w .mk-other')].filter(x => x.getBoundingClientRect().width > 0).length, tip: getComputedStyle(document.querySelector('#apvDoc .mk-tip')).display, looks: [...new Set([...document.querySelectorAll('#apvDoc .mk-scatter svg .mk-other')].map(x => { const c = getComputedStyle(x); return [c.fill, c.fillOpacity, c.stroke, c.strokeWidth].join(' '); }))].length, on: document.querySelectorAll('#apvDoc .mk-other.on').length })); await p.emulateMedia({ media: 'screen' });
  expect(out.print.on === 1 && out.print.looks === 1, 'on paper the dot he tapped looks like the rest: ' + JSON.stringify(out.print));
  expect(out.print.dots === N && out.print.tip === 'none', 'on paper: the dots, not the words to tap: ' + JSON.stringify(out.print));

  // ── dark, and a laptop ──
  const D = await mk(390, 'dark'); await signIn(D.p, TIM, await db(p)); await D.p.goto(PB + 'appraisals/' + AV); await wait(D.p, 1500); const dk = await st(D.p);
  expect(dk.n === N && dk.fill !== out.draft.fill && !dk.side, 'dark: drawn in the dark page\'s own grey: ' + JSON.stringify([dk.fill, out.draft.fill])); await D.p.evaluate(() => document.querySelector('#apvDoc .apv-evidence h2').scrollIntoView()); await shot(D.p, 'pale-dots-phone-dark');
  await D.p.click('#apvDoc .apv-card .mk-open'); await shot(D.p, 'pale-dots-full-phone-dark'); await D.ctx.close();
  const W = await mk(1280); await signIn(W.p, TIM, await db(p)); await W.p.goto(PB + 'appraisals/' + AV); await wait(W.p, 1500); await W.p.evaluate(() => document.querySelector('#apvDoc .apv-evidence h2').scrollIntoView()); t = await tapPale(W.p, '#apvDoc .mk-scatter', 3); s = await st(W.p); expect(t && s.tip === t, '1280 px: a click says the sale'); await shot(W.p, 'pale-dots-laptop');
  await W.p.click('#apvDoc .apv-card .mk-open'); await shot(W.p, 'pale-dots-full-laptop'); await W.ctx.close();

  // ── Send: look 13, the copy and the vendor's page as the draft; the saved file; an older copy ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1500);
  await p.evaluate(() => { document.querySelectorAll('[data-apto]').forEach(x => { if (!x.checked) x.click(); }); const r = document.querySelector('#apRead'); if (!r.checked) r.click(); });
  await p.click('#apSendBtn'); await wait(p, 2500); const S = ((await db(p)).appraisal_snapshots || [])[0];
  expect(S && S.content.look === 21 && S.content.suburbSales.rows.length === N + 3, 'sealed at the current look (21) with the suburb\'s sales: ' + JSON.stringify(S && [S.content.look, S.content.suburbSales && S.content.suburbSales.rows.length]));
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1500); expect((await drawn(p)) === live, 'Tim\'s look at the copy draws exactly as his draft did');
  const Y = await mk(390); await signIn(Y.p, OWNER, await db(p)); await Y.p.goto(OB + '?appraisal=' + AV); await wait(Y.p, 1800); expect((await drawn(Y.p)) === live, 'the vendor\'s page draws exactly the same');
  t = await tapPale(Y.p, '#apvDoc .mk-scatter', 6); s = await st(Y.p); expect(t && s.tip === t, 'the vendor can tap a pale dot too'); await Y.ctx.close();
  await tapPale(p, '#apvDoc .mk-scatter', 6);
  const [dl] = await Promise.all([p.waitForEvent('download'), p.click('#apvSealDown')]); const file = read(await dl.path()).replace(/<style>[\s\S]*?<\/style>/, '');
  expect((file.match(/class="mk-other"/g) || []).length === 2 * N && !/mk-other on|mk-tip/.test(file), 'the saved file: the dots, none chosen, no words to tap');
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.appraisal_snapshots[0].content.look = 12; localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 1500); s = await st(p); expect(s.n === 0 && s.tip === null && s.comps === 8 && s.rows === N + 3, 'a copy sealed at look 12 has none: ' + JSON.stringify(s));
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: errs.concat(['crash: ' + e.message + ' ' + (e.stack || '').split('\n')[1]]) })); process.exit(1); });
