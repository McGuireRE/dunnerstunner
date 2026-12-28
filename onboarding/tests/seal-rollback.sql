-- Rollback test for migration 116 (Diary entries stay open until Tim seals them). Run with onboarding/tests/seal-rollback.js, which puts the whole
-- migration inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. The output is the exception message: a count of
-- checks passed, then a line in CAPITALS for each that failed (none is a pass). The agent is simulated with request.jwt.claims. Made-up names only
-- ("Rb Mary Sample", "12 Rb Seal Road"); nothing is emailed, texted or sent to an AI.
-- On live: send `set local statement_timeout = '20s';` first in the same call.
do $t$
declare n_ok int := 0; n int; b jsonb; bad text := ''; r jsonb; r2 jsonb; x text; fnn text; f0 jsonb; f1 jsonb; c0 text; p0 text; b0 text; t0 int; mig text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated', 'aal', 'aal2')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated","aal":"aal2"}';
  dot uuid; eve uuid; p3 uuid; p4 uuid; l2 uuid; c2 uuid; was jsonb; was2 jsonb; now2 jsonb; links0 jsonb; row0 jsonb; k2 uuid := gen_random_uuid();
  mary uuid; ned uuid; p1 uuid; p2 uuid; l1 uuid; e1 uuid; e2 uuid; e3 uuid; e4 uuid; e5 uuid; e6 uuid; c1 uuid; m1 uuid; a1 uuid; old1 uuid; v1 uuid := gen_random_uuid(); v2 uuid := gen_random_uuid(); k uuid := gen_random_uuid();
  nz date := (now() at time zone 'Pacific/Auckland')::date; yd text := to_char((now() at time zone 'Pacific/Auckland')::date - 1, 'YYYY-MM-DD'); d3 text := to_char((now() at time zone 'Pacific/Auckland')::date - 3, 'YYYY-MM-DD'); add jsonb; sig0 text; s1 text;
begin
  select count(*) || ':' || md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0 from public.signatures;
  select md5(coalesce(string_agg(to_jsonb(m)::text, ',' order by m.id), '')), count(*) into c0, t0 from public.crm_communications m;
  select md5(coalesce(string_agg(to_jsonb(m)::text, ',' order by m.id), '')) into p0 from public.properties m;
  select md5(coalesce(string_agg(m.id || public.diary_basis(m.id), ',' order by m.id), '')) into b0 from public.crm_communications m;
  select jsonb_object_agg(p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '')) into f0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  mig := $mig$
__MIGRATION__
  $mig$;

  -- 0. it stops, and says why, when a function it replaces isn't the one it was written from
  for fnn in select unnest(array['guard_diary_entry()', 'diary_basis(uuid)', 'diary_json(uuid,boolean)', 'agent_diary_list(jsonb)', 'agent_diary_account_approve(uuid)', 'diary_ai_inputs(uuid)']) loop
    x := ''; begin execute 'alter function public.' || fnn || ' cost 77'; execute mig; raise exception 'it ran'; exception when others then x := sqlerrm; end;
    CHECK(x like 'A function this migration replaces has changed%', 'stops when ' || fnn || ' has changed');
  end loop;
  -- and when the two it puts a line into have moved on, or the search isn't there yet
  foreach fnn in array array['search_rows()|from public.crm_communications m)|from public.crm_communications  m)', 'agent_area_report_sent(uuid,text,boolean)|greatest(r.sent_prev, (|greatest( r.sent_prev, ('] loop
    x := ''; begin execute replace(pg_get_functiondef(('public.' || split_part(fnn, '|', 1))::regprocedure), split_part(fnn, '|', 2), split_part(fnn, '|', 3)); execute mig; raise exception 'it ran'; exception when others then x := sqlerrm; end;
    CHECK(x like 'A function this migration changes has changed%', 'stops when ' || split_part(fnn, '|', 1) || ' has changed');
  end loop;
  x := ''; begin execute 'alter function public.search_rows() rename to search_rows_rb'; execute mig; raise exception 'it ran'; exception when others then x := sqlerrm; end; CHECK(x like 'The search (114) goes live before%', 'stops when the search isn''t there');
  execute mig;

  -- 1. nothing already there changed: every entry as it was, open, and its account still good
  CHECK(c0 = (select md5(coalesce(string_agg((to_jsonb(m) - 'sealed_at' - 'sealed_by' - 'edited_at' - 'edited_visit' - 'removed_at' - 'removed_by' - 'removed_kept')::text, ',' order by m.id), '')) from public.crm_communications m), 'every entry is as it was');
  CHECK(p0 = (select md5(coalesce(string_agg(to_jsonb(m)::text, ',' order by m.id), '')) from public.properties m), 'every property is as it was');
  CHECK((select count(*) from public.crm_communications where sealed_at is null and edited_at is null) = t0, 'every one is open');
  CHECK(b0 = (select md5(coalesce(string_agg(m.id || public.diary_basis(m.id), ',' order by m.id), '')) from public.crm_communications m), 'every print an account rests on is the same');
  select jsonb_object_agg(p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '')) into f1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  CHECK(f1 @> (f0 - '{guard_diary_entry(),"diary_basis(uuid)","diary_json(uuid,boolean)",agent_diary_list(jsonb),agent_diary_account_approve(uuid),diary_ai_inputs(uuid),search_rows(),"agent_area_report_sent(uuid,text,boolean)"}'::text[]), 'no other function changed');
  CHECK((select bool_and(right(f1->>z, -32) = right(f0->>z, -32) and f1->>z <> f0->>z) from unnest(array['guard_diary_entry()', 'diary_basis(uuid)', 'diary_json(uuid,boolean)', 'agent_diary_list(jsonb)', 'agent_diary_account_approve(uuid)', 'diary_ai_inputs(uuid)']) z), 'the six replaced keep who may call them');
  CHECK((select count(*) from jsonb_object_keys(f1)) = (select count(*) from jsonb_object_keys(f0)) + 14, 'fourteen new functions');

  -- 2. who may do what
  for fnn in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('diary_seen', 'diary_boxes', 'diary_open_count', 'agent_diary_edit', 'agent_diary_seal', 'agent_diary_seal_offers', 'agent_diary_seal_later', 'diary_under', 'diary_last_touch', 'diary_not_removed', 'diary_link_back', 'diary_touches', 'agent_diary_delete', 'agent_diary_put_back') loop
    CHECK(not has_function_privilege('anon', fnn, 'execute') and not has_function_privilege('service_role', fnn, 'execute'), fnn || ' closed to a visitor and the service role');
    CHECK(has_function_privilege('authenticated', fnn, 'execute') = (fnn like 'agent\_%'), fnn || ' for the right role');
  end loop;
  for x in select unnest(array['crm_communications', 'diary_earlier']) loop
    CHECK(not has_table_privilege('anon', 'public.' || x, 'select, insert, update, delete, truncate') and not has_table_privilege('authenticated', 'public.' || x, 'insert, update, delete, truncate') and not has_table_privilege('service_role', 'public.' || x, 'insert, update, delete, truncate'), x || ' is written only by the functions');
  end loop;
  CHECK((select relrowsecurity from pg_class where oid = 'public.diary_earlier'::regclass), 'row level security on the earlier wordings');

  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Mary Sample', 'Rb Mary Sample') returning id into mary;
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Ned Sample', 'Rb Ned Sample') returning id into ned;
  insert into public.properties (address) values ('12 Rb Seal Road') returning id into p1;
  insert into public.properties (address) values ('14 Rb Seal Road') returning id into p2;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '12 Rb Seal Road', p1, mary) returning id into l1;

  perform set_config('request.jwt.claims', stranger, true);
  REFUSED(public.agent_diary_edit(k, '{"words":"x"}', '{"words":""}', v1), 'Agent only', 'a stranger edits');
  REFUSED(public.agent_diary_seal('[]'), 'Agent only', 'a stranger seals');
  REFUSED(public.agent_diary_seal_offers(), 'Agent only', 'a stranger is offered');
  REFUSED(public.agent_diary_seal_later(p1), 'Agent only', 'a stranger says not now');
  REFUSED(public.agent_diary_delete(k, 'x'), 'Agent only', 'a stranger deletes');
  REFUSED(public.agent_diary_put_back(k), 'Agent only', 'a stranger puts back');
  perform set_config('request.jwt.claims', agent, true);

  -- 3. saved is open: the words, how and when can change, and what was there is kept
  add := jsonb_build_object('client_key', k, 'channel', 'call', 'words', E'Mary said 600.\nShe is keen.', 'on', yd, 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'property', 'id', p1)));
  r := public.agent_diary_add(add); e1 := (r->>'id')::uuid;
  CHECK(r->>'sealed_at' is null and (r->>'editable')::boolean and (r->>'to_seal')::boolean and r->'earlier' = '[]'::jsonb and r->>'edited_at' is null, 'a new entry is open');
  s1 := r->>'seen';
  r := public.agent_diary_edit(e1, jsonb_build_object('words', E'Mary said 620.\nShe is keen.'), jsonb_build_object('words', E'Mary said 600.\nShe is keen.'), v1);
  CHECK((r->>'ok')::boolean and r->'now'->>'words' = E'Mary said 620.\nShe is keen.' and r->'entry'->>'words' = E'Mary said 620.\nShe is keen.', 'its words change');
  CHECK(jsonb_array_length(r->'entry'->'earlier') = 1 and r->'entry'->'earlier'->0->>'words' = E'Mary said 600.\nShe is keen.' and r->'entry'->'earlier'->0->>'channel' = 'call', 'the first wording is kept');
  CHECK(r->'entry'->>'edited_at' is not null and r->'entry'->>'recorded_at' = (public.agent_diary_get(e1))->>'recorded_at' and r->'entry'->>'seen' <> s1, 'it says it was changed, and when it was recorded stays');
  r := public.agent_diary_edit(e1, '{"words":"Mary said 630."}', jsonb_build_object('words', E'Mary said 620.\nShe is keen.'), v1);
  CHECK(jsonb_array_length(r->'entry'->'earlier') = 1 and r->'entry'->'earlier'->0->>'words' like 'Mary said 600%', 'saving as he types in one visit keeps one earlier wording');
  r := public.agent_diary_edit(e1, '{"words":"Mary said 640."}', '{"words":"Mary said 630."}', v2);
  CHECK(jsonb_array_length(r->'entry'->'earlier') = 2 and r->'entry'->'earlier'->0->>'words' = 'Mary said 630.' and r->'entry'->'earlier'->1->>'words' like 'Mary said 600%', 'the next visit keeps the next');
  r := public.agent_diary_edit(e1, '{"words":"Mary said 640."}', '{"words":"Mary said 640."}', gen_random_uuid());
  CHECK((r->>'ok')::boolean and jsonb_array_length(r->'entry'->'earlier') = 2, 'the same words again keep nothing');
  -- two devices taking turns: every wording one takes over from the other is kept, and none can be written over behind the functions
  r := public.agent_diary_edit(e1, '{"words":"Mary said 641."}', '{"words":"Mary said 640."}', v1); r := public.agent_diary_edit(e1, '{"words":"Mary said 642."}', '{"words":"Mary said 641."}', v2);
  r := public.agent_diary_edit(e1, '{"words":"Mary said 643."}', '{"words":"Mary said 642."}', v1);
  REFUSED_SQL(format('update public.crm_communications set summary = ''x'', edited_at = now(), edited_visit = %L where id = %L', v2, e1), 'cannot be changed', 'the owner, a visit whose kept wording isn''t the one there now');
  r := public.agent_diary_edit(e1, '{"words":"Mary said 640."}', '{"words":"Mary said 643."}', v2);
  CHECK((select array_agg(z->>'words' order by o) from jsonb_array_elements(r->'entry'->'earlier') with ordinality q(z, o))[1:4] = array['Mary said 643.', 'Mary said 642.', 'Mary said 641.', 'Mary said 640.'], 'phone and laptop in turn: every wording is kept');
  -- another device was there first
  r := public.agent_diary_edit(e1, '{"words":"From the laptop"}', '{"words":"Mary said 600."}', gen_random_uuid());
  CHECK(not (r->>'ok')::boolean and r->'stale' = '{"words":"Mary said 640."}' and (public.agent_diary_get(e1))->>'words' = 'Mary said 640.', 'words another device changed since are never written over');
  r := public.agent_diary_edit(e1, '{"words":"Mary said 640."}', '{"words":"Mary said 600."}', gen_random_uuid());
  CHECK((r->>'ok')::boolean, 'the same words from both are no clash');
  -- the phone sends the first save again: still the one entry, as it now stands
  r := public.agent_diary_add(add);
  CHECK((r->>'id')::uuid = e1 and (r->>'existing')::boolean and not (r->>'differs')::boolean and r->>'words' = 'Mary said 640.', 'a late resend of the first save changes nothing');
  REFUSED(public.agent_diary_edit(e1, '{}', '{}', v1), 'Nothing to save', 'no boxes');
  REFUSED(public.agent_diary_edit(e1, '{"summary":"x"}', '{"summary":""}', v1), 'Nothing to save', 'a box it doesn''t have');
  REFUSED(public.agent_diary_edit(e1, '{"words":{"a":1}}', '{"words":""}', v1), 'Nothing to save', 'words that are not words');
  REFUSED(public.agent_diary_edit(e1, '{"words":"x"}', '{}', v1), 'Say what was there before', 'not saying what was there');
  REFUSED(public.agent_diary_edit(e1, '{"words":"x"}', '{"words":""}', null), 'Nothing to save', 'no visit');
  REFUSED(public.agent_diary_edit(gen_random_uuid(), '{"words":"x"}', '{"words":""}', v1), 'Entry not found', 'an entry that isn''t there');
  REFUSED(public.agent_diary_edit(e1, jsonb_build_object('words', repeat('x', 20001)), '{"words":"Mary said 640."}', v1), 'That is too long', 'too long');

  -- 4. how and when
  CHECK((select last_contacted_at from public.crm_contacts where id = mary) = (select occurred_at from public.crm_communications where id = e1), 'last in touch is the call');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'sms', 'words', 'Rb earlier text', 'on', to_char(nz - 9, 'YYYY-MM-DD'), 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary)))); e2 := (r->>'id')::uuid;
  r := public.agent_diary_edit(e1, jsonb_build_object('day', d3, 'time', '15:40'), jsonb_build_object('day', yd, 'time', ''), v2);
  CHECK((r->>'ok')::boolean and r->'now'->>'day' = d3 and r->'now'->>'time' = '15:40' and not (r->'entry'->>'day_only')::boolean, 'the day and a time');
  CHECK((select (occurred_at at time zone 'Pacific/Auckland')::text from public.crm_communications where id = e1) = d3 || ' 15:40:00', 'kept as New Zealand''s day and clock');
  CHECK((select last_contacted_at from public.crm_contacts where id = mary) = (select occurred_at from public.crm_communications where id = e1), 'last in touch follows it back');
  r := public.agent_diary_edit(e1, '{"time":""}', '{"time":"15:40"}', v2);
  CHECK((r->'entry'->>'day_only')::boolean and r->'now'->>'time' = '' and r->'now'->>'day' = d3, 'no time noted again');
  r := public.agent_diary_edit(e1, '{"how":"note"}', '{"how":"call"}', v2);
  CHECK(r->'now'->>'how' = 'note' and r->'entry'->>'direction' = 'internal', 'a note to self');
  CHECK((select last_contacted_at from public.crm_contacts where id = mary) = (select occurred_at from public.crm_communications where id = e2), 'a note to self was never a contact: the text before it is');
  r := public.agent_diary_edit(e1, '{"how":"meeting"}', '{"how":"note"}', v2);
  CHECK(r->'entry'->>'direction' = 'out' and (select last_contacted_at from public.crm_contacts where id = mary) = (select occurred_at from public.crm_communications where id = e1), 'and back to a meeting, a contact again');
  update public.crm_contacts set last_contacted_at = now() where id = mary;
  r := public.agent_diary_edit(e1, jsonb_build_object('day', yd), jsonb_build_object('day', d3), v2);
  CHECK((select last_contacted_at from public.crm_contacts where id = mary) = now(), 'a later contact from elsewhere is left alone');
  REFUSED(public.agent_diary_edit(e1, jsonb_build_object('day', to_char(nz + 1, 'YYYY-MM-DD')), jsonb_build_object('day', yd), v2), 'in the future', 'a day to come');
  REFUSED(public.agent_diary_edit(e1, '{"day":"2026-02-30"}', jsonb_build_object('day', yd), v2), 'Check the date', 'a day that never was');
  REFUSED(public.agent_diary_edit(e1, '{"day":""}', jsonb_build_object('day', yd), v2), 'Check the date', 'no day');
  REFUSED(public.agent_diary_edit(e1, '{"time":"25:00"}', '{"time":""}', v2), 'Check the date', 'no such time');
  REFUSED(public.agent_diary_edit(e1, '{"day":"2026-09-27","time":"02:30"}', jsonb_build_object('day', yd, 'time', ''), v2), 'The clocks went forward', 'the hour that was skipped');
  -- never later than he wrote it down; and "last in touch" is never something someone told him
  update public.crm_contacts set last_contacted_at = null where id = ned;
  execute 'alter table public.crm_communications disable trigger crm_communications_recorded';   -- two made up as written down days ago
  insert into public.crm_communications (channel, direction, occurred_at, summary, source, created_at) values ('other', 'internal', now() - interval '6 days', 'Rb someone told me', 'met', now() - interval '6 days') returning id into e3;
  insert into public.crm_communications (channel, direction, occurred_at, summary, source, created_at) values ('call', 'out', now() - interval '5 days', 'Rb rang Ned', 'lead', now() - interval '5 days') returning id into e4;
  execute 'alter table public.crm_communications enable trigger crm_communications_recorded';
  insert into public.crm_communication_links (communication_id, contact_id) values (e3, ned), (e4, ned); update public.crm_contacts set last_contacted_at = now() - interval '5 days' where id = ned;
  x := to_char((now() - interval '5 days') at time zone 'Pacific/Auckland', 'YYYY-MM-DD'); s1 := to_char((now() - interval '5 days') at time zone 'Pacific/Auckland', 'HH24:MI');
  REFUSED(public.agent_diary_edit(e4, jsonb_build_object('day', to_char(x::date + 2, 'YYYY-MM-DD')), jsonb_build_object('day', x), v1), 'after you wrote this down', 'a day after it was written down');
  r := public.agent_diary_edit(e4, '{"time":""}', jsonb_build_object('time', s1), v1); CHECK((r->'entry'->>'happened_at')::timestamptz <= (r->'entry'->>'recorded_at')::timestamptz, 'no time noted is never later than that either');
  r := public.agent_diary_edit(e4, jsonb_build_object('day', to_char(x::date - 20, 'YYYY-MM-DD')), jsonb_build_object('day', x), v1);
  CHECK((select last_contacted_at from public.crm_contacts where id = ned) = (select occurred_at from public.crm_communications where id = e4), 'last in touch: the call, not what someone told him since');
  REFUSED(public.agent_diary_edit(e1, '{"how":"fax"}', '{"how":"meeting"}', v2), 'Choose how', 'a way that isn''t one');
  r := public.agent_diary_edit(e1, '{"words":""}', '{"words":"Mary said 640."}', v2); CHECK(r->'now'->>'words' = '', 'a meeting needs no words');
  REFUSED(public.agent_diary_edit(e1, '{"how":"note"}', '{"how":"meeting"}', v2), 'Write a few words first', 'a note to self does');
  r := public.agent_diary_edit(e1, '{"words":"Mary said 650."}', '{"words":""}', v2);

  -- 5. the account rests on what it was written from
  a1 := public.diary_account_save(e1, (public.agent_diary_get(e1))->>'basis', 0, 'Rb account.', '[]', '[]', 'rb');
  r := public.agent_diary_account_approve(a1); CHECK(r->>'approved_at' is not null and not (r->>'approved_stale')::boolean, 'approved');
  r := public.agent_diary_edit(e1, '{"words":"Mary said 655."}', '{"words":"Mary said 650."}', gen_random_uuid()); CHECK((r->'entry'->>'approved_stale')::boolean, 'an approved account says the words changed since');
  r := public.agent_diary_account_edit(e1, a1, 'Rb account two.', r->'entry'->>'basis'); a1 := (r->'versions'->0->>'id')::uuid;
  r := public.agent_diary_edit(e1, '{"how":"call"}', '{"how":"meeting"}', gen_random_uuid());
  REFUSED(public.agent_diary_account_approve(a1), 'or changed it, since the account was written', 'approving it after how it happened changed');
  r := public.agent_diary_account_edit(e1, a1, 'Rb account two.', r->'entry'->>'basis'); r := public.agent_diary_account_approve((r->'versions'->0->>'id')::uuid); CHECK(not (r->>'approved_stale')::boolean, 'it still stands, and is approved');

  s1 := (public.agent_diary_get(e1))->>'words'; perform public.agent_diary_edit(e1, jsonb_build_object('words', s1 || 'x', 'time', '08:00'), jsonb_build_object('words', s1, 'time', ''), v1);
  CHECK(((public.agent_diary_get(e1))->>'approved_stale')::boolean, 'changed: the approved account says so');
  r := public.agent_diary_edit(e1, jsonb_build_object('words', s1, 'time', ''), jsonb_build_object('words', s1 || 'x', 'time', '08:00'), v1); CHECK(not (r->'entry'->>'approved_stale')::boolean, 'put back as it was: the approved account stands');

  -- one visit, with an account approved part way through it: the words it was approved on are kept, once
  s1 := (public.agent_diary_get(e1))->>'words'; r := public.agent_diary_edit(e1, '{"words":"Rb B"}', jsonb_build_object('words', s1), v1); n := jsonb_array_length(r->'entry'->'earlier');
  r := public.agent_diary_account_edit(e1, (r->'entry'->'versions'->0->>'id')::uuid, 'Rb account three.', r->'entry'->>'basis'); r := public.agent_diary_account_approve((r->'versions'->0->>'id')::uuid);
  r := public.agent_diary_edit(e1, '{"words":"Rb C"}', '{"words":"Rb B"}', v1); r := public.agent_diary_edit(e1, '{"words":"Rb CD"}', '{"words":"Rb C"}', v1);
  CHECK(jsonb_array_length(r->'entry'->'earlier') = n + 1 and r->'entry'->'earlier'->0->>'words' = 'Rb B' and (r->'entry'->>'approved_stale')::boolean, 'the words an account was approved on are kept, in the same visit too');
  r := public.agent_diary_edit(e1, jsonb_build_object('words', s1), '{"words":"Rb CD"}', v1);
  -- a clock time: changed and put back, to the very second; and an incoming call, a note to self for a moment, comes back as it was
  insert into public.crm_communications (channel, direction, occurred_at, summary, source) values ('call', 'in', date_trunc('minute', now() - interval '26 hours') + interval '25.8487 seconds', 'Rb they rang', 'lead') returning id into e5;
  r := public.agent_diary_get(e5); s1 := r->>'basis'; x := r->>'happened_at'; b := public.diary_boxes((select m from public.crm_communications m where m.id = e5));
  r := public.agent_diary_edit(e5, jsonb_build_object('day', d3, 'how', 'note'), jsonb_build_object('day', b->>'day', 'how', 'call'), v1); CHECK(r->'entry'->>'direction' = 'internal' and r->'entry'->>'basis' <> s1, 'an incoming call, made a note on another day');
  r := public.agent_diary_edit(e5, jsonb_build_object('day', b->>'day', 'how', 'call'), jsonb_build_object('day', d3, 'how', 'note'), v1);
  CHECK(r->'entry'->>'direction' = 'in' and (r->'entry'->>'happened_at')::timestamptz = x::timestamptz and r->'entry'->>'basis' = s1, 'put back: incoming, to the second, and the same print');
  -- something someone told him, moved: "last in touch" isn't touched
  update public.crm_contacts set last_contacted_at = (select occurred_at from public.crm_communications where id = e3) where id = ned;
  x := (select last_contacted_at::text from public.crm_contacts where id = ned);
  r := public.agent_diary_edit(e3, jsonb_build_object('day', to_char(nz - 12, 'YYYY-MM-DD')), jsonb_build_object('day', (public.diary_boxes((select m from public.crm_communications m where m.id = e3)))->>'day'), v1);
  CHECK((r->>'ok')::boolean and (select last_contacted_at::text from public.crm_contacts where id = ned) = x, 'a line that was never a contact doesn''t move it');
  update public.crm_contacts set last_contacted_at = (select occurred_at from public.crm_communications where id = e4) where id = ned;

  -- 6. a correction is open too, and is sealed with its entry
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb it was 660', 'corrects', e1)); c1 := (r->>'id')::uuid;
  r := public.agent_diary_get(e1); CHECK((r->'corrections'->0->>'editable')::boolean and r->'corrections'->0->>'sealed_at' is null and (r->>'approved_stale')::boolean, 'a correction is open');
  s1 := r->>'basis'; r := public.agent_diary_edit(c1, '{"words":"Rb it was 665"}', '{"words":"Rb it was 660"}', gen_random_uuid());
  CHECK((r->>'ok')::boolean and (public.agent_diary_get(e1))->'corrections'->0->>'words' = 'Rb it was 665' and (public.agent_diary_get(e1))->>'basis' <> s1, 'its words change, and the account knows');
  REFUSED(public.agent_diary_edit(c1, '{"how":"call"}', '{"how":"note"}', v1), 'Only the words', 'a correction is never a call');

  -- 7. sealing: only what he saw, once, and for good
  r := public.agent_diary_get(e1); s1 := r->>'seen';
  perform public.agent_diary_edit(c1, '{"words":"Rb it was 670"}', '{"words":"Rb it was 665"}', gen_random_uuid());
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1, 'seen', s1)));
  CHECK((r2->>'sealed')::int = 0 and r2->'changed' = jsonb_build_array(e1) and (public.agent_diary_get(e1))->>'sealed_at' is null, 'changed since he saw it: not sealed');
  REFUSED(public.agent_diary_seal('[]'), 'Choose what to seal', 'nothing chosen');
  REFUSED(public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1))), 'Choose what to seal', 'not saying what he saw');
  REFUSED(public.agent_diary_seal('{"id":"x"}'), 'Choose what to seal', 'not a list');
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1, 'seen', (public.agent_diary_get(e1))->>'seen'), jsonb_build_object('id', e1, 'seen', (public.agent_diary_get(e1))->>'seen'), jsonb_build_object('id', gen_random_uuid(), 'seen', s1)));
  CHECK((r2->>'sealed')::int = 1 and r2->'changed' = '[]', 'one sealed');
  r := public.agent_diary_get(e1);
  CHECK(r->>'sealed_at' is not null and not (r->>'editable')::boolean and not (r->>'to_seal')::boolean and r->'corrections'->0->>'sealed_at' is not null, 'with the correction under it');
  CHECK((select sealed_by = (agent::json->>'email') from public.crm_communications where id = e1) and (select sealed_at is null from public.crm_communications where id = e2), 'by him, and nothing else');
  REFUSED(public.agent_diary_edit(e1, '{"words":"x"}', '{"words":"Mary said 655."}', gen_random_uuid()), 'This entry is sealed', 'changing a sealed entry');
  REFUSED(public.agent_diary_edit(c1, '{"words":"x"}', '{"words":"Rb it was 670"}', gen_random_uuid()), 'This entry is sealed', 'changing a sealed correction');
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1, 'seen', r->>'seen'))); CHECK((r2->>'sealed')::int = 0 and r2->'changed' = '[]', 'sealing it again does nothing');
  CHECK(jsonb_array_length(r->'earlier') >= 3, 'its earlier wordings are still there');
  r := public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', mary), jsonb_build_object('kind', 'property', 'id', p1), jsonb_build_object('kind', 'person', 'id', ned))); CHECK(jsonb_array_length(r->'tags') = 3 and r->>'sealed_at' is not null, 'its tags can still be put right');
  r := public.agent_diary_answer(e1, gen_random_uuid(), '[{"question":"Who else?","answer":"Ned"}]'); CHECK(jsonb_array_length(r->'answers') = 1, 'and a question answered');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb and one more thing', 'corrects', e1)); r := public.agent_diary_get(e1);
  CHECK((r->>'to_seal')::boolean and not (r->>'editable')::boolean and jsonb_array_length(r->'corrections') = 2 and (select count(*) from jsonb_array_elements(r->'corrections') z where (z->>'editable')::boolean) = 1, 'a correction added to a sealed entry is open');
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1, 'seen', r->>'seen'))); CHECK((r2->>'sealed')::int = 1 and not ((public.agent_diary_get(e1))->>'to_seal')::boolean, 'until he seals that too');

  -- 8. the table itself holds it, whoever writes: the owner, past every function
  REFUSED_SQL(format('update public.crm_communications set summary = ''x'' where id = %L', e1), 'cannot be changed', 'the owner, a sealed entry''s words');
  REFUSED_SQL(format('update public.crm_communications set sealed_at = null, sealed_by = null where id = %L', e1), 'cannot be changed', 'the owner, unsealing');
  REFUSED_SQL(format('update public.crm_communications set sealed_at = now() + interval ''1 day'' where id = %L', e1), 'cannot be changed', 'the owner, another date on the seal');
  REFUSED_SQL(format('delete from public.crm_communications where id = %L', e1), 'cannot be changed', 'the owner, deleting a sealed entry');
  REFUSED_SQL(format('delete from public.crm_communications where id = %L', e2), 'cannot be changed', 'the owner, deleting an open entry');
  REFUSED_SQL(format('update public.crm_communications set summary = ''x'' where id = %L', e2), 'cannot be changed', 'the owner, an open entry with nothing kept');
  REFUSED_SQL(format('update public.crm_communications set summary = ''x'', edited_at = now(), edited_visit = gen_random_uuid() where id = %L', e2), 'cannot be changed', 'the owner, a visit nothing was kept for');
  REFUSED_SQL(format('update public.crm_communications set created_at = now() - interval ''1 day'', edited_at = now() where id = %L', e2), 'cannot be changed', 'the owner, when it was recorded');
  REFUSED_SQL(format('update public.crm_communications set sealed_at = now(), sealed_by = ''x'', summary = ''x'' where id = %L', e2), 'cannot be changed', 'the owner, new words as it is sealed');
  REFUSED_SQL(format('update public.crm_communications set sealed_at = now() where id = %L', e2), 'crm_communications_sealed_check', 'the owner, sealed by nobody');
  REFUSED_SQL('update public.diary_earlier set words = ''x'' where true', 'cannot be changed', 'the owner, an earlier wording');
  REFUSED_SQL('delete from public.diary_earlier where true', 'cannot be changed', 'the owner, deleting an earlier wording');
  REFUSED_SQL('truncate public.diary_earlier', 'cannot be changed', 'the owner, emptying them');
  CHECK((select count(*) from pg_trigger where tgrelid = 'public.crm_communications'::regclass and not tgisinternal and tgenabled = 'O' and tgname in ('crm_communications_immutable', 'crm_communications_no_truncate', 'crm_communications_recorded')) = 3, 'the table''s guards are on');
  execute 'set local role authenticated';
  REFUSED_SQL(format('update public.crm_communications set sealed_at = now(), sealed_by = ''x'' where id = %L', e2), 'permission denied', 'the signed-in page, past the functions');
  REFUSED_SQL('insert into public.diary_earlier (communication_id, visit, by, words, channel, occurred_at, day_only) select id, gen_random_uuid(), ''x'', ''x'', ''call'', now(), false from public.crm_communications limit 1', 'permission denied', 'the signed-in page, an earlier wording of its own');
  CHECK((select count(*) from public.diary_earlier) > 0, 'he can read them');
  perform set_config('request.jwt.claims', stranger, true); CHECK((select count(*) from public.diary_earlier) = 0, 'nobody else can'); perform set_config('request.jwt.claims', agent, true);
  execute 'reset role';

  -- 9. a meeting with chips, and a line the portal filed
  insert into public.crm_communications (channel, direction, occurred_at, summary, source, met) values ('door_knock', 'out', now() - interval '2 days', 'Rb met at the gate', 'met', '{"how":"Door knock"}') returning id into m1;
  r := public.agent_diary_edit(m1, '{"words":"Rb met at the back gate"}', '{"words":"Rb met at the gate"}', gen_random_uuid()); CHECK((r->>'ok')::boolean and r->'entry'->'met'->>'how' = 'Door knock', 'a meeting''s words');
  REFUSED(public.agent_diary_edit(m1, jsonb_build_object('day', d3), jsonb_build_object('day', yd), gen_random_uuid()), 'Only the words', 'not its day, which ownership is read from');
  update public.crm_communications set met_said = '{"a":1}' where id = m1; update public.crm_communications set met_tidied_at = now() where id = m1;
  CHECK((select met_tidied_at is not null from public.crm_communications where id = m1), 'its two notes are kept as before');
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', m1, 'seen', (public.agent_diary_get(m1))->>'seen'))); update public.crm_communications set met_tidied_at = null where id = m1; CHECK((r2->>'sealed')::int = 1, 'and can be tidied once sealed');
  REFUSED_SQL(format('update public.crm_communications set met_said = ''{"b":1}'' where id = %L', m1), 'cannot be changed', 'the owner, what its save told him');
  insert into public.crm_communications (channel, direction, occurred_at, summary, source) values ('email', 'out', now(), 'Sent an area report: Rb', 'area_report') returning id into e6;
  REFUSED(public.agent_diary_edit(e6, '{"words":"x"}', '{"words":"Sent an area report: Rb"}', gen_random_uuid()), 'The portal filed this line', 'rewording a line the portal filed');
  CHECK(not ((public.agent_diary_get(e6))->>'editable')::boolean and ((public.agent_diary_get(e6))->>'to_seal')::boolean, 'it can be sealed all the same');

  -- 10. the offer, once a property has sold. It never seals
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb about the lead', 'tags', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', l1)))); e3 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb about both', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p1), jsonb_build_object('kind', 'property', 'id', p2)))); e4 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb about the other', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p2)))); e5 := (r->>'id')::uuid;
  CHECK((select jsonb_agg(z->>'address') from jsonb_array_elements((public.agent_diary_get(e4))->'homes') z) = '["12 Rb Seal Road", "14 Rb Seal Road"]' and (select jsonb_agg(z->>'id') from jsonb_array_elements((public.agent_diary_get(e3))->'homes') z) = jsonb_build_array(p1), 'the homes it is about: a lead''s home counts');
  CHECK(public.agent_diary_seal_offers(p1) = '[]', 'nothing is offered before it sells');
  REFUSED(public.agent_diary_seal_later(p1), 'isn''t sold', 'not now, before it sells');
  update public.properties set stage = 'under_offer', stage_at = now() - interval '3 hours' where id = p1; CHECK(public.agent_diary_seal_offers(p1) = '[]', 'nor under offer');
  update public.properties set stage = 'sold', stage_at = now() - interval '2 hours' where id = p1; r := public.agent_diary_seal_offers(p1);
  CHECK(jsonb_array_length(r) = 1 and (r->0->>'open')::int = 2 and r->0->>'stage' = 'sold' and not (r->0->>'later')::boolean and r->0->>'address' = '12 Rb Seal Road', 'offered once it is unconditional: the lead''s entry and the shared one');
  CHECK(public.agent_diary_seal_offers() @> jsonb_build_array(jsonb_build_object('id', p1)) and not public.agent_diary_seal_offers() @> jsonb_build_array(jsonb_build_object('id', p2)), 'on Home too, and only that home');
  CHECK((select count(*) from public.crm_communications where id in (e3, e4, e5) and sealed_at is null) = 3, 'and nothing was sealed by it');
  r := public.agent_diary_list(jsonb_build_object('property', p1, 'filter', 'open')); CHECK(jsonb_array_length(r->'entries') = 2, 'the list of open ones');
  CHECK(jsonb_array_length((public.agent_diary_list(jsonb_build_object('property', p1)))->'entries') = 5, 'the whole list still has the sealed ones and the corrections');
  r := public.agent_diary_seal_later(p1); r := public.agent_diary_seal_later(p1); CHECK(not r @> jsonb_build_array(jsonb_build_object('id', p1)), 'not now');
  CHECK((select count(*) from public.property_events where property_id = p1 and kind = 'diary_seal_later') = 1, 'said once is kept once');
  r := public.agent_diary_seal_offers(p1); CHECK((r->0->>'later')::boolean and (r->0->>'open')::int = 2, 'its own page still has it');
  update public.properties set stage = 'settled', stage_at = clock_timestamp() where id = p1; CHECK(public.agent_diary_seal_offers() @> jsonb_build_array(jsonb_build_object('id', p1)), 'asked once more at settlement');
  r2 := public.agent_diary_seal((select jsonb_agg(jsonb_build_object('id', z->>'id', 'seen', z->>'seen')) from jsonb_array_elements((public.agent_diary_list(jsonb_build_object('property', p1, 'filter', 'open')))->'entries') z));
  CHECK((r2->>'sealed')::int = 2 and public.agent_diary_seal_offers(p1) = '[]' and (select sealed_at is null from public.crm_communications where id = e5), 'sealed together, and it isn''t offered again');
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb after settlement', 'tags', jsonb_build_array(jsonb_build_object('kind', 'property', 'id', p1)))); CHECK((public.agent_diary_seal_offers(p1)->0->>'open')::int = 1, 'one written after is offered on its own');

  -- 11. everything that already worked: a touch from the lead page, an entry of Claude's he keeps, a home that took over
  r := public.agent_lead_touch(l1, '{"channel":"call","summary":"Rb a touch"}'); CHECK(r->>'sealed_at' is null and r->>'summary' = 'Rb a touch', 'a touch is an open entry');
  CHECK((public.agent_diary_edit((r->>'id')::uuid, '{"words":"Rb a touch, put right"}', '{"words":"Rb a touch"}', gen_random_uuid())->>'ok')::boolean, 'and can be put right');
  delete from public.crm_communication_links where contact_id = ned; update public.crm_communication_links set contact_id = ned where contact_id = mary; CHECK((public.agent_diary_get(e1))->>'sealed_at' is not null and (public.agent_diary_get(e1))->'tags' @> jsonb_build_array(jsonb_build_object('id', ned)), 'a person joined to another: the sealed entry follows, still sealed');
  -- 12. deleting an open entry: as if it had never been written, everywhere; and put back, exactly as it was
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Dot Sample', 'Rb Dot Sample') returning id into dot;
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Eve Sample', 'Rb Eve Sample') returning id into eve;
  insert into public.properties (address) values ('16 Rb Seal Road') returning id into p3;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '16 Rb Seal Road', p3, dot) returning id into l2;
  r := public.agent_lead_touch(l2, '{"channel":"letter","summary":"Rb wrote to her","at":"2026-11-02"}'); e2 := (r->>'id')::uuid; x := (select last_contacted_at::text from public.crm_contacts where id = dot);
  was := jsonb_build_array(public.agent_lead_get(l2), public.agent_person_get(dot) , public.agent_pipeline(), public.agent_people(), public.agent_home_ties(p3), public.agent_diary_list('{}'), (select count(*) from public.search_rows()), public.diary_open_count(p3));
  r := public.agent_lead_touch(l2, '{"channel":"call"}'); e1 := (r->>'id')::uuid; update public.crm_contacts set updated_at = updated_at where id = dot;
  now2 := jsonb_build_array(public.agent_lead_get(l2), public.agent_person_get(dot), public.agent_pipeline(), public.agent_people(), public.agent_home_ties(p3), public.agent_diary_list('{}'), (select count(*) from public.search_rows()), public.diary_open_count(p3));
  CHECK((select last_contacted_at from public.crm_contacts where id = dot) = (select occurred_at from public.crm_communications where id = e1) and now2->0 <> was->0 and now2->1 <> was->1 and now2->5 <> was->5 and now2->6 <> was->6 and now2->7 <> was->7, 'a call tapped by mistake shows everywhere');
  links0 := (select jsonb_agg(to_jsonb(z) order by z.id) from public.crm_communication_links z where z.communication_id = e1); row0 := (select to_jsonb(z) from public.crm_communications z where z.id = e1);
  r := public.agent_diary_get(e1); CHECK((r->>'deletable')::boolean and r->>'deleted_at' is null, 'an open entry can be deleted');
  r2 := public.agent_diary_delete(e1, md5('x')); CHECK(not (r2->>'deleted')::boolean and (r2->>'changed')::boolean and (select removed_at is null from public.crm_communications where id = e1), 'changed since he saw it: not deleted');
  r2 := public.agent_diary_delete(e1, null); CHECK((r2->>'changed')::boolean, 'nor when it doesn''t say what he saw');
  r2 := public.agent_diary_delete(e1, r->>'seen'); CHECK((r2->>'deleted')::boolean and r2->'entry'->>'deleted_at' is not null and not (r2->'entry'->>'editable')::boolean and not (r2->'entry'->>'deletable')::boolean and not (r2->'entry'->>'to_seal')::boolean and r2->'entry'->'tags' = r->'tags', 'deleted, and its own page still says who and where');
  CHECK((select last_contacted_at::text from public.crm_contacts where id = dot) = x, 'last in touch is the letter again');
  was2 := jsonb_build_array(public.agent_lead_get(l2), public.agent_person_get(dot), public.agent_pipeline(), public.agent_people(), public.agent_home_ties(p3), public.agent_diary_list('{}'), (select count(*) from public.search_rows()), public.diary_open_count(p3));
  for n in 0 .. 7 loop
    CHECK((case when n = 5 then (was2->n) - 'deleted' = (was->n) - 'deleted' else regexp_replace((was2->n)::text, '"updated_at": "[^"]*"', '', 'g') = regexp_replace((was->n)::text, '"updated_at": "[^"]*"', '', 'g') end), 'as if it was never tapped: ' || (array['the lead', 'the person', 'the pipeline', 'People', 'the home', 'the Diary', 'search', 'the open count'])[n + 1]);
  end loop;
  r := public.agent_diary_list('{"filter":"deleted"}'); CHECK((r->>'deleted')::int >= 1 and r->'entries' @> jsonb_build_array(jsonb_build_object('id', e1)) and not r->'entries' @> jsonb_build_array(jsonb_build_object('id', e2)), 'the list of deleted ones');
  CHECK((public.agent_diary_list('{"filter":"deleted","q":"Rb Dot"}'))->'entries' @> jsonb_build_array(jsonb_build_object('id', e1)) and not (public.agent_diary_list('{"q":"Rb Dot"}'))->'entries' @> jsonb_build_array(jsonb_build_object('id', e1)), 'found by name there, and nowhere else');
  -- nothing goes on it while it is deleted
  REFUSED(public.agent_diary_edit(e1, '{"words":"x"}', '{"words":""}', v1), 'has been deleted', 'changing a deleted entry');
  REFUSED(public.agent_diary_tags(e1, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', eve))), 'has been deleted', 'tagging one');
  REFUSED(public.agent_diary_answer(e1, gen_random_uuid(), '[{"question":"Who?","answer":"Eve"}]'), 'has been deleted', 'answering on one');
  REFUSED(public.agent_diary_personal(e1, gen_random_uuid(), 'x'), 'has been deleted', 'a private note on one');
  REFUSED(public.agent_diary_account_edit(e1, null, 'Rb x', md5('x')), 'has been deleted', 'an account of one');
  REFUSED(public.diary_ai_inputs(e1), 'has been deleted', 'the AI reading one');
  REFUSED(public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'x', 'corrects', e1)), 'has been deleted', 'correcting one');
  r := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', e1, 'seen', public.diary_seen(e1)))); CHECK((r->>'sealed')::int = 0 and r->'changed' = jsonb_build_array(e1), 'sealing one, from a page left open');
  REFUSED_SQL(format('update public.crm_communications set summary = ''x'' where id = %L', e1), 'cannot be changed', 'the owner, a deleted entry''s words');
  REFUSED_SQL(format('update public.crm_communications set removed_at = null, removed_by = null, removed_kept = null, summary = ''x'' where id = %L', e1), 'cannot be changed', 'the owner, putting it back with other words');
  REFUSED_SQL(format('update public.crm_communications set removed_kept = ''{}'' where id = %L', e1), 'cannot be changed', 'the owner, what is kept to go back on');
  REFUSED_SQL(format('update public.crm_communications set removed_at = null, removed_by = null, removed_kept = null, sealed_at = now(), sealed_by = ''x'' where id = %L', e1), 'cannot be changed', 'the owner, back and sealed at once');
  REFUSED_SQL(format('delete from public.crm_communications where id = %L', e1), 'cannot be changed', 'the owner, dropping the row');
  r2 := public.agent_diary_delete(e1, null); CHECK((r2->>'deleted')::boolean, 'the same tap twice is one');
  -- back
  r2 := public.agent_diary_put_back(e1); CHECK((r2->>'back')::boolean and r2->'entry'->>'deleted_at' is null, 'put back');
  CHECK(links0 = (select jsonb_agg(to_jsonb(z) order by z.id) from public.crm_communication_links z where z.communication_id = e1) and row0 = (select to_jsonb(z) from public.crm_communications z where z.id = e1), 'to the letter');
  was2 := jsonb_build_array(public.agent_lead_get(l2), public.agent_person_get(dot), public.agent_pipeline(), public.agent_people(), public.agent_home_ties(p3), public.agent_diary_list('{}'), (select count(*) from public.search_rows()), public.diary_open_count(p3));
  CHECK(regexp_replace(was2::text, '"updated_at": "[^"]*"', '', 'g') = regexp_replace(now2::text, '"updated_at": "[^"]*"', '', 'g'), 'and everything shows it as it did');
  r2 := public.agent_diary_put_back(e1); CHECK((r2->>'back')::boolean and (select count(*) from public.crm_communication_links where communication_id = e1) = jsonb_array_length(links0), 'twice is once');
  -- the phone sends its first save again after he deleted it: it stays deleted
  r := public.agent_diary_add(jsonb_build_object('client_key', k2, 'channel', 'call', 'words', 'Rb twice', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dot)))); r2 := public.agent_diary_delete((r->>'id')::uuid, r->>'seen');
  r2 := public.agent_diary_add(jsonb_build_object('client_key', k2, 'channel', 'call', 'words', 'Rb twice', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dot)))); CHECK(r2->>'id' = r->>'id' and r2->>'deleted_at' is not null and (r2->>'existing')::boolean, 'a late resend of one he deleted doesn''t bring it back');

  -- its corrections go and come back with it; one he deleted before stays deleted; the account knows
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb corr one', 'corrects', e2)); c1 := (r->>'id')::uuid;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'note', 'words', 'Rb corr two', 'corrects', e2)); c2 := (r->>'id')::uuid;
  r := public.agent_diary_get(e2); s1 := r->>'seen'; b := r->'corrections';
  r2 := public.agent_diary_delete(c1, (select z->>'seen' from jsonb_array_elements(b) z where z->>'id' = c1::text)); r := public.agent_diary_get(e2);
  CHECK((r2->>'deleted')::boolean and jsonb_array_length(r->'corrections') = 1 and r->>'seen' <> s1 and jsonb_array_length((public.diary_ai_inputs(e2))->'corrections') = 1, 'a correction deleted on its own');
  a1 := public.diary_account_save(e2, r->>'basis', 0, 'Rb account.', '[]', '[]', 'rb'); r := public.agent_diary_account_approve(a1);
  a1 := public.diary_account_save(e2, r->>'basis', 1, 'Rb account again.', '[]', '[]', 'rb'); n := (public.agent_diary_list('{}')->>'to_approve')::int;
  r2 := public.agent_diary_delete(e2, (public.agent_diary_get(e2))->>'seen'); CHECK((r2->>'deleted')::boolean and (select count(*) from public.crm_communications where id in (e2, c1, c2) and removed_at is not null) = 3 and jsonb_array_length(r2->'entry'->'corrections') = 1 and not exists (select 1 from public.crm_communication_links where communication_id in (e2, c1, c2)), 'an entry and the correction under it go together');
  CHECK((public.agent_diary_list('{}')->>'to_approve')::int = n - 1 and not (public.agent_diary_list('{"filter":"to_approve"}'))->'entries' @> jsonb_build_array(jsonb_build_object('id', e2)), 'its account isn''t waiting for him');
  REFUSED(public.agent_diary_account_approve(a1), 'has been deleted', 'approving the account of one');
  r := public.agent_diary_list('{"filter":"deleted"}'); CHECK(r->'entries' @> jsonb_build_array(jsonb_build_object('id', e2)) and not r->'entries' @> jsonb_build_array(jsonb_build_object('id', c2)), 'listed once, with its correction under it');
  REFUSED(public.agent_diary_put_back(c1), 'Put that back first', 'a correction whose entry is deleted');
  r2 := public.agent_diary_put_back(e2); CHECK(jsonb_array_length(r2->'entry'->'corrections') = 1 and (select removed_at is not null from public.crm_communications where id = c1) and (select removed_at is null from public.crm_communications where id = c2), 'back with the one that went with it, not the one he deleted before');
  CHECK((public.agent_diary_account_approve(a1))->>'approved_at' is not null, 'and its account stands');
  r2 := public.agent_diary_put_back(c1); r := public.agent_diary_get(e2); CHECK(r->>'seen' = s1 and (r->>'approved_stale')::boolean, 'that one back too, and the approved account says so');
  -- sealed: never
  r2 := public.agent_diary_seal(jsonb_build_array(jsonb_build_object('id', c1, 'seen', public.diary_seen(c1)))); r := public.agent_diary_get(e2);
  CHECK((r2->>'sealed')::int = 1 and not (r->>'deletable')::boolean, 'not one with a sealed correction'); REFUSED(public.agent_diary_delete(e2, r->>'seen'), 'A correction under this entry is sealed', 'deleting that');
  REFUSED(public.agent_diary_delete(c1, public.diary_seen(c1)), 'This entry is sealed', 'deleting a sealed correction');
  REFUSED_SQL(format('update public.crm_communications set removed_at = now(), removed_by = ''x'', removed_kept = ''{}'' where id = %L', c1), 'cannot be changed', 'the owner, deleting a sealed one');
  insert into public.crm_communications (channel, direction, occurred_at, summary, source) values ('email', 'out', now(), 'Rb sent a report', 'area_report') returning id into e3;
  r := public.agent_diary_get(e3); CHECK(not (r->>'deletable')::boolean, 'not a line the portal filed'); REFUSED(public.agent_diary_delete(e3, r->>'seen'), 'The portal filed this line', 'deleting that');
  REFUSED(public.agent_diary_delete(gen_random_uuid(), 'x'), 'Entry not found', 'one that isn''t there'); REFUSED(public.agent_diary_put_back(gen_random_uuid()), 'Entry not found', 'putting back one that isn''t there');

  -- its reminder: goes and comes back while it is still to do and as he wrote it; one done stays
  add := jsonb_build_object('channel', 'call', 'words', 'Rb with a step', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dot), jsonb_build_object('kind', 'lead', 'id', l2)), 'step', jsonb_build_object('title', 'Rb send the letter', 'due_on', to_char(nz + 3, 'YYYY-MM-DD')));
  r := public.agent_diary_add(add || jsonb_build_object('client_key', gen_random_uuid())); e4 := (r->>'id')::uuid; row0 := (select to_jsonb(t) from public.crm_tasks t where t.communication_id = e4);
  r2 := public.agent_diary_delete(e4, r->>'seen'); CHECK(row0->>'lead_id' = l2::text and not exists (select 1 from public.crm_tasks where communication_id = e4), 'its reminder goes with it');
  r2 := public.agent_diary_put_back(e4); CHECK((select to_jsonb(t) from public.crm_tasks t where t.communication_id = e4) = row0 and r2->'entry' = r - 'existing' - 'differs', 'and comes back, all of it');
  r2 := public.agent_diary_delete(e4, r->>'seen'); insert into public.crm_tasks (title, due_at, lead_id, source) values ('Rb another step', now(), l2, 'lead');
  r2 := public.agent_diary_put_back(e4); CHECK((select lead_id is null and contact_id = dot from public.crm_tasks where communication_id = e4), 'beside its entry, when the lead has another waiting by then');
  update public.crm_tasks set done_at = now() where communication_id = e4; r2 := public.agent_diary_delete(e4, r->>'seen'); CHECK((select done_at is not null from public.crm_tasks where communication_id = e4), 'one done stays done');

  -- what happened to its records while it was deleted: a person joined to another, a home gone for good
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'words', 'Rb both', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dot), jsonb_build_object('kind', 'person', 'id', eve), jsonb_build_object('kind', 'property', 'id', p2)))); e5 := (r->>'id')::uuid;
  insert into public.properties (address) values ('18 Rb Seal Road') returning id into p4; r := public.agent_diary_tags(e5, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', dot), jsonb_build_object('kind', 'person', 'id', eve), jsonb_build_object('kind', 'property', 'id', p4)));
  r2 := public.agent_diary_delete(e5, r->>'seen');
  update public.crm_contacts set archived_at = now(), custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', dot) where id = eve; delete from public.properties where id = p4;
  r2 := public.agent_diary_put_back(e5); CHECK((select count(*) from public.crm_communication_links where communication_id = e5 and contact_id = dot) = 1 and not exists (select 1 from public.crm_communication_links where communication_id = e5 and contact_id = eve), 'about the one the other was joined to, once');
  CHECK(r2->'entry'->'tags' @> '[{"kind":"property","id":null,"label":"18 Rb Seal Road","removed":true}]', 'and a home gone for good leaves its name');

  -- "last in touch" and an area report not sent after all: worked out from what stands, whatever was deleted, moved or put back in between
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Gus Sample', 'Rb Gus Sample') returning id into ned;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'letter', 'on', '2026-11-02', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned)))); s1 := (r->>'happened_at');
  for n in 1 .. 3 loop
    r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'on', d3, 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned)))); e4 := (r->>'id')::uuid;
    if n = 2 then r2 := public.agent_diary_delete(e4, r->>'seen'); end if;
    insert into public.area_reports (contact_id, kind, status, started_from, slug, token_hash) values (ned, 'buyer', 'ready', 'person', 'rb-test-' || n, md5('rb' || n) || md5('rc' || n)) returning id into a1; perform public.agent_area_report_sent(a1, 'text', true);
    CHECK((select last_contacted_at = (select sent_at from public.area_reports where id = a1) from public.crm_contacts where id = ned), 'a report sent is being in touch, ' || n);
    if n = 1 then r2 := public.agent_diary_delete(e4, r->>'seen'); elsif n = 2 then r2 := public.agent_diary_put_back(e4); else r2 := public.agent_diary_edit(e4, jsonb_build_object('day', '2026-11-20'), jsonb_build_object('day', d3), v1); end if;
    perform public.agent_area_report_sent(a1, null, false);
    CHECK((select last_contacted_at from public.crm_contacts where id = ned) = case n when 1 then s1::timestamptz else (select occurred_at from public.crm_communications where id = e4) end, 'not sent after all: ' || (array['the letter, not the call he deleted', 'the call he put back', 'the call where he moved it to'])[n]);
    if n = 2 then r2 := public.agent_diary_delete(e4, (public.agent_diary_get(e4))->>'seen'); end if;
  end loop;
  CHECK((select proacl::text from pg_proc where oid = 'public.agent_area_report_sent(uuid,text,boolean)'::regprocedure) is not distinct from nullif(substr(f0->>'agent_area_report_sent(uuid,text,boolean)', 33), '') and (select proacl::text from pg_proc where oid = 'public.search_rows()'::regprocedure) is not distinct from nullif(substr(f0->>'search_rows()', 33), ''), 'the two with a line put in keep who may call them');
  -- tapped on the wrong person, the tag put right, then deleted: neither keeps it
  insert into public.crm_contacts (kind, display_name, legal_name) values ('person', 'Rb Hal Sample', 'Rb Hal Sample') returning id into eve;
  r := public.agent_diary_add(jsonb_build_object('client_key', gen_random_uuid(), 'channel', 'call', 'tags', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', eve)))); r := public.agent_diary_tags((r->>'id')::uuid, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ned)));
  r2 := public.agent_diary_delete((r->>'id')::uuid, r->>'seen'); CHECK((r2->>'deleted')::boolean and (select last_contacted_at is null from public.crm_contacts where id = eve), 'the wrong person isn''t left with the date of it');

  -- a meeting saved with Contact chips: only the entry goes, and its one row comes back whole
  r := public.agent_met_save(jsonb_build_object('client_key', 'rbdelmeeting1', 'how', 'Door knock', 'who', 'Neighbour', 'name', 'Rb Flo Sample', 'address', '20 Rb Seal Road', 'owns', true)); e3 := (r->>'id')::uuid; mary := (r->>'contact_id')::uuid; x := public.met_owned_at(mary, (r->>'property_id')::uuid)::text;
  links0 := (select jsonb_agg(to_jsonb(z) order by z.id) from public.crm_communication_links z where z.communication_id = e3);
  r2 := public.agent_diary_delete(e3, (public.agent_diary_get(e3))->>'seen'); CHECK((r2->>'deleted')::boolean and (select last_contacted_at is null and archived_at is null from public.crm_contacts where id = mary) and exists (select 1 from public.crm_property_links where contact_id = mary and role = 'owner' and is_current), 'a meeting: the person and their home stay');
  r2 := public.agent_diary_put_back(e3); CHECK(links0 = (select jsonb_agg(to_jsonb(z) order by z.id) from public.crm_communication_links z where z.communication_id = e3) and public.met_owned_at(mary, (r->>'property_id')::uuid)::text = x, 'and back on its one row, with when they said they own it');

  CHECK(sig0 = (select count(*) || ':' || md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) from public.signatures), 'no signature touched');
  raise exception 'ROLLBACK % passed%', n_ok, case when bad = '' then '' else ', FAILED:' || bad end;
end $t$;
