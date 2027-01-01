// The market band (migration 064): the appraisal's Dunedin market report draws the middle half of sales (the shaded band and its tile)
// and "Where sales landed" from the Sales library's home sales, worked out each time through one reader (agent_market_report_months on
// Tim's page, the same merge when Send seals the copy), and says so in its source line. Against the mock database, invented data only
// (the suburb Testville, every address marked RB). Checks:
//   a draft with the market report on and enough library homes: the shaded band, the "Middle half of sales" tile with the right
//   figures, "Where sales landed" with the right counts, and the new source sentence; a month with fewer than 30 homes gets no band;
//   a left-out sale, a section and a livestock farm are not counted; a price Tim corrected is the price used; a month that already
//   carries its own figures keeps them, unmarked; the copy sealed on Send carries the spread, and the vendor's view shows the band and
//   the sentence; a copy whose sealed months carry no mark draws exactly as before 064 (compared with market-core.js as it was at
//   0f6f33b); the page falls back to the stored months when the reader fails; the reader is Tim's only; the Market figures page's
//   preview and its note; no sideways scroll at 390 px, light and dark. Screenshots: tests/out/market_spread_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path'); const { execFileSync } = require('child_process');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const coreNow = fs.readFileSync(path.join(__dirname, '..', 'src', 'market-core.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
// the first of the month k months before this one (New Zealand time), and a day in it
const mon = k => { const t = day(0), y = +t.slice(0, 4), m = +t.slice(5, 7) - 1 - k, d = new Date(Date.UTC(y, m, 1)); return d.toISOString().slice(0, 10); };
const on = (k, dd) => mon(k).slice(0, 8) + String(dd).padStart(2, '0');
const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const mname = d => MONTHS[+d.slice(5, 7) - 1] + ' ' + d.slice(0, 4);
const AV = '11111111-aaaa-4aaa-8aaa-000000000064', P1 = '22222222-bbbb-4bbb-8bbb-000000000064';
const TIM = { id: 'agent-1', email: 'agent-test@example.com' }, OWNER = { id: 'v-1', email: 'rb-owner@example.com' };
const GOT = '2026-01-05T09:00:00.000Z';
// the months stored (REINZ's monthly totals): mA carries its own middle half and bands; mB has 20 library homes (too few); mC and mD
// have 40 homes each and nothing of their own
const MM = () => [
  { id: 'mmA', area: 'Dunedin', month: mon(4), median: 600000, lower_quartile: 480000, upper_quartile: 720000, sales: 50, days_to_sell: 30, bands: [{ to: 500000, count: 5 }, { from: 500000, count: 15 }], source: 'reinz', source_url: null, gathered_at: GOT, updated_at: GOT },
  { id: 'mmB', area: 'Dunedin', month: mon(3), median: 600000, lower_quartile: null, upper_quartile: null, sales: 60, days_to_sell: 31, bands: [], source: 'reinz', source_url: null, gathered_at: GOT, updated_at: GOT },
  { id: 'mmC', area: 'Dunedin', month: mon(2), median: 700000, lower_quartile: null, upper_quartile: null, sales: 50, days_to_sell: 32, bands: [], source: 'reinz', source_url: null, gathered_at: GOT, updated_at: GOT },
  { id: 'mmD', area: 'Dunedin', month: mon(1), median: 650000, lower_quartile: null, upper_quartile: null, sales: 45, days_to_sell: 33, bands: [], source: 'reinz', source_url: null, gathered_at: GOT, updated_at: GOT }];
let sid = 0;
const sale = (k, dd, price, type, o) => Object.assign({ id: 'MS' + (++sid), suburb: 'Testville', sold_on: on(k, dd), price, address: 'RB ' + sid + ' Band Street, Testville', bedrooms: 3, bathrooms: 1, floor_m2: 110, land_m2: 500,
  property_type: type, days_to_sell: 20, source: 'reinz', source_ref: 'RB-R' + sid, gathered_at: now, left_out: false, from_comps: false, past_year_in: false, created_at: now, updated_at: now }, o || {});
const SALES = () => { sid = 0; const s = [];
  for (let i = 1; i <= 40; i++) s.push(sale(4, 10, 450000 + i * 10000, 'House'));
  for (let i = 1; i <= 20; i++) s.push(sale(3, 10, 500000 + i * 10000, 'House'));
  for (let i = 1; i <= 40; i++) s.push(sale(2, 10, 500000 + i * 10000, 'House'));
  // mD: 40 homes from $460,000 to $850,000 (the first stored at $9,999,000, which Tim corrected to $460,000), plus a home Tim left out,
  // a section and a livestock farm, none of which count
  for (let i = 1; i <= 40; i++) s.push(sale(1, 12, i === 1 ? 9999000 : 450000 + i * 10000, i % 3 ? 'House' : ''));
  s.push(sale(1, 13, 4800000, 'House', { left_out: true, left_out_by: TIM.email, left_out_at: now }));
  s.push(sale(1, 14, 120000, 'Section'));
  s.push(sale(1, 15, 3200000, 'Livestock - Finishing'));
  return s; };
const prop = (id, address) => ({ id, address, title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now });
const SEED = (o) => { const sales = (o && o.noSales) ? [] : SALES();
  return { properties: [prop(P1, 'RB 64 Band Street, Testville')],
    property_people: [{ id: 'pp1', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER.email, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
    agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], storage_objects: {},
    appraisal_views: [{ id: AV, property_id: P1, title: 'RB 64 Band Street, Testville: Market Appraisal', address: 'RB 64 Band Street, Testville', prepared_for: 'Robin', prepared_on: day(0), status: 'draft',
      created_by: TIM.email, created_at: now, updated_at: now, kind: 'standard', private_notes: '',
      setup: { v: 1, suburb: 'Testville', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'own', market: true },
      fields: { ranges: [{ key: 'A', option: 'Your home', involves: '', low: 620000, high: 660000 }], method: { name: 'Deadline sale', key: 'deadline', text: 'A deadline sale is recommended.' } },
      sections: [{ type: 'heading', text: 'The price opinion' }, { type: 'opinion' }] }],
    appraisal_comps: [], appraisal_media: [], appraisal_assets: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_drafts: [], ai_calls: [], tim_reviews: [], suburb_groups: [],
    market_months: MM(), market_sales: sales,
    sale_corrections: sales.length ? [{ id: 'SC1', sale_id: 'MS101', prop_key: 'sale:MS101', field: 'price', value: 460000, sold_on: on(1, 12), set_by: TIM.email, set_at: now, updated_at: now, cleared_at: null, note: 'RB: the right price', was: 9999000, was_source: 'reinz', was_at: now }] : [],
    property_notes: [] }; };
// the library holds more home sales than the published monthly totals, and the sentence says so plainly (the review of 6ca24e4)
const FILE = 'the Dunedin home sales McGuire Real Estate keeps on file.';
const MORE = ' That list usually holds more sales than the monthly totals above, so the price bands can add up to more homes than the "Homes sold" figure.';
const SENTENCE_BOTH = ' The middle half of sales and the price bands are worked out from ' + FILE + MORE;
const asHtml = t => t.replace(/"/g, '&quot;');   // as the report writes it into the page

(async () => {
  // ── first, without a browser: a month with no mark draws exactly as market-core.js did before 064 (0f6f33b) ──
  let coreOld = null; try { coreOld = execFileSync('git', ['show', '0f6f33b:onboarding/src/market-core.js'], { cwd: ROOT, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }); } catch (_) { coreOld = null; }
  expect(!!coreOld, 'market-core.js as it was at 0f6f33b is needed to compare with (git history)');
  if (coreOld) {
    const load = src => { const w = {}; new Function('window', src)(w); return w.MKT; };
    const O = load(coreOld), N = load(coreNow), unmarked = MM().map(m => { const o = Object.assign({}, m); delete o.id; delete o.source_url; delete o.updated_at; Object.keys(o).forEach(k => { if (o[k] == null) delete o[k]; }); return o; });
    const rg = [{ key: 'A', low: 620000, high: 660000 }];
    out.sameAsBefore = O.report(unmarked, rg, {}) === N.report(unmarked, rg, {}) && O.report(unmarked, [], {}) === N.report(unmarked, [], {});
    expect(out.sameAsBefore && N.report(unmarked, rg, {}).length > 1000, 'months with no mark: the report is character for character as before 064');
    // with marks, only the source line gains the sentence (the charts, tiles and legend are as the old code draws the same figures)
    const marked = unmarked.map(m => m.month === mon(1) ? Object.assign({}, m, { lower_quartile: 557500, upper_quartile: 752500, spread_from: 'library', bands: [{ to: 400000, count: 0 }, { from: 400000, to: 500000, count: 4 }], bands_from: 'library' }) : m);
    const a = N.report(marked, rg, {}), bOld = O.report(marked, rg, {});
    out.onlySentence = a === bOld.replace(/\.<\/p><\/div>$/, '.' + asHtml(SENTENCE_BOTH) + '</p></div>');
    expect(out.onlySentence, 'marked months: the only change is the sentence after the source line');
    const spreadOnly = unmarked.map(m => m.month === mon(1) ? Object.assign({}, m, { lower_quartile: 557500, upper_quartile: 752500, spread_from: 'library' }) : m);
    expect(N.report(spreadOnly, [], {}).includes('. The middle half of sales is worked out from ' + FILE + '</p></div>'), 'spread only: its own sentence');
    const bandsOnly = unmarked.map(m => m.month === mon(1) ? Object.assign({}, m, { bands: [{ to: 400000, count: 3 }], bands_from: 'library' }) : m);
    expect(N.report(bandsOnly, [], {}).includes('. The price bands are worked out from ' + asHtml(FILE + MORE) + '</p></div>'), 'bands only: its own sentence');
    // a library-marked band month that is not the one drawn (a newer month has its own bands) says nothing about bands
    const olderBands = unmarked.map(m => m.month === mon(2) ? Object.assign({}, m, { bands: [{ to: 400000, count: 3 }], bands_from: 'library' }) : m.month === mon(1) ? Object.assign({}, m, { bands: [{ to: 400000, count: 1 }] }) : m);
    expect(!/keeps on file/.test(N.report(olderBands, [], {})), 'the bands drawn are the source\'s own: no sentence about them');
  }

  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Not found|Failed to fetch|net::ERR|Agent only|row-level security/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 800);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const as = async (p, who, seed) => { await p.goto(OB + '?blank=1'); await p.evaluate(([w, s]) => { if (s) localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify(['agent-test@example.com']));
    if (w) localStorage.setItem('mocksession', JSON.stringify({ user: { id: w.id, email: w.email } })); else localStorage.removeItem('mocksession'); if (s) localStorage.setItem('mockdb', JSON.stringify(s)); }, [who, seed || null]); };
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `market_spread_${n}.png`), fullPage: true });
  // what the market report draws on the page
  const report = p => p.evaluate(() => { const r = document.querySelector('#apvDoc .mk-report'); if (!r) return null;
    const tiles = {}; r.querySelectorAll('.mk-tile').forEach(t => { tiles[t.querySelector('.k').textContent] = t.querySelector('.v').textContent + ' | ' + t.querySelector('.s').textContent; });
    return { spread: r.querySelectorAll('.mk-spread').length, tiles, src: (r.querySelector('.mk-src') || {}).textContent || '',
      bands: Array.from(r.querySelectorAll('.mk-band')).map(x => x.querySelector('.mk-band-lab').textContent + '=' + x.querySelector('.mk-band-n').textContent.replace(/\s*My range$/, '')),
      bandsCap: (r.querySelector('[data-chart="bands"] figcaption span') || {}).textContent || '' }; });
  const BANDS = ['Under $400K=0', '$400K to $500K=4', '$500K to $600K=10', '$600K to $700K=10', '$700K to $800K=10', '$800K to $1M=6', '$1M and over=0'];
  const srcBefore = 'Source: REINZ, figures to ' + mname(mon(1)) + ', gathered 5 January 2026.';

  // ── 1. Tim's draft: the band, the tile, the bands and the sentence, from the library's homes ──
  let X = await mk(390, 'light'), p = X.p;
  await as(p, TIM, SEED());
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1500);
  out.draft = await report(p);
  const r1 = out.draft || {};
  expect(r1.spread >= 1, 'the shaded band (middle half of sales) is drawn on the median chart');
  expect(r1.tiles['Middle half of sales'] === '$558K to $753K | ' + mname(mon(1)), 'the tile: the newest month\'s middle half, worked out from its 40 homes ($557,500 to $752,500): ' + JSON.stringify(r1.tiles));
  expect(JSON.stringify(r1.bands) === JSON.stringify(BANDS), 'Where sales landed: the counts of the 40 homes (Tim\'s corrected price used; the left-out home, the section and the livestock farm not counted): ' + JSON.stringify(r1.bands));
  expect(/^Homes sold in each price band, /.test(r1.bandsCap) && r1.bandsCap.includes(mname(mon(1))), 'the bands are the newest month\'s: ' + r1.bandsCap);
  expect(r1.src === srcBefore + SENTENCE_BOTH, 'the source line says where the middle half and the bands come from: ' + r1.src);
  // the months as the reader handed them: stored figures kept and unmarked; too few homes: nothing; the rest marked
  out.rm = await p.evaluate(async () => { const c = window.supabase.createClient(); const r = await c.rpc('agent_market_report_months'); return r.data; });
  const byM = {}; (out.rm || []).forEach(m => { byM[m.month] = m; });
  const A = byM[mon(4)] || {}, B = byM[mon(3)] || {}, C = byM[mon(2)] || {}, D = byM[mon(1)] || {};
  expect((out.rm || []).length === 4, 'one month per stored month');
  expect(A.lower_quartile === 480000 && A.upper_quartile === 720000 && !A.spread_from && !A.bands_from && JSON.stringify(A.bands) === '[{"to":500000,"count":5},{"from":500000,"count":15}]', 'a month with its own figures keeps them, unmarked: ' + JSON.stringify(A));
  expect(B.lower_quartile == null && !B.spread_from && !B.bands_from && JSON.stringify(B.bands) === '[]', 'fewer than 30 homes: no band and no bands: ' + JSON.stringify(B));
  expect(C.lower_quartile === 607500 && C.upper_quartile === 802500 && C.spread_from === 'library' && C.bands_from === 'library', 'a month of 40 homes: the library\'s middle half, marked: ' + JSON.stringify([C.lower_quartile, C.upper_quartile]));
  expect(D.lower_quartile === 557500 && D.upper_quartile === 752500 && D.bands.length === 7 && D.bands.reduce((s, x) => s + x.count, 0) === 40 && !('from' in D.bands[0]) && !('to' in D.bands[6]) && D.homes === undefined && D.id === undefined,
    'the newest month: Tim\'s corrected price used, the bands in the stored shape, no homes count or id passed on: ' + JSON.stringify(D));
  expect(!(await side(p)), 'the draft with the band: no sideways scroll at 390 px (light)'); await shot(p, 'draft_390_light');

  // ── 2. the reader failing: the stored months, exactly as before ──
  await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_market_report_months'));
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1500);
  out.fallback = await report(p);
  const r2 = out.fallback || {};
  expect(!!out.fallback && r2.spread === 0 && r2.tiles['Middle half of sales'] === '$480K to $720K | ' + mname(mon(4)) && JSON.stringify(r2.bands) === '["Under $500K=5","$500K and over=15"]'
    && r2.src === srcBefore && r2.tiles['Median sale price'] === '$650,000 | ' + mname(mon(1)),
    'the reader failing: the report from the stored months only (the one month with its own figures), no band, the source line as before: ' + JSON.stringify(r2));
  await p.evaluate(() => localStorage.removeItem('mockFailRpc'));

  // ── 3. the Market figures page: the preview through the reader, and the note under What is loaded ──
  await p.goto(PB + 'appraisals/market'); await wait(p, 1200);
  out.mkt = await p.evaluate(() => ({ lib: (document.querySelector('#mktLib') || {}).textContent || '', spread: document.querySelectorAll('#mktPreview .mk-spread').length, have: (document.querySelector('#mktHave') || {}).textContent || '' }));
  expect(out.mkt.lib === "The middle half of sales and the price bands are worked out from your Sales library's home sales, each time the report is drawn." && out.mkt.spread >= 1 && /4 months/.test(out.mkt.have),
    'Market figures: What is loaded still from the table, the note, and the preview with the band: ' + JSON.stringify(out.mkt));
  expect(!(await side(p)), 'Market figures with the band: no sideways scroll at 390 px');
  // "Leave out of appraisals" on a home of the newest month: the preview's bands follow at once (39 homes), and back again (40)
  const prevHomes = () => p.evaluate(() => Array.from(document.querySelectorAll('#mktPreview .mk-band-n')).reduce((s, x) => s + (parseInt(x.textContent, 10) || 0), 0));
  const flip = async () => { await p.evaluate(() => document.querySelector('[data-mkt-out="MS110"]').click()); await wait(p, 1200); };
  out.mktHomes = [await prevHomes()]; await flip(); out.mktHomes.push(await prevHomes()); await flip(); out.mktHomes.push(await prevHomes());
  expect(JSON.stringify(out.mktHomes) === '[40,39,40]', 'Market figures: leaving a home out, and counting it again, redraws the preview: ' + JSON.stringify(out.mktHomes));
  await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_market_report_months'));
  await p.goto(PB + 'appraisals/market'); await wait(p, 1200);
  out.mktFail = await p.evaluate(() => ({ lib: !!document.querySelector('#mktLib'), preview: !!document.querySelector('#mktPreview .mk-report'), spread: document.querySelectorAll('#mktPreview .mk-spread').length }));
  expect(!out.mktFail.lib && out.mktFail.preview && out.mktFail.spread === 0, 'Market figures with the reader failing: the preview from the stored months, no note: ' + JSON.stringify(out.mktFail));
  await p.evaluate(() => localStorage.removeItem('mockFailRpc'));

  // ── 4. Send: the sealed copy carries the spread; the vendor's view shows the band and the sentence ──
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1000);
  await p.evaluate(() => { const i = document.querySelector('#apRead'); if (i && !i.checked) i.click(); });
  await p.click('#apSendBtn'); await wait(p, 1500);
  let d = await db(p); const snap = (d.appraisal_snapshots || [])[0];
  const sm = snap ? snap.content.months : [];
  out.sealed = sm.map(m => [m.month, m.lower_quartile || null, m.spread_from || '', m.bands_from || ''].join(':'));
  expect(!!snap && sm.length === 4 && sm.filter(m => m.spread_from === 'library').length === 2 && sm.filter(m => m.bands_from === 'library').length === 2
    && JSON.stringify(sm.find(m => m.month === mon(1))) === JSON.stringify(D), 'sealed on Send: the same months the draft drew, the library\'s marked: ' + JSON.stringify(out.sealed));
  expect(!JSON.stringify(sm).includes('Band Street') && !sm.some(m => 'homes' in m), 'the sealed months hold monthly totals only, never a sale or its address');
  await as(p, null); await p.goto(OB + '?appraisal=' + AV); await wait(p, 800);
  await p.evaluate(() => localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'v-1', email: 'rb-owner@example.com' } })));
  await p.goto(OB); await wait(p, 1500);
  out.vendor = await report(p);
  const r4 = out.vendor || {};
  expect(r4.spread >= 1 && r4.tiles['Middle half of sales'] === '$558K to $753K | ' + mname(mon(1)) && JSON.stringify(r4.bands) === JSON.stringify(BANDS) && r4.src === srcBefore + SENTENCE_BOTH,
    'the vendor\'s sealed copy: the band, the tile, the bands and the sentence: ' + JSON.stringify(r4));
  expect(!(await side(p)), 'the vendor\'s copy with the band: no sideways scroll at 390 px'); await shot(p, 'vendor_390_light');
  // the reader is Tim's only
  out.vendorRpc = await p.evaluate(async () => { const c = window.supabase.createClient(); const r = await c.rpc('agent_market_report_months'); return { err: r.error && r.error.message, data: r.data || null }; });
  expect(out.vendorRpc.err === 'Agent only' && !out.vendorRpc.data, 'a vendor can\'t read the months through the reader: ' + JSON.stringify(out.vendorRpc));
  await X.ctx.close();

  // ── 5. no library sales: nothing marked, the sealed copy and the vendor's view draw the source line exactly as before ──
  X = await mk(390, 'light'); p = X.p;
  await as(p, TIM, SEED({ noSales: true }));
  await p.goto(PB + 'appraisals/' + AV + '/send'); await wait(p, 1000);
  await p.evaluate(() => { const i = document.querySelector('#apRead'); if (i && !i.checked) i.click(); });
  await p.click('#apSendBtn'); await wait(p, 1500);
  d = await db(p); const snap2 = (d.appraisal_snapshots || [])[0];
  expect(!!snap2 && snap2.content.months.length === 4 && !snap2.content.months.some(m => m.spread_from || m.bands_from), 'no library homes: nothing marked in the sealed months');
  await as(p, null); await p.goto(OB + '?appraisal=' + AV); await wait(p, 800);
  await p.evaluate(() => localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'v-1', email: 'rb-owner@example.com' } })));
  await p.goto(OB); await wait(p, 1500);
  out.vendorPlain = await report(p);
  const r5 = out.vendorPlain || {};
  expect(r5.src === srcBefore && r5.tiles['Middle half of sales'] === '$480K to $720K | ' + mname(mon(4)) && JSON.stringify(r5.bands) === '["Under $500K=5","$500K and over=15"]',
    'a copy with no mark: the source line exactly as before, and the stored month\'s own figures: ' + JSON.stringify(r5));
  await X.ctx.close();

  // ── 6. dark: the draft with the band, 390 px and wide ──
  X = await mk(390, 'dark'); p = X.p;
  await as(p, TIM, SEED());
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1500);
  const r6 = (await report(p)) || {};
  expect(r6.spread >= 1 && r6.src === srcBefore + SENTENCE_BOTH, 'dark: the same report');
  expect(!(await side(p)), 'the draft with the band: no sideways scroll at 390 px (dark)'); await shot(p, 'draft_390_dark');
  await X.ctx.close();
  X = await mk(1280, 'dark'); p = X.p;
  await as(p, TIM, SEED());
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1500);
  expect(((await report(p)) || {}).spread >= 1 && !(await side(p)), 'wide, dark: the band, no sideways scroll'); await shot(p, 'draft_1280_dark');
  await X.ctx.close();

  // ── 7. the guards (the review of 6ca24e4): a part-gathered month, a median outside the middle half, one stored quartile, a tie ──
  X = await mk(390, 'light'); p = X.p;
  { const s7 = SEED({ noSales: true }); sid = 500;
    const m7 = (k, o) => Object.assign({ id: 'mm7' + k, area: 'Dunedin', month: mon(k), median: 650000, lower_quartile: null, upper_quartile: null, sales: 45, days_to_sell: 30, bands: [], source: 'reinz', source_url: null, gathered_at: GOT, updated_at: GOT }, o);
    // m4: 100 sales stored against 40 library homes (part-gathered); m3: the stored median above the library's middle half; m2: one
    // stored quartile only; m1: 42 homes placed so both quartiles land exactly on a half dollar (500000.5 and 700002.5)
    s7.market_months = [m7(4, { sales: 100 }), m7(3, { median: 900000 }), m7(2, { lower_quartile: 400000 }), m7(1, { median: 600000, sales: 42 })];
    const sales7 = []; for (const k of [4, 3, 2]) for (let i = 1; i <= 40; i++) sales7.push(sale(k, 10, 450000 + i * 10000, 'House'));
    const tie = []; for (let i = 0; i < 42; i++) tie.push(400000 + i * 10000); tie[11] = 500002; tie[30] = 700001; tie[31] = 700003;
    tie.forEach(pr => sales7.push(sale(1, 10, pr, 'House')));
    s7.market_sales = sales7; await as(p, TIM, s7); }
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1500);
  out.guards = await p.evaluate(async () => { const c = window.supabase.createClient(); const r = await c.rpc('agent_market_report_months'); return (r.data || []).map(m => [m.lower_quartile == null ? null : m.lower_quartile, m.upper_quartile == null ? null : m.upper_quartile, m.spread_from || '', m.bands_from || '', (m.bands || []).length]); });
  const [g4, g3, g2, g1] = out.guards.concat([[], [], [], []]);
  expect(JSON.stringify(g4) === '[null,null,"","",0]', 'a month whose library homes are under half its stored sales (part-gathered): nothing worked out: ' + JSON.stringify(g4));
  expect(JSON.stringify(g3) === '[null,null,"","",0]', 'a month whose stored median sits outside the library\'s middle half: nothing worked out: ' + JSON.stringify(g3));
  expect(JSON.stringify(g2) === '[557500,752500,"library","library",7]', 'a month with one stored quartile only: the library\'s pair, marked, never one of each: ' + JSON.stringify(g2));
  expect(JSON.stringify(g1) === '[500000,700002,"library","library",7]', 'a quartile landing exactly on a half dollar rounds to the even dollar, as the database does: ' + JSON.stringify(g1));
  await X.ctx.close();

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); process.exit(1); });
