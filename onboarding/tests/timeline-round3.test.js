// 073: one timeline per property, review round 3 (job 2(a)). Against the mock database (its agent_timeline_* functions mirror
// migrations/073_property_timeline.sql), invented homes and people only (RB homes in Rbvale, emails at example.com). Covers:
//   moving a home into Campaign from the page takes the sale method with it: late (planned a month ago, the proposed deadline passed:
//   the run starts today and the passed deadline is not shown to Tim, the seller or in their .ics) and early (planned 20 days ahead:
//   the run starts today, keeps its deadline, and "No sale? What next" shows); a jump from Warm to Campaign leaves nothing planned in
//   the future behind it; Section then Residential leaves one deadline run, not the priced sale, and Clear all steps takes Section's own
//   run; a finish before Campaign's start says so with "Move the campaign to it" (later bars with it, Undo), and Campaign with no end
//   says so too; after starting from the signed schedule, a segment with none of its steps left is offered again and can be re-added.
// Pictures: /tmp/shots-timeline-round3.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const SHOTS = '/tmp/shots-timeline-round3'; fs.mkdirSync(SHOTS, { recursive: true });
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const P1 = '22222222-bbbb-4bbb-8bbb-0000000007d1';
const TIM = 'agent-test@example.com', OWNER = 'rb-tl3-owner@example.com';
const ADDR = 'RB 41 Round Road, Rbvale';
// the clock: Tuesday 22 December 2026, 2pm in New Zealand (01:00 UTC)
const T0 = Date.parse('2026-12-22T01:00:00.000Z'), at = min => new Date(T0 + min * 60e3);
const day = n => new Date(T0 + 13 * 36e5 + n * 864e5).toISOString().slice(0, 10);
const addDay = (iso, n) => new Date(Date.parse(iso + 'T12:00:00Z') + n * 864e5).toISOString().slice(0, 10);
const fourPm = iso => new Date(Date.parse(iso + 'T03:00:00Z')).toISOString();
const SEED = (extra) => { const t = at(-30 * 1440).toISOString();
  return Object.assign({ properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: t, cycle_at: null, created_at: t, updated_at: t }],
    property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000007d1', property_id: P1, position: 1, legal_name: 'Robin Rbround', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agent', role: 'owner', created_at: t }],
    agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [], property_events: [],
    appraisal_views: [], appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] }, extra || {}); };

let B = null;
(async () => {
  const b = B = await chromium.launch();
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: 'light', hasTouch: true, isMobile: true, acceptDownloads: true }); ctx.setDefaultTimeout(10000);
  await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
  await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
  await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
  await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
  await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
  await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
  await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
  const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
  p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only|Not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
  const wait = ms => p.waitForTimeout(ms || 700);
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const as = (email, seed) => p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim]));
    localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-' + em.split('@')[0], email: em } })); }, [seed || null, email, TIM]);
  const rpc = (name, args) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [name, args]);
  const txt = s => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => '');
  const side = () => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const tap = async sel => { await p.click(sel); await wait(500); };
  const TL = d => (d.property_timelines || []).find(t => t.property_id === P1 && !t.closed_at);
  const ST = (d, n) => (d.timeline_stages || []).find(s => s.timeline_id === TL(d).id && s.stage === n);
  const OPEN = d => (d.timeline_methods || []).filter(m => m.timeline_id === TL(d).id && !m.ended_on);
  const RUN = d => OPEN(d)[0];
  const asSeller = async () => { await as(OWNER); await p.goto(OB + '?timeline=' + P1); await wait(1800); };
  const asTim = async (where) => { await as(TIM); await p.goto(PB + 'properties/' + P1 + '/timeline' + (where || '')); await wait(1600); };
  const fresh = async (extra) => { await p.goto(PB); await as(TIM, SEED(extra)); await asTim(); return TL(await db()).id; };
  const moveTo = async n => { await p.selectOption('#tlTo', String(n)); await tap('#tlMoveGo'); await wait(1200); };
  const plan = async (kind, date, tpl) => { await asTim('/plan'); await p.check(`#tlSheet input[name="tpK"][value="${kind}"]`); if (date) await p.fill('#tpDate', date); if (tpl) await p.selectOption('#tpTpl', tpl); await wait(300); await tap('#tpGo'); await wait(900); };
  await p.clock.setFixedTime(at(0));

  // ── 1. late: Campaign was planned a month ago and its proposed deadline has passed; Tim moves the home into Campaign today ──
  let tid = await fresh(), r, d;
  for (const [n, a] of [['agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }], ['agent_timeline_move', { p_timeline: tid, p_to: 4, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(-30), ends_on: day(-10) }], p_target: null }]]) { r = await rpc(n, a); expect(!r.err, n + ': ' + r.err); }
  d = await db(); expect(RUN(d).starts_on === day(-30) && RUN(d).finish_at === fourPm(day(-10)), 'late: the run was planned a month ago with a deadline that passed');
  await asTim(); await moveTo(5);
  d = await db();
  expect(TL(d).stage === 5 && ST(d, 5).starts_on === day(0) && !ST(d, 5).ends_on, 'late: Campaign starts today, no end yet: ' + JSON.stringify(ST(d, 5)));
  expect(RUN(d).starts_on === day(0) && !RUN(d).finish_at && !RUN(d).finish_basis, 'late: the run starts today and the passed deadline is not kept: ' + JSON.stringify(RUN(d)));
  let tm = await txt('#tlMethods'); out.lateMethods = tm;
  expect(!/Deadline for offers/.test(tm) && /finish date not set yet/.test(tm) && await p.$('#tlMethods [data-tlnext]'), 'late: Tim sees no passed deadline, and What next: ' + tm);
  await asSeller();
  r = await rpc('vendor_timeline_read', { p_property: P1 });
  expect(!r.err && !(r.data.methods || []).some(m => m.finish_at), 'late: the seller reads no deadline');
  expect(!/Deadline for offers/.test(await txt('#tvPage')), 'late: the seller\'s page shows no deadline');
  const icsOff = await p.$eval('#tvIcs', e => e.disabled).catch(() => true);
  if (!icsOff) { const [dl] = await Promise.all([p.waitForEvent('download'), p.click('#tvIcs')]); const cal = fs.readFileSync(await dl.path(), 'utf8'); expect(!/Deadline for offers/.test(cal), 'late: no passed deadline in the seller\'s .ics'); }

  // ── 2. early: Campaign planned to start in 20 days; moved in today ──
  tid = await fresh();
  for (const [n, a] of [['agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }], ['agent_timeline_move', { p_timeline: tid, p_to: 4, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(20), ends_on: day(40) }], p_target: null }]]) { r = await rpc(n, a); expect(!r.err, n + ': ' + r.err); }
  await asTim();
  expect(!(await p.$('#tlMethods [data-tlnext]')), 'early, before the move: no What next for a method not started');
  await moveTo(5);
  d = await db();
  expect(RUN(d).starts_on === day(0) && RUN(d).finish_at === fourPm(day(40)) && RUN(d).finish_basis === 'proposed', 'early: the run starts today and keeps its deadline on Campaign\'s end: ' + JSON.stringify(RUN(d)));
  expect(await p.$('#tlMethods [data-tlnext]'), 'early: No sale? What next shows once the campaign is running');
  await tap('#tlMethods [data-tlnext]'); expect(await p.$('#tlSheet'), 'early: What next opens');
  await p.screenshot({ path: path.join(SHOTS, 'early_whatnext.png') });

  // ── 3. a jump from Warm to Campaign: nothing planned stays in the future behind it ──
  tid = await fresh();
  for (const [n, a] of [['agent_timeline_move', { p_timeline: tid, p_to: 2, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 3, starts_on: day(5), ends_on: day(19) }, { stage: 4, starts_on: day(19), ends_on: day(40) }, { stage: 5, starts_on: day(40), ends_on: day(60) }], p_target: null }]]) { r = await rpc(n, a); expect(!r.err, n + ': ' + r.err); }
  await asTim(); await moveTo(5);
  d = await db();
  expect([3, 4].every(n => !ST(d, n).starts_on && !ST(d, n).ends_on) && ST(d, 5).starts_on === day(0), 'a jump: Appraise and Preparation lose their planned dates');
  await asSeller();
  r = await rpc('vendor_timeline_read', { p_property: P1 });
  expect(!r.err && !r.data.stages.some(s => +s.stage < 5 && ((s.starts_on && s.starts_on > day(0)) || (s.ends_on && s.ends_on > day(0)))), 'a jump: the seller sees nothing planned in the future behind Campaign');

  // ── 4. Section, then Residential: one deadline run; Section again, then Clear all steps takes its own run ──
  tid = await fresh();
  await plan('sold', day(200), 'section');
  d = await db(); expect(OPEN(d).length === 1 && RUN(d).method === 'priced' && RUN(d).segment === 'section', 'section: its priced sale, the template\'s own: ' + JSON.stringify(OPEN(d)));
  await plan('sold', day(90), 'residential');
  d = await db(); expect(OPEN(d).length === 1 && RUN(d).method === 'deadline', 'section then residential: one open run, the deadline: ' + JSON.stringify(OPEN(d).map(m => m.method)));
  tm = await txt('#tlMethods'); expect(/Deadline/.test(tm) && !/Priced/.test(tm), 'Tim sees the deadline, not the priced sale: ' + tm);
  await plan('sold', day(200), 'section');
  d = await db(); expect(OPEN(d).length === 1 && RUN(d).method === 'priced', 'residential then section: the priced sale');
  await asTim(); await tap('[data-tltpl]'); await p.click('#tlClear summary'); await tap('#tlClearGo'); await tap('#tlClearGo'); await wait(900);
  d = await db(); expect(OPEN(d).length === 0, 'Clear all steps takes Section\'s own run');
  expect(/None chosen yet/.test(await txt('#tlMethods')), 'and the page says none chosen');

  // ── 5. a finish before Campaign starts: "Move the campaign to it", later bars with it, Undo; then Campaign with no end ──
  await plan('sold', day(90), 'residential');
  d = await db(); const c5 = ST(d, 5), c7 = ST(d, 7).starts_on, len = (Date.parse(c5.ends_on) - Date.parse(c5.starts_on)) / 864e5;
  const early = addDay(c5.starts_on, -6);
  r = await rpc('agent_timeline_method', { p_timeline: TL(d).id, p: { action: 'set', method: 'deadline', finish_at: fourPm(early), finish_basis: 'specified' } }); expect(!r.err, 'a specified deadline before the campaign: ' + r.err);
  await asTim();
  let fp = await txt('#tlFinPast'); out.before = fp;
  expect(/^Deadline for offers: .+, before the campaign starts on .+\.\s?Move the campaign to it$/.test(fp), 'before the start: one line, with the button: ' + fp);
  expect(!(await side()), 'the warning: no sideways scroll'); await p.$eval('#tlMethods', e => e.scrollIntoView()); await p.screenshot({ path: path.join(SHOTS, 'finish_before.png') });
  await tap('#tlMoveCamp'); await wait(900);
  d = await db();
  expect(ST(d, 5).ends_on === early && ST(d, 5).starts_on === addDay(early, -len), 'Campaign moved to end on the deadline, same length: ' + JSON.stringify([ST(d, 5).starts_on, ST(d, 5).ends_on]));
  const by = (Date.parse(early) - Date.parse(c5.ends_on)) / 864e5;
  expect(ST(d, 7).starts_on === addDay(c7, by), 'later bars moved with it: ' + ST(d, 7).starts_on);
  expect(RUN(d).finish_at === fourPm(early) && RUN(d).finish_basis === 'specified', 'the specified deadline is untouched');
  expect(!(await p.$('#tlFinPast')), 'the warning has gone');
  await tap('#tlUndo'); await wait(700); d = await db();
  expect(ST(d, 5).starts_on === c5.starts_on && ST(d, 5).ends_on === c5.ends_on && ST(d, 7).starts_on === c7, 'Undo puts the campaign back');
  await p.check('input[name="tlFollow"][value="0"]'); await tap('#tlMoveCamp'); await wait(900); d = await db();
  expect(ST(d, 5).ends_on === early && ST(d, 7).starts_on === c7, 'Move this bar only: only Campaign moved');
  r = await rpc('agent_timeline_dates', { p_timeline: TL(d).id, p_stages: [{ stage: 5, ends_on: null }], p_target: null }); expect(!r.err, 'clear Campaign\'s end: ' + r.err);
  await asTim();
  fp = await txt('#tlFinPast'); out.noEnd = fp;
  expect(/no end date yet/.test(fp) && await p.$eval('#tlFinPast', e => e.dataset.kind) === 'noend' && !(await p.$('#tlFinPast button')), 'Campaign with no end: it says so, with no button: ' + fp);

  // ── 6. the signed schedule replaces a segment's Campaign steps: that segment is offered again and can be re-added ──
  const agt = at(-1440).toISOString();
  tid = await fresh({ agreements: [{ id: '55555555-dddd-4ddd-8ddd-0000000007d1', property_id: P1, address: ADDR, status: 'countersigned', ref: 'RB-TL3', created_at: agt, countersigned_at: agt,
    config: { method: 'Deadline sale', schedule: { phases: [{ title: 'Pre-listing period', start: day(10), items: [] }, { title: 'Pre-marketing period', start: day(11), items: [] }, { title: 'Marketing period', start: day(20), items: [] }, { title: 'Offer phase', start: day(40), items: [] }],
      events: [{ date: day(40), time: '4:00pm', title: 'Deadline closes' }] } } }] });
  r = await rpc('agent_timeline_template_save', { p_key: null, p: { kind: 'segment', name: 'RB campaign only', steps: [{ stage: 5, title: 'RB campaign step', day: 1 }] } });
  const key = r.data && r.data.key; expect(!r.err && key, 'a segment of Campaign steps only: ' + r.err);
  for (const [n, a] of [['agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }], ['agent_timeline_segment', { p_timeline: tid, p_key: key, p_on: true }],
    ['agent_timeline_from_schedule', { p_timeline: tid }]]) { r = await rpc(n, a); expect(!r.err, n + ': ' + r.err); }
  d = await db(); expect(!TL(d).segments.includes(key) && TL(d).segments.includes('sale_deadline') && TL(d).segments.includes('signed_schedule'), 'the schedule: the emptied segment comes off, one with steps left stays: ' + JSON.stringify(TL(d).segments));
  await asTim(); await tap('[data-tltpl]');
  const opts = await p.$$eval('#tlSegAdd option', os => os.map(o => o.value)).catch(() => []);
  expect(opts.includes(key), 'the Templates sheet offers it again: ' + JSON.stringify(opts));
  await p.selectOption('#tlSegAdd', key); await tap('#tlSegGo'); await wait(900);
  d = await db(); expect(TL(d).segments.includes(key) && d.timeline_steps.some(x => x.timeline_id === TL(d).id && x.segment === key), 'and adding it puts its step back');

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(async e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat(['crashed: ' + e.stack]) }), null, 1)); if (B) await B.close().catch(() => null); });
