-- Rollback test for migration 109 (the Diary, passes 1 and 2). Run with onboarding/tests/diary-rollback.js, which puts the whole migration
-- inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. The output is the exception message: a count of
-- checks passed, then a line in CAPITALS for each that failed (none is a pass). The agent is simulated with request.jwt.claims. Made-up
-- names only ("Rb Mary Sample", "12 Rb Diary Road"); nothing is emailed, texted or sent to an AI.
-- On live: send `set local statement_timeout = '20s';` first in the same call.
do $t$
declare q jsonb; n_ok int := 0; bad text := ''; r jsonb; r2 jsonb; x text; e1 uuid; e2 uuid; e3 uuid; e4 uuid; e5 uuid; e6 uuid; a1 uuid; a2 uuid; n int; fnn text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  mary uuid; ned uuid; dup uuid; p1 uuid; p2 uuid; p3 uuid; p4 uuid; l1 uuid; l2 uuid; l3 uuid; l4 uuid; k1 uuid := gen_random_uuid(); k2 uuid := gen_random_uuid(); b1 uuid := gen_random_uuid(); pk uuid := gen_random_uuid(); g1 uuid; g2 uuid;
  c0 text; k0 text; t0 int; w text := E'  Mary said:\r\n"I''d take 600"  \n\n  100% sure_she did\t.'; w2 text := E'  Mary said:\n"I''d take 600"  \n\n  100% sure_she did\t.'; nz date := (now() at time zone 'Pacific/Auckland')::date;
  mig text; j1 uuid; j2 uuid; j3 uuid; h3 uuid; h1 uuid; h2 uuid; du2 uuid; x1 uuid; x2 uuid; sig0 text; tw timestamptz; m1 uuid; du uuid; k3 uuid := gen_random_uuid(); f0 jsonb; f1 jsonb; other int;
begin
  select count(*) || ':' || md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0 from public.signatures;
  select md5(coalesce(string_agg(to_jsonb(m)::text, ',' order by m.id), '')), count(*) into c0, t0 from public.crm_communications m;
  select md5(coalesce(string_agg(to_jsonb(m)::text, ',' order by m.id), '')) into k0 from public.crm_communication_links m;
  select jsonb_object_agg(p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '')) into f0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';

  mig := $mig$
__MIGRATION__
  $mig$;
  -- 0. it stops, and says why, when Pipeline views isn't there or any one of the eight functions it replaces isn't the one it was written from
  for fnn in select unnest(array['agent_lead_touch(uuid,jsonb)', 'agent_lead_use_record(uuid,uuid,text)', 'lead_person_join(uuid,uuid,uuid)', 'agent_area_report_sent(uuid,text,boolean)', 'agent_goal_double_join(uuid,uuid,text)', 'double_plan(text,uuid,uuid)', 'lead_tile_json(uuid)', 'agent_pipeline(uuid)']) loop
    x := '';
    begin execute 'alter function public.' || fnn || ' cost 77'; execute mig; raise exception 'it ran'; exception when others then x := sqlerrm; end;
    CHECK(x like 'A function this migration replaces has changed%', 'stops when ' || fnn || ' has changed');
  end loop;
  begin alter function public.property_ties_follow() rename to rb_diary_gone; execute mig; raise exception 'it ran'; exception when others then x := sqlerrm; end;
  CHECK(x like 'Pipeline views (107 and 108) go live before this one%', 'stops when Pipeline views is not there');
  execute mig;

  -- 1. nothing already there changed
  CHECK(c0 = (select md5(coalesce(string_agg((to_jsonb(m) - 'pre_diary' - 'day_only' - 'phone_at' - 'corrects' - 'step' - 'clock_off' - 'sent_print')::text, ',' order by m.id), '')) from public.crm_communications m), 'every touch is as it was');
  CHECK(k0 = (select md5(coalesce(string_agg((to_jsonb(m) - 'offer_id' - 'gone')::text, ',' order by m.id), '')) from public.crm_communication_links m), 'every tag is as it was');
  CHECK((select count(*) from public.crm_communications where pre_diary) = t0 and not exists (select 1 from public.crm_communications where not pre_diary), 'they are marked from before the diary');
  select jsonb_object_agg(p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '')) into f1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  CHECK(f1 @> (f0 - 'agent_lead_touch(uuid,jsonb)' - 'agent_lead_use_record(uuid,uuid,text)' - 'lead_person_join(uuid,uuid,uuid)' - 'agent_area_report_sent(uuid,text,boolean)' - 'agent_goal_double_join(uuid,uuid,text)' - 'double_plan(text,uuid,uuid)' - 'lead_tile_json(uuid)' - 'agent_pipeline(uuid)'), 'only the eight functions named were changed, in body or grants');
  CHECK((select bool_and(right(f1->>k, -32) = right(f0->>k, -32)) from unnest(array['agent_lead_touch(uuid,jsonb)', 'agent_lead_use_record(uuid,uuid,text)', 'lead_person_join(uuid,uuid,uuid)', 'agent_area_report_sent(uuid,text,boolean)', 'agent_goal_double_join(uuid,uuid,text)', 'double_plan(text,uuid,uuid)', 'lead_tile_json(uuid)', 'agent_pipeline(uuid)']) k), 'and those kept their grants');
  CHECK((select count(*) from pg_class c where c.relname in ('diary_tag_changes', 'diary_answers', 'diary_accounts', 'diary_personal', 'crm_communications', 'crm_communication_links') and c.relrowsecurity) = 6, 'row level security on all six');

  -- 2. who may do what
  for fnn in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'diary\_%' or p.proname like 'agent\_diary\_%' or p.proname in ('guard_diary_account', 'guard_diary_entry')) loop
    CHECK(not has_function_privilege('anon', fnn, 'execute'), fnn || ' closed to anon');
    CHECK(has_function_privilege('authenticated', fnn, 'execute') = (fnn like 'agent\_%'), fnn || ' for the right role');
    CHECK(has_function_privilege('service_role', fnn, 'execute') = (fnn like 'diary\_ai\_inputs(%' or fnn like 'diary\_account\_save(%'), fnn || ' for the service role only if it needs it');
  end loop;
  for x in select unnest(array['crm_communications', 'crm_communication_links', 'diary_tag_changes', 'diary_answers', 'diary_accounts', 'diary_personal']) loop
    CHECK(not has_table_privilege('anon', 'public.' || x, 'select, insert, update, delete, truncate') and not has_table_privilege('authenticated', 'public.' || x, 'insert, update, delete, truncate')
      and has_table_privilege('authenticated', 'public.' || x, 'select'), x || ' is read only to a signed-in person and shut to a visitor');
    CHECK(not has_table_privilege('service_role', 'public.' || x, 'insert, update, delete, truncate') and has_table_privilege('service_role', 'public.' || x, 'select'), x || ' is read only to the service role');
  end loop;

  -- people and places to tag
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Mary Sample', 'Rb Mary Sample') returning id into mary;
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Ned Sample', 'Rb Ned Sample') returning id into ned;
  insert into public.properties (address) values ('12 Rb Diary Road') returning id into p1;
  insert into public.properties (address) values ('14 Rb Diary Road') returning id into p2;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '12 Rb Diary Road', p1, mary) returning id into l1;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '14 Rb Diary Road', p2, ned) returning id into l2;

  perform set_config('request.jwt.claims', stranger, true);
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', k1, 'channel', 'call', 'words', 'x')), 'Agent only', 'a stranger adds');
  REFUSED(public.agent_diary_list('{}'), 'Agent only', 'a stranger lists');
  REFUSED(public.agent_diary_get(k1), 'Agent only', 'a stranger reads');
  REFUSED(public.agent_diary_tags(k1, '[]'), 'Agent only', 'a stranger fixes tags');
  REFUSED(public.agent_diary_answer(k1, k1, '[]'), 'Agent only', 'a stranger answers');
  REFUSED(public.agent_diary_personal(k1, k1, 'x'), 'Agent only', 'a stranger adds a personal note');
  REFUSED(public.agent_diary_account_edit(k1, null, 'x', 'x'), 'Agent only', 'a stranger edits');
  REFUSED(public.agent_diary_account_approve(k1), 'Agent only', 'a stranger approves');
  REFUSED(public.agent_diary_steps(), 'Agent only', 'a stranger sees steps');
  REFUSED(public.agent_diary_step_done(k1), 'Agent only', 'a stranger ticks');
  perform set_config('request.jwt.claims', agent, true);

  -- 3. an entry
  r := public.agent_diary_add(jsonb_build_object('client_key', k1, 'channel', 'meeting', 'words', w, 'at', now() - interval '3 hours', 'source', 'person',
    'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'property', 'id', p1), jsonb_build_object('kind', 'lead', 'id', l1), jsonb_build_object('kind', 'person', 'id', mary))));
  e1 := (r->>'id')::uuid;
  CHECK(r->>'words' = w2 and (select summary from public.crm_communications where id = e1) = w2, 'his words are kept to the space (line endings made alike)');
  CHECK(r->>'recorded_at' is not null and (r->>'happened_at')::timestamptz = now() - interval '3 hours' and not (r->>'day_only')::boolean and not (r->>'pre_diary')::boolean, 'both times kept');
  CHECK(jsonb_array_length(r->'tags') = 3 and r->'tags'->0->>'label' = 'Rb Mary Sample' and r->'tags'->1->>'label' = '12 Rb Diary Road', 'three tags, each once');
  CHECK((select count(*) from public.crm_communication_links where communication_id = e1) = 2 and exists (select 1 from public.crm_communication_links where communication_id = e1 and lead_id = l1 and property_id = p1), 'the lead''s tag carries its place');
  CHECK((select last_contacted_at from public.crm_contacts where id = mary) = now() - interval '3 hours', 'last contacted moves');
  r2 := public.agent_diary_add(jsonb_build_object('client_key', k1, 'channel', 'call', 'words', 'something else'));
  CHECK((r2->>'id')::uuid = e1 and (r2->>'existing')::boolean and r2->>'words' = w2, 'the same key again is the same entry, untouched');
  CHECK((r2->>'differs')::boolean, 'and says so when the words sent are not the words kept, so the phone never drops them');
  q := jsonb_build_object('client_key', k1, 'channel', 'meeting', 'words', w, 'at', now() - interval '3 hours', 'source', 'person',
    'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l1, 'label', 'named now'), jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'property', 'id', p1), jsonb_build_object('kind', 'person', 'id', mary)));
  r2 := public.agent_diary_add(q || jsonb_build_object('sent_at', now(), 'phone_at', now()));
  CHECK(not (r2->>'differs')::boolean and (r2->>'existing')::boolean, 'the same thing sent again differs in nothing');
  CHECK((public.agent_diary_add(q || jsonb_build_object('step', jsonb_build_object('title', 'Rb x', 'due_on', nz)))->>'differs')::boolean and (public.agent_diary_add(q || jsonb_build_object('at', now() - interval '1 hour'))->>'differs')::boolean
    and (public.agent_diary_add(q || '{"direction":"in"}')->>'differs')::boolean and (public.agent_diary_add(q || '{"tags":[]}')->>'differs')::boolean, 'a step, a time, a direction or the tags changed since are each said');
  -- it shows where touches already show
  CHECK(public.agent_person_get(mary)->'touches' @> jsonb_build_array(jsonb_build_object('id', e1)) and public.agent_lead_get(l1)->'touches' @> jsonb_build_array(jsonb_build_object('id', e1)), 'it is on the person and the lead');
  -- a day, with no time
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb two days ago', 'on', (nz - 2)::text));
  CHECK((r->>'day_only')::boolean and (r->>'days_late')::int = 2 and ((r->>'happened_at')::timestamptz at time zone 'Pacific/Auckland')::date = nz - 2, 'a day alone is kept as a day, and shown two days late');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb today', 'on', nz::text));
  CHECK((r->>'happened_at')::timestamptz <= now() and (r->>'days_late')::int = 0 and r->>'direction' = 'internal', 'today, at any hour, is not in the future');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb fast clock', 'at', now() + interval '5 minutes', 'at_clock', true, 'phone_at', now() - interval '2 hours'));
  CHECK((r->>'happened_at')::timestamptz = now() and (r->>'phone_at')::timestamptz = now() - interval '2 hours', 'a fast phone clock never dates it ahead; when the phone saved it is kept');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'at', now() + interval '50 minutes')), 'That date is in the future', 'a time he typed is never moved');
  foreach x in array array['01/02/2026', 'yesterday', '2026-1-2', '20260102'] loop
    REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'on', x)), 'Check the date', 'a day written ' || x);
  end loop;
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'at', '2026-01-02T09:00')), 'Check the date', 'a time that does not say where');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb no time given', 'phone_at', now() - interval '2 days'));
  CHECK((r->>'happened_at')::timestamptz = now() - interval '2 days' and (r->>'days_late')::int = 2, 'with no time given it is when the phone saved it, not when it got here');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb clock three hours fast', 'at', now() + interval '2 hours', 'at_clock', true, 'phone_at', now() + interval '2 hours', 'sent_at', now() + interval '3 hours'));
  CHECK((r->>'happened_at')::timestamptz = now() - interval '1 hour' and (r->>'phone_at')::timestamptz = now() - interval '1 hour' and (r->>'clock_off')::int = -10800, 'a phone clock three hours fast is put right, and said');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb typed time', 'at', now() - interval '5 hours', 'sent_at', now() + interval '3 hours'));
  CHECK((r->>'happened_at')::timestamptz = now() - interval '5 hours', 'a time he typed is his, whatever the clock');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'on', (nz + 1)::text)), 'That date is in the future', 'tomorrow');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'at', now() + interval '2 hours')), 'That date is in the future', 'two hours on');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'on', '2026-02-31')), 'Check the date', 'a date that isn''t');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', E' \n ')), 'Write a few words first', 'an empty note');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'pigeon', 'words', 'x')), 'Choose how', 'an unknown way');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', repeat('x', 20001))), 'That is too long (20000 characters at most)', 'too long is refused, not cut');
  REFUSED(public.agent_diary_add(jsonb_build_object('channel', 'call', 'words', 'x')), 'The entry needs its own key', 'no key');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call'));
  CHECK(r->>'words' = '', 'one tap with no words is fine for a call');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'meeting', 'words', 'Rb photo', 'files', jsonb_build_array(k2), 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary))));
  CHECK(r->'files'->0->>'key' = k2::text and r->'files'->0->'id' = 'null'::jsonb, 'a photo still on the phone shows as not here yet');

  -- 4. nobody changes or deletes an entry: not Tim, not the table's owner
  REFUSED_SQL(format('update public.crm_communications set summary = ''changed'' where id = %L', e1), 'cannot be changed or deleted', 'the words');
  REFUSED_SQL(format('update public.crm_communications set occurred_at = now() where id = %L', e1), 'cannot be changed or deleted', 'when it happened');
  REFUSED_SQL(format('update public.crm_communications set created_at = now() - interval ''1 day'' where id = %L', e1), 'cannot be changed or deleted', 'when it was recorded');
  REFUSED_SQL(format('delete from public.crm_communications where id = %L', e1), 'cannot be changed or deleted', 'deleting it');
  -- (emptying is tried on one of 109's own new tables, never on the real one; the real one's guard is the same function, looked up)
  REFUSED_SQL('truncate public.diary_answers', 'cannot be changed or deleted', 'emptying a table');
  CHECK((select g.tgenabled = 'O' and g.tgfoid = 'public.no_change()'::regprocedure and pg_get_triggerdef(g.oid) like '%BEFORE TRUNCATE ON public.crm_communications%' from pg_trigger g where g.tgrelid = 'public.crm_communications'::regclass and g.tgname = 'crm_communications_no_truncate'), 'the entries table cannot be emptied');
  set local role authenticated;
  REFUSED_SQL(format('update public.crm_communications set summary = ''changed'' where id = %L', e1), 'permission denied', 'Tim, straight at the table');
  REFUSED_SQL('insert into public.crm_communications (channel, summary) values (''call'', ''forged'')', 'permission denied', 'Tim, a row with his own dates');
  REFUSED_SQL(format('delete from public.crm_communication_links where communication_id = %L', e1), 'permission denied', 'Tim, a tag straight off');
  select count(*) into n from public.crm_communications where id = e1; CHECK(n = 1, 'Tim can read it');
  reset role; set local role service_role;
  REFUSED_SQL('insert into public.crm_communications (channel, summary, created_at) values (''call'', ''forged'', now() - interval ''1 year'')', 'permission denied', 'the service role, a row with its own dates');
  REFUSED_SQL(format('update public.crm_communications set summary = ''x'' where id = %L', e1), 'permission denied', 'the service role, the words');
  REFUSED_SQL(format('update public.crm_communication_links set contact_id = null, gone = ''{"person":"x"}'' where communication_id = %L', e1), 'permission denied', 'the service role, a tag');
  REFUSED_SQL(format('insert into public.diary_accounts (communication_id, version, made_by, body, basis, approved_at, approved_by) values (%L, 1, ''ai'', ''x'', ''x'', now(), ''x'')', e1), 'permission denied', 'the service role, an account already approved');
  reset role;
  REFUSED_SQL(format('insert into public.diary_accounts (communication_id, version, made_by, body, basis, approved_at, approved_by) values (%L, 1, ''ai'', ''x'', ''x'', now(), ''x'')', e1), 'only be approved, once', 'even the owner, an account already approved');
  insert into public.crm_communications (channel, summary, created_at) values ('note', 'Rb owner forged', now() - interval '1 year') returning id into e5;
  CHECK((select created_at = now() and not pre_diary from public.crm_communications where id = e5), 'recorded is when it reached here, whoever writes it');
  set local role authenticated;
  perform set_config('request.jwt.claims', stranger, true);
  select count(*) into n from public.crm_communications; CHECK(n = 0, 'a signed-in stranger reads no entry');
  select count(*) into n from public.diary_personal; CHECK(n = 0, 'nor a personal note');
  reset role;
  perform set_config('request.jwt.claims', agent, true);

  -- 5. a correction is a new entry, always linked to the first
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb it was 610, not 600', 'corrects', e1)); e2 := (r->>'id')::uuid;
  CHECK((r->>'corrects')::uuid = e1 and jsonb_array_length(r->'tags') = 3, 'a correction takes the first entry''s tags');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb and it was Tuesday', 'corrects', e2, 'tags', '[]'::jsonb));
  CHECK((r->>'corrects')::uuid = e1 and jsonb_array_length(r->'tags') = 0, 'a correction of a correction goes to the first');
  r := public.agent_diary_get(e1);
  CHECK(jsonb_array_length(r->'corrections') = 2 and r->>'words' = w2, 'the first shows both, and its words stand');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'x', 'corrects', gen_random_uuid())), 'The entry to correct is not there', 'correcting nothing');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'corrects', e1)), 'Write a few words first', 'an empty correction');

  -- 6. tags can be put right, and what they were is kept
  r := public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned), jsonb_build_object('kind', 'property', 'id', p2)));
  CHECK(jsonb_array_length(r->'tags') = 2 and r->'tags'->0->>'label' = 'Rb Ned Sample' and r->>'words' = w2, 'tags fixed, words not');
  CHECK((select jsonb_array_length(before) = 3 and jsonb_array_length(after) = 2 and before->0->>'label' = 'Rb Mary Sample' from public.diary_tag_changes where communication_id = e1), 'the fix is kept, with the names');
  REFUSED(public.agent_diary_tags(e1, null), 'Nothing to save', 'no list at all');
  perform public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p2), jsonb_build_object('kind', 'person', 'id', ned)));
  CHECK((select count(*) from public.diary_tag_changes where communication_id = e1) = 1, 'the same tags again is no change');
  REFUSED(public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', gen_random_uuid()))), 'One of those has been removed. Choose again', 'a person who isn''t there');
  REFUSED(public.agent_diary_tags(e1, '[{"kind":"dog","id":"x"}]'), 'Choose who or where from the list', 'an unknown kind');
  REFUSED_SQL(format('update public.diary_tag_changes set by = ''x'' where communication_id = %L', e1), 'cannot be changed or deleted', 'the kept fix');

  -- 7. two leads at one place, and touches logged the old way
  perform public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p1), jsonb_build_object('kind', 'lead', 'id', l1), jsonb_build_object('kind', 'lead', 'id', l2), jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'person', 'id', ned)));
  CHECK((select count(*) from public.crm_communication_links where communication_id = e1) = 4 and jsonb_array_length(public.agent_diary_get(e1)->'tags') = 5, 'two leads, two people and a place');
  r := public.agent_lead_touch(l2, jsonb_build_object('channel', 'call', 'summary', E'Rb line one\nline two', 'client_key', k2, 'at', (nz - 1)::text));
  CHECK(r->>'summary' = E'Rb line one\nline two' and (r->>'day_only')::boolean and (public.agent_lead_touch(l2, jsonb_build_object('channel', 'call', 'summary', 'x', 'client_key', k2))->>'id') = r->>'id', 'the lead page''s touch keeps its lines, a day as a day, and one key makes one entry');
  REFUSED(public.agent_lead_touch(l2, jsonb_build_object('channel', 'call', 'at', now() + interval '23 hours')), 'That date is in the future', 'a touch tomorrow');
  REFUSED(public.agent_lead_touch(l2, jsonb_build_object('channel', 'call', 'contact_id', mary)), 'That person is not on this goal', 'a touch with someone not on the lead');
  r := public.agent_lead_touch(l2, '{"channel":"call","summary":"Rb old way"}'); e3 := (r->>'id')::uuid;
  CHECK((public.agent_diary_get(e3)->'tags') @> jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l2), jsonb_build_object('kind', 'person', 'id', ned), jsonb_build_object('kind', 'property', 'id', p2)), 'a touch from the lead page is a diary entry');
  REFUSED_SQL(format('update public.crm_communications set summary = ''changed'' where id = %L', e3), 'cannot be changed or deleted', 'and is locked too');

  -- 8. the list
  r := public.agent_diary_list('{"q":"rb old"}');
  CHECK(jsonb_array_length(r->'entries') = 1 and (r->'entries'->0->>'id')::uuid = e3, 'every word is searched for');
  CHECK(jsonb_array_length(public.agent_diary_list('{"q":"100% sure_she"}')->'entries') = 1 and jsonb_array_length(public.agent_diary_list('{"q":"sureXshe"}')->'entries') = 0 and jsonb_array_length(public.agent_diary_list('{"q":"rb%way"}')->'entries') = 0, 'a % or _ is only itself');
  CHECK(jsonb_array_length(public.agent_diary_list('{"q":"ned sample old"}')->'entries') = 1, 'names on the tags are searched too');
  CHECK(not exists (select 1 from jsonb_array_elements(public.agent_diary_list('{"filter":"calls","limit":100}')->'entries') z where z->>'channel' <> 'call'), 'calls only');
  r := public.agent_diary_list(jsonb_build_object('property', p2));
  CHECK(r->'entries' @> jsonb_build_array(jsonb_build_object('id', e1), jsonb_build_object('id', e3)), 'a property has its leads'' entries');
  CHECK((select count(distinct z->>'id') from (select jsonb_array_elements(public.agent_diary_list(jsonb_build_object('person', ned))->'entries') z) q) = 3, 'a person has theirs');
  REFUSED(public.agent_diary_list('{"person":"nonsense"}'), 'Choose who or where from the list', 'a list for nobody is never everybody''s');
  r := public.agent_diary_list('{"q":"rb","limit":2}');
  r2 := public.agent_diary_list(jsonb_build_object('q', 'rb', 'limit', 100, 'before', jsonb_build_object('at', r->'entries'->1->'happened_at', 'id', r->'entries'->1->'id')));
  CHECK((r->>'more')::boolean and jsonb_array_length(r->'entries') = 2 and jsonb_array_length(r2->'entries') + 2 = jsonb_array_length(public.agent_diary_list('{"q":"rb","limit":100}')->'entries'), 'the next page starts where the last stopped, missing none');

  -- 9. next steps
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb step one', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l1)), 'step', jsonb_build_object('title', 'Rb ring back', 'due_on', nz + 1)));
  CHECK(r->'step'->>'title' = 'Rb ring back' and exists (select 1 from public.crm_tasks where lead_id = l1 and title = 'Rb ring back' and done_at is null), 'a lead with none takes it as its next step');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb step two', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l1), jsonb_build_object('kind', 'person', 'id', mary)), 'step', jsonb_build_object('title', 'Rb post the forms', 'due_on', nz + 2)));
  CHECK((select title from public.crm_tasks where lead_id = l1 and done_at is null) = 'Rb ring back', 'the lead''s own next step is never written over');
  perform public.agent_lead_step(l1, jsonb_build_object('title', 'Rb book photographer', 'due_on', nz + 30));
  CHECK((select x.j->>'title' = 'Rb ring back' and x.j->>'due_on' = (nz + 1)::text and (x.j->>'changed')::boolean and x.j->'done_at' = 'null'::jsonb from (select public.agent_diary_list('{"q":"Rb step one"}')->'entries'->0->'step' j) x), 'changing the lead''s step leaves the entry as he wrote it');
  perform public.agent_lead_step(l1, '{"done":true}');
  CHECK((select x.j->>'title' = 'Rb ring back' and x.j->'done_at' = 'null'::jsonb from (select public.agent_diary_list('{"q":"Rb step one"}')->'entries'->0->'step' j) x), 'ticking off the step that took its place does not say this one was done');
  r2 := public.agent_diary_steps();
  CHECK((select count(*) from jsonb_array_elements(r2) z where z->>'title' = 'Rb post the forms' and z->>'entry_id' = r->>'id') = 1 and not r2 @> '[{"title":"Rb ring back"}]', 'the second is kept beside its entry');
  r2 := public.agent_diary_step_done((r->'step'->>'id')::uuid);
  CHECK(not r2 @> '[{"title":"Rb post the forms"}]' and public.agent_diary_get((r->>'id')::uuid)->'step'->>'done_at' is not null, 'ticked off');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'x', 'step', '{"title":"Ring"}'::jsonb)), 'Choose the day', 'a step with no day');

  -- 10. guiding questions, the account, and personal matters
  r := public.agent_diary_answer(e1, b1, '[{"question":"Where were you?","answer":"At her kitchen table, about 610"},{"question":"Who else was there?","answer":""}]');
  CHECK(jsonb_array_length(r->'answers') = 2 and r->'answers'->0->>'answer' = 'At her kitchen table, about 610' and r->'answers'->1->>'answer' = '', 'answers kept in his words, a skip as a skip');
  r := public.agent_diary_answer(e1, b1, '[{"question":"Where were you?","answer":"Somewhere else"}]');
  CHECK(jsonb_array_length(r->'answers') = 2 and (r->>'differs')::boolean, 'the same save twice is kept once, and says when these are not those');
  r := public.agent_diary_answer(e1, b1, '[{"question":"Where were you?","answer":"At her kitchen table, about 610"},{"question":"Who else was there?","answer":""}]');
  CHECK(not (r->>'differs')::boolean, 'the very same save differs in nothing');
  REFUSED(public.agent_diary_answer(e2, b1, '[{"question":"Q","answer":"A"}]'), 'Those answers are on another entry', 'a key used elsewhere');
  REFUSED_SQL(format('update public.diary_answers set answer = ''x'' where communication_id = %L', e1), 'cannot be changed or deleted', 'an answer');
  r := public.agent_diary_personal(e1, pk, 'Rb private: I was tired'); r := public.agent_diary_personal(e1, pk, 'Rb private: I was tired');
  CHECK(jsonb_array_length(r->'personal') = 1, 'a personal note, once');
  REFUSED_SQL(format('delete from public.diary_personal where communication_id = %L', e1), 'cannot be changed or deleted', 'a personal note');
  CHECK(not public.agent_diary_list('{"q":"rb private"}')::text ilike '%tired%' and jsonb_array_length(public.agent_diary_list('{"q":"tired"}')->'entries') = 0, 'a personal note is never in the list or its search');
  r2 := public.diary_ai_inputs(e1);
  CHECK(r2::text not ilike '%tired%' and r2::text not ilike '%Rb Ned%' and r2->>'words' = w2 and jsonb_array_length(r2->'corrections') = 2 and jsonb_array_length(r2->'answers') = 2, 'the AI is given his words, answers and corrections; no personal note, no names from the tags');
  CHECK(r2->>'recorded' is not null and (r2->>'version')::int = 0 and (r2->>'days_late')::int = 0, 'and when it was recorded');
  a1 := public.diary_account_save(e1, r2->>'basis', 0, 'Rb account one 620.', '["The time was not recorded"]', '[{"kind":"word","find":"620","text":"a"},{"kind":"word","find":"Trevor","text":"b"},{"kind":"not","text":"c"},{"kind":"say","text":"d"},{"kind":"left","find":"my way","text":"e"},{"kind":"left","find":"the roof leaks","text":"f"}]', 'rb-model');
  r := public.agent_diary_get(e1);
  CHECK((r->>'to_approve')::boolean and r->'approved_at' = 'null'::jsonb and r->'versions'->0->>'made_by' = 'ai' and r->'versions'->0->'gaps'->>0 = 'The time was not recorded', 'the AI''s version waits, and counts for nothing yet');
  CHECK(public.agent_diary_list('{"filter":"to_approve"}')->'entries' @> jsonb_build_array(jsonb_build_object('id', e1)) and (public.agent_diary_list('{}')->>'to_approve')::int >= 1, 'it is under To approve');
  REFUSED(public.agent_diary_account_edit(e1, null, 'Mine', r->>'basis'), 'There is a newer version. Open it and try again', 'editing what he hasn''t seen');
  REFUSED(public.agent_diary_account_edit(e1, a1, 'Mine', null), 'Open the entry again, then save', 'an edit that does not say what he had seen');
  r := public.agent_diary_account_edit(e1, a1, E'Rb account 620, my way.\n', r->>'basis'); a2 := (r->'versions'->0->>'id')::uuid;
  CHECK(jsonb_array_length(r->'versions') = 2 and r->'versions'->0->>'made_by' = 'tim' and r->'versions'->1->>'body' = 'Rb account one 620.', 'his edit is a new version, the first is kept');
  CHECK((select string_agg(z->>'text', '') from jsonb_array_elements(r->'versions'->0->'flags') z) = 'acdf', 'his edit settles a word he took out and a thing he put in; every other warning stays');
  REFUSED(public.diary_account_save(e1, r2->>'basis', 1, 'Late', '[]', '[]', 'm'), 'The entry changed while this was being written', 'an AI version on top of his own');
  REFUSED(public.agent_diary_account_approve(a1), 'There is a newer version. Open it and try again', 'approving the old one');
  perform public.agent_diary_answer(e1, gen_random_uuid(), '[{"question":"What next?","answer":"I will ring"}]');
  REFUSED(public.agent_diary_account_approve(a2), 'You have added to this entry', 'approving after adding to it');
  REFUSED(public.diary_account_save(e1, r2->>'basis', 2, 'Late', '[]', '[]', 'm'), 'The entry changed while this was being written', 'an AI version from old words');
  x := r->>'basis'; r := public.agent_diary_account_edit(e1, a2, 'Rb account 620, my way!', x); a2 := (r->'versions'->0->>'id')::uuid;
  CHECK((r->'versions'->0->>'stale')::boolean, 'an edit begun before words were added is out of date, not covered');
  REFUSED(public.agent_diary_account_approve(a2), 'You have added to this entry', 'approving that edit');
  r := public.agent_diary_account_edit(e1, a2, 'Rb account 620, my way!', r->>'basis'); CHECK(jsonb_array_length(r->'versions') = 4 and not (r->'versions'->0->>'stale')::boolean and jsonb_array_length(r->'versions'->0->'flags') = 4, 'the same text again, having seen them, is his word that it stands, with every warning'); a2 := (r->'versions'->0->>'id')::uuid;
  r := public.agent_diary_account_edit(e1, a2, 'Rb account, final.', r->>'basis'); a2 := (r->'versions'->0->>'id')::uuid;
  r := public.agent_diary_account_approve(a2);
  CHECK(not (r->>'to_approve')::boolean and r->'approved_at' <> 'null'::jsonb and r->'versions'->0->'approved_at' <> 'null'::jsonb and r->'versions'->1->'approved_at' = 'null'::jsonb, 'approved, that version only, with its time');
  x := r->>'approved_at'; CHECK(public.agent_diary_account_approve(a2)->>'approved_at' = x, 'approving twice keeps the first time');
  CHECK(not (public.agent_diary_get(e1)->>'approved_stale')::boolean, 'approved and up to date');
  perform public.agent_diary_answer(e2, gen_random_uuid(), '[{"question":"Who?","answer":"Rb not Mary but Joan"}]');
  CHECK((public.agent_diary_get(e1)->>'approved_stale')::boolean and public.diary_ai_inputs(e1)::text like '%Rb not Mary but Joan%', 'an answer on a correction reaches the first entry: its account is out of date, and the AI reads it');
  REFUSED_SQL(format('update public.diary_accounts set body = ''x'' where id = %L', a2), 'only be approved, once', 'an approved account');
  REFUSED_SQL(format('update public.diary_accounts set approved_at = null, approved_by = null where id = %L', a2), 'only be approved, once', 'taking an approval back');
  REFUSED_SQL(format('update public.diary_accounts set body = ''x'', approved_at = now(), approved_by = ''x'' where id = %L', a1), 'only be approved, once', 'changing it while approving');
  REFUSED_SQL(format('delete from public.diary_accounts where id = %L', a1), 'only be approved, once', 'an old version');

  -- 11. joining two people, and "use that record"
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Mary S', 'Rb Mary S') returning id into dup;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb with the double', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dup)))); e4 := (r->>'id')::uuid;
  perform public.lead_person_join(l1, dup, mary);
  CHECK(public.agent_diary_get(e4)->'tags'->0->>'id' = mary::text, 'an entry follows a joined person');
  update public.crm_contacts set archived_at = now() where id = dup;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb from the phone after', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dup), jsonb_build_object('kind', 'person', 'id', mary))));
  CHECK(jsonb_array_length(r->'tags') = 1 and r->'tags'->0->>'id' = mary::text, 'a note from the phone finds the kept person, once');

  -- a double on two leads, joined from one: that lead's entries go to the kept person
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Mary T', 'Rb Mary T') returning id into dup;
  insert into public.leads (kind, place, contact_id) values ('buyer', 'Rb somewhere', dup) returning id into l3;
  insert into public.lead_people (lead_id, contact_id, part) select l3, dup, part from public.lead_people limit 0;
  insert into public.person_links (source, source_id, contact_id, matched_by) values ('lead', l3, dup, 'tim') on conflict do nothing;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb double on two leads', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dup), jsonb_build_object('kind', 'lead', 'id', l1)))); e6 := (r->>'id')::uuid;
  perform public.lead_person_join(l1, dup, mary);
  CHECK(exists (select 1 from public.crm_communication_links where communication_id = e6 and contact_id = mary) and not exists (select 1 from public.crm_communication_links where communication_id = e6 and contact_id = dup), 'a lead''s entries follow a double joined on it, whatever else the double is on');
  -- "use that record": every entry about the old place goes to the kept one, once
  perform set_config('app.lead_make', 'on', true);
  insert into public.properties (address, profile_only) values ('33 Rb Diary Street', true) returning id into p3;
  insert into public.properties (address, profile_only) values ('33 Rb Diary Street, Dunedin', true) returning id into p4;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '33 Rb Diary Street', p3, mary) returning id into l4;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb place only', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p3)))); e5 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb both places', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p3), jsonb_build_object('kind', 'property', 'id', p4)))); e6 := (r->>'id')::uuid;
  perform public.agent_lead_use_record(l4, p4, (select address from public.properties where id = p4));
  CHECK(public.agent_diary_get(e5)->'tags'->0->>'id' = p4::text and jsonb_array_length(public.agent_diary_get(e6)->'tags') = 1, 'entries about the place alone go with it, and one about both keeps one tag');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb sent after the swap', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p3))));
  CHECK(r->'tags'->0->>'id' = p4::text, 'and a note still on the phone then follows it');

  -- 11b. an area report marked sent, then "Not sent after all" (086): the entry stays, with that under it
  select count(*) into n from public.crm_communications; select last_contacted_at::text into x from public.crm_contacts where id = mary;
  insert into public.area_reports (kind, contact_id, lead_id, property_id, started_from, own_listing, status, slug, token_hash) values ('seller', mary, l4, p4, 'lead', false, 'ready', 'rb-diary', repeat('ab', 32)) returning id into g1;
  perform public.agent_area_report_sent(g1, 'text'); perform public.agent_area_report_sent(g1, 'text');
  select sent_touch into e5 from public.area_reports where id = g1; r := public.agent_diary_get(e5);
  CHECK((select count(*) from public.crm_communications) = n + 1 and r->>'channel' = 'sms' and r->>'source' = 'area_report' and r->>'words' like 'Sent an area report: %' and not (r->>'pre_diary')::boolean and jsonb_array_length(r->'tags') = 3, 'an area report sent is one entry, about the lead, the person and the place');
  CHECK((select last_contacted_at::text from public.crm_contacts where id = mary) is distinct from x and (select prospective_seller_at is not null from public.leads where id = l4), 'and counts as a contact, and marks the lead');
  perform public.agent_area_report_sent(g1, null, false); r2 := public.agent_diary_get(e5);
  CHECK(r2->>'words' = r->>'words' and r2->'happened_at' = r->'happened_at' and jsonb_array_length(r2->'corrections') = 1 and r2->'corrections'->0->>'words' = 'Not sent after all.', 'not sent after all: the entry stays as it was, and says so under it');
  CHECK((select public.agent_diary_get((r2->'corrections'->0->>'id')::uuid)->'tags') = r->'tags' and (select count(*) from public.crm_communications) = n + 2, 'the correction is about the same people and places');
  CHECK((select last_contacted_at::text from public.crm_contacts where id = mary) is not distinct from x and (select prospective_seller_at is null from public.leads where id = l4) and (select status = 'ready' and sent_at is null and sent_touch is null from public.area_reports where id = g1), 'the last contact, the lead''s mark and the report go back as before');
  perform public.agent_area_report_sent(g1, null, false);
  CHECK((select count(*) from public.crm_communications) = n + 2, 'a second tap adds nothing');
  perform public.agent_area_report_sent(g1, 'email'); select sent_touch into e6 from public.area_reports where id = g1;
  CHECK(e6 <> e5 and (select count(*) from public.crm_communications) = n + 3 and jsonb_array_length(public.agent_diary_get(e6)->'corrections') = 0, 'sent for real later is an entry of its own');
  perform public.agent_diary_tags(e6, jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p4))); perform public.agent_area_report_sent(g1, null, false);
  CHECK((select public.agent_diary_get((public.agent_diary_get(e6)->'corrections'->0->>'id')::uuid)->'tags') = public.agent_diary_get(e6)->'tags' and jsonb_array_length(public.agent_diary_get(e6)->'tags') = 1, 'tags he put right first are the ones it takes');
  -- the correction also takes an offer's tag, and the names of anyone removed since
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Olive Sample', 'Rb Olive Sample') returning id into dup;
  insert into public.property_offers (property_id) values (p4) returning id into g2;
  perform public.agent_area_report_sent(g1, 'text'); select sent_touch into e6 from public.area_reports where id = g1;
  perform public.agent_diary_tags(e6, jsonb_build_array(jsonb_build_object('kind', 'offer', 'id', g2), jsonb_build_object('kind', 'person', 'id', dup))); delete from public.crm_contacts where id = dup;
  perform public.agent_area_report_sent(g1, null, false); r := public.agent_diary_get(e6);
  CHECK(public.agent_diary_get((r->'corrections'->0->>'id')::uuid)->'tags' = r->'tags' and r->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'offer', 'id', g2), jsonb_build_object('kind', 'person', 'label', 'Rb Olive Sample', 'removed', true)), 'the correction carries an offer''s tag and the name of someone removed');
  perform set_config('request.jwt.claims', stranger, true); REFUSED(public.agent_area_report_sent(g1, 'text'), 'Agent only', 'a stranger marking a report sent'); perform set_config('request.jwt.claims', agent, true);

  -- 11c. the check for doubles (097): what is joined there is joined in the diary too, and an entry about both keeps one tag
  insert into public.leads (kind, place, contact_id) values ('buyer', 'Rb Diary north', mary) returning id into j1; insert into public.leads (kind, place, contact_id) values ('buyer', 'Rb Diary north', mary) returning id into j2;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb both goals', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'lead', 'id', j2)))); x1 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb the goal that goes', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j2), jsonb_build_object('kind', 'person', 'id', mary)))); x2 := (r->>'id')::uuid;
  CHECK(public.agent_goal_double_join(j1, j2, public.agent_double_get('goal', j1, j2)->>'seen')->>'state' = 'joined', 'two goals one entry names can be joined');
  CHECK(jsonb_array_length(public.agent_diary_get(x1)->'tags') = 1 and public.agent_diary_get(x1)->'tags'->0->>'id' = j1::text, 'and the entry then names the one kept, once');
  CHECK(public.agent_diary_get(x2)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'person', 'id', mary)) and jsonb_array_length(public.agent_diary_get(x2)->'tags') = 2, 'an entry about the one that went is about the one kept');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb goal from the phone after', 'step', jsonb_build_object('title', 'Rb ring back', 'due_on', nz + 1), 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j2), jsonb_build_object('kind', 'lead', 'id', j1))));
  CHECK(jsonb_array_length(r->'tags') = 1 and r->'tags'->0->>'id' = j1::text and exists (select 1 from public.crm_tasks t where t.lead_id = j1 and t.communication_id = (r->>'id')::uuid), 'a note still on the phone finds the goal kept, with its next step');
  perform set_config('app.lead_make', 'on', true);
  insert into public.properties (address, profile_only) values ('35 Rb Diary Street, Dunedin', false) returning id into h1; insert into public.properties (address, profile_only) values ('35 Rb Diary St, Dunedin', false) returning id into h2;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb both homes', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'property', 'id', h2)))); x1 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb the home that goes', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h2), jsonb_build_object('kind', 'person', 'id', mary)))); x2 := (r->>'id')::uuid;
  CHECK(public.agent_home_double_join(h1, h2, public.agent_double_get('home', h1, h2)->>'seen')->>'state' = 'joined', 'two homes one entry names can be joined');
  CHECK(jsonb_array_length(public.agent_diary_get(x1)->'tags') = 1 and public.agent_diary_get(x1)->'tags'->0->>'id' = h1::text and not (public.agent_diary_get(x1)->'tags'->0->>'removed')::boolean, 'and the entry then names the home kept, once, and nothing removed');
  CHECK(public.agent_diary_get(x2)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'person', 'id', mary)) and jsonb_array_length(public.agent_diary_get(x2)->'tags') = 2, 'an entry about the home that went is about the one kept');
  CHECK(not exists (select 1 from public.crm_communication_links where property_id = h2 or lead_id = j2), 'no tag is left on a home or goal that went');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb home from the phone after', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h2))));
  CHECK(jsonb_array_length(r->'tags') = 1 and r->'tags'->0->>'id' = h1::text, 'a note still on the phone finds the home kept');
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Mary Sample', 'Rb Mary Sample') returning id into du2;
  insert into public.crm_contact_methods (contact_id, kind, value) values (mary, 'mobile', '021 000 0777'), (du2, 'mobile', '021 000 0777');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb both people', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'person', 'id', du2)))); x1 := (r->>'id')::uuid;
  CHECK(public.agent_person_double_join(mary, du2, public.agent_double_get('person', mary, du2)->>'seen')->>'state' = 'joined', 'two people one entry names can be joined');
  CHECK(jsonb_array_length(public.agent_diary_get(x1)->'tags') = 1 and public.agent_diary_get(x1)->'tags'->0->>'id' = mary::text, 'and the entry then names the person kept, once');
  CHECK((select bool_and(public.double_strangers(k.kind, k.id) = '') from (values ('person', mary), ('home', h1), ('goal', j1)) k(kind, id)), 'the check for doubles knows every place the diary keeps a record''s id');

  -- a diary step on the goal that goes, when the goal kept has a step of its own: it stays beside its entry and in Needs you
  insert into public.leads (kind, place, contact_id) values ('buyer', 'Rb Diary north', mary) returning id into j3;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb step on the one that goes', 'step', jsonb_build_object('title', 'Rb second step', 'due_on', nz + 2), 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j3)))); x1 := (r->>'id')::uuid;
  CHECK((select t.lead_id = j3 from public.crm_tasks t where t.communication_id = x1), 'the step is the goal''s to begin with');
  CHECK(public.agent_double_get('goal', j1, j3)::text like '%the other stays with its diary entry.%' and public.agent_double_get('goal', j1, j3)::text not like '%goes in the notes%', 'he is told so before he joins them');
  CHECK(public.agent_goal_double_join(j1, j3, public.agent_double_get('goal', j1, j3)->>'seen')->>'state' = 'joined', 'a second goal joined, each with a step');
  CHECK((select t.lead_id is null and t.done_at is null from public.crm_tasks t where t.communication_id = x1) and public.agent_diary_steps()::text like '%Rb second step%', 'its step is still open, in Needs you');
  CHECK((select notes not like '%Rb second step%' from public.leads where id = j1) and (select count(*) from public.crm_tasks t where t.lead_id = j1 and t.done_at is null) = 1, 'not copied into the notes, and the goal kept has one step');
  -- "use that record" where somebody else is still at the old place: it stays a place of its own
  insert into public.properties (address, profile_only) values ('37 Rb Diary Street', true) returning id into h1; insert into public.properties (address, profile_only) values ('37 Rb Diary Street, Dunedin', true) returning id into h2;
  update public.properties set replaced_by = h2 where id = h1;   -- a pointer left from before
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '37 Rb Diary Street', h1, mary) returning id into j2;
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Quin Sample', 'Rb Quin Sample') returning id into du2;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, source) values (du2, h1, 'owner', true, 'relab_tim');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb Quin at the first place', 'step', jsonb_build_object('title', 'Rb ring Quin', 'due_on', nz + 2), 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du2), jsonb_build_object('kind', 'property', 'id', h1)))); x1 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb the lead at the first place', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j2), jsonb_build_object('kind', 'property', 'id', h1)))); x2 := (r->>'id')::uuid;
  perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb first step there', 'step', jsonb_build_object('title', 'Rb first', 'due_on', nz + 2), 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j2), jsonb_build_object('kind', 'property', 'id', h1))));
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb next step there', 'step', jsonb_build_object('title', 'Rb next', 'due_on', nz + 2), 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j2), jsonb_build_object('kind', 'property', 'id', h1)))); e6 := (r->>'id')::uuid;
  insert into public.area_reports (kind, contact_id, lead_id, property_id, started_from, own_listing, status, slug, token_hash) values ('seller', mary, j2, h1, 'lead', false, 'ready', 'rb-diary2', repeat('ac', 32)) returning id into g1;
  perform public.agent_lead_use_record(j2, h2, (select address from public.properties where id = h2));
  CHECK(public.agent_diary_get(x1)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1)) and (select t.property_id = h1 from public.crm_tasks t where t.communication_id = x1) and (select address <> '' and replaced_by is null from public.properties where id = h1), 'someone else''s entry stays at the old place');
  CHECK(public.agent_diary_get(x2)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h2), jsonb_build_object('kind', 'lead', 'id', j2)) and jsonb_array_length(public.agent_diary_get(x2)->'tags') = 2, 'and the lead''s own goes with the lead');
  CHECK((select bool_and(t.property_id = h2) from public.crm_tasks t where t.communication_id = e6 or t.lead_id = j2), 'its steps too, the lead''s own and the one kept beside its entry');
  -- the same when the old place's address was cleared first
  update public.leads set property_id = h1 where id = j2; update public.properties set address = '' where id = h1; perform public.agent_lead_use_record(j2, h2, (select address from public.properties where id = h2));
  CHECK(public.agent_diary_get(x1)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1)) and (select replaced_by is null from public.properties where id = h1), 'someone else''s entry stays there even when its address was cleared');
  update public.properties set address = '37 Rb Diary Street' where id = h1;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb first place later', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1))));
  CHECK(r->'tags'->0->>'id' = h1::text, 'a new note about the old place is about the old place');
  -- once nobody is there it is let go, and a report made for the lead back then files its entry on the place kept
  update public.crm_property_links set is_current = false where property_id = h1; update public.leads set property_id = h1 where id = j2; perform public.agent_lead_use_record(j2, h2, (select address from public.properties where id = h2));
  CHECK((select address = '' and replaced_by = h2 from public.properties where id = h1) and public.agent_diary_get(x1)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h2)) and (select t.property_id = h2 from public.crm_tasks t where t.communication_id = x1), 'let go, everything about it is about the one kept, steps too');
  perform public.agent_area_report_sent(g1, 'text');
  CHECK(public.agent_diary_get((select sent_touch from public.area_reports where id = g1))->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h2)) and not exists (select 1 from public.crm_communication_links where property_id = h1), 'a report made before that is filed there too');
  -- a place that is in use again is itself, whatever once pointed on from it; and the place kept never points on
  update public.properties set address = '37 Rb Diary Street' where id = h1;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb back in use', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', h1))));
  CHECK(r->'tags'->0->>'id' = h1::text, 'a place given its address back is itself again');
  insert into public.properties (address, profile_only) values ('37 Rb Diary Street, Dunedin 9010', true) returning id into h3;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '37 Rb Diary Street, Dunedin 9010', h3, mary) returning id into j3;
  perform public.agent_lead_use_record(j3, h1, (select address from public.properties where id = h1));
  CHECK((select replaced_by is null from public.properties where id = h1) and (select replaced_by = h1 from public.properties where id = h3), 'and kept by a later swap, it points nowhere');

  -- 11d. "last in touch" on a lead's tile and on the map: a report not sent after all, and a correction, are not contacts
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Ivy Sample', 'Rb Ivy Sample') returning id into du2;
  insert into public.properties (address, stage) values ('60 Rb Diary Road', 'appraisal') returning id into h3;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '60 Rb Diary Road', h3, du2) returning id into j3;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb rang Ivy', 'at', now() - interval '9 days', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j3), jsonb_build_object('kind', 'property', 'id', h3)))); e6 := (r->>'id')::uuid;
  select x.occurred_at into tw from public.crm_communications x where x.id = e6;
  CHECK((public.lead_tile_json(j3)->>'last_touch')::timestamptz = tw and (select (z->>'last_touch')::timestamptz = tw from jsonb_array_elements(public.agent_pipeline()->'homes') z where z->>'property_id' = h3::text), 'last in touch is the call');
  insert into public.area_reports (kind, contact_id, lead_id, property_id, started_from, own_listing, status, slug, token_hash) values ('seller', du2, j3, h3, 'lead', false, 'ready', 'rb-diary3', repeat('ad', 32)) returning id into g1;
  perform public.agent_area_report_sent(g1, 'text');
  CHECK((public.lead_tile_json(j3)->>'last_touch')::timestamptz > tw and (select (z->>'last_touch')::timestamptz > tw from jsonb_array_elements(public.agent_pipeline()->'homes') z where z->>'property_id' = h3::text), 'a report sent is');
  perform public.agent_area_report_sent(g1, null, false);
  perform public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb it was Ivy''s brother', 'corrects', e6));
  CHECK((public.lead_tile_json(j3)->>'last_touch')::timestamptz = tw and (select (z->>'last_touch')::timestamptz = tw from jsonb_array_elements(public.agent_pipeline()->'homes') z where z->>'property_id' = h3::text), 'not sent after all, it is the call again, and a correction made now is not one');

  -- 11e. a meeting saved with Contact chips (101) is an entry: locked, with its chips, and 101's own ways of working on it still work
  r := public.agent_met_save(jsonb_build_object('client_key', k3, 'how', 'Event', 'who', 'Neighbour', 'sit', jsonb_build_array('Rb thinking of moving'), 'name', 'Rb Una Sample', 'phone', '021 555 0142', 'address', '70 Rb Diary Road', 'owns', true, 'note', 'Rb likes the garden', 'run', '{"kind":"event","name":"Rb School Fair"}'::jsonb));
  m1 := (r->>'id')::uuid; x1 := (r->>'contact_id')::uuid; x2 := (r->>'property_id')::uuid;
  CHECK(not (r->>'already_saved')::boolean and r->>'potential_seller' = 'true' and x1 is not null and x2 is not null, 'a meeting saves with the diary on, and says what it did');
  r2 := public.agent_met_save(jsonb_build_object('client_key', k3, 'how', 'Event', 'who', 'Neighbour', 'name', 'Rb Una Sample'));
  CHECK((r2->>'already_saved')::boolean and r2->>'id' = m1::text and (r2 - 'already_saved') = (r - 'already_saved'), 'sent twice it is one meeting, and says the same');
  r2 := public.agent_diary_get(m1);
  CHECK(r2->>'channel' = 'event' and r2->>'words' = 'Rb School Fair · Rb likes the garden' and r2->'met' = '{"how":"Event","who":"Neighbour","sit":["Rb thinking of moving"]}' and not (r2->>'pre_diary')::boolean and jsonb_array_length(r2->'tags') = 2 and jsonb_array_length(r2->'files') = 0, 'it reads as an entry, with its chips');
  CHECK(public.agent_diary_list('{"q":"thinking moving una"}')->'entries'->0->>'id' = m1::text and exists (select 1 from jsonb_array_elements(public.agent_diary_list('{"filter":"in_person","limit":100}')->'entries') z where z->>'id' = m1::text), 'found by a chip, and it is in person');
  r2 := public.agent_diary_add(jsonb_build_object('client_key', k3, 'channel', 'note', 'words', 'Rb other words'));
  CHECK((r2->>'existing')::boolean and (r2->>'differs')::boolean and r2->>'id' = m1::text, 'a note never lands on a meeting''s key');
  REFUSED_SQL(format('update public.crm_communications set summary = %L where id = %L', 'x', m1), 'cannot be changed', 'changing a meeting''s words');
  REFUSED_SQL(format('update public.crm_communications set met = %L where id = %L', '{}', m1), 'cannot be changed', 'changing a meeting''s chips');
  REFUSED_SQL(format('update public.crm_communications set met_said = %L where id = %L', '{}', m1), 'cannot be changed', 'changing what a meeting''s save said');
  REFUSED_SQL(format('update public.crm_communications set met_tidied_at = now(), occurred_at = now() where id = %L', m1), 'cannot be changed', 'moving a meeting''s time while it is tidied');
  REFUSED_SQL(format('update public.crm_communications set met_tidied_at = now() where id = %L', e6), 'cannot be changed', 'tidying an entry that is not a meeting');
  REFUSED_SQL(format('delete from public.crm_communications where id = %L', m1), 'cannot be changed', 'deleting a meeting');
  CHECK(public.agent_met_tidied(m1, true)->>'tidied_at' is not null and (public.agent_met_tidied(m1, false)->'tidied_at') = 'null'::jsonb, 'Done on To tidy, and back');
  CHECK(public.agent_met_add(m1, '{"sit":["Rb wants a call"]}')->>'id' = m1::text and public.agent_diary_get(m1)->'met'->'sit' = '["Rb thinking of moving"]', 'a chip added at his desk goes on the person, never on the meeting');
  -- its tags put right: while who and where both stay, they stay on one row, which 101 reads to know what they said they owned
  tw := public.met_owned_at(x1, x2);
  r2 := public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'property', 'id', x2), jsonb_build_object('kind', 'person', 'id', du2)));
  CHECK(jsonb_array_length(r2->'tags') = 3 and exists (select 1 from public.crm_communication_links where communication_id = m1 and contact_id = x1 and property_id = x2) and public.met_owned_at(x1, x2) = tw and (select count(*) from public.crm_communication_links where communication_id = m1) = 2, 'someone added to a meeting: who and where stay together');
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1)));
  r2 := public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'property', 'id', x2)));
  CHECK((select count(*) from public.crm_communication_links where communication_id = m1) = 1 and exists (select 1 from public.crm_communication_links where communication_id = m1 and contact_id = x1 and property_id = x2) and public.met_owned_at(x1, x2) = tw, 'the home taken off a meeting and put back: who and where are together again');
  -- with a second person, or a second home, tagged as well: the two the meeting was saved with are the pair
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'person', 'id', du2)));
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du2), jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'property', 'id', x2)));
  CHECK((select count(*) from public.crm_communication_links where communication_id = m1 and contact_id = x1 and property_id = x2) = 1 and public.met_answer(m1)->>'contact_id' = x1::text and public.met_owned_at(x1, x2) = tw, 'a home put back on a meeting with a couple: it is with the one he met');
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'property', 'id', h3)));
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1), jsonb_build_object('kind', 'property', 'id', h3), jsonb_build_object('kind', 'property', 'id', x2)));
  CHECK((select count(*) from public.crm_communication_links where communication_id = m1 and contact_id = x1 and property_id = x2) = 1 and jsonb_array_length(public.agent_diary_get(m1)->'tags') = 3 and public.met_answer(m1)->>'property_id' = x2::text, 'another home tried, then the first put back beside it: the first is the pair, and both are tagged');
  r2 := public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du2), jsonb_build_object('kind', 'property', 'id', h3)));
  CHECK((select count(*) from public.crm_communication_links where communication_id = m1) = 1 and public.met_answer(m1)->>'contact_id' = du2::text and public.met_answer(m1)->>'property_id' = h3::text, 'put onto somebody else: To tidy names them, and where');
  CHECK(jsonb_array_length(r2->'tags') = 2 and r2->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du2), jsonb_build_object('kind', 'property', 'id', h3)) and not exists (select 1 from public.crm_communication_links where communication_id = m1 and (contact_id = x1 or property_id = x2)), 'and put onto somebody else, nothing of the first is left');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rb Vi Sample","place":"Rvhill"}'); du := (r->>'contact_id')::uuid;
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du2), jsonb_build_object('kind', 'property', 'id', h3), jsonb_build_object('kind', 'person', 'id', du)));
  CHECK(public.met_answer(m1)->>'contact_id' = du2::text and public.met_answer(m1)->>'property_id' = h3::text, 'somebody added after a meeting was put right: it stays with the ones it was put right to');
  CHECK(public.agent_diary_get((r->>'id')::uuid)->'met'->>'place' = 'Rvhill' and public.agent_diary_list('{"q":"rvhill"}')->'entries'->0->>'id' = r->>'id', 'someone met with only a suburb: the entry says it, and is found by it');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb it was her sister', 'corrects', r->>'id'));
  CHECK(r->>'channel' = 'note' and r->>'direction' = 'internal', 'a correction is a note, never a second call');
  -- a might sell: its lead too, and "Same person" moves the meeting with them
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rb Una Sample","phone":"021 555 0142","address":"72 Rb Diary Road"}');
  m1 := (r->>'id')::uuid; du := (r->>'contact_id')::uuid; j1 := (r->>'lead_id')::uuid; h1 := (r->>'property_id')::uuid;
  r2 := public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'property', 'id', h3)));
  CHECK(jsonb_array_length(r2->'tags') = 4 and public.met_answer(m1)->>'lead_id' = j1::text and public.met_answer(m1)->>'property_id' = h1::text and public.met_answer(m1)->>'contact_id' = du::text, 'a place added to a meeting that made a lead: it still answers with its lead');
  r := public.met_answer(m1);
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'lead', 'id', j1)));
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'property', 'id', h1)));
  CHECK(public.met_answer(m1) = r and (select count(*) from public.crm_communication_links where communication_id = m1) = 1, 'the home taken off a meeting with a lead and put back: as it was');
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'property', 'id', h1)));
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'lead', 'id', j1)));
  CHECK(public.met_answer(m1) = r and (select count(*) from public.crm_communication_links where communication_id = m1) = 1, 'and its lead taken off and put back: as it was');
  perform public.agent_diary_tags(m1, '[]'::jsonb); perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1))); perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'property', 'id', h3)));
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'property', 'id', h3), jsonb_build_object('kind', 'person', 'id', du), jsonb_build_object('kind', 'person', 'id', du2)));
  CHECK(public.met_answer(m1) = r and jsonb_array_length(public.agent_diary_get(m1)->'tags') = 5, 'all taken off, then put back bit by bit with others: the first three are together again');
  -- the lead moved to another home since: its home there is the meeting's, even with the first one tagged beside it
  update public.leads set property_id = h3 where id = j1;
  perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'property', 'id', h3), jsonb_build_object('kind', 'person', 'id', du)));
  CHECK(public.met_answer(m1)->>'property_id' = h3::text and public.met_answer(m1)->>'lead_id' = j1::text, 'its lead moved to another home: that home is the pair');
  update public.leads set property_id = h1 where id = j1; perform public.agent_diary_tags(m1, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', j1), jsonb_build_object('kind', 'property', 'id', h1), jsonb_build_object('kind', 'person', 'id', du)));
  if du <> x1 then
    select l.id into l3 from public.person_links l where l.contact_id = du and l.doubt_contact_id = x1 and l.doubt is not null limit 1;
    if l3 is null then update public.person_links set doubt = 'Rb same?', doubt_contact_id = x1, matched_by = 'new' where source = 'lead' and source_id = j1 returning id into l3; end if;
    perform public.agent_person_link_resolve(l3, true);
    CHECK(exists (select 1 from public.crm_communication_links where communication_id = m1 and contact_id = x1) and not exists (select 1 from public.crm_communication_links where contact_id = du) and public.agent_diary_get(m1)->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'person', 'id', x1)), '"Same person" takes the meeting to the one kept');
  else CHECK(false, 'the two meetings should have been two people'); end if;

  -- 12. a person, lead or place is removed: every entry stays, and says so
  select count(*) into n from public.crm_communications;
  update public.leads set contact_id = null where contact_id = ned; delete from public.person_links where contact_id = ned;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb step for Ned', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned)), 'step', jsonb_build_object('title', 'Rb ring Ned', 'due_on', nz + 3))); e5 := (r->>'id')::uuid;
  n := n + 1;
  delete from public.crm_contacts where id = ned;
  CHECK(public.agent_diary_get(e5)->'step'->>'title' = 'Rb ring Ned' and public.agent_diary_get(e5)->'step'->'id' = 'null'::jsonb, 'a next step he wrote stays on the entry when the person goes');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb correcting it', 'corrects', e5)); n := n + 1;
  CHECK(r->'tags'->0->>'label' = 'Rb Ned Sample' and (r->'tags'->0->>'removed')::boolean, 'a correction about someone removed still names them');
  delete from public.leads where id = l2;
  delete from public.leads where id = l1;
  delete from public.properties where id = p2;
  delete from public.properties where id = p1;
  CHECK((select count(*) from public.crm_communications) = n, 'not one entry went');
  r := public.agent_diary_get(e3);
  CHECK(r->>'words' = 'Rb old way' and (select count(*) from jsonb_array_elements(r->'tags') z where (z->>'removed')::boolean) = 3 and r->'tags' @> '[{"kind":"person","label":"Rb Ned Sample","removed":true},{"kind":"property","label":"14 Rb Diary Road","removed":true}]', 'its tags keep the names and say removed');
  r := public.agent_diary_get(e1);
  CHECK(r->>'words' = w2 and (select count(*) from jsonb_array_elements(r->'tags') z where (z->>'removed')::boolean) = 4 and r->'tags' @> jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary, 'removed', false)), 'and the others on it stay');
  CHECK(jsonb_array_length(public.agent_diary_list('{"q":"ned sample old"}')->'entries') = 1, 'still found by the name');
  r := public.agent_diary_tags(e3, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary)));
  CHECK(jsonb_array_length(r->'tags') = 4, 'fixing the tags keeps what was removed');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb late from the phone', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned, 'label', 'Rb Ned Sample'))));
  CHECK(r->'tags'->0->>'label' = 'Rb Ned Sample' and (r->'tags'->0->>'removed')::boolean and r->>'words' = 'Rb late from the phone', 'a note written with no signal about someone since removed is not lost');

  CHECK(sig0 = (select count(*) || ':' || md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) from public.signatures), 'signatures untouched');
  raise exception 'ROLLBACK % checks passed%', n_ok, case when bad = '' then ', none failed' else E'\nFAILED:' || bad end;
end $t$;
