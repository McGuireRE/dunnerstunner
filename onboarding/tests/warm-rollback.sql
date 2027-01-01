-- Rollback test for migration 133 (insulation, heating and windows). tests/warm-rollback.js puts the whole migration inside the block, so one statement applies it, runs the checks
-- and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes and people only; no email.
do $t$
declare bad text := ''; n_ok int := 0; u uuid[]; agent text; owner1 text; pid uuid; p2 uuid := gen_random_uuid(); dr uuid; se uuid; nw uuid; old1 uuid; dsent uuid; fv uuid := gen_random_uuid(); rm uuid := gen_random_uuid(); sigs text; fns text; ags text; files text; facts bigint; snap jsonb; j jsonb; per uuid;
begin
  u := array['00000000-0000-4000-8000-000000001330', '00000000-0000-4000-8000-000000001331']::uuid[];
  insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com');
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', u[1], 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text; owner1 := jsonb_build_object('sub', u[2], 'email', 'rb-one@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  perform set_config('request.jwt.claims', agent, true);
  -- as it is today: a draft with words typed in the one box, one already sent, and a draft that has been sent before
  insert into public.properties (address) values ('9 Rbwarm Street, Rbvale') returning id into pid;
  insert into public.agreements (ref, property_id, address, status, config, answers) values ('RB-133-DRAFT', pid, '9 Rbwarm Street, Rbvale', 'draft', '{"pct":"2"}', '{"pHeat":"Above and below","pBed":"3"}') returning id into dr;
  insert into public.agreements (ref, address, status, sent_at, legal, config, answers) values ('RB-133-SENT', '11 Rbwarm Street, Rbvale', 'sent', now(), '{"choice":"have"}', '{"pct":"2","ask":"500000","mktMode":"later"}',
    '{"guide":["0","1","2","3","4","5","6","7"],"acks":["0","1","2","3","4","5","6","7","8","9","10"],"pHeat":"Woodburner","_step":9}') returning id into se;
  insert into public.agreement_people (agreement_id, legal_name, email, position, user_id) values (se, 'Robin Rbone', 'rb-one@example.com', 1, u[2]) returning id into per;
  insert into public.agreements (ref, address, status, sent_at, config, answers) values ('RB-133-BACK', '13 Rbwarm Street, Rbvale', 'draft', now(), '{"pct":"2"}', '{}') returning id into dsent;
  select md5(coalesce(string_agg(s.id::text || s.snapshot::text || s.snapshot_sha256, ',' order by s.id), '')) into sigs from public.signatures s;
  select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc), ',' order by p.oid::regprocedure::text)) into fns from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('profile_sync_draft', 'desc_keys', 'fv_composed_keys', 'fv_compose', 'agent_property_export');
  select md5(string_agg((to_jsonb(a) - 'updated_at')::text, ',' order by a.id)) into ags from public.agreements a; select md5(string_agg((to_jsonb(p) - 'updated_at')::text, ',' order by p.id)) into files from public.properties p; select count(*) into facts from public.property_fact_values;

__MIGRATION__

  CHECK('no other function changed', (select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc), ',' order by p.oid::regprocedure::text)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('profile_sync_draft', 'desc_keys', 'fv_composed_keys', 'fv_compose', 'agent_property_export', 'warm_keys', 'warm_line', 'fv_warm')) = fns);
  CHECK('no agreement says anything else', (select md5(string_agg((to_jsonb(a) - 'updated_at' - 'home_questions')::text, ',' order by a.id)) from public.agreements a) = ags);
  CHECK('no property file does', (select md5(string_agg((to_jsonb(p) - 'updated_at')::text, ',' order by p.id)) from public.properties p) = files and (select count(*) from public.property_fact_values) = facts);
  CHECK('a draft nobody has been sent is asked them, and keeps its words', (select home_questions and answers->>'pHeat' = 'Above and below' from public.agreements where id = dr));
  CHECK('one already sent is not, nor one sent before', (select not bool_or(home_questions) from public.agreements where id in (se, dsent)));
  CHECK('nor anything sent, signed or ended', not exists (select 1 from public.agreements a where a.home_questions and (a.status <> 'draft' or a.sent_at is not null or exists (select 1 from public.agreement_people p where p.agreement_id = a.id and p.signed_at is not null))));
  insert into public.agreements (ref, address, status, config, answers) values ('RB-133-NEW', '15 Rbwarm Street, Rbvale', 'draft', '{}', '{}') returning id into nw; CHECK('a new one is', (select home_questions from public.agreements where id = nw));
  CHECK('the same words on its facts', (select string_agg(key, ',' order by position) = 'pPark,garaging,parking_spaces,hCeil,hUnder,hWalls,hHeat,hWin,pHeat' from public.profile_keys where position between 80 and 90));

  -- the one already sent is signed exactly as it was
  select jsonb_build_object('address', a.address, 'legal_choice', 'have', 'config', a.config, 'answers', a.answers, 'people', '[{"legal_name":"Robin Rbone","email":"rb-one@example.com"}]'::jsonb, 'signer', '{"name":"Robin Rbone"}'::jsonb) into snap from public.agreements a where a.id = se;
  perform set_config('request.jwt.claims', owner1, true); execute 'set local role authenticated'; j := public.vendor_sign(se, 'agreements/' || se || '/signatures/rb1.png', snap, 'RB'); execute 'reset role';
  CHECK('one already sent can still be signed', (j->>'remaining')::int = 0 and (select status = 'signed' from public.agreements where id = se)); perform set_config('request.jwt.claims', agent, true);
  REFUSED('and then nothing on it changes', format('update public.agreements set answers = answers || ''{"hHeat":"Heat pump"}'' where id = %L', se), 'signed');

  -- the five, from an agreement to its home's file, and on to the next draft
  update public.agreements set answers = answers || '{"hCeil":"Yes; blanket or segments; about 2016","hUnder":"Concrete floor","hWalls":"Not sure","hHeat":"Heat pump (lounge) · Wood burner (lounge)","hWin":"Double; frames: timber"}' where id = dr;
  CHECK('the home''s file has them', (select description->>'hHeat' = 'Heat pump (lounge) · Wood burner (lounge)' and description->>'hWalls' = 'Not sure' and description->>'pHeat' = 'Above and below' from public.properties where id = pid));
  CHECK('each a fact with where it came from', (select count(*) = 5 and bool_and(v.source = 'agreement') from public.property_profile c join public.property_fact_values v on v.id = c.value_id where c.property_id = pid and c.key = any (public.warm_keys())));
  j := public.agent_property_export(pid, false); CHECK('the export says all of it', j->'property'->'description'->>'heating' = 'Ceiling insulation: Yes; blanket or segments; about 2016. Underfloor insulation: Concrete floor. Wall insulation: Not sure. Heating: Heat pump (lounge) · Wood burner (lounge). Windows: Double; frames: timber. Above and below');
  CHECK('and only the older words where there are no others', public.warm_line('{"pHeat":"Woodfire"}') = '"Woodfire"' and public.warm_line('{}') is null and public.warm_line('{"hHeat":"Heat pump"}') = '"Heating: Heat pump"');

  insert into public.agreements (ref, property_id, address, status, sent_at, config, answers, home_questions) values ('RB-133-OLD', pid, '9 Rbwarm Street, Rbvale', 'draft', now(), '{"pct":"2"}', '{"pHeat":"One box"}', false) returning id into old1;
  perform public.agent_profile_set(pid, 'hHeat', '"Pellet fire"'); perform public.agent_profile_set(pid, 'pBed', '"4"');
  perform public.profile_sync_draft(pid, 'hHeat'); perform public.profile_sync_draft(pid, 'pBed');   -- as a First visit, or his choice on the file, does
  CHECK('a fact on the file goes onto a draft that is asked', (select answers->>'hHeat' = 'Pellet fire' and answers->>'pBed' = '4' from public.agreements where id = dr));
  CHECK('and never one of the five onto one that isn''t', (select not (answers ?| public.warm_keys()) and answers->>'pBed' = '4' from public.agreements where id = old1));

  -- a First visit's taps
  perform public.agent_fv_start(fv, p2, '17 Rbwarm Street, Rbvale', 'address', null, now());
  perform public.agent_fv_room(fv, jsonb_build_object('id', rm, 'base', 'living', 'label', 'Living', 'position', 1, 'tim_class', 'living', 'features', '["Heat pump", "Woodburner"]'::jsonb));
  perform public.agent_fv_room(fv, jsonb_build_object('id', gen_random_uuid(), 'base', 'bedroom', 'label', 'Master bedroom', 'position', 2, 'tim_class', 'bedroom', 'features', '["Heat pump"]'::jsonb));
  perform public.agent_fv_fact(fv, 'insulation', '["Ceiling", "Underfloor"]'); perform public.agent_fv_fact(fv, 'glazing', '["Triple", "Double"]');
  CHECK('the taps answer what they can', (select description->>'hHeat' = 'Heat pump (lounge, main bedroom) · Wood burner (lounge)' and description->>'hCeil' = 'Yes' and description->>'hUnder' = 'Yes' and description->'hWalls' is null and description->>'hWin' = 'A mix: triple, double' and description->'pHeat' is null from public.properties where id = p2));
  perform public.agent_fv_fact(fv, 'insulation', '["Ceiling", "Partial"]'); CHECK('a tap changed, and one taken off', (select description->>'hCeil' = 'Partly' and coalesce(description->>'hUnder', '') = '' from public.properties where id = p2));
  perform public.agent_profile_set(p2, 'hHeat', '"Heat pump (lounge)"'); perform public.agent_fv_room(fv, jsonb_build_object('id', rm, 'base', 'living', 'label', 'Living', 'position', 1, 'tim_class', 'living', 'features', '["Panel heater"]'::jsonb));
  CHECK('what he put on the file himself stands', (select description->>'hHeat' = 'Heat pump (lounge)' from public.properties where id = p2));
  -- the line the taps made before today goes once the visit is used again, and words he typed never do
  perform public.fv_record(p2, 'pHeat', '"Heat pump; ceiling insulation"', fv, 'First visit: from your taps'); perform public.agent_fv_fact(fv, 'glazing', '["Double"]'); CHECK('the older line made from taps goes', (select coalesce(description->>'pHeat', '') = '' from public.properties where id = p2));
  perform public.agent_profile_set(p2, 'pHeat', '"Typed by hand"'); perform public.agent_fv_fact(fv, 'glazing', '["Single"]'); CHECK('words he typed stay', (select description->>'pHeat' = 'Typed by hand' and description->>'hWin' = 'Single' from public.properties where id = p2));

  CHECK('nobody outside can call the new parts', not has_function_privilege('anon', 'public.fv_warm(jsonb, text[], text[])', 'execute') and not has_function_privilege('authenticated', 'public.fv_warm(jsonb, text[], text[])', 'execute') and not has_function_privilege('anon', 'public.warm_line(jsonb)', 'execute') and not has_function_privilege('authenticated', 'public.warm_keys()', 'execute')
    and not has_function_privilege('anon', 'public.fv_compose(uuid, uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_property_export(uuid, boolean)', 'execute'));
  CHECK('no signature there before has changed', sigs = (select md5(coalesce(string_agg(s.id::text || s.snapshot::text || s.snapshot_sha256, ',' order by s.id), '')) from public.signatures s where s.agreement_id <> se));
  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, coalesce(nullif(bad, ''), 'none');
end $t$;
