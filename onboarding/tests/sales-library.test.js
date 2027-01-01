// SL1, the Sales library (migration 054, Tim 2 December 2026), against the mock database, with invented data only (every address RB).
// The library list (search and filters), a sale's page with the photo carousel ("1 of 3", arrows, swipe, the full-screen viewer and
// "Photos from an earlier listing"), a corrected field ("REINZ said 3, you said 4"), notes by audience (a vendor never reads a private
// one), the one reader applied everywhere (the linked comparable and the past year's sales), a sealed copy unchanged, an idempotent
// import that never overwrites Tim's correction, the Comparables screen's picker, and the storage alert at 80 per cent on Needs you.
// No sideways scroll at 390 px, light and dark. Screenshots: tests/out/sales_library_*.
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
  sale(1, 'Rbvale', 10, 600000, '12 Rbtest Street', 'House', { listing_id: 'RB-L-1', method: 'Deadline sale', living_areas: 2, photos_earlier: true,
    photos: [{ path: 'sales/RB-L-1/1.jpg', position: 1 }, { path: 'sales/RB-L-1/2.jpg', position: 2 }, { path: 'sales/RB-L-1/3.jpg', position: 3 }] }),
  sale(2, 'Rbhill', 20, 640000, '7 Rbhill Road', 'house', { photos: [{ path: 'sales/RB-R2/1.jpg', position: 1 }] }),
  sale(3, 'Rbvale', 25, 250000, '1 Rbland Road', 'Residential section', { bedrooms: null, bathrooms: null }),
  sale(4, 'Rbtown', 40, 910000, '44 Rbfar Avenue', 'house'),
  sale(5, 'Rbvale', 500, 450000, '3 Rbold Lane', 'house')];
const SO = { 'sales/RB-L-1/1.jpg': { size: 200000, mime: 'image/jpeg', bucket: 'sales-library', url: pic(1, '#3d6b8c') }, 'sales/RB-L-1/2.jpg': { size: 210000, mime: 'image/jpeg', bucket: 'sales-library', url: pic(2, '#7a5c3d') },
  'sales/RB-L-1/3.jpg': { size: 190000, mime: 'image/jpeg', bucket: 'sales-library', url: pic(3, '#4f7a4a') }, 'sales/RB-R2/1.jpg': { size: 180000, mime: 'image/jpeg', bucket: 'sales-library', url: pic(4, '#8c3d5a') },
  'sales/RB-L-9/1.jpg': { size: 150000, mime: 'image/jpeg', bucket: 'sales-library', url: pic(5, '#555') } };
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const comp = (id, av, pos, x) => Object.assign({ id, appraisal_id: av, position: pos, shown: true, status: 'sold', address: '12 Rbtest Street, Rbvale', suburb: 'Rbvale', price: 600000, sold_on: day(10), listed_on: null, method: 'Deadline sale', days_to_sell: 20,
  bedrooms: 3, bathrooms: 1, living_areas: 2, floor_m2: 110, land_m2: 600, cv: null, agency: 'RB Realty', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false, private_note: '', ring: 'suburb', distance_m: 100,
  source: 'reinz', source_ref: 'RB-R1', source_url: null, gathered_at: weekAgo, photo_hints: [], sale_id: null, created_at: weekAgo, updated_at: weekAgo }, x || {});
const SNAP = { id: 'SNAP1', appraisal_id: 'AVS', chain_id: 'AVS', property_id: 'P1', version: 1, content: { v: 1, comps: [{ id: 'CS1', price: 600000, bedrooms: 3, address: '12 Rbtest Street, Rbvale' }] }, paths: [], recipients: [VENDOR], left_out: [], sent_by: TIM, sent_at: weekAgo, sealed_at: weekAgo, files: [], seal_sha256: 'RB-SEAL' };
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
  suburb_groups: [{ id: 'G1', name: 'RB homes area', kind: 'never_mix', mode: 'one_suburb', suburbs: ['Rbvale', 'Rbhill'], note: '', created_at: now, updated_at: now }],
  market_months: [], market_sales: SALES, sale_corrections: [], property_notes: [], storage_alerts: [] });

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500, deviceScaleFactor: process.env.DC_SHOTS ? 2 : 1 }); ctx.setDefaultTimeout(10000);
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
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `sales_library_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  // a call straight to the database, as another request would make it (the mock behind the page)
  const rpc = (p, name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const list = p => p.evaluate(() => Array.from(document.querySelectorAll('#slList .sl-item')).map(li => ({ id: li.dataset.sale, addr: li.querySelector('strong').textContent, pills: Array.from(li.querySelectorAll('.pill')).map(x => x.textContent), img: !!li.querySelector('.sl-thumb img') })));

  let X = await mk(390), p = X.p;
  await signIn(p, TIM, SEED());
  // ── the list: every sale, newest first, with its pills and first photo ──
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  out.list = await list(p);
  expect(out.list.map(x => x.addr).join('|') === '12 Rbtest Street|7 Rbhill Road|1 Rbland Road|44 Rbfar Avenue|3 Rbold Lane', 'every sale listed, newest first (the older one too: nothing rolls off): ' + JSON.stringify(out.list.map(x => x.addr)));
  expect(out.list[0].img && out.list[0].pills.includes('3 photos') && out.list[2].pills.includes('Section') && !out.list[3].img, 'photos and pills: ' + JSON.stringify(out.list));
  out.count = await p.textContent('#slCount');
  expect(out.count === '5 sales match. 5 stored in all. Newest first.', 'the count: ' + out.count);
  expect(!(await side(p)), 'the library list: no sideways scroll at 390 (light)'); await shot(p, 'list_390_light');
  // search by address and suburb
  await p.fill('#slQ', 'rbhill'); await p.click('#slGo'); await wait(p, 700);
  out.q = (await list(p)).map(x => x.addr);
  expect(out.q.join('|') === '7 Rbhill Road', 'search by suburb: ' + JSON.stringify(out.q));
  await p.fill('#slQ', 'Rbtest'); await p.click('#slGo'); await wait(p, 700);
  expect((await list(p)).map(x => x.addr).join('|') === '12 Rbtest Street', 'search by address');
  // filters: suburb group, homes only, price, dates
  await p.click('#slClear'); await wait(p, 700);
  await p.click('.sl-more summary'); await p.selectOption('#slGroup', 'G1'); await wait(p, 700);
  out.grp = (await list(p)).map(x => x.addr);
  expect(out.grp.join('|') === '12 Rbtest Street|7 Rbhill Road|1 Rbland Road|3 Rbold Lane', 'the suburb group (Rbvale and Rbhill): ' + JSON.stringify(out.grp));
  await p.selectOption('#slType', 'homes'); await wait(p, 700);
  expect((await list(p)).map(x => x.addr).join('|') === '12 Rbtest Street|7 Rbhill Road|3 Rbold Lane', 'homes only');
  await p.fill('#slMin', '$500,000'); await p.fill('#slMax', '620000'); await p.click('#slGo'); await wait(p, 700);
  expect((await list(p)).map(x => x.addr).join('|') === '12 Rbtest Street', 'price from and to');
  await p.click('#slClear'); await wait(p, 700);
  await p.click('.sl-more summary'); await p.fill('#slFrom', day(30)); await p.fill('#slTo', day(15)); await p.dispatchEvent('#slTo', 'change'); await wait(p, 700);
  expect((await list(p)).map(x => x.addr).join('|') === '7 Rbhill Road|1 Rbland Road', 'date range: ' + JSON.stringify((await list(p)).map(x => x.addr)));
  expect(!(await side(p)), 'filters open: no sideways scroll'); await shot(p, 'filters_390_light');
  await p.click('#slClear'); await wait(p, 700);

  // ── a sale's page: the carousel ──
  await p.click('#slOpen-MS1'); await wait(p, 1200);
  out.detail = await p.evaluate(() => ({ h1: document.querySelector('#slSale h1').textContent, n: document.querySelector('#slPhotos .apv-car').dataset.n, at: document.querySelector('#slPhotos .apv-car-at').textContent,
    earlier: (document.querySelector('#slEarlier') || {}).textContent, prop: document.querySelector('#slProp').textContent, url: location.pathname }));
  expect(out.detail.h1 === '12 Rbtest Street' && out.detail.n === '3' && out.detail.at === '1 of 3' && out.detail.earlier === 'Photos from an earlier listing' && /appraisals\/sales\/MS1$/.test(out.detail.url),
    'the carousel: three photos, "1 of 3", labelled from an earlier listing: ' + JSON.stringify(out.detail));
  expect(/On your property file: 12 Rbtest St, Rbvale, Dunedin 9010/.test(out.detail.prop), 'linked to the Property record by its address (St and Street, the city and postcode aside): ' + out.detail.prop);
  expect(!(await side(p)), 'a sale\'s page: no sideways scroll at 390'); await shot(p, 'detail_390_light');
  await p.click('#slPhotos .apv-car-btn.next'); await wait(p, 700);
  out.next = await p.textContent('#slPhotos .apv-car-at');
  expect(out.next === '2 of 3', 'the arrow moves one photo: ' + out.next);
  // a swipe: the strip scrolled by a finger, and the count follows
  await p.evaluate(() => { const s = document.querySelector('#slPhotos .apv-car-strip'); s.scrollTo({ left: 2 * s.clientWidth, behavior: 'auto' }); s.dispatchEvent(new Event('scroll')); }); await wait(p, 400);
  out.swipe = await p.textContent('#slPhotos .apv-car-at');
  expect(out.swipe === '3 of 3', 'a swipe moves the count: ' + out.swipe);
  // the full-screen viewer (lightbox-core LBX)
  await p.click('#slPhotos .apv-car-strip img:nth-child(3)', { force: true }); await wait(p, 500);
  out.lbx = await p.evaluate(() => { const b = document.querySelector('.lbx'); return b && !b.hidden ? { at: b.querySelector('.lbx-at').textContent, cap: b.querySelector('.lbx-cap').textContent } : null; });
  expect(out.lbx && out.lbx.at === '3 of 3' && /12 Rbtest Street \(photos from an earlier listing\)/.test(out.lbx.cap), 'the photo opens full screen, named, from an earlier listing: ' + JSON.stringify(out.lbx));
  await shot(p, 'lightbox_390_light');
  await p.keyboard.press('Escape'); await wait(p, 300);

  // ── a correction: REINZ said 3, you said 4 ──
  // screen economy pass 4 (Tim, 4 December 2026): one pen for the tile, the figures in two columns, the source said once
  out.before = await p.evaluate(() => ({ pens: document.querySelectorAll('#slPen').length, correct: document.querySelectorAll('[data-sl-edit]').length, stars: document.querySelectorAll('.sl-star').length,
    foot: (document.querySelector('#slFoot') || {}).textContent || '', srcLines: document.querySelectorAll('#slFigs .pf-fact .sl-src').length, cols: getComputedStyle(document.querySelector('#slFigs .pf-facts')).gridTemplateColumns.split(' ').length }));
  expect(out.before.pens === 1 && out.before.correct === 0 && out.before.stars === 0 && /^From REINZ, .+, unless shown under a figure\.$/.test(out.before.foot) && out.before.srcLines === 0 && out.before.cols === 2, 'one pen, no Correct links, two columns, the source said once: ' + JSON.stringify(out.before));
  await p.click('#slPen'); await wait(p, 500);
  out.editing = await p.evaluate(() => ({ ins: document.querySelectorAll('[data-sl-in]').length, pen: !!document.querySelector('#slPen'), notes: document.querySelectorAll('#slEditNote').length, saves: document.querySelectorAll('#slEditSave').length }));
  expect(out.editing.ins === 13 && !out.editing.pen && out.editing.notes === 1 && out.editing.saves === 1 && !(await side(p)), 'the pen unlocks every figure, with one Why and one Save: ' + JSON.stringify(out.editing));
  await p.click('#slEditSave'); await wait(p, 300);
  expect(/Nothing changed/.test(await p.textContent('#slEditBox')) && (await db(p)).sale_corrections.length === 0, 'a Save with nothing changed saves nothing');
  await p.fill('#slIn-bedrooms', '4'); await p.fill('#slEditNote', 'A sleepout used as a bedroom'); await p.click('#slEditSave'); await wait(p, 900);
  out.star = await p.evaluate(() => { const b = document.querySelector('#slStar-bedrooms'), d = document.querySelector('#slDet-bedrooms'); return { stars: document.querySelectorAll('.sl-star').length, shut: !!d && d.hidden, exp: b && b.getAttribute('aria-expanded'), foot: (document.querySelector('#slFoot') || {}).textContent || '', pen: !!document.querySelector('#slPen') }; });
  expect(out.star.stars === 1 && out.star.shut && out.star.exp === 'false' && /\* marks a figure you corrected/.test(out.star.foot) && out.star.pen, 'the corrected figure carries the only asterisk, its detail shut: ' + JSON.stringify(out.star));
  await p.click('#slStar-bedrooms'); await wait(p, 200);
  expect(await p.isVisible('#slWas-bedrooms') && await p.isVisible('#slUndo-bedrooms') && (await p.getAttribute('#slStar-bedrooms', 'aria-expanded')) === 'true', 'a tap on the asterisk shows the original and the way back');
  out.was = await p.textContent('#slWas-bedrooms');
  expect(out.was === 'REINZ said 3, you said 4. A sleepout used as a bedroom', 'both shown on Tim\'s screen: ' + out.was);
  out.figSrc = await p.textContent('#slFig-bedrooms .sl-src');
  expect(/^Your correction, .+: this sale and later sales of this home$/.test(out.figSrc), 'a fact about the home applies to this sale and later ones (Tim, 2 December 2026): ' + out.figSrc);
  await p.evaluate(() => document.getElementById('slFig-bedrooms').scrollIntoView({ block: 'center' })); await wait(p, 200);
  await p.screenshot({ path: path.join(__dirname, 'out', 'sales_library_corrected_390_light.png') });
  await p.click('#slPen'); await wait(p, 400); await p.fill('#slIn-price', '615,000'); await p.click('#slEditSave'); await wait(p, 900);
  expect((await p.textContent('#slWas-price')) === 'REINZ said $600,000, you said $615,000' && /: this sale$/.test(await p.textContent('#slFig-price .sl-src')), 'a price correction is for this sale');
  expect((await db(p)).sale_corrections.length === 2, 'only the figure that changed was saved: the bedrooms were not sent again');
  await p.click('#slPen'); await wait(p, 400); await p.fill('#slIn-price', '2.5'); await p.fill('#slIn-bathrooms', '2'); await p.click('#slEditSave'); await wait(p, 500);
  expect(/Price: use a whole number/.test(await p.textContent('#slEditBox')) && (await db(p)).sale_corrections.length === 2, 'a part dollar is refused, and nothing in that Save is sent');
  await p.click('#slEditCancel'); await wait(p, 500);
  // two figures in one Save, one note for both; then each put back from its asterisk
  await p.click('#slPen'); await wait(p, 400); await p.fill('#slIn-bathrooms', '2'); await p.fill('#slIn-land_m2', '650'); await p.fill('#slEditNote', 'RB two at once'); await p.click('#slEditSave'); await wait(p, 1200);
  out.two = (await rpc(p, 'agent_sale_get', { p_id: 'MS1' })).data;
  expect(+out.two.bathrooms === 2 && +out.two.land_m2 === 650 && out.two.corrections.bathrooms.note === 'RB two at once' && out.two.corrections.land_m2.note === 'RB two at once' && out.two.bedrooms === 4 && out.two.price === 615000, 'two figures saved by one Save, the one note on each: ' + JSON.stringify([out.two.bathrooms, out.two.land_m2, out.two.corrections.bathrooms, out.two.corrections.land_m2]));
  expect(/^Saved 2 corrections/.test((await p.textContent('#bn-slPen').catch(() => '')) || ''), 'the page says two were saved');
  for (const k of ['bathrooms', 'land_m2']) { await p.click('#slStar-' + k); await wait(p, 200); await p.click('#slUndo-' + k); await wait(p, 900); }
  out.back = (await rpc(p, 'agent_sale_get', { p_id: 'MS1' })).data;
  expect(!out.back.corrections.bathrooms && !out.back.corrections.land_m2 && out.back.bedrooms === 4 && out.back.price === 615000 && (await p.$$('.sl-star')).length === 2, 'each put back to the library\'s own value from its asterisk: ' + JSON.stringify(Object.keys(out.back.corrections)));
  expect(!(await side(p)), 'the figures: no sideways scroll'); await shot(p, 'figures_pen_390_light');
  // the signal drops after the first of two figures: the page says one saved, and the second press sends only the other (review, 4 December 2026)
  const nCor = (await db(p)).sale_corrections.length;
  await p.click('#slPen'); await wait(p, 400); await p.fill('#slIn-bathrooms', '2'); await p.fill('#slIn-land_m2', '650');
  await p.evaluate(() => { const set = Storage.prototype.setItem; window.__set = set; Storage.prototype.setItem = function (k, v) { set.call(this, k, v); if (k === 'mockdb' && !window.__dropped) { window.__dropped = 1; set.call(this, 'mockOffline', '1'); } }; });
  await p.click('#slEditSave'); await wait(p, 900);
  out.part = { msg: await p.textContent('#slEditBox'), n: (await db(p)).sale_corrections.length - nCor };
  expect(/1 saved\. Land \(m²\) not saved\. Check you have signal, then try again\./.test(out.part.msg) && out.part.n === 1, 'part-way: it says one saved and which was not: ' + JSON.stringify(out.part));
  await p.evaluate(() => { Storage.prototype.setItem = window.__set; localStorage.removeItem('mockOffline'); });
  await p.click('#slEditSave'); await wait(p, 1200);
  out.part2 = { n: (await db(p)).sale_corrections.length - nCor, g: (await rpc(p, 'agent_sale_get', { p_id: 'MS1' })).data };
  expect(out.part2.n === 2 && +out.part2.g.bathrooms === 2 && +out.part2.g.land_m2 === 650, 'the second press sends only the figure that had not saved: ' + out.part2.n);
  for (const k of ['bathrooms', 'land_m2']) { await p.click('#slStar-' + k); await wait(p, 200); await p.click('#slUndo-' + k); await wait(p, 900); }
  // print: each correction's original is on the paper, without the way-back button
  await p.emulateMedia({ media: 'print' }); out.print = await p.evaluate(() => { const d = document.querySelector('#slDet-bedrooms'), vis = e => !!e && e.getClientRects().length > 0; return { det: vis(d), undo: vis(document.querySelector('#slUndo-bedrooms')), pen: vis(document.querySelector('#slPen')), foot: document.querySelector('#slFoot').innerText }; });
  await p.emulateMedia({ media: 'screen' });
  expect(out.print.det && !out.print.undo && !out.print.pen && !/tap it/.test(out.print.foot), 'printed: the original shows under its figure, no buttons: ' + JSON.stringify(out.print));
  // a sale stored with a line break, a trailing space and a figure written "110.00": the pen and Save with nothing touched saves nothing
  const nOdd = (await db(p)).sale_corrections.length;
  const odd = await p.evaluate(() => { const d = JSON.parse(localStorage.getItem('mockdb')), s = d.market_sales.find(x => x.id !== 'MS1'), keep = JSON.stringify(s); s.method = 'Deadline\nsale'; s.property_type = 'House '; s.floor_m2 = '110.00'; localStorage.setItem('mockdb', JSON.stringify(d)); return { id: s.id, keep }; });
  await p.goto(PB + 'appraisals/sales/' + odd.id); await p.waitForSelector('#slPen'); await p.click('#slPen'); await wait(p, 400); await p.click('#slEditSave'); await wait(p, 400);
  out.odd = { msg: await p.textContent('#slEditBox'), n: (await db(p)).sale_corrections.length - nOdd };
  await p.fill('#slIn-floor_m2', '110'); await p.click('#slEditSave'); await wait(p, 400); out.odd.n2 = (await db(p)).sale_corrections.length - nOdd;
  expect(/Nothing changed/.test(out.odd.msg) && out.odd.n === 0 && out.odd.n2 === 0,'untouched figures stored in odd shapes are never sent as corrections: ' + JSON.stringify(out.odd));
  await p.evaluate(o => { const d = JSON.parse(localStorage.getItem('mockdb')), i = d.market_sales.findIndex(x => x.id === o.id); d.market_sales[i] = JSON.parse(o.keep); localStorage.setItem('mockdb', JSON.stringify(d)); }, odd);
  await p.goto(PB + 'appraisals/sales/MS1'); await p.waitForSelector('#slPen');
  let D = await db(p);
  const c1 = D.appraisal_comps.find(c => c.id === 'C1'), cs1 = D.appraisal_comps.find(c => c.id === 'CS1');
  expect(c1.bedrooms === 4 && c1.price === 615000, 'the reader everywhere: the linked comparable on the draft follows: ' + JSON.stringify([c1.bedrooms, c1.price]));
  expect(cs1.bedrooms === 3 && cs1.price === 600000 && JSON.stringify(D.appraisal_snapshots[0]) === JSON.stringify(SNAP), 'a sealed copy is unchanged, and so is the sent appraisal\'s comparable');
  out.ss = (await rpc(p, 'agent_appraisal_suburb_sales', { p_id: 'AVM' })).data;
  const row = (out.ss.rows || []).find(r => r.address === '12 Rbtest Street') || {};
  expect(row.bedrooms === 4 && row.price === 615000 && !(out.ss.rows || []).some(r => /Rbland|Rbold|Rbfar/.test(r.address)), 'the past year\'s sales read Tim\'s figures (homes only, past year, joined suburbs): ' + JSON.stringify(out.ss.rows));
  // the appraisal page draws the corrected figures
  await p.goto(PB + 'appraisals/AVM'); await wait(p, 1500);
  out.apv = await p.evaluate(() => (document.querySelector('#apvDoc .apv-suburb') || {}).innerText || '');
  expect(/\$615,000/.test(out.apv) && !/\$600,000/.test(out.apv), 'the appraisal\'s past-year table shows $615,000: ' + out.apv.slice(0, 200));
  // a newer import: REINZ's values update, Tim's stay, and the same batch twice changes nothing
  const batch = { format: 'mre.sales/1', source: 'reinz', gathered_at: now, sales: [
    { listing_id: 'RB-L-1', address: '12 Rbtest Street', suburb: 'Rbvale', sold_on: day(10), price: 605000, bedrooms: 3, land_m2: 612 },
    { listing_id: 'RB-L-9', address: '5 Rbnew Crescent', suburb: 'Rbhill', sold_on: day(3), price: '$712,500', bedrooms: 4, property_type: 'House', photos: [{ path: 'sales/RB-L-9/1.jpg', position: 1 }, { path: 'sales/missing.jpg' }] },
    { address: 'no price' }] };
  out.imp1 = (await rpc(p, 'agent_sales_import', { p_batch: batch })).data;
  expect(out.imp1.added === 1 && out.imp1.updated === 1 && out.imp1.skipped.length === 1 && out.imp1.notes.length === 1 && out.imp1.comps_updated === 1, 'import: one added, one updated, one skipped, a missing photo noted: ' + JSON.stringify(out.imp1));
  out.imp2 = (await rpc(p, 'agent_sales_import', { p_batch: batch })).data;
  expect(out.imp2.added === 0 && out.imp2.updated === 0 && out.imp2.unchanged === 2, 'the same batch again: nothing added or changed (idempotent): ' + JSON.stringify(out.imp2));
  D = await db(p);
  expect(D.market_sales.length === 6 && D.market_sales.find(s => s.id === 'MS1').price === 605000 && D.market_sales.find(s => s.id === 'MS1').bedrooms === 3, 'REINZ\'s own values stored as given');
  const g = (await rpc(p, 'agent_sale_get', { p_id: 'MS1' })).data;
  expect(g.bedrooms === 4 && g.price === 615000 && g.land_m2 === 612 && g.raw.price === 605000, 'Tim\'s corrections win over the re-import; the new land area comes in: ' + JSON.stringify([g.bedrooms, g.price, g.land_m2]));

  // ── a fact about the home carries to later sales, never earlier ones ──
  out.later = (await rpc(p, 'agent_sales_import', { p_batch: { format: 'mre.sales/1', gathered_at: now, sales: [
    { listing_id: 'RB-L-0', address: '12 Rbtest Street', suburb: 'Rbvale', sold_on: day(400), price: 480000, bedrooms: 3 },
    { listing_id: 'RB-L-2', address: '12 Rbtest St', suburb: 'Rbvale', sold_on: day(2), price: 640000, bedrooms: 3 }] } })).data;
  const gEarly = (await rpc(p, 'agent_sale_get', { p_id: out.later.ids[0] })).data, gLate = (await rpc(p, 'agent_sale_get', { p_id: out.later.ids[1] })).data;
  expect(gEarly.bedrooms === 3 && gLate.bedrooms === 4 && gLate.price === 640000 && gLate.corrections.bedrooms.own === false, 'the earlier sale keeps 3 bedrooms; the later one shows Tim\'s 4, but not his price: ' + JSON.stringify([gEarly.bedrooms, gLate.bedrooms, gLate.price]));
  await p.goto(PB + 'appraisals/sales/' + out.later.ids[1]); await wait(p, 1200);
  out.lateSrc = await p.textContent('#slFig-bedrooms .sl-src');
  expect(/^Your correction on the sale of .+, which carries on to later sales of this home$/.test(out.lateSrc) && !(await p.$('#slUndo-bedrooms')), 'the later sale says where the correction came from: ' + out.lateSrc);
  await p.click('#slPen'); await wait(p, 400); await p.fill('#slIn-bedrooms', '5'); await p.click('#slEditSave'); await wait(p, 900);
  expect((await rpc(p, 'agent_sale_get', { p_id: 'MS1' })).data.bedrooms === 4 && (await rpc(p, 'agent_sale_get', { p_id: out.later.ids[1] })).data.bedrooms === 5, 'a later correction takes over from its own sale, and the earlier one stays');

  // ── notes by audience ──
  await p.goto(PB + 'appraisals/sales/MS1'); await wait(p, 1200);
  await p.fill('#slNote', 'RB private: the vendor was in a hurry.'); await p.click('#slNoteAdd'); await wait(p, 900);
  await p.fill('#slNote', 'RB visible: new roof in 2025.'); await p.evaluate(() => document.querySelector('input[name="slAud"][value="prospects"]').closest('label').scrollIntoView({ block: 'center' })); await p.click('label:has(input[name="slAud"][value="prospects"]) .ct'); await p.click('#slNoteAdd'); await wait(p, 900);
  out.notes = await p.evaluate(() => Array.from(document.querySelectorAll('.sl-note')).map(n => n.querySelector('.sl-nbody').textContent + ' / ' + n.querySelector('.pill').textContent));
  expect(out.notes.join('|') === 'RB private: the vendor was in a hurry. / Private (only you)|RB visible: new roof in 2025. / Visible to prospects', 'notes, each marked: ' + JSON.stringify(out.notes));
  expect(!(await side(p)), 'notes: no sideways scroll'); await shot(p, 'notes_390_light');
  // the property's next sale shows them too
  const g9 = (await rpc(p, 'agent_sale_get', { p_id: 'MS1' })).data;
  expect(g9.notes.length === 2, 'Tim reads both');
  // left out from the sale's page
  await p.click('label:has(#slOut) .ct'); await wait(p, 700);
  expect((await db(p)).market_sales.find(s => s.id === 'MS1').left_out === true && /Left out of appraisals/.test(await p.textContent('#slOutNote')), 'left out from the sale\'s page');
  out.ss2 = (await rpc(p, 'agent_appraisal_suburb_sales', { p_id: 'AVM' })).data;
  expect(!(out.ss2.rows || []).some(r => r.address === '12 Rbtest Street'), 'left out: gone from the past year\'s sales');
  await p.click('label:has(#slOut) .ct'); await wait(p, 700);
  // ── dark mode ──
  await p.emulateMedia({ colorScheme: 'dark' }); await wait(p, 300);
  expect(!(await side(p)), 'a sale\'s page in dark mode: no sideways scroll'); await shot(p, 'detail_390_dark');
  await p.evaluate(() => document.getElementById('slFig-bedrooms').scrollIntoView({ block: 'center' })); await wait(p, 200);
  await p.screenshot({ path: path.join(__dirname, 'out', 'sales_library_corrected_390_dark.png') });
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  out.listDark = await list(p);
  out.listDark = out.listDark.filter(x => x.id === 'MS1');
  expect(out.listDark[0].pills.includes('Corrected') && out.listDark[0].pills.includes('2 notes'), 'the list says what was corrected and noted: ' + JSON.stringify(out.listDark[0]));
  expect(!(await side(p)), 'the list in dark mode: no sideways scroll'); await shot(p, 'list_390_dark');
  await p.emulateMedia({ colorScheme: 'light' });

  // ── the Comparables screen: pick from the library ──
  await p.goto(PB + 'appraisals/AVM/comps'); await wait(p, 1400);
  out.pill = await p.evaluate(() => Array.from(document.querySelectorAll('[data-cmp="C1"] .pill')).map(x => x.textContent));
  expect(out.pill.includes('From the Sales library'), 'a linked comparable says so: ' + JSON.stringify(out.pill));
  await p.click('#cmpPickOpen'); await wait(p, 600);
  await p.fill('#cmpPickQ', 'Rbnew'); await p.click('#cmpPickGo'); await wait(p, 900);
  const pickId = (await db(p)).market_sales.find(s => s.listing_id === 'RB-L-9').id;
  await p.click('#cmpPick-' + pickId); await wait(p, 1000);
  D = await db(p);
  const nc = D.appraisal_comps.find(c => c.sale_id === pickId && c.appraisal_id === 'AVM');
  expect(nc && nc.price === 712500 && nc.bedrooms === 4 && nc.address === '5 Rbnew Crescent' && nc.position === 2, 'picked from the library: its figures come from there: ' + JSON.stringify(nc));
  expect(!(await side(p)), 'the picker: no sideways scroll'); await shot(p, 'comps_pick_390_light');
  // a linked comparable's figure changed on the Comparables screen is saved as Tim's correction in the library
  await p.click('#cmpEdit-C1'); await wait(p, 500);
  expect(!!(await p.$('#cfLinked')), 'the editor says its figures come from the library');
  await p.fill('#cfBaths', '2'); await p.click('#cfSave'); await wait(p, 1000);
  const g2 = (await rpc(p, 'agent_sale_get', { p_id: 'MS1' })).data;
  expect(g2.bathrooms === 2 && g2.corrections.bathrooms && (await db(p)).appraisal_comps.find(c => c.id === 'C1').bathrooms === 2, 'saved in the library as Tim\'s correction, and the comparable follows');

  // ── comparables added any other way: never linked; a figure Tim types is his correction; a sale not in the store is filed, not counted ──
  await p.evaluate(() => { const c = window.supabase.createClient(); return Promise.all([
    c.from('appraisal_comps').insert({ appraisal_id: 'AVM', position: 9, status: 'sold', address: '7 Rbhill Road, Rbhill', suburb: 'Rbhill', price: 655000, sold_on: new Date(Date.now() - 20 * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), bedrooms: 4, source: 'tim' }).select(),
    c.from('appraisal_comps').insert({ appraisal_id: 'AVM', position: 10, status: 'sold', address: '3 Rbnowhere Lane, Rbvale', suburb: 'Rbvale', price: 95000, sold_on: new Date(Date.now() - 12 * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), source: 'relab', gathered_at: new Date().toISOString() }).select()]); });
  D = await db(p);
  const typed = D.appraisal_comps.find(c => c.position === 9 && c.appraisal_id === 'AVM'), g7 = (await rpc(p, 'agent_sale_get', { p_id: 'MS2' })).data, nw = D.market_sales.find(s => s.address === '3 Rbnowhere Lane, Rbvale');
  expect(!typed.sale_id && typed.price === 655000 && g7.price === 655000 && g7.raw.price === 640000 && g7.bedrooms === 4, 'a typed comparable stays unlinked and its figures are Tim\'s corrections in the library: ' + JSON.stringify([g7.price, g7.raw.price, g7.bedrooms]));
  // editing one figure on that typed comparable corrects only that figure
  await p.evaluate(() => { const c = window.supabase.createClient(); return c.from('appraisal_comps').update({ days_to_sell: 33 }).eq('position', 9).eq('appraisal_id', 'AVM').select(); });
  const g7b = (await rpc(p, 'agent_sale_get', { p_id: 'MS2' })).data;
  expect(g7b.days_to_sell === 33 && g7b.price === 655000 && Object.keys(g7b.corrections).sort().join() === 'bedrooms,days_to_sell,price', 'an edit corrects only what it changed: ' + JSON.stringify(Object.keys(g7b.corrections)));
  expect(nw && nw.from_comps && !((await rpc(p, 'agent_appraisal_suburb_sales', { p_id: 'AVM' })).data.rows || []).some(r => /Rbnowhere/.test(r.address)), 'a lookup for a sale not in the store is filed from a comparable, and not counted');
  await p.goto(PB + 'appraisals/sales/' + nw.id); await wait(p, 1200);
  expect(!!(await p.$('#slFromComp')), 'its page says where it came from');
  // Tim, 25 December 2026: "make sure that it is clear that this will be seen by public"
  const pastWords = () => p.evaluate(() => ({ ct: document.querySelector('label:has(#slPast) .ct').textContent, pub: (document.querySelector('#slPastPub') || {}).textContent || null, seen: !!(document.querySelector('#slPastPub') || {}).offsetParent, note: document.querySelector('#slPastNote').textContent }));
  let pw = await pastWords();
  expect(pw.ct === 'Make it public and count it in the past year\'s sales' && pw.seen && /^The public will see this\. Its address, sold date and price go on the Dunedin Sales Report/.test(pw.pub) && pw.note === '', 'before the tick: the public will see its address, sold date and price: ' + JSON.stringify(pw));
  await p.click('label:has(#slPast) .ct'); await wait(p, 700);
  pw = await pastWords();
  expect(pw.note === 'Public now, and counted in the past year\'s sales. Copies already sent stay as they were.' && pw.seen, 'ticked: public now: ' + pw.note);
  expect(((await rpc(p, 'agent_appraisal_suburb_sales', { p_id: 'AVM' })).data.rows || []).some(r => /Rbnowhere/.test(r.address)), 'counted once Tim says so');
  expect(!(await side(p)), 'a sale from a comparable: no sideways scroll'); await shot(p, 'from_comp_390_light');
  // left out: never "public"; and that tick says when the public sees it again
  const outNote = () => p.textContent('#slOutNote'), tap = async id => { await p.click(`label:has(#${id}) .ct`); await wait(p, 700); };
  await tap('slOut');
  expect(await outNote() === 'Left out of appraisals and off the public report from now on. Copies already sent stay as they were.', 'left out: off the public report too: ' + await outNote());
  await tap('slPast'); await tap('slPast'); pw = await pastWords();
  expect(/^Saved, but not public or counted while the tick below leaves it out\./.test(pw.note), 'ticked while left out: not said to be public: ' + pw.note);
  await tap('slOut');
  expect(await outNote() === 'Counted on appraisals again, and the public can see it on the Dunedin Sales Report.', 'back in: the public can see it: ' + await outNote());
  // sold more than a year ago: not on the public report, so nothing said of it
  const soldOn = async d => { await p.evaluate(([id, v]) => window.supabase.createClient().from('market_sales').update({ sold_on: v }).eq('id', id).select(), [nw.id, d]); await p.reload(); await wait(p, 1200); };
  await soldOn(day(400)); pw = await pastWords();
  expect(pw.ct === 'Count it in the past year\'s sales' && pw.pub === null, 'sold over a year ago: nothing said of the public: ' + JSON.stringify(pw));
  await soldOn(nw.sold_on);
  // one that isn't a home never goes on the public report: the words as they were
  const typed0 = (await db(p)).market_sales.find(s => s.id === nw.id).property_type, kindOf = async t => { await p.evaluate(([id, v]) => window.supabase.createClient().from('market_sales').update({ property_type: v }).eq('id', id).select(), [nw.id, t]); await p.reload(); await wait(p, 1200); };
  await rpc(p, 'agent_sale_past_year', { p_id: nw.id, p_in: false }); await kindOf('Section');
  pw = await pastWords();
  expect(pw.ct === 'Count it in the past year\'s sales' && pw.pub === null, 'a sale that isn\'t a home: nothing said of the public: ' + JSON.stringify(pw));
  await p.click('label:has(#slPast) .ct'); await wait(p, 700);
  expect((await pastWords()).note === 'Counted in the past year\'s sales from now on. Copies already sent stay as they were.', 'and once ticked, the words as they were: ' + (await pastWords()).note);
  await kindOf(typed0 === undefined ? null : typed0);
  expect((await pastWords()).pub !== null, 'a home again: said again');
  // Tim removes a sale that is a linked comparable on a draft: it stays removed, and the comparable keeps its figures
  const before = (await db(p)).appraisal_comps.find(c => c.id === nc.id);
  await p.evaluate(id => window.supabase.createClient().from('market_sales').delete().eq('id', id), pickId);
  D = await db(p);
  const after = D.appraisal_comps.find(c => c.id === nc.id);
  expect(!D.market_sales.some(s => s.id === pickId || s.listing_id === 'RB-L-9') && !after.sale_id && after.price === before.price && after.bedrooms === before.bedrooms, 'a removed sale stays removed; the comparable keeps its own figures');
  // edits after the removal never file it back: the comparable that was linked, and a lookup for it on another appraisal; nor does an import
  await p.evaluate(id => window.supabase.createClient().from('appraisal_comps').update({ days_to_sell: 12 }).eq('id', id).select(), nc.id);
  await p.evaluate(d => window.supabase.createClient().from('appraisal_comps').insert({ appraisal_id: 'AVM', position: 11, status: 'sold', address: '5 Rbnew Crescent', suburb: 'Rbhill', price: 712500, sold_on: d, bedrooms: 4, source: 'relab', gathered_at: new Date().toISOString() }).select(), day(3));
  const lk = (await db(p)).appraisal_comps.find(c => c.position === 11 && c.appraisal_id === 'AVM');
  await p.evaluate(id => window.supabase.createClient().from('appraisal_comps').update({ bedrooms: 5 }).eq('id', id).select(), lk.id);
  out.reimp = (await rpc(p, 'agent_sales_import', { p_batch: { format: 'mre.sales/1', sales: [{ listing_id: 'RB-L-9', address: '5 Rbnew Crescent', suburb: 'Rbhill', sold_on: day(3), price: 712500 }] } })).data;
  expect(!(await db(p)).market_sales.some(s => s.listing_id === 'RB-L-9' || /Rbnew/.test(s.address)) && out.reimp.added === 0 && /You removed this sale/.test((out.reimp.skipped[0] || {}).why), 'edits and an import after the removal leave it gone: ' + JSON.stringify(out.reimp));
  // Tim lets it back in from the library
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  out.removedList = await p.evaluate(() => Array.from(document.querySelectorAll('#slRemoved li strong')).map(x => x.textContent));
  expect(out.removedList.join('|') === '5 Rbnew Crescent', 'the library lists the sale he removed: ' + JSON.stringify(out.removedList));
  expect(!(await side(p)), 'removed sales: no sideways scroll');
  await p.click('#slRemoved [data-sl-restore]'); await wait(p, 700);
  out.reimp2 = (await rpc(p, 'agent_sales_import', { p_batch: { format: 'mre.sales/1', sales: [{ listing_id: 'RB-L-9', address: '5 Rbnew Crescent', suburb: 'Rbhill', sold_on: day(3), price: 712500 }] } })).data;
  expect(out.reimp2.added === 1, 'let back in: the next import files it again');

  // ── nobody but Tim: a vendor never reads a note (private or not), a sale, or the storage ──
  const V = await mk(390); const vp = V.p;
  await signIn(vp, VENDOR, null); await vp.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(await db(p)));
  await vp.goto(PB); await wait(vp, 800);
  out.vend = await vp.evaluate(async () => { const c = window.supabase.createClient();
    const n = await c.from('property_notes').select('*'), s = await c.from('market_sales').select('*'), g = await c.rpc('agent_sale_get', { p_id: 'MS1' }), w = await c.rpc('agent_storage_watch'), cr = await c.from('sale_corrections').select('*');
    return { notes: (n.data || []).length, sales: (s.data || []).length, get: !!g.error, watch: !!w.error, cor: (cr.data || []).length }; });
  expect(out.vend.notes === 0 && out.vend.sales === 0 && out.vend.get && out.vend.watch && out.vend.cor === 0, 'a vendor reads no notes, sales or corrections, and the functions refuse: ' + JSON.stringify(out.vend));
  await V.ctx.close();

  // ── every type in the library, a type filter, and medians by type (Tim, 2 December 2026) ──
  out.types = (await rpc(p, 'agent_sales_import', { p_batch: { format: 'mre.sales/1', gathered_at: now, sales: [
    { listing_id: 'RB-T-1', address: '31 Rbblock Road', suburb: 'Rbvale', sold_on: day(30), price: 900000, property_type: 'Lifestyle' },
    { listing_id: 'RB-T-2', address: '32 Rbblock Road', suburb: 'Rbvale', sold_on: day(31), price: 1000000, property_type: 'Lifestyle block' },
    { listing_id: 'RB-T-3', address: '33 Rbblock Road', suburb: 'Rbhill', sold_on: day(32), price: 1100000, property_type: 'lifestyle' },
    { listing_id: 'RB-T-4', address: '34 Rbshop Street', suburb: 'Rbvale', sold_on: day(33), price: 800000, property_type: 'Commercial' },
    { listing_id: 'RB-T-5', address: '35 Rbfamily Street', suburb: 'Rbvale', sold_on: day(34), price: 120000, property_type: 'House' }] } })).data;
  expect(out.types.added === 5, 'every type is collected: ' + JSON.stringify(out.types));
  const fam = (await db(p)).market_sales.find(x => x.listing_id === 'RB-T-5').id;
  await rpc(p, 'agent_market_sale_leave_out', { p_id: fam, p_left_out: true });   // a family transfer: not a market sale
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  await p.click('.sl-more summary'); await p.selectOption('#slType', 'lifestyle'); await wait(p, 800);
  out.life = await list(p);
  expect(out.life.length === 3 && out.life.every(x => x.pills.includes('Lifestyle block')), 'the type filter: lifestyle blocks, each labelled: ' + JSON.stringify(out.life.map(x => x.addr)));
  await p.selectOption('#slType', ''); await wait(p, 800); if (!(await p.isVisible('#slGroup'))) await p.click('.sl-more summary'); await p.selectOption('#slGroup', 'G1'); await wait(p, 1000);
  out.meds = await p.evaluate(() => { const m = document.querySelector('#slMedians'); return m ? { rows: Array.from(m.querySelectorAll('li')).map(li => li.dataset.kind + ': ' + li.innerText.replace(/\s+/g, ' ')), nm: (m.querySelector('.sl-nonmarket') || {}).textContent || '' } : null; });
  out.medsRpc = (await rpc(p, 'agent_sales_medians', { p_filter: { group: 'G1' } })).data;
  expect(out.medsRpc.kinds.lifestyle.n === 3 && out.medsRpc.kinds.lifestyle.median === 1000000 && out.medsRpc.kinds.section.n === 1 && out.medsRpc.kinds.section.median === undefined && out.medsRpc.kinds.section.sales.length === 1
    && out.medsRpc.non_market.length === 1 && out.medsRpc.non_market[0].non_market === true && !Object.values(out.medsRpc.kinds).some(k => (k.sales || []).some(x => x.id === fam)), 'medians by type: ' + JSON.stringify(out.medsRpc));
  expect(out.meds && out.meds.rows.some(r => /^lifestyle: Lifestyle blocks 3 sales, median \$1,000,000/.test(r)) && out.meds.rows.some(r => /^section: Sections One sale, too few for a median 1 Rbland Road \$250,000/.test(r)) && /35 Rbfamily Street \$120,000/.test(out.meds.nm),
    'the medians card: ' + JSON.stringify(out.meds));
  expect(!((await rpc(p, 'agent_appraisal_suburb_sales', { p_id: 'AVM' })).data.rows || []).some(r => /Rbblock|Rbshop|Rbfamily/.test(r.address)), 'appraisals still count homes only');
  expect(!(await side(p)), 'medians by type: no sideways scroll'); await p.evaluate(() => document.getElementById('slMedians').scrollIntoView({ block: 'start' })); await p.screenshot({ path: path.join(__dirname, 'out', 'sales_library_medians_390_light.png') });

  // ── 055: a house number's letter with or without a space is one property, on any street (one-word streets too) ──
  out.letter = (await rpc(p, 'agent_sales_import', { p_batch: { format: 'mre.sales/1', gathered_at: now, sales: [
    { listing_id: 'RB-Q-1', address: '19 B Rbesplanade', suburb: 'Rbcoast', sold_on: day(5), price: 800000, bedrooms: 3, property_type: 'House' },
    { listing_id: 'RB-Q-2', address: '19B Rbesplanade', suburb: 'Rbcoast', sold_on: day(300), price: 700000, bedrooms: 3, property_type: 'House' },
    { address: '19B Rbesplanade', suburb: 'Rbcoast', sold_on: day(5), price: 800000 },
    { listing_id: 'RB-Q-3', address: 'Lot 2 Rbcoast Road', suburb: 'Rbcoast', sold_on: day(6), price: 200000, property_type: 'Section' },
    { listing_id: 'RB-Q-4', address: 'Lot 3 Rbcoast Road', suburb: 'Rbcoast', sold_on: day(6), price: 210000, property_type: 'Section' },
    { listing_id: 'RB-Q-5', address: '14A Rbcoast Road', suburb: 'Rbcoast', sold_on: day(7), price: 500000 },
    { listing_id: 'RB-Q-6', address: '14 Rbcoast Road', suburb: 'Rbcoast', sold_on: day(7), price: 510000 }] } })).data;
  expect(out.letter.added === 6 && out.letter.ids[2] === out.letter.ids[0], 'the other spelling on the same day matches the stored sale; Lot 2 and Lot 3, 14A and 14 stay apart: ' + JSON.stringify(out.letter));
  await rpc(p, 'agent_property_note_add', { p_sale: out.letter.ids[0], p_body: 'RB note written on 19 B.', p_audience: 'private' });
  out.letterNotes = (await rpc(p, 'agent_sale_get', { p_id: out.letter.ids[1] })).data;
  expect(out.letterNotes.prop_key === '19b rbesplanade|rbcoast' && out.letterNotes.notes.length === 1, 'the note shows on the sale written 19B: ' + out.letterNotes.prop_key);

  // ── the storage watch: 80% puts it on Needs you ──
  await p.evaluate(() => localStorage.setItem('mockStorageUse', JSON.stringify({ db: 52428800, files: Math.round(0.79 * 107374182400) })));
  await p.goto(PB); await wait(p, 1500);
  out.home79 = await p.evaluate(() => document.querySelector('#pNeeds').innerText);
  expect(!/Photos and files at/.test(out.home79), 'at 79%: nothing on Needs you');
  await p.evaluate(() => localStorage.setItem('mockStorageUse', JSON.stringify({ db: 52428800, files: Math.round(0.85 * 107374182400) })));
  await p.goto(PB); await wait(p, 1500);
  out.home85 = await p.evaluate(() => document.querySelector('#pNeeds').innerText);
  expect(/Photos and files at 85% of your plan/.test(out.home85) && /85 GB of 100 GB/.test(out.home85), 'at 85%: on Needs you, in plain words: ' + out.home85.slice(0, 200));
  expect(!(await side(p)), 'Home with the alert: no sideways scroll'); await shot(p, 'home_alert_390_light');
  await p.goto(PB); await wait(p, 1500);
  expect(((await p.evaluate(() => document.querySelector('#pNeeds').innerText)).match(/Photos and files at/g) || []).length === 1, 'checked again: one alert, not two');
  await p.click('#pNeeds [data-needdone]'); await wait(p, 1000);
  expect(!(await db(p)).storage_alerts.some(a => !a.seen_at), 'Tim ticks it Done');
  await p.goto(PB); await wait(p, 1500);
  expect(!/Photos and files at/.test(await p.evaluate(() => document.querySelector('#pNeeds').innerText)), 'once done, not back the same week while it stays over');
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  out.space = await p.textContent('#slSpace');
  expect(/Database/.test(out.space) && /Database\s*50 MB of 8 GB \(0\.6%\)/.test(out.space) && /Photos and files\s*85 GB of 100 GB \(85%\)/.test(out.space), 'the space used at the foot of the library: ' + out.space);
  expect(/Assumed: the Supabase Pro plan's included 8 GB database disk and 100 GB file storage/.test(out.space), 'the assumption is said');

  // ── small build 1, part (a) (Tim, 12 December 2026): a comparable picked from the library brings the library's photos ──
  // Sale A has ten photos (stored in the reverse of the library's order, so the order is proved), from an earlier listing; sale D has
  // three; sale B has none. A comparable that came from sale D earlier has no photos. The sent appraisal's comparable is linked to D too.
  {
    const libPh = (n, tag) => Array.from({ length: n }, (_, i) => ({ path: `sales/RB-${tag}/${tag.toLowerCase()}${i + 1}.jpg`, position: i + 1 })).reverse();
    const PA = libPh(10, 'A'), PD = libPh(3, 'D'), SOX = {};
    // real PNG bytes (solid colours), as a data address: a picture a browser can draw, where the SVG panels above are not valid as a JPEG
    const crc = b => { let c, t = [], r = 0xffffffff; for (let n = 0; n < 256; n++) { c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } for (const x of b) r = t[(r ^ x) & 255] ^ (r >>> 8); return (r ^ 0xffffffff) >>> 0; };
    const chunk = (ty, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(ty), d]), c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([l, td, c]); };
    const png = (r, g, bl) => { const w = 120, h = 80, ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 2; const row = Buffer.concat([Buffer.from([0]), Buffer.from(Array.from({ length: w }, () => [r, g, bl]).flat())]);
      return 'data:image/png;base64,' + Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', require('zlib').deflateSync(Buffer.concat(Array.from({ length: h }, () => row)))), chunk('IEND', Buffer.alloc(0))]).toString('base64'); };
    [...PA, ...PD].forEach((x, i) => { SOX[x.path] = { size: 150000, mime: 'image/jpeg', bucket: 'sales-library', url: png(60 + (i * 37) % 150, 90 + (i * 61) % 120, 110 + (i * 23) % 100) }; });
    const D0 = await db(p);
    D0.market_sales.push(sale('A', 'Rbzed', 15, 520000, '21 Rbzed Street', 'house', { listing_id: 'RB-A', photos: PA, photos_earlier: true }), sale('B', 'Rbzed', 16, 530000, '23 Rbzed Street', 'house', { listing_id: 'RB-B' }),
      sale('D', 'Rbzed', 17, 540000, '25 Rbzed Street', 'house', { listing_id: 'RB-D', photos: PD }));
    Object.assign(D0.storage_objects, SOX);
    D0.appraisal_views.push({ id: 'AVL', property_id: 'P1', title: 'z', address: '9 Rbhome Street, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] });
    D0.appraisal_comps.push(comp('CL1', 'AVL', 1, { sale_id: 'MSD', address: '25 Rbzed Street', suburb: 'Rbzed' }), comp('CL3', 'AVL', 2, { address: '3 Rbhand Road', suburb: 'Rbzed' }));
    D0.appraisal_comps.find(c => c.id === 'CS1').sale_id = 'MSD';
    await p.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(D0));
    const bring = id => p.evaluate(i => { const e = document.getElementById('cmpBring-' + i); return e ? { text: e.querySelector('.cmp-bring-t').textContent, state: e.dataset.state, retry: !!document.getElementById('cmpBringBtn-' + i), full: e.textContent.replace(/\s+/g, ' ').trim() } : null; }, id);
    const mediaOf = async cid => ((await db(p)).appraisal_media || []).filter(m => m.comp_id === cid).sort((x, y) => x.position - y.position);
    const rowOf = addr => p.evaluate(a => { const li = Array.from(document.querySelectorAll('li[data-cmp]')).find(l => l.querySelector('strong').textContent.startsWith(a)); return li ? { id: li.dataset.cmp, photos: li.querySelectorAll('.cmp-ord [data-ord]').length, bring: (li.querySelector('.cmp-bring') || {}).textContent || null, note: (li.querySelector('.cmp-priv') || {}).textContent || '' } : null; }, addr);
    const logOf = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockSlDownLog') || '[]'));
    const SH = path.join(__dirname, 'out');
    await p.goto(PB + 'appraisals/AVL/comps'); await wait(p, 1500);
    // 2. an older comparable from the library with no photos: the small button; a hand-typed one has none
    out.bl = await p.evaluate(() => ({ b1: (document.getElementById('cmpBringBtn-CL1') || {}).textContent || null, b3: !!document.getElementById('cmpBringBtn-CL3'), n: document.querySelectorAll('[data-cmp-bring]').length }));
    expect(out.bl.b1 === 'Bring the photos from the Sales library' && !out.bl.b3 && out.bl.n === 1, 'a photo-less comparable from the library offers the button, a typed one does not: ' + JSON.stringify(out.bl));
    expect(!(await side(p)), 'the bring button: no sideways scroll at 390');
    await p.evaluate(() => localStorage.removeItem('mockSlDownLog'));
    await p.click('#cmpBringBtn-CL1'); await wait(p, 1800); for (let i = 0; i < 40 && ((await bring('CL1')) || {}).state !== 'done'; i++) await wait(p, 200);   // 082: each is made ready (redrawn, with its preview) before it is filed
    let m1 = await mediaOf('CL1');
    out.cl1 = { names: m1.map(m => m.file_name), pos: m1.map(m => m.position), cover: m1.map(m => m.cover), src: m1.map(m => m.source), row: await rowOf('25 Rbzed'), line: await bring('CL1') };
    expect(out.cl1.names.join() === 'RB-D_d1.jpg,RB-D_d2.jpg,RB-D_d3.jpg' && out.cl1.pos.join() === '1,2,3' && out.cl1.cover.every(c => !c) && out.cl1.src.every(s => s === 'library'), 'three photos in the library\'s order, none the print photo, marked as the library\'s (082): ' + JSON.stringify(out.cl1));
    expect(out.cl1.row.photos === 3 && out.cl1.line.text === '3 photos brought across' && !out.cl1.line.retry && out.cl1.row.note === '' && !(await p.$('#cmpBringBtn-CL1')), 'shown on the Comparables screen, with "3 photos brought across", no button, no note (the sale is not from an earlier listing): ' + JSON.stringify([out.cl1.row, out.cl1.line]));
    // 1. picking a library sale: the comparable is added at once, its photos follow with progress, the screen stays free, a failed photo is skipped
    await p.evaluate(() => { localStorage.setItem('mockSlDownDelay', '250'); localStorage.setItem('mockSlDownFail', JSON.stringify(['sales/RB-A/a2.jpg', 'sales/RB-A/a5.jpg', 'sales/RB-A/a9.jpg'])); localStorage.removeItem('mockSlDownLog'); });
    await p.click('#cmpPickOpen'); await wait(p, 600);
    await p.fill('#cmpPickQ', 'Rbzed Street'); await p.click('#cmpPickGo'); await wait(p, 900);
    await p.click('#cmpPick-MSA'); await wait(p, 900);
    const ra = await rowOf('21 Rbzed'); const CA = ra && ra.id;
    out.mid = { row: ra, line: CA && await bring(CA), add: await p.evaluate(() => !document.getElementById('cmpAdd').disabled) };
    expect(CA && out.mid.line && /^Bringing 10 photos from the Sales library\.\.\./.test(out.mid.line.text) && out.mid.line.state === 'busy' && out.mid.row.photos === 0 && out.mid.add, 'the comparable is there with its progress line at once, the rest of the screen free: ' + JSON.stringify(out.mid));
    expect(!(await side(p)), 'mid-way: no sideways scroll at 390'); await p.evaluate(c => document.querySelector('[data-cmp="' + c + '"]').scrollIntoView({ block: 'start' }), CA); await wait(p, 200);
    await p.evaluate(() => Array.from(document.querySelectorAll('header, .top, .bar')).forEach(e => { if (['fixed', 'sticky'].includes(getComputedStyle(e).position)) e.style.visibility = 'hidden'; })); await (await p.$('[data-cmp="' + CA + '"]')).screenshot({ path: path.join(SH, 'sales_library_bringing_390.png') });
    await p.click('#cmpAdd'); await wait(p, 300);   // the screen is not blocked: the editor opens while the photos come
    expect(!!(await p.$('#cmpEditor')), 'the editor opens while the photos are coming');
    await wait(p, 3800);
    out.part = { line: await bring(CA), names: (await mediaOf(CA)).map(m => m.file_name), pos: (await mediaOf(CA)).map(m => m.position), editor: !!(await p.$('#cmpEditor')), log: await logOf() };
    expect(out.part.line && out.part.line.text === '7 of 10 photos brought across.' && out.part.line.retry && out.part.line.state === 'partial' && out.part.editor, 'a failed photo is skipped: "7 of 10 photos brought across." with Try again, and the open editor is left alone: ' + JSON.stringify(out.part));
    expect(out.part.names.join() === ['a1', 'a3', 'a4', 'a6', 'a7', 'a8', 'a10'].map(n => 'RB-A_' + n + '.jpg').join() && out.part.pos.join() === '1,2,3,4,5,6,7', 'the seven that came are in the library\'s order (by position, not by how they were stored), numbered one after another: ' + JSON.stringify([out.part.names, out.part.pos]));
    expect(out.part.log.length === 10 && new Set(out.part.log).size === 10 && out.part.log[0] === 'sales/RB-A/a1.jpg' && out.part.log[9] === 'sales/RB-A/a10.jpg', 'each library photo was asked for once, in the library\'s order: ' + JSON.stringify(out.part.log));
    await p.click('#cfCancel'); await wait(p, 1200);
    out.part2 = await rowOf('21 Rbzed');
    expect(out.part2.photos === 7 && /7 of 10 photos brought across\. Try again/.test(out.part2.bring) && /Photos from an earlier listing/.test(out.part2.note), 'seven photos on the comparable, the partial line, and the earlier-listing note in Tim\'s own note: ' + JSON.stringify(out.part2));
    await p.evaluate(c => document.querySelector('[data-cmp="' + c + '"]').scrollIntoView({ block: 'start' }), CA); await wait(p, 200);
    await p.evaluate(() => Array.from(document.querySelectorAll('header, .top, .bar')).forEach(e => { if (['fixed', 'sticky'].includes(getComputedStyle(e).position)) e.style.visibility = 'hidden'; })); await (await p.$('[data-cmp="' + CA + '"]')).screenshot({ path: path.join(SH, 'sales_library_partial_390.png') });
    // the retry brings only the missing three: no duplicates
    await p.evaluate(() => { localStorage.setItem('mockSlDownDelay', '0'); localStorage.setItem('mockSlDownFail', '[]'); localStorage.removeItem('mockSlDownLog'); });
    await p.click('#cmpBringBtn-' + CA); await wait(p, 2500);
    const m2 = await mediaOf(CA);
    out.retry = { names: m2.map(m => m.file_name), pos: m2.map(m => m.position), log: await logOf(), line: await bring(CA), row: await rowOf('21 Rbzed') };
    expect(out.retry.log.join() === 'sales/RB-A/a2.jpg,sales/RB-A/a5.jpg,sales/RB-A/a9.jpg', 'the retry asked for only the three missing: ' + JSON.stringify(out.retry.log));
    expect(out.retry.names.join() === ['a1','a3','a4','a6','a7','a8','a10','a2','a5','a9'].map(n => 'RB-A_' + n + '.jpg').join() && out.retry.pos.join() === '1,2,3,4,5,6,7,8,9,10' && new Set(out.retry.names).size === 10, 'ten photos, none twice, the retried ones after everything there: ' + JSON.stringify([out.retry.names, out.retry.pos]));
    expect(out.retry.line.text === '10 photos brought across' && !out.retry.line.retry && out.retry.row.photos === 10 && (out.retry.row.note.match(/Photos from an earlier listing/g) || []).length === 1, 'then "10 photos brought across", ten on screen, the note once: ' + JSON.stringify(out.retry));
    expect(!(await side(p)), 'ten photos on a comparable: no sideways scroll at 390'); await p.evaluate(c => document.querySelector('[data-cmp="' + c + '"]').scrollIntoView({ block: 'start' }), CA); await wait(p, 200);
    await p.evaluate(() => Array.from(document.querySelectorAll('header, .top, .bar')).forEach(e => { if (['fixed', 'sticky'].includes(getComputedStyle(e).position)) e.style.visibility = 'hidden'; })); await (await p.$('[data-cmp="' + CA + '"]')).screenshot({ path: path.join(SH, 'sales_library_brought_390.png') });
    // the appraisal shows them (it reads the appraisal's own photos), in that order
    await p.goto(PB + 'appraisals/AVL'); await wait(p, 1500);
    out.onAppr = await p.evaluate(c => { const car = document.querySelector('.apv-comp[data-comp="' + c + '"] .apv-car'); return car ? { n: car.dataset.n, imgs: car.querySelectorAll('img').length } : null; }, CA);
    expect(out.onAppr && out.onAppr.n === '10' && out.onAppr.imgs === 10, 'the appraisal shows the ten photos: ' + JSON.stringify(out.onAppr));
    out.onAppr1 = await p.evaluate(() => { const car = document.querySelector('.apv-comp[data-comp="CL1"] .apv-car'); return car ? car.querySelectorAll('img').length : null; });
    expect(out.onAppr1 === 3, 'and the older comparable\'s three: ' + out.onAppr1);
    // a sale with no photos: nothing added, nothing shown; reload keeps it so; a typed comparable is untouched
    await p.goto(PB + 'appraisals/AVL/comps'); await wait(p, 1200);
    await p.click('#cmpPickOpen'); await wait(p, 500); await p.fill('#cmpPickQ', 'Rbzed Street'); await p.click('#cmpPickGo'); await wait(p, 800);
    await p.click('#cmpPick-MSB'); await wait(p, 1500);
    const rb = await rowOf('23 Rbzed');
    out.none = { row: rb, media: rb && (await mediaOf(rb.id)).length, btn: await p.evaluate(() => document.querySelectorAll('[data-cmp-bring]').length) };
    expect(rb && out.none.media === 0 && rb.bring === null && out.none.btn === 0, 'a sale with no photos adds none and shows nothing extra: ' + JSON.stringify(out.none));
    await p.goto(PB + 'appraisals/AVL/comps'); await wait(p, 1200);
    out.none2 = await p.evaluate(() => ({ btn: document.querySelectorAll('[data-cmp-bring]').length, lines: document.querySelectorAll('.cmp-bring').length, hand: Array.from(document.querySelectorAll('li[data-cmp]')).find(l => l.dataset.cmp === 'CL3').querySelectorAll('.cmp-bring').length }));
    expect(out.none2.btn === 0 && out.none2.lines === 0 && out.none2.hand === 0, 'after a reload: no button anywhere (the ten and the three are filed, the sale with none has none, the typed one is untouched): ' + JSON.stringify(out.none2));
    // a sent appraisal offers nothing
    await p.goto(PB + 'appraisals/AVS/comps'); await wait(p, 1200);
    out.sent = await p.evaluate(() => ({ btn: document.querySelectorAll('[data-cmp-bring]').length, lines: document.querySelectorAll('.cmp-bring').length, pick: !!document.getElementById('cmpPickOpen'), row: !!document.querySelector('li[data-cmp="CS1"]') }));
    expect(out.sent.row && out.sent.btn === 0 && out.sent.lines === 0 && !out.sent.pick, 'a sent appraisal offers nothing, though its comparable came from the library: ' + JSON.stringify(out.sent));
    // a vendor cannot read a library photo, and nothing here changes that
    const dv = await p.evaluate(() => window.__mockDB && 1); expect(dv, 'the mock is there');
    const V2 = await mk(390); await signIn(V2.p, VENDOR, null); await V2.p.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(await db(p))); await V2.p.goto(PB); await wait(V2.p, 800);
    out.vdl = await V2.p.evaluate(async () => { const r = await window.supabase.createClient().storage.from('sales-library').download('sales/RB-A/a1.jpg'); return { data: !!r.data, err: !!r.error }; });
    expect(!out.vdl.data && out.vdl.err, 'a vendor cannot read a library photo: ' + JSON.stringify(out.vdl)); await V2.ctx.close();
  }

  // ── small build 1, part (a) fix round: one run at a time, the right screen, positions, the note first, reasons, remove, send ──
  {
    const libPh = (n, tag, ext) => Array.from({ length: n }, (_, i) => ({ path: `sales/RB-${tag}/${tag.toLowerCase()}${i + 1}.${ext || 'jpg'}`, position: i + 1 }));
    const SOY = {}, add = (list) => list.forEach(x => { SOY[x.path] = { size: 150000, mime: 'image/jpeg', bucket: 'sales-library', url: pic(1, '#456') }; });
    const PE = libPh(6, 'E'), PG = libPh(3, 'G'), PH = libPh(3, 'H'), PI = libPh(2, 'I'), PJ = libPh(6, 'J'), PF = [{ path: 'sales/RB-F/f1.jpg', position: 1 }, { path: 'sales/RB-F/f2.jpg', position: 2 }, { path: 'sales/RB-F/f3.gif', position: 3 }, { path: 'sales/RB-F/f4.jpg', position: 4 }];
    add(PE); add(PG); add(PH); add(PI); add(PJ); SOY['sales/RB-F/f1.jpg'] = { size: 1, mime: 'image/jpeg', bucket: 'sales-library', url: pic(1, '#456') };
    SOY['sales/RB-F/f2.jpg'] = { size: 1, mime: 'image/jpeg', bucket: 'sales-library', url: pic(1, '#456'), big: true }; SOY['sales/RB-F/f3.gif'] = { size: 1, mime: 'image/gif', bucket: 'sales-library', url: pic(1, '#456') };   // f4 is not in the library any more
    const D1 = await db(p), L = (id, tag, ph, x) => sale(id, 'Rbzed', 20, 500000, id + ' Rbfix Street', 'house', Object.assign({ listing_id: 'RB-' + tag, photos: ph }, x || {}));
    D1.market_sales.push(L('E', 'E', PE), L('F', 'F', PF), L('G', 'G', PG), L('H', 'H', PH), L('I', 'I', PI, { photos_earlier: true }), L('J', 'J', PJ));
    Object.assign(D1.storage_objects, SOY);
    D1.appraisal_views.push({ id: 'AVB2', property_id: 'P1', title: 'q', address: '88 Rbother Road, Rbvale', prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] });
    const cm = (id, sid, n) => comp(id, 'AVL', n, { sale_id: 'MS' + sid, address: sid + ' Rbfix Street', suburb: 'Rbzed' });
    D1.appraisal_comps.push(cm('CM1', 'E', 3), cm('CM2', 'F', 4), cm('CM3', 'G', 5), cm('CM4', 'H', 6), cm('CM5', 'I', 7), cm('CM6', 'J', 8), comp('CB1', 'AVB2', 1, { address: '77 Rbother Road, Rbvale' }));
    await p.evaluate(s => { localStorage.setItem('mockdb', s); ['mockSlDownDelay', 'mockSlDownFail', 'mockSlDownLog'].forEach(k => localStorage.removeItem(k)); }, JSON.stringify(D1));
    const go = to => p.evaluate(t => { const a = document.createElement('a'); a.href = '#'; a.dataset.plink = t; document.body.appendChild(a); a.click(); a.remove(); }, to);
    const media = async cid => ((await db(p)).appraisal_media || []).filter(m => m.comp_id === cid).sort((x, y) => x.position - y.position);
    const nm = async cid => (await media(cid)).map(m => m.file_name + '@' + m.position);
    const bl = id => p.evaluate(i => { const e = document.getElementById('cmpBring-' + i); return e ? { text: e.querySelector('.cmp-bring-t').textContent, retry: !!document.getElementById('cmpBringBtn-' + i) } : null; }, id);
    // M1: two taps in the same tick, and a tap while it goes: every photo once
    await p.goto(PB + 'appraisals/AVL/comps'); await wait(p, 1500);
    await p.evaluate(() => localStorage.setItem('mockSlDownDelay', '150'));
    await p.evaluate(() => { const b = document.getElementById('cmpBringBtn-CM1'); b.click(); b.click(); });
    await wait(p, 300); out.m1tap = await p.evaluate(() => { const b = document.getElementById('cmpBringBtn-CM1'); return b ? b.disabled : 'gone'; });
    await wait(p, 2500);
    out.m1 = await nm('CM1'); out.m1log = (await p.evaluate(() => JSON.parse(localStorage.getItem('mockSlDownLog') || '[]'))).filter(x => /RB-E/.test(x));
    expect(out.m1.join() === [1, 2, 3, 4, 5, 6].map(i => 'RB-E_e' + i + '.jpg@' + i).join() && out.m1log.length === 6 && (out.m1tap === true || out.m1tap === 'gone'), 'two taps in the same tick: each photo once, the button disabled while it goes: ' + JSON.stringify([out.m1, out.m1log.length, out.m1tap]));
    // two tabs: another tab files e1..e3 on a fresh comparable while this one is running: nothing doubled
    await p.evaluate(() => localStorage.setItem('mockSlDownLog', '[]'));
    // M2 and send: photos arriving for a comparable on A while Tim is on B's Comparables screen, and on A's Send step
    await p.goto(PB + 'appraisals/AVL/comps'); await wait(p, 1500);
    await p.evaluate(() => localStorage.setItem('mockSlDownDelay', '700'));
    await p.click('#cmpBringBtn-CM3'); await wait(p, 500);
    await go('appraisals/AVL/send'); await wait(p, 1200);
    await p.evaluate(() => { const r = document.querySelector('#apSendPage input[type=checkbox]'); });
    out.sendMsg = await p.evaluate(async () => { const b = document.getElementById('apSendBtn'); b.click(); await new Promise(r => setTimeout(r, 400)); const n = b.parentElement.querySelector('.btn-note, [role=status]') || document.getElementById('bn-apSendBtn'); return n ? n.textContent : null; });
    expect(out.sendMsg === 'Photos are still coming across from the Sales library for a comparable. Wait for them to finish, then send.', 'Send says plainly to wait while photos are still coming: ' + out.sendMsg);
    await go('appraisals/AVB2/comps'); await wait(p, 1200);
    out.m2a = await p.evaluate(() => ({ lede: (document.querySelector('#cmpPage .lede') || {}).textContent, ids: Array.from(document.querySelectorAll('li[data-cmp]')).map(l => l.dataset.cmp) }));
    await wait(p, 3500);
    out.m2b = await p.evaluate(() => ({ lede: (document.querySelector('#cmpPage .lede') || {}).textContent, ids: Array.from(document.querySelectorAll('li[data-cmp]')).map(l => l.dataset.cmp), aid: document.getElementById('cmpPage').dataset.aid }));
    expect(out.m2a.ids.join() === 'CB1' && out.m2b.ids.join() === 'CB1' && /88 Rbother Road/.test(out.m2b.lede) && out.m2b.aid === 'AVB2', 'B keeps its own list and address when the photos for A finish: ' + JSON.stringify([out.m2a, out.m2b]));
    out.m2c = await nm('CM3'); expect(out.m2c.length === 3, 'and A\'s photos are on A: ' + JSON.stringify(out.m2c));
    await go('appraisals/AVL/send'); await wait(p, 1000);
    out.sendOk = await p.evaluate(async () => { const b = document.getElementById('apSendBtn'); b.click(); await new Promise(r => setTimeout(r, 400)); const n = document.getElementById('bn-apSendBtn'); return n ? n.textContent : null; });
    expect(!/Photos are still coming/.test(out.sendOk || ''), 'once they have finished, Send no longer says to wait: ' + out.sendOk);
    // SF4: reasons, and no Try again for what can never work
    await p.evaluate(() => localStorage.setItem('mockSlDownDelay', '0'));
    await p.goto(PB + 'appraisals/AVL/comps'); await wait(p, 1500);
    await p.click('#cmpBringBtn-CM2'); await wait(p, 2500);
    out.sf4 = await bl('CM2'); out.sf4n = await nm('CM2');
    expect(out.sf4 && out.sf4.text === '1 of 4 photos brought across. 1 is over 15 MB, 1 is not a JPEG, PNG or WebP photo and 1 is no longer in the Sales library, so they were left out.' && !out.sf4.retry && out.sf4n.join() === 'RB-F_f1.jpg@1', 'each reason said, no Try again for what can never work: ' + JSON.stringify([out.sf4, out.sf4n]));
    // SF2: a hand photo takes the next place, a retried library photo goes after everything there
    await p.evaluate(() => localStorage.setItem('mockSlDownFail', JSON.stringify(['sales/RB-H/h2.jpg'])));
    await p.click('#cmpBringBtn-CM4'); await wait(p, 2000);
    out.sf2a = await nm('CM4');
    await p.setInputFiles('[data-cmp-photos="CM4"]', { name: 'hand.png', mimeType: 'image/png', buffer: Buffer.from('89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000d49444154789c6360000002000154a24f5d0000000049454e44ae426082', 'hex') }); await wait(p, 1800);
    out.sf2b = await nm('CM4'); expect((await bl('CM4')) && (await bl('CM4')).retry, 'a failed one offers Try again');
    await p.evaluate(() => localStorage.setItem('mockSlDownFail', '[]')); await p.click('#cmpBringBtn-CM4'); await wait(p, 2000);
    out.sf2c = await nm('CM4');
    expect(out.sf2a.join() === 'RB-H_h1.jpg@1,RB-H_h3.jpg@2' && out.sf2b.join() === 'RB-H_h1.jpg@1,RB-H_h3.jpg@2,hand.png@3' && out.sf2c.join() === 'RB-H_h1.jpg@1,RB-H_h3.jpg@2,hand.png@3,RB-H_h2.jpg@4', 'places from the largest, never the count: ' + JSON.stringify([out.sf2a, out.sf2b, out.sf2c]));
    // SF3 / P4: the note first, and an open editor still holding the saved note gets it, so its Save cannot wipe it
    await p.evaluate(() => localStorage.setItem('mockSlDownDelay', '400'));
    await p.click('#cmpEdit-CM5'); await wait(p, 500); await p.click('#cmpBringBtn-CM5'); await wait(p, 900);
    out.sf3 = { box: await p.inputValue('#cfPriv'), db: ((await db(p)).appraisal_comps.find(c => c.id === 'CM5') || {}).private_note, photosYet: (await nm('CM5')).length };
    expect(out.sf3.db === 'Photos from an earlier listing.' && out.sf3.box === 'Photos from an earlier listing.' && out.sf3.photosYet < 6, 'the note is written before the photos, and into the open editor: ' + JSON.stringify(out.sf3));
    await wait(p, 1500); await p.click('#cfSave'); await wait(p, 1200);
    out.sf3b = ((await db(p)).appraisal_comps.find(c => c.id === 'CM5') || {}).private_note;
    expect(out.sf3b === 'Photos from an earlier listing.', 'Save keeps the note: ' + out.sf3b);
    // SF5: removing the comparable while its photos arrive stops the run and takes the files with it
    await p.goto(PB + 'appraisals/AVL/comps'); await wait(p, 1500);
    await p.click('#cmpBringBtn-CM6'); await wait(p, 1000);
    await p.click('#cmpRm-CM6'); await wait(p, 3500);
    D = await db(p);
    out.sf5 = { comp: D.appraisal_comps.some(c => c.id === 'CM6'), media: D.appraisal_media.filter(m => m.comp_id === 'CM6').length, files: Object.keys(D.storage_objects).filter(k => /\/comps\/CM6\//.test(k)).length };
    expect(!out.sf5.comp && out.sf5.media === 0 && out.sf5.files === 0, 'removed while photos arrive: the run stops and no file is left behind: ' + JSON.stringify(out.sf5));
    expect(!(await side(p)), 'the comparables screen after the fix round: no sideways scroll');
  }

  // ── data care, part 2, items 1 to 3: Bring the rest; the earlier-listing line kept; no stray file after a refusal ──
  {
    const libPh = (n, tag) => Array.from({ length: n }, (_, i) => ({ path: `sales/RB-${tag}/${tag.toLowerCase()}${i + 1}.jpg`, position: i + 1 }));
    const PK = libPh(5, 'K'), PM = libPh(3, 'M'), PN = libPh(3, 'N'), PQ = libPh(3, 'Q'), SOZ = {};
    [...PK, ...PM, ...PN, ...PQ].forEach(x => { SOZ[x.path] = { size: 150000, mime: 'image/jpeg', bucket: 'sales-library', url: pic(1, '#456') }; });
    const D2 = await db(p), L = (id, ph, x) => sale(id, 'Rbzed', 21, 500000, id + ' Rbrest Street', 'house', Object.assign({ listing_id: 'RB-' + id, photos: ph }, x || {}));
    D2.market_sales.push(L('K', PK), L('M', PM), L('N', PN), L('Q', PQ, { photos_earlier: true }));
    Object.assign(D2.storage_objects, SOZ);
    const view = (id, address) => ({ id, property_id: 'P1', title: 'r', address, prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] });
    D2.appraisal_views.push(view('AVK', '5 Rbkeep Street, Rbvale'), view('AVK2', '7 Rbkeep Street, Rbvale'));
    const ck = (aid, id, sid, n, x) => comp(id, aid, n, Object.assign({ sale_id: 'MS' + sid, address: id + ' Rbrest Street', suburb: 'Rbzed' }, x || {}));
    D2.appraisal_comps.push(ck('AVK', 'CK1', 'K', 1), ck('AVK', 'CK2', 'M', 2), ck('AVK2', 'CK3', 'N', 1), ck('AVK2', 'CK4', 'N', 2), ck('AVK2', 'CK5', 'N', 3),
      ck('AVK2', 'CK6', 'K', 4), ck('AVK2', 'CK7', 'Q', 5), ck('AVK2', 'CK8', 'Q', 6), ck('AVK2', 'CK9', 'M', 7));
    // CK1 holds three of its sale's five library photos, CK2 one of his own only
    D2.appraisal_media = D2.appraisal_media || [];
    const hold = (cid, name, n) => { const path = `appraisals/AVK/comps/${cid}/held${n}-${cid}.jpg`; D2.storage_objects[path] = { size: 150000, mime: 'image/jpeg', bucket: 'appraisal-media', url: pic(1, '#456') };
      D2.appraisal_media.push({ id: 'MD' + cid + n, appraisal_id: 'AVK', comp_id: cid, path, file_name: name, mime_type: 'image/jpeg', size_bytes: 150000, position: n, cover: false, source: 'upload', created_at: now }); };
    [1, 2, 3].forEach(i => hold('CK1', 'RB-K_k' + i + '.jpg', i)); hold('CK2', 'mine.jpg', 1);
    await p.evaluate(s => { localStorage.setItem('mockdb', s); ['mockSlDownDelay', 'mockSlDownFail', 'mockSlDownLog', 'mreCmpOff'].forEach(k => localStorage.removeItem(k)); }, JSON.stringify(D2));
    const media = async cid => ((await db(p)).appraisal_media || []).filter(m => m.comp_id === cid).sort((x, y) => x.position - y.position);
    const names = async cid => (await media(cid)).map(m => m.file_name).join();
    const files = async cid => Object.keys((await db(p)).storage_objects).filter(k => k.includes('/comps/' + cid + '/')).sort();
    const tidy = async cid => JSON.stringify(await files(cid)) === JSON.stringify((await media(cid)).map(m => m.path).sort());   // no file without a row, no row without its file
    const under = cid => p.evaluate(i => { const e = document.querySelector('li[data-cmp="' + i + '"] .cmp-bring'); return e ? e.textContent.replace(/\s+/g, ' ').trim() : null; }, cid);
    const comps = async aid => { await p.goto(PB + 'appraisals/' + aid + '/comps'); await wait(p, 1500); };
    const send = async aid => { await p.goto(PB + 'appraisals/' + aid + '/send'); await wait(p, 1500); return p.evaluate(() => (document.getElementById('apLibGap') || {}).textContent || ''); };
    const SHOTS = process.env.DC_SHOTS || '';
    const pics = async (name, sel) => { if (!SHOTS) return; for (const scheme of ['light', 'dark']) { const s = await mk(390, scheme); await signIn(s.p, TIM, null);
      await s.p.evaluate(([d2, off]) => { localStorage.setItem('mockdb', d2); localStorage.setItem('mreCmpOff', off || '{}'); }, [JSON.stringify(await db(p)), await p.evaluate(() => localStorage.getItem('mreCmpOff'))]);
      await s.p.goto(PB + name.to); await wait(s.p, 1800);
      await s.p.evaluate(() => Array.from(document.querySelectorAll('header, .top, .bar')).forEach(e => { if (['fixed', 'sticky'].includes(getComputedStyle(e).position)) e.style.visibility = 'hidden'; }));
      await (await s.p.$(sel)).screenshot({ path: path.join(SHOTS, name.file + '-' + scheme + '.png') }); expect(!(await side(s.p)), name.file + ': no sideways scroll at 390'); await s.ctx.close(); } };

    // item 1
    await comps('AVK');
    out.rest = { k1: await under('CK1'), k2: await under('CK2') };
    expect(out.rest.k1 === 'The Sales library has 2 more photos of this home. Bring the rest' && out.rest.k2 === 'The Sales library has 3 photos of this home. Bring the rest', 'a comparable holding fewer than the library offers Bring the rest: ' + JSON.stringify(out.rest));
    expect(!(await side(p)), 'Bring the rest: no sideways scroll at 390');
    await pics({ to: 'appraisals/AVK/comps', file: 'item1-bring-the-rest' }, 'li[data-cmp="CK1"]');
    await pics({ to: 'appraisals/AVK/send', file: 'item1-send-note' }, '#apSendPage');
    out.sendGap = await send('AVK');
    expect(/CK1 Rbrest Street has 3 of the 5 photos in the Sales library\./.test(out.sendGap) && /CK2 Rbrest Street has 0 of the 3 photos/.test(out.sendGap) && /or send it as it is/.test(out.sendGap), 'the Send screen says so: ' + out.sendGap);
    expect(!(await side(p)), 'the Send note: no sideways scroll at 390');
    out.sendTap = await p.evaluate(async () => { document.getElementById('apSendBtn').click(); await new Promise(r => setTimeout(r, 400)); return (document.getElementById('bn-apSendBtn') || {}).textContent || ''; });
    expect(out.sendTap && !/photo|library/i.test(out.sendTap), 'the note never blocks Send (it goes on to its own checks): ' + out.sendTap);
    await comps('AVK'); await p.click('#cmpBringBtn-CK1'); await wait(p, 2000);
    out.rest2 = { names: await names('CK1'), line: await under('CK1') };
    expect(out.rest2.names === [1, 2, 3, 4, 5].map(i => 'RB-K_k' + i + '.jpg').join() && out.rest2.line === '5 photos brought across', 'Bring the rest brings the two it lacks: ' + JSON.stringify(out.rest2));
    // one he takes off on purpose is not offered again, on the Comparables screen or at Send, then or later
    const takeOff = async (cid, name) => { const id = (await media(cid)).find(m => m.file_name === name).id; await p.click('[data-ord-rm="' + id + '"]'); await wait(p, 1200); };
    await takeOff('CK1', 'RB-K_k2.jpg');
    out.off = { line: await under('CK1'), n: (await media('CK1')).length };
    await comps('AVK'); out.off.later = await under('CK1');
    out.off.send = await send('AVK');
    expect(out.off.n === 4 && out.off.line === null && out.off.later === null && !/CK1 /.test(out.off.send) && /CK2 /.test(out.off.send), 'a photo taken off on purpose is not nagged about: ' + JSON.stringify(out.off));
    // and Bring the rest, when something else is missing too, leaves it off
    await comps('AVK'); await p.evaluate(() => { const D = window.__mockDB; D.appraisal_media = D.appraisal_media.filter(m => !(m.comp_id === 'CK1' && m.file_name === 'RB-K_k4.jpg')); localStorage.setItem('mockdb', JSON.stringify(D)); });
    await comps('AVK'); out.off2 = { line: await under('CK1') };
    await p.click('#cmpBringBtn-CK1'); await wait(p, 2000); out.off2.names = await names('CK1');
    expect(out.off2.line === 'The Sales library has 1 more photo of this home. Bring the rest' && out.off2.names === [1, 3, 5, 4].map(i => 'RB-K_k' + i + '.jpg').join(), 'the one taken off stays off: ' + JSON.stringify(out.off2));
    // all taken off: the button for an empty comparable brings every one of them
    await comps('AVK'); for (const n of [1, 3, 5, 4]) await takeOff('CK1', 'RB-K_k' + n + '.jpg');
    out.empty = { line: await under('CK1') };
    await p.click('#cmpBringBtn-CK1'); await wait(p, 2500); out.empty.n = (await media('CK1')).length;
    expect(out.empty.line === 'Bring the photos from the Sales library' && out.empty.n === 5, 'an emptied comparable can have them all back: ' + JSON.stringify(out.empty));

    // item 14 readiness: a refusal to file a copied photo, in any words
    const refuse = (name, mode, msg) => p.evaluate(k => localStorage.setItem('mockMediaRefuse', JSON.stringify(k)), { name, mode, msg });
    await comps('AVK2');
    await refuse('RB-N_n2.jpg', 'twin', 'some words this page has never seen'); await p.click('#cmpBringBtn-CK3'); await wait(p, 2000);
    out.twin = { line: await under('CK3'), names: (await names('CK3')).split(',').sort().join(), files: (await files('CK3')).length };
    expect(out.twin.line === '3 photos brought across' && out.twin.names === 'RB-N_n1.jpg,RB-N_n2.jpg,RB-N_n3.jpg' && out.twin.files === 2 + 1 && (await files('CK3')).filter(f => /twin-/.test(f)).length === 1, 'a second copy refused counts as already there, and the refused upload is cleared away: ' + JSON.stringify([out.twin, await files('CK3')]));
    expect(await tidy('CK3'), 'no file without a row after the twin');
    await refuse('RB-N_n2.jpg', 'lost'); await p.click('#cmpBringBtn-CK4'); await wait(p, 2000);
    out.lost = { line: await under('CK4'), n: (await media('CK4')).length };
    expect(out.lost.line === '3 photos brought across' && out.lost.n === 3 && await tidy('CK4'), 'filed but the answer lost: the file is kept and counted: ' + JSON.stringify([out.lost, await files('CK4')]));
    await refuse('RB-N_n2.jpg', 'plain', 'refused'); await p.click('#cmpBringBtn-CK5'); await wait(p, 2000);
    out.plain = { line: await under('CK5'), n: (await media('CK5')).length };
    expect(/^2 of 3 photos brought across\./.test(out.plain.line) && out.plain.n === 2 && await tidy('CK5'), 'any other refusal leaves no stray file and offers Try again: ' + JSON.stringify([out.plain, await files('CK5')]));

    // item 2: the earlier-listing line stays, whatever he is typing
    const note = async cid => ((await db(p)).appraisal_comps.find(c => c.id === cid) || {}).private_note;
    await comps('AVK2'); await p.click('#cmpEdit-CK7'); await wait(p, 700);
    await p.fill('#cfPriv', 'Ask about the roof'); await p.evaluate(() => { const t = document.getElementById('cfPriv'); t.focus(); t.setSelectionRange(3, 3); document.getElementById('cmpBringBtn-CK7').click(); });
    await wait(p, 2000);
    out.note = await p.evaluate(() => { const t = document.getElementById('cfPriv'); return { v: t.value, caret: t.selectionStart, on: document.activeElement === t }; });
    expect(out.note.v === 'Ask about the roof\nPhotos from an earlier listing.' && out.note.caret === 3 && out.note.on, 'the line arrives under what he has typed, and the caret stays put: ' + JSON.stringify(out.note));
    await p.click('#cfSave'); await wait(p, 1200);
    out.note.saved = await note('CK7');
    expect(out.note.saved === 'Ask about the roof\nPhotos from an earlier listing.', 'Save keeps both: ' + JSON.stringify(out.note.saved));
    await p.click('#cmpEdit-CK8'); await wait(p, 700);
    await p.evaluate(() => { const D = window.__mockDB; D.appraisal_comps.find(c => c.id === 'CK8').private_note = 'Photos from an earlier listing.'; localStorage.setItem('mockdb', JSON.stringify(D)); });   // written since the box was filled
    await p.fill('#cfPriv', 'Call the agent'); await p.click('#cfSave'); await wait(p, 1200);
    out.note2 = await note('CK8');
    expect(out.note2 === 'Call the agent\nPhotos from an earlier listing.', 'a line written since the box was filled is not lost at Save: ' + JSON.stringify(out.note2));
    await p.click('#cmpEdit-CK8'); await wait(p, 700); await p.fill('#cfPriv', 'Just this'); await p.click('#cfSave'); await wait(p, 1200);
    out.note3 = await note('CK8');
    expect(out.note3 === 'Just this', 'deleting the line from a box that showed it is his call: ' + JSON.stringify(out.note3));
    // a draft adds to the note as it is now, not as the screen drew it
    await comps('AVK2');
    await p.evaluate(() => { const D = window.__mockDB; D.appraisal_comps.find(c => c.id === 'CK9').private_note = 'Photos from an earlier listing.'; localStorage.setItem('mockdb', JSON.stringify(D));
      localStorage.setItem('draftResult_compare', JSON.stringify({ text: 'This home is like yours, on a smaller section than yours.', private_note: 'Their fence leans.', problems: [] })); });
    await p.click('#cmpDraft-CK9'); await wait(p, 1500);
    out.note4 = await note('CK9');
    expect(out.note4 === 'Photos from an earlier listing.\nAI: Their fence leans.', 'a draft keeps the line: ' + JSON.stringify(out.note4));
    await p.evaluate(() => localStorage.removeItem('draftResult_compare'));

    // item 3: sent meanwhile (another tab, his phone): nothing is uploaded, so nothing is left behind
    await comps('AVK2');
    await p.evaluate(() => { const D = window.__mockDB; D.appraisal_views.find(v => v.id === 'AVK2').status = 'sent'; localStorage.setItem('mockdb', JSON.stringify(D)); });
    await p.click('#cmpBringBtn-CK6'); await wait(p, 2000);
    out.sentBring = { files: await files('CK6'), n: (await media('CK6')).length };
    expect(out.sentBring.files.length === 0 && out.sentBring.n === 0, 'bringing after a send leaves no file in storage: ' + JSON.stringify(out.sentBring));
    await p.setInputFiles('[data-cmp-photos="CK9"]', { name: 'late.png', mimeType: 'image/png', buffer: Buffer.from('89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000d49444154789c6360000002000154a24f5d0000000049454e44ae426082', 'hex') }); await wait(p, 3400);   // the message has no button left to sit under, so it shows as a toast a moment later
    out.sentAdd = { files: await files('CK9'), said: await p.evaluate(() => document.body.innerText.includes('This appraisal has been sent, and a sent copy never changes')) };
    expect(out.sentAdd.files.length === 0 && out.sentAdd.said, 'adding a photo after a send says so and leaves no file: ' + JSON.stringify(out.sentAdd));

    // the other copier (an updated version's photos, the For-sale list): a second copy refused is "already there", any other leaves no file
    const D3 = await db(p), src = i => `appraisals/AVOLD/comps/CO1/p${i}.jpg`;
    D3.appraisal_views.push(Object.assign(view('AVOLD', '9 Rbkeep Street, Rbvale'), { status: 'sent' }), Object.assign(view('AVNEW', '9 Rbkeep Street, Rbvale'), { setup: Object.assign({}, SETUP, { copyPending: { media: [1, 2].map(i => ({ from: src(i), comp: 'CN1' })), assets: [] } }) }));
    D3.appraisal_versions = (D3.appraisal_versions || []).concat({ appraisal_id: 'AVNEW', previous_id: 'AVOLD' });
    D3.appraisal_comps.push(comp('CN1', 'AVNEW', 1, { address: '9 Rbcopy Street', suburb: 'Rbzed' }));
    [1, 2].forEach(i => { D3.storage_objects[src(i)] = { size: 150000, mime: 'image/jpeg', bucket: 'appraisal-media', url: pic(1, '#456') };
      D3.appraisal_media.push({ id: 'MDO' + i, appraisal_id: 'AVOLD', comp_id: 'CO1', path: src(i), file_name: `RB-N_n${i}.jpg`, mime_type: 'image/jpeg', size_bytes: 150000, position: i, cover: false, source: 'upload', created_at: now }); });
    await p.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(D3));
    await send('AVNEW');
    await refuse('RB-N_n1.jpg', 'twin', 'other words again'); await p.click('#apFinishCopy'); await wait(p, 2500);
    out.copy = { names: (await names('CN1')).split(',').sort().join(), files: await files('CN1'), pending: !!((await db(p)).appraisal_views.find(v => v.id === 'AVNEW').setup || {}).copyPending };
    expect(out.copy.names === 'RB-N_n1.jpg,RB-N_n2.jpg' && !out.copy.pending && await tidy('CN1'), 'the copier counts a refused second copy as there and clears its file: ' + JSON.stringify(out.copy));
    await p.evaluate(() => { const D = window.__mockDB, a = D.appraisal_views.find(v => v.id === 'AVNEW'); D.appraisal_media.filter(m => m.comp_id === 'CN1').forEach(m => delete D.storage_objects[m.path]); D.appraisal_media = D.appraisal_media.filter(m => m.comp_id !== 'CN1');
      a.setup = Object.assign({}, a.setup, { copyPending: { media: [{ from: 'appraisals/AVOLD/comps/CO1/p1.jpg', comp: 'CN1' }], assets: [] } }); localStorage.setItem('mockdb', JSON.stringify(D)); });
    await send('AVNEW'); await refuse('RB-N_n1.jpg', 'plain', 'no'); await p.click('#apFinishCopy'); await wait(p, 2000);
    out.copy2 = { files: await files('CN1'), pending: !!((await db(p)).appraisal_views.find(v => v.id === 'AVNEW').setup || {}).copyPending };
    expect(out.copy2.files.length === 0 && out.copy2.pending, 'refused outright: still listed to copy, no file left: ' + JSON.stringify(out.copy2));
  }

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 2));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash: ' + e] }, null, 2)); process.exit(1); });
