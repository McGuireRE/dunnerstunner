// 073: one timeline per property, review round 2 (job 2(a)). Against the mock database (its agent_timeline_* functions mirror
// migrations/073_property_timeline.sql), invented homes and people only (RB homes in Rbvale, emails at example.com). Covers:
//   a new lead's flow: the Plan sheet applies a whole template while Campaign has no dates, then plans to their date; the deadline then
//   takes its day and time from the template (4pm on Campaign's last day), shown on Tim's page, the seller's page and in their .ics;
//   No date yet clears the proposed deadline, and planning to a date again brings it back; while every stage from Appraise on is a
//   grey ghost, the seller's Gantt has no month axis, and Tim's own dated step in a ghost shows the seller no date (nor goes in the .ics);
//   a finish date after Campaign's end says so in one line and "Stretch the campaign to it" stretches it (later bars with it), with Undo;
//   the seller's Gantt label for the campaign is short ("Campaign") and not cut at 390 px; the buyers' steps read with the apostrophe.
// Pictures: /tmp/shots-timeline-finish.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const SHOTS = '/tmp/shots-timeline-finish'; fs.mkdirSync(SHOTS, { recursive: true });
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const P1 = '22222222-bbbb-4bbb-8bbb-0000000007c1';
const TIM = 'agent-test@example.com', OWNER = 'rb-tlf-owner@example.com';
const ADDR = 'RB 40 Finish Road, Rbvale';
// the clock: Tuesday 22 December 2026, 2pm in New Zealand (01:00 UTC)
const T0 = Date.parse('2026-12-22T01:00:00.000Z'), at = min => new Date(T0 + min * 60e3);
const day = n => new Date(T0 + 13 * 36e5 + n * 864e5).toISOString().slice(0, 10);
const addDay = (iso, n) => new Date(Date.parse(iso + 'T12:00:00Z') + n * 864e5).toISOString().slice(0, 10);
// 4pm New Zealand time on a day (daylight time, +13, in these months)
const fourPm = iso => new Date(Date.parse(iso + 'T03:00:00Z')).toISOString();
const SEED = () => { const t = at(-30 * 1440).toISOString();
  return { properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: t, cycle_at: null, created_at: t, updated_at: t }],
    property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000007c1', property_id: P1, position: 1, legal_name: 'Robin Rbfinish', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agent', role: 'owner', created_at: t }],
    agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [], property_events: [],
    appraisal_views: [], appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] }; };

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
  const { p } = await mk('light');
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
  const RUN = d => (d.timeline_methods || []).find(m => m.timeline_id === TL(d).id && !m.ended_on);
  const ics = async () => { const [dl] = await Promise.all([p.waitForEvent('download'), p.click('#tvIcs')]); return fs.readFileSync(await dl.path(), 'utf8'); };
  const asSeller = async () => { await as(OWNER); await p.goto(OB + '?timeline=' + P1); await wait(1800); };
  const asTim = async (where) => { await as(TIM); await p.goto(PB + 'properties/' + P1 + '/timeline' + (where || '')); await wait(1600); };
  const plan = async (kind, date, tpl) => { await asTim('/plan'); await p.check(`#tlSheet input[name="tpK"][value="${kind}"]`); if (date) await p.fill('#tpDate', date); if (tpl) await p.selectOption('#tpTpl', tpl); await wait(300); await tap('#tpGo'); await wait(900); };

  // ── 1. a new lead's home, still at Capture: the Plan sheet applies Residential home (Campaign undated) and plans to their date ──
  await p.clock.setFixedTime(at(0)); await p.goto(PB); await as(TIM, SEED()); await p.goto(PB + 'properties/' + P1 + '/timeline'); await wait(1600);
  let d = await db(); expect(TL(d) && TL(d).stage === 1 && !ST(d, 5).starts_on, 'the home is at Capture with no campaign dates');
  await plan('sold', day(75), 'residential');
  d = await db(); const c5 = ST(d, 5), run = RUN(d);
  expect(c5.starts_on && c5.ends_on, 'planned: Campaign has dates: ' + c5.starts_on + ' to ' + c5.ends_on);
  expect(run && run.method === 'deadline' && run.finish_basis === 'proposed' && run.finish_at === fourPm(c5.ends_on), 'the deadline takes 4pm on Campaign\'s last day: ' + JSON.stringify(run && [run.finish_at, run.finish_basis]));
  expect(run && run.starts_on === c5.starts_on, 'the method starts with Campaign: ' + (run && run.starts_on));
  const DL = new Date(Date.parse(c5.ends_on + 'T12:00:00Z')).toLocaleDateString('en-NZ', { weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC' }).replace(',', '');
  const tm = await txt('#tlMethods'); out.timMethods = tm;
  expect(tm.includes('Deadline for offers: ' + DL + ', 4pm (proposed)'), 'Tim\'s page shows the deadline, date and time: ' + tm);
  expect(!(await p.$('#tlFinPast')), 'the deadline sits on Campaign\'s end: no warning');
  // the seller's page and their calendar
  await asSeller();
  const v5 = await txt('#tvPage [data-tvstage="5"]'); out.sellerCampaign = v5.slice(0, 200);
  expect(v5.includes('Deadline for offers: ' + DL + ', 4pm'), 'the seller sees the deadline, date and time: ' + v5.slice(0, 200));
  let cal = await ics();
  expect(/SUMMARY:Deadline for offers\\, 4pm/.test(cal) && cal.includes('DTSTART;VALUE=DATE:' + c5.ends_on.replace(/-/g, '')), 'the .ics has the deadline on its day, at 4pm');
  expect(await p.$('#tvPage .tlg-axis'), 'with dates, the seller\'s Gantt has its month axis');
  const lab = await p.$eval('#tvPage .tlg-row[data-tlg-row="5"] .tlg-lab', e => ({ t: e.firstChild.textContent.trim(), cut: e.scrollWidth > e.clientWidth + 1 }));
  expect(lab.t === 'Campaign' && !lab.cut, 'the seller\'s Gantt says "Campaign", not cut at 390 px: ' + JSON.stringify(lab));
  const vp = await txt('#tvPage');
  expect(vp.includes("The buyers' building inspection") && vp.includes("The buyers' conditions met or waived"), 'the buyers\' steps read with the apostrophe');
  expect(!(await side()), 'the seller\'s page: no sideways scroll'); await p.screenshot({ path: path.join(SHOTS, 'seller_planned.png'), fullPage: true });

  // ── 2. a step of Tim's own in Campaign, then No date yet: the deadline goes; the ghosts show the seller nothing dated, and no axis ──
  await asTim();
  let r = await rpc('agent_timeline_step', { p_timeline: TL(await db()).id, p: { action: 'add', stage: 5, title: 'RB own viewing with the sellers', on_date: addDay(c5.starts_on, 4), at_time: '1pm' } });
  expect(!r.err, 'his own step: ' + r.err);
  await plan('none');
  d = await db();
  expect(!RUN(d).finish_at && !RUN(d).finish_basis && [3, 4, 5, 7, 8].every(n => !ST(d, n).starts_on && !ST(d, n).ends_on), 'No date yet: no stage dates and no proposed deadline');
  expect((d.timeline_steps.find(x => x.title === 'RB own viewing with the sellers') || {}).on_date === addDay(c5.starts_on, 4), 'his own step keeps the date he gave it (for Tim)');
  await asSeller();
  r = await rpc('vendor_timeline_read', { p_property: P1 });
  const own = ((r.data.stages.find(s => +s.stage === 5) || {}).steps || []).find(x => x.title === 'RB own viewing with the sellers');
  expect(own && own.on_date == null && own.at_time === '', 'the seller reads his step in a ghost with no date: ' + JSON.stringify(own));
  expect(!(await p.$('#tvPage .tlg-axis')) && await p.$('#tvPage .tlg.quiet'), 'every stage from Appraise on is a ghost: no month axis on the seller\'s Gantt');
  expect(!/\b\d{1,2} (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\b/.test(await txt('#tvPage .tl-vlist')), 'no date anywhere on the seller\'s list: ' + (await txt('#tvPage .tl-vlist')).slice(0, 160));
  expect(await p.$eval('#tvIcs', e => e.disabled), 'nothing to add to their calendar');
  await p.screenshot({ path: path.join(SHOTS, 'seller_ghosts.png'), fullPage: true });

  // ── 3. their date again: the deadline comes back from the template ──
  await plan('sold', day(90), 'keep');
  d = await db(); const c5b = ST(d, 5);
  expect(c5b.ends_on && RUN(d).finish_basis === 'proposed' && RUN(d).finish_at === fourPm(c5b.ends_on) && RUN(d).starts_on === c5b.starts_on, 'a date again: the deadline is back at 4pm on Campaign\'s end: ' + JSON.stringify([RUN(d).finish_at, c5b.ends_on]));
  await asSeller();
  cal = await ics();
  expect(/SUMMARY:Deadline for offers\\, 4pm/.test(cal) && cal.includes('DTSTART;VALUE=DATE:' + c5b.ends_on.replace(/-/g, '')), 'and the seller\'s .ics has it again');

  // ── 4. a finish date after Campaign's end: one plain line, and "Stretch the campaign to it" ──
  await asTim();
  const late = addDay(c5b.ends_on, 5);
  r = await rpc('agent_timeline_method', { p_timeline: TL(await db()).id, p: { action: 'set', method: 'deadline', finish_at: fourPm(late), finish_basis: 'agreed' } });
  expect(!r.err, 'an agreed deadline five days after the campaign: ' + r.err);
  await p.reload(); await wait(1600);
  const fp = await txt('#tlFinPast'); out.finPast = fp;
  expect(/^Deadline for offers: .+, after the campaign ends on .+\.\s?Stretch the campaign to it$/.test(fp), 'it says so in one line, with the button: ' + fp);
  expect(!(await side()), 'the warning: no sideways scroll'); await p.$eval('#tlMethods', e => e.scrollIntoView()); await p.screenshot({ path: path.join(SHOTS, 'finish_past.png') });
  d = await db(); const c7 = ST(d, 7).starts_on;
  await tap('#tlStretch'); await wait(900);
  d = await db();
  expect(ST(d, 5).ends_on === late && ST(d, 5).starts_on === c5b.starts_on, 'Campaign now ends on the deadline: ' + ST(d, 5).ends_on);
  expect(ST(d, 7).starts_on === addDay(c7, 5), 'later bars moved with it (Later bars move with it): ' + ST(d, 7).starts_on);
  expect(RUN(d).finish_at === fourPm(late) && RUN(d).finish_basis === 'agreed', 'the agreed deadline is untouched');
  expect(!(await p.$('#tlFinPast')), 'the warning has gone');
  await tap('#tlUndo'); await wait(700); d = await db();
  expect(ST(d, 5).ends_on === c5b.ends_on && ST(d, 7).starts_on === c7, 'Undo puts the campaign back');
  // Move this bar only: Conditions stays
  await p.check('input[name="tlFollow"][value="0"]'); await tap('#tlStretch'); await wait(900); d = await db();
  expect(ST(d, 5).ends_on === late && ST(d, 7).starts_on === c7, 'Move this bar only: only Campaign stretched');

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(async e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat(['crashed: ' + e.stack]) }), null, 1)); if (B) await B.close().catch(() => null); });
