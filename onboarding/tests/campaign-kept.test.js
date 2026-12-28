// An answer kept on a device with no signal (098, qa-core.js boxes), against the mock database, invented data only. It is sent when the saved
// answer is still the one it was written over. When a newer one has been saved since, from another device or with Tim, the newer one stays and
// what was kept is shown for the person to choose: on opening again, and on the same page when the signal comes back. Presenting too.
// 390 light and dark. Screenshots: tests/out/campaign_kept_*.
const K = require('./campaign-seed.js'); const { AV, P1, TIM, OWNER, CO, PB, OB, wait, db, edit, put, side, shot, has, text } = K; const out = {}; let X;
(async () => {
  X = await K.open(); const { expect, errs } = X, p = (await X.mk(390)).p; await put(p, TIM, K.SEED()); await K.ready(p); await K.send(p);
  const v = (await X.mk(390)).p, LINK = OB + '?appraisal=' + AV; await put(v, OWNER, await db(p));
  const go = async (p, u) => { await p.goto(u); await wait(p, 2300); }, off = p => p.evaluate(() => localStorage.setItem('mockOffline', '1')), on = p => p.evaluate(() => { localStorage.removeItem('mockOffline'); });
  const type = async (p, t) => { await p.fill('#qb_pri_prompt_t', t); await p.locator('#qb_pri_prompt_t').blur(); await wait(p, 700); }, box = p => p.evaluate(() => document.querySelector('#qb_pri_prompt_t').value), mine = p => p.evaluate(() => (localStorage.getItem(Object.keys(localStorage).find(k => k.startsWith('qaKept:')) || '') || ''));
  const saved = async (p, em) => { const d = await db(p), r = d.appraisal_priorities.find(x => x.email === em); return (d.qa_answers.find(a => a.source_ref === (r || {}).id && a.question_key === 'pri_prompt') || { value: {} }).value.text; };
  // the same person on another device: the database has a newer answer
  const newer = (p, em, t) => edit(p, `const r = d.appraisal_priorities.find(x => x.email === '${em}'), a = d.qa_answers.find(x => x.source_ref === r.id && x.question_key === 'pri_prompt'); Object.assign(a.value, { text: ${JSON.stringify(t)} }); a.answered_at = new Date().toISOString();`);

  // ── nothing newer: sent, as before ──
  await go(v, LINK); await type(v, 'CM one'); expect(await saved(v, OWNER) === 'CM one', 'saved'); await off(v); await type(v, 'CM two'); expect(/no signal|Not saved/.test(await text(v, '[data-qb="pri_prompt"] .qb-s')) && /CM two/.test(await mine(v)), 'no signal: kept'); await on(v); await go(v, LINK);
  expect(await saved(v, OWNER) === 'CM two' && !(await mine(v)) && !(await has(v, '.qb-clash')), 'nothing newer: it is sent on opening, with no question');

  // ── a newer one from another device, on opening ──
  await off(v); await type(v, 'CM kept on the phone'); await on(v); await newer(v, OWNER, 'CM newer from the laptop'); await go(v, LINK);
  expect(await saved(v, OWNER) === 'CM newer from the laptop' && await box(v) === 'CM newer from the laptop', 'the newer answer stays: ' + await saved(v, OWNER));
  out.said = await text(v, '.qb-clash'); expect(/written on this device before it could be saved.*CM kept on the phone.*Use this instead.*Keep the answer above/.test(out.said), 'and their kept words are there to choose: ' + out.said); await shot(v, '[data-qa-box="heard"]', 'kept_390_light'); expect(!(await side(v)), '390: no sideways scroll');
  await go(v, LINK); expect(/CM kept on the phone/.test(await text(v, '.qb-clash')) && await saved(v, OWNER) === 'CM newer from the laptop', 'still there, and still not sent, until they choose');
  await v.click('[data-qb-theirs]'); await wait(v, 700); expect(!(await has(v, '.qb-clash')) && await saved(v, OWNER) === 'CM newer from the laptop' && !(await mine(v)), 'keep the answer above: the kept one goes');
  await off(v); await type(v, 'CM kept again'); await on(v); await newer(v, OWNER, 'CM newer again'); await go(v, LINK); await v.click('[data-qb-mine]'); await wait(v, 900); expect(await saved(v, OWNER) === 'CM kept again' && await box(v) === 'CM kept again' && !(await has(v, '.qb-clash')), 'use this instead: it is sent: ' + await saved(v, OWNER));

  // ── the page left open: the signal comes back ──
  await off(v); await type(v, 'CM typed while away');
  // (the other device, the same person: its save goes straight to the function)
  await on(v); await v.evaluate(async () => { const d = JSON.parse(localStorage.getItem('mockdb')); await window.supabase.createClient('x', 'y').rpc('vendor_priorities_save', { p_snapshot: d.appraisal_snapshots[0].id, p_key: 'pri_prompt', p_value: { text: 'CM newest of all' } }); window.dispatchEvent(new Event('online')); }); await wait(v, 1500);
  expect(await saved(v, OWNER) === 'CM newest of all' && /CM typed while away/.test(await text(v, '.qb-clash')) && await box(v) === 'CM newest of all', 'the page left open asks what is saved first, and never replaces it: ' + JSON.stringify([await saved(v, OWNER), await box(v), await text(v, '.qb-clash')]));

  // ── presenting: the same, for whoever is answering ──
  const P = PB + 'appraisals/' + AV + '/present', who = async () => { await p.click('[data-qa-box="heard"] [data-qb-who="together"]'); await wait(p, 900); }; await go(p, P); await who(); await type(p, 'CM said together'); await off(p); await type(p, 'CM said later'); await on(p);
  const em = (await db(p)).appraisal_priorities.find(r => r.together).email; await newer(p, em, 'CM from his laptop'); await go(p, P); await who(); expect(await saved(p, em) === 'CM from his laptop' && /CM said later/.test(await text(p, '.qb-clash')), 'presenting: the newer one stays, with the choice');
  await p.evaluate(() => document.querySelector('.apv-next button').click()); await p.click('.apv-cp-btn:not([data-apv-page])'); await wait(p, 1500); expect(await has(p, '#cpOver'), 'and it never stops the closing button');

  const D = (await X.mk(390, 'dark')).p; await put(D, OWNER, await db(v)); await go(D, LINK); await D.evaluate(() => localStorage.setItem('mockOffline', '1')); await type(D, 'CM dark kept'); await D.evaluate(() => localStorage.removeItem('mockOffline')); await newer(D, OWNER, 'CM dark newer'); await go(D, LINK); expect(await has(D, '.qb-clash') && !(await side(D)), 'dark'); await shot(D, '[data-qa-box="heard"]', 'kept_390_dark');
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat((X || {}).errs || []), out }, null, 1)); process.exit(1); });
