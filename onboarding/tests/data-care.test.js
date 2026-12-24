// Data care (migration 095, DATA-CARE-PLAN.md bundle A), against the mock database, with invented data only (every address and suburb RB).
// 1a: one spelling per suburb: the library's search and suburb groups, a draft's past year and its comparables, a group saved, and the
// names an update says. The page's own copy of the rule (APPR.oneSuburb) runs the same list as data-care-rollback.sql.
// The database side is proved in data-care-rollback.sql; this file proves the page and that the mock answers as the database does.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString(), weekAgo = new Date(Date.now() - 7 * 864e5).toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const TIM = 'agent-test@example.com', VENDOR = 'rb-owner@example.com';
// invented photos: plain coloured panels with a number, as data addresses
const pic = (n, c) => 'data:image/svg+xml;base64,' + Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="800"><rect width="1200" height="800" fill="${c}"/><text x="600" y="440" font-size="160" text-anchor="middle" fill="#fff" font-family="sans-serif">RB ${n}</text></svg>`).toString('base64');
const sale = (i, suburb, ago, price, address, type, x) => Object.assign({ id: 'MS' + i, suburb, sold_on: day(ago), price, address, bedrooms: 3, bathrooms: 1, floor_m2: 110, land_m2: 600, property_type: type, days_to_sell: 20,
  method: '', living_areas: null, listing_id: null, photos: [], photos_earlier: false, field_sources: {}, source: 'reinz', source_ref: 'RB-R' + i, gathered_at: weekAgo, left_out: false, created_at: weekAgo, updated_at: weekAgo }, x || {});
const SALES = [
  sale(1, 'Saint Rbton', 10, 600000, '1 Rbdc Street', 'House', { listing_id: 'RB-L-1', photos: [{ path: 'sales/reinz/990001/ab01.jpg', position: 1 }, { path: 'sales/reinz/990001/ab02.jpg', position: 2 }] }),
  sale(2, 'Saint Rbton', 20, 640000, '2 Rbdc Street', 'House', { bathrooms: null }),
  sale(3, 'Rbvale', 25, 500000, '3 Rbdc Street', 'House'),
  sale(4, 'Rbtown', 40, 910000, '4 Rbdc Street', 'House')];
const SO = { 'sales/reinz/990001/ab01.jpg': { size: 200000, mime: 'image/jpeg', bucket: 'sales-library', url: pic(1, '#3d6b8c') }, 'sales/reinz/990001/ab02.jpg': { size: 210000, mime: 'image/jpeg', bucket: 'sales-library', url: pic(2, '#7a5c3d') } };
const SETUP = { v: 1, suburb: 'St Rbton', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const comp = (id, av, pos, x) => Object.assign({ id, appraisal_id: av, position: pos, shown: true, status: 'sold', address: '1 Rbdc Street, St Rbton', suburb: 'Saint Rbton', price: 600000, sold_on: day(10), listed_on: null, method: 'Deadline sale', days_to_sell: 20,
  bedrooms: 3, bathrooms: 1, living_areas: 2, floor_m2: 110, land_m2: 600, cv: null, agency: 'RB Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false, private_note: '', ring: 'suburb', distance_m: 100,
  source: 'reinz', source_ref: 'RB-R1', source_url: null, gathered_at: weekAgo, photo_hints: [], sale_id: null, created_at: weekAgo, updated_at: weekAgo }, x || {});
const SNAP = { id: 'SNAP1', appraisal_id: 'AVS', chain_id: 'AVS', property_id: 'P1', version: 1, content: { v: 1, comps: [{ id: 'CS1', price: 600000, bedrooms: 3, address: '1 Rbdc Street, St Rbton' }] }, paths: [], recipients: [VENDOR], left_out: [], sent_by: TIM, sent_at: weekAgo, sealed_at: weekAgo, files: [], seal_sha256: 'RB-SEAL' };
const SEED = () => ({ properties: [
    { id: 'P1', address: '9 Rbhome Street, Rbvale', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now },
    { id: 'P2', address: '12 Rbtest St, Rbvale, Dunedin 9010', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: 'PP1', property_id: 'P1', position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: VENDOR, phone: '', role: 'owner', source: 'agreement', name_from: 'agreement', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  appraisal_views: [
    { id: 'AVM', property_id: 'P1', title: 'x', address: '9 Rbhome Street, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] },
    { id: 'AVS', property_id: 'P1', title: 'y', address: '9 Rbhome Street, Rbvale', prepared_for: 'Robin', prepared_on: day(7), status: 'sent', created_by: TIM, created_at: weekAgo, updated_at: weekAgo, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [comp('C1', 'AVM', 1, { sale_id: 'MS1' }), comp('CS1', 'AVS', 1)],
  appraisal_snapshots: [SNAP], appraisal_media: [], storage_objects: SO, appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [],
  suburb_groups: [{ id: 'G1', name: 'RB homes area', kind: 'never_mix', mode: 'one_suburb', suburbs: ['Saint Rbton', 'Rbvale'], note: '', created_at: now, updated_at: now }],
  market_months: [], market_sales: SALES, sale_corrections: [], property_notes: [], storage_alerts: [] });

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
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `data_care_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  // a call straight to the database, as another request would make it (the mock behind the page)
  const rpc = (p, name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);

  let X = await mk(390), p = X.p;
  await signIn(p, TIM, SEED());
  // ═══ 1a: one spelling per suburb ═══
  // the page's own copy of the rule: the same names as the database's
  out.one = await p.evaluate(() => ['St Rbton', 'St. Rbton', 'saint  rbton', ' ST Rbton ', 'Rbvale', 'Stadium Rb', 'East St Rbton', '', null].map(x => window.APPR.oneSuburb(x)));
  expect(out.one.join('|') === 'Saint Rbton|Saint Rbton|Saint rbton|Saint Rbton|Rbvale|Stadium Rb|East St Rbton||', 'the one spelling: ' + JSON.stringify(out.one));
  out.core = await p.evaluate(() => { const A = window.APPR, G = [{ id: 'g', name: 'g', mode: 'one_suburb', suburbs: ['St Rbton', 'Rbvale', 'Saint Rbton'] }], T = [{ id: 'a', suburbs: [], is_default: true }, { id: 'b', suburbs: ['St. Rbton'] }];
    const cr = sub => A.compsRule([{ id: '1', shown: true, status: 'sold', address: '1 Rbdc Street', suburb: sub, price: 1, sold_on: '2026-12-01' }], { today: '2026-12-20', suburb: 'Rbvale', groups: [{ id: 'n', name: 'RB never', mode: 'never_mix', suburbs: ['St Rbton'] }] }).items.some(i => /never-mix group \(RB never\)/.test(i.text));
    return { joined: A.joinedSuburbs('st Rbton', G), tpl: A.suggestTemplate(T, 'Saint Rbton').id, never: [cr('Saint Rbton'), cr('St Rbton'), cr('Rbvale')] }; });
  expect(JSON.stringify(out.core) === JSON.stringify({ joined: ['Saint Rbton', 'Rbvale'], tpl: 'b', never: [true, true, false] }), 'joined suburbs, the template and the never-mix check: ' + JSON.stringify(out.core));
  // the library: typed the short way, and by its group
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  const addrs = () => p.evaluate(() => Array.from(document.querySelectorAll('#slList .sl-item strong')).map(x => x.textContent).join('|'));
  out.search = {}; for (const q of ['st rbton', 'St. Rbton', 'saint rbton', '1 rbdc street st rb']) { await p.fill('#slQ', q); await p.click('#slGo'); await wait(p, 600); out.search[q] = await addrs(); }
  expect(out.search['st rbton'] === '1 Rbdc Street|2 Rbdc Street' && out.search['St. Rbton'] === out.search['st rbton'] && out.search['saint rbton'] === out.search['st rbton'] && out.search['1 rbdc street st rb'] === '1 Rbdc Street', 'the search finds it however it is typed: ' + JSON.stringify(out.search));
  expect(!(await side(p)), 'the library: no sideways scroll at 390'); await shot(p, 'search_390_light');
  await p.click('#slClear'); await wait(p, 600); await p.click('.sl-more summary'); await p.selectOption('#slGroup', 'G1'); await wait(p, 700);
  out.group = await addrs(); expect(out.group === '1 Rbdc Street|2 Rbdc Street|3 Rbdc Street', 'the suburb group: ' + out.group);
  // a draft written for "St Rbton": every sale of the suburb, under the one spelling
  out.year = (await rpc(p, 'agent_appraisal_suburb_sales', { p_id: 'AVM' })).data;
  expect(out.year && out.year.rows.length === 3 && out.year.area === 'Saint Rbton and Rbvale', 'a draft for St Rbton counts all three: ' + JSON.stringify(out.year && [out.year.area, out.year.rows.length]));
  // a group Tim saves: once each, in the one spelling
  await p.goto(PB + 'appraisals/AVM/comps'); await wait(p, 1500);
  out.groupSave = await p.evaluate(async () => { const sb = window.supabase.createClient(); await sb.from('suburb_groups').update({ suburbs: ['St Rbton', 'Rbvale', 'saint rbton'] }).eq('id', 'G1').select(); return JSON.parse(localStorage.getItem('mockdb')).suburb_groups[0].suburbs; });
  expect(JSON.stringify(out.groupSave) === '["Saint Rbton","Rbvale"]', 'a group holds it once: ' + JSON.stringify(out.groupSave));
  // filed, corrected and looked up: the one spelling
  const imp = (sales, x) => rpc(p, 'agent_sales_import', { p_batch: Object.assign({ format: 'mre.sales/1', source: 'reinz', sales }, x || {}) });
  out.filed = await imp([{ address: '5 Rbdc Street', suburb: 'st. Rbton', sold_on: day(3), price: 700000, property_type: 'House' }, { address: '6 Rbdc Street', suburb: 'Mt Rbpeak', sold_on: day(3), price: 710000 }, { address: '7 Rbdc Street', suburb: 'Mount Rbpeak', sold_on: day(3), price: 720000 }]);
  let D = await db(p); expect(D.market_sales.find(s => s.address === '5 Rbdc Street').suburb === 'Saint Rbton', 'filed as Saint');
  await rpc(p, 'agent_sale_correct', { p_id: 'MS4', p_field: 'suburb', p_value: 'St  Rbton', p_note: '' }); D = await db(p);
  expect(D.sale_corrections.find(c => c.field === 'suburb' && !c.cleared_at).value === 'Saint Rbton', 'his correction as Saint');
  out.names = (await rpc(p, 'agent_sales_suburb_names', { p_since: new Date(Date.now() - 36e5).toISOString() })).data;
  expect(JSON.stringify(out.names.lookalikes.map(g => g.map(x => x.name))) === '[["Mount Rbpeak","Mt Rbpeak"]]' && out.names.new_names.map(x => x.name).join('|') === 'Mount Rbpeak|Mt Rbpeak', 'the names to say: ' + JSON.stringify(out.names));
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 2));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash: ' + e] }, null, 2)); process.exit(1); });
