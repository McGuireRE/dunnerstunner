// 073: one timeline per property, the rest (job 2(a), Tim 22 December 2026; storyboard screens 4 and 11, Settings, the person page,
// new owners). Against the mock database, invented homes and people only (RB homes in Rbvale, emails at example.com); the notify
// function is mocked, so nothing is sent to anyone. Covers:
//   a seller's lead place (a profile, not a file) has its timeline and the card on the lead page; No date yet (screen 11): Warm runs
//   open-ended and every stage from Appraise on is a dateless ghost; the person page shows the stage of the home they are selling;
//   Settings, Timeline templates: rename a segment and add a step (used the next time it is applied), archive and bring back, a new one;
//   the seller's page (?timeline=<home>, screen 4): Appraisal to Settlement only (never Capture, Warm or Re-circle), no notes, nothing
//   hidden, estimates "around", Offers "as they come in", Conditions and Settlement "to be set by the offer" until an offer is
//   accepted and the home is at Conditions, and then their dates, the method with its finish, Add to my calendar (an .ics of the dated steps), a comment saved, emailed to Tim
//   through the "Send a message" path (type contact), and on Home's Needs you as one line (the message line folded into it), Done marks
//   both; a stranger's link shows nothing; the steps speak to the seller and Tim's own checklist stays hidden; as the database does, a
//   stretched end takes a proposed finish and the end-counted steps, No date yet clears them from the ghosts (and the seller sees no
//   date there), a specified finish stays when its segment comes off, a wrong kind of value is refused in plain words; new owners start
//   a fresh timeline at Capture, not all done, the old one kept read only, and a past owner still party to their own agreement neither
//   reads nor comments on it; 390 px, light and dark.
// Pictures: /tmp/shots-timeline-seller.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const SHOTS = '/tmp/shots-timeline-seller'; fs.mkdirSync(SHOTS, { recursive: true });
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const P1 = '22222222-bbbb-4bbb-8bbb-0000000007b1', AV = '11111111-aaaa-4aaa-8aaa-0000000007b1';
const TIM = 'agent-test@example.com', OWNER = 'rb-tls-owner@example.com', STRANGER = 'rb-tls-stranger@example.com';
const ADDR = 'RB 30 Seller Road, Rbvale', LEADADDR = 'RB 4 Lead Lane, Rbvale';
const T0 = Date.parse('2026-12-22T01:00:00.000Z'), at = min => new Date(T0 + min * 60e3);
const day = n => new Date(T0 + 13 * 36e5 + n * 864e5).toISOString().slice(0, 10);
const SEED = () => { const t = at(-30 * 1440).toISOString(), a = at(-10 * 1440).toISOString();
  return { properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: t, cycle_at: null, created_at: t, updated_at: t }],
    property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000007b1', property_id: P1, position: 1, legal_name: 'Robin Rbseller', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agent', role: 'owner', created_at: t }],
    agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [], property_events: [],
    appraisal_views: [{ id: AV, property_id: P1, title: 'RB seller', address: ADDR, prepared_for: 'Robin', prepared_on: a.slice(0, 10), status: 'draft', created_by: TIM, created_at: a, updated_at: a,
      setup: { v: 1, suburb: 'Rbvale' }, kind: 'standard', private_notes: '', fields: { ranges: [] }, sections: [] }],
    appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] }; };

let B = null;
(async () => {
  const b = B = await chromium.launch();
  const mk = async scheme => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true, acceptDownloads: true }); ctx.setDefaultTimeout(10000);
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
  const put = fn => p.evaluate(src => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', src))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, fn);
  const as = (email, seed) => p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-' + em.split('@')[0], email: em } })); }, [seed || null, email, TIM]);
  const rpc = (name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]);
  const txt = s => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => '');
  const side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const shot = async (sel, n) => { const el = await p.$(sel); if (!el) return errs.push('no ' + sel + ' to picture for ' + n);
    await el.evaluate(e => { e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -130); }); await wait(300); await p.screenshot({ path: path.join(SHOTS, n + '.png') }); };
  const tap = async sel => { await p.click(sel); await wait(500); };
  const TLof = (d, pid) => (d.property_timelines || []).find(t => t.property_id === pid && !t.closed_at);
  const STof = (d, pid, n) => (d.timeline_stages || []).find(s => s.timeline_id === TLof(d, pid).id && s.stage === n);

  // ── 1. a seller's lead place: its timeline, the card on the lead page, and No date yet (screen 11) ──
  await p.clock.setFixedTime(at(0)); await p.goto(PB); await as(TIM, SEED()); await p.goto(PB); await wait(800);
  let r = await rpc('agent_lead_create', { p: { kind: 'seller', address: LEADADDR, name: 'Casey Rblead', email: 'rb-tls-lead@example.com' } });
  const LEAD = r.data && r.data.id, CASEY = r.data && r.data.person && r.data.person.contact_id;
  expect(!r.err && LEAD, 'a seller lead with a place: ' + r.err);
  let d = await db(); const lead = d.leads.find(l => l.id === LEAD), P2 = lead && lead.property_id;
  expect(P2 && (d.properties.find(x => x.id === P2) || {}).profile_only, 'its place is a profile, not a file');
  await rpc('agent_timelines_brief', {});   // (the database's trigger starts it as the lead is saved; the mock starts it on the next read)
  if (CASEY) { r = await rpc('agent_person_connect', { p_contact: CASEY }); expect(!r.err, 'connected: ' + r.err); }
  await p.goto(PB + 'leads/' + LEAD); await wait(1600);
  const lc = await txt('#ldPage #tlCard'); out.leadCard = lc.slice(0, 160);
  expect(/Stage 1 of 9: Capture/.test(lc) && /Move to Warm\?/.test(lc), 'the lead page has the card at Capture, suggesting Warm: ' + lc.slice(0, 160));
  expect(!(await side()), 'the lead page with the card: no sideways scroll');
  await tap('#ldPage #tlCard [data-tlmove]'); await wait(700);
  d = await db(); expect(TLof(d, P2).stage === 2, 'moved to Warm from the lead page');
  expect(/Stage 2 of 9: Warm/.test(await txt('#ldPage #tlCard')), 'the card shows Warm');
  await p.goto(PB + 'properties/' + P2 + '/timeline/plan'); await wait(1600);
  expect(/Plan from a date/.test(await txt('#tlSheetH')), 'a lead place\'s timeline opens, with the Plan sheet from its address');
  await p.check('#tlSheet input[name="tpK"][value="none"]'); await wait(300);
  expect(await p.$eval('#tpDateW', e => e.hidden), 'No date yet: no date to pick');
  expect(/grey ghost/.test(await txt('#tpW')), 'it says what no date yet means: ' + await txt('#tpW'));
  await tap('#tpGo'); await wait(800);
  d = await db(); const t2 = TLof(d, P2);
  expect(t2.target_kind === 'none' && t2.open_ended === true, 'saved as no date yet, open-ended');
  expect(STof(d, P2, 2).starts_on && !STof(d, P2, 2).ends_on, 'Warm runs on with no end');
  expect([3, 4, 5, 7, 8].every(n => !STof(d, P2, n).starts_on && !STof(d, P2, n).ends_on), 'no dates from Appraise on');
  expect(await p.$('#tlG .tlg-open'), 'Warm is drawn open-ended');
  expect((await p.$$('#tlG .tlg-ghost')).length === 5 && (await p.$$('#tlG .tlg-dot.gh')).length === 1, 'ghosts from Appraise on: five dashed bars and a dashed dot: ' + (await p.$$('#tlG .tlg-ghost')).length);
  expect(/Warm\s*.*nurturing, no date yet/.test(await txt('#tlStages')), 'Warm reads nurturing, no date yet');
  expect(/No date yet: an open time frame/.test(await txt('#tlTarget')), 'their date: no date yet');
  expect(!(await side()), 'the no-date timeline: no sideways scroll'); await shot('#tlGantt', 'no_date_light');

  // ── 2. the person page: the stage of the home they are selling ──
  if (CASEY) { await p.goto(PB + 'people/' + CASEY); await wait(1800);
    const ps = await txt('#ppTl'); out.person = ps;
    expect(ps.includes(LEADADDR) && /Stage 2 of 9: Warm/.test(ps), 'the person page shows the stage of their home: ' + ps);
    expect(!(await side()), 'the person page: no sideways scroll'); }

  // ── 3. Settings: his templates ──
  await p.goto(PB + 'settings/timeline'); await wait(1500);
  expect((await p.$$('#tlTpls .tl-tpl[data-kind="segment"]')).length === 16 && (await p.$$('#tlTpls .tl-tpl[data-kind="whole"]')).length === 3, 'Settings lists sixteen segments (five, and the eleven for Your campaign) and three whole homes');
  await p.click('[data-tpl="nurture"] > summary'); await wait(200);
  await p.fill('[data-tpl="nurture"] [data-tn]', 'RB Nurture, my way');
  const n0 = (await p.$$('[data-tpl="nurture"] [data-trow]')).length;
  await p.click('[data-tpl="nurture"] [data-tradd]'); await wait(200);
  const rowsN = await p.$$('[data-tpl="nurture"] [data-trow]'); const last = rowsN[rowsN.length - 1];
  await (await last.$('[data-tr="stage"]')).selectOption('2'); await (await last.$('[data-tr="title"]')).fill('RB send the winter market note'); await (await last.$('[data-tr="day"]')).fill('210');
  await tap('[data-tpl="nurture"] [data-tsave]'); await wait(600);
  d = await db(); const nu = d.timeline_templates.find(g => g.key === 'nurture');
  expect(nu.name === 'RB Nurture, my way' && nu.steps.length === n0 + 1 && nu.steps.some(s => s.title === 'RB send the winter market note' && s.day === 210 && s.stage === 2), 'the segment is renamed and has the new step: ' + JSON.stringify(nu.steps.slice(-1)));
  expect(!(await side()), 'Settings: no sideways scroll'); await shot('[data-tpl="nurture"]', 'settings_light');
  await p.click('[data-tpl="section"] > summary'); await tap('[data-tpl="section"] [data-tarch="1"]'); await wait(900);
  d = await db(); expect(d.timeline_templates.find(g => g.key === 'section').archived_at, 'Section archived');
  expect(/Archived/.test(await txt('#tlTpls')), 'an Archived list shows');
  await p.click('[data-tpl="section"] > summary'); await tap('[data-tpl="section"] [data-tarch="0"]'); await wait(900);
  d = await db(); expect(!d.timeline_templates.find(g => g.key === 'section').archived_at, 'Section back on the list');
  await p.click('#tlTplNew summary'); await p.fill('#tlNewN', 'RB Rural lifestyle'); await tap('#tlNewGo'); await wait(1200);
  d = await db(); expect(d.timeline_templates.some(g => g.name === 'RB Rural lifestyle' && g.kind === 'segment'), 'a new template made');
  // on the lead place: the renamed segment, with the new step, the next time it is applied
  await rpc('agent_timeline_segment', { p_timeline: TLof(await db(), P2).id, p_key: 'nurture', p_on: true });
  d = await db(); expect(d.timeline_steps.some(x => x.timeline_id === TLof(d, P2).id && x.title === 'RB send the winter market note'), 'the changed template is used when applied');

  // ── 4. the seller's page (screen 4) ──
  d = await db(); const T1 = TLof(d, P1);
  expect(T1 && T1.stage === 3, 'the file is at Appraise');
  await rpc('agent_timeline_move', { p_timeline: T1.id, p_to: 5, p_reason: null, p_sign: null });
  await rpc('agent_timeline_stage_set', { p_timeline: T1.id, p_stage: 5, p: { starts_on: day(0), ends_on: day(20), note: 'RB secret note, Tim only' } });
  await rpc('agent_timeline_stage_set', { p_timeline: T1.id, p_stage: 7, p: { starts_on: day(30), ends_on: day(44) } });
  await rpc('agent_timeline_segment', { p_timeline: T1.id, p_key: 'sale_deadline', p_on: true });
  await rpc('agent_timeline_stage_set', { p_timeline: T1.id, p_stage: 8, p: { starts_on: day(44), ends_on: day(86) } });
  await rpc('agent_timeline_segment', { p_timeline: T1.id, p_key: 'conditions', p_on: true });
  await rpc('agent_timeline_segment', { p_timeline: T1.id, p_key: 'settlement', p_on: true });
  await rpc('agent_timeline_step', { p_timeline: T1.id, p: { action: 'add', stage: 5, title: 'RB hidden step for Tim', on_date: day(3), hidden: true } });
  await rpc('agent_timeline_step', { p_timeline: T1.id, p: { action: 'add', stage: 2, title: 'RB warm step, never shown', on_date: day(1) } });
  await rpc('agent_timeline_stage_set', { p_timeline: T1.id, p_stage: 4, p: { note: 'RB list note' } });
  await as(OWNER); await p.goto(OB + '?timeline=' + P1); await wait(1800);
  const vp = await txt('#tvPage'); out.seller = vp.slice(0, 400);
  expect(/Your timeline/.test(vp) && vp.includes(ADDR), 'the seller sees their timeline');
  const names = await p.$$eval('#tvPage .tl-vlist > li .tl-n', l => l.map(x => x.textContent));
  expect(JSON.stringify(names) === JSON.stringify(['Appraisal', 'Preparation', 'Your campaign', 'Offers', 'Conditions', 'Settlement']), 'Appraisal to Settlement only: ' + JSON.stringify(names));
  expect(!/Capture|Warm|Re-circle|RB secret note|RB list note|RB hidden step|RB warm step/.test(vp), 'never Capture, Warm, Re-circle, a note, or a hidden step');
  const vrow = async n => txt(`#tvPage [data-tvstage="${n}"] summary`);
  expect(/as they come in/.test(await vrow(6)), 'Offers: as they come in: ' + await vrow(6));
  expect(/to be set by the offer/.test(await vrow(7)) && /to be set by the offer/.test(await vrow(8)), 'Conditions and Settlement wait for the offer');
  expect(/Deadline for offers/.test(await txt('#tvPage [data-tvstage="5"]')), 'the campaign shows its method and finish: ' + (await txt('#tvPage [data-tvstage="5"]')).slice(0, 120));
  expect(/Goes live online/.test(await txt('#tvPage [data-tvstage="5"]')), 'the campaign\'s visible steps show');
  expect(/Your weekly report/.test(vp) && /Keys handed to the buyers/.test(vp) && !/to the sellers/.test(vp), 'the steps speak to the seller');
  expect(!/Commission received|SOLD sign up|check in with both lawyers/.test(vp), 'Tim\'s own settlement checklist is hidden from the seller');
  expect((await p.$$('#tvPage .tlg-row:not(.tlg-axis)')).length === 6, 'the seller\'s Gantt has the six stages only');
  expect(!(await p.$('#tvPage .tlg-bar.drag')), 'the seller can\'t drag anything');
  expect(!(await side()), 'the seller\'s page: no sideways scroll at 390 px'); await p.screenshot({ path: path.join(SHOTS, 'seller_light.png'), fullPage: true });
  // Add to my calendar
  const [dl] = await Promise.all([p.waitForEvent('download'), p.click('#tvIcs')]);
  const ics = fs.readFileSync(await dl.path(), 'utf8'); out.icsLines = ics.split('\r\n').length;
  expect(/^BEGIN:VCALENDAR/.test(ics) && /SUMMARY:Goes live online/.test(ics) && /Deadline for offers/.test(ics) && !/RB hidden step|RB warm step/.test(ics), 'the .ics holds the dated visible steps and the deadline, nothing hidden');
  // a comment
  await p.selectOption('#tvStage', '5'); await p.fill('#tvWords', 'RB can we move the first open home to Sunday?'); await tap('#tvSend'); await wait(800);
  expect(/Sent/.test(await txt('#tvComment')), 'the comment is sent: ' + await txt('#tvComment'));
  d = await db(); const cm = (d.timeline_comments || []).find(c => c.words === 'RB can we move the first open home to Sunday?');
  expect(cm && cm.stage === 5 && cm.from_email === OWNER && cm.name === 'Robin' && !cm.seen_at && cm.message_id, 'saved with who and where: ' + JSON.stringify(cm));
  const msg = (d.contact_messages || []).find(m => m.id === (cm || {}).message_id);
  expect(msg && /About the timeline for RB 30 Seller Road/.test(msg.message) && msg.page === 'Your timeline', 'and as a "Send a message" message to Tim: ' + JSON.stringify(msg && msg.page));
  const mails = await p.evaluate(() => JSON.parse(localStorage.getItem('contactMails') || '[]'));
  expect(mails.some(m => m.message_id === (cm || {}).message_id || JSON.stringify(m).includes((cm || {}).message_id)), 'Tim is emailed through the contact path (mocked): ' + JSON.stringify(mails).slice(0, 200));
  // after an accepted offer: nothing until the home is at Conditions (Tim's move), then Conditions and Settlement show their dates
  await put(`(d.offer_agreements ||= []).push({ id: '55555555-eeee-4eee-8eee-0000000007b1', property_id: '${P1}', accepted_at: '${at(-5).toISOString()}', agreement_date: '${day(0)}', terms: {} });`);
  await p.reload(); await wait(1600);
  const was = TLof(await db(), P1).stage; out.stageAtOffer = was;
  expect(was < 7 && /to be set by the offer/.test(await vrow(7)) && /to be set by the offer/.test(await vrow(8)), 'an offer accepted, the home not at Conditions yet: still to be set: ' + was + ' ' + await vrow(8));
  await put(`d.property_timelines.find(x => x.id === '${T1.id}').stage = 7;`); await p.reload(); await wait(1600);
  expect(!/to be set by the offer/.test(await vrow(7)) && /around/.test(await vrow(8)), 'at Conditions with an accepted offer: Settlement shows its (estimated) date: ' + await vrow(7) + ' / ' + await vrow(8));
  await put(`d.property_timelines.find(x => x.id === '${T1.id}').stage = ${was};`);
  // the vendor's own home list, and a stranger
  await as(STRANGER); await p.goto(OB + '?timeline=' + P1); await wait(1500);
  expect(await p.$('#tvMissing') && !/RB 30 Seller Road/.test(await txt('main')), 'a stranger with the link sees nothing of it');
  await as(OWNER); await p.goto(OB); await wait(1600);
  expect(await p.$(`[data-opentl="${P1}"]`), 'the seller\'s own page lists their timeline');

  // ── 5. Tim: Needs you has the comment as one line; Done marks the comment and its message ──
  await as(TIM); await p.goto(PB); await wait(1800);
  const needs = await p.$$eval('#pNeeds li', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
  const cl = needs.filter(x => /RB can we move the first open home/.test(x)); out.commentLine = cl[0];
  expect(cl.length === 1 && /^Comment from Robin/.test(cl[0]) && /About Your campaign/.test(cl[0]), 'one line for the comment: ' + JSON.stringify(cl));
  expect(!needs.some(x => /^Message from Robin/.test(x)), 'the same words are not a second "Message from" line');
  await shot('#pNeeds', 'needs_comment_light');
  const doneB = await p.$$('#pNeeds [data-needdone]'); for (const bb of doneB) { if (/Comment from Robin/.test(await bb.evaluate(e => e.closest('li').textContent))) { await bb.click(); break; } }
  await wait(1000); d = await db();
  expect(d.timeline_comments.find(c => c.id === cm.id).seen_at && d.contact_messages.find(m => m.id === cm.message_id).done_at, 'Done marks the comment seen and its message done');
  await p.goto(PB + 'properties/' + P1 + '/timeline'); await wait(1500);
  expect(/RB can we move the first open home/.test(await txt('#tlComments')) && /seen/.test(await txt('#tlComments')), 'the comment stays on the timeline, seen');

  // ── 5b. as the database does: a stretched end takes a proposed finish; No date yet clears it and the ghosts' step dates; a finish date
  // Tim specified stays when its segment comes off; a value of the wrong kind is refused in plain words ──
  const RUN = dd => (dd.timeline_methods || []).find(m => m.timeline_id === T1.id && !m.ended_on);
  const STEP = (dd, title) => (dd.timeline_steps || []).find(x => x.timeline_id === T1.id && x.title === title) || {};
  r = await rpc('agent_timeline_method', { p_timeline: T1.id, p: { action: 'set', method: 'deadline', finish_at: day(20) + 'T03:00:00.000Z', finish_basis: 'proposed' } }); expect(!r.err, 'a proposed deadline: ' + r.err);
  d = await db(); expect(RUN(d).segment === 'sale_deadline', 'a proposed date keeps the run with its segment');
  r = await rpc('agent_timeline_dates', { p_timeline: T1.id, p_stages: [{ stage: 5, starts_on: day(0), ends_on: day(27), shift: 0 }] }); expect(!r.err, 'stretched: ' + r.err);
  d = await db(); expect(RUN(d).finish_at === day(27) + 'T03:00:00.000Z' && STEP(d, 'Deadline closes').on_date === day(27), 'the proposed finish and deadline closes follow the stretched end: ' + RUN(d).finish_at);
  r = await rpc('agent_timeline_dates', { p_timeline: T1.id, p_stages: [{ stage: 5, ends_on: null }, { stage: 7, starts_on: null, ends_on: null }, { stage: 8, starts_on: null, ends_on: null }], p_target: { kind: 'none', date: null, open_ended: true } });
  d = await db(); expect(!r.err && !RUN(d).finish_at && !RUN(d).finish_basis, 'no end: the proposed finish goes: ' + r.err);
  expect(!STEP(d, 'Deadline closes').on_date && !STEP(d, 'Agreement sent to both lawyers').on_date && !STEP(d, 'Keys handed to the buyers').on_date && STEP(d, 'Goes live online').on_date === day(0), 'the ghosts\' template steps lose their dates; the start-counted ones keep theirs');
  await as(OWNER); await p.reload(); await wait(900);
  r = await rpc('vendor_timeline_read', { p_property: P1 });
  const vs = r.data && r.data.stages || [];
  expect(!r.err && vs.filter(x => +x.stage >= 7).every(x => !x.starts_on && !x.ends_on && x.steps.every(st => !st.on_date)) && (r.data.methods || []).every(m => !m.finish_at), 'the seller sees no dates in the ghosts and no deadline: ' + r.err);
  await as(TIM); await p.reload(); await wait(900);
  await rpc('agent_timeline_method', { p_timeline: T1.id, p: { action: 'set', method: 'deadline', finish_at: day(30) + 'T03:00:00.000Z', finish_basis: 'specified' } });
  r = await rpc('agent_timeline_segment', { p_timeline: T1.id, p_key: 'sale_deadline', p_on: false });
  d = await db(); expect(!r.err && RUN(d) && RUN(d).finish_basis === 'specified' && !RUN(d).segment, 'a specified finish date stays when its segment comes off: ' + r.err);
  r = await rpc('agent_timeline_step', { p_timeline: T1.id, p: { action: 'add', stage: 5, title: 'RB x', hidden: 'yes' } });
  expect(r.err === 'Hide from seller is on or off', 'a hide that isn\'t on or off, in plain words: ' + r.err);
  r = await rpc('agent_timeline_dates', { p_timeline: T1.id, p_stages: [{ stage: 5.5 }] });
  expect(r.err === 'Choose one of the nine stages', 'stage 5.5, in plain words: ' + r.err);

  // ── 6. new owners: a fresh timeline; the old one kept read only ──
  // the owner also signed this round's agreement, so after new owners they stay a party to it (is_property_party), but not to the timeline
  await put(`d.agreements.push({ id: '66666666-ffff-4fff-8fff-0000000007b1', property_id: '${P1}', address: '${ADDR}', ref: 'RB-TL-1', status: 'countersigned', config: {}, created_at: '${at(-20 * 1440).toISOString()}', countersigned_at: '${at(-19 * 1440).toISOString()}', updated_at: '${at(-19 * 1440).toISOString()}' });
    d.agreement_people.push({ id: '77777777-ffff-4fff-8fff-0000000007b1', agreement_id: '66666666-ffff-4fff-8fff-0000000007b1', user_id: 'vendor-rb-tls-owner', legal_name: 'Robin Rbseller', pref_name: 'Robin', email: '${OWNER}', phone: '', position: 1, created_at: '${at(-20 * 1440).toISOString()}' });`);
  await put(`const q = d.properties.find(x => x.id === '${P1}'); q.stage = 'settled'; q.stage_at = '${at(-10).toISOString()}';`);
  await p.reload(); await wait(1200);
  r = await rpc('agent_reopen_property', { pid: P1, new_owners: true }); expect(!r.err, 'reopened for new owners: ' + r.err);
  await p.goto(PB + 'properties/' + P1 + '/timeline'); await wait(1600);
  d = await db(); const all = d.property_timelines.filter(t => t.property_id === P1);
  expect(all.length === 2 && all.filter(t => t.closed_at).length === 1 && all.find(t => t.id === T1.id).closed_at, 'two rounds: the old one closed: ' + all.length);
  expect((all.find(t => !t.closed_at) || {}).stage === 1, 'the new round starts at Capture, not at the old settlement: ' + (all.find(t => !t.closed_at) || {}).stage);
  expect((await p.$$('[data-tlround]')).length === 2, 'the page offers both rounds');
  await p.click(`[data-tlround="${T1.id}"]`); await wait(1500);
  expect(await p.$('#tlRO') && !(await p.$('#tlMoveGo')) && !(await p.$('#tlG .tlg-bar.drag')), 'the old round is read only: no move, no drag');
  r = await rpc('agent_timeline_step', { p_timeline: T1.id, p: { action: 'add', stage: 5, title: 'RB late step' } });
  expect(r.err && /earlier round/.test(r.err), 'the old round can\'t change: ' + r.err);
  await as(OWNER); await p.goto(OB + '?timeline=' + P1); await wait(1500);
  expect(await p.$('#tvMissing'), 'the old owners no longer see the home\'s timeline (though still a party to their agreement)');
  r = await rpc('vendor_timeline_comment', { p_property: P1, p_stage: null, p_words: 'RB old owner' });
  expect(r.err === 'Not found', 'the old owners can\'t comment on it: ' + r.err);

  // ── 7. dark mode: the seller's page and the no-date timeline ──
  const snap = await p.evaluate(() => ({ db: localStorage.getItem('mockdb'), a: localStorage.getItem('mockAgents') }));
  await ctx.close(); ({ ctx, p } = await mk('dark'));
  await p.clock.setFixedTime(at(60)); await p.goto(PB); await p.evaluate(x => { localStorage.setItem('mockdb', x.db); localStorage.setItem('mockAgents', x.a); }, snap);
  await as(TIM); await p.goto(PB + 'properties/' + P2 + '/timeline'); await wait(1600);
  expect(!(await side()), 'the no-date timeline (dark): no sideways scroll'); await shot('#tlGantt', 'no_date_dark');
  const gh = await p.evaluate(() => { const g = document.querySelector('#tlG .tlg-ghost'); return g ? getComputedStyle(g).borderTopStyle : null; });
  expect(gh === 'dashed', 'dark: the ghosts are dashed: ' + gh);
  await put(`d.property_people.push({ id: '44444444-dddd-4ddd-8ddd-0000000007b9', property_id: '${P1}', position: 2, legal_name: 'Jo Rbnew', pref_name: 'Jo', email: 'rb-tls-new@example.com', phone: '', user_id: null, source: 'agent', role: 'owner', created_at: '${at(0).toISOString()}' });`);
  await as('rb-tls-new@example.com'); await p.goto(OB + '?timeline=' + P1); await wait(1600);
  expect(await p.$('#tvPage'), 'the new owner sees the new round');
  r = await rpc('vendor_timeline_read', { p_property: P1 });
  expect(!r.err && r.data.at_stage == null && (r.data.stages || []).every(x => !x.happened), 'the new owner\'s timeline is not all done: ' + JSON.stringify(r.data && r.data.at_stage));
  expect(!(await side()), 'the seller\'s page (dark): no sideways scroll'); await p.screenshot({ path: path.join(SHOTS, 'seller_dark.png'), fullPage: true });

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(async e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat(['crashed: ' + e.stack]) }), null, 1)); if (B) await B.close().catch(() => null); });
