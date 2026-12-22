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
-- Street, Rbvale", emails at example.com), all undone by the final raise. Nothing is emailed (no function here sends anything: the
-- seller's comment makes a contact_messages row; the email would be the page's later call to notify). It prints counts and true or
-- false only: never a name, address or email from a real row.
do $t$
declare out text := ''; bad int := 0; j jsonb; j2 jsonb; n int; n2 int; x text; ok boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  owner_c text := '{"email":"rb-tl-owner@example.com","sub":"44444444-4444-4444-4444-444444444401","role":"authenticated"}';
  stranger text := '{"email":"rb-tl-stranger@example.com","sub":"44444444-4444-4444-4444-444444444402","role":"authenticated"}';
  guard_before text; trg_before text; pol_before text; props_before text; ags_before text; sig_before text; pev_before int; fns_before text;
  real_props int; real_files int; real_leadplaces int;
  pa uuid; pb uuid; pc uuid; pd uuid; pe uuid; pf uuid; pg uuid; ph uuid; ag uuid; lead1 jsonb; lid uuid; ta uuid; tb uuid; tc uuid; td uuid; te uuid; tf uuid; tg uuid; th uuid;
  s1 uuid; s2 uuid; s3 uuid; own uuid; cid uuid; mid uuid; today date := (now() at time zone 'Pacific/Auckland')::date; addr text;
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
  perform public.agent_timeline_method(tb, '{"action":"set","method":"deadline","finish_at":"2026-12-01T16:00:00+13:00","finish_basis":"specified"}');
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

  -- 14. nothing else changed: the signing guard, every existing function, trigger and policy, signatures, the legal stage
  CHECK(md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before, 'the signing guard is unchanged');
  CHECK(fns_before = (select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not like 'timeline\_%' and p.proname not like 'agent\_timeline%' and p.proname not in ('vendor_timeline_read', 'vendor_timelines_mine', 'vendor_timeline_comment')), 'every existing function unchanged');
  CHECK(trg_before = (select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) from pg_trigger where not tgisinternal and tgname not like 'timeline\_%' and tgname not like 'property\_timelines\_%'), 'every existing trigger unchanged');
  CHECK(pol_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q where q.tablename not in ('property_timelines', 'timeline_stages', 'timeline_methods', 'timeline_steps', 'timeline_templates', 'timeline_comments')), 'every existing policy unchanged');
  CHECK(sig_before = (select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q), 'signatures unchanged');
  CHECK(ags_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q where q.address not like 'RB % Rbtimeline Street, Rbvale'), 'agreements unchanged');

  raise exception 'ROLLBACK %', (case when bad = 0 then 'all as expected' else bad || ' WRONG' end) || E'\n' || replace(out, '; ', E'\n');
end $t$;
