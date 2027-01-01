// The timeline, second pass (075, onboarding/TIMELINE-2-PLAN.md): the database's new rules as the page will call them, against the mock
// (which mirrors migrations/075_timeline_preparation.sql; the real thing is proved in tests/timeline2-rollback.sql). Invented homes and
// people only. Covers: what suggests Appraise, Preparation and Campaign; the templates' Preparation steps, counted back from its end; Show
// the campaign (agent_timeline_show) giving Tim exactly what the seller reads, and refused to anyone else; several steps off at once, all
// or nothing, and put back exactly; "Offer fell over" (the move and its reason, the dates, the kept steps, the segments, the file), what
// Tim and the seller read then, and a second offer showing only its own dates. The screens for these have their own tests.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const OB = 'https://packages.dunnerstunner.co.nz/onboarding/';
const errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const P1 = '22222222-bbbb-4bbb-8bbb-0000000007c1', AG = '33333333-cccc-4ccc-8ccc-0000000007c1', TIM = 'agent-test@example.com', OWNER = 'rb-tl2-owner@example.com', ADDR = 'RB 40 Second Street, Rbvale';
const T0 = Date.parse('2026-12-22T01:00:00.000Z'), at = min => new Date(T0 + min * 60e3).toISOString();   // 2pm on Tuesday 22 December in New Zealand
const day = n => new Date(T0 + 13 * 36e5 + n * 864e5).toISOString().slice(0, 10);
const SEED = () => ({ properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: at(-9e4), cycle_at: null, created_at: at(-9e4), updated_at: at(-9e4) }],
  property_people: [{ id: '44444444-dddd-4ddd-8ddd-0000000007c1', property_id: P1, position: 1, legal_name: 'Robin Rbsecond', pref_name: 'Robin', email: OWNER, phone: '', user_id: null, source: 'agent', role: 'owner', created_at: at(-9e4) }],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_events: [], property_offers: [], offer_agreements: [], leads: [], appraisal_views: [], first_visits: [], property_documents: [] });
let B = null;
(async () => {
  const b = B = await chromium.launch(); const ctx = await b.newContext({ viewport: { width: 390, height: 844 } }); ctx.setDefaultTimeout(10000);
  await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
  await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
  await ctx.route('https://packages.dunnerstunner.co.nz/**', r => r.fulfill({ contentType: 'text/html', body: html }));
  await ctx.route('https://packages.dunnerstunner.co.nz/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: fs.readFileSync(path.join(__dirname, '..', '..', 'catalogue.js'), 'utf8') }));
  const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); await p.clock.setFixedTime(new Date(T0));
  await p.goto(OB);
  const as = async (email, seed) => { await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim]));
    if (em) localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-' + em.split('@')[0], email: em } })); else localStorage.removeItem('mocksession'); }, [seed || null, email, TIM]); await p.reload(); await p.waitForTimeout(500); };
  const raw = (n, a) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, err: r.error ? r.error.message : null }; }, [n, a]);
  const rpc = async (n, a) => { const r = await raw(n, a); expect(!r.err, n + ': ' + r.err); return r.data; };
  const no = async (n, a, words, m) => { const r = await raw(n, a); expect(r.err && r.err.includes(words), m + ': ' + (r.err || 'was allowed')); };
  const put = async src => { await p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, src); await p.reload(); await p.waitForTimeout(400); };
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const get = () => rpc('agent_timeline_get', { p_property: P1 }); const T = async () => (await get()).timeline.id;
  const step = (g, title) => g.steps.find(x => x.title === title) || {}; const st = (v, n) => v.stages.find(s => +s.stage === n) || {};
  const move = async (to, why) => rpc('agent_timeline_move', { p_timeline: await T(), p_to: to, p_reason: why || null, p_sign: null });
  const asked = async () => { const v = await rpc('agent_timeline_show', { p_property: P1 }); await as(OWNER); const w = await rpc('vendor_timeline_read', { p_property: P1 }); expect(JSON.stringify(v) === JSON.stringify(w), 'Tim and the seller read the same'); await as(TIM); return w; };

  // ── 1. the signs ──
  await as(TIM, SEED()); let g = await get(); expect(g.timeline.stage === 1 && !g.suggestion, 'starts at Capture with nothing to suggest');
  await put(`d.prelistings.push({ id: '55555555-eeee-4eee-8eee-0000000007c1', property_id: '${P1}', address: '${ADDR}', contact_email: '${OWNER}', status: 'appraisal', created_at: '${at(-3000)}' });`);
  g = await get(); expect(g.suggestion.to === 3 && /^Questions before we meet started/.test(g.suggestion.words), 'questions before we meet: Appraise: ' + JSON.stringify(g.suggestion));
  await rpc('agent_timeline_snooze', { p_timeline: g.timeline.id, p_sign: g.suggestion.sign }); expect(!(await get()).suggestion, 'Not yet hides it');
  await put(`d.agreements.push({ id: '${AG}', ref: 'RB-TL2', property_id: '${P1}', address: '${ADDR}', status: 'draft', config: {}, answers: {}, created_at: '${at(-2000)}', updated_at: '${at(-2000)}' });`);
  g = await get(); expect(g.suggestion && g.suggestion.to === 3 && /^Agency agreement drafted/.test(g.suggestion.words), 'a drafted agreement is a new sign, for Appraise: ' + JSON.stringify(g.suggestion));
  await move(3); expect(!(await get()).suggestion, 'at Appraise a draft suggests nothing more');
  await put(`const a = d.agreements[0]; a.status = 'countersigned'; a.countersigned_at = '${at(-60)}'; d.properties[0].stage = 'signed'; d.properties[0].stage_at = '${at(-60)}';`);
  g = await get(); expect(g.suggestion.to === 4 && /^Agency agreement countersigned/.test(g.suggestion.words), 'countersigned: Preparation: ' + JSON.stringify(g.suggestion));
  await move(4); await put(`d.properties[0].stage = 'live'; d.properties[0].stage_at = '${at(-30)}';`);
  g = await get(); expect(g.suggestion.to === 5 && g.suggestion.words === 'On the market since 22 Dec', 'marked live: Campaign: ' + JSON.stringify(g.suggestion));

  // ── 2. a template's Preparation steps, and Show the campaign ──
  await rpc('agent_timeline_whole', { p_timeline: await T(), p_key: 'residential' });
  await rpc('agent_timeline_dates', { p_timeline: await T(), p_stages: [{ stage: 4, starts_on: day(0), ends_on: day(20) }, { stage: 5, starts_on: day(20), ends_on: day(40) }] });
  g = await get(); expect(step(g, 'Photos and media').stage === 4 && step(g, 'Photos and media').on_date === day(15) && step(g, 'Goes live online').on_date === day(20), 'photos are a Preparation step, five days before the campaign starts');
  const own = await rpc('agent_timeline_step', { p_timeline: await T(), p: { action: 'add', stage: 4, title: 'RB own, hidden', on_date: day(3), hidden: true } });
  await rpc('agent_timeline_stage_set', { p_timeline: await T(), p_stage: 4, p: { note: 'RB private' } });
  let v = await asked(); expect(st(v, 4).steps.length === 2 && !/RB own|RB private|Nurture|suggestion|comments/.test(JSON.stringify(v)) && v.stages.every(s => s.stage >= 3 && s.stage <= 8), 'Show the campaign holds nothing private');
  await as(OWNER); await no('agent_timeline_show', { p_property: P1 }, 'Agent only', 'Show the campaign, asked for by a seller'); await no('agent_timeline_steps_remove', { p_timeline: g.timeline.id, p_ids: [own.id] }, 'Agent only', 'removing steps, by a seller');
  await no('agent_timeline_offer_fell', { p_timeline: g.timeline.id, p_to: 5 }, 'Agent only', 'an offer fell over, by a seller'); await no('agent_timeline_offer_fell_undo', { p_timeline: g.timeline.id }, 'Agent only', 'undoing it, by a seller'); await as(null); await no('agent_timeline_show', { p_property: P1 }, 'Agent only', 'Show the campaign, signed out'); await as(TIM);

  // ── 3. several steps off at once, and back ──
  const tid = await T(); await rpc('agent_timeline_step', { p_timeline: tid, p: { action: 'tick', id: step(g, 'First open home').id, done: true } });
  const before = await get(); const ids = [own.id, step(g, 'First open home').id, step(g, 'Photos and media').id];
  await no('agent_timeline_steps_remove', { p_timeline: tid, p_ids: [own.id, '99999999-9999-4999-8999-999999999999'] }, 'nothing was removed', 'a step that isn\'t there'); await no('agent_timeline_steps_remove', { p_timeline: tid, p_ids: [] }, 'Choose the steps', 'none chosen');
  await no('agent_timeline_steps_restore', { p_timeline: tid }, 'no removed steps', 'putting back nothing');
  g = await get(); expect(JSON.stringify(g.steps) === JSON.stringify(before.steps) && g.removed === null, 'a refusal leaves every step');
  let r = await rpc('agent_timeline_steps_remove', { p_timeline: tid, p_ids: ids }); g = await get();
  expect(r.removed === 3 && g.steps.length === before.steps.length - 3 && g.removed.steps === 3 && g.removed.why === 'removed' && !('removed_batch' in g.timeline), 'three off, and Tim is told three can go back: ' + JSON.stringify(g.removed));
  r = await rpc('agent_timeline_steps_restore', { p_timeline: tid }); g = await get(); const by = l => JSON.stringify(l.slice().sort((a, b) => a.id < b.id ? -1 : 1));
  expect(r.restored === 3 && by(g.steps) === by(before.steps) && g.removed === null, 'put back exactly');

  // ── 4. "Offer fell over" ──
  await no('agent_timeline_offer_fell', { p_timeline: tid, p_to: 5 }, 'once the home is at Conditions or Settle', 'before Conditions');
  const offer = (n, min, settle) => put(`d.property_offers.push({ id: '77777777-ffff-4fff-8fff-0000000007c${n}', property_id: '${P1}', status: 'accepted', created_at: '${at(min)}' }); d.offer_agreements.push({ id: '88888888-ffff-4fff-8fff-0000000007c${n}', property_id: '${P1}', offer_id: '77777777-ffff-4fff-8fff-0000000007c${n}', accepted_at: '${at(min)}', agreement_date: '${day(0)}', terms: { settlement: '${settle}' } });`);
  await offer(1, -20, day(50)); await put(`d.properties[0].stage = 'under_offer'; d.properties[0].stage_at = '${at(-20)}';`); await move(7);
  await rpc('agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 7, starts_on: day(0), ends_on: day(14) }, { stage: 8, starts_on: day(14), ends_on: day(50) }] });
  g = await get(); const keep = step(g, 'Agreement sent to both lawyers'), keep2 = step(g, "The buyers' building inspection"); await rpc('agent_timeline_step', { p_timeline: tid, p: { action: 'tick', id: keep.id, done: true } });
  expect(g.accepted && g.accepted.settlement === day(50), 'the accepted offer is on Tim\'s page'); v = await asked(); expect(v.offer_accepted && st(v, 8).ends_on === day(50), 'and the seller reads its dates');
  const off = g.steps.filter(x => x.stage >= 7 && x.stage <= 8 && x.id !== keep.id && x.id !== keep2.id).map(x => x.id);
  await no('agent_timeline_offer_fell', { p_timeline: tid, p_to: 5, p_remove: [own.id] }, 'nothing was changed', 'a Preparation step among them'); await no('agent_timeline_offer_fell', { p_timeline: tid, p_to: 4, p_remove: off }, 'Choose Campaign or Negotiate', 'back to Preparation');
  // a mistaken tap, put back exactly: with the steps off, and with none (an earlier batch of Tim's own then stays the one to put back)
  await no('agent_timeline_offer_fell_undo', { p_timeline: tid }, 'no "Offer fell over" to undo', 'undoing one that never was');
  await rpc('agent_timeline_steps_remove', { p_timeline: tid, p_ids: [own.id] }); await p.clock.setFixedTime(new Date(T0 + 20e3));
  const whole = async () => { const x = await get(); delete x.timeline.updated_at; [x.stages, x.steps].forEach(l => l.forEach(o => { delete o.updated_at; delete o.old_offer; delete o._old_day; })); return JSON.stringify(x, (k, v) => v && typeof v === 'object' && !Array.isArray(v) ? Object.fromEntries(Object.entries(v).sort((a, b) => a[0] < b[0] ? -1 : 1)) : v); };
  for (const ids2 of [off, []]) {
    const w0 = await whole(), v0 = JSON.stringify(await asked()), n0 = (await db()).property_events.length;
    await rpc('agent_timeline_offer_fell', { p_timeline: tid, p_to: ids2.length ? 5 : 6, p_remove: ids2, p_words: 'mis-tap' }); let y = await get();
    expect(y.fell && y.fell.clean && y.fell.from === 7 && y.removed.steps === (ids2.length || 1) && y.removed.why === (ids2.length ? 'offer_fell' : 'removed'), 'it can be undone, and an earlier batch is not touched: ' + JSON.stringify([y.fell, y.removed]));
    expect(JSON.stringify(await asked()) !== v0, 'the seller\'s page follows the fall'); r = await rpc('agent_timeline_offer_fell_undo', { p_timeline: tid });
    expect(r.stage === 7 && await whole() === w0 && JSON.stringify(await asked()) === v0, 'it didn\'t fall over: Tim\'s page and the seller\'s are exactly as they were');
    const ev2 = (await db()).property_events; expect(ev2.length === n0 + 2 && /didn't fall over/.test(ev2[ev2.length - 1].detail.reason) && ev2[ev2.length - 1].detail.to === 7, 'and the move back is written');
  }
  { const keep0 = await db(); await rpc('agent_timeline_offer_fell', { p_timeline: tid, p_to: 5, p_remove: off }); await rpc('agent_timeline_step', { p_timeline: tid, p: { action: 'add', stage: 5, title: 'RB since' } });
    await no('agent_timeline_offer_fell_undo', { p_timeline: tid }, 'has changed since', 'undoing it after another change'); let y = await get(); expect(y.fell && !y.fell.clean && y.timeline.stage === 5, 'refused, and nothing changed');
    r = await rpc('agent_timeline_steps_restore', { p_timeline: tid }); expect(r.restored === off.length && !(await get()).fell, 'the steps still go back');
    await p.evaluate(x => localStorage.setItem('mockdb', JSON.stringify(x)), keep0); await p.reload(); await p.waitForTimeout(400); }
  await p.clock.setFixedTime(new Date(T0 + 60e3)); const offerBefore = JSON.stringify((await db()).offer_agreements);
  r = await rpc('agent_timeline_offer_fell', { p_timeline: tid, p_to: 5, p_remove: off, p_words: 'finance declined', p_file_live: true }); out.fell = r;
  expect(r.stage === 5 && r.removed === off.length && r.kept === 2 && r.file && r.file.to === 'live', 'the answer says what was done: ' + JSON.stringify(r));
  let d = await db(); g = await get(); const ev = d.property_events.filter(e => e.kind === 'timeline_stage').pop();
  expect(ev.detail.reason === 'Offer fell over: finance declined' && ev.detail.to === 5 && d.properties[0].stage === 'live' && JSON.stringify(d.offer_agreements) === offerBefore, 'the move and its reason, the file back on the market, the offer\'s record as it was');
  expect(g.timeline.stage === 5 && !g.accepted && !g.suggestion && g.removed.why === 'offer_fell' && [7, 8].every(n => { const s = g.stages[n - 1]; return !s.starts_on && !s.ends_on; }) && g.timeline.segments.join() === 'nurture,sale_deadline', 'Tim\'s page: no accepted offer, nothing suggested, no dates, the two segments off: ' + JSON.stringify([g.suggestion, g.timeline.segments]));
  expect(g.steps.filter(x => x.stage >= 7 && x.stage <= 8).map(x => x.id).sort().join() === [keep.id, keep2.id].sort().join() && !step(g, "The buyers' building inspection").on_date && step(g, 'Agreement sent to both lawyers').on_date === day(0), 'only the kept steps are left; the ticked one keeps its day for Tim');
  v = await asked(); expect(!v.offer_accepted && v.at_stage === 5 && [7, 8].every(n => st(v, n).by_offer && !st(v, n).starts_on && st(v, n).steps.every(x => !x.on_date)) && !/fell|finance/.test(JSON.stringify(v)), 'the seller: to be set by the offer again');
  await p.clock.setFixedTime(new Date(T0 + 3600e3)); await offer(2, 30, day(80));
  g = await get(); expect(g.accepted && g.accepted.settlement === day(80) && g.suggestion && g.suggestion.to === 6, 'a second offer: its own settlement date, and news again: ' + JSON.stringify([g.accepted, g.suggestion]));
  await move(7); await rpc('agent_timeline_segment', { p_timeline: tid, p_key: 'settlement', p_on: true }); await rpc('agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 7, starts_on: day(0), ends_on: day(20) }, { stage: 8, starts_on: day(20), ends_on: day(80) }] });
  await rpc('agent_timeline_steps_restore', { p_timeline: tid }); v = await asked(); const s8 = st(v, 8);
  expect(v.offer_accepted && s8.ends_on === day(80) && s8.steps.some(x => x.on_date === day(80)) && !JSON.stringify(v).includes(day(50)), 'the second offer\'s dates only, even with the first one\'s steps put back');
  expect((await get()).steps.some(x => x.on_date === day(50)), 'which Tim has back as they were');
  await b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(async e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat(['crashed: ' + e.stack]) }), null, 1)); if (B) await B.close().catch(() => null); });
