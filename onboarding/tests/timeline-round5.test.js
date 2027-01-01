// 073: one timeline per property, review round 5 (job 2(a)). Against the mock database (its agent_timeline_* functions mirror
// migrations/073_property_timeline.sql), invented homes and people only (RB homes in Rbvale, emails at example.com). The rule: a sale
// method that really ran stays on the line exactly as it ran (Tim's rule 8), and no two runs overlap. Covers:
//   withdrawn at Campaign, back to Warm (on the page): the running deadline ends that day, changed, untied; another template then
//   keeps it and starts its own run after it; Clear all steps keeps it; judged from the run, not the stage (a schedule's run that
//   started five days ago, the home at Preparation, is ended, not deleted); Clear all steps then Priced starts after the ended run, and so
//   does a dragged Campaign start and a start chosen too early; a swap at Negotiate starts the new run today with no finish already
//   gone; at Conditions or Settlement, Clear all steps or taking the segment off leaves the run as it ran; review round 6: a mis-tap
//   into Campaign undone the same day (on the page) leaves no ended run, the run keeping today as its start (round 7), its template and proposed finish,
//   and the next day another template replaces it rather than ending it; review round 7: withdrawn before a proposed deadline reads
//   "Deadline (ended 22 Dec)" too; a jump from Appraise to Campaign then back to Preparation (on the page): Preparation starts today, the seller
//   reads "Now, since", never "done", and Tim's Gantt has its bar; no two runs ever overlap; review round 8: back onto Campaign
//   from Conditions (on the page) dates the sale method too, so a withdrawal 20 days later ends it, also for a home that starts at
//   Conditions; with "No date yet", a mis-tap into Campaign undone the same day (on the page) leaves Campaign a grey ghost for Tim and
//   the seller, and after a real withdrawal the seller reads no past date as still to come while Tim keeps his bar; review
//   round 9: with "No date yet" and an accepted offer, a mis-tap from Conditions into Settle undone the same day (on the page) keeps the
//   settlement date, and an estimated start that goes by overnight takes only itself away: the seller reads "by Thu 21 Jan"; review
//   round 10: once an accepted offer falls over (back to Negotiate or Campaign, on the page), with "No date yet" on and off, the seller
//   reads no Conditions or Settlement date or step day, on the list, the Gantt or the calendar file; at Conditions again they show;
//   review round 12: at Negotiate a note saved on Campaign (on the page) moves no step, a changed start moves only the steps counted from
//   it, a changed end then Undo (on the page) puts every step back on its day; a jump over a started Campaign keeps its steps and finish;
//   a step with no date shows Tim no time; review round 13: Undo puts back exactly what was there or is not offered: Stretch then Undo with
//   a proposed deadline at Campaign and at Negotiate (the deadline, the Confirmed ticks, everything), two drags and two Undos, no Undo
//   after a stage move or any other kind of change (all on the page), kept after a refused change, refused after a move made elsewhere.
// Pictures: /tmp/shots-timeline-round5.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const SHOTS = '/tmp/shots-timeline-round5'; fs.mkdirSync(SHOTS, { recursive: true });
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const P1 = '22222222-bbbb-4bbb-8bbb-0000000007f1';
const TIM = 'agent-test@example.com', OWNER = 'rb-tl5-owner@example.com';
const ADDR = 'RB 43 Round Road, Rbvale';
// the clock: Tuesday 22 December 2026, 2pm in New Zealand (01:00 UTC)
const T0 = Date.parse('2026-12-22T01:00:00.000Z'), at = min => new Date(T0 + min * 60e3);
const day = n => new Date(T0 + 13 * 36e5 + n * 864e5).toISOString().slice(0, 10);
const addDay = (iso, n) => new Date(Date.parse(iso + 'T12:00:00Z') + n * 864e5).toISOString().slice(0, 10);
const fourPm = iso => new Date(Date.parse(iso + 'T03:00:00Z')).toISOString();
const SEED = (extra) => { const t = at(-30 * 1440).toISOString();
  return Object.assign({ properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: t, cycle_at: null, created_at: t, updated_at: t }],
    property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000007f1', property_id: P1, position: 1, legal_name: 'Robin Rbround', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agent', role: 'owner', created_at: t }],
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
  const RUNS = d => (d.timeline_methods || []).filter(m => m.timeline_id === TL(d).id).sort((x, y) => x.position - y.position);
  const ENDED = d => RUNS(d).filter(m => m.ended_on);
  const overlap = d => { const rs = (d.timeline_methods || []).filter(m => m.starts_on); return rs.some(a => rs.some(b => a !== b && a.timeline_id === b.timeline_id && (a.starts_on < b.starts_on || (a.starts_on === b.starts_on && a.id < b.id)) && b.starts_on <= (a.ended_on || '9999-12-31'))); };
  const seq = async list => { for (const [n, a] of list) { const x = await rpc(n, a); expect(!x.err, n + ': ' + x.err); } };
  const atCampaign = tid => seq([['agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }], ['agent_timeline_move', { p_timeline: tid, p_to: 5, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(-10), ends_on: day(10) }], p_target: null }]]);
  const sold = (tid, to) => seq([['agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }], ['agent_timeline_move', { p_timeline: tid, p_to: 5, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(-20), ends_on: day(-5) }], p_target: null }], ['agent_timeline_move', { p_timeline: tid, p_to: to, p_reason: null, p_sign: null }]]);
  let tid, r, d, tm, all = [];

  const days5 = d => JSON.stringify(d.timeline_steps.filter(x => x.timeline_id === TL(d).id && x.stage === 5).map(x => [x.title, x.on_date]));
  const on5 = (d, title) => d.timeline_steps.find(x => x.timeline_id === TL(d).id && x.stage === 5 && x.title === title).on_date;

  // ── 1. withdrawn at Campaign, back to Warm on the page: the run that ran ends that day and stays ──
  tid = await fresh(); await atCampaign(tid);
  d = await db(); expect(RUN(d).starts_on === day(-10) && RUN(d).finish_at === fourPm(day(10)), 'Campaign: the deadline run started ten days ago');
  await asTim(); await p.selectOption('#tlTo', '2'); await p.fill('#tlWhy', 'Withdrawn for now'); await tap('#tlMoveGo'); await wait(1200);
  d = await db(); all.push(d);
  expect(TL(d).stage === 2 && RUNS(d).length === 1 && RUNS(d)[0].ended_on === day(0) && RUNS(d)[0].ended_how === 'changed' && !RUNS(d)[0].segment && !RUNS(d)[0].finish_at && RUNS(d)[0].starts_on === day(-10),
    'back to Warm: the run ends today, changed, untied, its proposed finish gone: ' + JSON.stringify(RUNS(d)));
  tm = await txt('#tlMethods'); out.backToWarm = tm;
  expect(/ended .+, method changed/.test(tm), 'back to Warm: Tim sees the run on the line, ended: ' + tm);
  r = await rpc('agent_timeline_whole', { p_timeline: tid, p_key: 'larger' }); expect(!r.err, r.err);
  d = await db(); all.push(d);
  expect(RUNS(d).length === 2 && ENDED(d).length === 1 && ENDED(d)[0].starts_on === day(-10) && ENDED(d)[0].ended_on === day(0) && RUN(d).method === 'auction' && RUN(d).starts_on === day(1),
    'back at Warm: another template keeps the run that ran, and its own starts tomorrow: ' + JSON.stringify(RUNS(d)));
  r = await rpc('agent_timeline_clear_steps', { p_timeline: tid }); expect(!r.err, r.err);
  d = await db(); expect(RUNS(d).length === 1 && RUNS(d)[0].ended_on === day(0) && RUNS(d)[0].method === 'deadline', 'back at Warm: Clear all steps keeps the run that ran: ' + JSON.stringify(RUNS(d)));
  // Campaign undated after the move: the next template's run waits for a date
  tid = await fresh(); await atCampaign(tid);
  await seq([['agent_timeline_move', { p_timeline: tid, p_to: 2, p_reason: 'Withdrawn for now', p_sign: null }], ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: null, ends_on: null }], p_target: null }],
    ['agent_timeline_whole', { p_timeline: tid, p_key: 'larger' }]]);
  d = await db(); all.push(d); expect(RUNS(d).length === 2 && RUN(d) && !RUN(d).starts_on && ENDED(d)[0].ended_on === day(0), 'back at Warm, Campaign undated: the new run has no start yet: ' + JSON.stringify(RUNS(d)));

  // ── 2. judged from the run, not the stage: the signed schedule's priced run started five days ago, the home at Preparation ──
  tid = await fresh({ agreements: [{ id: '55555555-eeee-4eee-8eee-0000000007f1', property_id: P1, address: ADDR, ref: 'RB-5', status: 'countersigned', created_at: at(-1440).toISOString(), countersigned_at: at(-1440).toISOString(),
    config: { method: 'Priced', schedule: { phases: [{ title: 'Pre-listing period', start: day(-12), items: [] }, { title: 'Pre-marketing period', start: day(-10), items: [] }, { title: 'Marketing period', start: day(-5), items: [] }, { title: 'Offer phase', start: day(20), items: [] }], events: [] } } }] });
  // (countersigned and not yet live, so the home joins at Preparation)
  await seq([['agent_timeline_from_schedule', { p_timeline: tid }]]);
  d = await db(); expect(TL(d).stage === 4 && RUN(d) && RUN(d).method === 'priced' && RUN(d).starts_on === day(-5) && RUN(d).segment === 'signed_schedule', 'from the run: the schedule\'s priced run started five days ago, at Preparation: ' + JSON.stringify(RUNS(d)));
  r = await rpc('agent_timeline_clear_steps', { p_timeline: tid }); expect(!r.err, r.err);
  d = await db(); all.push(d); expect(RUNS(d).length === 1 && RUNS(d)[0].ended_on === day(0) && RUNS(d)[0].ended_how === 'changed' && RUNS(d)[0].starts_on === day(-5), 'from the run: Clear all steps ends it as it ran: ' + JSON.stringify(RUNS(d)));

  // ── 3. Clear all steps at Campaign, then Priced: never overlapping the run that ended ──
  tid = await fresh(); await atCampaign(tid);
  await asTim(); await tap('[data-tltpl]'); await p.click('#tlClear summary'); await tap('#tlClearGo'); await tap('#tlClearGo'); await wait(900);
  d = await db(); expect(RUNS(d).length === 1 && RUNS(d)[0].ended_on === day(0), 'Clear at Campaign: the run ends today');
  r = await rpc('agent_timeline_method', { p_timeline: tid, p: { action: 'set', method: 'priced' } }); expect(!r.err, r.err);
  d = await db(); all.push(d); expect(RUNS(d).length === 2 && RUN(d).method === 'priced' && RUN(d).starts_on === day(1), 'Clear then Priced: the new run starts tomorrow: ' + JSON.stringify(RUNS(d)));
  await seq([['agent_timeline_method', { p_timeline: tid, p: { action: 'set', method: 'priced', starts_on: null } }], ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(-12), ends_on: day(10) }], p_target: null }]]);
  d = await db(); all.push(d); expect(RUN(d).starts_on === day(1), 'a dragged Campaign start gives a run with no start tomorrow, not the start: ' + RUN(d).starts_on);
  r = await rpc('agent_timeline_method', { p_timeline: tid, p: { action: 'set', method: 'priced', starts_on: day(-3) } }); expect(!r.err, r.err);
  d = await db(); all.push(d); expect(RUN(d).starts_on === day(1), 'a start chosen before the old run ended is moved after it: ' + RUN(d).starts_on);
  await asTim(); tm = await txt('#tlMethods'); out.clearThenPriced = tm;

  // ── 4. a swap at Negotiate: the new run starts today, with no finish already gone ──
  tid = await fresh(); await sold(tid, 6);
  d = await db(); expect(RUN(d).finish_at === fourPm(day(-5)) && RUN(d).starts_on === day(-20), 'Negotiate: the deadline closed five days ago: ' + JSON.stringify(RUN(d)));
  r = await rpc('agent_timeline_whole', { p_timeline: tid, p_key: 'larger' }); expect(!r.err, r.err);
  d = await db(); all.push(d);
  expect(RUNS(d).length === 2 && ENDED(d)[0].ended_on === day(-5) && ENDED(d)[0].finish_at === fourPm(day(-5)) && RUN(d).method === 'auction' && RUN(d).starts_on === day(0) && !RUN(d).finish_at,
    'a swap at Negotiate: the old run ended on its deadline, the new one starts today with no finish: ' + JSON.stringify(RUNS(d)));

  // the same swap at 7 that morning, before the template's 11am: Campaign ended today by the move, so no auction is proposed for today,
  // and none when Campaign's end is set again to today; a jump from Preparation over a started Campaign leaves its deadline and steps as they were
  await p.clock.setFixedTime(new Date(day(0) + 'T07:00:00+13:00'));
  tid = await fresh(); await sold(tid, 6);
  await seq([['agent_timeline_whole', { p_timeline: tid, p_key: 'larger' }]]);
  d = await db(); all.push(d);
  expect(ST(d, 5).ends_on === day(0) && RUN(d).method === 'auction' && RUN(d).starts_on === day(0) && !RUN(d).finish_at && !RUN(d).finish_basis, 'a swap at Negotiate at 7am: no auction this morning: ' + JSON.stringify(RUNS(d)));
  // nor does any of the new template's Preparation and Campaign steps carry a day: on Tim's list with no date, and no "Auction day" date or time to the
  // seller, on the page or in what it reads; not after Campaign's end is set again either; back in Campaign they are dated again
  const camp = d => d.timeline_steps.filter(x => x.timeline_id === TL(d).id && (x.stage === 4 || x.stage === 5) && x.segment === 'auction');
  const noDay = async w => { d = await db(); expect(camp(d).length === 10 && camp(d).every(x => !x.on_date), w + ': the auction steps have no date: ' + JSON.stringify(camp(d).map(x => [x.title, x.on_date])));
    await asSeller(); const s = await rpc('vendor_timeline_read', { p_property: P1 }); const st = ((s.data || {}).stages || []).find(z => z.stage === 5), a = ((st || {}).steps || []).find(z => z.title === 'Auction day');
    expect(!s.err && a && !a.on_date && a.at_time === '' && st.steps.every(z => z.on_date || !z.at_time), w + ': the seller reads Auction day with no date or time: ' + JSON.stringify(st && st.steps));
    const li = await p.$$eval('.tl-vsteps li', e => e.map(z => z.textContent.replace(/\s+/g, ' ').trim()).filter(z => /Auction day/.test(z))); expect(li.length === 1 && li[0] === 'Auction day', w + ': the page shows it bare: ' + JSON.stringify(li)); out.auctionStep = li;
    await asTim(); };
  await noDay('a swap at Negotiate at 7am');
  const end5 = v => ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, ends_on: v }], p_target: null }];
  await seq([end5(null), end5(day(0))]);
  d = await db(); expect(!RUN(d).finish_at, 'at Negotiate at 7am: Campaign\'s end set to today proposes no auction today: ' + JSON.stringify(RUN(d)));
  await seq([end5(null), end5(day(9))]);
  d = await db(); expect(RUN(d).finish_at && RUN(d).finish_basis === 'proposed', 'at Negotiate: an end still ahead proposes its finish');
  expect(camp(d).find(x => x.title === 'Auction day').on_date === day(9), 'at Negotiate: an end still ahead dates Auction day');
  await seq([end5(null), end5(day(0))]);
  await noDay('at Negotiate, Campaign\'s end set to today');
  await asSeller(); r = await rpc('vendor_timeline_read', { p_property: P1 }); const nt = ((r.data || {}).methods || []).find(m => !m.ended_on);
  expect(!r.err && nt && nt.method === 'auction' && !nt.finish_at, 'a swap at Negotiate at 7am: the seller reads an auction with no date: ' + JSON.stringify(nt));
  await asTim(); await seq([['agent_timeline_move', { p_timeline: tid, p_to: 5, p_reason: 'The offer fell over', p_sign: null }], end5(day(12))]);
  d = await db();   // (Preparation was jumped over, so it has no end for its two steps to count from)
  expect(camp(d).filter(x => x.stage === 5).length === 8 && camp(d).every(x => !!x.on_date === (x.stage === 5)) && camp(d).find(x => x.title === 'Auction day').on_date === day(12), 'back in Campaign, dated again: ' + JSON.stringify(camp(d).map(x => [x.title, x.on_date])));
  for (const end of [day(10), null]) {
    tid = await fresh();
    await seq([['agent_timeline_move', { p_timeline: tid, p_to: 4, p_reason: null, p_sign: null }], ['agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }],
      ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(-3), ends_on: end }], p_target: null }]]);
    const was = days5(await db());
    await seq([['agent_timeline_move', { p_timeline: tid, p_to: 6, p_reason: null, p_sign: null }]]);
    d = await db(); all.push(d);
    expect(ST(d, 5).ends_on === day(0) && RUN(d) && RUN(d).method === 'deadline' && (end ? RUN(d).finish_at === fourPm(end) && RUN(d).finish_basis === 'proposed' : !RUN(d).finish_at && !RUN(d).finish_basis), 'a jump over a started Campaign: its deadline as it was, never today: ' + JSON.stringify(RUNS(d)));
    expect(days5(d) === was && on5(d, 'Deadline closes') === end, 'a jump over a started Campaign: its steps as they were: ' + days5(d));
  }
  await p.clock.setFixedTime(at(0));

  // ── 4b. review round 12: at Negotiate, Campaign ended today by the move, its steps still where they were. A step's date moves only
  // because the date it counts from really changed ──
  tid = await fresh();
  await seq([['agent_timeline_whole', { p_timeline: tid, p_key: 'larger' }], ['agent_timeline_move', { p_timeline: tid, p_to: 5, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(-20), ends_on: day(10) }], p_target: null }], ['agent_timeline_move', { p_timeline: tid, p_to: 6, p_reason: null, p_sign: null }]]);
  d = await db(); const were = days5(d); expect(ST(d, 5).ends_on === day(0) && on5(d, 'Auction day') === day(10), 'at Negotiate: Auction day is still ten days ahead');
  const sheet5 = async () => { await asTim(); await p.click('#tlStages [data-tlstage="5"]'); await wait(600); };
  await sheet5(); await p.fill('#tsNote', 'RB buyers keen'); await tap('#tsSave'); await wait(900);
  d = await db(); expect(ST(d, 5).note === 'RB buyers keen' && ST(d, 5).ends_on === day(0) && days5(d) === were, 'a note saved on Campaign at Negotiate moves no step: ' + days5(d));
  await sheet5(); await p.fill('#tsS', day(-18)); await tap('#tsSave'); await wait(900);
  d = await db(); expect(on5(d, 'First open home') === day(-15) && on5(d, 'Auction day') === day(10) && on5(d, 'Final open home') === day(6), 'a changed start at Negotiate moves only the steps counted from it: ' + days5(d));
  // the end changed on the page (the Gantt's Move), then Undo
  const were2 = days5(d); await asTim();
  await p.evaluate(() => { document.querySelector('input[name="tlFollow"][value="0"]').click(); });
  await p.locator('#tlG .tlg-bar[data-tlg="5"]').scrollIntoViewIfNeeded();
  const pull = async px => p.evaluate(async dx => { const el = document.querySelector('#tlG .tlg-bar[data-tlg="5"]'), b = el.getBoundingClientRect(), x0 = b.right - 4, y0 = b.top + b.height / 2;
    const ev = (t, x1) => el.dispatchEvent(new PointerEvent(t, { bubbles: true, cancelable: true, pointerId: 5, pointerType: 'mouse', isPrimary: true, clientX: x1, clientY: y0, button: 0 }));
    ev('pointerdown', x0); for (let i = 1; i <= 6; i++) { ev('pointermove', x0 + dx * i / 6); await new Promise(r2 => setTimeout(r2, 20)); } ev('pointerup', x0 + dx); }, px);
  await pull(12); await wait(1000);
  d = await db(); const e5 = ST(d, 5).ends_on; out.pulledEnd = e5;
  expect(e5 > day(0) && ST(d, 5).starts_on === day(-18) && on5(d, 'Auction day') === e5 && on5(d, 'First open home') === day(-15), 'a changed end at Negotiate moves the steps counted from it: ' + e5 + ' ' + days5(d));
  await tap('#tlUndo'); await wait(900);
  d = await db(); expect(ST(d, 5).ends_on === day(0) && days5(d) === were2 && on5(d, 'Auction day') === day(10), 'Undo puts every step back on the day it had: ' + days5(d));
  // a template put in now: its last day has no date, and Tim's list shows no time for it
  await seq([['agent_timeline_segment', { p_timeline: tid, p_key: 'sale_deadline', p_on: true }]]);
  await sheet5(); const li5 = await p.$$eval('#tlSheet .tl-steps li[data-step]', e => e.map(z => [z.querySelector('.tl-tick').textContent.trim(), z.querySelector('.tl-stw').textContent.replace(/\s+/g, ' ').trim()]));
  out.noDateStep = li5.find(z => z[0] === 'Deadline closes');
  expect(out.noDateStep && /^no date · from /.test(out.noDateStep[1]) && !li5.some(z => /^no date, /.test(z[1])) && li5.some(z => z[0] === 'Auction day' && /, 11am/.test(z[1])), 'a step with no date shows no time, one with a date does: ' + JSON.stringify(li5));

  // ── 4c. review round 13: Undo puts back exactly what was there before the change, or it is not offered. The whole timeline (stages and
  // their Confirmed ticks, steps, sale methods) is compared, with only the time of saving left out ──
  const snap = d => { const t = TL(d), o = x => { const c = Object.assign({}, x); delete c.updated_at; return c; }, of = k => (d[k] || []).filter(x => x.timeline_id === t.id).map(o); return JSON.stringify([o(t), of('timeline_stages'), of('timeline_steps'), of('timeline_methods')]); };
  const press = s => p.$eval(s, e => e.click());
  const undoOn = () => p.$eval('#tlUndo', e => !e.disabled);
  const campaign = [['agent_timeline_whole', () => ({ p_key: 'residential' })], ['agent_timeline_move', () => ({ p_to: 5, p_reason: null, p_sign: null })],
    ['agent_timeline_dates', () => ({ p_stages: [{ stage: 5, starts_on: day(-10), ends_on: day(21) }, { stage: 7, starts_on: day(21), ends_on: day(35) }], p_target: null })]];
  const calls = list => seq(list.map(([n, f]) => [n, Object.assign({ p_timeline: tid }, f())]));
  // at Campaign: the end (12 January) confirmed, a proposed deadline five days after it: Stretch, then Undo
  tid = await fresh(); await calls(campaign);
  await calls([['agent_timeline_stage_set', () => ({ p_stage: 5, p: { start_confirmed: true, end_confirmed: true } })], ['agent_timeline_stage_set', () => ({ p_stage: 7, p: { start_confirmed: true, end_confirmed: true } })],
    ['agent_timeline_method', () => ({ p: { action: 'set', method: 'deadline', finish_at: fourPm(day(26)), finish_basis: 'proposed' } })]]);
  await asTim(); expect(!(await undoOn()), 'nothing dragged: no Undo');
  let was = snap(await db()); await tap('#tlStretch'); await wait(900);
  d = await db(); expect(ST(d, 5).ends_on === day(26) && !ST(d, 5).end_confirmed && ST(d, 5).start_confirmed && RUN(d).finish_at === fourPm(day(26)) && await undoOn(), 'stretched to the deadline: ' + JSON.stringify([ST(d, 5), RUN(d)]));
  await tap('#tlUndo'); await wait(900); d = await db(); out.stretchUndo = [ST(d, 5).ends_on, RUN(d).finish_at];
  expect(snap(d) === was && RUN(d).finish_at === fourPm(day(26)) && ST(d, 5).end_confirmed && ST(d, 7).start_confirmed && ST(d, 7).end_confirmed, 'Stretch then Undo at Campaign: the deadline, the Confirmed ticks and all else are as they were: ' + JSON.stringify([ST(d, 5), RUN(d)]));
  expect(!(await undoOn()) && /Deadline for offers: Sun 17 Jan, 4pm/.test(await txt('#tlMethods')), 'the page reads the deadline as it was: ' + await txt('#tlMethods'));
  // two drags, Undo twice
  await pull(9); await wait(1000); const mid = snap(await db()); await pull(-14); await wait(1000);
  expect(mid !== was && snap(await db()) !== mid, 'two drags'); await tap('#tlUndo'); await wait(900); expect(snap(await db()) === mid && await undoOn(), 'Undo, once'); await tap('#tlUndo'); await wait(900);
  expect(snap(await db()) === was && !(await undoOn()), 'and again: as before both');
  // at Negotiate: Campaign ended today, its proposed deadline still ahead: a drag onto it, then Undo, never makes it today
  tid = await fresh(); await calls(campaign); await calls([['agent_timeline_move', () => ({ p_to: 6, p_reason: null, p_sign: null })]]); await asTim();
  was = snap(await db()); expect(RUN(await db()).finish_at === fourPm(day(21)), 'at Negotiate: the deadline is still ahead');
  // (days are pulled until the end sits on the deadline)
  for (let k = 0; k < 12 && ST(await db(), 5).ends_on !== day(21); k++) { const left = (Date.parse(day(21)) - Date.parse(ST(await db(), 5).ends_on)) / 864e5; const w = await p.evaluate(() => document.querySelector('#tlG .tlg-track').getBoundingClientRect().width / +document.querySelector('#tlG .tlg').dataset.days); await pull(Math.max(-60, Math.min(60, left * w)) || 2); await wait(900); }   // the chart is the whole frame wide, so a day is as wide as it is
  d = await db(); expect(ST(d, 5).ends_on === day(21) && RUN(d).finish_at === fourPm(day(21)), 'at Negotiate: the campaign\'s end is on the deadline: ' + ST(d, 5).ends_on);
  for (let k = 0; k < 14 && await undoOn(); k++) { await tap('#tlUndo'); await wait(700); }
  d = await db(); expect(snap(d) === was && RUN(d).finish_at === fourPm(day(21)), 'Undo at Negotiate: the deadline is as it was, not today: ' + JSON.stringify([ST(d, 5), RUN(d)]));
  // every other kind of change takes Undo away; a drag gives it, and one the database refuses leaves it
  const agr = [{ id: '66666666-ffff-4fff-8fff-0000000007f1', ref: 'RB-51', property_id: P1, address: ADDR, status: 'countersigned', created_at: at(-20 * 1440).toISOString(), countersigned_at: at(-19 * 1440).toISOString(),
    config: { method: 'Deadline sale', schedule: { phases: [{ title: 'Prepare', start: day(-12) }, { title: 'Pre-market', start: day(-8) }, { title: 'Campaign', start: day(-2) }, { title: 'Deadline', start: day(20) }], events: [{ title: 'Deadline for offers', date: day(20), time: '4pm' }] } } }];
  const hit = async s => { await press(s); await wait(400); };   // (inside the sheet)
  const late = async o => { const x = await db(); Object.assign(x, o); await p.evaluate(z => localStorage.setItem('mockdb', z), JSON.stringify(x)); };   // on file only after the home is at Campaign
  const offer = { property_offers: [{ id: '77777777-ffff-4fff-8fff-0000000007f1', property_id: P1, status: 'new', created_at: at(-60).toISOString() }] };
  const after = async (what, go, extra) => { tid = await fresh(); await calls(campaign); await calls([['agent_timeline_step', () => ({ p: { action: 'add', stage: 5, title: 'RB call', on_date: day(2) } })]]); if (extra) await late(extra); await asTim();
    if (what.sheet) { await hit('#tlStages [data-tlstage="5"]'); await wait(500); }
    await p.evaluate(() => { const x = document.querySelector('#tlSheet'); if (x) x.style.pointerEvents = 'none'; }); await pull(10); await wait(1000); await p.evaluate(() => { const x = document.querySelector('#tlSheet'); if (x) x.style.pointerEvents = ''; });
    expect(await undoOn(), what.name + ': a drag gives Undo'); await go(); await wait(1000); expect(!(await undoOn()), what.name + ': then no Undo'); };
  const own = async () => (await db()).timeline_steps.find(x => x.title === 'RB call').id;
  await after({ name: 'the Move button' }, () => moveTo(6));
  await after({ name: 'a move back' }, async () => { await p.fill('#tlWhy', 'RB not yet'); await moveTo(4); });
  await after({ name: 'a stage saved', sheet: 1 }, async () => { await p.fill('#tsNote', 'RB keen'); await hit('#tsSave'); });
  await after({ name: 'the method saved', sheet: 1 }, async () => { await press('#tlSheet input[name="tlM"][value="auction"]'); await hit('#tlMSave'); });
  await after({ name: 'a step added', sheet: 1 }, async () => { await hit('#tsAdd summary'); await p.fill('#tsAddT', 'RB another'); await p.fill('#tsAddD', day(4)); await hit('#tsAddGo'); });
  await after({ name: 'a step ticked', sheet: 1 }, async () => { await hit(`#tlSheet [data-sttick="${await own()}"]`); });
  await after({ name: 'a step changed', sheet: 1 }, async () => { const id = await own(); await hit(`#tlSheet [data-step="${id}"] summary`); await p.fill(`#ste-d-${id}`, day(6)); await hit(`#tlSheet [data-stsave="${id}"]`); });
  await after({ name: 'a step removed', sheet: 1 }, async () => { const id = await own(); await hit(`#tlSheet [data-step="${id}"] summary`); await hit(`#tlSheet [data-strm="${id}"]`); await hit(`#tlSheet [data-strm="${id}"]`); });
  await after({ name: 'a segment on' }, async () => { await hit('#tlPage [data-tltpl]'); await p.selectOption('#tlSegAdd', 'auction'); await hit('#tlSegGo'); });
  await after({ name: 'a segment off' }, async () => { await hit('#tlPage [data-tltpl]'); await hit('#tlSheet [data-segoff="conditions"]'); await hit('#tlSheet [data-segoff="conditions"]'); });
  await after({ name: 'Clear all steps' }, async () => { await hit('#tlPage [data-tltpl]'); await hit('#tlClear summary'); await hit('#tlClearGo'); await hit('#tlClearGo'); });
  await after({ name: 'No sale, what next' }, async () => { await hit('#tlPage [data-tlnext]'); await press('#tlSheet input[name="tlM"][value="priced"]'); await hit('#tlMSave'); });
  await after({ name: 'Plan from a date' }, async () => { await hit('#tlPage [data-tlplan]'); await press('#tlSheet input[name="tpK"][value="none"]'); await wait(300); await hit('#tpGo'); });
  await after({ name: 'Start from the signed schedule' }, () => hit('#tlPage [data-tlsched]'), { agreements: agr });
  await after({ name: 'the suggestion\'s Move' }, () => hit('#tlPage [data-tlmove="6"]'), offer);
  // the page left and come back to: Undo is still there when nothing changed meanwhile, gone after a Move from Needs you
  const within = async path => { await p.evaluate(u => { history.pushState({}, '', u); window.dispatchEvent(new PopStateEvent('popstate')); }, path); await wait(1800); };
  tid = await fresh(); await calls(campaign); await late(offer);
  await asTim(); await pull(10); await wait(1000); expect(await undoOn(), 'before leaving the page: Undo');
  await within('/portal/'); await within('/portal/properties/' + P1 + '/timeline'); expect(await undoOn(), 'back on the page, nothing changed: Undo is still there');
  await within('/portal/'); for (const x of await p.$$('#pNeeds [data-needact]')) if ((await x.textContent()) === 'Move') { await x.click(); break; } await wait(1000);
  expect(TL(await db()).stage === 6, 'moved from Needs you'); await within('/portal/properties/' + P1 + '/timeline'); expect(await p.$('#tlUndo') && !(await undoOn()), 'back on the page after a Move from Needs you: no Undo');
  // a change the database refuses changes nothing: Undo stays, and still puts it all back
  tid = await fresh(); await calls(campaign); await asTim(); was = snap(await db()); await pull(10); await wait(1000);
  await hit('#tlPage [data-tlnext]'); await press('#tlSheet input[name="tlM"][value="priced"]'); await press('#tlPause'); await p.fill('#tlPauseD', day(-3)); await hit('#tlMSave'); await wait(600);
  expect(/The pause ends after the campaign stopped/.test(await txt('#tlSheet')) && await undoOn(), 'a refused change leaves Undo'); await hit('#tlSheet [data-tlclose]'); await tap('#tlUndo'); await wait(900); expect(snap(await db()) === was, 'and Undo puts it all back');
  // the home moved elsewhere (another tab): the Undo still on this page is refused, changes nothing, and is no longer offered
  tid = await fresh(); await calls([['agent_timeline_whole', () => ({ p_key: 'residential' })], ['agent_timeline_move', () => ({ p_to: 4, p_reason: null, p_sign: null })],
    ['agent_timeline_dates', () => ({ p_stages: [{ stage: 5, starts_on: day(10), ends_on: day(30) }], p_target: null })]]);
  await asTim(); await pull(10); await wait(1000); expect(await undoOn(), 'a drag at Preparation gives Undo');
  await p.clock.setFixedTime(at(5)); await calls([['agent_timeline_move', () => ({ p_to: 5, p_reason: null, p_sign: null })]]);
  was = snap(await db()); await tap('#tlUndo'); await wait(1000); d = await db();
  expect(snap(d) === was && ST(d, 5).starts_on === day(0) && !(await undoOn()), 'moved elsewhere since: Undo is refused, Campaign still starts today, and Undo goes: ' + JSON.stringify(ST(d, 5)));
  await p.clock.setFixedTime(at(0));

  // ── 5. sold on it: at Conditions or Settlement the run is only untied ──
  tid = await fresh(); await sold(tid, 7);
  r = await rpc('agent_timeline_clear_steps', { p_timeline: tid }); expect(!r.err, r.err);
  d = await db(); all.push(d);
  expect(RUNS(d).length === 1 && !RUNS(d)[0].ended_on && !RUNS(d)[0].ended_how && !RUNS(d)[0].segment && RUNS(d)[0].finish_at === fourPm(day(-5)) && RUNS(d)[0].starts_on === day(-20),
    'at Conditions: Clear all steps leaves the run as it ran: ' + JSON.stringify(RUNS(d)));
  await asTim(); tm = await txt('#tlMethods'); out.conditions = tm;
  expect(!/method changed/.test(tm), 'at Conditions: Tim sees no "method changed": ' + tm);
  await asSeller(); r = await rpc('vendor_timeline_read', { p_property: P1 });
  expect(!r.err && (r.data.methods || []).length === 1 && !r.data.methods[0].ended_on && r.data.methods[0].finish_at === fourPm(day(-5)), 'at Conditions: the seller reads the deadline as it ran');
  expect(!(await side()), 'the seller\'s page: no sideways scroll'); await p.screenshot({ path: path.join(SHOTS, 'seller_conditions.png'), fullPage: true });
  tid = await fresh(); await sold(tid, 8);
  r = await rpc('agent_timeline_segment', { p_timeline: tid, p_key: 'sale_deadline', p_on: false }); expect(!r.err, r.err);
  d = await db(); all.push(d);
  expect(RUNS(d).length === 1 && !RUNS(d)[0].ended_on && !RUNS(d)[0].segment && RUNS(d)[0].finish_at === fourPm(day(-5)), 'at Settlement: taking the segment off leaves the run as it ran: ' + JSON.stringify(RUNS(d)));

  // ── 5b. review round 6: a mis-tap into Campaign, undone the same day on the page, leaves no ended run ──
  tid = await fresh();
  await seq([['agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }], ['agent_timeline_move', { p_timeline: tid, p_to: 4, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(5), ends_on: day(25) }], p_target: null }]]);
  d = await db(); const planned = Object.assign({}, RUN(d));
  expect(planned.starts_on === day(5) && planned.finish_basis === 'proposed' && planned.finish_at && planned.segment, 'same-day undo: at Preparation the deadline is planned with a proposed finish: ' + JSON.stringify(planned));
  await asTim(); await moveTo(5);
  d = await db(); expect(TL(d).stage === 5 && RUN(d).starts_on === day(0), 'same-day undo: the mis-tap into Campaign starts the run today: ' + JSON.stringify(RUNS(d)));
  await p.selectOption('#tlTo', '4'); await p.fill('#tlWhy', 'Tapped the wrong stage'); await tap('#tlMoveGo'); await wait(1200);
  d = await db(); all.push(d);
  expect(TL(d).stage === 4 && RUNS(d).length === 1 && ENDED(d).length === 0 && !RUNS(d)[0].ended_how && RUNS(d)[0].segment === planned.segment
    && RUNS(d)[0].starts_on === day(0) && RUNS(d)[0].finish_basis === 'proposed' && RUNS(d)[0].finish_at === planned.finish_at,
    'same-day undo: the run keeps today as its start, tied to its template, with its proposed finish, no ended run: ' + JSON.stringify(RUNS(d)));
  tm = await txt('#tlMethods'); out.sameDayUndo = tm;
  expect(!/ended|method changed/.test(tm), 'same-day undo: Tim sees no ended run: ' + tm);
  // the next day: the run never ran, so another template takes it off rather than ending it
  await p.clock.setFixedTime(at(1440));
  r = await rpc('agent_timeline_whole', { p_timeline: tid, p_key: 'larger' }); expect(!r.err, r.err);
  d = await db(); all.push(d);
  expect(RUNS(d).length === 1 && ENDED(d).length === 0 && RUN(d).method === 'auction', 'the day after a same-day undo: another template replaces the run, no ended run: ' + JSON.stringify(RUNS(d)));
  await p.clock.setFixedTime(at(0));

  // ── 5c. review round 6: withdrawn before a specified auction: the seller sees "Auction (ended 22 Dec)", not a date that won't happen;
  // Tim's own card keeps the date ──
  tid = await fresh();
  await seq([['agent_timeline_move', { p_timeline: tid, p_to: 5, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(-10), ends_on: day(10) }], p_target: null }],
    ['agent_timeline_method', { p_timeline: tid, p: { action: 'set', method: 'auction', starts_on: day(-10), finish_at: fourPm(day(10)), finish_basis: 'specified' } }],
    ['agent_timeline_move', { p_timeline: tid, p_to: 4, p_reason: 'Withdrawn before the auction', p_sign: null }]]);
  d = await db(); all.push(d);
  expect(RUNS(d).length === 1 && ENDED(d)[0].ended_on === day(0) && ENDED(d)[0].finish_at === fourPm(day(10)), 'withdrawn: the auction ended today, its specified date kept: ' + JSON.stringify(RUNS(d)));
  await asTim(); tm = await txt('#tlMethods'); out.withdrawnTim = tm;
  expect(/1 Jan/.test(tm) && /ended 22 Dec/.test(tm), 'withdrawn: Tim\'s card keeps the auction date: ' + tm);
  await asSeller(); tm = await txt('[data-tvstage="5"] .tl-vm'); out.withdrawnSeller = tm;
  expect(tm === 'Auction (ended 22 Dec)', 'withdrawn: the seller sees "Auction (ended 22 Dec)" with no auction date: ' + tm);
  expect(!(await side()), 'the seller\'s page after a withdrawal: no sideways scroll'); await p.screenshot({ path: path.join(SHOTS, 'seller_withdrawn.png'), fullPage: true });
  // an auction that did happen (finish on or before the end) still shows its date
  tid = await fresh(); await sold(tid, 6);
  await seq([['agent_timeline_move', { p_timeline: tid, p_to: 4, p_reason: 'Back to Preparation', p_sign: null }]]);
  await asSeller(); tm = await txt('[data-tvstage="5"] .tl-vm'); out.ranSeller = tm;
  expect(/Thu 17 Dec, 4pm \(ended\)$/.test(tm), 'a deadline that happened: the seller still sees its date: ' + tm);
  // review round 7: withdrawn before a proposed deadline (its finish still to come goes on the back move): the same wording
  tid = await fresh(); await atCampaign(tid);
  await seq([['agent_timeline_move', { p_timeline: tid, p_to: 4, p_reason: 'Withdrawn before the deadline', p_sign: null }]]);
  d = await db(); all.push(d); expect(ENDED(d).length === 1 && !ENDED(d)[0].finish_at, 'withdrawn before a proposed deadline: its finish goes: ' + JSON.stringify(RUNS(d)));
  await asSeller(); tm = await txt('[data-tvstage="5"] .tl-vm'); out.withdrawnProposed = tm;
  expect(tm === 'Deadline (ended 22 Dec)', 'withdrawn before a proposed deadline: the seller sees "<Method> (ended 22 Dec)": ' + tm);

  // ── 5d. review round 7: a jump from Appraise to Campaign, then back to Preparation: Preparation (jumped over, no dates) starts today, so the seller
  // reads it as now, not "done", and Tim's Gantt has its bar ──
  tid = await fresh();
  await seq([['agent_timeline_move', { p_timeline: tid, p_to: 2, p_reason: null, p_sign: null }], ['agent_timeline_move', { p_timeline: tid, p_to: 5, p_reason: null, p_sign: null }]]);
  d = await db(); expect(TL(d).stage === 5 && !ST(d, 4).starts_on && !ST(d, 4).ends_on, 'jump: Preparation, jumped over, has no dates: ' + JSON.stringify(ST(d, 4)));
  await asTim(); await p.selectOption('#tlTo', '4'); await p.fill('#tlWhy', 'Back to preparation'); await tap('#tlMoveGo'); await wait(1200);
  d = await db(); all.push(d);
  expect(TL(d).stage === 4 && ST(d, 4).starts_on === day(0) && ST(d, 4).start_confirmed && !ST(d, 4).ends_on, 'jump and back: Preparation starts today, confirmed: ' + JSON.stringify(ST(d, 4)));
  await asTim(); const bar = await p.$('.tlg-bar[data-tlg="4"]');
  out.listBar = bar ? await bar.evaluate(e => e.className + ' ' + (e.getAttribute('style') || '')) : null;
  expect(bar && / now/.test(out.listBar), 'jump and back: Tim\'s Gantt has a bar for Preparation, the stage it is at: ' + out.listBar);
  await asSeller(); tm = await txt('[data-tvstage="4"] .tl-w'); out.jumpBackSeller = tm;
  expect(/^Now, since /.test(tm) && !/done/i.test(tm), 'jump and back: the seller reads Preparation as now, not done: ' + tm);
  r = await rpc('vendor_timeline_read', { p_property: P1 }); const l4 = !r.err && r.data.stages.find(s => +s.stage === 4);
  expect(l4 && l4.happened && l4.starts_on === day(0), 'jump and back: the seller\'s read has Preparation happened, from today: ' + JSON.stringify(l4));
  // with no dates at all, the stage the home is at still reads "now" (the core rule)
  expect(await p.evaluate(() => window.TLC.sellerWhen({ stage: 4 }, { stage: 4, happened: true }).text) === 'now' && await p.evaluate(() => window.TLC.sellerWhen({ stage: 5 }, { stage: 4, happened: true }).text) === 'done', 'the stage the home is at, with no dates, reads "now"');

  // ── 5e. review round 8: back onto Campaign (its dates cleared by a jump to Conditions) starts its agreed deadline today too, so a
  // withdrawal 20 days later ends it and the seller sees no deadline still to come ──
  const back = async (n, why) => { await asTim(); await p.selectOption('#tlTo', String(n)); await p.fill('#tlWhy', why); await tap('#tlMoveGo'); await wait(1200); };
  tid = await fresh();
  await seq([['agent_timeline_move', { p_timeline: tid, p_to: 4, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(5), ends_on: day(25) }], p_target: null }],
    ['agent_timeline_method', { p_timeline: tid, p: { action: 'set', method: 'deadline', finish_at: fourPm(day(25)), finish_basis: 'agreed' } }]]);
  await asTim(); await moveTo(7);
  d = await db(); expect(!ST(d, 5).starts_on && !RUN(d).starts_on && RUN(d).finish_basis === 'agreed', 'jump to Conditions: Campaign and its deadline lose their start: ' + JSON.stringify(RUNS(d)));
  await back(5, 'The offer fell over');
  d = await db(); all.push(d);
  expect(TL(d).stage === 5 && ST(d, 5).starts_on === day(0) && RUN(d).starts_on === day(0) && RUN(d).finish_at === fourPm(day(25)), 'back onto Campaign: the deadline starts today with it, its date kept: ' + JSON.stringify(RUNS(d)));
  expect(await p.$('.tlg-bar.now[data-tlg="5"]'), 'back onto Campaign: Tim\'s Gantt has its bar');
  await p.clock.setFixedTime(at(20 * 1440));
  await back(2, 'Withdrawn');
  d = await db(); all.push(d);
  expect(RUNS(d).length === 1 && RUNS(d)[0].starts_on === day(0) && RUNS(d)[0].ended_on === day(20), 'withdrawn 20 days later: the deadline ends that day: ' + JSON.stringify(RUNS(d)));
  await asSeller(); tm = await txt('[data-tvstage="5"] .tl-vm'); out.backThenWithdrawn = tm;
  expect(tm === 'Deadline (ended 11 Jan)', 'withdrawn 20 days later: the seller reads the deadline as ended, not coming: ' + tm);
  await p.clock.setFixedTime(at(0));
  // a home whose timeline starts at Conditions: Campaign has no date and neither has the method Tim sets; back to Campaign dates both
  const uo = SEED(); uo.properties[0].stage = 'under_offer'; tid = await fresh({ properties: uo.properties });
  await seq([['agent_timeline_method', { p_timeline: tid, p: { action: 'set', method: 'priced' } }]]);
  d = await db(); expect(TL(d).stage === 7 && !ST(d, 5).starts_on && !RUN(d).starts_on, 'starts at Conditions: Campaign and its method have no start: ' + JSON.stringify(RUNS(d)));
  await back(5, 'The offer fell over');
  d = await db(); all.push(d); expect(RUN(d).starts_on === day(0), 'starts at Conditions, back to Campaign: the method starts today: ' + JSON.stringify(RUNS(d)));

  // ── 5f. review round 8: "No date yet" (rule 12). A mis-tap from Warm into Campaign, undone the same day to Appraise: a grey ghost again ──
  tid = await fresh();
  await seq([['agent_timeline_move', { p_timeline: tid, p_to: 2, p_reason: null, p_sign: null }], ['agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [], p_target: { kind: 'none', date: null, open_ended: true } }]]);
  await asTim(); await moveTo(5);
  d = await db(); expect(TL(d).open_ended && ST(d, 5).starts_on === day(0) && RUN(d).starts_on === day(0), 'no date yet: the mis-tap starts Campaign today');
  await back(3, 'Tapped the wrong stage');
  const steps5 = x => x.timeline_steps.filter(y => y.timeline_id === TL(x).id && y.stage === 5);
  d = await db(); all.push(d);
  expect(!ST(d, 5).starts_on && !ST(d, 5).ends_on && steps5(d).length && steps5(d).every(x => !x.on_date) && ST(d, 3).starts_on === day(0), 'no date yet, undone: Campaign and its steps have no date, Appraise starts today: ' + JSON.stringify(ST(d, 5)));
  expect(RUNS(d).length === 1 && !RUNS(d)[0].starts_on && !RUNS(d)[0].ended_on && RUNS(d)[0].segment === 'sale_deadline', 'no date yet, undone: the run loses its start, keeps its template: ' + JSON.stringify(RUNS(d)));
  expect(await p.$('.tlg-ghost[data-tlg="5"]') && !(await p.$('.tlg-bar[data-tlg="5"]')), 'no date yet, undone: Tim\'s Gantt draws Campaign as a grey ghost, no bar');
  await p.screenshot({ path: path.join(SHOTS, 'tim_nodate_undone.png'), fullPage: true });
  await asSeller(); tm = await txt('[data-tvstage="5"] .tl-w'); out.noDateUndone = tm;
  expect(tm === 'no date yet' && !/around/.test(await txt('.tl-vlist')), 'no date yet, undone: the seller reads "no date yet", never "from around": ' + tm);
  expect(await p.$('.tl-vg .tlg-ghost[data-tlg="5"]'), 'no date yet, undone: the seller\'s Gantt draws Campaign as a ghost');
  expect(!(await side()), 'no date yet, undone: the seller\'s page: no sideways scroll'); await p.screenshot({ path: path.join(SHOTS, 'seller_nodate_undone.png'), fullPage: true });
  // it really goes to Campaign, and is withdrawn ten days later: Tim keeps Campaign's bar and dates; the seller reads no past date
  await asTim(); await moveTo(5); d = await db(); expect(RUN(d).starts_on === day(0), 'no date yet: into Campaign for real, the run starts today');
  await p.clock.setFixedTime(at(10 * 1440)); await back(2, 'Withdrawn');
  d = await db(); all.push(d);
  expect(ST(d, 5).starts_on === day(0) && RUNS(d).length === 1 && RUNS(d)[0].starts_on === day(0) && RUNS(d)[0].ended_on === day(10), 'no date yet, withdrawn: Tim\'s record of what ran is kept: ' + JSON.stringify([ST(d, 5), RUNS(d)]));
  expect(await p.$('.tlg-bar[data-tlg="5"]'), 'no date yet, withdrawn: Tim\'s Gantt keeps Campaign\'s bar');
  tm = await txt('#tlMethods'); out.noDateWithdrawnTim = tm; expect(/ended 1 Jan/.test(tm), 'no date yet, withdrawn: Tim sees the run as it ran: ' + tm);
  await p.screenshot({ path: path.join(SHOTS, 'tim_nodate_withdrawn.png'), fullPage: true });
  await asSeller(); tm = await txt('[data-tvstage="5"] .tl-w'); out.noDateWithdrawn = tm + ' | ' + await txt('[data-tvstage="5"] .tl-vm') + ' | ' + await txt('[data-tvstage="3"] .tl-w');
  expect(out.noDateWithdrawn === 'no date yet | Deadline (ended 1 Jan) | no date yet' && !/around|Dec/.test(await txt('.tl-vlist')), 'no date yet, withdrawn: the seller reads no past date as still to come: ' + out.noDateWithdrawn);
  expect(!(await p.$('.tl-vg .tlg-bar')), 'no date yet, withdrawn: the seller\'s Gantt has no bar');
  expect(await p.$eval('#tvIcs', e => e.disabled), 'no date yet, withdrawn: nothing to add to a calendar');
  await p.screenshot({ path: path.join(SHOTS, 'seller_nodate_withdrawn.png'), fullPage: true });
  // with a target date the same read is unchanged
  await asTim(); await seq([['agent_timeline_dates', { p_timeline: tid, p_stages: [], p_target: { kind: 'sold', date: day(90) } }]]);
  await asSeller(); r = await rpc('vendor_timeline_read', { p_property: P1 });
  expect(!r.err && r.data.stages.find(s => +s.stage === 5).starts_on === day(0), 'with a date: the seller\'s read keeps Campaign\'s start, as before');
  await p.clock.setFixedTime(at(0));

  // ── 5g. review round 9: "No date yet", at Conditions with an accepted offer, Settle 25 Dec to 21 Jan with a confirmed end and dated
  // steps. A mis-tap into Settle undone the same day (on the page) keeps the end: an estimate again, as after every back move ──
  const step8 = (title, on, tplDay, from) => ({ id: '66666666-ffff-4fff-8fff-00000000080' + (from === 'end' ? 1 : 2), stage: 8, title, on_date: on, at_time: '', done_at: null, done_by: null, hidden: false, segment: 'rb_nine', tpl_day: tplDay, tpl_from: from, edited: false, position: 0, created_at: at(0).toISOString() });
  const conditions = async () => {
    const s = SEED(); s.offer_agreements = [{ id: '55555555-eeee-4eee-8eee-0000000007f1', property_id: P1, accepted_at: at(-60).toISOString(), agreement_date: day(0), terms: {} }]; s.properties[0].stage = 'under_offer';
    tid = await fresh(s);
    await seq([['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 8, starts_on: day(3), ends_on: day(30) }], p_target: { kind: 'none', date: null, open_ended: true } }],
      ['agent_timeline_stage_set', { p_timeline: tid, p_stage: 8, p: { end_confirmed: true } }]]);
    await p.evaluate(([t, rows]) => { const d = JSON.parse(localStorage.getItem('mockdb')); d.timeline_steps = (d.timeline_steps || []).concat(rows.map(x => Object.assign({ timeline_id: t }, x))); localStorage.setItem('mockdb', JSON.stringify(d)); }, [tid, [step8('RB final inspection', day(28), -2, 'end'), step8('RB solicitor check', day(3), 0, 'start')]]);
    d = await db(); expect(TL(d).stage === 7 && TL(d).open_ended && ST(d, 8).ends_on === '2027-01-21' && ST(d, 8).end_confirmed, 'round 9: at Conditions, Settle ends 21 Jan, confirmed: ' + JSON.stringify(ST(d, 8)));
  };
  const settle = async () => (await txt('[data-tvstage="8"] .tl-w')) + ' | ' + await txt('[data-tvstage="8"] .tl-vsteps');
  await conditions(); await asTim(); await moveTo(8); await back(7, 'Tapped the wrong stage');
  d = await db(); all.push(d);
  expect(!ST(d, 8).starts_on && ST(d, 8).ends_on === day(30) && !ST(d, 8).end_confirmed, 'settle undone the same day: the end is kept, as an estimate: ' + JSON.stringify(ST(d, 8)));
  await asSeller(); tm = await settle(); out.settleUndone = tm;
  expect(/^by around late January \| /.test(tm) && /RB final inspection Tue 19 Jan/.test(tm) && /RB solicitor check(?! \w{3} \d)/.test(tm), 'settle undone: the seller still reads when it settles, and the step before it: ' + tm);
  expect(await p.$('.tl-vg .tlg-bar[data-tlg="8"]') && !(await side()), 'settle undone: the seller\'s Gantt keeps Settlement; no sideways scroll');
  await p.screenshot({ path: path.join(SHOTS, 'seller_settle_undone.png'), fullPage: true });
  // the offer falls over the same day: Settle is a ghost for the seller
  await asTim(); await moveTo(8); await back(5, 'The offer fell over');
  await asSeller(); tm = await txt('[data-tvstage="8"] .tl-w'); out.fellOver = tm; expect(tm === 'to be set by the offer', 'the offer fell over that day: Settlement has no date: ' + tm);
  // Settle's estimated start goes by overnight, the home still at Conditions: only the past start goes
  await conditions(); await asSeller(); tm = await settle(); out.settleBefore = tm; expect(/^around late December/.test(tm), 'before: the seller reads the estimated start: ' + tm);
  await p.clock.setFixedTime(at(4 * 1440)); await asSeller(); tm = await settle(); out.settleStartGone = tm;
  expect(/^by Thu 21 Jan \| /.test(tm) && /RB final inspection Tue 19 Jan/.test(tm), 'the estimated start gone by: the seller keeps the settlement date, worded as the end: ' + tm);
  expect(await p.$eval('.tl-vg .tlg-bar[data-tlg="8"]', e => e.getAttribute('aria-label')) === 'Settlement: Thu 21 Jan' && !(await side()), 'the start gone by: the seller\'s Gantt shows the end only; no sideways scroll');
  await p.screenshot({ path: path.join(SHOTS, 'seller_settle_start_gone.png'), fullPage: true });
  d = await db(); expect(ST(d, 8).starts_on === day(3), 'the start gone by: Tim\'s stored start is kept');
  // the offer falls over: a ghost again
  await back(5, 'The offer fell over'); await asSeller(); tm = await settle(); out.startGoneFellOver = tm; expect(/^to be set by the offer/.test(tm) && !/Jan|Dec/.test(tm), 'then back at Campaign: Settlement has no date: ' + tm);
  await p.clock.setFixedTime(at(0));

  // ── 5h. review round 10: the accepted offer falls over with Settle still ahead. Its record stays, but the seller reads none of its dates
  // at Negotiate or Campaign, with "No date yet" on and off; at Conditions again they show ──
  const calendar = async () => { if (await p.$eval('#tvIcs', e => e.disabled)) return ''; const [dl] = await Promise.all([p.waitForEvent('download'), p.click('#tvIcs')]); return fs.readFileSync(await dl.path(), 'utf8'); };
  const both = async () => (await txt('[data-tvstage="7"]')) + ' | ' + await txt('[data-tvstage="8"]');
  const showing = async why => { await asSeller(); const w = await txt('[data-tvstage="8"] .tl-w'), s = await both(), c = await calendar();
    expect(/^around early January$/.test(w) && /RB building report Sun 27 Dec, 11am/.test(s) && /RB final inspection Tue 19 Jan/.test(s) && /RB final inspection/.test(c) && /RB building report/.test(c) && await p.$('.tl-vg .tlg-bar[data-tlg="8"]'), why + ': the dates show: ' + w + ' / ' + s); };
  for (const open of [true, false]) {
    const how = open ? 'No date yet on' : 'No date yet off';
    await conditions(); await asTim();   // (the page reads the added steps again)
    await seq([['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 7, starts_on: day(0), ends_on: day(12) }, { stage: 8, starts_on: day(12), ends_on: day(30) }], p_target: open ? null : { kind: 'settled', date: day(30) } }],
      ['agent_timeline_step', { p_timeline: tid, p: { action: 'add', stage: 7, title: 'RB building report', on_date: day(5), at_time: '11am' } }]]);
    d = await db(); expect(TL(d).open_ended === open, how);
    await showing(how + ', at Conditions');
    for (const to of [6, 5]) {
      const where = how + (to === 6 ? ', fallen over to Negotiate' : ', fallen over to Campaign');
      await back(to, 'The offer fell over'); await asSeller(); tm = await both(); out['dead_' + (open ? 'open_' : 'dated_') + to] = tm;
      expect(await txt('[data-tvstage="7"] .tl-w') === 'to be set by the offer' && await txt('[data-tvstage="8"] .tl-w') === 'to be set by the offer' && /RB building report/.test(tm) && /RB final inspection/.test(tm) && !/Dec|Jan|11am|around/.test(tm), where + ': no date, no step day: ' + tm);
      expect(!(await p.$('.tl-vg .tlg-bar[data-tlg="7"], .tl-vg .tlg-bar[data-tlg="8"]')) && !/RB building report|RB final inspection|RB solicitor check/.test(await calendar()) && !(await side()), where + ': no bar, nothing in the calendar file, no sideways scroll');
      r = await rpc('vendor_timeline_read', { p_property: P1 }); expect(!r.err && r.data.offer_accepted === false, where + ': no offer stands');
      await p.screenshot({ path: path.join(SHOTS, `seller_dead_offer_${open ? 'open' : 'dated'}_${to}.png`), fullPage: true });
      d = await db(); expect(ST(d, 8).starts_on === day(12) && ST(d, 8).ends_on === day(30), where + ': Tim\'s stored dates are kept');
      await asTim(); await moveTo(7); await showing(where + ', then Conditions again');
    }
  }
  // Settle's estimated start gone by: a step not done whose day has gone by has none for the seller; a done one keeps it
  await conditions(); await asTim(); await seq([['agent_timeline_step', { p_timeline: tid, p: { action: 'add', stage: 8, title: 'RB made call', on_date: day(3), at_time: '10am' } }]]);
  d = await db(); await seq([['agent_timeline_step', { p_timeline: tid, p: { action: 'tick', id: d.timeline_steps.find(x => x.title === 'RB made call').id, done: true } }]]);
  await p.clock.setFixedTime(at(4 * 1440)); await asSeller(); tm = await settle(); out.pastSteps = tm;
  expect(/^by Thu 21 Jan \| /.test(tm) && /RB made call Fri 25 Dec, 10am/.test(tm) && /RB solicitor check(?! \w{3} \d)/.test(tm) && /RB final inspection Tue 19 Jan/.test(tm), 'the start gone by: a step not done and gone by has no day: ' + tm);
  await p.clock.setFixedTime(at(0));
  // a mis-tap into Settle on settlement day keeps the end; one on through to Re-circle leaves no settlement date made by the tapping
  await conditions(); await seq([['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 8, starts_on: day(-2), ends_on: day(0) }], p_target: null }], ['agent_timeline_move', { p_timeline: tid, p_to: 8, p_reason: null, p_sign: null }], ['agent_timeline_move', { p_timeline: tid, p_to: 7, p_reason: 'Tapped the wrong stage', p_sign: null }]]);
  d = await db(); expect(!ST(d, 8).starts_on && ST(d, 8).ends_on === day(0), 'undone on settlement day: the end, today, is kept: ' + JSON.stringify(ST(d, 8)));
  await conditions(); await seq([['agent_timeline_move', { p_timeline: tid, p_to: 8, p_reason: null, p_sign: null }], ['agent_timeline_move', { p_timeline: tid, p_to: 9, p_reason: null, p_sign: null }], ['agent_timeline_move', { p_timeline: tid, p_to: 7, p_reason: 'Tapped the wrong stage', p_sign: null }]]);
  d = await db(); expect(!ST(d, 8).starts_on && !ST(d, 8).ends_on, 'Re-circle undone the same day: today is not left as a settlement date: ' + JSON.stringify(ST(d, 8)));

  // ── 6. never two runs at once ──
  expect(!all.some(overlap), 'no timeline ever has two runs that overlap');

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(async e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat(['crashed: ' + e.stack]) }), null, 1)); if (B) await B.close().catch(() => null); });
