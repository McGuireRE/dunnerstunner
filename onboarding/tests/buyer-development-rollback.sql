-- Rollback test for the Buyer development migration (085). Run with onboarding/tests/buyer-development-rollback.js, which puts the whole
-- migration inside the block (so one statement applies it, runs the checks and then raises, which undoes it all) and expands the two
-- shorthands: CHECK (condition, label) and REFUSED (statement, label). Nothing is kept: no table, function, trigger, policy or row.
-- Lower case reads as expected; a line in CAPITALS means a value was wrong or something that should have been refused was allowed; the
-- first line counts them.
-- Written to run as the practice run on LIVE too (once Tim says "ready", by the thread, never the builder; it reads
-- tests/buyer-development-practice.sql, this output kept in the repository). It only reads what is already there (counts and
-- fingerprints, to show nothing stored changes but the new tables) and writes invented rows of its own inside the block (addresses
-- "RB n Rbbuyer Street, Rbvale", names "Rb ..."), all undone by the final raise. Nothing is emailed. It prints counts and true or false
-- only: never a name, address or email from a real row.
do $t$
declare out text := ''; bad int := 0; j jsonb; j2 jsonb; n int; x text; f text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-bd-stranger@example.com","sub":"44444444-4444-4444-4444-444444444402","role":"authenticated"}';
  fns_before text; trg_before text; pol_before text; props_before text; ags_before text; sig_before text; pev_before int; qa_before text; qq_before text; apv_before text; samples jsonb; sample_before text;
  pa uuid; pb uuid; pc uuid; fv uuid := gen_random_uuid(); p1 uuid; p2 uuid; k1 uuid := gen_random_uuid();
  m uuid := gen_random_uuid(); b1 uuid := gen_random_uuid(); b2 uuid := gen_random_uuid(); b3 uuid := gen_random_uuid(); s1 uuid := gen_random_uuid(); s2 uuid := gen_random_uuid(); t1 timestamptz;
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.buyer_plans') is not null then raise exception 'STOPPED: Buyer development is already applied here'; end if;
  -- what must not change (the one function it replaces is left out here and checked by what it gives, below)
  select string_agg(p.oid::text || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_section_clean';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into props_before from public.properties q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ags_before from public.agreements q;
  select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into qa_before from public.qa_answers q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.key), '')) into qq_before from public.qa_questions q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into apv_before from public.appraisal_views q;
  select count(*) into pev_before from public.property_events;
  -- every section of every appraisal on file, and one of each kind made up here, as the function gives them now
  samples := '[{"type":"buyers","stage":2,"text":"Rb words.\n\nMore.","tags":["Rb one",{"text":"Rb two","ticked":true},{"text":"Rb no","ticked":false}],"private":"Rb hidden"},{"type":"buyers"},{"type":"buyers","text":5,"tags":"x"},{"type":"para","text":"Rb"},{"type":"list","items":["a"]},{"type":"heard","stage":1,"items":["b"]},{"type":"unknown"},"x",null]'::jsonb;
  select md5(coalesce(string_agg(coalesce(public.appraisal_section_clean(z.s)::text, 'null'), '|' order by z.o, z.i), '')) into sample_before
    from (select ''::text o, e.i, e.s from jsonb_array_elements(samples) with ordinality e(s, i)
          union all select v.id::text, e.i, e.s from public.appraisal_views v, jsonb_array_elements(v.sections) with ordinality e(s, i)) z;
  -- an invented home already on file, with a first visit and two people
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('RB 1 Rbbuyer Street, Rbvale') returning id into pa;
  insert into public.properties (address) values ('RB 2 Rbbuyer Street, Rbvale') returning id into pb;
  insert into public.properties (address) values ('RB 3 Rbbuyer Street, Rbvale') returning id into pc;
  insert into public.property_people (property_id, position, legal_name, pref_name, role, source) values (pa, 1, 'Rb Owner One', 'Rbone', 'owner', 'appraisal') returning id into p1;
  insert into public.property_people (property_id, position, legal_name, pref_name, role, source) values (pa, 2, 'Rb Owner Two', '', 'owner', 'appraisal') returning id into p2;
  insert into public.first_visits (id, property_id, started_from) values (fv, pa, 'address');
  insert into public.first_visit_people (id, first_visit_id, property_person_id) values (k1, fv, p1);
  insert into public.property_rooms (id, property_id, base, label, position) values (gen_random_uuid(), pa, 'kitchen', 'Kitchen', 1), (gen_random_uuid(), pa, 'garage', 'Garage', 2);
  perform public.agent_fv_answer(fv, k1, 'story_bought', '"Rb we liked the sun"'::jsonb);
  perform public.agent_fv_answer(fv, null, 'ib_hobbies', '"Rb gardening"'::jsonb);
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into props_before from public.properties q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into qa_before from public.qa_answers q;
  select count(*) into pev_before from public.property_events;

  -- ── apply 085 ──
  execute $mig$__MIGRATION__$mig$;

  -- 1. nothing that was there changed
  CHECK((select string_agg(p.oid::text || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_section_clean'
      and p.proname not in ('buyers_text', 'buyers_lines', 'buyers_uses', 'buyers_json', 'buyers_words_row', 'agent_buyers_get', 'agent_buyers_save', 'agent_buyers_words')) = fns_before, 'every other function as it was');
  CHECK((select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) from pg_trigger where not tgisinternal and tgrelid <> 'public.buyer_plans'::regclass) = trg_before, 'every trigger as it was');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q where q.tablename not in ('buyer_plans', 'buyer_profiles')) = pol_before, 'every policy as it was');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.properties q) = props_before, 'no property changed');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q) = ags_before, 'no agreement changed');
  CHECK((select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q) = sig_before, 'no signature changed');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.qa_answers q) = qa_before, 'no answer changed');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.key), '')) from public.qa_questions q where q.key <> 'wd_in_mind') = qq_before, 'no other question changed');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q) = apv_before, 'no appraisal changed');
  CHECK(exists (select 1 from public.qa_questions where key = 'wd_in_mind' and grp = 'story' and vendor_visible and active), 'the new question is in the bank');
  CHECK((select count(*) from public.buyer_plans) = 0 and (select count(*) from public.buyer_profiles) = 0, 'no plan made for any home');

  -- 2. the appraisal's sections come out exactly as before, and only the plan's own keys are new
  CHECK((select md5(coalesce(string_agg(coalesce(public.appraisal_section_clean(z.s)::text, 'null'), '|' order by z.o, z.i), ''))
    from (select ''::text o, e.i, e.s from jsonb_array_elements(samples) with ordinality e(s, i)
          union all select v.id::text, e.i, e.s from public.appraisal_views v, jsonb_array_elements(v.sections) with ordinality e(s, i)) z) = sample_before, 'every section on file gives the same as before');
  j := public.appraisal_section_clean('{"type":"buyers","stage":2,"people":[{"name":"Rb makers","who":"Rb who","why":"RBHIDDEN","premium":1,"premium_why":"RBHIDDEN","note":"RBHIDDEN","uses":[{"space":"Garage","use":"Rb workshop","x":"RBHIDDEN"},{"space":"Hall"},{"space":"Hall","use":" "}]},{"who":"no name"},{"name":" "}],"summary":"Rb sum","vision":"Rb line","targets":["RBHIDDEN"],"headline":"RBHIDDEN","private_note":"RBHIDDEN"}'::jsonb);
  CHECK(j = '{"type":"buyers","stage":2,"tags":[],"people":[{"name":"Rb makers","who":"Rb who","uses":[{"space":"Garage","use":"Rb workshop"}]}],"summary":"Rb sum","vision":"Rb line"}'::jsonb, 'a plan section keeps only names, who, uses, summary and vision');

  -- 3. who may use it
  foreach f in array array['agent_buyers_get(uuid)', 'agent_buyers_save(uuid,integer,uuid,jsonb,jsonb)', 'agent_buyers_words(uuid,uuid,text,text)', 'buyers_json(uuid)', 'buyers_words_row(uuid,uuid)', 'buyers_text(jsonb,integer,text)', 'buyers_lines(jsonb,integer,integer,text)', 'buyers_uses(jsonb)'] loop
    if has_function_privilege('anon', 'public.' || f, 'execute') then bad := bad + 1; out := out || 'ANON CAN RUN ' || upper(f) || '; '; end if;
    if has_function_privilege('authenticated', 'public.' || f, 'execute') is distinct from (f like 'agent_%') then bad := bad + 1; out := out || 'WRONG GRANT ON ' || upper(f) || '; '; end if;
  end loop;
  CHECK((select bool_and(c.relrowsecurity) from pg_class c where c.oid in ('public.buyer_plans'::regclass, 'public.buyer_profiles'::regclass)), 'row level security on both tables');
  CHECK(not has_table_privilege('anon', 'public.buyer_plans', 'select') and not has_table_privilege('anon', 'public.buyer_profiles', 'select') and not has_table_privilege('authenticated', 'public.buyer_plans', 'insert, update, delete, truncate') and not has_table_privilege('authenticated', 'public.buyer_profiles', 'insert, update, delete, truncate'), 'nobody writes the tables directly, anon reads nothing');
  CHECK((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'agent_buyers_%' and p.prosecdef and p.proconfig::text like '%search_path=public%') = 3, 'the three functions fix their search path');
  perform set_config('request.jwt.claims', stranger, true);
  REFUSED(perform public.agent_buyers_get(pa), 'a stranger reading');
  REFUSED(perform public.agent_buyers_save(pa, 0, s1, '{"summary":"Rb"}'::jsonb, '[]'::jsonb), 'a stranger saving');
  REFUSED(perform public.agent_buyers_words(pa, null, 'Rb'), 'a stranger writing the words');
  perform set_config('request.jwt.claims', agent, true);

  -- 4. reading a home with nothing yet
  j := public.agent_buyers_get(pa);
  CHECK((j->>'version')::int = 0 and jsonb_typeof(j->'plan') = 'null' and j->'buyers' = '[]'::jsonb and j->'words' = '[]'::jsonb, 'nothing yet reads as nothing');
  CHECK(jsonb_array_length(j->'people') = 2 and j->'people'->0->>'name' = 'Rbone' and j->'people'->1->>'name' = 'Rb Owner Two', 'the people on the file');
  CHECK(jsonb_array_length(j->'answers') = 2 and j->'answers'->0->>'key' = 'story_bought' and j->'answers'->0->>'who' = 'Rbone' and j->'answers'->1->>'grp' = 'ideal_buyers', 'the visit''s story and ideal buyer notes');
  CHECK((select string_agg(q->>'label', ',') from jsonb_array_elements(j->'rooms') q) = 'Kitchen,Garage' and (j->>'visit')::uuid = fv, 'the rooms and the visit');
  REFUSED(perform public.agent_buyers_get(gen_random_uuid()), 'a home that isn''t there');

  -- 5. saving, the version, and the same save twice
  j := public.agent_buyers_save(pa, 0, s1, jsonb_build_object('summary', '  Rb summary  ', 'vision', 'Rb the   makers'' home', 'shots', '["Rb truck at the door"," "]'::jsonb, 'spaces', '["Rb loft"]'::jsonb),
    jsonb_build_array(jsonb_build_object('id', m, 'kind', 'mirror', 'name', 'Someone like you', 'chosen', true), jsonb_build_object('id', b1, 'kind', 'ai', 'name', 'Rb makers', 'who', 'Rb who', 'uses', '[{"space":"Garage","use":"Rb shed"},{"space":"Hall","use":""}]'::jsonb, 'position', 1),
      jsonb_build_object('id', b2, 'kind', 'tim', 'name', 'Rb walkers', 'position', 0, 'premium', 1, 'premium_why', 'Rb hill')));
  CHECK((j->>'ok')::boolean and (j->>'version')::int = 1 and j->'plan'->>'summary' = 'Rb summary' and j->'plan'->>'vision' = 'Rb the makers'' home' and j->'plan'->'shots' = '["Rb truck at the door"]'::jsonb, 'the first save');
  CHECK((select string_agg(q->>'name', ',') from jsonb_array_elements(j->'buyers') q) = 'Someone like you,Rb walkers,Rb makers' and j->'buyers'->2->'uses' = '[{"space":"Garage","use":"Rb shed"}]'::jsonb, 'the buyers in order, the mirror first, empty spaces skipped');
  CHECK(not (j->'plan' ? 'last_save'), 'the save''s own name stays inside');
  j2 := public.agent_buyers_save(pa, 0, s1, '{"summary":"RBTWICE"}'::jsonb, '[]'::jsonb);
  CHECK((j2->>'ok')::boolean and (j2->>'version')::int = 1 and j2->'plan'->>'summary' = 'Rb summary', 'the same save sent twice counts once');
  j2 := public.agent_buyers_save(pa, 0, s2, '{"summary":"RBSTALE"}'::jsonb, jsonb_build_array(jsonb_build_object('id', b1, 'name', 'RBSTALE')));
  CHECK((j2->>'ok')::boolean = false and (j2->>'stale')::boolean and j2->'plan'->>'summary' = 'Rb summary' and not exists (select 1 from public.buyer_profiles where name = 'RBSTALE'), 'a stale save changes nothing and says so');
  j := public.agent_buyers_save(pa, 1, s2, '{"headline":"To make things"}'::jsonb, jsonb_build_array(jsonb_build_object('id', b1, 'chosen', true)));
  CHECK((j->>'version')::int = 2 and j->'plan'->>'summary' = 'Rb summary' and j->'plan'->>'headline' = 'To make things' and (select chosen and name = 'Rb makers' and kind = 'ai' from public.buyer_profiles where id = b1), 'only the parts sent change');

  -- 6. agreed together: the line, the day it was agreed, and what clears it
  j := public.agent_buyers_save(pa, 2, gen_random_uuid(), '{"agreed":"Rb the makers'' home"}'::jsonb, null);
  CHECK((select agreed_at is not null and agreed_by <> '' from public.buyer_plans where property_id = pa), 'agreed keeps the day');
  update public.buyer_plans set agreed_at = now() - interval '3 days' where property_id = pa returning agreed_at into t1;
  j := public.agent_buyers_save(pa, 3, gen_random_uuid(), '{"vision":"Rb the makers'' home","agreed":"Rb the makers'' home","summary":"Rb new summary"}'::jsonb, null);
  CHECK((select agreed_at = t1 from public.buyer_plans where property_id = pa), 'agreeing again keeps the first day');
  j := public.agent_buyers_save(pa, 4, gen_random_uuid(), '{"vision":"Rb another line","agreed":"Rb the makers'' home"}'::jsonb, null);
  CHECK((select agreed_at is null and agreed_by is null from public.buyer_plans where property_id = pa), 'changing the line clears the tick');
  j := public.agent_buyers_save(pa, 5, gen_random_uuid(), '{"agreed":"Rb another line"}'::jsonb, null);
  j := public.agent_buyers_save(pa, 6, gen_random_uuid(), '{"vision":""}'::jsonb, null);
  CHECK((select agreed_at is null from public.buyer_plans where property_id = pa), 'no line, no tick');
  CHECK((select count(*) from public.property_events) = pev_before and public.property_remove_block(pa) = '', 'no history row, so a mistaken file can still be removed');

  -- 7. removed and back, five at most, one mirror, another home's buyer
  j := public.agent_buyers_save(pa, 7, gen_random_uuid(), null, jsonb_build_array(jsonb_build_object('id', b2, 'removed', true)));
  CHECK(jsonb_array_length(j->'buyers') = 2 and (select removed_at is not null and name = 'Rb walkers' from public.buyer_profiles where id = b2), 'a buyer taken off is kept, off the page');
  j := public.agent_buyers_save(pa, 8, gen_random_uuid(), null, jsonb_build_array(jsonb_build_object('id', b2, 'removed', false)));
  CHECK(jsonb_array_length(j->'buyers') = 3, 'and comes back');
  REFUSED(perform public.agent_buyers_save(pa, 9, gen_random_uuid(), null, (select jsonb_agg(jsonb_build_object('id', gen_random_uuid(), 'kind', 'tim', 'name', 'Rb ' || g)) from generate_series(1, 4) g)), 'a sixth buyer');
  REFUSED(perform public.agent_buyers_save(pa, 9, gen_random_uuid(), null, jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'kind', 'mirror'))), 'a second mirror');
  REFUSED(perform public.agent_buyers_save(pb, 0, gen_random_uuid(), null, jsonb_build_array(jsonb_build_object('id', b1, 'name', 'Rb'))), 'another home''s buyer');
  REFUSED(perform public.agent_buyers_save(pa, 9, gen_random_uuid(), jsonb_build_object('vision', repeat('x', 301)), null), 'too long a line');
  REFUSED(perform public.agent_buyers_save(pa, 9, gen_random_uuid(), '{"colour":"red"}'::jsonb, null), 'an unknown part');
  REFUSED(perform public.agent_buyers_save(pa, 9, gen_random_uuid(), '{"shots":"x"}'::jsonb, null), 'a list that isn''t one');
  REFUSED(perform public.agent_buyers_save(pa, 9, gen_random_uuid(), null, '[{"id":"nope","kind":"tim"}]'::jsonb), 'a buyer with no id');
  CHECK((select version from public.buyer_plans where property_id = pa) = 9 and not exists (select 1 from public.buyer_plans where property_id = pb), 'a refused save changes nothing');

  -- 8. the seller's own words: one record in the question bank, filed as the story answers are
  j := public.agent_buyers_words(pa, p1, '  Rb a young us  ');
  CHECK(j->>'text' = 'Rb a young us' and (select count(*) from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa and source = 'first_visit' and source_ref = k1 and not by_vendor) = 1, 'filed with the visit and the person');
  j := public.agent_buyers_words(pa, p1, 'Rb an older us');
  CHECK((select count(*) from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa) = 1 and (select value #>> '{}' from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa) = 'Rb an older us', 'changed where it is, no second copy');
  j := public.agent_buyers_words(pa, p1, 'Rb stale words', 'Rb a young us');
  CHECK((j->>'stale')::boolean and j->>'text' = 'Rb an older us' and (select value #>> '{}' from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa) = 'Rb an older us', 'words another device changed are not written over');
  j := public.agent_buyers_words(pa, p1, 'Rb the same us', 'Rb an older us'); j := public.agent_buyers_words(pa, p1, 'Rb an older us', 'Rb the same us');
  CHECK((j->>'ok')::boolean and j->>'text' = 'Rb an older us', 'reading the newest words, they save');
  perform public.agent_buyers_words(pa, p2, 'Rb two''s words'); perform public.agent_buyers_words(pa, null, 'Rb both');
  CHECK((select string_agg(source || ':' || (source_ref = fv)::text || ':' || (source_ref = p2)::text, ',' order by source, source_ref = fv) from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa and source_ref <> k1) = 'first_visit:true:false,tim:false:true', 'someone not at the visit, and the home as a whole');
  j := public.agent_buyers_get(pa);
  CHECK(jsonb_array_length(j->'words') = 3 and jsonb_typeof(j->'words'->0->'person') = 'null' and j->'words'->0->>'text' = 'Rb both', 'read back for the page');
  CHECK(not (to_jsonb(j->'buyers')::text like '%older us%'), 'no copy of the words on a buyer');
  perform public.agent_buyers_words(pa, null, ' ');
  CHECK((select count(*) from public.qa_answers where question_key = 'wd_in_mind' and property_id = pa) = 2, 'blank takes it off');
  perform public.agent_buyers_words(pc, null, 'Rb no visit yet');
  CHECK((select source = 'tim' and source_ref = pc from public.qa_answers where question_key = 'wd_in_mind' and property_id = pc), 'no visit: filed with the property');
  insert into public.first_visits (id, property_id, started_from) values (gen_random_uuid(), pc, 'address');
  perform public.agent_buyers_words(pc, null, 'Rb after the visit');
  CHECK((select count(*) from public.qa_answers where question_key = 'wd_in_mind' and property_id = pc) = 1, 'a visit later changes the same answer');
  REFUSED(perform public.agent_buyers_words(pb, p1, 'Rb'), 'someone from another file');

  -- 9. a file in Removed takes nothing until it is back; the plan is there when it is
  perform public.agent_property_shelve(pa, 'remove');
  REFUSED(perform public.agent_buyers_save(pa, 9, gen_random_uuid(), '{"summary":"Rb"}'::jsonb, null), 'saving on a removed file');
  REFUSED(perform public.agent_buyers_words(pa, null, 'Rb'), 'the words on a removed file');
  perform public.agent_property_shelve(pa, 'restore');
  CHECK((select version from public.buyer_plans where property_id = pa) = 9 and (select count(*) from public.buyer_profiles where property_id = pa) = 3, 'the plan comes back with the file');

  -- 10. as signed-in people really are: a stranger reads no row, Tim reads his
  execute 'set local role authenticated';
  perform set_config('request.jwt.claims', stranger, true);
  CHECK((select count(*) from public.buyer_plans) = 0 and (select count(*) from public.buyer_profiles) = 0, 'a stranger reads no plan');
  perform set_config('request.jwt.claims', agent, true);
  CHECK((select count(*) from public.buyer_plans) = 1 and (select count(*) from public.buyer_profiles) = 3, 'tim reads his');
  REFUSED(update public.buyer_plans set summary = 'x' where property_id = pa, 'writing the table directly');
  execute 'reset role';

  raise exception 'ROLLBACK % wrong. %', bad, out;
end $t$;
