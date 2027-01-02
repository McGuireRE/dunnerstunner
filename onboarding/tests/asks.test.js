// The questions between an appraisal's pages (128, look 20; Tim, 31 December 2026), against the mock database, invented data only.
// A. Presenting: no box in the page; each popup opens from the button to the next page, and is asked once. B. The separate page for sellers still
//    seeing other agents, the quote, and the change of mind. C. His own page and Home. The seller's link is asks-seller.test.js, and his Questions pages
//    asks-own.test.js. Screenshots: tests/out/asks_*.
const path = require('path'), K = require('./campaign-seed.js'); const { AV, TIM, OWNER, CO, PB, OB, wait, db, edit, signIn, side, has, text } = K; const out = {}; let errs = [];
(async () => {
  const X = await K.open(), { expect } = X; errs = X.errs; const { shot, pop, page, tap, go, pick, answers, open, toPrice, F, walk } = require('./asks-help.js')(X), present = PB + 'appraisals/' + AV + '/present';
  const A = await X.mk(390), p = A.p; await signIn(p, TIM, K.SEED({ ask: 'longer' })); await K.ready(p);
  // ── A. presenting ──
  await open(p, present); out.first = await page(p);
  expect(!(await has(p, '.qa-box')) && !(await pop(p)), 'no question is in the page, and none opens by itself'); await shot(p, 'page1_390');
  await toPrice(p); let q = await pop(p); out.q1 = q;
  expect(q && q.q && /\.\.\.$/.test(q.lead) && q.off, 'the button to the price opens the first question, with its lead-in and nothing to press until it is answered: ' + JSON.stringify(q)); expect(await page(p) === out.first, 'and the page behind stays shut'); expect(q.head === 'Before we get to price' && await text(p, '[data-to-price] button') === 'See price estimate', 'in Tim\'s words (1 January 2027): ' + q.head); await shot(p, 'price_q1_390');
  // every question of the first popup, answered as they come
  out.priceQs = await walk(p, { pri_close: 'Not today' });
  expect(out.priceQs.length >= 3 && /comfortable signing an agreement to list today/i.test(out.priceQs[out.priceQs.length - 1]) && await page(p) === 'price', 'the first popup ends on the trial close, then the price opens: ' + JSON.stringify([out.priceQs, await page(p)]));
  await shot(p, 'price_page_390'); expect(await has(p, '[data-ask-ready]'), 'not today, so the way back is there');
  let a = await answers(p); expect(a.pri_close && a.pri_close.choice === 'Not today' && a.pri_close.with_tim, 'saved as answered with him: ' + JSON.stringify(a.pri_close));
  // back to page one and forward again: not asked twice
  await tap(p, '.apv-pagetab[data-apv-page="1"]'); await wait(p, 200); await tap(p, '.apv-pagetab[data-apv-page="price"]'); await wait(p, 250); expect(!(await pop(p)) && await page(p) === 'price', 'and they aren\'t asked twice');
  await tap(p, '.apv-pagetab[data-apv-page="2"]'); await wait(p, 300); q = await pop(p); expect(q && q.q, 'the tab to the campaign is a way in too, so it asks as well'); out.campQs = await walk(p, {}); expect(await page(p) === '2' && out.campQs.length >= 2, 'then the campaign: ' + JSON.stringify([out.campQs, await page(p)])); await shot(p, 'campaign_390');

  // ── B. still seeing others ──
  await tap(p, '[data-fee-ask]'); await wait(p, 300); await shot(p, 'fee_q1_390'); await pick(p, 'Yes'); await go(p); await pick(p, 'Still one or two to go'); await go(p); await wait(p, 250);
  expect(await page(p) === 'others' && !(await pop(p)), 'still one or two to go opens a page of its own: ' + await page(p)); await shot(p, 'others_1_390', true);
  const fill = async p => { const L = await p.evaluate(() => [...document.querySelectorAll('.ask-sq')].map((s, i) => ({ i, pick: !!s.querySelector('.ask-o'), money: !!s.querySelector('[data-money]') }))); for (const x of L) await p.evaluate(({ i, pick }) => { const s = document.querySelector(`[data-sq="${i}"]`), o = s.querySelectorAll('.ask-o'), t = s.querySelector('[data-text], [data-money], [data-date]'); if (pick && !s.querySelector('[data-money], [data-date]')) o[0].click(); else { t.value = t.matches('[data-date]') ? '2027-02-02' : t.matches('[data-money]') ? '9000' : 'AK words'; t.dispatchEvent(new Event('input', { bubbles: true })); } }, x); return L.length; };
  out.others = []; for (let n = 0; n < 3; n++) { out.others.push(await p.evaluate(() => document.querySelector('.ask-side .ask-h').textContent)); expect(!(await p.evaluate(() => document.querySelector('.ask-side [data-ask-go]').disabled)), 'can be skipped, so it never holds them there'); await fill(p); if (n === 2) { await p.evaluate(() => { const s = [...document.querySelectorAll('.ask-sq')].pop(), b = [...s.querySelectorAll('.ask-o')].find(x => /^Not today/.test(x.textContent)); if (b) b.click(); }); await shot(p, 'others_3_390', true); } await go(p); await wait(p, 200); }
  expect(await page(p) === 'quote' && /prepare a quote for you/i.test(await text(p, '[data-page="quote"] .ask-side')), 'not today ends in his note about a quote: ' + await page(p)); await shot(p, 'quote_390');
  await wait(p, 500); let d = await db(p), R = d.appraisal_priorities[0]; expect(R && R.quote_at && !R.quote_done_at && d.appraisal_priorities.length === 1 && R.together, 'and it is on record, once');
  // the change of mind
  await tap(p, '[data-ask-ready]'); await wait(p, 300); q = await pop(p); expect(q && /here|deciding/i.test(q.q), 'changed their mind: straight to who is here: ' + JSON.stringify(q)); await shot(p, 'who_390');
  await p.evaluate(() => document.querySelectorAll('.ask-ov [data-who]').forEach(b => b.click())); await go(p); await wait(p, 600); expect(!(await pop(p)) && await page(p) === '3', 'then the fee page, with nothing more to say: ' + await page(p));
  await wait(p, 400); d = await db(p); R = d.appraisal_priorities[0]; expect(R.quote_done_at && R.gates.changed && R.gates.fee.ready === true, 'and the quote is no longer owed: ' + JSON.stringify(R.gates));
  expect(!(await side(p)), 'no sideways scroll at 390');

  // ── C. his own page and Home ──
  await edit(p, 'const r = d.appraisal_priorities[0]; r.quote_done_at = null; delete r.gates.changed;'); await p.goto(PB); await wait(p, 2500); out.home = await p.evaluate(() => (document.querySelector('#main') || {}).textContent.includes('Prepare a quote')); expect(out.home, 'Home: Prepare a quote');
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2500); out.card = await text(p, '#apPri'); expect(/What they've told you/.test(out.card) && /Prepare a quote/.test(out.card) && /Not today/.test(out.card) && !/Suggest answers/.test(out.card) && await has(p, '#apPri .ap-tri') && /Signing today/.test(await text(p, '#apTimRead')), 'his card: ' + out.card.slice(0, 400));
  await p.locator('#apPri').screenshot({ path: path.join(__dirname, 'out', 'asks_card_390.png') }); await tap(p, '[data-pri-quoted]'); await wait(p, 900); expect((await db(p)).appraisal_priorities[0].quote_done_at && !(await has(p, '[data-pri-quote]')), 'Quote done takes it away');
  await p.click('#apPri [data-pri-corner="time"]'); await wait(p, 900); expect((await db(p)).appraisal_priorities[0].corners.time.on && await p.evaluate(() => document.querySelector('#apTimRead [data-pri-corner="time"]').checked), 'his corners tick in both places');

  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), out, errs: errs.concat('crashed') })); process.exit(1); });
