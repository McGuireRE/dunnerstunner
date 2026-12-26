// Race test for migration 110 (the sales report's ways in), on a LOCAL PostgreSQL stand-in only (never the live project). Real sessions at the
// same moment, each case on its own invented people.
//   two      two phones give one new email at once: one lead, the other phone a repeat of it, each with its own code.
//   tap      the same form sent twice at once (a double tap): one lead.
//   resend   "Send it again" holds the sign-up and then wants the email's lock, while the form for that email has the lock and wants the
//            sign-up: no deadlock, both land.
//   opened   the emailed link is opened while the same email is typed on another phone: no deadlock, both land, one lead.
//   doubt    Tim holds the person the new one shares a name with: the form waits and tries again, holding nothing he wants, and lands.
//   tim      Tim holds the known lead for good: a repeat's answers say "busy" with nothing kept, and land when he lets go.
// Control (to show the test sees a deadlock when there is one): "resend" with the form's look at the sign-up put back to a waiting lock.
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
    await copyFn('public.report_public_text_email(text,text,text)', 'rw_again_slow', [["  perform pg_advisory_xact_lock(hashtext('report-signup:' || em));", "  perform pg_sleep(0.8); perform pg_advisory_xact_lock(hashtext('report-signup:' || em));"]]);
    await copyFn('public.report_public_report(text,text)', 'rw_open_slow', [["      if was = 'busy' then", "      perform pg_sleep(0.8); if was = 'busy' then"]]);

    for (const [name, a, b] of [['two', 'Rwtwoa', 'Rwtwob'], ['tap', 'Rwtap', 'Rwtap']]) {
      const em = `rw-${name}@example.com`, rs = await race(form('rw_form_slow', a, em), form('report_public_signup', b, em)), x = rs.map(J);
      const rec = { case: name, first: res(rs[0]), second: res(rs[1]), after: await tally(em) };
      ok(!dl(rs) && x[0].ok && x[1].ok && x[0].phone !== x[1].phone && x[0].token === x[1].token && rec.after === '1|1|2|1', name + ': ' + JSON.stringify(rec)); out.cases.push(rec);
    }
    for (const [fn, k] of [['report_public_signup', '1'], ['rw_form_ctl', '2']]) {
      const em = `rw-again${k}@example.com`, first = J(await psql(form('report_public_signup', 'Rwagain', em)));
      const rs = await race(`select public.rw_again_slow('${first.phone}', 'rw-race-a', '${em}');`, form(fn, 'Rwagainb', em));
      const rec = { case: 'resend', fn, again: res(rs[0]), form: res(rs[1]) };
      if (fn === 'rw_form_ctl') { ok(dl(rs), 'control resend: the deadlock is seen: ' + JSON.stringify(rec)); out.controls.push(rec); continue; }
      rec.after = await tally(em); ok(!dl(rs) && J(rs[0]).now && J(rs[1]).ok && rec.after === '1|1|2|1', 'resend: ' + JSON.stringify(rec)); out.cases.push(rec);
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
      const em = 'rw-tim@example.com', first = J(await psql(form('report_public_signup', 'Rwtim', em))), rep = J(await psql(form('report_public_signup', 'Rwtimb', em)));
      const lead = await q1(`select lead_id from public.report_signups where id = '${first.id}'`), more = `select public.report_public_more('${rep.phone}', 'rw-race-t', '{"address": "3 Rwrace Road, Rwvale"}');`;
      const rs = await race(`begin; select 1 from public.leads where id = '${lead}' for update; select pg_sleep(6); commit; select '{"ok":true}';`, more), kept = await q1(`select address || '|' || (select coalesce(notes, '') from public.leads where id = '${lead}') from public.report_signups where id = '${rep.id}'`), again = await psql(more);
      const rec = { case: 'tim', tim: res(rs[0]), answers: res(rs[1]), kept, again: res(again), after: await q1(`select notes like '%not confirmed:%3 Rwrace Road, Rwvale.' from public.leads where id = '${lead}'`) };
      ok(!dl(rs) && J(rs[1]).reason === 'busy' && kept === '|' && J(again).ok && rec.after === 't', 'tim: ' + JSON.stringify(rec)); out.cases.push(rec);
    }
  } catch (e) { errs.push('crashed: ' + (e.stack || e)); }
  finally { try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('could not drop ' + DB); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exitCode = errs.length ? 1 : 0;
})();
