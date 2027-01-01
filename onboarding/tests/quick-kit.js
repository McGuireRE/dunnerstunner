// What the quick listing's browser tests share (122): the built portal against the mock database, made-up homes, people and sales only, his usual fee
// (made up too) in his private settings, and a way through the pages that counts every tap. Not a test itself.
const K = require('./diary-kit.js'), path = require('path');
const DAY = 864e5, day = (n, now) => new Date((now || Date.now()) - n * DAY).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), iso = n => new Date(Date.now() - (n || 0) * DAY).toISOString();
const P = { NEW: '22 Trial Terrace, Rbvale', FILE: 'a1111111-1111-4111-8111-111111111111', LEAD: 'a2222222-2222-4222-8222-222222222222', SIGNED: 'a3333333-3333-4333-8333-333333333333' };
const sale = (id, address, ago, price, o) => Object.assign({ id, suburb: 'Rbvale', sold_on: day(ago), price, address, bedrooms: 3, bathrooms: 1, floor_m2: 110, land_m2: 600, property_type: 'house', days_to_sell: 20, source: 'reinz', source_ref: 'R-' + id, gathered_at: iso() }, o || {});
const SALES = [sale('S1', '5 Trial Terrace, Rbvale', 30, 615000), sale('S2', '9 Sample Street, Rbvale', 50, 640000), sale('S3', '31 Example Road, Rbvale', 70, 652000), sale('S4', '2 Unit Lane, Rbvale', 5, 420000, { property_type: 'unit', bedrooms: 1, floor_m2: 45, land_m2: null }), sale('S5', '8 Big Road, Rbvale', 12, 1450000, { bedrooms: 6, floor_m2: 320, land_m2: 2400 }),
  ...[1, 2, 3, 4, 5, 6].map(i => sale('T' + i, `${40 + i} Filler Street, Rbvale`, 100 + i, 600000 + i * 1000)), sale('H1', '22 Trial Terrace, Rbvale', 200, 500000), sale('O1', '1 Other Street, Rbhill', 9, 610000, { suburb: 'Rbhill' }), sale('X1', '4 Section Road, Rbvale', 8, 250000, { property_type: 'section', bedrooms: null })];
function seed() {
  const s = K.seed(), t = iso(3), prop = (id, address, stage, o) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage, stage_at: t, cycle_at: null, created_at: t, updated_at: t }, o || {}), who = (id, name) => ({ id, display_name: name, relationship: 'contact', status: 'active', created_at: t, updated_at: t });
  const C1 = 'c1111111-1111-4111-8111-111111111111', C2 = 'c2222222-2222-4222-8222-222222222222', L1 = 'd1111111-1111-4111-8111-111111111111';
  s.properties = [prop(P.FILE, '7 Sample Street, Rbvale', 'appraisal', { description: { pBed: '3', pFloor: '112', pLand: '610', pType: 'House' } }), prop(P.LEAD, '3 Trial Road, Rbvale', 'appraisal', { profile_only: true }), prop(P.SIGNED, '14 Sample Street, Rbvale', 'signed')];
  s.property_people = [{ id: 'PP1', property_id: P.FILE, legal_name: 'Sam Rbtest Sample', pref_name: 'Sammy', email: 'sam@example.com', phone: '', role: 'owner', position: 1, contact_id: null }];
  s.crm_contacts = [who(C1, 'Pat Rbtest Lead'), who(C2, 'Not An Owner')]; s.person_links = []; s.crm_communications = []; s.crm_communication_links = [];
  s.leads = [{ id: L1, kind: 'seller', status: 'open', property_id: P.LEAD, place: '3 Trial Road, Rbvale', contact_id: C1, created_at: t, updated_at: t }]; s.lead_people = [{ id: 'LP1', lead_id: L1, contact_id: C1, part: 'owner', created_at: t }];
  s.contact_property_links = [{ id: 'CP1', contact_id: C1, property_id: P.LEAD, role: 'owner', is_current: true, source: 'lead', created_at: t }];
  s.agreements = [{ id: 'AGS', ref: 'MRE-2026-1', property_id: P.SIGNED, address: '14 Sample Street, Rbvale', status: 'countersigned', agreement_version: 'v3.15-26102026', config: { appr: 'done', ask: '600000', aboveType: 'whole', pct: '1' }, answers: {}, legal: {}, created_at: t, updated_at: t },
    { id: 'AGE', ref: 'MRE-2026-2', property_id: P.FILE, address: '7 Sample Street, Rbvale', status: 'ended', agreement_version: 'v3.15-26102026', config: {}, answers: {}, legal: {}, created_at: iso(300), updated_at: t }];
  s.agreement_people = [{ id: 'AP1', agreement_id: 'AGS', position: 1, legal_name: 'Kim Rbtest Done', pref_name: '', email: 'kim@example.com', phone: '', signed_at: t }];
  s.signup_settings = [{ id: 1, usual: { aboveType: 'whole', pct: '1.11', min: '7777' }, kicker: {} }]; s.market_sales = SALES; s.suburb_groups = []; s.appraisal_comps = []; s.appraisal_media = []; s.appraisal_assets = []; s.appraisal_snapshots = []; s.storage_objects = {}; s.market_months = [];
  return s;
}
const COUNCIL = { [P.NEW.toLowerCase().replace(/[^a-z0-9]+/g, ' ')]: { status: 'ok', asked: P.NEW, matched: P.NEW, values: [{ key: 'land_area', label: 'Land area', field: 'pLand', value: 540, display: '540 m²', source: 'dcc_rates', source_name: 'Dunedin City Council' }, { key: 'capital_value', label: 'Council rating valuation', value: 590000, display: '$590,000', source: 'dcc_rates', source_name: 'Dunedin City Council' }], info: [], links: [], sources: [] } };
async function quick(b, errs, o) {
  o = o || {}; const k = await K.kit(b, errs, o), p = k.p; if (o.width) await p.setViewportSize({ width: o.width, height: 844 }); const Q = { k, p, taps: 0 };
  Q.expect = (c, m) => { if (!c) errs.push(`${o.tag || ''}${o.scheme || 'light'} ${o.width || 390}: ${m}`); };
  Q.begin = async (s, more) => { await k.signIn(s || seed()); await k.set(Object.assign({ councilResults: COUNCIL }, more || {})); };
  Q.tap = async s => { await p.locator(s).first().click(); Q.taps++; };
  Q.choose = v => Q.tap(`label:has(> input${v})`);
  Q.sign = async sel => { const c = p.locator(sel).first(); await c.evaluate(e => e.scrollIntoView({ block: 'center' })); const x = await c.boundingBox(); await p.mouse.move(x.x + 20, x.y + 40); await p.mouse.down(); await p.mouse.move(x.x + 120, x.y + 80, { steps: 5 }); await p.mouse.move(x.x + 160, x.y + 50, { steps: 4 }); await p.mouse.up(); };
  Q.look = async w => { Q.expect(!(await k.side()), 'sideways scroll: ' + w); const t = await p.evaluate(() => document.querySelector('#main').innerText); Q.expect(!/[\u2014\u2013]/.test(t), w + ': a dash: ' + (/.{20}[\u2014\u2013].{20}/.exec(t) || [''])[0]);
    if (process.env.SHOTS_DIR) { require('fs').mkdirSync(process.env.SHOTS_DIR, { recursive: true }); const hide = v => p.evaluate(v => ['#pNav', '#actions'].forEach(q => { const e = document.querySelector(q); if (e) e.style.visibility = v; }), v); await hide('hidden'); await p.screenshot({ path: path.join(process.env.SHOTS_DIR, `${w.replace(/\W+/g, '_')}_${o.scheme || 'light'}_${o.width || 390}.png`), fullPage: true }); await hide(''); } };
  Q.at = async (re, ms) => { try { await p.waitForFunction(s => new RegExp(s).test(location.pathname), re.source, { timeout: ms || 6000 }); } catch (_) { Q.expect(false, `not at ${re}: ${await k.where()} | ${(await k.text('#main')).slice(0, 200)}`); } };
  Q.db = k.db; Q.newest = async t => ((await k.db())[t] || []).slice(-1)[0];
  // from Home to the short appraisal, typing one owner's details
  Q.list = async (o2) => { o2 = o2 || {}; await k.go('', 900); Q.taps = 0; await Q.tap('#phList a'); await p.waitForSelector('#qlAddr'); await k.wait(300); await p.fill('#qlAddr', o2.address || P.NEW); await p.fill('#qlN0', o2.name || 'Alex Rbtest Sample'); if (o2.email !== '') await p.fill('#qlE0', o2.email || 'alex@example.com'); await Q.tap('#qlNext'); if (!o2.stay) { await Q.at(/\/appraisals\/[^/]+\/basic$/); await p.waitForSelector('#qaPage'); await p.waitForFunction(() => /Backed by|No recent/.test(document.querySelector('#qaN').textContent)); } };
  Q.range = async (a, z) => { await p.fill('#qaLow', a || '600000'); await p.fill('#qaHigh', z || '660000'); };
  Q.quote = async () => { if (await p.locator('#qtQuote').isVisible()) await Q.tap('#qtQuote'); };
  Q.table = async () => { await Q.quote(); if (await p.locator('#qtWarm:not([open]) > summary').count()) await Q.tap('#qtWarm > summary'); await Q.tap('.choice:has([data-an="titleOk"])'); for (const q of ['work', 'wt', 'meth', 'def']) await Q.choose(`[data-an="${q}"][value="no"]`); await require('./warm-kit.js').notSure(p); Q.taps += 5; };   // 133: one tap each for insulation, heating and windows
  Q.errText = () => p.evaluate(() => [...document.querySelectorAll('#main .err, .at-note, .btn-note')].map(e => e.textContent).filter(Boolean).join(' | '));
  return Q;
}
module.exports = { chromium: K.chromium, quick, seed, P, SALES, COUNCIL, day, iso, sale };
