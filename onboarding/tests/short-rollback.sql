-- Rollback test for migration 139 (the shorter list of questions, every one his to change). tests/short-rollback.js puts the migration and its undo inside the block, so one statement applies
-- them, runs the checks and then raises, which undoes it all. Needs 128, 134 and 138. Invented homes, people and figures only; no email is sent.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; s jsonb; f jsonb; old_set jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; aid uuid; aid2 uuid; aid3 uuid; sid uuid; sid2 uuid; u uuid; agent text; owner1 text;
  b_sets text; b_views text; b_snaps text; b_ans text; b_pri text; b_signup jsonb; b_funcs text; b_rest text; b_acl text; b_bank text; old_read jsonb; note constant text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  changed constant text[] := array['ask_set', 'ask_face', 'ask_problem', 'ask_answer', 'ask_defaults', 'agent_ask_defaults_save', 'agent_ask_save', 'ask_gate_put', 'vendor_ask_gate', 'vendor_appraisal_read'];
  fresh constant text[] := array['ask_std2', 'ask_choices', 'ask_set2', 'ask_up', 'ask_face2'];
begin
  select id into u from auth.users order by id limit 1; if u is null then u := '00000000-0000-4000-8000-0000000000e4'; insert into auth.users (id, email) values (u, 'rb-u1@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u, 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  -- one sent before this, and a draft with the longer list as its own
  insert into public.properties (address) values ('9 Rbshort Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbshort Street, Rbvale', 'Robin', 'draft', td, '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into aid;
  perform set_config('request.jwt.claims', agent, true);
  old_set := public.ask_set('{"mode":"must"}'); old_set := public.ask_set(old_set - 'qs' || jsonb_build_object('qs', (select jsonb_agg(case when e->>'key' = 'pri_urge' then e || '{"known":{"pick":"I want to sell","note":"RB said so"}}' when e->>'key' in ('pri_by', 'pri_date') then e || '{"off":true}' else e end order by i) from jsonb_array_elements(old_set->'qs') with ordinality as a(e, i))));
  perform public.agent_ask_save(aid, old_set); j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', note); sid := (j->>'snapshot_id')::uuid;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections, asks) select pid, 'RB draft', address, prepared_for, 'draft', prepared_on, setup, fields, sections, old_set from public.appraisal_views where id = aid returning id into aid2;
  perform set_config('request.jwt.claims', owner1, true); old_read := public.vendor_priorities_read(sid); perform set_config('request.jwt.claims', '', true);
  select coalesce(md5(string_agg(public.ask_face(public.ask_for(v), false)::text || public.ask_face(public.ask_for(v), true)::text, '|' order by v.id)), '') into b_sets from public.appraisal_views v where v.asks is not null;
  select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) into b_views from public.appraisal_views v; select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) into b_snaps from public.appraisal_snapshots v;
  select coalesce(md5(string_agg(to_jsonb(v)::text, '|' order by v.id)), '') into b_ans from public.qa_answers v; select coalesce(md5(string_agg(to_jsonb(v)::text, '|' order by v.id)), '') into b_pri from public.appraisal_priorities v;
  select jsonb_agg(to_jsonb(q) order by q.id) into b_signup from public.signup_settings q; select md5(string_agg(to_jsonb(v)::text, '|' order by v.key)) into b_bank from public.qa_questions v;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select string_agg(p.oid::text || coalesce(p.proacl::text, ''), ',' order by p.oid) into b_acl from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (changed);
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_rest from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (changed);

__MIGRATION__

  -- ── what it leaves alone ──
  CHECK('no appraisal and no sent copy changed', b_views = (select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) from public.appraisal_views v) and b_snaps = (select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) from public.appraisal_snapshots v));
  CHECK('no answer and no record of one changed', b_ans = (select coalesce(md5(string_agg(to_jsonb(v)::text, '|' order by v.id)), '') from public.qa_answers v) and b_pri = (select coalesce(md5(string_agg(to_jsonb(v)::text, '|' order by v.id)), '') from public.appraisal_priorities v));
  CHECK('his settings stay as they were', b_signup = (select jsonb_agg(to_jsonb(q) order by q.id) from public.signup_settings q));
  CHECK('every appraisal with questions of its own asks exactly what it did', b_sets = (select coalesce(md5(string_agg(public.ask_face(public.ask_for(v), false)::text || public.ask_face(public.ask_for(v), true)::text, '|' order by v.id)), '') from public.appraisal_views v where v.asks is not null));
  CHECK('only the ten functions changed', b_rest = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (changed || fresh)));
  CHECK('the new ones are for the database only', (select count(*) = 5 and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (fresh)));
  CHECK('and nobody new can call the ten', b_acl = (select string_agg(p.oid::text || coalesce(p.proacl::text, ''), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (changed)) and not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (changed) and p.proname <> 'vendor_appraisal_read' and (has_function_privilege('anon', p.oid, 'execute') or (p.proname like 'ask\_%' and has_function_privilege('authenticated', p.oid, 'execute')))));
  CHECK('every question on the shorter list is in the bank', not exists (select 1 from jsonb_array_elements(public.ask_std2()) e where e->>'type' <> 'who' and not exists (select 1 from public.qa_questions q where q.key = e->>'key')));

  begin   -- all of this is undone before the undo is tried
    -- ── the copy sent before ──
    perform set_config('request.jwt.claims', owner1, true); CHECK('the copy sent before reads the same to its seller', public.vendor_priorities_read(sid) = old_read);
    perform public.vendor_priorities_save(sid, 'pri_goal', '{"choice":"Downsizing"}'); CHECK('and takes an answer', public.vendor_priorities_read(sid)->'answers'->'pri_goal'->>'choice' = 'Downsizing');

    -- ── his defaults ──
    perform set_config('request.jwt.claims', agent, true); s := public.agent_ask_defaults();
    CHECK('his defaults are the shorter list, each question once', s->'v' = '2' and (select count(*) >= 14 and count(*) = count(distinct e->>'key') and count(*) filter (where e ? 'locked' or e ? 'known') = 0 from jsonb_array_elements(s->'qs') e));
    update public.signup_settings set asks = '{}' where id; s := public.agent_ask_defaults(); CHECK('untouched, twelve are asked and two are off', (select count(*) filter (where e->'off' = 'false') = 12 and count(*) = 14 from jsonb_array_elements(s->'qs') e) and s = public.ask_set2('{}'));
    update public.signup_settings set asks = old_set - 'qs' || jsonb_build_object('qs', (select jsonb_agg(e - 'known' order by i) from jsonb_array_elements(old_set->'qs') with ordinality as a(e, i)) || '[{"key":"pri_c_rbrbrb1","gate":"price","lead":"RB","text":"RB his own?","type":"text"}]') where id; s := public.agent_ask_defaults();
    CHECK('what he had set up comes along', (select bool_and(e->'must' = 'true' or e->'off' = 'true' or e->>'type' = 'who') from jsonb_array_elements(s->'qs') e) and s->'qs' @> '[{"key":"pri_date","off":true},{"key":"pri_c_rbrbrb1","gate":"price","text":"RB his own?"}]');
    REFUSED('a page opened before this can''t save the longer list over it', format('select public.agent_ask_defaults_save(%L)', public.ask_set('{}')), 'Reload it first');
    s := jsonb_set(s, '{qs}', (select jsonb_agg(case when e->>'key' = 'pri_urge' then e || '{"gate":"open","must":true}' when e->>'key' = 'pri_goal' then e || '{"type":"text","text":"RB what matters?"}' when e->>'key' in ('pri_here', 'pri_close') then e || '{"off":true}' when e->>'key' = 'pri_under' then e || '{"gate":"price","known":{"pick":"","note":"RB private"}}' else e end order by i) from jsonb_array_elements(s->'qs') with ordinality as a(e, i)));
    f := public.agent_ask_defaults_save(s); CHECK('any question can be moved, switched off and changed', f = public.agent_ask_defaults() and f->'qs' @> '[{"key":"pri_urge","gate":"open","must":true},{"key":"pri_goal","type":"text","text":"RB what matters?","choices":[]},{"key":"pri_here","off":true},{"key":"pri_close","off":true},{"key":"pri_under","gate":"price"}]' and f::text not like '%RB private%');
    CHECK('the longer list he had is kept beside it, and nobody is told', (select asks->'was'->'v' = '1' and asks->'was' @> '{"qs":[{"key":"pri_c_rbrbrb1"}]}' from public.signup_settings where id) and not (f ? 'was'));
    perform public.agent_ask_defaults_save(f); CHECK('and still is after another save', (select asks->'was'->'v' = '1' from public.signup_settings where id));
    REFUSED('a phone number in the line said when it is asked again', format('select public.agent_ask_defaults_save(%L)', jsonb_set(f, '{qs,0,again}', '"Call 021 123 4567"')), 'can''t hold a link'); REFUSED('or in the words on a seller''s own link', format('select public.agent_ask_defaults_save(%L)', jsonb_set(f, '{qs,0,link}', '{"lead":"rb@example.com","text":"RB?"}')), 'can''t hold a link');

    -- ── a draft of its own from before, and one that follows his defaults ──
    CHECK('a draft with the longer list keeps it', public.agent_ask_read(aid2)->'face' = public.ask_face(old_set, true) and not (public.agent_ask_read(aid2)->'face' ? 'v'));
    f := public.agent_ask_save(aid2, public.ask_up(old_set)); CHECK('until he takes the shorter one, with what he knew', f->'v' = '2' and f->'qs' @> '[{"key":"pri_urge","known":{"pick":"I want to sell","note":"RB said so"}},{"key":"pri_date","off":true}]' and public.agent_ask_read(aid2)->'face'->'v' = '2');
    REFUSED('and no going back from an old page', format('select public.agent_ask_save(%L, %L)', aid2, old_set), 'Reload it first');
    insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select pid, 'RB two', address, prepared_for, 'draft', prepared_on, setup, fields, sections from public.appraisal_views where id = aid returning id into aid3;
    f := public.agent_ask_read(aid3)->'face'; CHECK('a draft follows his defaults', f = public.ask_face(public.agent_ask_defaults(), true) and f->'qs' @> '[{"key":"pri_urge","gate":"open","must":true}]' and not f->'qs' @> '[{"key":"pri_here"}]');
    perform public.agent_ask_save(aid3, public.ask_set2('{"v":2}')); perform public.agent_ask_gate(aid3, '{"gate":"open","skipped":["pri_urge"]}'); CHECK('the opening is a place of its own', public.agent_ask_read(aid3)->'gates'->'open'->'skipped' = '["pri_urge"]');
    perform public.agent_ask_answer(aid3, 'pri_hand', '{"amount":350000,"more":" For the next deposit "}'); CHECK('a figure, and a few words', public.agent_ask_read(aid3)->'answers'->'pri_hand' @> '{"amount":350000,"more":"For the next deposit","text":"$350,000. For the next deposit"}');
    perform public.agent_ask_answer(aid3, 'pri_close', '{"choice":"Yes","was":"Not today"}'); CHECK('asked again, both answers are kept', public.agent_ask_read(aid3)->'answers'->'pri_close' @> '{"choice":"Yes","was":"Not today"}');
    perform public.agent_ask_answer(aid3, 'pri_o_offer', '{"text":"RB about the same"}'); CHECK('the new question takes an answer', public.agent_ask_read(aid3)->'answers'->'pri_o_offer'->>'text' = 'RB about the same');
    REFUSED('who''s here is never an answer', format('select public.agent_ask_answer(%L, %L, %L)', aid3, 'pri_here', '{"text":"RB"}'), 'isn''t on this appraisal');

    -- ── sent ──
    j := public.agent_appraisal_send(aid3, array['rb-owner@example.com'], 'Your appraisal: RB', note); sid2 := (j->>'snapshot_id')::uuid;
    perform set_config('request.jwt.claims', owner1, true); j := public.vendor_priorities_read(sid2); f := j->'asks';
    CHECK('a seller is given the shorter list, and nothing of what counts', f->'v' = '2' and f::text not like '%counts%' and f::text not like '%"m"%' and f->'qs' @> '[{"key":"pri_close","gate":"fee","keep":true},{"key":"pri_here","gate":"fee","keep":true}]');
    CHECK('nothing is asked before their page one', public.vendor_appraisal_read(sid2)->'asks_open' = 'false');
    perform public.vendor_ask_gate(sid2, '{"gate":"open","skipped":[]}'); CHECK('their opening is on record', public.vendor_priorities_read(sid2)->'gates' ? 'open');
    perform public.vendor_priorities_save(sid2, 'pri_met_all', '{"choice":"I''m only talking to you"}'); CHECK('their answer is kept', public.vendor_priorities_read(sid2)->'answers'->'pri_met_all'->>'choice' = 'I''m only talking to you');
    REFUSED('signing is asked at the button, and not kept as an answer', format('select public.vendor_priorities_save(%L, %L, %L)', sid2, 'pri_close', '{"choice":"Yes"}'), 'isn''t on this appraisal');
    CHECK('the agreement''s button still asks for him', (public.vendor_fee_ask(sid2, '{"v":2,"ready":true,"everyone":true}')->>'yes')::boolean and public.vendor_fee_ask(sid2, '{"v":2}') is not null);
    perform set_config('request.jwt.claims', agent, true); REFUSED('a sent one stays as it is', format('select public.agent_ask_save(%L, %L)', aid3, public.ask_set2('{"v":2}')), 'has been sent');
    j := public.agent_appraisal_new_version(aid3); CHECK('an updated version starts with the same questions', (select asks = public.ask_set2('{"v":2}') and status = 'draft' from public.appraisal_views where id = (j->>'appraisal_id')::uuid));
    perform public.agent_ask_save((j->>'appraisal_id')::uuid, jsonb_set(public.ask_set2('{"v":2}'), '{qs,0,gate}', '"open"')); j := public.agent_appraisal_send((j->>'appraisal_id')::uuid, array['rb-owner@example.com'], 'Your appraisal: RB', note);
    perform set_config('request.jwt.claims', owner1, true); f := public.vendor_appraisal_read((j->>'snapshot_id')::uuid); CHECK('with a question at the opening, their page is told only that there is one', f->'asks_open' = 'true' and f::text not like '%"counts"%' and not (f ? 'asks')); perform set_config('request.jwt.claims', agent, true);
    j := public.agent_appraisal_new_version(aid); CHECK('and one of an older copy with the older ones', (select asks = old_set from public.appraisal_views where id = (j->>'appraisal_id')::uuid));
    perform set_config('request.jwt.claims', '', true); begin __UNDO__ bad := bad || ' | the undo went ahead with the shorter list sent'; exception when others then CHECK('the undo stops once one has been sent', sqlerrm like '139 undo: % appraisal(s) hold the shorter list%'); end;
    raise exception 'RB inner';
  exception when others then if sqlerrm <> 'RB inner' then bad := bad || ' | stopped: ' || sqlerrm; end if; end;

  -- ── and back ──
  perform set_config('request.jwt.claims', agent, true); perform public.agent_ask_defaults_save(public.agent_ask_defaults()); perform set_config('request.jwt.claims', '', true);
  __UNDO__
  CHECK('undone, every function is as it was', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'));
  CHECK('his defaults are what they were', (select jsonb_agg(e->'asks') from jsonb_array_elements(b_signup) e) = (select jsonb_agg(to_jsonb(q)->'asks' order by q.id) from public.signup_settings q) and b_bank = (select md5(string_agg(to_jsonb(v)::text, '|' order by v.key)) from public.qa_questions v));
  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
