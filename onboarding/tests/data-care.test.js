// Data care (migration 095, DATA-CARE-PLAN.md bundle A), against the mock database, with invented data only (every address and suburb RB).
// 1a: one spelling per suburb: the library's search and suburb groups, a draft's past year and its comparables, a group saved, and the
// names an update says. The page's own copy of the rule (APPR.oneSuburb) runs the same list as data-care-rollback.sql.
// 1b, 1f: the import given a sale's id, the dry run, a date REINZ moved, and an update after failures.
// 1c, 1d: what held sales are still missing, and a sale looked at once.
// 1e: the update's new steps, taken from SALES-UPDATE-RUN.md and run on invented rows.
// 13: a send refused by the database for the contact line in the advertisement.
// 14: the same library photo from two tabs: filed once, no stray file, and nothing said to have failed.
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
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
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
  // ═══ 1b: a sale named by its id, a dry run, and what changed ═══
  await signIn(p, TIM, SEED()); await p.goto(PB + 'appraisals/sales/MS1'); await wait(p, 900);
  await rpc(p, 'agent_sale_correct', { p_id: 'MS1', p_field: 'bedrooms', p_value: 4, p_note: '' });
  const drop = d => { const o = JSON.parse(JSON.stringify(d)); return JSON.stringify([o.market_sales, o.sale_corrections, o.appraisal_comps, o.property_notes]); };
  const was = drop(await db(p)), batch = [{ sale_id: 'MS1', address: '1 Rbdc Street', suburb: 'St Rbton', sold_on: day(8), price: 610000, bedrooms: 2, method: '', days_to_sell: null }, { sale_id: '00000000-0000-4000-8000-000000000001', address: '9 Rbdc Street', suburb: 'Rbvale', sold_on: day(2), price: 1 }, { sale_id: null, address: '9 Rbdc Street', suburb: 'Rbvale', sold_on: day(2), price: 1 }, { sale_id: 'MS1', price: 2 }, { address: '10 Rbdc Street', suburb: 'Rbvale', sold_on: day(2), price: 500000, property_type: 'House' }];
  out.dry = (await imp(batch, { dry_run: true })).data;
  expect(drop(await db(p)) === was, 'a dry run leaves nothing behind');
  expect(out.dry.dry_run === true && out.dry.added === 1 && out.dry.updated === 1 && out.dry.ids.length === 1 && out.dry.outcomes[4].id === null && out.dry.skipped.map(x => x.why).join('|') === "That sale isn't stored|The sale_id isn't a stored sale's id|That sale is in this batch twice", 'the dry run\'s answer: ' + JSON.stringify(out.dry.skipped));
  expect(JSON.stringify(out.dry.outcomes[0].fields) === JSON.stringify([{ field: 'sold_on', from: day(10), to: day(8), corrected: false }, { field: 'price', from: 600000, to: 610000, corrected: false }, { field: 'bedrooms', from: 3, to: 2, corrected: true }]), 'what would change: ' + JSON.stringify(out.dry.outcomes[0].fields));
  out.real = (await imp(batch)).data; D = await db(p);
  expect(out.real.dry_run === false && out.real.added === 1 && JSON.stringify(out.real.outcomes[0]) === JSON.stringify(out.dry.outcomes[0]) && D.market_sales.length === 5, 'the real one does the same: ' + JSON.stringify(out.real));
  const m1 = D.market_sales.find(s => s.id === 'MS1'), c1 = D.sale_corrections.find(c => c.field === 'bedrooms' && !c.cleared_at), k1 = D.appraisal_comps.find(c => c.id === 'C1'), ks = D.appraisal_comps.find(c => c.id === 'CS1');
  expect(m1.sold_on === day(8) && m1.price === 610000 && m1.method === '' && m1.days_to_sell === 20 && m1.created_at === weekAgo && c1.sold_on === day(8) && k1.sold_on === day(8) && k1.bedrooms === 4 && k1.price === 610000 && ks.price === 600000 && ks.sold_on === day(10), 'the date, his correction and the draft moved; the sent one, the blanks and the filed time stayed: ' + JSON.stringify([m1, c1, k1]));
  // the sale's page shows the new date and price, and his bedrooms
  await p.goto(PB + 'appraisals/sales/MS1'); await wait(p, 1000); out.page = await p.textContent('#slSale');
  expect(/\$610,000/.test(out.page) && /REINZ said 2, you said 4/.test(out.page) && !(await side(p)), 'the sale\'s page'); await shot(p, 'redated_390_light');
  out.bad = [(await imp([], { dry_run: 'true' })).error, (await imp([{ sale_id: 'MS2', sold_on: day(8), address: '2 Rbdc Street' }, { sale_id: 'MS3', land_m2: 700 }])).data.updated];
  expect(out.bad[0] && out.bad[0].message === 'dry_run must be true or false' && out.bad[1] === 2, 'a dry run is asked for in so many words: ' + JSON.stringify(out.bad));
  // ═══ 1f: after updates that failed ═══
  const start = async runs => { await p.evaluate(r => { localStorage.setItem('mockSalesNow', '2026-12-19T06:00:00Z'); const d = JSON.parse(localStorage.getItem('mockdb')); d.sales_runs = r; localStorage.setItem('mockdb', JSON.stringify(d)); }, runs); await p.reload(); await wait(p, 700); return (await rpc(p, 'agent_sales_run_start', { p_trigger: 'hand' })).data; };
  const run = (id, status, from, to, at) => ({ id, trigger: 'saturday', status, started_at: at, finished_at: at, from_month: from, to_month: to, months: [], error: status === 'failed' ? 'RB' : '', created_at: at });
  out.f1 = await start([run('a', 'finished', '2026-11-01', '2026-12-01', '2026-12-12T06:00:00Z')]); out.f2 = await start([run('a', 'finished', '2026-06-01', '2026-07-01', '2026-07-25T06:00:00Z'), run('b', 'failed', '2026-09-01', '2026-10-01', '2026-10-10T06:00:00Z'), run('c', 'failed', '2026-10-01', '2026-11-01', '2026-11-14T06:00:00Z')]);
  expect(out.f1.from_month === '2026-09-01' && out.f1.to_month === '2026-12-01' && out.f2.from_month === '2026-07-01' && out.f2.to_month === '2026-12-01', 'three months back (129), and after failures from the month the last finished update reached: ' + JSON.stringify([out.f1.from_month, out.f2.from_month]));
  await p.evaluate(() => localStorage.removeItem('mockSalesNow'));
  // ═══ 1c, 1d: what held sales are missing (homes for bathrooms), and a sale looked at once ═══
  const S1 = SEED(); S1.market_sales = [sale(1, 'Rbvale', 1, 600000, '1 Rbdc Street', 'House', { bathrooms: null }), sale(2, 'Rbvale', 2, 610000, '2 Rbdc Street', 'House', { bathrooms: null, photos: S1.market_sales[0].photos }), sale(3, 'Rbvale', 3, 620000, '3 Rbdc Street', 'Section', { bathrooms: null }), sale(4, 'Rbvale', 4, 630000, '4 Rbdc Street', 'House', { bathrooms: null, from_comps: true }), sale(5, 'Rbvale', 5, 640000, '5 Rbdc Street', 'House', { photos: S1.market_sales[0].photos })];
  await signIn(p, TIM, S1); await p.goto(PB + 'appraisals/sales'); await wait(p, 900);
  const gaps = async n => (await rpc(p, 'agent_sales_gaps', n ? { p_limit: n } : {})).data, brief = g => g.sales.map(x => x.id + ':' + x.needs.join('+')).join('|');
  out.gaps = await gaps(); expect(brief(out.gaps) === 'MS1:bathrooms+photos|MS2:bathrooms|MS3:photos' && out.gaps.left.sales === 3 && out.gaps.left.bathrooms === 2 && out.gaps.left.photos === 2, 'the list: ' + JSON.stringify(out.gaps));
  expect(brief(await gaps(1)) === 'MS1:bathrooms+photos', 'at most so many');
  out.fill = (await imp([{ sale_id: 'MS1', blanks_only: true, bathrooms: 2, price: 5, sold_on: day(30), looked: ['bathrooms', 'photos'] }, { sale_id: 'MS2', blanks_only: true, looked: ['bathrooms'] }, { sale_id: 'MS3', blanks_only: true, photos: [{ path: 'sales/reinz/990001/ab01.jpg' }], looked: ['photos'] }, { address: '6 Rbdc Street', suburb: 'Rbvale', sold_on: day(1), price: 5, blanks_only: true }])).data;
  D = await db(p); const G = id => D.market_sales.find(s => s.id === id);
  expect(G('MS1').bathrooms === 2 && G('MS1').price === 600000 && G('MS1').sold_on === day(1) && G('MS1').gathered_at === weekAgo && !G('MS1').field_sources.looked.bathrooms && !!G('MS1').field_sources.looked.photos, 'a blank is filled and nothing else: ' + JSON.stringify(G('MS1')));
  expect(G('MS2').bathrooms === null && !!G('MS2').field_sources.looked.bathrooms && G('MS3').photos.length === 1 && !G('MS3').field_sources.looked && D.market_sales.length === 5 && out.fill.skipped.length === 1, 'looked at, filled, or refused: ' + JSON.stringify(out.fill));
  expect((await gaps()).sales.length === 0, 'nothing is asked for twice');
  // ═══ 1e: the run's own steps, taken from SALES-UPDATE-RUN.md word for word and run on invented rows ═══
  const RUN_MD = fs.readFileSync(path.join(__dirname, '..', 'SALES-UPDATE-RUN.md'), 'utf8');
  const step = name => { const m = new RegExp('^' + name + '[^\\n]*\\n(?:[^`\\n][^\\n]*\\n)*```js\\n([\\s\\S]*?)```', 'm').exec(RUN_MD); if (!m) throw new Error('no step ' + name); return m[1].trim(); };
  // as the browser tool runs one: the last line's value is the answer
  const go = (name, edit) => { let c = step(name); if (edit) c = edit(c); const at = Math.max(c.lastIndexOf('\nJSON.stringify('), c.lastIndexOf('; JSON.stringify(') + 1); if (at > 0) c = c.slice(0, at) + '\nreturn ' + c.slice(at).trim(); return p.evaluate(code => (new Function('return (async () => {' + code + '\n})()'))(), c).then(r => r && JSON.parse(r)); };
  const S2 = SEED(); S2.market_sales = [sale(1, 'Saint Rbton', 40, 600000, '1 Rbdc Street', 'House', { land_m2: 12345 }), sale(2, 'Rbvale', 20, 610000, '2 Rbdc Street', 'House', { bathrooms: null }), sale(3, 'Rbvale', 20, 620000, '2/3 Rbdc Street', 'House', { bathrooms: null }), sale(4, 'Rbvale', 15, 630000, '4 Rbdc Street', 'House', { bathrooms: null }), sale(5, 'Rbvale', 12, 640000, '5 Rbdc Street', 'House', { method: 'Private treaty' })];
  S2.appraisal_comps = [];
  await signIn(p, TIM, S2); await p.goto(PB + 'appraisals/sales'); await wait(p, 900);
  // READY CHECK: true on this importer; an importer from before 095 (no dry_run in its answer), or a refusal, is a no
  await p.evaluate(() => { window.__c = window.supabase.createClient(); }); out.rc = await go('READY CHECK');
  out.rcOld = await p.evaluate(async code => { const run = () => (new Function('return (async () => {' + code + '\n})()'))(); window.__c = { rpc: async () => ({ data: { added: 0, updated: 0 }, error: null }) }; await run(); const a = window.__ready095; window.__c = { rpc: async () => ({ data: null, error: { message: 'x' } }) }; await run(); return [a, window.__ready095]; }, step('READY CHECK'));
  expect(out.rc.ready095 === true && JSON.stringify(out.rcOld) === '[false,false]', 'the check that a dry run is a dry run: ' + JSON.stringify([out.rc, out.rcOld]));
  const nz = d => new Date(d + 'T12:00:00').toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }).replace('Sept', 'Sep');
  const reinz = (a, sb, ago, price, x) => Object.assign({ Address: a + ', Rbtown', Suburb: sb, 'Sale Price': '$' + price.toLocaleString('en-NZ'), 'Sale Date': nz(day(ago)), 'Sale Category': 'House', 'Sale Method': 'Private Treaty', Organisation: 'RB', Bedrooms: '3', 'Floor Area': '110 m2', 'Land Area': '600 m2', 'Days To Sell': '20' }, x || {});
  await go('REINZ HELPERS', c => c.replace(/'ok'$/, '')); await p.evaluate(rows => { const mon = { Jan: '01', Feb: '02', Mar: '03', Apr: '04', May: '05', Jun: '06', Jul: '07', Aug: '08', Sep: '09', Oct: '10', Nov: '11', Dec: '12' };
    window.__iso = s => { const m = (s || '').match(/(\d{1,2}) ([A-Za-z]{3}) (\d{4})/); return m ? `${m[3]}-${mon[m[2]]}-${m[1].padStart(2, '0')}` : null; };
    window.__c = window.supabase.createClient(); window.__renew = async () => true; window.__iwait = {}; window.opener = { postMessage: m => { window.__lib = m.rows; } };
    window.__mw = { postMessage: async m => { const r = await window.__c.rpc('agent_sales_import', { p_batch: m.batch }); const w = window.__iwait[m.id]; delete window.__iwait[m.id]; w({ data: r.data, error: r.error && r.error.message }); } };
    window.__rows = rows; window.__todo = rows.slice(); window.__pipe = { on: true }; window.__path = u => u; }, [
    reinz('1 Rbdc Street', 'St Rbton', 30, 600000, { 'Land Area': '1.23 ha' }), reinz('2 Rbdc Street', 'Rbvale', 20, 615000), reinz('Unit 2, 3 Rbdc Street', 'Rbvale', 20, 620000, { Bedrooms: '' }), reinz('77 Rbdc Street', 'Rbvale', 15, 630000), reinz('6 Rbdc Street', 'St Rbton', 5, 700000), reinz('5 Rbdc Street', 'Rbvale', 12, 640000)]);
  await p.evaluate(code => { (new Function(code))(); }, /window\.__libPages = [\s\S]*?return \{ rows, total, err \}; \};/.exec(step('PORTAL LINK'))[0]);   // PORTAL LINK's reader, which HELD LIST uses
  out.lst = await go('HELD LIST', c => c.replace(/FROM = '[^']+'/, `FROM = '${day(31)}'`).replace(/TO = '[^']+'/, `TO = '${day(0)}'`)); out.match = await go('MATCH');
  expect(out.lst.rows === 5 && out.match.withIds && out.match.byAddress === 2 && out.match.byPrice === 1 && out.match.moved.length === 1 && out.match.unsure === 1 && out.match.todo === 1, 'who is who (a unit written another way is matched; another house at the same price that day is said, never guessed): ' + JSON.stringify([out.lst, out.match]));
  // the same street name in another suburb: with another date and price it is a new sale; sharing either it is said, never filed or re-dated
  const sorted = rows => p.evaluate(async ([code, rows]) => { const keep = [window.__rows, window.__todo, window.__lib, window.__heldRows, window.__unsure]; window.__rows = rows; window.__todo = rows.slice(); window.__lib = keep[2].map(l => ({ ...l }));
    const r = JSON.parse(await (new Function('return (async () => {' + code + '\n})()'))()); r.held = window.__heldRows.map(x => x.a + '/' + x.hit.s); r.said = window.__unsure.map(x => x.a); [window.__rows, window.__todo, window.__lib, window.__heldRows, window.__unsure] = keep; return r; },
    [step('MATCH').replace(/\nJSON\.stringify\(/, '\nreturn JSON.stringify('), rows]);
  const A2 = reinz('2 Rbdc Street', 'Rbtown', 20, 999000), B2 = reinz('2 Rbdc Street', 'Rbtown', 19, 998000), C2 = [reinz('5 Rbdc Street', 'Rbtown', 5, 640000), reinz('1 Rbdc Street', 'St. Rbton', 38, 600000)];
  out.sub = await sorted([B2, ...C2]); out.sub2 = await sorted([A2, B2, ...C2]);
  expect(out.sub.byAddress === 0 && out.sub.moved.length === 1 && JSON.stringify(out.sub.held) === '["1 Rbdc Street/Saint Rbton"]' && JSON.stringify(out.sub.said) === '["5 Rbdc Street"]' && out.sub.todo === 1, 'the suburb counts in a match: ' + JSON.stringify(out.sub));
  expect(JSON.stringify(out.sub2.held) === JSON.stringify(out.sub.held) && JSON.stringify(out.sub2.said) === '["2 Rbdc Street","2 Rbdc Street","5 Rbdc Street"]' && out.sub2.todo === 0, 'and a second record of a row already said is said too, never filed in its place: ' + JSON.stringify(out.sub2));
  const snap = async () => JSON.stringify((await db(p)).market_sales), s0 = await snap();
  out.hd = await go('HELD DRY RUN'); expect((await snap()) === s0 && out.hd.dry === true && out.hd.added === 0 && out.hd.updated === 3 && out.hd.refused.length === 0, 'the dry run keeps nothing: ' + JSON.stringify(out.hd));
  out.hr = await go('HELD DRY RUN', c => c.replace('const DRY = true', 'const DRY = false')); D = await db(p); const H = id => D.market_sales.find(s => s.id === id);
  expect(out.hr.dry === false && out.hr.updated === 3 && JSON.stringify(out.hr.first) === JSON.stringify(out.hd.first) && H('MS1').sold_on === day(30) && H('MS1').land_m2 === 12345 && H('MS2').price === 615000 && H('MS2').method === 'Private treaty' && D.market_sales.length === 5, 'then the real one: ' + JSON.stringify([out.hr, H('MS1'), H('MS2')]));
  await go('GAPS LIST'); await p.evaluate(() => { window.__gaps = window.__lib; const by = a => window.__gaps.find(g => g.address === a); by('2 Rbdc Street').r = { panelOk: true, baths: '2', u: [], paths: [] }; by('4 Rbdc Street').r = { panelOk: false, baths: '', u: [], paths: [] };
    by('2/3 Rbdc Street').none = true; by('5 Rbdc Street').r = { panelOk: true, baths: '', u: ['sales/reinz/990001/ab01.jpg'], paths: ['sales/reinz/990001/ab01.jpg'] }; by('1 Rbdc Street').r = { panelOk: true, baths: '', u: ['sales/reinz/990001/ab02.jpg'], paths: [] }; });
  out.gf = await go('GAPS FILE'); D = await db(p);
  expect(out.gf.added === 0 && out.gf.sent === 4 && H('MS2').bathrooms === 2 && !!H('MS2').field_sources.looked.photos && H('MS5').photos.length === 1 && !(H('MS1').field_sources.looked || {}).photos && !!H('MS3').field_sources.looked.bathrooms && !H('MS4').field_sources.looked, 'the gaps filed, or remembered as looked at: ' + JSON.stringify(out.gf));
  expect(!step('GAPS \\(once').includes("'Owners'") && !/Owners/.test(step('GAPS \\(once') + step('GAPS FILE') + step('MATCH')), 'no step reads the owners');
  // GAPS marks "REINZ has none" only when the whole of that month was read
  const two = [['1 Rbdc Street', '3 Dec 2026', '$600,000'], ['9 Rbdc Street', '9 Dec 2026', '$900,000']];
  const reads = { whole: {}, otherMonth: { label: "Nov '26 - Dec '26" }, short: { total: 3 }, none: { cards: [] }, wrongDate: { cards: [two[0], ['9 Rbdc Street', '9 Nov 2026', '$1']] }, many: { total: 500 }, noPrice: { cards: [two[0], ['9 Rbdc Street', '9 Dec 2026', 'Confidential']] } };
  out.gaps = {}; for (const [nm, o] of Object.entries(reads)) out.gaps[nm] = await p.evaluate(async ([code, o]) => {
    window.__dateBtn = () => ({ innerText: o.label || "Dec '26 - Dec '26" }); window.__count = () => [o.total, o.total]; window.__goPageC = async () => 'ok'; window.__sleep = async () => {}; window.__views = () => o.cards; window.__cardInfo = c => ({ addr: c[0], sold: c[1], price: c[2] }); window.__one = async () => ({ panelOk: true, baths: '2', u: [], paths: [] });
    window.__gaps = [{ id: 'a', address: '1 Rbdc Street', sold_on: '2026-12-03', price: 600000, needs: ['bathrooms'] }, { id: 'b', address: '4 Rbdc Street', sold_on: '2026-12-04', price: 400000, needs: ['bathrooms'] }];
    await (new Function('return (async () => {' + code + '\n})()'))(); for (let k = 0; k < 100 && !window.__gapState.finished; k++) await new Promise(r => setTimeout(r, 20)); return [window.__gapState.finished, !!window.__gaps[1].none, window.__gapState.err.length]; },
    [step('GAPS \\(once'), { label: o.label, cards: o.cards || two, total: o.total === undefined ? (o.cards || two).length : o.total }]);
  expect(JSON.stringify(out.gaps.whole) === '[true,true,0]' && ['otherMonth', 'short', 'none', 'wrongDate', 'many', 'noPrice'].every(k => JSON.stringify(out.gaps[k]) === '[true,false,1]'), 'none is marked only from a whole month: ' + JSON.stringify(out.gaps));
  for (const nm of ['GAPS \\(once', 'NEW SALES', 'COMPARE']) { try { new Function('return (async () => {' + step(nm) + '\n})'); } catch (e) { errs.push('the step ' + nm + ' does not read as script: ' + e.message); } }
  // ═══ 13: the send itself refuses the contact line in the advertisement (a page from before the check, or any other way in) ═══
  const S3 = SEED(); const av = S3.appraisal_views[0]; av.fields = { ranges: [{ key: 'A', option: 'Your home', low: 520000, high: 575000 }] };
  const adOf = ad => [{ type: 'home', stage: 3, label: 'RB', photos: [], details: [], ad }]; av.sections = adOf({ title: 'RB home', paras: ['Sunny.', 'Questions, {{reach}}.'] });
  await signIn(p, TIM, S3); await p.goto(PB + 'appraisals/sales'); await wait(p, 900);
  const send = () => rpc(p, 'agent_appraisal_send', { p_id: 'AVM', p_recipients: [VENDOR], p_subject: 'RB', p_body: 'Hello\n\n[the appraisal link]' });
  out.ad = (await send()).error; out.adPage = await p.evaluate(() => window.APPR.sendAdProblem({ home: { on: true, ad: { ticked: true, title: 'x', body: '{{reach}}' } } }));
  expect(out.ad && out.ad.message.replace(/Contact \S+,/, 'Contact X,') === out.adPage.replace(/Contact \S+,/, 'Contact X,') && (await db(p)).appraisal_snapshots.length === 1, 'the send refuses it in the page\'s own words, and nothing is sent: ' + JSON.stringify([out.ad, out.adPage]));
  await p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); d.appraisal_views[0].sections = s; localStorage.setItem('mockdb', JSON.stringify(d)); }, adOf({ title: 'RB home', paras: ['Contact RB, today.'] })); await p.reload(); await wait(p, 900);
  out.adOk = await send(); expect(!out.adOk.error && (await db(p)).appraisal_snapshots.length === 2, 'one that ends with a call to action goes: ' + JSON.stringify(out.adOk.error));
  // ═══ 14: the same library photo from two tabs in step: once on the comparable, no file left behind, nothing said to have failed ═══
  const S4 = SEED(); await signIn(p, TIM, S4); await p.evaluate(() => localStorage.setItem('mockMediaTwin', '1'));
  await p.goto(PB + 'appraisals/AVM/comps'); await wait(p, 1500); await p.click('[data-cmp-bring="C1"]'); await wait(p, 2500);
  const media = async cid => { const d = await db(p); return { rows: d.appraisal_media.filter(m => m.comp_id === cid).map(m => m.file_name).sort().join('|'), files: Object.keys(d.storage_objects).filter(k => k.includes('/comps/' + cid + '/')).length }; };
  out.twin = Object.assign(await media('C1'), { line: await p.evaluate(() => { const e = document.getElementById('cmpBring-C1'); return e ? { state: e.dataset.state, text: e.querySelector('.cmp-bring-t').textContent, retry: !!document.getElementById('cmpBringBtn-C1') } : null; }) });
  expect(out.twin.rows === 'reinz_990001_ab01.jpg|reinz_990001_ab02.jpg' && out.twin.files === 2 && out.twin.line && out.twin.line.state === 'done' && out.twin.line.text === '2 photos brought across' && !out.twin.line.retry, 'each once, this tab\'s own files taken back, and said as there: ' + JSON.stringify(out.twin));
  expect(!(await side(p)), 'the comparables: no sideways scroll at 390'); await shot(p, 'twin_390_light');
  // the refusal itself, word for word, and what it never touches: a photo of his own by any name, the same photo on another comparable
  await p.evaluate(() => { localStorage.removeItem('mockMediaTwin'); const d = JSON.parse(localStorage.getItem('mockdb')); d.appraisal_comps.push(Object.assign({}, d.appraisal_comps[0], { id: 'C2', position: 2, sale_id: null })); ['C1/x1', 'C1/x2', 'C1/x3', 'C2/x4'].forEach(k => { d.storage_objects['appraisals/AVM/comps/' + k + '.jpg'] = { size: 1, mime: 'image/jpeg', bucket: 'appraisal-media' }; }); localStorage.setItem('mockdb', JSON.stringify(d)); }); await p.reload(); await wait(p, 1200);
  const put = (cid, f, name) => p.evaluate(async a => { const r = await window.supabase.createClient().from('appraisal_media').insert({ appraisal_id: 'AVM', comp_id: a[0], path: 'appraisals/AVM/comps/' + a[0] + '/' + a[1] + '.jpg', file_name: a[2], position: 9 }); return r.error ? [r.error.code, r.error.message] : 'ok'; }, [cid, f, name]);
  out.once = [await put('C1', 'x1', 'reinz_990001_ab01.jpg'), await put('C1', 'x2', 'IMG_1.jpg'), await put('C1', 'x3', 'IMG_1.jpg'), await put('C2', 'x4', 'reinz_990001_ab01.jpg')];
  expect(JSON.stringify(out.once) === JSON.stringify([['23505', 'duplicate key value violates unique constraint "appraisal_media_library_once"'], 'ok', 'ok', 'ok']), 'the rule and its words: ' + JSON.stringify(out.once));
  // dark, for the look
  const Y = await mk(390, 'dark'); await signIn(Y.p, TIM, SEED()); await Y.p.goto(PB + 'appraisals/AVM/comps'); await wait(Y.p, 1500); await shot(Y.p, 'comps_390_dark'); expect(!(await side(Y.p)), 'dark: no sideways scroll'); await Y.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 2));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash: ' + e] }, null, 2)); process.exit(1); });
