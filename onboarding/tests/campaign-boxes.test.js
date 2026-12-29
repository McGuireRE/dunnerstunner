// The Your priorities questions along the way (098, CAMPAIGN-PAGE-PLAN.md sections 1 and 2), against the mock database, invented data only.
// A. Presenting: each question in a box beside the part it is about, never in the drawing; who is answering picked once; a comment; saved as
//    they go, in order; no signal: kept, said so, sent when it is back; "Tim's read" only on his say. B. His own page: no box, his read and its
//    ticks, the button. C. The seller's link: their own and the shared answers, a changed answer noted once, a first one never, the thank-you.
//    D. A copy sealed before (look 12) keeps its button and one screen at a time. 390 light and dark. Screenshots: tests/out/campaign_*.
const K = require('./campaign-seed.js'); const { AV, P1, TIM, OWNER, CO, PB, OB, wait, db, edit, signIn, side, shot, has, text } = K; const out = {};
(async () => {
  const X = await K.open(), { expect, errs } = X, A = await X.mk(390), p = A.p;
  const boxes = p => p.evaluate(() => [...document.querySelectorAll('.qa-box:not([hidden])')].map(b => ({ at: b.dataset.qaBox, qs: [...b.querySelectorAll('[data-qb]')].map(x => x.dataset.qb), after: (b.previousElementSibling || {}).className || '', before: (b.nextElementSibling || {}).className || '' })));
  const st = (p, k) => text(p, `[data-qb="${k}"] .qb-s`), chip = (p, k, t) => p.evaluate(([k, t]) => [...document.querySelectorAll(`[data-qb="${k}"] .qa-chip`)].find(x => x.textContent === t).click(), [k, t]);
  const answers = async p => (await db(p)).qa_answers.filter(a => a.source === 'appraisal_priorities'), evs = async p => ((await db(p)).appraisal_events || []).filter(e => e.kind === 'answer_changed');
  const calls = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockPriCalls') || '[]').map(c => c.name + ':' + (c.a.p_key || c.a.p_who || '')));
  await signIn(p, TIM, K.SEED()); await K.ready(p);

  // ── B. his own page ──
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2200);
  expect(!(await has(p, '.qa-box')) && await has(p, '#apTimRead'), 'his own page: no boxes, and his read under the closing panel');
  expect(/Only you see this/.test(await text(p, '#apTimRead')) && await p.evaluate(() => !!(document.querySelector('#apvDoc').compareDocumentPosition(document.querySelector('#apTimRead')) & 4)), 'the read comes after the appraisal');
  expect(await text(p, '.apv-cp .apv-cp-btn') === 'Request a fee discussion' && await text(p, '#apOwnPlan') === 'Open Your campaign', 'the button\'s new words (119), and the way into Your campaign under it');

  // ── A. presenting ──
  await p.goto(PB + 'appraisals/' + AV + '/present'); await wait(p, 2200);
  out.who = await p.evaluate(() => [...document.querySelectorAll('.qa-box:not([hidden])')].map(b => b.dataset.qaBox + ':' + [...b.querySelectorAll('[data-qb-who]')].map(x => x.textContent).join(',')));
  expect(out.who.join('|') === ['heard', 'price', 'campaign', 'close'].map(x => x + ':Alex,Sam,All of us together').join('|'), 'four places, each asks who is answering: ' + JSON.stringify(out.who));
  expect(!(await has(p, '#apTimRead')) && !(await has(p, '#apPri')) && !/Tim only|Only you see|Suggested/.test(await p.evaluate(() => document.querySelector('#main').textContent)), 'nothing of his is drawn while presenting');
  await p.click('[data-qa-box="heard"] [data-qb-who="together"]'); await wait(p);
  out.boxes = await boxes(p);
  expect(out.boxes.map(b => b.at + '=' + b.qs.join('+')).join(' ') === 'heard=pri_prompt+pri_deciders price=pri_price+pri_most_or_sooner campaign=pri_date+pri_ready close=pri_other_props+pri_met_all+pri_preferred' && !(await has(p, '[data-qb-who]')), 'picked once, and every question is in its place: ' + JSON.stringify(out.boxes));
  expect(/apv-heard/.test(out.boxes[0].after) && /apv-opinion/.test(out.boxes[1].after) && /apv-cp/.test(out.boxes[3].before), 'under What I heard, under the price, before the closing panel');
  await p.fill('[data-qb="pri_prompt"] textarea', 'CM closer to family'); await p.locator('[data-qb="pri_prompt"] textarea').blur(); await wait(p);
  await chip(p, 'pri_deciders', 'Yes'); await p.click('[data-qb="pri_deciders"] [data-qb-comment]'); await p.fill('#qb_pri_deciders_c', 'CM our lawyer too'); await p.locator('#qb_pri_deciders_c').blur(); await wait(p);
  let L = await answers(p); const dec = L.find(a => a.question_key === 'pri_deciders');
  expect(L.length === 2 && L.every(a => a.value.with_tim) && dec.value.choice === 'Yes' && dec.value.comment === 'CM our lawyer too' && await st(p, 'pri_deciders') === 'Saved', 'saved as they go, with the comment, as answered with Tim: ' + JSON.stringify(L.map(a => a.value)));
  await shot(p, '[data-qa-box="heard"]', 'box_heard_390_light');
  // no signal: kept on the device, said so, and sent when it is back
  await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await p.fill('#qb_pri_date_d', '2027-03-28'); await p.locator('#qb_pri_date_d').blur(); await chip(p, 'pri_ready', 'Yes'); await wait(p);
  expect(/no signal|Not saved yet/.test(await st(p, 'pri_date')) && await has(p, '[data-qb="pri_date"] [data-qb-again]') && await p.evaluate(() => Object.keys(localStorage).some(k => k.startsWith('qaKept:') && localStorage.getItem(k).includes('2027-03-28'))), 'no signal: it says so, offers Try again and keeps the answer: ' + await st(p, 'pri_date'));
  await p.reload(); await wait(p, 2200);   // even if the page is opened again
  await p.evaluate(() => localStorage.removeItem('mockOffline')); await p.reload(); await wait(p, 2200); await p.click('[data-qa-box="campaign"] [data-qb-who="together"]'); await wait(p, 900);
  L = await answers(p); expect(L.find(a => a.question_key === 'pri_date' && a.value.date === '2027-03-28') && L.find(a => a.question_key === 'pri_ready' && a.value.choice === 'Yes') && !(await p.evaluate(() => Object.keys(localStorage).some(k => k.startsWith('qaKept:')))), 'sent once the signal is back, and no longer kept');
  expect(!(await side(p)), 'presenting at 390: no sideways scroll');
  // Change: someone else
  await p.click('[data-qa-box="close"] [data-qb-turn]'); await wait(p, 300); await p.click('[data-qa-box="close"] [data-qb-who="' + OWNER + '"]'); await wait(p);
  expect(await p.evaluate(() => document.querySelector('#qb_pri_prompt_t').value) === '' && /Answering: Alex/.test(await text(p, '[data-qa-box="heard"]')), 'Alex alone starts with none of the shared answers');
  await chip(p, 'pri_met_all', 'Still one or two to go'); await wait(p); L = await answers(p); expect(new Set(L.map(a => a.source_ref)).size === 2, 'and is saved apart');
  // his read, only on his own say
  await p.click('#apReadGo'); await wait(p, 900);
  out.read = await text(p, '#apReadOver'); expect(/Anyone else deciding: Yes\. CM our lawyer too/.test(out.read) && /Spoken to all the agents they plan to: Still one or two to go/.test(out.read) && /Suggested/.test(out.read), 'his read: who else decides, who they have met, the corners: ' + out.read.slice(0, 260));
  await shot(p, '#apReadOver', 'read_390_light'); await p.click('#apReadDone'); await wait(p); expect(!(await has(p, '#apReadOver')) && !(await has(p, '#apTimRead')), 'closed, it is gone from the page');
  // print and the sealed copy never carry a box
  await p.emulateMedia({ media: 'print' }); expect(await p.evaluate(() => [...document.querySelectorAll('.qa-box')].every(b => getComputedStyle(b).display === 'none')), 'never in print'); await p.emulateMedia({ media: null });
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2200);
  expect((await p.$$('#apTimRead [data-read-row]')).length === 2, 'his page: a read for each set of answers');
  await p.click('#apTimRead [data-pri-corner="time"]'); await wait(p, 900);
  expect((await db(p)).appraisal_priorities.some(r => r.corners.time && r.corners.time.on) && await p.evaluate(() => document.querySelector('#apPri [data-pri-corner="time"]').checked && document.activeElement.dataset.priCorner === 'time'), 'his tick saves, both cards follow, and the keyboard stays there');

  // ── C. the seller's own link ──
  await K.send(p); let d = await db(p); const S = d.appraisal_snapshots[0], raw = JSON.stringify(S.content);
  expect(S.content.look === 18 && !/CM closer to family|What's prompting|pri_/.test(raw), 'sealed at look 18 (120) with no question and no answer in it');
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
  const E = await evs(V.p); expect(E.length === 1 && E[0].detail.key === 'pri_date' && E[0].actor === CO && !JSON.stringify(E).includes('2027'), 'a changed answer is noted once until the email has gone, with the question and never the answer: ' + JSON.stringify(E));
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
  const D = await X.mk(390, 'dark'); await signIn(D.p, TIM, d); await D.p.goto(PB + 'appraisals/' + AV + '/present'); await wait(D.p, 2200); await D.p.click('[data-qa-box="price"] [data-qb-who="together"]'); await wait(D.p);
  out.dark = await D.p.evaluate(() => { const b = document.querySelector('[data-qa-box="price"]'), s = getComputedStyle(b); return { bg: s.backgroundColor, ink: s.color }; }); expect(out.dark.bg === 'rgb(58, 36, 32)' && out.dark.ink !== 'rgb(0, 0, 0)' && !(await side(D.p)), 'dark follows the theme, no sideways scroll: ' + JSON.stringify(out.dark)); await shot(D.p, '[data-qa-box="price"]', 'box_price_390_dark');
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); process.exit(1); });
