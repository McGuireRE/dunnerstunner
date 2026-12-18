// Race test for migration 068 (the Dunedin Sales Report), on a LOCAL PostgreSQL stand-in only (never the live project): each of Tim's
// taps that takes the rows a visitor's steps change, and the visitor's steps on the same lead at the same moment, in two real
// sessions, both ways round.
// (Seventh review) The sixth review made the steps take the lead's person_links rows first, then the person, then the lead (the order
// of Tim's "Same person"). That deadlocked with his lead screens and "I've connected", which take the lead first; the order before it
// (the person, then the lead) deadlocked with "Same person". So now, after the sign-up's own row, report_public_more takes every row of
// Tim's records it changes in one block, each "nowait": if one is held, the block lets go of all of them, pauses and tries again (8
// tries), else answers "busy" with nothing kept. report_public_report runs report_signup_join (the first open) the same way.
//
// Makes a scratch database from the stand-in (srtest: the chain to 063 plus tests/sales-report-standin.sql), applies 068, then one
// lead per case (made by a real sign-up and first open). For each of Tim's taps:
//   same        agent_person_link_resolve (061), "Same person" on the lead's own row with the question (its first lock: that row)
//   main        agent_lead_person {as: main}, a new person to connect with first (first lock: the lead)
//   add_first   agent_lead_people_add with connect_first (it calls agent_lead_people_set) (first lock: the lead)
//   remove      agent_lead_people_set {remove: true}, a partner taken off the lead (first lock: the lead)
//   use_record  agent_lead_use_record, the lead moved to another profile-only record of its place (first lock: the lead)
//   connect     agent_lead_connect, "I've connected" (lead_connect_person writes the person) (first lock: the lead)
//   join        agent_lead_people_add of a household partner with the same email, against the visitor's FIRST OPEN
//               (report_public_report, whose report_signup_join finds them by that email and writes the mobile line on their open
//               sales report lead) (first lock: the lead)
// Tim first: Tim's session takes his tap's first lock, pauses 0.8 s, then runs the real tap; 0.3 s in, the visitor's steps (the yes,
// address, timing and "Ask Tim to call me"; for join, the first open). The visitor must finish after Tim, with ok.
// The visitor first: the visitor's steps in a transaction held 0.8 s; 0.3 s in, Tim's real tap. Tim must finish after the visitor.
// Both: no deadlock, no other error, and both sides' changes there afterwards.
// Busy: Tim holds the lead 3.5 s (longer than the visitor's tries); the visitor is answered "busy" with nothing kept, and the same
// steps tried again afterwards land. The same for a first open (nothing made, then made).
// Controls (to show the test sees a deadlock when there is one): copies of the steps made in the scratch database with the earlier
// lock statements put back (the rest of the function as now): "old6" (1d0b54c: the person_links rows, the person, the lead), "old5"
// (4ee6d64: the person, then the lead), "byid" (old6 in plain id order), and "oldj" (report_signup_join as at 1d0b54c, run from a
// copy of report_public_report). Each is run Tim first against the tap it was seen to deadlock with, and must deadlock.
// Any other error fails the test. The scratch database is dropped afterwards; srtest is only read (as the template).
// Run: TZ=Pacific/Auckland node onboarding/tests/sales-report-race.js   (SR_TEMPLATE, default srtest; SR_PSQL, default "sudo -u
// postgres psql"; SR_CREATEDB and SR_DROPDB likewise.) About a minute. Named .js, not .test.js, so run-all.js doesn't run it (it needs
// PostgreSQL).
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const T = process.env.SR_TEMPLATE || 'srtest', DB = 'srrace_' + process.pid;
const cmd = (v, d) => (process.env[v] || d).split(' ');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
const psql = (sql) => new Promise((res) => { const p = spawn(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp' }); let o = '', e = ''; p.stdout.on('data', d => o += d); p.stderr.on('data', d => e += d); p.on('close', c => res({ c, o: o.trim(), e: e.trim() })); p.stdin.end(sql); });
const errs = [], out = { cases: [], busy: [], controls: [] }; const ok = (c, m) => { if (!c) errs.push(m); };
const AGENT = `select set_config('request.jwt.claims', json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, false);`;
const wait = ms => new Promise(r => setTimeout(r, ms));
const q = s => s.replace(/'/g, "''");

// the lock statements of report_public_more as they were (for the controls), put in place of the new block
const OLD6 = `  perform 1 from public.person_links x
   where (x.source = 'lead' and x.source_id = s.lead_id) or (x.source = 'lead_person' and x.source_id in (select y.id from public.lead_people y where y.lead_id = s.lead_id))
   order by (x.doubt is null), x.id for update of x;
  select * into k from public.crm_contacts where id = s.contact_id for update;
  if k.id is not null and k.archived_at is null then
    c := k;
  else
    while k.id is not null and k.archived_at is not null and hops < 5
      and coalesce(k.custom->>'joined_to', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and (k.custom->>'joined_to')::uuid <> k.id loop
      select * into k from public.crm_contacts where id = (k.custom->>'joined_to')::uuid for update;
      hops := hops + 1;
    end loop;
  end if;
  select * into l from public.leads where id = s.lead_id for update;
`;
const OLD5 = OLD6.replace(/  perform 1 from public\.person_links x\n[^;]*;\n/, '');
const BYID = OLD6.replace('order by (x.doubt is null), x.id for update of x', 'order by x.id for update of x');

// the cases: [name, Tim's tap, kind of lead]
const TAPS = ['same', 'main', 'add_first', 'remove', 'use_record', 'connect', 'join'];
const CASES = [];
for (const tap of TAPS) for (const first of ['tim', 'visitor']) CASES.push({ tap, first });
const BUSY = [{ tap: 'connect', busy: true }, { tap: 'join', busy: true }];
const CONTROLS = [['old5', 'same'], ['byid', 'same'], ['old6', 'main'], ['old6', 'add_first'], ['old6', 'remove'], ['old6', 'use_record'], ['old6', 'connect'], ['old5', 'connect'], ['oldj', 'join']];
const ALL = [...CASES, ...BUSY, ...CONTROLS.map(([fn, tap]) => ({ tap, control: fn }))];
ALL.forEach((c, i) => { c.i = i + 1; });

(async () => {
  execFileSync(C0, [...CA, '-T', T, DB], { cwd: '/tmp' });
  try {
    const mig = await psql(fs.readFileSync(path.join(__dirname, '..', 'migrations', '068_sales_report.sql'), 'utf8'));
    if (mig.c) throw new Error('068 did not apply: ' + mig.e);
    // the controls: copies with the earlier lock statements put back
    const defOf = async sig => (await psql(`select pg_get_functiondef('${sig}'::regprocedure)`)).o;
    const more = await defOf('public.report_public_more(text,text,jsonb)');
    const blockRe = /  for i in 1 \.\. 8 loop\n[\s\S]*?\n    perform pg_sleep\([^\n]*\n  end loop;\n/;
    ok(blockRe.test(more), 'the new block is found in report_public_more');
    const ctl = (name, locks) => more.replace(blockRe, () => locks).replace('public.report_public_more(', `public.report_public_more_${name}(`)
      .replace(/for no key update;   -- \(seventh review\) already held/g, 'for update;');
    const join = await defOf('public.report_signup_join(uuid)'), rep = await defOf('public.report_public_report(text,text)');
    const joinLocks = /  perform 1 from public\.crm_contacts where id = cid for no key update nowait;\n[\s\S]*?message = 'The lead changed';\n  end if;\n/;
    ok(joinLocks.test(join), 'the lock section is found in report_signup_join');
    const joinOld = join.replace(joinLocks, () => `  select l.id into lid from public.leads l where l.contact_id = cid and l.status = 'open' and l.became_file_at is null and l.came_from like 'Dunedin sales report%'
   order by l.created_at desc limit 1;\n`).replace('public.report_signup_join(', 'public.report_signup_join_oldj(');
    const repOld = rep.replace('public.report_public_report(', 'public.report_public_report_oldj(').replace('perform public.report_signup_join(s.id);', 'perform public.report_signup_join_oldj(s.id);');
    const made = [ctl('old6', OLD6), ctl('old5', OLD5), ctl('byid', BYID), joinOld, repOld];
    ok(made.every((d, k) => d !== [more, more, more, join, rep][k]) && made.slice(0, 4).every(d => !/ nowait;/.test(d) && !/exception when lock_not_available/.test(d))
      && /report_signup_join_oldj\(s\.id\)/.test(made[4]), 'the control copies were made with the earlier lock statements');
    const mk = await psql(made.map(d => d + ';').join('\n'));
    if (mk.c) throw new Error('control copies: ' + mk.e);

    // one lead per case, made by a real sign-up and first open
    const setup = await psql(`
      create table public.rc (k text primary key, v text);
      ${AGENT}
      do $s$ declare good text := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint); tk text; kk uuid; r public.report_signups; lk uuid; pid uuid; j jsonb;
        cs jsonb := '${JSON.stringify(ALL.map(c => ({ i: c.i, tap: c.tap })))}'::jsonb; c jsonb; i int; ln text;
      begin
        for c in select * from jsonb_array_elements(cs) loop
          i := (c->>'i')::int; ln := 'R' || chr(96 + (i - 1) / 26 + 1) || chr(96 + (i - 1) % 26 + 1) || 'ce';
          if c->>'tap' = 'same' then
            -- someone already on record with the same name and mobile: the lead's own row carries the "Same person?" question
            insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbrace ' || ln, 'Rbrace ' || ln, 'lead', 'unknown') returning id into kk;
            perform public.lead_method(kk, 'email', 'rb-race-own-' || i || '@example.com', null, 'given', null, null);
            perform public.lead_method(kk, 'phone', '029 9999 9' || lpad(i::text, 3, '0'), null, 'given', null, null);
            insert into public.rc values ('k' || i, kk);
          end if;
          tk := public.report_public_signup(jsonb_build_object('first_name', 'Rbrace', 'last_name', ln, 'email', 'rb-race-' || i || '@example.com',
            'mobile', '029 9999 9' || lpad(i::text, 3, '0'), 'stamp', good), 'rb-race-net-' || i)->>'token';
          perform public.report_public_report(tk, 'rb-race-net-' || i);
          select * into r from public.report_signups where email = 'rb-race-' || i || '@example.com';
          insert into public.rc values ('tk' || i, tk), ('lid' || i, r.lead_id), ('cid' || i, r.contact_id), ('sid' || i, r.id);
          if c->>'tap' = 'same' then
            -- the lead's own row is given an id that sorts AFTER its lead_person row (the order that deadlocked an "order by id" lock)
            update public.person_links set id = ('00000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid where source = 'lead_person' and source_id = (select id from public.lead_people where lead_id = r.lead_id);
            update public.person_links set id = ('ffffffff-ffff-4fff-bfff-' || lpad(i::text, 12, '0'))::uuid where source = 'lead' and source_id = r.lead_id and doubt_contact_id = kk returning id into lk;
            insert into public.rc values ('link' || i, lk);
          elsif c->>'tap' = 'remove' then
            -- a partner on the lead (not the one to connect with first), for Tim to take off
            j := public.agent_lead_people_add(r.lead_id, jsonb_build_object('part', 'co_buyer', 'name', 'Rbrace Partner' || ln, 'email', 'rb-race-partner-' || i || '@example.com'));
            insert into public.rc values ('pc' || i, j->>'contact_id');
          elsif c->>'tap' = 'use_record' then
            -- they gave their address earlier (a seller lead at a new profile-only place); another profile-only record of the place
            perform public.report_public_more(tk, 'rb-race-net-' || i, jsonb_build_object('address', i || ' Rbtest Race Road, Rbvale'));
            select x.property_id into pid from public.lead_property_for(i || ' Rbtest Race Place, Rbvale') x;
            insert into public.rc values ('p2' || i, pid);
          elsif c->>'tap' = 'join' then
            -- their record has a second email; a second sign-up with it (same name, another mobile) is opened in the race, and finds
            -- them by that email: their open sales report lead gets the mobile line
            perform public.lead_method(r.contact_id, 'email', 'rb-race-second-' || i || '@example.com', null, 'given', null, null);
            tk := public.report_public_signup(jsonb_build_object('first_name', 'Rbrace', 'last_name', ln, 'email', 'rb-race-second-' || i || '@example.com',
              'mobile', '029 9998 9' || lpad(i::text, 3, '0'), 'stamp', good), 'rb-race-net2-' || i)->>'token';
            insert into public.rc values ('tkj' || i, tk), ('sidj' || i, (select id from public.report_signups where email = 'rb-race-second-' || i || '@example.com'));
          end if;
        end loop;
      end $s$;
      select count(*) from public.rc where k like 'lid%' and v is not null;`);
    if (setup.c) throw new Error('set-up failed: ' + setup.e);
    ok(setup.o.split('\n').pop() === String(ALL.length), 'set-up: every case has its lead: ' + setup.o.split('\n').pop());
    const rc = {}; (await psql('select k, v from public.rc')).o.split('\n').forEach(l => { const [k, v] = l.split('|'); rc[k] = v; });
    const chk = (await psql(`select count(*) from public.person_links where doubt is not null and id in (${ALL.filter(c => c.tap === 'same').map(c => `'${rc['link' + c.i]}'`).join(',')})`)).o;
    ok(chk === String(ALL.filter(c => c.tap === 'same').length), 'set-up: each "same" lead has its question on the lead\'s own row: ' + chk);
    const chk2 = (await psql(`select count(*) from public.person_links where doubt is not null and source = 'lead' and source_id in (${ALL.filter(c => c.tap !== 'same').map(c => `'${rc['lid' + c.i]}'`).join(',')})`)).o;
    ok(chk2 === '0', 'set-up: no other lead has a question: ' + chk2);

    // the visitor's steps, and Tim's taps (with the first lock each takes, for "Tim first")
    const visitor = (c, hold, fn) => {
      const i = c.i;
      const call = c.tap === 'join'
        ? `select coalesce(public.${fn || 'report_public_report'}('${rc['tkj' + i]}', 'rb-race-net-j${i}')->>'reason', 'ok');`
        : `select coalesce(public.${fn || 'report_public_more'}('${rc['tk' + i]}', 'rb-race-net-${i}', ('${c.tap === 'use_record' ? '{"consent":"true","timing":"soon","call":"true"}'
          : `{"consent":"true","address":"${i} Rbtest Race Street, Rbvale","timing":"soon","call":"true"}`}')::jsonb)->>'reason', 'ok');`;
      return `${hold ? 'begin; ' : ''}${call}${hold ? ' select pg_sleep(0.8); commit;' : ''}`;
    };
    const tapCall = (c) => {
      const i = c.i, lid = rc['lid' + i];
      return {
        same: `select public.agent_person_link_resolve('${rc['link' + i]}', true)->>'matched_by';`,
        main: `select (public.agent_lead_person('${lid}', '{"as":"main","name":"Rbrace Other${i}x","email":"rb-race-other-${i}@example.com"}'::jsonb)->>'contact_id') is not null;`,
        add_first: `select (public.agent_lead_people_add('${lid}', '{"part":"co_buyer","name":"Rbrace Firstof${i}x","email":"rb-race-first-${i}@example.com","connect_first":true}'::jsonb)->>'connect_first') = 'true';`,
        remove: `select (public.agent_lead_people_set('${lid}', '${rc['pc' + i]}', '{"remove":true}'::jsonb)->>'removed') = '${rc['pc' + i]}';`,
        use_record: `select (public.agent_lead_use_record('${lid}', '${rc['p2' + i]}', '${i} Rbtest Race Place, Rbvale')->>'property_id') = '${rc['p2' + i]}';`,
        connect: `select (public.agent_lead_connect('${lid}')->>'connected_at') is not null;`,
        join: `select (public.agent_lead_people_add('${lid}', '{"part":"co_buyer","name":"Rbrace Household${i}x","email":"rb-race-second-${i}@example.com"}'::jsonb)->>'contact_id') is not null;`,
      }[c.tap];
    };
    const firstLock = c => c.tap === 'same' ? `select 1 from public.person_links where id = '${rc['link' + c.i]}' for update;` : `select 1 from public.leads where id = '${rc['lid' + c.i]}' for update;`;
    const tim = (c, hold, secs) => `${AGENT} ${hold ? `begin; ${firstLock(c)} select pg_sleep(${secs || 0.8}); ` : ''}${tapCall(c)}${hold ? ' commit;' : ''}`;
    const timOk = c => c.tap === 'same' ? 'tim' : 't';   // psql shows true as t
    const pair = async (first, second) => {
      const t0 = Date.now(), at = () => Date.now() - t0;
      const a = psql(first).then(r => Object.assign(r, { ms: at() }));
      await wait(300);
      const b = psql(second).then(r => Object.assign(r, { ms: at() }));
      return Promise.all([a, b]);
    };
    const dl = rs => rs.some(r => /deadlock/i.test(r.e));
    const last = r => r.o.split('\n').pop();
    // the visitor's steps landed (on the sign-up and the lead), and Tim's tap landed
    const landed = async c => {
      const i = c.i, lid = rc['lid' + i], sid = rc['sid' + i];
      const v = c.tap === 'join'
        ? `(select s.opened_at is not null and s.contact_id = '${rc['cid' + i]}' and s.lead_id = '${lid}' from public.report_signups s where s.id = '${rc['sidj' + i]}')
           and (select position('Gave the mobile 029 9998 9${String(i).padStart(3, '0')} on the form.' in l.said) > 0 from public.leads l where l.id = '${lid}')`
        : `(select s.consent and s.timing = 'soon' and s.call_asked_at is not null and s.more_at is not null ${c.tap === 'use_record' ? '' : `and s.address = '${i} Rbtest Race Street, Rbvale'`} from public.report_signups s where s.id = '${sid}')
           and (select position('Said yes to your monthly market update.' in l.said) > 0 and position('Asked Tim to call them.' in l.said) > 0 and position('Thinking of moving: in the next 6 months.' in l.said) > 0 from public.leads l where l.id = '${lid}')
           and exists (select 1 from public.crm_tasks t where t.lead_id = '${lid}' and t.done_at is null and t.due_at <= now())`;
      const t = {
        same: `(select contact_id = '${rc['k' + i]}' from public.leads where id = '${lid}') and (select archived_at is not null and custom->>'joined_to' = '${rc['k' + i]}' from public.crm_contacts where id = '${rc['cid' + i]}')`,
        main: `(select l.contact_id <> '${rc['cid' + i]}' and c.display_name = 'Rbrace Other${i}x' from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.id = '${lid}')`,
        add_first: `(select c.display_name = 'Rbrace Firstof${i}x' from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.id = '${lid}')`,
        remove: `not exists (select 1 from public.lead_people where lead_id = '${lid}' and contact_id = '${rc['pc' + i]}')`,
        use_record: `(select property_id = '${rc['p2' + i]}' from public.leads where id = '${lid}') and not exists (select 1 from public.person_links where source = 'lead' and source_id = '${lid}' and property_id is distinct from '${rc['p2' + i]}')`,
        connect: `(select l.connected_at is not null and c.relationship = 'contact' from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.id = '${lid}')`,
        join: `exists (select 1 from public.lead_people x join public.crm_contacts c on c.id = x.contact_id where x.lead_id = '${lid}' and c.display_name = 'Rbrace Household${i}x')`,
      }[c.tap];
      return (await psql(`select coalesce((${v}), false) || '|' || coalesce((${t}), false);`)).o;
    };
    // the extra check for "same", Tim first: the yes, address and timing on the record the join kept, the sign-up repointed there
    const sameKept = async c => (await psql(`select (select contact_id = '${rc['k' + c.i]}' from public.report_signups where id = '${rc['sid' + c.i]}')
        and coalesce((select marketing_consent = 'opted_in' and consent_source = 'Dunedin sales report' from public.crm_contacts where id = '${rc['k' + c.i]}'), false)
        and coalesce((select l.kind = 'seller' and l.contact_id = '${rc['k' + c.i]}' and l.property_id is not null and coalesce(l.notes, '') = '' from public.leads l where l.id = '${rc['lid' + c.i]}'), false)
        and coalesce((select part = 'owner' from public.lead_people where lead_id = '${rc['lid' + c.i]}' and contact_id = '${rc['k' + c.i]}'), false)`)).o;

    for (const c of CASES) {
      const [a, b] = c.first === 'tim' ? await pair(tim(c, true), visitor(c, false)) : await pair(visitor(c, true), tim(c, false));
      const [t, v] = c.first === 'tim' ? [a, b] : [b, a];
      const after = await landed(c);
      const rec = { case: c.tap + ', ' + (c.first === 'tim' ? 'Tim first' : 'the visitor first'), tim: [t.c, last(t), t.ms], visitor: [v.c, last(v), v.ms], landed: after, e: (t.e + ' ' + v.e).trim().split('\n')[0] };
      if (c.tap === 'same' && c.first === 'tim') rec.keptRecord = await sameKept(c);
      out.cases.push(rec);
      ok(!dl([t, v]) && t.c === 0 && v.c === 0 && !rec.e, `${rec.case}: no deadlock and no error: ` + JSON.stringify(rec));
      ok(last(v) === 'ok' && last(t) === timOk(c), `${rec.case}: both answered as expected: ` + JSON.stringify(rec));
      ok(c.first === 'tim' ? v.ms >= t.ms - 50 && v.ms >= 750 : t.ms >= v.ms - 50 && t.ms >= 750, `${rec.case}: the second waited for the first: ` + JSON.stringify(rec));
      ok(after === 'true|true', `${rec.case}: the visitor's steps and Tim's tap both landed: ` + after);
      if (rec.keptRecord !== undefined) ok(rec.keptRecord === 't', `${rec.case}: the yes, address and timing on the record the join kept: ` + rec.keptRecord);
    }
    // busy: Tim holds the lead longer than the visitor's tries; "busy" with nothing kept, then the same steps again land
    for (const c of BUSY) {
      const [t, v] = await pair(tim(c, true, 3.5), visitor(c, false));
      const kept = c.tap === 'join'
        ? (await psql(`select opened_at is null and contact_id is null and lead_id is null from public.report_signups where id = '${rc['sidj' + c.i]}'`)).o
        : (await psql(`select not consent and timing is null and call_asked_at is null and address = '' and more_at is null from public.report_signups where id = '${rc['sid' + c.i]}'`)).o;
      const again = await psql(visitor(c, false));
      const after = await landed(c);
      const rec = { case: c.tap + ', Tim holding the lead 3.5 s', tim: [t.c, last(t), t.ms], visitor: [v.c, last(v), v.ms], nothingKept: kept, again: [again.c, last(again)], landed: after, e: (t.e + ' ' + v.e + ' ' + again.e).trim().split('\n')[0] };
      out.busy.push(rec);
      ok(!dl([t, v, again]) && t.c === 0 && v.c === 0 && again.c === 0 && !rec.e, `${rec.case}: no deadlock and no error: ` + JSON.stringify(rec));
      ok(last(v) === 'busy' && v.ms < t.ms && v.ms < 3500 && kept === 't', `${rec.case}: "busy" before Tim finished, with nothing kept: ` + JSON.stringify(rec));
      ok(last(t) === timOk(c) && last(again) === 'ok' && after === 'true|true', `${rec.case}: tried again, the steps landed, and Tim's tap too: ` + JSON.stringify(rec));
    }
    // the controls: Tim first against the earlier lock statements; each must deadlock
    for (const [fn, tap] of CONTROLS) {
      const c = ALL.find(x => x.control === fn && x.tap === tap);
      const rs = await pair(tim(c, true), visitor(c, false, tap === 'join' ? 'report_public_report_oldj' : 'report_public_more_' + fn));
      const rec = { control: fn + ' against ' + tap, results: rs.map(r => r.c + ' ' + (r.e.split('\n').find(l => /ERROR/.test(l)) || last(r))) };
      out.controls.push(rec);
      ok(dl(rs), `control ${rec.control}: the deadlock is seen: ` + JSON.stringify(rec));
    }

    // (eighth review) the first open's choices, checked again once its rows are held. Tim's change lands in the moment between the
    // first open's unlocked read and its lock (made wide here: in this scratch database only, person_find is wrapped so that, in a
    // session with rb.slow on, it pauses 0.6 s after its read; for the lead, a copy of the join pauses 0.6 s after reading the lead's
    // id). The visitor goes first; 0.3 s in, Tim's real tap, which finishes at once.
    //   archive     Tim archives the person the email found (agent_person_archive): the first open must not join the archived record
    //               (it tries again and person_find makes a new person). Control "old8" (report_signup_join as at 879cbca, no check
    //               after the lock) joins the archived record, so the test sees it.
    //   email_off   Tim takes the email off that person (agent_contact_method remove): the same, a new person.
    //   lead_closed Tim closes their open sales report lead (agent_lead_close): the lead is checked by its id once held, found closed,
    //               and the open tries again: one new open lead, no second.
    //   lead_edited Tim closes and reopens it in one go (a changed row that still qualifies): that lead is used, no new lead.
    {
      const E8 = ['archive', 'email_off', 'old8', 'lead_closed', 'lead_edited'];
      const wrap = await psql(`
        alter function public.person_find(text, text, text, uuid, boolean, text) rename to person_find_fast;
        create function public.person_find(p_name text, p_pref text, p_email text, p_property uuid, p_informal boolean, p_source text,
          out contact_id uuid, out matched_by text, out doubt text, out doubt_contact uuid) returns record language plpgsql security definer set search_path = public as $w$
        begin
          select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into contact_id, matched_by, doubt, doubt_contact from public.person_find_fast(p_name, p_pref, p_email, p_property, p_informal, p_source) x;
          if current_setting('rb.slow', true) = 'on' then perform pg_sleep(0.6); end if;
        end $w$;`);
      if (wrap.c) throw new Error('person_find wrapper: ' + wrap.e);
      const join8 = (await defOf('public.report_signup_join(uuid)')), rep8 = (await defOf('public.report_public_report(text,text)'));
      const recheck = /  if mb <> 'new' then\n    perform 1 from public\.crm_contact_methods m [^\n]* for update nowait;\n[\s\S]*?\n  end if;\n/;
      const leadRead = /(   order by l\.created_at desc, l\.id desc limit 1;\n)(  if lid is not null then\n)/;
      ok(recheck.test(join8) && leadRead.test(join8), 'the eighth review\'s checks are found in report_signup_join');
      const copies = [
        join8.replace(recheck, () => `  perform 1 from public.crm_contact_methods m where m.contact_id = cid and m.kind = 'email' and m.value_norm = s.email for update nowait;\n`)
          .replace('public.report_signup_join(', 'public.report_signup_join_old8('),
        rep8.replace('public.report_public_report(', 'public.report_public_report_old8(').replace('perform public.report_signup_join(s.id);', 'perform public.report_signup_join_old8(s.id);'),
        join8.replace(leadRead, (m, a, b) => a + '  perform pg_sleep(0.6);\n' + b).replace('public.report_signup_join(', 'public.report_signup_join_slowl('),
        rep8.replace('public.report_public_report(', 'public.report_public_report_slowl(').replace('perform public.report_signup_join(s.id);', 'perform public.report_signup_join_slowl(s.id);'),
      ];
      ok(copies.every(d => d !== join8 && d !== rep8) && !/'The person changed'/.test(copies[0]) && /perform pg_sleep\(0\.6\);\n  if lid is not null/.test(copies[2]), 'the eighth review\'s copies were made');
      const mk8 = await psql(copies.map(d => d + ';').join('\n'));
      if (mk8.c) throw new Error('eighth review copies: ' + mk8.e);
      const set8 = await psql(`
        ${AGENT}
        do $s$ declare good text := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint); kk uuid; tk text; r public.report_signups; nm text; e text;
        begin
          foreach nm in array array['${E8.join("','")}'] loop
            e := 'rb-race8-' || replace(nm, '_', '-') || '@example.com';
            if nm in ('archive', 'email_off', 'old8') then
              -- someone already on record with this name and email (no goal of their own), found by the first open's email
              insert into public.crm_contacts (kind, display_name, legal_name, relationship, marketing_consent) values ('person', 'Rbrace Eight' || translate(nm, '_8', 'xe'), 'Rbrace Eight' || translate(nm, '_8', 'xe'), 'contact', 'unknown') returning id into kk;
              perform public.lead_method(kk, 'email', e, null, 'given', null, null);
              insert into public.rc values ('e8k_' || nm, kk), ('e8m_' || nm, (select id from public.crm_contact_methods where contact_id = kk and kind = 'email'));
              tk := public.report_public_signup(jsonb_build_object('first_name', 'Rbrace', 'last_name', 'Eight' || translate(nm, '_8', 'xe'), 'email', e, 'mobile', '029 9997 9001', 'stamp', good), 'rb-race8-net-' || nm)->>'token';
              insert into public.rc values ('e8tk_' || nm, tk), ('e8sid_' || nm, (select id from public.report_signups where email = e));
            else
              -- their open sales report lead (a first sign-up opened), a second email on their record and a second sign-up with it
              tk := public.report_public_signup(jsonb_build_object('first_name', 'Rbrace', 'last_name', 'Eight' || translate(nm, '_8', 'xe'), 'email', e, 'mobile', '029 9997 9002', 'stamp', good), 'rb-race8-net-' || nm)->>'token';
              perform public.report_public_report(tk, 'rb-race8-net-' || nm);
              select * into r from public.report_signups where email = e;
              perform public.lead_method(r.contact_id, 'email', 'rb-race8-second-' || replace(nm, '_', '-') || '@example.com', null, 'given', null, null);
              tk := public.report_public_signup(jsonb_build_object('first_name', 'Rbrace', 'last_name', 'Eight' || translate(nm, '_8', 'xe'), 'email', 'rb-race8-second-' || replace(nm, '_', '-') || '@example.com',
                'mobile', '029 9997 9003', 'stamp', good), 'rb-race8-net2-' || nm)->>'token';
              insert into public.rc values ('e8k_' || nm, r.contact_id), ('e8l_' || nm, r.lead_id), ('e8tk_' || nm, tk),
                ('e8sid_' || nm, (select id from public.report_signups where email = 'rb-race8-second-' || replace(nm, '_', '-') || '@example.com'));
            end if;
          end loop;
        end $s$;
        select k, v from public.rc where k like 'e8%';`);
      if (set8.c) throw new Error('eighth review set-up: ' + set8.e);
      set8.o.split('\n').filter(l => l.includes('|')).forEach(l => { const [k, v] = l.split('|'); rc[k] = v; });
      const v8 = nm => `${['archive', 'email_off', 'old8'].includes(nm) ? "set rb.slow = 'on'; " : ''}select coalesce(public.${{ old8: 'report_public_report_old8', lead_closed: 'report_public_report_slowl', lead_edited: 'report_public_report_slowl' }[nm] || 'report_public_report'}('${rc['e8tk_' + nm]}', 'rb-race8-v-${nm}')->>'reason', 'ok');`;
      const t8 = nm => `${AGENT} ` + {
        archive: `select (public.agent_person_archive('${rc['e8k_archive']}')->>'archived_at') is not null;`,
        old8: `select (public.agent_person_archive('${rc['e8k_old8']}')->>'archived_at') is not null;`,
        email_off: `select (public.agent_contact_method('${rc['e8k_email_off']}', '{"remove":true,"id":"${rc['e8m_email_off']}"}'::jsonb)->>'removed') is not null;`,
        lead_closed: `select (public.agent_lead_close('${rc['e8l_lead_closed']}', 'other', '')->>'status') = 'closed';`,
        lead_edited: `begin; select (public.agent_lead_close('${rc['e8l_lead_edited']}', 'other', '')->>'status') = 'closed'; select (public.agent_lead_reopen('${rc['e8l_lead_edited']}')->>'status') = 'open'; commit;`,
      }[nm];
      const after8 = nm => {
        const sid = rc['e8sid_' + nm], k = rc['e8k_' + nm], l = rc['e8l_' + nm];
        const openLeads = `(select count(*) from public.leads x where x.contact_id = '${k}' and x.status = 'open' and x.became_file_at is null and x.came_from like 'Dunedin sales report%')`;
        return {
          // a new person, with the email, on a new lead; the record Tim changed has no lead
          archive: `(select s.contact_id <> '${k}' and s.lead_id is not null and (select contact_id from public.leads where id = s.lead_id) = s.contact_id
                      and exists (select 1 from public.crm_contact_methods m where m.contact_id = s.contact_id and m.kind = 'email' and m.value_norm = s.email) from public.report_signups s where s.id = '${sid}')
                    and (select archived_at is not null from public.crm_contacts where id = '${k}') and not exists (select 1 from public.leads where contact_id = '${k}')`,
          email_off: `(select s.contact_id <> '${k}' and s.lead_id is not null and (select contact_id from public.leads where id = s.lead_id) = s.contact_id from public.report_signups s where s.id = '${sid}')
                    and not exists (select 1 from public.crm_contact_methods m where m.contact_id = '${k}' and m.kind = 'email') and not exists (select 1 from public.leads where contact_id = '${k}')`,
          // the control: the archived record joined (the problem the check after the lock prevents)
          old8: `(select s.contact_id = '${k}' from public.report_signups s where s.id = '${sid}') and (select archived_at is not null from public.crm_contacts where id = '${k}')`,
          lead_closed: `(select s.contact_id = '${k}' and s.lead_id is not null and s.lead_id <> '${l}' from public.report_signups s where s.id = '${sid}')
                    and (select status = 'closed' from public.leads where id = '${l}') and ${openLeads} = 1`,
          lead_edited: `(select s.contact_id = '${k}' and s.lead_id = '${l}' from public.report_signups s where s.id = '${sid}')
                    and (select status = 'open' and position('Gave the mobile 029 9997 9003 on the form.' in said) > 0 from public.leads where id = '${l}') and ${openLeads} = 1`,
        }[nm];
      };
      out.eighth = [];
      for (const nm of E8) {
        const [v, t] = await pair(v8(nm), t8(nm));
        const res = (await psql(`select coalesce((${after8(nm)}), false);`)).o;
        const rec = { case: nm, visitor: [v.c, last(v), v.ms], tim: [t.c, last(t), t.ms], result: res, e: (t.e + ' ' + v.e).trim().split('\n')[0] };
        out.eighth.push(rec);
        ok(!dl([t, v]) && t.c === 0 && v.c === 0 && !rec.e && last(v) === 'ok' && last(t) === 't', `eighth review, ${nm}: both answered, no error: ` + JSON.stringify(rec));
        ok(t.ms < v.ms, `eighth review, ${nm}: Tim's change landed while the first open was between its read and its lock: ` + JSON.stringify(rec));
        ok(res === 't', `eighth review, ${nm}: ${nm === 'old8' ? 'the control joins the archived record (the problem is seen)' : 'the first open chose again'}: ` + JSON.stringify(rec));
      }
    }
  } catch (e) { errs.push('crashed: ' + e.message); }
  finally { try { execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); } catch (e) { errs.push('scratch database not dropped: ' + e.message); } }
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
  process.exit(errs.length ? 1 : 0);
})();
