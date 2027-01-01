// 070: every visit to a sent appraisal (Tim, 19 December 2026, 8:46pm: "every time they open a report, I get notified, or at least it is
// logged and viewable under the leads or contact log"; "yes, as recommended", 8:52pm). Against the mock database (its
// vendor_appraisal_read mirrors 070, on the page's clock, moved with page.clock), invented people only (Robin, Casey and Jo Rbvisit,
// emails at example.com); the notify function is mocked, so nothing is sent to anyone. Covers:
//   a first open makes visit 1 and Tim's email in the old words; a reopen within the hour makes nothing and no email; the other version
//   within the hour is the same visit; more than an hour later a visit 2 row and the "came back" email; a second person is separate;
//   Home's Needs you shows one line per person and appraisal with the count, Done clears the whole group, and a later visit brings the
//   line back as "Visit n"; the Sent to the vendor card counts each person's visits (and "Not opened yet"), and folds What they did past
//   ten; the lead's and the person's history show each visit as theirs, with the name (several people) or the address (person page),
//   and nothing on the lead or the person changes (last contacted, touches, steps); 390 px with no sideways scroll, light and dark.
// Pictures: /tmp/shots-visits (Needs you, the Sent card, the lead's history, the person's history; light and dark).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const SHOTS = '/tmp/shots-visits'; fs.mkdirSync(SHOTS, { recursive: true });
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const AV = '11111111-aaaa-4aaa-8aaa-0000000000f1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000f1';
const TIM = 'agent-test@example.com', OWNER = 'rb-visit-owner@example.com', CONTACT = 'rb-visit-contact@example.com', THIRD = 'rb-visit-third@example.com';
const ADDR = 'RB 7 Visit Street, Rbvale';
// the clock: Monday 21 December 2026, 2pm in New Zealand (01:00 UTC), and minutes from it
const T0 = Date.parse('2026-12-21T01:00:00.000Z'), at = min => new Date(T0 + min * 60e3);
const pp = (n, legal, pref, email, role) => ({ id: '44444444-dddd-4ddd-8ddd-00000000f00' + n, property_id: P1, position: n, legal_name: legal, pref_name: pref, email, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role, created_at: at(-3000).toISOString(), updated_at: at(-3000).toISOString() });
const SEED = () => { const t = at(-3000).toISOString(); return { properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: t, cycle_at: null, created_at: t, updated_at: t }],
  property_people: [pp(1, 'Robin Rbvisit', 'Robin', OWNER, 'owner'), pp(2, 'Casey Rbvisit', 'Casey', CONTACT, 'contact'), pp(3, 'Jo Rbvisit', 'Jo', THIRD, 'owner')],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'RB visits', address: ADDR, prepared_for: 'Robin', prepared_on: t.slice(0, 10), status: 'draft', created_by: TIM, created_at: t, updated_at: t,
    setup: { v: 1, suburb: 'Rbvale' }, kind: 'standard', private_notes: '', fields: { ranges: [{ key: 'A', option: 'Your home', low: 500000, high: 550000 }] }, sections: [{ type: 'para', text: 'RB thanks for having me through.' }] }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] }; };

let B = null;
(async () => {
  const b = B = await chromium.launch();
  const mk = async scheme => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page (' + scheme + '): ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only|Not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    return { ctx, p };
  };
  let { ctx, p } = await mk('light');
  const wait = ms => p.waitForTimeout(ms || 700);
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const mails = () => p.evaluate(() => JSON.parse(localStorage.getItem('apMail') || '[]'));
  const as = (email, seed) => p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-' + em.split('@')[0], email: em } })); }, [seed || null, email, TIM]);
  const rpc = (name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]);
  const txt = s => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => '');
  const side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  // a phone-screen picture with the part at the top, below the portal's own bar
  const shot = async (sel, n) => { const el = await p.$(sel); if (!el) return errs.push('no ' + sel + ' to picture for ' + n);
    await el.evaluate(e => { e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -130); }); await wait(300); await p.screenshot({ path: path.join(SHOTS, n + '.png') }); };
  const opens = d => (d.appraisal_events || []).filter(e => e.kind === 'opened');
  // the vendor opens their appraisal link (the plain link: the newest copy sent to them; &v=1: version 1), at a time on the clock
  const visit = async (email, min, v) => { await p.clock.setFixedTime(at(min)); await as(email); await p.goto(OB + '?appraisal=' + AV + (v ? '&v=' + v : '')); await wait(1500); };

  // ── set-up: Tim sends version 1 to Robin, Casey and Jo, makes an updated version and sends it; a lead for the place, Robin and Casey on it ──
  await p.clock.setFixedTime(at(-2880)); await p.goto(PB); await as(TIM, SEED()); await p.goto(PB); await wait(600);
  let r = await rpc('agent_appraisal_send', { p_id: AV, p_recipients: [OWNER, CONTACT, THIRD], p_subject: 'RB', p_body: 'RB [the appraisal link]' });
  expect(!r.err, 'version 1 sent: ' + r.err);
  await p.clock.setFixedTime(at(-1440));
  r = await rpc('agent_appraisal_new_version', { p_id: AV }); const AV2 = r.data && (r.data.appraisal_id || r.data.id);
  expect(!r.err && AV2, 'an updated version made: ' + (r.err || JSON.stringify(r.data)));
  r = await rpc('agent_appraisal_send', { p_id: AV2, p_recipients: [OWNER, CONTACT, THIRD], p_subject: 'RB', p_body: 'RB [the appraisal link]' });
  expect(!r.err && r.data.version === 2, 'version 2 sent: ' + (r.err || r.data.version));
  r = await rpc('agent_lead_create', { p: { kind: 'seller', property_id: P1, name: 'Robin Rbvisit', email: OWNER } }); const LEAD = r.data && r.data.id, ROBIN = r.data && r.data.person && r.data.person.contact_id;
  expect(!r.err && LEAD && ROBIN, 'a lead for the place, Robin on it: ' + r.err);
  r = await rpc('agent_lead_people_add', { p_id: LEAD, p: { part: 'co_owner', name: 'Casey Rbvisit', email: CONTACT } });
  expect(!r.err, 'Casey added to the lead: ' + r.err);
  await rpc('agent_lead_touch', { p_id: LEAD, p: { channel: 'call', summary: 'RB talked through the appraisal' } });
  let d = await db();
  const keep = x => JSON.stringify({ leads: (x.leads || []).filter(l => l.id === LEAD), people: (x.crm_contacts || []).filter(c => [ROBIN].includes(c.id) || /Rbvisit/.test(c.display_name || '')),
    comms: x.crm_communications || [], links: x.crm_communication_links || [], tasks: x.crm_tasks || [], lp: x.lead_people || [] });
  const before = keep(d);
  const lastBefore = ((d.crm_contacts || []).find(c => c.id === ROBIN) || {}).last_contacted_at || null;
  const mail0 = (await mails()).length;

  // ── 1. Robin's first open: visit 1, Tim emailed in the old words ──
  await visit(OWNER, 0);
  d = await db(); let o = opens(d), m = await mails();
  out.first = { rows: o.map(e => e.detail), mail: m.slice(mail0).map(x => x.subject) };
  expect(o.length === 1 && o[0].actor === OWNER && JSON.stringify(o[0].detail) === '{"version":2,"visit":1}' && o[0].notified_at, 'first open: visit 1 (the newest copy, version 2), Tim told: ' + JSON.stringify(out.first));
  expect(m.length === mail0 + 1 && m[m.length - 1].subject === 'Robin opened their appraisal: ' + ADDR && m[m.length - 1].to === 'tim', 'the old wording, to Tim: ' + JSON.stringify(out.first.mail));
  // ── 2. a reopen 20 minutes later, and version 1 by its own link 40 minutes in: the same visit, nothing new, no email ──
  await visit(OWNER, 20); await visit(OWNER, 40, 1);
  d = await db(); o = opens(d); m = await mails();
  expect(o.length === 1 && m.length === mail0 + 1, 'a reopen within the hour, and the other version within it: no row, no email: ' + o.length + ' rows, ' + (m.length - mail0) + ' emails');
  // ── 3. more than an hour after the last visit began (61 minutes): visit 2, "came back" ──
  await visit(OWNER, 61);
  d = await db(); o = opens(d); m = await mails();
  out.second = { rows: o.map(e => e.detail), mail: m.slice(mail0).map(x => x.subject) };
  expect(o.length === 2 && JSON.stringify(o[1].detail) === '{"version":2,"visit":2}', 'an hour later: visit 2: ' + JSON.stringify(out.second));
  expect(m.length === mail0 + 2 && m[m.length - 1].subject === 'Robin came back to their appraisal: ' + ADDR && m[m.length - 1].to === 'tim', 'the "came back" email to Tim: ' + JSON.stringify(out.second.mail));
  // ── 4. Casey, in the same hour: their own visit 1 ──
  await visit(CONTACT, 65);
  d = await db(); o = opens(d); m = await mails();
  expect(o.length === 3 && o[2].actor === CONTACT && o[2].detail.visit === 1 && m[m.length - 1].subject === 'Casey opened their appraisal: ' + ADDR, 'a second person is separate: their visit 1, the first-visit email');
  // ── 5. Robin a third time ──
  await visit(OWNER, 140);
  d = await db(); o = opens(d).filter(e => e.actor === OWNER);
  expect(o.length === 3 && o[2].detail.visit === 3, 'Robin\'s third visit: ' + JSON.stringify(o.map(e => e.detail)));

  // ── 6. Home's Needs you: one line for Robin (3 visits), one for Casey (a first visit, as before) ──
  await p.clock.setFixedTime(at(180)); await as(TIM); await p.goto(PB); await wait(1800);
  let needs = await p.$$eval('#pNewsList li', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
  out.needs = needs.filter(x => /Rbvisit|Robin|Casey/.test(x));
  const robinLines = needs.filter(x => /Robin/.test(x)), caseyLines = needs.filter(x => /Casey/.test(x));
  expect(robinLines.length === 1 && /Robin opened the appraisal again/.test(robinLines[0]) && /3 visits since you last looked, latest 21 Dec 2026, 4:20/.test(robinLines[0]), 'Needs you: one line for Robin with the count and the latest: ' + JSON.stringify(robinLines));
  expect(caseyLines.length === 1 && /Casey opened it/.test(caseyLines[0]) && /Their appraisal, 21 Dec 2026, 3:05/.test(caseyLines[0]), 'Needs you: Casey\'s first visit reads as before: ' + JSON.stringify(caseyLines));
  expect(!(await side()), 'Home: no sideways scroll at 390 px');
  await shot('#pHome .ph-feed', 'needs_you_light');
  // Done on Robin's line marks all three seen in one call
  const robinDone = await p.$$eval('#pNewsList li', l => { const i = l.findIndex(x => /Robin opened the appraisal again/.test(x.textContent)); const b = i >= 0 && l[i].querySelector('[data-needdone]'); return b ? b.dataset.needdone : null; });
  expect(robinDone != null, 'Robin\'s line has Done');
  if (robinDone != null) { await p.click(`[data-needdone="${robinDone}"]`); await wait(1500); }
  d = await db(); o = opens(d);
  expect(o.filter(e => e.actor === OWNER).every(e => e.seen_at) && o.filter(e => e.actor === CONTACT).every(e => !e.seen_at), 'Done: every one of Robin\'s visits seen, Casey\'s not');
  needs = await p.$$eval('#pNewsList li', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
  expect(!needs.some(x => /Robin/.test(x)) && needs.some(x => /Casey opened it/.test(x)), 'Robin\'s line gone, Casey\'s still there');
  // a later visit brings Robin's line back, as that visit
  await visit(OWNER, 270);
  await p.clock.setFixedTime(at(280)); await as(TIM); await p.goto(PB); await wait(1800);
  needs = await p.$$eval('#pNewsList li', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
  out.needsLater = needs.filter(x => /Robin/.test(x));
  expect(out.needsLater.length === 1 && /Robin opened the appraisal again/.test(out.needsLater[0]) && /Visit 4, 21 Dec 2026, 6:30/.test(out.needsLater[0]), 'a later visit: the line back as "Visit 4": ' + JSON.stringify(out.needsLater));

  // ── 7. more visits (each over an hour apart, read directly), then the Sent to the vendor card ──
  await as(OWNER); await p.goto(OB + '?blank=1'); await wait(600);
  for (let i = 1; i <= 8; i++) { await p.clock.setFixedTime(at(270 + i * 70)); const x = await rpc('vendor_appraisal_read', { p_id: AV }); expect(!x.err && x.data.event_id, 'visit ' + (4 + i) + ' made: ' + (x.err || JSON.stringify(x.data && x.data.event_id))); }
  await p.clock.setFixedTime(at(270 + 8 * 70 + 10)); const none = await rpc('vendor_appraisal_read', { p_id: AV, p_version: 1 });
  expect(!none.err && none.data.event_id === null, 'ten minutes after a visit, version 1: none');
  d = await db(); o = opens(d).filter(e => e.actor === OWNER);
  expect(o.length === 12 && o.map(e => e.detail.visit).join(',') === '1,2,3,4,5,6,7,8,9,10,11,12', 'Robin\'s visits numbered 1 to 12: ' + o.map(e => e.detail.visit).join(','));
  await p.clock.setFixedTime(at(1000)); await as(TIM); await p.goto(PB + 'appraisals/' + AV2); await wait(1800);
  out.visitsCard = await p.$$eval('#apVisits p', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
  expect(out.visitsCard.length === 3 && /^Robin: opened 12 times, last 22 Dec 2026, 3:50 am$/.test(out.visitsCard[0]) && /^Casey: opened once, last 21 Dec 2026, 3:05 pm$/.test(out.visitsCard[1]) && /^Jo: Not opened yet$/.test(out.visitsCard[2]),
    'the Sent card: each person, their visits and the latest, or Not opened yet: ' + JSON.stringify(out.visitsCard));
  const evN = await p.$$eval('#apEvents > li', l => l.length), moreN = await p.$$eval('#apEventsMore li', l => l.length), moreS = await txt('#apEventsMore summary');
  out.whatTheyDid = { shown: evN, folded: moreN, summary: moreS };
  expect(evN === 10 && moreN === 3 && moreS === 'Show the other 3' && !(await p.$eval('#apEventsMore', e => e.open)), 'What they did: the newest 10, the other 3 folded away: ' + JSON.stringify(out.whatTheyDid));
  expect(/opened it/.test(await txt('#apEvents li')) && /visit 12/.test(await txt('#apEvents li')), 'each visit listed, with its number: ' + await txt('#apEvents li'));
  expect(!(await side()), 'the appraisal page: no sideways scroll at 390 px');
  await p.click('#apEventsMore summary'); await wait(300);
  expect(!(await side()), 'the fold open: no sideways scroll');
  await p.click('#apEventsMore summary'); await wait(200);
  await shot('#apSent h3', 'sent_card_light');

  // ── 8. the lead's history and the person's: each visit theirs, by date among the touches; nothing on the lead or person changed ──
  // 105: the goal opened on the home's own page has everyone's visits; a person's page has only their own (below)
  const homeGoal = async () => { await p.goto(PB + 'properties/' + P1); await wait(1800); await p.evaluate(() => { document.querySelector('#pf-lead').open = true; }); if (!(await p.$('#ldVisits'))) await p.click(`[data-goal="${LEAD}"] > summary`); await wait(900); };
  await homeGoal();
  const lt = await p.$$eval('#ldVisits li', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
  out.leadHistory = lt.slice(0, 4).concat(['...', lt.length + ' lines']);
  const lv = lt.filter(x => /^Opened the appraisal/.test(x));
  expect(lv.length === 13 && lv.filter(x => /Robin/.test(x)).length === 12 && lv.filter(x => /Casey/.test(x)).length === 1, 'the lead: all 13 visits, each with the person\'s name (two people on it): ' + lv.length);
  expect(lv.every(x => /Their visit/.test(x)) && /Opened the appraisal \(version 2\)/.test(lv[0]) && lv[0] === 'Opened the appraisal (version 2) today, 3:50am · Robin Their visit', 'worded as their visit, version and time: ' + lv[0]);
  const td = await p.$$eval('#pfDiary li[data-dy]', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
  expect(td.length === 1 && /^Call/.test(td[0]) && /RB talked through the appraisal/.test(td[0]) && lt.length === lv.length, 'Tim\'s own touch is in the home\'s Diary, once, and the visits are not mixed into it: ' + JSON.stringify(td));
  expect(/^Appraisal visits/.test(await txt('#ldVisits h3')), 'under their own heading');
  // review: a long history folds after the newest ten, and every visit names who it was, whatever the lead's people (a co-owner the
  // appraisal also went to, or a former owner, must never read as the lead's own person)
  expect((await p.$$eval('#ldVisits > ul.ld-touches > li', l => l.length)) === 10 && /Show the other 3/.test(await txt('#ldVisits details.ld-fold summary')), 'the lead history folds after ten');
  expect(lv.every(x => /· (Robin|Casey) Their visit$/.test(x)), 'every visit on the lead names who it was');
  expect(!(await side()), 'the lead page: no sideways scroll at 390 px');
  await shot('#ldVisits', 'lead_history_light');
  await p.goto(PB + 'people/' + ROBIN); await wait(1800);
  const pt = await p.$$eval('#ppDiary .ld-touches li', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim())).catch(() => []);
  const pv = pt.filter(x => /^Opened the appraisal/.test(x));
  out.personHistory = pt.slice(0, 3);
  expect(pv.length === 12 && pv.every(x => x.includes(ADDR) && /Their visit/.test(x) && !/Casey/.test(x)), 'the person: Robin\'s 12 visits, each with the address, none of Casey\'s: ' + pv.length + ' ' + JSON.stringify(pv[0]));
  expect(!(await side()), 'the person page: no sideways scroll at 390 px');
  await shot('#ppDiary .ld-touches', 'person_history_light');
  d = await db();
  expect(keep(d) === before, 'no visit touched the lead, its people, touches, links or steps');
  expect((((d.crm_contacts || []).find(c => c.id === ROBIN) || {}).last_contacted_at || null) === lastBefore, 'Robin\'s last contacted unchanged: ' + lastBefore);
  expect(!(d.crm_communications || []).some(c => /appraisal/i.test(c.channel || '') && !/RB talked/.test(c.summary || '')) && (d.crm_communications || []).length === 1, 'nothing written to the touches: ' + (d.crm_communications || []).length);

  // ── 9. dark mode: the same three places ──
  const snap = await p.evaluate(() => ({ db: localStorage.getItem('mockdb'), s: localStorage.getItem('mocksession'), a: localStorage.getItem('mockAgents') }));
  await ctx.close(); ({ ctx, p } = await mk('dark'));
  await p.clock.setFixedTime(at(1000)); await p.goto(PB); await p.evaluate(x => { localStorage.setItem('mockdb', x.db); localStorage.setItem('mocksession', x.s); localStorage.setItem('mockAgents', x.a); }, snap);
  await p.goto(PB); await wait(1800); expect(!(await side()), 'Home (dark): no sideways scroll'); await shot('#pHome .ph-feed', 'needs_you_dark');
  await p.goto(PB + 'appraisals/' + AV2); await wait(1800); expect(!(await side()), 'the appraisal page (dark): no sideways scroll'); await shot('#apSent h3', 'sent_card_dark');
  await homeGoal(); expect(!(await side()), 'the lead page (dark): no sideways scroll'); await shot('#ldVisits', 'lead_history_dark');
  await p.goto(PB + 'people/' + ROBIN); await wait(1800); expect(!(await side()), 'the person page (dark): no sideways scroll'); await shot('#ppCard .ld-touches', 'person_history_dark');
  const ink = await p.evaluate(() => { const li = document.querySelector('.ld-visit'); if (!li) return null; const c = getComputedStyle(li).color, bg = getComputedStyle(document.body).backgroundColor; return { c, bg }; });
  out.darkInk = ink;
  expect(ink && ink.c !== ink.bg, 'dark: the visit line reads (ink differs from the page)');

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(async e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat(['crashed: ' + e.stack]) }), null, 1)); if (B) await B.close().catch(() => null); });
