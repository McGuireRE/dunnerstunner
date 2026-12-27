// Race test for migration 110 (the sales report's ways in), on a LOCAL PostgreSQL stand-in only (never the live project). Real sessions at the
// same moment, each case on its own invented people.
//   two      two phones give one new email at once: one lead, the other phone a repeat of it, each with its own code.
//   tap      the same form sent twice at once (a double tap): one lead.
//   resend   "Send it again" and the form for that email at once: no deadlock, both land.
//   again    "Send it again" on a second phone while the emailed link is opened there for the first time, whichever is first: no deadlock, both land.
//   limit    eight forms and texts cards from one network at once: five go, as five in ten minutes one after another would.
//   opened   the emailed link is opened while the same email is typed on another phone: no deadlock, both land, one lead, one repeat.
//   doubt    Tim holds the person the new one shares a name with: the form waits and tries again, holding nothing he wants, and lands.
//   tim      Tim holds the known lead: the form with its email still goes in (as a new email's would), and so do that phone's answers and call. The
//            call's step is made once the email to Tim has gone. That phone opens the emailed link while he holds it: the report opens, and
//            its answers go on the lead at the next opening.
//   closing  Tim closes the lead while its email is confirmed. Closed first: confirmed, still closed, and he is to be told once. Confirmed
//            first: the lead says so before it closes, and there is nothing to tell.
//   late     Tim closes the lead at the very moment the same email is typed on another phone: the form does not wait for him, so that phone is one of
//            a lead closed since: its call still emails him, saying the lead is closed. The next to type it is new, with a lead of their own.
//   change   "Use a different email" (the form, with the phone's old code) while two more people give the old one: always a new sign-up with a lead
//            and a link of its own, the old one as it was, and "Same person?" asked, whichever goes first and whoever else has the old email.
//   swap     two phones change to each other's email at once: no deadlock, and each goes on with a report of its own.
//   join     another phone opens the emailed link in two tabs while the first phone gives an address: no deadlock, one lead, every answer on it.
//   stop     one checked number on two sign-ups: stopped on the page while a STOP reply lands, and while Tim taps Stop, and while the daily run
//            picks its texts: no deadlock, both requests stopped, and no run after it picks another (one it had picked already may go).
// Controls (to show the test sees a deadlock when there is one): "resend" and "again" with "Send it again" as it was: its sign-up held, then the email's lock.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default lv_tpl: lc_tpl from tests/leads-cards-build.sh with 099, 101 and 103 put on),
// applies 110, then invented rows (Rwrace names). Nothing is sent.
// Run: TZ=Pacific/Auckland node onboarding/tests/report-ways-in-race.js   (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js)
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'lv_tpl', DB = 'rwrace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = sql => new Promise(res => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = { cases: [], controls: [] }; const ok = (c, m) => { if (!c) errs.push(m); };
const wait = ms => new Promise(r => setTimeout(r, ms)), dl = rs => rs.some(r => /deadlock/i.test(r.e));
const race = async (first, second, gap) => { const a = psql(first); await wait(gap || 300); const b = psql(second); return Promise.all([a, b]); };
const last = r => r.o.split('\n').pop(), J = r => { try { return JSON.parse(last(r)); } catch (_) { return {}; } };
const res = r => ({ c: r.c, ok: J(r).ok, reason: J(r).reason, e: r.e.slice(0, 200) });
const q1 = async s => { const r = await psql(s); if (r.c) throw new Error(r.e); return r.o; };
const copyFn = async (sig, name, edits) => {
  let def = await q1(`select pg_get_functiondef('${sig}'::regprocedure)`);
  def = def.replace(sig.slice(0, sig.indexOf('(')) + '(', 'public.' + name + '(');
  for (const [from, to] of edits) { if (!def.includes(from)) throw new Error(name + ': not found: ' + from); def = def.split(from).join(to); }
  await q1(def + ';');
};
let net = 0;
const form = (fn, last_, em, old) => `select public.${fn}(jsonb_build_object('first_name', 'Rwrace', 'last_name', '${last_}', 'email', '${em}', 'old', '${old || ''}', 'stamp', public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint)), 'rw-race-${++net}', false, null);`;
const tally = em => q1(`select count(*) filter (where repeat_of is null and lead_id is not null) || '|' || count(*) filter (where repeat_of is not null and lead_id is null) || '|' || count(distinct token_hash) || '|' || (select count(*) from public.leads l where exists (select 1 from public.report_signups s where s.lead_id = l.id and s.email_ask = '${em}')) from public.report_signups where email_ask = '${em}'`);

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '110_report_ways_in.sql'), 'utf8'));
    if (m.c) throw new Error('110 did not apply: ' + m.e);
    await q1(`update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id; delete from public.offer_hits where kind like 'report%';
      insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rwvale', current_date - 9, 600000, 'other', '20 Rwexample Street', 12, now() - interval '2 days'); delete from public.report_cache where id = 1; select public.report_cache_fresh();`);
    const SIG = 'public.report_public_signup(jsonb,text,boolean,text)', END = '  return public.report_link_send(s);';
    await copyFn(SIG, 'rw_form_slow', [[END, '  perform pg_sleep(0.8);\n' + END]]);
    const AGAIN = 'public.report_public_text_email(text,text,text)', LOCK = "perform pg_advisory_xact_lock(hashtext('report-signup:' || em));", TAKE = `  if public.report_email_ok(em) then ${LOCK} end if;\n`, ROW = 'where id = s.id for no key update;';
    await copyFn(AGAIN, 'rw_again_slow', [[TAKE, TAKE + '  perform pg_sleep(0.8);\n']]);
    await copyFn(AGAIN, 'rw_again_ctl', [[TAKE, ''], [ROW, `where id = s.id for update; perform pg_sleep(0.8); ${LOCK}`]]);
    const STOP = "  if coalesce(p->>'stop', '') = 'true' then\n"; await copyFn('public.report_public_texts(text,text,jsonb)', 'rw_texts_slow', [[STOP, '  perform pg_sleep(0.8);\n' + STOP]]);
    const KEPT = "  if j->>'ok' is distinct from 'true' then return j; end if;"; await copyFn('public.report_public_report_kept(text,text,text)', 'rw_kept_slow', [[KEPT, '  perform pg_sleep(0.8);\n' + KEPT]]);
    await copyFn('public.report_public_report(text,text)', 'rw_open_slow', [["      if was = 'busy' then", "      perform pg_sleep(0.8); if was = 'busy' then"]]);

    for (const [name, a, b] of [['two', 'Rwtwoa', 'Rwtwob'], ['tap', 'Rwtap', 'Rwtap']]) {
      const em = `rw-${name}@example.com`, rs = await race(form('rw_form_slow', a, em), form('report_public_signup', b, em)), x = rs.map(J);
      const rec = { case: name, first: res(rs[0]), second: res(rs[1]), after: await tally(em) };
      ok(!dl(rs) && x[0].ok && x[1].ok && x[0].phone !== x[1].phone && x[0].token === x[1].token && rec.after === '1|1|2|1', name + ': ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    for (const [fn, k] of [['rw_again_slow', '1'], ['rw_again_ctl', '2']]) {
      const em = `rw-again${k}@example.com`, first = J(await psql(form('report_public_signup', 'Rwagain', em)));
      const rs = await race(`select public.${fn}('${first.phone}', 'rw-race-a', '${em}');`, form('report_public_signup', 'Rwagainb', em));
      const rec = { case: 'resend', fn, again: res(rs[0]), form: res(rs[1]) };
      if (fn === 'rw_again_ctl') { ok(dl(rs), 'control resend: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      rec.after = await tally(em); ok(!dl(rs) && J(rs[0]).now && J(rs[1]).ok && rec.after === '1|1|2|1', 'resend: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    for (const [name, k, again, kept, openFirst] of [['the button first', 1, 'rw_again_slow', 'report_public_report_kept', false], ['the link first', 2, 'report_public_text_email', 'rw_kept_slow', true], ['control', 3, 'rw_again_ctl', 'report_public_report_kept', false]]) {
      const em = `rw-send${k}@example.com`, first = J(await psql(form('report_public_signup', 'Rwsend', em))), rep = J(await psql(form('report_public_signup', 'Rwsend', em)));
      const open_ = fn => `select public.${fn}('${first.token}', 'rw-race-g', '${rep.phone}') - 'rows' - 'look';`, press = `select public.${again}('${rep.phone}', 'rw-race-g', '${em}');`, rs = await (openFirst ? race(open_(kept), press) : race(press, open_(kept)));
      const rec = { case: 'again, ' + name, a: res(rs[0]), b: res(rs[1]) };
      if (k === 3) { ok(dl(rs), 'control again: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      await psql(open_('report_public_report_kept')); rec.after = await q1(`select count(*) || '|' || count(email_proven_at) from public.report_signups where email_ask = '${em}'`);
      ok(!dl(rs) && rs.every(r => J(r).ok) && rec.after === '2|2', 'again: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const who = []; for (let i = 1; i <= 4; i++) who.push(J(await psql(form('report_public_signup', 'Rwlimit' + 'abcd'[i - 1], `rw-limit${i}@example.com`))));
      const rs = await Promise.all(who.flatMap((x, i) => [psql(`select public.report_public_texts('${x.phone}', 'rw-race-one', '{"suburbs": ["Rwvale"], "mobile": "029 9999 960${i}"}');`), psql(form('report_public_signup', 'Rwlimitn' + 'abcd'[i], `rw-limitn${i}@example.com`).replace(/'rw-race-\d+'/, "'rw-race-one'"))]));
      const rec = { case: 'limit', rs: rs.map(res), went: rs.filter(r => J(r).ok).length, texts: await q1(`select count(*) from public.text_log where to_norm like '+64299999960%'`), forms: await q1(`select count(*) from public.report_signups where email_ask like 'rw-limitn%'`) };
      ok(!dl(rs) && rs.every(r => !r.c) && rec.went === 5 && +rec.texts + +rec.forms === 5 && rs.filter(r => !J(r).ok).every(r => ['busy_texts', 'busy_network'].includes(J(r).reason)), 'limit: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const em = 'rw-opened@example.com', first = J(await psql(form('report_public_signup', 'Rwopened', em)));
      const rs = await race(`select public.rw_open_slow('${first.token}', 'rw-race-o') - 'rows' - 'look';`, form('report_public_signup', 'Rwopenedb', em));
      const rec = { case: 'opened', open: res(rs[0]), form: res(rs[1]), after: await tally(em), email: await q1(`select count(*) from public.crm_contact_methods where value_norm = '${em}'`) };
      ok(!dl(rs) && J(rs[0]).ok && J(rs[1]).ok && rec.after === '1|1|2|1' && rec.email === '1' && J(rs[1]).token === first.token, 'opened: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const who = await q1(`insert into public.crm_contacts (kind, display_name, legal_name, first_name, last_name, lead_source, marketing_consent) values ('person', 'Rwrace Rwdoubt', 'Rwrace Rwdoubt', 'Rwrace', 'Rwdoubt', 'rw', 'unknown') returning id`), em = 'rw-doubt@example.com';
      const rs = await race(`begin; select 1 from public.crm_contacts where id = '${who}' for update; select pg_sleep(0.8); update public.crm_contacts set notes = 'rw' where id = '${who}'; commit; select '{"ok":true}';`, form('report_public_signup', 'Rwdoubt', em));
      const rec = { case: 'doubt', tim: res(rs[0]), form: res(rs[1]), after: await tally(em), asked: await q1(`select count(*) from public.person_links where doubt_contact_id = '${who}'`) };
      ok(!dl(rs) && !rs[0].c && J(rs[1]).ok && rec.after === '1|0|1|1' && rec.asked === '1', 'doubt: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const em = 'rw-tim@example.com', first = J(await psql(form('report_public_signup', 'Rwtim', em))), lead = await q1(`select lead_id from public.report_signups where id = '${first.id}'`);
      const hold = () => psql(`begin; select 1 from public.leads where id = '${lead}' for update; select 1 from public.crm_tasks where lead_id = '${lead}' for update; select pg_sleep(3); commit; select '{"ok":true}';`);
      const tim = hold(); await wait(300); const t0 = Date.now(), made = await psql(form('report_public_signup', 'Rwtim', em)), rep = J(made), gave = await psql(`select public.report_public_more('${rep.phone}', 'rw-race-t', '{"address": "3 Rwrace Road, Rwvale", "call": true}');`), ms = Date.now() - t0, held = await tim;
      const kept = await q1(`select address || '|' || (call_asked_at is not null) || '|' || (select coalesce(notes, '') || (select count(*) from public.crm_tasks where lead_id = '${lead}' and done_at is null) from public.leads where id = '${lead}') from public.report_signups where id = '${rep.id}'`);
      await q1(`select public.report_public_mailed('${rep.id}', 'call', null)`); const step = await q1(`select title from public.crm_tasks where lead_id = '${lead}' and done_at is null`);
      await q1(`select public.report_public_report('${first.token}', 'rw-race-t2') is null`);   // (confirmed on a laptop first)
      const tim2 = hold(); await wait(300); const kept_ = () => psql(`select public.report_public_report_kept('${first.token}', 'rw-race-t', '${rep.phone}') - 'rows' - 'look';`), open1 = J(await kept_()); await tim2; const mid = await q1(`select address from public.report_signups where id = '${first.id}'`), open2 = J(await kept_());
      const rec = { case: 'tim', tim: res(held), form: res(made), answers: res(gave), ms, why: (J(gave).person || {}).repeat, kept, step, opened: open1.ok, mid, after: await q1(`select s.address || '|' || (l.property_id is not null) || '|' || (select string_agg(title, ',') from public.crm_tasks where lead_id = l.id and done_at is null) || '|' || (select count(*) from public.leads x join public.report_signups y on y.lead_id = x.id where y.email_ask = '${em}') from public.report_signups s join public.leads l on l.id = s.lead_id where s.id = '${first.id}'`) };
      ok(!dl([held, made, gave]) && rep.ok && rep.send && J(gave).ok && ms < 2500 && rec.why === 'busy' && kept === '3 Rwrace Road, Rwvale|true|1' && /^Call Rwrace\. Another phone asked for a call too, not confirmed: Rwrace Rwtim$/.test(step) && open1.ok && mid === '' && open2.more.address === true && rec.after === '3 Rwrace Road, Rwvale|true|Call Rwrace|1', 'tim: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    const AS = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, false);`;
    const shut = (lead, slow) => `${AS} begin; select public.agent_lead_close('${lead}', 'other', ''); select pg_sleep(${slow}); commit; select '{"ok":true}';`;
    const one = async (last_, em) => { const x = J(await psql(form('report_public_signup', last_, em))); x.lead = await q1(`select lead_id from public.report_signups where id = '${x.id}'`); return x; };
    for (const [name, slow] of [['closed first', true], ['confirmed first', false]]) {
      const em = `rw-close${slow ? 1 : 2}@example.com`, x = await one('Rwclose', em), open = `select public.${slow ? 'report_public_report' : 'rw_open_slow'}('${x.token}', 'rw-race-c') - 'rows' - 'look';`;
      const rs = await (slow ? race(shut(x.lead, 0.8), open) : race(open, shut(x.lead, 0))), door = J(rs[slow ? 1 : 0]);
      const after = await q1(`select (l.status = 'closed') || '|' || (s.email = '${em}') || '|' || s.tell_tim || '|' || (l.said like '%Confirmed their email: ${em}.') from public.report_signups s join public.leads l on l.id = s.lead_id where s.id = '${x.id}'`);
      const rec = { case: 'closing, ' + name, a: res(rs[0]), b: res(rs[1]), after, told: J(await psql(`select jsonb_build_object('n', jsonb_array_length(public.report_public_notice('${x.token}')));`)).n };
      ok(!dl(rs) && !rs[0].c && !rs[1].c && door.ok && !!door.notice === slow && after === `true|true|${slow}|true` && rec.told === (slow ? 1 : 0), 'closing: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const em = 'rw-late@example.com', x = await one('Rwlate', em), rs = await race(shut(x.lead, 0.8), form('report_public_signup', 'Rwlateb', em));
      const call = J(await psql(`select public.report_public_more('${J(rs[1]).phone}', 'rw-race-l', '{"call": true}');`)), next_ = J(await psql(form('report_public_signup', 'Rwlatec', em)));
      const rec = { case: 'late', tim: res(rs[0]), form: res(rs[1]), after: await tally(em), why: (call.person || {}).repeat, open: await q1(`select l.status || '|' || (l.id <> '${x.lead}') from public.report_signups s join public.leads l on l.id = s.lead_id where s.id = '${next_.id}'`) };
      ok(!dl(rs) && !rs[0].c && J(rs[1]).ok && rec.after === '2|1|3|2' && rec.why === 'closed' && rec.open === 'open|true', 'late: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    for (const [name, k, had] of [['another phone on it, the change first', 1, true], ['another phone on it, the form first', 2, true], ['nobody else, the change first', 3, false], ['nobody else, the form first', 4, false]]) {
      const em = `rw-chg${k}@example.com`, to = `rw-chg${k}b@example.com`, x = await one('Rwchg', em); if (had) await psql(form('report_public_signup', 'Rwchg', em));
      const early = k % 2 === 1, change = form(early ? 'rw_form_slow' : 'report_public_signup', 'Rwchgnew' + 'abcd'[k - 1], to, x.phone), f = l => form(early ? 'report_public_signup' : 'rw_form_slow', l, em);
      const a = psql(early ? change : f('Rwchg')); if (early) await wait(300); const b = psql(f(early ? 'Rwchg' : 'Rwchgb')); if (!early) await wait(300); const c = psql(early ? f('Rwchgb') : change), rs = await Promise.all([a, b, c]), ch = J(rs[early ? 0 : 2]), forms = rs.filter((_, i) => i !== (early ? 0 : 2)).map(J);
      const link = J(await psql(`select public.report_public_report('${x.token}', 'rw-race-h') - 'rows' - 'look';`)), page = J(await psql(`select public.report_public_report('${ch.phone}', 'rw-race-h') - 'rows' - 'look';`));
      const rec = { case: 'change, ' + name, rs: rs.map(res), old: await tally(em), moved: await tally(to), link: link.ok || link.reason, moves: ch.phone !== x.phone, stays: await q1(`select email_ask || '|' || (lead_id = '${x.lead}') from public.report_signups where id = '${x.id}'`), same: forms.every(y => y.token === x.token), page: (page.mail || {}).to,
        asked: await q1(`select count(*) from public.person_links where doubt like 'Same phone as Rwrace Rwchg,%' and source_id in (select lead_id from public.report_signups where email_ask = '${to}')`) };
      ok(!dl(rs) && rs.every(r => J(r).ok) && rec.page === to && rec.moved === '1|0|1|1' && rec.moves && rec.stays === em + '|true' && rec.old === (had ? '1|3|4|1' : '1|2|3|1') && rec.link === true && rec.same && rec.asked === '1', 'change: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const [ea, eb] = ['rw-swapa@example.com', 'rw-swapb@example.com'], x = await one('Rwswapa', ea), y = await one('Rwswapb', eb);
      const go = (who, l, em) => form('rw_form_slow', l, em, who.phone), rs = await race(go(x, 'Rwswapa', eb), go(y, 'Rwswapb', ea), 100);
      const seen = await Promise.all(rs.map(r => psql(`select public.report_public_report('${J(r).phone}', 'rw-race-s') - 'rows' - 'look';`)));
      const rec = { case: 'swap', a: res(rs[0]), b: res(rs[1]), after: [await tally(ea), await tally(eb)] };
      ok(!dl(rs) && rs.every(r => J(r).ok) && J(rs[0]).token === y.token && J(rs[1]).token === x.token && seen.every(s => J(s).ok) && rec.after.join() === '1|1|2|1,1|1|2|1', 'swap: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const em = 'rw-join@example.com', x = await one('Rwjoin', em), rep = J(await psql(form('report_public_signup', 'Rwjoin', em)));
      await q1(`select public.report_public_more('${rep.phone}', 'rw-race-j', '{"timing": "soon", "own": "no", "call": true}'); select public.report_public_texts('${rep.phone}', 'rw-race-j', '{"suburbs": ["Rwvale"], "mobile": "029 9999 9790"}');`);
      const tab = `select public.report_public_report_kept('${x.token}', 'rw-race-j', '${rep.phone}') - 'rows' - 'look';`, rs = await Promise.all([psql(tab), psql(tab), psql(`select public.report_public_more('${x.phone}', 'rw-race-j2', '{"address": "5 Rwjoin Street, Rwvale"}');`)]);
      await psql(tab); const rec = { case: 'join', rs: rs.map(res), after: await q1(`select s.address || '|' || s.timing || '|' || s.own_home || '|' || (s.call_asked_at is not null) || '|' || (select count(*) from public.report_texts t where t.signup_id = s.id) || '|' || (select count(*) from public.crm_tasks t where t.lead_id = s.lead_id and t.done_at is null) || '|' || (select count(*) from public.leads l join public.report_signups y on y.lead_id = l.id where y.email_ask = '${em}') || '|' || (length(l.said) - length(replace(l.said, 'Asked Tim to call', ''))) / 17 from public.report_signups s join public.leads l on l.id = s.lead_id where s.id = '${x.id}'`) };
      ok(!dl(rs) && rs.every(r => J(r).ok) && rec.after === '5 Rwjoin Street, Rwvale|soon|no|true|1|1|1|1', 'join: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    for (const [k, name, other] of [[1, 'a STOP reply', n => `select jsonb_build_object('ok', public.text_stop_number('${n}', 'reply', 'STOP') >= 0);`], [2, 'Tim', (n, id) => `${AS} select public.agent_report_text_stop('${id}');`], [3, 'the daily run', () => `select jsonb_build_object('ok', public.report_texts_run() is not null);`]]) for (const pageFirst of [true, false]) {
      const e = `+6429999997${k}${pageFirst ? 1 : 2}`, m = `029 9999 97${k}${pageFirst ? 1 : 2}`, x = await one('Rwstop', `rw-stop${k}${pageFirst}@example.com`), y = await one('Rwstopb', `rw-stopb${k}${pageFirst}@example.com`);
      await q1(`insert into public.report_texts (signup_id, kind, suburb, suburbs, mobile, mobile_e164, status, checked_at, consent_words, consent_at, seen_to) select v::uuid, 'sold', 'Rwvale', '{Rwvale}', '${m}', '${e}', 'checked', now(), 'Rw', now(), now() - interval '4 days' from unnest(array['${x.id}', '${y.id}']) v;`);
      const page = `select public.${pageFirst ? 'rw_texts_slow' : 'report_public_texts'}('${x.phone}', 'rw-race-p', '{"stop": true}');`, rs = await (pageFirst ? race(page, other(e, y.id)) : race(other(e, y.id), page, 10));
      const rec = { case: 'stop, ' + name + (pageFirst ? ', the page first' : ', the page second'), a: res(rs[0]), b: res(rs[1]), after: await q1(`select string_agg(status, '|') || '|' || (select count(*) from public.text_log where to_norm = '${e}' and status = 'queued') from public.report_texts where mobile_e164 = '${e}'`), later: await q1(`select public.report_texts_run() is null; select count(*) from public.text_log where to_norm = '${e}' and status = 'queued'`).then(o => o.split('\n').pop()) };
      ok(!dl(rs) && rs.every(r => !r.c && J(r).ok) && (rec.after === 'stopped|stopped|0' || (k === 3 && rec.after === 'stopped|stopped|1')) && rec.later === rec.after.split('|')[2], 'stop: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
  } catch (e) { errs.push('crashed: ' + (e.stack || e)); }
  finally { try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('could not drop ' + DB); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exitCode = errs.length ? 1 : 0;
})();
