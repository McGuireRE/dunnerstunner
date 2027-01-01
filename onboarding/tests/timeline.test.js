// 073: one timeline per property, Tim's side (job 2(a), Tim 22 December 2026; storyboard screens 1, 2, 3, 5, 7, 8, 9, 10). Against the
// mock database (its agent_timeline_* functions mirror migrations/073_property_timeline.sql
// and 075_timeline_preparation.sql: stage 4 is Preparation), invented homes and people only (RB homes
// in Rbvale, emails at example.com). Covers:
//   the card on the property file (the nine-part strip, the nine rows, Negotiate "when offers come", Conditions and Settle "set by the
//   offer", ghosts), the suggestion with Move and Not yet (Not yet hides it until a new sign), Home's Needs you line with Move, every
//   move written to property_events with from, to and direction, going back needs a reason; the timeline page: Plan from a date (sold,
//   worked backwards, the red target line, "start the listing by", the whole template's segments and steps), Start from the signed
//   schedule (the agreement unchanged), drag the middle to move (later bars follow), Undo, "Move this bar only", stretch an end, a
//   touch press and hold, days past their date, a tap opens the calendar and a step moves to another day there; the stage sheet:
//   Negotiate never takes a date, the six methods (a finish date only for the four ultimatum methods, specified, proposed or agreed),
//   the variation reminder, steps added, ticked and hidden, Tim's note; screen 7: no "What next" for a method not started yet (refused
//   in plain words), then no sale, the next method after a pause, the first kept as it ran, ended on its finish day; the Templates sheet: removing a segment takes only its own untouched steps, adding one back, clearing template
//   steps keeps Tim's own; the appraisal set-up shows the card; 390 px with no sideways scroll (sheets open too), light and dark.
// Pictures: /tmp/shots-timeline.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const SHOTS = '/tmp/shots-timeline'; fs.mkdirSync(SHOTS, { recursive: true });
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const P1 = '22222222-bbbb-4bbb-8bbb-0000000007a1', AV = '11111111-aaaa-4aaa-8aaa-0000000007a1', AG = '33333333-cccc-4ccc-8ccc-0000000007a1';
const TIM = 'agent-test@example.com', OWNER = 'rb-tl-owner@example.com';
const ADDR = 'RB 12 Timeline Street, Rbvale';
// the clock: Tuesday 22 December 2026, 2pm in New Zealand (01:00 UTC)
const T0 = Date.parse('2026-12-22T01:00:00.000Z'), at = min => new Date(T0 + min * 60e3);
const day = n => new Date(T0 + 13 * 36e5 + n * 864e5).toISOString().slice(0, 10);   // New Zealand's day, n days from today
const addDay = (iso, n) => new Date(Date.parse(iso + 'T12:00:00Z') + n * 864e5).toISOString().slice(0, 10);
const SEED = () => { const t = at(-30 * 1440).toISOString(), a = at(-10 * 1440).toISOString();
  return { properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: t, cycle_at: null, created_at: t, updated_at: t }],
    property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000007a1', property_id: P1, position: 1, legal_name: 'Robin Rbtimeline', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agent', role: 'owner', created_at: t }],
    agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [], property_events: [],
    appraisal_views: [{ id: AV, property_id: P1, title: 'RB timeline', address: ADDR, prepared_for: 'Robin', prepared_on: a.slice(0, 10), status: 'draft', created_by: TIM, created_at: a, updated_at: a,
      setup: { v: 1, suburb: 'Rbvale' }, kind: 'standard', private_notes: '', fields: { ranges: [{ key: 'A', option: 'Your home', low: 500000, high: 550000 }] }, sections: [{ type: 'para', text: 'RB thanks.' }] }],
    appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] }; };

let B = null;
(async () => {
  const b = B = await chromium.launch();
  const mk = async (scheme, wide) => {
    const ctx = await b.newContext(wide ? { viewport: { width: 1280, height: 900 }, colorScheme: scheme } : { viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(10000);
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
  const sheetShot = async n => { await wait(250); await p.screenshot({ path: path.join(SHOTS, n + '.png') }); };
  const TL = d => (d.property_timelines || []).find(t => t.property_id === P1 && !t.closed_at);
  const ST = (d, n) => (d.timeline_stages || []).find(s => s.timeline_id === TL(d).id && s.stage === n);
  const EV = d => (d.property_events || []).filter(e => e.kind === 'timeline_stage' && e.property_id === P1);
  const tap = async sel => { await p.click(sel); await wait(500); };

  // ── 1. the card on the property file: it started by itself at Appraise (an appraisal was started) ──
  await p.clock.setFixedTime(at(0)); await p.goto(PB); await as(TIM, SEED()); await p.goto(PB + 'properties/' + P1); await wait(1600);
  let d = await db();
  expect(TL(d) && TL(d).stage === 3, 'the file has one timeline, at Appraise: ' + JSON.stringify(TL(d) && TL(d).stage));
  expect(EV(d).length === 0, 'starting a timeline writes no event (the file stays removable)');
  const card = await txt('#tlCard'); out.card = card.slice(0, 260);
  expect(/Stage 3 of 9: Appraise/.test(card), 'the card says stage 3 of 9: ' + card.slice(0, 120));
  expect((await p.$$('#tlCard .tl-strip li')).length === 9 && (await p.$$('#tlCard .tl-strip li.now')).length === 1, 'the nine-part strip, one now');
  const rows = await p.$$eval('#tlCard .tl-rows li', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
  expect(rows.length === 9, 'nine rows: ' + rows.length);
  expect(/^Negotiate when offers come$/.test(rows[5] || ''), 'Negotiate has no date: ' + rows[5]);
  expect(/^Conditions set by the offer$/.test(rows[6] || '') && /^Settle set by the offer$/.test(rows[7] || ''), 'Conditions and Settle wait for the offer: ' + rows[6] + ' / ' + rows[7]);
  expect((await p.$$('#tlCard .tl-rows li.gh')).length === 5, 'Preparation, Campaign, Negotiate, Conditions and Settle are ghosts (no date yet)');
  expect(/Stage 3 of 9/.test(await txt('#pf-tl > summary')), 'the fold line carries the stage: ' + await txt('#pf-tl > summary'));
  expect(!(await side()), 'the property file with the card: no sideways scroll at 390 px');
  await p.evaluate(() => { const f = document.querySelector('#pf-tl'); if (f) f.open = true; }); await shot('#pf-tl', 'card_light');

  // ── 2. a sign: an agreement drafted belongs to the appraisal, so nothing is suggested; countersigned, the card suggests Preparation;
  // Not yet hides it until a new sign ──
  await put(`d.agreements.push({ id: '${AG}', ref: 'RB-TL1', property_id: '${P1}', address: '${ADDR}', status: 'draft', config: {}, answers: {}, created_at: '${at(-60).toISOString()}', updated_at: '${at(-60).toISOString()}' });`);
  await p.reload(); await wait(1600);
  expect((await txt('#tlCard')) && !(await p.$('#tlCard .tl-sug')), 'an agreement drafted at Appraise suggests nothing: ' + await txt('#tlCard .tl-sug'));
  await put(`const a = d.agreements.find(x => x.id === '${AG}'); a.status = 'countersigned'; a.countersigned_at = '${at(-30).toISOString()}';`); await p.reload(); await wait(1600);
  expect(/Move to Preparation\? Agency agreement countersigned/.test(await txt('#tlCard .tl-sug')), 'countersigned: the card suggests Preparation: ' + await txt('#tlCard .tl-sug'));
  await p.evaluate(() => { const f = document.querySelector('#pf-tl'); if (f) f.open = true; });
  await tap('#tlCard [data-tlsnooze]'); await wait(600);
  d = await db(); expect(TL(d).stage === 3 && /^countersigned:/.test(TL(d).snoozed || ''), 'Not yet: no move, the sign remembered: ' + TL(d).snoozed);
  expect(!(await p.$('#tlCard .tl-sug')), 'Not yet: the suggestion has gone from the card');
  await p.goto(PB); await wait(1800);
  expect(!/Move to Preparation\?/.test(await txt('#pNeeds')), 'Not yet: no Needs you line either');

  // ── 3. the timeline page: move to Preparation by hand; going back needs a reason ──
  await p.goto(PB + 'properties/' + P1 + '/timeline'); await wait(1600);
  expect(/Timeline/.test(await txt('#tlPage h1')) && (await txt('#tlPage .lede')) === ADDR, 'the timeline page opens at its own address');
  expect((await p.$$('#tlG .tlg-row:not(.tlg-axis)')).length === 9, 'the Gantt has nine rows');
  expect((await p.$$('#tlG .tlg-ghost')).length === 4 && (await p.$$('#tlG .tlg-dot.gh')).length === 1, 'ghosts: Preparation, Campaign, Conditions, Settle, and Negotiate a dashed dot');
  await p.selectOption('#tlTo', '4'); await tap('#tlMoveGo'); await wait(600);
  d = await db(); expect(TL(d).stage === 4, 'moved to Preparation: ' + TL(d).stage);
  let ev = EV(d); expect(ev.length === 1 && ev[0].detail.from === 3 && ev[0].detail.to === 4 && ev[0].detail.direction === 'forward' && ev[0].actor === TIM, 'the move is a property event: ' + JSON.stringify(ev[0]));
  expect(ST(d, 3).ends_on === day(0) && ST(d, 4).starts_on === day(0) && ST(d, 4).start_confirmed, 'Appraise ends today and Preparation starts today, confirmed');
  await p.selectOption('#tlTo', '2'); await tap('#tlMoveGo');
  expect(/Going back needs a reason/.test(await txt('#tlMove')), 'going back with no reason is refused: ' + await txt('#tlMove'));
  d = await db(); expect(TL(d).stage === 4 && EV(d).length === 1, 'still at Preparation, nothing written');
  expect(/Appraise to Preparation/.test(await txt('#tlHist')), 'the move shows under Moves');

  // ── 4. Plan from a date (screen 9): sold by a date 75 days away, Residential home ──
  const SOLD = day(75);
  await tap('[data-tlplan]');
  expect(await p.$('#tlSheet #tpDate'), 'the Plan sheet is open');
  await p.check('#tlSheet input[name="tpK"][value="sold"]'); await p.fill('#tpDate', SOLD); await p.selectOption('#tpTpl', 'residential'); await wait(300);
  const pw = await txt('#tpW'); out.planWords = pw;
  expect(/Start the listing by/.test(pw) || /spare/.test(pw), 'the plan says when to start and how much spare time: ' + pw);
  expect(await p.$('#tpPv .tlg-target'), 'the preview has the red target line');
  expect(!(await side()), 'the Plan sheet: no sideways scroll'); await sheetShot('plan_sheet_light');
  await tap('#tpGo'); await wait(800);
  d = await db();
  expect(TL(d).target_kind === 'sold' && TL(d).target_date === SOLD && TL(d).template_key === 'residential', 'the target and the template are saved: ' + JSON.stringify([TL(d).target_kind, TL(d).target_date, TL(d).template_key]));
  expect(ST(d, 7).ends_on === SOLD, 'sold: Conditions ends on their date: ' + ST(d, 7).ends_on);
  expect(ST(d, 6).starts_on == null && ST(d, 6).ends_on == null, 'Negotiate still has no date');
  expect(['nurture', 'sale_deadline', 'conditions', 'settlement'].every(k => TL(d).segments.includes(k)), 'the whole template put its four segments on: ' + TL(d).segments);
  const steps0 = (d.timeline_steps || []).filter(x => x.timeline_id === TL(d).id);
  expect(steps0.length > 20 && steps0.filter(x => x.stage === 4 && x.on_date).length === 2 && steps0.filter(x => x.stage === 5 && x.on_date).length === 7, 'its steps are on, the Preparation and campaign ones dated: ' + steps0.length);
  expect(steps0.filter(x => x.stage === 6).every(x => !x.on_date), 'no Negotiate step has a date');
  expect(await p.$('#tlG .tlg-target'), 'the red target line is on the Gantt');
  expect(/Sold \(unconditional\) by/.test(await txt('#tlTarget')), 'their date shows: ' + await txt('#tlTarget'));
  await shot('#tlGantt', 'gantt_planned_light');

  // ── 5. drag and stretch (screen 10) ──
  const box = async n => (await p.$(`#tlG .tlg-bar[data-tlg="${n}"]`)).boundingBox();
  const dayW = await p.evaluate(() => { const g = document.querySelector('#tlG .tlg'); return document.querySelector('#tlG .tlg-track').getBoundingClientRect().width / +g.dataset.days; });
  d = await db(); const c5 = Object.assign({}, ST(d, 5)), c7 = Object.assign({}, ST(d, 7)), c4 = Object.assign({}, ST(d, 4));
  const s5Before = (d.timeline_steps || []).filter(x => x.timeline_id === TL(d).id && x.stage === 5 && x.on_date).map(x => x.on_date).sort()[0];
  let bx = await box(5);
  await p.mouse.move(bx.x + bx.width / 2, bx.y + bx.height / 2); await p.mouse.down(); await p.mouse.move(bx.x + bx.width / 2 + dayW * 7.2, bx.y + bx.height / 2, { steps: 8 });
  expect(/Campaign:/.test(await txt('#tlG .tlg-tip')), 'the dates show while dragging: ' + await txt('#tlG .tlg-tip'));
  await p.mouse.up(); await wait(900);
  d = await db();
  const shift5 = Math.round((Date.parse(ST(d, 5).starts_on) - Date.parse(c5.starts_on)) / 864e5), shift7 = Math.round((Date.parse(ST(d, 7).starts_on) - Date.parse(c7.starts_on)) / 864e5);
  out.dragShift = [shift5, shift7];
  expect(shift5 === 7 && shift7 === 7, 'a move of Campaign by a week, and Conditions after it moved too: ' + [shift5, shift7]);
  expect(ST(d, 4).starts_on === c4.starts_on, 'Preparation (already reached) stayed');
  const s5After = (d.timeline_steps || []).filter(x => x.timeline_id === TL(d).id && x.stage === 5 && x.on_date).map(x => x.on_date).sort()[0];
  expect(Math.round((Date.parse(s5After) - Date.parse(s5Before)) / 864e5) === 7, 'the steps inside the bar moved with it: ' + s5Before + ' to ' + s5After);
  const ov = await txt('#tlOver'); out.over = ov;
  expect(/days? past their date/.test(ov), 'past their date shows: ' + ov);
  // Undo
  await tap('#tlUndo'); await wait(700); d = await db();
  expect(ST(d, 5).starts_on === c5.starts_on && ST(d, 7).starts_on === c7.starts_on, 'Undo puts both back');
  expect(!(await txt('#tlOver')), 'back within their date: no warning');
  // Move this bar only: stretch Campaign's end by 5 days, Conditions stays
  await p.check('input[name="tlFollow"][value="0"]');
  // the message from Undo is still up: with it right over the bar, the bar still takes the drag (the page's height decides where it falls, so it is put there)
  const under = await p.evaluate(() => { const t = document.querySelector('#toast'), b = document.querySelector('#tlG .tlg-bar[data-tlg="5"]'), mid = r => r.top + r.height / 2; if (t.hidden) return 'no message up';
    window.scrollBy(0, mid(b.getBoundingClientRect()) - mid(t.getBoundingClientRect())); const q = b.getBoundingClientRect(), r = t.getBoundingClientRect(), x = q.right - 4; return x > r.left && x < r.right && mid(q) > r.top && mid(q) < r.bottom ? '' : JSON.stringify([q, r]); });
  expect(under === '', 'Undo\'s message is over the bar: ' + under);
  bx = await box(5);
  await p.mouse.move(bx.x + bx.width - 4, bx.y + bx.height / 2); await p.mouse.down(); await p.mouse.move(bx.x + bx.width - 4 + dayW * 5.2, bx.y + bx.height / 2, { steps: 6 }); await p.mouse.up(); await wait(900);
  d = await db();
  expect(ST(d, 5).starts_on === c5.starts_on && Math.round((Date.parse(ST(d, 5).ends_on) - Date.parse(c5.ends_on)) / 864e5) === 5, 'the end stretched by 5 days, the start kept: ' + ST(d, 5).ends_on);
  expect(ST(d, 7).starts_on === c7.starts_on, 'Move this bar only: Conditions stayed');
  const SD = (dd, title) => ((dd.timeline_steps || []).find(x => x.timeline_id === TL(dd).id && x.title === title) || {}).on_date;
  expect(SD(d, 'Deadline closes') === ST(d, 5).ends_on && SD(d, 'Every buyer who came through followed up for an offer') === addDay(ST(d, 5).ends_on, -3), 'the end-counted steps went with the stretched end: ' + SD(d, 'Deadline closes'));
  expect(SD(d, 'Goes live online') === ST(d, 5).starts_on, 'the start-counted steps stayed with the start');
  expect(await p.isChecked('input[name="tlFollow"][value="0"]'), 'the choice stays after the redraw');
  await tap('#tlUndo'); await wait(600);
  d = await db(); expect(SD(d, 'Deadline closes') === c5.ends_on, 'Undo puts deadline closes back on the old end');
  await p.check('input[name="tlFollow"][value="1"]');
  // touch: a quick swipe does nothing; press and hold, then drag, moves it
  const touchDrag = async (n, dx, hold) => { const r = await box(n); const x = r.x + r.width / 2, y = r.y + r.height / 2;
    await p.evaluate(async ([n2, x0, y0, dx2, h]) => { const el = document.querySelector(`#tlG .tlg-bar[data-tlg="${n2}"]`); const ev = (t, x1) => el.dispatchEvent(new PointerEvent(t, { bubbles: true, cancelable: true, pointerId: 7, pointerType: 'touch', isPrimary: true, clientX: x1, clientY: y0, button: 0 }));
      ev('pointerdown', x0); await new Promise(r2 => setTimeout(r2, h ? 450 : 60)); for (let i = 1; i <= 6; i++) { ev('pointermove', x0 + dx2 * i / 6); await new Promise(r2 => setTimeout(r2, 20)); } ev('pointerup', x0 + dx2); }, [n, x, y, dx, hold]); await wait(900); };
  d = await db(); const t5 = ST(d, 5).starts_on;
  await touchDrag(5, dayW * 12, false); d = await db();
  expect(ST(d, 5).starts_on === t5 && !(await p.$('#tlSheet')), 'touch: a quick swipe without a hold moves nothing and opens nothing (the page scrolls)');
  await touchDrag(5, dayW * 3.2, true); d = await db();
  expect(Math.round((Date.parse(ST(d, 5).starts_on) - Date.parse(t5)) / 864e5) === 3, 'touch: press and hold, then drag, moves it 3 days: ' + ST(d, 5).starts_on);
  await tap('#tlUndo'); await wait(600);

  // ── 6. a tap opens the stage as a calendar (screen 8); a step moves to another day there ──
  bx = await box(5); await p.mouse.click(bx.x + bx.width / 2, bx.y + bx.height / 2); await wait(700);
  expect(await p.$('#tlSheet .tl-cal'), 'a tap opens the calendar');
  expect(/Campaign: calendar/.test(await txt('#tlSheetH')), 'the calendar names the stage');
  const chip = await p.$('#tlSheet .tl-cday [data-calstep]'); const sid = chip && await chip.getAttribute('data-calstep');
  expect(sid, 'the campaign steps sit on their days');
  expect(!(await side()), 'the calendar: no sideways scroll at 390 px'); await sheetShot('calendar_light');
  d = await db(); const was = (d.timeline_steps.find(x => x.id === sid) || {}).on_date;
  await chip.click(); await wait(400);
  const target = await p.$$eval('#tlSheet .tl-cday:not(.out) [data-calday]', (l, w) => l.map(x => x.dataset.calday).filter(x => x !== w)[3], was);
  await p.click(`#tlSheet [data-calday="${target}"]`); await wait(800);
  d = await db(); expect((d.timeline_steps.find(x => x.id === sid) || {}).on_date === target, 'the step moved to the day tapped: ' + was + ' to ' + target);
  expect((d.timeline_steps.find(x => x.id === sid) || {}).edited === true, 'a moved step is marked as changed (it stays if the segment comes off)');
  await tap('#tlSheet [data-tlclose]');

  // ── 7. Start from the signed schedule (rule 13): countersigned with a Schedule 7; the file marked live, Needs you's Move takes it to Campaign;
  // an entry dated before the campaign starts is a Preparation step (075) ──
  const sched = { phases: [{ title: 'Prepare', start: day(10), items: [] }, { title: 'Pre-market', start: day(14), items: [] }, { title: 'Campaign', start: day(17), items: [] }, { title: 'Deadline', start: day(37), items: [] }],
    events: [{ date: day(14), time: '10am', title: 'RB photography' }, { date: day(17), time: '', title: 'RB goes live online' }, { date: day(20), time: '11am', title: 'RB first open home' }, { date: day(37), time: '4pm', title: 'RB deadline closes' }] };
  await put(`const a = d.agreements.find(x => x.id === '${AG}'); a.status = 'countersigned'; a.countersigned_at = '${at(-30).toISOString()}'; a.config = { method: 'Deadline sale', schedule: ${JSON.stringify(sched)} }; const h = d.properties.find(x => x.id === '${P1}'); h.stage = 'live'; h.stage_at = '${at(-20).toISOString()}';`);
  const agBefore = JSON.stringify((await db()).agreements.find(x => x.id === AG));
  await p.goto(PB); await wait(1800);
  const needs = await p.$$eval('#pNeeds li', l => l.map(x => x.textContent.replace(/\s+/g, ' ').trim()));
  const nl = needs.find(x => /Move to Campaign\?/.test(x)); out.needsLine = nl;
  expect(nl && nl.includes(ADDR) && /On the market since 22 Dec/.test(nl), 'Needs you: one line for the home, Move to Campaign?: ' + JSON.stringify(needs.slice(0, 4)));
  expect(needs.filter(x => x.includes(ADDR) && /Move to/.test(x)).length === 1, 'one line per home');
  await shot('#pNeeds', 'needs_move_light');
  const mvBtn = await p.$$('#pNeeds [data-needact]'); let clicked = false;
  for (const bb of mvBtn) { const li = await bb.evaluate(e => e.closest('li').textContent); if (/Move to Campaign/.test(li) && (await bb.textContent()) === 'Move') { await bb.click(); clicked = true; break; } }
  expect(clicked, 'Needs you has Move'); await wait(1200);
  d = await db(); expect(TL(d).stage === 5, 'Move from Needs you: at Campaign: ' + TL(d).stage);
  ev = EV(d); expect(ev.length === 2 && ev[1].detail.to === 5 && /^live:/.test(ev[1].detail.sign || ''), 'the move and its sign are recorded: ' + JSON.stringify(ev[1] && ev[1].detail));
  expect(!(await p.$$eval('#pNeeds li', l => l.some(x => /Move to Campaign/.test(x.textContent)))), 'the line has gone');
  await p.goto(PB + 'properties/' + P1 + '/timeline'); await wait(1500);
  expect(/Start from the signed schedule\?/.test(await txt('.tl-sched')), 'the timeline offers the signed schedule');
  await tap('[data-tlsched]'); await wait(600);
  d = await db();
  expect(ST(d, 5).starts_on === day(17) && ST(d, 5).ends_on === day(37) && ST(d, 5).start_confirmed, 'Campaign takes the schedule\'s dates: ' + ST(d, 5).starts_on + ' to ' + ST(d, 5).ends_on);
  expect(TL(d).segments.includes('signed_schedule') && d.timeline_steps.filter(x => x.timeline_id === TL(d).id && x.segment === 'signed_schedule').map(x => x.title + ':' + x.stage).join() === 'RB photography:4,RB goes live online:5,RB first open home:5,RB deadline closes:5', 'its four dated events are steps, the one before the campaign in Preparation');
  const run = (d.timeline_methods || []).find(m => m.timeline_id === TL(d).id && !m.ended_on);
  expect(run && run.method === 'deadline' && run.finish_basis === 'agreed' && run.finish_at === '2027-01-28T03:00:00.000Z', 'the method: deadline, agreed, 4pm on the last day: ' + JSON.stringify(run));
  expect(JSON.stringify(d.agreements.find(x => x.id === AG)) === agBefore, 'the signed agreement (its Schedule 7) is unchanged');
  expect(!(await p.$('.tl-sched')), 'the offer has gone once copied');

  // ── 8. the stage sheet (screen 2) ──
  await tap('#tlStages [data-tlstage="6"]');
  expect(!(await p.$('#tlSheet #tsS')) && /never has a date/.test(await txt('#tlSheet')), 'Negotiate: no date fields, and says why');
  await tap('#tlSheet [data-tlclose]');
  await tap('#tlStages [data-tlstage="5"]');
  expect((await p.$$('#tlSheet input[name="tlM"]')).length === 6, 'six method chips');
  expect(/still needs a variation/.test(await txt('#tlSheet .tl-mform')), 'a signed agreement: the variation reminder');
  await p.check('#tlSheet input[name="tlM"][value="auction"]'); await wait(200);
  expect(!(await p.$eval('#tlFin', e => e.hidden)) && (await txt('#tlFinW')) === 'Auction', 'Auction has a finish date (labelled Auction)');
  await p.check('#tlSheet input[name="tlM"][value="priced"]'); await wait(200);
  expect(await p.$eval('#tlFin', e => e.hidden) && !(await p.$eval('#tlNoFin', e => e.hidden)), 'Priced: no finish date');
  await p.check('#tlSheet input[name="tlM"][value="negotiation"]'); await wait(200);
  expect(await p.$eval('#tlFin', e => e.hidden), 'By negotiation: no finish date');
  for (const k of ['tender', 'timed', 'deadline']) { await p.check(`#tlSheet input[name="tlM"][value="${k}"]`); await wait(100); expect(!(await p.$eval('#tlFin', e => e.hidden)), k + ' has a finish date'); }
  await p.fill('#tlFinD', day(40)); await p.fill('#tlFinT', '16:00'); await p.check('#tlSheet input[name="tlFB"][value="specified"]');
  await tap('#tlMSave'); await wait(700);
  d = await db(); const r1 = d.timeline_methods.find(m => m.timeline_id === TL(d).id && !m.ended_on);
  expect(r1.method === 'deadline' && r1.finish_basis === 'specified' && r1.finish_at === new Date(Date.parse(day(40) + 'T03:00:00Z')).toISOString(), 'the finish: 4pm New Zealand time, specified: ' + JSON.stringify(r1));
  expect(await p.$('#tlSheet .tl-mform'), 'the sheet stays open after saving');
  // a step of his own, ticked and hidden; a note
  await p.click('#tlSheet #tsAdd summary'); await p.fill('#tsAddT', 'RB call the sellers after the first open'); await p.fill('#tsAddD', day(21)); await p.check('#tsAddX'); await tap('#tsAddGo'); await wait(600);
  d = await db(); const own = d.timeline_steps.find(x => x.title === 'RB call the sellers after the first open');
  expect(own && own.stage === 5 && own.on_date === day(21) && own.hidden && !own.segment, 'his own step, dated and hidden: ' + JSON.stringify(own));
  await p.click(`#tlSheet [data-sttick="${own.id}"]`); await wait(700);
  d = await db(); expect(d.timeline_steps.find(x => x.id === own.id).done_at, 'ticked');
  await p.fill('#tsNote', 'RB private note for Tim only'); await tap('#tsSave'); await wait(600);
  d = await db(); expect(ST(d, 5).note === 'RB private note for Tim only', 'the note is saved');
  expect(!(await side()), 'the stage sheet: no sideways scroll at 390 px'); await sheetShot('stage_sheet_light');
  await tap('#tlSheet [data-tlclose]');

  // ── 9. screen 7: no sale by the finish date; Auction after a pause. A method that hasn't started yet can't be ended: no "What next"
  // until it has, and the database refuses it in plain words ──
  expect(!(await p.$('[data-tlnext]')), 'the deadline starts later: no "No sale? What next" yet');
  d = await db(); const rn = await rpc('agent_timeline_method', { p_timeline: TL(d).id, p: { action: 'next', method: 'priced' } });
  expect(rn.err === "This method hasn't started yet, so it can't end. Change the method instead", 'ending a method not started yet is refused plainly: ' + rn.err);
  // 41 days on, after the deadline: it ended on its finish day
  await p.clock.setFixedTime(at(41 * 1440)); await p.reload(); await wait(1500);
  await tap('[data-tlnext]');
  expect(/No sale: what next/.test(await txt('#tlSheetH')), 'the What next sheet');
  await p.check('#tlSheet input[name="tlM"][value="auction"]'); await p.fill('#tlFinD', day(60)); await p.fill('#tlFinT', '11:00');
  await p.check('#tlPause'); await p.fill('#tlPauseD', day(45)); await tap('#tlMSave'); await wait(700);
  d = await db(); const runs = d.timeline_methods.filter(m => m.timeline_id === TL(d).id).sort((a, b) => a.position - b.position);
  expect(runs.length === 2 && runs[0].method === 'deadline' && runs[0].ended_how === 'no_sale' && runs[0].ended_on, 'the first method kept as it ran, ended with no sale: ' + JSON.stringify(runs[0]));
  expect(runs[1].method === 'auction' && runs[1].pause_until === day(45) && runs[1].starts_on === day(45) && !runs[1].ended_on, 'the auction after a pause: ' + JSON.stringify(runs[1]));
  const ml = await txt('#tlMethods'); out.methods = ml;
  expect(/Deadline/.test(ml) && /with no sale/.test(ml) && /Auction/.test(ml) && /paused until/.test(ml), 'both methods show on the line: ' + ml);
  expect(runs[0].ended_on === day(40), 'the deadline ended on its finish day: ' + runs[0].ended_on);
  await p.clock.setFixedTime(at(0));

  // ── 10. the Templates sheet (screen 3) ──
  d = await db(); const nurt = d.timeline_steps.filter(x => x.timeline_id === TL(d).id && x.segment === 'nurture');
  await rpc('agent_timeline_step', { p_timeline: TL(d).id, p: { action: 'tick', id: nurt[0].id, done: true } });
  await p.goto(PB + 'properties/' + P1 + '/timeline/templates'); await wait(1500);
  expect(/Templates/.test(await txt('#tlSheetH')), 'the Templates sheet opens from its address');
  expect((await p.$$('#tlSheet [data-tlapply]')).length === 3, 'three whole-home templates');
  const segOff = await p.$('#tlSheet [data-segoff="nurture"]'); await segOff.click(); await wait(200); await segOff.click(); await wait(900);
  d = await db(); const left = d.timeline_steps.filter(x => x.timeline_id === TL(d).id && x.segment === 'nurture');
  expect(left.length === 1 && left[0].id === nurt[0].id, 'Nurture off: only its ticked step stays: ' + left.length + ' of ' + nurt.length);
  expect(!TL(d).segments.includes('nurture'), 'Nurture is off the home');
  await p.selectOption('#tlSegAdd', 'nurture'); await tap('#tlSegGo'); await wait(700);
  // 098: the ticked step that stayed is not put in a second time beside itself (this line used to expect one more, the doubled step)
  d = await db(); const nb = d.timeline_steps.filter(x => x.timeline_id === TL(d).id && x.segment === 'nurture');
  expect(TL(d).segments.includes('nurture') && nb.length === nurt.length, 'Nurture back on, with its steps, none doubled: ' + nb.length + ' of ' + nurt.length);
  expect(nb.filter(x => x.title === nurt[0].title && x.tpl_day === nurt[0].tpl_day).length === 1 && nb.some(x => x.id === nurt[0].id && x.done_at), 'the ticked step is the same one, still ticked');
  await p.click('#tlSheet #tlClear summary'); await tap('#tlClearGo'); await tap('#tlClearGo'); await wait(700);
  d = await db(); const kept = d.timeline_steps.filter(x => x.timeline_id === TL(d).id);
  expect(kept.some(x => x.id === own.id) && kept.some(x => x.id === sid) && kept.some(x => x.id === nurt[0].id), 'Clear: his own, the moved and the ticked steps stay');
  expect(kept.every(x => !x.segment || x.done_at || x.edited), 'Clear: no untouched template step is left: ' + kept.length);
  expect(!(await side()), 'the Templates sheet: no sideways scroll'); await sheetShot('templates_sheet_light');
  await tap('#tlSheet [data-tlclose]');

  // ── 11. going back, with a reason ──
  await p.selectOption('#tlTo', '4'); await p.fill('#tlWhy', 'RB the sellers paused the campaign'); await tap('#tlMoveGo'); await wait(600);
  d = await db(); ev = EV(d);
  expect(TL(d).stage === 4 && ev.length === 3 && ev[2].detail.direction === 'back' && ev[2].detail.reason === 'RB the sellers paused the campaign', 'back to Preparation, with its reason: ' + JSON.stringify(ev[2] && ev[2].detail));
  expect(!ST(d, 5).start_confirmed, 'going back makes the later dates estimates again');
  expect(!(await p.$('.tl-sug')), 'the forward sign is snoozed after going back');

  // ── 12. the appraisal set-up shows the card ──
  await p.goto(PB + 'appraisals/' + AV + '/setup'); await wait(1800);
  expect(/Stage 4 of 9: Preparation/.test(await txt('#apsPage #tlCard')), 'the appraisal set-up has the card: ' + (await txt('#apsPage #tlCard')).slice(0, 80));
  expect(!(await side()), 'the appraisal set-up with the card: no sideways scroll');

  // ── 13. dark mode, the page and a sheet ──
  const snap = await p.evaluate(() => ({ db: localStorage.getItem('mockdb'), s: localStorage.getItem('mocksession'), a: localStorage.getItem('mockAgents') }));
  await ctx.close(); ({ ctx, p } = await mk('dark'));
  await p.clock.setFixedTime(at(60)); await p.goto(PB); await p.evaluate(x => { localStorage.setItem('mockdb', x.db); localStorage.setItem('mocksession', x.s); localStorage.setItem('mockAgents', x.a); }, snap);
  await p.goto(PB + 'properties/' + P1 + '/timeline'); await wait(1600);
  expect(!(await side()), 'the timeline page (dark): no sideways scroll');
  await p.screenshot({ path: path.join(SHOTS, 'page_dark.png'), fullPage: true });
  const ink = await p.evaluate(() => { const b2 = document.querySelector('#tlG .tlg-bar.sb'); const bg = getComputedStyle(document.body).backgroundColor; return b2 ? { bar: getComputedStyle(b2).backgroundColor, bg } : null; });
  expect(ink && ink.bar !== ink.bg, 'dark: the bars stand out from the page: ' + JSON.stringify(ink));
  await tap('#tlStages [data-tlstage="5"]'); expect(!(await side()), 'the stage sheet (dark): no sideways scroll'); await sheetShot('stage_sheet_dark');
  await ctx.close();
  // ── 14. the wide layout (1280 px): the page uses the whole frame, two columns ──
  ({ ctx, p } = await mk('light', true));
  await p.clock.setFixedTime(at(60)); await p.goto(PB); await p.evaluate(x => { localStorage.setItem('mockdb', x.db); localStorage.setItem('mocksession', x.s); localStorage.setItem('mockAgents', x.a); }, snap);
  await p.goto(PB + 'properties/' + P1 + '/timeline'); await wait(1600);
  const wide = await p.evaluate(() => { const m = document.querySelector('main'), t = document.querySelector('#tlPage .tl-two'); return { main: m.getBoundingClientRect().width, cols: getComputedStyle(t).gridTemplateColumns.split(' ').length }; });
  out.wide = wide;
  expect(wide.main > 1000 && wide.cols === 2, 'wide: the whole frame and two columns: ' + JSON.stringify(wide));
  await p.screenshot({ path: path.join(SHOTS, 'page_wide.png') });

  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(async e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat(['crashed: ' + e.stack]) }), null, 1)); if (B) await B.close().catch(() => null); });
