// 059: Leads pass 1, with full contact and property profiles (Tim, 4 to 6 December 2026), against the mock database, with invented
// sample data only ("Owner One", "12 Sample Place"). Covers: quick capture (a seller with an address, a found email and a screenshot;
// a place only; a buyer); council facts filling the lead's property profile by themselves, never ticked; enriching (a contact avenue,
// notes and what they want, the people around them, what they own); a touch in one tap and the next step on Home's Needs you; close and
// reopen; lead to contact (People, the LockedOn tick); a First visit started from a lead (its owners offered at "Who's here", a found
// email never carried) and an appraisal started from a lead and through the "Already on file" picker, each making the SAME property
// the file; that a lead's property appears in no list of files (Properties, Home, People, Forms, Draft an offer) and is marked "On your
// leads" in the pickers; that nothing on a lead writes the lists that open a vendor's page, and a vendor reaches none of it; the menu
// and the old Processes address; and no sideways scroll at 390 px in light and dark.
const plus = require('./add-kit.js');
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
  // a contact on no file and no lead (a solicitor typed in some day): on People since 099, which lists everyone he has a record of
  crm_contacts: [{ id: 'CX', kind: 'person', display_name: 'Solicitor Sample', legal_name: 'Solicitor Sample', status: 'active', marketing_consent: 'unknown', aml_status: 'none', created_at: now, updated_at: now }],
  // a note on an address from before any lead (the Sales library's own): it stays at its address
  property_notes: [{ id: 'N0', prop_key: '30 note st|kenmure', body: 'Old note from the Sales library', audience: 'private', created_by: 'agent-test@example.com', created_at: now, updated_at: now, removed_at: null }],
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
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    p.on('dialog', d => d.accept());
    return { ctx, p };
  };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const wait = (p, ms) => p.waitForTimeout(ms || 700);
  const signIn = async (p, email, s) => { await p.goto(PB); await p.evaluate(([s, e, ag, cr]) => { localStorage.clear(); localStorage.setItem('mreLeadsView', '{"view":"list","show":"all"}'); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: e === ag ? 'agent-1' : 'v-1', email: e } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', JSON.stringify(cr)); }, [s || seed(), email, AGENT, { '12 sample place kenmure dunedin': COUNCIL }]); };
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
  expect(JSON.stringify(await p.$$eval('#pNav a', l => l.map(a => a.textContent.trim()))) === JSON.stringify(['Home', 'Properties', 'People', 'Prospecting', 'Documents']), 'the menu: Prospecting in the Processes place, holding Leads, and the Diary after Home (100)');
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
  expect(L1 && L1.kind === 'seller' && (await at(p)) === '/portal/people/' + L1.contact_id + '/goals/' + L1.id, 'saved, and the person\'s one page opens with this goal open, at its own address (105): ' + JSON.stringify(out.capture));
  const P1L = L1 && L1.property_id, lp = d.properties.find(x => x.id === P1L);
  expect(lp && lp.profile_only === true && lp.address === '12 Sample Place, Kenmure, Dunedin', 'the lead has a real property record, marked profile only');
  const c1 = d.crm_contacts.find(c => c.id === L1.contact_id);
  expect(c1 && c1.relationship === 'lead' && c1.display_name === 'Owner One', 'the person is in the person record, as a lead');
  const em = d.crm_contact_methods.find(m => m.contact_id === c1.id && m.kind === 'email');
  expect(em && em.got === 'found' && em.found_where === 'Facebook profile', 'the email is marked found, with where');
  // (061) a lead's people each have their own agent-only person_links row ('lead_person'), so the First visit files them by their record
  expect(accessRows(d, P1L) === 0 && !(d.person_links || []).some(l => !['lead', 'lead_person'].includes(l.source) && l.property_id === P1L), 'NOTHING on the lead is written to the lists that open a vendor page');
  // the screenshot went to the one store, on the lead's property, as a never-shared kind
  await p.waitForFunction(pid => (JSON.parse(localStorage.getItem('mockdb')).property_documents || []).some(x => x.property_id === pid), P1L, { timeout: 15000 }).catch(() => null);
  d = await db(p); const shotDoc = (d.property_documents || []).find(x => x.property_id === P1L);
  expect(shotDoc && shotDoc.kind === 'Post or listing screenshot' && !shotDoc.shared_at, 'the screenshot is filed on the lead\'s property as a post or listing screenshot: ' + JSON.stringify(shotDoc && shotDoc.kind));

  // ── 2. It fills itself: the council lookup ran, and its values are on the lead's property profile as council values, not ticked ──
  await go(p, 'properties/' + P1L, 1800);   // 105: the home's half is on the home's one page
  d = await db(p);
  const cv = (d.property_fact_values || []).filter(f => f.property_id === P1L && f.source === 'council');
  const ticked = (d.property_profile || []).filter(x => x.property_id === P1L && x.ticked);
  const lpNow = d.properties.find(x => x.id === P1L);
  const chosenCouncil = (d.property_profile || []).filter(x => x.property_id === P1L && cv.some(f => f.id === x.value_id));
  out.council = { values: cv.map(f => f.key), ticked: ticked.length, chosen: chosenCouncil.length, row: [lpNow.title_ref, lpNow.legal_description, (lpNow.description || {}).pLand] };
  expect(cv.length === 3 && !ticked.length && !chosenCouncil.length, '(review) council values recorded beside, none chosen or ticked for him: ' + JSON.stringify(out.council));
  expect(out.council.row.every(v => v == null), '(review) the property row is unchanged: no title, legal description or land area written by itself: ' + JSON.stringify(out.council.row));
  out.profileText = await txt(p, '#ldProfile');
  expect(/OT1A\/100/.test(out.profileText) && /Council records, \d{1,2} [A-Z][a-z]{2} \d{4}/.test(out.profileText) && !/Use this|No value chosen|\d{4}-\d{2}-\d{2}/.test(out.profileText) && /Capital value/.test(out.profileText), 'the profile still shows what came back, one source line in "6 Dec 2026" form, no per-row Use this or "No value chosen" (Accept does that): ' + out.profileText.slice(0, 200));
  expect(/Public records: 3 found, none used yet/.test(await txt(p, '#ldCouncilSum')) && !!(await p.$('#ldCouncil [data-cr-use]')), 'one Accept step, folded under what came back');
  await go(p, 'leads/' + L1.id, 1500);
  expect(/Found, not given\. Call, letter or message first\./.test(await txt(p, '#ppCard')), 'the found email shows Tim\'s hint');
  expect((await txt(p, '[data-pf-name]')).trim() === 'Owner One' && !!(await p.$(`[data-goal="${L1.id}"][open] #ldPage`)), 'the lead\'s old address opens the person, with that goal open');
  await shot(p, 'lead_390');

  // ── 3. Enrich at the desk: an avenue, notes and what they want, someone around them, a property they own ──
  await plus(p, '#ppAddM'); await p.selectOption('#ppMKind', 'social'); await p.fill('#ppMLabel', 'Messenger'); await p.fill('#ppMValue', 'owner.one.sample');
  await p.check('input[name="ppMGot"][value="found"]'); await p.fill('#ppMWhere', 'Kenmure community group'); await p.click('#ppMSave'); await wait(p, 900);
  expect(/Messenger/.test(await txt(p, '#ppCard')) && /owner\.one\.sample/.test(await txt(p, '#ppCard')), 'a social avenue with its platform');
  await plus(p, '#ppEdit'); await p.fill('#ppNotes', 'Met at the school fair'); await p.fill('#ppMot', 'Moving north'); await p.fill('#ppTime', 'Before winter'); await p.fill('#ppHope', '850,000');
  await wait(p, 1500); await p.click('#ppEdit > summary'); await wait(p, 1500);   // 113: saved as he types; the words on the page follow when the fold is shut
  expect(/Moving north/.test(await txt(p, '#ppCard')) && /\$850,000/.test(await txt(p, '#ppCard')), 'what they want, as a seller');
  d = await db(p);
  const prof = (d.crm_profiles || []).find(x => x.contact_id === c1.id && x.profile_type === 'seller');
  expect(prof && prof.property_id === null, 'a lead\'s want is saved with no property');
  expect(!(d.qa_answers || []).some(a => a.source === 'seller_profile' && a.property_id), 'qa_from_profile: nothing second-hand reaches the property\'s answers');
  await go(p, 'properties/' + P1L, 1500);
  await plus(p, '#ldAddP'); await p.selectOption('#ldPAs', 'partner'); await p.fill('#ldPName', 'Partner One'); await p.fill('#ldPPhone', '021 555 0101'); await p.click('#ldPSave'); await wait(p, 900);
  expect(/Partner One/.test(await txt(p, '#ldPeople')) && /Partner/.test(await txt(p, '#ldPeople')), 'the partner is their own person on the lead');
  // (061) another owner is added on the goal with their part ("Add someone and their part"), no longer in the people-around fold
  await plus(p, '#ldGpAdd'); await p.selectOption('#lgpPart', 'co_owner'); await p.fill('#lgpName', 'Owner Two'); await p.fill('#lgpEmail', 'owner.two@example.com'); await p.click('#lgpSave'); await wait(p, 900);
  await go(p, 'leads/' + L1.id, 1500);
  await plus(p, '#ppAddOwn'); await p.fill('#ppOAddr', '3 Former Street, Liberton, Dunedin'); await p.uncheck('#ppONow'); await p.fill('#ppOFrom', '2015-02-01'); await p.fill('#ppOTo', '2020-06-30'); await p.click('#ppOSave'); await wait(p, 900);
  out.owns = await txt(p, '#ppOwns');
  expect(/3 Former Street/.test(out.owns) && /Owned before/.test(out.owns) && /Relab, typed by you/.test(out.owns), 'everything they own, with the source: ' + out.owns);
  d = await db(p);
  const former = d.properties.find(x => x.address === '3 Former Street, Liberton, Dunedin');
  expect(former && former.profile_only === true, 'an owned property is a profile-only property, not a file');
  expect(accessRows(d, P1L) === 0, 'still no access rows for the lead\'s people');

  // ── 4. Work it: a touch in one tap, the next step on Home's Needs you, Done ──
  await p.fill('#ldTouchSum', 'Nobody home, left a card'); await p.click('[data-touch="door_knock"]'); await wait(p, 900);
  expect(/Door knock/.test(await txt(p, '#ppDiary')) && /left a card/.test(await txt(p, '#ppDiary')), 'a door knock logged in one tap');
  d = await db(p); expect((d.crm_communications || []).length === 1 && (d.crm_communication_links || [])[0].lead_id === L1.id && !(d.email_log || []).length, 'the touch is a record only: nothing sent');
  await plus(p, '#ldStepFold'); await p.fill('#ldStepT', 'Call after the open home'); await p.fill('#ldStepD', nzToday()); await p.click('#ldStepSave'); await wait(p, 900);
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
  expect(L2 && d.properties.find(x => x.id === L2.property_id).address === '' && /owner not known yet/.test(await txt(p, '#ppNone')), 'a place-only lead: its profile-only property with no address, "Owner not known"');
  expect(/looked up once there is a street address/.test(await txt(p, '#ldCouncilSum')) && /An appraisal needs the street address/.test(await txt(p, '#ldWork')) && !(await p.$('[data-ldstart="ap"]')), 'no lookup and no appraisal without a street address');
  await p.click('#ldCloseFold summary'); await p.check('input[name="ldWhy"][value="no_reply"]'); await p.click('#ldCloseGo'); await wait(p, 900);
  expect(/Closed: No reply/.test(await txt(p, '.ld-sub')) && !!(await p.$('#ldReopen')), 'closed with a reason');
  await go(p, 'leads'); expect(!(await p.$(`#ldRows li[data-lead="${L2.id}"]`)) && !!(await p.$(`#ldClosed li[data-lead="${L2.id}"]`)) && /No reply/.test(await txt(p, '#ldClosed')), 'under Closed on Leads, with its reason');
  await go(p, 'leads/' + L2.id); await p.click('#ldReopen'); await wait(p, 900);
  d = await db(p); expect(d.leads.find(l => l.id === L2.id).status === 'open', 'reopened');
  await go(p, 'leads/new'); await p.click('[data-ldfrom="person"]'); await p.check('input[name="ldKind"][value="buyer"]'); await wait(p, 200);
  expect(!(await p.isVisible('#ldSignRow')) && /filed with the person: add their name/.test(await txt(p, '#ldBuyerNote')), 'a buyer (099: chosen under A person): no signs, and a short note on where a photo goes');
  await p.fill('#ldPlace', 'Mornington, Kenmure'); await p.fill('#ldNotes', 'Wants 3 bedrooms and a garage'); await p.click('#ldSave'); await wait(p, 1200);
  d = await db(p); const L3 = d.leads.find(l => l.kind === 'buyer');
  // (Lead photos part 2, 063) a buyer goal with nobody on it yet asks who it is before anything can be filed with them
  expect(L3 && L3.property_id === null && /Add who this is to file photos and documents here/.test(await txt(p, '#ldPage')) && !(await p.$('#ldStrip')), 'a buyer lead has no property, and asks who it is before files');
  await go(p, 'leads'); await p.click('[data-ldtab="buyer"]'); await wait(p, 500);
  expect(/Mornington, Kenmure/.test(await txt(p, '#ldRows')) && /Name not known/.test(await txt(p, '#ldRows')), 'the Buyers chip lists the buyer');
  await p.click('[data-ldtab="buyer"]'); await wait(p, 300);   // 099: the choice is kept on the phone, so a second tap takes it off

  // ── 6. A lead's property appears in no list of property files; the pickers say "On your leads" ──
  await go(p, 'properties', 1200);
  out.propsList = await p.$$eval('li[data-prop]', l => l.map(x => x.dataset.prop));
  out.propKinds = await p.$$eval('li[data-prop]', l => l.map(x => [x.dataset.prop, (x.querySelector('.lt-kind') || {}).textContent || '']));
  expect(JSON.stringify(out.propKinds.filter(x => x[1] === 'Lead').map(x => x[0]).sort()) === JSON.stringify([P1L, L2.property_id].sort()) && out.propsList.length === 4 && !out.propsList.includes(former.id), 'Properties (105): the files, and the homes with a lead, each marked Lead; never a place someone used to own: ' + JSON.stringify(out.propKinds));
  await go(p, 'people', 1200); out.people = await txt(p, '#pPeopleList');
  expect(/Owner One/.test(out.people) && /Vendor Three/.test(out.people) && (await p.$$eval('#pPeopleList li', l => l.filter(x => /Owner One/.test(x.textContent)).every(x => x.querySelector('.lt-kind').textContent === 'Lead'))), '099: People shows leads too, marked Lead: ' + out.people);
  await p.click('[data-tf="who"][data-v="contact"]'); await wait(p, 200); expect(!/Owner One|Partner One|Kenmure|12 Sample Place/.test(await txt(p, '#pPeopleList')), 'and nobody still a lead under Contacts'); await p.click('[data-tf="who"][data-v="all"]'); await wait(p, 200);
  await go(p, 'processes/forms'); expect(!/12 Sample Place/.test(await txt(p, '#pForms')), 'Forms: no lead');
  await go(p, 'processes/offer', 1200); expect(!/12 Sample Place|Kenmure/.test(await txt(p, '#main')), 'Draft an offer: no lead');
  await go(p, 'processes/first-visit', 1200); await p.fill('#fvAddr', '12 Sample Place'); await wait(p, 300);
  expect(/On your leads/.test(await txt(p, '#fvMatches')), 'First visit: the match says "On your leads"');
  await go(p, 'processes/appraisal', 1200); await p.fill('#plAddr', '12 Sample Place, Kenmure'); await p.dispatchEvent('#plAddr', 'input'); await wait(p, 400);
  expect(/On your leads/.test(await txt(p, '#plMatches')), 'Questions before we meet: the match says "On your leads"');
  await go(p, 'properties/' + P1L, 1200);
  expect((await at(p)) === '/portal/properties/' + P1L && /Lead/.test(await txt(p, '#hmTag')) && /Owner One/.test(await txt(p, '[data-pf-people]')), 'a lead\'s property has its own one page (105), tagged Lead, with its people: ' + (await at(p)));
  await go(p, 'properties/' + former.id, 1000);
  expect(/no lead on it and no property file/.test(await txt(p, '#hmStart')) && !!(await p.$('#hmStartGo')), 'a place someone owned (no lead) says so, and can start one');

  // ── 7. Lead to contact: People, the LockedOn tick; the lead stays, Connected ──
  await go(p, 'leads/' + L1.id, 1200); await p.click('#pfConnect'); await wait(p, 900);
  d = await db(p);
  expect(d.crm_contacts.find(c => c.id === c1.id).relationship === 'contact' && d.crm_contacts.find(c => c.id === c1.id).temperature === 'dormant', 'connected: the person is a contact, dormant');
  expect(d.crm_contacts.find(c => c.display_name === 'Partner One').relationship === 'lead', 'the people around them stay as they were');
  await p.check('#ldLocked'); await wait(p, 900); d = await db(p);
  expect(!!d.leads.find(l => l.id === L1.id).lockedon_added_at && /Added to LockedOn/.test(await txt(p, '.ld-lo')), 'the LockedOn tick with its date (nothing is sent to LockedOn)');
  await go(p, 'leads'); expect(!/Owner One/.test((await txt(p, '#ldRows .lt-go')) || '') && !(await p.$(`#ldRows [data-person="${c1.id}"]`)) && /12 Sample Place/.test(await txt(p, '#ldRows')), '105: connected, their tile leaves Leads; the home stays, under the co-owner who is still a lead: ' + (await txt(p, '#ldRows')));
  await go(p, 'people', 1200); expect(/Owner One/.test(await txt(p, '#pPeopleList')) && !!(await p.$(`#pPeopleList a[data-plink="people/${c1.id}"]`)), 'People gains the contact, and the name opens their profile');
  await p.click(`#pPeopleList a[data-plink="people/${c1.id}"]`); await wait(p, 1000);
  expect((await at(p)) === '/portal/people/' + c1.id && /Moving north/.test(await txt(p, '#ppCard')) && /3 Former Street/.test(await txt(p, '#ppCard')) && /Partner One/.test(await txt(p, '#ppPage')) && /Door knock/.test(await txt(p, '#ppPage')), 'people/<id>: the same person half of the profile page');
  await shot(p, 'person_390');

  // ── 8. A First visit from the lead: its owners offered at "Who's here" (given email only); the SAME property becomes the file ──
  await go(p, 'leads/' + L1.id, 1200);
  // (review) asked once, in the page, before it happens; Not yet changes nothing
  await p.click('[data-ldstart="fv"]'); await wait(p, 200);
  expect((await p.isVisible('#ldStartAsk')) && /Start a first visit\? This makes it a property file\./.test(await txt(p, '#ldStartQ')), 'starting a First visit asks first, in the page');
  await p.click('#ldStartNo'); await wait(p, 200); d = await db(p);
  expect(!(await p.isVisible('#ldStartAsk')) && new RegExp('^/portal/people/[^/]+/goals/' + L1.id + '$').test(await at(p)) && !(d.first_visits || []).length, 'Not yet: nothing started');
  await p.click('[data-ldstart="fv"]'); await wait(p, 200); await p.click('#ldStartGo'); await wait(p, 2500);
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
  const relBefore2 = (await db(p)).crm_contacts.find(c => c.id === ownerTwo.contact_id).relationship;
  await p.evaluate(() => localStorage.removeItem('callLog'));
  await p.click(`[data-fvlead="${ownerTwo.contact_id}"]`); await wait(p, 600);
  await p.click('#fvSendNow').catch(() => null); await wait(p, 2500);
  d = await db(p);
  out.pp = (d.property_people || []).filter(x => x.property_id === P1L).map(x => [x.legal_name, x.email]);
  expect(d.crm_contacts.find(c => c.id === ownerTwo.contact_id).relationship === relBefore2 && !(await p.evaluate(() => JSON.parse(localStorage.getItem('callLog') || '[]'))).includes('rpc:agent_lead_met'), '(7 Dec, Tim\'s rule) "Here" at the First visit changes nothing about who they are and makes no agent_lead_met call')
  expect(out.pp.length === 1 && out.pp[0][1] === 'owner.two@example.com', 'Tim\'s tap is the moment a property_people row is first written: ' + JSON.stringify(out.pp));
  await go(p, 'leads'); expect(!(await p.$(`#ldRows li[data-lead="${L1.id}"]`)) && /Now a property file/.test(await txt(p, `#ldClosed li[data-lead="${L1.id}"]`)) && !!(await p.$(`#ldClosed li[data-lead="${L1.id}"] a[data-plink="properties/${P1L}"]`)), 'the lead leaves the list and points at the file');
  await go(p, 'properties', 1200); expect((await p.$$eval('li[data-prop]', l => l.map(x => x.dataset.prop))).includes(P1L), 'and the file is on Properties');

  // (review) agreement page 1, opened now the lead is a file, shows no council value he did not use
  await go(p, 'properties/' + P1L + '/agreement/new', 1500);
  out.agPage1 = [await p.inputValue('#t_title').catch(() => 'missing'), await p.inputValue('#t_pLand').catch(() => 'missing')];
  expect(out.agPage1[0] === '' && out.agPage1[1] === '', 'agreement page 1 has no council title or land area he did not use: ' + JSON.stringify(out.agPage1));
  await go(p, '', 800);

  // ── 9. An appraisal from a lead (its button), and one through the "Already on file" picker ──
  await go(p, 'leads/new'); await p.fill('#ldPlace', '4 Example Road, Kenmure, Dunedin'); await p.click('#ldSave'); await wait(p, 1200);
  d = await db(p); const L4 = d.leads.find(l => l.place === '4 Example Road, Kenmure, Dunedin');
  await p.click('[data-ldstart="ap"]'); await wait(p, 200);
  expect(/Start an appraisal report\? This makes it a property file\./.test(await txt(p, '#ldStartQ')), 'starting an appraisal asks first');
  await p.click('#ldStartGo'); await wait(p, 1200);
  expect((await p.inputValue('#qlAddr')) === '4 Example Road, Kenmure, Dunedin', 'the home from his lead is there already');
  await p.fill('#qlN0', 'Jo Sample'); await p.click('#qlNext'); await wait(p, 1500);
  d = await db(p); expect((d.appraisal_views || []).some(v => v.property_id === L4.property_id) && d.properties.find(x => x.id === L4.property_id).profile_only === false && !!d.leads.find(l => l.id === L4.id).became_file_at, 'the appraisal makes the lead\'s property the file');
  await go(p, 'leads/new'); await p.fill('#ldPlace', '5 Example Road, Kenmure, Dunedin'); await p.click('#ldSave'); await wait(p, 1200);
  d = await db(p); const L5 = d.leads.find(l => l.place === '5 Example Road, Kenmure, Dunedin');
  await go(p, 'appraisals/new', 1200); await p.fill('#qlAddr', '5 Example Road, Kenmure'); await p.dispatchEvent('#qlAddr', 'input'); await wait(p, 400);
  expect(/On your leads/.test(await txt(p, '#qlMatch')), 'New appraisal\'s picker: "On your leads"');
  await p.click(`[data-ql-prop="${L5.property_id}"]`); await wait(p, 1500);
  await p.fill('#qlN0', 'Jo Sample'); await p.click('#qlNext'); await wait(p, 1500);
  d = await db(p); expect((d.appraisal_views || []).some(v => v.property_id === L5.property_id) && d.properties.find(x => x.id === L5.property_id).profile_only === false && d.properties.length === seed().properties.length + 5, 'through the picker: the same record becomes the file, nothing copied');

  // ── 9b. After the review: names not known, the person to connect with replaced, matching at capture, a Removed file's address,
  //       the marks, a lead at a file, notes moving with the address, People ──
  const cap = async (o, ms) => { const r = await rpc(p, 'agent_lead_create', { p: o }); if (r.err) errs.push('capture refused: ' + r.err + ' ' + JSON.stringify(o)); return r.data || {}; };
  const cName = async id => (await db(p)).crm_contacts.find(c => c.id === id) || {};
  let r0 = await cap({ kind: 'seller', place: 'Phone only', phone: '021 555 0102' });
  let pc0 = await cName(r0.person.contact_id); expect(pc0.display_name === '' && !/555/.test(pc0.display_name), '(review) a phone-only capture: a person whose name is not known, never named after the number');
  await go(p, 'leads/' + r0.id, 1000); expect(/Name not known/.test(await txt(p, '#ppCard')) && /021 555 0102/.test(await txt(p, '#ppCard')), 'shown "Name not known", with the phone as a way to reach them');
  r0 = await cap({ kind: 'seller', place: 'Email only', email: 'only.email@example.com', email_got: 'found', email_where: 'Relab' });
  pc0 = await cName(r0.person.contact_id); expect(pc0.display_name === '', '(review) an email-only capture is not named after the email');
  r0 = await cap({ kind: 'buyer', place: 'Social only', social: 'social.only.sample', social_label: 'Instagram' });
  pc0 = await cName(r0.person.contact_id); d = await db(p);
  expect(pc0.display_name === '' && d.crm_contact_methods.some(m => m.contact_id === pc0.id && m.kind === 'social' && m.label === 'Instagram'), '(review) a social-only capture: Name not known, the platform kept');
  // the person to connect with, replaced: the first one is no longer an owner from this lead
  const rr = await cap({ kind: 'seller', address: '40 Swap Street, Kenmure, Dunedin', name: 'First Person', email: 'first.person@example.com' });
  await rpc(p, 'agent_lead_person', { p_id: rr.id, p: { as: 'main', name: 'Second Person', email: 'second.person@example.com' } });
  let off2 = (await rpc(p, 'agent_lead_people_for', { p_property: rr.property_id })).data || [];
  expect(off2.length === 1 && off2[0].name === 'Second Person', '(review) "instead": the first person is no longer offered at the First visit: ' + JSON.stringify(off2.map(x => x.name)));
  await rpc(p, 'agent_lead_connect', { p_id: rr.id });
  expect((await cName(rr.person.contact_id)).relationship === 'lead', '(review) and does not become a contact on connect');
  // matching at capture: written another way, a second record only after "It's a different property"
  await go(p, 'leads/new', 1200);
  await p.fill('#ldPlace', '4 Example Rd, Kenmure, Dunedin'); await p.dispatchEvent('#ldPlace', 'input'); await wait(p, 300);
  expect(/On a person's profile|On your leads|Possibly on file|Already on file/.test(await txt(p, '#ldMatches')), '(review) quick capture offers the match: ' + (await txt(p, '#ldMatches')));
  const nLeads0 = (await db(p)).leads.length; await p.click('#ldSave'); await wait(p, 600);
  expect((await db(p)).leads.length === nLeads0 && (await at(p)) === '/portal/leads/new' && (await p.inputValue('#ldPlace')) === '4 Example Rd, Kenmure, Dunedin', '(review) not saved while it looks like one on record; nothing typed is lost');
  r0 = await rpc(p, 'agent_lead_create', { p: { kind: 'seller', address: '4 Example Rd, Kenmure, Dunedin' } });
  expect(r0.err && /looks like one on record/.test(r0.err), '(review) the database refuses it the same way: ' + r0.err);
  if (await p.$('#ldDiffer')) { await p.click('#ldDiffer'); await wait(p, 200); await p.click('#ldSave'); await wait(p, 1200); }
  expect((await db(p)).leads.length === nLeads0 + 1, '(review) after "It\'s a different property" it saves a second record');
  // a failed save keeps every word
  await go(p, 'leads/new', 1000); await p.fill('#ldPlace', 'Signal test'); await p.fill('#ldNotes', 'Typed on a weak signal');
  await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_lead_create')); await p.click('#ldSave'); await wait(p, 600); await p.evaluate(() => localStorage.removeItem('mockFailRpc'));
  // (060, Tim 7 Dec 2026 "Yes. Save offline") a save that fails for want of signal is kept on this phone with every word, said plainly,
  // and the form is ready for the next one (no-signal.test.js covers the sending); here it is then taken off the phone
  const keptNow = await p.evaluate(() => new Promise(res => { const r = indexedDB.open('mre-capture', 1); r.onsuccess = () => { try { const q = r.result.transaction('captures').objectStore('captures').getAll(); q.onsuccess = () => res(q.result); } catch (_) { res([]); } }; r.onerror = () => res([]); }));
  expect(keptNow.length === 1 && keptNow[0].p.notes === 'Typed on a weak signal' && /Kept on this phone/.test(await txt(p, '#ldNew')) && (await p.inputValue('#ldNotes')) === '', '(review, 060) a failed save keeps every word on the phone and says so');
  await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_lead_create'));   // so it does not send by itself while it is taken off
  if (await p.$('[data-capbox] details.cap-fold')) { await p.click('[data-capbox] details.cap-fold summary'); }
  await p.evaluate(k => { const b = document.createElement('button'); b.dataset.capDrop = k; b.hidden = true; document.body.appendChild(b); b.click(); }, keptNow[0] && keptNow[0].key); await wait(p, 500);
  await p.evaluate(() => localStorage.removeItem('mockFailRpc'));
  // a lead captured at an address that is already a property file is "Now a property file" at once, and points at it
  r0 = await cap({ kind: 'seller', address: '3 Example Road, Pine Hill, Dunedin', notes: 'Neighbour says they might sell again' });
  d = await db(p); expect(!!d.leads.find(l => l.id === r0.id).became_file_at && r0.property_id === 'P1', '(review) a lead at a file is "Now a property file" at once');
  await go(p, 'leads', 1000); expect(/Now a property file/.test(await txt(p, `#ldClosed li[data-lead="${r0.id}"]`)) && !!(await p.$(`#ldClosed li[data-lead="${r0.id}"] a[data-plink="properties/P1"]`)), 'and Leads points at the file');
  // marks: a place only on someone's "Everything they own" says so
  await go(p, 'processes/first-visit', 1200); await p.fill('#fvAddr', '3 Former Street'); await wait(p, 300);
  expect(/On a person's profile/.test(await txt(p, '#fvMatches')), '(review) a place on a person\'s profile is marked so, not "On your leads"');
  // place notes from a lead move with its property when the address is corrected; one from before the lead stays
  const rn = await cap({ kind: 'seller', address: '30 Note Street, Kenmure, Dunedin' });
  await rpc(p, 'agent_lead_note', { p_id: rn.id, p_body: 'Written from the lead' });
  r0 = await rpc(p, 'agent_lead_save', { p_id: rn.id, p: { address: '32 Note Street, Kenmure, Dunedin' } });
  d = await db(p); out.notesMoved = d.property_notes.map(n => [n.body, n.prop_key]);
  expect(d.property_notes.find(n => n.id === 'N0').prop_key === '30 note st|kenmure' && d.property_notes.find(n => n.body === 'Written from the lead').prop_key === '32 note st|kenmure', '(review) the lead\'s note moved; the older one stayed: ' + JSON.stringify(out.notesMoved));
  // People: what it listed before, plus everyone else on record (099), an unlinked contact included, once each
  await go(p, 'people', 1200); out.people2 = await txt(p, '#pPeopleList');
  expect(/Solicitor Sample/.test(out.people2) && (out.people2.match(/Owner One/g) || []).length === 1 && /Vendor Three/.test(out.people2), '099: People lists everyone on record, once: ' + out.people2);
  await go(p, 'people/' + c1.id, 1000); expect(!/3 Example Road/.test(await txt(p, '#ppOwns')), '(review) "Everything they own" lists owner links only');
  // a Removed file's address: said at capture with the date; Bring back says a lead now has it, and links the lead
  r0 = await rpc(p, 'agent_property_shelve', { p_id: 'P2', p_action: 'remove' }); expect(!r0.err, 'a file removed for the next check: ' + r0.err);
  await go(p, 'leads/new', 1500); await p.fill('#ldPlace', '9 Trial Terrace, Liberton, Dunedin'); await p.dispatchEvent('#ldPlace', 'input'); await wait(p, 300);
  out.wasFile = await txt(p, '#ldWasFile');
  expect(/was a property file you removed on/.test(out.wasFile) && /until/.test(out.wasFile), '(review) capture says the address was a removed file, with the date: ' + out.wasFile);
  await p.click('#ldSave'); await wait(p, 1200);
  await go(p, 'properties', 1200); await p.click('[data-filter="removed"]'); await wait(p, 600); await p.click('[data-pback="P2"]'); await wait(p, 900);
  out.backMsg = await txt(p, '#pOffList');
  expect(/A lead now has this address/.test(out.backMsg) && !!(await p.$('#pOffList a[data-plink^="leads/"]')), '(review) Bring back says a lead now has the address, and links it: ' + out.backMsg);

  // ── 9c. Second review: a found mark never lands on a vendor's own email; a former owner stays former; the lead page of a file;
  //       the weak-signal way out at capture; a nameless person met at the First visit; "since" ──
  // a vendor on a file, their email unmarked (it came from the file): what they read before
  await p.evaluate(() => { const d = window.__mockDB, t = new Date().toISOString();
    d.crm_contacts.push({ id: 'VV', kind: 'person', display_name: 'Vendor Four', legal_name: 'Vendor Four', status: 'active', marketing_consent: 'unknown', aml_status: 'none', relationship: 'contact', created_at: t, updated_at: t });
    d.crm_contact_methods.push({ id: 'VVM', contact_id: 'VV', kind: 'email', value: 'vendor.four@example.com', value_norm: 'vendor.four@example.com', is_primary: true, source: 'property_people', got: null, created_at: t });
    d.property_people.push({ id: 'PPV', property_id: 'P1', position: 2, legal_name: 'Vendor Four', pref_name: '', email: 'vendor.four@example.com', phone: '', user_id: null, role: 'owner', source: 'agreement', name_from: 'agreement', contact_id: 'VV' });
    (d.qa_answers ||= []).push({ id: 'VQ', question_key: 'motivation', property_id: 'P1', contact_id: 'VV', value: 'Moving north', source: 'prelisting', by_vendor: true, answered_at: t, recorded_by: 'vendor.four@example.com' });
    localStorage.setItem('mockdb', JSON.stringify(d)); });
  const vendorReads = async () => { const V = await mk(390, 'light'); const snap = await db(p); await signIn(V.p, 'vendor.four@example.com', snap); await go(V.p, '', 800);
    const n = await V.p.evaluate(async () => { const c = window.supabase.createClient('x', 'y'); const q = await c.from('qa_answers').select('id'), pr = await c.from('properties').select('id'); return JSON.stringify([(q.data || []).map(x => x.id).sort(), (pr.data || []).map(x => x.id).sort()]); }); await V.ctx.close(); return n; };
  const vBefore = await vendorReads();
  const vMark = async () => ((await db(p)).crm_contact_methods.find(m => m.contact_id === 'VV' && m.value_norm === 'vendor.four@example.com') || {}).got ?? null;
  // by capture: Tim names them on a lead with that email marked "I found these"
  const rv = await cap({ kind: 'seller', place: 'Vendor Four tip', name: 'Vendor Four', email: 'vendor.four@example.com', email_got: 'found', email_where: 'Facebook' });
  out.vCapture = { contact: rv.person && rv.person.contact_id, mark: await vMark() };
  expect(out.vCapture.mark === null, '(second review) capture leaves the vendor\'s unmarked email unmarked: ' + JSON.stringify(out.vCapture));
  if (rv.person && rv.person.contact_id === 'VV') { await go(p, 'leads/' + rv.id, 1200); expect(!(await p.$('#ppCard .ld-hint')), '(second review) an unmarked email shows no "Found, not given" hint'); }
  // by "Add a way to reach them" on their page
  await go(p, 'people/VV', 1200); await plus(p, '#ppAddM'); await p.selectOption('#ppMKind', 'email'); await p.fill('#ppMValue', 'vendor.four@example.com');
  await p.check('input[name="ppMGot"][value="found"]'); await p.fill('#ppMWhere', 'Relab'); await p.click('#ppMSave'); await wait(p, 1000);
  expect((await vMark()) === null, '(second review) "Add a way to reach them" leaves it unmarked: ' + (await vMark()));
  // after a join: a lead record holding the same email marked found, joined into theirs
  await p.evaluate(() => { const d = window.__mockDB, t = new Date().toISOString(); d.crm_contacts.push({ id: 'VJ', display_name: 'Vendor Four', relationship: 'lead', created_at: t });
    d.crm_contact_methods.push({ id: 'VJM', contact_id: 'VJ', kind: 'email', value: 'vendor.four@example.com', value_norm: 'vendor.four@example.com', is_primary: true, source: 'lead', got: 'found', found_where: 'Facebook', found_on: '2026-12-01', created_at: t });
    d.person_links.push({ id: 'VJL', contact_id: 'VJ', source: 'lead', source_id: 'LV', property_id: null, role: null, matched_by: 'new', doubt: 'Check', doubt_contact_id: 'VV' }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  r0 = await rpc(p, 'agent_person_link_resolve', { p_link: 'VJL', p_same: true });
  expect(!r0.err && (await vMark()) === null, '(second review) a join leaves it unmarked: ' + (r0.err || await vMark()));
  const vAfter = await vendorReads(); out.vendorReads = [vBefore, vAfter];
  expect(/P1/.test(vBefore) && vAfter === vBefore, '(second review) the vendor reads exactly what they read before: ' + JSON.stringify(out.vendorReads));
  // (third review) found never turns given by a capture or an add, whatever is sent; only "They've given me this now" on that avenue
  const rg = await cap({ kind: 'buyer', place: 'Given later', name: 'Given Later', email: 'given.later@example.com', email_got: 'found', email_where: 'Facebook' });
  const gc = rg.person.contact_id, gMark = async () => ((await db(p)).crm_contact_methods.find(m => m.contact_id === gc && m.value_norm === 'given.later@example.com') || {}).got;
  const rg2 = await cap({ kind: 'buyer', place: 'Given later again', name: 'Given Later', email: 'given.later@example.com' });   // the default: given
  expect(rg2.person && rg2.person.contact_id === gc && rg2.person.kept_found === true && (await gMark()) === 'found', '(third review) captured again with the default, it stays found and says so: ' + JSON.stringify([rg2.person, await gMark()]));
  r0 = await rpc(p, 'agent_contact_method', { p_contact: gc, p: { kind: 'email', value: 'given.later@example.com', got: 'given' } });
  expect(!r0.err && r0.data.kept_found === true && (await gMark()) === 'found', '(third review) added again as given, it stays found: ' + (await gMark()));
  await go(p, 'people/' + gc, 1200); await plus(p, '#ppAddM'); await p.selectOption('#ppMKind', 'email'); await p.fill('#ppMValue', 'given.later@example.com'); await p.click('#ppMSave');
  await p.waitForFunction(() => /You already have this as found/.test(document.body.textContent), null, { timeout: 4000 }).catch(() => null);
  expect(/You already have this as found/.test(await p.evaluate(() => document.body.textContent)) && (await gMark()) === 'found', '(third review) the page says "You already have this as found"');
  await wait(p, 600); const gm = (await db(p)).crm_contact_methods.find(m => m.contact_id === gc && m.value_norm === 'given.later@example.com');
  expect(!!(await p.$(`[data-mgiven="${gm.id}"]`)), '(third review) a found avenue has "They\'ve given me this now"');
  await p.click(`[data-mgiven="${gm.id}"]`); await wait(p, 1000);
  expect((await gMark()) === 'given' && !(await p.$(`[data-mgiven="${gm.id}"]`)), '(third review) Tim\'s own act makes it given: ' + (await gMark()));
  r0 = await rpc(p, 'agent_contact_method', { p_contact: 'VV', p: { given_now: true, id: 'VVM' } });
  expect(r0.err && (await vMark()) === null, '(third review) the act is for found avenues only: an unmarked one is left alone');
  // (third review) quick capture never writes onto a property file: the screenshot stays on the page, with the link
  const docs0 = ((await db(p)).property_documents || []).filter(x => x.property_id === 'P1').length, nL = (await db(p)).leads.length;
  await go(p, 'leads/new', 1500); await p.fill('#ldPlace', '3 Example Road, Pine Hill, Dunedin'); await p.dispatchEvent('#ldPlace', 'input'); await wait(p, 300);
  await p.click('[data-ld-prop="P1"]'); await wait(p, 200);
  await p.fill('#ldNotes', 'Words of the first capture'); await p.fill('#ldLink', 'https://example.com/post/first'); 
  await p.click('#ldWho summary'); await p.fill('#ldFrom', 'First group'); await p.fill('#ldName', 'Owner First'); await p.fill('#ldPhone', '021 555 0123');
  await p.setInputFiles('#ldShot', { name: 'post.png', mimeType: 'image/png', buffer: png }); await p.click('#ldSave'); await wait(p, 2500); d = await db(p);
  out.shotAtFile = { kept: await txt(p, '#ldShotKept'), img: !!(await p.$('#ldShotKept img')), link: !!(await p.$('#ldShotKept a[data-plink="properties/P1"]')), docs: (d.property_documents || []).filter(x => x.property_id === 'P1').length - docs0, leads: d.leads.length - nL, at: await at(p) };
  const lf = d.leads[d.leads.length - 1];
  expect(/property file/.test(out.shotAtFile.kept) && out.shotAtFile.img && out.shotAtFile.link && out.shotAtFile.docs === 0 && out.shotAtFile.leads === 1 && lf.property_id === 'P1' && !!lf.became_file_at, '(third review) at a file\'s address: lead saved, no document on the file, the screenshot kept on the page with the link: ' + JSON.stringify(out.shotAtFile));
  // (7 Dec) the kept view clears the form at once (the saved lead's words, address and picture are gone; the card keeps its own copy), Save is off
  // until his first input anywhere; nothing he then types or picks is ever cleared; the next capture carries only the new words
  expect(await p.isDisabled('#ldSave') && !!(await p.$('#ldShotKept img')), '(7 Dec) the kept view leaves Save off for that lead, and the card keeps its picture and links');
  const emptyNow = await p.evaluate(() => ['ldPlace', 'ldNotes', 'ldLink', 'ldFrom', 'ldName', 'ldPhone', 'ldShotName'].every(i => (document.getElementById(i).value || document.getElementById(i).textContent || '') === '') && !document.getElementById('ldShot').files.length);
  expect(emptyNow, '(7 Dec) after the kept view every field is already empty: the saved lead\'s words, address and file input');
  await p.fill('#ldNotes', 'New words only'); await wait(p, 200);
  expect(!(await p.isDisabled('#ldSave')) && !(await p.$('#ldShotKept')), '(7 Dec) his first input on any field (here notes) turns Save on and removes only the kept card');
  await p.fill('#ldPlace', '70 Fresh Street, Kenmure, Dunedin'); await p.dispatchEvent('#ldPlace', 'input'); await wait(p, 300);
  expect((await p.inputValue('#ldNotes')) === 'New words only' && (await p.inputValue('#ldPlace')) === '70 Fresh Street, Kenmure, Dunedin', '(7 Dec) notes typed first, address second: nothing he typed is cleared');
  const nL2 = (await db(p)).leads.length, docs1 = ((await db(p)).property_documents || []).length;
  await p.click('#ldSave'); await wait(p, 1800); d = await db(p);
  expect(d.leads.length === nL2 + 1 && ((d.property_documents || []).length === docs1) && /\/portal\/properties\//.test(await at(p)), '(7 Dec) the next capture saves normally, and the earlier screenshot went nowhere');
  const l2 = d.leads[d.leads.length - 1];
  expect(l2.notes === 'New words only' && !l2.link && !l2.came_from && !l2.contact_id && l2.property_id !== 'P1', '(7 Dec) the second lead carries only the new words, none of the first capture\'s: ' + JSON.stringify([l2.notes, l2.link, l2.came_from, l2.contact_id]));
  // a former owner named on a lead at the file's address stays a former owner
  await p.evaluate(() => { const d = window.__mockDB, t = new Date().toISOString(); d.crm_contacts.push({ id: 'FO', kind: 'person', display_name: 'Former Owner', relationship: 'contact', created_at: t, updated_at: t });
    d.crm_property_links.push({ id: 'FOL', contact_id: 'FO', property_id: 'P1', role: 'owner', is_current: false, started_on: '2010-01-01', ended_on: '2020-01-01', source: 'property_people', created_at: t, updated_at: t }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  const rf = await cap({ kind: 'seller', address: '3 Example Road, Pine Hill, Dunedin', notes: 'Former owner says it may sell' });
  r0 = await rpc(p, 'agent_lead_person', { p_id: rf.id, p: { as: 'main', contact_id: 'FO' } });
  const fol = (await db(p)).crm_property_links.find(x => x.id === 'FOL');
  expect(!r0.err && fol.is_current === false && fol.ended_on === '2020-01-01', '(second review) a link the file ended stays ended: ' + JSON.stringify([r0.err, fol]));
  await go(p, 'people/FO', 1200); out.foOwns = await txt(p, '#ppOwns');
  expect(/Owned before · 1 Jan 2010 to 1 Jan 2020|Owned before · .*2010 to .*2020/.test(out.foOwns) && !/Owns now/.test(out.foOwns), '(second review) "Owned before", from and to: ' + out.foOwns);
  // the lead page of a place that is a file: the sighting, its people and touches, and one link to the file
  await go(p, 'leads/' + rf.id, 1200);
  out.fileLead = { card: await txt(p, '#ldFileCard'), links: await p.$$eval('#ldPage a[data-plink="properties/P1"]', l => l.length), prop: !!(await p.$('#ldProp')), strip: !!(await p.$('#ldStrip')), seen: !!(await p.$('#ldSeen')), person: !!(await p.$('#ppCard')), touch: !!(await p.$('[data-touch="call"]')) };
  expect(out.fileLead.links === 1 && !out.fileLead.prop && !out.fileLead.strip && out.fileLead.seen && out.fileLead.person && out.fileLead.touch, '(second review) a file\'s goal on the person\'s page: none of the home\'s photos, documents, notes or profile; the sighting, people, touches and one link: ' + JSON.stringify(out.fileLead));
  r0 = await rpc(p, 'agent_lead_note', { p_id: rf.id, p_body: 'A note' }); expect(r0.err && /property file now/.test(r0.err), '(second review) a place note from a file\'s lead is refused: ' + r0.err);
  // "since": owns now, with a start and no end
  r0 = await rpc(p, 'agent_contact_owns', { p_contact: 'FO', p: { address: '50 Since Street, Kenmure, Dunedin', current: true, started_on: '2015-03-01' } });
  await go(p, 'people/FO', 1200); out.since = await txt(p, '#ppOwns');
  expect(/Owns now · since 1 Mar 2015|Owns now · since .*2015/.test(out.since) && !/ to( ·|$)/.test(out.since), '(second review) "Owns now · since <date>", no dangling "to": ' + out.since);
  // weak signal at capture: the records on file never arrived, the database refuses a loose match; the way out is right there
  await go(p, 'leads/new', 1500);
  await p.evaluate(() => { const d = window.__mockDB, t = new Date().toISOString(); d.properties.push({ id: 'PW', address: '5 Weak Road, Kenmure, Dunedin', ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', created_at: t, updated_at: t }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  await p.fill('#ldPlace', '5 Weak Rd, Kenmure, Dunedin'); await p.fill('#ldNotes', 'Words typed on a weak signal');
  const nW = (await db(p)).leads.length; await p.click('#ldSave'); await wait(p, 1200);
  out.weak = { msg: await txt(p, '#ldNew'), way: await p.isVisible('#ldRefDiff'), matches: await txt(p, '#ldMatches'), notes: await p.inputValue('#ldNotes'), n: (await db(p)).leads.length - nW };
  expect(/looks like one on record/.test(out.weak.msg) && out.weak.way && /5 Weak Road/.test(out.weak.matches) && out.weak.notes === 'Words typed on a weak signal' && out.weak.n === 0, '(second review) a refused loose match: re-read, the match shown, "It\'s a different property" beside it, nothing lost: ' + JSON.stringify(out.weak));
  await p.click('#ldRefDiff'); await wait(p, 1500); d = await db(p);
  const lw = d.leads.length > nW ? d.leads[d.leads.length - 1] : null;
  expect(lw && lw.property_id !== 'PW' && (await at(p)) === '/portal/properties/' + lw.property_id, '(second review) "It\'s a different property" saves it as its own place, no reload: ' + JSON.stringify(lw && lw.property_id));
  // a lead's person with no name, met at the First visit: their name first, the phone carried; nothing filed without a name
  const rq = await cap({ kind: 'seller', address: '60 Nameless Street, Kenmure, Dunedin', phone: '021 555 0199' });
  await go(p, 'leads/' + rq.id, 1200); await p.click('[data-ldstart="fv"]'); await wait(p, 200); await p.click('#ldStartGo'); await wait(p, 2500);
  await p.click('[data-fvsec="who"]'); await wait(p, 1500);
  const qc = rq.person.contact_id; await p.click(`[data-fvlead="${qc}"]`); await wait(p, 300);
  expect(await p.isVisible(`[data-fvleadname="${qc}"]`), '(second review) "Here" on a person with no name asks for their name');
  await p.click(`[data-fvleadname="${qc}"]`); await wait(p, 300); await p.click('#fvSendNow').catch(() => null); await wait(p, 1500); d = await db(p);
  expect(/Add their name first/.test(await txt(p, '#fvFromLead')) && !(d.property_people || []).some(x => x.property_id === rq.property_id), '(second review) nothing is filed without a name');
  await p.fill(`#fvLN-${qc}`, 'Met At Door'); await p.click(`[data-fvleadname="${qc}"]`); await wait(p, 800); await p.click('#fvSendNow').catch(() => null); await wait(p, 2500); d = await db(p);
  out.nameless = (d.property_people || []).filter(x => x.property_id === rq.property_id).map(x => [x.legal_name, x.phone]);
  expect(out.nameless.length === 1 && out.nameless[0][0] === 'Met At Door' && /555 ?0199/.test(out.nameless[0][1]) && (d.crm_contacts.find(c => c.id === qc) || {}).display_name === 'Met At Door', '(second review) named at the door, filed with the phone carried: ' + JSON.stringify(out.nameless));
  // (7 Dec, Tim's rule) "Here" did not make them a contact: still a lead, with the lead now a property file; "I've connected" is there and works
  expect((d.crm_contacts.find(c => c.id === qc) || {}).relationship === 'lead' && !(await p.evaluate(() => JSON.parse(localStorage.getItem('callLog') || '[]'))).includes('rpc:agent_lead_met'), '(7 Dec) after "Here" the person is still a lead, and the page made no agent_lead_met call');
  await go(p, 'leads/' + rq.id, 1200);
  expect(!!(await p.$('#ldFileCard')) && (await p.isEnabled('#pfConnect')), '(7 Dec) on a lead that became a property file, "I\'ve connected" is still there');
  await p.click('#pfConnect'); await wait(p, 900); d = await db(p);
  expect((d.crm_contacts.find(c => c.id === qc) || {}).relationship === 'contact' && !!d.leads.find(l => l.id === rq.id).connected_at, '(7 Dec) "I\'ve connected" then makes them a contact');
  await go(p, '', 800);

  // ── 9b. (7 Dec, Tim: "create an accept button, ticks for each - all selected by default") council values waiting on a lead's profile ──
  await p.evaluate(([k, v]) => { const m = JSON.parse(localStorage.getItem('councilResults') || '{}'); m[k] = v; localStorage.setItem('councilResults', JSON.stringify(m)); },
    ['14 accept road kenmure dunedin', Object.assign({}, COUNCIL, { asked: '14 Accept Road, Kenmure, Dunedin', matched_address: '14 Accept Road, Kenmure, Dunedin', values: COUNCIL.values.map(v => v.key === 'capital_value' ? Object.assign({}, v, { as_of_label: undefined, as_of: '2025-09-01' }) : v) })]);
  const ra = await cap({ kind: 'seller', address: '14 Accept Road, Kenmure, Dunedin' });
  await p.evaluate(pid => { const d = window.__mockDB, t = new Date().toISOString(); (d.property_fact_values = d.property_fact_values || []).push({ id: 'FVR1', property_id: pid, key: 'pYear', value: '1974', display: '1974', source: 'reader', source_name: 'Sample document', source_ref: null, as_of: null, recorded_at: t, recorded_by: 'agent' }); localStorage.setItem('mockdb', JSON.stringify(d)); }, ra.property_id);
  await go(p, 'leads/' + ra.id, 2200);
  const acc = async () => ({ n: await p.$$eval('#ldProfile [data-pfct]', l => l.length), on: await p.$$eval('#ldProfile [data-pfct]', l => l.filter(x => x.checked).length), bar: await txt(p, '#pfAcceptN'), btns: await p.$$eval('#ldProfile #pfAcceptGo', l => l.length), dis: await p.isDisabled('#pfAcceptGo').catch(() => null) });
  out.acc0 = await acc();
  expect(out.acc0.n === 3 && out.acc0.on === 3 && out.acc0.btns === 1 && /^3 council values ticked$/.test(out.acc0.bar) && out.acc0.dis === false, '(7 Dec) three waiting council values: three ticked boxes, one Accept, the count: ' + JSON.stringify(out.acc0));
  expect(!(await p.$('#ldProfile [data-prof="pYear"] [data-pfct]')) && !!(await p.$('#ldProfile [data-prof="pYear"] [data-profuse]')), '(7 Dec) a value from a document is not ticked and keeps its own Use this');
  // (7 Dec) the day shown: the NZ day it was found (not the UTC date the server kept), and a real calendar as-at date unshifted
  const nzDay = new Date().toLocaleDateString('en-NZ', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Pacific/Auckland' });
  out.srcLines = [await txt(p, '#ldProfile [data-prof="pLand"]'), await txt(p, '#ldProfile [data-prof="capital_value"]')];
  expect(out.srcLines[0].includes('Council records, ' + nzDay) && out.srcLines[1].includes('Council records, 1 Sep 2025'), '(7 Dec) source line: the NZ day found, and a calendar date as it is: ' + JSON.stringify(out.srcLines) + ' ' + nzDay);
  await p.click('#ldCouncilFold summary'); await wait(p, 300);
  out.crAll = await p.$$eval('#ldCouncil [data-cr-tick]', l => [l.length, l.filter(x => x.checked).length]); out.crBtn = await txt(p, '#ldCouncil [data-cr-use]');
  expect(out.crAll[0] === 3 && out.crAll[1] === 3 && out.crBtn === 'Accept', '(7 Dec) the public records card starts with every value ticked, and its button is Accept: ' + JSON.stringify([out.crAll, out.crBtn]));
  d = await db(p); const chosenFor = pid => (d.property_profile || []).filter(x => x.property_id === pid).map(x => x.key).sort();
  expect(chosenFor(ra.property_id).length === 0, '(7 Dec) nothing is used before the tap');
  await p.uncheck('#ldProfile [data-pfct="capital_value"]'); out.acc1 = await acc();
  expect(out.acc1.on === 2 && /^2 council values ticked$/.test(out.acc1.bar), '(7 Dec) the count follows the ticks: ' + JSON.stringify(out.acc1));
  await p.click('#pfAcceptGo'); await wait(p, 1500); d = await db(p); out.acc2 = await acc();
  expect(JSON.stringify(chosenFor(ra.property_id)) === JSON.stringify(['pLand', 'title_ref']) && out.acc2.n === 1, '(7 Dec) Accept used the two ticked: ' + JSON.stringify([chosenFor(ra.property_id), out.acc2]));
  expect(out.acc2.on === 0 && /^No council values ticked$/.test(out.acc2.bar) && out.acc2.dis === true, '(7 Dec) the one he left out stays unticked after the redraw and the bar does not count it: ' + JSON.stringify(out.acc2));
  expect(!(await side(p)), '(7 Dec) no sideways scroll with the Accept bar and ticks at 390 px');
  // ── 9c. a cleared fact and a chosen fact are never swept up by Accept; a failed one is said once and stays ticked, an unticked one stays unticked ──
  const councilFor = addr => p.evaluate(([k, v]) => { const m = JSON.parse(localStorage.getItem('councilResults') || '{}'); m[k] = v; localStorage.setItem('councilResults', JSON.stringify(m)); },
    [addr.toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim(), Object.assign({}, COUNCIL, { asked: addr, matched_address: addr })]);
  await councilFor('18 Accept Road, Kenmure, Dunedin');
  const rc = await cap({ kind: 'seller', address: '18 Accept Road, Kenmure, Dunedin' });
  await p.evaluate(pid => { const d = window.__mockDB, t = new Date().toISOString(); (d.property_fact_values = d.property_fact_values || []); d.property_profile = d.property_profile || [];
    d.property_fact_values.push({ id: 'FVC1', property_id: pid, key: 'pLand', value: null, display: null, source: 'tim', source_name: 'Property file', recorded_at: t, recorded_by: 'agent' },
      { id: 'FVC2', property_id: pid, key: 'title_ref', value: 'X9 chosen', display: 'X9 chosen', source: 'tim', source_name: 'You', recorded_at: t, recorded_by: 'agent' });
    d.property_profile.push({ property_id: pid, key: 'pLand', value_id: 'FVC1', chosen_by: 'tim', chosen_at: t, ticked: true }, { property_id: pid, key: 'title_ref', value_id: 'FVC2', chosen_by: 'tim', chosen_at: t, ticked: true });
    localStorage.setItem('mockdb', JSON.stringify(d)); }, rc.property_id);
  await go(p, 'leads/' + rc.id, 2200);
  out.accC = { n: await p.$$eval('#ldProfile [data-pfct]', l => l.map(x => x.dataset.pfct)), bar: await txt(p, '#pfAcceptN'), landUse: !!(await p.$('#ldProfile [data-prof="pLand"] [data-profuse]')), titleUse: !!(await p.$('#ldProfile [data-prof="title_ref"] [data-profuse]')) };
  expect(JSON.stringify(out.accC.n) === '["capital_value"]' && /^1 council value ticked$/.test(out.accC.bar) && out.accC.landUse && out.accC.titleUse, '(7 Dec) a cleared fact and a fact with a chosen value are not ticked or counted, and keep their own Use this: ' + JSON.stringify(out.accC));
  out.clearedLead = await txt(p, '#ldProfile [data-prof="pLand"]');
  expect(/Cleared by you on the property file/.test(out.clearedLead) && !/No value chosen/.test(out.clearedLead) && /Council records says 612 m² \(\d{1,2} [A-Z][a-z]{2} \d{4}\)/.test(out.clearedLead) && !/\d{4}-\d{2}-\d{2}/.test(out.clearedLead), '(7 Dec) a cleared row on the lead page says so, and its "says" line has a formatted date: ' + out.clearedLead);
  await p.click('#pfAcceptGo'); await wait(p, 1500); d = await db(p);
  const prC = d.property_profile.filter(x => x.property_id === rc.property_id).reduce((m, x) => (m[x.key] = x.value_id, m), {});
  expect(prC.pLand === 'FVC1' && prC.title_ref === 'FVC2' && !!prC.capital_value, '(7 Dec) Accept left the cleared and the chosen fact alone and used only the waiting one: ' + JSON.stringify(prC));
  await p.evaluate(pid => { const d = window.__mockDB; d.properties.find(x => x.id === pid).profile_only = false; localStorage.setItem('mockdb', JSON.stringify(d)); }, rc.property_id);
  await go(p, 'properties/' + rc.property_id, 2500); await p.evaluate(() => { const e = document.querySelector('#pfProfile'); const f = e && e.closest('details'); if (f) f.open = true; });
  out.clearedFile = await txt(p, '#pfProfile [data-prof="pLand"]');
  expect(/Cleared by you on the property file/.test(out.clearedFile) && !/\d{4}-\d{2}-\d{2}/.test(out.clearedFile) && !(await p.$('#pfProfile [data-prof="pLand"] [data-pfct]')), '(7 Dec) a cleared row on the property file says so, with a formatted date: ' + out.clearedFile);
  await councilFor('20 Accept Road, Kenmure, Dunedin');
  const rd = await cap({ kind: 'seller', address: '20 Accept Road, Kenmure, Dunedin' });
  await go(p, 'leads/' + rd.id, 2200);
  await p.uncheck('#ldProfile [data-pfct="capital_value"]');
  await p.evaluate(() => { localStorage.setItem('mockFailNth', 'agent_profile_choose:2'); localStorage.removeItem('mockFailNthSeen'); });
  await p.click('#pfAcceptGo'); await wait(p, 2000); d = await db(p);
  const body = () => p.evaluate(() => document.body.textContent.replace(/\s+/g, ' '));
  const said = (await body()).split('Used 1 of 2. Not used: Title reference. Tap Accept to try those again.').length - 1;
  const stateD = await p.$$eval('#ldProfile [data-pfct]', l => l.map(x => [x.dataset.pfct, x.checked]));
  const prD = () => d.property_profile.filter(x => x.property_id === rd.property_id).map(x => x.key).sort();
  expect(said === 1, '(7 Dec) a partial failure is said honestly and once: ' + said);
  expect(JSON.stringify(stateD) === '[["title_ref",true],["capital_value",false]]' && JSON.stringify(prD()) === '["pLand"]', '(7 Dec) the failed one stays ticked, the unticked one stays unticked, the used one is used: ' + JSON.stringify([stateD, prD()]));
  expect(/^1 council value ticked$/.test(await txt(p, '#pfAcceptN')), '(7 Dec) the bar counts only what is ticked after a failure');
  await p.click('#pfAcceptGo'); await wait(p, 1800); d = await db(p);
  expect(JSON.stringify(prD()) === '["pLand","title_ref"]', '(7 Dec) a second tap uses only what is ticked: ' + JSON.stringify(prD()));

  // ── 9c2. (15 Dec 2026) a lookup that needs Tim's pick (here from the Dunedin City Council's records, the regional finder down):
  // the folded line says so, and the card shows the choice; nothing is recorded on the profile ──
  await p.evaluate(([k, v]) => { const m = JSON.parse(localStorage.getItem('councilResults') || '{}'); m[k] = v; localStorage.setItem('councilResults', JSON.stringify(m)); },
    ['20 pick street', { status: 'choose', asked: '20 Pick Street', unit_ref: null, candidate: null, finder: 'dcc', candidates: [{ index: 0, address: '20 Pick Street Mosgiel', label: '20 Pick Street Mosgiel', score: null }], sources: [{ id: 'orc_locator', name: 'Otago Regional Council address locator', url: 'https://maps.orc.govt.nz/x', status: 'timeout' }], values: [], links: [], info: [] }]);
  const rk = await cap({ kind: 'seller', address: '20 Pick Street' });
  await go(p, 'leads/' + rk.id, 2600);
  out.pickSum = await txt(p, '#ldCouncilSum');
  expect(out.pickSum === 'Public records: needs your pick', '(15 Dec) the folded line says a pick is needed: ' + out.pickSum);
  await p.click('#ldCouncilFold summary'); await wait(p, 300);
  out.pickCard = await txt(p, '#ldCouncil');
  expect(/Dunedin City Council's rating records for that house number and street/.test(out.pickCard) && !!(await p.$('#ldCouncil [data-cr-cand="0"]')) && !/null|undefined/.test(out.pickCard), '(15 Dec) the card shows the pick, nothing null: ' + out.pickCard.slice(0, 200));
  d = await db(p); expect(!(d.property_fact_values || []).some(f => f.property_id === rk.property_id && f.source === 'council'), '(15 Dec) nothing recorded from a lookup that needs a pick');
  expect(!(await side(p)), '(15 Dec) no sideways scroll with the pick at 390 px');

  // ── 9c3. (review, 15 Dec 2026) a lookup found the second way is NOT recorded on a lead's profile by itself: the card shows it with
  // its warning, and "Keep these on this lead" records it (agent_lead_council) on Tim's tap ──
  const DCC_FOUND = "The Otago Regional Council's address finder is not answering, so this was found by house number and street in the Dunedin City Council's rating records. Check the address above is the right one.";
  await p.evaluate(([k, v]) => { const m = JSON.parse(localStorage.getItem('councilResults') || '{}'); m[k] = v; localStorage.setItem('councilResults', JSON.stringify(m)); },
    ['31 second way kenmure dunedin', Object.assign({}, COUNCIL, { asked: '31 Second Way, Kenmure, Dunedin', matched_address: '31 Second Way Dunedin', unit_address: '31 Second Way Dunedin', finder: 'dcc', info: [DCC_FOUND].concat(COUNCIL.info || []) })]);
  const rw = await cap({ kind: 'seller', address: '31 Second Way, Kenmure, Dunedin' });
  await go(p, 'leads/' + rw.id, 2600);
  d = await db(p);
  const councilOn = pid => (d.property_fact_values || []).filter(f => f.property_id === pid && f.source === 'council').length;
  out.dccLead = { recorded: councilOn(rw.property_id), sum: await txt(p, '#ldCouncilSum') };
  expect(out.dccLead.recorded === 0 && /Public records: \d+ found, none used yet/.test(out.dccLead.sum), '(review) a second-way result is not recorded on the profile by itself: ' + JSON.stringify(out.dccLead));
  await p.click('#ldCouncilFold summary'); await wait(p, 300);
  expect(/You typed: 31 Second Way, Kenmure, Dunedin/.test(await txt(p, '#ldCouncil [data-cr-dccwarn]')) && /Check the address above is the right one/.test(await txt(p, '#ldCouncil [data-cr-dccwarn]')) && (await txt(p, '#ldCouncil [data-cr-keep]')) === 'Keep these on this lead', '(review) the card shows the warning and "Keep these on this lead"');
  await p.click('#ldCouncil [data-cr-keep]'); await wait(p, 1200); d = await db(p);
  expect(councilOn(rw.property_id) === 3 && /OT1A\/100/.test(await txt(p, '#ldProfile')), '(review) on his tap, the values are recorded beside on the profile: ' + councilOn(rw.property_id));
  expect((await txt(p, '#ldCouncil [data-cr-keep]')) === 'Kept on this lead' && await p.isDisabled('#ldCouncil [data-cr-keep]'), '(second review) after the keep: "Kept on this lead", off');
  // drawn again, a second keep adds nothing (the stand-in's profile_record reuses the newest same council value, as 028/059 do)
  await go(p, 'leads/' + rw.id, 2200); await p.click('#ldCouncilFold summary'); await wait(p, 300);
  expect((await txt(p, '#ldCouncil [data-cr-keep]')) === 'Keep these on this lead', '(second review) drawn again: the button is back');
  await p.click('#ldCouncil [data-cr-keep]'); await wait(p, 1200); d = await db(p);
  expect(councilOn(rw.property_id) === 3, '(second review) a second keep adds no rows: ' + councilOn(rw.property_id));
  expect(!(await side(p)), '(review) no sideways scroll with the warning at 390 px');
  // a regional result on a lead still records by itself (9 above), and its card has no keep button
  await go(p, 'leads/' + ra.id, 1800); await p.click('#ldCouncilFold summary'); await wait(p, 300);
  expect(!!(await p.$('#ldCouncil [data-cr-use]')) && !(await p.$('#ldCouncil [data-cr-keep]')) && !(await p.$('#ldCouncil [data-cr-dccwarn]')), '(review) a regional result: its card has Accept, no keep button, no warning');

  // ── 9d. Accept on the property file's own view (a lead that has become a file) uses the ticked values ──
  await councilFor('22 Accept Road, Kenmure, Dunedin');
  const re = await cap({ kind: 'seller', address: '22 Accept Road, Kenmure, Dunedin' });
  await go(p, 'leads/' + re.id, 2200);   // the lookup records the values beside
  await p.evaluate(pid => { const d = window.__mockDB; d.properties.find(x => x.id === pid).profile_only = false; localStorage.setItem('mockdb', JSON.stringify(d)); }, re.property_id);
  await go(p, 'properties/' + re.property_id, 2500);
  await p.evaluate(() => { const e = document.querySelector('#pfProfile'); const f = e && e.closest('details'); if (f) f.open = true; });
  const fileTicks = await p.$$eval('#pfProfile [data-pfct]', l => l.map(x => x.dataset.pfct));
  expect(fileTicks.length === 3, '(7 Dec) the property file shows the waiting council values ticked: ' + JSON.stringify(fileTicks));
  const keysOf = pid => () => d.property_profile.filter(x => x.property_id === pid).map(x => x.key).sort();
  const reKeys = keysOf(re.property_id);
  d = await db(p); expect(reKeys().length === 0, '(7 Dec) nothing is used on the file before the tap');
  await p.uncheck('#pfProfile [data-pfct="capital_value"]'); await p.click('#pfProfile #pfAcceptGo'); await wait(p, 3000); d = await db(p);
  const fileSaid = async t => (await body()).split(t).length - 1;
  const fileState = () => p.$$eval('#pfProfile [data-pfct]', l => l.map(x => [x.dataset.pfct, x.checked]));
  expect(JSON.stringify(reKeys()) === '["pLand","title_ref"]', '(7 Dec) Accept on the property file used the two ticked values through the file\'s own view: ' + JSON.stringify(reKeys()));
  expect(JSON.stringify(await fileState()) === '[["capital_value",false]]' && /^No council values ticked$/.test(await txt(p, '#pfProfile #pfAcceptN')), '(7 Dec) on the file the unticked one is still unticked after the redraw and the bar counts right: ' + JSON.stringify(await fileState()));
  expect((await fileSaid('Used 2. Each one says where it came from.')) === 1, '(7 Dec) the success message shows exactly once on the property file: ' + (await fileSaid('Used 2. Each one says where it came from.')));
  // a partial failure on the file
  await councilFor('24 Accept Road, Kenmure, Dunedin');
  const rf2 = await cap({ kind: 'seller', address: '24 Accept Road, Kenmure, Dunedin' });
  await go(p, 'leads/' + rf2.id, 2200);
  await p.evaluate(pid => { const d = window.__mockDB; d.properties.find(x => x.id === pid).profile_only = false; localStorage.setItem('mockdb', JSON.stringify(d)); }, rf2.property_id);
  await go(p, 'properties/' + rf2.property_id, 2500); await p.evaluate(() => { const e = document.querySelector('#pfProfile'); const f = e && e.closest('details'); if (f) f.open = true; });
  const rfKeys = keysOf(rf2.property_id);
  await p.uncheck('#pfProfile [data-pfct="capital_value"]');
  await p.evaluate(() => { localStorage.setItem('mockFailNth', 'agent_profile_choose:2'); localStorage.removeItem('mockFailNthSeen'); });
  d = await db(p); expect(rfKeys().length === 0, '(7 Dec) before the file\'s partial failure nothing is used');
  await p.click('#pfProfile #pfAcceptGo'); await wait(p, 3000); d = await db(p);
  const failMsg = 'Used 1 of 2. Not used: Title reference. Tap Accept to try those again.';
  expect((await fileSaid(failMsg)) === 1, '(7 Dec) the failure message shows exactly once on the property file: ' + (await fileSaid(failMsg)));
  expect(JSON.stringify(await fileState()) === '[["title_ref",true],["capital_value",false]]' && JSON.stringify(rfKeys()) === '["pLand"]', '(7 Dec) on the file the failed one stays ticked, the unticked one stays unticked, only the first was used: ' + JSON.stringify([await fileState(), rfKeys()]));
  await p.click('#pfProfile #pfAcceptGo'); await wait(p, 3000); d = await db(p);
  expect(JSON.stringify(rfKeys()) === '["pLand","title_ref"]', '(7 Dec) on the file a second tap uses only what is ticked: ' + JSON.stringify(rfKeys()));

  await go(p, '', 800);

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
  // (review) the found email reads nothing of the file the lead became: its property, its profile, its documents, its answers
  r = await p.evaluate(async pid => { const c = window.supabase.createClient('x', 'y'); const a = await c.from('properties').select('id').eq('id', pid), q = await c.from('qa_answers').select('*'), pr = await c.rpc('my_property_profile', { p_property: pid }), dl = await c.rpc('vendor_repo_list', { p_property: pid });
    return { prop: (a.data || []).length, qa: (q.data || []).length, profile: pr.error ? 'refused' : ((pr.data || {}).facts || []).length, docs: dl.error ? 'refused' : (dl.data || []).length }; }, P1L);
  out.foundReads = r; expect(r.prop === 0 && r.qa === 0 && (r.profile === 'refused' || r.profile === 0) && (r.docs === 'refused' || r.docs === 0), '(review) a found email reads nothing of the file: ' + JSON.stringify(r));
  await A.ctx.close();
  // a given email on the file still reads it, as before
  A = await mk(390, 'light'); p = A.p; await signIn(p, 'owner.two@example.com', dbAfter); await go(p, '', 1000);
  r = await p.evaluate(async pid => { const c = window.supabase.createClient('x', 'y'); const a = await c.from('properties').select('id').eq('id', pid); return (a.data || []).length; }, P1L);
  expect(r === 1, '(review) the given email Tim added at the First visit reads the file, as any owner does: ' + r);
  await A.ctx.close();
  // joining two records keeps a found email marked found (agent_person_link_resolve)
  A = await mk(390, 'light'); p = A.p; await signIn(p, AGENT, dbAfter); await go(p, '', 800);
  await p.evaluate(() => { const d = window.__mockDB; d.crm_contacts.push({ id: 'JA', display_name: 'Join One', relationship: 'lead', created_at: new Date().toISOString() }, { id: 'JB', display_name: 'Join One', relationship: 'contact', created_at: new Date().toISOString() });
    d.crm_contact_methods.push({ id: 'JM', contact_id: 'JA', kind: 'email', value: 'join.one@example.com', value_norm: 'join.one@example.com', is_primary: true, source: 'lead', got: 'found', found_where: 'Facebook', found_on: '2026-12-01', created_at: new Date().toISOString() });
    d.person_links.push({ id: 'JL', contact_id: 'JA', source: 'lead', source_id: 'LX', property_id: null, role: null, matched_by: 'new', doubt: 'Check', doubt_contact_id: 'JB' }); localStorage.setItem('mockdb', JSON.stringify(d)); });
  r = await rpc(p, 'agent_person_link_resolve', { p_link: 'JL', p_same: true }); d = await db(p);
  const jm = d.crm_contact_methods.find(m => m.contact_id === 'JB' && m.value_norm === 'join.one@example.com');
  expect(!r.err && jm && jm.got === 'found' && jm.found_where === 'Facebook', '(review) joining two records keeps the found mark: ' + JSON.stringify(jm));
  await A.ctx.close();

  // ── 12. 390 px in light and dark: no sideways scroll on every new page ──
  for (const scheme of ['light', 'dark']) {
    A = await mk(390, scheme); p = A.p; await signIn(p, AGENT, dbAfter);
    for (const addr of ['leads', 'leads/new', 'leads/' + L2.id, 'leads/' + L3.id, 'people/' + c1.id, '']) {
      await go(p, addr, 1200);
      if (addr === 'leads/' + L2.id) { for (const f of await p.$$('#ldPage details')) await f.evaluate(x => { x.open = true; }); }
      expect(!(await side(p)), `${scheme} ${addr || '(home)'}: no sideways scroll at 390 px`);
    }
    await go(p, '', 1000); await p.click('[data-phtile="start"]'); await p.click('#pSoon summary'); await wait(p, 200);
    expect(/Desktop analysis/.test(await txt(p, '#pSoon')), scheme + ': Home keeps the Coming soon items in a fold');
    await go(p, 'processes', 1000); expect((await at(p)) === '/portal/', scheme + ': the old Processes address opens Home');
    await go(p, 'leads/' + L2.id, 1200); await shot(p, 'place_only_390_' + scheme);
    await A.ctx.close();
  }
  // ── 13. (review) Screen economy: heights in phone screens (390 x 844), and the pictures for Tim ──
  A = await mk(390, 'light'); p = A.p; await signIn(p, AGENT, dbAfter); await go(p, '', 800);
  // a picture state: two sellers (one connected), a buyer, a closed one; one lead with a photo, one person and two touches
  const mkL = async o => (await rpc(p, 'agent_lead_create', { p: o })).data;
  const S1 = await mkL({ kind: 'seller', address: '50 Picture Road, Kenmure, Dunedin', notes: 'Saw a garage sale sign', name: 'Owner Five', phone: '021 555 0105', link: 'https://example.com/post/5' });
  const S2 = await mkL({ kind: 'seller', address: '52 Picture Road, Kenmure, Dunedin', notes: 'Hedge trimmed, painters in', name: 'Owner Six' });
  await mkL({ kind: 'buyer', place: 'Mornington', notes: 'First home, wants a garden', name: 'Buyer Seven' });
  const S4 = await mkL({ kind: 'seller', place: 'Maori Hill', notes: 'Heard at the cafe' });
  await rpc(p, 'agent_lead_close', { p_id: S4.id, p_reason: 'not_selling', p_note: '' });
  await rpc(p, 'agent_lead_connect', { p_id: S2.id });
  await rpc(p, 'agent_lead_touch', { p_id: S1.id, p: { channel: 'door_knock', summary: 'Nobody home' } }); await rpc(p, 'agent_lead_touch', { p_id: S1.id, p: { channel: 'letter', summary: 'Golden letter sent' } });
  await rpc(p, 'agent_lead_step', { p_id: S1.id, p: { title: 'Call Owner Five', due_on: nzToday() } });
  await p.evaluate(([pid]) => { const d = window.__mockDB; d.property_documents.push({ id: 'DOCP', property_id: pid, kind: 'Photo', name: 'front.jpg', path: 'properties/' + pid + '/photos/x.jpg', source: 'uploaded', bucket: 'property-files', folder: 'photos', mime_type: 'image/jpeg', created_at: new Date().toISOString() }); localStorage.setItem('mockdb', JSON.stringify(d)); }, [S1.property_id]);
  const pic = async (n, addr, scheme, ms) => { await go(p, addr, ms || 1500); await p.evaluate(() => { const n = document.getElementById('pNav'); if (n) n.style.display = 'none'; window.scrollTo(0, 0); }); await wait(p, 200);
    const h = await p.evaluate(() => Math.max(document.documentElement.scrollHeight, document.body.scrollHeight)); await p.screenshot({ path: path.join(__dirname, 'out', `leads_pic_${n}.png`), fullPage: true });
    return Math.round(h / 844 * 10) / 10; };
  out.heights = {};
  out.heights.lead = await pic('lead_light', 'leads/' + S1.id, 'light', 2500);
  out.heights.placeOnly = await pic('place_only', 'leads/' + L2.id, 'light');
  out.heights.person = await pic('person', 'people/' + c1.id, 'light');
  out.heights.leads = await pic('leads_list', 'leads', 'light');
  await p.evaluate(() => { const f = document.getElementById('ldClosed'); if (f) f.open = true; }); await p.screenshot({ path: path.join(__dirname, 'out', 'leads_pic_leads_list.png'), fullPage: true });
  out.heights.capture = await pic('capture', 'leads/new', 'light');
  out.heights.home = await pic('home_due', '', 'light');
  expect(/Call Owner Five/.test(await txt(p, '#pNeeds')), 'the picture of Home has the due step');
  // Lead photos part 1 (11 December 2026): the picture strip Tim approved at the top of a lead (pictures, Add photo, Add document, a
  // count line) adds about a fifth of a screen, so this page's limit moves from 3.2 to 3.4; the strip saves the scroll to the fold
  // Contact profiles (072, 21 December 2026): the person panel now shows every fact with its pen (likes to be called, legal name,
  // temperature, how you met, emails from you, "+ Add what they want" and "Every change is kept on their page"), about a third of a
  // screen more even with the new facts paired two to a row, so this page's limit moves from 3.4 to 3.8
  // 099 (Tim's storyboard, 22 December 2026, screen 5): the lead's photo is large now, with its source and signs on one row under it: about
  // 0.2 of a phone screen, so the limit moves from 3.8 to 4
  // Area reports (086, 24 December 2026): the agreed storyboard puts "Make an area report" on a seller's lead. It is one more button row
  // (54 px) and nothing else until there is a report, so the limit moves by 0.1 more, to 4.1
  // 105 and 106 (Tim, 25 December 2026): the lead page and the person's page are one page now, under a full-width header, so its one limit is 5,
  // where the two pages together were about 7
  expect(out.heights.lead <= 5.7, '(review) the person\'s one page (one goal open, two touches, the DNC switch) is at most about five and a half phone screens: ' + out.heights.lead);
  await p.emulateMedia({ colorScheme: 'dark' }); out.heights.leadDark = await pic('lead_dark', 'leads/' + S1.id, 'dark', 2500);
  expect(!(await side(p)), 'dark lead page: no sideways scroll');
  await A.ctx.close();
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { errs.push('crashed: ' + e.stack); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(0); });
