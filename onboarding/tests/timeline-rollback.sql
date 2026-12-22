-- Rollback test for migration 073 (One timeline per property). Run with onboarding/tests/timeline-rollback.js, which puts the whole
-- migration inside the block (so one statement applies it, runs the checks and then raises, which undoes it all) and expands the two
-- shorthands: CHECK (condition, label) and REFUSED (statement, label). Nothing is kept: no table, function, trigger, policy or row.
-- Lower case reads as expected; a line in CAPITALS means a value was wrong or something that should have been refused was allowed; the
-- first line counts them.
-- Needs 072 applied first (on live it is; on the local stand-in: tests/contact-profiles-standin.sql's chain to 071, then that file and
-- 072, then tests/timeline-standin.sql).
-- Written to run as the practice run on LIVE too (once Tim says "ready", by the thread, never the builder; it reads
-- tests/timeline-practice.sql, this output kept in the repository). It only reads what is already there (counts and fingerprints, to
-- show nothing stored changes but the new tables) and writes invented rows of its own inside the block (addresses "RB n Rbtimeline
-- Street, Rbvale", emails at example.com, and one made-up auth.users id with no email, for a party to an agreement), all undone by
-- the final raise. Nothing is emailed (no function here sends anything: the seller's comment makes a contact_messages row; the email
-- would be the page's later call to notify). It prints counts and true or false only: never a name, address or email from a real row.
do $t$
declare out text := ''; bad int := 0; j jsonb; j2 jsonb; n int; n2 int; x text; ok boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  owner_c text := '{"email":"rb-tl-owner@example.com","sub":"44444444-4444-4444-4444-444444444401","role":"authenticated"}';
  stranger text := '{"email":"rb-tl-stranger@example.com","sub":"44444444-4444-4444-4444-444444444402","role":"authenticated"}';
  guard_before text; trg_before text; pol_before text; props_before text; ags_before text; sig_before text; pev_before int; fns_before text;
  real_props int; real_files int; real_leadplaces int;
  pa uuid; pb uuid; pc uuid; pd uuid; pe uuid; pf uuid; pg uuid; ph uuid; ag uuid; lead1 jsonb; lid uuid; ta uuid; tb uuid; tc uuid; td uuid; te uuid; tf uuid; tg uuid; th uuid;
  s1 uuid; s2 uuid; s3 uuid; own uuid; cid uuid; mid uuid; today date := (now() at time zone 'Pacific/Auckland')::date; addr text;
  p19 uuid; t19 uuid; k19 text; pq uuid; tq uuid; tq2 uuid; pr uuid; px uuid; tx uuid; s4 uuid; ag2 uuid; py uuid; ty uuid;
  owner_sub uuid := '44444444-4444-4444-4444-444444444401';
  u13 jsonb; snaps jsonb[]; undos jsonb[]; i13 int; g13 int; k13 int; f13 int; d13 date; e13 date;
  o1 uuid; o2 uuid; o3 uuid; o4 uuid; o5 uuid; o6 uuid; o7 uuid; o8 uuid; h64 text := repeat('a1', 32);
  new_c text := '{"email":"rb-tl-new@example.com","sub":"44444444-4444-4444-4444-444444444403","role":"authenticated"}';
  eight_c text := '{"email":"rb-tl-eight@example.com","sub":"44444444-4444-4444-4444-444444444404","role":"authenticated"}';
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.property_timelines') is not null then raise exception 'STOPPED: 073 is already applied here'; end if;
  -- what must not change
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into props_before from public.properties q;
  select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;
  select count(*) into pev_before from public.property_events;
  -- invented homes already on file before 073, at different points, for the backfill
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address, created_at) values ('RB 11 Rbtimeline Street, Rbvale', now() - interval '30 days') returning id into pf;
  insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), pf, 'address', now() - interval '20 days');
  insert into public.properties (address, created_at) values ('RB 12 Rbtimeline Street, Rbvale', now() - interval '60 days') returning id into pg;
  insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (pg, 'RB 12 Rbtimeline Street, Rbvale', 'countersigned', now() - interval '30 days', now() - interval '10 days');
  insert into public.properties (address, stage) values ('RB 13 Rbtimeline Street, Rbvale', 'withdrawn') returning id into ph;
  lead1 := public.agent_lead_create('{"kind":"seller","address":"RB 14 Rbtimeline Street, Rbvale","name":"Rb Timeline Fourteen","email":"rb-tl-fourteen@example.com"}'::jsonb);
  update public.leads set connected_at = now() - interval '5 days' where id = (lead1->>'id')::uuid;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into props_before from public.properties q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ags_before from public.agreements q where q.address not like 'RB % Rbtimeline Street, Rbvale';
  select count(*), count(*) filter (where not profile_only), count(*) filter (where profile_only and exists (select 1 from public.leads l where l.property_id = p.id and l.kind = 'seller'))
    into real_props, real_files, real_leadplaces from public.properties p;

  -- ── apply 073 ──
  execute $mig$__MIGRATION__$mig$;

  -- 1. the backfill: every file and every place with a seller lead has one timeline; no profile-only place without a lead has one
  CHECK((select count(*) from public.property_timelines) = real_files + real_leadplaces, 'backfill: one timeline per file and lead place');
  CHECK(not exists (select 1 from public.property_timelines t join public.properties p on p.id = t.property_id where p.profile_only and not exists (select 1 from public.leads l where l.property_id = p.id and l.kind = 'seller')), 'backfill: no timeline for a place with no lead');
  CHECK(not exists (select 1 from public.property_timelines t where (select count(*) from public.timeline_stages s where s.timeline_id = t.id) <> 9), 'backfill: nine stages each');
  CHECK(not exists (select 1 from public.timeline_stages where stage = 6 and (starts_on is not null or ends_on is not null)), 'backfill: no date on negotiate');
  CHECK(not exists (select 1 from public.property_timelines t where t.stage <> public.timeline_real_stage(t.property_id)), 'backfill: each at its real stage');
  CHECK((select stage from public.property_timelines where property_id = pf) = 3 and (select starts_on from public.timeline_stages s join public.property_timelines t on t.id = s.timeline_id where t.property_id = pf and s.stage = 3) = today - 20, 'backfill: a first visit is appraise, dated');
  CHECK((select stage from public.property_timelines where property_id = pg) = 5 and (select ends_on from public.timeline_stages s join public.property_timelines t on t.id = s.timeline_id where t.property_id = pg and s.stage = 4) = today - 10, 'backfill: countersigned is campaign, list ends then');
  CHECK((select stage from public.property_timelines where property_id = ph) = 2, 'backfill: withdrawn is warm');
  CHECK((select t.stage from public.property_timelines t join public.leads l on l.property_id = t.property_id where l.id = (lead1->>'id')::uuid) = 2, 'backfill: a connected lead is warm');
  out := out || 'stages backfilled: ' || coalesce((select string_agg(s || '=' || c, ' ' order by s) from (select stage s, count(*) c from public.property_timelines group by 1) z), 'none') || '; ';
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.properties q) = props_before, 'backfill: no property row changed');
  CHECK((select count(*) from public.property_events) = pev_before, 'backfill: no event written');
  CHECK((select count(*) from public.timeline_templates where kind = 'segment') = 5 and (select count(*) from public.timeline_templates where kind = 'whole') = 3, 'eight starting templates');

  -- 2. the starting triggers
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('RB 1 Rbtimeline Street, Rbvale') returning id into pa;
  select id into ta from public.property_timelines where property_id = pa and closed_at is null;
  CHECK(ta is not null and (select stage from public.property_timelines where id = ta) = 1, 'a new file starts at capture');
  CHECK((select starts_on from public.timeline_stages where timeline_id = ta and stage = 1) = today, 'capture dated today');
  CHECK(public.timeline_start(pa, 'again') = ta and (select count(*) from public.property_timelines where property_id = pa) = 1, 'starting twice keeps one');
  lead1 := public.agent_lead_create('{"kind":"seller","address":"RB 2 Rbtimeline Street, Rbvale","name":"Rb Timeline Two","email":"rb-tl-two@example.com"}'::jsonb);
  lid := (lead1->>'id')::uuid; select property_id into pb from public.leads where id = lid;
  CHECK(pb is not null and (select profile_only from public.properties where id = pb), 'a lead''s place is profile only');
  select id into tb from public.property_timelines where property_id = pb and closed_at is null;
  CHECK(tb is not null and (select stage from public.property_timelines where id = tb) = 1, 'a lead''s place gets a timeline at capture');
  -- a place someone owns, recorded on their profile only (no lead): none
  select contact_id into cid from public.leads where id = lid;
  j := public.agent_contact_owns(cid, '{"address":"RB 3 Rbtimeline Street, Rbvale","current":true}'::jsonb); pc := (j->>'property_id')::uuid;
  CHECK(pc is not null and (select profile_only from public.properties where id = pc) and not exists (select 1 from public.property_timelines where property_id = pc), 'a place someone owns gets none');

  -- 3. suggestions, from the records only, never moving by themselves
  update public.leads set connected_at = now() where id = lid;
  j := public.agent_timeline_get(pb);
  CHECK((j->'suggestion'->>'to')::int = 2 and j->'suggestion'->>'sign' = 'connected:' || lid, 'connected suggests warm');
  CHECK((select stage from public.property_timelines where id = tb) = 1, 'a suggestion never moves it');
  perform public.agent_timeline_snooze(tb, j->'suggestion'->>'sign');
  CHECK(public.agent_timeline_get(pb)->'suggestion' = 'null'::jsonb, 'not yet hides it');
  insert into public.first_visits (id, property_id, started_from) values (gen_random_uuid(), pb, 'address');
  CHECK(public.agent_timeline_get(pb)->'suggestion'->>'to' = '3', 'a first visit, a new sign, suggests appraise again');
  CHECK(not (select profile_only from public.properties where id = pb) and (select count(*) from public.property_timelines where property_id = pb) = 1, 'the place became a file and keeps its one timeline');

  -- 4. moves, forward and back, each written to property_events
  j := public.agent_timeline_move(tb, 3, null, public.agent_timeline_get(pb)->'suggestion'->>'sign');
  CHECK((select stage from public.property_timelines where id = tb) = 3, 'moved to appraise');
  CHECK((select starts_on from public.timeline_stages where timeline_id = tb and stage = 3) = today and (select start_confirmed from public.timeline_stages where timeline_id = tb and stage = 3), 'appraise starts today, confirmed');
  CHECK((select count(*) from public.property_events where property_id = pb and kind = 'timeline_stage' and detail->>'direction' = 'forward' and (detail->>'from')::int = 1 and (detail->>'to')::int = 3) = 1, 'forward move recorded');
  REFUSED(perform public.agent_timeline_move(tb, 2, '', null), 'going back without a reason');
  perform public.agent_timeline_move(tb, 2, 'Not ready after the appraisal', null);
  CHECK((select count(*) from public.property_events where property_id = pb and kind = 'timeline_stage' and detail->>'direction' = 'back' and detail->>'reason' = 'Not ready after the appraisal') = 1, 'back move recorded with its reason');
  CHECK((select stage from public.properties where id = pb) = 'appraisal', 'the legal stage is untouched');
  CHECK(public.agent_timeline_get(pb)->'suggestion' = 'null'::jsonb, 'going back puts aside the sign that points forward again');
  REFUSED(perform public.agent_timeline_move(tb, 2, 'x', null), 'moving to where it is');
  REFUSED(perform public.agent_timeline_move(tb, 10, null, null), 'a tenth stage');
  perform public.agent_timeline_move(tb, 3, null, null);

  -- 5. Negotiate never takes a date
  REFUSED(perform public.agent_timeline_stage_set(tb, 6, '{"starts_on":"2027-02-10"}'), 'a date on negotiate');
  REFUSED(perform public.agent_timeline_dates(tb, '[{"stage":6,"starts_on":"2027-02-10","ends_on":"2027-02-12"}]'), 'negotiate dates in a batch');
  REFUSED(perform public.agent_timeline_step(tb, '{"action":"add","stage":6,"title":"Offer day","on_date":"2027-02-10"}'), 'a dated negotiate step');
  REFUSED(perform public.agent_timeline_stage_set(tb, 5, '{"starts_on":"2027-02-10","ends_on":"2027-02-01"}'), 'an end before the start');
  REFUSED(perform public.agent_timeline_stage_set(tb, 5, '{"starts_on":"2027-13-40"}'), 'a date that isn''t one');
  REFUSED(perform public.agent_timeline_stage_set(tb, 2, '{"hidden":true}'), 'hiding a stage the seller never sees');

  -- 6. plan from a date: whole template, stage dates, target
  perform public.agent_timeline_whole(tb, 'residential');
  j := public.agent_timeline_get(pb);
  CHECK(j->'timeline'->'segments' = '["nurture","sale_deadline","conditions","settlement"]'::jsonb, 'residential puts its four segments on');
  CHECK((select count(*) from public.timeline_steps where timeline_id = tb and segment = 'sale_deadline') = 10, 'sale by deadline has its ten steps');
  CHECK(not exists (select 1 from public.timeline_steps where timeline_id = tb and stage = 5 and on_date is not null), 'campaign steps undated with no campaign dates (ghosts)');
  CHECK((select method from public.timeline_methods where timeline_id = tb and ended_on is null) = 'deadline' and (select finish_at from public.timeline_methods where timeline_id = tb and ended_on is null) is null, 'deadline method, no finish date yet');
  j := public.agent_timeline_dates(tb, '[{"stage":3,"ends_on":"2027-02-01"},{"stage":4,"starts_on":"2027-02-01","ends_on":"2027-02-22"},{"stage":5,"starts_on":"2027-02-22","ends_on":"2027-03-14"},{"stage":7,"starts_on":"2027-03-14","ends_on":"2027-03-28"},{"stage":8,"starts_on":"2027-03-28","ends_on":"2027-05-09"}]',
    '{"kind":"sold","date":"2027-03-31"}');
  CHECK((j->'timeline'->>'target_kind') = 'sold' and (j->'timeline'->>'target_date') = '2027-03-31', 'target saved');
  CHECK((select on_date from public.timeline_steps where timeline_id = tb and title = 'Goes live online') = date '2027-02-22', 'steps dated from the bar (start)');
  CHECK((select on_date from public.timeline_steps where timeline_id = tb and title = 'Deadline closes') = date '2027-03-14', 'steps dated from the bar (end)');
  CHECK((select on_date from public.timeline_steps where timeline_id = tb and title = 'Commission received') = date '2027-05-10', 'settlement checklist from its end');
  CHECK(not (select start_confirmed from public.timeline_stages where timeline_id = tb and stage = 5), 'planned dates are estimates');
  -- drag: the campaign moves a week later, steps move with it; a proposed finish on its end follows a stretch
  perform public.agent_timeline_method(tb, '{"action":"set","method":"deadline","finish_at":"2027-03-14T16:00:00+13:00","finish_basis":"proposed"}');
  perform public.agent_timeline_dates(tb, '[{"stage":5,"starts_on":"2027-03-01","ends_on":"2027-03-21","shift":7}]');
  CHECK((select on_date from public.timeline_steps where timeline_id = tb and title = 'Goes live online') = date '2027-03-01', 'steps move with the bar');
  CHECK((select (finish_at at time zone 'Pacific/Auckland')::date from public.timeline_methods where timeline_id = tb and ended_on is null) = date '2027-03-21', 'a proposed finish follows the end');
  -- confirm a date
  perform public.agent_timeline_stage_set(tb, 5, '{"start_confirmed":true,"note":"Rb note only Tim reads","hidden":false}');
  CHECK((select start_confirmed from public.timeline_stages where timeline_id = tb and stage = 5), 'start confirmed');
  -- no date yet: an open time frame
  perform public.agent_timeline_dates(tb, '[]', '{"kind":"none","open_ended":true}');
  CHECK((select open_ended and target_date is null from public.property_timelines where id = tb), 'open time frame');
  REFUSED(perform public.agent_timeline_dates(tb, '[]', '{"kind":"sold"}'), 'sold by with no date');

  -- 7. steps: own, ticked and changed stay when a segment comes off; the rest go
  s1 := (public.agent_timeline_step(tb, '{"action":"add","stage":5,"title":"Rb own step","on_date":"2027-03-05","at_time":"10am"}')->>'id')::uuid;
  select id into s2 from public.timeline_steps where timeline_id = tb and title = 'First open home';
  perform public.agent_timeline_step(tb, jsonb_build_object('action', 'tick', 'id', s2, 'done', true));
  select id into s3 from public.timeline_steps where timeline_id = tb and title = 'Second open home';
  perform public.agent_timeline_step(tb, jsonb_build_object('action', 'edit', 'id', s3, 'on_date', '2027-03-13'));
  j := public.agent_timeline_segment(tb, 'sale_deadline', false);
  CHECK((j->>'steps')::int = 8, 'removing the segment took its eight untouched steps');
  CHECK(exists (select 1 from public.timeline_steps where id = s1) and exists (select 1 from public.timeline_steps where id = s2) and exists (select 1 from public.timeline_steps where id = s3), 'own, ticked and changed steps stay');
  CHECK(not exists (select 1 from public.timeline_methods where timeline_id = tb and ended_on is null and segment = 'sale_deadline'), 'its method came off');
  perform public.agent_timeline_segment(tb, 'auction', true);
  CHECK((select method from public.timeline_methods where timeline_id = tb and ended_on is null) = 'auction', 'auction segment brings its method');
  REFUSED(perform public.agent_timeline_segment(tb, 'nope', true), 'a template not on the list');
  j := public.agent_timeline_clear_steps(tb);
  CHECK(exists (select 1 from public.timeline_steps where id = s1) and exists (select 1 from public.timeline_steps where id = s2) and not exists (select 1 from public.timeline_steps where timeline_id = tb and segment is not null and done_at is null and not edited), 'clear all steps keeps his own, ticked and changed');
  perform public.agent_timeline_step(tb, jsonb_build_object('action', 'remove', 'id', s1));
  CHECK(not exists (select 1 from public.timeline_steps where id = s1), 'a step removed');

  -- 8. methods: finish date only for the ultimatum ones; no sale, then another method after a pause
  REFUSED(perform public.agent_timeline_method(tb, '{"action":"set","method":"priced","finish_at":"2027-03-14T16:00:00+13:00"}'), 'a finish date on a priced sale');
  perform public.agent_timeline_method(tb, '{"action":"set","method":"deadline","starts_on":"2026-11-10","finish_at":"2026-12-01T16:00:00+13:00","finish_basis":"specified"}');
  j := public.agent_timeline_method(tb, '{"action":"next","method":"negotiation","pause_until":"2027-01-10"}');
  CHECK(j->>'method' = 'negotiation' and j->>'finish_at' is null and (j->>'pause_until') = '2027-01-10' and (j->>'starts_on') = '2027-01-10', 'by negotiation after a pause');
  CHECK((select ended_how from public.timeline_methods where timeline_id = tb and method = 'deadline' and ended_on is not null order by position desc limit 1) = 'no_sale', 'the deadline stays on the line, ended with no sale');
  REFUSED(perform public.agent_timeline_method(tb, '{"action":"next","method":"auction","pause_until":"2020-01-01"}'), 'a pause that ends before');

  -- 9. the signed schedule: copied in, never changed
  insert into public.properties (address) values ('RB 4 Rbtimeline Street, Rbvale') returning id into pd;
  select id into td from public.property_timelines where property_id = pd;
  insert into public.agreements (property_id, address, status, countersigned_at, config) values (pd, 'RB 4 Rbtimeline Street, Rbvale', 'countersigned', now(),
    '{"method":"Deadline sale","schedule":{"phases":[{"title":"Pre-listing period","start":"2027-01-11","items":[]},{"title":"Pre-marketing period","start":"2027-01-12","items":[]},{"title":"Marketing period","start":"2027-01-20","items":[]},{"title":"Offer phase","start":"2027-02-09","items":[]},{"title":"Agreement phase","start":"2027-02-23","items":[]}],"events":[{"date":"2027-01-20","time":"","title":"Listing goes live online"},{"date":"2027-01-23","time":"11:00am","title":"First open home"},{"date":"2027-02-09","time":"4:00pm","title":"Deadline closes"}]}}')
    returning id into ag;
  x := (select md5(to_jsonb(a)::text) from public.agreements a where a.id = ag);
  CHECK(public.agent_timeline_get(pd)->'suggestion'->>'to' = '5', 'countersigned suggests campaign');
  CHECK((public.agent_timeline_get(pd)->'schedule'->>'events')::int = 3, 'the signed schedule is offered');
  perform public.agent_timeline_move(td, 5, null, null);
  j := public.agent_timeline_from_schedule(td);
  CHECK((select starts_on from public.timeline_stages where timeline_id = td and stage = 5) = date '2027-01-20' and (select ends_on from public.timeline_stages where timeline_id = td and stage = 5) = date '2027-02-09', 'campaign dates from schedule 7');
  CHECK((select count(*) from public.timeline_steps where timeline_id = td and segment = 'signed_schedule') = 3, 'its three key dates as steps');
  CHECK((select method || ':' || finish_basis || ':' || to_char(finish_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') from public.timeline_methods where timeline_id = td and ended_on is null) = 'deadline:agreed:2027-02-09 16:00', 'deadline from the agreement, as agreed');
  perform public.agent_timeline_from_schedule(td);
  CHECK((select count(*) from public.timeline_steps where timeline_id = td and segment = 'signed_schedule') = 3, 'starting again doesn''t copy twice');
  CHECK((select md5(to_jsonb(a)::text) from public.agreements a where a.id = ag) = x, 'the signed agreement is unchanged');
  REFUSED(perform public.agent_timeline_from_schedule(ta), 'no schedule to start from');

  -- 10. the seller's view: stages 3 to 8, no notes, nothing hidden, no date on negotiate, conditions and settlement by the offer
  insert into public.properties (address) values ('RB 5 Rbtimeline Street, Rbvale') returning id into pe;
  select id into te from public.property_timelines where property_id = pe;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pe, 1, 'Rb Owner Five', 'Rb', 'rb-tl-owner@example.com', 'owner');
  -- they also signed this round's agency agreement (made up, no email; rolled back with the block): after new owners they stay a party to it
  insert into auth.users (id) values (owner_sub);
  insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (pe, 'RB 5 Rbtimeline Street, Rbvale', 'countersigned', now() - interval '40 days', now() - interval '30 days') returning id into ag2;
  insert into public.agreement_people (agreement_id, user_id, legal_name, position) values (ag2, owner_sub, 'Rb Owner Five', 1);
  perform public.agent_timeline_dates(te, '[{"stage":4,"starts_on":"2027-02-01","ends_on":"2027-02-22"},{"stage":5,"starts_on":"2027-02-22","ends_on":"2027-03-14"},{"stage":7,"starts_on":"2027-03-14","ends_on":"2027-03-28"},{"stage":8,"starts_on":"2027-03-28","ends_on":"2027-05-09"}]');
  perform public.agent_timeline_stage_set(te, 5, '{"note":"Rb secret note"}');
  perform public.agent_timeline_stage_set(te, 4, '{"hidden":true}');
  perform public.agent_timeline_step(te, '{"action":"add","stage":5,"title":"Rb hidden step","on_date":"2027-02-25","hidden":true}');
  perform public.agent_timeline_step(te, '{"action":"add","stage":5,"title":"Rb open home","on_date":"2027-02-27","at_time":"11am"}');
  perform public.agent_timeline_step(te, '{"action":"add","stage":8,"title":"Rb settlement day","on_date":"2027-05-09"}');
  perform public.agent_timeline_step(te, '{"action":"add","stage":2,"title":"Rb nurture call"}');
  perform public.agent_timeline_method(te, '{"action":"set","method":"priced"}');
  perform set_config('request.jwt.claims', owner_c, true);
  j := public.vendor_timeline_read(pe);
  CHECK((select array_agg((s->>'stage')::int order by (s->>'stage')::int) from jsonb_array_elements(j->'stages') s) = array[3,5,6,7,8], 'the seller sees 3, 5, 6, 7, 8 (4 hidden)');
  CHECK(position('Rb secret note' in j::text) = 0 and position('"note"' in j::text) = 0, 'no note reaches the seller');
  CHECK(position('Rb hidden step' in j::text) = 0 and position('Rb nurture call' in j::text) = 0, 'no hidden or Warm step');
  CHECK(position('Rb open home' in j::text) > 0, 'a visible step');
  CHECK((select s->>'starts_on' is null and (s->>'by_offer')::boolean from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8), 'settlement: to be set by the offer');
  CHECK((select st->>'on_date' is null from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') st where (s->>'stage')::int = 8), 'a settlement step undated before an accepted offer');
  CHECK((select s->>'starts_on' is null and s->>'ends_on' is null from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 6), 'negotiate has no date');
  CHECK((select m->>'finish_at' is null from jsonb_array_elements(j->'methods') m limit 1), 'a priced sale shows no finish');
  CHECK(public.vendor_timelines_mine() @> jsonb_build_array(jsonb_build_object('property_id', pe)), 'listed as theirs');
  REFUSED(perform public.vendor_timeline_read(pa), 'a seller reading another home');
  REFUSED(perform public.agent_timeline_get(pe), 'a seller reading Tim''s view');
  REFUSED(perform public.agent_timeline_move(te, 4, null, null), 'a seller moving a stage');
  j := public.vendor_timeline_comment(pe, 5, 'Rb can we move the open home?');
  CHECK(j->>'id' is not null and j->>'message_id' is not null, 'the comment is kept and passed to Send a message');
  CHECK((select page from public.contact_messages where id = (j->>'message_id')::uuid) = 'Your timeline', 'its message names the timeline');
  mid := (j->>'message_id')::uuid; cid := (j->>'id')::uuid;
  REFUSED(perform public.vendor_timeline_comment(pe, 4, 'Rb hidden stage'), 'a comment on a hidden stage');
  REFUSED(perform public.vendor_timeline_comment(pe, 2, 'Rb warm'), 'a comment on warm');
  perform set_config('request.jwt.claims', stranger, true);
  REFUSED(perform public.vendor_timeline_read(pe), 'a stranger reading');
  REFUSED(perform public.vendor_timeline_comment(pe, null, 'Rb hi'), 'a stranger commenting');
  CHECK(public.vendor_timelines_mine() = '[]'::jsonb, 'a stranger has none');
  perform set_config('request.jwt.claims', agent, true);
  CHECK((select jsonb_array_length(b->'comments') from jsonb_array_elements(public.agent_timelines_brief(array[pe])) b) = 1, 'the comment on Needs you');
  n := public.agent_timeline_comments_seen(array[cid]);
  CHECK(n = 1 and (select done_at is not null from public.contact_messages where id = mid), 'seen, and its message done');

  -- 11. new owners: the old timeline is kept read only and a fresh one starts
  update public.properties set stage = 'settled' where id = pe;
  perform public.agent_reopen_property(pe, true);
  CHECK((select count(*) from public.property_timelines where property_id = pe) = 2 and (select closed_at is not null from public.property_timelines where id = te), 'new owners: old closed, a fresh one');
  CHECK((select cycle from public.property_timelines where property_id = pe and closed_at is null) = 2, 'the fresh one is round 2');
  REFUSED(perform public.agent_timeline_move(te, 6, null, null), 'moving an old round');
  REFUSED(perform public.agent_timeline_step(te, '{"action":"add","stage":5,"title":"Rb late"}'), 'a step on an old round');
  REFUSED(update public.timeline_stages set note = 'x' where timeline_id = te and stage = 5, 'changing an old round directly');
  CHECK(public.agent_timeline_get(pe, te)->'timeline'->>'closed_at' is not null, 'the old round still reads');
  CHECK((select stage from public.property_timelines where property_id = pe and closed_at is null) = 1, 'the fresh one starts at capture, not at the old settlement');
  REFUSED(delete from public.timeline_steps where timeline_id = te, 'deleting an old round''s steps');
  REFUSED(delete from public.timeline_stages where timeline_id = te, 'deleting an old round''s stages');
  REFUSED(delete from public.timeline_methods where timeline_id = te, 'deleting an old round''s methods');
  REFUSED(delete from public.timeline_comments where timeline_id = te, 'deleting an old round''s comments');
  -- the past owner is still a party to their own agreement, but never reads or comments on the new owners' timeline
  perform set_config('request.jwt.claims', owner_c, true);
  CHECK(public.is_property_party(pe), 'the past owner still reaches their own agreement');
  REFUSED(perform public.vendor_timeline_read(pe), 'a past owner reading the new owners'' timeline');
  REFUSED(perform public.vendor_timeline_comment(pe, null, 'Rb old owner'), 'a past owner commenting on it');
  CHECK(not (public.vendor_timelines_mine() @> jsonb_build_array(jsonb_build_object('property_id', pe))), 'not listed for the past owner');
  perform set_config('request.jwt.claims', agent, true);
  update public.properties set stage = 'appraisal' where id = pe;

  -- 12. templates in Settings
  j := public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb open homes","blurb":"Rb","steps":[{"stage":5,"title":"Rb open","day":2,"time":"11am"}],"lengths":{"5":21}}');
  CHECK(j->>'key' = 'rb_open_homes' and j->'stages' = '[5]'::jsonb, 'a new segment on his list');
  REFUSED(perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad","steps":[{"stage":12,"title":"x"}]}'), 'a step in a tenth stage');
  REFUSED(perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad","lengths":{"6":3}}'), 'a length on negotiate');
  REFUSED(perform public.agent_timeline_template_save(null, '{"kind":"whole","name":"Rb bad","parts":["nope"]}'), 'a whole template of unknown parts');
  perform public.agent_timeline_template_save('residential', '{"name":"Rb residential"}');
  CHECK((select name from public.timeline_templates where key = 'residential') = 'Rb residential' and (select cardinality(parts) from public.timeline_templates where key = 'residential') = 4, 'renamed, parts kept');
  perform public.agent_timeline_template_archive('rb_open_homes', true);
  REFUSED(perform public.agent_timeline_segment(ta, 'rb_open_homes', true), 'an archived template');

  -- 13. who may do what: nobody writes directly; anon runs nothing; a seller reads no table
  perform set_config('request.jwt.claims', agent, true);
  execute 'set local role authenticated';
  REFUSED(insert into public.property_timelines (property_id, stage) values (pa, 3), 'Tim writing a timeline directly');
  REFUSED(update public.timeline_stages set note = 'x' where timeline_id = ta, 'Tim writing a stage directly');
  REFUSED(delete from public.timeline_steps where timeline_id = tb, 'Tim deleting steps directly');
  REFUSED(perform public.timeline_start(pa, 'x'), 'calling an internal helper');
  CHECK((select count(*) from public.property_timelines) > 0, 'Tim reads the timelines');
  perform set_config('request.jwt.claims', owner_c, true);
  CHECK((select count(*) from public.property_timelines) = 0 and (select count(*) from public.timeline_steps) = 0 and (select count(*) from public.timeline_comments) = 0, 'a seller reads no table');
  execute 'reset role';
  execute 'set local role anon';
  REFUSED(perform public.vendor_timeline_read(pe), 'anon reading a timeline');
  REFUSED(perform public.agent_timelines_brief(null), 'anon reading the brief');
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true);

  -- 15. new owners start afresh: nothing from the earlier round (the settlement, its offer, agreement, first visit) carries over
  insert into public.properties (address, created_at) values ('RB 7 Rbtimeline Street, Rbvale', now() - interval '200 days') returning id into pq;
  insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), pq, 'address', now() - interval '150 days');
  insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (pq, 'RB 7 Rbtimeline Street, Rbvale', 'countersigned', now() - interval '140 days', now() - interval '130 days');
  insert into public.property_offers (property_id, created_at) values (pq, now() - interval '100 days');
  update public.properties set stage = 'settled', stage_at = now() - interval '20 days' where id = pq;
  select id into tq from public.property_timelines where property_id = pq and closed_at is null;
  CHECK(public.timeline_real_stage(pq) = 9, 'round 1: a settled home is at re-circle');
  perform public.agent_reopen_property(pq, true);
  select id into tq2 from public.property_timelines where property_id = pq and closed_at is null;
  CHECK(tq2 is not null and tq2 <> tq and (select closed_at is not null from public.property_timelines where id = tq), 'new owners: a fresh timeline');
  CHECK((select stage from public.property_timelines where id = tq2) = 1, 'round 2 starts at capture, not re-circle');
  CHECK((select starts_on from public.timeline_stages where timeline_id = tq2 and stage = 1) = today and not exists (select 1 from public.timeline_stages where timeline_id = tq2 and stage > 1 and starts_on is not null), 'round 2: only capture dated (today)');
  CHECK(public.agent_timeline_get(pq)->'suggestion' = 'null'::jsonb, 'round 2: no suggestion from the old round');
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pq, 1, 'Rb New Owner', 'Rb', 'rb-tl-new@example.com', 'owner');
  perform set_config('request.jwt.claims', new_c, true);
  j := public.vendor_timeline_read(pq);
  CHECK(j->'at_stage' = 'null'::jsonb and not exists (select 1 from jsonb_array_elements(j->'stages') s where (s->>'happened')::boolean), 'the new owners'' page is not all done');
  perform set_config('request.jwt.claims', agent, true);
  insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), pq, 'address', now());
  CHECK(public.agent_timeline_get(pq)->'suggestion'->>'to' = '3', 'a first visit in the new round suggests appraise');
  -- a property's delete still takes its timelines with it, the closed one too
  insert into public.properties (address) values ('RB 9 Rbtimeline Street, Rbvale') returning id into pr;
  update public.properties set stage = 'settled', stage_at = now() - interval '5 days' where id = pr;
  perform public.agent_reopen_property(pr, true);
  CHECK((select count(*) from public.property_timelines where property_id = pr and closed_at is not null) = 1, 'a closed round to delete');
  begin delete from public.properties where id = pr; ok := true; exception when others then ok := false; out := out || 'delete said: ' || sqlerrm || '; '; end;
  CHECK(ok and not exists (select 1 from public.property_timelines where property_id = pr) and not exists (select 1 from public.timeline_stages s where not exists (select 1 from public.property_timelines t where t.id = s.timeline_id)), 'deleting the property takes its timelines, closed ones too');

  -- 16. a home planned with the residential template: stretching, moving, no date yet, the seller's words, a finish date Tim set
  insert into public.properties (address) values ('RB 8 Rbtimeline Street, Rbvale') returning id into px;
  select id into tx from public.property_timelines where property_id = px;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (px, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_whole(tx, 'residential');
  perform public.agent_timeline_dates(tx, '[{"stage":3,"starts_on":"2027-01-04","ends_on":"2027-01-18"},{"stage":4,"starts_on":"2027-01-18","ends_on":"2027-02-08"},{"stage":5,"starts_on":"2027-02-08","ends_on":"2027-02-28"},{"stage":7,"starts_on":"2027-02-28","ends_on":"2027-03-14"},{"stage":8,"starts_on":"2027-03-14","ends_on":"2027-04-25"}]', '{"kind":"sold","date":"2027-03-14"}');
  perform public.agent_timeline_method(tx, '{"action":"set","method":"deadline","finish_at":"2027-02-28T16:00:00+13:00","finish_basis":"proposed"}');
  CHECK((select segment from public.timeline_methods where timeline_id = tx and ended_on is null) = 'sale_deadline', 'a proposed date keeps the run with its segment');
  s4 := (public.agent_timeline_step(tx, '{"action":"add","stage":5,"title":"Rb own call","on_date":"2027-02-15"}')->>'id')::uuid;
  -- stretch the end (shift 0, as the page sends): the end-counted steps and the proposed finish go with it; the rest stay
  perform public.agent_timeline_dates(tx, '[{"stage":5,"starts_on":"2027-02-08","ends_on":"2027-03-07","shift":0}]');
  CHECK((select on_date from public.timeline_steps where timeline_id = tx and title = 'Deadline closes') = date '2027-03-07', 'stretching the end takes deadline closes with it');
  CHECK((select on_date from public.timeline_steps where timeline_id = tx and title = 'Every buyer who came through followed up for an offer') = date '2027-03-04', 'and the step three days before the end');
  CHECK((select on_date from public.timeline_steps where timeline_id = tx and title = 'Goes live online') = date '2027-02-08' and (select on_date from public.timeline_steps where id = s4) = date '2027-02-15', 'start-counted and Tim''s own steps stay');
  CHECK(to_char((select finish_at from public.timeline_methods where timeline_id = tx and ended_on is null) at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') = '2027-03-07 16:00', 'the proposed finish follows, same time of day');
  -- move the bar a week: template steps from the bar, Tim's own by the shift, each once
  perform public.agent_timeline_dates(tx, '[{"stage":5,"starts_on":"2027-02-15","ends_on":"2027-03-14","shift":7}]');
  CHECK((select on_date from public.timeline_steps where timeline_id = tx and title = 'Goes live online') = date '2027-02-15' and (select on_date from public.timeline_steps where id = s4) = date '2027-02-22'
    and (select on_date from public.timeline_steps where timeline_id = tx and title = 'Deadline closes') = date '2027-03-14', 'a moved bar: template steps from it, his own by the shift');
  -- stretching the start with stage_set: the start-counted steps follow
  perform public.agent_timeline_stage_set(tx, 5, '{"starts_on":"2027-02-17"}');
  CHECK((select on_date from public.timeline_steps where timeline_id = tx and title = 'Goes live online') = date '2027-02-17' and (select on_date from public.timeline_steps where id = s4) = date '2027-02-22', 'a stage set: template steps from the new start, his own stay');
  -- the sellers' words: steps speak to them; Tim's own checklist is hidden from them
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(px);
  CHECK(position('Your weekly report' in j::text) > 0 and position('Pre-auction' in j::text) = 0 and position('to the sellers' in j::text) = 0, 'the seller''s steps speak to them');
  CHECK(position('Commission received' in j::text) = 0 and position('SOLD sign up' in j::text) = 0 and position('check in with both lawyers' in j::text) = 0, 'Tim''s own checklist is hidden from the seller');
  perform set_config('request.jwt.claims', agent, true);
  -- no date yet (as the Plan sheet sends it): the ghosts keep no dated template step and no proposed deadline
  perform public.agent_timeline_dates(tx, '[{"stage":3,"starts_on":null,"ends_on":null},{"stage":4,"starts_on":null,"ends_on":null},{"stage":5,"starts_on":null,"ends_on":null},{"stage":7,"starts_on":null,"ends_on":null},{"stage":8,"starts_on":null,"ends_on":null},{"stage":2,"ends_on":null}]',
    '{"kind":"none","date":null,"open_ended":true}');
  CHECK(not exists (select 1 from public.timeline_steps where timeline_id = tx and tpl_day is not null and not edited and done_at is null and on_date is not null and stage between 3 and 8), 'no date yet: no template step in a ghost keeps a date');
  CHECK((select finish_at is null and finish_basis is null from public.timeline_methods where timeline_id = tx and ended_on is null), 'no date yet: the proposed deadline goes');
  CHECK((select on_date from public.timeline_steps where id = s4) = date '2027-02-22', 'Tim''s own dated step keeps the date he gave it');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(px);
  CHECK(not exists (select 1 from jsonb_array_elements(j->'stages') s where s->>'starts_on' is not null or s->>'ends_on' is not null)
    and not exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') st where st->>'on_date' is not null)
    and not exists (select 1 from jsonb_array_elements(j->'methods') m where m->>'finish_at' is not null), 'no date yet: the seller sees no date and no deadline');
  CHECK(exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') st where st->>'title' = 'Rb own call' and st->>'on_date' is null and st->>'at_time' = ''), 'Tim''s own step in a ghost shows the seller no date');
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_timeline_step(tx, jsonb_build_object('action', 'remove', 'id', s4));
  -- a finish date Tim specified is his: taking the segment off, clearing all steps or swapping the template leaves it running
  perform public.agent_timeline_method(tx, '{"action":"set","method":"deadline","finish_at":"2027-03-20T16:00:00+13:00","finish_basis":"specified"}');
  perform public.agent_timeline_segment(tx, 'sale_deadline', false);
  CHECK((select method || ':' || finish_basis from public.timeline_methods where timeline_id = tx and ended_on is null) = 'deadline:specified', 'a specified finish date stays when its segment comes off');
  perform public.agent_timeline_segment(tx, 'sale_deadline', true);
  perform public.agent_timeline_clear_steps(tx);
  CHECK((select method || ':' || finish_basis from public.timeline_methods where timeline_id = tx and ended_on is null) = 'deadline:specified', 'and when all steps are cleared');
  perform public.agent_timeline_whole(tx, 'larger');
  CHECK((select count(*) from public.timeline_methods where timeline_id = tx and ended_on is null) = 1 and (select method || ':' || finish_basis from public.timeline_methods where timeline_id = tx and ended_on is null) = 'deadline:specified', 'and when the template is swapped');

  -- 17. plain words, never a raw error: values of the wrong kind
  begin perform public.agent_timeline_step(tx, '{"action":"add","stage":5,"title":"Rb x","hidden":"yes"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'Hide from seller is on or off', 'a step''s hide that isn''t on or off');
  begin perform public.agent_timeline_step(tx, '{"action":"add","stage":5.5,"title":"Rb x"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'Choose one of the nine stages', 'a step in stage 5.5');
  s4 := (public.agent_timeline_step(tx, '{"action":"add","stage":5,"title":"Rb kind"}')->>'id')::uuid;
  begin perform public.agent_timeline_step(tx, jsonb_build_object('action', 'edit', 'id', s4, 'stage', '5')); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'Choose one of the nine stages', 'a step moved to stage "5" (words)');
  begin perform public.agent_timeline_step(tx, jsonb_build_object('action', 'edit', 'id', s4, 'hidden', 'no')); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'Hide from seller is on or off', 'an edit''s hide that isn''t on or off');
  begin perform public.agent_timeline_step(tx, jsonb_build_object('action', 'tick', 'id', s4, 'done', 1)); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'Ticked is on or off', 'a tick that isn''t on or off');
  begin perform public.agent_timeline_dates(tx, '[{"stage":5.5,"starts_on":null}]'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'Choose one of the nine stages', 'dates for stage 5.5');
  begin perform public.agent_timeline_dates(tx, '[]', '{"kind":"none","open_ended":"yes"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'No date yet is on or off', 'an open time frame that isn''t on or off');
  begin perform public.agent_timeline_stage_set(tx, 5, '{"start_confirmed":"yes"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'Confirmed is on or off', 'a confirmation that isn''t on or off');
  begin perform public.agent_timeline_stage_set(tx, 5, '{"shift_steps":1}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'Move the steps is on or off', 'move the steps that isn''t on or off');
  begin perform public.agent_timeline_method(tx, '{"action":"next","method":"priced","no_sale":"no"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'No sale is on or off' and (select count(*) from public.timeline_methods where timeline_id = tx and ended_on is null and method = 'deadline') = 1, 'no sale that isn''t on or off (nothing ended)');
  begin perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad hide","steps":[{"stage":5,"title":"x","hidden":"yes"}]}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'Hide from seller is on or off', 'a template step''s hide that isn''t on or off');
  begin perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad stage","steps":[{"stage":5.5,"title":"x"}]}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'Each step sits in one of the nine stages', 'a template step in stage 5.5');
  begin perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad time","method":{"method":"deadline","time":"4pm"}}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'The finish time looks like 16:00', 'a template finish time that isn''t like 16:00');
  begin perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad day","method":{"method":"deadline","day":"two"}}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'The method''s day is a whole number of days, up to 400', 'a template finish day in words');
  -- a signed agreement whose schedule isn't a list: no error reading the timeline, and plain words starting from it
  insert into public.agreements (property_id, address, status, countersigned_at, config) values (px, 'RB 8 Rbtimeline Street, Rbvale', 'countersigned', now(), '{"schedule":{"phases":{"a":1},"events":{"b":2}}}');
  begin j := public.agent_timeline_get(px); x := coalesce(j->>'schedule', 'none'); exception when others then x := sqlerrm; end;
  CHECK(x = 'none', 'a schedule that isn''t a list reads as none');
  begin perform public.agent_timeline_from_schedule(tx); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'There is no signed campaign schedule to start from', 'and starting from it says so plainly');

  -- 18. review round 2: a template applied before Campaign has dates (the new-lead flow), then planned; no date yet, then a date again
  insert into public.properties (address) values ('RB 15 Rbtimeline Street, Rbvale') returning id into py;
  select id into ty from public.property_timelines where property_id = py;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (py, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_whole(ty, 'residential');
  CHECK((select starts_on is null and finish_at is null and segment = 'sale_deadline' from public.timeline_methods where timeline_id = ty and ended_on is null), 'undated: the deadline run has no start and no finish yet');
  perform public.agent_timeline_dates(ty, '[{"stage":3,"starts_on":"2027-01-04","ends_on":"2027-01-18"},{"stage":4,"starts_on":"2027-01-18","ends_on":"2027-02-08"},{"stage":5,"starts_on":"2027-02-08","ends_on":"2027-02-28"},{"stage":7,"starts_on":"2027-02-28","ends_on":"2027-03-14"},{"stage":8,"starts_on":"2027-03-14","ends_on":"2027-04-25"}]', '{"kind":"sold","date":"2027-03-14"}');
  CHECK((select to_char(finish_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') || ' ' || finish_basis || ' ' || starts_on from public.timeline_methods where timeline_id = ty and ended_on is null) = '2027-02-28 16:00 proposed 2027-02-08', 'planned: the deadline takes the template''s day and time, the run Campaign''s start');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(py);
  CHECK(exists (select 1 from jsonb_array_elements(j->'methods') m where m->>'method' = 'deadline' and (m->>'finish_at')::timestamptz = '2027-02-28 16:00 Pacific/Auckland'::timestamptz), 'the seller sees the deadline');
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_timeline_dates(ty, '[{"stage":5,"starts_on":null,"ends_on":null}]', '{"kind":"none","open_ended":true}');
  CHECK((select finish_at is null from public.timeline_methods where timeline_id = ty and ended_on is null), 'no date yet: the proposed deadline goes');
  perform public.agent_timeline_stage_set(ty, 5, '{"starts_on":"2027-03-01","ends_on":"2027-03-21"}');
  CHECK((select to_char(finish_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') || ' ' || finish_basis || ' ' || starts_on from public.timeline_methods where timeline_id = ty and ended_on is null) = '2027-03-21 16:00 proposed 2027-03-01', 'a date again: the deadline comes back from the template');
  -- a finish date Tim specified is never recomputed
  perform public.agent_timeline_method(ty, '{"action":"set","method":"deadline","finish_at":"2027-04-01T16:00:00+13:00","finish_basis":"specified"}');
  perform public.agent_timeline_dates(ty, '[{"stage":5,"starts_on":null,"ends_on":null}]');
  perform public.agent_timeline_dates(ty, '[{"stage":5,"starts_on":"2027-03-01","ends_on":"2027-03-14"}]');
  CHECK((select finish_basis || ' ' || to_char(finish_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') from public.timeline_methods where timeline_id = ty and ended_on is null) = 'specified 2027-04-01 16:00', 'a specified finish date stays as Tim set it');
  -- ending a method: not one that hasn't started, and never before it started
  begin perform public.agent_timeline_method(ty, '{"action":"next","method":"priced"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'This method hasn''t started yet, so it can''t end. Change the method instead' and (select count(*) from public.timeline_methods where timeline_id = ty) = 1, 'a method not started yet can''t be ended');
  perform public.agent_timeline_method(ty, jsonb_build_object('action', 'set', 'method', 'deadline', 'starts_on', today - 3, 'finish_at', ((today - 10)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'specified'));
  j := public.agent_timeline_method(ty, '{"action":"next","method":"priced"}');
  CHECK((select ended_on from public.timeline_methods where timeline_id = ty and method = 'deadline' order by position desc limit 1) = today - 3 and (j->>'starts_on')::date = today - 2, 'a run whose finish came before its start ends on its start, not before');
  -- a template step's stage written 5.0 is read as 5; the buyers' steps carry the apostrophe
  j := public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb decimal stage","steps":[{"stage":5.0,"title":"Rb x"}]}');
  CHECK(j->'stages' = '[5]'::jsonb, 'a stage of 5.0 saves as 5');
  CHECK((select steps::text like '%The buyers'' building inspection%' and steps::text like '%The buyers'' finance and LIM checked%' and steps::text like '%The buyers'' conditions met%' from public.timeline_templates where key = 'conditions')
    and (select steps::text like '%the buyers'' pre-settlement inspection%' from public.timeline_templates where key = 'settlement'), 'the buyers'' steps read with the apostrophe');

  -- 19. review round 3: moving into Campaign takes the sale method with it (late and early); a jump leaves nothing planned behind it;
  -- a whole template's own method goes when the template is swapped or cleared; a segment with no steps left comes off the list
  -- late: Campaign was planned to start a month ago and end ten days ago; the proposed deadline sat on that end
  insert into public.properties (address) values ('RB 16 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 30, 'ends_on', today - 10)));
  CHECK((select starts_on = today - 30 and timeline_nzday(finish_at) = today - 10 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'late: the run was planned a month ago, its deadline passed');
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select starts_on = today and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 5), 'late: Campaign starts today with no end yet');
  CHECK((select starts_on = today and finish_at is null and finish_basis is null from public.timeline_methods where timeline_id = t19 and ended_on is null), 'late: the run starts today and the passed deadline is not kept as one to come');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK(not exists (select 1 from jsonb_array_elements(j->'methods') m where m->>'finish_at' is not null), 'late: the seller sees no passed deadline');
  perform set_config('request.jwt.claims', agent, true);
  -- late, the end still ahead but a proposed finish already gone by: worked out again from the template
  insert into public.properties (address) values ('RB 17 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 30, 'ends_on', today + 5)));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', ((today - 2)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'proposed'));
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select starts_on = today and finish_basis = 'proposed' and to_char(finish_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') = (today + 5)::text || ' 16:00' from public.timeline_methods where timeline_id = t19 and ended_on is null), 'late: a passed proposed deadline is worked out again from the template');
  -- early: Campaign planned to start in 20 days; moved in today, the run starts today and What next works
  insert into public.properties (address) values ('RB 18 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 20, 'ends_on', today + 40)));
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select starts_on = today and timeline_nzday(finish_at) = today + 40 and finish_basis = 'proposed' from public.timeline_methods where timeline_id = t19 and ended_on is null), 'early: the run starts today and keeps the deadline on Campaign''s end');
  begin perform public.agent_timeline_method(t19, '{"action":"next","method":"priced"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  CHECK(x = 'allowed', 'early: No sale? What next works once the campaign is running');
  -- early, a run set to start later than Campaign's planned start still starts today
  insert into public.properties (address) values ('RB 19 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 20, 'ends_on', today + 40)));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'priced', 'starts_on', today + 25));
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select starts_on from public.timeline_methods where timeline_id = t19 and ended_on is null) = today, 'early: a run planned to start later starts with the campaign');
  -- leaving Campaign forward (review round 4): Tim moves to Negotiate when the first offer comes, often before the deadline; Campaign
  -- ends today but the proposed deadline stays where it was, so the seller never sees a second deadline of today
  insert into public.properties (address) values ('RB 20 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today, 'ends_on', today + 20)));
  perform public.agent_timeline_move(t19, 6, null, null);
  CHECK((select ends_on from public.timeline_stages where timeline_id = t19 and stage = 5) = today and (select timeline_nzday(finish_at) = today + 20 and finish_basis = 'proposed' and starts_on = today from public.timeline_methods where timeline_id = t19 and ended_on is null), 'leaving Campaign: the proposed deadline is unchanged');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK((select count(*) from jsonb_array_elements(j->'methods') m where m->>'finish_at' is not null) = 1 and not exists (select 1 from jsonb_array_elements(j->'methods') m where timeline_nzday((m->>'finish_at')::timestamptz) = today), 'leaving Campaign: the seller sees one deadline, not today');
  perform set_config('request.jwt.claims', agent, true);
  -- a jump from List to Conditions leaves Campaign behind the same way: a run that had started keeps its finish
  perform public.agent_timeline_move(t19, 7, null, null);
  CHECK((select timeline_nzday(finish_at) = today + 20 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'leaving Negotiate: the deadline still unchanged');
  -- a jump from Warm to Campaign: Appraise and List never started, so they lose their planned dates; one that had started ends today
  insert into public.properties (address) values ('RB 21 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_move(t19, 2, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 3, 'starts_on', today + 5, 'ends_on', today + 19), jsonb_build_object('stage', 4, 'starts_on', today + 19, 'ends_on', today + 40), jsonb_build_object('stage', 5, 'starts_on', today + 40, 'ends_on', today + 60)));
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK(not exists (select 1 from public.timeline_stages where timeline_id = t19 and stage in (3, 4) and (starts_on is not null or ends_on is not null)), 'a jump: stages never started lose their planned dates');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK(not exists (select 1 from jsonb_array_elements(j->'stages') s where (s->>'stage')::int < 5 and (s->>'starts_on' > today::text or s->>'ends_on' > today::text)), 'a jump: the seller sees nothing planned in the future behind Campaign');
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('RB 22 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 2, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 3, 'starts_on', today - 5, 'ends_on', today + 9), jsonb_build_object('stage', 4, 'starts_on', today + 9, 'ends_on', today + 30)));
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select starts_on = today - 5 and ends_on = today and end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 3)
    and (select starts_on is null and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 4), 'a jump: a stage that had started ends today, one that hadn''t loses its dates');
  -- Section, then Residential: one open run, the deadline; Clear all steps takes a template's own run
  insert into public.properties (address) values ('RB 23 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'section');
  CHECK((select method || ':' || segment from public.timeline_methods where timeline_id = t19 and ended_on is null) = 'priced:section', 'section: its priced sale is the template''s own');
  perform public.agent_timeline_whole(t19, 'residential');
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19 and ended_on is null) = 1 and (select method || ':' || segment from public.timeline_methods where timeline_id = t19 and ended_on is null) = 'deadline:sale_deadline', 'section then residential: one open run, the deadline');
  perform public.agent_timeline_whole(t19, 'section');
  CHECK((select method || ':' || segment from public.timeline_methods where timeline_id = t19 and ended_on is null) = 'priced:section', 'residential then section: the priced sale');
  perform public.agent_timeline_clear_steps(t19);
  CHECK(not exists (select 1 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'clear all steps takes the template''s own run');
  -- a priced sale Tim set himself stays through a swap
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  perform public.agent_timeline_whole(t19, 'section');
  perform public.agent_timeline_whole(t19, 'residential');
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19 and ended_on is null) = 1 and (select method || ':' || coalesce(segment, '-') from public.timeline_methods where timeline_id = t19 and ended_on is null) = 'priced:-', 'a priced sale Tim set himself stays through a swap');
  -- the signed schedule replaces a segment's Campaign steps: a segment with none left comes off the list, and can be added again
  insert into public.properties (address) values ('RB 24 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.agreements (property_id, address, status, countersigned_at, config) values (p19, 'RB 24 Rbtimeline Street, Rbvale', 'countersigned', now(),
    '{"method":"Deadline sale","schedule":{"phases":[{"title":"Pre-listing period","start":"2027-01-11","items":[]},{"title":"Pre-marketing period","start":"2027-01-12","items":[]},{"title":"Marketing period","start":"2027-01-20","items":[]},{"title":"Offer phase","start":"2027-02-09","items":[]}],"events":[{"date":"2027-02-09","time":"4:00pm","title":"Deadline closes"}]}}');
  k19 := public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb campaign only","steps":[{"stage":5,"title":"Rb campaign step","day":1}]}')->>'key';
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_segment(t19, k19, true);
  perform public.agent_timeline_from_schedule(t19);
  CHECK((select not (k19 = any (segments)) and 'sale_deadline' = any (segments) and 'signed_schedule' = any (segments) from public.property_timelines where id = t19), 'the schedule: a segment with no steps left comes off, one with steps left stays');
  CHECK((public.agent_timeline_segment(t19, k19, true)->>'steps')::int = 1, 'and it can be added again');

  -- 20. review round 4: a paused run brought forward; a template run that has really run is ended, not deleted; a jump over Campaign
  -- leaves no untouched run with no start; a template can't take the signed schedule's key
  -- a paused run: the first run ended three days ago, the next one waits for a pause ten days ahead; Tim moves the home into Campaign
  insert into public.properties (address) values ('RB 25 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today + 20)));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'starts_on', today - 20, 'finish_at', ((today - 3)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'specified'));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'next', 'method', 'priced', 'pause_until', today + 10));
  CHECK((select starts_on = today + 10 and pause_until = today + 10 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'paused: the next run waits ten days');
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select starts_on = today and pause_until = today from public.timeline_methods where timeline_id = t19 and ended_on is null), 'paused: moved into Campaign, the run starts today and the pause ends today');
  CHECK((select ended_on = today - 3 and ended_how = 'no_sale' from public.timeline_methods where timeline_id = t19 and ended_on is not null), 'paused: the first run stays as it ran');
  -- swapping the template at Campaign: the deadline run that started ten days ago is ended today, changed, its proposed finish to come
  -- gone; the section's priced sale starts tomorrow; Clear all steps then deletes that priced sale, which hasn't started
  insert into public.properties (address) values ('RB 26 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  CHECK((select starts_on = today - 10 and timeline_nzday(finish_at) = today + 10 and segment = 'sale_deadline' from public.timeline_methods where timeline_id = t19 and ended_on is null), 'ran: the deadline run started ten days ago');
  perform public.agent_timeline_whole(t19, 'section');
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 2
    and (select method = 'deadline' and starts_on = today - 10 and ended_on = today and ended_how = 'changed' and finish_at is null and segment is null from public.timeline_methods where timeline_id = t19 and ended_on is not null)
    and (select method = 'priced' and starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'ran: a swap ends the run today as changed, and the next starts tomorrow');
  perform public.agent_timeline_clear_steps(t19);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and exists (select 1 from public.timeline_methods where timeline_id = t19 and method = 'deadline' and ended_on = today), 'ran: Clear all steps deletes the run not started, keeps the one that ran');
  -- Clear all steps and taking a segment off at Campaign: a run that has really run is ended today; one with a deadline Tim agreed stays
  insert into public.properties (address) values ('RB 27 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_clear_steps(t19);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select ended_on = today and ended_how = 'changed' from public.timeline_methods where timeline_id = t19), 'ran: Clear all steps ends it today');
  insert into public.properties (address) values ('RB 28 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_segment(t19, 'sale_deadline', false);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select ended_on = today and ended_how = 'changed' from public.timeline_methods where timeline_id = t19), 'ran: taking its segment off ends it today');
  insert into public.properties (address) values ('RB 29 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', ((today + 10)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'agreed'));
  perform public.agent_timeline_clear_steps(t19);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select ended_on is null and finish_basis = 'agreed' from public.timeline_methods where timeline_id = t19), 'ran: an agreed deadline stays running');
  -- starting from the signed schedule at Campaign: the template's run that ran is ended today; the schedule's agreed deadline starts after
  -- it; starting from the schedule again updates the schedule's own run in place
  insert into public.properties (address) values ('RB 34 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.agreements (property_id, address, status, countersigned_at, config) values (p19, 'RB 34 Rbtimeline Street, Rbvale', 'countersigned', now(),
    '{"method":"Deadline sale","schedule":{"phases":[{"title":"Pre-listing period","start":"2027-01-11","items":[]},{"title":"Pre-marketing period","start":"2027-01-12","items":[]},{"title":"Marketing period","start":"2027-01-20","items":[]},{"title":"Offer phase","start":"2027-02-09","items":[]}],"events":[{"date":"2027-02-09","time":"4:00pm","title":"Deadline closes"}]}}');
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_from_schedule(t19);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 2
    and exists (select 1 from public.timeline_methods where timeline_id = t19 and ended_on = today and ended_how = 'changed' and starts_on = today - 10)
    and (select finish_basis = 'agreed' and segment = 'signed_schedule' and starts_on = greatest('2027-01-20'::date, today + 1) from public.timeline_methods where timeline_id = t19 and ended_on is null), 'ran: the signed schedule ends the template''s run today and its own starts after');
  perform public.agent_timeline_from_schedule(t19);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 2 and (select finish_basis = 'agreed' from public.timeline_methods where timeline_id = t19 and ended_on is null), 'ran: the schedule again updates its own run in place');
  -- before Campaign, a swap still deletes the template's run (it hasn't run)
  insert into public.properties (address) values ('RB 30 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_whole(t19, 'section');
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select method = 'priced' and ended_on is null from public.timeline_methods where timeline_id = t19), 'not at Campaign yet: a swap deletes the run');
  -- a jump from Capture to Conditions: the residential run never started, so it comes off and the seller sees no method
  insert into public.properties (address) values ('RB 31 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_whole(t19, 'residential');
  CHECK((select starts_on is null and finish_at is null from public.timeline_methods where timeline_id = t19 and ended_on is null), 'jump: an undated run before the jump');
  perform public.agent_timeline_move(t19, 7, null, null);
  CHECK(not exists (select 1 from public.timeline_methods where timeline_id = t19), 'jump over Campaign: the untouched run with no start comes off');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK(jsonb_array_length(coalesce(j->'methods', '[]'::jsonb)) = 0, 'jump over Campaign: the seller sees no method running');
  perform set_config('request.jwt.claims', agent, true);
  -- a jump over a Campaign planned ahead: the run loses its start with Campaign's dates, and comes off too; one Tim set himself stays
  insert into public.properties (address) values ('RB 32 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 20, 'ends_on', today + 40)));
  perform public.agent_timeline_move(t19, 6, null, null);
  CHECK(not exists (select 1 from public.timeline_methods where timeline_id = t19), 'jump over a planned Campaign: its run comes off');
  insert into public.properties (address) values ('RB 33 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  perform public.agent_timeline_move(t19, 7, null, null);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19 and ended_on is null) = 1, 'jump over Campaign: a run Tim set himself stays');
  -- a template named "Signed schedule" takes another key
  k19 := public.agent_timeline_template_save(null, '{"kind":"segment","name":"Signed schedule","steps":[{"stage":5,"title":"Rb step","day":1}]}')->>'key';
  CHECK(k19 is not null and k19 <> 'signed_schedule', 'a template named Signed schedule takes another key');

  -- 21. review round 5: a sale method that really ran stays on the line exactly as it ran (Tim's rule 8), and no two runs overlap
  -- withdrawn at Campaign, back to Warm: the deadline run that started ten days ago ends that day, changed, untied, its proposed finish
  -- to come gone; another template then starts its own run after it, and Clear all steps keeps the one that ran
  insert into public.properties (address) values ('RB 35 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_move(t19, 2, 'Rb withdrawn for now', null);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1
    and (select method = 'deadline' and starts_on = today - 10 and ended_on = today and ended_how = 'changed' and segment is null and finish_at is null from public.timeline_methods where timeline_id = t19), 'back to Warm: the run that ran ends on the day of the move');
  perform public.agent_timeline_whole(t19, 'larger');
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 2
    and exists (select 1 from public.timeline_methods where timeline_id = t19 and method = 'deadline' and starts_on = today - 10 and ended_on = today)
    and (select method = 'auction' and starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'back at Warm: another template keeps the run that ran, and its own starts after it');
  perform public.agent_timeline_clear_steps(t19);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and exists (select 1 from public.timeline_methods where timeline_id = t19 and method = 'deadline' and starts_on = today - 10 and ended_on = today), 'back at Warm: Clear all steps keeps the run that ran');
  -- with Campaign undated, the next template's run waits for a date
  insert into public.properties (address) values ('RB 36 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_move(t19, 2, 'Rb withdrawn for now', null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', null, 'ends_on', null)));
  perform public.agent_timeline_whole(t19, 'larger');
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 2 and (select starts_on is null from public.timeline_methods where timeline_id = t19 and ended_on is null)
    and (select ended_on = today from public.timeline_methods where timeline_id = t19 and ended_on is not null), 'back at Warm, Campaign undated: the new run has no start yet');
  -- judged from the run, not the stage: the signed schedule's priced run started five days ago (Campaign's start confirmed), the home
  -- still at Listing; Clear all steps ends it as it ran instead of deleting it
  insert into public.properties (address) values ('RB 37 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.agreements (property_id, address, status, countersigned_at, config) values (p19, 'RB 37 Rbtimeline Street, Rbvale', 'countersigned', now(),
    jsonb_build_object('method', 'Priced', 'schedule', jsonb_build_object('phases', jsonb_build_array(
      jsonb_build_object('title', 'Pre-listing period', 'start', today - 12, 'items', '[]'::jsonb), jsonb_build_object('title', 'Pre-marketing period', 'start', today - 10, 'items', '[]'::jsonb),
      jsonb_build_object('title', 'Marketing period', 'start', today - 5, 'items', '[]'::jsonb), jsonb_build_object('title', 'Offer phase', 'start', today + 20, 'items', '[]'::jsonb)), 'events', '[]'::jsonb)));
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_from_schedule(t19);
  CHECK((select method = 'priced' and starts_on = today - 5 and segment = 'signed_schedule' from public.timeline_methods where timeline_id = t19 and ended_on is null)
    and (select stage from public.property_timelines where id = t19) = 4, 'from the run: a priced run from the schedule started five days ago, the home at Listing');
  perform public.agent_timeline_clear_steps(t19);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select starts_on = today - 5 and ended_on = today and ended_how = 'changed' from public.timeline_methods where timeline_id = t19), 'from the run: Clear all steps ends it as it ran');
  -- Clear all steps at Campaign, then Priced: the new run starts after the ended one; a run with no start takes Campaign's start only
  -- after the ended one
  insert into public.properties (address) values ('RB 38 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_clear_steps(t19);
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 2 and (select starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'Clear then Priced: the new run starts the day after the old one ended');
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced","starts_on":null}');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 12, 'ends_on', today + 10)));
  CHECK((select starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'a dragged Campaign start gives a run with no start a day after the old one ended');
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'priced', 'starts_on', today - 3));
  CHECK((select starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'a start chosen before the old run ended is moved after it');
  -- a swap at Negotiate: the deadline ran to its finish five days ago and ends then; the new run starts today, not before, and the
  -- template's finish day already gone is not proposed
  insert into public.properties (address) values ('RB 39 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
  perform public.agent_timeline_move(t19, 6, null, null);
  CHECK((select timeline_nzday(finish_at) = today - 5 and starts_on = today - 20 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'Negotiate: the deadline closed five days ago');
  perform public.agent_timeline_whole(t19, 'larger');
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 2
    and (select ended_on = today - 5 and ended_how = 'changed' and timeline_nzday(finish_at) = today - 5 from public.timeline_methods where timeline_id = t19 and ended_on is not null)
    and (select method = 'auction' and starts_on = today and finish_at is null from public.timeline_methods where timeline_id = t19 and ended_on is null), 'a swap at Negotiate: the new run starts today with no finish already gone');
  -- the same swap on a campaign that ends today by the move: neither template's day is today's, whatever the hour; and no finish lands
  -- today when Tim clears Campaign's end at Negotiate and sets it again, while a deadline that closed on an earlier day comes back
  CHECK((select ends_on = today from public.timeline_stages where timeline_id = t19 and stage = 5), 'a swap at Negotiate: Campaign ended today, the day of the move');
  perform public.agent_timeline_dates(t19, '[{"stage":5,"ends_on":null}]');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today)));
  CHECK((select method = 'auction' and finish_at is null and finish_basis is null from public.timeline_methods where timeline_id = t19 and ended_on is null), 'at Negotiate: Campaign''s end set to today proposes no auction today');
  perform public.agent_timeline_dates(t19, '[{"stage":5,"ends_on":null}]');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today + 9)));
  CHECK((select timeline_nzday(finish_at) = today + 9 and finish_basis = 'proposed' from public.timeline_methods where timeline_id = t19 and ended_on is null), 'at Negotiate: a Campaign end still ahead proposes its finish as before');
  insert into public.properties (address) values ('RB 56 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
  perform public.agent_timeline_move(t19, 6, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today - 5)));
  perform public.agent_timeline_dates(t19, '[{"stage":5,"ends_on":null}]');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today - 5)));
  CHECK((select timeline_nzday(finish_at) = today - 5 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'at Negotiate: a cleared Campaign end put back brings back the deadline that closed five days ago');
  -- a jump from List over a Campaign that had started ends it today, as an ordinary move to Negotiate does: its finish, proposed or
  -- specified, and its steps stay where they were; none is moved to today, nor a finish worked out when it had no end
  for n in 1 .. 3 loop
    insert into public.properties (address) values ('RB ' || (56 + n) || ' Rbtimeline Street, Rbvale') returning id into p19;
    select id into t19 from public.property_timelines where property_id = p19;
    perform public.agent_timeline_move(t19, 4, null, null);
    perform public.agent_timeline_whole(t19, 'residential');
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 3, 'ends_on', case when n = 2 then null else today + 10 end)));
    if n = 3 then perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', ((today + 10)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'specified')); end if;
    select md5(string_agg(q.id::text || ':' || coalesce(q.on_date::text, ''), '|' order by q.id)) into x from public.timeline_steps q where q.timeline_id = t19 and q.stage = 5;
    perform public.agent_timeline_move(t19, 6, null, null);
    CHECK(x = (select md5(string_agg(q.id::text || ':' || coalesce(q.on_date::text, ''), '|' order by q.id)) from public.timeline_steps q where q.timeline_id = t19 and q.stage = 5)
      and (select on_date is not distinct from case when n = 2 then null else today + 10 end from public.timeline_steps where timeline_id = t19 and title = 'Deadline closes'), 'a jump over a started Campaign: its steps keep their dates');
    select count(*) into n2 from public.timeline_stages where timeline_id = t19 and stage = 5 and ends_on = today;
    if n = 3 then
      CHECK(n2 = 1 and (select timeline_nzday(finish_at) = today + 10 and finish_basis = 'specified' from public.timeline_methods where timeline_id = t19 and ended_on is null), 'a jump over a started Campaign: a specified finish stays');
    elsif n = 2 then
      CHECK(n2 = 1 and (select method = 'deadline' and finish_at is null from public.timeline_methods where timeline_id = t19 and ended_on is null), 'a jump over a started Campaign with no end: no finish is proposed for today');
    else
      CHECK(n2 = 1 and (select method = 'deadline' and timeline_nzday(finish_at) = today + 10 and finish_basis = 'proposed' from public.timeline_methods where timeline_id = t19 and ended_on is null), 'a jump over a started Campaign: its proposed finish stays where it was');
    end if;
  end loop;
  -- a home still in Campaign, ending today: the swapped template's finish is proposed while that time is still to come, as before
  insert into public.properties (address) values ('RB 60 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today)));
  perform public.agent_timeline_segment(t19, 'sale_deadline', true);
  ok := ((today::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland') > now();
  CHECK((select (finish_at is not null) = ok from public.timeline_methods where timeline_id = t19 and ended_on is null), 'in Campaign: a deadline today is proposed only while 4pm is still to come');
  -- a swap at Negotiate, each way: the new template's Campaign steps that would land today (the end the move set) or earlier have no date,
  -- for Tim or the seller; what was ticked before keeps its day; a changed Campaign date never puts a day gone by back on them
  foreach x in array array['residential', 'larger'] loop
    k19 := case x when 'residential' then 'larger' else 'residential' end;
    addr := case x when 'residential' then 'Auction day' else 'Deadline closes' end;
    insert into public.properties (address) values ('RB ' || case x when 'residential' then '61' else '62' end || ' Rbtimeline Street, Rbvale') returning id into p19;
    select id into t19 from public.property_timelines where property_id = p19;
    insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
    perform public.agent_timeline_whole(t19, x);
    perform public.agent_timeline_move(t19, 5, null, null);
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today + 10)));
    select id into s1 from public.timeline_steps where timeline_id = t19 and title = 'Goes live online';
    perform public.agent_timeline_step(t19, jsonb_build_object('action', 'tick', 'id', s1, 'done', true));
    perform public.agent_timeline_step(t19, jsonb_build_object('action', 'add', 'stage', 5, 'title', 'Rb own step', 'on_date', today - 4, 'at_time', '9am'));
    perform public.agent_timeline_move(t19, 6, null, null);
    select count(*) into n from public.timeline_steps where timeline_id = t19 and stage = 5 and on_date is not null;
    CHECK(n = (select count(*) from public.timeline_steps where timeline_id = t19 and stage = 5) and n > 8, 'at Negotiate: the steps on the home before the move keep their dates');
    perform public.agent_timeline_whole(t19, k19);
    CHECK((select count(*) >= 9 and bool_and(on_date is null) and bool_and(after_campaign) from public.timeline_steps where timeline_id = t19 and stage = 5 and done_at is null and segment is not null), 'a swap at Negotiate: the new Campaign steps are on Tim''s list with no date');
    CHECK((select count(*) = 1 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = addr and at_time <> '' and on_date is null), 'a swap at Negotiate: the last day of the campaign has no date');
    CHECK((select on_date = today - 20 and not after_campaign from public.timeline_steps where id = s1) and (select on_date = today - 4 from public.timeline_steps where timeline_id = t19 and title = 'Rb own step'), 'a swap at Negotiate: the ticked step and Tim''s own keep their dates');
    perform set_config('request.jwt.claims', eight_c, true);
    j := public.vendor_timeline_read(p19);
    perform set_config('request.jwt.claims', agent, true);
    CHECK((select count(*) >= 11 and count(*) filter (where y->>'title' = addr) = 1 and count(*) filter (where y->>'on_date' is not null) = 2 and count(*) filter (where y->>'at_time' <> '') = 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') y where (s->>'stage')::int = 5),
      'a swap at Negotiate: the seller reads no date and no time on the new steps');
    -- Campaign saved again as it is, its start moved, its end cleared and set to today or five days ago: still no day gone by
    foreach n2 in array array[0, 1, 2, 3] loop
      perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - case n2 when 0 then 20 else 19 end, 'ends_on', case n2 when 2 then null when 3 then today - 5 else today end)));
      CHECK((select count(*) >= 9 and bool_and(on_date is null) from public.timeline_steps where timeline_id = t19 and stage = 5 and done_at is null and segment is not null), 'at Negotiate: a changed Campaign date puts no day gone by on the steps added after it stopped');
    end loop;
    perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('ends_on', today + 9));
    CHECK((select on_date = today + 9 from public.timeline_steps where timeline_id = t19 and title = addr) and (select on_date is null from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home'), 'at Negotiate: Campaign''s end set ahead dates the steps still to come only');
    perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('ends_on', today));
    CHECK((select on_date is null from public.timeline_steps where timeline_id = t19 and title = addr), 'at Negotiate: Campaign''s end back to today takes the day off again');
    -- moved on to Conditions and Campaign saved again: the same
    perform public.agent_timeline_move(t19, 7, null, null);
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today)));
    CHECK((select bool_and(on_date is null) from public.timeline_steps where timeline_id = t19 and stage = 5 and done_at is null and segment is not null), 'at Conditions: the steps added after the campaign stopped still have no date');
    -- back to Campaign: ordinary steps again, dated from its start now and from its end once Tim sets one; then they really happened, so the
    -- next move to Negotiate, and a changed Campaign date there, leaves them dated
    perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
    CHECK((select on_date = today - 17 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home') and (select on_date is null from public.timeline_steps where timeline_id = t19 and title = addr)
      and not exists (select 1 from public.timeline_steps where timeline_id = t19 and after_campaign), 'back to Campaign: the steps counted from its start have their days, those from its end wait for one');
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 2, 'ends_on', today + 12)));
    perform set_config('request.jwt.claims', eight_c, true);
    j := public.vendor_timeline_read(p19);
    perform set_config('request.jwt.claims', agent, true);
    CHECK((select count(*) = 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') y where y->>'title' = addr and y->>'on_date' = (today + 12)::text and y->>'at_time' in ('11am', '4pm'))
      and (select on_date = today + 1 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home'), 'back in Campaign and dated again: every step takes its day, and the seller reads the date and time');
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
    perform public.agent_timeline_move(t19, 6, null, null);
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today - 6)));
    CHECK((select on_date = today - 6 from public.timeline_steps where timeline_id = t19 and title = addr), 'at Negotiate again: steps that were on the home in Campaign follow its dates as before');
  end loop;
  -- one segment added at Negotiate: its Campaign steps have no date, the ones already there are untouched; with Campaign's end ahead, the
  -- steps still to come keep theirs. Taken back below Campaign, they wait until Campaign is entered again
  insert into public.properties (address) values ('RB 63 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
  perform public.agent_timeline_move(t19, 6, null, null);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.timeline_steps q where q.timeline_id = t19;
  perform public.agent_timeline_segment(t19, 'auction', true);
  CHECK(x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.timeline_steps q where q.timeline_id = t19 and q.segment is distinct from 'auction')
    and (select count(*) = 10 and bool_and(on_date is null) from public.timeline_steps where timeline_id = t19 and segment = 'auction' and stage = 5), 'a segment added at Negotiate: its Campaign steps have no date, the steps already there are untouched');
  perform public.agent_timeline_segment(t19, 'auction', false);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today + 9)));
  perform public.agent_timeline_segment(t19, 'auction', true);
  CHECK((select count(*) = 10 and count(on_date) = 2 and bool_and(on_date is null or on_date = today + 9 or on_date = today + 5) from public.timeline_steps where timeline_id = t19 and segment = 'auction' and stage = 5), 'a segment added at Negotiate with Campaign''s end ahead: the steps after today keep their dates');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today)));
  perform public.agent_timeline_move(t19, 4, 'Rb off the market for now', null);
  CHECK((select bool_and(on_date is null) from public.timeline_steps where timeline_id = t19 and segment = 'auction' and stage = 5), 'back below Campaign: the steps added after it stopped still have no date');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 5, 'ends_on', today + 33)));
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select on_date = today + 33 from public.timeline_steps where timeline_id = t19 and title = 'Auction day') and (select on_date = today + 3 from public.timeline_steps where timeline_id = t19 and segment = 'auction' and title = 'First open home'), 'into Campaign again: they take their days');
  -- a home still in Campaign: a swap dates every step as before, days gone by and today too
  insert into public.properties (address) values ('RB 64 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today)));
  perform public.agent_timeline_whole(t19, 'larger');
  CHECK((select count(*) = 10 and count(on_date) = 10 and not bool_or(after_campaign) from public.timeline_steps where timeline_id = t19 and segment = 'auction' and stage = 5)
    and (select on_date = today from public.timeline_steps where timeline_id = t19 and title = 'Auction day') and (select on_date = today - 17 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home'), 'in Campaign: a swap dates every step as before');
  -- review round 12: a step's date moves only because the date it counts from really changed. At Negotiate, Campaign ended today by the
  -- move, its steps still where they were: saving a note (the page sends both dates), or its dates again as they are, moves none; a changed
  -- start moves only the steps counted from the start; a changed end those counted from it, and Undo puts back the days they had
  insert into public.properties (address) values ('RB 65 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'larger');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today + 10)));
  perform public.agent_timeline_move(t19, 6, null, null);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.timeline_steps q where q.timeline_id = t19;
  perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('note', 'Rb note', 'starts_on', today - 20, 'ends_on', today, 'start_confirmed', false, 'end_confirmed', true, 'shift_steps', true, 'hidden', false));
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today, 'shift', 0)));
  CHECK(x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.timeline_steps q where q.timeline_id = t19)
    and (select on_date = today + 10 from public.timeline_steps where timeline_id = t19 and title = 'Auction day')
    and (select note = 'Rb note' and ends_on = today from public.timeline_stages where timeline_id = t19 and stage = 5), 'a note saved at Negotiate: no step moves');
  perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('starts_on', today - 18, 'ends_on', today, 'shift_steps', true));
  CHECK((select on_date = today + 10 from public.timeline_steps where timeline_id = t19 and title = 'Auction day') and (select on_date = today + 6 from public.timeline_steps where timeline_id = t19 and title = 'Final open home')
    and (select on_date = today - 15 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home'), 'Campaign''s start changed at Negotiate: only the steps counted from the start move');
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)), jsonb_agg(jsonb_build_object('id', q.id, 'on_date', q.on_date)) filter (where q.stage = 5 and q.tpl_day is not null) into x, j from public.timeline_steps q where q.timeline_id = t19;
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 18, 'ends_on', today + 3)));
  CHECK((select on_date = today + 3 from public.timeline_steps where timeline_id = t19 and title = 'Auction day') and (select on_date = today - 1 from public.timeline_steps where timeline_id = t19 and title = 'Final open home')
    and (select on_date = today - 15 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home'), 'Campaign''s end changed at Negotiate: only the steps counted from the end move');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 18, 'ends_on', today, 'shift', 0, 'steps', j)));
  CHECK(x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.timeline_steps q where q.timeline_id = t19), 'the end changed at Negotiate, then Undo: every step is back on the day it had');
  -- Undo never touches a step ticked, changed or Tim's own since, nor another home's; one added after the campaign gets back the day it had
  select id into s1 from public.timeline_steps where timeline_id = t19 and title = 'Auction day';
  select id into s2 from public.timeline_steps where timeline_id = t19 and title = 'Final open home';
  select id into s3 from public.timeline_steps where timeline_id <> t19 and stage = 5 and done_at is null and tpl_day is not null and not edited order by id limit 1;
  select on_date::text into addr from public.timeline_steps where id = s3;
  perform public.agent_timeline_step(t19, jsonb_build_object('action', 'tick', 'id', s1, 'done', true));
  perform public.agent_timeline_step(t19, jsonb_build_object('action', 'edit', 'id', s2, 'on_date', today + 7));
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'steps', jsonb_build_array(jsonb_build_object('id', s1, 'on_date', today - 9), jsonb_build_object('id', s2, 'on_date', today - 9), jsonb_build_object('id', s3, 'on_date', today - 9), jsonb_build_object('id', 'not an id', 'on_date', null)))));
  CHECK((select on_date = today + 10 from public.timeline_steps where id = s1) and (select on_date = today + 7 from public.timeline_steps where id = s2) and addr is not distinct from (select on_date::text from public.timeline_steps where id = s3), 'Undo leaves ticked and changed steps, and another home''s');
  REFUSED(perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'steps', 'x'))), 'undo steps that aren''t a list');
  REFUSED(perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'steps', jsonb_build_array(jsonb_build_object('id', s1, 'on_date', 'soon'))))), 'an undo step day that isn''t a date');
  perform public.agent_timeline_segment(t19, 'sale_deadline', true);
  select id into s3 from public.timeline_steps where timeline_id = t19 and title = 'Deadline closes';
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'steps', jsonb_build_array(jsonb_build_object('id', s3, 'on_date', today)))));
  CHECK((select on_date = today and after_campaign from public.timeline_steps where id = s3), 'Undo puts a step added after the campaign stopped back on the day it had, though that day has come');
  -- the same rule elsewhere. A mis-tap from Campaign to Negotiate, undone (the end goes, the steps stay), then a note at Campaign; back to
  -- List and into Campaign again that day; and a jump over a List that had started: the steps counted from an end stay where they were
  insert into public.properties (address) values ('RB 66 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'larger');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today, 'ends_on', today + 28)));
  perform public.agent_timeline_move(t19, 6, null, null);
  perform public.agent_timeline_move(t19, 5, 'Rb tapped the wrong stage', null);
  perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('note', 'Rb note', 'starts_on', today, 'ends_on', null));
  CHECK((select on_date = today + 28 from public.timeline_steps where timeline_id = t19 and title = 'Auction day'), 'a mis-tap into Negotiate undone, then a note: Auction day stays');
  perform public.agent_timeline_move(t19, 6, null, null);
  perform public.agent_timeline_move(t19, 4, 'Rb off the market for now', null);
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select ends_on = today from public.timeline_stages where timeline_id = t19 and stage = 5) and (select on_date = today + 28 from public.timeline_steps where timeline_id = t19 and title = 'Auction day'), 'into Campaign again the same day, its end unchanged: Auction day stays');
  insert into public.properties (address) values ('RB 67 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.timeline_steps (timeline_id, stage, title, on_date, segment, tpl_day, tpl_from) values (t19, 4, 'Rb list end step', null, 'sale_deadline', -2, 'end'), (t19, 4, 'Rb list start step', null, 'sale_deadline', 1, null), (t19, 3, 'Rb ghost step', null, 'sale_deadline', 0, 'end');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 3, 'starts_on', today + 1, 'ends_on', today + 2), jsonb_build_object('stage', 4, 'starts_on', today - 3, 'ends_on', today + 9)));
  CHECK((select bool_and(on_date = case title when 'Rb list end step' then today + 7 when 'Rb list start step' then today - 2 else today + 2 end) from public.timeline_steps where timeline_id = t19), 'dated: steps count from the end, or from the start when nothing is said');
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select bool_and(on_date is not distinct from case title when 'Rb list end step' then today + 7 when 'Rb list start step' then today - 2 end) from public.timeline_steps where timeline_id = t19), 'a jump: the steps of a stage that had started stay, those of one that never did lose their day');
  -- a step put in at Negotiate, home back to List and into Campaign the same day: neither date changes, but the step takes its day at last
  insert into public.properties (address) values ('RB 68 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_move(t19, 6, null, null);
  perform public.agent_timeline_segment(t19, 'auction', true);
  perform public.agent_timeline_move(t19, 4, 'Rb off the market for now', null);
  perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('note', 'Rb note', 'starts_on', today, 'ends_on', today));
  CHECK((select on_date is null from public.timeline_steps where timeline_id = t19 and title = 'Goes live online') and (select on_date is null from public.timeline_steps where timeline_id = t19 and title = 'Auction day'), 'back at List, a note on Campaign dates no step');
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select on_date = today + 3 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home') and (select on_date = today from public.timeline_steps where timeline_id = t19 and title = 'Auction day'), 'into Campaign again the same day: the steps with no date take their days');
  -- at Conditions (sold on it): Clear all steps, and taking the segment off, only untie the run; it stays as it ran
  insert into public.properties (address) values ('RB 40 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_clear_steps(t19);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1
    and (select method = 'deadline' and ended_on is null and ended_how is null and segment is null and starts_on = today - 20 and timeline_nzday(finish_at) = today - 5 from public.timeline_methods where timeline_id = t19), 'at Conditions: Clear all steps leaves the run as it ran');
  insert into public.properties (address) values ('RB 41 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
  perform public.agent_timeline_move(t19, 8, null, null);
  perform public.agent_timeline_segment(t19, 'sale_deadline', false);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1
    and (select ended_on is null and segment is null and timeline_nzday(finish_at) = today - 5 from public.timeline_methods where timeline_id = t19), 'at Settlement: taking the segment off leaves the run as it ran');
  -- 22. review round 6: a mis-tap into Campaign, undone the same day, leaves no ended run: the run that started today keeps today as its
  -- start (Campaign's start is today too), tied to its template, with its proposed finish; the next day a template swap takes it off as
  -- one that never ran
  insert into public.properties (address) values ('RB 42 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 5, 'ends_on', today + 25)));
  CHECK((select starts_on = today + 5 and finish_basis = 'proposed' and finish_at is not null from public.timeline_methods where timeline_id = t19 and ended_on is null), 'same-day undo: at Listing the deadline is planned with a proposed finish');
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select starts_on = today from public.timeline_methods where timeline_id = t19 and ended_on is null), 'same-day undo: the mis-tap into Campaign starts the run today');
  perform public.agent_timeline_move(t19, 4, 'Rb tapped the wrong stage', null);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1
    and not exists (select 1 from public.timeline_methods where timeline_id = t19 and (ended_on is not null or ended_how is not null))
    and (select method = 'deadline' and segment is not null and starts_on = today and starts_on = (select starts_on from public.timeline_stages where timeline_id = t19 and stage = 5)
      and finish_basis = 'proposed' and timeline_nzday(finish_at) = today + 25 from public.timeline_methods where timeline_id = t19), 'same-day undo: the run keeps today as its start, tied to its template, with its proposed finish, and no ended run');
  -- the next day (the stored dates a day back): the run never ran, so another template takes it off rather than ending it
  update public.timeline_stages set starts_on = starts_on - 1 where timeline_id = t19 and stage = 5;
  update public.timeline_methods set starts_on = starts_on - 1 where timeline_id = t19;
  perform public.agent_timeline_whole(t19, 'larger');
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and not exists (select 1 from public.timeline_methods where timeline_id = t19 and ended_on is not null)
    and (select method = 'auction' from public.timeline_methods where timeline_id = t19), 'the day after a same-day undo: another template replaces the run, no ended run');
  -- 23. review round 7: a jump from Appraise to Campaign, then back to List: List (jumped over, so it lost its dates) starts today, so
  -- the seller reads it as now and Tim's Gantt has its bar; Appraise keeps its dates
  insert into public.properties (address) values ('RB 43 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 2, null, null);
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select starts_on is null and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 4), 'jump and back: list, jumped over, has no dates');
  perform public.agent_timeline_move(t19, 4, 'Rb back to listing', null);
  CHECK((select starts_on = today and start_confirmed and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 4), 'jump and back: list starts today, confirmed, with no end');
  CHECK((select starts_on = today from public.timeline_stages where timeline_id = t19 and stage = 2), 'jump and back: appraise keeps its start');
  CHECK((select stage = 4 from public.property_timelines where id = t19), 'jump and back: the home is at list');
  -- 24. review round 8: a back move onto Campaign dates its sale method too. At List with an agreed deadline (Campaign planned ahead); a
  -- jump to Conditions clears Campaign's dates and the run's start; back to Campaign, both start today; 20 days later (the stored dates
  -- 20 days back) withdrawn to Warm: the run ends that day, as it ran, and the seller sees no deadline still to come
  insert into public.properties (address) values ('RB 44 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 5, 'ends_on', today + 25)));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', ((today + 25)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'agreed'));
  perform public.agent_timeline_move(t19, 7, null, null);
  CHECK((select starts_on is null from public.timeline_stages where timeline_id = t19 and stage = 5) and (select starts_on is null and finish_basis = 'agreed' from public.timeline_methods where timeline_id = t19 and ended_on is null), 'back onto Campaign: the jump cleared its start and the run''s');
  perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  CHECK((select starts_on = today and start_confirmed from public.timeline_stages where timeline_id = t19 and stage = 5)
    and (select starts_on = today and finish_basis = 'agreed' and timeline_nzday(finish_at) = today + 25 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'back onto Campaign: the run starts today with it, its agreed deadline kept');
  update public.timeline_stages set starts_on = starts_on - 20 where timeline_id = t19 and stage = 5;
  update public.timeline_methods set starts_on = starts_on - 20 where timeline_id = t19;
  perform public.agent_timeline_move(t19, 2, 'withdrawn', null);
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1
    and (select starts_on = today - 20 and ended_on = today and ended_how = 'changed' from public.timeline_methods where timeline_id = t19), 'back onto Campaign, withdrawn 20 days later: the run ends that day');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK(j->'methods'->0->>'ended_on' = today::text, 'back onto Campaign, withdrawn: the seller reads the deadline as ended');
  perform set_config('request.jwt.claims', agent, true);
  -- a home whose timeline starts at Conditions (under offer already), no Campaign date: a method Tim sets has no start; back to Campaign
  -- it starts today, and a later withdrawal ends it
  insert into public.properties (address, stage) values ('RB 45 Rbtimeline Street, Rbvale', 'under_offer') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  CHECK((select stage = 7 from public.property_timelines where id = t19) and (select starts_on is null from public.timeline_stages where timeline_id = t19 and stage = 5), 'starts at Conditions: Campaign has no date');
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  CHECK((select starts_on is null from public.timeline_methods where timeline_id = t19 and ended_on is null), 'starts at Conditions: the method set has no start');
  perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  CHECK((select starts_on = today from public.timeline_methods where timeline_id = t19 and ended_on is null), 'starts at Conditions, back to Campaign: the method starts today');
  update public.timeline_stages set starts_on = starts_on - 20 where timeline_id = t19 and stage = 5;
  update public.timeline_methods set starts_on = starts_on - 20 where timeline_id = t19;
  perform public.agent_timeline_move(t19, 2, 'withdrawn', null);
  CHECK((select starts_on = today - 20 and ended_on = today from public.timeline_methods where timeline_id = t19), 'starts at Conditions, back, withdrawn 20 days later: the method ends that day');
  -- the same after an earlier run that ended today: the run waits for tomorrow, so the two never overlap
  insert into public.properties (address) values ('RB 46 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_move(t19, 4, 'Rb withdrawn for now', null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', null, 'ends_on', null)));
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  CHECK((select starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null), 'back onto Campaign after a run that ended today: the next starts tomorrow');

  -- 25. review round 8: "No date yet" (rule 12). A mis-tap from Warm into Campaign, undone the same day to Appraise: Campaign is a dateless
  -- grey ghost again, its template steps too; the run loses its start and keeps its template; the seller reads no date
  insert into public.properties (address) values ('RB 47 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_move(t19, 2, null, null);
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_dates(t19, '[]', '{"kind":"none","date":null,"open_ended":true}');
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select starts_on = today from public.timeline_stages where timeline_id = t19 and stage = 5) and exists (select 1 from public.timeline_steps where timeline_id = t19 and stage = 5 and on_date is not null)
    and (select starts_on = today from public.timeline_methods where timeline_id = t19), 'no date yet: the mis-tap starts Campaign, its steps and its run today');
  perform public.agent_timeline_move(t19, 3, 'Rb tapped the wrong stage', null);
  CHECK((select starts_on is null and ends_on is null and not start_confirmed from public.timeline_stages where timeline_id = t19 and stage = 5)
    and not exists (select 1 from public.timeline_steps where timeline_id = t19 and stage = 5 and on_date is not null), 'no date yet, same-day undo: Campaign is a dateless ghost, its steps too');
  CHECK((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select starts_on is null and ended_on is null and segment = 'sale_deadline' from public.timeline_methods where timeline_id = t19), 'no date yet, same-day undo: the run has no start and keeps its template');
  CHECK((select starts_on = today and start_confirmed from public.timeline_stages where timeline_id = t19 and stage = 3), 'no date yet, same-day undo: Appraise, where the home is, starts today');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK(not exists (select 1 from jsonb_array_elements(j->'stages') s where (s->>'stage')::int > 3 and (s->>'starts_on' is not null or s->>'ends_on' is not null)), 'no date yet, same-day undo: the seller reads no date after Appraisal');
  perform set_config('request.jwt.claims', agent, true);
  -- it really goes to Campaign after that: the run starts with it
  perform public.agent_timeline_move(t19, 5, null, null);
  CHECK((select starts_on = today from public.timeline_methods where timeline_id = t19 and ended_on is null), 'no date yet: into Campaign for real, the run starts again');
  -- a real withdrawal ten days on: Campaign keeps its dates for Tim and the run ends as it ran; a mis-tap into Conditions that day leaves
  -- none; the seller reads Campaign with no date (not "from around" ten days ago), its steps too, and the run as ended
  update public.timeline_stages set starts_on = starts_on - 10 where timeline_id = t19 and stage in (3, 5);
  update public.timeline_methods set starts_on = starts_on - 10 where timeline_id = t19;
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_move(t19, 2, 'withdrawn', null);
  CHECK((select starts_on = today - 10 from public.timeline_stages where timeline_id = t19 and stage = 5) and (select starts_on is null from public.timeline_stages where timeline_id = t19 and stage = 7), 'no date yet, withdrawn: Campaign keeps the start Tim recorded, Conditions tapped that day has none');
  CHECK((select starts_on = today - 10 and ended_on = today and ended_how = 'changed' from public.timeline_methods where timeline_id = t19), 'no date yet, withdrawn: the run ends as it ran');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK(not exists (select 1 from jsonb_array_elements(j->'stages') s where s->>'starts_on' is not null or s->>'ends_on' is not null or exists (select 1 from jsonb_array_elements(s->'steps') y where y->>'on_date' is not null)), 'no date yet, withdrawn: the seller reads no past date as still to come');
  CHECK(j->'methods'->0->>'ended_on' = today::text, 'no date yet, withdrawn: the seller still reads the method as ended');
  perform set_config('request.jwt.claims', agent, true);
  -- a timeline with a date is unchanged: the same withdrawal leaves the seller's read of Campaign's start as it was, and a same-day undo
  -- keeps Campaign's start
  perform public.agent_timeline_dates(t19, '[]', jsonb_build_object('kind', 'sold', 'date', today + 90));
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK((select s->>'starts_on' = (today - 10)::text from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 5), 'with a date: the seller''s read of Campaign is as before');
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_move(t19, 3, 'Rb tapped the wrong stage', null);
  CHECK((select starts_on = today from public.timeline_stages where timeline_id = t19 and stage = 5), 'with a date: a same-day undo keeps Campaign''s start');

  -- 26. review round 9: "No date yet", at Conditions with an accepted offer, Settle planned with a confirmed end and dated steps. A mis-tap
  -- into Settle, undone the same day: Settle keeps its end (an estimate again, as every back move leaves it) and the step counted from it;
  -- the start and the step counted from it go. The offer falling over the same day (back to Campaign) still leaves a dateless ghost
  insert into public.properties (address) values ('RB 48 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today + 3, 'ends_on', today + 30)), '{"kind":"none","date":null,"open_ended":true}');
  perform public.agent_timeline_stage_set(t19, 8, '{"end_confirmed":true}');
  insert into public.timeline_steps (timeline_id, stage, title, on_date, segment, tpl_day, tpl_from) values
    (t19, 8, 'Rb solicitor check', today + 3, 'rb_nine', 0, 'start'), (t19, 8, 'Rb final inspection', today + 28, 'rb_nine', -2, 'end');
  -- the accepted offer, written in the normal way with every guard and key live
  perform set_config('offers.fn', 'on', true);
  insert into public.property_documents (property_id, kind, name, path) values (p19, 'Other', 'Rb blank.pdf', 'rb-tl/blank.pdf') returning id into o1;
  insert into public.offer_blanks (property_id, document_id, sha256, size_bytes, file_name, pages, sizes, edition_checked, created_by) values (p19, o1, h64, 1, 'Rb blank.pdf', 1, '[]', true, 'rb') returning id into o2;
  insert into public.offer_blank_maps (blank_id, version, places, created_by) values (o2, 1, '[{"id":"chattels","page":1,"x":10,"y":10,"w":100,"h":40}]', 'rb') returning id into o3;
  insert into public.property_offers (property_id, source, status) values (p19, 'manual', 'accepted') returning id into o4;
  insert into public.offer_drafts (offer_id, property_id, number, blank_id, blank_sha256, map_id, details, placed, needs, path, sha256, size_bytes, created_by) values (o4, p19, 1, o2, h64, o3, '{}', '[]', '[]', 'rb-tl/draft.pdf', h64, 1, 'rb') returning id into o5;
  insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values (o4, p19, o5, h64, 'in_person', '[]', '[]', h64, 'rb') returning id into o6;
  insert into public.offer_documents (offer_id, property_id, number, draft_id, draft_sha256) values (o4, p19, 1, o5, h64) returning id into o7;
  insert into public.offer_rounds (offer_id, property_id, signing_id, number, draft_id, draft_sha256, places_sha256, path, sha256, size_bytes, execution, chain_last, locked_by) values (o4, p19, o6, 1, o5, h64, h64, 'rb-tl/round.pdf', h64, 1, '{}', h64, 'rb') returning id into o8;
  insert into public.offer_agreements (offer_id, property_id, document_id, round_id, path, sha256, size_bytes, agreement_date, date_text, accepted_at, round_sha256, draw_version, terms, record, chain_last, confirmed_by)
    values (o4, p19, o7, o8, 'rb-tl/agreed.pdf', h64, 1, today, '22 December 2026', now(), h64, 'v1.0', '{}', '{}', h64, 'rb');
  perform set_config('offers.fn', '', true);
  perform public.agent_timeline_move(t19, 8, null, null);
  perform public.agent_timeline_move(t19, 7, 'Rb tapped the wrong stage', null);
  CHECK((select starts_on is null and ends_on = today + 30 and not end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 8), 'no date yet, settle undone the same day: its end is kept, as an estimate, with no start');
  CHECK((select on_date = today + 28 from public.timeline_steps where timeline_id = t19 and title = 'Rb final inspection') and (select on_date is null from public.timeline_steps where timeline_id = t19 and title = 'Rb solicitor check'), 'no date yet, settle undone: the step counted from the end keeps its day');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK((select s->>'starts_on' is null and s->>'ends_on' = (today + 30)::text and not (s->>'end_confirmed')::boolean
    and exists (select 1 from jsonb_array_elements(s->'steps') y where y->>'on_date' = (today + 28)::text) from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8), 'no date yet, settle undone: the seller still reads the settlement date');
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_timeline_move(t19, 8, null, null);
  perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  CHECK((select starts_on is null and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 8), 'no date yet, the offer fell over that day: settle is a dateless ghost');
  -- 27. review round 9: the same home at Conditions again, Settle's estimated start yesterday and its end confirmed: the seller loses only
  -- the past start; an end gone by, a fall back to Negotiate or Campaign, or no accepted offer shows no date
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today - 1, 'ends_on', today + 30)));
  perform public.agent_timeline_stage_set(t19, 8, '{"end_confirmed":true}');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK((select s->>'starts_on' is null and s->>'ends_on' = (today + 30)::text and (s->>'end_confirmed')::boolean
    and exists (select 1 from jsonb_array_elements(s->'steps') y where y->>'on_date' = (today + 28)::text) from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8), 'no date yet, settle''s estimated start gone by: the seller keeps the confirmed settlement date, not the past start');
  CHECK((select starts_on = today - 1 from public.timeline_stages where timeline_id = t19 and stage = 8), 'no date yet, start gone by: tim''s stored start is kept');
  update public.timeline_stages set ends_on = today - 1 where timeline_id = t19 and stage = 8;
  j := public.vendor_timeline_read(p19);
  CHECK((select s->>'starts_on' is null and s->>'ends_on' is null from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8), 'no date yet, the end gone by too: a ghost');
  update public.timeline_stages set ends_on = today where timeline_id = t19 and stage = 8;
  j := public.vendor_timeline_read(p19);
  CHECK((select s->>'starts_on' is null and s->>'ends_on' = today::text from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8), 'no date yet, the end today: still shown');
  update public.timeline_stages set ends_on = today + 30 where timeline_id = t19 and stage = 8;
  update public.property_timelines set stage = 6 where id = t19;
  j := public.vendor_timeline_read(p19);
  CHECK((select s->>'starts_on' is null and s->>'ends_on' is null and (s->>'by_offer')::boolean and not exists (select 1 from jsonb_array_elements(s->'steps') y where y->>'on_date' is not null) from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8), 'no date yet, at negotiate after an accepted offer: settle is to be set by the offer, no date');
  update public.property_timelines set stage = 7 where id = t19;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  CHECK((select s->>'starts_on' is null and s->>'ends_on' is null and not exists (select 1 from jsonb_array_elements(s->'steps') y where y->>'on_date' is not null) from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8), 'no date yet, back at campaign: settle is a ghost, its steps too');
  perform set_config('request.jwt.claims', agent, true);
  -- 28. review round 10: an accepted offer's record stays for good, so after the offer falls over the seller reads none of its dates while
  -- the home is at Negotiate or Campaign, with "No date yet" on and then with a date; Tim's stored dates are kept, and the seller reads them
  -- again at Conditions
  insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time) values (t19, 7, 'Rb building report', today + 5, '11am');
  foreach x in array array['open', 'dated'] loop
    perform public.agent_timeline_move(t19, 7, null, null);
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 7, 'starts_on', today, 'ends_on', today + 12), jsonb_build_object('stage', 8, 'starts_on', today + 12, 'ends_on', today + 30)),
      case when x = 'open' then '{"kind":"none","date":null,"open_ended":true}'::jsonb else jsonb_build_object('kind', 'settled', 'date', today + 30) end);
    foreach n in array array[6, 5] loop
      perform set_config('request.jwt.claims', eight_c, true);
      j := public.vendor_timeline_read(p19);
      perform set_config('request.jwt.claims', agent, true);
      CHECK((j->>'offer_accepted')::boolean and (select s->>'starts_on' = (today + 12)::text and s->>'ends_on' = (today + 30)::text and not (s->>'by_offer')::boolean from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)
        and exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') y where y->>'title' = 'Rb building report' and y->>'on_date' = (today + 5)::text and y->>'at_time' = '11am'), 'at conditions with an accepted offer: settle and the step dates show');
      perform public.agent_timeline_move(t19, n, 'Rb the offer fell over', null);
      perform set_config('request.jwt.claims', eight_c, true);
      j := public.vendor_timeline_read(p19);
      perform set_config('request.jwt.claims', agent, true);
      CHECK(not (j->>'offer_accepted')::boolean and (select count(*) = 2 and bool_and(s->>'starts_on' is null and s->>'ends_on' is null and (s->>'by_offer')::boolean) from jsonb_array_elements(j->'stages') s where (s->>'stage')::int in (7, 8))
        and not exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') y where (s->>'stage')::int in (7, 8) and (y->>'on_date' is not null or y->>'at_time' <> '')), 'the offer fell over (negotiate, then campaign): no conditions or settlement date, or step day or time');
      CHECK((select starts_on = today + 12 and ends_on = today + 30 from public.timeline_stages where timeline_id = t19 and stage = 8), 'the offer fell over: tim''s stored dates are kept');
      perform public.agent_timeline_move(t19, 7, null, null);
    end loop;
    perform set_config('request.jwt.claims', eight_c, true);
    j := public.vendor_timeline_read(p19);
    perform set_config('request.jwt.claims', agent, true);
    CHECK((select s->>'ends_on' = (today + 30)::text from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8), 'back at conditions: the dates show again');
    perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  end loop;
  -- Settle's estimated start gone by: a step not done whose day has gone by has no day or time for the seller; a done one keeps its day
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today - 2, 'ends_on', today + 30)), '{"kind":"none","date":null,"open_ended":true}');
  insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, done_at) values
    (t19, 8, 'Rb missed call', today - 1, '9am', null), (t19, 8, 'Rb made call', today - 1, '10am', now()), (t19, 8, 'Rb call today', today, '11am', null);
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  perform set_config('request.jwt.claims', agent, true);
  CHECK((select s->>'starts_on' is null and s->>'ends_on' = (today + 30)::text from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)
    and (select count(*) = 5 and count(*) filter (where y->>'title' in ('Rb missed call', 'Rb solicitor check') and y->>'on_date' is null and y->>'at_time' = '') = 2
      and count(*) filter (where y->>'title' = 'Rb made call' and y->>'on_date' = (today - 1)::text and y->>'at_time' = '10am') = 1
      and count(*) filter (where y->>'title' = 'Rb call today' and y->>'on_date' = today::text and y->>'at_time' = '11am') = 1
      and count(*) filter (where y->>'title' = 'Rb final inspection' and y->>'on_date' = (today + 28)::text) = 1
      from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') y where (s->>'stage')::int = 8), 'settle''s start gone by: steps not done and gone by lose their day and time, the rest keep theirs');
  -- a mis-tap into Settle on settlement day itself keeps the end; an end the move out of Settle (to Re-circle) put on today does not stay
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today - 2, 'ends_on', today)));
  perform public.agent_timeline_move(t19, 8, null, null);
  perform public.agent_timeline_move(t19, 7, 'Rb tapped the wrong stage', null);
  CHECK((select starts_on is null and ends_on = today from public.timeline_stages where timeline_id = t19 and stage = 8), 'settle undone on settlement day: its end, today, is kept');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today, 'ends_on', today + 30)));
  perform public.agent_timeline_move(t19, 8, null, null);
  perform public.agent_timeline_move(t19, 9, null, null);
  perform public.agent_timeline_move(t19, 7, 'Rb tapped the wrong stage', null);
  CHECK((select starts_on is null and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 8), 're-circle undone the same day: today is not left as a settlement date');
  -- 29. review round 13: Undo on the Gantt puts back exactly what was there before the drag, or is refused. The three helpers (temporary,
  -- undone with the rest) do what the page does: rb_drag is TLC.drag, rb_before what the page keeps for Undo, rb_snap the whole timeline
  create function pg_temp.rb_snap(p uuid) returns jsonb language sql as $f$
    select jsonb_build_object('timeline', (select to_jsonb(t) - 'updated_at' from public.property_timelines t where t.id = p),
      'stages', (select jsonb_agg(to_jsonb(s) - 'updated_at' order by s.stage) from public.timeline_stages s where s.timeline_id = p),
      'steps', (select jsonb_agg(to_jsonb(y) - 'updated_at' order by y.id) from public.timeline_steps y where y.timeline_id = p),
      'methods', (select jsonb_agg(to_jsonb(m) order by m.position) from public.timeline_methods m where m.timeline_id = p)) $f$;
  create function pg_temp.rb_drag(p uuid, p_n int, p_mode text, p_days int, p_follow boolean) returns jsonb language plpgsql as $f$
  declare me public.timeline_stages; ns date; ne date; dd int := p_days; o jsonb; cur int;
  begin
    select stage into cur from public.property_timelines where id = p;
    select * into me from public.timeline_stages where timeline_id = p and stage = p_n;
    ns := me.starts_on; ne := me.ends_on;
    if p_n = 6 or p_days = 0 or (ns is null and p_mode <> 'end') or (ne is null and p_mode = 'end') then return '[]'; end if;
    if p_mode = 'move' then ns := ns + dd; ne := ne + dd;
    elsif p_mode = 'start' then ns := least(ns + dd, coalesce(ne, ns + dd)); dd := ns - me.starts_on;
    else ne := greatest(ne + dd, coalesce(ns, ne + dd)); dd := ne - me.ends_on; end if;
    o := jsonb_build_array(jsonb_build_object('stage', p_n, 'starts_on', ns, 'ends_on', ne, 'shift', case when p_mode = 'move' then dd else 0 end));
    if p_follow and dd <> 0 then
      o := o || coalesce((select jsonb_agg(jsonb_build_object('stage', s.stage, 'starts_on', s.starts_on + dd, 'ends_on', s.ends_on + dd, 'shift', case when s.starts_on is null then 0 else dd end) order by s.stage)
        from public.timeline_stages s where s.timeline_id = p and s.stage <> 6 and s.stage > cur and (s.starts_on is not null or s.ends_on is not null)
          and case when p_mode = 'start' then s.stage < p_n else s.stage > p_n end), '[]'::jsonb);
    end if;
    return o;
  end $f$;
  create function pg_temp.rb_before(p uuid, p_ch jsonb) returns jsonb language sql as $f$
    select jsonb_agg(jsonb_build_object('stage', s.stage, 'starts_on', s.starts_on, 'ends_on', s.ends_on, 'shift', -(c->>'shift')::int, 'start_confirmed', s.start_confirmed, 'end_confirmed', s.end_confirmed,
        'stage_at', t.stage_at, 'steps', (select coalesce(jsonb_agg(jsonb_build_object('id', y.id, 'on_date', y.on_date)), '[]'::jsonb) from public.timeline_steps y where y.timeline_id = p and y.stage = s.stage and y.tpl_day is not null and not y.edited and y.done_at is null))
      || case when s.stage = 5 and m.id is not null then jsonb_build_object('method', jsonb_build_object('id', m.id, 'starts_on', m.starts_on, 'finish_at', m.finish_at)) else '{}'::jsonb end order by s.stage)
    from jsonb_array_elements(p_ch) c join public.timeline_stages s on s.timeline_id = p and s.stage = (c->>'stage')::int
      join public.property_timelines t on t.id = p left join public.timeline_methods m on m.timeline_id = p and m.ended_on is null $f$;
  -- "Stretch the campaign to it" and Undo, at Campaign and at Negotiate (Campaign ended today by the move), the dates confirmed
  insert into public.properties (address) values ('RB 70 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 21), jsonb_build_object('stage', 7, 'starts_on', today + 21, 'ends_on', today + 35)));
  perform public.agent_timeline_stage_set(t19, 5, '{"start_confirmed":true,"end_confirmed":true}');
  perform public.agent_timeline_stage_set(t19, 7, '{"end_confirmed":true}');
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', (((today + 26)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland'), 'finish_basis', 'proposed'));
  j := pg_temp.rb_snap(t19);
  j2 := pg_temp.rb_drag(t19, 5, 'end', 5, true); u13 := pg_temp.rb_before(t19, j2);
  perform public.agent_timeline_dates(t19, j2);
  CHECK((select ends_on = today + 26 and start_confirmed and not end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 5) and (select ends_on = today + 40 and not end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 7), 'stretched to the deadline: the changed ends are estimates');
  perform public.agent_timeline_dates(t19, u13);
  CHECK(pg_temp.rb_snap(t19) = j and (select timeline_nzday(finish_at) = today + 26 from public.timeline_methods where timeline_id = t19) and (select start_confirmed and end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 5), 'Stretch then Undo at Campaign: the deadline and the confirmed ticks are as they were, and all else');
  -- a run whose finish Tim agreed since keeps it; one he ended since, another home's run and a priced sale are left alone; odd values refused
  perform public.agent_timeline_dates(t19, j2);
  select id into s1 from public.timeline_methods where timeline_id = t19;
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', (((today + 30)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland'), 'finish_basis', 'agreed'));
  perform public.agent_timeline_dates(t19, u13);
  CHECK((select timeline_nzday(finish_at) = today + 30 and finish_basis = 'agreed' from public.timeline_methods where id = s1), 'Undo leaves a finish agreed since');
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  perform public.agent_timeline_dates(t19, u13);
  CHECK((select finish_at is null and method = 'priced' from public.timeline_methods where id = s1), 'Undo gives a priced sale no finish');
  perform public.agent_timeline_method(t19, '{"action":"next","method":"deadline"}');
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.timeline_methods q;
  select id into s2 from public.timeline_methods where timeline_id <> t19 and ended_on is null and timeline_is_ult(method) order by id limit 1;
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'method', jsonb_build_object('id', s1, 'starts_on', today - 3, 'finish_at', null))));
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'method', jsonb_build_object('id', s2, 'starts_on', today - 3, 'finish_at', null))));
  CHECK(s2 is not null and x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.timeline_methods q), 'Undo leaves an ended run and another home''s');
  REFUSED(perform public.agent_timeline_dates(t19, '[{"stage":5,"method":"x"}]'), 'an undo method that isn''t one');
  REFUSED(perform public.agent_timeline_dates(t19, '[{"stage":5,"method":{"id":"x"}}]'), 'an undo method with no such id');
  REFUSED(perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'method', jsonb_build_object('id', s1, 'finish_at', 'soon')))), 'an undo finish that isn''t a time');
  REFUSED(perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'method', jsonb_build_object('id', s1, 'starts_on', 'soon')))), 'an undo method start that isn''t a date');
  REFUSED(perform public.agent_timeline_dates(t19, '[{"stage":5,"start_confirmed":"yes"}]'), 'an undo tick that isn''t on or off');
  REFUSED(perform public.agent_timeline_dates(t19, '[{"stage":5,"stage_at":"soon"}]'), 'an undo stage time that isn''t one');
  perform set_config('request.jwt.claims', stranger, true);
  REFUSED(perform public.agent_timeline_dates(t19, u13), 'a stranger undoing');
  perform set_config('request.jwt.claims', agent, true);
  -- at Negotiate
  insert into public.properties (address) values ('RB 71 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 20)));
  perform public.agent_timeline_move(t19, 6, null, null);
  j := pg_temp.rb_snap(t19);
  j2 := pg_temp.rb_drag(t19, 5, 'end', 20, true); u13 := pg_temp.rb_before(t19, j2);
  perform public.agent_timeline_dates(t19, j2);
  perform public.agent_timeline_dates(t19, u13);
  CHECK(pg_temp.rb_snap(t19) = j and (select timeline_nzday(finish_at) = today + 20 and finish_basis = 'proposed' from public.timeline_methods where timeline_id = t19) and (select ends_on = today and end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 5), 'Stretch then Undo at Negotiate: the deadline is as it was, never today');
  -- an Undo from before a stage move is refused, so the stage the home is at never gets a start still to come
  insert into public.properties (address) values ('RB 72 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  update public.property_timelines set stage_at = now() - interval '1 hour' where id = t19;   -- (now() stands still inside this block)
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 10, 'ends_on', today + 30)));
  j2 := pg_temp.rb_drag(t19, 5, 'move', 7, true); u13 := pg_temp.rb_before(t19, j2);
  perform public.agent_timeline_dates(t19, j2);
  perform public.agent_timeline_move(t19, 5, null, null);
  j := pg_temp.rb_snap(t19);
  REFUSED(perform public.agent_timeline_dates(t19, u13), 'an Undo from before a stage move');
  CHECK(pg_temp.rb_snap(t19) = j and (select starts_on = today from public.timeline_stages where timeline_id = t19 and stage = 5), 'refused: Campaign still starts today');
  -- a randomised check: many homes with random dates, ticks, steps, sale methods (finishes on and off Campaign's end, proposed, specified
  -- and agreed) and stages; up to four random drags each, then Undo back through every one: the whole timeline is as it was each time.
  -- The same homes on every run (setseed)
  perform setseed(0.13);
  n := 0; n2 := 0; k13 := 0; f13 := 0;
  for i13 in 1..60 loop
    insert into public.properties (address) values ('RB ' || (1000 + i13) || ' Rbtimeline Street, Rbvale') returning id into p19;
    select id into t19 from public.property_timelines where property_id = p19;
    if random() < 0.8 then perform public.agent_timeline_whole(t19, (array['residential', 'larger', 'section'])[1 + floor(random() * 3)::int]); end if;
    if random() < 0.4 then perform public.agent_timeline_move(t19, 2 + floor(random() * 4)::int, null, null); end if;
    -- a date or none for each stage, one after another
    d13 := today - 40 + floor(random() * 60)::int; j := '[]';
    for g13 in 1..9 loop
      if g13 = 6 then continue; end if;
      e13 := d13 + floor(random() * 25)::int;
      j := j || jsonb_build_array(jsonb_build_object('stage', g13, 'starts_on', case when random() < 0.85 then d13 end, 'ends_on', case when random() < 0.85 then e13 end));
      d13 := e13 + floor(random() * 6)::int;
    end loop;
    perform public.agent_timeline_dates(t19, j, case when random() < 0.3 then '{"kind":"none","date":null,"open_ended":true}'::jsonb else jsonb_build_object('kind', 'sold', 'date', d13) end);
    -- a sale method: its finish on Campaign's end, a few days either side of it, or none
    if random() < 0.75 then
      select coalesce(ends_on, today + 20) + case when random() < 0.4 then 0 else floor(random() * 21)::int - 10 end into e13 from public.timeline_stages where timeline_id = t19 and stage = 5;
      x := (array['deadline', 'auction', 'tender', 'timed', 'priced', 'negotiation'])[1 + floor(random() * 6)::int];
      j := jsonb_build_object('action', case when random() < 0.3 and exists (select 1 from public.timeline_methods where timeline_id = t19 and ended_on is null and coalesce(starts_on, today) <= today) then 'next' else 'set' end, 'method', x);
      if timeline_is_ult(x) and random() < 0.85 then j := j || jsonb_build_object('finish_at', ((e13::text || ' ' || (9 + floor(random() * 9)::int) || ':30')::timestamp at time zone 'Pacific/Auckland'), 'finish_basis', (array['proposed', 'proposed', 'specified', 'agreed'])[1 + floor(random() * 4)::int]); end if;
      if random() < 0.3 then j := j || jsonb_build_object('starts_on', today - floor(random() * 30)::int); end if;
      perform public.agent_timeline_method(t19, j);
    end if;
    -- Tim's own steps, some with no day; some steps changed, some ticked
    for g13 in 1..4 loop
      perform public.agent_timeline_step(t19, jsonb_build_object('action', 'add', 'stage', case when g13 = 1 then 5 else (array[3, 4, 7, 8])[1 + floor(random() * 4)::int] end, 'title', 'Rb own ' || g13, 'on_date', case when random() < 0.8 then today + floor(random() * 40)::int end));
    end loop;
    for s3 in select id from public.timeline_steps where timeline_id = t19 and stage <> 6 order by position, title, id loop
      if random() < 0.15 then perform public.agent_timeline_step(t19, jsonb_build_object('action', 'edit', 'id', s3, 'on_date', today + floor(random() * 40)::int)); end if;
      if random() < 0.15 then perform public.agent_timeline_step(t19, jsonb_build_object('action', 'tick', 'id', s3, 'done', true)); end if;
    end loop;
    -- on to a later stage, now and then back a little; at Negotiate or later, perhaps another segment put in then
    select stage into g13 from public.property_timelines where id = t19;
    if random() < 0.8 and g13 < 8 then perform public.agent_timeline_move(t19, g13 + 1 + floor(random() * (8 - g13))::int, null, null); end if;
    select stage into g13 from public.property_timelines where id = t19;
    if random() < 0.15 and g13 > 3 then perform public.agent_timeline_move(t19, g13 - 1 - floor(random() * 2)::int, 'Rb a step back', null); end if;
    if random() < 0.4 then
      x := (array['sale_deadline', 'auction'])[1 + floor(random() * 2)::int];
      if not (x = any ((select segments from public.property_timelines where id = t19)::text[])) then perform public.agent_timeline_segment(t19, x, true); end if;
    end if;
    -- a step put in after the campaign stopped whose day has since gone by
    if random() < 0.5 then update public.timeline_steps set on_date = today - 2 where id = (select id from public.timeline_steps where timeline_id = t19 and after_campaign and done_at is null order by position, id limit 1); end if;
    for g13 in 1..9 loop
      if g13 <> 6 and random() < 0.6 then perform public.agent_timeline_stage_set(t19, g13, jsonb_build_object('start_confirmed', random() < 0.6, 'end_confirmed', random() < 0.6, 'note', 'Rb note ' || g13)); end if;
    end loop;
    -- the drags, then Undo through them all
    snaps := '{}'; undos := '{}';
    for g13 in 1..(1 + floor(random() * 4)::int) loop
      j2 := '[]';
      if random() < 0.25 then   -- the finish outside Campaign: stretch or move the campaign to it, as the page's two buttons do
        select pg_temp.rb_drag(t19, 5, case when timeline_nzday(m.finish_at) > s.ends_on then 'end' else 'move' end, timeline_nzday(m.finish_at) - s.ends_on, random() < 0.6) into j2
          from public.timeline_methods m join public.timeline_stages s on s.timeline_id = t19 and s.stage = 5 where m.timeline_id = t19 and m.ended_on is null and m.finish_at is not null and s.ends_on is not null;
      end if;
      if coalesce(jsonb_array_length(j2), 0) = 0 then
        j2 := pg_temp.rb_drag(t19, case when random() < 0.45 then 5 else 1 + floor(random() * 9)::int end, (array['move', 'start', 'end'])[1 + floor(random() * 3)::int], floor(random() * 41)::int - 20, random() < 0.6);
      end if;
      if jsonb_array_length(j2) = 0 then continue; end if;
      snaps := snaps || pg_temp.rb_snap(t19); undos := undos || pg_temp.rb_before(t19, j2);
      perform public.agent_timeline_dates(t19, j2);
      n := n + 1;
      if pg_temp.rb_snap(t19)->'methods' is distinct from snaps[cardinality(snaps)]->'methods' then f13 := f13 + 1; end if;
    end loop;
    for g13 in reverse cardinality(snaps)..1 loop
      perform public.agent_timeline_dates(t19, undos[g13]);
      if pg_temp.rb_snap(t19) is distinct from snaps[g13] then n2 := n2 + 1; end if;
      k13 := k13 + 1;
    end loop;
  end loop;
  CHECK(n2 = 0 and n = k13 and n > 60 and f13 > 10, 'random homes: every Undo put back the whole timeline (stages, ticks, steps, methods)');
  out := out || 'random homes: ' || n || ' drags undone, ' || f13 || ' of them had moved a sale method, ' || n2 || ' left a difference; ';
  -- the rights a signed-in user has on each new table: read, and nothing else; none for a page with no sign-in
  CHECK((select count(*) = 6 and bool_and(coalesce(r, '') = 'SELECT') from (select (select string_agg(a.privilege_type, ',' order by a.privilege_type) from aclexplode(c.relacl) a where a.grantee = 'authenticated'::regrole) r
      from pg_class c where c.oid in ('public.property_timelines'::regclass, 'public.timeline_stages'::regclass, 'public.timeline_methods'::regclass, 'public.timeline_steps'::regclass, 'public.timeline_templates'::regclass, 'public.timeline_comments'::regclass)) z)
    and not exists (select 1 from pg_class c, aclexplode(c.relacl) a where a.grantee in (0, 'anon'::regrole) and c.oid in ('public.property_timelines'::regclass, 'public.timeline_stages'::regclass, 'public.timeline_methods'::regclass, 'public.timeline_steps'::regclass, 'public.timeline_templates'::regclass, 'public.timeline_comments'::regclass)), 'the new tables: signed in, read only; signed out, nothing');
  -- every scenario above: no timeline ever has two runs that overlap
  CHECK(not exists (select 1 from public.timeline_methods a join public.timeline_methods b on b.timeline_id = a.timeline_id and b.id <> a.id
    where a.starts_on is not null and b.starts_on is not null and (a.starts_on, a.id::text) <= (b.starts_on, b.id::text) and b.starts_on <= coalesce(a.ended_on, 'infinity'::date)), 'no timeline has two runs that overlap');

  -- 14. nothing else changed: the signing guard, every existing function, trigger and policy, signatures, the legal stage
  CHECK(md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before, 'the signing guard is unchanged');
  CHECK(fns_before = (select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not like 'timeline\_%' and p.proname not like 'agent\_timeline%' and p.proname not in ('vendor_timeline_read', 'vendor_timelines_mine', 'vendor_timeline_comment')), 'every existing function unchanged');
  CHECK(trg_before = (select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) from pg_trigger where not tgisinternal and tgname not like 'timeline\_%' and tgname not like 'property\_timelines\_%'), 'every existing trigger unchanged');
  CHECK(pol_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q where q.tablename not in ('property_timelines', 'timeline_stages', 'timeline_methods', 'timeline_steps', 'timeline_templates', 'timeline_comments')), 'every existing policy unchanged');
  CHECK(sig_before = (select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q), 'signatures unchanged');
  CHECK(ags_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q where q.address not like 'RB % Rbtimeline Street, Rbvale'), 'agreements unchanged');

  raise exception 'ROLLBACK %', (case when bad = 0 then 'all as expected' else bad || ' WRONG' end) || E'\n' || replace(out, '; ', E'\n');
end $t$;
