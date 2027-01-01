// The For-sale list (067): Tim's ask of 17 December 2026, 5:00pm ("type in addresses and have all the details loaded into the report"),
// against the mock database, with invented homes only (every street marked RB). In the browser at 390 px, light and dark:
//   (1) "Type in the addresses" on the Comparables screen's "For sale near this home": none typed and 21 lines refused at the button;
//       three lines filed: one waits for Claude ("Waiting for Claude to load the details", no tick box), one missing its suburb is refused
//       ("Add the suburb, e.g. 14 Sample Street, Saint Clair") and stays in the box, one already for sale on the list is "already on
//       your list" and shown ticked ready; the line to paste is exactly "Load my homes for sale" and Copy the line copies exactly that.
//   (2) Claude's run (mock calls): agent_for_sale_waiting lists the waiting address with its appraisal; agent_for_sale_fill from Relab;
//       the row then shows as New with its figures and a tick box; ticked and Use these puts it on the appraisal with those figures.
//   (3) a field Tim corrected is never overwritten by a fill (kept, and shown).
//   (4) not found: "Not found: " and Claude's reason (the fifth review: only the source used is named), and "Type it in" opens the hand form with the address and suburb in
//       it; saved, the home is on the appraisal and the list row is his, waiting no more.
//   (5) a sent appraisal: refused plainly (and its screen offers no panel).
//   (6) the fourth review's note: a withdrawn home Tim marked himself, while a newer listing of it is open, offers no Back on the market
//       and says "Its newer listing is on your list."
//   (7) no address in any URL the pages asked for, nor in any value the client would put in one (mockLogUrl).
// Screenshots: tests/out/for_sale_load_*.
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
const A1 = id(1, 1), AS = id(2, 1), P1 = id(1, 2);
const H_OPEN = id(1, 5), H_WD_OLD = id(2, 5), H_WD_NEW = id(3, 5);
const TIM = 'agent-test@example.com';
const HOME1 = 'RB 4 Sale Road, Rbvale';
const LINE = 'Load my homes for sale';
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const view = (vid, status) => ({ id: vid, property_id: P1, title: 'x', address: HOME1, prepared_for: 'Robin', prepared_on: day(0), status, created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] });
const home = (hid, address, suburb, o) => Object.assign({ id: hid, address, suburb, listing_id: null, status: 'for_sale', offered_for: null, offered_for_more: [], method: 'Asking price', price: 600000, listed_on: day(20), bedrooms: null, bathrooms: null,
  living_areas: null, floor_m2: null, land_m2: null, cv: null, agency: '', ad_text: '', source: 'relab', source_ref: null, source_url: null, gathered_at: null, photos: [], field_sources: {}, note: '', sale_id: null, sold_marked_at: null,
  not_sale_ids: [], checked_on: null, fill_asked_at: null, created_at: at(20), updated_at: now }, o || {});
const SEED = () => ({
  properties: [{ id: P1, address: HOME1, title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [view(A1, 'draft'), view(AS, 'sent')],
  appraisal_comps: [], appraisal_media: [], storage_objects: {},
  for_sale_homes: [home(H_OPEN, 'RB 16 Open Road', 'Rbvale'),
    // (6) Tim withdrew the older listing himself; the same home is on the list again under a newer listing
    home(H_WD_OLD, 'RB 21 Twice Road', 'Rbvale', { status: 'withdrawn', listed_on: day(90), created_at: at(90), field_sources: { withdrawn: { source: 'tim', at: at(40) } } }),
    home(H_WD_NEW, 'RB 21 Twice Road', 'Rbvale', { listed_on: day(10), created_at: at(10) })],
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], appraisal_reports: [], tim_reviews: [], ai_calls: [], contact_messages: [], market_sales: [] });

(async () => {
  const b = await chromium.launch();
  const urls = [];   // every request any page makes: no address may be in one
  const mk = async scheme => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 900 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(10000);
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
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `for_sale_load_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const note = (p, i) => p.evaluate(x => { const n = document.getElementById('bn-' + x); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; }, i);
  const rpc = (p, name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const H = (d, address) => (d.for_sale_homes || []).find(h => h.address === address);
  const copied = p => p.evaluate(() => window.__copied.slice());
  const rowOf = (p, hid) => p.evaluate(i => { const e = document.querySelector(`[data-fs-row="${i}"]`); return e ? { fill: e.dataset.fill || null, text: e.textContent.replace(/\s+/g, ' ').trim(), tick: !!e.querySelector('[data-fs-tick]'),
    ticked: !!(e.querySelector('[data-fs-tick]') || {}).checked, tag: (e.querySelector('.fs-tag') || {}).dataset ? e.querySelector('.fs-tag').dataset.tag : null } : null; }, hid);
  const openPanel = async p => { await p.goto(PB + 'appraisals/' + A1 + '/comps'); await wait(p, 1500); await p.click('#cmpSaleOpen'); await wait(p, 900); };
  const load = async (p, text) => { await p.fill('#cmpFsAddrs', text); await p.click('#cmpFsLoad'); await wait(p, 1200); };

  const { ctx, p } = await mk('light');
  await p.goto(PB);
  await p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); localStorage.setItem('mockLogUrl', '1'); }, [SEED(), TIM]);

  // ── (1) Type in the addresses ──
  await openPanel(p);
  out.ask = [await p.textContent('#cmpFsAsk h4'), await p.textContent('#cmpFsLoad'), await p.getAttribute('#cmpFsAddrs', 'placeholder')];
  expect(JSON.stringify(out.ask) === JSON.stringify(['Type in the addresses', 'Load their details', '14 Sample Street, Saint Clair']), 'the box: ' + JSON.stringify(out.ask));
  expect(!(await p.$('#cmpFsLine')) && !(await p.$('#cmpFsCopy')), 'no line to copy while nothing waits');
  await load(p, '\n  \n');
  expect(await note(p, 'cmpFsLoad') === 'Type at least one address, with its suburb.|err', 'none typed: ' + await note(p, 'cmpFsLoad'));
  await load(p, Array.from({ length: 21 }, (_, k) => `RB ${k + 1} Many Road, Rbvale`).join('\n'));
  expect(await note(p, 'cmpFsLoad') === 'At most 20 addresses at once: load these 20 first, then the rest.|err', '21 lines: ' + await note(p, 'cmpFsLoad'));
  let d = await db(p);
  expect(!(d.for_sale_homes || []).some(h => /Many Road/.test(h.address)), 'nothing filed from a refused box');
  await load(p, 'RB 14 Type Street, Rbvale\nRB 15 Nosuburb Street\n\nRB 16 Open Road, Rbvale');
  out.loadNote = await note(p, 'cmpFsLoad');
  expect(out.loadNote === '1 waiting for Claude: copy the line below and paste it to Claude. RB 16 Open Road: already on your list, ticked ready to use. RB 15 Nosuburb Street: Add the suburb, e.g. 14 Sample Street, Saint Clair.|err',
    'what Load their details said: ' + out.loadNote);
  out.boxLeft = await p.inputValue('#cmpFsAddrs');
  expect(out.boxLeft === 'RB 15 Nosuburb Street', 'the refused line stays in the box to put right: ' + JSON.stringify(out.boxLeft));
  d = await db(p);
  const h14 = H(d, 'RB 14 Type Street');
  expect(h14 && h14.status === 'offered' && h14.offered_for === A1 && h14.suburb === 'Rbvale' && !!h14.fill_asked_at && h14.price == null, 'filed as offered and waiting: ' + JSON.stringify(h14 && [h14.status, h14.suburb, h14.fill_asked_at]));
  expect(!(d.for_sale_homes || []).some(h => /Nosuburb/.test(h.address)), 'the one without a suburb is not filed');
  expect((d.for_sale_homes || []).filter(h => h.address === 'RB 16 Open Road').length === 1 && H(d, 'RB 16 Open Road').status === 'for_sale', 'the one on the list: not added again');
  out.wait14 = await rowOf(p, h14.id);
  expect(out.wait14 && out.wait14.fill === 'waiting' && !out.wait14.tick && /Waiting for Claude to load the details/.test(out.wait14.text) && out.wait14.tag === 'waiting', 'the waiting row, no tick box: ' + JSON.stringify(out.wait14));
  out.open16 = await rowOf(p, H_OPEN);
  expect(out.open16 && out.open16.tick && out.open16.ticked, 'the one already on the list: shown ticked ready: ' + JSON.stringify(out.open16));
  out.waitSay = await p.textContent('#cmpFsWaitSay');
  expect(out.waitSay === '1 home is waiting: copy this line and paste it to Claude, which loads its details here for you to tick.', 'the one line telling Tim what to do: ' + out.waitSay);
  out.line = await p.textContent('#cmpFsLine');
  expect(out.line === LINE, 'the line, exactly: ' + JSON.stringify(out.line));
  expect(await p.textContent('#cmpFsCopy') === 'Copy the line', 'the button: Copy the line');
  await p.click('#cmpFsCopy'); await wait(p, 300);
  out.copied = await copied(p);
  expect(out.copied[out.copied.length - 1] === LINE, 'Copy the line copies exactly the line: ' + JSON.stringify(out.copied));
  expect(await note(p, 'cmpFsCopy') === 'Copied. Paste it to Claude.|ok', 'Copy the line says so: ' + await note(p, 'cmpFsCopy'));
  // the waiting home can't be used yet (no tick box; the database says so too)
  const early = (await rpc(p, 'agent_comp_from_for_sale', { p_appraisal: A1, p_ids: [h14.id] })).data;
  expect(early && early.comps.length === 0 && early.skipped[0].why === 'Its details are still loading', 'a waiting home can\'t be used yet: ' + JSON.stringify(early));
  expect(await side(p) === false, 'the panel at 390 px, waiting: no sideways scroll (light)');
  await shot(p, 'waiting_390_light');
  // the one ticked ready goes on with Use these as it stands (the waiting one can't be ticked)
  await p.click('#cmpFsUse'); await wait(p, 1500);
  out.readyNote = await note(p, 'cmpSaleOpen');
  expect(/^Added 1 under "For sale now"/.test(out.readyNote || ''), 'Use these on the one ticked ready: ' + out.readyNote);
  d = await db(p);
  expect(d.appraisal_comps.some(c => c.appraisal_id === A1 && c.for_sale_id === H_OPEN) && !d.appraisal_comps.some(c => c.for_sale_id === h14.id), 'the one ticked ready went on; the waiting one did not');
  await p.click('#cmpSaleOpen'); await wait(p, 900);
  out.again14 = await rowOf(p, h14.id);
  expect(out.again14 && out.again14.fill === 'waiting' && !!(await p.$('#cmpFsLine')), 'opened again: still waiting, with the line: ' + JSON.stringify(out.again14));
  // the pack still works, folded away
  expect(await p.textContent('#cmpFsPackFold summary') === 'Paste a pack instead' && !(await p.isVisible('#cmpFsPack')), 'the pack under its fold');

  // ── (2) Claude's run: the waiting list, then the fill from Relab ──
  // (3) and Tim's corrected field on a second waiting address, kept by the fill
  await load(p, 'RB 18 Fix Road, Rbvale\nRB 17 Gone Road, Rbvale');
  d = await db(p);
  const h18 = H(d, 'RB 18 Fix Road'), h17 = H(d, 'RB 17 Gone Road');
  const sv = await rpc(p, 'agent_for_sale_save', { p_id: h18.id, p_fields: { price: 655000 } });
  expect(!sv.error, 'Tim\'s correction on the waiting row: ' + JSON.stringify(sv.error));
  const w = (await rpc(p, 'agent_for_sale_waiting', {})).data;
  out.waiting = (w || []).map(x => [x.address, x.suburb, x.appraisal_id === A1]);
  // oldest first: 14 was asked first; 18 and 17 in the same tap (the same moment), so in either order
  expect((w || []).length === 3 && JSON.stringify(out.waiting[0]) === JSON.stringify(['RB 14 Type Street', 'Rbvale', true])
    && JSON.stringify(out.waiting.slice(1).sort()) === JSON.stringify([['RB 17 Gone Road', 'Rbvale', true], ['RB 18 Fix Road', 'Rbvale', true]]), 'Claude\'s list: the three waiting, oldest first, with their appraisal: ' + JSON.stringify(out.waiting));
  const relab = { method: 'Enquiries over', price: '$699,000', listed_on: day(12), bedrooms: 3, bathrooms: 1.5, floor_m2: 160, land_m2: 650, cv: 610000, agency: 'RB Realty' };
  const f14 = (await rpc(p, 'agent_for_sale_fill', { p_id: h14.id, p_fields: relab, p_source: 'relab' })).data;
  expect(f14 && !f14.not_found && f14.kept.length === 0 && f14.filled.includes('price'), 'the fill: ' + JSON.stringify(f14));
  const f18 = (await rpc(p, 'agent_for_sale_fill', { p_id: h18.id, p_fields: Object.assign({}, relab, { price: 720000 }), p_source: 'relab' })).data;
  expect(f18 && JSON.stringify(f18.kept) === '["price"]' && !f18.filled.includes('price'), '(3) Tim\'s corrected price kept by the fill: ' + JSON.stringify(f18));
  const bad = await rpc(p, 'agent_for_sale_fill', { p_id: h14.id, p_fields: { price: 1 }, p_source: 'relab' });
  expect(bad.error && bad.error.message === 'That home isn\'t waiting for its details', 'a second fill refused plainly: ' + JSON.stringify(bad.error));
  const badSrc = await rpc(p, 'agent_for_sale_fill', { p_id: h17.id, p_fields: { price: 1 }, p_source: 'homes' });
  expect(badSrc.error && badSrc.error.message === 'Say where the details came from: reinz or relab', 'another source refused plainly: ' + JSON.stringify(badSrc.error));
  const nf = (await rpc(p, 'agent_for_sale_fill', { p_id: h17.id, p_fields: { not_found: true, why: 'No current listing on Relab' }, p_source: 'relab' })).data;
  expect(nf && nf.not_found === true, '(4) marked not found: ' + JSON.stringify(nf));
  d = await db(p);
  expect(H(d, 'RB 14 Type Street').price === 699000 && H(d, 'RB 14 Type Street').source === 'relab' && H(d, 'RB 14 Type Street').fill_asked_at === null && H(d, 'RB 14 Type Street').status === 'offered', 'filled from Relab, still offered');
  expect(H(d, 'RB 18 Fix Road').price === 655000 && H(d, 'RB 18 Fix Road').bedrooms === 3, '(3) the price still his, the rest filled');
  expect(((await rpc(p, 'agent_for_sale_waiting', {})).data || []).length === 0, 'nothing waiting now');
  await openPanel(p);
  out.new14 = await rowOf(p, h14.id);
  expect(out.new14 && !out.new14.fill && out.new14.tick && !out.new14.ticked && out.new14.tag === 'new' && /Enquiries over \$699,000/.test(out.new14.text) && /3 bed/.test(out.new14.text),
    'arrived: New, its figures, a tick box: ' + JSON.stringify(out.new14));
  out.new18 = await rowOf(p, h18.id);
  expect(out.new18 && /\$655,000/.test(out.new18.text) && !/\$720,000/.test(out.new18.text), '(3) the panel shows his price: ' + JSON.stringify(out.new18));
  expect(!(await p.$('#cmpFsWait')), 'nothing waiting: no line to copy');
  // (4) not found, with Type it in
  out.nf17 = await rowOf(p, h17.id);
  expect(out.nf17 && out.nf17.fill === 'not_found' && !out.nf17.tick && /Not found: No current listing on Relab\./.test(out.nf17.text) && !/REINZ/.test(out.nf17.text) && out.nf17.tag === 'not_found', '(4) the not-found row: ' + JSON.stringify(out.nf17));
  expect(await p.textContent('#cmpFsTypeIn-' + h17.id) === 'Type it in', '(4) Type it in offered');
  expect(await side(p) === false, 'the panel at 390 px, arrived and not found: no sideways scroll (light)');
  await shot(p, 'arrived_390_light');
  // ticked and Use these: on the appraisal with the figures loaded
  await p.click(`[data-fs-row="${h14.id}"] label.choice .ct`);
  await p.click('#cmpFsUse'); await wait(p, 1500);
  out.useNote = await note(p, 'cmpSaleOpen');
  expect(/^Added 1 under "For sale now"/.test(out.useNote || ''), 'Use these on the loaded home: ' + out.useNote);
  d = await db(p);
  const c14 = d.appraisal_comps.find(c => c.appraisal_id === A1 && c.for_sale_id === h14.id);
  expect(c14 && c14.status === 'listed' && c14.price === 699000 && c14.method === 'Enquiries over' && c14.bedrooms === 3 && c14.listed_on === day(12) && c14.source === 'relab', 'on the appraisal with the loaded figures: ' + JSON.stringify(c14 && [c14.price, c14.method, c14.bedrooms, c14.source]));
  expect(H(d, 'RB 14 Type Street').status === 'for_sale', 'ticked: his now, on the list');
  // (4) Type it in: the hand form with the address and suburb in it
  await p.click('#cmpSaleOpen'); await wait(p, 900);
  await p.click('#cmpFsTypeIn-' + h17.id); await wait(p, 800);
  out.typeIn = [await p.inputValue('#cfsAddr'), await p.inputValue('#cfsSuburb')];
  expect(JSON.stringify(out.typeIn) === JSON.stringify(['RB 17 Gone Road', 'Rbvale']), '(4) Type it in fills the address and suburb: ' + JSON.stringify(out.typeIn));
  await p.selectOption('#cfsMethod', 'Asking price'); await p.fill('#cfsPrice', '580000'); await p.fill('#cfsListed', day(6));
  await p.click('#cfsSave'); await wait(p, 1200);
  d = await db(p);
  const c17 = d.appraisal_comps.find(c => c.appraisal_id === A1 && c.address === 'RB 17 Gone Road');
  expect(c17 && c17.for_sale_id === h17.id && H(d, 'RB 17 Gone Road').status === 'for_sale' && H(d, 'RB 17 Gone Road').price === 580000 && H(d, 'RB 17 Gone Road').fill_asked_at === null,
    '(4) typed in: on the appraisal, the same list row, his now: ' + JSON.stringify(c17 && [c17.for_sale_id === h17.id, H(d, 'RB 17 Gone Road').status]));

  // ── (5) a sent appraisal: refused plainly; its screen offers no panel ──
  const sent = await rpc(p, 'agent_for_sale_request', { p_appraisal: AS, p_addresses: ['RB 30 Never Road, Rbvale'] });
  expect(sent.error && sent.error.message === 'This appraisal isn\'t being prepared any more. Make an updated version to add homes', 'a sent appraisal refused: ' + JSON.stringify(sent.error));
  d = await db(p);
  expect(!(d.for_sale_homes || []).some(h => /Never Road/.test(h.address)), 'nothing filed for a sent appraisal');
  await p.goto(PB + 'appraisals/' + AS + '/comps'); await wait(p, 1500);
  expect(!(await p.$('#cmpSaleOpen')) && !(await p.$('#cmpFsAddrs')), 'a sent appraisal: no panel');

  // ── (6) a withdrawn home Tim marked himself, while its newer listing is open: no Back on the market ──
  await p.goto(PB + 'appraisals/for-sale'); await wait(p, 1200);
  await p.click('[data-fs-filter="withdrawn"]'); await wait(p, 900);
  await p.click('#fsOpen-' + H_WD_OLD); await wait(p, 700);
  out.heldTim = [await p.textContent('#fsWdLine'), await p.$('#fsNewerLine') ? await p.textContent('#fsNewerLine') : null, !!(await p.$('#fsBack'))];
  expect(out.heldTim[0] === 'You marked this home withdrawn. It is no longer offered on your appraisals.' && out.heldTim[1] === 'Its newer listing is on your list.' && out.heldTim[2] === false,
    '(6) Tim\'s own withdrawn, newer listing open: ' + JSON.stringify(out.heldTim));
  await p.click('#fsOpen-' + H_WD_OLD); await wait(p, 500);
  await p.click('[data-fs-filter="for_sale"]'); await wait(p, 800);
  await p.fill('#fsQ', 'Twice Road'); await p.click('#fsGo'); await wait(p, 800);
  await p.click('#fsOpen-' + H_WD_NEW); await wait(p, 600); await p.click('#fsWd'); await wait(p, 900);
  await p.click('[data-fs-filter="withdrawn"]'); await wait(p, 900);
  await p.click('#fsOpen-' + H_WD_OLD); await wait(p, 700);
  out.heldAfter = [await p.$('#fsNewerLine') !== null, !!(await p.$('#fsBack'))];
  expect(JSON.stringify(out.heldAfter) === JSON.stringify([false, true]), '(6) once the newer listing is closed, Back on the market is offered: ' + JSON.stringify(out.heldAfter));
  expect(await side(p) === false, 'the list page at 390 px: no sideways scroll');

  // ── dark mode at 390 px: the panel with a waiting and a not-found row, no sideways scroll ──
  await openPanel(p);
  await load(p, 'RB 19 Dark Road, Rbvale\nRB 20 Lost Road, Rbvale');
  d = await db(p);
  await rpc(p, 'agent_for_sale_fill', { p_id: H(d, 'RB 20 Lost Road').id, p_fields: { not_found: true, why: 'No current listing on Relab' }, p_source: 'relab' });
  const saved = await p.evaluate(() => localStorage.getItem('mockdb'));
  const Z = await mk('dark');
  await Z.p.goto(PB); await Z.p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', s); localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); }, [saved, TIM]);
  await openPanel(Z.p);
  out.dark = await Z.p.evaluate(() => [getComputedStyle(document.body).backgroundColor, getComputedStyle(document.querySelector('.cmp-fs-what .ct')).color, document.querySelectorAll('[data-fill="waiting"]').length, document.querySelectorAll('[data-fill="not_found"]').length]);
  expect(out.dark[0] !== 'rgb(255, 255, 255)' && out.dark[1] !== out.dark[0] && out.dark[2] === 1 && out.dark[3] === 1, 'dark: a waiting and a not-found row, readable: ' + JSON.stringify(out.dark));
  expect(await Z.p.textContent('#cmpFsLine') === LINE, 'dark: the line');
  await Z.p.click('#cmpFsPackFold summary'); await wait(Z.p, 300);
  expect(await Z.p.isVisible('#cmpFsPack'), 'the fold opens');
  expect(await side(Z.p) === false, 'the panel at 390 px: no sideways scroll (dark)');
  await shot(Z.p, 'panel_390_dark');
  await Z.ctx.close();

  // ── (7) never an address in a URL ──
  const dec = u => { try { return decodeURIComponent(u); } catch (_) { return u; } };
  const ADDR = /Type Street|Nosuburb|Open Road|Fix Road|Gone Road|Never Road|Twice Road|Dark Road|Lost Road|Many Road/i;
  const inUrl = urls.filter(u => ADDR.test(dec(u).replace(/\+/g, ' ')) && !/^blob:|^data:/.test(u));
  expect(!inUrl.length, 'an address in a URL: ' + JSON.stringify(inUrl.slice(0, 3)));
  const urlArgs = await p.evaluate(() => JSON.parse(localStorage.getItem('mockUrlArgs') || '[]'));
  out.urlArgs = urlArgs.length;
  expect(urlArgs.length > 5, 'the URL-carried arguments were logged: ' + urlArgs.length);
  expect(!urlArgs.some(x => ADDR.test(JSON.stringify(x.v))), 'an address in a URL-carried argument: ' + JSON.stringify(urlArgs.filter(x => ADDR.test(JSON.stringify(x.v))).slice(0, 3)));
  expect(!urlArgs.some(x => /^rpc:/.test(x.t)), 'an rpc called with its arguments in the URL: ' + JSON.stringify(urlArgs.filter(x => /^rpc:/.test(x.t)).slice(0, 3)));
  const calls = await p.evaluate(() => JSON.parse(localStorage.getItem('mockFsCalls') || '[]').filter(x => x.name === 'agent_for_sale_request').map(x => x.a.p_addresses));
  expect(calls.length >= 3 && JSON.stringify(calls[0]) === JSON.stringify(['RB 14 Type Street, Rbvale', 'RB 15 Nosuburb Street', 'RB 16 Open Road, Rbvale']), 'the addresses go in the call\'s body, blank lines left out: ' + JSON.stringify(calls[0]));

  await ctx.close(); await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
