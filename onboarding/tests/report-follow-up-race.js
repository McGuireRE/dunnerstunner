// Race test for migration 069 (the sales report follow-up), on a LOCAL PostgreSQL stand-in only (never the live project): Tim's tick on
// Relab's finds (agent_report_relab_tick, which changes the lead, its people links and owner links) against each of Tim's other taps
// that take the same rows, and against a visitor's optional steps (068's report_public_more), in two real sessions at the same moment,
// both ways round. The tick follows 068's rule: every row it changes taken at once, nowait; if one is held it lets go of all, pauses and
// tries again (8 tries), then answers "busy" with nothing kept.
// Also, across real transactions (the deferred trigger only runs when a transaction ends): the trail's first step made by a real first
// open, and the next made when Tim's tick-off commits. (third review) The safety net (report_trail_sweep) never waits: a trail step
// left open on a closed lead, held 1.5 s by a transaction that rolls back, is skipped by Tim's tick on another lead (which ends at
// once with its week check) and swept by the next stop.
// (second review) The trail triggers against the live "Same person" join (lead_person_join), which holds the duplicate's and the kept
// person's records and then moves every step that names the duplicate, on any lead, without taking those leads: a second lead whose
// trail step still names the duplicate (made by a real second sign-up; Tim made the kept person its person to connect with, by the
// real tap; the step's person is then set to the duplicate directly, the shape the reviewer found), against
//   joinconnect "I've connected" on that second lead (it takes the lead, then waits for the kept person's record)
//   jointick    ticking that second lead's trail step done (the next step is made when the tap ends)
// both ways round: "join first" holds both records 0.8 s, then joins; 0.3 s in, Tim's tap. "Tap first": Tim's tap in a transaction
// held 0.8 s; 0.3 s in, the join. Both: no deadlock, no error, both changes there; the connected lead keeps no open trail step; the
// ticked one has its week check. Controls: the stop as it was (at the update, waiting) and the next step's checks waiting for the
// person must each deadlock against "join first", so the test sees the deadlock the change removes.
//
// Makes a scratch database from the stand-in (srtest: the chain to 063 plus tests/sales-report-standin.sql), applies 068 and 069, then
// one lead per case (a real sign-up and first open, then Relab's finds filed). Tim's taps:
//   same        agent_person_link_resolve "Same person" on the lead's own row with the question (first lock: that row)
//   main        agent_lead_person {as: main} (first lock: the lead)
//   add_first   agent_lead_people_add with connect_first (first lock: the lead)
//   remove      agent_lead_people_set {remove: true} (first lock: the lead)
//   connect     agent_lead_connect, "I've connected" (first lock: the lead)
//   step        agent_lead_step {done: true} (first lock: the lead)
//   visitor     report_public_more: yes, timing and "Ask Tim to call me" (first lock: the sign-up, then all of Tim's rows nowait)
// "Other first": that side takes its first lock, pauses 0.8 s, then runs; 0.3 s in, the tick. "Tick first": the tick in a transaction
// held 0.8 s; 0.3 s in, the other side. Both: no deadlock, no error, both sides' changes there. Busy: Tim holds the lead 3.5 s; the
// tick answers "busy" with nothing kept, then the same tick lands. Control: a copy of the tick with the nowait and the retry taken out
// (plain waiting locks in the same order) must deadlock against "same", so the test sees a deadlock when there is one.
// Run: TZ=Pacific/Auckland node onboarding/tests/report-follow-up-race.js   (SR_TEMPLATE, default srtest; SR_PSQL, SR_CREATEDB,
// SR_DROPDB as in sales-report-race.js). Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'srtest', DB = 'furace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = (sql) => new Promise((res) => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = { cases: [], busy: [], controls: [], trail: {} }; const ok = (c, m) => { if (!c) errs.push(m); };
const AGENT = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, false);`;
const wait = ms => new Promise(r => setTimeout(r, ms));

const TAPS = ['same', 'main', 'add_first', 'remove', 'connect', 'step', 'visitor'];
const CASES = [];
for (const tap of TAPS) for (const first of ['other', 'tick']) CASES.push({ tap, first });
const BUSY = [{ tap: 'busy', busy: true }];
const CONTROLS = [{ tap: 'same', control: true }];
const JOINS = [];
for (const tap of ['joinconnect', 'jointick']) for (const first of ['join', 'tap']) JOINS.push({ tap, first });
const JCONTROLS = [{ tap: 'joinconnect', control: 'stop' }, { tap: 'jointick', control: 'next' }];
const ALL = [...CASES, ...BUSY, ...CONTROLS, ...JOINS, ...JCONTROLS];
ALL.forEach((c, i) => { c.i = i + 1; });

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    for (const m of ['068_sales_report.sql', '069_report_follow_up.sql']) {
      const r = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', m), 'utf8'));
      if (r.c) throw new Error(m + ' did not apply: ' + r.e);
    }
    // the control: the tick with plain waiting locks (no nowait, no retry)
    const tick = (await psql(`select pg_get_functiondef('public.agent_report_relab_tick(uuid,integer)'::regprocedure)`)).o;
    const ctl = tick.replace('public.agent_report_relab_tick(', 'public.agent_report_relab_tick_ctl(').replace(/ nowait/g, '')
      .replace('for i in 1 .. 8 loop', 'for i in 1 .. 1 loop');
    ok(ctl !== tick && !/ nowait/.test(ctl), 'the control copy was made');
    const mk = await psql(ctl + ';');
    if (mk.c) throw new Error('control copy: ' + mk.e);

    const setup = await psql(`
      create table public.rc (k text primary key, v text);
      ${AGENT}
      do $s$ declare good text := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint); tk text; kk uuid; r public.report_signups; lk uuid; j jsonb;
        cs jsonb := '${JSON.stringify(ALL.map(c => ({ i: c.i, tap: c.tap })))}'::jsonb; c jsonb; i int; ln text;
      begin
        for c in select * from jsonb_array_elements(cs) loop
          i := (c->>'i')::int; ln := 'R' || chr(96 + (i - 1) / 26 + 1) || chr(96 + (i - 1) % 26 + 1) || 'fu';
          if c->>'tap' in ('same', 'joinconnect', 'jointick') then
            insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbrace ' || ln, 'Rbrace ' || ln, 'lead', 'unknown') returning id into kk;
            perform public.lead_method(kk, 'email', 'rb-furace-own-' || i || '@example.com', null, 'given', null, null);
            perform public.lead_method(kk, 'phone', '029 9996 9' || lpad(i::text, 3, '0'), null, 'given', null, null);
            insert into public.rc values ('k' || i, kk);
          end if;
          tk := public.report_public_signup(jsonb_build_object('first_name', 'Rbrace', 'last_name', ln, 'email', 'rb-furace-' || i || '@example.com',
            'mobile', '029 9996 9' || lpad(i::text, 3, '0'), 'stamp', good), 'rb-furace-net-' || i)->>'token';
          perform public.report_public_report(tk, 'rb-furace-net-' || i);
          select * into r from public.report_signups where email = 'rb-furace-' || i || '@example.com';
          perform public.agent_report_relab_fill(r.id, jsonb_build_array(jsonb_build_object('address', i || ' Rbtest Race Lane', 'suburb', 'Rbvale', 'since', 2010)));
          insert into public.rc values ('tk' || i, tk), ('lid' || i, r.lead_id), ('cid' || i, r.contact_id), ('sid' || i, r.id);
          if c->>'tap' in ('same', 'joinconnect', 'jointick') then
            update public.person_links set id = ('00000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid where source = 'lead_person' and source_id = (select id from public.lead_people where lead_id = r.lead_id);
            update public.person_links set id = ('ffffffff-ffff-4fff-bfff-' || lpad(i::text, 12, '0'))::uuid where source = 'lead' and source_id = r.lead_id and doubt_contact_id = kk returning id into lk;
            insert into public.rc values ('link' || i, lk);
          end if;
          if c->>'tap' in ('joinconnect', 'jointick') then
            -- the second lead: a real second sign-up and first open (its trail step), Tim makes the kept person its person to connect
            -- with (the real tap), then its trail step is set to name the duplicate
            tk := public.report_public_signup(jsonb_build_object('first_name', 'Rbtwo', 'last_name', ln, 'email', 'rb-furace-two-' || i || '@example.com',
              'mobile', '029 9995 9' || lpad(i::text, 3, '0'), 'stamp', good), 'rb-furace-two-net-' || i)->>'token';
            perform public.report_public_report(tk, 'rb-furace-two-net-' || i);
            select lead_id into lk from public.report_signups where email = 'rb-furace-two-' || i || '@example.com';
            perform public.agent_lead_person(lk, jsonb_build_object('as', 'main', 'contact_id', kk));
            update public.crm_tasks set contact_id = r.contact_id where lead_id = lk and done_at is null and source = 'report_trail:1';
            insert into public.rc values ('l2_' || i, lk), ('t2_' || i, (select id from public.crm_tasks where lead_id = lk and done_at is null));
          elsif c->>'tap' = 'remove' then
            j := public.agent_lead_people_add(r.lead_id, jsonb_build_object('part', 'co_buyer', 'name', 'Rbrace Partner' || ln, 'email', 'rb-furace-partner-' || i || '@example.com'));
            insert into public.rc values ('pc' || i, j->>'contact_id');
          end if;
        end loop;
      end $s$;
      select count(*) from public.rc r join public.crm_tasks t on t.lead_id = r.v::uuid where (r.k like 'lid%' or r.k like 'l2\\_%') and t.done_at is null and t.source = 'report_trail:1';`);
    if (setup.c) throw new Error('set-up failed: ' + setup.e);
    ok(setup.o.split('\n').pop() === String(ALL.length + JOINS.length + JCONTROLS.length), 'set-up: every case has its lead with the trail\'s first step (made by the real first open): ' + setup.o.split('\n').pop());
    const rc = {}; (await psql('select k, v from public.rc')).o.split('\n').forEach(l => { const [k, v] = l.split('|'); rc[k] = v; });

    const tickCall = (c, fn) => `${AGENT} select coalesce(public.${fn || 'agent_report_relab_tick'}('${rc['sid' + c.i]}', 0)->>'reason', 'ok');`;
    const tickSide = (c, hold, fn) => hold ? `${AGENT} begin; select coalesce(public.agent_report_relab_tick('${rc['sid' + c.i]}', 0)->>'reason', 'ok'); select pg_sleep(0.8); commit;` : tickCall(c, fn);
    const call = c => {
      const i = c.i, lid = rc['lid' + i];
      return {
        same: `select public.agent_person_link_resolve('${rc['link' + i]}', true)->>'matched_by';`,
        main: `select (public.agent_lead_person('${lid}', '{"as":"main","name":"Rbrace Other${i}x","email":"rb-furace-other-${i}@example.com"}'::jsonb)->>'contact_id') is not null;`,
        add_first: `select (public.agent_lead_people_add('${lid}', '{"part":"co_buyer","name":"Rbrace Firstof${i}x","email":"rb-furace-first-${i}@example.com","connect_first":true}'::jsonb)->>'connect_first') = 'true';`,
        remove: `select (public.agent_lead_people_set('${lid}', '${rc['pc' + i]}', '{"remove":true}'::jsonb)->>'removed') = '${rc['pc' + i]}';`,
        connect: `select (public.agent_lead_connect('${lid}')->>'connected_at') is not null;`,
        step: `select jsonb_array_length(public.agent_lead_step('${lid}', '{"done":true}'::jsonb)) > 0;`,
        visitor: `select coalesce(public.report_public_more('${rc['tk' + i]}', 'rb-furace-v-${i}', '{"consent":"true","timing":"soon","call":"true"}'::jsonb)->>'reason', 'ok');`,
        busy: `select true;`,
      }[c.tap];
    };
    const firstLock = c => c.tap === 'same' ? `select 1 from public.person_links where id = '${rc['link' + c.i]}' for update;`
      : c.tap === 'visitor' ? `select 1 from public.report_signups where id = '${rc['sid' + c.i]}' for update;`
      : `select 1 from public.leads where id = '${rc['lid' + c.i]}' for update;`;
    const other = (c, hold, secs) => `${c.tap === 'visitor' ? '' : AGENT} ${hold ? `begin; ${firstLock(c)} select pg_sleep(${secs || 0.8}); ` : ''}${call(c)}${hold ? ' commit;' : ''}`;
    const otherOk = c => ({ same: 'tim', visitor: 'ok' }[c.tap] || 't');
    const pair = async (first, second) => {
      const t0 = Date.now(), at = () => Date.now() - t0;
      const a = psql(first).then(r => Object.assign(r, { ms: at() }));
      await wait(300);
      const b = psql(second).then(r => Object.assign(r, { ms: at() }));
      return Promise.all([a, b]);
    };
    const dl = rs => rs.some(r => /deadlock/i.test(r.e));
    const last = r => r.o.split('\n').pop();
    // the tick landed (and, when the lead was still as the report made it, the owner link), and the other side's change landed
    const landed = async c => {
      const i = c.i, lid = rc['lid' + i], sid = rc['sid' + i];
      const k = `(select relab_pick = 0 and relab_ticked_at is not null from public.report_signups where id = '${sid}')`;
      const o = {
        same: `(select contact_id = '${rc['k' + i]}' from public.leads where id = '${lid}')`,
        main: `(select c.display_name = 'Rbrace Other${i}x' from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.id = '${lid}')`,
        add_first: `(select c.display_name = 'Rbrace Firstof${i}x' from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.id = '${lid}')`,
        remove: `not exists (select 1 from public.lead_people where lead_id = '${lid}' and contact_id = '${rc['pc' + i]}')`,
        connect: `(select connected_at is not null from public.leads where id = '${lid}')`,
        step: `exists (select 1 from public.crm_tasks where lead_id = '${lid}' and source = 'report_trail:1' and done_at is not null)`,
        visitor: `(select consent and timing = 'soon' and call_asked_at is not null from public.report_signups where id = '${sid}')`,
        busy: 'true',
      }[c.tap];
      return (await psql(`select coalesce((${k}), false) || '|' || coalesce((${o}), false);`)).o;
    };
    // whether the tick linked the home (the lead a seller lead there) or, when Tim's change came first, left a line for Tim instead
    const shape = async c => (await psql(`select case when l.kind = 'seller' and l.property_id is not null then 'linked' when l.notes like '%you ticked%It was not linked%' then 'note' else 'neither' end
      from public.leads l where l.id = '${rc['lid' + c.i]}'`)).o;

    for (const c of CASES) {
      const [a, b] = c.first === 'other' ? await pair(other(c, true), tickSide(c, false)) : await pair(tickSide(c, true), other(c, false));
      const [o, t] = c.first === 'other' ? [a, b] : [b, a];
      const after = await landed(c), sh = await shape(c);
      const rec = { case: c.tap + ', ' + (c.first === 'other' ? 'the other first' : 'the tick first'), other: [o.c, last(o), o.ms], tick: [t.c, last(t), t.ms], landed: after, shape: sh, e: (o.e + ' ' + t.e).trim().split('\n')[0] };
      out.cases.push(rec);
      ok(!dl([o, t]) && o.c === 0 && t.c === 0 && !rec.e, `${rec.case}: no deadlock and no error: ` + JSON.stringify(rec));
      ok(last(t) === 'ok' && last(o) === otherOk(c), `${rec.case}: both answered as expected: ` + JSON.stringify(rec));
      ok(c.first === 'other' ? t.ms >= o.ms - 50 && t.ms >= 750 : o.ms >= t.ms - 50 && o.ms >= 750, `${rec.case}: the second waited for the first: ` + JSON.stringify(rec));
      ok(after === 'true|true', `${rec.case}: the tick and the other side's change both landed: ` + after);
      ok(sh === 'linked' || sh === 'note', `${rec.case}: the home linked, or a line for Tim: ` + sh);
    }
    // busy: Tim holds the lead longer than the tick's tries
    for (const c of BUSY) {
      const [o, t] = await pair(other(c, true, 3.5), tickCall(c));
      const kept = (await psql(`select relab_pick is null from public.report_signups where id = '${rc['sid' + c.i]}'`)).o;
      const again = await psql(tickCall(c));
      const after = await landed(c), sh = await shape(c);
      const rec = { case: 'Tim holding the lead 3.5 s', other: [o.c, last(o), o.ms], tick: [t.c, last(t), t.ms], nothingKept: kept, again: [again.c, last(again)], landed: after, shape: sh };
      out.busy.push(rec);
      ok(!dl([o, t, again]) && o.c === 0 && t.c === 0 && again.c === 0, `${rec.case}: no deadlock and no error: ` + JSON.stringify(rec));
      ok(last(t) === 'busy' && t.ms < o.ms && kept === 't', `${rec.case}: "busy" before Tim finished, with nothing kept: ` + JSON.stringify(rec));
      ok(last(again) === 'ok' && after === 'true|true' && sh === 'linked', `${rec.case}: tried again, the tick landed and linked the home: ` + JSON.stringify(rec));
    }
    for (const c of CONTROLS) {
      const rs = await pair(other(c, true), tickCall(c, 'agent_report_relab_tick_ctl'));
      const rec = { control: 'plain waiting locks against ' + c.tap, results: rs.map(r => r.c + ' ' + (r.e.split('\n').find(l => /ERROR/.test(l)) || last(r))) };
      out.controls.push(rec);
      ok(dl(rs), `control ${rec.control}: the deadlock is seen: ` + JSON.stringify(rec));
    }

    // the trail across real transactions: a fresh first open makes "Call ..." (checked in set-up); Tim's tick-off, committed, makes the
    // week check; closing the lead closes it and nothing follows
    const tr = await psql(`
      ${AGENT}
      create temp table x (lid uuid);
      insert into x select lead_id from public.report_signups where email = 'rb-furace-1@example.com';
      select public.agent_lead_step((select lid from x), '{"done":true}'::jsonb) is not null;
      select coalesce((select title || '|' || source from public.crm_tasks where lead_id = (select lid from x) and done_at is null), 'none');
      select (public.agent_lead_close((select lid from x), 'no_reply', '')->>'status');
      select coalesce((select title from public.crm_tasks where lead_id = (select lid from x) and done_at is null), 'none');`);
    const lines = tr.o.split('\n');
    out.trail = { c: tr.c, lines, e: tr.e.split('\n')[0] };
    ok(tr.c === 0 && /^Week check: call Rbrace\|report_trail:7$/.test(lines[lines.length - 3]) && lines[lines.length - 1] === 'none', 'the trail across real transactions: ' + JSON.stringify(out.trail));

    // (third review) the safety net never waits: a trail step left open on that closed lead (as when the stop's tries ran out), held by
    // another transaction for 1.5 s that then rolls back (so its tidy never runs); 0.3 s in, Tim ticks another lead's trail step (its
    // next step runs the sweep). The tick ends at once with its week check, the held step is left; the next stop (closing that other
    // lead) sweeps it.
    const lid1 = (await psql(`select lead_id from public.report_signups where email = 'rb-furace-1@example.com'`)).o, lidB = rc['lid' + BUSY[0].i];
    const stale = (await psql(`insert into public.crm_tasks (title, due_at, source, lead_id) values ('Call Rbrace', now(), 'report_trail:1', '${lid1}') returning id;`)).o.split('\n').pop();
    const [hold, tk] = await pair(`begin; select 1 from public.crm_tasks where id = '${stale}' for update; select pg_sleep(1.5); rollback;`,
      `${AGENT} select jsonb_array_length(public.agent_lead_step('${lidB}', '{"done":true}'::jsonb)) > 0;`);
    const mid = (await psql(`select (select done_at is null from public.crm_tasks where id = '${stale}') || '|' || exists (select 1 from public.crm_tasks where lead_id = '${lidB}' and done_at is null and source = 'report_trail:7');`)).o;
    const cl = await psql(`${AGENT} select (public.agent_lead_close('${lidB}', 'no_reply', '')->>'status');`);
    const end = (await psql(`select (select done_at is not null from public.crm_tasks where id = '${stale}') || '|' || not exists (select 1 from public.crm_tasks where lead_id = '${lidB}' and done_at is null);`)).o;
    out.sweep = { hold: [hold.c, hold.ms], tick: [tk.c, last(tk), tk.ms], mid, close: [cl.c, last(cl)], end, e: (hold.e + ' ' + tk.e + ' ' + cl.e).trim().split('\n')[0] };
    ok(hold.c === 0 && tk.c === 0 && cl.c === 0 && last(tk) === 't' && !out.sweep.e, 'the sweep: no error: ' + JSON.stringify(out.sweep));
    ok(tk.ms < hold.ms - 500, 'the sweep never waits: the tick ended before the holder let go: ' + JSON.stringify(out.sweep));
    ok(mid === 'true|true', 'the held step left for later, the tick\'s own week check made: ' + JSON.stringify(out.sweep));
    ok(end === 'true|true', 'the next stop swept the step left open: ' + JSON.stringify(out.sweep));

    // (second review) the trail against the "Same person" join, on a second lead whose trail step still names the duplicate
    out.joins = []; out.jcontrols = [];
    const joinSide = (c, hold) => `${AGENT} ${hold ? `begin; select 1 from public.crm_contacts where id in ('${rc['cid' + c.i]}', '${rc['k' + c.i]}') order by id for update; select pg_sleep(0.8); ` : ''}select public.agent_person_link_resolve('${rc['link' + c.i]}', true)->>'matched_by';${hold ? ' commit;' : ''}`;
    const tapCall = c => c.tap === 'joinconnect' ? `select (public.agent_lead_connect('${rc['l2_' + c.i]}')->>'connected_at') is not null;`
      : `select jsonb_array_length(public.agent_lead_step('${rc['l2_' + c.i]}', '{"done":true}'::jsonb)) > 0;`;
    const tapSide = (c, hold) => `${AGENT} ${hold ? 'begin; ' : ''}${tapCall(c)}${hold ? ' select pg_sleep(0.8); commit;' : ''}`;
    // the join landed (the first lead is the kept person's, the duplicate's step on the second lead names the kept person too), and Tim's
    // tap landed: connected with no open trail step left, or the step ticked with the week check made
    const joinLanded = async c => {
      const i = c.i, l2 = rc['l2_' + i], t2 = rc['t2_' + i];
      const r = await psql(`select coalesce((select contact_id = '${rc['k' + i]}' from public.leads where id = '${rc['lid' + i]}'), false)
        || '|' || coalesce((select contact_id = '${rc['k' + i]}' and done_at is not null from public.crm_tasks where id = '${t2}'), false)
        || '|' || ${c.tap === 'joinconnect'
          ? `coalesce((select connected_at is not null from public.leads where id = '${l2}'), false) || '|' || not exists (select 1 from public.crm_tasks where lead_id = '${l2}' and done_at is null and source like 'report\\_trail:%')`
          : `exists (select 1 from public.crm_tasks where lead_id = '${l2}' and done_at is null and source = 'report_trail:7') || '|' || coalesce((select coalesce(contact_id::text, 'left off') from public.crm_tasks where lead_id = '${l2}' and done_at is null), 'none')`};`);
      return r.o;
    };
    for (const c of JOINS) {
      const [a, b] = c.first === 'join' ? await pair(joinSide(c, true), tapSide(c, false)) : await pair(tapSide(c, true), joinSide(c, false));
      const [jn, tp] = c.first === 'join' ? [a, b] : [b, a];
      const after = await joinLanded(c);
      const rec = { case: c.tap + ', ' + (c.first === 'join' ? 'the join first' : 'Tim\'s tap first'), join: [jn.c, last(jn), jn.ms], tap: [tp.c, last(tp), tp.ms], landed: after, e: (jn.e + ' ' + tp.e).trim().split('\n')[0] };
      out.joins.push(rec);
      ok(!dl([jn, tp]) && jn.c === 0 && tp.c === 0 && !rec.e, `${rec.case}: no deadlock and no error: ` + JSON.stringify(rec));
      ok(last(jn) === 'tim' && last(tp) === 't', `${rec.case}: both answered as expected: ` + JSON.stringify(rec));
      ok(/^true\|true\|true\|/.test(after) && (c.tap === 'jointick' || after === 'true|true|true|true'), `${rec.case}: the join and Tim's tap both landed, and no trail step left open on the connected lead: ` + after);
    }
    // controls, last (they change the triggers): the stop as it was before the second review (at the update, waiting), and the next
    // step's checks waiting for the person, each against "join first", must deadlock
    for (const c of JCONTROLS) {
      if (c.control === 'stop') {
        const r = await psql(`drop trigger report_trail_stop on public.leads;
          create function public.report_trail_stop_was() returns trigger language plpgsql security definer set search_path = public as $f$
          begin update public.crm_tasks set done_at = now() where lead_id = new.id and done_at is null and source like 'report\\_trail:%'; return null; end $f$;
          create trigger report_trail_stop_was after update of status, connected_at, became_file_at on public.leads for each row
            when ((old.status = 'open' and new.status <> 'open') or (old.connected_at is null and new.connected_at is not null)
               or (old.became_file_at is null and new.became_file_at is not null)) execute function public.report_trail_stop_was();`);
        if (r.c) throw new Error('control (stop): ' + r.e);
      } else {
        const nx = (await psql(`select pg_get_functiondef('public.report_trail_next()'::regprocedure)`)).o;
        const was = nx.replace(/ for key share nowait/g, ' for key share');
        ok(was !== nx && !/ nowait/.test(was), 'the control copy of the next step was made');
        const r = await psql(was + ';');
        if (r.c) throw new Error('control (next): ' + r.e);
      }
      const rs = await pair(joinSide(c, true), tapSide(c, false));
      const rec = { control: (c.control === 'stop' ? 'the stop as it was' : 'the next step waiting for the person') + ', against the join holding the records', results: rs.map(r => r.c + ' ' + (r.e.split('\n').find(l => /ERROR/.test(l)) || last(r))) };
      out.jcontrols.push(rec);
      ok(dl(rs), `control ${rec.control}: the deadlock is seen: ` + JSON.stringify(rec));
    }
  } catch (e) { errs.push('crashed: ' + e.message); }
  finally { try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('scratch database not dropped: ' + e.message); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exit(errs.length ? 1 : 0);
})();
