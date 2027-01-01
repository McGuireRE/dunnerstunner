-- Rollback test for migration 134 (each question on an appraisal is required, or can be skipped). tests/required-rollback.js puts the migration and its undo inside the
-- block, so one statement applies them, runs the checks and then raises, which undoes it all. Needs 128. Invented homes, people and figures only; no email is sent.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; s jsonb; f jsonb; d0 jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; aid uuid; aid2 uuid; sid uuid; u uuid; agent text; owner1 text;
  b_faces text; b_rows text; b_funcs text; b_rest text; old_read jsonb; note constant text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  strip constant text := '("must": (true|false), )|(, "must": (true|false))';
begin
  select id into u from auth.users order by id limit 1; if u is null then u := '00000000-0000-4000-8000-0000000000e4'; insert into auth.users (id, email) values (u, 'rb-u1@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u, 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  -- one appraisal sent before this, with every question required in the old way
  insert into public.properties (address) values ('9 Rbmust Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbmust Street, Rbvale', 'Robin', 'draft', td, '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into aid;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_ask_save(aid, public.ask_set('{}') || '{"mode":"must"}'); j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', note); sid := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', owner1, true); old_read := public.vendor_priorities_read(sid); perform set_config('request.jwt.claims', '', true);
  -- every set there is, as it reads now
  select md5(string_agg(public.ask_face(public.ask_for(v), false)::text || public.ask_face(public.ask_for(v), true)::text, '|' order by v.id)) into b_faces from public.appraisal_views v;
  select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) || (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.signup_settings q) into b_rows from public.appraisal_views v;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_rest from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('ask_set', 'ask_face');

-- 134: each question on an appraisal is required or can be skipped, in place of one setting for them all (Tim, 1 January 2027: "i would like to select
-- which questions are required, and which can be skipped"). Two functions learn one more thing about a question: must, true or false. No table, no column
-- and no row changes. A set written before this has no must, so each of its questions takes the set's old mode: nothing set up or sent behaves differently.
-- mode is still said, for a page that was open before this: none, must when every question asked is required, and skip otherwise. The same rules as
-- src/asks-core.js (clean, face); tests/asks-local.js compares the two. Needs 128. Goes on BEFORE the page: the page before this one reads
-- and asks the same with it. Neither old half keeps his choices though: a tab still open on the old page saves without them, so his devices are reloaded once
-- the page is on, and the new page with the old functions would lose them too.
set local lock_timeout = '5s';
do $x$
declare r record; d text;
begin
  for r in select * from (values
    ('public.ask_set(jsonb)', '48aff6adf64ba3faf3fd09eab40d1728', $b$pick text; note text; md text;
begin$b$, $a$pick text; note text; md text; dm jsonb;
begin$a$),
    ('public.ask_set(jsonb)', '', $b$else 'skip' end;
  if jsonb_typeof(p->'qs') is distinct from 'array' then return jsonb_build_object('v', 1, 'mode', md, 'qs', std); end if;$b$, $a$else 'skip' end;
  dm := to_jsonb(md = 'must');   -- 134: what a question that doesn't say takes
  if jsonb_typeof(p->'qs') is distinct from 'array' then return jsonb_build_object('v', 1, 'mode', md, 'qs', (select jsonb_agg(case when e->'keep' = 'true'::jsonb then e else e || jsonb_build_object('must', dm) end order by i) from jsonb_array_elements(std) with ordinality as a(e, i))); end if;$a$),
    ('public.ask_set(jsonb)', '', $b$n := n || jsonb_build_object('off', q->'off' is not distinct from 'true'::jsonb);$b$, $a$n := n || jsonb_build_object('off', q->'off' is not distinct from 'true'::jsonb, 'must', case when jsonb_typeof(q->'must') = 'boolean' then q->'must' else dm end);$a$),
    ('public.ask_set(jsonb)', '', $b$jsonb_agg(e || '{"off":true}'::jsonb order by i)$b$, $a$jsonb_agg(e || jsonb_build_object('off', true, 'must', dm) order by i)$a$),
    ('public.ask_set(jsonb)', '', $b$'[]'::jsonb);
  return jsonb_build_object('v', 1, 'mode', md,$b$, $a$'[]'::jsonb);
  if md <> 'none' then select case bool_and(e->'must' = 'true'::jsonb) when true then 'must' when false then 'skip' else md end into md from jsonb_array_elements(body) e where e->'off' = 'false'::jsonb; end if;
  return jsonb_build_object('v', 1, 'mode', md,$a$),
    ('public.ask_face(jsonb,boolean)', '20d3c6b6f58f7960bcc0b915d0986a0e', $b$'when', q->'when', 'keep', q->'keep');$b$, $a$'when', q->'when', 'keep', q->'keep') || case when q ? 'must' then jsonb_build_object('must', q->'must') else '{}'::jsonb end;$a$)
  ) as z(fn, was, b, a) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '134: % isn''t as 128 left it', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if length(d) - length(replace(d, r.b, '')) <> length(r.b) then raise exception '134: a line of % isn''t where it was: %', r.fn, left(r.b, 60); end if;
    execute replace(d, r.b, r.a);
  end loop;
end $x$;

  -- ── what is already there ──
  if coalesce(( b_rows = (select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) || (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.signup_settings q) from public.appraisal_views v)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no row changed'); end if;
  if coalesce(( b_faces = (select md5(string_agg(regexp_replace(public.ask_face(public.ask_for(v), false)::text || public.ask_face(public.ask_for(v), true)::text, strip, '', 'g'), '|' order by v.id)) from public.appraisal_views v)
    and not exists (select 1 from public.appraisal_views v, jsonb_array_elements(public.ask_face(public.ask_for(v), true)->'qs') e where e->'keep' = 'false'::jsonb and e->'must' is distinct from to_jsonb(public.ask_for(v)->>'mode' = 'must'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('every appraisal asks what it did, and is as strict as it was'); end if;
  if coalesce(( b_rest = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('ask_set', 'ask_face'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('only the two functions changed'); end if;
  if coalesce(( not has_function_privilege('anon', 'public.ask_set(jsonb)', 'execute') and not has_function_privilege('authenticated', 'public.ask_set(jsonb)', 'execute') and not has_function_privilege('anon', 'public.ask_face(jsonb,boolean)', 'execute') and not has_function_privilege('authenticated', 'public.ask_face(jsonb,boolean)', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and nobody new can call them'); end if;
  perform set_config('request.jwt.claims', owner1, true); j := public.vendor_priorities_read(sid);
  if coalesce(( regexp_replace(j::text, strip, '', 'g')::jsonb = old_read and (select bool_and(e->'must' = 'true'::jsonb) and count(*) > 0 from jsonb_array_elements(j->'asks'->'qs') e where e->'keep' = 'false'::jsonb) and j->'asks'->>'mode' = 'must'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the copy sent before reads the same to its seller, every question still required'); end if;
  if coalesce(( public.vendor_priorities_save(sid, 'pri_goal', '{"choice":"Downsizing"}') is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and takes an answer'); end if;

  -- ── his defaults, one by one ──
  perform set_config('request.jwt.claims', agent, true); d0 := public.agent_ask_defaults();
  if coalesce(( (select bool_and((e ? 'must') = (e->'keep' = 'false'::jsonb)) from jsonb_array_elements(d0->'qs') e)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('each question says, and the two always asked don''t'); end if;
  s := public.agent_ask_defaults_save(jsonb_set(public.ask_set('{}'), '{qs}', (select jsonb_agg(case when e->>'key' in ('pri_goal', 'pri_by') then e || '{"must":true}' else e end order by i) from jsonb_array_elements(public.ask_set('{}')->'qs') with ordinality as a(e, i))));
  if coalesce(( s = public.agent_ask_defaults() and (select array_agg(e->>'key' order by e->>'key') = '{pri_by,pri_goal}' from jsonb_array_elements(s->'qs') e where e->'must' = 'true'::jsonb) and s->>'mode' = 'skip'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two required, the rest can be skipped, kept'); end if;
  s := public.agent_ask_defaults_save(s || '{"mode":"none"}'); if coalesce(( s->>'mode' = 'none' and (select count(*) = 2 from jsonb_array_elements(s->'qs') e where e->'must' = 'true'::jsonb) and public.ask_face(s, true)->'qs' = '[]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not asked at all keeps his choices'); end if; s := public.agent_ask_defaults_save(s || '{"mode":"skip"}');
  if coalesce(( public.ask_set('{"mode":"must","qs":[{"key":"pri_goal","must":"no"},{"key":"pri_hand","must":false},{"key":"pri_sign","must":false}]}') @> '{"mode":"skip","qs":[{"key":"pri_goal","must":true},{"key":"pri_hand","must":false}]}' and not exists (select 1 from jsonb_array_elements(public.ask_set('{"qs":[{"key":"pri_sign","must":false}]}')->'qs') e where e->>'key' = 'pri_sign' and e ? 'must')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('only a true or a false is taken'); end if;
  if coalesce(( public.ask_set('{"mode":"skip","qs":[{"key":"pri_goal","must":true},{"key":"pri_hand","must":false,"off":true}]}')->>'mode' = 'must' and public.ask_set('{"mode":"must","qs":[]}')->>'mode' = 'must'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('all required is said the old way too'); end if;

  -- ── one appraisal's own, then sent ──
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select pid, 'RB two', address, prepared_for, 'draft', prepared_on, setup, fields, sections from public.appraisal_views where id = aid returning id into aid2;
  f := public.agent_ask_read(aid2)->'face'; if coalesce(( (select array_agg(e->>'key' order by e->>'key') = '{pri_by,pri_goal}' from jsonb_array_elements(f->'qs') e where e->'must' = 'true'::jsonb) and f->>'mode' = 'skip'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft follows his defaults, question by question'); end if;
  s := public.agent_ask_save(aid2, jsonb_set(s, '{qs}', (select jsonb_agg(case when e->>'key' = 'pri_goal' then e || '{"must":false}' when e->>'key' = 'pri_urge' then e || '{"must":true}' else e end order by i) from jsonb_array_elements(s->'qs') with ordinality as a(e, i))));
  if coalesce(( (select array_agg(e->>'key' order by e->>'key') = '{pri_by,pri_urge}' from jsonb_array_elements((select asks->'qs' from public.appraisal_views where id = aid2)) e where e->'must' = 'true'::jsonb) and (select e->'must' = 'true'::jsonb from jsonb_array_elements(public.agent_ask_defaults()->'qs') e where e->>'key' = 'pri_goal')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its own choices, and his defaults stay'); end if;
  j := public.agent_appraisal_send(aid2, array['rb-owner@example.com'], 'Your appraisal: RB', note); sid := (j->>'snapshot_id')::uuid;
  perform public.agent_ask_defaults_save(public.ask_defaults() || '{"qs":[]}'); perform set_config('request.jwt.claims', owner1, true); f := public.vendor_priorities_read(sid)->'asks';
  if coalesce(( (select array_agg(e->>'key' order by e->>'key') = '{pri_by,pri_urge}' from jsonb_array_elements(f->'qs') e where e->'must' = 'true'::jsonb) and f::text not like '%counts%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the seller is given which ones, as it was sent'); end if;
  perform public.vendor_ask_gate(sid, '{"gate":"price","skipped":["pri_hand"]}'); if coalesce(( public.vendor_priorities_read(sid)->'gates'->'price'->'skipped' = '["pri_hand"]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one skipped is on record'); end if;
  perform set_config('request.jwt.claims', agent, true); j := public.agent_appraisal_new_version(aid2); if coalesce(( (select asks = s and status = 'draft' from public.appraisal_views where id = (j->>'appraisal_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an updated version starts with the same choices'); end if;

  -- ── and back ──
  execute $u128$-- Undoes 134: both functions go back to what 128 left. Put the old page back FIRST, then run this. Before 128's undo, if that goes too. No row is touched: a
-- set that had some of each goes by its mode, so every question on it can be skipped; one with every question required stays that way.
set local lock_timeout = '5s';
do $x$
declare r record; d text;
begin
  for r in select * from (values
    ('public.ask_set(jsonb)', '5e62ff8063882c6e859bfb9e01c2e15f', '', $b$  dm := to_jsonb(md = 'must');   -- 134: what a question that doesn't say takes
$b$, ''),
    ('public.ask_set(jsonb)', '', '', $b$'qs', (select jsonb_agg(case when e->'keep' = 'true'::jsonb then e else e || jsonb_build_object('must', dm) end order by i) from jsonb_array_elements(std) with ordinality as a(e, i))); end if;$b$, $a$'qs', std); end if;$a$),
    ('public.ask_set(jsonb)', '', '', $b$, 'must', case when jsonb_typeof(q->'must') = 'boolean' then q->'must' else dm end);$b$, ');'),
    ('public.ask_set(jsonb)', '', '', $b$jsonb_agg(e || jsonb_build_object('off', true, 'must', dm) order by i)$b$, $a$jsonb_agg(e || '{"off":true}'::jsonb order by i)$a$),
    ('public.ask_set(jsonb)', '', '', $b$  if md <> 'none' then select case bool_and(e->'must' = 'true'::jsonb) when true then 'must' when false then 'skip' else md end into md from jsonb_array_elements(body) e where e->'off' = 'false'::jsonb; end if;
$b$, ''),
    ('public.ask_set(jsonb)', '', '48aff6adf64ba3faf3fd09eab40d1728', $b$ dm jsonb;
begin$b$, $a$
begin$a$),
    ('public.ask_face(jsonb,boolean)', 'f1bc72ae10dc7926eee9a280de6c7876', '20d3c6b6f58f7960bcc0b915d0986a0e', $b$ || case when q ? 'must' then jsonb_build_object('must', q->'must') else '{}'::jsonb end;$b$, ';')
  ) as z(fn, was, back, b, a) loop
    if r.was <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '134 undo: % has changed since. Take its new lines into account first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if length(d) - length(replace(d, r.b, '')) <> length(r.b) then raise exception '134 undo: a line of % isn''t where it was: %', r.fn, left(r.b, 60); end if;
    execute replace(d, r.b, r.a);
    if r.back <> '' and md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.back then raise exception '134 undo: % did not come back as it was', r.fn; end if;
  end loop;
end $x$;$u128$;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('undone, every function is as it was'); end if;
  perform set_config('request.jwt.claims', owner1, true); if coalesce(( public.vendor_priorities_read(sid)->'asks'->>'mode' = 'skip'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and the copy sent with some of each still opens, all of it skippable'); end if;
  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
