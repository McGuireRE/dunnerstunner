-- Rollback test for migration 075 (the timeline, second pass: Preparation, Show the campaign, Remove several, "Offer fell over"). Run with
-- onboarding/tests/timeline2-rollback.js, which puts the whole migration inside the block (so one statement applies it, runs the checks
-- and then raises, which undoes it all) and expands the two shorthands: CHECK (condition, label) and REFUSED (statement, words, label).
-- Nothing is kept: no column, function, trigger or row. Lower case reads as expected; a line in CAPITALS means a value was wrong or
-- something that should have been refused was allowed; the first line counts them.
-- Needs 073 applied for real (on live it is; on the local stand-in: tests/timeline2-standin.sql says how).
-- Written to run as the practice run on LIVE too (once Tim says "ready", by the thread, never the builder; it reads
-- tests/timeline2-practice.sql). It only reads what is already there (counts and fingerprints) and writes invented rows of its own inside
-- the block (addresses "RB n Rbprep Street, Rbvale", emails at example.com), all undone by the final raise. The one change to rows already
-- there is the migration's own (the stage 4 correction and the two templates), undone too. Nothing is emailed. It prints counts and true
-- or false only: never a name, address or email from a real row.
-- One transaction has one now(), so what must come "after" an offer fell over is written a minute ahead of it.
do $t$
declare out text := ''; bad int := 0; j jsonb; j2 jsonb; n int; n2 int; x text; y text; ok boolean; i int; k int;
  today date := (now() at time zone 'Pacific/Auckland')::date; addr text := 'Rbprep Street, Rbvale';
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  owner_c text := '{"email":"rb-prep-owner@example.com","sub":"44444444-4444-4444-4444-444444444411","role":"authenticated"}';
  stranger text := '{"email":"rb-prep-stranger@example.com","sub":"44444444-4444-4444-4444-444444444412","role":"authenticated"}';
  fns_before text; trg_before text; pol_before text; sig_before text; ags_before text; offers_before text; props_before text; pev_before int; steps_before text; acl_before text;
  same_before text; same_after text; seg_now text;
  changed text[] := array['timeline_signs', 'timeline_suggestion', 'timeline_segment_put', 'agent_timeline_move', 'timeline_json', 'agent_timeline_from_schedule', 'vendor_timeline_read'];
  made text[] := array['timeline_step_redated', 'timeline_seller_view', 'timeline_steps_off', 'agent_timeline_show', 'agent_timeline_steps_remove', 'agent_timeline_steps_restore', 'agent_timeline_offer_fell', 'agent_timeline_offer_fell_undo', 'timeline_state', 'timeline_fell_clean'];
  a1 uuid; a2 uuid; a3 uuid; a4 uuid; a5 uuid; a6 uuid; a7 uuid; ta1 uuid; ta2 uuid; ta3 uuid; ta4 uuid; ta5 uuid; ta6 uuid; ta7 uuid;
  p uuid; t uuid; p2 uuid; t2 uuid; ag uuid; s1 uuid; s2 uuid; s3 uuid; s4 uuid; s5 uuid; ids uuid[]; homes uuid[] := '{}'; snap jsonb; o1 uuid; o2 uuid; g1 text;
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  if to_regclass('public.property_timelines') is null then raise exception 'STOPPED: 073 is not applied here'; end if;
  if to_regprocedure('public.timeline_seller_view(public.property_timelines)') is not null then raise exception 'STOPPED: 075 is already applied here'; end if;
  if md5(pg_get_functiondef('public.agent_set_stage'::regproc)) is distinct from 'c72101951f4b9f8683a13a0e78cad184' then
    raise exception 'STOPPED: agent_set_stage is not the one read for 075, so nothing was run'; end if;
  perform set_config('request.jwt.claims', agent, true);

  -- helpers (temporary): an accepted offer written in the normal way with every guard and key live; the whole timeline as one value; the
  -- seller's answer as 073 gives it
  execute $h$create function pg_temp.rb_offer(p uuid, p_at timestamptz, p_settle text) returns uuid language plpgsql as $f$
  declare h64 text := repeat('a1', 32); o1 uuid; o2 uuid; o3 uuid; o4 uuid; o5 uuid; o6 uuid; o7 uuid; o8 uuid;
  begin
    perform set_config('offers.fn', 'on', true);
    insert into public.property_documents (property_id, kind, name, path) values (p, 'Other', 'Rb blank.pdf', 'rb-prep/' || gen_random_uuid() || '.pdf') returning id into o1;
    insert into public.offer_blanks (property_id, document_id, sha256, size_bytes, file_name, pages, sizes, edition_checked, created_by) values (p, o1, h64, 1, 'Rb blank.pdf', 1, '[]', true, 'rb') returning id into o2;
    insert into public.offer_blank_maps (blank_id, version, places, created_by) values (o2, 1, '[{"id":"chattels","page":1,"x":10,"y":10,"w":100,"h":40}]', 'rb') returning id into o3;
    insert into public.property_offers (property_id, source, status, created_at) values (p, 'manual', 'accepted', p_at) returning id into o4;
    insert into public.offer_drafts (offer_id, property_id, number, blank_id, blank_sha256, map_id, details, placed, needs, path, sha256, size_bytes, created_by) values (o4, p, 1, o2, h64, o3, '{}', '[]', '[]', 'rb-prep/' || o4 || '/draft.pdf', h64, 1, 'rb') returning id into o5;
    insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values (o4, p, o5, h64, 'in_person', '[]', '[]', h64, 'rb') returning id into o6;
    insert into public.offer_documents (offer_id, property_id, number, draft_id, draft_sha256) values (o4, p, 1, o5, h64) returning id into o7;
    insert into public.offer_rounds (offer_id, property_id, signing_id, number, draft_id, draft_sha256, places_sha256, path, sha256, size_bytes, execution, chain_last, locked_by) values (o4, p, o6, 1, o5, h64, h64, 'rb-prep/' || o4 || '/round.pdf', h64, 1, '{}', h64, 'rb') returning id into o8;
    insert into public.offer_agreements (offer_id, property_id, document_id, round_id, path, sha256, size_bytes, agreement_date, date_text, accepted_at, round_sha256, draw_version, terms, record, chain_last, confirmed_by)
      values (o4, p, o7, o8, 'rb-prep/' || o4 || '/agreed.pdf', h64, 1, (p_at at time zone 'Pacific/Auckland')::date, '22 December 2026', p_at, h64, 'v1.0', jsonb_build_object('settlement', p_settle), '{}', h64, 'rb');
    perform set_config('offers.fn', '', true);
    return o4;
  end $f$$h$;
  execute $h$create function pg_temp.rb_home(p_no text, p_own boolean default true) returns uuid language plpgsql as $f$
  declare p uuid;
  begin
    insert into public.properties (address, created_at) values ('RB ' || p_no || ' Rbprep Street, Rbvale', now() - interval '60 days') returning id into p;
    if p_own then insert into public.property_people (property_id, position, legal_name, email, role) values (p, 1, 'Rb Prep Owner', 'rb-prep-owner@example.com', 'owner'); end if;
    return p;
  end $f$$h$;
  execute $h$create function pg_temp.rb_t(p uuid) returns uuid language sql as $f$ select id from public.property_timelines where property_id = p and closed_at is null $f$$h$;
  execute $h$create function pg_temp.rb_steps(t uuid) returns jsonb language sql as $f$ select coalesce(jsonb_agg(to_jsonb(x) order by x.id), '[]') from public.timeline_steps x where x.timeline_id = t $f$$h$;
  execute $h$create function pg_temp.rb_v(v jsonb, n int) returns jsonb language sql as $f$ select s from jsonb_array_elements(v->'stages') s where s->'stage' = to_jsonb(n) $f$$h$;
  -- 073's own reading of the seller's view, kept under another name; only who may ask is left out
  x := pg_get_functiondef('public.vendor_timeline_read'::regproc);
  y := replace(replace(x, 'public.vendor_timeline_read', 'pg_temp.rb_old_read'), 'if p_property is null or not public.timeline_party(p_property) then', 'if p_property is null then');
  if length(y) >= length(x) then raise exception 'STOPPED: 073''s vendor_timeline_read is not as expected'; end if;
  execute y;

  -- ── homes already on file before 075 ──
  -- 1: stage 4 from a drafted agreement, first visit before it (073 wrote both dates): goes back
  a1 := pg_temp.rb_home('1'); insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), a1, 'address', now() - interval '20 days');
  insert into public.agreements (property_id, address, status, created_at) values (a1, 'RB 1 ' || addr, 'draft', now() - interval '6 days');
  -- 2: stage 4 from Questions before we meet alone (no Appraise date at all): goes back
  a2 := pg_temp.rb_home('2'); insert into public.prelistings (property_id, address, contact_email, status, created_at) values (a2, 'RB 2 ' || addr, 'rb-prep-two@example.com', 'appraisal', now() - interval '8 days');
  -- 3: the same as 1, but Tim moved it to stage 4 himself: stays
  a3 := pg_temp.rb_home('3'); insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), a3, 'address', now() - interval '20 days');
  -- 4: as 1, with dates Tim has set and planned, and notes: goes back, his dates kept
  a4 := pg_temp.rb_home('4'); insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), a4, 'address', now() - interval '20 days');
  insert into public.agreements (property_id, address, status, created_at) values (a4, 'RB 4 ' || addr, 'draft', now() - interval '6 days');
  -- 5: a countersigned agreement in this round, at stage 4: stays (Preparation is where it belongs)
  a5 := pg_temp.rb_home('5'); insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), a5, 'address', now() - interval '20 days');
  insert into public.agreements (property_id, address, status, created_at) values (a5, 'RB 5 ' || addr, 'draft', now() - interval '6 days');
  -- 6: stage 5 from a countersigned agreement: 075 only corrects stage 4
  a6 := pg_temp.rb_home('6'); insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (a6, 'RB 6 ' || addr, 'countersigned', now() - interval '9 days', now() - interval '3 days');
  -- 7: as 4, but Tim has written a note on both stages and changed no date: goes back, the dates 073 wrote are known for its own
  a7 := pg_temp.rb_home('7'); insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), a7, 'address', now() - interval '20 days');
  insert into public.agreements (property_id, address, status, created_at) values (a7, 'RB 7 ' || addr, 'draft', now() - interval '6 days');
  foreach p in array array[a1, a2, a4, a5, a6, a7] loop   -- as 073's backfill left them
    delete from public.property_timelines where property_id = p; perform public.timeline_start(p, 'migration 073'); end loop;
  ta1 := pg_temp.rb_t(a1); ta2 := pg_temp.rb_t(a2); ta3 := pg_temp.rb_t(a3); ta4 := pg_temp.rb_t(a4); ta5 := pg_temp.rb_t(a5); ta6 := pg_temp.rb_t(a6); ta7 := pg_temp.rb_t(a7);
  CHECK((select array_agg(stage::int order by id = ta1 desc, id = ta2 desc, id = ta4 desc, id = ta5 desc, id = ta7 desc) from public.property_timelines where id in (ta1, ta2, ta4, ta5, ta7)) = array[4,4,4,4,4], 'before: the five homes are at stage 4, as 073 put them');
  perform public.agent_timeline_move(ta3, 3, null, null); perform public.agent_timeline_move(ta3, 4, null, null);
  update public.agreements set status = 'countersigned', countersigned_at = now() - interval '1 day' where property_id = a5;
  update public.property_timelines set created_at = created_at - interval '1 day' where id in (ta4, ta7);   -- so what Tim changes below reads as changed since
  perform public.agent_timeline_stage_set(ta4, 3, jsonb_build_object('ends_on', today + 10, 'note', 'Rb appraise note'));
  perform public.agent_timeline_stage_set(ta4, 4, jsonb_build_object('starts_on', today + 10, 'ends_on', today + 31, 'start_confirmed', true));
  perform public.agent_timeline_stage_set(ta4, 5, jsonb_build_object('starts_on', today + 31, 'ends_on', today + 51));
  perform public.agent_timeline_stage_set(ta7, 3, '{"note":"Rb a"}'); perform public.agent_timeline_stage_set(ta7, 4, '{"note":"Rb b"}');
  insert into public.timeline_steps (timeline_id, stage, title, on_date, segment, tpl_day, tpl_from) values (ta1, 4, 'Rb template step', today - 4, 'rb_seg', 2, 'start'), (ta1, 4, 'Rb own step', today - 3, null, null, null);
  CHECK(public.property_remove_block(a1) = '' and public.property_remove_block(a2) = '', 'before: the two files could be removed');

  -- 8 to 60: many homes in many states, some with an accepted offer, for the seller's answer before and after (the same homes each run)
  perform setseed(0.75);
  for i in 8..60 loop
    p := pg_temp.rb_home(i::text); homes := homes || p; t := pg_temp.rb_t(p);
    if i % 3 = 0 then perform pg_temp.rb_offer(p, now() - interval '5 days', (today + 30)::text); end if;
    if i % 4 < 3 then perform public.agent_timeline_whole(t, (array['residential', 'larger', 'section'])[i % 4 + 1]); end if;
    n := floor(random() * 30)::int - 30;
    for k in 3..8 loop
      if k <> 6 and random() < 0.8 then perform public.agent_timeline_stage_set(t, k, jsonb_build_object('starts_on', today + n, 'ends_on', case when random() < 0.8 then to_jsonb(today + n + 12) else 'null'::jsonb end,
        'start_confirmed', random() < 0.5, 'end_confirmed', random() < 0.5, 'hidden', random() < 0.12, 'note', 'Rb private note')); end if;
      n := n + 12;
    end loop;
    perform public.agent_timeline_step(t, jsonb_build_object('action', 'add', 'stage', 8, 'title', 'Rb own settle step', 'on_date', today + floor(random() * 40)::int - 20, 'at_time', '10am'));
    perform public.agent_timeline_step(t, jsonb_build_object('action', 'add', 'stage', 5, 'title', 'Rb hidden step', 'on_date', today, 'hidden', true));
    update public.timeline_steps set done_at = now(), done_by = 'rb' where timeline_id = t and random() < 0.2;
    k := 2 + floor(random() * 8)::int; if k in (4, 1) then k := 7; end if;   -- not stage 4: 075 corrects those
    if i % 3 = 0 then k := 7; end if;
    perform public.agent_timeline_move(t, k, null, null);
    if i % 5 < 2 then perform public.agent_timeline_dates(t, '[]', '{"kind":"none","open_ended":true}'); end if;
  end loop;

  -- what must not change
  select string_agg(q.proname || ':' || md5(pg_get_functiondef(q.oid)), ',' order by q.oid) into fns_before from pg_proc q where q.pronamespace = 'public'::regnamespace and q.prokind = 'f' and not (q.proname = any (changed));
  select string_agg(q.proname || ':' || coalesce(q.proacl::text, '') || ':' || q.prosecdef || ':' || coalesce(q.proconfig::text, '') || ':' || q.provolatile::text, ',' order by q.proname) into acl_before from pg_proc q where q.pronamespace = 'public'::regnamespace and q.proname = any (changed);
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || tgenabled::text || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into props_before from public.properties q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ags_before from public.agreements q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into offers_before from public.offer_agreements q;
  select md5(coalesce(string_agg((to_jsonb(q) - 'updated_at')::text, '|' order by q.id), '')) into steps_before from public.timeline_steps q where q.timeline_id <> ta1;
  select count(*) into pev_before from public.property_events;
  perform set_config('request.jwt.claims', owner_c, true);
  CHECK((select bool_and(pg_temp.rb_old_read(h)::text = public.vendor_timeline_read(h)::text) from unnest(homes) h), 'before: the kept copy of 073''s reading answers as 073 does');
  -- every home there is, but those the migration means to change (stage 4, corrected below)
  select string_agg(q.id || pg_temp.rb_old_read(q.property_id)::text, '|' order by q.id), count(*), count(*) filter (where (pg_temp.rb_old_read(q.property_id)->>'offer_accepted')::boolean) into same_before, n, n2
    from public.property_timelines q where q.closed_at is null and q.stage <> 4;
  perform set_config('request.jwt.claims', agent, true);

  -- ── apply 075 ──
  execute $mig$__MIGRATION__$mig$;

  -- 1. the seller's answer, byte for byte, through both doors
  select string_agg(q.id || public.timeline_seller_view(q)::text, '|' order by q.id) into same_after from public.property_timelines q where q.closed_at is null and q.id not in (ta1, ta2, ta4, ta7)
    and q.stage <> 4 and position(q.id::text in same_before) > 0;
  CHECK(same_after = same_before and n >= 54 and n2 >= 10, 'the seller''s answer is byte for byte what 073 gave, for every home');
  out := out || 'homes compared: ' || n || ', with an accepted offer showing: ' || n2 || '; ';
  CHECK((select bool_and(public.agent_timeline_show(h)::text = pg_temp.rb_old_read(h)::text) from unnest(homes) h), 'show the campaign gives Tim the same answer');
  perform set_config('request.jwt.claims', owner_c, true);
  CHECK((select bool_and(public.vendor_timeline_read(h)::text = pg_temp.rb_old_read(h)::text) from unnest(homes) h), 'the seller, asking for himself, reads the same');
  REFUSED(perform public.agent_timeline_show(homes[1]), 'Agent only', 'a seller asking for Tim''s show the campaign');
  REFUSED(perform public.agent_timeline_steps_remove(ta1, '{}'), 'Agent only', 'a seller removing steps');
  REFUSED(perform public.agent_timeline_steps_restore(ta1), 'Agent only', 'a seller putting steps back');
  REFUSED(perform public.agent_timeline_offer_fell(ta1, 5), 'Agent only', 'a seller saying an offer fell over');
  REFUSED(perform public.agent_timeline_offer_fell_undo(ta1), 'Agent only', 'a seller saying it didn''t');
  perform set_config('request.jwt.claims', stranger, true);
  REFUSED(perform public.vendor_timeline_read(homes[1]), 'Not found', 'a stranger reading the seller''s page');
  REFUSED(perform public.agent_timeline_show(homes[1]), 'Agent only', 'a stranger asking for show the campaign');
  perform set_config('request.jwt.claims', '', true);
  REFUSED(perform public.agent_timeline_show(homes[1]), 'Agent only', 'someone signed out asking for show the campaign');
  REFUSED(perform public.vendor_timeline_read(homes[1]), 'Not found', 'someone signed out reading the seller''s page');
  CHECK(not exists (select 1 from pg_proc q cross join lateral aclexplode(q.proacl) a where q.pronamespace = 'public'::regnamespace and q.proname = any (made) and (a.grantee = 0 or a.grantee = 'anon'::regrole)), 'no new function is open to the public or signed out');
  CHECK((select string_agg(q.proname, ',' order by q.proname) from pg_proc q where q.pronamespace = 'public'::regnamespace and q.proname = any (made) and has_function_privilege('authenticated', q.oid, 'execute')) = 'agent_timeline_offer_fell,agent_timeline_offer_fell_undo,agent_timeline_show,agent_timeline_steps_remove,agent_timeline_steps_restore', 'signed in, only the five for Tim can be called; the inner ones by nobody');
  CHECK((select bool_and(q.prosecdef or q.proname = 'timeline_step_redated') and bool_and(coalesce(q.proconfig::text, '') like '%search_path=public%') from pg_proc q where q.pronamespace = 'public'::regnamespace and q.proname = any (made)), 'each new one runs as its owner with its search path set');
  perform set_config('request.jwt.claims', agent, true);
  CHECK(public.agent_timeline_show(gen_random_uuid()) is null, 'show the campaign: nothing where there is no timeline');
  CHECK(position('note' in public.agent_timeline_show(homes[1])::text) = 0 and position('Rb hidden step' in public.agent_timeline_show(homes[1])::text) = 0 and position('comments' in public.agent_timeline_show(homes[1])::text) = 0
    and position('suggestion' in public.agent_timeline_show(homes[1])::text) = 0, 'show the campaign holds no note, hidden step, comment or suggestion');

  -- 2. the homes 073 put at stage 4
  CHECK((select stage from public.property_timelines where id = ta1) = 3 and (select starts_on = today - 20 and start_confirmed and ends_on is null and not end_confirmed from public.timeline_stages where timeline_id = ta1 and stage = 3), 'a drafted agreement: back at Appraise, open again from the first visit');
  CHECK((select starts_on is null and ends_on is null and not start_confirmed and not end_confirmed from public.timeline_stages where timeline_id = ta1 and stage = 4), 'and Preparation not started');
  CHECK((select on_date is null from public.timeline_steps where timeline_id = ta1 and title = 'Rb template step') and (select on_date = today - 3 from public.timeline_steps where timeline_id = ta1 and title = 'Rb own step'), 'a template step counted from the start that never was loses its day; Tim''s own keeps his');
  CHECK((select stage from public.property_timelines where id = ta2) = 3 and (select starts_on = today - 8 and start_confirmed and ends_on is null from public.timeline_stages where timeline_id = ta2 and stage = 3) and (select starts_on is null from public.timeline_stages where timeline_id = ta2 and stage = 4), 'questions before we meet alone: Appraise runs from that day');
  CHECK((select stage from public.property_timelines where id = ta3) = 4 and (select starts_on = today and start_confirmed from public.timeline_stages where timeline_id = ta3 and stage = 4), 'the one Tim moved himself stays, dates and all');
  CHECK((select stage from public.property_timelines where id = ta4) = 3 and (select starts_on = today - 20 and start_confirmed and ends_on = today + 10 and note = 'Rb appraise note' from public.timeline_stages where timeline_id = ta4 and stage = 3)
    and (select starts_on = today + 10 and start_confirmed and ends_on = today + 31 from public.timeline_stages where timeline_id = ta4 and stage = 4) and (select starts_on = today + 31 and ends_on = today + 51 from public.timeline_stages where timeline_id = ta4 and stage = 5), 'dates Tim set or planned are kept, on every stage');
  CHECK((select stage from public.property_timelines where id = ta5) = 4 and (select stage from public.property_timelines where id = ta6) = 5, 'a countersigned one stays at Preparation; one at Campaign is left alone');
  CHECK((select stage from public.property_timelines where id = ta7) = 3 and (select ends_on is null and starts_on = today - 20 and note = 'Rb a' from public.timeline_stages where timeline_id = ta7 and stage = 3) and (select starts_on is null and not start_confirmed and note = 'Rb b' from public.timeline_stages where timeline_id = ta7 and stage = 4), 'only a note written since: the dates 073 wrote still come off, the notes stay');
  CHECK((select count(*) from public.property_events) = pev_before, 'no property_events row was written');
  CHECK(public.property_remove_block(a1) = '' and public.property_remove_block(a2) = '', 'the files that could be removed still can be');
  CHECK(public.agent_timeline_get(a1)->'suggestion' = 'null'::jsonb and public.agent_timeline_get(a2)->'suggestion' = 'null'::jsonb, 'nothing is suggested for them until the agreement is signed');
  CHECK((select count(*) from public.property_timelines q where q.closed_at is null and q.stage = 4 and not exists (select 1 from public.property_events e where e.property_id = q.property_id and e.kind = 'timeline_stage' and e.detail->>'timeline' = q.id::text)
    and not exists (select 1 from public.agreements a where a.property_id = q.property_id and a.countersigned_at is not null and a.status not in ('ended', 'cancelled'))) = 0, 'no other home is left at stage 4 unsigned');
  j := public.agent_timeline_show(a1);
  CHECK((j->>'at_stage')::int = 3 and pg_temp.rb_v(j, 4)->>'happened' = 'false' and pg_temp.rb_v(j, 4)->>'starts_on' is null and pg_temp.rb_v(j, 3)->>'ends_on' is null, 'its sellers read the appraisal as now, and Preparation still to come');
  CHECK(steps_before = (select md5(coalesce(string_agg((to_jsonb(q) - 'updated_at' - 'old_offer')::text, '|' order by q.id), '')) from public.timeline_steps q where q.timeline_id <> ta1), 'every step already on a timeline is where it was');

  -- 3. the signs
  p := pg_temp.rb_home('70'); t := pg_temp.rb_t(p);
  perform public.agent_timeline_move(t, 2, null, null);
  insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), p, 'address', now() - interval '3 days');
  j := public.agent_timeline_get(p)->'suggestion'; CHECK((j->>'to')::int = 3 and j->>'words' like 'First visit %', 'a first visit suggests Appraise');
  perform public.agent_timeline_snooze(t, j->>'sign'); CHECK(public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb, 'not yet hides it');
  insert into public.prelistings (property_id, address, contact_email, status, created_at) values (p, 'RB 70 ' || addr, 'rb-prep-owner@example.com', 'appraisal', now() - interval '2 days');
  j := public.agent_timeline_get(p)->'suggestion'; CHECK((j->>'to')::int = 3 and j->>'words' like 'Questions before we meet started %', 'questions before we meet, a new sign, suggests Appraise again');
  perform public.agent_timeline_snooze(t, j->>'sign'); CHECK(public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb, 'not yet to that one hides both');
  insert into public.agreements (property_id, address, status, created_at) values (p, 'RB 70 ' || addr, 'draft', now() - interval '1 day') returning id into ag;
  j := public.agent_timeline_get(p)->'suggestion'; CHECK((j->>'to')::int = 3 and j->>'words' like 'Agency agreement drafted %', 'a drafted agreement suggests Appraise, not Preparation');
  perform public.agent_timeline_move(t, 3, null, j->>'sign'); CHECK(public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb, 'at Appraise neither suggests anything');
  update public.agreements set status = 'countersigned', countersigned_at = now() where id = ag;
  j := public.agent_timeline_get(p)->'suggestion'; CHECK((j->>'to')::int = 4 and j->>'words' like 'Agency agreement countersigned %' and (select stage from public.property_timelines where id = t) = 3, 'countersigned suggests Preparation, and moves nothing');
  perform public.agent_timeline_move(t, 4, null, j->>'sign'); CHECK(public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb, 'at Preparation, signed is no longer news');
  update public.properties set stage = 'live', stage_at = now() where id = p;
  j := public.agent_timeline_get(p)->'suggestion'; CHECK((j->>'to')::int = 5 and j->>'words' = 'On the market since ' || to_char(today, 'FMDD Mon') and j->>'sign' like 'live:%', 'marked live suggests Campaign, in those words');
  update public.properties set cycle_at = now() - interval '1 hour', stage_at = now() - interval '2 hours' where id = p;
  CHECK(not exists (select 1 from public.timeline_signs(p) where sign like 'live:%'), 'live from before new owners counts for nothing');
  p := pg_temp.rb_home('71'); t := pg_temp.rb_t(p);
  update public.properties set stage = 'under_offer', stage_at = now() where id = p; CHECK((public.agent_timeline_get(p)->'suggestion'->>'to')::int = 7, 'under offer still suggests Conditions');
  update public.properties set stage = 'sold' where id = p; CHECK((public.agent_timeline_get(p)->'suggestion'->>'to')::int = 8, 'sold still suggests Settle');
  update public.properties set stage = 'settled' where id = p; CHECK((public.agent_timeline_get(p)->'suggestion'->>'to')::int = 9, 'settled still suggests Re-circle');
  -- a home whose timeline starts now, from its records: at Appraise for a draft, Preparation once countersigned, Campaign once live
  p := pg_temp.rb_home('72'); insert into public.agreements (property_id, address, status, created_at) values (p, 'RB 72 ' || addr, 'draft', now() - interval '9 days') returning id into ag;
  delete from public.property_timelines where property_id = p; perform public.timeline_start(p, 'rb'); CHECK((select stage from public.property_timelines where property_id = p) = 3, 'a timeline started with a draft on file starts at Appraise');
  update public.agreements set status = 'countersigned', countersigned_at = now() - interval '4 days' where id = ag;
  delete from public.property_timelines where property_id = p; perform public.timeline_start(p, 'rb');
  CHECK((select stage from public.property_timelines where property_id = p) = 4 and (select ends_on = today - 4 from public.timeline_stages where timeline_id = pg_temp.rb_t(p) and stage = 3) and (select starts_on = today - 4 and start_confirmed from public.timeline_stages where timeline_id = pg_temp.rb_t(p) and stage = 4), 'countersigned: at Preparation, which starts the day Appraise ends');

  -- 4. the templates: the two 073 wrote are changed, and only their first two steps
  foreach x in array array['sale_deadline', 'auction'] loop
    select steps into j from public.timeline_templates where key = x;
    CHECK(j->0 = '{"stage":4,"title":"Photos and media","day":-5,"from":"end"}'::jsonb and j->1 = '{"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"}'::jsonb
      and not exists (select 1 from jsonb_array_elements(j) with ordinality as z(e, o) where o > 2 and e->>'stage' not in ('5', '6')), 'the template''s photos and listing words are Preparation steps, counted from its end');
    CHECK((select stages = '{4,5,6}' and updated_by = 'migration 075' from public.timeline_templates where key = x), 'the template knows it holds Preparation');
  end loop;
  -- edited ones are left alone: the migration's own statements run again on each kind of edit change nothing
  update public.timeline_templates g set steps = z.old, stages = '{5,6}', blurb = z.b, updated_by = 'migration 073' from (values
    ('sale_deadline', (select jsonb_agg(case when e->>'stage' = '4' then e - 'from' || '{"stage":5}' else e end order by o) from public.timeline_templates q, jsonb_array_elements(q.steps) with ordinality as u(e, o) where q.key = 'sale_deadline'), 'Campaign and Negotiate: a deadline 20 days after going live'),
    ('auction', (select jsonb_agg(case when e->>'stage' = '4' then e - 'from' || '{"stage":5}' else e end order by o) from public.timeline_templates q, jsonb_array_elements(q.steps) with ordinality as u(e, o) where q.key = 'auction'), 'Campaign and Negotiate: auction at the end of the campaign')) z(k, old, b) where g.key = z.k;
  x := substring($mig$__MIGRATION__$mig$ from '(update public\.timeline_templates set stages.*)-- ── 8\. Grants');
  for i in 1..6 loop
    begin
      if i = 1 then update public.timeline_templates set steps = jsonb_set(steps, '{2,title}', '"Rb goes live"') where key in ('sale_deadline', 'auction');
      elsif i = 2 then update public.timeline_templates set name = 'Rb ' || name where key in ('sale_deadline', 'auction');
      elsif i = 3 then update public.timeline_templates set blurb = 'Rb' where key in ('sale_deadline', 'auction');
      elsif i = 4 then update public.timeline_templates set lengths = '{"5":25}' where key in ('sale_deadline', 'auction');
      elsif i = 5 then update public.timeline_templates set method = jsonb_set(method, '{time}', '"12:00"') where key in ('sale_deadline', 'auction');
      end if;
      select jsonb_agg(to_jsonb(q) order by q.key) into j from public.timeline_templates q;
      execute x;
      select jsonb_agg(to_jsonb(q) order by q.key) into j2 from public.timeline_templates q;
      if i < 6 then CHECK(j = j2, 'a template Tim has edited is left alone'); else CHECK((select count(*) from public.timeline_templates where 4 = any (stages) and updated_by = 'migration 075') = 2, 'and an untouched one is changed'); end if;
      raise exception 'rb undo' using errcode = 'RB001';
    exception when sqlstate 'RB001' then null; end;
  end loop;
  execute x;   -- as the migration leaves them, for what follows

  -- 5. a segment with Preparation steps: apply, dates, off, clear, whole-home
  p := pg_temp.rb_home('73'); t := pg_temp.rb_t(p); perform public.agent_timeline_move(t, 3, null, null);
  j := public.agent_timeline_segment(t, 'sale_deadline', true);
  CHECK((j->>'steps')::int = 10 and (select count(*) from public.timeline_steps where timeline_id = t and stage = 4 and segment = 'sale_deadline' and on_date is null) = 2, 'applied with no dates: ten steps, two in Preparation, undated');
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 4, 'starts_on', today + 10, 'ends_on', today + 31), jsonb_build_object('stage', 5, 'starts_on', today + 31, 'ends_on', today + 51)));
  CHECK((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today + 26 and (select on_date from public.timeline_steps where timeline_id = t and title like 'Your listing words%') = today + 29, 'the same days as before: five and two days before the campaign starts');
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 4, 'ends_on', today + 34)));
  CHECK((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today + 29 and (select on_date from public.timeline_steps where timeline_id = t and title = 'Goes live online') = today + 31, 'stretching Preparation takes its steps, and leaves Campaign''s');
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 4, 'ends_on', today + 31)));
  j := public.agent_timeline_show(p); CHECK((select count(*) from jsonb_array_elements(pg_temp.rb_v(j, 4)->'steps')) = 2 and pg_temp.rb_v(j, 4)->'steps'->0->>'on_date' = (today + 26)::text, 'the sellers see both under Preparation, dated, from Appraise on');
  select id into s1 from public.timeline_steps where timeline_id = t and title = 'Photos and media'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'tick', 'id', s1, 'done', true));
  j := public.agent_timeline_segment(t, 'sale_deadline', false);
  CHECK((j->>'steps')::int = 9 and (select array_agg(id) from public.timeline_steps where timeline_id = t) = array[s1] and (select segments from public.property_timelines where id = t) = '{}' and not exists (select 1 from public.timeline_methods where timeline_id = t), 'the segment off takes its Preparation steps too, but not the ticked one');
  perform public.agent_timeline_step(t, jsonb_build_object('action', 'remove', 'id', s1));
  perform public.agent_timeline_segment(t, 'auction', true); CHECK((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today + 26, 'applied with dates there: dated at once');
  j := public.agent_timeline_clear_steps(t); CHECK((j->>'steps')::int = 11 and not exists (select 1 from public.timeline_steps where timeline_id = t), 'clear all steps takes the Preparation ones');
  perform public.agent_timeline_whole(t, 'residential'); perform public.agent_timeline_whole(t, 'section');
  CHECK(not exists (select 1 from public.timeline_steps where timeline_id = t and stage in (4, 5)) and (select not ('sale_deadline' = any (segments)) from public.property_timelines where id = t), 'another whole-home template takes the campaign''s Preparation steps off with it');
  perform public.agent_timeline_whole(t, 'residential');
  -- into Preparation, and on to Campaign: the steps counted from its end stay where they were
  perform public.agent_timeline_move(t, 4, null, null); CHECK((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today + 26, 'into Preparation: its planned steps keep their days');
  perform public.agent_timeline_move(t, 5, null, null); CHECK((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today + 26 and (select ends_on = today and end_confirmed from public.timeline_stages where timeline_id = t and stage = 4), 'into Campaign: Preparation ends today, its steps stay as they were');
  -- a template put in at Negotiate: no Preparation or Campaign step pretends to have happened; back to Campaign they take their days, each from its own stage
  p := pg_temp.rb_home('74'); t := pg_temp.rb_t(p);
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 4, 'starts_on', today - 30, 'ends_on', today - 20), jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 2)));
  perform public.agent_timeline_move(t, 6, null, null); perform public.agent_timeline_segment(t, 'sale_deadline', true);
  CHECK((select count(*) filter (where stage = 4 and on_date is null and after_campaign) = 2 and count(*) filter (where stage = 5 and on_date is not null) = 0 from public.timeline_steps where timeline_id = t), 'put in at Negotiate: Preparation and Campaign steps have no day');
  perform public.agent_timeline_move(t, 5, 'Rb back on the market', null);
  CHECK((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today - 25 and (select on_date from public.timeline_steps where timeline_id = t and title = 'Goes live online') = today - 20 and not exists (select 1 from public.timeline_steps where timeline_id = t and after_campaign), 'back to Campaign: each takes its day from its own stage');

  -- 6. start from the signed schedule: before the campaign to Preparation, the rest to Campaign
  p := pg_temp.rb_home('75'); t := pg_temp.rb_t(p);
  insert into public.agreements (property_id, address, status, created_at, countersigned_at, config) values (p, 'RB 75 ' || addr, 'countersigned', now() - interval '2 days', now() - interval '1 day',
    '{"method":"Deadline sale","schedule":{"phases":[{"title":"Pre-listing period","start":"2027-01-11"},{"title":"Pre-marketing period","start":"2027-01-12"},{"title":"Marketing period","start":"2027-01-20"},{"title":"Offer phase","start":"2027-02-09"}],"events":[{"date":"2027-01-14","time":"10:00am","title":"Photography"},{"date":"2027-01-19","title":"Proofs approved"},{"date":"2027-01-20","title":"Listing goes live online"},{"date":"2027-01-23","time":"11:00am","title":"First open home"},{"date":"2027-02-09","time":"4:00pm","title":"Deadline closes"},{"title":"Weekly report"}]}}') returning id into ag;
  select md5(to_jsonb(a)::text) into x from public.agreements a where a.id = ag;
  insert into public.timeline_templates (key, kind, name, stages, steps) values ('rb_prep', 'segment', 'Rb prep list', '{4}', '[{"stage":4,"title":"Rb tidy the garden","day":1}]');
  perform public.agent_timeline_whole(t, 'residential'); perform public.agent_timeline_segment(t, 'rb_prep', true);
  j := public.agent_timeline_from_schedule(t);
  CHECK((select string_agg(title || ':' || stage, ',' order by position) from public.timeline_steps where timeline_id = t and segment = 'signed_schedule') = 'Photography:4,Proofs approved:4,Listing goes live online:5,First open home:5,Deadline closes:5,Weekly report:5' and (j->>'steps')::int = 6, 'its entries before the campaign start are Preparation''s; that day, later or undated are Campaign''s');
  CHECK((select starts_on = '2027-01-11' and ends_on = '2027-01-20' from public.timeline_stages where timeline_id = t and stage = 4) and (select starts_on = '2027-01-20' and ends_on = '2027-02-09' from public.timeline_stages where timeline_id = t and stage = 5), 'the two stages meet where the campaign starts');
  CHECK((select string_agg(title, ',') from public.timeline_steps where timeline_id = t and stage in (4, 5) and segment <> 'signed_schedule') = 'Rb tidy the garden', 'the template''s campaign and Preparation steps made way; a Preparation list of its own stays');
  CHECK((select not ('sale_deadline' = any (segments)) or exists (select 1 from public.timeline_steps where timeline_id = t and segment = 'sale_deadline') from public.property_timelines where id = t), 'a segment with no steps left comes off the list');
  perform public.agent_timeline_from_schedule(t); CHECK((select count(*) from public.timeline_steps where timeline_id = t and segment = 'signed_schedule') = 6, 'starting again doesn''t copy twice');
  CHECK((select md5(to_jsonb(a)::text) from public.agreements a where a.id = ag) = x, 'the signed agreement is unchanged');
  j := public.agent_timeline_segment(t, 'signed_schedule', false); CHECK((j->>'steps')::int = 6 and not exists (select 1 from public.timeline_steps where timeline_id = t and segment = 'signed_schedule'), 'the schedule off takes both parts');

  -- 7. remove several, and put them back
  p := pg_temp.rb_home('76'); t := pg_temp.rb_t(p); p2 := pg_temp.rb_home('77'); t2 := pg_temp.rb_t(p2);
  perform public.agent_timeline_move(t, 3, null, null); perform public.agent_timeline_whole(t, 'residential');
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 4, 'starts_on', today + 10, 'ends_on', today + 31), jsonb_build_object('stage', 5, 'starts_on', today + 31, 'ends_on', today + 51)));
  s1 := (public.agent_timeline_step(t, jsonb_build_object('action', 'add', 'stage', 4, 'title', 'Rb own', 'on_date', today + 12, 'at_time', '10am', 'hidden', true))->>'id')::uuid;   -- Tim's own
  select id into s2 from public.timeline_steps where timeline_id = t and title = 'First open home'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'tick', 'id', s2, 'done', true));   -- ticked
  select id into s3 from public.timeline_steps where timeline_id = t and title = 'Second open home'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', s3, 'on_date', today + 44));   -- changed
  select id into s4 from public.timeline_steps where timeline_id = t and title = 'Photos and media';
  s5 := (public.agent_timeline_step(t2, '{"action":"add","stage":4,"title":"Rb next door"}')->>'id')::uuid;
  snap := pg_temp.rb_steps(t); n := (select count(*) from public.timeline_steps where timeline_id = t);
  REFUSED(perform public.agent_timeline_steps_restore(t), 'no removed steps to put back', 'putting back when nothing was removed');
  REFUSED(perform public.agent_timeline_steps_remove(t, array[s1, s5]), 'nothing was removed', 'a step of another home among them');
  REFUSED(perform public.agent_timeline_steps_remove(t, array[s1, gen_random_uuid()]), 'nothing was removed', 'a step that isn''t there among them');
  REFUSED(perform public.agent_timeline_steps_remove(t, array[s1, null]), 'nothing was removed', 'an empty id among them');
  REFUSED(perform public.agent_timeline_steps_remove(t, '{}'), 'Choose the steps', 'none chosen');
  REFUSED(perform public.agent_timeline_steps_remove(t, null), 'Choose the steps', 'none sent');
  REFUSED(perform public.agent_timeline_steps_remove(gen_random_uuid(), array[s1]), 'isn''t here', 'a timeline that isn''t there');
  CHECK(pg_temp.rb_steps(t) = snap and (select removed_batch is null from public.property_timelines where id = t), 'every refusal left every step');
  j := public.agent_timeline_steps_remove(t, array[s1, s2, s3, s4, s4]);
  CHECK((j->>'removed')::int = 4 and (select count(*) from public.timeline_steps where timeline_id = t) = n - 4 and exists (select 1 from public.timeline_steps where id = s5), 'four at once: Tim''s own, a ticked, a changed and a template''s');
  j := public.agent_timeline_get(p); CHECK((j->'removed'->>'steps')::int = 4 and j->'removed'->>'why' = 'removed' and not (j->'timeline' ? 'removed_batch') and position('Rb own' in j::text) = 0, 'Tim''s page is told how many can go back, not what they held');
  perform set_config('request.jwt.claims', owner_c, true); CHECK(position('Rb own' in public.vendor_timeline_read(p)::text) = 0 and position('removed' in public.vendor_timeline_read(p)::text) = 0, 'the seller is told nothing of it'); perform set_config('request.jwt.claims', agent, true);
  REFUSED(perform public.agent_timeline_steps_restore(t2), 'no removed steps', 'another home putting them back');
  j := public.agent_timeline_steps_restore(t); CHECK((j->>'restored')::int = 4 and pg_temp.rb_steps(t) = snap, 'put back: every step exactly as it was, ids, ticks, days and all');
  REFUSED(perform public.agent_timeline_steps_restore(t), 'no removed steps', 'putting them back twice');
  perform public.agent_timeline_steps_remove(t, array[s1]); perform public.agent_timeline_steps_remove(t, array[s2]); perform public.agent_timeline_steps_restore(t);
  CHECK(exists (select 1 from public.timeline_steps where id = s2) and not exists (select 1 from public.timeline_steps where id = s1), 'only the last batch goes back');
  CHECK((select count(*) from public.property_events where property_id = p and kind <> 'timeline_stage') = 0, 'removing steps writes no event');
  -- two steps alike, but for their day: both come back
  s4 := (public.agent_timeline_step(t, jsonb_build_object('action', 'add', 'stage', 5, 'title', 'Rb twin', 'on_date', today + 33))->>'id')::uuid;
  s5 := (public.agent_timeline_step(t, jsonb_build_object('action', 'add', 'stage', 5, 'title', 'Rb twin', 'on_date', today + 40))->>'id')::uuid;
  update public.timeline_steps set segment = 'signed_schedule' where id in (s4, s5); perform public.agent_timeline_steps_remove(t, array[s4]);
  j := public.agent_timeline_steps_restore(t); CHECK((j->>'restored')::int = 1 and (select count(*) from public.timeline_steps where id in (s4, s5)) = 2, 'a step with a twin still on the timeline goes back too');
  -- an old round of owners is kept as it was
  perform public.agent_timeline_steps_remove(t, array[s2]);
  update public.properties set stage = 'settled' where id = p; perform public.agent_reopen_property(p, true);
  REFUSED(perform public.agent_timeline_steps_remove(t, array[s3]), 'earlier round of owners', 'removing from an old round');
  REFUSED(perform public.agent_timeline_steps_restore(t), 'earlier round of owners', 'putting back on an old round');
  REFUSED(perform public.agent_timeline_offer_fell(t, 5), 'earlier round of owners', 'an offer falling over on an old round');

  -- 8. "Offer fell over": at Conditions, back to Campaign, the file put back on the market
  p := pg_temp.rb_home('78'); t := pg_temp.rb_t(p);
  insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (p, 'RB 78 ' || addr, 'countersigned', now() - interval '40 days', now() - interval '38 days') returning id into ag;
  perform public.agent_timeline_whole(t, 'residential');
  REFUSED(perform public.agent_timeline_offer_fell(t, 5), 'once the home is at Conditions or Settle', 'an offer falling over before Conditions');
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 4, 'starts_on', today - 38, 'ends_on', today - 25), jsonb_build_object('stage', 5, 'starts_on', today - 25, 'ends_on', today - 5)));
  o1 := pg_temp.rb_offer(p, now() - interval '5 days', (today + 40)::text);
  update public.properties set stage = 'under_offer', stage_at = now() - interval '5 days' where id = p;
  perform public.agent_timeline_move(t, 7, null, null);
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 7, 'starts_on', today - 5, 'ends_on', today + 9), jsonb_build_object('stage', 8, 'starts_on', today + 9, 'ends_on', today + 40)), jsonb_build_object('kind', 'settled', 'date', today + 45));
  s1 := (public.agent_timeline_step(t, jsonb_build_object('action', 'add', 'stage', 8, 'title', 'Rb own settle', 'on_date', today + 39, 'at_time', '9am'))->>'id')::uuid;
  s2 := (public.agent_timeline_step(t, jsonb_build_object('action', 'add', 'stage', 7, 'title', 'Rb own keep', 'on_date', today + 3))->>'id')::uuid;
  select id into s3 from public.timeline_steps where timeline_id = t and title = 'Agreement sent to both lawyers'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'tick', 'id', s3, 'done', true));
  select id into s4 from public.timeline_steps where timeline_id = t and title like '%building inspection';
  perform set_config('request.jwt.claims', owner_c, true); j := public.vendor_timeline_read(p);
  CHECK((j->>'offer_accepted')::boolean and pg_temp.rb_v(j, 8)->>'ends_on' = (today + 40)::text and position((today + 39)::text in j::text) > 0, 'before: the seller reads the accepted offer''s dates'); perform set_config('request.jwt.claims', agent, true);
  CHECK(public.agent_timeline_get(p)->'accepted'->>'settlement' = (today + 40)::text, 'before: Tim''s page has the accepted offer');
  -- keeps his own step, the ticked one and the building inspection; the rest of Conditions and Settle go
  select array_agg(id) into ids from public.timeline_steps where timeline_id = t and stage in (7, 8) and id not in (s2, s3, s4); snap := pg_temp.rb_steps(t); n := cardinality(ids);
  select jsonb_agg(to_jsonb(q) order by q.stage) into j2 from public.timeline_stages q where q.timeline_id = t and q.stage in (7, 8);
  select id into s5 from public.timeline_steps where timeline_id = t and stage = 5 limit 1;
  REFUSED(perform public.agent_timeline_offer_fell(t, 4, ids), 'Choose Campaign or Negotiate', 'falling back to Preparation');
  REFUSED(perform public.agent_timeline_offer_fell(t, null, ids), 'Choose Campaign or Negotiate', 'falling back to nowhere');
  REFUSED(perform public.agent_timeline_offer_fell(t, 7, ids), 'Choose Campaign or Negotiate', 'staying at Conditions');
  REFUSED(perform public.agent_timeline_offer_fell(t, 5, ids || s5), 'nothing was changed', 'a Campaign step among them');
  REFUSED(perform public.agent_timeline_offer_fell(t, 5, ids || gen_random_uuid()), 'nothing was changed', 'a step that isn''t there among them');
  REFUSED(perform public.agent_timeline_offer_fell(t, 5, ids, repeat('x', 201)), 'up to 200 letters', 'too many words');
  -- the file can't go back (no countersigned agreement in force): all refused, in words that say so
  begin
    update public.agreements set status = 'ended' where id = ag; update public.properties set stage = 'under_offer' where id = p;
    REFUSED(perform public.agent_timeline_offer_fell(t, 5, ids, null, true), 'so nothing was changed. There is no agreement in force', 'a file that can''t go back to on the market');
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  CHECK(pg_temp.rb_steps(t) = snap and (select stage = 7 and offer_fell_at is null and removed_batch is null from public.property_timelines where id = t) and (select stage from public.properties where id = p) = 'under_offer', 'every refusal left the home, its steps and its file as they were');
  n2 := (select count(*) from public.agreement_events where agreement_id = ag); k := (select count(*) from public.email_log); pev_before := (select count(*) from public.property_events where property_id = p);
  select md5(to_jsonb(q)::text) into x from public.offer_agreements q where q.offer_id = o1; select md5(to_jsonb(q)::text) into y from public.agreements q where q.id = ag; select md5(to_jsonb(q)::text) into g1 from public.property_offers q where q.id = o1;
  j := public.agent_timeline_offer_fell(t, 5, ids, '  finance declined  ', true);
  CHECK((j->>'stage')::int = 5 and (j->>'removed')::int = n and (j->>'kept')::int = 3 and j->'file' = '{"from":"under_offer","to":"live"}'::jsonb, 'fell over: the answer says what was done');
  CHECK((select stage = 5 and offer_fell_at = now() and target_kind = 'settled' from public.property_timelines where id = t) and (select starts_on = today - 25 and ends_on is null and start_confirmed is not null from public.timeline_stages where timeline_id = t and stage = 5), 'the home is at Campaign, which runs on; their target date stays');
  CHECK((select count(*) from public.property_events where property_id = p and kind = 'timeline_stage' and detail->>'direction' = 'back' and detail->>'reason' = 'Offer fell over: finance declined' and (detail->>'from')::int = 7 and (detail->>'to')::int = 5) = 1, 'the move back is written with its reason and his words');
  CHECK((select count(*) from public.property_events where property_id = p) = pev_before + 2 and (select detail->>'reason' = 'Offer fell over' and kind = 'stage_back' from public.property_events where property_id = p and kind <> 'timeline_stage' order by id desc limit 1), 'the file''s move is written once, without his words');
  CHECK((select stage from public.properties where id = p) = 'live' and (select count(*) from public.agreement_events where agreement_id = ag) = n2 + 1 and (select count(*) from public.email_log) = k, 'the file is on the market, one line in the agreement''s history, and no email');
  CHECK((select md5(to_jsonb(q)::text) from public.offer_agreements q where q.offer_id = o1) = x and (select md5(to_jsonb(q)::text) from public.agreements q where q.id = ag) = y and (select md5(to_jsonb(q)::text) from public.property_offers q where q.id = o1) = g1, 'the accepted offer and the agency agreement are not touched');
  CHECK((select bool_and(starts_on is null and ends_on is null and not start_confirmed and not end_confirmed) and count(*) = 2 from public.timeline_stages where timeline_id = t and stage in (7, 8)), 'the Conditions and Settle dates are cleared');
  CHECK((select segments from public.property_timelines where id = t) = '{nurture,sale_deadline}', 'the two segments are off');
  CHECK((select array_agg(id order by id) from public.timeline_steps where timeline_id = t and stage in (7, 8)) = (select array_agg(q order by q) from unnest(array[s2, s3, s4]) q), 'only the steps he kept are left there');
  CHECK((select bool_and(on_date is null and not old_offer) from public.timeline_steps where id in (s2, s4)) and (select on_date = today - 5 and old_offer and done_at is not null from public.timeline_steps where id = s3), 'the kept ones lose that offer''s day; the ticked one keeps its own on his list');
  j := public.agent_timeline_get(p);
  CHECK(j->'accepted' = 'null'::jsonb and j->'suggestion' = 'null'::jsonb and (j->'removed'->>'steps')::int = n and j->'removed'->>'why' = 'offer_fell' and not (j::text like '%' || (today + 40)::text || '%'), 'Tim''s page: no accepted offer, nothing suggested, the steps kept for putting back');
  perform set_config('request.jwt.claims', owner_c, true); j := public.vendor_timeline_read(p); perform set_config('request.jwt.claims', agent, true);
  CHECK(not (j->>'offer_accepted')::boolean and (j->>'at_stage')::int = 5 and pg_temp.rb_v(j, 7)->>'by_offer' = 'true' and pg_temp.rb_v(j, 7)->>'starts_on' is null and pg_temp.rb_v(j, 8)->>'ends_on' is null
    and not exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') st where s->>'stage' in ('7', '8') and st->>'on_date' is not null), 'the seller, at Campaign: both to be set by the offer, no day');
  CHECK(j = public.agent_timeline_show(p) and position('fell' in j::text) = 0 and position('finance' in j::text) = 0, 'and is not told that it fell over');
  -- back to Conditions with no second offer: the first one still doesn't count
  perform public.agent_timeline_move(t, 7, null, null); perform public.agent_timeline_stage_set(t, 8, jsonb_build_object('ends_on', today + 60)); j := public.agent_timeline_show(p);
  CHECK(not (j->>'offer_accepted')::boolean and pg_temp.rb_v(j, 8)->>'ends_on' is null and pg_temp.rb_v(j, 7)->'steps'->0->>'on_date' is null, 'at Conditions again with no second offer: still to be set by the offer');
  -- a second offer: its own dates, for Tim and the seller; a new offer is news again
  perform public.agent_timeline_stage_set(t, 8, '{"ends_on":null}'); perform public.agent_timeline_move(t, 5, 'Rb mis-tap', null);
  o2 := pg_temp.rb_offer(p, now() + interval '1 minute', (today + 70)::text);
  j := public.agent_timeline_get(p); CHECK((j->'suggestion'->>'to')::int = 6 and j->'suggestion'->>'sign' = 'offer:' || o2, 'the second offer is news; the first one never is again');
  CHECK(j->'accepted'->>'settlement' = (today + 70)::text, 'Tim''s page has the second offer''s settlement date');
  j := public.agent_timeline_segment(t, 'conditions', true); CHECK((j->>'steps')::int = 4, 'a template goes on afresh'); perform public.agent_timeline_segment(t, 'settlement', true);
  perform public.agent_timeline_move(t, 7, null, null); j := public.agent_timeline_show(p);
  CHECK((j->>'offer_accepted')::boolean and pg_temp.rb_v(j, 8)->>'ends_on' is null and not exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') st where s->>'stage' in ('7', '8') and st->>'on_date' in ((today - 5)::text, (today + 3)::text, (today + 9)::text, (today + 39)::text, (today + 40)::text)), 'at Conditions with the second offer: none of the first one''s dates');
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 7, 'starts_on', today, 'ends_on', today + 14), jsonb_build_object('stage', 8, 'starts_on', today + 14, 'ends_on', today + 70)));
  perform set_config('request.jwt.claims', owner_c, true); j := public.vendor_timeline_read(p); perform set_config('request.jwt.claims', agent, true);
  CHECK(pg_temp.rb_v(j, 7)->>'ends_on' = (today + 14)::text and pg_temp.rb_v(j, 8)->>'ends_on' = (today + 70)::text and exists (select 1 from jsonb_array_elements(pg_temp.rb_v(j, 8)->'steps') st where st->>'on_date' = (today + 70)::text), 'the seller reads the second offer''s dates');
  CHECK((select on_date from public.timeline_steps where id = s4) = today + 5, 'a kept template step takes its day from the new dates');
  CHECK(not exists (select 1 from jsonb_array_elements(pg_temp.rb_v(j, 7)->'steps') st where st->>'title' = 'Agreement sent to both lawyers' and (st->>'done')::boolean and st->>'on_date' is not null), 'the ticked one from the first offer shows the seller no day');
  perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', s3, 'on_date', today + 1)); CHECK((select not old_offer from public.timeline_steps where id = s3) and position((today + 1)::text in public.agent_timeline_show(p)::text) > 0, 'given another day, it shows again');
  -- put them back even now: as they were for Tim, their old days never read by the seller
  j := public.agent_timeline_steps_restore(t);
  CHECK((j->>'restored')::int = n and (select jsonb_agg(z order by z->>'id') from (select e - 'old_offer' z from jsonb_array_elements(pg_temp.rb_steps(t)) e where (e->>'id')::uuid = any (ids)) q) = (select jsonb_agg(z order by z->>'id') from (select e - 'old_offer' z from jsonb_array_elements(snap) e where (e->>'id')::uuid = any (ids)) q), 'the fallen offer''s steps go back exactly as they were');
  j := public.agent_timeline_show(p);
  CHECK((select on_date from public.timeline_steps where id = s1) = today + 39 and position((today + 39)::text in j::text) = 0 and position((today + 40)::text in j::text) = 0 and position('Rb own settle' in j::text) > 0, 'and the second offer still never shows the first one''s dates');

  -- 9. at Settle, back to Negotiate, nothing removed, the file left as it is; put back gives the segments back too
  p := pg_temp.rb_home('79'); t := pg_temp.rb_t(p); perform public.agent_timeline_whole(t, 'residential');
  perform pg_temp.rb_offer(p, now() - interval '9 days', (today + 20)::text);
  insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (p, 'RB 79 ' || addr, 'countersigned', now() - interval '40 days', now() - interval '38 days') returning id into ag;
  update public.properties set stage = 'under_offer', stage_at = now() - interval '9 days' where id = p;
  perform public.agent_timeline_move(t, 8, null, null); perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today, 'ends_on', today + 20)), '{"kind":"none","open_ended":true}');
  begin
    select array_agg(id) into ids from public.timeline_steps where timeline_id = t and stage in (7, 8); snap := pg_temp.rb_steps(t);
    perform public.agent_timeline_offer_fell(t, 5, ids); perform public.agent_timeline_steps_restore(t);
    CHECK((select segments @> '{conditions,settlement}' from public.property_timelines where id = t) and (select jsonb_agg(e - 'old_offer' order by e->>'id') from jsonb_array_elements(pg_temp.rb_steps(t)) e where e->>'stage' in ('7', '8')) = (select jsonb_agg(e - 'old_offer' order by e->>'id') from jsonb_array_elements(snap) e where e->>'stage' in ('7', '8')), 'all of them put back, with their segments on the list');
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  -- a mistaken tap, undone exactly: with steps taken off, with none, and with an earlier batch of Tim's own kept through it
  REFUSED(perform public.agent_timeline_offer_fell_undo(t), 'no "Offer fell over" to undo', 'undoing one that never was');
  s2 := (public.agent_timeline_step(t, jsonb_build_object('action', 'add', 'stage', 5, 'title', 'Rb own earlier', 'on_date', today - 2))->>'id')::uuid; perform public.agent_timeline_steps_remove(t, array[s2]);
  update public.property_timelines set removed_batch = removed_batch || jsonb_build_object('at', now() - interval '1 minute'), stage_at = now() - interval '3 days', snoozed = 'rb-sign' where id = t;
  select removed_batch into j2 from public.property_timelines where id = t;
  select array_agg(id) into ids from public.timeline_steps where timeline_id = t and stage in (7, 8);
  for i in 1..6 loop
    -- to Campaign or Negotiate; all of the steps, some, none; the third pair with a home that has moved its file too
    snap := public.timeline_state(t); perform set_config('request.jwt.claims', owner_c, true); x := public.vendor_timeline_read(p)::text; perform set_config('request.jwt.claims', agent, true); n := (select count(*) from public.property_events where property_id = p and kind = 'timeline_stage');
    j := public.agent_timeline_offer_fell(t, case when i % 2 = 0 then 5 else 6 end, case when i <= 2 then ids when i <= 4 then ids[1:3] else null end, 'rb mis-tap');
    j := public.agent_timeline_get(p);
    CHECK((j->'fell'->>'clean')::boolean and (j->'fell'->>'from')::int = 8 and public.timeline_state(t) <> snap and (i <= 4 or (j->'removed'->>'why' = 'removed' and (j->'removed'->>'steps')::int = 1))
      and (i <= 4 or (select removed_batch - 'fell' = j2 from public.property_timelines where id = t)), 'fell over, and can be undone; with no steps chosen the earlier batch is not touched');
    j := public.agent_timeline_offer_fell_undo(t);
    perform set_config('request.jwt.claims', owner_c, true); y := public.vendor_timeline_read(p)::text; perform set_config('request.jwt.claims', agent, true);
    CHECK((j->>'stage')::int = 8 and public.timeline_state(t) = snap and x = y and (select removed_batch = j2 and offer_fell_at is null from public.property_timelines where id = t), 'undone: stage, dates, steps, segments, methods and the earlier batch exactly as they were, and the seller reads the same');
    CHECK((select count(*) from public.property_events where property_id = p and kind = 'timeline_stage') = n + 2 and (select (detail->>'to')::int = 8 and detail->>'direction' = 'forward' and detail->>'reason' like 'The offer didn''t fall over%' from public.property_events where property_id = p and kind = 'timeline_stage' order by id desc limit 1), 'and written as a move of its own');
    REFUSED(perform public.agent_timeline_offer_fell_undo(t), 'no "Offer fell over" to undo', 'undoing it twice');
  end loop;
  begin
    perform public.agent_timeline_offer_fell(t, 5, ids); perform set_config('timezone', 'Pacific/Auckland', true); CHECK(public.timeline_fell_clean((select q from public.property_timelines q where q.id = t)), 'the check reads the same in any time zone');
    perform public.agent_timeline_step(t, jsonb_build_object('action', 'tick', 'id', (select id from public.timeline_steps where timeline_id = t and stage = 5 limit 1), 'done', true)); snap := public.timeline_state(t);
    REFUSED(perform public.agent_timeline_offer_fell_undo(t), 'has changed since', 'undoing it after a step was ticked');
    CHECK(public.timeline_state(t) = snap and not (public.agent_timeline_get(p)->'fell'->>'clean')::boolean and (public.agent_timeline_steps_restore(t)->>'restored')::int = cardinality(ids), 'a refusal changes nothing, and the steps can still be put back');
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  begin
    perform public.agent_timeline_offer_fell(t, 5, ids); perform pg_temp.rb_offer(p, now() + interval '1 minute', (today + 90)::text);
    REFUSED(perform public.agent_timeline_offer_fell_undo(t), 'has changed since', 'undoing it once a new offer is accepted');
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  update public.property_timelines set removed_batch = null, snoozed = null where id = t; perform public.agent_timeline_offer_fell(t, 6, null); CHECK(public.agent_timeline_get(p)->'removed' = 'null'::jsonb, 'with nothing removed there is nothing to put back');
  REFUSED(perform public.agent_timeline_steps_restore(t), 'no removed steps', 'putting back steps when none came off'); perform public.agent_timeline_offer_fell_undo(t);
  CHECK((select removed_batch is null from public.property_timelines where id = t), 'and none kept once it is undone');

  s1 := (select id from public.timeline_steps where timeline_id = t and stage = 8 and on_date is not null order by position limit 1); perform public.agent_timeline_steps_remove(t, array[s1]);
  update public.property_timelines set removed_batch = removed_batch || jsonb_build_object('at', now() - interval '1 minute') where id = t;
  j := public.agent_timeline_offer_fell(t, 6, null);
  CHECK((j->>'removed')::int = 0 and (j->>'kept')::int = 9 and j->'file' = 'null'::jsonb and (select stage from public.properties where id = p) = 'under_offer', 'nothing removed, and the file left Under offer');
  CHECK((select detail->>'reason' from public.property_events where property_id = p and kind = 'timeline_stage' order by id desc limit 1) = 'Offer fell over', 'with no words of his, the reason is just that');
  CHECK((select stage from public.property_timelines where id = t) = 6 and (select segments from public.property_timelines where id = t) = '{nurture,sale_deadline}' and not exists (select 1 from public.timeline_steps where timeline_id = t and stage in (7, 8) and on_date is not null) and (select bool_and(starts_on is null and ends_on is null) from public.timeline_stages where timeline_id = t and stage in (7, 8)), 'from Settle to Negotiate, no date yet on: segments off, no dates left');
  CHECK(public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb, 'a file still marked Under offer doesn''t suggest Conditions again');
  begin
    update public.property_timelines set snoozed = null where id = t;   -- going back also says "Not yet" to that sign; the rule must hold without it
    CHECK(public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb, 'nor once that "Not yet" has moved on to another sign');
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  begin
    perform public.agent_timeline_steps_restore(t); CHECK((select old_offer = (on_date is not null) and on_date is not null from public.timeline_steps where id = s1), 'steps taken off before it fell over carry that offer''s days too: back for Tim, never read by the seller');
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  REFUSED(perform public.agent_timeline_offer_fell(t, 5), 'once the home is at Conditions or Settle', 'the same offer falling over twice');
  perform public.agent_timeline_move(t, 7, null, null); update public.properties set stage = 'sold' where id = p;
  REFUSED(perform public.agent_timeline_offer_fell(t, 5, null, null, true), 'isn''t marked Under offer', 'putting back a file marked sold');
  update public.properties set stage = 'live' where id = p; j := public.agent_timeline_offer_fell(t, 5, null, null, true); CHECK(j->'file' = 'null'::jsonb and (j->>'stage')::int = 5, 'a file already back on the market is left as it is');

  -- 10. nothing else changed
  CHECK(fns_before = (select string_agg(q.proname || ':' || md5(pg_get_functiondef(q.oid)), ',' order by q.oid) from pg_proc q where q.pronamespace = 'public'::regnamespace and q.prokind = 'f' and not (q.proname = any (changed)) and not (q.proname = any (made))), 'every other function unchanged');
  CHECK(acl_before = (select string_agg(q.proname || ':' || coalesce(q.proacl::text, '') || ':' || q.prosecdef || ':' || coalesce(q.proconfig::text, '') || ':' || q.provolatile::text, ',' order by q.proname) from pg_proc q where q.pronamespace = 'public'::regnamespace and q.proname = any (changed)), 'the seven replaced ones keep their grants and settings');
  CHECK(trg_before = (select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || tgenabled::text || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) from pg_trigger where not tgisinternal and tgname <> 'timeline_steps_redated'), 'every other trigger unchanged');
  CHECK(pol_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q), 'every policy unchanged');
  CHECK(sig_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q), 'signatures unchanged');
  CHECK(ags_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q where q.address not similar to 'RB (7[0-9]) Rbprep Street, Rbvale'), 'agreements unchanged');
  CHECK(offers_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.offer_agreements q where q.property_id not in (select id from public.properties where address similar to 'RB (7[0-9]) Rbprep Street, Rbvale')), 'accepted offers unchanged');
  CHECK(props_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.properties q where q.address not similar to 'RB (7[0-9]) Rbprep Street, Rbvale'), 'no property file changed');

  raise exception 'ROLLBACK %', (case when bad = 0 then 'all as expected' else bad || ' WRONG' end) || E'\n' || replace(out, '; ', E'\n');
end $t$;
