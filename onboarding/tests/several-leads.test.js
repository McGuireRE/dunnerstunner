// 061: Several leads, one contact (Tim, 8 December 2026), against the mock database, with invented people only ("Mary Sample", "Ned
// Neighbour", "Dev Builder", "Dora Double"). Covers each of Tim's decisions as behaviour:
//   1. one person, several goals: a second goal from the person (Add a goal: Buy), from a place they own ("Start a lead"), and with the
//      address not known yet, never a second person record; closing one goal leaves the others open;
//   2. a touch logged from one goal shows on the others and once on the person;
//   3. "I've connected" on a person covers every goal of theirs and does not connect a co-owner;
//   4. the Leads list: one card per person, goals inside, chips All, Selling, Buying counted in people; Home's Needs you unchanged for steps;
//   5. a shared goal with three people and parts; connect first changes; the goal shows once, under the person to connect with first;
//   6. "Same person?" raised on the same name and number, resolved "Same person" (one person, the goal, step and touch moved) and
//      "Someone else" (two people); nothing joined by itself, and Home lists it;
//   plus the First visit's "From your lead" offering another owner without a second record, "Use that record", archive and bring
//   back with its refusals, and the old page's calls still answering.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const now = new Date().toISOString(), AGENT = 'agent-test@example.com';
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
const seed = () => ({
  properties: [prop('P1', '3 Example Road, Pine Hill, Dunedin', { stage: 'live' })],
  property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [],
  prelistings: [], property_offers: [], appraisal_views: [], record_shelf: [], property_notes: [],
  // someone already on record (from a file some day), with a mobile: a capture of the same name and number may be them
  crm_contacts: [{ id: 'DD', kind: 'person', display_name: 'Dora Double', legal_name: 'Dora Double', status: 'active', marketing_consent: 'unknown', aml_status: 'none', created_at: '2026-11-01T00:00:00Z', updated_at: now }],
  crm_contact_methods: [{ id: 'DDM', contact_id: 'DD', kind: 'mobile', value: '021 555 0199', value_norm: '0215550199', is_primary: true, source: 'tim', created_at: '2026-11-01T00:00:00Z' }],
  crm_tags: [{ id: 'TG1', name: 'Sample tag', created_at: now }], crm_contact_tags: [],
});
// (review F2, F3) more people already on record: one with only an email, one with a mobile under a fuller name, one who will be a co-owner twice
const more = [
  { c: { id: 'EM', display_name: 'Erin Email', legal_name: 'Erin Email' }, m: { id: 'EMM', contact_id: 'EM', kind: 'email', value: 'erin.email@example.com', value_norm: 'erin.email@example.com' } },
  { c: { id: 'RB', display_name: 'Robert Brown', legal_name: 'Robert Brown' }, m: { id: 'RBM', contact_id: 'RB', kind: 'mobile', value: '021 555 0300', value_norm: '0215550300' } },
  { c: { id: 'OT', display_name: 'Otis Twin', legal_name: 'Otis Twin' }, m: null }];
const seed0 = seed; const seedAll = () => { const s = seed0(); more.forEach(x => { s.crm_contacts.push(Object.assign({ kind: 'person', status: 'active', marketing_consent: 'unknown', aml_status: 'none', created_at: '2026-11-02T00:00:00Z', updated_at: now }, x.c)); if (x.m) s.crm_contact_methods.push(Object.assign({ is_primary: true, source: 'tim', created_at: '2026-11-02T00:00:00Z' }, x.m)); }); return s; };
(async () => {
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(8000);
  await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
  await ctx.route('https://cdn.jsdelivr.net/npm/pdf*/**', r => r.fulfill({ status: 404, body: '' }));
  await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
  await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
  await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
  const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('dialog', d => d.accept());
  p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
  const wait = ms => p.waitForTimeout(ms || 700);
  const go = async (a, ms) => { await p.goto(PB + a); await wait(ms || 1000); };
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const rpc = (name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]);
  const txt = s => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => '');
  const side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const nzToday = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
  await p.goto(PB);
  await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mreLeadsView', '{"view":"list"}'); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); localStorage.setItem('councilResults', '{}'); }, [seedAll(), AGENT]);
  await go('leads');

  // ── 1. One person, several goals ──
  const g1 = (await rpc('agent_lead_create', { p: { kind: 'seller', address: '12 Sample Road, Brighton, Dunedin', name: 'Mary Sample', phone: '021 555 0101' } })).data;
  const mary = g1.person.contact_id;
  await rpc('agent_contact_owns', { p_contact: mary, p: { address: '30 Rental Street, Mosgiel, Dunedin' } });
  let d = await db(); const people0 = d.crm_contacts.length;
  // Add a goal from the person: Buy, with what they want
  await go('people/' + mary, 1200);
  expect(!!(await p.$('#ppGoals')) && /^Goals/.test(await txt('#ppGoals h2')) && (await p.$eval('#ppGoals', e => e.compareDocumentPosition(document.querySelector('#pfContact')) & 4)), 'Goals sits above Contact');
  await p.click('#ppAddGoal summary'); await p.check('input[name="pgKind"][value="buyer"]');
  await p.fill('#pgBArea', 'Mosgiel'); await p.fill('#pgBBeds', '3'); await p.fill('#pgStep', 'Send her new listings'); await p.fill('#pgDue', nzToday()); await p.click('#pgSave'); await wait(1200);
  d = await db();
  const gBuy = d.leads.find(l => l.kind === 'buyer' && l.contact_id === mary);
  expect(gBuy && gBuy.place === 'Mosgiel, 3 bedrooms or more' && d.crm_contacts.length === people0, 'Add a goal (Buy): a second goal for the same person, no second record: ' + JSON.stringify(gBuy && gBuy.place));
  expect((d.crm_tasks || []).some(t => t.lead_id === (gBuy || {}).id && t.title === 'Send her new listings'), 'the goal\'s optional next step');
  // (review F4) what they want is saved on that goal, not on the person's own record
  expect(((d.crm_profiles || []).find(w => w.lead_id === (gBuy || {}).id) || {}).bedrooms_min === 3 && !(d.crm_profiles || []).some(w => w.contact_id === mary && !w.lead_id), 'what they want to buy, on that goal');
  // Start a lead on a place they own with no goal
  expect((await p.$$eval('#ppOwns li', l => l.map(x => [/12 Sample Road/.test(x.textContent), !!x.querySelector('[data-startlead]')]))).every(([has, start]) => has !== start), 'Properties: "Start a lead" only on the place with no goal: ' + await txt('#ppOwns'));
  await p.click('[data-startlead]'); await wait(1200);
  d = await db(); const gRent = d.leads.find(l => l.contact_id === mary && d.properties.find(x => x.id === l.property_id && x.address === '30 Rental Street, Mosgiel, Dunedin'));
  expect(gRent && (await p.evaluate(() => location.pathname)) === '/portal/people/' + mary + '/goals/' + gRent.id && !!(await p.$(`[data-goal="${gRent.id}"][open] #ldPage`)) && d.crm_contacts.length === people0, '"Start a lead" makes a goal at that place, for them, and opens it');
  // Address not known yet
  await go('people/' + mary, 1200); await p.click('#ppAddGoal summary'); await p.check('input[name="pgPlace"][value="unknown"]'); await p.fill('#pgPlaceT', 'A third place, address to find'); await p.click('#pgSave'); await wait(1200);
  d = await db(); const gThird = d.leads.find(l => l.place === 'A third place, address to find');
  expect(gThird && gThird.contact_id === mary && d.properties.find(x => x.id === gThird.property_id).address === '' && d.properties.find(x => x.id === gThird.property_id).profile_only, 'a place-only goal for a known person: "Address not known yet"');
  out.banner = await txt('#pfLead');
  expect(/Still a lead, with 4 goals open\./.test(out.banner), 'the banner counts the open goals: ' + out.banner);
  expect(!/^Leads$/m.test(await p.$$eval('#ppCard h3', l => l.map(h => h.textContent.trim()).join('\n'))), 'the old Leads list at the foot is gone');
  expect((await p.$$('#ppGoals details[data-goal]')).length === 4, 'Their goals lists all four');
  // closing one leaves the others open
  await rpc('agent_lead_close', { p_id: gRent.id, p_reason: 'not_selling', p_note: '' });
  d = await db(); expect(d.leads.filter(l => l.contact_id === mary && l.status === 'open').length === 3, 'closing one goal leaves the others open');

  // ── 2. A touch logged once shows on every goal and once on the person ──
  await go('leads/' + g1.id, 1500); await p.fill('#ldTouchSum', 'Left a message'); await p.click('[data-touch="call"]'); await wait(900);
  const onBuy = (await rpc('agent_lead_get', { p_id: gBuy.id })).data.touches, onPerson = (await rpc('agent_person_get', { p_contact: mary })).data.touches;
  expect(onBuy.length === 1 && onBuy[0].summary === 'Left a message' && onPerson.length === 1, 'the touch from one goal shows on the other and once on the person');
  await go('people/' + mary, 1200); expect(/Each entry with them is written once and shows on all \d goals/.test(await txt('#ppPage')), 'the person says an entry shows on all their goals');
  expect((await p.$$('#ppDiary li[data-dy]')).length === 1 && /Left a message/.test(await txt('#ppDiary')), '(100) and the person\'s Diary shows it, once');

  // ── 5. Working together: three people, parts, connect first ──
  await go('leads/' + g1.id, 1500);
  await p.click('#ldGpAdd summary'); await p.selectOption('#lgpPart', 'neighbour'); await p.fill('#lgpName', 'Ned Neighbour'); await p.fill('#lgpPhone', '021 555 0102'); await p.click('#lgpSave'); await wait(1000);
  await rpc('agent_lead_people_add', { p_id: g1.id, p: { name: 'Dev Builder', part: 'developer' } });
  await rpc('agent_lead_people_set', { p_id: g1.id, p_contact: mary, p: { part: 'co_owner' } });
  d = await db(); const ned = d.crm_contacts.find(c => c.display_name === 'Ned Neighbour').id, dev = d.crm_contacts.find(c => c.display_name === 'Dev Builder').id;
  await go('leads/' + g1.id, 1500);
  out.people = await txt('#ldGoalPeople');
  expect(/People on this goal/.test(out.people) && /Owner, selling together · Connect first · Lead/.test(out.people) && /Neighbour, selling together · Lead/.test(out.people) && /Developer, wants to buy/.test(out.people) && /Connecting with one person does not connect the others\./.test(out.people), 'People on this goal: each person, their part, Connect first: ' + out.people);
  expect((await p.$eval('#ldWork', e => { const n = e.nextElementSibling || (e.parentElement.classList.contains('ld-l') && e.parentElement.nextElementSibling && e.parentElement.nextElementSibling.firstElementChild); return n && n.id; })) === 'ldGoalPeople' && !(await p.$('#ldWork [data-pconnect], #ldWork #ldConnect')), 'the card sits directly under the work card (in the wide layout, in the right column, straight after the left one), and the work card has no "I\'ve connected" of its own');
  expect(/3 people working together/.test(await txt('.ld-sub')) && !!(await p.$('#ldTouchWho')), 'a shared goal: "3 people working together", and touches offer "With"');
  // a touch with Ned shows on this goal and on Ned, not on Mary's other goals
  await p.selectOption('#ldTouchWho', ned); await p.click('[data-touch="door_knock"]'); await wait(900);
  d = await db(); const knock = d.crm_communications.find(m => m.channel === 'door_knock');
  const kl = d.crm_communication_links.filter(x => x.communication_id === knock.id);   // 100: the person and the lead each have their own row
  expect(JSON.stringify(kl.map(x => x.contact_id).filter(Boolean)) === JSON.stringify([ned]) && kl.some(x => x.lead_id === g1.id), '"With" logs the touch with that person, and only them, on this goal');
  const buyTouches = (await rpc('agent_lead_get', { p_id: gBuy.id })).data.touches;
  expect(buyTouches.length === 1 && !buyTouches.some(t => t.channel === 'door_knock'), '(review) a touch with Ned stays off Mary\'s other goals');
  // ── 3. Connecting is about the person; it does not connect the others ──
  await go('leads/' + g1.id, 1500); await p.click('#pfConnect'); await wait(1000);
  d = await db();
  expect(d.crm_contacts.find(c => c.id === mary).relationship === 'contact' && d.crm_contacts.find(c => c.id === ned).relationship === 'lead' && d.crm_contacts.find(c => c.id === dev).relationship === 'lead', 'connecting Mary does not connect Ned or Dev');
  expect(d.leads.filter(l => l.contact_id === mary && l.status === 'open').every(l => l.connected_at) && !d.leads.find(l => l.id === gRent.id).connected_at, 'one tap marks every open goal of hers connected (not the closed one)');
  expect(/Contact$/.test(await txt(`#ldGoalPeople li[data-gp="${mary}"] .ld-pline`)) && !!(await p.$('#pfConnected')) && !!(await p.$(`[data-pconnect="${ned}"]`)), 'Mary shows Connected; Ned keeps his own "I\'ve connected"');
  // connect first moves to Ned (from the page)
  await go('people/' + mary + '/goals/' + g1.id, 1500);
  await p.click(`li[data-gp="${ned}"] .ld-pmore summary`); await p.click(`[data-pfirst="${ned}"]`); await wait(1000);
  d = await db(); expect(d.leads.find(l => l.id === g1.id).contact_id === ned && d.lead_people.filter(x => x.lead_id === g1.id && x.connect_first).length === 1, 'connect first changes, and the lead follows');
  // (review F5) the goal is connected only when its person to connect with first is a contact: Ned is still a lead
  expect(!d.leads.find(l => l.id === g1.id).connected_at && /1 of 3 connected/.test(await txt('.ld-sub')) && !(await p.$('#ldLocked')), 'with Ned (a lead) to connect first, the shared goal is not connected: "1 of 3 connected"');
  await p.click(`[data-pconnect="${dev}"]`); await wait(1000); d = await db();
  expect(!d.leads.find(l => l.id === g1.id).connected_at && d.crm_contacts.find(c => c.id === dev).relationship === 'contact' && /2 of 3 connected/.test(await txt('.ld-sub')), 'connecting Dev (not connect first) does not mark the shared goal connected');
  await rpc('agent_lead_people_set', { p_id: g1.id, p_contact: mary, p: { connect_first: true } }); d = await db();
  expect(!!d.leads.find(l => l.id === g1.id).connected_at, 'with Mary (a contact) to connect first again, the goal is connected');
  await rpc('agent_lead_people_set', { p_id: g1.id, p_contact: ned, p: { connect_first: true } });
  // taking the person to connect first off is refused; taking Dev off works and keeps his record
  let r = await rpc('agent_lead_people_set', { p_id: g1.id, p_contact: ned, p: { remove: true } }); expect(/someone else to connect with first/.test(r.err || ''), 'the one to connect with first is not taken off');
  r = await rpc('agent_lead_people_set', { p_id: g1.id, p_contact: dev, p: { remove: true } }); d = await db();
  expect(!r.err && !d.lead_people.some(x => x.lead_id === g1.id && x.contact_id === dev) && d.crm_contacts.some(c => c.id === dev), 'taking someone off a goal keeps their record');
  await rpc('agent_lead_people_add', { p_id: g1.id, p: { contact_id: dev, part: 'developer' } });

  // ── 4. The Leads list: one card per person ──
  await go('leads', 1200);
  out.chips = await p.$$eval('[data-ldtab]', l => l.map(b => b.textContent.replace(/\s+/g, ' ').trim()));
  out.cards = await p.$$eval('#ldRows > li.ld-card', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
  const maryCard = await txt(`#ldRows li[data-person="${mary}"]`), nedCard = await txt(`#ldRows li[data-person="${ned}"]`);
  expect(JSON.stringify(out.chips) === JSON.stringify(['Selling 2', 'Buying 0']), '105: Mary is a contact, so she and her goals are off Leads; chips Selling, Buying counted in people (099: All is on the source row): ' + JSON.stringify(out.chips));
  expect(!maryCard && !(await p.$(`#ldRows li[data-lead="${gBuy.id}"]`)) && /A third place, address to find/.test(await txt('#ldRows')), '105: Mary has no tile on Leads now; the home she may sell keeps its own until it is a file: ' + await txt('#ldRows'));
  expect(/12 Sample Road/.test(nedCard) && /With Mary Sample and Dev Builder · 2 of 3 connected/.test(nedCard) && !/goals/.test(nedCard), 'the shared goal shows once, under Ned (connect first), "With Mary Sample and Dev Builder": ' + nedCard);
  await p.click('[data-ldtab="buyer"]'); await wait(400);
  expect((await p.$$('#ldRows > li.ld-card')).length === 0 && !/A third place/.test(await txt('#ldRows')), 'Buying shows only buy goals');
  await p.click('[data-ldtab="buyer"]'); await wait(300);   // 099: the choice is kept on the phone
  await go('', 1200); out.needs = await txt('#pNeeds');
  expect(/Send her new listings/.test(out.needs), 'Home\'s Needs you still lists each due step by itself: ' + out.needs);
  expect(!(await side()), 'Home: no sideways scroll');

  // ── 6. "Same person?" ──
  await go('leads/new', 900); await p.fill('#ldPlace', 'Behind Ross Creek'); await p.click('#ldWho summary'); await p.fill('#ldName', 'Dora Double'); await p.fill('#ldPhone', '0215550199'); await p.click('#ldSave'); await wait(1500);
  d = await db(); const gD = d.leads.find(l => l.place === 'Behind Ross Creek'), dup = gD.contact_id;
  expect(dup !== 'DD' && d.crm_contacts.some(c => c.id === 'DD' && !c.archived_at), 'nothing is joined by itself: the capture saved with a new person');
  out.doubt = await txt('#ldGoalPeople .ld-doubt');
  expect(/Same person as Dora Double, the record you already had\?/.test(out.doubt) && !!(await p.$('#ldGoalPeople [data-dsame]')) && !!(await p.$('#ldGoalPeople [data-dother]')), 'the lead shows "Same person as Dora Double?" with both answers: ' + out.doubt);
  await go('', 1200); out.homeDoubt = await txt('#pNeeds');
  expect(/Same person as Dora Double\?/.test(out.homeDoubt) && /Dora Double, the person you just saved on a lead · Lead, Behind Ross Creek/.test(out.homeDoubt) && !/on file/.test(out.homeDoubt), '(R1) Home\'s Needs you lists "Same person?", telling the two records apart: ' + out.homeDoubt);
  await go('leads', 1200); expect(/Same person\?/.test(await txt(`#ldRows li[data-lead="${gD.id}"]`)), 'the Leads card marks it');
  await rpc('agent_lead_step', { p_id: gD.id, p: { title: 'Call Dora', due_on: nzToday() } }); await rpc('agent_lead_touch', { p_id: gD.id, p: { channel: 'call' } });
  // (review F1) things Tim typed on the duplicate: a partner, notes, what they want (their own and this goal's), a tag
  await rpc('agent_lead_person', { p_id: gD.id, p: { as: 'partner', name: 'Pat Partner' } });
  await rpc('agent_contact_save', { p_contact: dup, p: { notes: 'Met at the school gate', want: { type: 'seller', motivation: 'Moving north' } } });
  await rpc('agent_lead_want', { p_id: gD.id, p: { timeframe: 'Before winter' } });
  await p.evaluate(async c => { await window.supabase.createClient('x', 'y').from('crm_contact_tags').insert({ contact_id: c, tag_id: 'TG1' }); }, dup);
  await rpc('agent_lead_person', { p_id: gD.id, p: { as: 'family', contact_id: 'DD' } });   // (R5) a relationship between the two records
  await go('leads/' + gD.id, 1500); await p.click('#ldGoalPeople [data-dsame]'); await wait(1200);
  d = await db();
  expect(d.leads.find(l => l.id === gD.id).contact_id === 'DD' && d.lead_people.some(x => x.lead_id === gD.id && x.contact_id === 'DD') && !d.lead_people.some(x => x.contact_id === dup), '"Same person": the goal is Dora\'s now');
  expect(!d.crm_tasks.some(t => t.contact_id === dup) && !d.crm_communication_links.some(x => x.contact_id === dup) && !!d.crm_contacts.find(c => c.id === dup).archived_at, 'no step or touch is left on the duplicate, which is archived (the existing rule)');
  expect(d.crm_contact_methods.some(m => m.contact_id === 'DD') && !(await p.$('.ld-doubt')), 'one person, the doubt answered');
  expect(d.crm_relationships.some(r => r.from_contact_id === 'DD' && r.relationship === 'partner') && /Met at the school gate/.test(d.crm_contacts.find(c => c.id === 'DD').notes || '')
    && (d.crm_profiles.find(w => w.contact_id === 'DD' && !w.lead_id && w.profile_type === 'seller') || {}).motivation === 'Moving north' && (d.crm_profiles.find(w => w.lead_id === gD.id) || {}).contact_id === 'DD'
    && (d.crm_contact_tags || []).some(x => x.contact_id === 'DD' && x.tag_id === 'TG1'), '(review F1) "Same person" carries the partner, the notes, both wants and the tag');
  // (R2) Dora is already a contact (on file), so the goal joined onto her is connected: pill and LockedOn tick
  expect(!!d.leads.find(l => l.id === gD.id).connected_at && /Connected/.test(await txt('.ld-sub')) && !!(await p.$('#ldLocked')), '(R2) "Same person" onto a contact: the goal is Connected, with the LockedOn tick');
  // (R5) the relationship between the two records stays on the archived one: Dora is never in her own People around them
  await go('people/DD', 1200); out.ddAround = await txt('#ppAround');
  expect(!(d.crm_relationships || []).some(r => r.from_contact_id === 'DD' && r.to_contact_id === 'DD') && !/Family/.test(out.ddAround) && /Pat Partner/.test(out.ddAround), '(R5) the kept person is not in their own People around them: ' + out.ddAround);
  await go('people/' + dup, 1200); expect(/was joined to this record when you said they were the same person/.test(await txt('#ppJoined')) && (await p.evaluate(() => location.pathname)) === '/portal/people/DD', 'the joined record\'s address opens the one it was joined to (105), and says so');
  const g2 = (await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Roslyn', name: 'Dora Double', phone: '021 555 0199' } })).data;
  expect(g2.person.doubt_contact === 'DD', 'the doubt is raised again for a second capture');
  await go('leads/' + g2.id, 1500); await p.click('#ldGoalPeople [data-dother]'); await wait(1000);
  d = await db(); expect(d.leads.find(l => l.id === g2.id).contact_id === g2.person.contact_id && !d.crm_contacts.find(c => c.id === g2.person.contact_id).archived_at && !(await p.$('.ld-doubt')), '"Someone else": two people, the doubt cleared');
  // (112) "I've connected" on the newer record isn't undone by "Same person": the one kept, still a lead, becomes a contact, and both goals say so
  const k1 = (await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Rbsb Hill', name: 'Kit Kept', phone: '021 000 0881' } })).data, k2 = (await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Rbsb Vale', name: 'Kit Kept', phone: '021 000 0881' } })).data;
  await rpc('agent_person_connect', { p_contact: k2.person.contact_id }); await go('leads/' + k2.id, 1500); await p.click('#ldGoalPeople [data-dsame]'); await wait(1200); d = await db();
  out.kept = [k1, k2].map(g => { const l = d.leads.find(x => x.id === g.id); return [l.contact_id === k1.person.contact_id, !!l.connected_at].join(); }).join(' ') + ' ' + d.crm_contacts.find(c => c.id === k1.person.contact_id).relationship;
  expect(k2.person.doubt_contact === k1.person.contact_id && out.kept === 'true,true true,true contact' && /Connected/.test(await txt('.ld-sub')), '(112) "Same person" keeps "I\'ve connected": ' + out.kept);
  // (review F2) the same name is a doubt whatever the details (a different number too); a shared value under another name is a doubt
  const g3 = (await rpc('agent_lead_create', { p: { kind: 'seller', place: 'Opoho', name: 'Dev Builder', phone: '021 555 0777' } })).data;
  expect(g3.person.doubt_contact === dev && /^Same name as Dev Builder/.test(g3.person.doubt), 'the same name with a different number is a doubt now: ' + g3.person.doubt);
  const g4 = (await rpc('agent_lead_create', { p: { kind: 'seller', place: 'Maori Hill', name: 'Erin Email', phone: '021 555 0401' } })).data;
  expect(g4.person.doubt_contact === 'EM', 'a record with only an email against a capture of the same name with only a phone: a doubt');
  const g5 = (await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Roslyn', name: 'Bob Brown', phone: '0215550300' } })).data;
  expect(g5.person.doubt_contact === 'RB' && /^Same number as Robert Brown/.test(g5.person.doubt), 'Bob and Robert with the same number: "Same number as Robert Brown": ' + g5.person.doubt);
  // the 'main' path: "Add the person to connect with" on a goal with nobody yet
  const g6 = (await rpc('agent_lead_create', { p: { kind: 'seller', place: 'Glenleith', notes: 'A sign up' } })).data;
  await go('leads/' + g6.id, 1500); await p.click('#ldAddP summary'); await p.fill('#ldPName', 'Robert Brown'); await p.click('#ldPSave'); await wait(1200);
  expect(/Same person as Robert Brown, the record you already had\?/.test(await txt('#ldGoalPeople')), 'the "Add the person to connect with" path raises "Same person?" too');
  await rpc('agent_lead_close', { p_id: g4.id, p_reason: 'other', p_note: '' }); await rpc('agent_lead_close', { p_id: g5.id, p_reason: 'other', p_note: '' }); await rpc('agent_lead_close', { p_id: g6.id, p_reason: 'other', p_note: '' });

  // ── (re-review R1) both records hold their own buyer want and the goal has its own: joined, never refused, nothing lost ──
  await rpc('agent_contact_save', { p_contact: 'DD', p: { want: { type: 'buyer', price_max: '500000' } } });
  const gW = (await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Saint Clair', name: 'Dora Double', phone: '021 555 0296' } })).data;
  await rpc('agent_contact_save', { p_contact: gW.person.contact_id, p: { want: { type: 'buyer', price_min: '450000', price_max: '620000', suburbs: ['Saint Clair', 'Kew'], bedrooms_min: '3', note: 'Near the beach' } } });
  await rpc('agent_lead_want', { p_id: gW.id, p: { price_max: '700000' } });
  await go('leads/' + gW.id, 1500); await p.click('#ldGoalPeople [data-dsame]'); await wait(1200); d = await db();
  const ddNotes = d.crm_contacts.find(c => c.id === 'DD').notes || '';
  expect(!!d.crm_contacts.find(c => c.id === gW.person.contact_id).archived_at && d.leads.find(l => l.id === gW.id).contact_id === 'DD'
    && /From the record joined on .*, what they want as a buyer: price from \$450,000; price to \$620,000; areas Saint Clair, Kew; bedrooms at least 3; note Near the beach\./.test(ddNotes)
    && (d.crm_profiles.find(w => w.contact_id === 'DD' && !w.lead_id && w.profile_type === 'buyer') || {}).price_max === 500000 && (d.crm_profiles.find(w => w.lead_id === gW.id) || {}).price_max === 700000,
    '(R1) joined, not refused; the duplicate\'s want is written out on the kept record; both other wants unchanged: ' + ddNotes);
  expect(!/Dora Double/.test(ddNotes.split('\n').filter(x => /^From the record/.test(x)).join(' ')), '(R1) the words tell the two records apart without naming them side by side');
  await go('people/DD', 1200); expect(/what they want as a buyer: price from \$450,000/.test(await txt('#ppCard')), '(R1) the duplicate\'s want is readable on the kept person\'s page');
  // (R2) the other two routes: Add a goal for someone already a contact; the 'main' path naming an existing contact
  await go('people/DD', 1200); await p.click('#ppAddGoal summary'); await p.check('input[name="pgPlace"][value="unknown"]'); await p.fill('#pgPlaceT', 'Dora\'s bach'); await p.click('#pgSave'); await wait(1200);
  d = await db(); const gDA = d.leads.find(l => l.place === 'Dora\'s bach');
  await go('leads/' + gDA.id, 1500); expect(!!gDA.connected_at && /Connected/.test(await txt('.ld-sub')) && !!(await p.$('#ldLocked')), '(R2) Add a goal for a contact: Connected, with the LockedOn tick');
  const gM = (await rpc('agent_lead_create', { p: { kind: 'seller', place: 'Dalmore', notes: 'A for sale sign' } })).data;
  await rpc('agent_lead_person', { p_id: gM.id, p: { as: 'main', contact_id: 'RB' } });
  await go('leads/' + gM.id, 1500); d = await db(); expect(!!d.leads.find(l => l.id === gM.id).connected_at && /Connected/.test(await txt('.ld-sub')) && !!(await p.$('#ldLocked')), '(R2) the main path naming an existing contact: Connected, with the tick');
  // (R4) connect first away to a lead and back keeps the day she became a contact
  const since = d.crm_contacts.find(c => c.id === 'DD').contact_since;
  await rpc('agent_lead_people_add', { p_id: gDA.id, p: { name: 'Lia Lead', part: 'family' } }); const lia = (await db()).crm_contacts.find(c => c.display_name === 'Lia Lead').id;
  await rpc('agent_lead_people_set', { p_id: gDA.id, p_contact: lia, p: { connect_first: true } }); d = await db();
  expect(!d.leads.find(l => l.id === gDA.id).connected_at, '(R4) with a lead to connect first, the goal is not connected');
  await rpc('agent_lead_people_set', { p_id: gDA.id, p_contact: 'DD', p: { connect_first: true } }); d = await db();
  expect(!!since && d.leads.find(l => l.id === gDA.id).connected_at === since, '(R4) back to Dora: the goal\'s date is the day she became a contact (contact_since), not today');

  // ── (T1) close a goal, connect the person through another goal, reopen: the goal is Connected, with its pill and LockedOn tick ──
  const t1a = (await rpc('agent_lead_create', { p: { kind: 'seller', place: 'Kew', name: 'Tia Twogoals' } })).data, tia = t1a.person.contact_id;
  const t1b = (await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Kew', contact_id: tia } })).data;
  await rpc('agent_lead_close', { p_id: t1a.id, p_reason: 'other', p_note: '' });
  await go('leads/' + t1b.id, 1500); await p.click('#pfConnect'); await wait(1000);
  await go('leads/' + t1a.id, 1500); await p.click('#ldReopen'); await wait(1200); d = await db();
  expect(!!d.leads.find(l => l.id === t1a.id).connected_at && /Connected/.test(await txt('.ld-sub')) && !!(await p.$('#ldLocked')), '(T1) the reopened goal is Connected, with its pill and the LockedOn tick');
  // ── (T2) two records with very long notes joined: the kept notes save again unchanged or shorter; longer is refused plainly ──
  const t2a = (await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Roslyn', name: 'Lena Longnotes' } })).data, lena = t2a.person.contact_id;
  await rpc('agent_contact_save', { p_contact: lena, p: { notes: 'a'.repeat(15000) } });
  const t2b = (await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Opoho', name: 'Lena Longnotes' } })).data;
  await rpc('agent_contact_save', { p_contact: t2b.person.contact_id, p: { notes: 'b'.repeat(15000) } });
  await rpc('agent_person_link_resolve', { p_link: (await rpc('agent_lead_get', { p_id: t2b.id })).data.doubts[0].link_id, p_same: true });
  d = await db(); const long = d.crm_contacts.find(c => c.id === lena).notes || '';
  expect(long.length > 20000 && /From the record joined on .*, their notes: b+\.$/.test(long), '(T2) everything typed is kept, on its own dated line: ' + long.length);
  await go('people/' + lena, 1200); await p.click('#ppEdit summary'); await wait(1000);
  r = await rpc('agent_contact_save', { p_contact: lena, p: { notes: long.replace(/\n/g, ' ').slice(0, long.length - 50) } });
  const r2 = await rpc('agent_contact_save', { p_contact: lena, p: { notes: long.replace(/\n/g, ' ') + ' and more' } });
  d = await db();
  expect(!(await txt('#ppEdit')).includes('too long') && !r.err && /That is too long/.test(r2.err || '') && d.crm_contacts.find(c => c.id === lena).notes.length === long.length - 50, '(T2) saved again unchanged and shorter; longer refused with the plain message: ' + (r.err || '') + ' / ' + (r2.err || ''));

  // ── (review F3) "Same person" on a duplicate co-owner who has another goal: the First visit lists each person once ──
  const gT = (await rpc('agent_lead_create', { p: { kind: 'seller', address: '9 Twice Road, Kenmure, Dunedin', name: 'Cara Coowner' } })).data;
  const tw = (await rpc('agent_lead_people_add', { p_id: gT.id, p: { name: 'Otis Twin', part: 'co_owner' } })).data;
  const gT2 = (await rpc('agent_lead_create', { p: { kind: 'buyer', place: 'Mosgiel', contact_id: tw.contact_id } })).data;
  expect(tw.doubt_contact === 'OT', 'the added co-owner may be Otis already on record');
  await go('leads/' + gT.id, 1500); await p.click('#ldGoalPeople [data-dsame]'); await wait(1200); d = await db();
  const twice = (await rpc('agent_lead_people_for', { p_property: gT.property_id })).data;
  expect(twice.filter(x => x.name === 'Otis Twin').length === 1 && twice.some(x => x.contact_id === 'OT') && !d.crm_property_links.some(x => x.contact_id === tw.contact_id && x.property_id === gT.property_id && x.is_current)
    && !d.crm_contacts.find(c => c.id === tw.contact_id).archived_at && d.leads.find(l => l.id === gT2.id).contact_id === tw.contact_id, 'the duplicate\'s owner link at the place ends; their other goal stays theirs; From your lead lists Otis once: ' + JSON.stringify(twice.map(x => x.name)));

  // ── (review F4) each goal keeps its own "what they want" ──
  await go('people/' + mary, 1200); await p.click('#ppAddGoal summary'); await p.check('input[name="pgKind"][value="buyer"]');
  await p.fill('#pgBArea', 'Roslyn'); await p.fill('#pgBBeds', '4'); await p.fill('#pgBMax', '900000'); await p.click('#pgSave'); await wait(1200);
  d = await db(); const gBuy2 = d.leads.find(l => l.kind === 'buyer' && l.contact_id === mary && l.place === 'Roslyn, 4 bedrooms or more');
  expect(gBuy2 && (d.crm_profiles.find(w => w.lead_id === gBuy2.id) || {}).price_max === 900000 && (d.crm_profiles.find(w => w.lead_id === gBuy.id) || {}).bedrooms_min === 3, 'a second buyer goal keeps its own wants; the first goal\'s are unchanged');
  await go('leads/' + g1.id, 1500); await p.click('#ldSeenFold summary'); await p.fill('#lwMot', 'Downsizing'); await wait(1500); await p.click('#ldSeenFold > summary'); await wait(1500); d = await db();
  expect((d.crm_profiles.find(w => w.lead_id === g1.id) || {}).motivation === 'Downsizing' && /Downsizing/.test(await txt('#ldWantV')) && (d.crm_profiles.find(w => w.lead_id === gBuy.id) || {}).bedrooms_min === 3 && !d.crm_profiles.some(w => w.contact_id === mary && !w.lead_id), 'the seller goal\'s wants are its own, edited on the lead; nothing else changes');
  await go('people/' + mary, 1200); out.goalWants = await txt('#ppGoals');
  expect(/Wants: .*3\+ bedrooms/.test(out.goalWants) && /Wants: .*900,000/.test(out.goalWants), 'the person page shows each goal\'s wants with the goal: ' + out.goalWants);

  // ── First visit: "From your lead" offers every person, and files another owner by their record ──
  const gO = (await rpc('agent_lead_create', { p: { kind: 'seller', address: '20 Made-up Lane, Kenmure, Dunedin', name: 'Olive Owner' } })).data;
  const otto = (await rpc('agent_lead_person', { p_id: gO.id, p: { as: 'owner', name: 'Otto Owner' } })).data.contact_id;
  await rpc('agent_lead_people_add', { p_id: gO.id, p: { name: 'Nell Next Door', part: 'neighbour' } });
  const offered = (await rpc('agent_lead_people_for', { p_property: gO.property_id })).data;
  expect(offered.length === 3 && offered.find(x => x.contact_id === otto).part === 'co_owner', 'From your lead: every person on the lead, with their part: ' + JSON.stringify(offered.map(x => [x.name, x.part])));
  await go('properties/' + gO.property_id + '/first-visit/new', 2500);
  await p.click('[data-fvsec="who"]'); await wait(1500);
  out.fromLead = await txt('#fvFromLead');
  expect(/Otto Owner/.test(out.fromLead) && /Owner, selling together, from your lead/.test(out.fromLead) && /Nell Next Door/.test(out.fromLead) && /Neighbour, selling together/.test(out.fromLead), 'the First visit offers each person with their part: ' + out.fromLead);
  const n0 = (await db()).crm_contacts.length;
  await p.click(`[data-fvlead="${otto}"]`); await wait(600); await p.click('#fvSendNow').catch(() => null); await wait(2500);
  d = await db();
  expect(d.crm_contacts.length === n0 && (d.property_people || []).some(x => x.property_id === gO.property_id && x.contact_id === otto), 'another owner is filed by their existing record, not as a second person');
  // the old button: agent_lead_connect connects only the person to connect with first
  await rpc('agent_lead_connect', { p_id: gO.id }); d = await db();
  expect(d.crm_contacts.find(c => c.id === otto).relationship === 'lead' && d.crm_contacts.find(c => c.id === gO.person.contact_id).relationship === 'contact', 'agent_lead_connect no longer makes the other owner a contact');

  // ── "Use that record" ──
  await rpc('agent_contact_owns', { p_contact: ned, p: { address: '7 Record Street, Mosgiel, Dunedin' } });
  await go('leads/' + gThird.id, 1500); await p.click('#ldAddrFold summary'); await p.fill('#ldAddr', '7 Record St, Mosgiel, Dunedin'); await p.click('#ldAddrSave'); await wait(900);
  expect(/a place that is not a property file/.test(await txt('#ldAddrFold')) && !!(await p.$('#ldUse')), 'an address held by a place that is not a file: "Use that record" is offered');
  await p.click('#ldUse'); await wait(1200); d = await db();
  const rec = d.properties.find(x => x.address === '7 Record Street, Mosgiel, Dunedin');
  expect(d.leads.find(l => l.id === gThird.id).property_id === rec.id && d.person_links.some(x => x.source === 'lead' && x.source_id === gThird.id && x.property_id === rec.id), 'the lead points at that record now, its people with it');
  r = await rpc('agent_lead_use_record', { p_id: gBuy.id, p_property: rec.id, p_address: '7 Record Street, Mosgiel, Dunedin' }); expect(!!r.err, 'a buyer goal has no place to move');
  r = await rpc('agent_lead_use_record', { p_id: gO.id, p_property: 'P1', p_address: '3 Example Road, Pine Hill, Dunedin' }); expect(!!r.err, 'never onto a property file by this route: ' + r.err);

  // ── Archive and bring back ──
  await go('people/' + mary, 1200); await p.click('#ppArchive summary'); await p.click('#ppArchiveGo'); await p.click('#ppArchiveGo'); await wait(900);
  expect(/open goal/.test(await txt('#ppArchive')), 'a person with an open goal is not archived, with the reason: ' + await txt('#ppArchive'));
  r = await rpc('agent_person_archive', { p_contact: otto }); expect(/property file/.test(r.err || ''), 'someone on a property file stays: ' + r.err);
  r = await rpc('agent_person_restore', { p_contact: dup }); expect(/joined/.test(r.err || ''), 'a record joined to another person is not brought back: ' + r.err);
  await rpc('agent_lead_close', { p_id: g3.id, p_reason: 'other', p_note: '' });
  const dev2 = g3.person.contact_id;
  await go('people/' + dev2, 1200); await p.click('#ppArchive summary'); await p.click('#ppArchiveGo'); await p.click('#ppArchiveGo'); await wait(1200);
  d = await db(); expect(!!d.crm_contacts.find(c => c.id === dev2).archived_at && (await p.evaluate(() => location.pathname)) === '/portal/people', 'archived (nothing deleted), back on People');
  out.arch = await txt('#pArchived');
  expect(/Archived 1/.test(out.arch) && /Dev Builder/.test(out.arch), 'People has a folded Archived group: ' + out.arch);
  // (review F6) reopening a goal whose person is archived is refused, with the reason
  r = await rpc('agent_lead_reopen', { p_id: g3.id }); expect(r.err === 'Bring Dev Builder back from Archived first', 'reopening needs the person brought back first: ' + r.err);
  await p.click('#pArchived summary'); await p.click(`[data-restore="${dev2}"]`); await wait(1000);
  d = await db(); expect(!d.crm_contacts.find(c => c.id === dev2).archived_at && !(await p.$('#pArchived')), 'Bring back');
  r = await rpc('agent_lead_reopen', { p_id: g3.id }); expect(!r.err, 'and then the goal reopens');
  await rpc('agent_lead_close', { p_id: g3.id, p_reason: 'other', p_note: '' });
  await rpc('agent_lead_person', { p_id: gBuy.id, p: { as: 'told_by', contact_id: dev2 } });
  r = await rpc('agent_person_archive', { p_contact: dev2 }); expect(/told you about an open lead/.test(r.err || ''), 'someone who told you about an open lead is not archived: ' + r.err);

  // ── The live page's calls still answer, with every field it reads ──
  const L = (await rpc('agent_leads', {})).data[0], G = (await rpc('agent_lead_get', { p_id: g1.id })).data, P = (await rpc('agent_person_get', { p_contact: mary })).data;
  expect(['id', 'kind', 'status', 'place', 'property_id', 'address', 'profile_only', 'contact_id', 'name', 'connected_at', 'became_file_at', 'step'].every(k => k in L)
    && ['property', 'person', 'owners', 'around', 'touches', 'steps', 'place_notes', 'note_key'].every(k => k in G) && ['owns', 'wants', 'touches', 'leads', 'around'].every(k => k in P), 'old fields are all still there');
  // no sideways scroll on the new views
  for (const a of ['leads', 'leads/' + g1.id, 'people/' + mary, 'people']) { await go(a, 1200); expect(!(await side()), a + ': no sideways scroll'); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { errs.push('crashed: ' + e.stack); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(0); });
