// Race test for migrations 078 (the sale texts' own sign-up) and 079 (its address questions), on a LOCAL PostgreSQL stand-in only (never the live project). Real sessions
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
//   f   the first text's link opened twice at once for the first time: one person, one lead.
//   g   the emailed link opened while Tim has that lead and person open and then changes both, in either order; while he says "Same person";
//       and while he keeps them longer than the tries last (told "busy", nothing kept, and the next open does it).
//   h   the emailed link opened twice at once: proven once, one email row, both get the report.
//   i   two sign-ups' links to one email opened at once: one has it, both reports open, Tim is asked "Same person?" once.
//   j   the emailed link opened while another email is asked for from the phone; and while the emailed report's own sign-up with that
//       email is opened for the first time: no deadlock.
//   k   the morning's run holds a sign-up owed its first text while that number turns its texts on through another sign-up: none goes.
//   l   "Ask Tim to call me" tapped twice at once, once the last ask is finished: Tim is told once, one step.
//   m   asked again while Tim is ticking the last ask's step: no deadlock, Tim is told, one step.
//   n   Tim turns texts back on while a STOP reply from that number comes in, either first, and while the reader changes suburbs on their page:
//       no deadlock. A STOP he had not seen stands, whichever was first.
//   o   his page opened, then a STOP (the first, or one more while stopped already), then his tap: refused, and the next run texts nobody.
//   p   his tap waits for the sign-up's row while a STOP comes in and is kept: refused.
//   q   a STOP whose transaction began before his tap and got the number's lock after it: the number stays stopped.
//   r   (079) two answers at once: the same one tapped twice (kept once, one line), two different ones (the later kept, a line each), and an
//       answer beside the address (both kept): no deadlock.
//   s   (079) an answer while Tim has their lead, or them, and then changes both: no deadlock, his change and the answer both kept; and while he
//       keeps them longer than the tries last: told "busy", nothing kept, and the next try does it.
// Controls: a without the number's lock must fail (the table's own rule refuses the second), and b with the form waiting for the row and
// asking for the limit first must deadlock, and g with waits instead of tries must deadlock, so the test sees each when there is one; and
// o and p with the stop his page showed not compared, and q with the lift dated now, must lose the STOP, as they did before; and r without the sign-up's row held must write the line twice.
// Before 079 goes on: 078's own function given 079's answers takes the call and drops them (a new page and door on an older database).
// Makes a scratch database from the stand-in (SR_TEMPLATE, default tx077: the chain with 068, 069, 071, 072, 076 and 077), applies 078 and 079,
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
    const onto079 = async () => { const m9 = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '079_address_questions.sql'), 'utf8')); if (m9.c) throw new Error('079 did not apply: ' + m9.e); };
    await one(`update public.offer_settings set texts_on = true, texts_replies_clean_at = now() where id;
      insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell, created_at) values ('Rbvale', (now() at time zone 'Pacific/Auckland')::date - 3, 612000, 'other', '21 Rbrace Street', 24, now() - interval '3 hours');
      select public.report_cache_fresh();`);
    // 078 alone, given 079's answers; then 079 on top, and every case below is with it
    {
      const s0 = JSON.parse(await one(form('report_public_text_signup', '029 9999 0100', 'rb-su-0', 'Casebefore'))), r0 = JSON.parse(await one(`select public.report_public_text_open('${/\?s=([A-Za-z0-9_-]{12}) /.exec(s0.send.body)[1]}', 'rb-su-0');`));
      const said0 = "select l.said || l.kind || l.status from public.leads l join public.report_signups s on s.lead_id = l.id where s.mobile_norm = '02999990100'", was = await one(said0);
      const got = JSON.parse(await one(`select public.report_public_more('${r0.token}', 'rb-su-0', '{"own": "here", "own_in": "Rbvale", "away": "yes"}');`));
      out.cases.before = { ok: got.ok, more: got.more, same: await one(said0) === was };
      ok(got.ok === true && !('own' in got.more) && !('own' in r0.more) && out.cases.before.same, 'before 079: its answers are dropped and nothing else happens: ' + JSON.stringify(out.cases.before));
      await onto079();
    }
    const NUMLOCK = "perform pg_advisory_xact_lock(hashtext('report-text-signup:' || e164));";
    const MADE = "act := 'first';\n        end if;\n      end if;\n";
    const SLOW = MADE.replace(';', '; perform pg_sleep(0.8);');
    await copyFn(SIG, 'rbrace_form_slow', [[MADE, SLOW]]);
    await copyFn(SIG, 'rbrace_form_nolock', [[NUMLOCK, ''], [MADE, SLOW]]);
    await copyFn(SIG, 'rbrace_form_waits', [[NUMLOCK, NUMLOCK + ' cap := public.report_text_cap();'], ['x.opened_at is null for update skip locked;', 'x.opened_at is null for update;']]);
    await copyFn('public.report_texts_run()', 'rbrace_run_slow', [["  if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if;", "  if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if; perform pg_sleep(0.8);"]]);
    await copyFn('public.report_public_text_open(text,text)', 'rbrace_open_slow', [['select * into r from public.report_texts where id = r.id; select * into s', 'perform pg_sleep(0.8); select * into r from public.report_texts where id = r.id; select * into s']]);
    await copyFn('public.report_public_report(text,text)', 'rbrace_report_slow', [['perform public.report_signup_join(s.id);', 'perform public.report_signup_join(s.id); perform pg_sleep(0.8);']]);
    // the emailed link's first open, holding what it took for 0.8 s; and, for the control, waiting for Tim's rows instead of trying again
    const HELD = "      em := s.email_ask;";
    await copyFn('public.report_email_proven(uuid,text)', 'rbrace_proven_slow', [['\n  -- on the sign-up: unless', '\n  perform pg_sleep(0.8);\n  -- on the sign-up: unless']]);
    await copyFn('public.report_public_report(text,text)', 'rbrace_email_slow', [['public.report_email_proven(', 'public.rbrace_proven_slow(']]);
    let waits = (await one("select pg_get_functiondef('public.report_email_proven(uuid,text)'::regprocedure)")).replace('public.report_email_proven(', 'public.rbrace_proven_waits(').replace(/ nowait/g, '');
    if (waits.split(HELD).length !== 2) throw new Error('not found once: ' + HELD);
    await one(waits + ';');
    await copyFn('public.report_public_report(text,text)', 'rbrace_email_waits', [['public.report_email_proven(', 'public.rbrace_proven_waits(']]);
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

    // f: the first text's link opened twice at once, for the first time
    const s6 = JSON.parse(await one(form('report_public_text_signup', '029 9999 0108', 'rb-su-f1', 'Caseboth'))), code6 = /\?s=([A-Za-z0-9_-]{12}) /.exec(s6.send.body)[1];
    rs = await race(`select public.rbrace_open_slow('${code6}', 'rb-su-f1')->>'ok';`, `select public.report_public_text_open('${code6}', 'rb-su-f2')->>'ok';`);
    out.cases.f = { deadlock: dl(rs), ok: rs.map(r => r.o).join(), made: await one("select (select count(*) from public.crm_contacts where display_name = 'Rbrace Caseboth') || ',' || (select count(*) from public.leads l join public.crm_contacts c on c.id = l.contact_id where c.display_name = 'Rbrace Caseboth')") };
    ok(!dl(rs) && out.cases.f.ok === 'true,true' && out.cases.f.made === '1,1', 'f: opened twice at once: ' + JSON.stringify(out.cases.f) + rs.map(r => r.e).join(' '));

    // e: a checked number written onto one sign-up while the form makes another with it
    await one(`update public.report_texts set mobile = '029 9999 0106', mobile_e164 = '+642999990106', status = 'checked', checked_at = now(), proven_at = null where signup_id = (select id from public.report_signups where mobile_norm = '02999990105');`);
    const req = await one("select id from public.report_texts where mobile_e164 = '+642999990106'");
    await one(`update public.report_texts set mobile_e164 = '+642999990107' where id = '${req}'`);   // (so the form finds no request with the number, and makes one)
    rs = await race(form('rbrace_form_slow', '029 9999 0106', 'rb-su-e1', 'Casemove'), `select public.report_text_proven('${req}');`);
    out.cases.e = { deadlock: dl(rs), proven: rs[1].o, rows: await counts('029 9999 0106'), kept: await one("select count(*) from public.report_signups where mobile_norm = '02999990105'") };
    ok(!dl(rs) && same([rs[0]]) && rs[1].c === 0 && rs[1].o === 't' && out.cases.e.rows === '1,1' && out.cases.e.kept === '1', 'e: a number moved onto one the form is making: ' + JSON.stringify(out.cases.e) + rs.map(r => r.e).join(' '));

    // ── the emailed link ──
    let nth = 0;
    const reader = async (name, email) => {   // someone whose texts are on, who has asked for the report by email
      const num = '029 9999 02' + String(++nth).padStart(2, '0'), s = JSON.parse(await one(form('report_public_text_signup', num, 'rb-em-' + nth, name)));
      const r = JSON.parse(await one(`select public.report_public_text_open('${/\?s=([A-Za-z0-9_-]{12}) /.exec(s.send.body)[1]}', 'rb-em-${nth}');`));
      const e = email && JSON.parse(await one(`select public.report_public_text_email('${r.token}', 'rb-em-${nth}', '${email}');`));
      const [id, contact, lead] = (await one(`select id || ',' || contact_id || ',' || lead_id from public.report_signups where mobile_norm = '${norm(num)}'`)).split(',');
      return { id, contact, lead, phone: r.token, mail: e && e.token };
    };
    const open = (tk, fn = 'report_public_report') => `select j->>'ok' || ',' || coalesce(jsonb_typeof(j->'rows'), '-') || ',' || coalesce(j->>'reason', '-') from public.${fn}('${tk}', 'rb-em') j;`;
    const state = async (p, em) => one(`select coalesce(s.email, '-') || ',' || (s.email_proven_at is not null) || ',' || (select count(*) from public.crm_contact_methods m where m.contact_id = s.contact_id and m.kind = 'email' and m.value_norm = '${em}')
      || ',' || (select count(*) from public.leads l where l.id = s.lead_id and l.said like '%opened it: ${em}.') from public.report_signups s where s.id = '${p.id}'`);
    const lead = p => `select 1 from public.leads where id = '${p.lead}' for update;`, person = p => `select 1 from public.crm_contacts where id = '${p.contact}' for update;`;
    const change = p => `update public.crm_contacts set notes = 'Rb changed' where id = '${p.contact}'; update public.leads set notes = 'Rb changed' where id = '${p.lead}';`;

    // g: Tim has the lead, or the person, first
    out.cases.g = {};
    for (const [k, first] of [['lead', lead], ['person', person]]) {
      const p = await reader('Caseg' + k, `rb-g-${k}@example.com`);
      rs = await race(`begin; ${first(p)} select pg_sleep(1); ${change(p)} commit;`, open(p.mail));
      out.cases.g[k] = { deadlock: dl(rs), codes: rs.map(r => r.c).join(), open: rs[1].o, state: await state(p, `rb-g-${k}@example.com`) };
      ok(!dl(rs) && out.cases.g[k].codes === '0,0' && rs[1].o === 'true,array,-' && out.cases.g[k].state === `rb-g-${k}@example.com,true,1,1`, 'g: Tim has the ' + k + ' first: ' + JSON.stringify(out.cases.g[k]) + rs.map(r => r.e).join(' '));
    }
    let p = await reader('Caseglong', 'rb-g-long@example.com');
    rs = await race(`begin; ${lead(p)} select pg_sleep(4.5); ${change(p)} commit;`, open(p.mail));
    out.cases.g.long = { deadlock: dl(rs), open: rs[1].o, ms: rs[1].ms, state: await state(p, 'rb-g-long@example.com'), again: await one(open(p.mail)), after: await state(p, 'rb-g-long@example.com') };
    ok(!dl(rs) && rs[1].o === 'false,-,busy' && rs[1].ms < 4000 && out.cases.g.long.state === '-,false,0,0' && out.cases.g.long.again === 'true,array,-' && out.cases.g.long.after === 'rb-g-long@example.com,true,1,1', 'g: kept longer than the tries: ' + JSON.stringify(out.cases.g.long) + rs.map(r => r.e).join(' '));
    // "Same person": yes, said while it is opened
    p = await reader('Casegsame', 'rb-g-same@example.com');
    const kept = await one(`insert into public.crm_contacts (kind, display_name, relationship) values ('person', 'Rbrace Kept', 'lead') returning id;`);
    const lk = await one(`update public.person_links set doubt = 'Rb', doubt_contact_id = '${kept}' where source = 'lead' and source_id = '${p.lead}' returning id;`);
    const agent = await one("select json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text");
    rs = await race(`begin; select set_config('request.jwt.claims', '${agent}', true); select 1 from public.person_links where id = '${lk}' for update; select pg_sleep(1); select 1 from public.agent_person_link_resolve('${lk}', true); commit;`, open(p.mail));
    out.cases.g.same = { deadlock: dl(rs), codes: rs.map(r => r.c).join(), open: rs[1].o, on: await one(`select (s.contact_id = '${kept}') || ',' || (select count(*) from public.crm_contact_methods m where m.contact_id = '${kept}' and m.value_norm = 'rb-g-same@example.com') from public.report_signups s where s.id = '${p.id}'`) };
    ok(!dl(rs) && out.cases.g.same.codes === '0,0' && rs[1].o === 'true,array,-' && out.cases.g.same.on === 'true,1', 'g: "Same person" at the same moment: ' + JSON.stringify(out.cases.g.same) + rs.map(r => r.e).join(' '));
    p = await reader('Casegctl', 'rb-g-ctl@example.com');
    rs = await race(`begin; ${person(p)} select pg_sleep(1); ${change(p)} commit;`, open(p.mail, 'rbrace_email_waits'));
    out.controls.g = dl(rs) ? 'deadlock' : 'none';
    ok(out.controls.g === 'deadlock', 'control g: waiting for Tim\'s rows deadlocks: ' + JSON.stringify(rs.map(r => [r.c, r.e.slice(0, 200)])));

    // h: the same link twice at once
    p = await reader('Caseh', 'rb-h@example.com');
    rs = await race(open(p.mail, 'rbrace_email_slow'), open(p.mail));
    out.cases.h = { deadlock: dl(rs), open: rs.map(r => r.o), state: await state(p, 'rb-h@example.com') };
    ok(!dl(rs) && rs.every(r => r.o === 'true,array,-') && out.cases.h.state === 'rb-h@example.com,true,1,1', 'h: opened twice at once: ' + JSON.stringify(out.cases.h) + rs.map(r => r.e).join(' '));

    // i: two sign-ups, one email
    const a = await reader('Caseione', 'rb-i@example.com'), b = await reader('Caseitwo', 'rb-i@example.com');
    rs = await race(open(a.mail, 'rbrace_email_slow'), open(b.mail));
    out.cases.i = { deadlock: dl(rs), open: rs.map(r => r.o), a: await state(a, 'rb-i@example.com'), b: await state(b, 'rb-i@example.com'), asked: await one(`select string_agg(source_id || '>' || doubt_contact_id, ' ') from public.person_links where doubt is not null and source_id in ('${a.lead}', '${b.lead}')`) };
    ok(!dl(rs) && rs.every(r => r.o === 'true,array,-') && out.cases.i.a === 'rb-i@example.com,true,1,1' && out.cases.i.b === '-,true,1,1' && out.cases.i.asked === b.lead + '>' + a.contact, 'i: two sign-ups, one email: ' + JSON.stringify(out.cases.i) + rs.map(r => r.e).join(' '));

    // j: another email asked for from the phone while the first is opened; and the emailed report's own sign-up with that email
    p = await reader('Casej', 'rb-j@example.com');
    rs = await race(open(p.mail, 'rbrace_email_slow'), `select public.report_public_text_email('${p.phone}', 'rb-em', 'rb-j2@example.com')->>'open';`);
    out.cases.j = { deadlock: dl(rs), open: rs.map(r => r.o), state: await state(p, 'rb-j@example.com') };
    ok(!dl(rs) && rs[0].o === 'true,array,-' && rs[1].o === 'true' && out.cases.j.state === 'rb-j@example.com,true,1,1', 'j: another email asked for meanwhile: ' + JSON.stringify(out.cases.j) + rs.map(r => r.e).join(' '));
    p = await reader('Casejform', 'rb-j3@example.com');
    const mailed = JSON.parse(await one(`select public.report_public_signup(jsonb_build_object('first_name', 'Rbrace', 'last_name', 'Casejother', 'email', 'rb-j3@example.com', 'stamp', public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint)), 'rb-em-j');`));
    rs = await race(open(mailed.token, 'rbrace_report_slow'), open(p.mail));
    out.cases.j2 = { deadlock: dl(rs), open: rs.map(r => r.o), state: await state(p, 'rb-j3@example.com'), asked: await one(`select count(*) from public.person_links where source_id = '${p.lead}' and doubt like 'Same email as Rbrace Casejother%'`) };
    ok(!dl(rs) && rs.every(r => r.o === 'true,array,-') && out.cases.j2.state === '-,true,1,1' && out.cases.j2.asked === '1', 'j: the emailed sign-up opened meanwhile: ' + JSON.stringify(out.cases.j2) + rs.map(r => r.e).join(' '));
    // k: the morning's run holds a sign-up owed its first text; meanwhile that number turns its texts on through another sign-up
    const owed = async (num, n) => one(form('report_public_text_signup', num, 'rb-su-k' + n, 'Casek') + `update public.text_log set status = 'failed', error = 'Not sent: rb' where to_norm = '${e164(num)}';
      with s as (insert into public.report_signups (token_hash, first_name, last_name, email, via, net_hash) values (md5('rb-k${n}') || md5('rb-kk${n}'), 'Rbrace', 'Casekother', 'rb-k${n}@example.com', 'online', repeat('b', 64)) returning id)
      insert into public.report_texts (signup_id, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at, seen_to) select id, 'Rbvale', array['Rbvale'], '${num}', '${e164(num)}', 'waiting', 'Rb words', now(), now() from s;`);
    await one("delete from public.offer_hits where kind like 'report%'");
    await owed('029 9999 0131', 1);
    rs = await race('select public.rbrace_run_slow();', `update public.report_texts set status = 'checked', checked_at = now() where mobile_e164 = '${e164('029 9999 0131')}' and suburb = 'Rbvale' and signup_id = (select id from public.report_signups where email = 'rb-k1@example.com');`);
    out.cases.k = { deadlock: dl(rs), rows: await counts('029 9999 0131') };
    ok(!dl(rs) && rs.every(r => r.c === 0) && out.cases.k.rows === '1,0', 'k: on through another sign-up meanwhile, no first text: ' + JSON.stringify(out.cases.k) + rs.map(r => r.e).join(' '));
    await owed('029 9999 0132', 2);
    rs = await race('select public.rbrace_run_slow();', 'select 1;');
    out.controls.k = await counts('029 9999 0132');
    ok(out.controls.k === '1,1', 'control k: with nothing changed meanwhile it goes: ' + out.controls.k);

    // l: "Ask Tim to call me" tapped twice at once, after the last ask was finished; and m: while Tim is ticking that ask's step
    p = await reader('Casel', 'rb-l@example.com');
    const asks = `select coalesce(public.report_public_more('${p.phone}', 'rb-l', '{"call": "true"}')->>'call_new', 'silent');`;
    ok(await one(asks) === 'true' && await one(asks) === 'silent', 'l: asked once');
    await one(`update public.report_signups set call_asked_at = now() - interval '2 days' where lead_id = '${p.lead}'; update public.crm_tasks set created_at = now() - interval '3 days', done_at = now() - interval '1 day' where lead_id = '${p.lead}' and done_at is null; update public.crm_tasks set done_at = now() where lead_id = '${p.lead}' and done_at is null;`);
    rs = await race(`begin; ${asks} select pg_sleep(0.8); commit;`, asks);
    out.cases.l = { deadlock: dl(rs), told: rs.map(r => r.o.trim()), open: await one(`select count(*) from public.crm_tasks where lead_id = '${p.lead}' and done_at is null`) };
    ok(!dl(rs) && out.cases.l.told.join() === 'true,silent' && out.cases.l.open === '1', 'l: tapped twice at once: Tim told once, one step: ' + JSON.stringify(out.cases.l) + rs.map(r => r.e).join(' '));
    rs = await race(`begin; select 1 from public.leads where id = '${p.lead}' for update; update public.crm_tasks set done_at = clock_timestamp() where lead_id = '${p.lead}' and done_at is null; select pg_sleep(0.8); commit;`, asks);
    out.cases.m = { deadlock: dl(rs), told: rs[1].o, open: await one(`select count(*) from public.crm_tasks where lead_id = '${p.lead}' and done_at is null`) };
    ok(!dl(rs) && rs.every(r => r.c === 0) && out.cases.m.told === 'true' && out.cases.m.open === '1', 'm: asked again while Tim ticks the last one: told, one step: ' + JSON.stringify(out.cases.m) + rs.map(r => r.e).join(' '));

    // n: Tim turns texts back on while a STOP reply comes in. His page hands back the stop it was showing (agent_report_signups' stop_mark)
    p = await reader('Casen');
    const [to, first] = (await one(`select mobile_e164 || ' ' || (select g.id from public.text_log g where g.ref_id = x.id and g.purpose = 'report_first') from public.report_texts x where signup_id = '${p.id}'`)).split(' ');
    const tim = `select set_config('request.jwt.claims', '${agent}', false); `, last = s => s.split('\n').pop();
    const shown = async () => last(await one(tim + `select public.agent_report_signups('${p.lead}')->0->'texts'->>'stop_mark';`));   // what Tim's page is showing now
    const on = (mark, fn = 'agent_report_text_start') => tim + `select public.${fn}('${p.id}', '${mark}')->>'ok';`, stop = (fn = 'text_stop_number') => `select public.${fn}('${to}', 'reply', 'Replied: STOP');`;
    const pageStop = `select public.report_public_texts('${p.phone}', 'rb-n', '{"stop": "true"}')->>'ok';`, card = `select public.report_public_texts('${p.phone}', 'rb-n', '{"suburbs": ["Rbvale"]}')->>'ok';`;
    let nr = 0; const reply = () => `select public.report_texts_reply('rb-n-reply-${++nr}', '${to}', 'STOP', null, '${first}')->>'stop';`;   // the whole reply, as the door reads it
    const now_ = async () => one(`select (select status from public.report_texts where signup_id = '${p.id}') || ',' || public.text_stopped('${to}')`);
    // on again, with no stop or reply behind it, then stopped as asked: the start of each case. Answers what Tim's page shows
    const from = async how => { await one(`update public.report_texts set status = 'checked', stopped_at = null, stop_how = null where signup_id = '${p.id}'; delete from public.text_log where to_norm = '${to}' and status in ('note', 'reply'); ${how}`); return shown(); };
    const said = r => (r.c === 0 ? 'on' : /They've stopped again since you opened this\. Reload the page to see it\./.test(r.e) ? 'refused' : 'error ' + r.e.slice(0, 200));
    // the next morning's run with a home just sold in their suburb, undone after: how many texts go to them
    const morning = async () => last(await one(`begin; update public.report_texts set last_text_at = null, seen_to = least(seen_to, now()) where signup_id = '${p.id}'; delete from public.report_cache where id = 1;
      insert into public.market_sales (suburb, sold_on, price, source, address, days_to_sell) values ('Rbvale', (now() at time zone 'Pacific/Auckland')::date - 1, 640000, 'other', '23 Rbrace Street', 12);
      select count(*) from jsonb_array_elements(public.report_texts_run()->'texts') e where e->>'to' = '${to}'; rollback;`));
    const START = 'public.agent_report_text_start(uuid,text)', HOLD = ['where id = r.id for update;', 'where id = r.id for update; perform pg_sleep(0.8);'];
    // the two safeguards, taken out for the controls: the stop shown compared, and the lift dated by its stop
    const CHECK = [/  if p_stop is distinct from public\.report_text_stop_mark[^\n]*\n/.exec(await one(`select pg_get_functiondef('${START}'::regprocedure)`))[0], ''], NOW = ['greatest(r.stopped_at, (select max(g.created_at)', 'greatest(now(), (select max(g.created_at)'];
    await copyFn(START, 'rbrace_start_slow', [HOLD]);
    await copyFn(START, 'rbrace_start_any', [CHECK]);
    await copyFn(START, 'rbrace_start_now', [NOW, HOLD]);
    await copyFn('public.text_stop_number(text,text,text)', 'rbrace_stop_slow', [["perform pg_advisory_xact_lock(hashtext('text-stop:' || p_to));", "perform pg_advisory_xact_lock(hashtext('text-stop:' || p_to)); perform pg_sleep(0.8);"]]);
    let mk = await from(stop());
    rs = await race(on(mk, 'rbrace_start_slow'), stop()); out.cases.n = { stopLast: [dl(rs), said(rs[0]), rs[1].c, await now_()] };
    mk = await from(pageStop);
    rs = await race(stop('rbrace_stop_slow'), on(mk)); out.cases.n.stopFirst = [dl(rs), rs[0].c, said(rs[1]), await now_()];
    mk = await from(stop());
    rs = await race(on(mk, 'rbrace_start_slow'), card); out.cases.n.card = [dl(rs), said(rs[0]), rs[1].c, await now_()];
    ok(JSON.stringify(out.cases.n) === '{"stopLast":[false,"on",0,"stopped,true"],"stopFirst":[false,0,"refused","stopped,true"],"card":[false,"on",0,"checked,false"]}', 'n: turned back on while a STOP comes in, or the card is used: ' + JSON.stringify(out.cases.n) + rs.map(r => r.e).join(' '));

    // o: his page was opened before their STOP, and he taps after it (they had stopped on their page, or by an earlier STOP): refused, no text
    out.cases.o = {};
    for (const [k, how] of [['page', pageStop], ['reply', reply()]]) {
      mk = await from(how); await one(reply()); const r = await psql(on(mk));
      out.cases.o[k] = [said(r), await now_(), await morning()];
      ok(out.cases.o[k].join() === 'refused,stopped,true,0', 'o: a STOP since his page was opened (' + k + '): ' + JSON.stringify(out.cases.o[k]));
      out.cases.o[k].push(said(await psql(on(await shown()))), await now_(), await morning());   // the page opened again shows it, and then he can
      ok(out.cases.o[k].slice(3).join() === 'on,checked,false,1', 'o: and once he has seen it (' + k + '): ' + JSON.stringify(out.cases.o[k]));
      mk = await from(how); await one(reply()); out.controls['o ' + k] = [said(await psql(on(mk, 'rbrace_start_any'))), await now_(), await morning()].join();
      ok(out.controls['o ' + k] === 'on,checked,false,1', 'control o: with nothing compared it is lifted and they are texted (' + k + '): ' + out.controls['o ' + k]);
    }

    // p: his tap waits for the sign-up (their page has it) while a STOP comes in and is kept: refused
    const held = `begin; select 1 from public.report_signups where id = '${p.id}' for update; select pg_sleep(1.2); commit;`;
    mk = await from(pageStop); rs = await race(held, on(mk), reply());
    out.cases.p = [dl(rs), said(rs[1]), rs[2].ms < rs[1].ms, await now_(), await morning()];
    ok(out.cases.p.join() === 'false,refused,true,stopped,true,0', 'p: a STOP kept while his tap waits: ' + JSON.stringify(out.cases.p) + rs.map(r => r.e).join(' '));
    mk = await from(pageStop); rs = await race(held, on(mk, 'rbrace_start_any'), reply());
    out.controls.p = [said(rs[1]), await now_(), await morning()].join();
    ok(out.controls.p === 'on,checked,false,1', 'control p: with nothing compared it is lifted: ' + out.controls.p);

    // q: a STOP whose transaction began before his tap, and gets the number's lock after it: it is the newest, so the number stays stopped
    out.cases.q = {};
    for (const [k, how] of [['page', pageStop], ['reply', reply()]]) {
      const early = `begin; select now(); select pg_sleep(0.6); ${reply()} commit;`;
      mk = await from(how); rs = await race(early, on(mk, 'rbrace_start_slow'));
      out.cases.q[k] = [dl(rs), rs[0].c, said(rs[1]), await now_(), await morning()];
      ok(out.cases.q[k].join() === 'false,0,on,stopped,true,0' && await one(`select max(created_at) filter (where purpose = 'stop') < now() and max(created_at) filter (where purpose = 'stop') > max(created_at) filter (where purpose = 'stop_lifted') from public.text_log where to_norm = '${to}' and status = 'note'`) === 't',
        'q: a STOP begun before his tap and kept after it (' + k + '): ' + JSON.stringify(out.cases.q[k]) + rs.map(r => r.e).join(' '));
      mk = await from(how); rs = await race(early.replace(/rb-n-reply-\d+/, 'rb-n-reply-ctl-' + k), on(mk, 'rbrace_start_now'));
      out.controls['q ' + k] = await now_();
      ok(out.controls['q ' + k] === 'stopped,false', 'control q: with the lift dated now, the number is no longer stopped (' + k + '): ' + out.controls['q ' + k]);
    }

    // r: two answers at once on the address questions
    const MORE = 'public.report_public_more(text,text,jsonb)', ROW = 'select * into s from public.report_signups where id = s.id for update;';
    await copyFn(MORE, 'rbrace_more_slow', [[ROW, ROW + ' perform pg_sleep(0.8);']]);
    await copyFn(MORE, 'rbrace_more_nolock', [[ROW, ROW.replace(' for update', '') + ' perform pg_sleep(0.8);']]);
    const say = (p, a, fn = 'report_public_more') => `select j->>'ok' || ',' || coalesce(j->>'reason', '-') from public.${fn}('${p.phone}', 'rb-r', '${JSON.stringify(a)}') j;`;
    const kept_ = p => one(`select coalesce(s.own_home, '-') || '|' || coalesce(s.own_away, '-') || '|' || s.address || '|' || (select count(*) from regexp_matches(l.said, 'wn a home|wns a home', 'g')) || '|' || l.status || '|' || l.notes || '|' || (select count(*) from public.crm_tasks t where t.lead_id = l.id) from public.report_signups s join public.leads l on l.id = s.lead_id where s.id = '${p.id}'`);
    const here = { own: 'here', own_in: 'Rbvale' }; out.cases.r = {};
    for (const [k, a1, a2, want] of [['same', here, here, 'in Rbvale|-||1|open||1'], ['different', here, { own: 'no' }, 'no|-||2|open||1'], ['two', { own: 'no' }, { away: 'yes' }, 'no|yes||2|open||1'], ['address', here, { address: '12 Rbrace Street, Rbvale' }, 'in Rbvale|-|12 Rbrace Street, Rbvale|1|open||1']]) {
      p = await reader('Caser' + k); rs = await race(say(p, a1, 'rbrace_more_slow'), say(p, a2));
      out.cases.r[k] = [dl(rs), rs.map(r => r.o).join(' '), await kept_(p)];
      ok(!dl(rs) && out.cases.r[k][1] === 'true,- true,-' && out.cases.r[k][2] === want, 'r: two answers at once (' + k + '): ' + JSON.stringify(out.cases.r[k]) + rs.map(r => r.e).join(' '));
    }
    p = await reader('Caserctl'); rs = await race(say(p, here, 'rbrace_more_nolock'), say(p, here, 'rbrace_more_nolock')); out.controls.r = await kept_(p);
    ok(out.controls.r === 'in Rbvale|-||2|open||1', 'control r: without the row held the line is written twice: ' + out.controls.r + rs.map(r => r.e).join(' '));

    // s: an answer while Tim is on their lead
    out.cases.s = {};
    for (const [k, first] of [['lead', lead], ['person', person]]) {
      p = await reader('Cases' + k); rs = await race(`begin; ${first(p)} select pg_sleep(1); ${change(p)} commit;`, say(p, here));
      out.cases.s[k] = [dl(rs), rs.map(r => r.c).join(), rs[1].o, await kept_(p)];
      ok(out.cases.s[k].join() === 'false,0,0,true,-,in Rbvale|-||1|open|Rb changed|1', 's: an answer while Tim has the ' + k + ': ' + JSON.stringify(out.cases.s[k]) + rs.map(r => r.e).join(' '));
    }
    p = await reader('Caseslong'); rs = await race(`begin; ${lead(p)} select pg_sleep(4.5); ${change(p)} commit;`, say(p, here));
    out.cases.s.long = [dl(rs), rs[1].o, rs[1].ms < 4000, await kept_(p), await one(say(p, here)), await kept_(p)];
    ok(out.cases.s.long.join() === 'false,false,busy,true,-|-||0|open|Rb changed|1,true,-,in Rbvale|-||1|open|Rb changed|1', 's: kept longer than the tries: ' + JSON.stringify(out.cases.s.long) + rs.map(r => r.e).join(' '));
  } catch (e) { errs.push('threw: ' + String(e && e.stack || e)); }
  finally { try { execFileSync(D0, [...DA, '--if-exists', '--force', DB], { cwd: '/tmp' }); } catch (e) { errs.push('drop: ' + e.message); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exit(errs.length ? 1 : 0);
})();
