// 061 Several leads, one contact: pictures of the new views for a by-eye check, at 390 x 844, light and dark, against the mock database
// with invented people only. Written to /tmp/shots3 (or SHOTS_DIR). The test fails only on sideways scroll or a view that does not
// appear; what the pictures look like is for a person to check against Tim's approved pictures (/home/claude/mock/shots).
const plus = require('./add-kit.js');
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const OUT = process.env.SHOTS_DIR || '/tmp/shots3'; const out = {}; const errs = [];
const now = new Date().toISOString(), AGENT = 'agent-test@example.com';
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
const seed = () => ({ properties: [prop('P1', '3 Example Road, Pine Hill, Dunedin', { stage: 'live' })], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [],
  prelistings: [], property_offers: [], appraisal_views: [], record_shelf: [], property_notes: [],
  crm_contacts: [{ id: 'DD', kind: 'person', display_name: 'Dora Double', legal_name: 'Dora Double', status: 'active', marketing_consent: 'unknown', aml_status: 'none', created_at: '2026-11-01T00:00:00Z', updated_at: now }],
  crm_contact_methods: [{ id: 'DDM', contact_id: 'DD', kind: 'mobile', value: '021 555 0199', value_norm: '0215550199', is_primary: true, source: 'tim', created_at: '2026-11-01T00:00:00Z' }] });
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
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push(scheme + ' page: ' + e.message)); p.on('dialog', d => d.accept());
    const rpc = async (name, args) => { const r = await p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]); if (r.err) errs.push(scheme + ' ' + name + ': ' + r.err); return r.data || {}; };
    const go = async (a, ms) => { await p.goto(PB + a); await wait(p, ms || 1200); };
    // a picture of the view (from the top, or from the element down) after checking it is there and fits
    const snap = async (name, sel) => {
      await p.addStyleTag({ content: '#pNav{display:none !important}' });
      if (!(await p.$(sel))) { errs.push(`${scheme} ${name}: ${sel} is missing`); return; }
      const side = await p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
      expect(!side, `${scheme} ${name}: sideways scroll`);
      await p.evaluate(s => { const e = document.querySelector(s); window.scrollTo(0, Math.max(0, e.getBoundingClientRect().top + window.scrollY - 130)); }, sel); await wait(p, 200);
      await p.screenshot({ path: path.join(OUT, `${name}-${scheme}.png`) });
    };
    await p.goto(PB);
    await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', '{}'); }, [seed(), AGENT]);
    await go('leads');
    const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
    // Mary: three goals; Ana: connected, a sell and a buy; Olive with Ned and Dev on one goal; Owen alone; Dora's capture in doubt
    const m1 = await rpc('agent_lead_create', { p: { kind: 'seller', address: '12 Sample Road, Brighton, Dunedin', name: 'Mary Sample', phone: '021 555 0101' } }); const mary = m1.person.contact_id;
    await rpc('agent_lead_step', { p_id: m1.id, p: { title: 'Call Mary about number 12', due_on: today } });
    await rpc('agent_lead_touch', { p_id: m1.id, p: { channel: 'call', summary: 'Left a message' } });
    await rpc('agent_lead_create', { p: { kind: 'seller', address: '14 Sample Road, Brighton, Dunedin', contact_id: mary } });
    const m3 = await rpc('agent_lead_create', { p: { kind: 'seller', place: 'A third place, address to find', contact_id: mary } });
    await rpc('agent_lead_step', { p_id: m3.id, p: { title: 'Find the address', due_on: '2026-12-31' } });
    await rpc('agent_contact_owns', { p_contact: mary, p: { address: '30 Rental Street, Mosgiel, Dunedin' } });
    const a1 = await rpc('agent_lead_create', { p: { kind: 'seller', address: '8 Invented Street, Mosgiel, Dunedin', name: 'Ana Sample' } }); const ana = a1.person.contact_id;
    const a2 = await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Mosgiel, 3 bedrooms or more', contact_id: ana } });
    await rpc('agent_lead_step', { p_id: a2.id, p: { title: 'Send her new listings', due_on: '2026-12-31' } });
    await rpc('agent_person_connect', { p_contact: ana });
    const o1 = await rpc('agent_lead_create', { p: { kind: 'seller', address: '20 and 22 Made-up Lane, Kenmure, Dunedin', name: 'Olive Owner' } });
    await rpc('agent_lead_people_set', { p_id: o1.id, p_contact: o1.person.contact_id, p: { part: 'co_owner' } });
    await rpc('agent_lead_people_add', { p_id: o1.id, p: { name: 'Ned Neighbour', part: 'neighbour' } });
    const dv = await rpc('agent_lead_people_add', { p_id: o1.id, p: { name: 'Dev Builder', part: 'developer' } });
    await rpc('agent_person_connect', { p_contact: dv.contact_id });
    await rpc('agent_lead_step', { p_id: o1.id, p: { title: 'Meet all three', due_on: '2026-12-15' } });
    await rpc('agent_lead_create', { p: { kind: 'seller', address: '3 Solo Street, Kenmure, Dunedin', name: 'Owen Solo' } });
    const dd = await rpc('agent_lead_create', { p: { kind: 'seller', place: 'Behind Ross Creek', name: 'Dora Double', phone: '0215550199' } });
    const gone = await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Roslyn', name: 'Gina Gone' } });
    await rpc('agent_lead_close', { p_id: gone.id, p_reason: 'other', p_note: '' }); await rpc('agent_person_archive', { p_contact: gone.person.contact_id });

    await go('leads'); await snap('1-leads-list', '#ldRows');
    await go('people/' + mary); await snap('2-person-goals', '#ppPage');
    await plus(p, '#ppAddGoal'); await wait(p, 300); await snap('3-add-a-goal', '#ppGoals');
    await go('leads/' + o1.id, 1500); await snap('4-working-together', '#ldGoalPeople');
    await plus(p, '#ldGpAdd'); await wait(p, 300); await snap('4b-add-someone', '#ldGpAdd');
    await go('leads/' + dd.id, 1500); await snap('5-same-person', '.ld-doubt');
    await go('', 1500); await snap('5b-home-same-person', '#pNeeds');
    // (review) a goal's own wants, a shared goal "1 of 3 connected", and a record joined to another person
    await rpc('agent_lead_want', { p_id: a2.id, p: { price_max: '650000', suburbs: ['Mosgiel'], bedrooms_min: '3', note: 'Garage' } });
    await go('leads/' + a2.id, 1500); await snap('7-goal-wants', '#ldSeen'); await p.click('#ldSeenFold summary'); await wait(p, 300); await snap('7c-goal-wants-edit', '#ldWantH');
    await go('leads', 1200); await snap('7b-leads-connected-count', `#ldRows li[data-lead="${o1.id}"]`);
    const lk = (await rpc('agent_lead_get', { p_id: dd.id })).doubts[0].link_id; await rpc('agent_person_link_resolve', { p_link: lk, p_same: true });
    await go('people/' + dd.person.contact_id); await snap('8-joined-record', '#ppJoined');
    // (Tim, 8 Dec 2026) Home's Look up row: the Sales library a tap away; Needs you and the seven Start pills as they were
    await go('', 1500); await p.click('[data-phtile="start"]'); await snap('9-home-look-up', '#pStart');
    expect((await p.$$('#pStart .p-step')).length === 7 && !!(await p.$('#pNeeds .needs, #pNeeds .card')), `${scheme} Home: Needs you and the seven Start rows are there`);
    await p.click('[data-phtile="look"]');
    await p.click('#pLookUp [data-look="sales"] a'); await wait(p, 1500);
    expect((await p.evaluate(() => location.pathname)) === '/portal/appraisals/sales', `${scheme} Look up: Sales library opens the Sales library`);
    await go('people/' + ana); await p.click('#ppArchive summary'); await wait(p, 300); await snap('6-archive-fold', '#ppArchive');
    await go('people'); await p.click('#pArchived summary').catch(() => null); await wait(p, 300); await snap('6b-people-archived', '#pArchived');
    await ctx.close();
  }
  await b.close();
  out.dir = OUT;
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { errs.push('crashed: ' + e.stack); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(0); });
