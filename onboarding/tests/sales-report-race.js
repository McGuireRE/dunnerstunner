// Race test for migration 068 (the Dunedin Sales Report), on a LOCAL PostgreSQL stand-in only (never the live project): Tim's
// "Same person" tap (agent_person_link_resolve) and a visitor's optional steps (report_public_more: the yes, address and timing) on
// the same lead at the same moment, in two real sessions. (Sixth review: the steps used to lock the person and the lead before the
// lead's person_links row, the reverse of Tim's tap, and a reviewer saw "deadlock detected".)
// Makes a scratch database from the stand-in (srtest: the chain to 063 plus tests/sales-report-standin.sql), applies 068, then makes
// sign-ups whose new person may be someone already on record (the same name and mobile: the "Same person?" question on the lead's own
// person_links row). Every lead's own row is given an id that sorts AFTER its lead_person row (the order that deadlocked an
// "order by id" lock, see control 2). Then:
//   A. Tim first (3 pairs): Tim's session takes the lead's row with the question (as agent_person_link_resolve's first statement does),
//      pauses 0.8 s, then runs the real resolve; 0.3 s in, the visitor's yes, address and timing. Neither deadlocks; the visitor waits
//      for Tim, and their yes, address and timing then land on the record the join kept (the sign-up repointed there).
//   B. The visitor first (3 pairs): the visitor's steps hold their locks 0.8 s; 0.3 s in, Tim's real resolve. Neither deadlocks; Tim
//      waits for the visitor, and his join then goes through.
//   Controls, to show the test sees a deadlock when there is one: A run against copies of report_public_more made in the scratch
//   database, one without the new lock (068 as at 4ee6d64) and one locking the rows in plain id order. Each must deadlock.
// Any other error fails the test. The scratch database is dropped afterwards; srtest is only read (as the template).
// Run: node onboarding/tests/sales-report-race.js   (SR_TEMPLATE, default srtest; SR_PSQL, default "sudo -u postgres psql";
// SR_CREATEDB and SR_DROPDB likewise.) Named .js, not .test.js, so run-all.js doesn't run it.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'srtest', DB = 'srrace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = (sql) => new Promise((res) => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = {}; const ok = (c, m) => { if (!c) errs.push(m); };
const AGENT = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, false);`;
const wait = ms => new Promise(r => setTimeout(r, ms));
const N = 8;   // 3 for A, 3 for B, 1 for each control
(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const mig = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '068_sales_report.sql'), 'utf8'));
    if (mig.c) throw new Error('068 did not apply: ' + mig.e);
    const setup = await psql(`
      create table public.rc (k text primary key, v text);
      do $s$ declare good text := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint); tk text; kk uuid; r public.report_signups; lk uuid; lp uuid;
      begin
        for i in 1..${N} loop
          insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbrace R' || chr(96 + i) || 'ce', 'Rbrace R' || chr(96 + i) || 'ce', 'lead', 'unknown') returning id into kk;
          perform public.lead_method(kk, 'email', 'rb-race-own-' || i || '@example.com', null, 'given', null, null);
          perform public.lead_method(kk, 'phone', '029 9999 98' || lpad(i::text, 2, '0'), null, 'given', null, null);
          tk := public.report_public_signup(jsonb_build_object('first_name', 'Rbrace', 'last_name', 'R' || chr(96 + i) || 'ce', 'email', 'rb-race-' || i || '@example.com', 'mobile', '029 9999 98' || lpad(i::text, 2, '0'), 'stamp', good), 'rb-race-net-' || i)->>'token';
          perform public.report_public_report(tk, 'rb-race-net-' || i);
          select * into r from public.report_signups where email = 'rb-race-' || i || '@example.com';
          -- the lead's own row sorts after its lead_person row
          update public.person_links set id = ('00000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid where source = 'lead_person' and source_id = (select id from public.lead_people where lead_id = r.lead_id) returning id into lp;
          update public.person_links set id = ('ffffffff-ffff-4fff-bfff-' || lpad(i::text, 12, '0'))::uuid where source = 'lead' and source_id = r.lead_id and doubt_contact_id = kk returning id into lk;
          insert into public.rc values ('tk' || i, tk), ('k' || i, kk), ('lid' || i, r.lead_id), ('cid' || i, r.contact_id), ('link' || i, lk), ('lp' || i, lp), ('sid' || i, r.id);
        end loop;
      end $s$;
      -- the controls: copies of report_public_more without the new lock, and with the rows locked in plain id order
      do $v$ declare d text := pg_get_functiondef('public.report_public_more(text,text,jsonb)'::regprocedure); x text; y text;
      begin
        x := replace(replace(d, 'order by (x.doubt is null), x.id for update of x', 'order by x.id for update of x'), 'public.report_public_more(', 'public.report_public_more_byid(');
        y := replace(regexp_replace(d, 'perform 1 from public\\.person_links x.*?for update of x;', '', 's'), 'public.report_public_more(', 'public.report_public_more_none(');
        if x = replace(d, 'public.report_public_more(', 'public.report_public_more_byid(') or y = replace(d, 'public.report_public_more(', 'public.report_public_more_none(') then raise exception 'the control copies were not made'; end if;
        execute x; execute y;
      end $v$;
      select count(*) from public.rc where k like 'link%' and v is not null;`);
    if (setup.c) throw new Error('set-up failed: ' + setup.e);
    out.setup = setup.o.split('\n').pop();
    ok(out.setup === String(N), 'set-up: every lead has its own row with the "Same person?" question: ' + out.setup);
    const rc = {}; (await psql('select k, v from public.rc')).o.split('\n').forEach(l => { const [k, v] = l.split('|'); rc[k] = v; });
    const visitor = (i, fn, hold) => `${hold ? 'begin; ' : ''}select public.${fn}('${rc['tk' + i]}', 'rb-race-net-${i}', ('{"consent":"true","address":"4${i} Rbtest Race Road, Rbvale","timing":"soon"}')::jsonb)->>'ok';${hold ? ' select pg_sleep(0.8); commit;' : ''}`;
    const tim = (i, hold) => `${AGENT} ${hold ? `begin; select 1 from public.person_links where id = '${rc['link' + i]}' for update; select pg_sleep(0.8); ` : ''}select public.agent_person_link_resolve('${rc['link' + i]}', true)->>'matched_by';${hold ? ' commit;' : ''}`;
    const pair = async (first, second) => {
      const t0 = Date.now(), at = () => Date.now() - t0;
      const a = psql(first).then(r => Object.assign(r, { ms: at() }));
      await wait(300);
      const b = psql(second).then(r => Object.assign(r, { ms: at() }));
      return Promise.all([a, b]);
    };
    const dl = rs => rs.some(r => /deadlock/i.test(r.e));
    const after = async i => (await psql(`select (select contact_id = '${rc['k' + i]}' from public.report_signups where id = '${rc['sid' + i]}')
        || '|' || coalesce((select marketing_consent = 'opted_in' and consent_source = 'Dunedin sales report' from public.crm_contacts where id = '${rc['k' + i]}'), false)
        || '|' || coalesce((select l.kind = 'seller' and l.contact_id = '${rc['k' + i]}' and l.property_id is not null and coalesce(l.notes, '') = '' from public.leads l where l.id = '${rc['lid' + i]}'), false)
        || '|' || coalesce((select part = 'owner' from public.lead_people where lead_id = '${rc['lid' + i]}' and contact_id = '${rc['k' + i]}'), false)
        || '|' || coalesce((select doubt is null and matched_by = 'tim' from public.person_links where id = '${rc['link' + i]}'), false)`)).o;
    // A. Tim first
    out.timFirst = [];
    for (const i of [1, 2, 3]) {
      const [t, v] = await pair(tim(i, true), visitor(i, 'report_public_more', false));
      const a = await after(i);
      out.timFirst.push({ tim: t.c, visitor: v.c, visitorMs: v.ms, timMs: t.ms, after: a, e: (t.e + ' ' + v.e).trim().split('\n')[0] });
      ok(!dl([t, v]) && t.c === 0 && v.c === 0 && v.o === 'true' && t.o.split('\n').pop() === 'tim' && v.ms >= t.ms - 50 && v.ms >= 750,
        `A${i}: Tim first: no deadlock, the visitor waited for Tim: ` + JSON.stringify(out.timFirst[out.timFirst.length - 1]));
      ok(a === 'true|true|true|true|true', `A${i}: the yes, address and timing on the record the join kept, the sign-up repointed: ` + a);
    }
    // B. the visitor first
    out.visitorFirst = [];
    for (const i of [4, 5, 6]) {
      const [v, t] = await pair(visitor(i, 'report_public_more', true), tim(i, false));
      const a = (await psql(`select (select contact_id = '${rc['k' + i]}' from public.leads where id = '${rc['lid' + i]}') || '|' || (select archived_at is not null and custom->>'joined_to' = '${rc['k' + i]}' from public.crm_contacts where id = '${rc['cid' + i]}')
        || '|' || (select marketing_consent = 'opted_in' from public.crm_contacts where id = '${rc['cid' + i]}')`)).o;
      out.visitorFirst.push({ visitor: v.c, tim: t.c, visitorMs: v.ms, timMs: t.ms, after: a, e: (t.e + ' ' + v.e).trim().split('\n')[0] });
      ok(!dl([t, v]) && t.c === 0 && v.c === 0 && t.o.split('\n').pop() === 'tim' && t.ms >= v.ms - 50 && t.ms >= 750,
        `B${i}: the visitor first: no deadlock, Tim waited for the visitor: ` + JSON.stringify(out.visitorFirst[out.visitorFirst.length - 1]));
      ok(a === 'true|true|true', `B${i}: the visitor's yes on their record, then Tim's join went through: ` + a);
    }
    // the controls: the same as A against the copies; each must deadlock
    out.controls = {};
    for (const [i, fn] of [[7, 'report_public_more_none'], [8, 'report_public_more_byid']]) {
      const rs = await pair(tim(i, true), visitor(i, fn, false));
      out.controls[fn] = rs.map(r => r.c + ' ' + (r.e.split('\n').find(l => /ERROR/.test(l)) || ''));
      ok(dl(rs), `control ${fn}: the deadlock is seen: ` + JSON.stringify(out.controls[fn]));
    }
  } catch (e) { errs.push('crashed: ' + e.message); }
  finally { try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('scratch database not dropped: ' + e.message); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exit(errs.length ? 1 : 0);
})();
