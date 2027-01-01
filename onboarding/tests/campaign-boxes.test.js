// The Your priorities questions along the way (098, CAMPAIGN-PAGE-PLAN.md sections 1 and 2), against the mock database, invented data only.
// Copies sealed at looks 14 to 19 only: from look 20 (128) each question pops up from the button to the next page (asks.test.js).
// A. What they said while he presented, on his page. B. His own page: no box, his read and its
//    ticks, the button. C. The seller's link: their own and the shared answers, a changed answer noted once, a first one never, the thank-you.
//    D. A copy sealed before (look 12) keeps its button and one screen at a time. 390 light and dark. Screenshots: tests/out/campaign_*.
const K = require('./campaign-seed.js'); const { AV, P1, TIM, OWNER, CO, PB, OB, wait, db, edit, signIn, side, shot, has, text } = K; const out = {};
(async () => {
  const X = await K.open({ old: true }), { expect, errs } = X, A = await X.mk(390), p = A.p;
  const boxes = p => p.evaluate(() => [...document.querySelectorAll('.qa-box:not([hidden])')].map(b => ({ at: b.dataset.qaBox, qs: [...b.querySelectorAll('[data-qb]')].map(x => x.dataset.qb), after: (b.previousElementSibling || {}).className || '', before: (b.nextElementSibling || {}).className || '' })));
  const st = (p, k) => text(p, `[data-qb="${k}"] .qb-s`), chip = (p, k, t) => p.evaluate(([k, t]) => [...document.querySelectorAll(`[data-qb="${k}"] .qa-chip`)].find(x => x.textContent === t).click(), [k, t]);
  const answers = async p => (await db(p)).qa_answers.filter(a => a.source === 'appraisal_priorities'), evs = async p => ((await db(p)).appraisal_events || []).filter(e => e.kind === 'answer_changed');
  const calls = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockPriCalls') || '[]').map(c => c.name + ':' + (c.a.p_key || c.a.p_who || '')));
  await signIn(p, TIM, K.SEED()); await K.ready(p);

  // ── B. his own page ──
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2200);
  expect(!(await has(p, '.qa-box')) && await has(p, '#apTimRead'), 'his own page: no boxes, and his read under the closing panel');
  expect(/Only you see this/.test(await text(p, '#apTimRead')) && await p.evaluate(() => !!(document.querySelector('#apvDoc').compareDocumentPosition(document.querySelector('#apTimRead')) & 4)), 'the read comes after the appraisal');
  expect(await text(p, '.apv-cp .apv-cp-btn') === 'I\'m ready to go through the agreement' && await text(p, '#apOwnPlan') === 'Open Your campaign', 'the button\'s new words (119), and the way into Your campaign under it');

  // ── A. what they said while he presented, before 128 (since then each is a popup: asks.test.js). It stays on file, and on his page ──
  const said = (p, who, k, v) => p.evaluate(async ([a, w, k, v]) => { const r = await window.supabase.createClient('x', 'y').rpc('agent_priorities_in_person_save', { p_appraisal: a, p_who: w, p_key: k, p_value: v }); return (r.error && r.error.message) || 'ok'; }, [AV, who, k, v]);
  out.said = [await said(p, 'together', 'pri_prompt', { text: 'CM closer to family' }), await said(p, 'together', 'pri_deciders', { choice: 'Yes', comment: 'CM our lawyer too' }), await said(p, 'together', 'pri_date', { date: '2027-03-28' }), await said(p, 'together', 'pri_ready', { choice: 'Yes' }), await said(p, OWNER, 'pri_met_all', { choice: 'Still one or two to go' })]; expect(out.said.every(x => x === 'ok'), 'on file: ' + out.said);
  await edit(p, "d.appraisal_views[0].status = 'sent';"); let L = await answers(p);
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2200);
  expect((await p.$$('#apTimRead [data-read-row]')).length === 2, 'his page: a read for each set of answers');
  out.read = await text(p, '#apTimRead'); expect(/Anyone else deciding: Yes\. CM our lawyer too/.test(out.read) && /Spoken to all the agents they plan to: Still one or two to go/.test(out.read) && /Suggested/.test(out.read), 'his read: who else decides, who they have met, the corners: ' + out.read.slice(0, 260)); await shot(p, '#apTimRead', 'read_390_light');
  await p.click('#apTimRead [data-pri-corner="time"]'); await wait(p, 900);
  expect((await db(p)).appraisal_priorities.some(r => r.corners.time && r.corners.time.on) && await p.evaluate(() => document.querySelector('#apPri [data-pri-corner="time"]').checked && document.activeElement.dataset.priCorner === 'time'), 'his tick saves, both cards follow, and the keyboard stays there');

  // ── C. the seller's own link ──
  await edit(p, "d.appraisal_views[0].status = 'draft';"); await K.send(p); let d = await db(p); const S = d.appraisal_snapshots[0], raw = JSON.stringify(S.content);
  expect(S.content.look === 19 && !/CM closer to family|What's prompting|pri_/.test(raw), 'sealed at look 19 with no question and no answer in it');
  // 119: at look 17 this button asks for a fee discussion (sign-up.test.js). What follows is a copy sent before that, which keeps what it did
  await edit(p, 'd.appraisal_snapshots[0].content.look = 16;'); d = await db(p);
  await p.goto(PB + 'appraisals/' + AV + '/copy'); await wait(p, 2200); expect((await boxes(p)).length === 4 && /Nothing you enter here is saved/.test(await text(p, '[data-qa-box="heard"]')), 'his look at a sent copy shows the boxes, saving nothing');
  await p.evaluate(() => document.querySelector('.apv-next button').click()); await p.click('.apv-cp-btn:not([data-apv-page])'); await wait(p, 300); expect(/^They see "/.test(await text(p, '.apv-cp-act + .btn-note, .apv-cp .btn-note')), 'and its button says what they get');
  const V = await X.mk(390); await signIn(V.p, CO, await db(p)); await V.p.goto(OB + '?appraisal=' + AV); await wait(V.p, 2500);
  expect((await boxes(V.p)).length === 4 && await V.p.evaluate(() => document.querySelector('#qb_pri_prompt_t').value) === 'CM closer to family' && !(await has(V.p, '#apTimRead, #apReadGo, #apPri')), 'Sam\'s link: the boxes, with the answers given together');
  expect(!JSON.stringify(await V.p.evaluate(() => document.body.textContent)).includes('Still one or two to go') || await V.p.evaluate(() => [...document.querySelectorAll('[data-qb="pri_met_all"] .qa-chip')].every(x => x.getAttribute('aria-checked') === 'false')), 'and none of what Alex answered alone');
  await shot(V.p, '[data-qa-box="campaign"]', 'box_seller_390_light');
  await V.p.fill('[data-qb="pri_preferred"] textarea', 'CM someone we trust'); await V.p.locator('[data-qb="pri_preferred"] textarea').blur(); await wait(V.p);
  expect(!(await evs(V.p)).length, 'a first answer is not a change');
  await V.p.fill('#qb_pri_date_d', '2027-04-11'); await V.p.locator('#qb_pri_date_d').blur(); await wait(V.p); await V.p.fill('#qb_pri_date_d', '2027-04-18'); await V.p.locator('#qb_pri_date_d').blur(); await wait(V.p);
  const E = await evs(V.p); expect(E.length === 1 && E[0].detail.key === 'pri_date' && E[0].actor === CO && !JSON.stringify(E).includes('2027-04'), 'a changed answer is noted once until the email has gone, with the question and never the answer: ' + JSON.stringify(E));
  L = await answers(V.p); expect(L.some(a => a.question_key === 'pri_date' && a.value.date === '2027-03-28' && a.value.with_tim) && L.some(a => a.question_key === 'pri_date' && a.value.date === '2027-04-18' && !a.value.with_tim), 'kept as Sam\'s own; what they said together stays as it was');
  await V.p.fill('#qb_pri_date_d', ''); await V.p.locator('#qb_pri_date_d').blur(); await wait(V.p); expect(/can be changed, but not left empty/.test(await st(V.p, 'pri_date')), 'an answer can\'t be emptied by a slip: ' + await st(V.p, 'pri_date'));
  // the button: not shared yet, so his thank-you; an answer that hasn't saved stops it
  await V.p.evaluate(() => localStorage.setItem('mockOffline', '1')); await V.p.fill('#qb_pri_prompt_t', 'CM warmer too'); await V.p.click('.apv-cp .apv-cp-btn'); await wait(V.p);
  expect(/hasn't saved yet/.test(await text(V.p, '.apv-cp .btn-note')), 'the button waits for what hasn\'t saved'); await V.p.evaluate(() => localStorage.removeItem('mockOffline')); await V.p.click('[data-qb="pri_prompt"] [data-qb-again]'); await wait(V.p);
  await V.p.click('.apv-cp .apv-cp-btn'); await wait(V.p, 700); expect(/^Thank you/.test(await text(V.p, '.apv-cp .btn-note')) && (await db(V.p)).appraisal_priorities.find(r => r.email === CO).finished_at, 'then the thank-you, and it is finished: ' + await text(V.p, '.apv-cp .btn-note'));
  expect(!(await calls(V.p)).some(c => /^agent_/.test(c)) && !(await side(V.p)), 'through the sellers\' functions only; no sideways scroll at 390');
  // ── D. an earlier copy keeps its own button and the one-at-a-time screen ──
  await edit(V.p, 'const c = d.appraisal_snapshots[0].content; c.look = 12; delete c.sections.find(s => s.type === "closer").button;'); await V.p.reload(); await wait(V.p, 2500);
  expect(!(await has(V.p, '.qa-box')) && await text(V.p, '.apv-cp-btn') === 'You\'re my preferred agent, let\'s talk', 'a copy sealed at look 12: its own button, no boxes: ' + await text(V.p, '.apv-cp-btn'));
  await V.p.click('.apv-cp-btn'); await wait(V.p, 700); expect(await V.p.evaluate(() => { const o = document.querySelector('.qa-ov'); return !!o && !o.hidden; }), 'and it opens the questions one at a time');
  // dark
  await edit(V.p, 'const c = d.appraisal_snapshots[0].content; c.look = 16;'); const D = await X.mk(390, 'dark'); await signIn(D.p, CO, await db(V.p)); await D.p.goto(OB + '?appraisal=' + AV); await wait(D.p, 2500);
  out.dark = await D.p.evaluate(() => { const b = document.querySelector('[data-qa-box="price"]'), s = getComputedStyle(b); return { bg: s.backgroundColor, ink: s.color }; }); expect(out.dark.bg === 'rgb(58, 36, 32)' && out.dark.ink !== 'rgb(0, 0, 0)' && !(await side(D.p)), 'dark follows the theme, no sideways scroll: ' + JSON.stringify(out.dark)); await shot(D.p, '[data-qa-box="price"]', 'box_price_390_dark');
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); process.exit(1); });
