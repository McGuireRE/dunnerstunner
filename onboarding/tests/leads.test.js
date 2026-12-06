// 059: Leads pass 1, with full contact and property profiles (Tim, 4 to 6 December 2026), against the mock database, with invented
// sample data only ("Owner One", "12 Sample Place"). Covers: quick capture (a seller with an address, a found email and a screenshot;
// a place only; a buyer); council facts filling the lead's property profile by themselves, never ticked; enriching (a contact avenue,
// notes and what they want, the people around them, what they own); a touch in one tap and the next step on Home's Needs you; close and
// reopen; lead to contact (People, the LockedOn tick); a First visit started from a lead (its owners offered at "Who's here", a found
// email never carried) and an appraisal started from a lead and through the "Already on file" picker, each making the SAME property
// the file; that a lead's property appears in no list of files (Properties, Home, People, Forms, Draft an offer) and is marked "On your
// leads" in the pickers; that nothing on a lead writes the lists that open a vendor's page, and a vendor reaches none of it; the menu
// and the old Processes address; and no sideways scroll at 390 px in light and dark.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const now = new Date().toISOString();
const AGENT = 'agent-test@example.com';
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
const seed = () => ({
  properties: [prop('P1', '3 Example Road, Pine Hill, Dunedin', { stage: 'live' }), prop('P2', '9 Trial Terrace, Liberton, Dunedin')],
  property_people: [{ id: 'PP1', property_id: 'P1', position: 1, legal_name: 'Vendor Three', pref_name: '', email: 'vendor.three@example.com', phone: '', user_id: null, role: 'owner', source: 'agreement', name_from: 'agreement' }],
  agreements: [{ id: 'A1', ref: 'MRE-2026-1001', address: '3 Example Road, Pine Hill, Dunedin', property_id: 'P1', status: 'countersigned', config: {}, answers: {}, legal: {}, created_at: now, updated_at: now, signed_at: now, countersigned_at: now }],
  agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [],
  property_forms: [{ id: 'F1', property_id: 'P1', agreement_id: 'A1', kind: 'healthy_homes', status: 'draft', data: {}, agent_data: {}, created_by: 'vendor.three@example.com', created_at: now, updated_at: now }],
  property_offers: [], appraisal_views: [], record_shelf: [],
});
// what the public records lookup answers for the lead's address (made up; the edge function is the mock's)
const COUNCIL = { status: 'ok', asked: '12 Sample Place, Kenmure, Dunedin', matched_address: '12 Sample Place, Kenmure, Dunedin', council: 'Dunedin City Council', valuation_ref: '12345/678',
  values: [{ key: 'title_ref', field: 'title_ref', label: 'Title reference', value: 'OT1A/100', display: 'OT1A/100', group: 'Title and land', source_name: 'LINZ', as_of_label: '1 Dec 2026', fetched_at: now, kind: 'title' },
    { key: 'land_area', field: 'pLand', label: 'Land area (m²)', value: 612.4, display: '612 m²', group: 'Title and land', source_name: 'Dunedin City Council', fetched_at: now, kind: 'land' },
    { key: 'capital_value', label: 'Capital value', value: 780000, display: '$780,000', group: 'Council rating valuation', source_name: 'Dunedin City Council', as_of_label: '1 Sep 2025', fetched_at: now, kind: 'valuation' }],
  sources: [], links: [], info: [], credits: ['Sample council data'] };
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
(async () => {
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const wait = (p, ms) => p.waitForTimeout(ms || 700);
  const signIn = async (p, email, s) => { await p.goto(PB); await p.evaluate(([s, e, ag, cr]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: e === ag ? 'agent-1' : 'v-1', email: e } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', JSON.stringify(cr)); }, [s || seed(), email, AGENT, { '12 sample place kenmure dunedin': COUNCIL }]); };
  const go = async (p, a, ms) => { await p.goto(PB + a); await wait(p, ms || 900); };
  const at = p => p.evaluate(() => location.pathname);
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const rpc = (p, name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]);
  const txt = (p, s) => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => '');
  const shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `leads_${n}.png`), fullPage: true });
  const nzToday = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
  const accessRows = (d, pid) => ['property_people', 'prelistings', 'agreement_people'].reduce((n, t) => n + (d[t] || []).filter(x => x.property_id === pid || (t === 'agreement_people' && (d.agreements || []).some(a => a.id === x.agreement_id && a.property_id === pid))).length, 0);

  // ── 1. Quick capture on the phone: a seller with an address, a line of notes, a link, a found email and a screenshot ──
  let A = await mk(390, 'light'), p = A.p;
  await signIn(p, AGENT); await go(p, 'leads');
  expect((await txt(p, '#ldList h1')).startsWith('Leads') && !!(await p.$('#ldList a[data-plink="leads/new"]')), 'Leads has its page and + New');
  expect(JSON.stringify(await p.$$eval('#pNav a', l => l.map(a => a.textContent.trim()))) === JSON.stringify(['Home', 'Properties', 'People', 'Leads', 'Appraisals']), 'the menu: Leads in the Processes place');
  await p.click('#ldList a[data-plink="leads/new"]'); await wait(p);
  expect((await at(p)) === '/portal/leads/new', 'quick capture has its own address');
  await p.fill('#ldPlace', '12 Sample Place, Kenmure, Dunedin');
  await p.fill('#ldNotes', 'Facebook post: selling before winter');
  await p.fill('#ldLink', 'https://example.com/post/1');
  await p.setInputFiles('#ldShot', { name: 'post.png', mimeType: 'image/png', buffer: png });
  await p.click('#ldWho summary'); await p.fill('#ldName', 'Owner One'); await p.fill('#ldEmail', 'owner.one@example.com');
  await p.check('input[name="ldGot"][value="found"]'); await p.fill('#ldWhere', 'Facebook profile'); await p.fill('#ldFrom', 'Kenmure community group');
  const t0 = Date.now(); await p.click('#ldSave'); await wait(p, 1500);
  let d = await db(p); const L1 = (d.leads || [])[0];
  out.capture = { at: await at(p), ms: Date.now() - t0, lead: L1 && { kind: L1.kind, place: L1.place, link: L1.link, came_from: L1.came_from } };
  expect(L1 && L1.kind === 'seller' && (await at(p)) === '/portal/leads/' + L1.id, 'saved, and the lead page opens at its own address: ' + JSON.stringify(out.capture));
  const P1L = L1 && L1.property_id, lp = d.properties.find(x => x.id === P1L);
  expect(lp && lp.profile_only === true && lp.address === '12 Sample Place, Kenmure, Dunedin', 'the lead has a real property record, marked profile only');
  const c1 = d.crm_contacts.find(c => c.id === L1.contact_id);
  expect(c1 && c1.relationship === 'lead' && c1.display_name === 'Owner One', 'the person is in the person record, as a lead');
  const em = d.crm_contact_methods.find(m => m.contact_id === c1.id && m.kind === 'email');
  expect(em && em.got === 'found' && em.found_where === 'Facebook profile', 'the email is marked found, with where');
  expect(accessRows(d, P1L) === 0 && !(d.person_links || []).some(l => l.source !== 'lead' && l.property_id === P1L), 'NOTHING on the lead is written to the lists that open a vendor page');
  // the screenshot went to the one store, on the lead's property, as a never-shared kind
  await p.waitForFunction(pid => (JSON.parse(localStorage.getItem('mockdb')).property_documents || []).some(x => x.property_id === pid), P1L, { timeout: 15000 }).catch(() => null);
  d = await db(p); const shotDoc = (d.property_documents || []).find(x => x.property_id === P1L);
  expect(shotDoc && shotDoc.kind === 'Post or listing screenshot' && !shotDoc.shared_at, 'the screenshot is filed on the lead\'s property as a post or listing screenshot: ' + JSON.stringify(shotDoc && shotDoc.kind));

  // ── 2. It fills itself: the council lookup ran, and its values are on the lead's property profile as council values, not ticked ──
  await go(p, 'leads/' + L1.id, 1800);
  d = await db(p);
  const cv = (d.property_fact_values || []).filter(f => f.property_id === P1L && f.source === 'council');
  const ticked = (d.property_profile || []).filter(x => x.property_id === P1L && x.ticked);
  out.council = { values: cv.map(f => f.key), ticked: ticked.length, title: d.properties.find(x => x.id === P1L).title_ref };
  expect(cv.length === 3 && !ticked.length && out.council.title === 'OT1A/100', 'council facts on the profile with source and date, nothing ticked: ' + JSON.stringify(out.council));
  expect(/OT1A\/100/.test(await txt(p, '#ldProfile')) && /Capital value/.test(await txt(p, '#ldProfile')), 'and shown on the lead\'s property profile');
  expect(/Found, not given\. Call, letter or message first\./.test(await txt(p, '#ppCard')), 'the found email shows Tim\'s hint');
  expect(!!(await p.$('#ldPage .agent-flag')), 'Only you see this');
  await shot(p, 'lead_390');

  // ── 3. Enrich at the desk: an avenue, notes and what they want, someone around them, a property they own ──
  await p.click('#ppAddM summary'); await p.selectOption('#ppMKind', 'social'); await p.fill('#ppMLabel', 'Messenger'); await p.fill('#ppMValue', 'owner.one.sample');
  await p.check('input[name="ppMGot"][value="found"]'); await p.fill('#ppMWhere', 'Kenmure community group'); await p.click('#ppMSave'); await wait(p, 900);
  expect(/Messenger/.test(await txt(p, '#ppCard')) && /owner\.one\.sample/.test(await txt(p, '#ppCard')), 'a social avenue with its platform');
  await p.click('#ppEdit summary'); await p.fill('#ppNotes', 'Met at the school fair'); await p.fill('#ppMot', 'Moving north'); await p.fill('#ppTime', 'Before winter'); await p.fill('#ppHope', '850,000');
  await p.click('#ppSave'); await wait(p, 1000);
  expect(/Moving north/.test(await txt(p, '#ppCard')) && /\$850,000/.test(await txt(p, '#ppCard')), 'what they want, as a seller');
  d = await db(p);
  const prof = (d.crm_profiles || []).find(x => x.contact_id === c1.id && x.profile_type === 'seller');
  expect(prof && prof.property_id === null, 'a lead\'s want is saved with no property');
  expect(!(d.qa_answers || []).some(a => a.source === 'seller_profile' && a.property_id), 'qa_from_profile: nothing second-hand reaches the property\'s answers');
  await p.click('#ldAddP summary'); await p.selectOption('#ldPAs', 'partner'); await p.fill('#ldPName', 'Partner One'); await p.fill('#ldPPhone', '021 555 0101'); await p.click('#ldPSave'); await wait(p, 900);
  expect(/Partner One/.test(await txt(p, '#ldPeople')) && /Partner/.test(await txt(p, '#ldPeople')), 'the partner is their own person on the lead');
  await p.click('#ldAddP summary'); await p.selectOption('#ldPAs', 'owner'); await p.fill('#ldPName', 'Owner Two'); await p.fill('#ldPEmail', 'owner.two@example.com'); await p.click('#ldPSave'); await wait(p, 900);
  await p.click('#ppAddOwn summary'); await p.fill('#ppOAddr', '3 Former Street, Liberton, Dunedin'); await p.uncheck('#ppONow'); await p.fill('#ppOFrom', '2015-02-01'); await p.fill('#ppOTo', '2020-06-30'); await p.click('#ppOSave'); await wait(p, 900);
  out.owns = await txt(p, '#ppOwns');
  expect(/3 Former Street/.test(out.owns) && /Owned before/.test(out.owns) && /Relab, typed by you/.test(out.owns), 'everything they own, with the source: ' + out.owns);
  d = await db(p);
  const former = d.properties.find(x => x.address === '3 Former Street, Liberton, Dunedin');
  expect(former && former.profile_only === true, 'an owned property is a profile-only property, not a file');
  expect(accessRows(d, P1L) === 0, 'still no access rows for the lead\'s people');

  // ── 4. Work it: a touch in one tap, the next step on Home's Needs you, Done ──
  await p.fill('#ldTouchSum', 'Nobody home, left a card'); await p.click('[data-touch="door_knock"]'); await wait(p, 900);
  expect(/Door knock/.test(await txt(p, '#ldTouches')) && /left a card/.test(await txt(p, '#ldTouches')), 'a door knock logged in one tap');
  d = await db(p); expect((d.crm_communications || []).length === 1 && (d.crm_communication_links || [])[0].lead_id === L1.id && !(d.email_log || []).length, 'the touch is a record only: nothing sent');
  await p.click('#ldStepFold summary'); await p.fill('#ldStepT', 'Call after the open home'); await p.fill('#ldStepD', nzToday()); await p.click('#ldStepSave'); await wait(p, 900);
  expect(/Call after the open home/.test(await txt(p, '#ldStepV')), 'one next step with a date');
  await go(p, '', 1200);
  out.needs = await txt(p, '#pNeeds');
  expect(/Call after the open home/.test(out.needs) && /Lead, due today/.test(out.needs), 'Home\'s Needs you shows the due step: ' + out.needs);
  await go(p, 'leads');
  out.row = await txt(p, '#ldRows li');
  expect(/12 Sample Place/.test(out.row) && /Owner One/.test(out.row) && /Call after the open home/.test(out.row), 'the Leads row: place, name, next step: ' + out.row);
  await go(p, 'leads/' + L1.id, 1200); await p.click('#ldStepDone'); await wait(p, 900);
  d = await db(p); expect((d.crm_tasks || []).length === 1 && (d.crm_tasks || [])[0].done_at, 'Done: the step stays as history');
  await go(p, '', 1000); expect(!/Call after the open home/.test(await txt(p, '#pNeeds')), 'and leaves Home');

  // ── 5. A place-only lead and a buyer; close and reopen ──
  await go(p, 'leads/new'); await p.fill('#ldPlace', 'Kenmure'); await p.fill('#ldNotes', 'Big hedge, a sign going up'); await p.click('#ldSave'); await wait(p, 1200);
  d = await db(p); const L2 = d.leads.find(l => l.place === 'Kenmure');
  expect(L2 && d.properties.find(x => x.id === L2.property_id).address === '' && /Owner not known yet/.test(await txt(p, '#ppNone')), 'a place-only lead: its profile-only property with no address, "Owner not known"');
  expect(/Public records are looked up once there is a street address/.test(await txt(p, '#ldCouncil')) && /An appraisal needs the street address/.test(await txt(p, '.ld-start')), 'no lookup and no appraisal without a street address');
  await p.click('#ldCloseFold summary'); await p.check('input[name="ldWhy"][value="no_reply"]'); await p.click('#ldCloseGo'); await wait(p, 900);
  expect(/Closed: No reply/.test(await txt(p, '.ld-sub')) && !!(await p.$('#ldReopen')), 'closed with a reason');
  await go(p, 'leads'); expect(!(await p.$(`#ldRows li[data-lead="${L2.id}"]`)) && !!(await p.$(`#ldClosed li[data-lead="${L2.id}"]`)) && /No reply/.test(await txt(p, '#ldClosed')), 'under Closed on Leads, with its reason');
  await go(p, 'leads/' + L2.id); await p.click('#ldReopen'); await wait(p, 900);
  d = await db(p); expect(d.leads.find(l => l.id === L2.id).status === 'open', 'reopened');
  await go(p, 'leads/new'); await p.check('input[name="ldKind"][value="buyer"]'); await wait(p, 200);
  expect(!(await p.isVisible('#ldShotRow')) && (await p.isVisible('#ldBuyerNote')), 'a buyer: no screenshot, a short note why');
  await p.fill('#ldPlace', 'Mornington, Kenmure'); await p.fill('#ldNotes', 'Wants 3 bedrooms and a garage'); await p.click('#ldSave'); await wait(p, 1200);
  d = await db(p); const L3 = d.leads.find(l => l.kind === 'buyer');
  expect(L3 && L3.property_id === null && /A buyer has no property yet/.test(await txt(p, '#ldPage')), 'a buyer lead has no property');
  await go(p, 'leads'); await p.click('[data-ldtab="buyer"]'); await wait(p, 500);
  expect(/Mornington, Kenmure/.test(await txt(p, '#ldRows')) && /Name not known/.test(await txt(p, '#ldRows')), 'the Buyers chip lists the buyer');

  // ── 6. A lead's property appears in no list of property files; the pickers say "On your leads" ──
  await go(p, 'properties', 1200);
  out.propsList = await p.$$eval('tr[data-prop]', l => l.map(x => x.dataset.prop));
  expect(out.propsList.length === 2 && !out.propsList.includes(P1L) && !out.propsList.includes(L2.property_id), 'Properties: only the files: ' + JSON.stringify(out.propsList));
  await go(p, 'people', 1200); out.people = await txt(p, '#pPeopleList');
  expect(!/Owner One|Partner One|Kenmure|12 Sample Place/.test(out.people) && /Vendor Three/.test(out.people), 'People: nobody still a lead: ' + out.people);
  await go(p, 'processes/forms'); expect(!/12 Sample Place/.test(await txt(p, '#pForms')), 'Forms: no lead');
  await go(p, 'processes/offer', 1200); expect(!/12 Sample Place|Kenmure/.test(await txt(p, '#main')), 'Draft an offer: no lead');
  await go(p, 'processes/first-visit', 1200); await p.fill('#fvAddr', '12 Sample Place'); await wait(p, 300);
  expect(/On your leads/.test(await txt(p, '#fvMatches')), 'First visit: the match says "On your leads"');
  await go(p, 'processes/appraisal', 1200); await p.fill('#plAddr', '12 Sample Place, Kenmure'); await p.dispatchEvent('#plAddr', 'input'); await wait(p, 400);
  expect(/On your leads/.test(await txt(p, '#plMatches')), 'Questions before we meet: the match says "On your leads"');
  await go(p, 'properties/' + P1L, 1200);
  expect((await at(p)) === '/portal/leads/' + L1.id, 'a lead\'s property opened at a property-file address opens its lead: ' + (await at(p)));
  await go(p, 'properties/' + former.id, 1000);
  expect(!!(await p.$('#pfProfileOnly')), 'a place someone owns (no lead) says it is not a property file');

  // ── 7. Lead to contact: People, the LockedOn tick; the lead stays, Connected ──
  await go(p, 'leads/' + L1.id, 1200); await p.click('#ldConnect'); await wait(p, 900);
  d = await db(p);
  expect(d.crm_contacts.find(c => c.id === c1.id).relationship === 'contact' && d.crm_contacts.find(c => c.id === c1.id).temperature === 'dormant', 'connected: the person is a contact, dormant');
  expect(d.crm_contacts.find(c => c.display_name === 'Partner One').relationship === 'lead', 'the people around them stay as they were');
  await p.check('#ldLocked'); await wait(p, 900); d = await db(p);
  expect(!!d.leads.find(l => l.id === L1.id).lockedon_added_at && /Added to LockedOn/.test(await txt(p, '.ld-lo')), 'the LockedOn tick with its date (nothing is sent to LockedOn)');
  await go(p, 'leads'); expect(/Connected/.test(await txt(p, '#ldRows')) && /12 Sample Place/.test(await txt(p, '#ldRows')), 'the lead stays on Leads, marked Connected');
  await go(p, 'people', 1200); expect(/Owner One/.test(await txt(p, '#pPeopleList')) && !!(await p.$(`#pPeopleList a[data-plink="people/${c1.id}"]`)), 'People gains the contact, and the name opens their profile');
  await p.click(`#pPeopleList a[data-plink="people/${c1.id}"]`); await wait(p, 1000);
  expect((await at(p)) === '/portal/people/' + c1.id && /Moving north/.test(await txt(p, '#ppCard')) && /3 Former Street/.test(await txt(p, '#ppCard')) && /Partner One/.test(await txt(p, '#ppPage')) && /Door knock/.test(await txt(p, '#ppPage')), 'people/<id>: the same person half of the profile page');
  await shot(p, 'person_390');

  // ── 8. A First visit from the lead: its owners offered at "Who's here" (given email only); the SAME property becomes the file ──
  await go(p, 'leads/' + L1.id, 1200);
  await p.click('.ld-start a[data-plink$="/first-visit/new"]'); await wait(p, 2500);
  d = await db(p);
  const fv = (d.first_visits || []).find(v => v.property_id === P1L);
  out.fv = { at: await at(p), fv: !!fv, profile_only: d.properties.find(x => x.id === P1L).profile_only, became: d.leads.find(l => l.id === L1.id).became_file_at };
  expect(fv && out.fv.profile_only === false && !!out.fv.became, 'the first visit on the lead\'s property makes it the file, and the lead is stamped: ' + JSON.stringify(out.fv));
  expect(d.properties.length === seed().properties.length + 3, 'nothing copied: no new property for the file');
  expect(accessRows(d, P1L) === 0, 'no property_people row until Tim adds someone');
  await p.click('[data-fvsec="who"]'); await wait(p, 1500);
  out.fromLead = await txt(p, '#fvFromLead');
  expect(/From your lead/.test(out.fromLead) && /Owner One/.test(out.fromLead) && /Owner Two/.test(out.fromLead), 'Who\'s here offers the lead\'s owners: ' + out.fromLead);
  const offered = (await rpc(p, 'agent_lead_people_for', { p_property: P1L })).data || [];
  expect(offered.find(x => x.name === 'Owner One').email === null && offered.find(x => x.name === 'Owner Two').email === 'owner.two@example.com', 'a found email is never carried; a given one is');
  const ownerTwo = offered.find(x => x.name === 'Owner Two');
  await p.click(`[data-fvlead="${ownerTwo.contact_id}"]`); await wait(p, 600);
  await p.click('#fvSendNow').catch(() => null); await wait(p, 2500);
  d = await db(p);
  out.pp = (d.property_people || []).filter(x => x.property_id === P1L).map(x => [x.legal_name, x.email]);
  expect(out.pp.length === 1 && out.pp[0][1] === 'owner.two@example.com', 'Tim\'s tap is the moment a property_people row is first written: ' + JSON.stringify(out.pp));
  await go(p, 'leads'); expect(!(await p.$(`#ldRows li[data-lead="${L1.id}"]`)) && /Now a property file/.test(await txt(p, `#ldClosed li[data-lead="${L1.id}"]`)) && !!(await p.$(`#ldClosed li[data-lead="${L1.id}"] a[data-plink="properties/${P1L}"]`)), 'the lead leaves the list and points at the file');
  await go(p, 'properties', 1200); expect((await p.$$eval('tr[data-prop]', l => l.map(x => x.dataset.prop))).includes(P1L), 'and the file is on Properties');

  // ── 9. An appraisal from a lead (its button), and one through the "Already on file" picker ──
  await go(p, 'leads/new'); await p.fill('#ldPlace', '4 Example Road, Kenmure, Dunedin'); await p.click('#ldSave'); await wait(p, 1200);
  d = await db(p); const L4 = d.leads.find(l => l.place === '4 Example Road, Kenmure, Dunedin');
  await p.click('.ld-start a[data-plink^="appraisals/new/"]'); await wait(p, 1200);
  expect(/from your lead/.test(await txt(p, '#apsNew')), 'New appraisal from a lead says so');
  await p.click('#apsStartProp'); await wait(p, 1500);
  d = await db(p); expect((d.appraisal_views || []).some(v => v.property_id === L4.property_id) && d.properties.find(x => x.id === L4.property_id).profile_only === false && !!d.leads.find(l => l.id === L4.id).became_file_at, 'the appraisal makes the lead\'s property the file');
  await go(p, 'leads/new'); await p.fill('#ldPlace', '5 Example Road, Kenmure, Dunedin'); await p.click('#ldSave'); await wait(p, 1200);
  d = await db(p); const L5 = d.leads.find(l => l.place === '5 Example Road, Kenmure, Dunedin');
  await go(p, 'appraisals/new', 1200); await p.fill('#apsAddr', '5 Example Road, Kenmure'); await p.dispatchEvent('#apsAddr', 'input'); await wait(p, 400);
  expect(/On your leads/.test(await txt(p, '#apsMatches')), 'New appraisal\'s picker: "On your leads"');
  await p.click(`[data-aps-prop="${L5.property_id}"]`); await wait(p, 1500);
  const nextBtn = await p.$('#apsStartProp'); if (nextBtn) { await nextBtn.click(); await wait(p, 1500); }
  d = await db(p); expect((d.appraisal_views || []).some(v => v.property_id === L5.property_id) && d.properties.find(x => x.id === L5.property_id).profile_only === false && d.properties.length === seed().properties.length + 5, 'through the picker: the same record becomes the file, nothing copied');

  // ── 10. The database refuses what would hide a file or open a lead ──
  let r = await rpc(p, 'agent_property_shelve', { p_id: L2.property_id, p_action: 'remove' });
  expect(r.err && /lead's property/.test(r.err), 'a lead\'s property is never put in Removed: ' + r.err);
  r = await p.evaluate(async () => { const x = await window.supabase.createClient('x', 'y').from('properties').update({ profile_only: true }).eq('id', 'P2'); return x.error ? x.error.message : null; });
  expect(/can't be made profile only/.test(String(r)), 'a file is never made profile only by a direct write');
  r = await p.evaluate(async () => { const x = await window.supabase.createClient('x', 'y').from('leads').insert({ kind: 'buyer', place: 'x' }); return x.error ? x.error.message : null; });
  expect(/permission denied/.test(String(r)), 'nobody writes a lead directly');
  await A.ctx.close();

  // ── 11. A vendor (signed in with the found email) reaches none of it ──
  A = await mk(390, 'light'); p = A.p;
  const dbAfter = d;
  await signIn(p, 'owner.one@example.com', dbAfter); await go(p, '', 1000);
  r = await rpc(p, 'agent_leads', {}); expect(r.err && /Agent only/.test(r.err), 'a vendor can\'t list leads');
  r = await rpc(p, 'agent_person_get', { p_contact: c1.id }); expect(!!r.err, 'nor read a person');
  r = await p.evaluate(async () => { const c = window.supabase.createClient('x', 'y'); const a = await c.from('leads').select('*'), b = await c.from('properties').select('id'); return [(a.data || []).length, (b.data || []).map(x => x.id)]; });
  expect(r[0] === 0 && !r[1].includes(L2.property_id), 'a vendor reads no lead and no lead\'s property: ' + JSON.stringify(r));
  await A.ctx.close();

  // ── 12. 390 px in light and dark: no sideways scroll on every new page ──
  for (const scheme of ['light', 'dark']) {
    A = await mk(390, scheme); p = A.p; await signIn(p, AGENT, dbAfter);
    for (const addr of ['leads', 'leads/new', 'leads/' + L2.id, 'leads/' + L3.id, 'people/' + c1.id, '']) {
      await go(p, addr, 1200);
      if (addr === 'leads/' + L2.id) { await p.click('#ppNone').catch(() => null); for (const f of await p.$$('#ldPage details.pf-edit')) await f.evaluate(x => { x.open = true; }); }
      expect(!(await side(p)), `${scheme} ${addr || '(home)'}: no sideways scroll at 390 px`);
    }
    await go(p, '', 1000); await p.click('#pSoon summary'); await wait(p, 200);
    expect(/Desktop analysis/.test(await txt(p, '#pSoon')), scheme + ': Home keeps the Coming soon items in a fold');
    await go(p, 'processes', 1000); expect((await at(p)) === '/portal/', scheme + ': the old Processes address opens Home');
    await go(p, 'leads/' + L2.id, 1200); await shot(p, 'place_only_390_' + scheme);
    await A.ctx.close();
  }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { errs.push('crashed: ' + e.stack); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(0); });
