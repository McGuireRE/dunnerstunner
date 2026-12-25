-- Rollback test for the Your campaign migration (098). Run with onboarding/tests/campaign-rollback.js, which puts the whole migration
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
  replaced constant text[] := array['ap_pri_answer', 'vendor_priorities_read', 'vendor_priorities_save', 'appraisal_doc_opens_due', 'appraisal_snapshot_build', 'timeline_state', 'vendor_timelines_mine', 'appraisal_event_mine', 'timeline_json', 'timeline_segment_put', 'agent_timelines_brief', 'property_goes_with', 'double_side', 'double_plan'];
  added constant text[] := array['ap_closer_button_old', 'ap_closer_button_new', 'ap_pri_shared', 'ap_pri_places', 'appraisal_changes_claim', 'agent_timeline_template_part', 'agent_campaign_part', 'agent_campaign_package', 'agent_campaign_share', 'agent_campaign_show', 'campaign_seller_view', 'vendor_campaign_read', 'agent_campaign_calendar_new', 'campaign_calendar_read',
    'timeline_segment_steps', 'agent_campaign_part_undo', 'campaign_extra_priced', 'campaign_extras_held', 'agent_campaign_calendar_told', 'campaign_person_off', 'campaign_buyers_before', 'agent_campaign_buyers_ok', 'campaign_same_or_slip',
    'campaign_same_owner', 'timeline_on_market', 'timeline_round_moved', 'timeline_round_dates', 'timeline_round_day', 'timeline_round_open', 'campaign_package_there'];
  fns_before text; trg_before text; pol_before text; ags_before text; sig_before text; qa_before text; snap_before text; sent_before text; oth_before text; tpl_before text; ev_before text; st_before text; build_before jsonb; own_words text; upd_before text; snap jsonb; fell jsonb; ids uuid[]; pc uuid; tc uuid;
  pa uuid; pb uuid; t uuid; tb uuid; tw uuid; tm uuid; c record; a1 uuid; a2 uuid; a3 uuid; ch uuid; sn uuid; k1 text; k2 text; k3 text; old_btn constant text := 'You''re my preferred agent, let''s talk'; s8 text; td date; m int;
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
  perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a3; perform set_config('app.appraisal_send', '', true);   -- as Send does it (037's guard)
  insert into public.appraisal_templates (updated_at, name, setup) values (now() - interval '3 days', 'Rb template', jsonb_build_object('v', 1, 'closer', jsonb_build_object('button', old_btn)));
  create temp table rb_when on commit drop as select id, updated_at from public.appraisal_views; create temp table rb_when_t on commit drop as select id, updated_at from public.appraisal_templates;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256, sent_at, sealed_at)
    values (a3, a3, pa, 1, jsonb_build_object('v', 1, 'look', 12, 'address', 'RB 1 Rbcampaign Street, Rbvale', 'sections', jsonb_build_array(jsonb_build_object('type', 'closer', 'button', old_btn))),
      '[{"email":"rb-ann@example.com","name":"Rb Ann"},{"email":"rb-bea@example.com","name":"Rb Bea"}]', 'rb-agent', repeat('a', 64), now(), now()) returning id into sn;
  ch := a3;
  select id into t from public.property_timelines where property_id = pa and closed_at is null;
  if t is null then t := public.timeline_start(pa, 'rb'); end if;
  build_before := public.appraisal_snapshot_build(a2, null);
  -- two homes from before 098: one withdrawn twenty days ago, one tapped forward and put back the same day
  insert into public.properties (address) values ('RB 4 Rbcampaign Street, Rbvale') returning id into pc; tw := public.timeline_start(pc, 'rb');
  insert into public.property_events (property_id, at, actor, kind, detail) values (pc, now() - interval '30 days', 'rb', 'timeline_stage', jsonb_build_object('timeline', tw, 'from', 4, 'to', 5, 'direction', 'forward')), (pc, now() - interval '20 days', 'rb', 'timeline_stage', jsonb_build_object('timeline', tw, 'from', 5, 'to', 4, 'direction', 'back'));
  insert into public.timeline_steps (timeline_id, stage, title, segment, done_at, created_at) values (tw, 5, 'Rb live', 'rb_seg', now() - interval '29 days', now() - interval '40 days'), (tw, 5, 'Rb live', 'rb_seg', null, now() - interval '5 days'); update public.property_timelines set stage = 4 where id = tw;
  insert into public.properties (address) values ('RB 5 Rbcampaign Street, Rbvale') returning id into pc; tm := public.timeline_start(pc, 'rb');
  insert into public.property_events (property_id, at, actor, kind, detail) values (pc, now() - interval '20 days', 'rb', 'timeline_stage', jsonb_build_object('timeline', tm, 'from', 4, 'to', 5, 'direction', 'forward')), (pc, now() - interval '20 days' + interval '1 second', 'rb', 'timeline_stage', jsonb_build_object('timeline', tm, 'from', 5, 'to', 4, 'direction', 'back'));
  -- and homes from before 098 with a template of theirs on. An offer that didn't go on, moved back the ordinary way (seven kinds); one withdrawn and relisted
  -- with its template left on and steps ticked since; and one where an offer fell over since the move back, by its own button. st: where it is now
  create temp table rb_old (what text, k text, st int, moves text, want text, id uuid) on commit drop;
  insert into rb_old values
    ('back to Negotiate', 'conditions', 6, '6>7@12,7>6@3', 'ticked 2 1 1 1'), ('back to On the market', 'conditions', 5, '6>7@12,7>5@3', 'ticked 2 1 1 1'), ('back to Preparation', 'conditions', 4, '6>7@12,7>4@3', 'ticked 2 1 1 1'),
    ('back to Negotiate from Settle', 'conditions', 6, '6>7@12,7>8@8,8>6@3', 'ticked 2 1 1 1'), ('back to Negotiate, and at Conditions again', 'conditions', 7, '6>7@12,7>6@5,6>7@4', 'ticked 2 1 1 1'),
    ('Conditions tapped and put back the same day', 'conditions', 6, '6>7@3,7>6@3', 'ticked 1 1 1 1'), ('back to Conditions from Settle, the same offer', 'conditions', 7, '6>7@12,7>8@8,8>7@3', 'ticked 1 1 1 1'),
    ('relisted, ticked since', 'sale_deadline', 5, '4>5@40,5>4@20,4>5@6', 'ticked 2 2 2 2 1 1 1 1 1 1'), ('back to Negotiate, then an offer that fell over', 'conditions', 6, '6>7@30,7>6@20,6>7@12', 'ticked 2 2 1 1');
  for c in select * from rb_old loop
    insert into public.properties (address) values ('RB 6 Rbcampaign Street, Rbvale') returning id into pc; m := (select count(*) from rb_old where id is not null); update rb_old set id = public.timeline_start(pc, 'rb') where what = c.what returning id into tc;
    update public.property_timelines set stage = c.st where id = tc; perform public.agent_timeline_segment(tc, c.k, true); update public.timeline_steps set created_at = now() - interval '50 days' where timeline_id = tc;
    -- ticked in the first time round (one of them, or the first four of the campaign), and since
    update public.timeline_steps set done_at = now() - case when c.k = 'conditions' and c.what not like '%fell over' then interval '10 days' else interval '25 days' end where timeline_id = tc and position < case when c.k = 'conditions' then 1 else 4 end;
    if c.what in ('relisted, ticked since', 'back to Negotiate, then an offer that fell over') then update public.timeline_steps set done_at = now() - interval '4 days' where timeline_id = tc and position = case when c.k = 'conditions' then 1 else 4 end; end if;
    insert into public.property_events (property_id, at, actor, kind, detail) select pc, now() - make_interval(days => split_part(v, '@', 2)::int) + o * interval '1 second', 'rb', 'timeline_stage', jsonb_build_object('timeline', tc, 'from', left(v, 1)::int, 'to', substr(v, 3, 1)::int, 'direction', case when substr(v, 3, 1) > left(v, 1) then 'forward' else 'back' end) from unnest(string_to_array(c.moves, ',')) with ordinality u(v, o);
    if c.what like '%fell over' then update public.property_timelines set offer_fell_at = now() - interval '2 days' where id = tc; end if;
  end loop;
  -- 075's own way of putting a template on, kept to measure against
  execute replace(pg_get_functiondef('public.timeline_segment_put(public.property_timelines,text,text)'::regprocedure), 'FUNCTION public.timeline_segment_put(', 'FUNCTION pg_temp.rb_075(');
  -- 097: doubled homes, each with a buyer plan from three days ago on the one kept. One pair is joined before 098 goes on, the rest after
  create temp table rb_dbl (k text, keep uuid, go uuid, who uuid, tl uuid) on commit drop;
  foreach x in array array['before', 'after', 'shared', 'nobody'] loop
    n := coalesce(n, 0) + 1; insert into public.properties (address) values (n || ' Rbdouble Street, Rbvale') returning id into pc; perform public.timeline_start(pc, 'rb');
    insert into public.properties (address) values (n || ' Rbdouble Street') returning id into tc; perform public.timeline_start(tc, 'rb');
    if x <> 'nobody' then insert into public.property_people (property_id, legal_name, email, role, created_at) values (pc, 'Rb Earlier Rbowner', 'rb-earlier@example.com', 'former', now() - interval '9 days'); end if;
    insert into public.property_people (property_id, legal_name, email, role, created_at) values (tc, 'Rb Dee Rbowner', 'rb-dee' || n || '@example.com', 'owner', now() - interval '9 days') returning id into rid;
    insert into public.buyer_plans (property_id, shots, private_note, vision, created_at) values (pc, '["Rb earlier owner''s own words"]', '', 'Rb vision', now() - interval '3 days');
    insert into rb_dbl select x, pc, tc, rid, t2.id from public.property_timelines t2 where t2.property_id = pc and t2.closed_at is null;
  end loop;
  n := null; perform set_config('request.jwt.claims', agent, true); select * into c from rb_dbl where k = 'before';
  j := public.agent_home_double_join(c.keep, c.go, public.agent_double_get('home', c.keep, c.go)->>'seen'); if j->>'state' <> 'joined' then raise exception 'the join before 098 did not go through: %', j; end if;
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

  -- ── apply 098 ──
  execute $mig$__MIGRATION__$mig$;

  -- 1. nothing that was there changed
  CHECK((select string_agg(p.oid::text || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (replaced || added)) = fns_before, 'every other function as it was');
  CHECK((select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) from pg_trigger where not tgisinternal and tgname not in ('campaign_person_off', 'timeline_round_moved', 'timeline_round_dates', 'timeline_round_day')) = trg_before, 'every trigger as it was, and none of its own left behind but the one on people taken off and the three that keep the time rounds');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q) = pol_before, 'every policy as it was');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q) = ags_before, 'no agreement changed');
  CHECK((select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q) = sig_before, 'no signature changed');
  CHECK((select md5(coalesce(string_agg((to_jsonb(q) - 'first_at')::text, '|' order by q.id), '')) from public.qa_answers q) = qa_before and not exists (select 1 from public.qa_answers where first_at is not null), 'no answer changed, and none reads as just given');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q) = snap_before, 'no sealed copy changed');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q where q.status = 'sent') = sent_before, 'no sent appraisal changed');
  CHECK((select md5(coalesce(string_agg((to_jsonb(q) - 'updated_at')::text, '|' order by q.id), '')) from public.appraisal_views q where q.status is distinct from 'sent' and position(old_btn in q.setup::text || q.sections::text) = 0 and q.id <> a1 and position('Let''s plan your campaign' in q.setup::text || q.sections::text) = 0) = oth_before, 'no other appraisal changed');
  CHECK((select md5(coalesce(string_agg((to_jsonb(q) - 'part')::text, '|' order by q.key), '')) from public.timeline_templates q where q.updated_by <> 'your campaign') = tpl_before, 'no template he had changed, but for its part');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q) = ev_before, 'no event changed');
  CHECK((select md5(coalesce(string_agg(regexp_replace(public.timeline_state(q.id)::text, ', "time_round": 2', '', 'g'), '|' order by q.id), '')) from public.property_timelines q) = st_before, 'every timeline''s state reads as it did, but for a home that had moved back');
  CHECK(not exists (select 1 from public.timeline_stages where ran_to is not null) and not exists (select 1 from public.timeline_stages s join public.property_timelines q on q.id = s.timeline_id where s.time_round is not null and (q.closed_at is not null or coalesce(q.removed_batch ? 'fell', false)
    or not exists (select 1 from public.property_events e where e.property_id = q.property_id and e.kind = 'timeline_stage' and e.detail->>'direction' = 'back'))), 'and only a home that had moved back is on its second time round');
  CHECK((select string_agg(stage || ':' || coalesce(time_round, 1), ',' order by stage) from public.timeline_stages where timeline_id = tw) = '1:1,2:1,3:1,4:2,5:2,6:2,7:1,8:1,9:1' and (select string_agg(coalesce(time_round, 1) || case when done_at is null then ' to do' else ' ticked' end, ', ' order by created_at) from public.timeline_steps where timeline_id = tw) = '1 ticked, 2 to do'
    and not exists (select 1 from public.timeline_stages where timeline_id = tm and time_round is not null), 'a home withdrawn before this: its steps from then belong to the campaign before, and a stage tapped and put back the same day doesn''t count');
  -- the template off and on: how many of each of its steps, in its order. One the first time round had, and has again: 2
  for c in select * from rb_old loop
    begin
      perform public.agent_timeline_segment(c.id, c.k, false); perform public.agent_timeline_segment(c.id, c.k, true); perform public.agent_timeline_segment(c.id, c.k, false); perform public.agent_timeline_segment(c.id, c.k, true);
      select 'ticked ' || string_agg(z.ct::text, ' ' order by z.position) into x from (select position, count(*) ct from public.timeline_steps where timeline_id = c.id group by position) z; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then x := sqlerrm; end if; end;
    if x = c.want then out := out || 'before 098, ' || c.what || ': ' || x || '; '; else bad := bad + 1; out := out || upper('before 098, ' || c.what) || ' IS WRONG (' || x || '); '; end if;
  end loop;
  CHECK((select count(*) from public.property_timelines where campaign_shared_at is not null or campaign_package is not null) = 0, 'nothing shared and no package made for any home');
  CHECK(not exists (select 1 from public.appraisal_views v join rb_when w using (id) where v.updated_at is distinct from w.updated_at) and not exists (select 1 from public.appraisal_templates v join rb_when_t w using (id) where v.updated_at is distinct from w.updated_at) and (select updated_at < now() - interval '2 days' from public.appraisal_views where id = a1) and (select updated_at < now() - interval '2 days' and setup->'closer'->>'button' = 'Let''s plan your campaign' from public.appraisal_templates where name = 'Rb template'), 'when he last changed each appraisal and template stays');
  CHECK((select count(*) from public.timeline_templates where updated_by = 'your campaign') = 11, 'eleven templates added');
  begin perform public.timeline_template_check('segment', to_jsonb(g)) from public.timeline_templates g where g.updated_by = 'your campaign'; exception when others then bad := bad + 1; out := out || 'A NEW TEMPLATE IS NOT RIGHT; '; end;

  -- 2. the button: the standard words take the new ones, his own stay, and a new copy is sealed with look 14
  CHECK((select setup->'closer'->>'button' = 'Let''s plan your campaign' and sections->1->>'button' = 'Let''s plan your campaign' and sections->1->>'heading' = 'Rb heading' from public.appraisal_views where id = a1), 'an unsent appraisal takes the new button');
  CHECK((select setup->'closer'->>'button' = 'Rb my own words' from public.appraisal_views where id = a2), 'his own button stays');
  j := public.appraisal_snapshot_build(a2, null);
  CHECK((build_before->'content'->>'look') = '13' and (j->'content'->>'look') = '14' and jsonb_set(j, '{content,look}', '13') = build_before, 'only the look number changes on a copy with his own button');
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
    -- the deadline moved two weeks out after it was ticked: the campaign has it already
    update public.timeline_steps set done_at = now(), on_date = td - 1 where timeline_id = tc and title = 'Deadline closes'; perform public.agent_campaign_part(tc, 'market', null); perform public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    CHECK((select count(*) = 1 from public.timeline_steps where timeline_id = tc and title = 'Deadline closes'), 'a deadline ticked and then put back is still this campaign''s one deadline');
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
    -- never moved off On the market, its end four months gone: the next campaign's, preparation and all
    perform public.agent_campaign_part(tc, 'market', null); j := public.agent_campaign_part(tc, 'market', 'deadline_4wk');
    CHECK((j->>'steps')::int = 11 and (select count(*) from public.timeline_steps where timeline_id = tc and stage = 4) = 4, 'and when it was never moved off On the market');
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  begin
    -- a whole-home template: applied, everything ticked, cleared, and applied again for the next time; then Nurture by itself
    perform public.agent_campaign_part(tc, 'market', null); delete from public.timeline_steps where timeline_id = tc; update public.property_timelines set segments = '{}', stage = 8 where id = tc;
    update public.timeline_stages set starts_on = td - 300, ends_on = td - 250 where timeline_id = tc and stage in (1, 2); update public.timeline_stages set starts_on = td - 100 + stage, ends_on = td - 95 + stage where timeline_id = tc and stage in (7, 8);
    j := public.agent_timeline_whole(tc, 'residential'); m := (j->>'steps')::int; update public.timeline_steps set done_at = coalesce(on_date, td - 100)::timestamptz + interval '12 hours' where timeline_id = tc;
    select count(*) into n from public.timeline_steps where timeline_id = tc and segment = 'nurture';
    perform public.agent_timeline_move(tc, 3, 'Rb sale fell over, starting again'); perform public.agent_timeline_clear_steps(tc); j := public.agent_timeline_whole(tc, 'residential');
    CHECK(n > 0 and m > n and (j->>'steps')::int = m - n and not exists (select 1 from public.timeline_steps where timeline_id = tc and segment = 'nurture' and done_at is null), 'a whole-home template again: every part still to come goes in, and the nurture he has been through isn''t doubled');
    perform public.agent_timeline_move(tc, 2, 'Rb not ready yet'); update public.timeline_stages set starts_on = td, ends_on = null where timeline_id = tc and stage in (1, 2);
    perform public.agent_timeline_segment(tc, 'nurture', false); j := public.agent_timeline_segment(tc, 'nurture', true);
    CHECK((j->>'steps')::int = n and (select count(*) from public.timeline_steps where timeline_id = tc and segment = 'nurture') = 2 * n, 'Nurture again from today: all of its steps, on their new days');
    raise exception 'undo';
  exception when others then if sqlerrm <> 'undo' then bad := bad + 1; out := out || 'A CASE STOPPED: ' || sqlerrm || '; '; end if; end;
  -- the table of cases: a template always gives this time round all its steps, exactly once. Each on its own invented home, undone again. It goes on (first), what
  -- was due is ticked, pre happens, the template comes off and goes on again, post happens; then every step of the template is looked for by its
  -- place in it, never by its time round, so the answer doesn't lean on the rule it is testing. fresh: a new campaign, so each step still to do
  -- once, on the day the new dates give; otherwise each there once in all, ticked, moved and hidden ones too. Beside each, what 075 puts in
  execute $f$create function pg_temp.rb_bars(p_t uuid, b int[]) returns void language sql as $b$ select public.agent_timeline_dates(p_t, (select jsonb_agg(jsonb_build_object('stage', 3 + i, 'starts_on', public.timeline_today() + b[2 * i - 1], 'ends_on', public.timeline_today() + b[2 * i])) from generate_series(1, cardinality(b) / 2) i)) $b$$f$;
  execute $f$create function pg_temp.rb_tick(p_t uuid) returns void language sql as $b$ update public.timeline_steps set done_at = on_date::timestamptz + interval '12 hours' where timeline_id = p_t and on_date < public.timeline_today() and done_at is null $b$$f$;
  execute $f$create function pg_temp.rb_again(p_t uuid, k text) returns int language plpgsql as $b$ begin if exists (select 1 from public.property_timelines where id = p_t and k = any (segments)) then perform public.agent_timeline_segment(p_t, k, false); end if; return (public.agent_timeline_segment(p_t, k, true)->>'steps')::int; end $b$$f$;
  execute $f$create function pg_temp.rb_look(p_t uuid, k text, fresh boolean) returns text language sql as $b$
    select coalesce(nullif(concat_ws(', ', 'doubled: ' || string_agg(w, ' + ') filter (where c > 1), 'missing: ' || string_agg(w, ' + ') filter (where c = 0), 'on another day: ' || string_agg(w, ' + ') filter (where c = 1 and off)), ''), 'all there, once') from (
      select e.value->>'title' as w, count(x.id) as c, bool_or(fresh and not x.edited and x.on_date is distinct from public.timeline_step_day(s.stage, s.starts_on, s.ends_on, (e.value->>'day')::int, e.value->>'from')) as off
        from public.timeline_templates g cross join lateral jsonb_array_elements(g.steps) with ordinality e(value, i) join public.timeline_stages s on s.timeline_id = p_t and s.stage = (e.value->>'stage')::int
        left join public.timeline_steps x on x.timeline_id = p_t and x.segment = g.key and x.position = e.i - 1 and (not fresh or x.done_at is null and (x.hidden or not x.edited))
        where g.key = k group by e.i, e.value) q $b$$f$;
  execute $f$create function pg_temp.rb_case(st int, b int[], first text, pre text, k text, fresh boolean, post text) returns text language plpgsql as $b$
    declare p uuid; t uuid; n int; n0 int; r text; q text; row public.property_timelines; begin
      begin
        insert into public.properties (address) values ('RB 9 Rbcase Street, Rbvale') returning id into p; t := public.timeline_start(p, 'rb');
        update public.property_timelines set stage = st where id = t; if b is not null then perform pg_temp.rb_bars(t, b); end if;
        foreach q in array regexp_split_to_array(first, ';\s*') loop if q <> '' then execute replace(q, '$t', quote_literal(t) || '::uuid'); end if; end loop;
        perform pg_temp.rb_tick(t);
        foreach q in array regexp_split_to_array(pre, ';\s*') loop if q <> '' then execute replace(q, '$t', quote_literal(t) || '::uuid'); end if; end loop;
        begin
          if exists (select 1 from public.property_timelines where id = t and k = any (segments)) then perform public.timeline_segment_off(t, k); end if;
          select * into row from public.property_timelines where id = t; n0 := pg_temp.rb_075(row, k, 'rb'); raise exception 'undo';
        exception when others then if sqlerrm <> 'undo' then return '075 stopped: ' || sqlerrm; end if; end;
        n := pg_temp.rb_again(t, k);
        foreach q in array regexp_split_to_array(post, ';\s*') loop if q <> '' then execute replace(q, '$t', quote_literal(t) || '::uuid'); end if; end loop;
        r := n || ' in (075: ' || n0 || '), ' || pg_temp.rb_look(t, k, fresh);
        -- and once more, straight off and on: still all there once
        perform pg_temp.rb_again(t, k); q := pg_temp.rb_look(t, k, fresh); if q <> 'all there, once' then r := r || ', and once more: ' || q; end if;
        raise exception 'undo';
      exception when others then if sqlerrm <> 'undo' then return 'stopped: ' || sqlerrm; end if; end;
      return r; end $b$$f$;
  -- the same words, day and start in several stages
  insert into public.timeline_templates (key, kind, name, stages, steps, part) values ('rb_calls', 'segment', 'Rb calls', '{4,5,6,7,8}', '[{"stage":4,"day":0,"title":"Phone call with you"},{"stage":5,"day":0,"title":"Phone call with you"},{"stage":5,"day":7,"title":"Phone call with you"},{"stage":7,"day":0,"title":"Phone call with you"},{"stage":8,"day":0,"title":"Phone call with you"},{"stage":6,"title":"Offers day"}]', 'market');
  -- a fresh home: every template on the list, step for step what 075 puts in
  select string_agg(g.key || ' ' || z.r, ', ' order by g.position) into x from public.timeline_templates g cross join lateral (select pg_temp.rb_case(4, '{0,13,14,42}', '', '', g.key, true, '') as r) z
    where g.kind = 'segment' and g.archived_at is null and g.updated_by in ('migration 073', 'migration 075', 'your campaign', '') and z.r <> (jsonb_array_length(g.steps) || ' in (075: ' || jsonb_array_length(g.steps) || '), all there, once');
  CHECK(x is null and pg_temp.rb_case(4, '{0,13,14,42}', '', '', 'rb_calls', true, '') = '6 in (075: 6), all there, once', 'a fresh home gets every step of every template, the same words in several stages too, as 075 gives them'); if x is not null then out := out || x || '; '; end if;
  for c in select * from (values
      -- what; stage; bars (4 starts, ends, 5 starts, ends, days from today); first; pre; template; fresh; post; want in
      ('off and straight back on', 5, '{-31,-11,-10,18}'::int[], 'select pg_temp.rb_again($t, ''deadline_4wk'')', '', 'deadline_4wk', false, '', 7),
      ('the calls, off and straight back on', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''rb_calls'')', '', 'rb_calls', false, '', 3),
      ('a step moved by hand and ticked', 5, '{-31,-4,-3,25}', 'select pg_temp.rb_again($t, ''deadline_4wk''); update public.timeline_steps set on_date = on_date - 8, edited = true where timeline_id = $t and title = ''Second open home''', '', 'deadline_4wk', false, '', 8),
      ('a step moved by hand, not ticked', 5, '{-31,-4,-3,25}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'update public.timeline_steps set on_date = on_date + 1, edited = true where timeline_id = $t and title = ''Second open home''', 'deadline_4wk', false, '', 8),
      ('a step he hid', 5, '{-31,-4,-3,25}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'update public.timeline_steps set hidden = true, edited = true where timeline_id = $t and title = ''Third open home''', 'deadline_4wk', false, '', 8),
      ('a step given other words, and one moved to another stage', 5, '{-31,-4,-3,25}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'update public.timeline_steps set title = ''Rb other words'', edited = true where timeline_id = $t and title = ''Third open home''; update public.timeline_steps set stage = 4, edited = true where timeline_id = $t and title = ''Second open home''', 'deadline_4wk', false, '', 7),
      ('undated, ticked five weeks ago', 4, null, 'select pg_temp.rb_again($t, ''repairs_first''); update public.timeline_steps set done_at = now() - interval ''35 days'' where timeline_id = $t and position < 2', '', 'repairs_first', false, '', 2),
      ('undated, then dated', 4, null, 'select pg_temp.rb_again($t, ''repairs_first''); update public.timeline_steps set done_at = now() - interval ''35 days'' where timeline_id = $t and position < 2', 'select pg_temp.rb_bars($t, ''{-5,20}'')', 'repairs_first', false, '', 2),
      ('the photos plan on and off', 4, '{-20,1,2,30}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_campaign_part($t, ''photos'', ''twilight''); select public.agent_campaign_part($t, ''photos'', null)', 'deadline_4wk', false, '', 10),
      ('the photos plan on and off, Preparation a week late', 4, '{-20,1,2,30}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select pg_temp.rb_bars($t, ''{-20,8,9,37}''); select public.agent_campaign_part($t, ''photos'', ''twilight''); select public.agent_campaign_part($t, ''photos'', null)', 'deadline_4wk', false, '', 10),
      ('swapped for another part way through, and back', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_campaign_part($t, ''market'', ''auction''); select public.agent_campaign_part($t, ''market'', null)', 'deadline_4wk', false, '', 7),
      ('On the market tapped and put back the same day', 4, '{-20,1,2,30}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_move($t, 5, null, null); select public.agent_timeline_move($t, 4, ''Rb slip'', null)', 'deadline_4wk', false, '', 10),
      ('back to On the market from Negotiate', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_move($t, 6, null, null); select public.agent_timeline_move($t, 5, ''Rb offers came to nothing'', null)', 'deadline_4wk', false, '', 7),
      ('the stage left at Preparation, the campaign over yesterday', 4, '{-49,-30,-29,-1}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', '', 'deadline_4wk', false, '', 1),
      ('settlement, off and on', 8, '{-90,-70,-69,-41,null,null,-40,-20,-19,3}', 'select pg_temp.rb_again($t, ''settlement'')', '', 'settlement', false, '', null),
      ('Nurture, off and on', 2, null, 'update public.timeline_stages set starts_on = public.timeline_today() - 50 where timeline_id = $t and stage in (1, 2); select pg_temp.rb_again($t, ''nurture'')', '', 'nurture', false, '', 4),
      ('Nurture twice, left at Warm, started again today', 2, null, 'update public.timeline_stages set starts_on = public.timeline_today() - 300 where timeline_id = $t and stage in (1, 2); select pg_temp.rb_again($t, ''nurture'')', 'update public.timeline_stages set starts_on = public.timeline_today() where timeline_id = $t and stage = 2', 'nurture', true, '', 7),
      ('Nurture twice, back from Appraise', 3, null, 'update public.timeline_stages set starts_on = public.timeline_today() - 300 where timeline_id = $t and stage in (1, 2); update public.timeline_stages set starts_on = public.timeline_today() - 9 where timeline_id = $t and stage = 3; select pg_temp.rb_again($t, ''nurture'')', 'select public.agent_timeline_move($t, 2, ''Rb not yet'', null)', 'nurture', true, '', 7),
      ('withdrawn with no dates at all', 5, null, 'update public.property_timelines set stage_at = now() - interval ''10 days'' where id = $t; select pg_temp.rb_again($t, ''deadline_4wk''); update public.timeline_steps set done_at = now() - interval ''9 days'' where timeline_id = $t and position < 6', 'select public.agent_timeline_move($t, 4, ''Rb withdrawn'', null); update public.timeline_stages set starts_on = null, ends_on = null where timeline_id = $t and stage = 4', 'deadline_4wk', true, '', 12),
      ('withdrawn from Preparation', 4, '{-20,1,2,30}', 'select pg_temp.rb_again($t, ''light_tidy'')', 'select public.agent_timeline_move($t, 3, ''Rb changed their minds'', null); select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'light_tidy', true, '', 3),
      ('withdrawn and back, a moved step not ticked', 5, '{-160,-131,-130,-102}', 'select pg_temp.rb_again($t, ''deadline_4wk''); update public.timeline_steps set on_date = on_date + 1, edited = true where timeline_id = $t and title in (''First open home'', ''Deadline closes'')', 'update public.timeline_steps set done_at = null where timeline_id = $t and edited; select public.agent_timeline_move($t, 4, ''Rb withdrawn'', null); select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'deadline_4wk', true, '', 12),
      ('withdrawn and back, a hidden step', 5, '{-160,-131,-130,-102}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'update public.timeline_steps set done_at = null, hidden = true, edited = true where timeline_id = $t and title = ''Third open home''; select public.agent_timeline_move($t, 4, ''Rb withdrawn'', null); select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'deadline_4wk', true, '', 11),
      ('a third campaign, soon after the second', 5, '{-160,-131,-130,-102}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_move($t, 4, ''Rb withdrawn'', null); select pg_temp.rb_bars($t, ''{-20,-6,-5,23}''); select pg_temp.rb_again($t, ''deadline_4wk''); update public.property_timelines set stage = 5 where id = $t; select pg_temp.rb_tick($t); select public.agent_timeline_move($t, 4, ''Rb withdrawn again'', null); select pg_temp.rb_bars($t, ''{3,11,12,40}'')', 'deadline_4wk', true, '', 12),
      ('left On the market, new dates twice over', 5, '{-160,-131,-130,-102}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select pg_temp.rb_bars($t, ''{-60,-41,-40,-12}''); select pg_temp.rb_again($t, ''deadline_4wk''); select pg_temp.rb_tick($t); select pg_temp.rb_bars($t, ''{3,11,12,40}'')', 'deadline_4wk', true, '', 12),
      ('left On the market, the end changed first and then the start', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''ends_on'', public.timeline_today() + 80)); select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''starts_on'', public.timeline_today() + 52)); select public.agent_timeline_stage_set($t, 4, jsonb_build_object(''ends_on'', public.timeline_today() + 51))', 'deadline_4wk', true, '', 12),
      ('dates dragged away and put back', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select pg_temp.rb_bars($t, ''{30,51,52,80}''); select pg_temp.rb_bars($t, ''{-31,-11,-10,18}'')', 'deadline_4wk', false, '', 7),
      ('a moved step carried along with its bar', 5, '{-31,-4,-3,25}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'update public.timeline_steps set on_date = on_date + 1, edited = true where timeline_id = $t and title = ''Second open home''; select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''starts_on'', public.timeline_today() + 2, ''ends_on'', public.timeline_today() + 30, ''shift_steps'', true))', 'deadline_4wk', false, '', 8),
      ('gone live today with no end, then the real start set to later', 4, '{-20,1,null,null}', 'select pg_temp.rb_again($t, ''deadline_4wk''); update public.timeline_steps set done_at = now() where timeline_id = $t and stage = 4', 'select public.agent_timeline_move($t, 5, null, null); select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''starts_on'', public.timeline_today() + 3))', 'deadline_4wk', false, '', 10),
      ('gone live today with an end, then the whole campaign put off', 4, '{-20,1,2,30}', 'select pg_temp.rb_again($t, ''deadline_4wk''); update public.timeline_steps set done_at = now() where timeline_id = $t and stage = 4', 'select public.agent_timeline_move($t, 5, null, null); select pg_temp.rb_bars($t, ''{-20,34,35,63}'')', 'deadline_4wk', false, '', 10),
      ('Nurture started today, then started later', 2, null, 'update public.timeline_stages set starts_on = public.timeline_today() where timeline_id = $t and stage = 2; select pg_temp.rb_again($t, ''nurture''); update public.timeline_steps set done_at = now() where timeline_id = $t and position = 0', 'update public.timeline_stages set starts_on = public.timeline_today() + 3 where timeline_id = $t and stage = 2', 'nurture', false, '', 6),
      ('back to Preparation by mistake and forward again the same day, which is a new campaign', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_move($t, 4, ''Rb slip'', null); select public.agent_timeline_move($t, 5, null, null)', 'deadline_4wk', true, '', 12),
      ('the same campaign, longer: the end gone by moved out first', 5, '{-60,-31,-30,-2}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''ends_on'', public.timeline_today() + 14))', 'deadline_4wk', false, '', 1),
      ('live ten days with no end, then a new start', 5, '{-31,-11,-10,null}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'deadline_4wk', true, '', 12),
      ('live ten days, the start put to today and then to later', 5, '{-31,-11,-10,null}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_stage_set($t, 5, jsonb_build_object(''starts_on'', public.timeline_today())); select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'deadline_4wk', true, '', 12),
      ('left at Negotiate, new dates first', 5, '{-31,-11,-10,18}', 'select pg_temp.rb_again($t, ''deadline_4wk'')', 'select public.agent_timeline_move($t, 6, null, null); select pg_temp.rb_bars($t, ''{30,51,52,80}'')', 'deadline_4wk', true, '', 12)
    ) v(what, st, bars, first, pre, k, fresh, post, want) loop
    x := pg_temp.rb_case(c.st, c.bars, c.first, c.pre, c.k, c.fresh, c.post);
    if x like coalesce(c.want::text, '%') || ' in (075: %), all there, once' then out := out || c.what || ': ' || x || '; '; else bad := bad + 1; out := out || upper(c.what) || ' IS WRONG (' || x || '); '; end if;
  end loop;
  -- a stage early or late: Preparation with the campaign after it (home at Preparation), the campaign (On the market three days), and a 90-day one. Moved past
  -- the day it was running to, or so early that it is over, it is the next campaign's
  for c in select v.*, k, dir from unnest(array[1, 4, 7, 14, 30]) k, (values (1, 'late'), (-1, 'early')) d(sg, dir), lateral (values
      ('Preparation', 4, array[-20,1,2,30], array[-20 - case when sg < 0 then 30 else 0 end, 1 + sg * k, 2 + sg * k, 30 + sg * k], 'deadline_4wk', false),
      ('the campaign', 5, array[-31,-4,-3,25], array[-31 - case when sg < 0 then 30 else 0 end, -4 + sg * k, -3 + sg * k, 25 + sg * k], 'deadline_4wk', k = 30),
      ('a 90-day campaign', 5, array[-31,-4,-3,87], array[-31 - case when sg < 0 then 30 else 0 end, -4 + sg * k, -3 + sg * k, 87 + sg * k], 'section_campaign', false)) v(what, st, b0, b1, key, fresh) order by v.what, d.sg, k loop
    x := pg_temp.rb_case(c.st, c.b0, 'select pg_temp.rb_again($t, ' || quote_literal(c.key) || ')', 'select pg_temp.rb_bars($t, ' || quote_literal(c.b1::text) || ')', c.key, c.fresh, '');
    if x like '% in (075: %), all there, once' and (not c.fresh or x like '12 in%') then out := out || c.what || ' ' || c.k || ' days ' || c.dir || ': ' || x || '; '; else bad := bad + 1; out := out || upper(c.what || ' ' || c.k || ' days ' || c.dir) || ' IS WRONG (' || x || '); '; end if;
  end loop;
  -- a home relaunched so many days after its four-week campaign went live: moved back or left On the market, the new dates first or the template first. Left where it
  -- was with the campaign still running, the template first can only read as off and on again (nothing says otherwise yet), so it is chosen once more after the dates
  for c in select a, w.home, w.mv, o.ord, o.dates_first, (w.mv is null and not o.dates_first and a <= 28) as running from unnest(array[10, 20, 26, 28, 29, 56, 120, 148]) a,
      (values ('moved back to Preparation', 4), ('moved back to Appraise', 3), ('left where it was', null)) w(home, mv), (values ('dates first', true), ('template first', false)) o(ord, dates_first) order by w.mv nulls last, o.dates_first, a loop
    s8 := 'select pg_temp.rb_bars($t, ''{30,51,52,80}'')';
    x := pg_temp.rb_case(5, array[-c.a - 21, -c.a - 1, -c.a, 28 - c.a], 'select pg_temp.rb_again($t, ''deadline_4wk'')',
      'update public.timeline_steps set done_at = now() - make_interval(days => ' || greatest(c.a - 28, 0) || ') where timeline_id = $t and stage = 6; ' || coalesce('select public.agent_timeline_move($t, ' || c.mv || ', ''Rb withdrawn'', null)', '') || case when c.dates_first then '; ' || s8 else '' end,
      'deadline_4wk', true, case when not c.dates_first then s8 else '' end || case when c.running then '; select pg_temp.rb_again($t, ''deadline_4wk'')' else '' end);
    if x like (case when c.running then '%' else '12' end || ' in (075: 12), all there, once') then out := out || 'relaunched at ' || c.a || ' days, ' || c.home || ', ' || c.ord || case when c.running then ' and again after them' else '' end || ': ' || x || '; ';
    else bad := bad + 1; out := out || upper('relaunched at ' || c.a || ' days, ' || c.home || ', ' || c.ord) || ' IS WRONG (' || x || '); '; end if;
  end loop;
  -- more than one template at work: a swap part way through, a whole home, an offer that fell over, and the Undo. rb_any: each step of the template once, whichever template brought it
  execute $f$create function pg_temp.rb_any(p_t uuid, k text) returns text language sql as $b$
    select coalesce(nullif(concat_ws(', ', 'doubled: ' || string_agg(w, ' + ') filter (where c > 1), 'missing: ' || string_agg(w, ' + ') filter (where c = 0)), ''), 'all there, once') from (
      select e.value->>'title' as w, count(x.id) as c from public.timeline_templates g cross join lateral jsonb_array_elements(g.steps) with ordinality e(value, i)
        left join public.timeline_steps x on x.timeline_id = p_t and x.stage = (e.value->>'stage')::int and x.title = e.value->>'title' and x.tpl_day is not distinct from (e.value->>'day')::int and x.tpl_from = coalesce(e.value->>'from', 'start')
        where g.key = k group by e.i, e.value) q $b$$f$;
  execute $f$create function pg_temp.rb_home(st int, b int[]) returns uuid language plpgsql as $b$ declare p uuid; t uuid; begin
    insert into public.properties (address) values ('RB 9 Rbcase Street, Rbvale') returning id into p; t := public.timeline_start(p, 'rb'); update public.property_timelines set stage = st, stage_at = now() - interval '9 days' where id = t; perform pg_temp.rb_bars(t, b); return t; end $b$$f$;
  declare h uuid; a text; s1 jsonb; to_ int; begin
    begin
      h := pg_temp.rb_home(5, '{-31,-11,-10,18}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); a := (public.agent_campaign_part(h, 'market', 'auction')->>'steps') || ' in, ' || pg_temp.rb_any(h, 'auction');
      a := a || ', and back: ' || (public.agent_campaign_part(h, 'market', 'deadline_4wk')->>'steps') || ' in, ' || pg_temp.rb_any(h, 'deadline_4wk'); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a = '6 in, all there, once, and back: 7 in, all there, once', 'a deadline campaign swapped for an auction ten days in'); out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(4, '{-20,1,null,null}'); perform pg_temp.rb_again(h, 'deadline_4wk'); update public.timeline_steps set done_at = now() where timeline_id = h and stage = 4; perform public.agent_timeline_move(h, 5, null, null);
      perform public.agent_timeline_stage_set(h, 5, jsonb_build_object('starts_on', public.timeline_today() + 3)); a := (public.agent_campaign_part(h, 'market', 'negotiation')->>'steps') || ' in, ' || pg_temp.rb_any(h, 'negotiation'); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a = '7 in, all there, once', 'gone live today with no end, the real start set to later, then swapped: the two ticked in Preparation stay as they are'); out := out || '(' || a || '); ';
    foreach to_ in array '{2,3,4}'::int[] loop
      begin
        h := pg_temp.rb_home(5, '{-60,-41,-40,-12}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); a := (public.agent_campaign_part(h, 'market', 'negotiation')->>'steps') || ' in'; update public.timeline_steps set done_at = now() where timeline_id = h and segment = 'negotiation' and stage < 6;
        perform public.agent_timeline_move(h, to_, 'Rb withdrawn', null); a := a || ', then ' || pg_temp.rb_again(h, 'negotiation') || ' in'; perform pg_temp.rb_bars(h, '{30,51,52,94}'); a := a || ', ' || pg_temp.rb_look(h, 'negotiation', true) || ', and again: ' || pg_temp.rb_again(h, 'negotiation') || ', ' || pg_temp.rb_look(h, 'negotiation', true); raise exception 'undo';
      exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
      CHECK(a = '9 in, then 9 in, all there, once, and again: 9, all there, once', 'the deadline gone by, on with Negotiation and no new end, its steps ticked, then withdrawn'); out := out || '(back to ' || to_ || ': ' || a || '); ';
    end loop;
    begin
      h := pg_temp.rb_home(5, '{-60,-41,-40,-12}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); a := (public.agent_campaign_part(h, 'market', 'negotiation')->>'steps') || ' in'; update public.timeline_steps set done_at = now() where timeline_id = h and segment = 'negotiation' and stage = 4;
      perform public.agent_timeline_move(h, 4, 'Rb not yet', null); a := a || ', then ' || (public.agent_campaign_part(h, 'market', 'deadline_4wk')->>'steps') || ' in'; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a = '9 in, then 10 in', 'the next campaign chosen but not begun, only its two in Preparation ticked, then moved back: still the same one'); out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-160,-131,-130,-102}'); perform public.agent_timeline_whole(h, 'residential'); s1 := public.timeline_state(h); a := (public.agent_timeline_whole(h, 'residential')->>'steps') || case when public.timeline_state(h) = s1 then ' and nothing changed' else ' and something changed' end; perform pg_temp.rb_tick(h);
      perform public.agent_timeline_move(h, 4, 'Rb withdrawn', null); perform pg_temp.rb_bars(h, '{30,51,52,80}'); a := a || '; chosen again: ' || (public.agent_timeline_whole(h, 'residential')->>'steps') || ' in, ' || pg_temp.rb_look(h, 'sale_deadline', true) || '/' || pg_temp.rb_any(h, 'conditions') || '/' || pg_temp.rb_any(h, 'settlement') || '/' || pg_temp.rb_any(h, 'nurture');
      raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a = '0 and nothing changed; chosen again: 9 in, all there, once/all there, once/all there, once/all there, once', 'a whole-home template chosen twice, then once more after coming back to the market with its parts still on'); out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-160,-131,-130,-102}'); perform public.agent_timeline_whole(h, 'residential'); perform pg_temp.rb_tick(h); perform public.agent_timeline_move(h, 4, 'Rb withdrawn', null); perform pg_temp.rb_bars(h, '{30,51,52,80}'); perform public.agent_timeline_whole(h, 'larger');
      a := pg_temp.rb_look(h, 'auction', true) || '/' || pg_temp.rb_any(h, 'conditions'); perform public.agent_timeline_clear_steps(h); perform public.agent_timeline_whole(h, 'residential'); a := a || '; cleared, then the first: ' || pg_temp.rb_look(h, 'sale_deadline', true) || '/' || pg_temp.rb_any(h, 'conditions');
      raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a = 'all there, once/all there, once; cleared, then the first: all there, once/all there, once', 'back to the market with another whole-home template'); out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-31,-11,-10,18}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); perform public.agent_timeline_segment(h, 'deadline_4wk', false); a := (public.agent_timeline_whole(h, 'residential')->>'steps') || ' in'; perform pg_temp.rb_tick(h); s1 := public.timeline_state(h);
      perform public.agent_timeline_move(h, 4, 'Rb withdrawn', null); perform pg_temp.rb_bars(h, '{30,51,52,80}'); a := a || ', chosen again: ' || (public.agent_timeline_segment(h, 'sale_deadline', true)->>'steps') || ' in, ' || pg_temp.rb_look(h, 'sale_deadline', true) || ', and again: ' || (public.agent_timeline_segment(h, 'sale_deadline', true)->>'steps'); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a like '% in, chosen again: % in, all there, once, and again: 0', 'a whole-home template that took over from another part way through still gives the next campaign every step'); out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(7, '{-90,-70,-69,-41,null,null,-9,5}'); perform public.agent_timeline_whole(h, 'residential'); perform pg_temp.rb_tick(h); perform public.agent_timeline_move(h, 5, 'Rb not this buyer', null); perform public.agent_timeline_whole(h, 'residential');
      a := pg_temp.rb_look(h, 'conditions', true) || ' of ' || (select count(*) from public.timeline_steps where timeline_id = h and segment = 'conditions'); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a = 'all there, once of 6', 'moved back from Conditions with its template left on, and chosen again: two ticked for the first buyer, four for the next'); out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-31,-11,-10,18}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); s1 := public.timeline_state(h);
      perform pg_temp.rb_bars(h, '{-60,-41,-40,-12}'); perform pg_temp.rb_bars(h, '{30,51,52,80}'); perform pg_temp.rb_bars(h, '{-60,-41,-40,-12}'); perform pg_temp.rb_bars(h, '{-31,-11,-10,18}');
      a := case when public.timeline_state(h) = s1 then 'exactly as it was' else 'not as it was' end; perform public.agent_timeline_stage_set(h, 5, '{"starts_on":null}'); perform public.agent_timeline_stage_set(h, 5, jsonb_build_object('starts_on', public.timeline_today() + 2));
      a := a || ', then going live late: ' || pg_temp.rb_again(h, 'deadline_4wk') || ' in, ' || pg_temp.rb_look(h, 'deadline_4wk', false); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a = 'exactly as it was, then going live late: 7 in, all there, once', 'dates dragged twice and undone twice'); out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-31,-11,-10,18}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); update public.timeline_steps set on_date = on_date + 1, edited = true where timeline_id = h and title = 'Second open home'; perform public.agent_timeline_move(h, 4, 'Rb withdrawn', null); s1 := public.timeline_state(h);
      perform public.agent_timeline_dates(h, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', public.timeline_today() + 52, 'ends_on', public.timeline_today() + 80, 'shift', 62))); select count(*) into n from public.timeline_steps where timeline_id = h and title = 'Second open home' and time_round = 2;
      perform public.agent_timeline_dates(h, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', public.timeline_today() - 10, 'ends_on', public.timeline_today() + 18, 'shift', -62)));
      a := n || ', ' || case when public.timeline_state(h) = s1 then 'exactly as it was' else 'not as it was' end; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a = '1, exactly as it was', 'a step moved by hand goes along with the next campaign''s dates, and back again with the Undo'); out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-31,-11,-10,18}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); perform public.agent_timeline_move(h, 4, 'Rb withdrawn', null); perform pg_temp.rb_bars(h, '{-20,-6,-5,23}');
      perform public.agent_timeline_move(h, 5, null, null); update public.timeline_steps set done_at = now() where timeline_id = h and done_at is null and title in ('Second open home', 'All offers presented: you decide to accept, decline or counter');
      n := pg_temp.rb_again(h, 'deadline_4wk'); select string_agg(z.ct::text, ' ' order by z.position) into a from (select position, count(*) ct from public.timeline_steps where timeline_id = h group by position) z; a := n || ' in, there: ' || a; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a = '10 in, there: 2 2 2 2 2 1 1 1 1 1 1 1', 'the template left on while the home came back, its steps ticked in the second campaign, then off and on: the first campaign''s five are kept and none of the second''s doubles'); out := out || '(' || a || '); ';
    foreach to_ in array '{5,6}'::int[] loop
      begin
        h := pg_temp.rb_home(5, '{-60,-31,-30,-2}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); update public.property_timelines set stage = 7 where id = h; perform pg_temp.rb_bars(h, '{-60,-31,-30,-2,null,null,-9,5}'); perform pg_temp.rb_again(h, 'conditions'); perform pg_temp.rb_tick(h); s1 := public.timeline_state(h);
        perform public.agent_timeline_offer_fell(h, to_, array(select id from public.timeline_steps where timeline_id = h and stage in (7, 8) and done_at is null)); a := (public.agent_timeline_segment(h, 'conditions', true)->>'steps') || ' in, ' || pg_temp.rb_look(h, 'conditions', true) || '; off and on: ' || pg_temp.rb_again(h, 'conditions') || ', ' || pg_temp.rb_look(h, 'conditions', true) || '; the campaign: ' || pg_temp.rb_again(h, 'deadline_4wk') || ', ' || pg_temp.rb_any(h, 'deadline_4wk'); raise exception 'undo';
      exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
      CHECK(a like '4 in, all there, once; off and on: 4, all there, once; the campaign: 1, all there, once', 'an offer fell over, the next offer gets all its steps'); out := out || '(back to ' || to_ || ': ' || a || '); ';
    end loop;
    begin
      h := pg_temp.rb_home(7, '{-90,-70,-69,-41,null,null,-9,5}'); perform pg_temp.rb_again(h, 'conditions'); perform pg_temp.rb_tick(h); s1 := public.timeline_state(h); perform public.agent_timeline_offer_fell(h, 6); perform public.agent_timeline_offer_fell_undo(h);
      a := case when public.timeline_state(h) = s1 then 'exactly as it was' else 'not as it was' end || ', then off and on: ' || pg_temp.rb_again(h, 'conditions') || ' in, ' || pg_temp.rb_any(h, 'conditions'); raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a like 'exactly as it was, then off and on: _ in, all there, once', 'it didn''t fall over after all'); out := out || '(' || a || '); ';
    begin
      h := pg_temp.rb_home(5, '{-60,-41,-40,-12}'); perform pg_temp.rb_again(h, 'deadline_4wk'); perform pg_temp.rb_tick(h); s1 := public.timeline_state(h); j := public.agent_campaign_part(h, 'market', 'auction'); a := (j->>'steps') || ' in';
      perform public.agent_campaign_part_undo(h, (j->>'undo')::uuid); a := a || case when public.timeline_state(h) = s1 then ', exactly as it was' else ', not as it was' end; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then a := sqlerrm; end if; end;
    CHECK(a = '11 in, exactly as it was', 'the Undo of a choice that started the next campaign'); out := out || '(' || a || '); ';
  end;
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
        ('a middle name, and a new email', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Ann Rbowner'' where id = $1; update public.property_timelines set campaign_owner_new = ''{}'' where property_id = (select property_id from public.property_people where id = $1); update public.property_people set legal_name = ''Rb Ann Jane Rbowner'', email = ''rb-new@example.com'' where id = $1'),
        ('the middle name another one, and a new email', false, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rb Ann Jane Rbowner'' where id = $1; update public.property_timelines set campaign_owner_new = ''{}'' where property_id = (select property_id from public.property_people where id = $1); update public.property_people set legal_name = ''Rb Ann Kate Rbowner'', email = ''rb-new@example.com'' where id = $1'),
        ('one family trust typed over another', false, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''The Rbash Family Trust'' where id = $1; update public.property_timelines set campaign_owner_new = ''{}'' where property_id = (select property_id from public.property_people where id = $1); update public.property_people set legal_name = ''The Rbelm Family Trust'', email = ''rb-new@example.com'' where id = $1'),
        ('a trust with a new email', true, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''The Rbash Family Trust'' where id = $1; update public.property_timelines set campaign_owner_new = ''{}'' where property_id = (select property_id from public.property_people where id = $1); update public.property_people set legal_name = ''The Rbash Family Trust'', email = ''rb-new@example.com'' where id = $1'),
        ('one numbered company typed over another', false, 'update public.property_people set role = ''former'' where id = $2; update public.property_people set legal_name = ''Rbash Trustees 1 Limited'' where id = $1; update public.property_timelines set campaign_owner_new = ''{}'' where property_id = (select property_id from public.property_people where id = $1); update public.property_people set legal_name = ''Rbash Trustees 2 Limited'', email = ''rb-new@example.com'' where id = $1'),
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
    select string_agg(v.a || ' / ' || v.b, ', ') into x from (values ('Rb Rbowner', 'Rb Ann Rbowner', true), ('Rb A. Rbowner', 'Rb Ann Rbowner', true), ('Rb Ann Jane Rbowner', 'Rb Jane Rbowner', true), ('Rbash Holdings Ltd', 'Rbash Holdings Limited', true), ('Rb Ann Rbowner', 'rb  ann RBOWNER', true),
        ('Rb Ann Rbowner', 'Rb Jane Rbowner', false), ('Rb Ann Jane Rbowner', 'Rb Jane Ann Rbowner', false), ('Rb', 'Rbash', false), ('The Rbash Family Trust', 'The Rbash Trust', false), ('Rb Ann Rbowner', 'Rb Ann Rbowner Trust', false), ('Rb Ann Rbowner', '', false), ('Rb Ann Rbowner', null, false)) v(a, b, same)
      where public.campaign_same_owner(v.a, v.b) is distinct from v.same or public.campaign_same_owner(v.b, v.a) is distinct from v.same;
    CHECK(x is null, 'names: the same owner with a middle name or an initial more or less, another when the middle names differ or it is another trust'); out := out || coalesce('BUT ' || x || '; ', '');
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

  -- with the jobs ahead of it: 092's kinds of event are still allowed, and 096's list of what goes with a removed file names a package
  CHECK((select bool_and(position('''' || k || '''' in pg_get_constraintdef(kc.oid)) > 0) from pg_constraint kc, unnest(array['shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed', 'expiry_done']) k
    where kc.conrelid = 'public.appraisal_events'::regclass and kc.conname = 'appraisal_events_kind_check'), 'every kind of appraisal event is allowed, the sharing ones too');
  insert into public.properties (address) values ('RB 3 Rbcampaign Street, Rbvale') returning id into rid; perform public.timeline_start(rid, 'rb'); select id into tm from public.property_timelines where property_id = rid and closed_at is null;
  j := public.property_goes_with(rid); CHECK(position('marketing package' in j::text) = 0, 'no package chosen: none on the list of what goes with a removed file');
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  j2 := public.agent_campaign_package(tm, '{"pkg":"rb","items":{"rb_one":1}}', null);
  execute 'reset role';
  j2 := public.property_goes_with(rid); CHECK(j2->'goes' @> '[{"key":"package","n":1,"text":"1 marketing package"}]' and j2->>'seen' <> j->>'seen' and public.property_remove_block(rid) = '', 'a chosen package is on the list, and the file can still be removed');
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated'; perform public.agent_campaign_share(tm, true); execute 'reset role';
  CHECK(public.property_remove_block(rid) <> '', 'a campaign that was shared keeps its file');

  -- 097: two doubled homes joined. The person who comes across keeps the day their row was made, and still never sees the shot list an earlier
  -- owner of the home kept gave; and a package chosen on the one that goes is said on both sides before he taps
  select * into c from rb_dbl where k = 'before'; CHECK(public.agent_campaign_show(c.keep)->'tim'->>'buyers_before' = 'true', 'homes joined before 098 went on: the earlier owner''s shot list is held from who came across');
  select * into c from rb_dbl where k = 'after'; select id into tw from public.property_timelines where property_id = c.go and closed_at is null;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  perform public.agent_campaign_buyers_ok((select id from public.property_timelines where property_id = c.keep and closed_at is null), true); perform public.agent_campaign_package(tw, '{"pkg":"rb","items":{"rb_one":1}}', null);
  j := public.agent_double_get('home', c.keep, c.go); j2 := case when j->'a'->>'id' = c.keep::text then j->'a' else j->'b' end;
  CHECK(j->>'state' = 'ready' and (case when j->'a'->>'id' = c.keep::text then j->'b' else j->'a' end)->'lines' ? 'Marketing package' and not (j2->'lines' ? 'Marketing package') and j2->'keep'->'stays' ? 'The marketing package chosen on the other one stays on the file in Removed. Choose it again on the one you keep.', 'a doubled home''s package is on its side, and he is told it stays behind');
  j := public.agent_home_double_join(c.keep, c.go, j->>'seen');
  execute 'reset role';
  CHECK(j->>'state' = 'joined' and (select property_id = c.keep and role = 'owner' and created_at < now() - interval '8 days' from public.property_people where id = c.who), 'joined, and the person comes across as an owner with their old date');
  j := public.agent_campaign_show(c.keep); CHECK(j->'shots' = '[]' and j->'tim'->>'buyers_before' = 'true' and j->'tim'->>'buyers_ok' = 'false', 'and the earlier owner''s shot list is held from them, whatever he had said before they came');
  perform public.agent_campaign_buyers_ok(c.tl, true); CHECK(jsonb_array_length(public.agent_campaign_show(c.keep)->'shots') = 1, 'until he says it is right for them');
  -- already shared, so an owner is brought in as a contact: held all the same, and once made an owner
  select * into c from rb_dbl where k = 'shared'; perform public.agent_campaign_buyers_ok(c.tl, true); perform public.agent_campaign_share(c.tl, true);
  j := public.agent_home_double_join(c.keep, c.go, public.agent_double_get('home', c.keep, c.go)->>'seen');
  CHECK(j->>'state' = 'joined' and (select property_id = c.keep and role = 'contact' from public.property_people where id = c.who) and public.agent_campaign_show(c.keep)->'shots' = '[]', 'an owner brought in as a contact to a campaign already shared: the shot list is held again');
  update public.property_people set role = 'owner' where id = c.who; CHECK(public.agent_campaign_show(c.keep)->'shots' = '[]', 'and once made an owner');
  select * into c from rb_dbl where k = 'nobody'; j := public.agent_home_double_join(c.keep, c.go, public.agent_double_get('home', c.keep, c.go)->>'seen');
  CHECK(j->>'state' = 'joined' and jsonb_array_length(public.agent_campaign_show(c.keep)->'shots') = 1, 'a plan made with nobody on the file isn''t an earlier owner''s, whoever comes across');

  raise exception 'ROLLBACK % wrong. %', bad, out;
end $t$;
