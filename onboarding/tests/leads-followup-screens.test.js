// Leads follow-up (Tim, 7 Dec 2026): pictures of the small views for a by-eye check, at 390 x 844, light and dark, against the mock
// database with invented people only. They are written to /tmp/shots (or SHOTS_DIR). The test fails only on sideways scroll or a view
// that does not appear; what the pictures look like is for a person to check.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const OUT = process.env.SHOTS_DIR || '/tmp/shots'; const out = {}; const errs = [];
const now = new Date().toISOString(), AGENT = 'agent-test@example.com';
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
const seed = () => ({ properties: [prop('P1', '3 Example Road, Pine Hill, Dunedin', { stage: 'live' })], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], appraisal_views: [], record_shelf: [], crm_contacts: [], property_notes: [] });
const COUNCIL = (addr) => ({ status: 'ok', asked: addr, matched_address: addr, council: 'Dunedin City Council', valuation_ref: '12345/678',
  values: [{ key: 'title_ref', field: 'title_ref', label: 'Title reference', value: 'OT1A/100', display: 'OT1A/100', group: 'Title and land', source_name: 'LINZ', as_of_label: '1 Dec 2026', fetched_at: now, kind: 'title' },
    { key: 'land_area', field: 'pLand', label: 'Land area (m²)', value: 612.4, display: '612 m²', group: 'Title and land', source_name: 'Dunedin City Council', fetched_at: now, kind: 'land' },
    { key: 'capital_value', label: 'Capital value', value: 780000, display: '$780,000', group: 'Council rating valuation', source_name: 'Dunedin City Council', as_of_label: '1 Sep 2025', fetched_at: now, kind: 'valuation' }],
  sources: [], links: [], info: [], credits: ['Sample council data'] });
const wait = (p, ms) => p.waitForTimeout(ms || 700);
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  for (const scheme of ['light', 'dark']) {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(scheme + ' page: ' + e.message)); p.on('dialog', d => d.accept());
    const rpc = (name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]);
    const go = async (a, ms) => { await p.goto(PB + a); await wait(p, ms || 1000); };
    const snap = async name => {
      await p.addStyleTag({ content: '#pNav{display:none !important}' });
      const side = await p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
      expect(!side, `${scheme} ${name}: sideways scroll`);
      await p.screenshot({ path: path.join(OUT, `${name}-${scheme}.png`) });
    };
    const into = sel => p.evaluate(s => { const e = document.querySelector(s); if (e) e.scrollIntoView({ block: 'center' }); }, sel).then(() => wait(p, 300));
    const councilKeys = {}; ['14 Accept Road, Kenmure, Dunedin', '16 Accept Road, Kenmure, Dunedin'].forEach(a => { councilKeys[a.toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim()] = COUNCIL(a); });
    await p.goto(PB);
    await p.evaluate(([s, ag, cr]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', JSON.stringify(cr)); }, [seed(), AGENT, councilKeys]);
    await go('leads');
    // 1. the file-lead card
    const lf = (await rpc('agent_lead_create', { p: { kind: 'seller', address: '3 Example Road, Pine Hill, Dunedin', notes: 'Spotted on a sign', name: 'Owner One', phone: '021 555 0100' } })).data;
    await go('leads/' + lf.id, 1500); expect(!!(await p.$('#ldFileCard')), 'file-lead card missing'); await into('#ldFileCard'); await snap('1-file-lead-card');
    // 2. "Their name" for a nameless person at a First visit
    const rq = (await rpc('agent_lead_create', { p: { kind: 'seller', address: '60 Nameless Street, Kenmure, Dunedin', phone: '021 555 0199' } })).data;
    await go('leads/' + rq.id, 1500); await p.click('[data-ldstart="fv"]'); await wait(p, 200); await p.click('#ldStartGo'); await wait(p, 2500);
    await p.click('[data-fvsec="who"]'); await wait(p, 1500); await p.click(`[data-fvlead="${rq.person.contact_id}"]`); await wait(p, 400);
    expect(await p.isVisible('.fv-leadname'), '"Their name" box missing'); await into('.fv-leadname'); await snap('2-their-name-box');
    // 3. "It's a different property" on quick capture
    await go('leads/new', 1500);
    await p.evaluate(() => { const d = window.__mockDB, t = new Date().toISOString(); d.properties.push({ id: 'PW', address: '5 Weak Road, Kenmure, Dunedin', ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', created_at: t, updated_at: t }); localStorage.setItem('mockdb', JSON.stringify(d)); });
    await p.fill('#ldPlace', '5 Weak Rd, Kenmure, Dunedin'); await p.fill('#ldNotes', 'Words typed on a weak signal'); await p.click('#ldSave'); await wait(p, 1500);
    expect(await p.isVisible('#ldRefDiff'), '"It\'s a different property" missing'); await into('#ldRefDiffRow'); await snap('3-different-property-row');
    // 4. the "screenshot kept" view
    await go('leads/new', 1500); await p.fill('#ldPlace', '3 Example Road, Pine Hill, Dunedin'); await p.dispatchEvent('#ldPlace', 'input'); await wait(p, 300);
    const pk = await p.$('[data-ld-prop="P1"]'); if (pk) await pk.click(); await wait(p, 200);
    await p.setInputFiles('#ldShot', { name: 'post.png', mimeType: 'image/png', buffer: png }); await p.click('#ldSave'); await wait(p, 2200);
    expect(!!(await p.$('#ldShotKept')), 'screenshot kept view missing'); await into('#ldShotKept'); await snap('4-screenshot-kept');
    // 5. "They've given me this now" on a found avenue
    const g = (await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Given later', name: 'Given Later', email: 'given.later@example.com', email_got: 'found', email_where: 'Facebook' } })).data;
    await go('people/' + g.person.contact_id, 1500); expect(!!(await p.$('[data-mgiven]')), '"They\'ve given me this now" missing'); await into('[data-mgiven]'); await snap('5-given-me-this-now');
    // 6. the council Accept bar on a lead; the public records card
    const ra = (await rpc('agent_lead_create', { p: { kind: 'seller', address: '14 Accept Road, Kenmure, Dunedin' } })).data;
    await go('leads/' + ra.id, 2200); expect(!!(await p.$('#pfAccept')), 'Accept bar missing on the lead'); await into('#ldProfile'); await snap('6-council-accept-lead');
    await p.click('#ldCouncilFold summary'); await wait(p, 400); await into('#ldCouncil [data-cr-card]'); await snap('8-public-records-card');
    // 7. the same on a property file (a lead that has become a file: here a plain property with council values waiting)
    const rb = (await rpc('agent_lead_create', { p: { kind: 'seller', address: '16 Accept Road, Kenmure, Dunedin' } })).data;
    await go('leads/' + rb.id, 2200);   // the lookup records the values beside, then the property becomes a file
    await p.evaluate(pid => { const d = window.__mockDB; const q = d.properties.find(x => x.id === pid); q.profile_only = false; localStorage.setItem('mockdb', JSON.stringify(d)); }, rb.property_id);
    await go('properties/' + rb.property_id, 2500); await p.evaluate(() => { const e = document.querySelector('#pfProfile'); if (e) { const f = e.closest('details'); if (f) f.open = true; } });
    expect(!!(await p.$('#pfAccept')), 'Accept bar missing on the property file'); await into('#pfProfile'); await snap('7-council-accept-file');
    await ctx.close();
  }
  await b.close();
  if (errs.length) { console.log(JSON.stringify({ errs }, null, 1)); process.exit(1); }
  console.log(JSON.stringify({ pictures: OUT, errs }, null, 1));
})();
