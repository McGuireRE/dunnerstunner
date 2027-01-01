// The For-sale list (067): the second independent review's fixes (17 December 2026), against the mock database, with invented homes only
// (every street marked RB). Each part failed on the 067 of bbe30fb and passes now:
//   (R1) matching reads Tim's Sales library corrections: a sale whose address he corrects marks the home sold (the list page shows it);
//        taking the correction off puts it back on the market; a property's address corrected on an earlier sale is read for a later
//        sale of it (the Saturday run); a listing number he corrects marks the home with that number sold.
//   (R2) a sold home whose own details change so its sale no longer fits loses it: on the list page (and the page says so), and through
//        a comparable's address.
//   (R3) a sale moving from one home to another reaches the second, whatever the rows' ids (releases first).
//   (R4) a home the list itself kept as withdrawn (its sale taken off, the home on the list again under a newer listing) is worded so,
//        never "You marked this home withdrawn"; one Tim withdrew still says he did.
//   (R5) a pack's home that can't be read: the reason in plain words.
// Screenshots: tests/out/for_sale_fix2_*.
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
const A1 = id(1, 1), P1 = id(1, 2), CC = id(1, 3);
// homes: H_MOVE_A sorts after H_MOVE_B (ids beginning f and 0), so the old id order met the second home first
const H_TYPO = id(1, 5), H_LATER = id(2, 5), H_NUM = id(3, 5), H_SOLD = id(4, 5), H_COMP = id(5, 5), H_OLD = id(6, 5), H_NEW = id(7, 5), H_TIMWD = id(8, 5);
const H_MOVE_A = 'ffffffff-aaaa-4aaa-8aaa-0000000000a1', H_MOVE_B = '00000000-aaaa-4aaa-8aaa-0000000000b1';
const S_TYPO = id(1, 6), S_EARLY = id(2, 6), S_NUM = id(3, 6), S_SOLD = id(4, 6), S_COMP = id(5, 6), S_OLD = id(6, 6), S_MOVE = id(7, 6);
const TIM = 'agent-test@example.com';
const HOME1 = 'RB 4 Sale Road, Rbvale';
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const home = (hid, address, suburb, o) => Object.assign({ id: hid, address, suburb, listing_id: null, status: 'for_sale', offered_for: null, offered_for_more: [], method: 'Asking price', price: 600000, listed_on: day(20), bedrooms: null, bathrooms: null,
  living_areas: null, floor_m2: null, land_m2: null, cv: null, agency: '', ad_text: '', source: 'relab', source_ref: null, source_url: null, gathered_at: null, photos: [], field_sources: {}, note: '', sale_id: null, sold_marked_at: null,
  not_sale_ids: [], checked_on: null, created_at: at(20), updated_at: now }, o || {});
const sale = (sid, address, suburb, soldOn, price, o) => Object.assign({ id: sid, suburb, sold_on: soldOn, price, address, bedrooms: 3, bathrooms: 1, living_areas: null, floor_m2: null, land_m2: null, property_type: 'House', days_to_sell: null, method: '',
  source: 'reinz', source_ref: null, listing_id: null, gathered_at: at(5), photos: [], photos_earlier: false, field_sources: {}, from_comps: false, past_year_in: false, left_out: false, left_out_by: null, left_out_at: null, created_at: at(5), updated_at: at(5) }, o || {});
const SEED = () => ({
  properties: [{ id: P1, address: HOME1, title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: A1, property_id: P1, title: 'x', address: HOME1, prepared_for: 'Robin', prepared_on: day(0), status: 'draft', created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
  appraisal_comps: [{ id: CC, appraisal_id: A1, position: 1, shown: true, status: 'listed', address: 'RB 50 Comp Road', suburb: 'Rbvale', price: 600000, sold_on: null, listed_on: day(20), method: 'Asking price', days_to_sell: null, days_on_market: null,
    bedrooms: 3, bathrooms: 1, floor_m2: null, land_m2: null, cv: null, agency: '', sold_by_tim: false, ad_text: '', compare_text: '', compare_ticked: false, private_note: '', ring: 'suburb', distance_m: null, source: 'relab', photo_hints: [],
    for_sale_id: H_COMP, sold_seen_at: null, created_at: now, updated_at: now }],
  appraisal_media: [],
  for_sale_homes: [home(H_TYPO, 'RB 90 Corr Street', 'Rbvale'), home(H_LATER, 'RB 91 Corr Street', 'Rbvale'), home(H_NUM, 'RB 95 Num Road', 'Rbvale', { listing_id: 'RBL-95' }),
    home(H_SOLD, 'RB 40 Sold Road', 'Rbvale', { status: 'sold', sale_id: S_SOLD, sold_marked_at: at(2) }), home(H_COMP, 'RB 50 Comp Road', 'Rbvale', { status: 'sold', sale_id: S_COMP, sold_marked_at: at(2) }),
    home(H_OLD, 'RB 60 Again Road', 'Rbvale', { status: 'sold', sale_id: S_OLD, sold_marked_at: at(25), listed_on: day(40), created_at: at(40) }), home(H_NEW, 'RB 60 Again Road', 'Rbvale', { listed_on: day(5), created_at: at(5) }),
    home(H_TIMWD, 'RB 70 Mine Road', 'Rbvale', { status: 'withdrawn', field_sources: { withdrawn: { source: 'tim', at: at(3) } } }),
    home(H_MOVE_A, 'RB 1 Move Road', 'Rbvale', { status: 'sold', sale_id: S_MOVE, sold_marked_at: at(2) }), home(H_MOVE_B, 'RB 2 Move Road', 'Rbvale')],
  market_sales: [sale(S_TYPO, 'RB 90 Corr Stret', 'Rbvale', day(2), 610000), sale(S_EARLY, 'RB 91 Corr Stret', 'Rbvale', day(300), 500000), sale(S_NUM, 'RB 7 Wrong Road', 'Rbfar', day(2), 470000, { listing_id: 'RBL-59' }),
    sale(S_SOLD, 'RB 40 Sold Road', 'Rbvale', day(2), 640000), sale(S_COMP, 'RB 50 Comp Road', 'Rbvale', day(2), 605000), sale(S_OLD, 'RB 60 Again Road', 'Rbvale', day(30), 590000), sale(S_MOVE, 'RB 1 Move Road', 'Rbvale', day(2), 520000)],
  sale_corrections: [], property_notes: [],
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
  const shot = n => p.screenshot({ path: path.join(__dirname, 'out', `for_sale_fix2_${n}.png`), fullPage: true });
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const rpc = (name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const H = (d, hid) => (d.for_sale_homes || []).find(h => h.id === hid);
  const st = (d, hid) => { const h = H(d, hid); return h ? [h.status, h.sale_id] : null; };
  const flash = () => p.evaluate(() => { const f = document.getElementById('fsFlash'); return f ? f.textContent : null; });
  const imp = sales => rpc('agent_sales_import', { p_batch: { format: 'mre.sales/1', source: 'reinz', gathered_at: now, sales } });
  const correct = (sid, field, value) => rpc('agent_sale_correct', { p_id: sid, p_field: field, p_value: value, p_note: 'RB' });
  const listFind = async (q, status) => { await p.goto(PB + 'appraisals/for-sale'); await wait(1200); if (status) { await p.click(`[data-fs-filter="${status}"]`); await wait(800); }
    await p.fill('#fsQ', q); await p.click('#fsGo'); await wait(900); };

  await p.goto(PB);
  await p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); }, [SEED(), TIM]);
  await p.goto(PB); await wait(1500);

  // ── (R1) Tim corrects a sale's address in the Sales library: the home with that address is sold by it; taken off: back on the market ──
  let r = await correct(S_TYPO, 'address', 'RB 90 Corr Street');
  let d = await db();
  out.typo = [r.error && r.error.message, st(d, H_TYPO)];
  expect(!r.error && JSON.stringify(st(d, H_TYPO)) === JSON.stringify(['sold', S_TYPO]), '(R1) the corrected sale marks the home sold: ' + JSON.stringify(out.typo));
  expect(d.market_sales.find(s => s.id === S_TYPO).address === 'RB 90 Corr Stret', '(R1) the sale itself as filed (the correction beside it)');
  await listFind('Corr Street', 'sold');
  out.typoRow = await p.evaluate(i => { const e = document.querySelector(`[data-fs="${i}"]`); return e ? e.dataset.status + '|' + e.textContent.replace(/\s+/g, ' ') : null; }, H_TYPO);
  expect(/^sold\|/.test(out.typoRow || '') && /Sold \$610,000/.test(out.typoRow || ''), '(R1) the list page shows it sold, with its sale: ' + out.typoRow);
  await shot('corrected_sold_390');
  r = await correct(S_TYPO, 'address', null);
  d = await db();
  expect(JSON.stringify(st(d, H_TYPO)) === JSON.stringify(['for_sale', null]), '(R1) the correction taken off: back on the market: ' + JSON.stringify(st(d, H_TYPO)));
  // a property's address corrected on an earlier sale: the Saturday run's later sale of it is read with the correction
  await correct(S_EARLY, 'address', 'RB 91 Corr Street');
  d = await db(); expect(H(d, H_LATER).status === 'for_sale', '(R1) the earlier corrected sale (before the listing) is not its sale');
  const ri = (await imp([{ address: 'RB 91 Corr Stret', suburb: 'Rbvale', sold_on: day(1), price: 560000 }])).data;
  d = await db();
  const sLater = d.market_sales.find(s => s.address === 'RB 91 Corr Stret' && s.sold_on === day(1));
  out.later = [ri && ri.added, st(d, H_LATER)];
  expect(sLater && JSON.stringify(st(d, H_LATER)) === JSON.stringify(['sold', sLater.id]), '(R1) the Saturday run: sold by the corrected address: ' + JSON.stringify(out.later));
  // a listing number corrected
  await correct(S_NUM, 'listing_id', 'RBL-95');
  d = await db(); expect(JSON.stringify(st(d, H_NUM)) === JSON.stringify(['sold', S_NUM]), '(R1) its listing number corrected: sold by it: ' + JSON.stringify(st(d, H_NUM)));

  // ── (R3) a sale moving from one home to another reaches the second, whatever the ids ──
  await p.evaluate(sid => window.supabase.createClient().from('market_sales').update({ address: 'RB 2 Move Road' }).eq('id', sid), S_MOVE);
  d = await db();
  out.move = [st(d, H_MOVE_A), st(d, H_MOVE_B)];
  expect(JSON.stringify(out.move) === JSON.stringify([['for_sale', null], ['sold', S_MOVE]]), '(R3) moved to the second home: ' + JSON.stringify(out.move));
  await correct(S_MOVE, 'address', 'RB 1 Move Road');
  d = await db();
  out.moveBack = [st(d, H_MOVE_A), st(d, H_MOVE_B)];
  expect(JSON.stringify(out.moveBack) === JSON.stringify([['sold', S_MOVE], ['for_sale', null]]), '(R3) and back by a correction: ' + JSON.stringify(out.moveBack));

  // ── (R5) a pack's home that can't be read: plain words, on the Comparables screen too ──
  const pk = (await rpc('agent_for_sale_offer', { p_appraisal: A1, p_pack: { format: 'mre.comps/1', source: 'relab', comps: [
    { address: 'RB 1 Bad Road', suburb: 'Rbvale', status: 'listed', price: 'lots' }, { address: 'RB 2 Bad Road', suburb: 'Rbvale', status: 'listed', listed_on: 'soon' },
    { address: 'RB 3 Bad Road', suburb: 'Rbvale', status: 'listed', gathered_at: 'whenever' }, { suburb: 'Rbvale', status: 'listed' }, 'RB not a home'] } })).data;
  out.reasons = pk && pk.skipped.map(s => s.why);
  expect(JSON.stringify(out.reasons) === JSON.stringify(['The price must be a number', 'The date listed must be a date written YYYY-MM-DD', 'The date it was gathered must be a date and time', 'It has no address', 'It isn\'t written as a home']),
    '(R5) the reasons in plain words: ' + JSON.stringify(out.reasons));
  await p.goto(PB + 'appraisals/' + A1 + '/comps'); await wait(1500);
  await p.click('#cmpSaleOpen'); await wait(900);
  await p.click('#cmpFsPackFold summary'); await p.waitForTimeout(300);   // the pack box sits under its fold (Paste a pack instead)
  await p.fill('#cmpFsPack', JSON.stringify({ format: 'mre.comps/1', source: 'relab', comps: [{ address: 'RB 4 Bad Road', suburb: 'Rbvale', status: 'listed', bedrooms: 'many' }] }));
  await p.click('#cmpFsBring'); await wait(1500);
  out.bring = await p.evaluate(() => { const n = document.getElementById('bn-cmpFsBring'); return n && !n.hidden ? n.textContent : null; });
  expect(out.bring === 'Nothing new. RB 4 Bad Road: Bedrooms must be a number.', '(R5) on the Comparables screen: ' + out.bring);

  // ── (R2) a sold home's address corrected on the list page: its sale no longer fits, it is back on the market, and the page says so ──
  await listFind('Sold Road', 'sold');
  await p.click('#fsOpen-' + H_SOLD); await wait(700);
  await p.fill('#fsAddr', 'RB 41 Sold Road'); await p.click('#fsSave'); await wait(1000);
  out.r2Said = await flash();
  d = await db();
  expect(out.r2Said === 'Saved. That sale no longer fits this home, so it is back on the market and offered on your appraisals again.', '(R2) said plainly: ' + out.r2Said);
  expect(JSON.stringify(st(d, H_SOLD)) === JSON.stringify(['for_sale', null]), '(R2) its sale cleared: ' + JSON.stringify(st(d, H_SOLD)));
  expect(await side() === false, '(R2) the list page after the save at 390 px: no sideways scroll');
  // through a comparable's address
  const u = await p.evaluate(cid => window.supabase.createClient().from('appraisal_comps').update({ address: 'RB 51 Comp Road' }).eq('id', cid).select(), CC);
  d = await db();
  expect(!u.error && H(d, H_COMP).address === 'RB 51 Comp Road' && JSON.stringify(st(d, H_COMP)) === JSON.stringify(['for_sale', null]), '(R2) a comparable\'s address: the row follows and its sale is cleared: ' + JSON.stringify([u.error, st(d, H_COMP)]));

  // ── (R2)(R4) the older listing's sale no longer fits while the home is on the list again: withdrawn by the list, worded so ──
  await listFind('Again Road', 'sold');
  await p.click('#fsOpen-' + H_OLD); await wait(700);
  await p.fill('#fsListed', day(10)); await p.click('#fsSave'); await wait(1000);
  out.r4Said = await flash();
  d = await db();
  expect(out.r4Said === 'Saved. That sale no longer fits this home, and the home is on your list again under a newer listing, so this older listing is kept as withdrawn.', '(R4) said plainly: ' + out.r4Said);
  expect(H(d, H_OLD).status === 'withdrawn' && (H(d, H_OLD).field_sources.withdrawn || {}).source === 'auto' && H(d, H_NEW).status === 'for_sale', '(R4) withdrawn by the list, recorded as such: ' + JSON.stringify([H(d, H_OLD).status, H(d, H_OLD).field_sources.withdrawn]));
  await listFind('Again Road', 'withdrawn');
  await p.click('#fsOpen-' + H_OLD); await wait(700);
  out.wdLine = await p.evaluate(() => { const e = document.getElementById('fsWdLine'); return e ? e.textContent : null; });
  // (its own listing date made the sale stop fitting: worded so since the third review, never "Its sale was taken off")
  expect(out.wdLine === 'Its sale no longer fits this listing, and the home is on your list again under a newer listing, so this older listing is kept as withdrawn.', '(R4) the editor\'s line: ' + out.wdLine);
  expect(!/You marked this home withdrawn/.test(await p.textContent('#fsEd')), '(R4) never "You marked this home withdrawn" for the list\'s own doing');
  await shot('auto_withdrawn_390');
  await listFind('Mine Road', 'withdrawn');
  await p.click('#fsOpen-' + H_TIMWD); await wait(700);
  out.timLine = await p.evaluate(() => { const e = document.getElementById('fsWdLine'); return e ? e.textContent : null; });
  expect(out.timLine === 'You marked this home withdrawn. It is no longer offered on your appraisals.', '(R4) one Tim withdrew still says he did: ' + out.timLine);
  const use = (await rpc('agent_comp_from_for_sale', { p_appraisal: A1, p_ids: [H_OLD] })).data;
  expect(use && use.skipped[0] && use.skipped[0].why === 'It is on your list again under a newer listing', '(R4) adding it says why plainly: ' + JSON.stringify(use && use.skipped));

  await ctx.close(); await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: errs.concat(['crash: ' + e.message]) }, null, 1)); process.exit(1); });   // what failed before the crash too
