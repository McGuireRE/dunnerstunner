// The Dunedin market figures have fallen behind (Part 4 of the appraisals bundle, 24 December 2026), against the mock database, with made-up
// figures only: one line on Home, Needs you, once the newest Dunedin month ended more than six weeks ago in New Zealand, linking to Market
// figures; no line on the 42nd day, when a newer month is loaded, for another area's months, or when none is stored; and a newer gathering
// filed by agent_market_import (as the Saturday run does) replaces a revised month and clears the line. 390 px, light and dark.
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
  suburb_groups: [], market_months: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [], contact_messages: [], appraisal_reports: [], market_sales: [], sale_corrections: [], property_notes: [], storage_alerts: [] });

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
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `market_behind_${n}.png`), fullPage: true });
  const shotEl = async (p, sel, n) => { const el = await p.$(sel); if (el) await el.screenshot({ path: path.join(__dirname, 'out', `market_behind_${n}.png`) }); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = (p, fn) => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const cmpOf = async (p, id) => (await db(p)).appraisal_comps.find(c => c.id === id);
  const needs = p => p.evaluate(() => Array.from(document.querySelectorAll('#pNeeds li')).map(li => li.innerText.replace(/\s+/g, ' ').trim()).filter(t => /market figures/i.test(t)));
  const month = (m, area, x) => Object.assign({ id: 'MM-' + area + m, area, month: m + '-01', median: 640000, lower_quartile: null, upper_quartile: null, sales: 170, days_to_sell: 34, bands: [], source_url: null, gathered_at: '2026-12-16T00:00:00Z', created_at: now, updated_at: now }, x || {});
  const at = async (p, iso, months) => { await p.clock.setFixedTime(new Date(iso)); const s = SEED(); s.market_months = months; await signIn(p, TIM, s); await p.goto(PB); await wait(p, 1500); return needs(p); };
  const NOV = [month('2026-10', 'Dunedin'), month('2026-11', 'Dunedin')];
  for (const [w, scheme] of [[390, 'light'], [390, 'dark']]) {
    const X = await mk(w, scheme), p = X.p;
    if (scheme === 'light') {
      expect(!(await at(p, '2026-12-24T00:00:00+13:00', NOV)).length, 'on 24 December with November loaded: no line');
      expect(!(await at(p, '2027-01-11T23:30:00+13:00', NOV)).length, 'the 42nd day after the end of November, late in the evening in New Zealand: no line');
      expect(!(await at(p, '2027-01-12T09:00:00+13:00', NOV.concat([month('2026-12', 'Dunedin')]))).length, 'December loaded: no line');
      expect(!(await at(p, '2027-01-12T09:00:00+13:00', [])).length && !(await at(p, '2027-01-12T09:00:00+13:00', [month('2025-01', 'Rbvale')])).length, 'no Dunedin month stored: no line');
      expect((await at(p, '2027-01-12T09:00:00+13:00', NOV.concat([month('2026-12', 'Rbvale')]))).length === 1, 'a newer month of another area doesn\'t hide it');
    }
    const L = await at(p, '2027-01-12T00:30:00+13:00', NOV); out['line_' + scheme] = L;
    expect(L.length === 1 && /The Dunedin market figures stop at November 2026/.test(L[0]) && /Market figures/.test(L[0]), 'the 43rd day: one line: ' + JSON.stringify(L));
    expect(!(await side(p)), 'Needs you: no sideways scroll (' + scheme + ')'); await shot(p, 'needs_390_' + scheme);
    if (scheme === 'dark') { await X.ctx.close(); continue; }
    await p.evaluate(() => { const li = Array.from(document.querySelectorAll('#pNeeds li')).find(x => /market figures stop/.test(x.innerText)); li.querySelector('[data-need]').click(); }); await wait(p, 1500);
    out.url = await p.evaluate(() => location.pathname); expect(/appraisals\/market$/.test(out.url) && await p.$('#mktPage'), 'it opens Market figures: ' + out.url);
    // as the run files them: November revised, December new
    const r = await p.evaluate(() => window.supabase.createClient().rpc('agent_market_import', { p_pack: { format: 'mre.market/1', gathered_at: '2027-01-16T01:00:00Z', months: [{ area: 'Dunedin', month: '2026-11', median: 641500, sales: 175, days_to_sell: 35 }, { area: 'Dunedin', month: '2026-12', median: 650000, sales: 120, days_to_sell: 33 }] } }));
    const D = await db(p), nov = D.market_months.filter(m => m.area === 'Dunedin' && m.month === '2026-11-01'); out.imp = r.data;
    expect(r.data && r.data.months_added === 1 && r.data.months_updated === 1 && nov.length === 1 && nov[0].median === 641500 && nov[0].sales === 175, 'a newer gathering replaces the revised month, one row a month: ' + JSON.stringify([r.data, nov]));
    await p.goto(PB); await wait(p, 1500); expect(!(await needs(p)).length, 'and the line is gone');
    await X.ctx.close();
  }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 2));
})().catch(e => { console.log(JSON.stringify({ crash: String(e && e.stack || e), errs: ['crash: ' + e] }, null, 2)); process.exit(1); });
