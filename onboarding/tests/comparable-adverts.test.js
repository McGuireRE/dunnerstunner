// How a comparable was advertised (091, Tim, 24 December 2026), against the mock database, with made-up homes only. Covers: picking a sale
// from the Sales library brings its advert (one without an advert brings none); the flag on Tim's screen when an advert mentions building,
// consent, drainage or a hazard, never on the vendor's page, where the advert still shows; the tick that hides one advert (saved, on the
// row, off the draft, never sealed, kept by an updated version); editing and clearing it on the comparable leaves the library's own alone;
// the import (without the key nothing changes, a pack of adverts alone never adds a sale and reports what it can't match); correcting the
// library's advert on the sale's page and going back; the DwellHub setting, off by default. No sideways scroll at 390 px, light and dark.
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
const now = new Date().toISOString(), old = new Date(Date.now() - 9 * 864e5).toISOString();
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const AV = '11111111-aaaa-4aaa-8aaa-0000000000c6', P1 = '22222222-bbbb-4bbb-8bbb-0000000000c6';
const S1 = '33333333-cccc-4ccc-8ccc-0000000000c1', S2 = '33333333-cccc-4ccc-8ccc-0000000000c2', S3 = '33333333-cccc-4ccc-8ccc-0000000000c3', L1 = '33333333-cccc-4ccc-8ccc-0000000000c4';
const TIM = 'agent-test@example.com', OWNER = 'rb-owner@example.com';
const TAGS = { '-3': 'This home has a clear edge', '-2': 'This home has the edge', '-1': 'This home has a slight edge', '0': 'Much alike', '1': 'Yours has a slight edge', '2': 'Yours has the edge', '3': 'Yours has a clear edge' };
const comp = (id, pos, address, price, o) => Object.assign({ id, appraisal_id: AV, position: pos, shown: true, status: 'sold', address, suburb: 'Saint Clair', price, sold_on: day(20 + pos), listed_on: null,
  method: 'Deadline sale', days_to_sell: 20, days_on_market: null, bedrooms: 3, bathrooms: 1, floor_m2: 120, land_m2: 640, cv: null, agency: '', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false,
  compare_step: null, compare_lifted: [], compare_held: [], private_note: '', ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
const M1 = '55555555-eeee-4eee-8eee-0000000000d1', M2 = '55555555-eeee-4eee-8eee-0000000000d2', M3 = '55555555-eeee-4eee-8eee-0000000000d3';
const msale = (id, address, ago, price, x) => Object.assign({ id, suburb: 'Saint Clair', sold_on: day(ago), price, address, bedrooms: 3, bathrooms: 1, floor_m2: 130, land_m2: 620, property_type: 'House', days_to_sell: 21, method: 'Private treaty', living_areas: 1,
  listing_id: null, photos: [], photos_earlier: false, field_sources: {}, source: 'reinz', source_ref: null, gathered_at: old, left_out: false, ad_text: '', created_at: old, updated_at: old }, x || {});
const AD1 = 'Sunny, warm and ready to enjoy.\n\nA north-facing bungalow a short walk from the shops, with new drainage and a building report on hand.', AD2 = 'A tidy family home with a sheltered garden.';
const SALES = () => [msale(M1, '30 Sample Street', 30, 700000, { listing_id: 'RB-1', ad_text: AD1, field_sources: { ad_text: { source: 'reinz', at: old } } }), msale(M2, '31 Sample Street', 31, 710000, { listing_id: 'RB-2', ad_text: AD2 }), msale(M3, '32 Sample Street', 32, 720000)];
const SETUP = { v: 1, suburb: 'Saint Clair', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const SEED = () => ({ properties: [{ id: P1, address: '4 Example Road, Saint Clair', title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000000c6', property_id: P1, position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: 'owner', created_at: now, updated_at: now }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [],
  // their home: three bedrooms (Tim's room calls), so a comparable with two is smaller
  property_rooms: [1, 2, 3].map(i => ({ id: 'R' + i, property_id: P1, base: 'bedroom', label: 'Bedroom ' + i, position: i, tim_class: 'bedroom', archived_at: null })),
  property_fact_values: [], property_profile: [], tap_list_extras: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: '4 Example Road, Saint Clair', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: { ranges: [{ key: 'A', option: 'Your home', involves: '', low: 680000, high: 740000 }] }, sections: [] }],
  appraisal_comps: [comp(S1, 1, '12 Sample Street, Saint Clair', 742000, { bedrooms: 2, floor_m2: 110, compare_text: 'This home is much like yours, with a little less room.', compare_ticked: true }),
    comp(S2, 2, '5 Example Terrace, Saint Clair', 655000, { bedrooms: 4, compare_text: 'This home has an extra bedroom compared with yours.' }),
    comp(S3, 3, '20 Model Road, Saint Clair', 610000, { compare_text: 'This home is a good guide for yours.', compare_ticked: true }),
    comp(L1, 4, '8 Placeholder Place, Saint Clair', 695000, { status: 'listed', sold_on: null, listed_on: day(26), method: 'Enquiries over', days_to_sell: null, ring: '750m', source: 'tim', compare_text: 'Buyers will weigh this home against yours.', compare_ticked: true })],
  appraisal_media: [], storage_objects: {},
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], appraisal_reports: [], market_sales: SALES(), sale_corrections: [], property_notes: [], storage_alerts: [] });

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
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only|sent copy never changes/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `comparable_adverts_${n}.png`), fullPage: true });
  const shotEl = async (p, sel, n) => { const el = await p.$(sel); if (el) await el.screenshot({ path: path.join(__dirname, 'out', `comparable_adverts_${n}.png`) }); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  // a change made behind an open page, as another tab or request would leave it: in the mock's own data (the page's copy of the database)
  const behind = (p, fn) => p.evaluate(s => { (new Function('d', s))(window.__mockDB); }, fn);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const cmpOf = async (p, id) => (await db(p)).appraisal_comps.find(c => c.id === id);
  const rpc = (p, name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const txt = (p, s) => p.evaluate(x => { const e = document.querySelector(x); return e && !e.hidden ? e.textContent.replace(/\s+/g, ' ').trim() : null; }, s);
  const comps = async p => { await p.goto(PB + 'appraisals/' + AV + '/comps'); await wait(p, 1500); };
  const ads = p => p.evaluate(() => Array.from(document.querySelectorAll('.apv-comp')).map(a => ({ id: a.dataset.comp, ad: (a.querySelector('.apv-ad blockquote') || {}).textContent || null })));

  let X = await mk(390), p = X.p; await signIn(p, TIM, SEED());
  // ── the core: which words are flagged ──
  await comps(p);
  out.flag = await p.evaluate(() => [APPR.adFlag('New drainage, a building report and flood-free.'), APPR.adFlag('Sunny home near the shops with a new roof. Views from the slipway.'), APPR.adFlag('Low-lying land'), APPR.adFlag(null), APPR.adShown({ ad_text: 'Sunny.' }), APPR.adShown({ ad_text: 'Sunny.', ad_hidden: true }), APPR.vendorComp({ ad_text: 'x', ad_hidden: true }).ad_text === undefined, 'ad_hidden' in APPR.vendorComp({ ad_hidden: true })]);
  expect(JSON.stringify(out.flag) === JSON.stringify([['drainage', 'building', 'flood'], [], ['low-lying'], [], true, false, true, false]), 'the flag words and the hidden rule: ' + JSON.stringify(out.flag));

  // ── picked from the library: its advert comes too ──
  const pick = async (q, id) => { if (!await p.$('#cmpPickQ')) { await p.click('#cmpPickOpen'); await wait(p, 700); } await p.fill('#cmpPickQ', q); await p.click('#cmpPickGo'); await wait(p, 900); await p.click('#cmpPick-' + id); await wait(p, 1500); };
  await pick('30 Sample', M1);
  let D = await db(p), c1 = D.appraisal_comps.find(c => c.sale_id === M1);
  expect(c1 && c1.ad_text === AD1 && c1.ad_hidden === false, 'the library advert is on the comparable, shown: ' + JSON.stringify(c1 && [c1.ad_text, c1.ad_hidden]));
  await pick('32 Sample', M3); D = await db(p); const c3 = D.appraisal_comps.find(c => c.sale_id === M3); expect(c3 && c3.ad_text === '', 'a sale with no advert brings none');
  await pick('31 Sample', M2); D = await db(p); const c2 = D.appraisal_comps.find(c => c.sale_id === M2); expect(c2 && c2.ad_text === AD2, 'the second advert');

  // ── the flag on his row, and in the form; hiding ──
  await comps(p);
  out.row = await txt(p, '#cmpAdFlag-' + c1.id); expect(/mentions "building" and "drainage"|mentions "drainage" and "building"/.test(out.row || '') && /still shows to the vendor unless you hide it/.test(out.row || ''), 'the flag on the row: ' + out.row);
  expect(await txt(p, '#cmpAdFlag-' + c2.id) === null, 'no flag on a plain advert');
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800);
  out.draft = await ads(p); expect((out.draft.find(a => a.id === c1.id) || {}).ad && (out.draft.find(a => a.id === c2.id) || {}).ad, 'both adverts show on the vendor\'s page by default: ' + JSON.stringify(out.draft));
  expect(!(await p.evaluate(() => /Check this advert|it mentions/.test(document.querySelector('.apv-doc').textContent))), 'the flag is never on the vendor\'s page');
  expect(!(await side(p)), 'the vendor\'s page: no sideways scroll'); await shotEl(p, `.apv-comp[data-comp="${c1.id}"]`, 'card_390_light');
  await comps(p); await p.click('#cmpEdit-' + c1.id); await wait(p, 900);
  expect(await p.inputValue('#cfAd') === AD1 && !(await p.isChecked('#cfAdHide')), 'the form holds the advert, tick off');
  out.form = await txt(p, '#cfAdFlag'); expect(/still shows/.test(out.form || ''), 'the flag in the form: ' + out.form);
  await p.fill('#cfAd', 'Sunny and warm.'); expect(await txt(p, '#cfAdFlag') === null, 'the flag goes once the words go');
  await p.fill('#cfAd', AD1); expect(/still shows/.test(await txt(p, '#cfAdFlag') || ''), 'and comes back');
  const lab = await p.$('label:has(#cfAdHide)'), box = await lab.boundingBox(); expect(box.height >= 44, 'the tick is 44 px or more to tap: ' + box.height);
  await lab.click(); expect(/It is hidden from the vendor/.test(await txt(p, '#cfAdFlag') || ''), 'the flag says hidden');
  expect(!(await side(p)), 'the form: no sideways scroll'); await shot(p, 'form_390_light');
  await p.click('#cfSave'); await wait(p, 1500);
  D = await db(p); expect(D.appraisal_comps.find(c => c.id === c1.id).ad_hidden === true && D.appraisal_comps.find(c => c.id === c1.id).ad_text === AD1, 'hidden is saved, the words stay');
  out.pills = await txt(p, '#cmpPills-' + c1.id); expect(/Advert hidden/.test(out.pills), 'the row says Advert hidden: ' + out.pills); expect(await txt(p, '#cmpAdFlag-' + c1.id) === null, 'no flag on the row while hidden');
  // editing the second one's words stays on the comparable
  await p.click('#cmpEdit-' + c2.id); await wait(p, 900); await p.fill('#cfAd', 'Edited by Tim.'); await p.click('#cfSave'); await wait(p, 1500);
  D = await db(p); expect(D.appraisal_comps.find(c => c.id === c2.id).ad_text === 'Edited by Tim.' && D.market_sales.find(s => s.id === M2).ad_text === AD2 && !D.sale_corrections.length, 'an edit on the comparable leaves the library alone');
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 1800);
  out.draft2 = await ads(p); expect((out.draft2.find(a => a.id === c1.id) || {}).ad === null && (out.draft2.find(a => a.id === c2.id) || {}).ad === 'Edited by Tim.', 'the hidden one is off the page, the other stays: ' + JSON.stringify(out.draft2));

  // ── sent: a hidden advert is never sealed; an updated version keeps the tick ──
  const s1 = await rpc(p, 'agent_appraisal_send', { p_id: AV, p_recipients: [OWNER], p_subject: 'RB', p_body: 'RB [the appraisal link]' }); expect(!s1.error, 'sent: ' + JSON.stringify(s1.error));
  D = await db(p); const sn = D.appraisal_snapshots[0]; out.sealed = sn && sn.content.comps.map(c => [c.address, c.ad_text || null]);
  expect(sn && !JSON.stringify(sn.content).includes('new drainage') && !JSON.stringify(sn.content).includes('ad_hidden') && JSON.stringify(sn.content).includes('Edited by Tim.') && !(sn.left_out || []).some(x => x.what === 'advertisement'), 'sealed without the hidden advert: ' + JSON.stringify(out.sealed));
  const nv = await rpc(p, 'agent_appraisal_new_version', { p_id: AV }); D = await db(p);
  expect(nv.data && D.appraisal_comps.filter(c => c.appraisal_id === nv.data.appraisal_id && c.ad_hidden).length === 1, 'an updated version keeps which advert is hidden');
  await X.ctx.close();

  // ── the import ──
  X = await mk(390, 'dark'); p = X.p; await signIn(p, TIM, SEED()); await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  const B = (sales, x) => Object.assign({ format: 'mre.sales/1', source: 'reinz', gathered_at: now, sales }, x || {});
  const full = { listing_id: 'RB-1', address: '30 Sample Street', suburb: 'Saint Clair', sold_on: day(30), price: 700000, property_type: 'House' };
  let r = (await rpc(p, 'agent_sales_import', { p_batch: B([full]) })).data; D = await db(p); expect(D.market_sales.find(s => s.id === M1).ad_text === AD1 && r.added === 0, 'an entry without the advert changes nothing in it');
  r = (await rpc(p, 'agent_sales_import', { p_batch: B([Object.assign({ ad_text: 'Read again.' }, full)]) })).data; D = await db(p); expect(D.market_sales.find(s => s.id === M1).ad_text === 'Read again.' && r.updated === 1, 'a newer reading replaces it');
  r = (await rpc(p, 'agent_sales_import', { p_batch: B([{ listing_id: 'RB-2', ad_text: 'By its number.' }, { address: '32 Sample St', suburb: 'Saint Clair', sold_on: day(32), price: 720000, ad_text: 'By its address.' }, { address: '99 Nowhere Lane', suburb: 'Saint Clair', sold_on: day(5), price: 1, ad_text: 'Lost.' }]) })).data; D = await db(p);
  out.fill = r; expect(r.added === 0 && r.adverts === 2 && JSON.stringify(r.unmatched) === '[3]' && r.skipped.length === 1 && D.market_sales.length === 3 && D.market_sales.find(s => s.id === M2).ad_text === 'By its number.' && D.market_sales.find(s => s.id === M3).ad_text === 'By its address.', 'adverts alone: two filed, one reported, none added: ' + JSON.stringify(r));
  r = (await rpc(p, 'agent_sales_import', { p_batch: B([{ address: '97 Empty Lane', suburb: 'Saint Clair', sold_on: day(6), price: 650000, bedrooms: null, method: '', photos: [], ad_text: 'Nothing else.' }, { listing_id: 'RB-2', address: '32 Sample Street', suburb: 'Saint Clair', sold_on: day(32), price: 720000, ad_text: 'Whose?' }]) })).data; D = await db(p);
  expect(r.added === 0 && JSON.stringify(r.unmatched) === '[1,2]' && D.market_sales.length === 3 && !D.market_sales.some(s => s.ad_text === 'Whose?') && /listing number is on one stored sale/.test(JSON.stringify(r.skipped)), 'empty keys add no sale; a number and an address naming two sales touch neither: ' + JSON.stringify(r));
  r = (await rpc(p, 'agent_sales_import', { p_batch: B([Object.assign({}, full, { address: '98 New Lane', listing_id: 'RB-9', ad_text: 'Never added.' })], { adverts_only: true }) })).data; D = await db(p); expect(r.added === 0 && r.unmatched.length === 1 && D.market_sales.length === 3, 'marked adverts only: never added');
  r = (await rpc(p, 'agent_sales_import', { p_batch: B([{ listing_id: 'RB-1', ad_text: 'Older.', gathered_at: old }]) })).data; D = await db(p); expect(D.market_sales.find(s => s.id === M1).ad_text === 'Read again.', 'an older reading never wins');

  // ── the sale's page: seen, corrected, and back ──
  await p.goto(PB + 'appraisals/sales/' + M1); await wait(p, 1200);
  expect(await txt(p, '#slAdText') === 'Read again.', 'the sale\'s page shows it');
  // its fold opens and closes with the same + and minus as every other fold, and is a full tap high
  const cue = () => p.evaluate(() => { const s = document.querySelector('#slAdEdit > summary'), a = getComputedStyle(s, '::after'), c = getComputedStyle(s); return [a.content, a.fontSize, s.getBoundingClientRect().height >= 44, c.fontWeight, c.color !== getComputedStyle(document.body).color].join('|'); });
  out.cue = [await cue()]; await p.click('#slAdEdit summary'); out.cue.push(await cue()); expect(out.cue[0] === '"+"|22px|true|600|true' && out.cue[1] === '"\u2212"|22px|true|600|true', 'the fold says it opens: ' + JSON.stringify(out.cue)); if (process.env.SHOTS) await p.screenshot({ path: process.env.SHOTS + '/sale-advert-fold.png' }); await p.fill('#slAdIn', 'As Tim has it.'); await p.click('#slAdSave'); await wait(p, 1200);
  D = await db(p); expect(await txt(p, '#slAdText') === 'As Tim has it.' && D.market_sales.find(s => s.id === M1).ad_text === 'Read again.' && D.sale_corrections[0].sale_id === M1, 'his correction, the read one kept');
  expect(!(await side(p)), 'the sale\'s page: no sideways scroll'); await shot(p, 'sale_390_dark');
  await p.click('#slAdEdit summary'); await p.click('#slUndo-ad_text'); await wait(p, 1200); expect(await txt(p, '#slAdText') === 'Read again.', 'and back to the original');

  // ── the DwellHub setting: off by default ──
  await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')); d.dwellhub = { status: 'connected', note: '', connected_at: new Date().toISOString(), connected_by: 'x', full_sent_at: null, sent: {}, sends: [], calls: [], pending: null }; localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.goto(PB + 'settings/dwellhub'); await wait(p, 1400);
  expect(!(await p.isChecked('#dhAds')), 'adverts to DwellHub: off'); await p.click('label:has(#dhAds)'); await wait(p, 1200);
  D = await db(p); expect(D.dwellhub.send_adverts === true && await p.isChecked('#dhAds') && /from the next send/.test(await txt(p, '#dhMsg') || ''), 'switched on and kept');
  expect(!(await side(p)), 'the DwellHub page: no sideways scroll'); await shot(p, 'dwellhub_390_dark');
  await p.reload(); await wait(p, 1400); expect(await p.isChecked('#dhAds'), 'still on when opened again'); await p.click('label:has(#dhAds)'); await wait(p, 1200); D = await db(p); expect(D.dwellhub.send_adverts === false, 'and off again');
  await X.ctx.close();

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 2));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash: ' + e] }, null, 2)); process.exit(1); });
