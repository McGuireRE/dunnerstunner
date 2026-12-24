// Proves tests/data-care-2-undo.js on a LOCAL PostgreSQL copy only (never the live project): 096 on, then its undo; 096 and 097 on, then
// both undone. Every function (its body, its arguments, who may call it), trigger, policy, check, table and index must be as it was. Run:
// Then 097 is used (two homes joined, two goals joined, a pair told apart) and undone: nothing of Tim's is lost.
// bash onboarding/tests/data-care-build.sh, then node onboarding/tests/data-care-2-undo-check.js   (DJ_TEMPLATE names another copy)
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const DB = 'djundo_' + process.pid, S = (c, a, input) => execFileSync('sudo', ['-u', 'postgres', c, ...a], { cwd: '/tmp', input, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: 1 << 27 });
const q = (sql, one) => S('psql', ['-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', ...(one ? ['-1'] : []), '-f', '-'], sql).trim();
const SHAPE = `select 'f ' || p.oid::regprocedure || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || coalesce((select string_agg(x, ',' order by x) from unnest(p.proacl::text[]) x), '-') from pg_proc p where pronamespace = 'public'::regnamespace and prokind = 'f'
 union all select 't ' || md5(pg_get_triggerdef(oid)) from pg_trigger where not tgisinternal union all select 'i ' || indexdef from pg_indexes where schemaname = 'public'
 union all select 'p ' || tablename || ' ' || policyname || ' ' || coalesce(qual, '') || coalesce(with_check, '') from pg_policies where schemaname = 'public'
 union all select 'c ' || conrelid::regclass || ' ' || conname || ' ' || pg_get_constraintdef(oid) from pg_constraint where connamespace = 'public'::regnamespace
 union all select 'r ' || relname || ' ' || coalesce((select string_agg(x, ',' order by x) from unnest(relacl::text[]) x), '-') from pg_class where relnamespace = 'public'::regnamespace and relkind in ('r', 'v') order by 1;`;
const mig = n => fs.readFileSync(path.join(__dirname, '..', 'migrations', fs.readdirSync(path.join(__dirname, '..', 'migrations')).find(f => f.startsWith(n + '_'))), 'utf8');
const undo = n => execFileSync('node', [path.join(__dirname, 'data-care-2-undo.js'), n], { encoding: 'utf8' });
const bad = [], same = (was, what) => { const a = was.split('\n'), b = q(SHAPE).split('\n'); b.filter(x => !a.includes(x)).forEach(x => bad.push(what + ', not as before: ' + x.slice(0, 200))); a.filter(x => !b.includes(x)).forEach(x => bad.push(what + ', missing: ' + x.slice(0, 200))); return a.length; };
S('createdb', ['-T', process.env.DJ_TEMPLATE || 'dj_tpl', DB]);
try {
  const s0 = q(SHAPE); q(mig('096'), true); const s1 = q(SHAPE); if (s1 === s0) bad.push('096 changed nothing: the check sees nothing');
  q(undo('096'), true); let n = same(s0, '096 undone');
  if (fs.readdirSync(path.join(__dirname, '..', 'migrations')).some(f => f.startsWith('097_'))) {
    q(mig('096'), true); q(mig('097'), true); if (q(SHAPE) === s1) bad.push('097 changed nothing: the check sees nothing');
    q(undo('097'), true); same(s1, '097 undone'); q(undo('096'), true); same(s0, 'both undone');
    // undone after it has been used: Tim's answers and what a joined goal holds are kept, a moved photo can still be captioned, a joined person stays
    q(mig('096'), true); q(mig('097'), true);
    q(`do $x$ declare a uuid; b uuid; d uuid; j jsonb; begin insert into public.agents (email, name) values ('undo-agent@example.com', 'Undo') on conflict do nothing; perform set_config('request.jwt.claims', '{"email":"undo-agent@example.com","role":"authenticated"}', true);
      insert into public.properties (address) values ('1 Undo Road, Undoton, Dunedin') returning id into a; insert into public.properties (address) values ('1 Undo Rd, Undoton, Dunedin') returning id into b;
      insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by) values (b, 'Photo', 'u.jpg', 'properties/' || b || '/photos/u.jpg', 'property-files', 'uploaded', 'undo-agent@example.com');
      j := public.agent_double_get('home', a, b); if public.agent_home_double_join(a, b, j->>'seen')->>'state' <> 'joined' then raise exception 'not joined'; end if;
      insert into public.crm_contacts (display_name) values ('Undo One') returning id into a; insert into public.crm_contacts (display_name) values ('Undo Two') returning id into b; insert into public.crm_contact_methods (contact_id, kind, value) values (a, 'mobile', '021 000 0901'), (b, 'mobile', '021 000 0901');
      perform public.agent_double_tell('person', a, b, true); insert into public.leads (kind, place, contact_id) values ('buyer', 'Undo', a) returning id into b; insert into public.leads (kind, place, contact_id) values ('buyer', 'Undo', a) returning id into d;
      j := public.agent_double_get('goal', b, d); if public.agent_goal_double_join(b, d, j->>'seen')->>'state' <> 'joined' then raise exception 'goal not joined'; end if; end $x$;`);
    q(undo('097'), true);
    const left = q(`select (select count(*) from public.doubles_told_apart) || '|' || (select count(*) from public.leads where joined is not null and closed_reason = 'other') || '|' || (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname like 'agent%double%');
      update public.property_documents set caption = 'still editable' where name = 'u.jpg' returning caption;`);
    if (left !== '1|1|0\nstill editable') bad.push('undone after use: ' + left);
    // and it can go on again: the pair told apart is still told apart, and the joined goal still can't be reopened
    q(mig('097'), true);
    const again = q(`select set_config('request.jwt.claims', '{"email":"undo-agent@example.com","role":"authenticated"}', false) is not null, (select count(*) from public.doubles_told_apart);
      do $x$ begin perform public.agent_lead_reopen((select id from public.leads where joined is not null)); raise exception 'reopened'; exception when others then if sqlerrm not like 'This goal was joined%' then raise; end if; end $x$;`);
    if (again !== 't|1') bad.push('put on again after use: ' + again);
  }
  console.log(bad.length ? 'PROBLEMS:\n' + bad.join('\n') : 'undo: ' + n + ' functions, triggers, policies, checks, tables and indexes as before');
} catch (e) { bad.push('x'); console.log(String(e.stderr || e.message).slice(0, 1200)); } finally { S('dropdb', ['--if-exists', DB]); }
process.exit(bad.length ? 1 : 0);
