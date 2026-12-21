// Race test for migration 071's lock order (fourth review), on a LOCAL PostgreSQL stand-in only (never the live project). Two real
// sessions at the same moment. 071 has one lock order for every function (the top of the migration): the sign-up row, then the
// sign-up's advisory lock, then the request rows, then the log rows. The cases the review reproduced, each now with no deadlock:
//   a   the card (report_public_texts, here "Ask Tim to call me", which inserts the call's request row: a key-share lock on the sign-up)
//       held 0.8 s just after its advisory lock; 0.3 s in, a text's link is opened (report_public_text_open) for the same sign-up. Before:
//       the card took the advisory lock first, the link took the sign-up row and waited for the advisory lock, the card's insert waited
//       for the sign-up row: a deadlock. Now the card takes the sign-up row first, so the link waits for it, then goes.
//   b   a link opened (held 0.8 s just after it takes the sign-up row); 0.3 s in, the daily run (report_texts_run), which marks the
//       sign-up's old waiting request unchecked (its row) and then writes another request's checked mobile (report_text_proven, which
//       takes the sign-up row). Before: the run waited for the sign-up row while holding the request row the link waited for, and the
//       whole day's run rolled back. Now report_text_proven takes the sign-up and request rows without waiting: the run skips that write
//       (the next run does it) and goes on; the link then checks its number.
//   c   a link opened (held 0.8 s just after it takes its request row); 0.3 s in, the door records the text's answer (text_log_result),
//       which used to lock the text's log row and then wait for the request row, while the link waited for the log row (to mark it
//       opened). Now text_log_result takes the request row first.
// Controls: the same race with the old order (a copy of each function with the change taken out) must deadlock, so the test sees a
// deadlock when there is one.
// Makes a scratch database from the stand-in (SR_TEMPLATE, default stx: the chain, 068, 069 and tests/sales-texts-standin.sql), applies
// 071, then invented sign-ups (Rbrace names, example.com emails, 029 9999 0xxx mobiles). Nothing is texted or emailed.
// Run: TZ=Pacific/Auckland node onboarding/tests/sales-texts-race.js   (SR_PSQL, SR_CREATEDB, SR_DROPDB as in sales-report-race.js).
// Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'stx', DB = 'stxrace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = (sql) => new Promise((res) => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = { cases: [], controls: [] }; const ok = (c, m) => { if (!c) errs.push(m); };
const wait = ms => new Promise(r => setTimeout(r, ms));
const dl = rs => rs.some(r => /deadlock/i.test(r.e));
const race = async (first, second) => {
  const a = psql(first);
  await wait(300);
  const b = psql(second);
  return Promise.all([a, b]);
};
// a copy of a function under a new name, with its body changed (the sleep that holds a lock, or a change taken out)
const copyFn = async (sig, name, edits) => {
  let def = (await psql(`select pg_get_functiondef('${sig}'::regprocedure)`)).o;
  const old = sig.slice(0, sig.indexOf('('));
  def = def.replace(old + '(', 'public.' + name + '(');
  for (const [from, to] of edits) { if (!def.includes(from)) throw new Error(name + ': not found: ' + from); def = def.split(from).join(to); }
  const r = await psql(def + ';');
  if (r.c) throw new Error(name + ': ' + r.e);
};

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const m = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '071_sales_texts.sql'), 'utf8'));
    if (m.c) throw new Error('071 did not apply: ' + m.e);
    // the slow copies (a sleep just after a lock) and the controls (the same, with the fourth review's change taken out)
    const ADV = "perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));";
    const SIGNUP_FIRST = "  perform 1 from public.report_signups where id = s.id for update;\n  perform pg_advisory_xact_lock";
    await copyFn('public.report_public_texts(text,text,jsonb)', 'rbrace_texts_slow', [[ADV, ADV + ' perform pg_sleep(0.8);']]);
    await copyFn('public.report_public_texts(text,text,jsonb)', 'rbrace_texts_ctl', [[ADV, ADV + ' perform pg_sleep(0.8);'], [SIGNUP_FIRST, '  perform pg_advisory_xact_lock']]);
    const OPEN_SIGNUP = 'perform 1 from public.report_signups where id = s.id for update;';
    await copyFn('public.report_public_text_open(text,text)', 'rbrace_open_slow_s', [[OPEN_SIGNUP, OPEN_SIGNUP + ' perform pg_sleep(0.8);']]);
    const OPEN_REQ = 'select * into r from public.report_texts where id = r.id for update;';
    await copyFn('public.report_public_text_open(text,text)', 'rbrace_open_slow_r', [[OPEN_REQ, OPEN_REQ + ' perform pg_sleep(0.8);']]);
    await copyFn('public.report_text_proven(uuid)', 'rbrace_proven_ctl', [['where id = r.signup_id for update nowait;', 'where id = r.signup_id for update;'], ['where id = p_req for update nowait;', 'where id = p_req for update;']]);
    await copyFn('public.report_texts_run()', 'rbrace_run_ctl', [['public.report_text_proven(r.id)', 'public.rbrace_proven_ctl(r.id)']]);
    await copyFn('public.text_log_result(uuid,text,text,boolean)', 'rbrace_result_ctl', [["if g.ref_kind = 'report_texts' and g.ref_id is not null then perform 1 from public.report_texts where id = g.ref_id for update; end if;", '']]);

    // one sign-up a case (opened, no lead), each with a sold request and a text to it with a known code
    const CASES = [{ k: 'a' }, { k: 'b' }, { k: 'c' }, { k: 'a', control: true }, { k: 'b', control: true }, { k: 'c', control: true }];
    CASES.forEach((c, i) => { c.i = i + 1; c.code = 'Rbrace' + c.k + 'Cd' + String(c.i).padStart(3, '0'); c.sold = '+6429999' + String(1000 + c.i * 10).padStart(4, '0').slice(-4); });
    const setup = await psql(`
      create table public.rc (k text primary key, v text);
      update public.offer_settings set texts_on = true, texts_replies_clean_at = now();
      do $s$ declare c jsonb; sid uuid; rid uuid; cid uuid; gid uuid;
      begin
        for c in select * from jsonb_array_elements('${JSON.stringify(CASES.map(c => ({ i: c.i, k: c.k, code: c.code, sold: c.sold })))}'::jsonb) loop
          sid := gen_random_uuid();
          insert into public.report_signups (id, token_hash, first_name, last_name, email, mobile, mobile_norm, via, net_hash, opened_at)
          values (sid, public.report_token_hash(public.report_token(sid)), 'Rbrace', 'Case' || chr(96 + (c->>'i')::int), 'rb-stxrace-' || (c->>'i') || '@example.com', '029 9999 0999', '02999990999', 'online', repeat('c', 64), now());
          -- the sold request: waiting; for case b asked 8 days ago (the run marks it unchecked), its text sent then
          insert into public.report_texts (signup_id, kind, suburb, mobile, mobile_e164, status, consent_words, consent_at, asked_at)
          values (sid, 'sold', 'Rbvale', '0' || substr(c->>'sold', 4), c->>'sold', 'waiting', 'Rb words', now(), case when c->>'k' = 'b' then now() - interval '8 days' else now() end)
          returning id into rid;
          -- its text: sent (case c: still queued, so the door's answer for it is still to come)
          insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, code_hash, status, sent_at, created_at)
          values (c->>'sold', 'Rb text', 'report_first', 'report_texts', rid, encode(extensions.digest(c->>'code', 'sha256'), 'hex'),
            case when c->>'k' = 'c' then 'queued' else 'sent' end, case when c->>'k' = 'c' then null else now() end,
            case when c->>'k' = 'b' then now() - interval '8 days' else now() end) returning id into gid;
          -- case b: the call's mobile, checked but not yet written (the run writes it: report_text_proven takes the sign-up row)
          if c->>'k' = 'b' then
            insert into public.report_texts (signup_id, kind, suburb, mobile, mobile_e164, status, checked_at)
            values (sid, 'call', null, '029 9999 0' || lpad(c->>'i', 3, '0'), '+642999990' || lpad(c->>'i', 3, '0'), 'checked', now()) returning id into cid;
            insert into public.rc values ('call' || (c->>'i'), cid::text);
          end if;
          insert into public.rc values ('sid' || (c->>'i'), sid::text), ('tok' || (c->>'i'), public.report_token(sid)), ('rid' || (c->>'i'), rid::text), ('gid' || (c->>'i'), gid::text);
        end loop;
      end $s$;`);
    if (setup.c) throw new Error('setup: ' + setup.e);
    const rc = {}; (await psql('select k, v from public.rc')).o.split('\n').forEach(l => { const [k, v] = l.split('|'); rc[k] = v; });

    for (const c of CASES) {
      const i = c.i, rec = { case: c.k + (c.control ? ' (control)' : ''), i };
      let rs;
      if (c.k === 'a') {
        const fn = c.control ? 'rbrace_texts_ctl' : 'rbrace_texts_slow';
        rs = await race(`select public.${fn}('${rc['tok' + i]}', 'rb-race-a', '{"call": "true", "mobile": "029 9999 0${String(500 + i)}"}')->>'ok';`,
          `select public.report_public_text_open('${c.code}', 'rb-race-a2')->>'ok';`);
      } else if (c.k === 'b') {
        // the case's rows as set up (an earlier run may have marked them): the old waiting request, the call's mobile not yet written
        await psql(`update public.report_texts set status = 'waiting', checked_at = null, asked_at = now() - interval '8 days' where id = '${rc['rid' + i]}';
          update public.report_texts set proven_at = null where id = '${rc['call' + i]}';`);
        rs = await race(`select public.rbrace_open_slow_s('${c.code}', 'rb-race-b')->>'ok';`, `select (public.${c.control ? 'rbrace_run_ctl' : 'report_texts_run'}())->>'on';`);
      } else {
        rs = await race(`select public.rbrace_open_slow_r('${c.code}', 'rb-race-c')->>'ok';`,
          `select public.${c.control ? 'rbrace_result_ctl' : 'text_log_result'}('${rc['gid' + i]}', 'rb-mm-race-${i}', null); select 'done';`);
      }
      Object.assign(rec, { first: { c: rs[0].c, o: rs[0].o, e: rs[0].e.slice(0, 160) }, second: { c: rs[1].c, o: rs[1].o, e: rs[1].e.slice(0, 160) } });
      if (c.control) {
        ok(dl(rs), `control ${c.k}: the deadlock is seen: ` + JSON.stringify(rec));
        out.controls.push(rec);
        continue;
      }
      ok(!dl(rs) && rs[0].c === 0 && rs[1].c === 0, `${c.k}: no deadlock and no error: ` + JSON.stringify(rec));
      if (c.k === 'a') {
        const st = (await psql(`select (select count(*) from public.report_texts where signup_id = '${rc['sid' + i]}' and kind = 'call') || '|' || (select status from public.report_texts where id = '${rc['rid' + i]}');`)).o;
        rec.after = st;
        ok(rs[0].o === 'true' && rs[1].o === 'true' && st === '1|checked', 'a: the call kept and the link opened (its number checked): ' + JSON.stringify(rec));
      } else if (c.k === 'b') {
        const st = (await psql(`select (select status from public.report_texts where id = '${rc['rid' + i]}') || '|' || (select (proven_at is null)::text from public.report_texts where id = '${rc['call' + i]}');`)).o;
        const again = await psql(`select (public.report_texts_run())->>'proven';`);
        const st2 = (await psql(`select (proven_at is not null)::text from public.report_texts where id = '${rc['call' + i]}';`)).o;
        rec.after = [st, again.o, st2];
        ok(rs[0].o === 'true' && rs[1].o === 'true' && st === 'checked|true' && again.c === 0 && st2 === 'true',
          'b: the run went on (it skipped the busy write), the link checked its number; the next run writes the skipped one: ' + JSON.stringify(rec));
      } else {
        const st = (await psql(`select (select status || '|' || (opened_at is not null)::text from public.text_log where id = '${rc['gid' + i]}') || '|' || (select status from public.report_texts where id = '${rc['rid' + i]}');`)).o;
        rec.after = st;
        ok(rs[0].o === 'true' && st === 'sent|true|checked', 'c: the answer recorded and the link opened: ' + JSON.stringify(rec));
      }
      out.cases.push(rec);
    }
  } catch (e) {
    errs.push('crashed: ' + (e.stack || e));
  } finally {
    try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('could not drop ' + DB); }
  }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exitCode = errs.length ? 1 : 0;
})();
