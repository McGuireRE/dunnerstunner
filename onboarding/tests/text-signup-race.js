// Race test for migration 078 (the sale texts' own sign-up), on a LOCAL PostgreSQL stand-in only (never the live project). Real sessions
// at the same moment. 078's lock order: the number's advisory lock, the sign-up row, the advisory lock report-texts:<id>, the request
// rows, the log rows, and the day's limit (report-text-cap) last; the form never waits for a sign-up or request row.
//   a   two sends at once for one number (the first held 0.8 s just after it makes the sign-up): one sign-up, one text, the same answer.
//   b   the form for a number whose first text is owed, while the morning's run holds that sign-up (0.8 s) and is about to ask for the
//       day's limit, on a day whose 200 are used: no deadlock, the form answers at once, nothing is sent twice.
//   c   the tap that makes the person and lead, while Tim holds the person it may be the same as (his "Same person" takes that record for
//       update) and their open lead, and then goes on to change both: no deadlock, both finish, one new person and one lead.
//   d   the tap while the same number's form is being filled in again: no deadlock, one text in all.
//   e   a checked number written onto one sign-up (report_text_proven) while the form makes a sign-up with that number: no deadlock and no
//       error, one sign-up a number.
//   f   the report opened twice at once for the first time: one person, one lead.
// Controls: a without the number's lock must fail (the table's own rule refuses the second), and b with the form waiting for the row and
// asking for the limit first must deadlock, so the test sees each when there is one.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default tx077: the chain with 068, 069, 071, 072, 076 and 077), applies 078,
// then invented sign-ups (Rbrace names, 029 9999 0xxx mobiles). Nothing is texted or emailed.
// Run: TZ=Pacific/Auckland node onboarding/tests/text-signup-race.js   (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'tx077', DB = 'surace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = (sql) => new Promise((res) => { const t0 = Date.now(), p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim(), ms: Date.now() - t0 })); p.stdin.end(sql); });
const errs = [], out = { cases: {}, controls: {} }; const ok = (c, m) => { if (!c) errs.push(m); };
const wait = ms => new Promise(r => setTimeout(r, ms));
const dl = rs => rs.some(r => /deadlock/i.test(r.e));
const race = async (...sqls) => { const ps = []; for (const s of sqls) { ps.push(psql(s)); await wait(300); } return Promise.all(ps); };
const one = async sql => { const r = await psql(sql); if (r.c) throw new Error(sql + ': ' + r.e); return r.o; };
// a copy of a function under a new name, with its body changed (the sleep that holds a lock, or a safeguard taken out)
const copyFn = async (sig, name, edits) => {
  let def = await one(`select pg_get_functiondef('${sig}'::regprocedure)`);
  def = def.replace(sig.slice(0, sig.indexOf('(')) + '(', 'public.' + name + '(');
  for (const [from, to] of edits) { if (def.split(from).length !== 2) throw new Error(name + ': not found once: ' + from); def = def.replace(from, () => to); }
  await one(def + ';');
};
const SIG = 'public.report_public_text_signup(jsonb,text,boolean,text)';
const form = (fn, num, net, name) => `select public.${fn}(jsonb_build_object('first_name', 'Rbrace', 'last_name', '${name}', 'mobile', '${num}', 'suburbs', jsonb_build_array('Rbvale'), 'stamp', public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint)), '${net}');`;
const e164 = num => '+64' + num.replace(/ /g, '').slice(1), norm = num => num.replace(/ /g, '');
const counts = async num => (await one(`select (select count(*) from public.report_signups where mobile_norm = '${norm(num)}' and email is null) || ',' || (select count(*) from public.text_log where to_norm = '${e164(num)}' and status <> 'failed');`));

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '078_text_signup.sql'), 'utf8'));
    if (m.c) throw new Error('078 did not apply: ' + m.e);
    await one(`update public.offer_settings set texts_on = true, texts_replies_clean_at = now() where id;
      insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rbvale', (now() at time zone 'Pacific/Auckland')::date - 3, 612000, 'other', '21 Rbrace Street', 24, now() - interval '3 hours');
      select public.report_cache_fresh();`);
    const NUMLOCK = "perform pg_advisory_xact_lock(hashtext('report-text-signup:' || e164));";
    const MADE = "act := 'first';\n      end if;\n      -- 071:";
    await copyFn(SIG, 'rbrace_form_slow', [[MADE, "act := 'first'; perform pg_sleep(0.8);\n      end if;\n      -- 071:"]]);
    await copyFn(SIG, 'rbrace_form_nolock', [[NUMLOCK, ''], [MADE, "act := 'first'; perform pg_sleep(0.8);\n      end if;\n      -- 071:"]]);
    await copyFn(SIG, 'rbrace_form_waits', [[NUMLOCK, NUMLOCK + ' cap := public.report_text_cap();'], ['x.opened_at is null for update skip locked;', 'x.opened_at is null for update;']]);
    await copyFn('public.report_texts_run()', 'rbrace_run_slow', [["  if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if;", "  if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if; perform pg_sleep(0.8);"]]);
    await copyFn('public.report_public_text_open(text,text)', 'rbrace_open_slow', [['perform 1 from public.report_signups where id = s.id for update;', 'perform 1 from public.report_signups where id = s.id for update; perform pg_sleep(0.8);']]);
    await copyFn('public.report_public_report(text,text)', 'rbrace_report_slow', [['perform public.report_signup_join(s.id);', 'perform public.report_signup_join(s.id); perform pg_sleep(0.8);']]);
    const same = rs => rs.every(r => { const j = JSON.parse(r.o || '{}'); return r.c === 0 && j.ok === true; });

    // a: two sends at once
    let rs = await race(form('rbrace_form_slow', '029 9999 0101', 'rb-su-a1', 'Caseone'), form('report_public_text_signup', '029 9999 0101', 'rb-su-a2', 'Casetwo'));
    out.cases.a = { deadlock: dl(rs), same: same(rs), rows: await counts('029 9999 0101'), texts: rs.map(r => !!JSON.parse(r.o).send) };
    ok(!dl(rs) && same(rs) && out.cases.a.rows === '1,1' && out.cases.a.texts.join() === 'true,false', 'a: one sign-up and one text from two sends: ' + JSON.stringify(out.cases.a) + rs.map(r => r.e).join(' '));
    rs = await race(form('rbrace_form_nolock', '029 9999 0102', 'rb-su-a3', 'Caseone'), form('rbrace_form_nolock', '029 9999 0102', 'rb-su-a4', 'Casetwo'));
    out.controls.a = rs.map(r => (/duplicate key/.test(r.e) ? 'refused' : 'went')).join();
    ok(out.controls.a === 'went,refused', 'control a: without the lock the second fails: ' + out.controls.a);

    // b: the form and the morning's run, the day's 200 used up
    await one(form('report_public_text_signup', '029 9999 0103', 'rb-su-b1', 'Caseowed') + `update public.text_log set status = 'failed', error = 'Not sent: rb' where to_norm = '${e164('029 9999 0103')}';
      insert into public.text_log (to_norm, body, purpose, status) select '+642999990999', 'rb', 'rb_test', 'queued' from generate_series(1, 200);`);
    rs = await race('select public.rbrace_run_slow();', form('report_public_text_signup', '029 9999 0103', 'rb-su-b2', 'Caseowed'));
    out.cases.b = { deadlock: dl(rs), form: JSON.parse(rs[1].o || '{}'), form_ms: rs[1].ms, run: JSON.parse(rs[0].o || '{}').texts };
    ok(!dl(rs) && same([rs[1]]) && out.cases.b.form.later === true && Array.isArray(out.cases.b.run) && out.cases.b.run.length === 0 && await counts('029 9999 0103') === '1,0', 'b: the form while the run holds the sign-up: ' + JSON.stringify(out.cases.b) + rs.map(r => r.e).join(' '));
    await one("delete from public.offer_hits where kind like 'report_text%'");
    rs = await race('select public.rbrace_run_slow();', form('rbrace_form_waits', '029 9999 0103', 'rb-su-b3', 'Caseowed'));
    out.controls.b = dl(rs) ? 'deadlock' : 'none';
    ok(out.controls.b === 'deadlock', 'control b: the form waiting for the row with the limit held deadlocks: ' + JSON.stringify(rs.map(r => [r.c, r.e.slice(0, 200)])));
    await one("delete from public.text_log where purpose = 'rb_test'; delete from public.offer_hits where kind like 'report%';");
    rs = await race('select public.rbrace_run_slow();', form('report_public_text_signup', '029 9999 0103', 'rb-su-b4', 'Caseowed'));
    out.cases.b2 = { deadlock: dl(rs), rows: await counts('029 9999 0103') };
    ok(!dl(rs) && same([rs[1]]) && out.cases.b2.rows === '1,1', 'b: with room, the run sends it and the form does not send it again: ' + JSON.stringify(out.cases.b2) + rs.map(r => r.e).join(' '));

    // c: the tap while Tim has the lead of the person it may be the same as
    await one(`insert into public.crm_contacts (id, kind, display_name, legal_name, relationship) values ('00000000-0000-4000-8000-0000000000c1', 'person', 'Rbrace Casetap', 'Rbrace Casetap', 'lead');
      insert into public.leads (id, kind, place, came_from, said, contact_id) values ('00000000-0000-4000-8000-0000000000d1', 'buyer', '', 'Phone', 'Rb', '00000000-0000-4000-8000-0000000000c1');`);
    const sent = JSON.parse(await one(form('report_public_text_signup', '029 9999 0104', 'rb-su-c1', 'Casetap')));
    const code = /\?s=([A-Za-z0-9_-]{12}) /.exec(sent.send.body)[1];
    const tap = `do $x$ declare j jsonb; begin j := public.report_public_text_open('${code}', 'rb-su-c1'); if j->>'ok' <> 'true' then raise exception 'closed %', j; end if; j := public.report_public_report(j->>'token', 'rb-su-c1'); if j->>'ok' <> 'true' then raise exception 'not open %', j; end if; end $x$; select 'ok';`;
    rs = await race(`begin; select 1 from public.leads where id = '00000000-0000-4000-8000-0000000000d1' for update; select 1 from public.crm_contacts where id = '00000000-0000-4000-8000-0000000000c1' for update; select pg_sleep(1);
      update public.leads set said = 'Rb changed' where id = '00000000-0000-4000-8000-0000000000d1'; update public.crm_contacts set notes = 'Rb changed' where id = '00000000-0000-4000-8000-0000000000c1'; commit;`, tap);
    out.cases.c = { deadlock: dl(rs), codes: rs.map(r => r.c), made: await one(`select count(distinct s.contact_id) || ',' || count(distinct s.lead_id) || ',' || bool_and(x.doubt_contact_id = '00000000-0000-4000-8000-0000000000c1') from public.report_signups s join public.person_links x on x.source = 'lead' and x.source_id = s.lead_id where s.mobile_norm = '02999990104'`) };
    ok(!dl(rs) && rs.every(r => r.c === 0) && out.cases.c.made === '1,1,true', 'c: the tap while Tim is on their lead: ' + JSON.stringify(out.cases.c) + rs.map(r => r.e).join(' '));

    // d: the tap while the form is filled in again with the same number
    const s4 = JSON.parse(await one(form('report_public_text_signup', '029 9999 0105', 'rb-su-d1', 'Casetwice'))), code4 = /\?s=([A-Za-z0-9_-]{12}) /.exec(s4.send.body)[1];
    rs = await race(`select public.rbrace_open_slow('${code4}', 'rb-su-d1');`, form('report_public_text_signup', '029 9999 0105', 'rb-su-d2', 'Casetwice'));
    out.cases.d = { deadlock: dl(rs), rows: await counts('029 9999 0105') };
    ok(!dl(rs) && same(rs) && out.cases.d.rows === '1,1', 'd: the tap and the form together: ' + JSON.stringify(out.cases.d) + rs.map(r => r.e).join(' '));

    // f: opened twice at once for the first time
    const tk = JSON.parse(rs[0].o).token;
    rs = await race(`select public.rbrace_report_slow('${tk}', 'rb-su-f1')->>'ok';`, `select public.report_public_report('${tk}', 'rb-su-f2')->>'ok';`);
    out.cases.f = { deadlock: dl(rs), ok: rs.map(r => r.o).join(), made: await one("select (select count(*) from public.crm_contacts where display_name = 'Rbrace Casetwice') || ',' || (select count(*) from public.leads l join public.crm_contacts c on c.id = l.contact_id where c.display_name = 'Rbrace Casetwice')") };
    ok(!dl(rs) && out.cases.f.ok === 'true,true' && out.cases.f.made === '1,1', 'f: opened twice at once: ' + JSON.stringify(out.cases.f) + rs.map(r => r.e).join(' '));

    // e: a checked number written onto one sign-up while the form makes another with it
    await one(`update public.report_texts set mobile = '029 9999 0106', mobile_e164 = '+642999990106', status = 'checked', checked_at = now(), proven_at = null where signup_id = (select id from public.report_signups where mobile_norm = '02999990105');`);
    const req = await one("select id from public.report_texts where mobile_e164 = '+642999990106'");
    await one(`update public.report_texts set mobile_e164 = '+642999990107' where id = '${req}'`);   // (so the form finds no request with the number, and makes one)
    rs = await race(form('rbrace_form_slow', '029 9999 0106', 'rb-su-e1', 'Casemove'), `select public.report_text_proven('${req}');`);
    out.cases.e = { deadlock: dl(rs), proven: rs[1].o, rows: await counts('029 9999 0106'), kept: await one("select count(*) from public.report_signups where mobile_norm = '02999990105'") };
    ok(!dl(rs) && same([rs[0]]) && rs[1].c === 0 && rs[1].o === 't' && out.cases.e.rows === '1,1' && out.cases.e.kept === '1', 'e: a number moved onto one the form is making: ' + JSON.stringify(out.cases.e) + rs.map(r => r.e).join(' '));
  } catch (e) { errs.push('threw: ' + String(e && e.stack || e)); }
  finally { try { execFileSync(D0, [...DA, '--if-exists', '--force', DB], { cwd: '/tmp' }); } catch (e) { errs.push('drop: ' + e.message); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exit(errs.length ? 1 : 0);
})();
