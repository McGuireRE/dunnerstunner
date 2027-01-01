// The For-sale list (067) after the sixth review (17 December 2026), against the mock database with invented homes only (every street
// marked RB). In the browser at 390 px, light and dark:
//   (4) a fill whose listing date is over 12 months ago is refused in plain words, nothing changed (an old listing never filed as current).
//   (6) a fill with only an agency, only a method, or only a listing number is not a reading: "Nothing was read for it: mark it not found
//       instead", nothing changed; one number with them is enough.
//   (5) an address typed again that is offered with no figure at all (words only) is asked for again (waiting), never "already here with
//       its details".
//   (7) "Remove" only while the appraisal is being prepared: refused on a presented appraisal in the same words as typing, and the
//       presented panel shows no Remove button; a draft's waiting row still has it.
//   (8) the panel's words for a typed address Claude couldn't load: "Not found: why" for a not-found reason ("No current listing on
//       Relab"), "Couldn't load: why" for any other ("Relab's page has changed"), "Not found on Relab." with none; the tag the same.
// Screenshots: tests/out/for_sale_fix6_*.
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
const A1 = id(1, 1), A2 = id(2, 1), AP = id(3, 1), AR = id(4, 1), P1 = id(1, 2);
const TIM = 'agent-test@example.com';
const HOME1 = 'RB 4 Sale Road, Rbvale';
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Robin, thank you for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: { reinz: true }, market: false };
const view = (vid, status) => ({ id: vid, property_id: P1, title: 'x', address: HOME1, prepared_for: 'Robin', prepared_on: day(0), status, created_by: TIM, created_at: now, updated_at: now, setup: SETUP, kind: 'standard', private_notes: '', fields: {}, sections: [] });
const SEED = () => ({
  properties: [{ id: P1, address: HOME1, title_ref: null, legal_description: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, cycle_at: null, created_at: now, updated_at: now }],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [view(A1, 'draft'), view(A2, 'draft'), view(AP, 'presented'), view(AR, 'ready')],
  appraisal_comps: [], appraisal_media: [], storage_objects: {}, for_sale_homes: [],
  site_profile: [{ id: true, name: 'RB Tim', licence: 'RB licence line', phone: '027 000 1111', email: 'rb-tim@example.com', photo_path: null, about: {}, channels: [{ key: 'call', on: true }, { key: 'text', on: true }], updated_at: now }],
  suburb_groups: [], market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], appraisal_reports: [], tim_reviews: [], ai_calls: [], contact_messages: [], market_sales: [] });

(async () => {
  const b = await chromium.launch();
  const mk = async scheme => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 900 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(10000);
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
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 600);
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `for_sale_fix6_${n}.png`), fullPage: true });
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const note = (p, i) => p.evaluate(x => { const n = document.getElementById('bn-' + x); return n && !n.hidden ? n.textContent + '|' + n.dataset.kind : null; }, i);
  const rpc = (p, name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const H = (d, address) => (d.for_sale_homes || []).find(h => h.address === address);
  const rowOf = (p, hid) => p.evaluate(i => { const e = document.querySelector(`[data-fs-row="${i}"]`); return e ? { fill: e.dataset.fill || null, text: e.textContent.replace(/\s+/g, ' ').trim(), tick: !!e.querySelector('[data-fs-tick]'),
    ticked: !!(e.querySelector('[data-fs-tick]') || {}).checked, rm: !!e.querySelector('[data-fs-remove]') } : null; }, hid);
  const openPanel = async (p, aid) => { await p.goto(PB + 'appraisals/' + aid + '/comps'); await wait(p, 1500); await p.click('#cmpSaleOpen'); await wait(p, 900); };
  const load = async (p, text) => { await p.fill('#cmpFsAddrs', text); await p.click('#cmpFsLoad'); await wait(p, 1200); };

  const setDb = async (p, fn) => { await p.evaluate(f => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', f))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn); };
  const tagOf = (p, hid) => p.evaluate(i => { const e = document.querySelector(`[data-fs-row="${i}"] .fs-tag`); return e ? e.textContent + '|' + e.dataset.tag : null; }, hid);

  const { ctx, p } = await mk('light');
  await p.goto(PB);
  await p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); }, [SEED(), TIM]);
  await openPanel(p, A1);
  await load(p, 'RB 51 Old Road, Rbvale\nRB 52 Bare Road, Rbvale\nRB 53 Words Road, Rbvale\nRB 54 Unread Road, Rbvale\nRB 55 Nolisting Road, Rbvale\nRB 56 Plain Road, Rbvale\nRB 57 Shown Road, Rbvale');
  let d = await db(p);
  const [h51, h52, h53, h54, h55, h56, h57] = ['RB 51 Old Road', 'RB 52 Bare Road', 'RB 53 Words Road', 'RB 54 Unread Road', 'RB 55 Nolisting Road', 'RB 56 Plain Road', 'RB 57 Shown Road'].map(a => H(d, a));
  expect([h51, h52, h53, h54, h55, h56, h57].every(h => h && h.fill_asked_at), 'seven waiting');

  // ── (4) a listing over 12 months old: refused, nothing changed ──
  let before = JSON.stringify(H(d, 'RB 51 Old Road'));
  const old = await rpc(p, 'agent_for_sale_fill', { p_id: h51.id, p_fields: { price: 600000, listed_on: day(400) }, p_source: 'relab' });
  out.old = old.error && old.error.message;
  expect(out.old === 'The date listed is over 12 months ago, so it isn\'t a current listing: mark it not found instead', '(4) refused: ' + JSON.stringify(old));
  expect(JSON.stringify(H(await db(p), 'RB 51 Old Road')) === before, '(4) nothing changed');
  const recent = await rpc(p, 'agent_for_sale_fill', { p_id: h51.id, p_fields: { price: 600000, listed_on: day(300) }, p_source: 'relab' });
  expect(!recent.error && H(await db(p), 'RB 51 Old Road').listed_on === day(300), '(4) inside 12 months: filed: ' + JSON.stringify(recent.error));

  // ── (6) words alone: not a reading ──
  before = JSON.stringify(H(await db(p), 'RB 52 Bare Road'));
  const words = [];
  for (const f of [{ agency: 'RB Realty Ltd' }, { method: 'Enquiries over' }, { listing_id: 'RBL-61' }, { method: 'Auction', agency: 'RB Realty Ltd', ad_text: 'RB words.', source_url: 'https://app.relab.ai/info/rb' }]) {
    const r = await rpc(p, 'agent_for_sale_fill', { p_id: h52.id, p_fields: f, p_source: 'relab' }); words.push(r.error && r.error.message); }
  out.words = words;
  expect(words.every(w => w === 'Nothing was read for it: mark it not found instead'), '(6) refused: ' + JSON.stringify(words));
  expect(JSON.stringify(H(await db(p), 'RB 52 Bare Road')) === before, '(6) nothing changed');
  const oneNum = await rpc(p, 'agent_for_sale_fill', { p_id: h52.id, p_fields: { method: 'Auction', agency: 'RB Realty Ltd', land_m2: 650 }, p_source: 'relab' });
  expect(!oneNum.error && H(await db(p), 'RB 52 Bare Road').land_m2 === 650, '(6) one number is enough: ' + JSON.stringify(oneNum.error));

  // ── (5) offered with words only (as a fill before this fix could leave it): typed again, asked again ──
  await setDb(p, `const h = d.for_sale_homes.find(x => x.address === 'RB 53 Words Road'); h.fill_asked_at = null; h.method = 'Auction'; h.agency = 'RB Realty Ltd';
    h.field_sources = Object.assign({}, h.field_sources, { fill: { source: 'relab', at: new Date().toISOString(), not_found: false } });`);
  await openPanel(p, A1);
  await load(p, 'RB 53 Words Road, Rbvale');
  out.again = await note(p, 'cmpFsLoad');
  expect(out.again && !/already here/.test(out.again) && /1 waiting for Claude/.test(out.again), '(5) said: ' + out.again);
  out.r53 = await rowOf(p, h53.id);
  expect(out.r53 && out.r53.fill === 'waiting' && !out.r53.tick, '(5) waiting again: ' + JSON.stringify(out.r53));
  expect(!!H(await db(p), 'RB 53 Words Road').fill_asked_at, '(5) asked again in the data');

  // ── (8) the panel's words ──
  await rpc(p, 'agent_for_sale_fill', { p_id: h54.id, p_fields: { not_found: true, why: 'Relab\'s page has changed' }, p_source: 'relab' });
  await rpc(p, 'agent_for_sale_fill', { p_id: h55.id, p_fields: { not_found: true, why: 'No current listing on Relab' }, p_source: 'relab' });
  await rpc(p, 'agent_for_sale_fill', { p_id: h56.id, p_fields: { not_found: true }, p_source: 'relab' });
  await openPanel(p, A1);
  out.r54 = await rowOf(p, h54.id); out.r55 = await rowOf(p, h55.id); out.r56 = await rowOf(p, h56.id);
  out.t54 = await tagOf(p, h54.id); out.t55 = await tagOf(p, h55.id);
  expect(out.r54 && /Couldn't load: Relab's page has changed\./.test(out.r54.text) && !/Not found/.test(out.r54.text) && out.r54.rm, '(8) couldn\'t load: ' + JSON.stringify(out.r54));
  expect(out.t54 === 'Couldn\'t load|not_found', '(8) its tag: ' + out.t54);
  expect(out.r55 && /Not found: No current listing on Relab\./.test(out.r55.text) && !/Couldn't load/.test(out.r55.text) && out.t55 === 'Not found|not_found', '(8) not found with why: ' + JSON.stringify([out.r55, out.t55]));
  expect(out.r56 && /Not found on Relab\./.test(out.r56.text) && !/Not found: Not found/.test(out.r56.text), '(8) not found, no why: ' + JSON.stringify(out.r56));
  expect(await side(p) === false, '(8) the panel at 390 px: no sideways scroll (light)');
  await shot(p, 'panel_390_light');

  // ── (7) Remove only while being prepared ──
  out.r57 = await rowOf(p, h57.id);
  expect(out.r57 && out.r57.rm, '(7) a draft\'s waiting row has Remove');
  await setDb(p, `d.for_sale_homes.filter(x => /RB 5[47] /.test(x.address)).forEach(h => { h.offered_for = '${AP}'; });`);
  await p.goto(PB); await wait(p, 600);
  before = JSON.stringify(H(await db(p), 'RB 57 Shown Road'));
  const rmOff = await rpc(p, 'agent_for_sale_remove', { p_appraisal: AP, p_id: h57.id });
  out.rmOff = rmOff.error && rmOff.error.message;
  expect(out.rmOff === 'This appraisal isn\'t being prepared any more. Make an updated version to change its homes', '(7) refused in its own words (to change its homes): ' + JSON.stringify(rmOff));
  expect(JSON.stringify(H(await db(p), 'RB 57 Shown Road')) === before, '(7) nothing changed');
  await openPanel(p, AP);
  out.ap57 = await rowOf(p, h57.id); out.ap54 = await rowOf(p, h54.id);
  expect(out.ap57 && out.ap57.fill === 'waiting' && !out.ap57.rm && out.ap54 && out.ap54.fill === 'not_found' && !out.ap54.rm, '(7) presented: no Remove: ' + JSON.stringify([out.ap57, out.ap54]));
  expect(await p.evaluate(() => document.querySelectorAll('[data-fs-remove]').length) === 0, '(7) presented: no Remove anywhere');
  expect(await side(p) === false, '(7) presented panel at 390 px: no sideways scroll');

  // ── dark mode at 390 px ──
  const saved = await p.evaluate(() => localStorage.getItem('mockdb'));
  const Z = await mk('dark');
  await Z.p.goto(PB); await Z.p.evaluate(([s, tim]) => { localStorage.clear(); localStorage.setItem('mockdb', s); localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: tim } })); }, [saved, TIM]);
  await openPanel(Z.p, A1);
  out.dark = await Z.p.evaluate(() => [getComputedStyle(document.body).backgroundColor, document.querySelectorAll('[data-fill="not_found"]').length]);
  expect(out.dark[0] !== 'rgb(255, 255, 255)' && out.dark[1] === 2, 'dark: the not-found rows: ' + JSON.stringify(out.dark));
  expect(await side(Z.p) === false, 'the panel at 390 px: no sideways scroll (dark)');
  await shot(Z.p, 'panel_390_dark');
  await openPanel(Z.p, AP);
  expect(await side(Z.p) === false && await Z.p.evaluate(() => document.querySelectorAll('[data-fs-remove]').length) === 0, 'presented, dark: no Remove, no sideways scroll');
  await shot(Z.p, 'presented_390_dark');
  await Z.ctx.close();

  await ctx.close(); await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash'] })); process.exit(1); });
