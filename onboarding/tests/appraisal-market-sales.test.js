// The Market figures screen's stored sales and Tim's "Leave out of appraisals" switch (migration 040, Tim 30 November 2026: "Agreed,
// res homes only"), against the mock database, with invented data only. Every stored sale is listed for Tim, newest first; a lifestyle
// block or a section is marked as never counted; a home sold for under half the usual price in its area is flagged, and nothing is
// hidden until Tim switches it off. Switching it off takes it out of the appraisal's "Every home sold in ..." section; importing a
// newer pack keeps his choice; a vendor can't set it. No sideways scroll at 390 px, light and dark. Screenshots: tests/out/market_sales_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const TIM = 'agent-test@example.com';
const sale = (i, suburb, ago, price, address, type) => ({ id: 'MS' + i, suburb, sold_on: day(ago), price, address, bedrooms: 3, bathrooms: 1, floor_m2: 110, land_m2: 600, property_type: type, days_to_sell: 20, source: 'reinz', source_ref: 'RB-R' + i, gathered_at: now });
const SALES = [sale(1, 'Rbvale', 10, 600000, 'RB 1 Home Road, Rbvale', 'house'), sale(2, 'Rbhill', 20, 620000, 'RB 2 Hill Road, Rbhill', 'House'), sale(3, 'Rbvale', 30, 580000, 'RB 3 Unit Road, Rbvale', 'unit'),
  sale(4, 'Rbvale', 40, 610000, 'RB 4 Blank Road, Rbvale', ''), sale(5, 'Rbvale', 15, 1450000, 'RB 5 Lifestyle Road, Rbvale', 'lifestyle'), sale(6, 'Rbhill', 25, 250000, 'RB 6 Section Road, Rbhill', 'section'),
  sale(7, 'Rbvale', 5, 93000, 'RB 7 Token Road, Rbvale', 'house'),
  // older than the past year: stored and counted, not listed
  sale(8, 'Rbvale', 400, 500000, 'RB 8 Old Road, Rbvale', 'house')];
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: 'P1', address: 'RB 9 Home Street, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  appraisal_views: [{ id: 'AVM', property_id: 'P1', title: 'x', address: 'RB 9 Home Street, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [{ id: 'C1', appraisal_id: 'AVM', position: 1, shown: true, status: 'sold', address: 'RB 1 Home Road, Rbvale', suburb: 'Rbvale', price: 600000, sold_on: day(10), listed_on: null, method: 'Private treaty', days_to_sell: 20, bedrooms: 3, bathrooms: 1, floor_m2: 110, land_m2: 600, cv: null, agency: 'RB Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false, private_note: '', ring: 'suburb', distance_m: 100, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }],
  appraisal_media: [], storage_objects: {}, appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [],
  suburb_groups: [{ id: 'G1', name: 'RB homes area', kind: 'never_mix', mode: 'one_suburb', suburbs: ['Rbvale', 'Rbhill'], note: '', created_at: now, updated_at: now }],
  market_months: [], market_sales: SALES });

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `market_sales_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const list = p => p.evaluate(() => Array.from(document.querySelectorAll('#mktSales .mkt-sale')).map(li => ({ id: li.dataset.sale, addr: li.querySelector('strong').textContent, low: !!li.querySelector('.mkt-lowflag'), lowText: (li.querySelector('.mkt-lowflag') || {}).textContent || '',
    nothome: !!li.querySelector('.mkt-nothome'), sw: !!li.querySelector('[data-mkt-out]'), on: !!(li.querySelector('[data-mkt-out]') || {}).checked, shown: li.offsetParent !== null })));
  const subRows = p => p.evaluate(() => Array.from(document.querySelectorAll('#apvDoc .apv-suburb tbody tr')).map(r => r.children[1].textContent.replace(/^Comparable \d+ /, '')));

  let X = await mk(390), p = X.p;
  await signIn(p, TIM, SEED());
  // ── the appraisal before Tim does anything: homes only, the token sale still counted (a flag never hides anything) ──
  await p.goto(PB + 'appraisals/AVM'); await wait(p, 1500);
  out.before = await subRows(p);
  expect(out.before.join('|') === 'RB 7 Token Road, Rbvale|RB 1 Home Road, Rbvale|RB 2 Hill Road, Rbhill|RB 3 Unit Road, Rbvale|RB 4 Blank Road, Rbvale', 'homes only (a blank type counts), lifestyle and section never; the token sale counted until Tim says: ' + JSON.stringify(out.before));
  out.heading = await p.evaluate(() => (document.querySelector('#apvDoc .apv-suburb h2') || {}).textContent);
  expect(out.heading === 'Every home sold in Rbvale and Rbhill in the past year', 'the heading says homes: ' + out.heading);

  // ── the Market figures screen ──
  await p.goto(PB + 'appraisals/market'); await wait(p, 1200);
  out.list = await list(p);
  expect(out.list.map(x => x.addr).join('|') === 'RB 7 Token Road, Rbvale|RB 1 Home Road, Rbvale|RB 5 Lifestyle Road, Rbvale|RB 2 Hill Road, Rbhill|RB 6 Section Road, Rbhill|RB 3 Unit Road, Rbvale|RB 4 Blank Road, Rbvale' && out.list.every(x => x.shown),
    'every stored sale listed, newest first, none hidden: ' + JSON.stringify(out.list.map(x => x.addr)));
  const tok = out.list.find(x => x.addr === 'RB 7 Token Road, Rbvale') || {};
  expect(tok.low && tok.lowText === 'Well below the usual prices here (under half the $600,000 median of homes in Rbvale and Rbhill this past year): possibly not a market sale.' && tok.sw && !tok.on && out.list.filter(x => x.low).length === 1,
    'only the token sale is flagged, in plain words, and its switch is off until Tim moves it: ' + JSON.stringify(tok));
  expect(out.list.filter(x => x.nothome).map(x => x.addr).join('|') === 'RB 5 Lifestyle Road, Rbvale|RB 6 Section Road, Rbhill' && out.list.filter(x => x.nothome).every(x => !x.sw), 'the lifestyle block and the section: marked never counted, with no switch');
  out.count = await p.textContent('#mktCount');
  expect(out.count === '8 individual sales stored. Their addresses are for you only.' && !out.list.some(x => /Old Road/.test(x.addr)), 'the count is every sale stored (from the database, never cut by the row limit); the list is the past 12 months only: ' + out.count);
  out.text = await p.evaluate(() => document.querySelector('#mktSales').innerText);
  expect(/One sale is flagged below for you to look at\./.test(out.text) && /Appraisals count homes only/.test(out.text) && /past 12 months' sales, the ones appraisals use, newest first; older sales stay stored/.test(out.text), 'the list explains itself: ' + out.text.slice(0, 300));
  expect(!(await side(p)), 'Market figures with the sales: no sideways scroll at 390'); await shot(p, '390_light');

  // ── Tim leaves the token sale out ──
  await p.click('label:has(#mktOut-MS7)'); await wait(p, 600);
  let d = await db(p); const r7 = d.market_sales.find(x => x.id === 'MS7');
  out.note = await p.textContent('#mktOutNote-MS7');
  expect(r7.left_out === true && r7.left_out_by === TIM && r7.left_out_at && /Left out of appraisals from now on\. Copies already sent stay as they were\./.test(out.note), 'the switch saves, with who and when: ' + JSON.stringify([r7.left_out, r7.left_out_by, out.note]));
  await p.goto(PB + 'appraisals/AVM'); await wait(p, 1500);
  out.after = await subRows(p);
  expect(out.after.join('|') === 'RB 1 Home Road, Rbvale|RB 2 Hill Road, Rbhill|RB 3 Unit Road, Rbvale|RB 4 Blank Road, Rbvale', 'left out: gone from the appraisal: ' + JSON.stringify(out.after));

  // ── a newer pack with the same sale keeps Tim's choice ──
  await p.goto(PB + 'appraisals/market'); await wait(p, 1200);
  await p.fill('#mktPack', JSON.stringify({ format: 'mre.market/1', gathered_at: now, months: [], sales: [{ suburb: 'Rbvale', sold_on: day(5), price: 93500, address: 'RB 7 Token Road, Rbvale', ref: 'RB-R7', property_type: 'house' }] }));
  await p.click('#mktImport'); await wait(p, 900);
  d = await db(p); const r7b = d.market_sales.find(x => x.id === 'MS7');
  out.reimport = { price: r7b.price, left_out: r7b.left_out, n: d.market_sales.length, on: (await list(p)).find(x => x.id === 'MS7').on };
  expect(out.reimport.price === 93500 && out.reimport.left_out === true && out.reimport.n === 8 && out.reimport.on, 're-import: the sale updated in place and still left out: ' + JSON.stringify(out.reimport));
  // a pack with no REINZ reference that corrects the left-out sale's price comes in as a new row: it counts, and the list flags it
  await p.fill('#mktPack', JSON.stringify({ format: 'mre.market/1', gathered_at: now, months: [], sales: [{ suburb: 'Rbvale', sold_on: day(5), price: 93250, address: 'RB 7 Token Road (corrected), Rbvale', property_type: 'house' }] }));
  await p.click('#mktImport'); await wait(p, 900);
  out.same = (await list(p)).filter(x => /corrected/.test(x.addr)).map(x => x.addr + ':' + (x.sw && !x.on));
  out.sameText = await p.evaluate(() => (document.querySelector('.mkt-sameflag') || {}).textContent || '');
  expect(out.same.length === 1 && /:true$/.test(out.same[0]) && out.sameText === 'Possibly the same sale as one you left out (same suburb, same day). If so, leave this one out too.', 'a corrected copy with no reference: flagged as possibly the same sale, not hidden: ' + JSON.stringify([out.same, out.sameText]));
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.market_sales = d.market_sales.filter(x => !/corrected/.test(x.address)); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'appraisals/market'); await wait(p, 1200);
  // and back on
  await p.click('label:has(#mktOut-MS7)'); await wait(p, 600);
  d = await db(p); expect(d.market_sales.find(x => x.id === 'MS7').left_out === false && /Counted on appraisals again\./.test(await p.textContent('#mktOutNote-MS7')), 'switched back: counted again');
  // no signal: the switch goes back and says so
  await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_market_sale_leave_out'));
  await p.click('label:has(#mktOut-MS7)'); await wait(p, 600);
  out.fail = { on: await p.$eval('#mktOut-MS7', e => e.checked), note: await p.textContent('#mktOutNote-MS7'), db: (await db(p)).market_sales.find(x => x.id === 'MS7').left_out };
  expect(!out.fail.on && /^Not saved/.test(out.fail.note) && out.fail.db === false, 'no signal: the switch goes back, said plainly: ' + JSON.stringify(out.fail));
  await p.evaluate(() => localStorage.removeItem('mockFailRpc'));
  await X.ctx.close();

  // ── dark, wide ──
  X = await mk(1280, 'dark'); p = X.p; await signIn(p, TIM, SEED());
  await p.goto(PB + 'appraisals/market'); await wait(p, 1200);
  expect((await list(p)).length === 7 && !(await side(p)), 'wide, dark: the list, no sideways scroll'); await shot(p, '1280_dark');
  await X.ctx.close();

  // ── a vendor: no switch, no list ──
  X = await mk(390); p = X.p; await signIn(p, 'rb-owner@example.com', SEED());
  await p.goto(PB); await wait(p, 600);
  out.vendor = await p.evaluate(async () => { const c = window.supabase.createClient(); const a = await c.rpc('agent_market_sale_leave_out', { p_id: 'MS7', p_left_out: true }); const l = await c.rpc('agent_market_sales_review'); return { a: a.error && a.error.message, l: l.error && l.error.message, data: !!(a.data || l.data) }; });
  d = await db(p);
  expect(out.vendor.a === 'Agent only' && out.vendor.l === 'Agent only' && !out.vendor.data && !d.market_sales.find(x => x.id === 'MS7').left_out, 'a vendor can\'t set the switch or read the list: ' + JSON.stringify(out.vendor));
  await X.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); process.exit(1); });
