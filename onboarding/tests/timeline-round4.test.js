// 073: one timeline per property, review round 4 (job 2(a)). Against the mock database (its agent_timeline_* functions mirror
// migrations/073_property_timeline.sql), invented homes and people only (RB homes in Rbvale, emails at example.com). Covers:
//   moving to Negotiate before the deadline leaves the proposed deadline where it was (Tim sees no warning, the seller one deadline,
//   not today); a paused run brought forward by a move into Campaign starts today, its pause ending today; at Campaign, Clear all
//   steps ends a template's run that has really run (it stays on the line, ended, method changed) instead of deleting it; a jump from
//   Capture to Conditions leaves no template run "running" for the seller; the no-end warning says "Give Campaign an end date"; a
//   template named Signed schedule takes another key.
// Pictures: /tmp/shots-timeline-round3.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const SHOTS = '/tmp/shots-timeline-round4'; fs.mkdirSync(SHOTS, { recursive: true });
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const P1 = '22222222-bbbb-4bbb-8bbb-0000000007e1';
const TIM = 'agent-test@example.com', OWNER = 'rb-tl4-owner@example.com';
const ADDR = 'RB 42 Round Road, Rbvale';
// the clock: Tuesday 22 December 2026, 2pm in New Zealand (01:00 UTC)
const T0 = Date.parse('2026-12-22T01:00:00.000Z'), at = min => new Date(T0 + min * 60e3);
const day = n => new Date(T0 + 13 * 36e5 + n * 864e5).toISOString().slice(0, 10);
const addDay = (iso, n) => new Date(Date.parse(iso + 'T12:00:00Z') + n * 864e5).toISOString().slice(0, 10);
const fourPm = iso => new Date(Date.parse(iso + 'T03:00:00Z')).toISOString();
const SEED = (extra) => { const t = at(-30 * 1440).toISOString();
  return Object.assign({ properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: t, cycle_at: null, created_at: t, updated_at: t }],
    property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000007e1', property_id: P1, position: 1, legal_name: 'Robin Rbround', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agent', role: 'owner', created_at: t }],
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

  // ── 1. Campaign to Negotiate before the deadline: the proposed deadline stays, once ──
  let tid = await fresh(), r, d;
  for (const [n, a] of [['agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }], ['agent_timeline_move', { p_timeline: tid, p_to: 5, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(0), ends_on: day(20) }], p_target: null }]]) { r = await rpc(n, a); expect(!r.err, n + ': ' + r.err); }
  d = await db(); expect(RUN(d).finish_at === fourPm(day(20)) && RUN(d).finish_basis === 'proposed', 'the deadline sits on Campaign\'s end');
  const sellerBefore = (await (async () => { await asSeller(); return txt('#tvPage'); })());
  await asTim(); await moveTo(6);
  d = await db();
  expect(TL(d).stage === 6 && ST(d, 5).ends_on === day(0), 'Negotiate: Campaign ended today');
  expect(RUN(d).finish_at === fourPm(day(20)) && RUN(d).finish_basis === 'proposed' && RUN(d).starts_on === day(0), 'Negotiate: the proposed deadline is unchanged: ' + JSON.stringify(RUN(d)));
  expect(!(await p.$('#tlFinPast')), 'Negotiate: Tim sees no "after the campaign ends" warning');
  let tm = await txt('#tlMethods'); out.negotiateTim = tm;
  await asSeller();
  r = await rpc('vendor_timeline_read', { p_property: P1 });
  const fins = (r.data.methods || []).filter(m => m.finish_at).map(m => m.finish_at);
  expect(!r.err && fins.length === 1 && fins[0] === fourPm(day(20)), 'Negotiate: the seller reads one deadline, the one set: ' + JSON.stringify(fins));
  const sv = await txt('#tvPage'); out.negotiateSeller = sv;
  const cnt = s => (s.match(/Deadline for offers/g) || []).length;
  expect(/Deadline for offers: Mon 11 Jan, 4pm/.test(sv) && !/Deadline for offers: Tue 22 Dec/.test(sv), 'Negotiate: the seller sees the deadline on 11 January, not today');
  expect(cnt(sv) === cnt(sellerBefore), 'Negotiate: the seller\'s page shows the deadline as often as before the move: ' + cnt(sellerBefore) + ' then ' + cnt(sv));
  expect(!(await side()), 'the seller\'s page: no sideways scroll'); await p.screenshot({ path: path.join(SHOTS, 'seller_negotiate.png'), fullPage: true });
  // Campaign's end cleared while at Negotiate: still no warning (past Campaign)
  await asTim(); r = await rpc('agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, ends_on: null }], p_target: null }); expect(!r.err, 'clear the end: ' + r.err);
  r = await rpc('agent_timeline_method', { p_timeline: tid, p: { action: 'set', method: 'deadline', finish_at: fourPm(day(20)), finish_basis: 'specified' } }); expect(!r.err, 'a specified deadline: ' + r.err);
  await asTim(); expect(!(await p.$('#tlFinPast')), 'Negotiate, Campaign with no end and a deadline ahead: no warning');
  // ── 2. a paused run brought forward: Tim moves the home into Campaign ──
  tid = await fresh();
  for (const [n, a] of [['agent_timeline_move', { p_timeline: tid, p_to: 4, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(-20), ends_on: day(20) }], p_target: null }],
    ['agent_timeline_method', { p_timeline: tid, p: { action: 'set', method: 'deadline', starts_on: day(-20), finish_at: fourPm(day(-3)), finish_basis: 'specified' } }],
    ['agent_timeline_method', { p_timeline: tid, p: { action: 'next', method: 'priced', pause_until: day(10) } }]]) { r = await rpc(n, a); expect(!r.err, n + ': ' + r.err); }
  d = await db(); expect(RUN(d).starts_on === day(10) && RUN(d).pause_until === day(10), 'paused: the next run waits ten days');
  await asTim(); await moveTo(5);
  d = await db();
  expect(RUN(d).starts_on === day(0) && RUN(d).pause_until === day(0), 'paused: the run starts today and its pause ends today: ' + JSON.stringify(RUN(d)));
  tm = await txt('#tlMethods'); out.paused = tm;
  await asSeller(); r = await rpc('vendor_timeline_read', { p_property: P1 });
  const pr = (r.data.methods || []).find(m => !m.ended_on);
  expect(pr && pr.method === 'priced' && pr.starts_on === day(0), 'paused: the seller reads the priced sale from today: ' + JSON.stringify(r.data.methods));

  // ── 3. at Campaign, Clear all steps ends the template's run that has run ──
  tid = await fresh();
  for (const [n, a] of [['agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }], ['agent_timeline_move', { p_timeline: tid, p_to: 5, p_reason: null, p_sign: null }],
    ['agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 5, starts_on: day(-10), ends_on: day(10) }], p_target: null }]]) { r = await rpc(n, a); expect(!r.err, n + ': ' + r.err); }
  d = await db(); expect(RUN(d).starts_on === day(-10) && RUN(d).segment === 'sale_deadline', 'ran: the deadline run started ten days ago');
  await asTim(); await tap('[data-tltpl]'); await p.click('#tlClear summary'); await tap('#tlClearGo'); await tap('#tlClearGo'); await wait(900);
  d = await db();
  const runs = (d.timeline_methods || []).filter(m => m.timeline_id === TL(d).id);
  expect(runs.length === 1 && runs[0].ended_on === day(0) && runs[0].ended_how === 'changed' && runs[0].starts_on === day(-10) && !runs[0].finish_at, 'ran: Clear all steps ends it today, method changed: ' + JSON.stringify(runs));
  tm = await txt('#tlMethods'); out.ran = tm;
  expect(/ended .+, method changed/.test(tm) && !/finish date not set yet/.test(tm), 'ran: Tim still sees it on the line, ended, with no "finish date not set yet": ' + tm);
  await asSeller(); r = await rpc('vendor_timeline_read', { p_property: P1 });
  expect((r.data.methods || []).length === 1 && r.data.methods[0].ended_on === day(0), 'ran: the seller still sees the first method as it ran');

  // ── 4. a jump from Capture to Conditions: no template run left "running" ──
  tid = await fresh();
  r = await rpc('agent_timeline_whole', { p_timeline: tid, p_key: 'residential' }); expect(!r.err, r.err);
  d = await db(); expect(RUN(d) && !RUN(d).starts_on, 'jump: an undated run before the jump');
  await asTim(); await moveTo(7);
  d = await db(); expect(TL(d).stage === 7 && OPEN(d).length === 0, 'jump over Campaign: the untouched run comes off: ' + JSON.stringify(OPEN(d)));
  await asSeller(); r = await rpc('vendor_timeline_read', { p_property: P1 });
  expect(!r.err && !(r.data.methods || []).length, 'jump: the seller reads no method');
  expect(!/Deadline for offers/.test(await txt('#tvPage')), 'jump: the seller\'s page shows no deadline');

  // ── 5. the no-end warning's words; a template named Signed schedule ──
  tid = await fresh();
  for (const [n, a] of [['agent_timeline_move', { p_timeline: tid, p_to: 5, p_reason: null, p_sign: null }],
    ['agent_timeline_method', { p_timeline: tid, p: { action: 'set', method: 'deadline', finish_at: fourPm(day(30)), finish_basis: 'specified' } }]]) { r = await rpc(n, a); expect(!r.err, n + ': ' + r.err); }
  await asTim(); const fp = await txt('#tlFinPast'); out.noEnd = fp;
  expect(/no end date yet\. Give Campaign an end date so the two line up\./.test(fp), 'no end: the warning says Give Campaign an end date: ' + fp);
  r = await rpc('agent_timeline_template_save', { p_key: null, p: { kind: 'segment', name: 'Signed schedule', steps: [{ stage: 5, title: 'RB step', day: 1 }] } });
  expect(!r.err && r.data.key && r.data.key !== 'signed_schedule', 'a template named Signed schedule takes another key: ' + (r.err || r.data.key));

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(async e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat(['crashed: ' + e.stack]) }), null, 1)); if (B) await B.close().catch(() => null); });
