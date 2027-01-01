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

__MIGRATION__

  -- ── what is already there ──
  CHECK('no row changed', b_rows = (select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) || (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.signup_settings q) from public.appraisal_views v));
  CHECK('every appraisal asks what it did, and is as strict as it was', b_faces = (select md5(string_agg(regexp_replace(public.ask_face(public.ask_for(v), false)::text || public.ask_face(public.ask_for(v), true)::text, strip, '', 'g'), '|' order by v.id)) from public.appraisal_views v)
    and not exists (select 1 from public.appraisal_views v, jsonb_array_elements(public.ask_face(public.ask_for(v), true)->'qs') e where e->'keep' = 'false'::jsonb and e->'must' is distinct from to_jsonb(public.ask_for(v)->>'mode' = 'must')));
  CHECK('only the two functions changed', b_rest = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('ask_set', 'ask_face')));
  CHECK('and nobody new can call them', not has_function_privilege('anon', 'public.ask_set(jsonb)', 'execute') and not has_function_privilege('authenticated', 'public.ask_set(jsonb)', 'execute') and not has_function_privilege('anon', 'public.ask_face(jsonb,boolean)', 'execute') and not has_function_privilege('authenticated', 'public.ask_face(jsonb,boolean)', 'execute'));
  perform set_config('request.jwt.claims', owner1, true); j := public.vendor_priorities_read(sid);
  CHECK('the copy sent before reads the same to its seller, every question still required', regexp_replace(j::text, strip, '', 'g')::jsonb = old_read and (select bool_and(e->'must' = 'true'::jsonb) and count(*) > 0 from jsonb_array_elements(j->'asks'->'qs') e where e->'keep' = 'false'::jsonb) and j->'asks'->>'mode' = 'must');
  CHECK('and takes an answer', public.vendor_priorities_save(sid, 'pri_goal', '{"choice":"Downsizing"}') is not null);

  -- ── his defaults, one by one ──
  perform set_config('request.jwt.claims', agent, true); d0 := public.agent_ask_defaults();
  CHECK('each question says, and the two always asked don''t', (select bool_and((e ? 'must') = (e->'keep' = 'false'::jsonb)) from jsonb_array_elements(d0->'qs') e));
  s := public.agent_ask_defaults_save(jsonb_set(public.ask_set('{}'), '{qs}', (select jsonb_agg(case when e->>'key' in ('pri_goal', 'pri_by') then e || '{"must":true}' else e end order by i) from jsonb_array_elements(public.ask_set('{}')->'qs') with ordinality as a(e, i))));
  CHECK('two required, the rest can be skipped, kept', s = public.agent_ask_defaults() and (select array_agg(e->>'key' order by e->>'key') = '{pri_by,pri_goal}' from jsonb_array_elements(s->'qs') e where e->'must' = 'true'::jsonb) and s->>'mode' = 'skip');
  s := public.agent_ask_defaults_save(s || '{"mode":"none"}'); CHECK('not asked at all keeps his choices', s->>'mode' = 'none' and (select count(*) = 2 from jsonb_array_elements(s->'qs') e where e->'must' = 'true'::jsonb) and public.ask_face(s, true)->'qs' = '[]'); s := public.agent_ask_defaults_save(s || '{"mode":"skip"}');
  CHECK('only a true or a false is taken', public.ask_set('{"mode":"must","qs":[{"key":"pri_goal","must":"no"},{"key":"pri_hand","must":false},{"key":"pri_sign","must":false}]}') @> '{"mode":"skip","qs":[{"key":"pri_goal","must":true},{"key":"pri_hand","must":false}]}' and not exists (select 1 from jsonb_array_elements(public.ask_set('{"qs":[{"key":"pri_sign","must":false}]}')->'qs') e where e->>'key' = 'pri_sign' and e ? 'must'));
  CHECK('all required is said the old way too', public.ask_set('{"mode":"skip","qs":[{"key":"pri_goal","must":true},{"key":"pri_hand","must":false,"off":true}]}')->>'mode' = 'must' and public.ask_set('{"mode":"must","qs":[]}')->>'mode' = 'must');

  -- ── one appraisal's own, then sent ──
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select pid, 'RB two', address, prepared_for, 'draft', prepared_on, setup, fields, sections from public.appraisal_views where id = aid returning id into aid2;
  f := public.agent_ask_read(aid2)->'face'; CHECK('a draft follows his defaults, question by question', (select array_agg(e->>'key' order by e->>'key') = '{pri_by,pri_goal}' from jsonb_array_elements(f->'qs') e where e->'must' = 'true'::jsonb) and f->>'mode' = 'skip');
  s := public.agent_ask_save(aid2, jsonb_set(s, '{qs}', (select jsonb_agg(case when e->>'key' = 'pri_goal' then e || '{"must":false}' when e->>'key' = 'pri_urge' then e || '{"must":true}' else e end order by i) from jsonb_array_elements(s->'qs') with ordinality as a(e, i))));
  CHECK('its own choices, and his defaults stay', (select array_agg(e->>'key' order by e->>'key') = '{pri_by,pri_urge}' from jsonb_array_elements((select asks->'qs' from public.appraisal_views where id = aid2)) e where e->'must' = 'true'::jsonb) and (select e->'must' = 'true'::jsonb from jsonb_array_elements(public.agent_ask_defaults()->'qs') e where e->>'key' = 'pri_goal'));
  j := public.agent_appraisal_send(aid2, array['rb-owner@example.com'], 'Your appraisal: RB', note); sid := (j->>'snapshot_id')::uuid;
  perform public.agent_ask_defaults_save(public.ask_defaults() || '{"qs":[]}'); perform set_config('request.jwt.claims', owner1, true); f := public.vendor_priorities_read(sid)->'asks';
  CHECK('the seller is given which ones, as it was sent', (select array_agg(e->>'key' order by e->>'key') = '{pri_by,pri_urge}' from jsonb_array_elements(f->'qs') e where e->'must' = 'true'::jsonb) and f::text not like '%counts%');
  perform public.vendor_ask_gate(sid, '{"gate":"price","skipped":["pri_hand"]}'); CHECK('one skipped is on record', public.vendor_priorities_read(sid)->'gates'->'price'->'skipped' = '["pri_hand"]');
  perform set_config('request.jwt.claims', agent, true); j := public.agent_appraisal_new_version(aid2); CHECK('an updated version starts with the same choices', (select asks = s and status = 'draft' from public.appraisal_views where id = (j->>'appraisal_id')::uuid));

  -- ── and back ──
  __UNDO__
  CHECK('undone, every function is as it was', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'));
  perform set_config('request.jwt.claims', owner1, true); CHECK('and the copy sent with some of each still opens, all of it skippable', public.vendor_priorities_read(sid)->'asks'->>'mode' = 'skip');
  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
