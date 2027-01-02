// The For-sale list (067, Tim, 17 December 2026), against the mock database, with invented homes only.
// Covers, in the browser: (1) a home for sale typed onto a draft's Comparables is filed on the list, and its photo recorded; (2) "For
// sale near this home" on another draft nearby offers it first (this suburb and the suburbs Tim joins with it, then the rest), never a
// withdrawn one; "Use these" adds the ticked ones with their figures and copies their photos into that appraisal's own folder; (3) the
// addresses box (for-sale-library-load.test.js covers it) and the pack under its fold; a pack brought in offers its new homes unticked (another appraisal is not offered them) and
// updates a known one, keeping Tim's correction; ticked, the new one is used; (4) the For-sale list page: counts, filters, Tim's correction,
// "Still for sale?" from 84 days (not 83) with Still for sale, Withdrawn and Back on the market; (5) the Saturday sales update marks a
// home sold by its listing number, and by its address after its listing date, never by an earlier sale; (6) Needs you says so for each
// draft with "Show it as a recent sale" and "Leave it", and the Comparables screen's own sold line does the same; never on a sent
// appraisal; (7) "Open on homes.co.nz" opens homes.co.nz's front page and copies the address: the address is never in any URL the pages
// asked for, nor in any value the client would put in a URL (every REST filter value, and any rpc called with { get: true }, logged by
// the mock with mockLogUrl); (8) the list page and the panel at 390 px with no sideways scroll, light and dark. Screenshots:
// tests/out/for_sale_*. The review's fixes are in for-sale-library-fixes.test.js.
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
// NZ calendar days back from today (by the calendar, so a daylight-saving change never moves a date)
const day = n => { const t = new Date(new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }) + 'T12:00:00Z'); t.setUTCDate(t.getUTCDate() - n); return t.toISOString().slice(0, 10); };
const at = n => day(n) + 'T12:00:00+12:00';   // a time on that NZ day
const longDate = d => new Date(d + 'T12:00:00').toLocaleDateString('en-NZ', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Pacific/Auckland' });
const A1 = '11111111-aaaa-4aaa-8aaa-0000000000a1', A2 = '11111111-aaaa-4aaa-8aaa-0000000000a2', AS = '11111111-aaaa-4aaa-8aaa-0000000000a3';
const P1 = '22222222-bbbb-4bbb-8bbb-0000000000a1', P2 = '22222222-bbbb-4bbb-8bbb-0000000000a2', CS = '33333333-cccc-4ccc-8ccc-0000000000a1';
const H_OLD = '55555555-eeee-4eee-8eee-0000000000a1', H_FAR = '55555555-eeee-4eee-8eee-0000000000a2', H_WD = '55555555-eeee-4eee-8eee-0000000000a3', H_SENT = '55555555-eeee-4eee-8eee-0000000000a4';
const H_83 = '55555555-eeee-4eee-8eee-0000000000a5', H_84 = '55555555-eeee-4eee-8eee-0000000000a6';
const TIM = 'agent-test@example.com';
const HOME1 = 'RB 4 Sale Road, Rbvale', HOME2 = 'RB 9 Join Street, Rbjoin';
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const view = (id, pid, address, sub, status) => ({ id, property_id: pid, title: 'x', address, prepared_for: 'Robin', prepared_on: day(0), status, created_by: TIM, created_at: now, updated_at: now, setup: Object.assign({}, SETUP, { suburb: sub }), kind: 'standard', private_notes: '', fields: {}, sections: [] });
const home = (id, address, suburb, o) => Object.assign({ id, address, suburb, listing_id: null, status: 'for_sale', offered_for: null, method: 'Asking price', price: 600000, listed_on: day(10), bedrooms: null, bathrooms: null, living_areas: null, floor_m2: null, land_m2: null,
  cv: null, agency: '', ad_text: '', source: 'tim', source_ref: null, source_url: null, gathered_at: null, photos: [], field_sources: {}, note: '', sale_id: null, sold_marked_at: null, checked_on: null, created_at: now, updated_at: now }, o || {});
const SEED = () => ({
  properties: [P1, P2].map((id, i) => ({ id, address: [HOME1, HOME2][i], title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now })),
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [view(A1, P1, HOME1, 'Rbvale', 'draft'), view(A2, P2, HOME2, 'Rbjoin', 'draft'), view(AS, P1, HOME1, 'Rbvale', 'sent')],
  // the sent appraisal's home for sale, on the list before it was sent
  appraisal_comps: [{ id: CS, appraisal_id: AS, position: 1, shown: true, status: 'listed', address: 'RB 50 Sent Street', suburb: 'Rbvale', price: 640000, sold_on: null, listed_on: day(30), method: 'Asking price', days_to_sell: null, days_on_market: null,
    bedrooms: 3, bathrooms: 1, floor_m2: null, land_m2: null, cv: null, agency: '', sold_by_tim: false, ad_text: '', compare_text: 'Buyers will weigh it against yours.', compare_ticked: true, private_note: '', ring: 'suburb', distance_m: null, source: 'tim',
    photo_hints: [], for_sale_id: H_SENT, sold_seen_at: null, created_at: now, updated_at: now }],
  appraisal_media: [], storage_objects: {},
  for_sale_homes: [home(H_OLD, 'RB 3 Old Road', 'Rbvale', { listed_on: day(100), created_at: at(100) }), home(H_FAR, 'RB 40 Far Street', 'Rbfar', { listed_on: day(10), price: 800000 }),
    home(H_WD, 'RB 41 Gone Street', 'Rbvale', { status: 'withdrawn' }), home(H_SENT, 'RB 50 Sent Street', 'Rbvale', { listing_id: 'RBL-SENT', listed_on: day(30), price: 640000 }),
    home(H_83, 'RB 83 Wait Road', 'Rbfar', { listed_on: day(83), created_at: at(83) }), home(H_84, 'RB 84 Wait Road', 'Rbfar', { listed_on: day(84), created_at: at(84) })],
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [{ id: 'G1', name: 'RB joined', suburbs: ['Rbvale', 'Rbjoin'], mode: 'one_suburb', created_at: now, updated_at: now }],
  market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], appraisal_reports: [], tim_reviews: [], ai_calls: [], contact_messages: [], market_sales: [] });
const PNG = Buffer.from('89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000d49444154789c6360000002000154a24f5d0000000049454e44ae426082', 'hex');

(async () => {
  const b = await chromium.launch();
  const urls = [];   // every request any page makes: the address must never be in one
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route('https://homes.co.nz/**', r => r.fulfill({ contentType: 'text/html', body: '<!doctype html><title>homes</title><p>homes</p>' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    ctx.on('request', r => urls.push(r.url()));
    // the copy: execCommand refused here, so the Clipboard API is used, and what it was given is kept to read
    await ctx.addInitScript(() => { window.__copied = []; document.execCommand = () => false;
      try { Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText: async t => { window.__copied.push(t); } } }); } catch (_) { } });
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `for_sale_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const note = (p, id) => p.evaluate(i => { const n = document.getElementById('bn-' + i); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; }, id);
  const rpc = (p, name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const signIn = async (p, seed) => { await p.goto(PB); await p.evaluate(([s, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); localStorage.setItem('mockLogUrl', '1'); }, [seed || null, TIM]); };
  const rows = p => p.$$eval('#cmpFsList [data-fs-row]', e => e.map(x => x.dataset.fsRow));
  const heads = p => p.$$eval('#cmpFsList .cmp-fs-head h4', e => e.map(x => x.textContent));
  const H = (d, address) => (d.for_sale_homes || []).find(h => h.address === address);
  const copied = p => p.evaluate(() => window.__copied.slice());
  const tick = (p, id) => p.click(`[data-fs-row="${id}"] label.choice .ct`);   // a tap on the home's name ticks it, as on a phone

  // ── 141: homes only his listing alerts gave come last, under their own heading, and only from near this home ──
  { const { ctx, p } = await mk(390), s = SEED(), h = s.for_sale_homes.find(x => x.id === H_SENT); s.for_sale_homes.push(Object.assign({}, h, { id: 'a1e27000-0000-4000-8000-000000000001', address: '901 Alert Street', source: 'alert', addr_key: null }), Object.assign({}, h, { id: 'a1e27000-0000-4000-8000-000000000002', address: '902 Alert Street', suburb: 'Farther', source: 'alert', addr_key: null }));
    await signIn(p, s); await p.goto(PB + 'appraisals/' + A1 + '/comps'); await wait(p, 1500); await p.click('#cmpSaleOpen'); await wait(p, 900); out.alertHeads = await heads(p); const r = await rows(p);
    expect(out.alertHeads.join('|') === 'In Rbvale and Rbjoin|Elsewhere on your list|From your listing alerts' && r.length === 6 && r[5] === 'a1e27000-0000-4000-8000-000000000001', 'a listing alert\'s home is last, and one elsewhere isn\'t offered: ' + JSON.stringify([out.alertHeads, r])); expect(!(await p.$eval(`[data-fs-row="${r[5]}"] input`, e => e.checked)), 'and it is not ticked for him'); await ctx.close(); }

  const { ctx, p } = await mk(390);
  await signIn(p, SEED());

  // ── (1) A1: the panel offers the list's homes near it; a home typed in by hand is filed on the list ──
  await p.goto(PB + 'appraisals/' + A1 + '/comps'); await wait(p, 1500);
  await p.click('#cmpSaleOpen'); await wait(p, 900);
  out.a1Head = await p.textContent('#cmpFsPanel h3');
  expect(out.a1Head === 'For sale near this home', 'the panel heading: ' + out.a1Head);
  out.a1Rows = await rows(p); out.a1Heads = await heads(p);
  expect(JSON.stringify(out.a1Rows) === JSON.stringify([H_SENT, H_OLD, H_FAR, H_83, H_84]), 'A1: this suburb (newest listing first), then the rest; never the withdrawn one: ' + JSON.stringify(out.a1Rows));
  expect(JSON.stringify(out.a1Heads) === JSON.stringify(['In Rbvale and Rbjoin', 'Elsewhere on your list']), 'A1 headings: ' + JSON.stringify(out.a1Heads));
  out.a1Tags = await p.$$eval('#cmpFsList [data-fs-row] .fs-tag', e => e.map(x => x.dataset.tag));
  expect(JSON.stringify(out.a1Tags) === JSON.stringify(['for_sale', 'ask', 'for_sale', 'for_sale', 'ask']), 'Still for sale? from 84 days on the list, not 83: ' + JSON.stringify(out.a1Tags));
  out.a1SentLine = await p.textContent(`[data-fs-row="${H_SENT}"] .cd`);
  expect(/on 1 other appraisal/.test(out.a1SentLine), 'the other appraisals counted: ' + out.a1SentLine);
  // the addresses box (no line to copy until an address waits), and the pack folded away
  out.ask = await p.textContent('#cmpFsAsk h4');
  expect(out.ask === 'Type in the addresses' && !!(await p.$('#cmpFsAddrs')) && !!(await p.$('#cmpFsLoad')) && !(await p.$('#cmpFsLine')), 'the addresses box, no line yet: ' + out.ask);
  expect(await p.$eval('#cmpFsPackFold', x => !x.open) && !(await p.isVisible('#cmpFsPack')), 'the pack box folded under Paste a pack instead');
  // with homes on the list, the hand form waits for Type one in
  expect(!(await p.$('#cmpSaleForm')), 'the hand form waits for Type one in');
  expect(await side(p) === false, 'the panel at 390 px: no sideways scroll');
  await shot(p, 'panel_390_light');
  await p.click('#cmpFsType'); await wait(p, 700);
  expect(!!(await p.$('#cmpSaleForm')) && !(await p.$('#cmpFsType')), 'Type one in opens the hand form');
  await p.fill('#cfsAddr', '14 Sample Street'); await p.selectOption('#cfsMethod', 'Asking price'); await p.fill('#cfsPrice', '700000'); await p.fill('#cfsListed', day(20)); await p.fill('#cfsBeds', '3');
  await p.click('#cfsSave'); await wait(p, 1200);
  let d = await db(p);
  const c1 = d.appraisal_comps.find(c => c.appraisal_id === A1 && c.address === '14 Sample Street'), h14 = H(d, '14 Sample Street');
  out.filed = h14 && { status: h14.status, source: h14.source, price: h14.price, listed_on: h14.listed_on, bedrooms: h14.bedrooms, linked: !!c1 && c1.for_sale_id === h14.id };
  expect(h14 && h14.status === 'for_sale' && h14.source === 'tim' && h14.price === 700000 && h14.listed_on === day(20) && h14.bedrooms === 3 && c1 && c1.for_sale_id === h14.id, 'a home for sale typed in is filed on the list and linked: ' + JSON.stringify(out.filed));
  expect(!(d.market_sales || []).some(s => /Sample Street/.test(s.address)), 'a home for sale is never a sale');
  // its photo: recorded on the list by its path
  await p.setInputFiles(`[data-cmp-photos="${c1.id}"]`, { name: 'front.png', mimeType: 'image/png', buffer: PNG }); await wait(p, 1500);
  d = await db(p);
  out.photo = H(d, '14 Sample Street').photos;
  expect(out.photo.length === 1 && out.photo[0].startsWith('appraisals/' + A1 + '/comps/' + c1.id + '/'), 'its photo recorded on the list: ' + JSON.stringify(out.photo));

  // ── (2) A2, in a suburb joined with Rbvale: offered first; Use these adds them with their figures and copies the photo ──
  await p.goto(PB + 'appraisals/' + A2 + '/comps'); await wait(p, 1500);
  await p.click('#cmpSaleOpen'); await wait(p, 900);
  out.a2Rows = await rows(p); out.a2Heads = await heads(p);
  expect(JSON.stringify(out.a2Rows) === JSON.stringify([h14.id, H_SENT, H_OLD, H_FAR, H_83, H_84]), 'A2: the joined suburbs first, newest listing first: ' + JSON.stringify(out.a2Rows));
  expect(JSON.stringify(out.a2Heads) === JSON.stringify(['In Rbjoin and Rbvale', 'Elsewhere on your list']), 'A2 headings: ' + JSON.stringify(out.a2Heads));
  out.a2Line14 = await p.textContent(`[data-fs-row="${h14.id}"] .cd`);
  expect(/Asking price \$700,000/.test(out.a2Line14) && /1 photo/.test(out.a2Line14) && /on 1 other appraisal/.test(out.a2Line14) && /3 bed/.test(out.a2Line14), 'its line: ' + out.a2Line14);
  await p.click('#cmpFsUse'); await wait(p, 400);
  expect(/^Tick a home first\.\|err$/.test(await note(p, 'cmpFsUse') || ''), 'Use these with none ticked: ' + await note(p, 'cmpFsUse'));
  await tick(p, h14.id); await tick(p, H_OLD);
  await p.click('#cmpFsUse'); await wait(p, 1800);
  out.useNote = await note(p, 'cmpSaleOpen');
  expect(out.useNote === 'Added 2 under "For sale now", with 1 photo.|ok', 'Use these says what it did: ' + out.useNote);
  d = await db(p);
  const u14 = d.appraisal_comps.find(c => c.appraisal_id === A2 && c.for_sale_id === h14.id), uOld = d.appraisal_comps.find(c => c.appraisal_id === A2 && c.for_sale_id === H_OLD);
  out.used = [u14, uOld].map(c => c && [c.status, c.address, c.price, c.listed_on, c.method, c.bedrooms, c.source].join('/'));
  expect(u14 && u14.status === 'listed' && u14.price === 700000 && u14.listed_on === day(20) && u14.method === 'Asking price' && u14.bedrooms === 3 && u14.source === 'tim', 'Use these copies the figures: ' + out.used[0]);
  expect(uOld && uOld.status === 'listed' && uOld.price === 600000 && uOld.listed_on === day(100), 'the second home too: ' + out.used[1]);
  const m2 = (d.appraisal_media || []).filter(m => m.appraisal_id === A2);
  out.copiedPhoto = m2.map(m => m.path);
  expect(m2.length === 1 && m2[0].comp_id === u14.id && m2[0].path === `appraisals/${A2}/comps/${u14.id}/${out.photo[0].split('/').pop()}` && !!d.storage_objects[m2[0].path], 'the photo copied into A2\'s own folder: ' + JSON.stringify(out.copiedPhoto));
  expect((d.appraisal_media || []).some(m => m.path === out.photo[0]), 'the original photo stays on A1');
  expect(H(d, '14 Sample Street').photos.length === 1, 'a copied photo is not recorded twice on the list');
  expect(await p.$$eval('#cmpList [data-cmp-group], #cmpList li', e => e.length) > 0, 'the comparables list drew');

  // ── (4) the For-sale list page: counts, filters, Tim's correction, Still for sale?, the three answers, homes.co.nz ──
  await p.goto(PB + 'appraisals/sales'); await wait(p, 1200);
  await p.click('#slPage .toolbar a[data-plink="appraisals/for-sale"]'); await wait(p, 1200);
  out.listH1 = await p.textContent('#fsPage h1');
  out.counts = await p.textContent('#fsCounts');
  expect(out.listH1 === 'For-sale list', 'the page: ' + out.listH1);
  expect(out.counts === '6 for sale · 0 sold since added · 2 to check', 'the counts line: ' + out.counts);
  out.filters = await p.$$eval('[data-fs-filter]', e => e.map(x => x.textContent));
  expect(JSON.stringify(out.filters) === JSON.stringify(['For sale', 'To check', 'Sold', 'Withdrawn', 'All']), 'the filters: ' + JSON.stringify(out.filters));
  out.listRows = await p.$$eval('#fsList [data-fs]', e => e.map(x => x.dataset.fs));
  expect(out.listRows.length === 6 && out.listRows[0] === H_84 && out.listRows[1] === H_OLD, 'the homes to check first: ' + JSON.stringify(out.listRows));
  expect(await side(p) === false, 'the list page at 390 px: no sideways scroll (light)');
  await shot(p, 'list_390_light');
  // Tim corrects a figure: kept as his correction
  await p.click('#fsOpen-' + H_OLD); await wait(p, 700);
  out.askLine = await p.textContent('#fsAskLine');
  expect(/^Still for sale\? It has been on the market 100\+ days/.test(out.askLine), 'the question: ' + out.askLine);
  await p.fill('#fsPrice', '595000'); await p.click('#fsSave'); await wait(p, 900);
  expect(await p.textContent('#fsFlash') === 'Saved. Your corrections stay on the list.', 'saved: ' + await p.textContent('#fsFlash'));
  d = await db(p);
  expect(H(d, 'RB 3 Old Road').price === 595000 && H(d, 'RB 3 Old Road').field_sources.price.corrected === true, 'the correction kept and marked');
  const saves = await p.evaluate(() => JSON.parse(localStorage.getItem('mockFsCalls') || '[]').filter(x => x.name === 'agent_for_sale_save').map(x => x.a.p_fields));
  expect(JSON.stringify(saves[saves.length - 1]) === JSON.stringify({ price: 595000 }), 'only the changed figure is sent: ' + JSON.stringify(saves[saves.length - 1]));
  // homes.co.nz: its front page opens; the address goes to the clipboard, never into a link
  const hrefs = await p.$$eval('[data-fs-homes]', e => e.map(x => x.getAttribute('href')));
  expect(hrefs.length === 1 && hrefs.every(h => h === 'https://homes.co.nz/'), 'the button links homes.co.nz\'s front page only: ' + JSON.stringify(hrefs));
  out.homesText = await p.textContent('#fsHomes-' + H_OLD);
  expect(out.homesText === 'Open on homes.co.nz', 'the button: ' + out.homesText);
  const [pop] = await Promise.all([ctx.waitForEvent('page'), p.click('#fsHomes-' + H_OLD)]);
  await pop.waitForLoadState().catch(() => { }); await wait(p, 400);
  out.popUrl = pop.url(); await pop.close();
  expect(out.popUrl === 'https://homes.co.nz/', 'homes.co.nz opened at its front page: ' + out.popUrl);
  out.homesNote = await note(p, 'fsHomes-' + H_OLD);
  expect(out.homesNote === 'Address copied: paste it into homes.co.nz\'s search.|ok', 'the message: ' + out.homesNote);
  out.copiedAddr = (await copied(p)).pop();
  expect(out.copiedAddr === 'RB 3 Old Road, Rbvale', 'the address copied: ' + out.copiedAddr);
  // Still for sale: checked today, so it asks again only after another 12 weeks
  await p.click('#fsStill'); await wait(p, 900);
  expect(/^Thanks: still for sale\./.test(await p.textContent('#fsFlash')), 'Still for sale said: ' + await p.textContent('#fsFlash'));
  d = await db(p); expect(H(d, 'RB 3 Old Road').checked_on === day(0) && H(d, 'RB 3 Old Road').status === 'for_sale', 'checked today');
  expect(await p.textContent('#fsCounts') === '6 for sale · 0 sold since added · 1 to check', 'one left to check: ' + await p.textContent('#fsCounts'));
  await p.click('[data-fs-filter="to_check"]'); await wait(p, 900);
  out.toCheck = await p.$$eval('#fsList [data-fs]', e => e.map(x => x.dataset.fs));
  expect(JSON.stringify(out.toCheck) === JSON.stringify([H_84]), 'To check: only the 84-day home: ' + JSON.stringify(out.toCheck));
  await p.click('#fsOpen-' + H_84); await wait(p, 600); await p.click('#fsWd'); await wait(p, 900);
  expect(/^Marked withdrawn\./.test(await p.textContent('#fsFlash')), 'Withdrawn said');
  await p.click('[data-fs-filter="withdrawn"]'); await wait(p, 900);
  out.wd = await p.$$eval('#fsList [data-fs]', e => e.map(x => x.dataset.fs).sort());
  expect(JSON.stringify(out.wd) === JSON.stringify([H_WD, H_84].sort()), 'Withdrawn filter: ' + JSON.stringify(out.wd));
  await p.click('#fsOpen-' + H_84); await wait(p, 600); await p.click('#fsBack'); await wait(p, 900);
  expect(/^Back on the market/.test(await p.textContent('#fsFlash')), 'Back on the market said');
  d = await db(p); expect(H(d, 'RB 84 Wait Road').status === 'for_sale' && H(d, 'RB 84 Wait Road').checked_on === day(0), 'back on the market, checked today');
  await p.click('[data-fs-filter="all"]'); await wait(p, 900);
  expect((await p.$$eval('#fsList [data-fs]', e => e.length)) === 7, 'All: every home on the list (not one only offered)');
  await p.fill('#fsQ', 'wait road'); await p.click('#fsGo'); await wait(p, 900);
  expect((await p.$$eval('#fsList [data-fs]', e => e.length)) === 2, 'the search finds by address');
  await p.fill('#fsQ', ''); await p.click('#fsGo'); await wait(p, 600); await p.click('[data-fs-filter="for_sale"]'); await wait(p, 600);

  // ── (3) a Relab pack for A2: the new home offered unticked; the known one updated, his correction kept; then ticked and used ──
  await p.goto(PB + 'appraisals/' + A2 + '/comps'); await wait(p, 1500);
  await p.click('#cmpSaleOpen'); await wait(p, 900);
  out.fold = await p.textContent('#cmpFsPackFold summary');
  expect(out.fold === 'Paste a pack instead', 'the fold: ' + out.fold);
  await p.click('#cmpFsPackFold summary'); await wait(p, 300);
  const pack = { format: 'mre.comps/1', source: 'relab', comps: [
    { address: 'RB 30 Offer Road', suburb: 'Rbjoin', status: 'listed', price: 650000, listing_id: 'RBL-1', listed_on: day(5), method: 'Asking price', bedrooms: 4 },
    { address: 'RB 3 Old Road', suburb: 'Rbvale', status: 'listed', price: 620000, bedrooms: 3 },
    { address: 'RB 5 Sold Street', suburb: 'Rbjoin', status: 'sold', price: 400000, sold_on: day(3) }] };
  await p.fill('#cmpFsPack', 'not a pack'); await p.click('#cmpFsBring'); await wait(p, 300);
  expect(/^That isn't a pack/.test(await note(p, 'cmpFsBring') || ''), 'a paste that isn\'t a pack: ' + await note(p, 'cmpFsBring'));
  await p.fill('#cmpFsPack', JSON.stringify(pack)); await p.click('#cmpFsBring'); await wait(p, 1500);
  out.bring = await note(p, 'cmpFsBring');
  expect(out.bring === '1 new: tick it above to add. Known: RB 3 Old Road, updated the bedrooms. 1 home that isn\'t for sale left out.|ok', 'what the pack brought: ' + out.bring);
  d = await db(p);
  const hOff = H(d, 'RB 30 Offer Road');
  expect(hOff && hOff.status === 'offered' && hOff.offered_for === A2 && hOff.source === 'relab', 'the new home is offered for A2: ' + JSON.stringify(hOff && [hOff.status, hOff.offered_for, hOff.source]));
  expect(H(d, 'RB 3 Old Road').price === 595000 && H(d, 'RB 3 Old Road').bedrooms === 3, 'Tim\'s corrected price kept; the new bedrooms taken');
  expect(!(d.market_sales || []).some(s => /Sold Street|Offer Road/.test(s.address)), 'nothing from the pack is filed as a sale');
  expect(!d.appraisal_comps.some(c => c.for_sale_id === hOff.id), 'nothing reaches the appraisal without his tick');
  out.offRows = await rows(p); out.offHeads = await heads(p);
  expect(out.offRows[0] === hOff.id && out.offHeads[0] === 'New for this appraisal', 'the new home first, under its own heading: ' + JSON.stringify([out.offRows, out.offHeads]));
  expect(await p.$eval('#cmpFsT-' + hOff.id, x => x.checked) === false, 'offered unticked');
  expect(await p.textContent(`[data-fs-row="${hOff.id}"] .fs-tag`) === 'New', 'tagged New');
  const nearA1 = (await rpc(p, 'agent_for_sale_near', { p_appraisal: A1 })).data;
  expect(!nearA1.rows.some(r => r.id === hOff.id), 'a home offered for A2 is not offered on A1 before it is ticked');
  await tick(p, hOff.id); await p.click('#cmpFsUse'); await wait(p, 1500);
  d = await db(p);
  expect(H(d, 'RB 30 Offer Road').status === 'for_sale' && H(d, 'RB 30 Offer Road').offered_for === null, 'ticked: on the list');
  expect(d.appraisal_comps.some(c => c.appraisal_id === A2 && c.for_sale_id === hOff.id && c.status === 'listed' && c.price === 650000 && c.source === 'relab'), 'ticked: on A2');

  // ── (5) the Saturday update: sold by listing number; by address after the listing date; never by an earlier sale ──
  const imp = (await rpc(p, 'agent_sales_import', { p_batch: { format: 'mre.sales/1', source: 'reinz', gathered_at: now, sales: [
    { listing_id: 'RBL-SENT', address: 'RB 50 Sent St', suburb: 'Rbvale', sold_on: day(2), price: 645000 },
    { address: '14 Sample Street', suburb: 'Rbvale', sold_on: day(1), price: 705000 },
    { address: 'RB 3 Old Road', suburb: 'Rbvale', sold_on: day(400), price: 400000 }] } })).data;
  out.imp = imp && [imp.added, imp.changed];
  d = await db(p);
  const sSent = d.market_sales.find(s => s.listing_id === 'RBL-SENT'), s14 = d.market_sales.find(s => s.address === '14 Sample Street');
  expect(H(d, 'RB 50 Sent Street').status === 'sold' && H(d, 'RB 50 Sent Street').sale_id === sSent.id, 'sold by its listing number (the address written differently)');
  expect(H(d, '14 Sample Street').status === 'sold' && H(d, '14 Sample Street').sale_id === s14.id && !!H(d, '14 Sample Street').sold_marked_at, 'sold by its address, after its listing date');
  expect(H(d, 'RB 3 Old Road').status === 'for_sale' && !H(d, 'RB 3 Old Road').sale_id, 'an earlier sale of the same address does not mark it sold');
  // the sent appraisal never changes, and is never offered the swap
  const cs = d.appraisal_comps.find(c => c.id === CS);
  expect(cs.status === 'listed' && cs.sold_seen_at === null && cs.price === 640000, 'the sent appraisal\'s home for sale unchanged');
  const swapSent = await rpc(p, 'agent_comp_for_sale_swap', { p_comp: CS });
  expect(swapSent.error && /sent/.test(swapSent.error.message), 'the swap refused on a sent appraisal: ' + JSON.stringify(swapSent.error));

  // ── (6) Needs you: a line for each draft, never the sent one; Show it as a recent sale ──
  await p.goto(PB); await wait(p, 2200);
  out.needs = await p.$$eval('#pNeeds .needs li', e => e.map(x => ({ what: x.querySelector('strong').textContent, sub: x.querySelector('.what .small').textContent, btns: [...x.querySelectorAll('button')].map(y => y.textContent) })));
  const sold = out.needs.filter(n => /has sold\./.test(n.what));
  const sub1 = `Found by the Saturday REINZ update: $705,000 on ${longDate(day(1))}. It is on your draft appraisal for ${HOME1} as For sale now.`;
  const sub2 = `Found by the Saturday REINZ update: $705,000 on ${longDate(day(1))}. It is on your draft appraisal for ${HOME2} as For sale now.`;
  expect(sold.length === 2 && sold.every(n => n.what === '14 Sample Street has sold.'), 'Needs you: one line per draft: ' + JSON.stringify(sold));
  expect(sold.some(n => n.sub === sub1) && sold.some(n => n.sub === sub2), 'the wording: ' + JSON.stringify(sold.map(n => n.sub)));
  expect(sold.every(n => JSON.stringify(n.btns) === JSON.stringify(['Show it as a recent sale', 'Leave it', 'Open'])), 'its buttons: ' + JSON.stringify(sold.map(n => n.btns)));
  expect(!out.needs.some(n => /Sent Street/.test(n.what)), 'never a line for a sent appraisal');
  await shot(p, 'needs_390_light');
  const i1 = await p.$$eval('#pNeeds .needs li', (e, h) => e.findIndex(x => x.querySelector('.what .small').textContent.includes(h)), HOME1);
  await p.click(`#pNeeds [data-needact="${i1}:0"]`); await wait(p, 1800);
  d = await db(p);
  const c1s = d.appraisal_comps.find(c => c.id === c1.id);
  out.swapped = [c1s.status, c1s.sale_id === s14.id, c1s.price, c1s.sold_on, c1s.position === c1.position];
  expect(c1s.status === 'sold' && c1s.sale_id === s14.id && c1s.price === 705000 && c1s.sold_on === day(1) && c1s.position === c1.position, 'shown as a recent sale with the library\'s figures, in its place: ' + JSON.stringify(out.swapped));
  out.needsAfter = await p.$$eval('#pNeeds .needs strong', e => e.map(x => x.textContent).filter(t => /has sold\./.test(t)));
  expect(out.needsAfter.length === 1, 'one line left (A2): ' + JSON.stringify(out.needsAfter));

  // ── (6) the Comparables screen's own sold line: Leave it on A2 ──
  await p.goto(PB + 'appraisals/' + A2 + '/comps'); await wait(p, 1500);
  out.soldLine = (await p.textContent('#cmpFsSoldLine-' + u14.id)).replace(/\s+/g, ' ').trim();
  expect(out.soldLine === `14 Sample Street has sold: $705,000 on ${longDate(day(1))}.`, 'the sold line: ' + out.soldLine);
  out.soldBtns = await p.$$eval(`[data-fs-sold="${u14.id}"] button`, e => e.map(x => x.textContent));
  expect(JSON.stringify(out.soldBtns) === JSON.stringify(['Show it as a recent sale', 'Leave it']), 'its buttons: ' + JSON.stringify(out.soldBtns));
  expect(await side(p) === false, 'the Comparables screen at 390 px with the sold line: no sideways scroll');
  await p.click('#cmpFsLeave-' + u14.id); await wait(p, 1200);
  d = await db(p);
  expect(d.appraisal_comps.find(c => c.id === u14.id).status === 'listed' && !!d.appraisal_comps.find(c => c.id === u14.id).sold_seen_at, 'Leave it: kept as For sale now, and not asked again');
  expect(!(await p.$('#cmpFsSold')), 'the sold line gone');
  expect(await note(p, 'cmpEdit-' + u14.id) === 'Left as For sale now.|ok', 'Leave it said: ' + await note(p, 'cmpEdit-' + u14.id));
  // a later sale of RB 3 Old Road (after its listing): its sold line on A2, and the swap from here
  await rpc(p, 'agent_sales_import', { p_batch: { format: 'mre.sales/1', source: 'reinz', gathered_at: now, sales: [{ address: 'RB 3 Old Road', suburb: 'Rbvale', sold_on: day(0), price: 610000 }] } });
  await p.goto(PB + 'appraisals/' + A2 + '/comps'); await wait(p, 1500);
  expect(!!(await p.$('#cmpFsSwap-' + uOld.id)) && !(await p.$('#cmpFsSwap-' + u14.id)), 'the sold line for the newly sold home only');
  await p.click('#cmpFsSwap-' + uOld.id); await wait(p, 1500);
  d = await db(p);
  const uOldS = d.appraisal_comps.find(c => c.id === uOld.id);
  expect(uOldS.status === 'sold' && uOldS.price === 610000 && uOldS.sold_on === day(0) && !!uOldS.sale_id, 'swapped on the Comparables screen: ' + JSON.stringify([uOldS.status, uOldS.price, uOldS.sold_on]));
  expect(/^Now a recent sale/.test(await note(p, 'cmpEdit-' + uOld.id) || ''), 'the swap said: ' + await note(p, 'cmpEdit-' + uOld.id));
  // the sent appraisal's Comparables screen: no sold line, no panel
  await p.goto(PB + 'appraisals/' + AS + '/comps'); await wait(p, 1500);
  expect(!(await p.$('#cmpFsSold')) && !(await p.$('#cmpSaleOpen')), 'a sent appraisal: no sold line and nothing to add');
  out.list2 = await (async () => { await p.goto(PB + 'appraisals/for-sale'); await wait(p, 1200); return p.textContent('#fsCounts'); })();
  expect(out.list2 === '4 for sale · 3 sold since added · 0 to check', 'the counts after the sales: ' + out.list2);
  await p.click('[data-fs-filter="sold"]'); await wait(p, 900);
  expect((await p.$$eval('#fsList .fs-sale a', e => e.map(x => x.textContent))).every(t => t === 'See the sale in the Sales library'), 'each sold home links its sale');

  // ── (8) dark mode at 390 px: the list page and the panel, no sideways scroll ──
  const saved = await p.evaluate(() => localStorage.getItem('mockdb'));
  const Z = await mk(390, 'dark');
  await Z.p.goto(PB); await Z.p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', s); localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); }, [saved, TIM]);
  await Z.p.goto(PB + 'appraisals/for-sale'); await wait(Z.p, 1400);
  out.dark = await Z.p.evaluate(() => [getComputedStyle(document.body).backgroundColor, getComputedStyle(document.querySelector('.fs-row')).color]);
  expect(await side(Z.p) === false, 'the list page at 390 px: no sideways scroll (dark)');
  expect(out.dark[0] !== 'rgb(255, 255, 255)' && out.dark[1] !== out.dark[0], 'dark colours: ' + JSON.stringify(out.dark));
  await shot(Z.p, 'list_390_dark');
  await Z.p.goto(PB + 'appraisals/' + A1 + '/comps'); await wait(Z.p, 1500); await Z.p.click('#cmpSaleOpen'); await wait(Z.p, 900);
  expect(await side(Z.p) === false, 'the panel at 390 px: no sideways scroll (dark)');
  await shot(Z.p, 'panel_390_dark');
  await Z.ctx.close();

  // ── (7) never the address in a URL: every request any page made ──
  const dec = u => { try { return decodeURIComponent(u); } catch (_) { return u; } };
  const bad = urls.filter(u => /Old(%20|\+|\s)Road|Sample(%20|\+|\s)Street|Sent(%20|\+|\s)Street|Wait(%20|\+|\s)Road|Offer(%20|\+|\s)Road/i.test(dec(u)) && !/^blob:|^data:/.test(u));
  expect(!bad.length, 'an address in a URL: ' + JSON.stringify(bad.slice(0, 3)));
  // and never in what the client would put in a URL: every REST filter value (a select's eq, in and the like go in the query string) and
  // any rpc called with { get: true }, as the mock logged them (mockLogUrl); rpc arguments otherwise go in the request body
  const urlArgs = await p.evaluate(() => JSON.parse(localStorage.getItem('mockUrlArgs') || '[]'));
  const ADDR = /Old Road|Sample Street|Sent Street|Wait Road|Offer Road|Far Street|Gone Street|Sold Street|Sale Road|Join Street/i;
  out.urlArgs = urlArgs.length;
  expect(urlArgs.length > 20, 'the URL-carried arguments were logged: ' + urlArgs.length);
  expect(!urlArgs.some(x => ADDR.test(JSON.stringify(x.v))), 'an address in a URL-carried argument: ' + JSON.stringify(urlArgs.filter(x => ADDR.test(JSON.stringify(x.v))).slice(0, 3)));
  expect(!urlArgs.some(x => /^rpc:/.test(x.t)), 'an rpc called with its arguments in the URL: ' + JSON.stringify(urlArgs.filter(x => /^rpc:/.test(x.t)).slice(0, 3)));
  out.homesRequests = urls.filter(u => /homes\.co\.nz/.test(u) && !/\/favicon\.ico$/.test(u));
  expect(out.homesRequests.length >= 1 && out.homesRequests.every(u => u === 'https://homes.co.nz/'), 'homes.co.nz asked for its front page only: ' + JSON.stringify(out.homesRequests));

  await ctx.close(); await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
