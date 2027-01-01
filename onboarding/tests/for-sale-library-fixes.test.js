// The For-sale list (067): the independent review's fixes (17 December 2026), against the mock database, with invented homes only (every
// street marked RB). Each part failed on the first build of 067 and passes now:
//   (1) a home a Relab pack only offered (Tim never ticked it) is never marked sold by the sales import and never on his list; ticked,
//       its sale already filed marks it sold at once (2).
//   (2) a home whose sale is already in the library when it joins the list is sold at once (typed in on the Comparables screen: its
//       sold line shows); a listing number Tim types on the list page that a filed sale has marks it sold, and the page says so.
//   (3) "Back on the market" on a sold home: that sale never marks it again (the next fitting sale may, and the page says which); a sale
//       removed from the library puts its home back on the market.
//   (4) an address corrected on a linked comparable reaches the list (not when another open home has that address: the comparable still
//       saves); the list page corrects the address too, refused plainly when another open home has it.
//   (5) figures from a comparable Tim typed are his corrections: a later pack never overwrites them.
//   (6) Needs you, the Comparables sold line, the swap and Leave it: draft or ready appraisals only (never presented).
//   (7) the list page: 50 homes a page, Previous and Next, the counts for the whole list; 390 px with no sideways scroll.
//   (8) a sale under a home's listing number dated before its listing is not its sale.
//   (9) past 12 months the one photo kept is the cover.
//   (10) a pack finding a home already offered for another appraisal leaves it offered for that one, and offers it on this one too.
//   (11) the mock runs the sold hook on every write the filing makes to a sale (a re-import that only refreshes its sources), as the trigger.
//   (13) Needs you's swap asks him to check his wording still reads right; "on the market N+ days" (in for-sale-library.test.js).
// Screenshots: tests/out/for_sale_fix_*.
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
const day = n => { const t = new Date(new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) + 'T12:00:00Z'); t.setUTCDate(t.getUTCDate() - n); return t.toISOString().slice(0, 10); };
const at = n => day(n) + 'T12:00:00+12:00';
const longDate = d => new Date(d + 'T12:00:00').toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Pacific/Auckland' });
const id = (n, k) => `${k}${k}${k}${k}${k}${k}${k}${k}-aaaa-4aaa-8aaa-${String(n).padStart(12, '0')}`;
const A1 = id(1, 1), A2 = id(2, 1), AP = id(3, 1), AR = id(4, 1), P1 = id(1, 2), P2 = id(2, 2);
const CC = id(1, 3), CP = id(2, 3), CR = id(3, 3);
const H_OLDC = id(1, 5), H_PRES = id(2, 5), H_TOUCH = id(3, 5), H_LID = id(4, 5), H_EARLY = id(5, 5), H_CLASH = id(6, 5);
const S_PRES = id(1, 6), S_TOUCH = id(2, 6), S_LID = id(3, 6), S_EARLY = id(4, 6), S_PRE = id(5, 6), S_PRE0 = id(6, 6);
const TIM = 'agent-test@example.com';
const HOME1 = 'RB 4 Sale Road, Rbvale', HOME2 = 'RB 9 Join Street, Rbjoin';
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const view = (vid, pid, address, sub, status) => ({ id: vid, property_id: pid, title: 'x', address, prepared_for: 'Robin', prepared_on: day(0), status, created_by: TIM, created_at: now, updated_at: now, setup: Object.assign({}, SETUP, { suburb: sub }), kind: 'standard', private_notes: '', fields: {}, sections: [] });
const home = (hid, address, suburb, o) => Object.assign({ id: hid, address, suburb, listing_id: null, status: 'for_sale', offered_for: null, method: 'Asking price', price: 600000, listed_on: day(10), bedrooms: null, bathrooms: null, living_areas: null, floor_m2: null, land_m2: null,
  cv: null, agency: '', ad_text: '', source: 'relab', source_ref: null, source_url: null, gathered_at: null, photos: [], field_sources: {}, note: '', sale_id: null, sold_marked_at: null, checked_on: null, created_at: now, updated_at: now }, o || {});
const comp = (cid, aid, address, fid, o) => Object.assign({ id: cid, appraisal_id: aid, position: 1, shown: true, status: 'listed', address, suburb: 'Rbvale', price: 600000, sold_on: null, listed_on: day(30), method: 'Asking price', days_to_sell: null, days_on_market: null,
  bedrooms: 3, bathrooms: 1, floor_m2: null, land_m2: null, cv: null, agency: '', sold_by_tim: false, ad_text: '', compare_text: 'Buyers will weigh it against yours.', compare_ticked: true, private_note: '', ring: 'suburb', distance_m: null, source: 'relab',
  photo_hints: [], for_sale_id: fid, sold_seen_at: null, created_at: now, updated_at: now }, o || {});
const sale = (sid, address, suburb, soldOn, price, o) => Object.assign({ id: sid, suburb, sold_on: soldOn, price, address, bedrooms: 3, bathrooms: 1, living_areas: null, floor_m2: null, land_m2: null, property_type: 'House', days_to_sell: null, method: '', source: 'reinz', source_ref: null,
  listing_id: null, gathered_at: at(5), photos: [], photos_earlier: false, field_sources: { price: { source: 'reinz', at: at(5) }, bedrooms: { source: 'reinz', at: at(5) }, bathrooms: { source: 'reinz', at: at(5) }, property_type: { source: 'reinz', at: at(5) } },
  from_comps: false, past_year_in: false, left_out: false, left_out_by: null, left_out_at: null, created_at: at(5), updated_at: at(5) }, o || {});
const PATH_E = `appraisals/${A1}/comps/${CC}/rb-e.png`, PATH_F = `appraisals/${A1}/comps/${CC}/rb-f.png`;
const obj = () => ({ bucket: 'appraisal-media', mime: 'image/png', size: 2048, data: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNgAAIAAAUAAen63NgAAAAASUVORK5CYII=' });
const SEED = () => ({
  properties: [P1, P2].map((pid, i) => ({ id: pid, address: [HOME1, HOME2][i], title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now })),
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [view(A1, P1, HOME1, 'Rbvale', 'draft'), view(A2, P2, HOME2, 'Rbjoin', 'draft'), view(AP, P1, HOME1, 'Rbvale', 'presented'), view(AR, P1, HOME1, 'Rbvale', 'ready')],
  appraisal_comps: [comp(CC, A1, 'RB 9 Cover Road', H_OLDC, { listed_on: day(500), position: 1 }), comp(CP, AP, 'RB 20 Shown Road', H_PRES), comp(CR, AR, 'RB 20 Shown Road', H_PRES)],
  appraisal_media: [{ id: id(1, 7), appraisal_id: A1, comp_id: CC, path: PATH_E, file_name: 'rb-e.png', width: 1, height: 1, position: 1, cover: false, source: 'upload', source_url: null, page_url: null, created_at: at(400) },
    { id: id(2, 7), appraisal_id: A1, comp_id: CC, path: PATH_F, file_name: 'rb-f.png', width: 1, height: 1, position: 2, cover: true, source: 'upload', source_url: null, page_url: null, created_at: at(399) }],
  storage_objects: { [PATH_E]: obj(), [PATH_F]: obj() },
  for_sale_homes: [home(H_OLDC, 'RB 9 Cover Road', 'Rbvale', { listed_on: day(500), created_at: at(500), photos: [PATH_E, PATH_F] }),
    home(H_PRES, 'RB 20 Shown Road', 'Rbvale', { status: 'sold', sale_id: S_PRES, sold_marked_at: at(3), listed_on: day(30) }),
    home(H_TOUCH, 'RB 11 Touch Road', 'Rbfar', { listed_on: day(20) }),
    home(H_LID, 'RB 71 Number Road', 'Rbvale', { listed_on: day(30) }), home(H_EARLY, 'RB 73 Early Road', 'Rbvale', { listed_on: day(10) }), home(H_CLASH, 'RB 75 Clash Road', 'Rbvale', { listed_on: day(15) })]
    .concat(Array.from({ length: 60 }, (_, i) => home(id(100 + i, 5), `RB ${i + 1} Page Street`, 'Rbfar', { listed_on: day(i + 1) }))),
  market_sales: [sale(S_PRES, 'RB 20 Shown Road', 'Rbvale', day(4), 655000), sale(S_TOUCH, 'RB 11 Touch Road', 'Rbfar', day(2), 455000),
    sale(S_LID, 'RB 99 Other Street', 'Rbfar', day(2), 505000, { listing_id: 'RBL-71' }), sale(S_EARLY, 'RB 98 Elsewhere Street', 'Rbfar', day(90), 400000, { listing_id: 'RBL-73' }),
    sale(S_PRE, 'RB 70 Pre Road', 'Rbvale', day(3), 640000), sale(S_PRE0, 'RB 70 Pre Road', 'Rbvale', day(40), 600000)],
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [{ id: 'G1', name: 'RB joined', suburbs: ['Rbvale', 'Rbjoin'], mode: 'one_suburb', created_at: now, updated_at: now }],
  market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], appraisal_reports: [], tim_reviews: [], ai_calls: [], contact_messages: [] });

(async () => {
  const b = await chromium.launch();
  const ctx = await b.newContext({ viewport: { width: 390, height: 900 }, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(10000);
  await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
  await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
  await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
  await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
  await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
  await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
  await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
  const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
  p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only|isn't a draft any more/.test(m.text())) errs.push('console: ' + m.text()); });
  p.on('dialog', d => d.accept());
  const wait = ms => p.waitForTimeout(ms || 600);
  const shot = n => p.screenshot({ path: path.join(__dirname, 'out', `for_sale_fix_${n}.png`), fullPage: true });
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const note = idn => p.evaluate(i => { const n = document.getElementById('bn-' + i); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; }, idn);
  const rpc = (name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const H = (d, hid) => (d.for_sale_homes || []).find(h => h.id === hid);
  const HA = (d, address) => (d.for_sale_homes || []).find(h => h.address === address && h.status !== 'withdrawn');
  const flash = () => p.evaluate(() => { const f = document.getElementById('fsFlash'); return f ? f.textContent : null; });
  const sold = (d, hid, sid) => { const h = H(d, hid); return !!h && h.status === 'sold' && h.sale_id === sid; };
  const pack = (aid, comps) => rpc('agent_for_sale_offer', { p_appraisal: aid, p_pack: { format: 'mre.comps/1', source: 'relab', comps } });
  const imp = sales => rpc('agent_sales_import', { p_batch: { format: 'mre.sales/1', source: 'reinz', gathered_at: now, sales } });
  const listFind = async (q, status) => { await p.goto(PB + 'appraisals/for-sale'); await wait(1200); if (status) { await p.click(`[data-fs-filter="${status}"]`); await wait(800); }
    await p.fill('#fsQ', q); await p.click('#fsGo'); await wait(900); };

  await p.goto(PB);
  await p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); }, [SEED(), TIM]);
  await p.goto(PB); await wait(1500);

  // ── (11) a re-import that only refreshes a sale's sources still runs the sold hook, as the trigger does on sales_file's update ──
  const r11 = (await imp([{ address: 'RB 11 Touch Road', suburb: 'Rbfar', sold_on: day(2), price: 455000, bedrooms: 3, bathrooms: 1, property_type: 'House' }])).data;
  let d = await db();
  out.touch = [r11 && r11.added, r11 && r11.updated, r11 && r11.unchanged, H(d, H_TOUCH).status];
  expect(r11 && r11.added === 0 && r11.updated === 0 && r11.unchanged === 1, 'the re-import changed nothing but its sources: ' + JSON.stringify(r11));
  expect(sold(d, H_TOUCH, S_TOUCH), '(11) the sold hook ran on the refreshed sale: ' + JSON.stringify(out.touch));

  // ── (1) a home only offered by a pack: never marked sold by the import, never on his list; ticked: sold at once by its filed sale (2) ──
  const k1 = (await pack(A1, [{ address: 'RB 60 Offer Road', suburb: 'Rbvale', status: 'listed', price: 610000, listing_id: 'RBL-60', listed_on: day(5) },
    { address: 'RB 81 Share Road', suburb: 'Rbvale', status: 'listed', price: 590000 }])).data;
  expect(k1 && k1.added === 2, 'the pack for A1: two offered: ' + JSON.stringify(k1));
  await imp([{ address: 'RB 60 Offer Road', suburb: 'Rbvale', sold_on: day(1), price: 615000, listing_id: 'RBL-60' }]);
  d = await db();
  const h60 = HA(d, 'RB 60 Offer Road'), s60 = d.market_sales.find(s => s.listing_id === 'RBL-60');
  out.offered = h60 && [h60.status, h60.sale_id, h60.offered_for === A1];
  expect(h60 && h60.status === 'offered' && !h60.sale_id && h60.offered_for === A1, '(1) an offered home is never marked sold by the import: ' + JSON.stringify(out.offered));
  const all = (await rpc('agent_for_sale_list', { p_filter: { status: 'all', q: 'Offer Road' } })).data;
  expect(all && all.total === 0, '(1) and never on his list: ' + JSON.stringify(all && all.rows.map(r => [r.address, r.status])));
  await rpc('agent_comp_from_for_sale', { p_appraisal: A1, p_ids: [h60.id] });
  d = await db();
  expect(sold(d, h60.id, s60.id), '(1)(2) ticked: its filed sale marks it sold at once: ' + JSON.stringify(H(d, h60.id) && [H(d, h60.id).status, H(d, h60.id).sale_id === s60.id]));

  // ── (2) typed in on A1's Comparables while its sale is already filed: sold at once (the newest fitting sale), and the sold line shows ──
  await p.goto(PB + 'appraisals/' + A1 + '/comps'); await wait(1500);
  await p.click('#cmpSaleOpen'); await wait(900);
  await p.click('#cmpFsType'); await wait(700);
  await p.fill('#cfsAddr', 'RB 70 Pre Road'); await p.selectOption('#cfsMethod', 'Asking price'); await p.fill('#cfsPrice', '650000'); await p.fill('#cfsListed', day(60));
  await p.click('#cfsSave'); await wait(1500);
  d = await db();
  const h70 = HA(d, 'RB 70 Pre Road'), c70 = d.appraisal_comps.find(c => c.appraisal_id === A1 && c.address === 'RB 70 Pre Road');
  out.pre = h70 && [h70.status, h70.sale_id === S_PRE, h70.source, (h70.field_sources.price || {}).corrected];
  expect(h70 && h70.status === 'sold' && h70.sale_id === S_PRE && c70 && c70.for_sale_id === h70.id, '(2) sold as it joins, by the newest fitting sale: ' + JSON.stringify(out.pre));
  out.preLine = await p.evaluate(i => { const e = document.getElementById('cmpFsSoldLine-' + i); return e ? e.textContent.replace(/\s+/g, ' ').trim() : null; }, c70 && c70.id);
  expect(out.preLine === `RB 70 Pre Road has sold: $640,000 on ${longDate(day(3))}.`, '(2) its sold line on the Comparables screen: ' + out.preLine);
  // (5) typed by Tim: his figures are his corrections
  expect(h70 && h70.source === 'tim' && (h70.field_sources.price || {}).corrected === true && (h70.field_sources.listed_on || {}).corrected === true, '(5) typed by Tim: marked his corrections: ' + JSON.stringify(h70 && h70.field_sources));

  // ── (6) Needs you: a ready appraisal yes, a presented one no; (13) the swap asks him to check his wording ──
  await p.goto(PB); await wait(2200);
  out.needs = await p.$$eval('#pNeeds .needs li', e => e.map(x => ({ what: x.querySelector('strong').textContent, sub: x.querySelector('.what .small').textContent })));
  const shown = out.needs.filter(n => n.what === 'RB 20 Shown Road has sold.');
  expect(shown.length === 1 && /draft appraisal for RB 4 Sale Road, Rbvale/.test(shown[0].sub), '(6) Needs you: the ready appraisal only, not the presented one: ' + JSON.stringify(shown));
  expect(out.needs.some(n => n.what === 'RB 70 Pre Road has sold.'), '(2) the home typed in is on Needs you');
  const iR = await p.$$eval('#pNeeds .needs li', e => e.findIndex(x => x.querySelector('strong').textContent === 'RB 20 Shown Road has sold.'));
  await p.click(`#pNeeds [data-needact="${iR}:0"]`);
  out.swapSaid = await p.waitForFunction(() => /Your wording is kept: check it still reads right\./.test(document.body.innerText), null, { timeout: 4000 }).then(() => true).catch(() => false);
  expect(out.swapSaid, '(13) the swap from Needs you asks him to check his wording');
  d = await db();
  expect(d.appraisal_comps.find(c => c.id === CR).status === 'sold' && d.appraisal_comps.find(c => c.id === CP).status === 'listed', '(6) the ready one swapped, the presented one left');
  const swapP = await rpc('agent_comp_for_sale_swap', { p_comp: CP }), leaveP = await rpc('agent_comp_sold_seen', { p_comp: CP });
  out.swapP = [swapP.error && swapP.error.message, leaveP.error && leaveP.error.message];
  expect(out.swapP.every(m => m === 'This appraisal isn\'t a draft any more, so its comparables are left as they are'), '(6) the swap and Leave it refused on a presented appraisal, plainly: ' + JSON.stringify(out.swapP));
  await p.goto(PB + 'appraisals/' + AP + '/comps'); await wait(1500);
  expect(!!(await p.$('#cmpList')) && !(await p.$('#cmpFsSold')), '(6) a presented appraisal\'s Comparables: no sold line');

  // ── (3) Back on the market on a sold home: that sale never marks it again; the next fitting one may, and the page says so ──
  await listFind('Pre Road', 'sold');
  await p.click('#fsOpen-' + h70.id); await wait(700);
  out.notSold = await p.textContent('#fsNotSold');
  expect(/^Not this home's sale\? Tap Back on the market/.test(out.notSold || ''), '(3) the sold home says how to undo it: ' + out.notSold);
  await p.click('#fsBack'); await wait(1000);
  out.back1 = await flash();
  expect(out.back1 === 'That sale won\'t mark it sold again, but another sale in your Sales library fits it, so it is marked sold with that one.', '(3) back once: the older fitting sale takes its place: ' + out.back1);
  d = await db(); expect(sold(d, h70.id, S_PRE0), '(3) now sold by the older sale');
  expect(await p.getAttribute('#fsOpen-' + h70.id, 'aria-expanded') === 'true', '(3) the home stays open after the answer');
  await p.click('#fsBack'); await wait(1000);
  out.back2 = await flash();
  expect(out.back2 === 'Back on the market, and offered on your appraisals again. That sale won\'t mark it sold again.', '(3) back again: on the market: ' + out.back2);
  d = await db();
  const h70b = H(d, h70.id);
  out.unmarked = [h70b.status, h70b.sale_id, h70b.not_sale_ids, h70b.field_sources.sold];
  expect(h70b.status === 'for_sale' && !h70b.sale_id && JSON.stringify(h70b.not_sale_ids) === JSON.stringify([S_PRE, S_PRE0]) && h70b.field_sources.sold && h70b.field_sources.sold.unmarked === S_PRE0, '(3) both sales kept off it, his unmarking recorded: ' + JSON.stringify(out.unmarked));
  await imp([{ address: 'RB 70 Pre Road', suburb: 'Rbvale', sold_on: day(3), price: 640000, bedrooms: 4 }]);
  d = await db(); expect(H(d, h70.id).status === 'for_sale', '(3) the same sale filed again never marks it');

  // ── (2) a listing number typed on the list page that a filed sale has: sold, and said; (8) one dated before the listing: not its sale ──
  await listFind('Number Road');
  await p.click('#fsOpen-' + H_LID); await wait(700); await p.fill('#fsLid', 'RBL-71'); await p.click('#fsSave'); await wait(1000);
  out.lidSaid = await flash();
  expect(out.lidSaid === 'Saved. Its sale is already in your Sales library, so it is now marked sold.', '(2) the listing number saved: ' + out.lidSaid);
  d = await db(); expect(sold(d, H_LID, S_LID), '(2) sold by the filed sale with that listing number');
  await listFind('Early Road');
  await p.click('#fsOpen-' + H_EARLY); await wait(700); await p.fill('#fsLid', 'RBL-73'); await p.click('#fsSave'); await wait(1000);
  out.earlySaid = await flash();
  d = await db();
  expect(out.earlySaid === 'Saved. Your corrections stay on the list.' && H(d, H_EARLY).status === 'for_sale' && !H(d, H_EARLY).sale_id, '(8) a sale under its number dated before the listing is not its sale: ' + JSON.stringify([out.earlySaid, H(d, H_EARLY).status]));
  // (3) Tim removes the sale from the library: the home goes back on the market
  const del = await p.evaluate(sid => window.supabase.createClient().from('market_sales').delete().eq('id', sid), S_LID);
  d = await db();
  expect(!del.error && H(d, H_LID).status === 'for_sale' && !H(d, H_LID).sale_id, '(3) its sale removed: back on the market: ' + JSON.stringify([del.error, H(d, H_LID).status, H(d, H_LID).sale_id]));

  // ── (4) the address on the list page: refused plainly for another open home's address; corrected and marked his ──
  await listFind('Early Road');
  await p.click('#fsOpen-' + H_EARLY); await wait(700);
  expect(await p.inputValue('#fsAddr') === 'RB 73 Early Road' && await p.inputValue('#fsSub') === 'Rbvale', '(4) the address and suburb on the editor');
  expect(await side() === false, '(4)(7) the list page with the editor open at 390 px: no sideways scroll');
  await shot('editor_390');
  await p.fill('#fsAddr', 'RB 75 Clash Road'); await p.click('#fsSave'); await wait(900);
  out.clash = await note('fsSave');
  expect(out.clash === 'Not saved: Another home on your list has that address|err', '(4) another open home\'s address: refused plainly: ' + out.clash);
  await p.fill('#fsAddr', 'RB 73 Earley Road'); await p.click('#fsSave'); await wait(1000);
  d = await db();
  expect(H(d, H_EARLY).address === 'RB 73 Earley Road' && (H(d, H_EARLY).field_sources.address || {}).corrected === true, '(4) corrected on the list page, as his correction: ' + H(d, H_EARLY).address);
  await p.fill('#fsQ', 'Earley'); await p.click('#fsGo'); await wait(900); await p.click('#fsOpen-' + H_EARLY); await wait(700);
  out.corrLine = await p.evaluate(() => [...document.querySelectorAll('#fsEd p.small')].map(x => x.textContent).find(t => /Corrected so far/.test(t)) || '');
  expect(/Corrected so far: the address and the listing number\.$/.test(out.corrLine), '(4) the corrections listed in words: ' + out.corrLine);
  // a typo fixed on a linked comparable reaches the list; changed to another open home's address, the comparable saves and the row is left
  const upd = addr => p.evaluate(([cid, a]) => window.supabase.createClient().from('appraisal_comps').update({ address: a }).eq('id', cid).select(), [CC, addr]);
  let u = await upd('RB 9 Covers Road'); d = await db();
  expect(!u.error && H(d, H_OLDC).address === 'RB 9 Covers Road' && (H(d, H_OLDC).field_sources.address || {}).corrected === true, '(4) the comparable\'s corrected address reaches the list: ' + JSON.stringify([u.error, H(d, H_OLDC).address]));
  u = await upd('RB 75 Clash Road'); d = await db();
  expect(!u.error && d.appraisal_comps.find(c => c.id === CC).address === 'RB 75 Clash Road' && H(d, H_OLDC).address === 'RB 9 Covers Road', '(4) another open home\'s address: the comparable saves, the row is left: ' + JSON.stringify([u.error, H(d, H_OLDC).address]));

  // ── (10) a pack for A2 finds a home offered for A1: left offered for A1, offered on A2 too; (5) Tim's typed figures kept ──
  await p.goto(PB + 'appraisals/' + A2 + '/comps'); await wait(1500);
  await p.click('#cmpSaleOpen'); await wait(900);
  await p.click('#cmpFsPackFold summary'); await p.waitForTimeout(300);   // the pack box sits under its fold (Paste a pack instead)
  await p.fill('#cmpFsPack', JSON.stringify({ format: 'mre.comps/1', source: 'relab', comps: [
    { address: 'RB 81 Share Road', suburb: 'Rbvale', status: 'listed', price: 595000 },
    { address: 'RB 70 Pre Road', suburb: 'Rbvale', status: 'listed', price: 660000, bedrooms: 4 }] }));
  await p.click('#cmpFsBring'); await wait(1500);
  out.bring = await note('cmpFsBring');
  expect(out.bring === 'Known: RB 81 Share Road, updated the price. Known: RB 70 Pre Road, updated the bedrooms.|ok', '(5)(10) what the pack brought: ' + out.bring);
  d = await db();
  const h81 = HA(d, 'RB 81 Share Road');
  out.share = h81 && [h81.status, h81.offered_for === A1, h81.offered_for_more];
  expect(h81 && h81.status === 'offered' && h81.offered_for === A1 && JSON.stringify(h81.offered_for_more) === JSON.stringify([A2]), '(10) still offered for A1, and for A2 too: ' + JSON.stringify(out.share));
  expect(H(d, h70.id).price === 650000 && H(d, h70.id).bedrooms === 4, '(5) his typed price kept by a later pack: ' + JSON.stringify([H(d, h70.id).price, H(d, h70.id).bedrooms]));
  out.shareHead = await p.evaluate(i => { const li = document.querySelector(`[data-fs-row="${i}"]`); let x = li && li.previousElementSibling; while (x && !x.classList.contains('cmp-fs-head')) x = x.previousElementSibling; return x ? x.textContent : null; }, h81.id);
  expect(out.shareHead === 'New for this appraisal', '(10) on A2\'s panel as new for this appraisal: ' + out.shareHead);
  const nearA1 = (await rpc('agent_for_sale_near', { p_appraisal: A1 })).data;
  expect(nearA1.rows.some(r => r.id === h81.id && r.near === 'here'), '(10) and still on A1\'s');

  // ── (9) Use these on a listing over 12 months old: the one photo copied is the cover ──
  await p.click(`[data-fs-row="${H_OLDC}"] label.choice .ct`); await p.click('#cmpFsUse'); await wait(1800);
  out.useNote = await note('cmpSaleOpen');
  d = await db();
  const m2 = (d.appraisal_media || []).filter(m => m.appraisal_id === A2);
  out.coverCopied = m2.map(m => m.path.split('/').pop());
  expect(out.useNote === 'Added 1 under "For sale now", with 1 photo.|ok' && JSON.stringify(out.coverCopied) === JSON.stringify(['rb-f.png']), '(9) the cover copied, not the first: ' + JSON.stringify([out.useNote, out.coverCopied]));

  // ── (7) the list page: 50 a page, Previous and Next; the counts for the whole list ──
  await p.goto(PB + 'appraisals/for-sale'); await wait(1400);
  d = await db();
  const nFor = d.for_sale_homes.filter(h => h.status === 'for_sale').length;
  out.counts = await p.textContent('#fsCounts');
  out.page1 = [await p.$$eval('#fsList [data-fs]', e => e.length), await p.textContent('#fsPageLine'), await p.$eval('#fsPrev', x => x.disabled)];
  expect(out.counts.startsWith(nFor + ' for sale · '), '(7) the counts for the whole list: ' + out.counts + ' / ' + nFor);
  expect(out.page1[0] === 50 && out.page1[1] === `1 to 50 of ${nFor}` && out.page1[2] === true, '(7) the first page: ' + JSON.stringify(out.page1));
  expect(await side() === false, '(7) the list page with its pager at 390 px: no sideways scroll');
  await shot('list_pager_390');
  await p.click('#fsNext'); await wait(1000);
  out.page2 = [await p.$$eval('#fsList [data-fs]', e => e.length), await p.textContent('#fsPageLine'), await p.$eval('#fsNext', x => x.disabled)];
  expect(out.page2[0] === nFor - 50 && out.page2[1] === `51 to ${nFor} of ${nFor}` && out.page2[2] === true, '(7) the next page: ' + JSON.stringify(out.page2));
  const calls = await p.evaluate(() => JSON.parse(localStorage.getItem('mockFsCalls') || '[]').filter(x => x.name === 'agent_for_sale_list').map(x => x.a.p_filter.page));
  expect(calls[calls.length - 1] === 1, '(7) asked for page 1: ' + JSON.stringify(calls.slice(-2)));
  await p.click('[data-fs-filter="sold"]'); await wait(900);
  expect(!(await p.$('#fsPager')), '(7) a short filter: no pager');

  await ctx.close(); await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: errs.concat(['crash: ' + e.message]) }, null, 1)); process.exit(1); });   // what failed before the crash too
