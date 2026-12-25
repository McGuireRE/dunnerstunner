-- Rollback test for the Your campaign migration (086). Run with onboarding/tests/campaign-rollback.js, which puts the whole migration
-- inside the block (so one statement applies it, runs the checks and then raises, which undoes it all) and expands the two shorthands:
-- CHECK (condition, label) and REFUSED (statement, label). Nothing is kept.
-- Lower case reads as expected; a line in CAPITALS means a value was wrong or something that should have been refused was allowed; the
-- first line counts them.
-- Written to run as the practice run on LIVE too (once Tim says "ready", by the thread, never the builder; it reads
-- tests/campaign-practice.sql, this output kept in the repository). It reads what is already there only as counts and fingerprints, and
-- writes invented rows of its own inside the block (addresses "RB n Rbcampaign Street, Rbvale", names "Rb ..."), all undone by the final
-- raise. Nothing is emailed. It prints counts and true or false only: never a name, address or email from a real row.
do $t$
declare out text := ''; bad int := 0; j jsonb; j2 jsonb; n int; x text; rid uuid;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  ann text := '{"email":"rb-ann@example.com","sub":"44444444-4444-4444-4444-444444444411","role":"authenticated"}';
  bea text := '{"email":"rb-bea@example.com","sub":"44444444-4444-4444-4444-444444444412","role":"authenticated"}';
  stranger text := '{"email":"rb-cp-stranger@example.com","sub":"44444444-4444-4444-4444-444444444413","role":"authenticated"}';
  replaced constant text[] := array['ap_pri_answer', 'vendor_priorities_read', 'vendor_priorities_save', 'appraisal_doc_opens_due', 'appraisal_snapshot_build', 'timeline_state', 'vendor_timelines_mine', 'appraisal_event_mine', 'timeline_json', 'timeline_segment_put', 'agent_timelines_brief'];
  added constant text[] := array['ap_closer_button_old', 'ap_closer_button_new', 'ap_pri_shared', 'ap_pri_places', 'appraisal_changes_claim', 'agent_timeline_template_part', 'agent_campaign_part', 'agent_campaign_package', 'agent_campaign_share', 'agent_campaign_show', 'campaign_seller_view', 'vendor_campaign_read', 'agent_campaign_calendar_new', 'campaign_calendar_read',
    'timeline_segment_steps', 'agent_campaign_part_undo', 'campaign_extra_priced', 'campaign_extras_held', 'agent_campaign_calendar_told', 'campaign_person_off', 'campaign_buyers_before', 'agent_campaign_buyers_ok', 'campaign_same_or_slip'];
  fns_before text; trg_before text; pol_before text; ags_before text; sig_before text; qa_before text; snap_before text; sent_before text; oth_before text; tpl_before text; ev_before text; st_before text; build_before jsonb; own_words text; upd_before text; snap jsonb; fell jsonb; ids uuid[]; pc uuid; tc uuid;
  pa uuid; pb uuid; t uuid; tb uuid; a1 uuid; a2 uuid; a3 uuid; ch uuid; sn uuid; k1 text; k2 text; k3 text; old_btn constant text := 'You''re my preferred agent, let''s talk'; s8 text; td date; m int;
  idless constant text := '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|"calendar": "[^"]*"';   -- ids and keys are random, and can hold any digits
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'property_timelines' and column_name = 'campaign_shared_at') then raise exception 'STOPPED: Your campaign is already applied here'; end if;
  -- invented homes, one with two owners, and their appraisals: one with the standard button, one with Tim's own, one already sent
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('RB 1 Rbcampaign Street, Rbvale') returning id into pa;
  insert into public.properties (address) values ('RB 2 Rbcampaign Street, Rbvale') returning id into pb;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pa, 1, 'Rb Ann Rbowner', 'Rb Ann', 'rb-ann@example.com', 'owner', 'appraisal'), (pa, 2, 'Rb Bea Rbowner', 'Rb Bea', 'rb-bea@example.com', 'owner', 'appraisal');
  insert into public.appraisal_views (updated_at, property_id, title, address, status, setup, sections) values
    (now() - interval '3 days', pa, 'Rb one', 'RB 1 Rbcampaign Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'closer', jsonb_build_object('heading', 'Rb heading', 'button', old_btn)), jsonb_build_array(jsonb_build_object('type', 'para', 'text', 'Rb words'), jsonb_build_object('type', 'closer', 'heading', 'Rb heading', 'button', old_btn))) returning id into a1;
  insert into public.appraisal_views (property_id, title, address, status, setup, sections) values
    (pb, 'Rb two', 'RB 2 Rbcampaign Street, Rbvale', 'draft', '{"v":1,"closer":{"button":"Rb my own words"}}', '[{"type":"closer","button":"Rb my own words"}]') returning id into a2;
  insert into public.appraisal_views (property_id, title, address, status, setup, sections) values
    (pa, 'Rb sent', 'RB 1 Rbcampaign Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'closer', jsonb_build_object('button', old_btn)), jsonb_build_array(jsonb_build_object('type', 'closer', 'button', old_btn))) returning id into a3;
  update public.appraisal_views set status = 'sent' where id = a3;
  insert into public.appraisal_templates (updated_at, name, setup) values (now() - interval '3 days', 'Rb template', jsonb_build_object('v', 1, 'closer', jsonb_build_object('button', old_btn)));
  create temp table rb_when on commit drop as select id, updated_at from public.appraisal_views; create temp table rb_when_t on commit drop as select id, updated_at from public.appraisal_templates;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256, sent_at, sealed_at)
    values (a3, a3, pa, 1, jsonb_build_object('v', 1, 'look', 12, 'address', 'RB 1 Rbcampaign Street, Rbvale', 'sections', jsonb_build_array(jsonb_build_object('type', 'closer', 'button', old_btn))),
      '[{"email":"rb-ann@example.com","name":"Rb Ann"},{"email":"rb-bea@example.com","name":"Rb Bea"}]', 'rb-agent', repeat('a', 64), now(), now()) returning id into sn;
  ch := a3;
  select id into t from public.property_timelines where property_id = pa and closed_at is null;
  if t is null then t := public.timeline_start(pa, 'rb'); end if;
  build_before := public.appraisal_snapshot_build(a2, null);
  -- what must not change
  select string_agg(p.oid::text || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (replaced);
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ags_before from public.agreements q;
  select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into qa_before from public.qa_answers q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into snap_before from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sent_before from public.appraisal_views q where q.status = 'sent';
  select md5(coalesce(string_agg((to_jsonb(q) - 'updated_at')::text, '|' order by q.id), '')) into oth_before from public.appraisal_views q where q.status is distinct from 'sent' and position(old_btn in q.setup::text || q.sections::text) = 0;
  select md5(coalesce(string_agg((to_jsonb(q) - 'part')::text, '|' order by q.key), '')) into tpl_before from public.timeline_templates q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ev_before from public.appraisal_events q;
  select md5(coalesce(string_agg(public.timeline_state(q.id)::text, '|' order by q.id), '')) into st_before from public.property_timelines q;

  -- ── apply 086 ──
  execute $mig$__MIGRATION__$mig$;

  -- 1. nothing that was there changed
  CHECK((select string_agg(p.oid::text || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (replaced || added)) = fns_before, 'every other function as it was');
  CHECK((select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) from pg_trigger where not tgisinternal and tgname <> 'campaign_person_off') = trg_before, 'every trigger as it was, and none of its own left behind but the one on people taken off');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q) = pol_before, 'every policy as it was');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q) = ags_before, 'no agreement changed');
  CHECK((select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q) = sig_before, 'no signature changed');
  CHECK((select md5(coalesce(string_agg((to_jsonb(q) - 'first_at')::text, '|' order by q.id), '')) from public.qa_answers q) = qa_before and not exists (select 1 from public.qa_answers where first_at is not null), 'no answer changed, and none reads as just given');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q) = snap_before, 'no sealed copy changed');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q where q.status = 'sent') = sent_before, 'no sent appraisal changed');
  CHECK((select md5(coalesce(string_agg((to_jsonb(q) - 'updated_at')::text, '|' order by q.id), '')) from public.appraisal_views q where q.status is distinct from 'sent' and position(old_btn in q.setup::text || q.sections::text) = 0 and q.id <> a1 and position('Let''s plan your campaign' in q.setup::text || q.sections::text) = 0) = oth_before, 'no other appraisal changed');
  CHECK((select md5(coalesce(string_agg((to_jsonb(q) - 'part')::text, '|' order by q.key), '')) from public.timeline_templates q where q.updated_by <> 'your campaign') = tpl_before, 'no template he had changed, but for its part');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q) = ev_before, 'no event changed');
  CHECK((select md5(coalesce(string_agg(public.timeline_state(q.id)::text, '|' order by q.id), '')) from public.property_timelines q) = st_before, 'every timeline''s state reads as it did');
  CHECK((select count(*) from public.property_timelines where campaign_shared_at is not null or campaign_package is not null) = 0, 'nothing shared and no package made for any home');
  CHECK(not exists (select 1 from public.appraisal_views v join rb_when w using (id) where v.updated_at is distinct from w.updated_at) and not exists (select 1 from public.appraisal_templates v join rb_when_t w using (id) where v.updated_at is distinct from w.updated_at) and (select updated_at < now() - interval '2 days' from public.appraisal_views where id = a1) and (select updated_at < now() - interval '2 days' and setup->'closer'->>'button' = 'Let''s plan your campaign' from public.appraisal_templates where name = 'Rb template'), 'when he last changed each appraisal and template stays');
  CHECK((select count(*) from public.timeline_templates where updated_by = 'your campaign') = 11, 'eleven templates added');
  begin perform public.timeline_template_check('segment', to_jsonb(g)) from public.timeline_templates g where g.updated_by = 'your campaign'; exception when others then bad := bad + 1; out := out || 'A NEW TEMPLATE IS NOT RIGHT; '; end;

  -- 2. the button: the standard words take the new ones, his own stay, and a new copy is sealed with look 13
  CHECK((select setup->'closer'->>'button' = 'Let''s plan your campaign' and sections->1->>'button' = 'Let''s plan your campaign' and sections->1->>'heading' = 'Rb heading' from public.appraisal_views where id = a1), 'an unsent appraisal takes the new button');
  CHECK((select setup->'closer'->>'button' = 'Rb my own words' from public.appraisal_views where id = a2), 'his own button stays');
  j := public.appraisal_snapshot_build(a2, null);
  CHECK((build_before->'content'->>'look') = '12' and (j->'content'->>'look') = '13' and jsonb_set(j, '{content,look}', '12') = build_before, 'only the look number changes on a copy with his own button');
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'closer', 'button', '  You''re my preferred agent,  let''s talk ')) where id = a1;
  CHECK((select x1->>'button' from jsonb_array_elements(public.appraisal_snapshot_build(a1, null)->'content'->'sections') x1 where x1->>'type' = 'closer') = 'Let''s plan your campaign', 'the old standard button is sealed as the new one');
  CHECK(position('pri_' in public.appraisal_snapshot_build(a1, null)::text) = 0, 'no question goes into a sealed copy');

  -- 3. comments, and answering
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  j := public.vendor_priorities_save(sn, 'pri_prompt', '{"text":"Rb downsizing","comment":"Rb  by winter "}');
  j := public.vendor_priorities_read(sn);
  CHECK(j->'answers'->'pri_prompt'->>'comment' = 'Rb  by winter' and j->'answers'->'pri_prompt'->>'text' = 'Rb downsizing', 'a comment is kept with its answer');
  CHECK(not ((j->'set')::text like '%"counts"%') and j->'places'->>'pri_prompt' = 'heard' and j->'places'->>'pri_price' = 'price' and j->'places'->>'pri_date' = 'campaign' and j->'places'->>'pri_met_all' = 'close' and j->'places'->>'pri_deciders' = 'heard' and j->'places'->>'pri_most_or_sooner' = 'price' and j->'places'->>'pri_other_props' = 'close', 'each box''s place, and never the triangle');
  j := public.vendor_priorities_save(sn, 'pri_ready', '{"comment":"Rb only a comment"}');
  CHECK((public.vendor_priorities_read(sn)->'answers'->'pri_ready'->>'comment') = 'Rb only a comment', 'a comment on its own is kept');
  REFUSED(perform public.vendor_priorities_save(sn, 'pri_ready', jsonb_build_object('comment', repeat('x', 501))), 'a comment over 500 letters');
  REFUSED(perform public.vendor_priorities_save(sn, 'pri_ready', '{"comment":"  "}'), 'an empty answer');
  execute 'reset role';
  CHECK((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch) = 0, 'a first answer is not a change');
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  perform public.vendor_priorities_save(sn, 'pri_prompt', '{"text":"Rb downsizing, a bit more","comment":"Rb by winter"}');
  execute 'reset role';
  CHECK((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch) = 0, 'finishing a first answer within ten minutes is not a change');
  -- first given eleven minutes ago, and still being written: the ten minutes are counted from the first save, not the last
  update public.qa_answers set first_at = now() - interval '11 minutes' where source = 'appraisal_priorities' and question_key = 'pri_ready' and source_ref in (select id from public.appraisal_priorities where chain_id = ch);
  begin
    perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
    perform public.vendor_priorities_save(sn, 'pri_ready', '{"comment":"Rb only a comment, longer"}');
    execute 'reset role';
    if (select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch) = 1 then raise exception 'as expected'; end if;
    raise exception 'no note';
  exception when others then n := case when sqlerrm = 'as expected' then 1 else 0 end; end;
  CHECK(n = 1, 'eleven minutes after the first answer is a change, however lately it was last saved');
  -- an hour later
  update public.qa_answers set answered_at = now() - interval '1 hour', first_at = now() - interval '1 hour' where source = 'appraisal_priorities' and source_ref in (select id from public.appraisal_priorities where chain_id = ch);
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  perform public.vendor_priorities_save(sn, 'pri_prompt', '{"text":"Rb downsizing, a bit more","comment":"Rb by winter"}');
  execute 'reset role';
  CHECK((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch) = 0, 'saving the same words again is not a change');
  CHECK((select answered_at < now() - interval '50 minutes' from public.qa_answers where question_key = 'pri_prompt' and source = 'appraisal_priorities' and source_ref in (select id from public.appraisal_priorities where chain_id = ch)), 'and leaves the answer as it was');
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  perform public.vendor_priorities_save(sn, 'pri_prompt', '{"text":"Rb a new job"}');
  perform public.vendor_priorities_save(sn, 'pri_prompt', '{"text":"Rb a new job up north"}');
  perform public.vendor_priorities_save(sn, 'pri_ready', '{"choice":"Yes"}');
  execute 'reset role';
  select count(*), string_agg(detail::text, '') into n, x from public.appraisal_events where kind = 'answer_changed' and chain_id = ch;
  CHECK(n = 2 and x not like '%new job%' and x not like '%"Yes"%' and x like '%prompting%', 'two changed questions, two notes, and never the answer');
  CHECK(not exists (select 1 from jsonb_array_elements(public.appraisal_doc_opens_due()) d where d->>'snapshot_id' = sn::text), 'not due in the first ten minutes');
  CHECK(public.appraisal_changes_claim(sn, 'rb-ann@example.com') is null, 'and can''t be taken yet');
  -- ten minutes on (the notes themselves never change, so older ones are written for this)
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, at, detail) values (sn, ch, pa, 'answer_changed', 'rb-ann@example.com', now() - interval '11 minutes', '{"key":"pri_date","question":"Rb when"}');
  CHECK((select count(*) from jsonb_array_elements(public.appraisal_doc_opens_due()) d where d->>'snapshot_id' = sn::text) = 1, 'due ten minutes after the first, one line for the person');
  j := public.appraisal_changes_claim(sn, 'RB-Ann@example.com');
  CHECK(jsonb_array_length(j->'questions') = 3 and j->>'who' = 'Rb Ann' and j->>'property_id' = pa::text and j::text not like '%new job%', 'one email for all of them: the questions and who, never an answer');
  CHECK(public.appraisal_changes_claim(sn, 'rb-ann@example.com') is null and not exists (select 1 from jsonb_array_elements(public.appraisal_doc_opens_due()) d where d->>'snapshot_id' = sn::text), 'taken once');
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  perform public.vendor_priorities_save(sn, 'pri_ready', '{"choice":"Not sure yet"}');
  execute 'reset role';
  CHECK((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch and notified_at is null) = 1, 'a change after the email is a new one, even straight away');
  REFUSED(delete from public.appraisal_events where chain_id = ch, 'deleting a note');
  select id into n from public.appraisal_events where kind = 'answer_changed' and chain_id = ch and notified_at is null limit 1;
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  CHECK(not public.appraisal_event_mine(n), 'a changed answer isn''t hers to report: the ten-minute email carries it');
  execute 'reset role';

  -- 4. answered together: the seller sees it, and changing it leaves the shared one alone
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_priorities_in_person_save(a3, 'together', 'pri_price', '{"ticked":true,"comment":"Rb if it''s fair"}');
  perform public.agent_priorities_in_person_save(a3, 'together', 'pri_other_props', '{"choice":"No"}');
  execute 'reset role';
  perform set_config('request.jwt.claims', bea, true); execute 'set local role authenticated';
  j := public.vendor_priorities_read(sn);
  CHECK(j->'shared'->'pri_price'->>'comment' = 'Rb if it''s fair' and j->'answers' = '{}'::jsonb and position('new job' in j::text) = 0, 'an owner sees what they answered together, and never the other owner''s own');
  perform public.vendor_priorities_save(sn, 'pri_price', '{"ticked":true,"comment":"Rb if it''s fair"}');
  execute 'reset role';
  CHECK((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch and actor = 'rb-bea@example.com') = 0, 'agreeing with the shared answer is not a change');
  perform set_config('request.jwt.claims', bea, true); execute 'set local role authenticated';
  perform public.vendor_priorities_save(sn, 'pri_other_props', '{"choice":"Yes"}');
  j := public.vendor_priorities_read(sn);
  CHECK(j->'answers'->'pri_other_props'->>'choice' = 'Yes' and not (j->'shared' ? 'pri_other_props'), 'their own newer answer takes over on their page');
  execute 'reset role';
  CHECK((select count(*) from public.appraisal_events where kind = 'answer_changed' and chain_id = ch and actor = 'rb-bea@example.com') = 1, 'changing a shared answer is a change');
  CHECK((select a.value->>'choice' from public.qa_answers a join public.appraisal_priorities r on r.id = a.source_ref where r.chain_id = ch and r.together and a.question_key = 'pri_other_props') = 'No', 'the shared answer itself stays');
  update public.property_people set role = 'former' where property_id = pa and email = 'rb-bea@example.com';
  perform set_config('request.jwt.claims', bea, true); execute 'set local role authenticated';
  begin j := public.vendor_priorities_read(sn); exception when others then j := '{"shared":{}}'; end;
  execute 'reset role';
  CHECK(j->'shared' = '{}'::jsonb, 'no longer an owner: no shared answers');
  update public.property_people set role = 'owner' where property_id = pa and email = 'rb-bea@example.com';
  perform set_config('request.jwt.claims', stranger, true); execute 'set local role authenticated';
  REFUSED(perform public.vendor_priorities_read(sn), 'a stranger reading the answers');
  REFUSED(perform public.appraisal_changes_claim(sn, 'rb-ann@example.com'), 'a visitor taking the email');
  execute 'reset role';

  -- 5. the pickers, by the timeline's own rules
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  j := public.agent_campaign_part(t, 'market', 'deadline_4wk');
  CHECK((select segments @> '{deadline_4wk}' from public.property_timelines where id = t) and exists (select 1 from public.timeline_methods where timeline_id = t and method = 'deadline' and ended_on is null), 'a campaign template goes on, with its method');
  select id into rid from public.timeline_steps where timeline_id = t and title = 'First open home';
  perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', rid, 'title', 'Rb first open home, moved'));
  perform public.agent_timeline_step(t, '{"action":"add","stage":5,"title":"Rb my own step"}');
  j := public.agent_campaign_part(t, 'photos', 'twilight');
  CHECK((j->>'photos') = '1' and not exists (select 1 from public.timeline_steps where timeline_id = t and title = 'Photos and media') and exists (select 1 from public.timeline_steps where timeline_id = t and title = 'Twilight photos, lights on'), 'the photo plan takes the place of the plain photos step');
  CHECK((select removed_batch is null from public.property_timelines where id = t), 'and the timeline''s own last batch is left alone');
  j := public.agent_campaign_part(t, 'market', 'auction');
  CHECK((select segments @> '{auction,twilight}' and not (segments @> '{deadline_4wk}') from public.property_timelines where id = t) and (select count(*) from public.timeline_methods where timeline_id = t and ended_on is null and method = 'auction') = 1, 'swapping takes the old one off, method and all');
  CHECK(exists (select 1 from public.timeline_steps where timeline_id = t and title = 'Rb first open home, moved') and exists (select 1 from public.timeline_steps where timeline_id = t and title = 'Rb my own step') and not exists (select 1 from public.timeline_steps where timeline_id = t and title = 'Photos and media'), 'his own and changed steps stay, and the photo plan still stands');
  select md5(string_agg(starts_on::text || ends_on::text, ',' order by stage)) into x from public.timeline_stages where timeline_id = t;
  j := public.agent_campaign_part(t, 'settle', 'settlement_long');
  CHECK((select md5(string_agg(starts_on::text || ends_on::text, ',' order by stage)) from public.timeline_stages where timeline_id = t) is not distinct from x, 'a picker never moves a stage''s dates');
  j := public.agent_campaign_part(t, 'settle', null);
  CHECK((select not (segments @> '{settlement_long}') from public.property_timelines where id = t), 'and can be taken off');
  REFUSED(perform public.agent_campaign_part(t, 'settle', 'auction'), 'a template from another part');
  -- swapping, and Undo, with a hidden, a changed and a ticked step on the template
  execute 'reset role';
  j := public.agent_campaign_part(t, 'photos', null);
  CHECK((select count(*) from public.timeline_steps where timeline_id = t and title = 'Photos and media') = 1, 'no photo plan: the campaign''s plain photos step comes back, once');
  j := public.agent_campaign_part(t, 'market', null); j := public.agent_campaign_part(t, 'market', 'negotiation');
  select id into rid from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Your weekly report' order by position limit 1; perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', rid, 'hidden', true));
  select id into rid from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Goes live online'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', rid, 'title', 'Rb live at last'));
  select id into rid from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title like 'Your listing words%'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'tick', 'id', rid, 'done', true));
  select id into rid from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Second open home'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'remove', 'id', rid));
  snap := public.timeline_state(t); select count(*) into n from public.timeline_steps where timeline_id = t and segment = 'negotiation';
  j := public.agent_campaign_part(t, 'market', 'auction');
  CHECK((select count(*) from public.timeline_steps where timeline_id = t and segment = 'negotiation') = 3 and public.timeline_state(t) is distinct from snap, 'swapped: the hidden, changed and ticked steps stay');
  REFUSED(perform public.agent_campaign_part_undo(t, gen_random_uuid()), 'Undo of a pick that isn''t the last one'); REFUSED(perform public.agent_campaign_part_undo(t, null), 'Undo that doesn''t say which pick');
  j2 := public.agent_campaign_part_undo(t, (j->>'undo')::uuid);
  CHECK(public.timeline_state(t) = snap and (select campaign_undo is null from public.property_timelines where id = t), 'Undo: exactly what was there, the hidden one hidden, the changed one changed, the one he took off still off');
  REFUSED(perform public.agent_campaign_part_undo(t, (j->>'undo')::uuid), 'a second Undo');
  -- two devices: the other one picks after this one, so this one's Undo is refused and the other's is not
  j := public.agent_campaign_part(t, 'market', 'auction'); j2 := public.agent_campaign_part(t, 'photos', 'twilight'); x := public.timeline_state(t)::text;
  begin perform public.agent_campaign_part_undo(t, (j->>'undo')::uuid); s8 := 'undone'; exception when others then s8 := sqlerrm; end;
  CHECK(s8 like 'Another choice has been made since%' and public.timeline_state(t)::text = x and (j->>'undo') is distinct from (j2->>'undo'), 'one device''s Undo never takes back another device''s pick, and says so');
  j := public.agent_campaign_part(t, 'photos', 'twilight'); CHECK(j->'undo' = 'null'::jsonb, 'a pick that changes nothing has nothing to undo');
  perform public.agent_campaign_part_undo(t, (j2->>'undo')::uuid); CHECK((select segments @> '{auction}' and not (segments @> '{twilight}') from public.property_timelines where id = t), 'the last pick''s own Undo still works'); perform public.agent_campaign_part(t, 'market', null); perform public.agent_campaign_part(t, 'market', 'negotiation');
  j := public.agent_campaign_part(t, 'market', 'auction'); j := public.agent_campaign_part(t, 'market', 'negotiation');
  CHECK((select count(*) from public.timeline_steps where timeline_id = t and segment = 'negotiation') = 9 and (select count(*) from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Your weekly report' and hidden) = 1
    and (select count(*) from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Your weekly report') = 2 and not exists (select 1 from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title = 'Goes live online')
    and (select count(*) from public.timeline_steps where timeline_id = t and segment = 'negotiation' and title like 'Your listing words%') = 1, 'the template chosen again: a hidden, changed or ticked step is neither doubled nor brought back');
  j := public.agent_campaign_part(t, 'market', 'auction');
  perform public.agent_timeline_step(t, '{"action":"add","stage":5,"title":"Rb added since"}'); snap := public.timeline_state(t);
  REFUSED(perform public.agent_campaign_part_undo(t, (j->>'undo')::uuid), 'Undo once something else has changed');
  CHECK(public.timeline_state(t) = snap and position('campaign_undo' in public.agent_timeline_get(pa)::text) = 0, 'and then nothing moves, and what Undo keeps isn''t sent to his screens');
  -- the timeline's own Templates sheet, by the same rule
  j := public.agent_timeline_segment(t, 'conditions', true); select id into rid from public.timeline_steps where timeline_id = t and segment = 'conditions' order by position limit 1; select count(*) into n from public.timeline_steps where timeline_id = t and segment = 'conditions';
  perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', rid, 'hidden', true));
  perform public.agent_timeline_segment(t, 'conditions', false); perform public.agent_timeline_segment(t, 'conditions', true);
  CHECK((select count(*) from public.timeline_steps where timeline_id = t and segment = 'conditions') = n and (select hidden from public.timeline_steps where id = rid), 'the Templates sheet no longer doubles a hidden step either');
  perform public.agent_timeline_segment(t, 'conditions', false); perform public.agent_timeline_step(t, jsonb_build_object('action', 'remove', 'id', rid));
  -- a home part way through its campaign, and one that comes back months later (its own home, each case undone again)
  td := public.timeline_today(); insert into public.properties (address) values ('RB 3 Rbcampaign Street, Rbvale') returning id into pc;
  tc := public.timeline_start(pc, 'rb'); update public.property_timelines set stage = 5 where id = tc;
  update public.timeline_stages set starts_on = td - 40, ends_on = td - 11 where timeline_id = tc and stage = 4; update public.timeline_stages set starts_on = td - 10, ends_on = td + 18 where timeline_id = tc and stage = 5;
  perform public.agent_campaign_part(tc, 'market', 'deadline_4wk'); update public.timeline_steps set done_at = on_date::timestamptz + interval '12 hours' where timeline_id = tc and on_date < td;
  select count(*) into n from public.timeline_steps where timeline_id = tc and done_at is not null; select count(*) into m from public.timeline_steps where timeline_id = tc;
  CHECK(n = 5 and m = 12, 'a campaign under way: five of its twelve steps ticked');
  perform public.agent_campaign_part(tc, 'market', null); j := public.agent_campaign_part(tc, 'market', 'deadline_4wk');
  CHECK((j->>'steps')::int = 7 and (select count(*) = 12 and count(done_at) = 5 from public.timeline_steps where timeline_id = tc), 'off and straight back on: nothing is doubled');
  begin
    -- preparation ended four days later than planned, one step moved by hand to the day before and ticked, one ticked ahead of its day, and the Negotiate step ticked
    update public.timeline_stages set ends_on = td - 7 where timeline_id = tc and stage = 4;
    update public.timeline_steps set on_date = on_date - 1, edited = true where timeline_id = tc and title = 'First open home'; update public.timeline_steps set done_at = now() where timeline_id = tc and (stage = 6 or title = 'Second open home');
    perform public.agent_campaign_part(tc, 'market', null); perform public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    CHECK((select count(*) = 12 and count(done_at) = 7 from public.timeline_steps where timeline_id = tc), 'nor when a stage ended late, he moved one himself, ticked one ahead, or ticked the one with no date');
    perform public.agent_timeline_clear_steps(tc); perform public.agent_timeline_segment(tc, 'deadline_4wk', true);
    CHECK((select count(*) = 12 and count(done_at) = 7 from public.timeline_steps where timeline_id = tc), 'nor after Clear all steps, from the Templates sheet');
    -- the deadline moved two weeks out after it was ticked: the new one is still to come
    update public.timeline_steps set done_at = now(), on_date = td - 1 where timeline_id = tc and title = 'Deadline closes'; perform public.agent_campaign_part(tc, 'market', null); perform public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    CHECK((select count(*) = 2 and count(done_at) = 1 and max(on_date) filter (where done_at is null) = td + 18 from public.timeline_steps where timeline_id = tc and title = 'Deadline closes'), 'a deadline that passed and was set again goes in for its new day');
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  -- everything ticked, a third of a year ago; one hidden and one changed that were never ticked
  update public.timeline_steps set done_at = coalesce(on_date, td - 2)::timestamptz + interval '12 hours' where timeline_id = tc; update public.timeline_steps set done_at = null, hidden = true, edited = true where timeline_id = tc and title = 'Third open home';
  update public.timeline_steps set on_date = on_date - 120, done_at = done_at - interval '120 days' where timeline_id = tc; update public.timeline_stages set starts_on = starts_on - 120, ends_on = ends_on - 120 where timeline_id = tc and stage in (4, 5);
  begin
    -- its new dates first, then the template
    update public.property_timelines set stage = 4 where id = tc; update public.timeline_stages set starts_on = td + 3, ends_on = td + 20 where timeline_id = tc and stage = 4; update public.timeline_stages set starts_on = td + 21, ends_on = td + 49 where timeline_id = tc and stage = 5;
    perform public.agent_campaign_part(tc, 'market', null); j := public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    CHECK((j->>'steps')::int = 11 and (select count(*) = 11 and min(on_date) = td + 15 and max(on_date) = td + 49 from public.timeline_steps where timeline_id = tc and done_at is null and not edited)
      and (select count(*) from public.timeline_steps where timeline_id = tc and done_at is not null) = 11 and (select count(*) from public.timeline_steps where timeline_id = tc and title = 'Third open home') = 1, 'a home that comes back months later gets the template''s steps again on their new days, the old ticked ones stay, and the hidden one stays as it was');
    perform public.agent_campaign_part(tc, 'market', null); perform public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    CHECK((select count(*) from public.timeline_steps where timeline_id = tc) = 23, 'and once more, still not doubled');
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  begin
    -- the other way round, as the plan sheet does it and as the page reads from the top: the template first, on the old dates, then the new dates
    update public.property_timelines set stage = 4 where id = tc; update public.timeline_stages set ends_on = null where timeline_id = tc and stage = 4;
    perform public.agent_campaign_part(tc, 'market', null); j := public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    perform public.agent_timeline_dates(tc, jsonb_build_array(jsonb_build_object('stage', 4, 'starts_on', td + 3, 'ends_on', td + 20), jsonb_build_object('stage', 5, 'starts_on', td + 21, 'ends_on', td + 49)));
    CHECK((j->>'steps')::int = 11 and (select count(*) = 11 and min(on_date) = td + 15 and max(on_date) = td + 49 from public.timeline_steps where timeline_id = tc and done_at is null and not edited), 'the same when the template goes on before the new dates');
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  begin
    -- never moved off Campaign, its end four months gone: the campaign's own steps, not the preparation it has been through
    perform public.agent_campaign_part(tc, 'market', null); j := public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    CHECK((j->>'steps')::int = 9 and (select count(*) from public.timeline_steps where timeline_id = tc and stage = 4) = 2, 'and when it was never moved off On the market');
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  begin
    -- a whole-home template: applied, everything ticked, cleared, and applied again for the next time; then Nurture by itself
    perform public.agent_campaign_part(tc, 'market', null); delete from public.timeline_steps where timeline_id = tc; update public.property_timelines set segments = '{}', stage = 3 where id = tc;
    update public.timeline_stages set starts_on = td - 300, ends_on = td - 250 where timeline_id = tc and stage in (1, 2); update public.timeline_stages set starts_on = td - 100 + stage, ends_on = td - 95 + stage where timeline_id = tc and stage in (7, 8);
    j := public.agent_timeline_whole(tc, 'residential'); m := (j->>'steps')::int; update public.timeline_steps set done_at = coalesce(on_date, td - 100)::timestamptz + interval '12 hours' where timeline_id = tc;
    select count(*) into n from public.timeline_steps where timeline_id = tc and segment = 'nurture';
    perform public.agent_timeline_clear_steps(tc); j := public.agent_timeline_whole(tc, 'residential');
    CHECK(n > 0 and m > n and (j->>'steps')::int = m - n and not exists (select 1 from public.timeline_steps where timeline_id = tc and segment = 'nurture' and done_at is null), 'a whole-home template again: every part still to come goes in, and the nurture he has been through isn''t doubled');
    update public.property_timelines set stage = 2 where id = tc; update public.timeline_stages set starts_on = td, ends_on = null where timeline_id = tc and stage in (1, 2);
    perform public.agent_timeline_segment(tc, 'nurture', false); j := public.agent_timeline_segment(tc, 'nurture', true);
    CHECK((j->>'steps')::int = n and (select count(*) from public.timeline_steps where timeline_id = tc and segment = 'nurture') = 2 * n, 'Nurture again from today: all of its steps, on their new days');
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  -- "Photos and media" after both templates go off and on, and the timeline's own last batch, which the pickers never touch
  update public.property_timelines set removed_batch = '{"why":"rb","fell":{"rb":1}}' where id = t;
  for i in 1..2 loop
    perform public.agent_campaign_part(t, 'market', 'deadline_4wk'); perform public.agent_campaign_part(t, 'photos', 'twilight'); perform public.agent_campaign_part(t, 'market', null); perform public.agent_campaign_part(t, 'photos', null);
  end loop;
  perform public.agent_campaign_part(t, 'photos', 'day_shoot'); perform public.agent_campaign_part(t, 'market', 'deadline_4wk'); perform public.agent_campaign_part(t, 'photos', null);
  CHECK((select count(*) from public.timeline_steps where timeline_id = t and title = 'Photos and media' and not (segment = 'negotiation')) = 1, 'the plain photos step is there once, however often both go off and on');
  CHECK((select removed_batch = '{"why":"rb","fell":{"rb":1}}' from public.property_timelines where id = t), 'and what "Put them back" and "Offer fell over" hold is untouched');
  update public.property_timelines set removed_batch = null where id = t; execute 'set local role authenticated';
  REFUSED(perform public.agent_campaign_part(t, 'nope', null), 'a part that isn''t one');
  perform public.agent_timeline_template_part('conditions', 'settle');
  CHECK((select part from public.timeline_templates where key = 'conditions') = 'settle', 'he can put a template under a part');
  REFUSED(perform public.agent_timeline_template_part('residential', 'market'), 'a whole-home template under a part');

  -- 6. the package, and sharing
  j := public.agent_campaign_package(t, '{"pkg":"premium","band":"tm_mid","items":{"tm_mid":1,"m_pv":1,"star4":2},"extras":[{"name":"Rb extra","price":"$450"},{"name":"Rb flag, $85","price":""},{"name":"Rb set up fee","price":""}],"quoted":{"community":"$300"},"override":"$5,900","private":"Rb secret"}', null);
  CHECK(j->'package'->'items'->>'star4' = '2' and j->'package'->>'override' = '$5,900' and not (j->'package' ? 'private'), 'the package is kept, and nothing else with it');
  REFUSED(perform public.agent_campaign_package(t, '{"items":{"m_pv":"one"}}', j->'package'), 'a package that isn''t one');
  -- two devices: the second had read it before the first saved
  j2 := public.agent_campaign_package(t, '{"items":{"m_pv":1}}', null);
  CHECK(j2->>'ok' = 'false' and j2->>'stale' = 'true' and j2->'package' = j->'package' and j->'held' = '["Rb flag, $85","Rb set up fee"]' and (select campaign_package = j->'package' from public.property_timelines where id = t), 'a save from a screen that hadn''t seen the newer package is refused, and the newer one comes back');
  CHECK(public.agent_campaign_package(t, j->'package', null)->>'ok' = 'true', 'the same one sent twice is fine');
  execute 'reset role';
  -- the one list of names, with the browser's (tests/campaign-extras-cases.js); a wrong one is named
  select string_agg(v, ' | ') into x from unnest(__HELD__) v where not public.campaign_extra_priced(v); if x is not null then out := out || 'SHOWN THAT SHOULD BE HELD: ' || x || '; '; end if;
  CHECK(x is null, 'a name with a price, a percentage or a fee in it, or a number that could be one, is held back');
  select string_agg(v, ' | ') into x from unnest(__SHOWN__) v where public.campaign_extra_priced(v); if x is not null then out := out || 'HELD THAT SHOULD BE SHOWN: ' || x || '; '; end if;
  CHECK(x is null and not public.campaign_extra_priced(null), 'and a count, a size, a length of time or a plain name isn''t');
  execute 'set local role authenticated';
  s8 := regexp_replace(public.agent_campaign_show(pa)::text, idless, '', 'g');
  CHECK(s8 like '%Rb extra%' and s8 not like '%450%' and s8 not like '%5,900%' and s8 not like '%300%', 'what they''d see names the items and never a price');
  j := public.agent_campaign_show(pa);
  CHECK(j->'package' = '{"pkg":"premium","items":{"tm":1,"m_pv":1,"star4":2},"extras":[{"name":"Rb extra"}]}' and position('tm_mid' in (j->'package')::text) = 0, 'nor the price band, the Trade Me line that gives it away, or an extra named with a price');
  CHECK(j->'tim'->'extras_held' = '["Rb flag, $85","Rb set up fee"]', 'and Tim is told which extras are held back');
  execute 'reset role';
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  REFUSED(perform public.vendor_campaign_read(pa), 'a seller before it is shared');
  CHECK((select (e->>'campaign')::boolean from jsonb_array_elements(public.vendor_timelines_mine()) e where e->>'property_id' = pa::text) is false, 'their own page says it isn''t shared');
  CHECK(public.vendor_priorities_read(sn)->'campaign' = 'null'::jsonb, 'and the appraisal''s button has nothing to open yet');
  REFUSED(perform public.agent_campaign_share(t, true), 'a seller sharing it themselves');
  REFUSED(perform public.agent_campaign_part_undo(t, null), 'a seller undoing a pick'); REFUSED(perform public.agent_campaign_buyers_ok(t, true), 'a seller passing the buyer plan');
  REFUSED(perform public.agent_campaign_package(t, null, null), 'a seller changing the package');
  REFUSED(perform public.agent_campaign_show(pa), 'a seller at Tim''s door');
  execute 'reset role';
  CHECK((select count(*) from public.campaign_calendars) = 0, 'no calendar link before it is shared');
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  CHECK(public.agent_campaign_show(pa)->'calendar' = 'null'::jsonb, 'nor for Tim');
  REFUSED(perform public.agent_campaign_calendar_new(t), 'a new link before it is shared');
  execute 'reset role';
  -- a plan from before this round of owners began, as the property's own row still holds it
  insert into public.buyer_plans (property_id, shots, private_note, vision, created_at) values (pa, '["Rb earlier owner''s own words"]', '', 'Rb vision', now() - interval '3 days');
  update public.property_people set created_at = now() - interval '9 days' where property_id = pa;
  CHECK(public.agent_campaign_show(pa)->'shots' = '["Rb earlier owner''s own words"]' and (public.agent_campaign_show(pa)->'tim'->>'buyers_before') = 'false', 'the first round''s own plan shows');
  begin
    update public.properties set cycle_at = now() - interval '1 day' where id = pa;
    select id into tb from public.property_timelines where property_id = pa and closed_at is null;
    perform public.agent_campaign_share(tb, true);
    j := public.agent_campaign_show(pa); perform set_config('request.jwt.claims', ann, true); j2 := public.vendor_campaign_read(pa); perform set_config('request.jwt.claims', agent, true);
    n := case when tb <> t and j->'shots' = '[]' and j2->'shots' = '[]' and position('earlier owner' in j2::text) = 0 and not (j2 ? 'tim') and j->'tim'->>'buyers_before' = 'true' and j->'tim'->>'shots_held' = '1' then 1 else 0 end;
    perform public.agent_campaign_buyers_ok(tb, true); j := public.agent_campaign_show(pa);
    n := n + case when jsonb_array_length(j->'shots') = 1 and j->'tim'->>'buyers_before' = 'false' then 2 else 0 end;
    update public.property_people set role = 'former' where property_id = pa and email = 'rb-bea@example.com'; j := public.agent_campaign_show(pa);
    n := n + case when j->'shots' = '[]' and j->'tim'->>'buyers_before' = 'true' then 4 else 0 end;
    raise exception 'done %', n;
  exception when others then x := sqlerrm; end;
  CHECK(x in ('done 1', 'done 3', 'done 5', 'done 7'), 'a new round never sees the earlier owners'' shot list, and Tim is told how many shots are held');
  CHECK(x in ('done 2', 'done 3', 'done 6', 'done 7'), 'until he says it is right for these owners');
  CHECK(x in ('done 4', 'done 5', 'done 6', 'done 7'), 'and an owner taken off asks him again');
  begin
    update public.property_people set role = 'former' where property_id = pa; insert into public.property_people (property_id, position, legal_name, email, role, source) values (pa, 3, 'Rb Cat Rbowner', 'rb-cat@example.com', 'owner', 'appraisal');
    x := public.agent_campaign_show(pa)->>'shots'; raise exception 'undo';
  exception when others then null; end;
  CHECK(x = '[]', 'nor do owners swapped over without a new round being started');
  -- one case each, undone again: w what was done to the file, and whether the plan is still these owners' own. Ann and Bea were its owners when it was started
  declare c record; got text; k uuid; begin
    for c in select * from (values
        ('both rows typed over', false, 'update public.property_people set legal_name = ''Rb Cat Newhome'', email = ''rb-cat@example.com'' where id = $1; update public.property_people set legal_name = ''Rb Dan Newhome'', email = ''rb-dan@example.com'' where id = $2'),
        ('one row typed over, the other set aside', false, 'update public.property_people set legal_name = ''Rb Cat Newhome'', email = ''rb-cat@example.com'' where id = $1; update public.property_people set role = ''former'' where id = $2'),
        ('typed over in two goes, the name first', false, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Cat Newhome'' where id = $1; update public.property_people set email = ''rb-cat@example.com'' where id = $1'),
        ('typed over with no email to go by', false, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set email = '''' where id = $1; update public.property_people set legal_name = ''Rb Cat Newhome'' where id = $1'),
        ('all new, with a helper there from the start', false, 'insert into public.property_people (property_id, position, legal_name, email, role, source, created_at) select property_id, 3, ''Rb Helper'', ''rb-helper@example.com'', ''contact'', ''appraisal'', now() - interval ''9 days'' from public.property_people where id = $1; update public.property_people set role = ''former'' where id in ($1, $2); insert into public.property_people (property_id, position, legal_name, email, role, source) select property_id, 4, ''Rb Cat Newhome'', ''rb-cat@example.com'', ''owner'', ''appraisal'' from public.property_people where id = $1'),
        ('a helper made the owner since', false, 'update public.property_people set role = ''former'' where id = $1; update public.property_people set role = ''contact'' where id = $2; update public.property_people set role = ''owner'' where id = $2'),
        ('one row typed over, the other owner still here', true, 'update public.property_people set legal_name = ''Rb Cat Newhome'', email = ''rb-cat@example.com'' where id = $1'),
        ('a new owner joins', true, 'insert into public.property_people (property_id, position, legal_name, email, role, source) select property_id, 4, ''Rb Cat Newhome'', ''rb-cat@example.com'', ''owner'', ''appraisal'' from public.property_people where id = $1'),
        ('slips put right in the name and the email together', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Ann Rbownr'', email = ''rb-nan@example.com'' where id = $1'),
        ('a middle name, and a new email', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Jane Rbowner'', email = ''rb-new@example.com'' where id = $1'),
        ('a new surname, the same email', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Ann Married'' where id = $1'),
        ('an email filled in', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set email = '''' where id = $1; update public.property_people set email = ''rb-other@example.com'' where id = $1')
      ) v(what, theirs, sq) loop
      begin
        for x in select regexp_split_to_table(replace(replace(c.sq, '$1', quote_literal((select id from public.property_people where property_id = pa and email = 'rb-ann@example.com'))), '$2', quote_literal((select id from public.property_people where property_id = pa and email = 'rb-bea@example.com'))), '; ') loop execute x; end loop;
        j := public.agent_campaign_show(pa); got := case when (j->'tim'->>'buyers_before') = 'false' and jsonb_array_length(j->'shots') = 1 then 'theirs' when (j->'tim'->>'buyers_before') = 'true' and j->'shots' = '[]' then 'earlier' else 'neither' end;
        -- a plan started after all that is theirs, whoever is there now
        update public.buyer_plans set created_at = clock_timestamp() + interval '1 second' where property_id = pa; if (public.agent_campaign_show(pa)->'tim'->>'buyers_before') <> 'false' then got := got || ', and a new plan is held'; end if;
        raise exception 'undo';
      exception when others then if sqlerrm <> 'undo' then got := sqlerrm; end if; end;
      if got = (case when c.theirs then 'theirs' else 'earlier' end) then out := out || c.what || ': ' || got || '; '; else bad := bad + 1; out := out || upper(c.what) || ' IS WRONG (' || got || '); '; end if;
    end loop;
    -- his word for it is asked for again once the row is someone else's, and kept through a slip put right
    begin
      update public.property_people set role = 'former' where property_id = pa and email = 'rb-bea@example.com'; perform public.agent_campaign_buyers_ok(t, true); update public.property_timelines set campaign_owner_new = '{}' where id = t;
      update public.property_people set legal_name = 'Rb Ann Rbownr', email = 'rb-nan@example.com' where property_id = pa and email = 'rb-ann@example.com'; n := case when (select campaign_buyers_ok_at is not null from public.property_timelines where id = t) then 1 else 0 end;
      update public.property_people set legal_name = 'Rb Cat Newhome', email = 'rb-cat@example.com' where property_id = pa and email = 'rb-nan@example.com'; n := n + case when (select campaign_buyers_ok_at is null from public.property_timelines where id = t) then 2 else 0 end;
      x := (select campaign_owner_new::text from public.property_timelines where id = t); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then n := -1; end if; end;
    CHECK(n = 3 and position('Rb ' in x) = 0 and position('rb-' in x) = 0, 'his word is kept through a slip put right and asked for again after a new owner, and only times are kept, no name or email');
    CHECK(position('campaign_owner_new' in public.agent_timeline_get(pa)::text) = 0 and position('campaign_owner_new' in public.timeline_state(t)::text) = 0, 'and none of it reaches his screens or spoils an Undo');
  end;
  delete from public.buyer_plans where property_id = pa;
  insert into public.buyer_plans (property_id, shots, private_note, vision) values (pa, '["Rb the deck at five o''clock"]', 'Rb private', 'Rb vision');
  update public.timeline_steps set hidden = true where timeline_id = t and title = 'Rb my own step';
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_share(t, true); perform public.agent_campaign_share(t, true);
  execute 'reset role';
  CHECK((select count(*) from public.property_events where property_id = pa and kind = 'campaign_shared') = 1, 'sharing is noted once');
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  j := public.vendor_campaign_read(pa);
  CHECK(public.vendor_priorities_read(sn)->>'campaign' = pa::text, 'the appraisal''s button now has the campaign to open');
  CHECK(j->'shots'->>0 = 'Rb the deck at five o''clock' and j->>'shared' = 'true' and j->'package'->'items'->>'m_pv' = '1', 'shared: the shot list and what is in the package');
  s8 := regexp_replace(j::text, idless, '', 'g');
  CHECK(j::text not like '%Rb private%' and j::text not like '%Rb vision%' and j::text not like '%Rb my own step%' and s8 not like '%450%' and j::text not like '%downsizing%' and j::text not like '%corners%', 'never a private note, a hidden step, a price or an answer');
  k1 := j->>'calendar';
  CHECK((j - 'shots' - 'package' - 'shared' - 'calendar') = public.vendor_timeline_read(pa), 'the dates and steps are exactly their timeline''s');
  CHECK((select (e->>'campaign')::boolean from jsonb_array_elements(public.vendor_timelines_mine()) e where e->>'property_id' = pa::text), 'and their own page says so');
  execute 'reset role';
  perform set_config('request.jwt.claims', stranger, true); execute 'set local role authenticated';
  REFUSED(perform public.vendor_campaign_read(pa), 'a stranger');
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon';
  REFUSED(perform public.vendor_campaign_read(pa), 'a visitor');
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  CHECK(public.agent_campaign_show(pa)->>'calendar' = k1, 'Tim and the sellers have the same calendar link');
  execute 'reset role';

  -- 7. the calendar link (section 5): made on sharing, only the timeline's own answer, replaced, and gone when sharing stops
  CHECK(k1 ~ '^[A-Za-z0-9_-]{43}$' and length(decode(translate(k1, '-_', '+/') || '=', 'base64')) = 32, 'the key is 256 random bits');
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  j2 := public.vendor_timeline_read(pa);
  REFUSED(perform public.campaign_calendar_read(k1), 'a seller at the calendar app''s door');
  REFUSED(perform public.agent_campaign_calendar_new(t), 'a seller making a new link');
  REFUSED(perform 1 from public.campaign_calendars, 'a seller reading the keys');
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon';
  REFUSED(perform public.campaign_calendar_read(k1), 'a visitor at the calendar app''s door');
  REFUSED(perform public.agent_campaign_calendar_new(t), 'a visitor making a new link');
  REFUSED(perform 1 from public.campaign_calendars, 'a visitor reading the keys');
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  REFUSED(perform public.campaign_calendar_read(k1), 'Tim at the calendar app''s door');
  REFUSED(perform 1 from public.campaign_calendars, 'Tim reading the keys');
  CHECK(position(k1 in public.agent_timeline_get(pa)::text) = 0, 'the key is not in the timeline his screens read');
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true); execute 'set local role service_role';
  j := public.campaign_calendar_read(k1);
  CHECK(j = j2 and j::text like '%Rb first open home, moved%', 'the key gives exactly what the seller''s own timeline gives');
  CHECK(j::text not like '%Rb my own step%' and j::text not like '%Rb the deck%' and j::text not like '%Rb extra%' and position(k1 in j::text) = 0, 'nothing hidden, no shot list, no package, and not the key itself');
  CHECK(public.campaign_calendar_read(null) is null and public.campaign_calendar_read('') is null and public.campaign_calendar_read(repeat('A', 43)) is null and public.campaign_calendar_read(lower(k1)) is null, 'not a key, or not the right one: nothing');
  REFUSED(perform 1 from public.campaign_calendars, 'the service role reading the keys');
  execute 'reset role';
  update public.timeline_steps set hidden = true where timeline_id = t and title = 'Rb first open home, moved';
  execute 'set local role service_role';
  CHECK(public.campaign_calendar_read(k1)::text not like '%Rb first open home, moved%', 'a step he hides goes from the calendar');
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  k2 := public.agent_campaign_calendar_new(t)->>'calendar';
  CHECK(k2 ~ '^[A-Za-z0-9_-]{43}$' and k2 <> k1 and public.agent_campaign_show(pa)->>'calendar' = k2, 'he can make a new link');
  perform public.agent_campaign_share(t, true);
  CHECK(public.agent_campaign_show(pa)->>'calendar' = k2, 'sharing what is already shared leaves the link alone');
  execute 'reset role';
  execute 'set local role service_role';
  CHECK(public.campaign_calendar_read(k1) is null and public.campaign_calendar_read(k2) is not null, 'and the old one stops at once');
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_share(t, false);
  execute 'reset role';
  execute 'set local role service_role';
  CHECK(public.campaign_calendar_read(k2) is null, 'stop sharing: the link stops');
  execute 'reset role';
  CHECK((select count(*) from public.campaign_calendars) = 0, 'and nothing of it is kept');
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_share(t, true); k3 := public.agent_campaign_show(pa)->>'calendar';
  execute 'reset role';
  execute 'set local role service_role';
  CHECK(k3 not in (k1, k2) and public.campaign_calendar_read(k1) is null and public.campaign_calendar_read(k2) is null and public.campaign_calendar_read(k3) is not null, 'shared again: a new link, and the old ones stay dead');
  execute 'reset role';
  CHECK(not exists (select 1 from public.property_events e where e.property_id = pa and (position(k1 in e.detail::text) > 0 or position(k2 in e.detail::text) > 0 or position(k3 in e.detail::text) > 0)) and (select count(*) from public.property_events where property_id = pa and kind = 'campaign_calendar_new') = 1, 'a new link is noted once, and no key is in the history');
  -- an owner taken off the file: the link everyone had stops at once, and Tim is told once
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  CHECK(public.agent_campaign_show(pa)->'tim'->'link_off_at' = 'null'::jsonb, 'nobody has been taken off yet');
  update public.property_people set phone = '021 000 000', legal_name = 'Rb Bea Rbowner-Smith' where property_id = pa and email = 'rb-bea@example.com';
  update public.property_people set email = 'rb-bea2@example.com' where property_id = pa and email = 'rb-bea@example.com'; update public.property_people set email = 'rb-bea@example.com' where property_id = pa and email = 'rb-bea2@example.com';
  CHECK(public.agent_campaign_show(pa)->>'calendar' = k3, 'a corrected name, phone or email leaves the link alone');
  update public.property_people set role = 'former' where property_id = pa and email = 'rb-bea@example.com';
  j := public.agent_campaign_show(pa); k2 := j->>'calendar';
  CHECK(k2 is not null and k2 <> k3 and j->'tim'->>'link_off_at' is not null and (select b->>'link_off_at' is not null from jsonb_array_elements(public.agent_timelines_brief(array[pa])) b), 'taken off: a new link, and Tim''s page and his Home say so');
  execute 'reset role'; execute 'set local role service_role';
  CHECK(public.campaign_calendar_read(k3) is null and public.campaign_calendar_read(k2) is not null, 'the link she had opens nothing from that moment');
  execute 'reset role';
  CHECK((select count(*) from public.property_events where property_id = pa and kind = 'campaign_calendar_new' and detail->>'why' = 'owner_off' and position(k2 in detail::text) = 0) = 1, 'noted in the history, without the key');
  perform set_config('request.jwt.claims', bea, true); execute 'set local role authenticated';
  REFUSED(perform public.vendor_campaign_read(pa), 'someone taken off opening the page'); REFUSED(perform public.agent_campaign_calendar_told(t), 'a seller clearing Tim''s note');
  execute 'reset role'; perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  CHECK(public.vendor_campaign_read(pa)->>'calendar' = k2 and position('link_off_at' in public.vendor_campaign_read(pa)::text) = 0, 'the others find the new one on their page');
  execute 'reset role'; perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_calendar_told(t);
  CHECK(public.agent_campaign_show(pa)->'tim'->'link_off_at' = 'null'::jsonb and public.agent_campaign_show(pa)->>'calendar' = k2, 'told: the note goes and the link stays');
  update public.property_people set role = 'owner' where property_id = pa and email = 'rb-bea@example.com';
  CHECK(public.agent_campaign_show(pa)->>'calendar' = k2, 'putting her back changes nothing');
  delete from public.property_people where property_id = pa and email = 'rb-bea@example.com';
  execute 'reset role';
  k3 := public.agent_campaign_show(pa)->>'calendar'; CHECK(k3 <> k2, 'deleted instead of set aside: the same');
  -- a home that is sold on: the next round of owners never opens the last one's
  perform public.timeline_start(pb, 'rb'); select id into tb from public.property_timelines where property_id = pb and closed_at is null;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_share(tb, true); k1 := public.agent_campaign_show(pb)->>'calendar';
  execute 'reset role';
  CHECK(k1 <> k3 and public.campaign_calendar_read(k1)->>'property_id' = pb::text and public.campaign_calendar_read(k3)->>'property_id' = pa::text, 'each home has its own link');
  update public.property_timelines set closed_at = now() where id = tb;
  CHECK(public.campaign_calendar_read(k1) is null, 'a closed round''s link opens nothing');

  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_share(t, false);
  execute 'reset role';
  perform set_config('request.jwt.claims', ann, true); execute 'set local role authenticated';
  REFUSED(perform public.vendor_campaign_read(pa), 'a seller once it is no longer shared');
  execute 'reset role';

  raise exception 'ROLLBACK % wrong. %', bad, out;
end $t$;
