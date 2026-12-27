// Race test for migration 110 (the sales report's ways in), on a LOCAL PostgreSQL stand-in only (never the live project). Real sessions at the
// same moment, each case on its own invented people.
//   two      two phones give one new email at once: one lead, the other phone a repeat of it, each with its own code.
//   tap      the same form sent twice at once (a double tap): one lead.
//   resend   "Send it again" holds the sign-up and then wants the email's lock, while the form for that email has the lock and wants the
//            sign-up: no deadlock, both land.
//   opened   the emailed link is opened while the same email is typed on another phone: no deadlock, both land, one lead (and the first
//            phone, which has not opened the link, a repeat of it by then too).
//   doubt    Tim holds the person the new one shares a name with: the form waits and tries again, holding nothing he wants, and lands.
//   tim      Tim holds the known lead for good: a repeat's answers say "busy" with nothing kept, and land when he lets go.
//   closing  Tim closes the lead while its email is confirmed. Closed first: confirmed, still closed, and he is to be told once. Confirmed
//            first: the lead says so before it closes, and there is nothing to tell.
//   late     Tim closes the lead while the same email is typed on another phone: that one is new, with a lead of its own, never on the closed one.
//   change   the first phone changes its email while two more people give the old one: one of them has it, with a lead, the rest are repeats of
//            theirs, and the link already sent opens theirs, never the first phone's. Both ways round: the change first, and the form first.
//   swap     two phones change to each other's email at once: no deadlock, and each has a lead and a link of its own.
// Control (to show the test sees a deadlock when there is one): "resend" with "Send it again" and the form's look at the sign-up made to wait.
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
const form = (fn, last_, em) => `select public.${fn}(jsonb_build_object('first_name', 'Rwrace', 'last_name', '${last_}', 'email', '${em}', 'stamp', public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint)), 'rw-race-${++net}', false, null);`;
const tally = em => q1(`select count(*) filter (where repeat_of is null and lead_id is not null) || '|' || count(*) filter (where repeat_of is not null and lead_id is null) || '|' || count(distinct token_hash) || '|' || (select count(*) from public.leads l where exists (select 1 from public.report_signups s where s.lead_id = l.id and s.email_ask = '${em}')) from public.report_signups where email_ask = '${em}'`);

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '110_report_ways_in.sql'), 'utf8'));
    if (m.c) throw new Error('110 did not apply: ' + m.e);
    const SIG = 'public.report_public_signup(jsonb,text,boolean,text)', END = "  -- 110: an address is sent at most 3 of these a day";
    await copyFn(SIG, 'rw_form_slow', [[END, '  perform pg_sleep(0.8);\n' + END]]);
    await copyFn(SIG, 'rw_form_ctl', [['where x.id = k.id for key share nowait;', 'where x.id = k.id for key share;']]);
    const AGAIN = 'public.report_public_text_email(text,text,text)', TAKE = "      if not pg_try_advisory_xact_lock(hashtext('report-signup:' || em))";
    await copyFn(AGAIN, 'rw_again_slow', [[TAKE, '      perform pg_sleep(0.8);\n' + TAKE]]);
    await copyFn(AGAIN, 'rw_again_ctl', [[TAKE, "      perform pg_sleep(0.8); perform pg_advisory_xact_lock(hashtext('report-signup:' || em));\n" + TAKE]]);
    await copyFn(AGAIN, 'rw_change_slow', [['        mid := s.mail_id;', '        perform pg_sleep(0.8); mid := s.mail_id;']]);
    await copyFn('public.report_public_report(text,text)', 'rw_open_slow', [["      if was = 'busy' then", "      perform pg_sleep(0.8); if was = 'busy' then"]]);

    for (const [name, a, b] of [['two', 'Rwtwoa', 'Rwtwob'], ['tap', 'Rwtap', 'Rwtap']]) {
      const em = `rw-${name}@example.com`, rs = await race(form('rw_form_slow', a, em), form('report_public_signup', b, em)), x = rs.map(J);
      const rec = { case: name, first: res(rs[0]), second: res(rs[1]), after: await tally(em) };
      ok(!dl(rs) && x[0].ok && x[1].ok && x[0].phone !== x[1].phone && x[0].token === x[1].token && rec.after === '1|1|2|1', name + ': ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    for (const [fn, k] of [['report_public_signup', '1'], ['rw_form_ctl', '2']]) {
      const em = `rw-again${k}@example.com`, first = J(await psql(form('report_public_signup', 'Rwagain', em)));
      const rs = await race(`select public.${fn === 'rw_form_ctl' ? 'rw_again_ctl' : 'rw_again_slow'}('${first.phone}', 'rw-race-a', '${em}');`, form(fn, 'Rwagainb', em));
      const rec = { case: 'resend', fn, again: res(rs[0]), form: res(rs[1]) };
      if (fn === 'rw_form_ctl') { ok(dl(rs), 'control resend: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      rec.after = await tally(em); ok(!dl(rs) && J(rs[0]).now && J(rs[1]).ok && rec.after === '1|1|2|1', 'resend: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const em = 'rw-opened@example.com', first = J(await psql(form('report_public_signup', 'Rwopened', em)));
      const rs = await race(`select public.rw_open_slow('${first.token}', 'rw-race-o') - 'rows' - 'look';`, form('report_public_signup', 'Rwopenedb', em));
      const rec = { case: 'opened', open: res(rs[0]), form: res(rs[1]), after: await tally(em), email: await q1(`select count(*) from public.crm_contact_methods where value_norm = '${em}'`) };
      ok(!dl(rs) && J(rs[0]).ok && J(rs[1]).ok && rec.after === '1|2|3|1' && rec.email === '1' && J(rs[1]).token === first.token, 'opened: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const who = await q1(`insert into public.crm_contacts (kind, display_name, legal_name, first_name, last_name, lead_source, marketing_consent) values ('person', 'Rwrace Rwdoubt', 'Rwrace Rwdoubt', 'Rwrace', 'Rwdoubt', 'rw', 'unknown') returning id`), em = 'rw-doubt@example.com';
      const rs = await race(`begin; select 1 from public.crm_contacts where id = '${who}' for update; select pg_sleep(0.8); update public.crm_contacts set notes = 'rw' where id = '${who}'; commit; select '{"ok":true}';`, form('report_public_signup', 'Rwdoubt', em));
      const rec = { case: 'doubt', tim: res(rs[0]), form: res(rs[1]), after: await tally(em), asked: await q1(`select count(*) from public.person_links where doubt_contact_id = '${who}'`) };
      ok(!dl(rs) && !rs[0].c && J(rs[1]).ok && rec.after === '1|0|1|1' && rec.asked === '1', 'doubt: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const em = 'rw-tim@example.com', first = J(await psql(form('report_public_signup', 'Rwtim', em))), rep = J(await psql(form('report_public_signup', 'Rwtimb', em)));
      const lead = await q1(`select lead_id from public.report_signups where id = '${first.id}'`), more = `select public.report_public_more('${rep.phone}', 'rw-race-t', '{"address": "3 Rwrace Road, Rwvale"}');`;
      const rs = await race(`begin; select 1 from public.leads where id = '${lead}' for update; select pg_sleep(6); commit; select '{"ok":true}';`, more), kept = await q1(`select address || '|' || (select coalesce(notes, '') from public.leads where id = '${lead}') from public.report_signups where id = '${rep.id}'`), again = await psql(more);
      const rec = { case: 'tim', tim: res(rs[0]), answers: res(rs[1]), kept, again: res(again), after: await q1(`select notes like '%not confirmed:%3 Rwrace Road, Rwvale.' from public.leads where id = '${lead}'`) };
      ok(!dl(rs) && J(rs[1]).reason === 'busy' && kept === '|' && J(again).ok && rec.after === 't', 'tim: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    const AS = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, false);`;
    const shut = (lead, slow) => `${AS} begin; select public.agent_lead_close('${lead}', 'other', ''); select pg_sleep(${slow}); commit; select '{"ok":true}';`;
    const one = async (last_, em) => { const x = J(await psql(form('report_public_signup', last_, em))); x.lead = await q1(`select lead_id from public.report_signups where id = '${x.id}'`); return x; };
    for (const [name, slow] of [['closed first', true], ['confirmed first', false]]) {
      const em = `rw-close${slow ? 1 : 2}@example.com`, x = await one('Rwclose', em), open = `select public.${slow ? 'report_public_report' : 'rw_open_slow'}('${x.token}', 'rw-race-c') - 'rows' - 'look';`;
      const rs = await (slow ? race(shut(x.lead, 0.8), open) : race(open, shut(x.lead, 0))), door = J(rs[slow ? 1 : 0]);
      const after = await q1(`select (l.status = 'closed') || '|' || (s.email = '${em}') || '|' || ('tell' = any (s.mail_gave)) || '|' || (l.said like '%Confirmed their email: ${em}.') from public.report_signups s join public.leads l on l.id = s.lead_id where s.id = '${x.id}'`);
      const rec = { case: 'closing, ' + name, a: res(rs[0]), b: res(rs[1]), after, told: J(await psql(`select jsonb_build_object('n', jsonb_array_length(public.report_public_notice('${x.token}')));`)).n };
      ok(!dl(rs) && !rs[0].c && !rs[1].c && door.ok && !!door.notice === slow && after === `true|true|${slow}|true` && rec.told === (slow ? 1 : 0), 'closing: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const em = 'rw-late@example.com', x = await one('Rwlate', em), rs = await race(shut(x.lead, 0.8), form('report_public_signup', 'Rwlateb', em));
      const rec = { case: 'late', tim: res(rs[0]), form: res(rs[1]), after: await tally(em), open: await q1(`select l.status || '|' || (l.id <> '${x.lead}') from public.report_signups s join public.leads l on l.id = s.lead_id where s.id = '${J(rs[1]).id}'`) };
      ok(!dl(rs) && !rs[0].c && J(rs[1]).ok && rec.after === '2|0|2|2' && rec.open === 'open|true' && J(rs[1]).token !== x.token, 'late: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    for (const [name, k] of [['the change first', 1], ['the form first', 2]]) {
      const em = `rw-chg${k}@example.com`, to = `rw-chg${k}b@example.com`, x = await one('Rwchg', em), rep = J(await psql(form('report_public_signup', 'Rwchgr', em)));
      const change = `select public.${k === 1 ? 'rw_change_slow' : 'report_public_text_email'}('${x.phone}', 'rw-race-g', '${to}');`, f = l => form(k === 1 ? 'report_public_signup' : 'rw_form_slow', l, em);
      const a = k === 1 ? psql(change) : psql(f('Rwchga')); if (k === 1) await wait(300);
      const b = psql(f(k === 1 ? 'Rwchga' : 'Rwchgb')); if (k === 2) await wait(300);
      const c = psql(k === 1 ? f('Rwchgb') : change), rs = await Promise.all([a, b, c]);
      const old = await tally(em), link = J(await psql(`select public.report_public_report('${x.token}', 'rw-race-h') - 'rows' - 'look';`));
      const rec = { case: 'change, ' + name, a: res(rs[0]), b: res(rs[1]), c: res(rs[2]), old, moved: await tally(to), link: link.ok,
        theirs: await q1(`select (s.id = '${rep.id}') || '|' || (s.lead_id <> '${x.lead}') from public.report_signups s where s.email = '${em}'`), first: await q1(`select email_ask || '|' || (email is null) || '|' || (lead_id = '${x.lead}') from public.report_signups where id = '${x.id}'`),
        tied: await q1(`select count(*) from public.report_signups where email_ask = '${em}' and repeat_of is distinct from '${rep.id}' and id <> '${rep.id}'`), same: rs.map(J).filter(y => y.phone).every(y => y.token === x.token) };
      ok(!dl(rs) && rs.every(r => J(r).ok) && rec.old === '1|2|3|1' && rec.moved === '1|0|1|1' && link.ok && rec.theirs === 'true|true' && rec.first === to + '|true|true' && rec.tied === '0' && rec.same, 'change: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    {
      const [ea, eb] = ['rw-swapa@example.com', 'rw-swapb@example.com'], x = await one('Rwswapa', ea), y = await one('Rwswapb', eb);
      const go = (who, em) => `select public.rw_again_slow('${who.phone}', 'rw-race-s', '${em}');`, rs = await race(go(x, eb), go(y, ea), 100);
      const seen = await Promise.all(rs.map(r => psql(`select public.report_public_report('${J(r).token}', 'rw-race-s') - 'rows' - 'look';`)));
      const rec = { case: 'swap', a: res(rs[0]), b: res(rs[1]), after: await q1(`select string_agg(email_ask || ':' || (lead_id is not null) || ':' || (email_proven_at is not null), '|' order by email_ask) || '|' || count(distinct lead_id) || '|' || count(distinct email_token_hash) from public.report_signups where email_ask in ('${ea}', '${eb}') and repeat_of is null`) };
      ok(!dl(rs) && J(rs[0]).now && J(rs[1]).now && J(rs[0]).token !== J(rs[1]).token && seen.every(s => J(s).ok) && rec.after === `${ea}:true:true|${eb}:true:true|2|2`, 'swap: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
  } catch (e) { errs.push('crashed: ' + (e.stack || e)); }
  finally { try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('could not drop ' + DB); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exitCode = errs.length ? 1 : 0;
})();
