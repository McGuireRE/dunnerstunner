// A seller changes answers Tim already had (098, CAMPAIGN-PAGE-PLAN.md section 1), against the mock database, invented data only: his Needs you
// line names the questions and never the answers, one line for each person; the email goes once, ten minutes after the first change, to him only;
// Done clears it; the appraisal's own history says it too. Nothing is sent: the mock writes what would have gone (localStorage apMail).
const K = require('./campaign-seed.js'); const { AV, P1, TIM, OWNER, CO, PB, OB, wait, db, edit, signIn, has, text } = K; const out = {}; let X;
(async () => {
  X = await K.open({ old: true }); const { expect, errs } = X, p = (await X.mk(390)).p, v = (await X.mk(390)).p;
  await signIn(p, TIM, K.SEED()); await K.ready(p); await K.send(p);
  await signIn(v, CO, await db(p)); await v.goto(OB + '?appraisal=' + AV); await wait(v, 2200);
  const ans = (k, val) => v.evaluate(async ([av, k, val]) => { const d = JSON.parse(localStorage.getItem('mockdb')), r = await window.supabase.createClient('x', 'y').rpc('vendor_priorities_save', { p_snapshot: d.appraisal_snapshots[0].id, p_key: k, p_value: val }); return (r.error && r.error.message) || 'ok'; }, [AV, k, val]);
  const late = async p => { await edit(p, `d.appraisal_events.forEach(e => { if (e.kind === 'answer_changed') e.at = new Date(Date.now() - 11 * 60000).toISOString(); }); d.qa_answers.forEach(a => { a.answered_at = a.first_at = new Date(Date.now() - 60 * 60000).toISOString(); });`); await p.reload(); await wait(p, 2000); };
  out.first = [await ans('pri_prompt', { text: 'CMFIRST reason' }), await ans('pri_ready', { choice: 'Yes' })]; await late(v); expect(out.first.join() === 'ok,ok' && !(await db(v)).appraisal_events.some(e => e.kind === 'answer_changed'), 'the first answers are not a change: ' + out.first);
  await ans('pri_prompt', { text: 'CMNEW reason' }); await ans('pri_ready', { choice: 'Not sure yet' }); const E = (await db(v)).appraisal_events.filter(e => e.kind === 'answer_changed'); expect(E.length === 2 && !/CMNEW|Not sure yet/.test(JSON.stringify(E)), 'two changes noted, no answer in either: ' + JSON.stringify(E.map(e => e.detail)));

  // Tim's Home
  const sweep = () => p.evaluate(() => window.supabase.createClient('x', 'y').functions.invoke('notify', { body: { type: 'ap_doc_sweep' } }).then(r => r.data && r.data.sent)), mails = () => p.evaluate(() => JSON.parse(localStorage.getItem('apMail') || '[]').filter(m => m.kind === 'appraisal_answer_changed'));
  await p.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(await db(v))); await p.goto(PB); await wait(p, 2200);
  out.need = await p.evaluate(() => [...document.querySelectorAll('.needs li')].map(l => l.querySelector('.what').textContent).filter(t => /changed/.test(t)));
  expect(out.need.length === 1 && /^Sam( Cmowner)? changed 2 answers/.test(out.need[0]) && /8 Campaign Road/.test(out.need[0]) && !/CMNEW|CMFIRST|Not sure/.test(out.need[0]), 'one line, who and which questions: ' + JSON.stringify(out.need));
  expect(await sweep() === 0 && !(await mails()).length, 'the email waits ten minutes after the first change, for the rest'); await late(p); expect(await sweep() === 1, 'then it goes'); const M = await mails(); out.mail = M[0];
  expect(M.length === 1 && M[0].to === 'tim' && /^Sam changed 2 answers: 8 Campaign Road/.test(M[0].subject) && E.every(e => M[0].body.includes(e.detail.question)) && !/CMNEW|CMFIRST|Not sure/.test(M[0].body), 'one email, to him, naming the questions and no answer: ' + JSON.stringify(M)); expect(await sweep() === 0 && (await mails()).length === 1, 'once');
  // the appraisal's own page
  await p.goto(PB + 'appraisals/' + AV); await wait(p, 2200); expect(/changed an answer/.test(await text(p, 'body')) && /CMNEW reason/.test(await text(p, 'body')), 'the appraisal says so, and has what they say now');
  await p.goto(PB); await wait(p, 2200); await p.evaluate(() => [...document.querySelectorAll('.needs li')].find(l => /changed 2/.test(l.textContent)).querySelector('[data-needdone]').click()); await wait(p, 1800);
  expect(!/changed 2 answers/.test(await text(p, 'body')) && (await db(p)).appraisal_events.filter(e => e.kind === 'answer_changed').every(e => e.seen_at), 'Done clears all of it');
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat((X || {}).errs || []), out }, null, 1)); process.exit(1); });
