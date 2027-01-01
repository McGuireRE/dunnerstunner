// 097: the check for doubles (DATA-CARE-PLAN.md, Part 4; the drawing's pictures 4 to 7), against the mock database, with invented sample data
// only. Covers: one line on Home and none when there is nothing; the list with the reason for each; two side by side, with neither side
// chosen for him; what moves, what stays and the emails, before he taps; Join them for a person, a home and a goal; Not the same, and putting
// it back; when only one side may be kept, and when neither may go; something changed since he looked; no signal; the joined record, file and
// goal afterwards; letters and "do not contact" going with the one kept (103); a client reaching none of it; and no sideways scroll at 390 px, light and dark.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), SHOTS = process.env.DC_SHOTS;
const read = (...f) => fs.readFileSync(path.join(...f), 'utf8');
const bundle = read(__dirname, '..', 'portal.js'), shell = read(ROOT, 'portal', 'index.html'), cat = read(ROOT, 'catalogue.js'), mock = read(__dirname, 'mock.js');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', AGENT = 'agent-test@example.com';
const errs = []; let checks = 0; const expect = (c, m) => { checks++; if (!c) errs.push(m); };
const now = new Date().toISOString(), ago = d => new Date(Date.now() - d * 864e5).toISOString();
const photo = i => ({ id: 'F' + i, property_id: 'H1', kind: 'Photo', name: i + '.jpg', path: `properties/H1/photos/F${i}`, bucket: 'property-files', source: 'uploaded', folder: 'photos', created_by: AGENT, created_at: ago(2), updated_at: ago(2), shared_at: null, archived_at: null, title: null, mime_type: 'image/jpeg' });
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: ago(9), updated_at: now, profile_only: false }, extra || {});
const person = (id, name, extra) => Object.assign({ id, kind: 'person', display_name: name, legal_name: '', first_name: '', last_name: '', preferred_name: '', status: 'active', relationship: 'contact', custom: {}, created_at: ago(9), updated_at: ago(9) }, extra || {});
const way = (id, contact_id, kind, value) => ({ id, contact_id, kind, value, value_norm: kind === 'email' ? value.toLowerCase() : value.replace(/\D/g, ''), is_primary: true, created_at: ago(9) });
const goal = (id, contact_id, property_id, place, extra) => Object.assign({ id, kind: 'seller', status: 'open', place, property_id, contact_id, came_from: '', link: '', told_by: '', said: '', notes: '', closed_note: '', created_at: ago(9), updated_at: ago(9), created_by: AGENT }, extra || {});
const seed = extra => Object.assign({
  properties: [prop('H1', '14 Sample Street'), prop('H2', '14 Sample Street, Sampleton'), prop('H3', '9 Example Road, Sampleton', { profile_only: true })],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], prelistings: [], property_forms: [], property_offers: [], property_inspections: [],
  property_documents: Array.from({ length: 27 }, (_, i) => photo(i + 1)), property_document_events: Array.from({ length: 27 }, (_, i) => ({ id: i + 1, property_id: 'H1', document_id: 'F' + (i + 1), actor: AGENT, kind: 'added', at: ago(2), detail: {} })), first_visits: [], first_visit_people: [], property_rooms: [], appraisal_views: [], appraisal_snapshots: [], property_events: [],
  crm_contacts: [person('C1', 'Sam', { notes: 'Rang about the garden' }), person('C2', 'Sam Sample'), person('C3', 'Pat Example', { relationship: 'lead' }), person('C4', 'Alex Third', { relationship: 'lead' })],
  crm_contact_methods: [way('W1', 'C1', 'mobile', '021 000 000'), way('W2', 'C2', 'mobile', '021 000 000'), way('W3', 'C2', 'email', 'sam@example.com'), way('W4', 'C3', 'mobile', '021 000 001')],
  crm_property_links: [{ id: 'L1', contact_id: 'C2', property_id: 'H1', role: 'owner', is_current: true, source: 'agent', created_at: ago(9) }], person_links: [], crm_relationships: [],
  leads: [goal('G1', 'C4', 'H1', '14 Sample Street'), goal('G2', 'C4', 'H2', '14 Sample Street, Sampleton', { status: 'closed', closed_reason: 'no_reply', closed_at: ago(5) }),
    goal('G3', 'C3', 'H3', '9 Example Road, Sampleton', { came_from: 'Word of mouth', created_at: ago(20), notes: 'Keen before winter' }), goal('G4', 'C3', 'H3', '9 Example Road, Sampleton', { created_at: ago(4) })],
  lead_people: [], crm_profiles: [], crm_tasks: [{ id: 'S1', lead_id: 'G3', title: 'Call after the weekend', due_at: ago(-30), done_at: null, created_at: ago(3) }], crm_communications: [], crm_communication_links: [], record_shelf: [], doubles_told_apart: [],
}, extra || {});
(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500, deviceScaleFactor: SHOTS ? 2 : 1 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('dialog', d => d.accept());
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 700), flat = s => String(s || '').replace(/\s+/g, ' ').trim();
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const signIn = async (p, email, s) => { await p.goto(PK + '/catalogue.js');   // a page of this site with no portal on it, so nothing still being read there writes over the new sample data
    await p.evaluate(([s, e, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: e === ag ? 'agent-1' : 'v-1', email: e } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [s, email, AGENT]); };
  const go = async (p, a, ms) => { await p.goto(PB + a); await wait(p, ms || 1300); };
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const setDb = (p, fn, arg) => p.evaluate(([f, a]) => { const d = window.__mockDB; (new Function('d', 'a', f))(d, a); localStorage.setItem('mockdb', JSON.stringify(d)); }, [fn, arg]);
  const rpc = (p, n, a) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error && r.error.message }; }, [n, a]);
  const text = async (p, s) => flat(await p.$eval(s, x => x.innerText).catch(() => ''));
  const shot = async (p, name, scheme) => { if (SHOTS) { fs.mkdirSync(SHOTS, { recursive: true }); await wait(p, 300); await p.screenshot({ path: path.join(SHOTS, `${name}-${scheme}.png`) }); } };
  const lines = (p, s) => p.$$eval(s, l => l.map(x => x.innerText.replace(/\s+/g, ' ').trim()));
  const pick = async (p, id) => { await p.$eval(`.dbl-side:has(input[value="${id}"])`, x => x.click()); await wait(p, 150); };
  for (const scheme of ['light', 'dark']) {
    const { ctx, p } = await mk(390, scheme); await signIn(p, AGENT, seed());
    // ── picture 4: one line on Home ──
    await go(p, '', 1700); const need = (await lines(p, '#pNeeds .needs li')).filter(x => /double/.test(x));
    expect(need.length === 1 && need[0] === '3 possible doubles to check 1 person, 1 home, 1 goal Have a look', scheme + ' one line on Home: ' + need.join('|'));
    expect(!(await side(p)), scheme + ' Home: no sideways scroll'); await shot(p, '4-home-needs-you', scheme);
    await p.click('#pNeeds button:has-text("Have a look")'); await wait(p, 900);
    // ── picture 5: the list, with the reason for each ──
    expect(await p.evaluate(() => location.pathname) === '/portal/doubles', scheme + ' it opens the list');
    expect(JSON.stringify(await lines(p, '#dblList h2, #dblList .dbl-row')) === JSON.stringify(['People 1', 'Sam and Sam Sample Same phone number Compare', 'Homes 1', '14 Sample Street, twice Same street and number, one with no suburb Compare', 'Goals 1', 'Pat Example, selling, twice Same person, same home Compare']), scheme + ' the list, in the drawing\'s order: ' + JSON.stringify(await lines(p, '#dblList h2, #dblList .dbl-row')));
    expect(!(await side(p)), scheme + ' the list: no sideways scroll'); await shot(p, '5-possible-doubles', scheme);
    // ── picture 6: two people ──
    await p.click('.dbl-row[data-dbl="person"] a'); await wait(p, 900);
    expect(/^Same person\? 1 of 3 Same phone number\. Tap the one to keep\./.test(await text(p, '#dblOne')), scheme + ' the question: ' + await text(p, '#dblOne'));
    expect(JSON.stringify(await lines(p, '.dbl-side')) === JSON.stringify(['Sam 021 000 000 No email 1 note', 'Sam Sample 021 000 000 sam@example.com Owns 14 Sample Street More on this one']), scheme + ' side by side: ' + JSON.stringify(await lines(p, '.dbl-side')));
    expect(!(await p.$('.dbl-side input:checked')) && await p.$eval('#dblJoin', x => x.disabled) && !(await text(p, '#dblPlan')), scheme + ' neither is chosen for him, and Join them is off'); await shot(p, '6a-same-person-before-a-tap', scheme);
    await pick(p, 'C2');
    expect(/^The note moves across to Sam Sample\. The other record goes to the archive\. Anyone signing in with this email can read the answers this person gave: sam@example\.com\. Anything signed or sent keeps the name it was signed with\. Joining can't be undone with a tap\.$/.test(await text(p, '#dblPlan')) && !(await p.$eval('#dblJoin', x => x.disabled)), scheme + ' what will move, said first: ' + await text(p, '#dblPlan'));
    expect((await lines(p, '.dbl-side:has(input:checked)')).join() === 'Sam Sample 021 000 000 sam@example.com Owns 14 Sample Street Keep this one More on this one', scheme + ' the one to keep is marked');
    expect(!(await side(p)), scheme + ' compare: no sideways scroll'); await shot(p, '6-same-person', scheme);
    // no signal: nothing joined, said, and it can be tapped again
    await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_person_double_join')); await p.click('#dblJoin'); await wait(p, 500);
    expect(/Not joined: /.test(await text(p, '#dblOne')) && !(await p.$eval('#dblJoin', x => x.disabled)) && !(await db(p)).crm_contacts[0].archived_at, scheme + ' a failed tap says so: ' + await text(p, '#dblOne')); await p.evaluate(() => localStorage.removeItem('mockFailRpc'));
    // something changed since he looked: not joined, shown again
    await setDb(p, "d.crm_contact_methods.push(a);", way('W9', 'C1', 'email', 'sam.two@example.com')); await p.click('#dblJoin'); await wait(p, 900);
    expect(/Something on these changed since you looked, so nothing was joined\. Have another look\./.test(await text(p, '#dblMsg')) && !(await db(p)).crm_contacts.find(x => x.id === 'C1').archived_at && await p.$eval('#dblJoin', x => x.disabled) && /sam\.two@example\.com/.test(await text(p, '.dbl-pair')), scheme + ' changed since he looked: ' + await text(p, '#dblOne')); await shot(p, '6b-changed-since-you-looked', scheme);
    await pick(p, 'C2'); expect(/The note and 1 email move across to Sam Sample\..*sam\.two@example\.com and sam@example\.com/.test(await text(p, '#dblPlan')), scheme + ' the email that comes across is named: ' + await text(p, '#dblPlan'));
    await p.click('#dblJoin'); await wait(p, 1300); let d = await db(p), c1 = d.crm_contacts.find(x => x.id === 'C1');
    expect(c1.archived_at && c1.custom.joined_to === 'C2' && /Rang about the garden/.test(d.crm_contacts.find(x => x.id === 'C2').notes || '') && await p.evaluate(() => location.pathname) === '/portal/doubles' && !(await p.$('[data-dbl="person"]')), scheme + ' joined, back to the list');
    await go(p, 'people/C1', 1100); expect(/^Sam was joined to this record when you said they were the same person\. Everything is here\.$/.test(await text(p, '#ppJoined')) && /people\/C2/.test(await p.evaluate(() => location.pathname)), scheme + ' the old address opens the one he kept (105), and says so: ' + await text(p, '#ppJoined'));
    // ── picture 7: two homes ──
    await go(p, 'doubles/home/H1/H2', 1100);
    expect(/Same home\? 1 of 2/.test(await text(p, '#dblOne')) && JSON.stringify(await lines(p, '.dbl-side')) === JSON.stringify(['14 Sample Street 27 photos 1 open goal More on this one', '14 Sample Street, Sampleton No photos 1 closed goal']), scheme + ' two homes: ' + JSON.stringify(await lines(p, '.dbl-side')));
    await pick(p, 'H1'); expect(/^1 goal moves to the one you keep\. The other goes to Removed, marked as joined\. Anything signed or sent keeps the address it was signed with\. Joining can't be undone with a tap\.$/.test(await text(p, '#dblPlan')), scheme + ' what moves: ' + await text(p, '#dblPlan')); expect(!(await side(p)), scheme + ' homes: no sideways scroll'); await shot(p, '7-same-home', scheme);
    await pick(p, 'H2'); expect(/^27 photos and 1 goal move to the one you keep\./.test(await text(p, '#dblPlan')), scheme + ' the other way round: ' + await text(p, '#dblPlan')); await p.click('#dblJoin'); await wait(p, 1300); d = await db(p);
    expect(d.property_documents.length === 27 && d.property_documents.every(x => x.property_id === 'H2') && d.leads.filter(l => l.property_id === 'H2').length === 2, scheme + ' the photos and goals moved');
    await go(p, 'properties', 1300); await p.click('#main [data-filter="removed"]'); await wait(p); let rem = await text(p, '#pOffList > .card');
    expect(rem === '14 Sample Street Joined to 14 Sample Street, Sampleton today.' && !(await p.$('[data-pback]')), scheme + ' Removed says it was joined, with no Bring it back: ' + rem); expect(!(await side(p)), scheme + ' Removed: no sideways scroll'); await shot(p, '8-removed-joined', scheme);
    await go(p, 'properties/H1', 1200); expect(await p.evaluate(() => location.pathname) === '/portal/properties/H2' && !!(await p.$('[data-pf-head][data-id="H2"]')) && !(await p.$('#pfBringBack')), scheme + ' and an old link opens the home he kept (105): ' + await p.evaluate(() => location.pathname));
    let r = await rpc(p, 'agent_property_shelve', { p_id: 'H1', p_action: 'restore' }); expect(/^This file was joined to 14 Sample Street, Sampleton, so it stays in Removed$/.test(r.err || ''), scheme + ' the database holds to it: ' + r.err);
    // ── two goals: told apart, put back, then joined ──
    // (112) a step on both: his own goes in the notes, and the sales report's reminder is ticked off, as that is what happens to it
    for (const [source, says] of [['tim', 'The one you keep stays, and the other goes in the notes.'], ['report_trail:30', 'The one you keep stays. The other is an automatic reminder, so it is ticked off.']]) {
      await setDb(p, 'd.crm_tasks = d.crm_tasks.filter(t => t.id !== "S9").concat({ id: "S9", lead_id: "G4", title: "Follow up", due_at: a.at, done_at: null, created_at: a.at, source: a.source });', { at: ago(-9), source });
      await go(p, 'doubles/goal/G3/G4', 1100); await pick(p, 'G3'); const w = await text(p, '#dblPlan'); expect(w.includes('Both have a next step. ' + says), scheme + ' a step on both, ' + source + ': ' + w); }
    await setDb(p, 'd.crm_tasks = d.crm_tasks.filter(t => t.id !== "S9");');
    await go(p, 'doubles/goal/G3/G4', 1100); await pick(p, 'G4');
    expect(/^The notes and the next step move to the goal you keep\. The other closes as joined\./.test(await text(p, '#dblPlan')) && /Pat Example, selling 9 Example Road, Sampleton\. Same person, same home\. Tap the one to keep\./.test(await text(p, '#dblOne')), scheme + ' two goals: ' + await text(p, '#dblOne')); expect(!(await side(p)), scheme + ' goals: no sideways scroll'); await shot(p, '9-same-goal', scheme);
    await p.click('#dblNot'); await wait(p, 1200); expect(/^Possible doubles \? Nothing to check\. No person, home or goal looks to be on record twice\. Left as two 1$/.test(await text(p, '#dblList')) && (await db(p)).doubles_told_apart.length === 1, scheme + ' not the same is remembered: ' + await text(p, '#dblList'));
    await go(p, '', 1500); expect(!/possible double/.test(await text(p, '#pNeeds')), scheme + ' and Home has no line'); await go(p, 'doubles'); await p.click('#dblTold > summary'); await wait(p, 200);
    expect(/Pat Example, selling, twice Left as two today Check again/.test(await text(p, '#dblTold')) && !(await side(p)), scheme + ' kept in a fold: ' + await text(p, '#dblTold')); await shot(p, '10-left-as-two', scheme); await p.click('[data-dblback]'); await wait(p, 1200);
    expect(!!(await p.$('[data-dbl="goal"]')) && !(await p.$('#dblTold')), scheme + ' and can be put back'); await go(p, 'doubles/goal/G3/G4', 1100); await pick(p, 'G4'); await p.click('#dblJoin'); await wait(p, 1300); d = await db(p);
    const g3 = d.leads.find(l => l.id === 'G3'), g4 = d.leads.find(l => l.id === 'G4'); expect(g3.status === 'closed' && g3.closed_reason === 'joined' && d.crm_tasks[0].lead_id === 'G4' && /its notes: Keen before winter/.test(g4.notes), scheme + ' joined: ' + JSON.stringify([g3.closed_reason, g4.notes]));
    await go(p, 'leads/G3', 1300); expect(/\/goals\/G4$/.test(await p.evaluate(() => location.pathname)) && !!(await p.$('[data-goal="G4"][open] #ldPage')) && !(await p.$('[data-goal="G3"]')), scheme + ' the other\'s address opens the goal he kept (105): ' + await p.evaluate(() => location.pathname));
    r = await rpc(p, 'agent_lead_reopen', { p_id: 'G3' }); expect(/joined to another one, so it stays closed/.test(r.err || ''), scheme + ' and the database holds to it');
    await go(p, 'doubles/goal/G3/G4', 1000); expect(/not a pair to check any more/.test(await text(p, '#dblGone')), scheme + ' an old link to a joined pair'); await go(p, 'doubles', 900); expect(/Nothing to check/.test(await text(p, '#dblList')), scheme + ' nothing left');
    // the list itself fails to load
    await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_doubles')); await go(p, 'doubles', 900); expect(/This list didn't load\. Check you have signal, then try again\. Try again/.test(await text(p, '#dblFail')), scheme + ' the list not loading: ' + await text(p, '#dblList')); await p.evaluate(() => localStorage.removeItem('mockFailRpc')); await p.click('#dblAgain'); await wait(p, 700); expect(!!(await p.$('#dblList .okc')), scheme + ' and loads on a second try');
    // ── only one side may be kept; then neither may go ──
    const formal = (n) => ({ property_people: [{ id: 'PP1', property_id: 'H3', contact_id: 'C2', role: 'owner', position: 1, legal_name: 'Sam Sample', email: 'sam@example.com', user_id: 'v-1' }].concat(n > 1 ? [{ id: 'PP2', property_id: 'H2', contact_id: 'C1', role: 'owner', position: 1, legal_name: 'Sam', email: 'sam.one@example.com', user_id: 'v-2' }] : []) });
    await signIn(p, AGENT, seed(formal(1))); await go(p, 'doubles/person/C1/C2', 1200);
    expect(await p.$eval('.dbl-side input[value="C1"]', x => x.disabled) && /The other record has a sign-in, so that one must be kept\./.test(await text(p, '.dbl-side.off')) && !(await p.$eval('.dbl-side input[value="C2"]', x => x.disabled)), scheme + ' only one may be kept, and it says why: ' + await text(p, '.dbl-pair')); expect(!(await side(p)), scheme + ' one must be kept: no sideways scroll'); await shot(p, '11-one-must-be-kept', scheme);
    const g = await rpc(p, 'agent_double_get', { p_kind: 'person', p_a: 'C1', p_b: 'C2' }); r = await rpc(p, 'agent_person_double_join', { p_keep: 'C1', p_go: 'C2', p_seen: g.data.seen }); expect(r.data && r.data.state === 'changed' && !(await db(p)).crm_contacts[1].archived_at, scheme + ' and the database refuses the other way');
    const two = seed(formal(2)); two.crm_contact_methods.push(way('W5', 'C1', 'email', 'sam.one@example.com')); await signIn(p, AGENT, two); await go(p, 'doubles/person/C1/C2', 1200);
    expect(/^These two can't be joined, because both have something that has to stay as it is\. Sam has a sign-in, and Sam Sample has a sign-in\.$/.test(await text(p, '#dblStop')) && !(await p.$('#dblJoin')) && !(await p.$('.dbl-side input')) && await text(p, '#dblNot') === 'Leave them as two', scheme + ' neither may go: ' + await text(p, '#dblOne')); expect(!(await side(p)), scheme + ' neither: no sideways scroll'); await shot(p, '12-cannot-be-joined', scheme);
    // ── what buyer development and area reports add: the home with a buyer plan is the one kept; a report moves and still opens ──
    const plan = id => ({ property_id: id, summary: 'Plan of ' + id, headline: '', ad_line: '', vision: '', shots: [], tips: [], targets: [], spaces: [], private_note: '', version: 1, created_at: ago(2), updated_at: ago(2) });
    const report = { id: 'AR1', kind: 'seller', contact_id: 'C4', lead_id: 'G1', property_id: 'H1', started_from: 'lead', for_name: 'Alex', subject: { address: '14 Sample Street' }, typed: [], gave: { floor_m2: 90 }, own_listing: false, suburbs: ['Sampleton'], choose_by: 'price', floor_tol: 20, left_out: [], status: 'draft', changed_at: ago(1), created_at: ago(1), updated_at: ago(1) };
    await signIn(p, AGENT, seed({ buyer_plans: [plan('H1')], buyer_profiles: [], area_reports: [report], qa_answers: [] })); await go(p, 'doubles/home/H1/H2', 1200);
    expect(await p.$eval('.dbl-side input[value="H2"]', x => x.disabled) && /The other one has a buyer plan, so that one must be kept\./.test(await text(p, '.dbl-side.off')), scheme + ' the home with a buyer plan is the one kept: ' + await text(p, '.dbl-pair'));
    await signIn(p, AGENT, seed({ buyer_plans: [plan('H1'), plan('H2')], buyer_profiles: [], area_reports: [report], qa_answers: [] })); await go(p, 'doubles/home/H1/H2', 1200); await pick(p, 'H2');
    expect(/^27 photos, 1 goal and 1 area report move to the one you keep\./.test(await text(p, '#dblPlan')) && /Both have a buyer plan\. The other one's stays on the file in Removed\./.test(await text(p, '#dblPlan')) && !(await side(p)), scheme + ' both with a buyer plan: ' + await text(p, '#dblPlan')); await p.click('#dblJoin'); await wait(p, 1300); d = await db(p);
    expect(d.area_reports[0].property_id === 'H2' && !Object.keys(d.area_reports[0].gave).length && d.buyer_plans.map(x => x.property_id).join() === 'H1,H2', scheme + ' the report moved and the plans stayed: ' + JSON.stringify([d.area_reports[0].property_id, d.buyer_plans.length]));
    const words = [{ id: 'QA1', question_key: 'wd_in_mind', property_id: 'H1', contact_id: 'C2', value: 'A young family', source: 'tim', source_ref: 'PA', by_vendor: false, answered_at: ago(1) }];
    const both = ['H1', 'H2'].map((h, i) => ({ id: i ? 'PB' : 'PA', property_id: h, contact_id: 'C2', role: 'owner', position: 1, legal_name: 'Sam Sample', pref_name: 'Sam', email: 'sam@example.com' }));
    await signIn(p, AGENT, seed({ property_people: both, buyer_plans: [], buyer_profiles: [], first_visits: [], qa_answers: words })); await go(p, 'doubles/home/H1/H2', 1200); await pick(p, 'H2'); await p.click('#dblJoin'); await wait(p, 1300);
    r = await rpc(p, 'agent_buyers_get', { p_property: 'H2' }); expect(r.data && r.data.words.length === 1 && r.data.words[0].person === 'PB' && r.data.words[0].text === 'A young family', scheme + ' who they had in mind is still under that person: ' + JSON.stringify(r.data ? r.data.words : r));
    // 098: a chosen marketing package is said on its side and in what stays; and whoever comes across never opens an earlier owner's shot list
    const came = [Object.assign({}, both[0], { created_at: ago(9) }), Object.assign({}, both[1], { contact_id: null, legal_name: 'Earlier Example', pref_name: '', email: 'earlier@example.com', role: 'former', created_at: ago(9) })];
    await signIn(p, AGENT, seed({ property_people: came, buyer_plans: [Object.assign(plan('H2'), { shots: ['The earlier owner said this'], created_at: ago(3) })], buyer_profiles: [], first_visits: [], qa_answers: [] }));
    await go(p, '', 900); const cpTl = {}; for (const h of ['H1', 'H2']) cpTl[h] = (await rpc(p, 'agent_timeline_get', { p_property: h })).data.timeline.id;
    await setDb(p, "d.property_timelines.find(t => t.id === a).campaign_package = { pkg: 'sample', items: {}, extras: [] };", cpTl.H1);
    r = await rpc(p, 'agent_campaign_buyers_ok', { p_timeline: cpTl.H2, p_on: true }); expect(r.data && r.data.ok, scheme + ' his OK is given: ' + JSON.stringify(r)); await go(p, 'doubles/home/H1/H2', 1200); await pick(p, 'H2');
    expect(/Marketing package/.test(await text(p, '.dbl-pair')) && /The marketing package chosen on the other one stays on the file in Removed\. Choose it again on the one you keep\./.test(await text(p, '#dblPlan')) && !(await side(p)), scheme + ' the package that stays behind is said: ' + await text(p, '.dbl-pair') + ' / ' + await text(p, '#dblPlan')); await shot(p, '13-package-stays', scheme);
    await p.click('#dblJoin'); await wait(p, 1300); r = await rpc(p, 'agent_campaign_show', { p_property: 'H2' });
    expect(r.data && !r.data.shots.length && r.data.tim.buyers_before === true && r.data.tim.buyers_ok === false && r.data.tim.shots_held === 1, scheme + ' the earlier owner\'s shot list is held from who came across: ' + JSON.stringify(r.data ? [r.data.shots, r.data.tim] : r));
    // the same with the campaign already shared: they come across as a contact, and it is held all the same
    await signIn(p, AGENT, seed({ property_people: came, buyer_plans: [Object.assign(plan('H2'), { shots: ['The earlier owner said this'], created_at: ago(3) })], buyer_profiles: [], first_visits: [], qa_answers: [] })); await go(p, '', 900);
    const shTl = (await rpc(p, 'agent_timeline_get', { p_property: 'H2' })).data.timeline.id; await rpc(p, 'agent_campaign_buyers_ok', { p_timeline: shTl, p_on: true }); await rpc(p, 'agent_campaign_share', { p_timeline: shTl, p_on: true });
    await go(p, 'doubles/home/H1/H2', 1200); await pick(p, 'H2'); await p.click('#dblJoin'); await wait(p, 1300); d = await db(p); r = await rpc(p, 'agent_campaign_show', { p_property: 'H2' });
    expect(d.property_people.find(x => x.id === 'PA').role === 'contact' && d.property_people.find(x => x.id === 'PA').property_id === 'H2' && r.data && r.data.shared && !r.data.shots.length, scheme + ' and when it is already shared: ' + JSON.stringify(r.data ? [r.data.shared, r.data.shots, r.data.tim] : r));
    // ── 103: letters, flyers and "do not contact" go with the one kept, whichever it is, and it then holds for both names ──
    const asked = new Date(Date.now() - 5 * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), letters = (k, rows) => rpc(p, 'agent_outreach_file', { p_batch: { format: 'mre.outreach/1', batch: k, name: k, kind: 'letter', suburb: 'Sampleton', rows: rows.map((names, i) => ({ address: `${i + 1} ${k} Street`, names })) } });
    for (const [keep, gone] of [['C2', 'C1'], ['C1', 'C2']]) {
      await signIn(p, AGENT, seed()); await go(p, '', 900); r = await letters('Madeup', ['Sam Sample', 'Sam Married', 'Bo Plain']); const bid = r.data.batch_id;
      await rpc(p, 'agent_outreach_stop', { p: { names: 'Sam Married', contact_id: 'C1', on: asked } }); await setDb(p, "d.outreach_rows.find(r => r.names === 'Bo Plain').contact_id = 'C1';"); await go(p, 'doubles/person/C1/C2', 1200);
      const say = await text(p, '.dbl-side:has(input[value="C1"])'); expect(/1 letter or flyer/.test(say + await p.$eval('.dbl-side:has(input[value="C1"])', x => x.textContent)) && /Asked not to be contacted, \d+ \w{3} \d{4}/.test(await p.$eval('.dbl-side:has(input[value="C1"])', x => x.textContent)), scheme + ' their letter, and that they asked: ' + say);
      await pick(p, keep); const pl = await text(p, '#dblPlan'); expect((keep === 'C2' ? /1 letter or flyer and 1 request not to be contacted move across/ : /./).test(pl) && /They asked not to be contacted, so letters and flyers stay held back, under either name\./.test(pl) && !(await side(p)), scheme + ' said before he taps, keeping ' + keep + ': ' + pl); if (keep === 'C2') await shot(p, '14-asked-not-to-be-contacted', scheme);
      await p.click('#dblJoin'); await wait(p, 1300); d = await db(p); const st = d.outreach_stops, of = n => d.outreach_rows.find(x => x.names === n);
      expect(d.crm_contacts.find(x => x.id === gone).archived_at && st.length === 2 && st.every(x => x.contact_id === keep && !x.lifted_at && x.asked_on === asked) && st.some(x => x.names === 'Sam Sample'), scheme + ' every "do not contact" is on the one kept, for both names: ' + JSON.stringify(st.map(x => [x.contact_id, x.names, x.asked_on])));
      expect(of('Sam Sample').send === 'left_out' && of('Sam Married').send === 'left_out' && of('Bo Plain').send === 'send' && of('Bo Plain').contact_id === keep && !d.outreach_rows.some(x => x.contact_id === gone), scheme + ' no letter goes to either name, and theirs went across: ' + JSON.stringify(d.outreach_rows.map(x => [x.names, x.send, x.contact_id])));
      r = await letters('Invented', ['Sam Sample', 'Sam Married', 'Cy Plain']); d = await db(p); expect(d.outreach_rows.filter(x => x.batch_id === r.data.batch_id && x.send === 'left_out').map(x => x.names).sort().join() === 'Sam Married,Sam Sample', scheme + ' nor in a later batch');
      await go(p, 'people/' + keep, 1300); expect(/^Do not contact, asked /.test(await text(p, '#ppStop')), scheme + ' their page says so: ' + await text(p, '#ppStop')); expect(bid, 'filed');
    }
    // "Same person", with the newer record staying on file for something else: each of the two pages has it
    await signIn(p, AGENT, seed({ person_links: [{ id: 'K1', source: 'ql_listing', source_id: 'X1', contact_id: 'C1', matched_by: 'new', doubt: 'Same number', doubt_contact_id: 'C2' }, { id: 'K2', source: 'ql_listing', source_id: 'X2', contact_id: 'C1', matched_by: 'new' }] })); await go(p, '', 900);
    await rpc(p, 'agent_outreach_stop', { p: { names: 'Sam Married', contact_id: 'C1', on: asked } }); r = await rpc(p, 'agent_person_link_resolve', { p_link: 'K1', p_same: true }); d = await db(p);
    expect(!r.err && !d.crm_contacts.find(x => x.id === 'C1').archived_at && JSON.stringify(d.outreach_stops.map(x => [x.contact_id, x.names]).sort()) === '[["C1","Sam Married"],["C2","Sam Sample"]]', scheme + ' Same person, both staying: ' + JSON.stringify([r.err, d.outreach_stops.map(x => [x.contact_id, x.names])]));
    // two goals, one made from a letter
    await signIn(p, AGENT, seed()); await go(p, '', 900); await letters('Madeup', ['Pat Example']); await setDb(p, "Object.assign(d.outreach_rows[0], { lead_id: 'G3', contact_id: 'C3', outcome: 'lead' });"); await go(p, 'doubles/goal/G3/G4', 1200); await pick(p, 'G4');
    expect(/letter or flyer/.test(await text(p, '#dblPlan')), scheme + ' the letter is said: ' + await text(p, '#dblPlan')); await p.click('#dblJoin'); await wait(p, 1300); d = await db(p); expect(d.leads.find(x => x.id === 'G3').closed_reason === 'joined' && d.outreach_rows[0].lead_id === 'G4', scheme + ' and opens the goal kept');
    // a client reaches none of it
    await signIn(p, 'owner.one@example.com', seed()); await go(p, '', 900);
    for (const [n, a] of [['agent_doubles', {}], ['agent_double_get', { p_kind: 'person', p_a: 'C1', p_b: 'C2' }], ['agent_double_tell', { p_kind: 'person', p_a: 'C1', p_b: 'C2', p_on: true }], ['agent_person_double_join', { p_keep: 'C1', p_go: 'C2', p_seen: '' }], ['agent_home_double_join', { p_keep: 'H1', p_go: 'H2', p_seen: '' }], ['agent_goal_double_join', { p_keep: 'G3', p_go: 'G4', p_seen: '' }]]) { r = await rpc(p, n, a); expect(/Agent only/.test(r.err || ''), scheme + ' a client is refused ' + n + ': ' + JSON.stringify(r)); }
    expect(!(await p.evaluate(async () => (await window.supabase.createClient('x', 'y').from('doubles_told_apart').select('*')).data || [])).length, scheme + ' and reads nothing kept');
    await ctx.close();
  }
  await b.close();
  console.log(JSON.stringify({ checks, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
