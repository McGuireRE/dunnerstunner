// The For-sale list (067): the third independent review's fixes (17 December 2026), against the mock database, with invented homes only
// (every street marked RB). Each part failed on the 067 and mock of 7570f51 and passes now:
//   (T1) a home that lets go of a sale through its own change frees it for the other homes at once (for_sale_homes_released): Tim taps
//        Back on the market, or corrects the home's listing date or address on the list page, and another home for sale with that sale's
//        listing number is marked sold with it straight away, never only at its own next write. And the mock's market side reads what
//        the SQL's does (only the sales filed under the home's address or listing number, plus the sale being checked).
//   (T2) a listing the list itself kept as withdrawn says why: "Its sale was taken off" when Tim removed the sale, "Its sale no longer
//        fits this listing" when the listing's own change made it stop fitting; while its newer listing is open it says "Its newer
//        listing is on your list" and offers no Back on the market (which the database would refuse); once the newer one closes, it does.
// Screenshots: tests/out/for_sale_fix3_*.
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
const id = (n, k) => `${k}${k}${k}${k}${k}${k}${k}${k}-aaaa-4aaa-8aaa-${String(n).padStart(12, '0')}`;
const A1 = id(1, 1), P1 = id(1, 2);
// homes: the first of each pair is at the sale's address and has it; the second has its listing number at another address
const H_BACK = id(1, 5), H_BACK2 = id(2, 5), H_DATE = id(3, 5), H_DATE2 = id(4, 5), H_ADDR = id(5, 5), H_ADDR2 = id(6, 5);
const H_GONE_OLD = id(7, 5), H_GONE_NEW = id(8, 5), H_FIT_OLD = id(9, 5), H_FIT_NEW = id(10, 5), H_PAR = id(11, 5);
const S_BACK = id(1, 6), S_DATE = id(2, 6), S_ADDR = id(3, 6), S_GONE = id(4, 6), S_FIT = id(5, 6), S_COR = id(6, 6);
const TIM = 'agent-test@example.com';
const HOME1 = 'RB 4 Sale Road, Rbvale';
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const home = (hid, address, suburb, o) => Object.assign({ id: hid, address, suburb, listing_id: null, status: 'for_sale', offered_for: null, offered_for_more: [], method: 'Asking price', price: 600000, listed_on: day(20), bedrooms: null, bathrooms: null,
  living_areas: null, floor_m2: null, land_m2: null, cv: null, agency: '', ad_text: '', source: 'relab', source_ref: null, source_url: null, gathered_at: null, photos: [], field_sources: {}, note: '', sale_id: null, sold_marked_at: null,
  not_sale_ids: [], checked_on: null, created_at: at(20), updated_at: now }, o || {});
const sale = (sid, address, suburb, soldOn, price, o) => Object.assign({ id: sid, suburb, sold_on: soldOn, price, address, bedrooms: 3, bathrooms: 1, living_areas: null, floor_m2: null, land_m2: null, property_type: 'House', days_to_sell: null, method: '',
  source: 'reinz', source_ref: null, listing_id: null, gathered_at: at(5), photos: [], photos_earlier: false, field_sources: {}, from_comps: false, past_year_in: false, left_out: false, left_out_by: null, left_out_at: null, created_at: at(5), updated_at: at(5) }, o || {});
const sold = (sid, o) => Object.assign({ status: 'sold', sale_id: sid, sold_marked_at: at(2), listed_on: day(30), created_at: at(30) }, o || {});
const SEED = () => ({
  properties: [{ id: P1, address: HOME1, title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: A1, property_id: P1, title: 'x', address: HOME1, prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [], appraisal_media: [],
  for_sale_homes: [
    home(H_BACK, 'RB 5 Free Road', 'Rbvale', sold(S_BACK)), home(H_BACK2, 'RB 6 Other Road', 'Rbvale', { listing_id: 'RBL-5F' }),
    home(H_DATE, 'RB 7 Free Road', 'Rbvale', sold(S_DATE)), home(H_DATE2, 'RB 8 Other Road', 'Rbvale', { listing_id: 'RBL-7F' }),
    home(H_ADDR, 'RB 9 Free Road', 'Rbvale', sold(S_ADDR)), home(H_ADDR2, 'RB 10 Other Road', 'Rbvale', { listing_id: 'RBL-9F' }),
    home(H_GONE_OLD, 'RB 11 Gone Road', 'Rbvale', sold(S_GONE, { listed_on: day(60), created_at: at(60), sold_marked_at: at(39) })), home(H_GONE_NEW, 'RB 11 Gone Road', 'Rbvale', { listed_on: day(5), created_at: at(5) }),
    home(H_FIT_OLD, 'RB 12 Fit Road', 'Rbvale', sold(S_FIT, { listed_on: day(40), created_at: at(40), sold_marked_at: at(29) })), home(H_FIT_NEW, 'RB 12 Fit Road', 'Rbvale', { listed_on: day(5), created_at: at(5) }),
    // (parity) a home for sale with a sale corrected to its address that the market side has not yet read (the correction's own recheck
    // is what reads it): a state the SQL holds while that recheck is deferred
    home(H_PAR, 'RB 13 Real Road', 'Rbvale')],
  market_sales: [sale(S_BACK, 'RB 5 Free Road', 'Rbvale', day(2), 540000, { listing_id: 'RBL-5F' }), sale(S_DATE, 'RB 7 Free Road', 'Rbvale', day(2), 541000, { listing_id: 'RBL-7F' }),
    sale(S_ADDR, 'RB 9 Free Road', 'Rbvale', day(2), 542000, { listing_id: 'RBL-9F' }), sale(S_GONE, 'RB 11 Gone Road', 'Rbvale', day(40), 543000), sale(S_FIT, 'RB 12 Fit Road', 'Rbvale', day(30), 590000),
    sale(S_COR, 'RB 13 Typo Rd', 'Rbvale', day(2), 544000)],
  sale_corrections: [{ id: id(1, 7), updated_at: at(1), prop_key: 'sale:' + S_COR, sale_id: S_COR, sold_on: day(2), field: 'address', value: 'RB 13 Real Road', was: 'RB 13 Typo Rd', was_source: 'reinz', was_at: at(5),
    note: 'RB typo', set_by: TIM, set_at: at(1), cleared_at: null, cleared_by: null }],
  property_notes: [],
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], appraisal_reports: [], tim_reviews: [], ai_calls: [], contact_messages: [] });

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
  p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
  p.on('dialog', d => d.accept());
  const wait = ms => p.waitForTimeout(ms || 600);
  const shot = n => p.screenshot({ path: path.join(__dirname, 'out', `for_sale_fix3_${n}.png`), fullPage: true });
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const rpc = (name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const H = (d, hid) => (d.for_sale_homes || []).find(h => h.id === hid);
  const st = (d, hid) => { const h = H(d, hid); return h ? [h.status, h.sale_id] : null; };
  const flash = () => p.evaluate(() => { const f = document.getElementById('fsFlash'); return f ? f.textContent : null; });
  const text = sel => p.evaluate(s => { const e = document.querySelector(s); return e ? e.textContent : null; }, sel);
  const imp = sales => rpc('agent_sales_import', { p_batch: { format: 'mre.sales/1', source: 'reinz', gathered_at: now, sales } });
  const listFind = async (q, status) => { await p.goto(PB + 'appraisals/for-sale'); await wait(1200); if (status) { await p.click(`[data-fs-filter="${status}"]`); await wait(800); }
    await p.fill('#fsQ', q); await p.click('#fsGo'); await wait(900); };
  const openRow = async (hid, q, status) => { await listFind(q, status); await p.click('#fsOpen-' + hid); await wait(700); };

  await p.goto(PB);
  await p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); }, [SEED(), TIM]);
  await p.goto(PB); await wait(1500);

  // ── (T1) Back on the market on the home that had the sale: the home with its listing number is marked sold with it at once ──
  let d = await db();
  expect(JSON.stringify([st(d, H_BACK), st(d, H_BACK2)]) === JSON.stringify([['sold', S_BACK], ['for_sale', null]]), '(T1) seeded: the first home has the sale, the second is for sale');
  await openRow(H_BACK, 'Free Road', 'sold');
  await p.click('#fsBack'); await wait(1000);
  out.backSaid = await flash();
  d = await db();
  out.back = [st(d, H_BACK), st(d, H_BACK2)];
  expect(JSON.stringify(out.back) === JSON.stringify([['for_sale', null], ['sold', S_BACK]]), '(T1) Back on the market: the other home takes the sale at once: ' + JSON.stringify(out.back));
  expect(out.backSaid === 'Back on the market, and offered on your appraisals again. That sale won\'t mark it sold again.', '(T1) said: ' + out.backSaid);
  await listFind('Other Road', 'sold');
  out.backRow = await p.evaluate(i => { const e = document.querySelector(`[data-fs="${i}"]`); return e ? e.dataset.status + '|' + e.textContent.replace(/\s+/g, ' ') : null; }, H_BACK2);
  expect(/^sold\|/.test(out.backRow || '') && /Sold \$540,000/.test(out.backRow || ''), '(T1) the list page shows the other home sold, with the sale: ' + out.backRow);
  await shot('released_sold_390');
  expect(await side() === false, '(T1) the list page at 390 px: no sideways scroll');

  // ── (T1) Tim moves the first home's listing date after the sale (the list page): the other home takes it at once ──
  await openRow(H_DATE, 'Free Road', 'sold');
  await p.fill('#fsListed', day(1)); await p.click('#fsSave'); await wait(1000);
  out.dateSaid = await flash();
  d = await db();
  out.date = [st(d, H_DATE), st(d, H_DATE2)];
  expect(JSON.stringify(out.date) === JSON.stringify([['for_sale', null], ['sold', S_DATE]]), '(T1) listing date: the other home takes the sale at once: ' + JSON.stringify(out.date));
  expect(out.dateSaid === 'Saved. That sale no longer fits this home, so it is back on the market and offered on your appraisals again.', '(T1) said: ' + out.dateSaid);

  // ── (T1) Tim corrects the first home's address: the other home takes it at once ──
  await openRow(H_ADDR, 'Free Road', 'sold');
  await p.fill('#fsAddr', 'RB 9A Free Road'); await p.click('#fsSave'); await wait(1000);
  d = await db();
  out.addr = [st(d, H_ADDR), st(d, H_ADDR2)];
  expect(JSON.stringify(out.addr) === JSON.stringify([['for_sale', null], ['sold', S_ADDR]]), '(T1) address: the other home takes the sale at once: ' + JSON.stringify(out.addr));

  // ── (T1) the mock's market side reads what the SQL's does: a sale filed at the home's address (before its listing, so not its sale) reads
  // only the sales filed there and the one filed, never the sale only corrected to the address; the home's own write reads that one too ──
  d = await db(); expect(JSON.stringify(st(d, H_PAR)) === JSON.stringify(['for_sale', null]), '(T1) parity: seeded for sale');
  await imp([{ address: 'RB 13 Real Road', suburb: 'Rbvale', sold_on: day(25), price: 400000 }]);
  d = await db(); out.parMarket = st(d, H_PAR);
  expect(JSON.stringify(out.parMarket) === JSON.stringify(['for_sale', null]), '(T1) parity: the market side for another sale leaves it, as the SQL does: ' + JSON.stringify(out.parMarket));
  await rpc('agent_for_sale_save', { p_id: H_PAR, p_fields: { note: 'RB note' } });
  d = await db(); out.parWrite = st(d, H_PAR);
  expect(JSON.stringify(out.parWrite) === JSON.stringify(['sold', S_COR]), '(T1) parity: the home\'s own write reads the corrected sale: ' + JSON.stringify(out.parWrite));

  // ── (T2) Tim removes a sale while the home is on the list again under a newer listing: "Its sale was taken off" ──
  const del = await p.evaluate(sid => window.supabase.createClient().from('market_sales').delete().eq('id', sid), S_GONE);
  d = await db();
  expect(!del.error && H(d, H_GONE_OLD).status === 'withdrawn' && (H(d, H_GONE_OLD).field_sources.withdrawn || {}).why === 'sale_removed', '(T2) the sale removed: withdrawn, recorded as the sale removed: ' + JSON.stringify([del.error, H(d, H_GONE_OLD).status, H(d, H_GONE_OLD).field_sources.withdrawn]));
  await openRow(H_GONE_OLD, 'Gone Road', 'withdrawn');
  out.goneLine = await text('#fsWdLine'); out.goneNewer = await text('#fsNewerLine'); out.goneBack = await p.$('#fsBack') !== null;
  expect(out.goneLine === 'Its sale was taken off, and the home is on your list again under a newer listing, so this older listing is kept as withdrawn.', '(T2) the sale removed: ' + out.goneLine);
  expect(out.goneNewer === 'Its newer listing is on your list.' && !out.goneBack, '(T2) while the newer listing is open: said so, and no Back on the market: ' + JSON.stringify([out.goneNewer, out.goneBack]));
  await shot('auto_withdrawn_removed_390');
  expect(await side() === false, '(T2) the editor at 390 px: no sideways scroll');
  // the newer listing withdrawn by Tim: the older one can come back on the market again
  await rpc('agent_for_sale_save', { p_id: H_GONE_NEW, p_fields: { answer: 'withdrawn' } });
  await openRow(H_GONE_OLD, 'Gone Road', 'withdrawn');
  out.goneAfter = [await text('#fsNewerLine'), await p.$('#fsBack') !== null];
  expect(out.goneAfter[0] === null && out.goneAfter[1], '(T2) the newer listing closed: Back on the market offered again: ' + JSON.stringify(out.goneAfter));

  // ── (T2) the older listing's own listing date makes its sale stop fitting: "Its sale no longer fits this listing" ──
  await openRow(H_FIT_OLD, 'Fit Road', 'sold');
  await p.fill('#fsListed', day(10)); await p.click('#fsSave'); await wait(1000);
  d = await db();
  expect(H(d, H_FIT_OLD).status === 'withdrawn' && (H(d, H_FIT_OLD).field_sources.withdrawn || {}).why === 'no_longer_fits', '(T2) its own date: recorded as no longer fitting: ' + JSON.stringify(H(d, H_FIT_OLD).field_sources.withdrawn));
  await openRow(H_FIT_OLD, 'Fit Road', 'withdrawn');
  out.fitLine = await text('#fsWdLine'); out.fitNewer = await text('#fsNewerLine'); out.fitBack = await p.$('#fsBack') !== null;
  expect(out.fitLine === 'Its sale no longer fits this listing, and the home is on your list again under a newer listing, so this older listing is kept as withdrawn.', '(T2) no longer fits: ' + out.fitLine);
  expect(out.fitNewer === 'Its newer listing is on your list.' && !out.fitBack, '(T2) no longer fits, newer open: no Back on the market: ' + JSON.stringify([out.fitNewer, out.fitBack]));
  expect(!/You marked this home withdrawn/.test(await p.textContent('#fsEd')), '(T2) never "You marked this home withdrawn" for the list\'s own doing');
  await shot('auto_withdrawn_fits_390');

  await ctx.close(); await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: errs.concat(['crash: ' + e.message]) }, null, 1)); process.exit(1); });   // what failed before the crash too
