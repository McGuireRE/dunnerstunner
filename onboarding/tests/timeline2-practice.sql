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
  if coalesce(((select array_agg(stage::int order by id = ta1 desc, id = ta2 desc, id = ta4 desc, id = ta5 desc, id = ta7 desc) from public.property_timelines where id in (ta1, ta2, ta4, ta5, ta7)) = array[4,4,4,4,4]), false) then out := out || 'before: the five homes are at stage 4, as 073 put them; '; else bad := bad + 1; out := out || 'BEFORE: THE FIVE HOMES ARE AT STAGE 4, AS 073 PUT THEM IS WRONG; '; end if;
  perform public.agent_timeline_move(ta3, 3, null, null); perform public.agent_timeline_move(ta3, 4, null, null);
  update public.agreements set status = 'countersigned', countersigned_at = now() - interval '1 day' where property_id = a5;
  update public.property_timelines set created_at = created_at - interval '1 day' where id in (ta4, ta7);   -- so what Tim changes below reads as changed since
  perform public.agent_timeline_stage_set(ta4, 3, jsonb_build_object('ends_on', today + 10, 'note', 'Rb appraise note'));
  perform public.agent_timeline_stage_set(ta4, 4, jsonb_build_object('starts_on', today + 10, 'ends_on', today + 31, 'start_confirmed', true));
  perform public.agent_timeline_stage_set(ta4, 5, jsonb_build_object('starts_on', today + 31, 'ends_on', today + 51));
  perform public.agent_timeline_stage_set(ta7, 3, '{"note":"Rb a"}'); perform public.agent_timeline_stage_set(ta7, 4, '{"note":"Rb b"}');
  insert into public.timeline_steps (timeline_id, stage, title, on_date, segment, tpl_day, tpl_from) values (ta1, 4, 'Rb template step', today - 4, 'rb_seg', 2, 'start'), (ta1, 4, 'Rb own step', today - 3, null, null, null);
  if coalesce((public.property_remove_block(a1) = '' and public.property_remove_block(a2) = ''), false) then out := out || 'before: the two files could be removed; '; else bad := bad + 1; out := out || 'BEFORE: THE TWO FILES COULD BE REMOVED IS WRONG; '; end if;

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
  if coalesce(((select bool_and(pg_temp.rb_old_read(h)::text = public.vendor_timeline_read(h)::text) from unnest(homes) h)), false) then out := out || 'before: the kept copy of 073''s reading answers as 073 does; '; else bad := bad + 1; out := out || 'BEFORE: THE KEPT COPY OF 073''S READING ANSWERS AS 073 DOES IS WRONG; '; end if;
  -- every home there is, but those the migration means to change (stage 4, corrected below)
  select string_agg(q.id || pg_temp.rb_old_read(q.property_id)::text, '|' order by q.id), count(*), count(*) filter (where (pg_temp.rb_old_read(q.property_id)->>'offer_accepted')::boolean) into same_before, n, n2
    from public.property_timelines q where q.closed_at is null and q.stage <> 4;
  perform set_config('request.jwt.claims', agent, true);

  -- ── apply 075 ──
  execute $mig$-- 075: the timeline, second pass, the database half (onboarding/TIMELINE-2-PLAN.md; Tim tapped "Build it as drawn" on 23 December 2026,
-- 11:28am). The List stage becomes Preparation, the pre-marketing period; Show the campaign; Remove several steps at once; "Offer fell
-- over". Written and tested on the local stand-in only (tests/timeline2-rollback.js); NOT applied. Needs 073.
--
-- Additive. Nothing is dropped; no policy, signed record, agreement, offer, sent appraisal or file stage (properties.stage) changes.
--   property_timelines   two new columns: removed_batch (the last batch of steps taken off, for "Put them back", and what
--                        an "Offer fell over" changed, for "It didn't fall over") and offer_fell_at (when an
--                        accepted offer fell over: what was accepted, offered or marked under offer before it no longer counts here).
--   timeline_steps       one new column: old_offer (its day belongs to an offer that fell over, so the seller never reads it), cleared by a
--                        small trigger the moment the step gets another day.
--   replaced, each from its 073 body, same arguments and grants: timeline_signs, timeline_suggestion, timeline_segment_put, timeline_json,
--                        agent_timeline_move, agent_timeline_from_schedule, vendor_timeline_read (its checks as they were; its body is now
--                        the internal timeline_seller_view, the one rule for what a seller may see).
--   new, Tim only:       agent_timeline_show, agent_timeline_steps_remove, agent_timeline_steps_restore, agent_timeline_offer_fell,
--                        agent_timeline_offer_fell_undo.
--   agent_set_stage (009) is called, never changed.
-- Stage 4 keeps its number; its name lives in the page (src/timeline-core.js). A home 073 put at stage 4 with no countersigned agreement
-- goes back to Appraise (section 6), with no property_events row, so a file that could be removed still can be.
-- Adding columns needs a moment's lock on the timeline tables: give up after 5 seconds rather than let other work queue behind it.
set local lock_timeout = '5s';

-- ── 1. Columns ─────────────────────────────────────────────────────────────────
alter table public.property_timelines
  add column offer_fell_at timestamptz,
  add column removed_batch jsonb check (removed_batch is null or jsonb_typeof(removed_batch) = 'object');
alter table public.timeline_steps add column old_offer boolean not null default false;

create function public.timeline_step_redated() returns trigger language plpgsql set search_path = public as $$
begin new.old_offer := false; return new; end $$;
create trigger timeline_steps_redated before update on public.timeline_steps for each row
  when (old.old_offer and new.on_date is distinct from old.on_date) execute function public.timeline_step_redated();

-- ── 2. What the records point to ───────────────────────────────────────────────
-- 073's, with: a drafted agreement and "Questions before we meet" point to Appraise; a countersigned agreement to Preparation (signing
-- ends the appraisal period); the file marked live in this round to Campaign; and nothing from before an offer fell over
create or replace function public.timeline_signs(p_property uuid) returns table (to_stage int, sign text, words text, at timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare p public.properties; ca timestamptz; fa timestamptz;
begin
  select * into p from public.properties where id = p_property;
  if not found then return; end if;
  ca := coalesce(p.cycle_at, '-infinity'::timestamptz);
  -- an offer that fell over: what came before it no longer points anywhere (Under offer, Sold, and the offers there were then)
  fa := coalesce((select t.offer_fell_at from public.property_timelines t where t.property_id = p_property and t.closed_at is null), '-infinity'::timestamptz);
  -- the legal stage counts only when it was reached in this round (after cycle_at): new owners start afresh, not at the old sale. Strictly
  -- after: agent_reopen_property sets cycle_at before it puts the stage back, so the starting trigger still sees the old stage then.
  if p.stage_at > ca then
    if p.stage = 'settled' then return query select 9, 'settled:' || extract(epoch from p.stage_at)::bigint, 'Settled ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
    if p.stage = 'sold' and p.stage_at > fa then return query select 8, 'sold:' || extract(epoch from p.stage_at)::bigint, 'Sold (unconditional) ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
    if p.stage = 'under_offer' and p.stage_at > fa then return query select 7, 'under_offer:' || extract(epoch from p.stage_at)::bigint, 'Under offer with conditions since ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
    if p.stage = 'live' then return query select 5, 'live:' || extract(epoch from p.stage_at)::bigint, 'On the market since ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
  end if;
  return query select 6, 'offer:' || o.id::text, 'First offer in ' || to_char(timeline_nzday(o.created_at), 'FMDD Mon'), o.created_at
    from public.property_offers o where o.property_id = p_property and not coalesce(o.suspected_spam, false) and o.created_at >= ca and o.created_at > fa order by o.created_at limit 1;
  return query select 4, 'countersigned:' || a.id::text, 'Agency agreement countersigned ' || to_char(timeline_nzday(a.countersigned_at), 'FMDD Mon'), a.countersigned_at
    from public.agreements a where a.property_id = p_property and a.countersigned_at is not null and a.status not in ('ended', 'cancelled') and a.created_at >= ca
    order by a.countersigned_at limit 1;
  return query select 3, 'agreement:' || a.id::text, 'Agency agreement drafted ' || to_char(timeline_nzday(a.created_at), 'FMDD Mon'), a.created_at
    from public.agreements a where a.property_id = p_property and a.status not in ('ended', 'cancelled') and a.created_at >= ca order by a.created_at limit 1;
  return query select 3, 'prelisting:' || l.id::text, 'Questions before we meet started ' || to_char(timeline_nzday(l.created_at), 'FMDD Mon'), l.created_at
    from public.prelistings l where l.property_id = p_property and l.status <> 'closed' and l.created_at >= ca order by l.created_at limit 1;
  return query select 3, 'first_visit:' || f.id::text, 'First visit ' || to_char(timeline_nzday(f.started_at), 'FMDD Mon'), f.started_at
    from public.first_visits f where f.property_id = p_property and f.started_at >= ca order by f.started_at limit 1;
  return query select 3, 'appraisal:' || v.id::text, 'Appraisal started ' || to_char(timeline_nzday(v.created_at), 'FMDD Mon'), v.created_at
    from public.appraisal_views v where v.property_id = p_property and v.created_at >= ca order by v.created_at limit 1;
  return query select 2, 'connected:' || l.id::text, 'Marked connected ' || to_char(timeline_nzday(l.connected_at), 'FMDD Mon'), l.connected_at
    from public.leads l where l.property_id = p_property and l.kind = 'seller' and l.connected_at is not null and l.connected_at >= ca order by l.connected_at limit 1;
end $$;

-- 073's, but of several signs for the same stage the newest speaks, so "Not yet" to one never hides a new one (a first visit and a
-- drafted agreement now both point to Appraise)
create or replace function public.timeline_suggestion(t public.property_timelines) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare s record; p public.properties; k text;
begin
  if t.closed_at is not null then return null; end if;
  select * into p from public.properties where id = t.property_id;
  if p.stage = 'withdrawn' and p.stage_at > coalesce(p.cycle_at, '-infinity'::timestamptz) then
    if t.stage between 3 and 8 then
      k := 'withdrawn:' || extract(epoch from p.stage_at)::bigint;
      if k is distinct from t.snoozed then return jsonb_build_object('to', 2, 'sign', k, 'words', 'Withdrawn ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), 'back', true, 'reason', 'withdrawn'); end if;
    end if;
    return null;
  end if;
  select * into s from public.timeline_signs(t.property_id) x order by x.to_stage desc, x.at desc, x.sign limit 1;
  if not found or s.to_stage <= t.stage or s.sign is not distinct from t.snoozed then return null; end if;
  return jsonb_build_object('to', s.to_stage, 'sign', s.sign, 'words', s.words, 'at', s.at, 'back', false);
end $$;

-- ── 3. Steps and segments, now that a segment can hold Preparation steps ───────
-- 073's; from Negotiate on, a Preparation step put in now that would land today or earlier never happened either: no date
create or replace function public.timeline_segment_put(t public.property_timelines, p_key text, p_by text) returns int language plpgsql security definer set search_path = public as $$
declare g public.timeline_templates; s jsonb; st int; n int := 0; sr public.timeline_stages; m text; fin timestamptz; d int; tm text; sd int; so date; dy date; late boolean;
begin
  select * into g from public.timeline_templates where key = p_key and kind = 'segment' and archived_at is null;
  if not found then raise exception 'That template isn''t on your list'; end if;
  if p_key = any (t.segments) then return 0; end if;
  -- the template was checked when saved; read each value through the plain-words checks all the same
  perform public.timeline_template_check('segment', jsonb_build_object('steps', g.steps, 'method', g.method));
  for s in select value from jsonb_array_elements(g.steps) loop
    st := public.timeline_int(s->'stage', 1, 9, 'Each step sits in one of the nine stages');
    sd := public.timeline_int(s->'day', -400, 400, 'A step''s day is a whole number of days, up to 400');
    select * into sr from public.timeline_stages where timeline_id = t.id and stage = st;
    dy := timeline_step_day(st, sr.starts_on, sr.ends_on, sd, s->>'from'); late := st in (4, 5) and t.stage >= 6;
    if late and dy <= timeline_today() then dy := null; end if;
    insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, hidden, segment, tpl_day, tpl_from, after_campaign, position, created_by)
      values (t.id, st, left(btrim(s->>'title'), 200), dy,
        left(coalesce(s->>'time', ''), 20), coalesce(public.timeline_bool(s->'hidden', 'Hide from seller is on or off'), false) and st between 3 and 8,
        p_key, sd, coalesce(s->>'from', 'start'), late, n, p_by);
    n := n + 1;
  end loop;
  m := g.method->>'method';
  if m is not null and not exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null) then
    select * into sr from public.timeline_stages where timeline_id = t.id and stage = 5;
    fin := null; d := coalesce(public.timeline_int(g.method->'day', -400, 400, 'The method''s day is a whole number of days, up to 400'), 0); tm := coalesce(g.method->>'time', '16:00');
    if timeline_is_ult(m) then
      if coalesce(g.method->>'from', 'end') = 'end' and sr.ends_on is not null then fin := ((sr.ends_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland';
      elsif coalesce(g.method->>'from', 'end') = 'start' and sr.starts_on is not null then fin := ((sr.starts_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland'; end if;
    end if;
    -- a new run's proposed finish is still to come and never before the run starts (after a swap at Negotiate the template's day can
    -- already be gone). From Negotiate on, Campaign's end is only the day the campaign stopped, so a finish landing today is not
    -- proposed either, whatever the hour
    so := public.timeline_run_start(t.id, sr.starts_on);
    if fin is not null and (fin <= now() or (t.stage >= 6 and timeline_nzday(fin) <= timeline_today()) or (so is not null and timeline_nzday(fin) < so)) then fin := null; end if;
    insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, segment, created_by)
      values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, m, so, fin,
        case when fin is not null then 'proposed' end, p_key, p_by);
  end if;
  update public.property_timelines set segments = segments || p_key where id = t.id;
  return n;
end $$;

create or replace function public.agent_timeline_move(p_timeline uuid, p_to int, p_reason text default null, p_sign text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; t2 public.property_timelines; me text := public.timeline_me(); fwd boolean; td date := public.timeline_today(); sug jsonb; r text := btrim(coalesce(p_reason, ''));
  c0 public.timeline_stages; c1 public.timeline_stages; e0 date; e1 date; k int; nostart boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p_to is null or p_to not between 1 and 9 then raise exception 'Choose one of the nine stages'; end if;
  if p_to = t.stage then raise exception 'It is at that stage already'; end if;
  fwd := p_to > t.stage;
  if not fwd and length(r) < 3 then raise exception 'Going back needs a reason'; end if;
  if length(r) > 300 then raise exception 'Keep the reason short (up to 300 letters)'; end if;
  if p_sign is not null and length(p_sign) > 200 then raise exception 'That sign doesn''t look right'; end if;
  -- going back: the sign that would point straight forward again from where it lands is put aside, as Not yet does, until a new one
  if not fwd then t2 := t; t2.stage := p_to; t2.snoozed := null; sug := public.timeline_suggestion(t2); end if;
  if fwd then
    select * into c0 from public.timeline_stages where timeline_id = t.id and stage = 5;
    -- the stage it left ends today and the new one starts today (Negotiate never takes a date)
    update public.timeline_stages set ends_on = greatest(td, coalesce(starts_on, td)), end_confirmed = true
      where timeline_id = t.id and stage = t.stage and stage <> 6 and (ends_on is null or not end_confirmed or ends_on > td);
    -- a stage jumped over: one that had started ends today; one that never started loses its dates, so nothing behind the stage it is at
    -- stays planned in the future
    update public.timeline_stages set ends_on = td, end_confirmed = true
      where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and starts_on <= td and (ends_on is null or ends_on > td);
    update public.timeline_stages set starts_on = null, ends_on = null, start_confirmed = false, end_confirmed = false
      where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and (starts_on is null or starts_on > td) and (starts_on is not null or ends_on is not null);
    -- the steps of one that never started lose their days with it; those of one that had started stay as they were, as in an ordinary move
    for k in select stage from public.timeline_stages where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and starts_on is null loop perform public.timeline_date_steps(t.id, k); end loop;
    select ends_on into e0 from public.timeline_stages where timeline_id = t.id and stage = p_to;
    update public.timeline_stages set starts_on = td, start_confirmed = true, ends_on = case when ends_on < td then null else ends_on end
      where timeline_id = t.id and stage = p_to and p_to <> 6 returning ends_on into e1;
    -- the stage it enters starts today, so its template steps take their days from that, and those counted from its end only when an end gone
    -- by was cleared (the stage it left keeps its steps as they were)
    if p_to <> 6 then perform public.timeline_date_steps(t.id, p_to, true, e1 is distinct from e0); end if;
    -- Campaign's dates changed on the way into it or over it: the sale method follows them as a drag would. Leaving Campaign (for
    -- Negotiate, often before the deadline) never moves the method: its finish date stays where it was set
    select * into c1 from public.timeline_stages where timeline_id = t.id and stage = 5;
    if t.stage < 5 and (c1.starts_on is distinct from c0.starts_on or c1.ends_on is distinct from c0.ends_on) then
      perform public.timeline_follow_finish(t.id, c0.ends_on, c1.ends_on, c0.starts_on, p_to);
    end if;
    -- a jump over Campaign: a template's run that never started and that Tim hasn't touched (no start, no finish he set) comes off, so the
    -- seller sees no method "running" that never ran
    if t.stage < 5 and p_to > 5 then
      delete from public.timeline_methods where timeline_id = t.id and ended_on is null and segment is not null and starts_on is null
        and finish_basis is distinct from 'specified' and finish_basis is distinct from 'agreed';
    end if;
    if p_to = 5 then
      -- the campaign runs from today: a method planned to start later starts now, and a pause still ahead ends today (Tim's move says
      -- the home is back on the market); a proposed finish date already gone by is not shown as one to come: it is worked out again from
      -- its template when Campaign has an end, or cleared
      update public.timeline_methods x set starts_on = public.timeline_run_start(t.id, td, false),
          pause_until = case when x.pause_until is null or x.pause_until <= td then x.pause_until
            when exists (select 1 from public.timeline_methods e where e.timeline_id = t.id and e.ended_on >= td) then null else td end
        where x.timeline_id = t.id and x.ended_on is null and x.starts_on > td;
      update public.timeline_methods set finish_at = null, finish_basis = null where timeline_id = t.id and ended_on is null and finish_basis = 'proposed' and finish_at < now();
      if c1.ends_on is not null then perform public.timeline_follow_finish(t.id, null, c1.ends_on); end if;
      update public.timeline_methods set finish_at = null, finish_basis = null where timeline_id = t.id and ended_on is null and finish_basis = 'proposed' and finish_at < now();
    end if;
  else
    -- a back move from Campaign or later to below it (withdrawn, back to Warm): a run that has been running since before today stops
    -- today (on its finish day if that came first), so it stays on the line as it ran, marked as changed and untied from its template; a
    -- proposed finish still to come goes. A run that only started today (a mis-tap into Campaign, undone the same day) keeps today as
    -- its start, its template and its finish ("No date yet" clears the start, below). A run planned to start later, or with no start, is
    -- left as planned
    if t.stage >= 5 and p_to < 5 then
      update public.timeline_methods set ended_on = greatest(starts_on, least(coalesce(timeline_nzday(finish_at), td), td)), ended_how = 'changed', segment = null,
          finish_at = case when finish_basis = 'proposed' and finish_at > now() then null else finish_at end,
          finish_basis = case when finish_basis = 'proposed' and finish_at > now() then null else finish_basis end
        where timeline_id = t.id and ended_on is null and starts_on < td;
    end if;
    -- the stages after it become estimates again; the one it goes back to runs on, from today if it had no start (a stage jumped over
    -- lost its dates), so the seller reads it as where the home is now and Tim's Gantt shows its bar (Negotiate never takes a date)
    update public.timeline_stages set start_confirmed = false, end_confirmed = false where timeline_id = t.id and stage > p_to;
    select starts_on is null and p_to <> 6 into nostart from public.timeline_stages where timeline_id = t.id and stage = p_to;
    update public.timeline_stages set ends_on = null, end_confirmed = false, starts_on = case when nostart then td else starts_on end,
        start_confirmed = start_confirmed or coalesce(nostart, false)
      where timeline_id = t.id and stage = p_to;
    -- back to Campaign or earlier: the campaign is to run (again), so the Preparation and Campaign steps a template put in after it
    -- stopped are ordinary steps from here, each counted from its own stage. Back onto Campaign they take their days now; back below it, when Campaign is dated or entered
    if t.stage >= 6 and p_to <= 5 then
      update public.timeline_steps x set after_campaign = false,
          on_date = case when p_to = 5 and x.done_at is null and x.tpl_day is not null and not x.edited then timeline_step_day(x.stage, s.starts_on, s.ends_on, x.tpl_day, x.tpl_from) else x.on_date end
        from public.timeline_stages s where x.timeline_id = t.id and x.after_campaign and s.timeline_id = t.id and s.stage = x.stage;
    end if;
    if nostart then perform public.timeline_date_steps(t.id, p_to); end if;
    -- back onto Campaign, dated just now: a running method with no start (a jump over Campaign cleared both) takes Campaign's, so a later
    -- withdrawal ends it as it ran
    if nostart and p_to = 5 then perform public.timeline_follow_finish(t.id, null, null, null); end if;
    -- "No date yet" (rule 12): a stage after it that only started today (a mis-tap, undone the same day) hasn't really happened, so it is a
    -- dateless grey ghost again, its template steps with it; back below Campaign, a run that only started today loses its start and keeps
    -- its template and finish. Back to Conditions or Negotiate, Conditions and Settle keep an end today or still to come, as an estimate,
    -- and the steps counted from it. At Negotiate that is Tim's record only (an offer may have fallen over): vendor_timeline_read shows the
    -- seller no such date until the home is at Conditions again. An end that is today on a stage already left is the day the move out of it
    -- put there, not a settlement day, so it goes. A stage that started before today keeps its dates, Tim's record of what ran
    -- (vendor_timeline_read shows the seller no such date). A timeline with a date is left as above
    if t.open_ended then
      for k in select stage from public.timeline_stages where timeline_id = t.id and stage > p_to and starts_on = td loop
        update public.timeline_stages set starts_on = null, ends_on = case when p_to >= 6 and k in (7, 8) and ends_on >= td and (ends_on > td or k >= t.stage) then ends_on end
          where timeline_id = t.id and stage = k returning ends_on into e1;
        perform public.timeline_date_steps(t.id, k, true, e1 is null);   -- an end kept keeps its steps
      end loop;
      if p_to < 5 then update public.timeline_methods set starts_on = null where timeline_id = t.id and ended_on is null and starts_on = td; end if;
    end if;
  end if;
  update public.property_timelines set stage = p_to, stage_at = now(),
      snoozed = case when not fwd and sug is not null and not coalesce((sug->>'back')::boolean, false) then sug->>'sign' when fwd then null else snoozed end
    where id = t.id;
  insert into public.property_events (property_id, actor, kind, detail)
    values (t.property_id, me, 'timeline_stage', jsonb_build_object('timeline', t.id, 'cycle', t.cycle, 'from', t.stage, 'to', p_to,
      'direction', case when fwd then 'forward' else 'back' end, 'reason', nullif(r, ''), 'sign', p_sign));
  return jsonb_build_object('ok', true, 'stage', p_to);
end $$;

-- everything on a timeline that a change can touch, as one value (the kept batch and the "last changed" times aside), always in UTC so that
-- two sessions write the same moment the same way. Internal
create function public.timeline_state(p_timeline uuid) returns jsonb language sql stable security definer set search_path = public set timezone = 'UTC' as $$
  select jsonb_build_object('timeline', to_jsonb(t) - '{removed_batch,updated_at}'::text[],
    'stages', (select jsonb_agg(to_jsonb(s) - 'updated_at' order by s.stage) from public.timeline_stages s where s.timeline_id = t.id),
    'steps', (select coalesce(jsonb_agg(to_jsonb(x) - 'updated_at' order by x.id), '[]'::jsonb) from public.timeline_steps x where x.timeline_id = t.id),
    'methods', (select coalesce(jsonb_agg(to_jsonb(m) order by m.position), '[]'::jsonb) from public.timeline_methods m where m.timeline_id = t.id))
  from public.property_timelines t where t.id = p_timeline $$;
-- can "Offer fell over" still be put back exactly: nothing on the timeline has changed since, and no new offer has been accepted. Internal
create function public.timeline_fell_clean(t public.property_timelines) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(t.removed_batch->'fell'->>'after' = md5(timeline_state(t.id)::text), false)
    and not exists (select 1 from public.offer_agreements g where g.property_id = t.property_id and g.accepted_at > t.offer_fell_at) $$;

-- 073's, with the last batch's size in place of the batch itself, and an accepted offer only while it hasn't fallen over
create or replace function public.timeline_json(t public.property_timelines) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'timeline', to_jsonb(t) - 'removed_batch',
    'address', p.address, 'profile_only', p.profile_only, 'property_stage', p.stage, 'today', timeline_today(),
    'stages', (select coalesce(jsonb_agg(to_jsonb(s) order by s.stage), '[]'::jsonb) from public.timeline_stages s where s.timeline_id = t.id),
    'steps', (select coalesce(jsonb_agg(to_jsonb(x) order by x.stage, x.on_date nulls last, x.position, x.created_at), '[]'::jsonb) from public.timeline_steps x where x.timeline_id = t.id),
    'methods', (select coalesce(jsonb_agg(to_jsonb(m) order by m.position), '[]'::jsonb) from public.timeline_methods m where m.timeline_id = t.id),
    'comments', (select coalesce(jsonb_agg(to_jsonb(c) order by c.at desc), '[]'::jsonb) from public.timeline_comments c where c.timeline_id = t.id),
    'suggestion', public.timeline_suggestion(t),
    'cycles', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'cycle', o.cycle, 'stage', o.stage, 'closed_at', o.closed_at, 'created_at', o.created_at) order by o.cycle), '[]'::jsonb)
      from public.property_timelines o where o.property_id = t.property_id),
    'schedule', (select jsonb_build_object('agreement_id', a.id, 'ref', a.ref, 'countersigned_at', a.countersigned_at, 'method', a.config->>'method',
        'phases', timeline_len(a.config->'schedule'->'phases'), 'events', coalesce(timeline_len(a.config->'schedule'->'events'), 0))
      from public.agreements a where a.property_id = t.property_id and a.status = 'countersigned' and timeline_in_cycle(t.property_id, a.created_at)
        and timeline_len(a.config->'schedule'->'phases') >= 3
      order by a.countersigned_at desc limit 1),
    'removed', case when coalesce(timeline_len(t.removed_batch->'steps'), 0) > 0 then jsonb_build_object('at', t.removed_batch->'at', 'why', t.removed_batch->'why', 'steps', timeline_len(t.removed_batch->'steps')) end,
    -- "It didn't fall over": what it would put back, and clean while nothing on the timeline has changed since
    'fell', case when t.removed_batch ? 'fell' then jsonb_build_object('at', t.removed_batch->'fell'->'at', 'from', t.removed_batch->'fell'->'from', 'to', t.removed_batch->'fell'->'to',
      'file', t.removed_batch->'fell'->'file', 'clean', timeline_fell_clean(t)) end,
    'accepted', (select jsonb_build_object('agreement_date', g.agreement_date, 'accepted_at', g.accepted_at, 'settlement', g.terms->'settlement')
      from public.offer_agreements g where g.property_id = t.property_id and timeline_in_cycle(t.property_id, g.accepted_at)
        and g.accepted_at > coalesce(t.offer_fell_at, '-infinity'::timestamptz) order by g.accepted_at desc limit 1))
  from public.properties p where p.id = t.property_id $$;

-- "Start from the signed schedule" (073): its entries dated before the campaign starts go to Preparation, the rest to Campaign
create or replace function public.agent_timeline_from_schedule(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; a public.agreements; ph jsonb; ev jsonb; e jsonb; ls date; cs date; ce date; d date; m text; fin timestamptz; tm text; n int := 0; me text := public.timeline_me(); mt text; l0 public.timeline_stages; l1 public.timeline_stages;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  select * into a from public.agreements where property_id = t.property_id and status = 'countersigned' and timeline_in_cycle(t.property_id, created_at)
    and timeline_len(config->'schedule'->'phases') >= 3 order by countersigned_at desc limit 1;
  if not found then raise exception 'There is no signed campaign schedule to start from'; end if;
  ph := a.config->'schedule'->'phases'; ev := coalesce(a.config->'schedule'->'events', '[]'::jsonb);
  if jsonb_typeof(ev) <> 'array' then ev := '[]'::jsonb; end if;
  begin ls := (ph->0->>'start')::date; cs := (ph->2->>'start')::date; exception when others then raise exception 'The signed schedule''s dates can''t be read'; end;
  ce := null;
  for e in select value from jsonb_array_elements(ev) loop
    begin d := (e->>'date')::date; exception when others then d := null; end;
    if d is not null and (ce is null or d > ce) then ce := d; end if;
  end loop;
  if ce is null or ce < cs then begin ce := (ph->3->>'start')::date; exception when others then ce := null; end; end if;
  if ce is not null and ce < cs then ce := cs; end if;
  select * into l0 from public.timeline_stages where timeline_id = t.id and stage = 4;
  if ls is not null and cs is not null and ls <= cs then
    update public.timeline_stages set starts_on = ls, ends_on = cs, start_confirmed = true, end_confirmed = true where timeline_id = t.id and stage = 4;
  end if;
  update public.timeline_stages set starts_on = cs, ends_on = ce, start_confirmed = true, end_confirmed = ce is not null where timeline_id = t.id and stage = 5;
  select * into l1 from public.timeline_stages where timeline_id = t.id and stage = 4;
  perform public.timeline_date_steps(t.id, 4, l1.starts_on is distinct from l0.starts_on, l1.ends_on is distinct from l0.ends_on);
  -- the template's own campaign steps make way, and the Preparation steps of a template that brought campaign steps (ticked or changed
  -- ones stay); the schedule's key dates come in once: those before the campaign starts to Preparation, the rest to Campaign
  delete from public.timeline_steps where timeline_id = t.id and segment is not null and segment <> 'signed_schedule' and done_at is null and not edited
    and (stage = 5 or (stage = 4 and exists (select 1 from public.timeline_templates g where g.key = segment and 5 = any (g.stages))));
  if not exists (select 1 from public.timeline_steps where timeline_id = t.id and segment = 'signed_schedule') then
    for e in select value from jsonb_array_elements(ev) loop
      if length(btrim(coalesce(e->>'title', ''))) between 1 and 200 then
        begin d := (e->>'date')::date; exception when others then d := null; end;
        insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, segment, edited, position, created_by)
          values (t.id, case when d < cs then 4 else 5 end, btrim(e->>'title'), d, left(coalesce(e->>'time', ''), 20), 'signed_schedule', false, n, me);
        n := n + 1;
      end if;
    end loop;
    if not ('signed_schedule' = any (t.segments)) then update public.property_timelines set segments = segments || 'signed_schedule'::text where id = t.id; end if;
  end if;
  mt := lower(coalesce(a.config->>'method', ''));
  m := case when mt ~ 'deadline' then 'deadline' when mt ~ 'auction' then 'auction' when mt ~ 'tender' then 'tender' when mt ~ 'timed' then 'timed'
    when mt ~ 'negotiat' then 'negotiation' when mt ~ '(price|asking)' then 'priced' end;
  if m is not null then
    fin := null;
    if timeline_is_ult(m) then
      e := null;
      select e2.value into e from jsonb_array_elements(ev) as e2(value) where lower(e2.value->>'title') ~ (case m when 'timed' then 'timed|ends' when 'deadline' then 'deadline' else m end) order by e2.value->>'date' desc limit 1;
      if e is not null then
        tm := coalesce(e->>'time', '');
        begin
          fin := ((e->>'date') || ' ' || case when tm ~* '^[0-9]{1,2}(:[0-9]{2})?\s*(am|pm)$' then
              lpad(((substring(tm from '^([0-9]{1,2})')::int % 12) + case when tm ~* 'pm' then 12 else 0 end)::text, 2, '0') || ':' || coalesce(substring(tm from ':([0-9]{2})'), '00')
            else '16:00' end)::timestamp at time zone 'Pacific/Auckland';
        exception when others then fin := null; end;
      end if;
    end if;
    -- a template's own run makes way (ended as it ran, if it has run); the schedule's own run, from an earlier start, is updated below
    if exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null and segment is not null and segment <> 'signed_schedule') then
      perform public.timeline_run_off(t.id, null);
    end if;
    if exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null) then
      update public.timeline_methods set method = m, finish_at = fin, finish_basis = case when fin is not null then 'agreed' end, starts_on = public.timeline_run_start(t.id, cs, false) where timeline_id = t.id and ended_on is null;
    else
      insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, segment, created_by)
        values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, m, public.timeline_run_start(t.id, cs), fin, case when fin is not null then 'agreed' end, 'signed_schedule', me);
    end if;
  end if;
  -- a template with none of its steps left here (and no method running from it) is no longer on this home, so the Templates list can
  -- offer it again
  update public.property_timelines x set segments = coalesce((select array_agg(k order by o) from unnest(x.segments) with ordinality as u(k, o)
      where k = 'signed_schedule' or exists (select 1 from public.timeline_steps s where s.timeline_id = x.id and s.segment = u.k)
        or exists (select 1 from public.timeline_methods m where m.timeline_id = x.id and m.segment = u.k and m.ended_on is null)), '{}')
    where x.id = t.id;
  return jsonb_build_object('ok', true, 'steps', n, 'agreement', a.ref);
end $$;

-- ── 4. What a seller may see: one rule, two doors ──────────────────────────────
-- Appraise to Settle only: no Capture, Warm or Re-circle, no notes, nothing Tim hid, no comments and no suggestion, no date on Negotiate,
-- and Conditions and Settlement dates only while an offer that hasn't fallen over is accepted and the home is at Conditions or later.
-- 073's body, moved here word for word but for the two lines about an offer that fell over. Internal: whoever calls it checks who asks
create function public.timeline_seller_view(t public.property_timelines) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare acc boolean; p public.properties;
begin
  select * into p from public.properties where id = t.property_id;
  acc := t.stage >= 7 and exists (select 1 from public.offer_agreements g where g.property_id = t.property_id and timeline_in_cycle(t.property_id, g.accepted_at)
    and g.accepted_at > coalesce(t.offer_fell_at, '-infinity'::timestamptz));
  return jsonb_build_object('property_id', t.property_id, 'address', p.address, 'today', timeline_today(), 'offer_accepted', acc,
    'stage', greatest(least(t.stage, 8), 3), 'at_stage', case when t.stage between 3 and 8 then t.stage end,
    'stages', (select coalesce(jsonb_agg(jsonb_build_object('stage', s.stage,
        'starts_on', case when g.ghost or l0.late or (s.stage in (7, 8) and not acc) then null else s.starts_on end,
        'ends_on', case when g.ghost or (s.stage in (7, 8) and not acc) then null else s.ends_on end,
        'start_confirmed', s.start_confirmed, 'end_confirmed', s.end_confirmed,
        'happened', s.stage <= t.stage, 'by_offer', s.stage in (7, 8) and not acc,
        'steps', (select coalesce(jsonb_agg(jsonb_build_object('title', x.title,
              'on_date', case when x.stage = 6 or (x.stage in (7, 8) and not acc) or g.ghost or lx.gone then null else x.on_date end,
              'at_time', case when x.stage = 6 or (x.stage in (7, 8) and not acc) or g.ghost or lx.gone or x.on_date is null then '' else x.at_time end, 'done', x.done_at is not null)
            order by x.on_date nulls last, x.position, x.created_at), '[]'::jsonb)
          from public.timeline_steps x cross join lateral (select (l0.late and x.done_at is null and coalesce(x.on_date < timeline_today(), false)) or (x.old_offer and x.stage in (7, 8)) as gone) lx
          where x.timeline_id = t.id and x.stage = s.stage and not x.hidden)) order by s.stage), '[]'::jsonb)
      from public.timeline_stages s
        cross join lateral (select coalesce(t.open_ended and acc and s.stage > t.stage and s.stage in (7, 8)
          and s.starts_on < timeline_today() and not s.start_confirmed and s.ends_on >= timeline_today(), false) as late) l0
        cross join lateral (select not l0.late and s.stage > t.stage and ((s.starts_on is null and s.ends_on is null)
          or (t.open_ended and coalesce(s.starts_on, s.ends_on) < timeline_today() and not case when s.starts_on is not null then s.start_confirmed else s.end_confirmed end)) as ghost) g
      where s.timeline_id = t.id and s.stage between 3 and 8 and not s.hidden),
    'methods', (select coalesce(jsonb_agg(jsonb_build_object('method', m.method, 'starts_on', m.starts_on,
        'finish_at', case when timeline_is_ult(m.method) then m.finish_at end, 'ended_on', m.ended_on, 'pause_until', m.pause_until) order by m.position), '[]'::jsonb)
      from public.timeline_methods m where m.timeline_id = t.id and not exists (select 1 from public.timeline_stages h where h.timeline_id = t.id and h.stage = 5 and h.hidden)));
end $$;

create or replace function public.vendor_timeline_read(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if p_property is null or not public.timeline_party(p_property) then raise exception 'Not found'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null;
  if not found then raise exception 'Not found'; end if;
  return public.timeline_seller_view(t);
end $$;

-- Show the campaign: the same answer, for Tim to go through with the sellers in the room (null: no timeline)
create function public.agent_timeline_show(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null;
  if not found then return null; end if;
  return public.timeline_seller_view(t);
end $$;

-- ── 5. Remove several steps, put them back, and "Offer fell over" ──────────────
-- take these steps off and keep them, exactly as they were, as the timeline's last batch. All or nothing. Internal: the callers check who
-- asks and hold the timeline. p_segments: the segments that came off with them
create function public.timeline_steps_off(p_timeline uuid, p_ids uuid[], p_why text, p_segments text[] default '{}') returns int language plpgsql security definer set search_path = public as $$
declare want int; n int; kept jsonb;
begin
  if array_position(p_ids, null) is not null then raise exception 'One of those steps isn''t on this timeline, so nothing was removed'; end if;
  select count(distinct i) into want from unnest(p_ids) i;
  if want = 0 then raise exception 'Choose the steps to remove'; end if;
  select count(*), jsonb_agg(to_jsonb(x) order by x.stage, x.on_date nulls last, x.position, x.created_at, x.id) into n, kept
    from public.timeline_steps x where x.timeline_id = p_timeline and x.id = any (p_ids);
  if n <> want then raise exception 'One of those steps isn''t on this timeline, so nothing was removed'; end if;
  delete from public.timeline_steps where timeline_id = p_timeline and id = any (p_ids);
  update public.property_timelines set removed_batch = jsonb_build_object('at', now(), 'by', public.timeline_me(), 'why', p_why, 'steps', kept, 'segments', to_jsonb(p_segments))
    where id = p_timeline;
  return n;
end $$;

-- several steps at once: ticked, changed and Tim's own too
create function public.agent_timeline_steps_remove(p_timeline uuid, p_ids uuid[]) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  return jsonb_build_object('ok', true, 'removed', public.timeline_steps_off(t.id, coalesce(p_ids, '{}'), 'removed'));
end $$;

-- "Put them back": the last batch, every step as it was. A segment that came off with them goes back on the list, unless it is there
-- again. When an offer has fallen over since they came off (or took them off), the days of its Conditions and Settle steps are that
-- offer's: Tim has them back as they were, the seller never reads them
create function public.agent_timeline_steps_restore(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; b jsonb; n int; gone boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  b := t.removed_batch;
  if b is null or coalesce(public.timeline_len(b->'steps'), 0) = 0 then raise exception 'There are no removed steps to put back'; end if;
  gone := b->>'why' = 'offer_fell' or coalesce((b->>'at')::timestamptz < t.offer_fell_at, false);
  insert into public.timeline_steps select (jsonb_populate_record(null::public.timeline_steps,
      e || case when gone and e->'stage' in ('7'::jsonb, '8'::jsonb) and e->'on_date' <> 'null'::jsonb then '{"old_offer": true}'::jsonb else '{}'::jsonb end)).*
    from jsonb_array_elements(b->'steps') e
    -- after Remove several, an untouched template step that has come back meanwhile (the template taken off and put on again) isn't put
    -- back twice; a fallen offer's steps go back exactly as they were, beside the next offer's
    where b->>'why' = 'offer_fell' or e->>'done_at' is not null or coalesce((e->>'edited')::boolean, false) or not exists (select 1 from public.timeline_steps s where s.timeline_id = t.id and s.segment is not null and s.segment = e->>'segment'
      and to_jsonb(s.stage) = e->'stage' and s.title = e->>'title' and to_jsonb(s)->'tpl_day' is not distinct from e->'tpl_day' and to_jsonb(s)->'tpl_from' is not distinct from e->'tpl_from');
  get diagnostics n = row_count;
  update public.property_timelines x set removed_batch = null,
      segments = x.segments || coalesce((select array_agg(k order by o) from jsonb_array_elements_text(b->'segments') with ordinality as u(k, o) where not (k = any (x.segments))), '{}')
    where x.id = t.id;
  return jsonb_build_object('ok', true, 'restored', n);
end $$;

-- "Offer fell over", at Conditions or Settle, all in one go (any refusal leaves everything as it was): the home goes back to Campaign or
-- Negotiate (agent_timeline_move, with its event and the reason); the steps in p_remove come off and are kept for "Put them back"; the
-- Conditions and Settle dates are cleared, and the days of the steps Tim keeps there (a ticked one keeps its day on his list, but the
-- seller never reads it); the segments that hold only Conditions and Settle steps come off the list, so a template can go on afresh. The
-- accepted offer's own record is not touched: offer_fell_at says it no longer counts here. p_file_live: the file, when it is marked Under
-- offer, also goes back to On the market through agent_set_stage (009), which changes the stage and writes the file's and the agreement's
-- history, and nothing else: no email, no change to the agreement. Tim's own words stay on the timeline's move. A batch taken off earlier by
-- "Remove several" is not this offer's: with no steps chosen it stays the one "Put them back" gives. What was there before is kept beside
-- the batch ('fell'), for agent_timeline_offer_fell_undo.
create function public.agent_timeline_offer_fell(p_timeline uuid, p_to int, p_remove uuid[] default '{}', p_words text default null, p_file_live boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; ps text; w text := btrim(coalesce(p_words, '')); ids uuid[] := coalesce(p_remove, '{}'); segs text[]; n int := 0; kept int; fil jsonb; was jsonb; batch jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  -- the timeline first, then its file: the order a move takes them in (its event row needs the file), so the two never wait on each other
  t := public.timeline_take(p_timeline);
  select p.stage into ps from public.properties p where p.id = t.property_id for update;
  if t.stage not in (7, 8) then raise exception 'An offer can only fall over once the home is at Conditions or Settle'; end if;
  if p_to is null or p_to not in (5, 6) then raise exception 'Choose Campaign or Negotiate'; end if;
  if length(w) > 200 then raise exception 'Keep the words short (up to 200 letters)'; end if;
  if exists (select 1 from unnest(ids) i where not exists (select 1 from public.timeline_steps s where s.timeline_id = t.id and s.id = i and s.stage in (7, 8))) then
    raise exception 'One of those steps isn''t a Conditions or Settle step on this timeline, so nothing was changed'; end if;
  was := public.timeline_state(t.id); batch := t.removed_batch - 'fell'; if batch = '{}'::jsonb then batch := null; end if;
  -- first, so nothing that pointed to this offer is suggested again
  update public.property_timelines set offer_fell_at = now() where id = t.id;
  if coalesce(p_file_live, false) and ps <> 'live' then
    if ps <> 'under_offer' then raise exception 'The file isn''t marked Under offer, so it can''t go back to On the market here. Nothing was changed'; end if;
    begin fil := public.agent_set_stage(t.property_id, 'live', 'Offer fell over', true);
    exception when others then raise exception 'The file couldn''t go back to On the market, so nothing was changed. %', sqlerrm; end;
    fil := jsonb_build_object('from', fil->'from', 'to', fil->'to');
  end if;
  select coalesce(array_agg(k order by o), '{}') into segs from unnest(t.segments) with ordinality as u(k, o)
    where k in ('conditions', 'settlement') or exists (select 1 from public.timeline_templates g where g.key = k and cardinality(g.stages) > 0 and g.stages <@ '{7,8}'::smallint[]);
  -- the steps before the move, so they are kept as they were (going back can take the day off a step)
  if cardinality(ids) > 0 then n := public.timeline_steps_off(t.id, ids, 'offer_fell', segs); end if;
  perform public.agent_timeline_move(t.id, p_to, 'Offer fell over' || case when w <> '' then ': ' || w else '' end, null);
  update public.property_timelines x set segments = coalesce((select array_agg(k order by o) from unnest(x.segments) with ordinality as u(k, o) where not (k = any (segs))), '{}')
    where x.id = t.id;
  update public.timeline_stages set starts_on = null, ends_on = null, start_confirmed = false, end_confirmed = false where timeline_id = t.id and stage in (7, 8);
  update public.timeline_steps set on_date = case when done_at is null then null else on_date end, old_offer = done_at is not null and on_date is not null
    where timeline_id = t.id and stage in (7, 8);
  get diagnostics kept = row_count;
  update public.property_timelines x set removed_batch = coalesce(x.removed_batch - 'fell', '{}'::jsonb) || jsonb_build_object('fell', jsonb_build_object('at', now(), 'by', public.timeline_me(),
      'from', t.stage, 'to', p_to, 'file', fil, 'before', was, 'batch', batch, 'after', md5(public.timeline_state(t.id)::text)))
    where x.id = t.id;
  return jsonb_build_object('ok', true, 'stage', p_to, 'removed', n, 'kept', kept, 'file', fil);
end $$;

-- "It didn't fall over: put it all back": a mistaken tap undone exactly. The stage and when it got there, the target, the stage dates, every
-- step with its day, the segments, the runs of the sale method, "Not yet", offer_fell_at and any batch kept before it are as they were. Only
-- while nothing on the timeline has changed since (and no new offer has been accepted): otherwise refused, all or nothing, and "Put them
-- back" still gives the steps. The move is written as an event like any other. The file's own stage is not touched: the page says to check it
create function public.agent_timeline_offer_fell_undo(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; o public.property_timelines; f jsonb; b jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  f := t.removed_batch->'fell'; b := f->'before';
  if b is null then raise exception 'There is no "Offer fell over" to undo here'; end if;
  if not public.timeline_fell_clean(t) then raise exception 'The timeline has changed since, so it can''t all be put back as it was. Nothing was changed. You can still put the steps back, and move the stage yourself'; end if;
  delete from public.timeline_steps where timeline_id = t.id;
  delete from public.timeline_methods where timeline_id = t.id;
  delete from public.timeline_stages where timeline_id = t.id;
  insert into public.timeline_stages select (jsonb_populate_record(null::public.timeline_stages, e || jsonb_build_object('updated_at', now()))).* from jsonb_array_elements(b->'stages') e;
  insert into public.timeline_methods select (jsonb_populate_record(null::public.timeline_methods, e)).* from jsonb_array_elements(b->'methods') e;
  insert into public.timeline_steps select (jsonb_populate_record(null::public.timeline_steps, e || jsonb_build_object('updated_at', now()))).* from jsonb_array_elements(b->'steps') e;
  o := jsonb_populate_record(null::public.property_timelines, b->'timeline');
  update public.property_timelines set stage = o.stage, stage_at = o.stage_at, target_kind = o.target_kind, target_date = o.target_date, open_ended = o.open_ended, template_key = o.template_key,
      segments = o.segments, snoozed = o.snoozed, offer_fell_at = o.offer_fell_at, removed_batch = nullif(f->'batch', 'null'::jsonb) where id = t.id;
  if public.timeline_state(t.id) is distinct from b then raise exception 'It couldn''t all be put back as it was, so nothing was changed'; end if;
  insert into public.property_events (property_id, actor, kind, detail)
    values (t.property_id, public.timeline_me(), 'timeline_stage', jsonb_build_object('timeline', t.id, 'cycle', t.cycle, 'from', t.stage, 'to', o.stage, 'direction', 'forward',
      'reason', 'The offer didn''t fall over: put back as it was', 'sign', null));
  return jsonb_build_object('ok', true, 'stage', o.stage, 'file', f->'file');
end $$;

-- ── 6. Homes 073 put at stage 4 that are still being appraised ─────────────────
-- 073 read a drafted agreement or a started questionnaire as List. With no countersigned agreement in this round, and no move by Tim (a
-- timeline_stage event), the home goes back to Appraise: Appraise open again, Preparation not started. Only a date the start itself wrote
-- (the day of that first sign) is taken off; any date Tim has set or planned stays. No event is written
do $fix$
declare t public.property_timelines; ca timestamptz; s3 public.timeline_stages; s4 public.timeline_stages; w date; st3 date; en3 date; st4 date; td date := public.timeline_today();
begin
  for t in select x.* from public.property_timelines x where x.closed_at is null and x.stage = 4
      and not exists (select 1 from public.property_events e where e.property_id = x.property_id and e.kind = 'timeline_stage' and e.detail->>'timeline' = x.id::text)
      and not exists (select 1 from public.agreements a where a.property_id = x.property_id and a.countersigned_at is not null and a.status not in ('ended', 'cancelled')
        and public.timeline_in_cycle(x.property_id, a.created_at))
    order by x.created_at, x.id for update of x loop
    select coalesce(cycle_at, '-infinity'::timestamptz) into ca from public.properties where id = t.property_id;
    select * into s3 from public.timeline_stages where timeline_id = t.id and stage = 3;
    select * into s4 from public.timeline_stages where timeline_id = t.id and stage = 4;
    -- the day the start wrote: the stage row as it was made (never touched since), or worked out again as 073 did
    if s4.updated_at = t.created_at and s4.starts_on is not null then w := s4.starts_on;
    else
      select public.timeline_nzday(min(z.at)) into w from (
        select a.created_at as at from public.agreements a where a.property_id = t.property_id and a.status not in ('ended', 'cancelled') and a.created_at >= ca
        union all select l.created_at from public.prelistings l where l.property_id = t.property_id and l.status <> 'closed' and l.created_at >= ca) z;
      w := greatest(w, (select max(starts_on) from public.timeline_stages where timeline_id = t.id and stage < 4));
    end if;
    st4 := case when s4.start_confirmed and s4.starts_on = w then null else s4.starts_on end;
    en3 := case when s3.end_confirmed and s3.ends_on = w then null else s3.ends_on end;
    st3 := coalesce(s3.starts_on, least(coalesce(w, td), en3));
    update public.timeline_stages set starts_on = st3, start_confirmed = start_confirmed or s3.starts_on is null, ends_on = en3, end_confirmed = end_confirmed and en3 is not null
      where timeline_id = t.id and stage = 3;
    -- a start Tim set that has gone by is his plan, not something that has happened
    update public.timeline_stages set starts_on = st4, start_confirmed = coalesce(start_confirmed and st4 > td, false) where timeline_id = t.id and stage = 4;
    update public.property_timelines set stage = 3, stage_at = now() where id = t.id;
    perform public.timeline_date_steps(t.id, 3, st3 is distinct from s3.starts_on, en3 is distinct from s3.ends_on);
    perform public.timeline_date_steps(t.id, 4, st4 is distinct from s4.starts_on, false);
  end loop;
end $fix$;

-- ── 7. Tim's starting templates ────────────────────────────────────────────────
-- Photos and the listing words are Preparation steps now, counted back from its end (the day the campaign starts: the same days as
-- before). Only a template still exactly as 073 wrote it changes; one Tim has edited is left alone, and so are the steps on every home
update public.timeline_templates set stages = '{4,5,6}', blurb = 'Preparation to Negotiate: a deadline 20 days after going live', updated_at = now(), updated_by = 'migration 075', steps =
 '[{"stage":4,"title":"Photos and media","day":-5,"from":"end"},
   {"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"},
   {"stage":5,"title":"Goes live online","day":0},
   {"stage":5,"title":"First open home","day":3,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":5},
   {"stage":5,"title":"Second open home","day":10,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":12},
   {"stage":5,"title":"Every buyer who came through followed up for an offer","day":-3,"from":"end"},
   {"stage":5,"title":"Deadline closes","day":0,"from":"end","time":"4pm"},
   {"stage":6,"title":"All offers presented: you decide to accept, decline or counter"}]'
  where key = 'sale_deadline' and kind = 'segment' and name = 'Sale by deadline' and blurb = 'Campaign and Negotiate: a deadline 20 days after going live' and stages = '{5,6}' and parts = '{}' and lengths = '{"5":20}'
    and method = '{"method":"deadline","from":"end","day":0,"time":"16:00"}' and steps =
 '[{"stage":5,"title":"Photos and media","day":-5},
   {"stage":5,"title":"Your listing words and proofs, approved by you","day":-2},
   {"stage":5,"title":"Goes live online","day":0},
   {"stage":5,"title":"First open home","day":3,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":5},
   {"stage":5,"title":"Second open home","day":10,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":12},
   {"stage":5,"title":"Every buyer who came through followed up for an offer","day":-3,"from":"end"},
   {"stage":5,"title":"Deadline closes","day":0,"from":"end","time":"4pm"},
   {"stage":6,"title":"All offers presented: you decide to accept, decline or counter"}]';
update public.timeline_templates set stages = '{4,5,6}', blurb = 'Preparation to Negotiate: auction at the end of the campaign', updated_at = now(), updated_by = 'migration 075', steps =
 '[{"stage":4,"title":"Photos and media","day":-5,"from":"end"},
   {"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"},
   {"stage":5,"title":"Goes live online","day":0},
   {"stage":5,"title":"First open home","day":3,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":5},
   {"stage":5,"title":"Second open home","day":10,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":12},
   {"stage":5,"title":"Pre-auction offers explained to you","day":-14,"from":"end"},
   {"stage":5,"title":"Final open home","day":-4,"from":"end","time":"11am"},
   {"stage":5,"title":"Auction day","day":0,"from":"end","time":"11am"},
   {"stage":6,"title":"Bids and offers presented: you decide"}]'
  where key = 'auction' and kind = 'segment' and name = 'Auction campaign' and blurb = 'Campaign and Negotiate: auction at the end of the campaign' and stages = '{5,6}' and parts = '{}' and lengths = '{"5":28}'
    and method = '{"method":"auction","from":"end","day":0,"time":"11:00"}' and steps =
 '[{"stage":5,"title":"Photos and media","day":-5},
   {"stage":5,"title":"Your listing words and proofs, approved by you","day":-2},
   {"stage":5,"title":"Goes live online","day":0},
   {"stage":5,"title":"First open home","day":3,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":5},
   {"stage":5,"title":"Second open home","day":10,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":12},
   {"stage":5,"title":"Pre-auction offers explained to you","day":-14,"from":"end"},
   {"stage":5,"title":"Final open home","day":-4,"from":"end","time":"11am"},
   {"stage":5,"title":"Auction day","day":0,"from":"end","time":"11am"},
   {"stage":6,"title":"Bids and offers presented: you decide"}]';

-- ── 8. Grants ──────────────────────────────────────────────────────────────────
-- the replaced functions keep theirs
do $$ declare f text; begin
  foreach f in array array['timeline_step_redated()', 'timeline_seller_view(public.property_timelines)', 'timeline_steps_off(uuid,uuid[],text,text[])', 'timeline_state(uuid)',
      'timeline_fell_clean(public.property_timelines)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['agent_timeline_show(uuid)', 'agent_timeline_steps_remove(uuid,uuid[])', 'agent_timeline_steps_restore(uuid)', 'agent_timeline_offer_fell(uuid,integer,uuid[],text,boolean)', 'agent_timeline_offer_fell_undo(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;$mig$;

  -- 1. the seller's answer, byte for byte, through both doors
  select string_agg(q.id || public.timeline_seller_view(q)::text, '|' order by q.id) into same_after from public.property_timelines q where q.closed_at is null and q.id not in (ta1, ta2, ta4, ta7)
    and q.stage <> 4 and position(q.id::text in same_before) > 0;
  if coalesce((same_after = same_before and n >= 54 and n2 >= 10), false) then out := out || 'the seller''s answer is byte for byte what 073 gave, for every home; '; else bad := bad + 1; out := out || 'THE SELLER''S ANSWER IS BYTE FOR BYTE WHAT 073 GAVE, FOR EVERY HOME IS WRONG; '; end if;
  out := out || 'homes compared: ' || n || ', with an accepted offer showing: ' || n2 || '; ';
  if coalesce(((select bool_and(public.agent_timeline_show(h)::text = pg_temp.rb_old_read(h)::text) from unnest(homes) h)), false) then out := out || 'show the campaign gives tim the same answer; '; else bad := bad + 1; out := out || 'SHOW THE CAMPAIGN GIVES TIM THE SAME ANSWER IS WRONG; '; end if;
  perform set_config('request.jwt.claims', owner_c, true);
  if coalesce(((select bool_and(public.vendor_timeline_read(h)::text = pg_temp.rb_old_read(h)::text) from unnest(homes) h)), false) then out := out || 'the seller, asking for himself, reads the same; '; else bad := bad + 1; out := out || 'THE SELLER, ASKING FOR HIMSELF, READS THE SAME IS WRONG; '; end if;
  begin perform public.agent_timeline_show(homes[1]); bad := bad + 1; out := out || 'A SELLER ASKING FOR TIM''S SHOW THE CAMPAIGN WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a seller asking for tim''s show the campaign: refused; '; else bad := bad + 1; out := out || 'A SELLER ASKING FOR TIM''S SHOW THE CAMPAIGN FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_steps_remove(ta1, '{}'); bad := bad + 1; out := out || 'A SELLER REMOVING STEPS WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a seller removing steps: refused; '; else bad := bad + 1; out := out || 'A SELLER REMOVING STEPS FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_steps_restore(ta1); bad := bad + 1; out := out || 'A SELLER PUTTING STEPS BACK WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a seller putting steps back: refused; '; else bad := bad + 1; out := out || 'A SELLER PUTTING STEPS BACK FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_offer_fell(ta1, 5); bad := bad + 1; out := out || 'A SELLER SAYING AN OFFER FELL OVER WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a seller saying an offer fell over: refused; '; else bad := bad + 1; out := out || 'A SELLER SAYING AN OFFER FELL OVER FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_offer_fell_undo(ta1); bad := bad + 1; out := out || 'A SELLER SAYING IT DIDN''T WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a seller saying it didn''t: refused; '; else bad := bad + 1; out := out || 'A SELLER SAYING IT DIDN''T FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.vendor_timeline_read(homes[1]); bad := bad + 1; out := out || 'A STRANGER READING THE SELLER''S PAGE WAS ALLOWED; '; exception when others then if position('Not found' in sqlerrm) > 0 then out := out || 'a stranger reading the seller''s page: refused; '; else bad := bad + 1; out := out || 'A STRANGER READING THE SELLER''S PAGE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_show(homes[1]); bad := bad + 1; out := out || 'A STRANGER ASKING FOR SHOW THE CAMPAIGN WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'a stranger asking for show the campaign: refused; '; else bad := bad + 1; out := out || 'A STRANGER ASKING FOR SHOW THE CAMPAIGN FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform set_config('request.jwt.claims', '', true);
  begin perform public.agent_timeline_show(homes[1]); bad := bad + 1; out := out || 'SOMEONE SIGNED OUT ASKING FOR SHOW THE CAMPAIGN WAS ALLOWED; '; exception when others then if position('Agent only' in sqlerrm) > 0 then out := out || 'someone signed out asking for show the campaign: refused; '; else bad := bad + 1; out := out || 'SOMEONE SIGNED OUT ASKING FOR SHOW THE CAMPAIGN FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.vendor_timeline_read(homes[1]); bad := bad + 1; out := out || 'SOMEONE SIGNED OUT READING THE SELLER''S PAGE WAS ALLOWED; '; exception when others then if position('Not found' in sqlerrm) > 0 then out := out || 'someone signed out reading the seller''s page: refused; '; else bad := bad + 1; out := out || 'SOMEONE SIGNED OUT READING THE SELLER''S PAGE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  if coalesce((not exists (select 1 from pg_proc q cross join lateral aclexplode(q.proacl) a where q.pronamespace = 'public'::regnamespace and q.proname = any (made) and (a.grantee = 0 or a.grantee = 'anon'::regrole))), false) then out := out || 'no new function is open to the public or signed out; '; else bad := bad + 1; out := out || 'NO NEW FUNCTION IS OPEN TO THE PUBLIC OR SIGNED OUT IS WRONG; '; end if;
  if coalesce(((select string_agg(q.proname, ',' order by q.proname) from pg_proc q where q.pronamespace = 'public'::regnamespace and q.proname = any (made) and has_function_privilege('authenticated', q.oid, 'execute')) = 'agent_timeline_offer_fell,agent_timeline_offer_fell_undo,agent_timeline_show,agent_timeline_steps_remove,agent_timeline_steps_restore'), false) then out := out || 'signed in, only the five for tim can be called; the inner ones by nobody; '; else bad := bad + 1; out := out || 'SIGNED IN, ONLY THE FIVE FOR TIM CAN BE CALLED; THE INNER ONES BY NOBODY IS WRONG; '; end if;
  if coalesce(((select bool_and(q.prosecdef or q.proname = 'timeline_step_redated') and bool_and(coalesce(q.proconfig::text, '') like '%search_path=public%') from pg_proc q where q.pronamespace = 'public'::regnamespace and q.proname = any (made))), false) then out := out || 'each new one runs as its owner with its search path set; '; else bad := bad + 1; out := out || 'EACH NEW ONE RUNS AS ITS OWNER WITH ITS SEARCH PATH SET IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  if coalesce((public.agent_timeline_show(gen_random_uuid()) is null), false) then out := out || 'show the campaign: nothing where there is no timeline; '; else bad := bad + 1; out := out || 'SHOW THE CAMPAIGN: NOTHING WHERE THERE IS NO TIMELINE IS WRONG; '; end if;
  if coalesce((position('note' in public.agent_timeline_show(homes[1])::text) = 0 and position('Rb hidden step' in public.agent_timeline_show(homes[1])::text) = 0 and position('comments' in public.agent_timeline_show(homes[1])::text) = 0
    and position('suggestion' in public.agent_timeline_show(homes[1])::text) = 0), false) then out := out || 'show the campaign holds no note, hidden step, comment or suggestion; '; else bad := bad + 1; out := out || 'SHOW THE CAMPAIGN HOLDS NO NOTE, HIDDEN STEP, COMMENT OR SUGGESTION IS WRONG; '; end if;

  -- 2. the homes 073 put at stage 4
  if coalesce(((select stage from public.property_timelines where id = ta1) = 3 and (select starts_on = today - 20 and start_confirmed and ends_on is null and not end_confirmed from public.timeline_stages where timeline_id = ta1 and stage = 3)), false) then out := out || 'a drafted agreement: back at appraise, open again from the first visit; '; else bad := bad + 1; out := out || 'A DRAFTED AGREEMENT: BACK AT APPRAISE, OPEN AGAIN FROM THE FIRST VISIT IS WRONG; '; end if;
  if coalesce(((select starts_on is null and ends_on is null and not start_confirmed and not end_confirmed from public.timeline_stages where timeline_id = ta1 and stage = 4)), false) then out := out || 'and preparation not started; '; else bad := bad + 1; out := out || 'AND PREPARATION NOT STARTED IS WRONG; '; end if;
  if coalesce(((select on_date is null from public.timeline_steps where timeline_id = ta1 and title = 'Rb template step') and (select on_date = today - 3 from public.timeline_steps where timeline_id = ta1 and title = 'Rb own step')), false) then out := out || 'a template step counted from the start that never was loses its day; tim''s own keeps his; '; else bad := bad + 1; out := out || 'A TEMPLATE STEP COUNTED FROM THE START THAT NEVER WAS LOSES ITS DAY; TIM''S OWN KEEPS HIS IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where id = ta2) = 3 and (select starts_on = today - 8 and start_confirmed and ends_on is null from public.timeline_stages where timeline_id = ta2 and stage = 3) and (select starts_on is null from public.timeline_stages where timeline_id = ta2 and stage = 4)), false) then out := out || 'questions before we meet alone: appraise runs from that day; '; else bad := bad + 1; out := out || 'QUESTIONS BEFORE WE MEET ALONE: APPRAISE RUNS FROM THAT DAY IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where id = ta3) = 4 and (select starts_on = today and start_confirmed from public.timeline_stages where timeline_id = ta3 and stage = 4)), false) then out := out || 'the one tim moved himself stays, dates and all; '; else bad := bad + 1; out := out || 'THE ONE TIM MOVED HIMSELF STAYS, DATES AND ALL IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where id = ta4) = 3 and (select starts_on = today - 20 and start_confirmed and ends_on = today + 10 and note = 'Rb appraise note' from public.timeline_stages where timeline_id = ta4 and stage = 3)
    and (select starts_on = today + 10 and start_confirmed and ends_on = today + 31 from public.timeline_stages where timeline_id = ta4 and stage = 4) and (select starts_on = today + 31 and ends_on = today + 51 from public.timeline_stages where timeline_id = ta4 and stage = 5)), false) then out := out || 'dates tim set or planned are kept, on every stage; '; else bad := bad + 1; out := out || 'DATES TIM SET OR PLANNED ARE KEPT, ON EVERY STAGE IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where id = ta5) = 4 and (select stage from public.property_timelines where id = ta6) = 5), false) then out := out || 'a countersigned one stays at preparation; one at campaign is left alone; '; else bad := bad + 1; out := out || 'A COUNTERSIGNED ONE STAYS AT PREPARATION; ONE AT CAMPAIGN IS LEFT ALONE IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where id = ta7) = 3 and (select ends_on is null and starts_on = today - 20 and note = 'Rb a' from public.timeline_stages where timeline_id = ta7 and stage = 3) and (select starts_on is null and not start_confirmed and note = 'Rb b' from public.timeline_stages where timeline_id = ta7 and stage = 4)), false) then out := out || 'only a note written since: the dates 073 wrote still come off, the notes stay; '; else bad := bad + 1; out := out || 'ONLY A NOTE WRITTEN SINCE: THE DATES 073 WROTE STILL COME OFF, THE NOTES STAY IS WRONG; '; end if;
  if coalesce(((select count(*) from public.property_events) = pev_before), false) then out := out || 'no property_events row was written; '; else bad := bad + 1; out := out || 'NO PROPERTY_EVENTS ROW WAS WRITTEN IS WRONG; '; end if;
  if coalesce((public.property_remove_block(a1) = '' and public.property_remove_block(a2) = ''), false) then out := out || 'the files that could be removed still can be; '; else bad := bad + 1; out := out || 'THE FILES THAT COULD BE REMOVED STILL CAN BE IS WRONG; '; end if;
  if coalesce((public.agent_timeline_get(a1)->'suggestion' = 'null'::jsonb and public.agent_timeline_get(a2)->'suggestion' = 'null'::jsonb), false) then out := out || 'nothing is suggested for them until the agreement is signed; '; else bad := bad + 1; out := out || 'NOTHING IS SUGGESTED FOR THEM UNTIL THE AGREEMENT IS SIGNED IS WRONG; '; end if;
  if coalesce(((select count(*) from public.property_timelines q where q.closed_at is null and q.stage = 4 and not exists (select 1 from public.property_events e where e.property_id = q.property_id and e.kind = 'timeline_stage' and e.detail->>'timeline' = q.id::text)
    and not exists (select 1 from public.agreements a where a.property_id = q.property_id and a.countersigned_at is not null and a.status not in ('ended', 'cancelled'))) = 0), false) then out := out || 'no other home is left at stage 4 unsigned; '; else bad := bad + 1; out := out || 'NO OTHER HOME IS LEFT AT STAGE 4 UNSIGNED IS WRONG; '; end if;
  j := public.agent_timeline_show(a1);
  if coalesce(((j->>'at_stage')::int = 3 and pg_temp.rb_v(j, 4)->>'happened' = 'false' and pg_temp.rb_v(j, 4)->>'starts_on' is null and pg_temp.rb_v(j, 3)->>'ends_on' is null), false) then out := out || 'its sellers read the appraisal as now, and preparation still to come; '; else bad := bad + 1; out := out || 'ITS SELLERS READ THE APPRAISAL AS NOW, AND PREPARATION STILL TO COME IS WRONG; '; end if;
  if coalesce((steps_before = (select md5(coalesce(string_agg((to_jsonb(q) - 'updated_at' - 'old_offer')::text, '|' order by q.id), '')) from public.timeline_steps q where q.timeline_id <> ta1)), false) then out := out || 'every step already on a timeline is where it was; '; else bad := bad + 1; out := out || 'EVERY STEP ALREADY ON A TIMELINE IS WHERE IT WAS IS WRONG; '; end if;

  -- 3. the signs
  p := pg_temp.rb_home('70'); t := pg_temp.rb_t(p);
  perform public.agent_timeline_move(t, 2, null, null);
  insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), p, 'address', now() - interval '3 days');
  j := public.agent_timeline_get(p)->'suggestion'; if coalesce(((j->>'to')::int = 3 and j->>'words' like 'First visit %'), false) then out := out || 'a first visit suggests appraise; '; else bad := bad + 1; out := out || 'A FIRST VISIT SUGGESTS APPRAISE IS WRONG; '; end if;
  perform public.agent_timeline_snooze(t, j->>'sign'); if coalesce((public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb), false) then out := out || 'not yet hides it; '; else bad := bad + 1; out := out || 'NOT YET HIDES IT IS WRONG; '; end if;
  insert into public.prelistings (property_id, address, contact_email, status, created_at) values (p, 'RB 70 ' || addr, 'rb-prep-owner@example.com', 'appraisal', now() - interval '2 days');
  j := public.agent_timeline_get(p)->'suggestion'; if coalesce(((j->>'to')::int = 3 and j->>'words' like 'Questions before we meet started %'), false) then out := out || 'questions before we meet, a new sign, suggests appraise again; '; else bad := bad + 1; out := out || 'QUESTIONS BEFORE WE MEET, A NEW SIGN, SUGGESTS APPRAISE AGAIN IS WRONG; '; end if;
  perform public.agent_timeline_snooze(t, j->>'sign'); if coalesce((public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb), false) then out := out || 'not yet to that one hides both; '; else bad := bad + 1; out := out || 'NOT YET TO THAT ONE HIDES BOTH IS WRONG; '; end if;
  insert into public.agreements (property_id, address, status, created_at) values (p, 'RB 70 ' || addr, 'draft', now() - interval '1 day') returning id into ag;
  j := public.agent_timeline_get(p)->'suggestion'; if coalesce(((j->>'to')::int = 3 and j->>'words' like 'Agency agreement drafted %'), false) then out := out || 'a drafted agreement suggests appraise, not preparation; '; else bad := bad + 1; out := out || 'A DRAFTED AGREEMENT SUGGESTS APPRAISE, NOT PREPARATION IS WRONG; '; end if;
  perform public.agent_timeline_move(t, 3, null, j->>'sign'); if coalesce((public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb), false) then out := out || 'at appraise neither suggests anything; '; else bad := bad + 1; out := out || 'AT APPRAISE NEITHER SUGGESTS ANYTHING IS WRONG; '; end if;
  update public.agreements set status = 'countersigned', countersigned_at = now() where id = ag;
  j := public.agent_timeline_get(p)->'suggestion'; if coalesce(((j->>'to')::int = 4 and j->>'words' like 'Agency agreement countersigned %' and (select stage from public.property_timelines where id = t) = 3), false) then out := out || 'countersigned suggests preparation, and moves nothing; '; else bad := bad + 1; out := out || 'COUNTERSIGNED SUGGESTS PREPARATION, AND MOVES NOTHING IS WRONG; '; end if;
  perform public.agent_timeline_move(t, 4, null, j->>'sign'); if coalesce((public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb), false) then out := out || 'at preparation, signed is no longer news; '; else bad := bad + 1; out := out || 'AT PREPARATION, SIGNED IS NO LONGER NEWS IS WRONG; '; end if;
  update public.properties set stage = 'live', stage_at = now() where id = p;
  j := public.agent_timeline_get(p)->'suggestion'; if coalesce(((j->>'to')::int = 5 and j->>'words' = 'On the market since ' || to_char(today, 'FMDD Mon') and j->>'sign' like 'live:%'), false) then out := out || 'marked live suggests campaign, in those words; '; else bad := bad + 1; out := out || 'MARKED LIVE SUGGESTS CAMPAIGN, IN THOSE WORDS IS WRONG; '; end if;
  update public.properties set cycle_at = now() - interval '1 hour', stage_at = now() - interval '2 hours' where id = p;
  if coalesce((not exists (select 1 from public.timeline_signs(p) where sign like 'live:%')), false) then out := out || 'live from before new owners counts for nothing; '; else bad := bad + 1; out := out || 'LIVE FROM BEFORE NEW OWNERS COUNTS FOR NOTHING IS WRONG; '; end if;
  p := pg_temp.rb_home('71'); t := pg_temp.rb_t(p);
  update public.properties set stage = 'under_offer', stage_at = now() where id = p; if coalesce(((public.agent_timeline_get(p)->'suggestion'->>'to')::int = 7), false) then out := out || 'under offer still suggests conditions; '; else bad := bad + 1; out := out || 'UNDER OFFER STILL SUGGESTS CONDITIONS IS WRONG; '; end if;
  update public.properties set stage = 'sold' where id = p; if coalesce(((public.agent_timeline_get(p)->'suggestion'->>'to')::int = 8), false) then out := out || 'sold still suggests settle; '; else bad := bad + 1; out := out || 'SOLD STILL SUGGESTS SETTLE IS WRONG; '; end if;
  update public.properties set stage = 'settled' where id = p; if coalesce(((public.agent_timeline_get(p)->'suggestion'->>'to')::int = 9), false) then out := out || 'settled still suggests re-circle; '; else bad := bad + 1; out := out || 'SETTLED STILL SUGGESTS RE-CIRCLE IS WRONG; '; end if;
  -- a home whose timeline starts now, from its records: at Appraise for a draft, Preparation once countersigned, Campaign once live
  p := pg_temp.rb_home('72'); insert into public.agreements (property_id, address, status, created_at) values (p, 'RB 72 ' || addr, 'draft', now() - interval '9 days') returning id into ag;
  delete from public.property_timelines where property_id = p; perform public.timeline_start(p, 'rb'); if coalesce(((select stage from public.property_timelines where property_id = p) = 3), false) then out := out || 'a timeline started with a draft on file starts at appraise; '; else bad := bad + 1; out := out || 'A TIMELINE STARTED WITH A DRAFT ON FILE STARTS AT APPRAISE IS WRONG; '; end if;
  update public.agreements set status = 'countersigned', countersigned_at = now() - interval '4 days' where id = ag;
  delete from public.property_timelines where property_id = p; perform public.timeline_start(p, 'rb');
  if coalesce(((select stage from public.property_timelines where property_id = p) = 4 and (select ends_on = today - 4 from public.timeline_stages where timeline_id = pg_temp.rb_t(p) and stage = 3) and (select starts_on = today - 4 and start_confirmed from public.timeline_stages where timeline_id = pg_temp.rb_t(p) and stage = 4)), false) then out := out || 'countersigned: at preparation, which starts the day appraise ends; '; else bad := bad + 1; out := out || 'COUNTERSIGNED: AT PREPARATION, WHICH STARTS THE DAY APPRAISE ENDS IS WRONG; '; end if;

  -- 4. the templates: the two 073 wrote are changed, and only their first two steps
  foreach x in array array['sale_deadline', 'auction'] loop
    select steps into j from public.timeline_templates where key = x;
    if coalesce((j->0 = '{"stage":4,"title":"Photos and media","day":-5,"from":"end"}'::jsonb and j->1 = '{"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"}'::jsonb
      and not exists (select 1 from jsonb_array_elements(j) with ordinality as z(e, o) where o > 2 and e->>'stage' not in ('5', '6'))), false) then out := out || 'the template''s photos and listing words are preparation steps, counted from its end; '; else bad := bad + 1; out := out || 'THE TEMPLATE''S PHOTOS AND LISTING WORDS ARE PREPARATION STEPS, COUNTED FROM ITS END IS WRONG; '; end if;
    if coalesce(((select stages = '{4,5,6}' and updated_by = 'migration 075' from public.timeline_templates where key = x)), false) then out := out || 'the template knows it holds preparation; '; else bad := bad + 1; out := out || 'THE TEMPLATE KNOWS IT HOLDS PREPARATION IS WRONG; '; end if;
  end loop;
  -- edited ones are left alone: the migration's own statements run again on each kind of edit change nothing
  update public.timeline_templates g set steps = z.old, stages = '{5,6}', blurb = z.b, updated_by = 'migration 073' from (values
    ('sale_deadline', (select jsonb_agg(case when e->>'stage' = '4' then e - 'from' || '{"stage":5}' else e end order by o) from public.timeline_templates q, jsonb_array_elements(q.steps) with ordinality as u(e, o) where q.key = 'sale_deadline'), 'Campaign and Negotiate: a deadline 20 days after going live'),
    ('auction', (select jsonb_agg(case when e->>'stage' = '4' then e - 'from' || '{"stage":5}' else e end order by o) from public.timeline_templates q, jsonb_array_elements(q.steps) with ordinality as u(e, o) where q.key = 'auction'), 'Campaign and Negotiate: auction at the end of the campaign')) z(k, old, b) where g.key = z.k;
  x := substring($mig$-- 075: the timeline, second pass, the database half (onboarding/TIMELINE-2-PLAN.md; Tim tapped "Build it as drawn" on 23 December 2026,
-- 11:28am). The List stage becomes Preparation, the pre-marketing period; Show the campaign; Remove several steps at once; "Offer fell
-- over". Written and tested on the local stand-in only (tests/timeline2-rollback.js); NOT applied. Needs 073.
--
-- Additive. Nothing is dropped; no policy, signed record, agreement, offer, sent appraisal or file stage (properties.stage) changes.
--   property_timelines   two new columns: removed_batch (the last batch of steps taken off, for "Put them back", and what
--                        an "Offer fell over" changed, for "It didn't fall over") and offer_fell_at (when an
--                        accepted offer fell over: what was accepted, offered or marked under offer before it no longer counts here).
--   timeline_steps       one new column: old_offer (its day belongs to an offer that fell over, so the seller never reads it), cleared by a
--                        small trigger the moment the step gets another day.
--   replaced, each from its 073 body, same arguments and grants: timeline_signs, timeline_suggestion, timeline_segment_put, timeline_json,
--                        agent_timeline_move, agent_timeline_from_schedule, vendor_timeline_read (its checks as they were; its body is now
--                        the internal timeline_seller_view, the one rule for what a seller may see).
--   new, Tim only:       agent_timeline_show, agent_timeline_steps_remove, agent_timeline_steps_restore, agent_timeline_offer_fell,
--                        agent_timeline_offer_fell_undo.
--   agent_set_stage (009) is called, never changed.
-- Stage 4 keeps its number; its name lives in the page (src/timeline-core.js). A home 073 put at stage 4 with no countersigned agreement
-- goes back to Appraise (section 6), with no property_events row, so a file that could be removed still can be.
-- Adding columns needs a moment's lock on the timeline tables: give up after 5 seconds rather than let other work queue behind it.
set local lock_timeout = '5s';

-- ── 1. Columns ─────────────────────────────────────────────────────────────────
alter table public.property_timelines
  add column offer_fell_at timestamptz,
  add column removed_batch jsonb check (removed_batch is null or jsonb_typeof(removed_batch) = 'object');
alter table public.timeline_steps add column old_offer boolean not null default false;

create function public.timeline_step_redated() returns trigger language plpgsql set search_path = public as $$
begin new.old_offer := false; return new; end $$;
create trigger timeline_steps_redated before update on public.timeline_steps for each row
  when (old.old_offer and new.on_date is distinct from old.on_date) execute function public.timeline_step_redated();

-- ── 2. What the records point to ───────────────────────────────────────────────
-- 073's, with: a drafted agreement and "Questions before we meet" point to Appraise; a countersigned agreement to Preparation (signing
-- ends the appraisal period); the file marked live in this round to Campaign; and nothing from before an offer fell over
create or replace function public.timeline_signs(p_property uuid) returns table (to_stage int, sign text, words text, at timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare p public.properties; ca timestamptz; fa timestamptz;
begin
  select * into p from public.properties where id = p_property;
  if not found then return; end if;
  ca := coalesce(p.cycle_at, '-infinity'::timestamptz);
  -- an offer that fell over: what came before it no longer points anywhere (Under offer, Sold, and the offers there were then)
  fa := coalesce((select t.offer_fell_at from public.property_timelines t where t.property_id = p_property and t.closed_at is null), '-infinity'::timestamptz);
  -- the legal stage counts only when it was reached in this round (after cycle_at): new owners start afresh, not at the old sale. Strictly
  -- after: agent_reopen_property sets cycle_at before it puts the stage back, so the starting trigger still sees the old stage then.
  if p.stage_at > ca then
    if p.stage = 'settled' then return query select 9, 'settled:' || extract(epoch from p.stage_at)::bigint, 'Settled ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
    if p.stage = 'sold' and p.stage_at > fa then return query select 8, 'sold:' || extract(epoch from p.stage_at)::bigint, 'Sold (unconditional) ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
    if p.stage = 'under_offer' and p.stage_at > fa then return query select 7, 'under_offer:' || extract(epoch from p.stage_at)::bigint, 'Under offer with conditions since ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
    if p.stage = 'live' then return query select 5, 'live:' || extract(epoch from p.stage_at)::bigint, 'On the market since ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
  end if;
  return query select 6, 'offer:' || o.id::text, 'First offer in ' || to_char(timeline_nzday(o.created_at), 'FMDD Mon'), o.created_at
    from public.property_offers o where o.property_id = p_property and not coalesce(o.suspected_spam, false) and o.created_at >= ca and o.created_at > fa order by o.created_at limit 1;
  return query select 4, 'countersigned:' || a.id::text, 'Agency agreement countersigned ' || to_char(timeline_nzday(a.countersigned_at), 'FMDD Mon'), a.countersigned_at
    from public.agreements a where a.property_id = p_property and a.countersigned_at is not null and a.status not in ('ended', 'cancelled') and a.created_at >= ca
    order by a.countersigned_at limit 1;
  return query select 3, 'agreement:' || a.id::text, 'Agency agreement drafted ' || to_char(timeline_nzday(a.created_at), 'FMDD Mon'), a.created_at
    from public.agreements a where a.property_id = p_property and a.status not in ('ended', 'cancelled') and a.created_at >= ca order by a.created_at limit 1;
  return query select 3, 'prelisting:' || l.id::text, 'Questions before we meet started ' || to_char(timeline_nzday(l.created_at), 'FMDD Mon'), l.created_at
    from public.prelistings l where l.property_id = p_property and l.status <> 'closed' and l.created_at >= ca order by l.created_at limit 1;
  return query select 3, 'first_visit:' || f.id::text, 'First visit ' || to_char(timeline_nzday(f.started_at), 'FMDD Mon'), f.started_at
    from public.first_visits f where f.property_id = p_property and f.started_at >= ca order by f.started_at limit 1;
  return query select 3, 'appraisal:' || v.id::text, 'Appraisal started ' || to_char(timeline_nzday(v.created_at), 'FMDD Mon'), v.created_at
    from public.appraisal_views v where v.property_id = p_property and v.created_at >= ca order by v.created_at limit 1;
  return query select 2, 'connected:' || l.id::text, 'Marked connected ' || to_char(timeline_nzday(l.connected_at), 'FMDD Mon'), l.connected_at
    from public.leads l where l.property_id = p_property and l.kind = 'seller' and l.connected_at is not null and l.connected_at >= ca order by l.connected_at limit 1;
end $$;

-- 073's, but of several signs for the same stage the newest speaks, so "Not yet" to one never hides a new one (a first visit and a
-- drafted agreement now both point to Appraise)
create or replace function public.timeline_suggestion(t public.property_timelines) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare s record; p public.properties; k text;
begin
  if t.closed_at is not null then return null; end if;
  select * into p from public.properties where id = t.property_id;
  if p.stage = 'withdrawn' and p.stage_at > coalesce(p.cycle_at, '-infinity'::timestamptz) then
    if t.stage between 3 and 8 then
      k := 'withdrawn:' || extract(epoch from p.stage_at)::bigint;
      if k is distinct from t.snoozed then return jsonb_build_object('to', 2, 'sign', k, 'words', 'Withdrawn ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), 'back', true, 'reason', 'withdrawn'); end if;
    end if;
    return null;
  end if;
  select * into s from public.timeline_signs(t.property_id) x order by x.to_stage desc, x.at desc, x.sign limit 1;
  if not found or s.to_stage <= t.stage or s.sign is not distinct from t.snoozed then return null; end if;
  return jsonb_build_object('to', s.to_stage, 'sign', s.sign, 'words', s.words, 'at', s.at, 'back', false);
end $$;

-- ── 3. Steps and segments, now that a segment can hold Preparation steps ───────
-- 073's; from Negotiate on, a Preparation step put in now that would land today or earlier never happened either: no date
create or replace function public.timeline_segment_put(t public.property_timelines, p_key text, p_by text) returns int language plpgsql security definer set search_path = public as $$
declare g public.timeline_templates; s jsonb; st int; n int := 0; sr public.timeline_stages; m text; fin timestamptz; d int; tm text; sd int; so date; dy date; late boolean;
begin
  select * into g from public.timeline_templates where key = p_key and kind = 'segment' and archived_at is null;
  if not found then raise exception 'That template isn''t on your list'; end if;
  if p_key = any (t.segments) then return 0; end if;
  -- the template was checked when saved; read each value through the plain-words checks all the same
  perform public.timeline_template_check('segment', jsonb_build_object('steps', g.steps, 'method', g.method));
  for s in select value from jsonb_array_elements(g.steps) loop
    st := public.timeline_int(s->'stage', 1, 9, 'Each step sits in one of the nine stages');
    sd := public.timeline_int(s->'day', -400, 400, 'A step''s day is a whole number of days, up to 400');
    select * into sr from public.timeline_stages where timeline_id = t.id and stage = st;
    dy := timeline_step_day(st, sr.starts_on, sr.ends_on, sd, s->>'from'); late := st in (4, 5) and t.stage >= 6;
    if late and dy <= timeline_today() then dy := null; end if;
    insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, hidden, segment, tpl_day, tpl_from, after_campaign, position, created_by)
      values (t.id, st, left(btrim(s->>'title'), 200), dy,
        left(coalesce(s->>'time', ''), 20), coalesce(public.timeline_bool(s->'hidden', 'Hide from seller is on or off'), false) and st between 3 and 8,
        p_key, sd, coalesce(s->>'from', 'start'), late, n, p_by);
    n := n + 1;
  end loop;
  m := g.method->>'method';
  if m is not null and not exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null) then
    select * into sr from public.timeline_stages where timeline_id = t.id and stage = 5;
    fin := null; d := coalesce(public.timeline_int(g.method->'day', -400, 400, 'The method''s day is a whole number of days, up to 400'), 0); tm := coalesce(g.method->>'time', '16:00');
    if timeline_is_ult(m) then
      if coalesce(g.method->>'from', 'end') = 'end' and sr.ends_on is not null then fin := ((sr.ends_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland';
      elsif coalesce(g.method->>'from', 'end') = 'start' and sr.starts_on is not null then fin := ((sr.starts_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland'; end if;
    end if;
    -- a new run's proposed finish is still to come and never before the run starts (after a swap at Negotiate the template's day can
    -- already be gone). From Negotiate on, Campaign's end is only the day the campaign stopped, so a finish landing today is not
    -- proposed either, whatever the hour
    so := public.timeline_run_start(t.id, sr.starts_on);
    if fin is not null and (fin <= now() or (t.stage >= 6 and timeline_nzday(fin) <= timeline_today()) or (so is not null and timeline_nzday(fin) < so)) then fin := null; end if;
    insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, segment, created_by)
      values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, m, so, fin,
        case when fin is not null then 'proposed' end, p_key, p_by);
  end if;
  update public.property_timelines set segments = segments || p_key where id = t.id;
  return n;
end $$;

create or replace function public.agent_timeline_move(p_timeline uuid, p_to int, p_reason text default null, p_sign text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; t2 public.property_timelines; me text := public.timeline_me(); fwd boolean; td date := public.timeline_today(); sug jsonb; r text := btrim(coalesce(p_reason, ''));
  c0 public.timeline_stages; c1 public.timeline_stages; e0 date; e1 date; k int; nostart boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p_to is null or p_to not between 1 and 9 then raise exception 'Choose one of the nine stages'; end if;
  if p_to = t.stage then raise exception 'It is at that stage already'; end if;
  fwd := p_to > t.stage;
  if not fwd and length(r) < 3 then raise exception 'Going back needs a reason'; end if;
  if length(r) > 300 then raise exception 'Keep the reason short (up to 300 letters)'; end if;
  if p_sign is not null and length(p_sign) > 200 then raise exception 'That sign doesn''t look right'; end if;
  -- going back: the sign that would point straight forward again from where it lands is put aside, as Not yet does, until a new one
  if not fwd then t2 := t; t2.stage := p_to; t2.snoozed := null; sug := public.timeline_suggestion(t2); end if;
  if fwd then
    select * into c0 from public.timeline_stages where timeline_id = t.id and stage = 5;
    -- the stage it left ends today and the new one starts today (Negotiate never takes a date)
    update public.timeline_stages set ends_on = greatest(td, coalesce(starts_on, td)), end_confirmed = true
      where timeline_id = t.id and stage = t.stage and stage <> 6 and (ends_on is null or not end_confirmed or ends_on > td);
    -- a stage jumped over: one that had started ends today; one that never started loses its dates, so nothing behind the stage it is at
    -- stays planned in the future
    update public.timeline_stages set ends_on = td, end_confirmed = true
      where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and starts_on <= td and (ends_on is null or ends_on > td);
    update public.timeline_stages set starts_on = null, ends_on = null, start_confirmed = false, end_confirmed = false
      where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and (starts_on is null or starts_on > td) and (starts_on is not null or ends_on is not null);
    -- the steps of one that never started lose their days with it; those of one that had started stay as they were, as in an ordinary move
    for k in select stage from public.timeline_stages where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and starts_on is null loop perform public.timeline_date_steps(t.id, k); end loop;
    select ends_on into e0 from public.timeline_stages where timeline_id = t.id and stage = p_to;
    update public.timeline_stages set starts_on = td, start_confirmed = true, ends_on = case when ends_on < td then null else ends_on end
      where timeline_id = t.id and stage = p_to and p_to <> 6 returning ends_on into e1;
    -- the stage it enters starts today, so its template steps take their days from that, and those counted from its end only when an end gone
    -- by was cleared (the stage it left keeps its steps as they were)
    if p_to <> 6 then perform public.timeline_date_steps(t.id, p_to, true, e1 is distinct from e0); end if;
    -- Campaign's dates changed on the way into it or over it: the sale method follows them as a drag would. Leaving Campaign (for
    -- Negotiate, often before the deadline) never moves the method: its finish date stays where it was set
    select * into c1 from public.timeline_stages where timeline_id = t.id and stage = 5;
    if t.stage < 5 and (c1.starts_on is distinct from c0.starts_on or c1.ends_on is distinct from c0.ends_on) then
      perform public.timeline_follow_finish(t.id, c0.ends_on, c1.ends_on, c0.starts_on, p_to);
    end if;
    -- a jump over Campaign: a template's run that never started and that Tim hasn't touched (no start, no finish he set) comes off, so the
    -- seller sees no method "running" that never ran
    if t.stage < 5 and p_to > 5 then
      delete from public.timeline_methods where timeline_id = t.id and ended_on is null and segment is not null and starts_on is null
        and finish_basis is distinct from 'specified' and finish_basis is distinct from 'agreed';
    end if;
    if p_to = 5 then
      -- the campaign runs from today: a method planned to start later starts now, and a pause still ahead ends today (Tim's move says
      -- the home is back on the market); a proposed finish date already gone by is not shown as one to come: it is worked out again from
      -- its template when Campaign has an end, or cleared
      update public.timeline_methods x set starts_on = public.timeline_run_start(t.id, td, false),
          pause_until = case when x.pause_until is null or x.pause_until <= td then x.pause_until
            when exists (select 1 from public.timeline_methods e where e.timeline_id = t.id and e.ended_on >= td) then null else td end
        where x.timeline_id = t.id and x.ended_on is null and x.starts_on > td;
      update public.timeline_methods set finish_at = null, finish_basis = null where timeline_id = t.id and ended_on is null and finish_basis = 'proposed' and finish_at < now();
      if c1.ends_on is not null then perform public.timeline_follow_finish(t.id, null, c1.ends_on); end if;
      update public.timeline_methods set finish_at = null, finish_basis = null where timeline_id = t.id and ended_on is null and finish_basis = 'proposed' and finish_at < now();
    end if;
  else
    -- a back move from Campaign or later to below it (withdrawn, back to Warm): a run that has been running since before today stops
    -- today (on its finish day if that came first), so it stays on the line as it ran, marked as changed and untied from its template; a
    -- proposed finish still to come goes. A run that only started today (a mis-tap into Campaign, undone the same day) keeps today as
    -- its start, its template and its finish ("No date yet" clears the start, below). A run planned to start later, or with no start, is
    -- left as planned
    if t.stage >= 5 and p_to < 5 then
      update public.timeline_methods set ended_on = greatest(starts_on, least(coalesce(timeline_nzday(finish_at), td), td)), ended_how = 'changed', segment = null,
          finish_at = case when finish_basis = 'proposed' and finish_at > now() then null else finish_at end,
          finish_basis = case when finish_basis = 'proposed' and finish_at > now() then null else finish_basis end
        where timeline_id = t.id and ended_on is null and starts_on < td;
    end if;
    -- the stages after it become estimates again; the one it goes back to runs on, from today if it had no start (a stage jumped over
    -- lost its dates), so the seller reads it as where the home is now and Tim's Gantt shows its bar (Negotiate never takes a date)
    update public.timeline_stages set start_confirmed = false, end_confirmed = false where timeline_id = t.id and stage > p_to;
    select starts_on is null and p_to <> 6 into nostart from public.timeline_stages where timeline_id = t.id and stage = p_to;
    update public.timeline_stages set ends_on = null, end_confirmed = false, starts_on = case when nostart then td else starts_on end,
        start_confirmed = start_confirmed or coalesce(nostart, false)
      where timeline_id = t.id and stage = p_to;
    -- back to Campaign or earlier: the campaign is to run (again), so the Preparation and Campaign steps a template put in after it
    -- stopped are ordinary steps from here, each counted from its own stage. Back onto Campaign they take their days now; back below it, when Campaign is dated or entered
    if t.stage >= 6 and p_to <= 5 then
      update public.timeline_steps x set after_campaign = false,
          on_date = case when p_to = 5 and x.done_at is null and x.tpl_day is not null and not x.edited then timeline_step_day(x.stage, s.starts_on, s.ends_on, x.tpl_day, x.tpl_from) else x.on_date end
        from public.timeline_stages s where x.timeline_id = t.id and x.after_campaign and s.timeline_id = t.id and s.stage = x.stage;
    end if;
    if nostart then perform public.timeline_date_steps(t.id, p_to); end if;
    -- back onto Campaign, dated just now: a running method with no start (a jump over Campaign cleared both) takes Campaign's, so a later
    -- withdrawal ends it as it ran
    if nostart and p_to = 5 then perform public.timeline_follow_finish(t.id, null, null, null); end if;
    -- "No date yet" (rule 12): a stage after it that only started today (a mis-tap, undone the same day) hasn't really happened, so it is a
    -- dateless grey ghost again, its template steps with it; back below Campaign, a run that only started today loses its start and keeps
    -- its template and finish. Back to Conditions or Negotiate, Conditions and Settle keep an end today or still to come, as an estimate,
    -- and the steps counted from it. At Negotiate that is Tim's record only (an offer may have fallen over): vendor_timeline_read shows the
    -- seller no such date until the home is at Conditions again. An end that is today on a stage already left is the day the move out of it
    -- put there, not a settlement day, so it goes. A stage that started before today keeps its dates, Tim's record of what ran
    -- (vendor_timeline_read shows the seller no such date). A timeline with a date is left as above
    if t.open_ended then
      for k in select stage from public.timeline_stages where timeline_id = t.id and stage > p_to and starts_on = td loop
        update public.timeline_stages set starts_on = null, ends_on = case when p_to >= 6 and k in (7, 8) and ends_on >= td and (ends_on > td or k >= t.stage) then ends_on end
          where timeline_id = t.id and stage = k returning ends_on into e1;
        perform public.timeline_date_steps(t.id, k, true, e1 is null);   -- an end kept keeps its steps
      end loop;
      if p_to < 5 then update public.timeline_methods set starts_on = null where timeline_id = t.id and ended_on is null and starts_on = td; end if;
    end if;
  end if;
  update public.property_timelines set stage = p_to, stage_at = now(),
      snoozed = case when not fwd and sug is not null and not coalesce((sug->>'back')::boolean, false) then sug->>'sign' when fwd then null else snoozed end
    where id = t.id;
  insert into public.property_events (property_id, actor, kind, detail)
    values (t.property_id, me, 'timeline_stage', jsonb_build_object('timeline', t.id, 'cycle', t.cycle, 'from', t.stage, 'to', p_to,
      'direction', case when fwd then 'forward' else 'back' end, 'reason', nullif(r, ''), 'sign', p_sign));
  return jsonb_build_object('ok', true, 'stage', p_to);
end $$;

-- everything on a timeline that a change can touch, as one value (the kept batch and the "last changed" times aside), always in UTC so that
-- two sessions write the same moment the same way. Internal
create function public.timeline_state(p_timeline uuid) returns jsonb language sql stable security definer set search_path = public set timezone = 'UTC' as $$
  select jsonb_build_object('timeline', to_jsonb(t) - '{removed_batch,updated_at}'::text[],
    'stages', (select jsonb_agg(to_jsonb(s) - 'updated_at' order by s.stage) from public.timeline_stages s where s.timeline_id = t.id),
    'steps', (select coalesce(jsonb_agg(to_jsonb(x) - 'updated_at' order by x.id), '[]'::jsonb) from public.timeline_steps x where x.timeline_id = t.id),
    'methods', (select coalesce(jsonb_agg(to_jsonb(m) order by m.position), '[]'::jsonb) from public.timeline_methods m where m.timeline_id = t.id))
  from public.property_timelines t where t.id = p_timeline $$;
-- can "Offer fell over" still be put back exactly: nothing on the timeline has changed since, and no new offer has been accepted. Internal
create function public.timeline_fell_clean(t public.property_timelines) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(t.removed_batch->'fell'->>'after' = md5(timeline_state(t.id)::text), false)
    and not exists (select 1 from public.offer_agreements g where g.property_id = t.property_id and g.accepted_at > t.offer_fell_at) $$;

-- 073's, with the last batch's size in place of the batch itself, and an accepted offer only while it hasn't fallen over
create or replace function public.timeline_json(t public.property_timelines) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'timeline', to_jsonb(t) - 'removed_batch',
    'address', p.address, 'profile_only', p.profile_only, 'property_stage', p.stage, 'today', timeline_today(),
    'stages', (select coalesce(jsonb_agg(to_jsonb(s) order by s.stage), '[]'::jsonb) from public.timeline_stages s where s.timeline_id = t.id),
    'steps', (select coalesce(jsonb_agg(to_jsonb(x) order by x.stage, x.on_date nulls last, x.position, x.created_at), '[]'::jsonb) from public.timeline_steps x where x.timeline_id = t.id),
    'methods', (select coalesce(jsonb_agg(to_jsonb(m) order by m.position), '[]'::jsonb) from public.timeline_methods m where m.timeline_id = t.id),
    'comments', (select coalesce(jsonb_agg(to_jsonb(c) order by c.at desc), '[]'::jsonb) from public.timeline_comments c where c.timeline_id = t.id),
    'suggestion', public.timeline_suggestion(t),
    'cycles', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'cycle', o.cycle, 'stage', o.stage, 'closed_at', o.closed_at, 'created_at', o.created_at) order by o.cycle), '[]'::jsonb)
      from public.property_timelines o where o.property_id = t.property_id),
    'schedule', (select jsonb_build_object('agreement_id', a.id, 'ref', a.ref, 'countersigned_at', a.countersigned_at, 'method', a.config->>'method',
        'phases', timeline_len(a.config->'schedule'->'phases'), 'events', coalesce(timeline_len(a.config->'schedule'->'events'), 0))
      from public.agreements a where a.property_id = t.property_id and a.status = 'countersigned' and timeline_in_cycle(t.property_id, a.created_at)
        and timeline_len(a.config->'schedule'->'phases') >= 3
      order by a.countersigned_at desc limit 1),
    'removed', case when coalesce(timeline_len(t.removed_batch->'steps'), 0) > 0 then jsonb_build_object('at', t.removed_batch->'at', 'why', t.removed_batch->'why', 'steps', timeline_len(t.removed_batch->'steps')) end,
    -- "It didn't fall over": what it would put back, and clean while nothing on the timeline has changed since
    'fell', case when t.removed_batch ? 'fell' then jsonb_build_object('at', t.removed_batch->'fell'->'at', 'from', t.removed_batch->'fell'->'from', 'to', t.removed_batch->'fell'->'to',
      'file', t.removed_batch->'fell'->'file', 'clean', timeline_fell_clean(t)) end,
    'accepted', (select jsonb_build_object('agreement_date', g.agreement_date, 'accepted_at', g.accepted_at, 'settlement', g.terms->'settlement')
      from public.offer_agreements g where g.property_id = t.property_id and timeline_in_cycle(t.property_id, g.accepted_at)
        and g.accepted_at > coalesce(t.offer_fell_at, '-infinity'::timestamptz) order by g.accepted_at desc limit 1))
  from public.properties p where p.id = t.property_id $$;

-- "Start from the signed schedule" (073): its entries dated before the campaign starts go to Preparation, the rest to Campaign
create or replace function public.agent_timeline_from_schedule(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; a public.agreements; ph jsonb; ev jsonb; e jsonb; ls date; cs date; ce date; d date; m text; fin timestamptz; tm text; n int := 0; me text := public.timeline_me(); mt text; l0 public.timeline_stages; l1 public.timeline_stages;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  select * into a from public.agreements where property_id = t.property_id and status = 'countersigned' and timeline_in_cycle(t.property_id, created_at)
    and timeline_len(config->'schedule'->'phases') >= 3 order by countersigned_at desc limit 1;
  if not found then raise exception 'There is no signed campaign schedule to start from'; end if;
  ph := a.config->'schedule'->'phases'; ev := coalesce(a.config->'schedule'->'events', '[]'::jsonb);
  if jsonb_typeof(ev) <> 'array' then ev := '[]'::jsonb; end if;
  begin ls := (ph->0->>'start')::date; cs := (ph->2->>'start')::date; exception when others then raise exception 'The signed schedule''s dates can''t be read'; end;
  ce := null;
  for e in select value from jsonb_array_elements(ev) loop
    begin d := (e->>'date')::date; exception when others then d := null; end;
    if d is not null and (ce is null or d > ce) then ce := d; end if;
  end loop;
  if ce is null or ce < cs then begin ce := (ph->3->>'start')::date; exception when others then ce := null; end; end if;
  if ce is not null and ce < cs then ce := cs; end if;
  select * into l0 from public.timeline_stages where timeline_id = t.id and stage = 4;
  if ls is not null and cs is not null and ls <= cs then
    update public.timeline_stages set starts_on = ls, ends_on = cs, start_confirmed = true, end_confirmed = true where timeline_id = t.id and stage = 4;
  end if;
  update public.timeline_stages set starts_on = cs, ends_on = ce, start_confirmed = true, end_confirmed = ce is not null where timeline_id = t.id and stage = 5;
  select * into l1 from public.timeline_stages where timeline_id = t.id and stage = 4;
  perform public.timeline_date_steps(t.id, 4, l1.starts_on is distinct from l0.starts_on, l1.ends_on is distinct from l0.ends_on);
  -- the template's own campaign steps make way, and the Preparation steps of a template that brought campaign steps (ticked or changed
  -- ones stay); the schedule's key dates come in once: those before the campaign starts to Preparation, the rest to Campaign
  delete from public.timeline_steps where timeline_id = t.id and segment is not null and segment <> 'signed_schedule' and done_at is null and not edited
    and (stage = 5 or (stage = 4 and exists (select 1 from public.timeline_templates g where g.key = segment and 5 = any (g.stages))));
  if not exists (select 1 from public.timeline_steps where timeline_id = t.id and segment = 'signed_schedule') then
    for e in select value from jsonb_array_elements(ev) loop
      if length(btrim(coalesce(e->>'title', ''))) between 1 and 200 then
        begin d := (e->>'date')::date; exception when others then d := null; end;
        insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, segment, edited, position, created_by)
          values (t.id, case when d < cs then 4 else 5 end, btrim(e->>'title'), d, left(coalesce(e->>'time', ''), 20), 'signed_schedule', false, n, me);
        n := n + 1;
      end if;
    end loop;
    if not ('signed_schedule' = any (t.segments)) then update public.property_timelines set segments = segments || 'signed_schedule'::text where id = t.id; end if;
  end if;
  mt := lower(coalesce(a.config->>'method', ''));
  m := case when mt ~ 'deadline' then 'deadline' when mt ~ 'auction' then 'auction' when mt ~ 'tender' then 'tender' when mt ~ 'timed' then 'timed'
    when mt ~ 'negotiat' then 'negotiation' when mt ~ '(price|asking)' then 'priced' end;
  if m is not null then
    fin := null;
    if timeline_is_ult(m) then
      e := null;
      select e2.value into e from jsonb_array_elements(ev) as e2(value) where lower(e2.value->>'title') ~ (case m when 'timed' then 'timed|ends' when 'deadline' then 'deadline' else m end) order by e2.value->>'date' desc limit 1;
      if e is not null then
        tm := coalesce(e->>'time', '');
        begin
          fin := ((e->>'date') || ' ' || case when tm ~* '^[0-9]{1,2}(:[0-9]{2})?\s*(am|pm)$' then
              lpad(((substring(tm from '^([0-9]{1,2})')::int % 12) + case when tm ~* 'pm' then 12 else 0 end)::text, 2, '0') || ':' || coalesce(substring(tm from ':([0-9]{2})'), '00')
            else '16:00' end)::timestamp at time zone 'Pacific/Auckland';
        exception when others then fin := null; end;
      end if;
    end if;
    -- a template's own run makes way (ended as it ran, if it has run); the schedule's own run, from an earlier start, is updated below
    if exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null and segment is not null and segment <> 'signed_schedule') then
      perform public.timeline_run_off(t.id, null);
    end if;
    if exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null) then
      update public.timeline_methods set method = m, finish_at = fin, finish_basis = case when fin is not null then 'agreed' end, starts_on = public.timeline_run_start(t.id, cs, false) where timeline_id = t.id and ended_on is null;
    else
      insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, segment, created_by)
        values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, m, public.timeline_run_start(t.id, cs), fin, case when fin is not null then 'agreed' end, 'signed_schedule', me);
    end if;
  end if;
  -- a template with none of its steps left here (and no method running from it) is no longer on this home, so the Templates list can
  -- offer it again
  update public.property_timelines x set segments = coalesce((select array_agg(k order by o) from unnest(x.segments) with ordinality as u(k, o)
      where k = 'signed_schedule' or exists (select 1 from public.timeline_steps s where s.timeline_id = x.id and s.segment = u.k)
        or exists (select 1 from public.timeline_methods m where m.timeline_id = x.id and m.segment = u.k and m.ended_on is null)), '{}')
    where x.id = t.id;
  return jsonb_build_object('ok', true, 'steps', n, 'agreement', a.ref);
end $$;

-- ── 4. What a seller may see: one rule, two doors ──────────────────────────────
-- Appraise to Settle only: no Capture, Warm or Re-circle, no notes, nothing Tim hid, no comments and no suggestion, no date on Negotiate,
-- and Conditions and Settlement dates only while an offer that hasn't fallen over is accepted and the home is at Conditions or later.
-- 073's body, moved here word for word but for the two lines about an offer that fell over. Internal: whoever calls it checks who asks
create function public.timeline_seller_view(t public.property_timelines) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare acc boolean; p public.properties;
begin
  select * into p from public.properties where id = t.property_id;
  acc := t.stage >= 7 and exists (select 1 from public.offer_agreements g where g.property_id = t.property_id and timeline_in_cycle(t.property_id, g.accepted_at)
    and g.accepted_at > coalesce(t.offer_fell_at, '-infinity'::timestamptz));
  return jsonb_build_object('property_id', t.property_id, 'address', p.address, 'today', timeline_today(), 'offer_accepted', acc,
    'stage', greatest(least(t.stage, 8), 3), 'at_stage', case when t.stage between 3 and 8 then t.stage end,
    'stages', (select coalesce(jsonb_agg(jsonb_build_object('stage', s.stage,
        'starts_on', case when g.ghost or l0.late or (s.stage in (7, 8) and not acc) then null else s.starts_on end,
        'ends_on', case when g.ghost or (s.stage in (7, 8) and not acc) then null else s.ends_on end,
        'start_confirmed', s.start_confirmed, 'end_confirmed', s.end_confirmed,
        'happened', s.stage <= t.stage, 'by_offer', s.stage in (7, 8) and not acc,
        'steps', (select coalesce(jsonb_agg(jsonb_build_object('title', x.title,
              'on_date', case when x.stage = 6 or (x.stage in (7, 8) and not acc) or g.ghost or lx.gone then null else x.on_date end,
              'at_time', case when x.stage = 6 or (x.stage in (7, 8) and not acc) or g.ghost or lx.gone or x.on_date is null then '' else x.at_time end, 'done', x.done_at is not null)
            order by x.on_date nulls last, x.position, x.created_at), '[]'::jsonb)
          from public.timeline_steps x cross join lateral (select (l0.late and x.done_at is null and coalesce(x.on_date < timeline_today(), false)) or (x.old_offer and x.stage in (7, 8)) as gone) lx
          where x.timeline_id = t.id and x.stage = s.stage and not x.hidden)) order by s.stage), '[]'::jsonb)
      from public.timeline_stages s
        cross join lateral (select coalesce(t.open_ended and acc and s.stage > t.stage and s.stage in (7, 8)
          and s.starts_on < timeline_today() and not s.start_confirmed and s.ends_on >= timeline_today(), false) as late) l0
        cross join lateral (select not l0.late and s.stage > t.stage and ((s.starts_on is null and s.ends_on is null)
          or (t.open_ended and coalesce(s.starts_on, s.ends_on) < timeline_today() and not case when s.starts_on is not null then s.start_confirmed else s.end_confirmed end)) as ghost) g
      where s.timeline_id = t.id and s.stage between 3 and 8 and not s.hidden),
    'methods', (select coalesce(jsonb_agg(jsonb_build_object('method', m.method, 'starts_on', m.starts_on,
        'finish_at', case when timeline_is_ult(m.method) then m.finish_at end, 'ended_on', m.ended_on, 'pause_until', m.pause_until) order by m.position), '[]'::jsonb)
      from public.timeline_methods m where m.timeline_id = t.id and not exists (select 1 from public.timeline_stages h where h.timeline_id = t.id and h.stage = 5 and h.hidden)));
end $$;

create or replace function public.vendor_timeline_read(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if p_property is null or not public.timeline_party(p_property) then raise exception 'Not found'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null;
  if not found then raise exception 'Not found'; end if;
  return public.timeline_seller_view(t);
end $$;

-- Show the campaign: the same answer, for Tim to go through with the sellers in the room (null: no timeline)
create function public.agent_timeline_show(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null;
  if not found then return null; end if;
  return public.timeline_seller_view(t);
end $$;

-- ── 5. Remove several steps, put them back, and "Offer fell over" ──────────────
-- take these steps off and keep them, exactly as they were, as the timeline's last batch. All or nothing. Internal: the callers check who
-- asks and hold the timeline. p_segments: the segments that came off with them
create function public.timeline_steps_off(p_timeline uuid, p_ids uuid[], p_why text, p_segments text[] default '{}') returns int language plpgsql security definer set search_path = public as $$
declare want int; n int; kept jsonb;
begin
  if array_position(p_ids, null) is not null then raise exception 'One of those steps isn''t on this timeline, so nothing was removed'; end if;
  select count(distinct i) into want from unnest(p_ids) i;
  if want = 0 then raise exception 'Choose the steps to remove'; end if;
  select count(*), jsonb_agg(to_jsonb(x) order by x.stage, x.on_date nulls last, x.position, x.created_at, x.id) into n, kept
    from public.timeline_steps x where x.timeline_id = p_timeline and x.id = any (p_ids);
  if n <> want then raise exception 'One of those steps isn''t on this timeline, so nothing was removed'; end if;
  delete from public.timeline_steps where timeline_id = p_timeline and id = any (p_ids);
  update public.property_timelines set removed_batch = jsonb_build_object('at', now(), 'by', public.timeline_me(), 'why', p_why, 'steps', kept, 'segments', to_jsonb(p_segments))
    where id = p_timeline;
  return n;
end $$;

-- several steps at once: ticked, changed and Tim's own too
create function public.agent_timeline_steps_remove(p_timeline uuid, p_ids uuid[]) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  return jsonb_build_object('ok', true, 'removed', public.timeline_steps_off(t.id, coalesce(p_ids, '{}'), 'removed'));
end $$;

-- "Put them back": the last batch, every step as it was. A segment that came off with them goes back on the list, unless it is there
-- again. When an offer has fallen over since they came off (or took them off), the days of its Conditions and Settle steps are that
-- offer's: Tim has them back as they were, the seller never reads them
create function public.agent_timeline_steps_restore(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; b jsonb; n int; gone boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  b := t.removed_batch;
  if b is null or coalesce(public.timeline_len(b->'steps'), 0) = 0 then raise exception 'There are no removed steps to put back'; end if;
  gone := b->>'why' = 'offer_fell' or coalesce((b->>'at')::timestamptz < t.offer_fell_at, false);
  insert into public.timeline_steps select (jsonb_populate_record(null::public.timeline_steps,
      e || case when gone and e->'stage' in ('7'::jsonb, '8'::jsonb) and e->'on_date' <> 'null'::jsonb then '{"old_offer": true}'::jsonb else '{}'::jsonb end)).*
    from jsonb_array_elements(b->'steps') e
    -- after Remove several, an untouched template step that has come back meanwhile (the template taken off and put on again) isn't put
    -- back twice; a fallen offer's steps go back exactly as they were, beside the next offer's
    where b->>'why' = 'offer_fell' or e->>'done_at' is not null or coalesce((e->>'edited')::boolean, false) or not exists (select 1 from public.timeline_steps s where s.timeline_id = t.id and s.segment is not null and s.segment = e->>'segment'
      and to_jsonb(s.stage) = e->'stage' and s.title = e->>'title' and to_jsonb(s)->'tpl_day' is not distinct from e->'tpl_day' and to_jsonb(s)->'tpl_from' is not distinct from e->'tpl_from');
  get diagnostics n = row_count;
  update public.property_timelines x set removed_batch = null,
      segments = x.segments || coalesce((select array_agg(k order by o) from jsonb_array_elements_text(b->'segments') with ordinality as u(k, o) where not (k = any (x.segments))), '{}')
    where x.id = t.id;
  return jsonb_build_object('ok', true, 'restored', n);
end $$;

-- "Offer fell over", at Conditions or Settle, all in one go (any refusal leaves everything as it was): the home goes back to Campaign or
-- Negotiate (agent_timeline_move, with its event and the reason); the steps in p_remove come off and are kept for "Put them back"; the
-- Conditions and Settle dates are cleared, and the days of the steps Tim keeps there (a ticked one keeps its day on his list, but the
-- seller never reads it); the segments that hold only Conditions and Settle steps come off the list, so a template can go on afresh. The
-- accepted offer's own record is not touched: offer_fell_at says it no longer counts here. p_file_live: the file, when it is marked Under
-- offer, also goes back to On the market through agent_set_stage (009), which changes the stage and writes the file's and the agreement's
-- history, and nothing else: no email, no change to the agreement. Tim's own words stay on the timeline's move. A batch taken off earlier by
-- "Remove several" is not this offer's: with no steps chosen it stays the one "Put them back" gives. What was there before is kept beside
-- the batch ('fell'), for agent_timeline_offer_fell_undo.
create function public.agent_timeline_offer_fell(p_timeline uuid, p_to int, p_remove uuid[] default '{}', p_words text default null, p_file_live boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; ps text; w text := btrim(coalesce(p_words, '')); ids uuid[] := coalesce(p_remove, '{}'); segs text[]; n int := 0; kept int; fil jsonb; was jsonb; batch jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  -- the timeline first, then its file: the order a move takes them in (its event row needs the file), so the two never wait on each other
  t := public.timeline_take(p_timeline);
  select p.stage into ps from public.properties p where p.id = t.property_id for update;
  if t.stage not in (7, 8) then raise exception 'An offer can only fall over once the home is at Conditions or Settle'; end if;
  if p_to is null or p_to not in (5, 6) then raise exception 'Choose Campaign or Negotiate'; end if;
  if length(w) > 200 then raise exception 'Keep the words short (up to 200 letters)'; end if;
  if exists (select 1 from unnest(ids) i where not exists (select 1 from public.timeline_steps s where s.timeline_id = t.id and s.id = i and s.stage in (7, 8))) then
    raise exception 'One of those steps isn''t a Conditions or Settle step on this timeline, so nothing was changed'; end if;
  was := public.timeline_state(t.id); batch := t.removed_batch - 'fell'; if batch = '{}'::jsonb then batch := null; end if;
  -- first, so nothing that pointed to this offer is suggested again
  update public.property_timelines set offer_fell_at = now() where id = t.id;
  if coalesce(p_file_live, false) and ps <> 'live' then
    if ps <> 'under_offer' then raise exception 'The file isn''t marked Under offer, so it can''t go back to On the market here. Nothing was changed'; end if;
    begin fil := public.agent_set_stage(t.property_id, 'live', 'Offer fell over', true);
    exception when others then raise exception 'The file couldn''t go back to On the market, so nothing was changed. %', sqlerrm; end;
    fil := jsonb_build_object('from', fil->'from', 'to', fil->'to');
  end if;
  select coalesce(array_agg(k order by o), '{}') into segs from unnest(t.segments) with ordinality as u(k, o)
    where k in ('conditions', 'settlement') or exists (select 1 from public.timeline_templates g where g.key = k and cardinality(g.stages) > 0 and g.stages <@ '{7,8}'::smallint[]);
  -- the steps before the move, so they are kept as they were (going back can take the day off a step)
  if cardinality(ids) > 0 then n := public.timeline_steps_off(t.id, ids, 'offer_fell', segs); end if;
  perform public.agent_timeline_move(t.id, p_to, 'Offer fell over' || case when w <> '' then ': ' || w else '' end, null);
  update public.property_timelines x set segments = coalesce((select array_agg(k order by o) from unnest(x.segments) with ordinality as u(k, o) where not (k = any (segs))), '{}')
    where x.id = t.id;
  update public.timeline_stages set starts_on = null, ends_on = null, start_confirmed = false, end_confirmed = false where timeline_id = t.id and stage in (7, 8);
  update public.timeline_steps set on_date = case when done_at is null then null else on_date end, old_offer = done_at is not null and on_date is not null
    where timeline_id = t.id and stage in (7, 8);
  get diagnostics kept = row_count;
  update public.property_timelines x set removed_batch = coalesce(x.removed_batch - 'fell', '{}'::jsonb) || jsonb_build_object('fell', jsonb_build_object('at', now(), 'by', public.timeline_me(),
      'from', t.stage, 'to', p_to, 'file', fil, 'before', was, 'batch', batch, 'after', md5(public.timeline_state(t.id)::text)))
    where x.id = t.id;
  return jsonb_build_object('ok', true, 'stage', p_to, 'removed', n, 'kept', kept, 'file', fil);
end $$;

-- "It didn't fall over: put it all back": a mistaken tap undone exactly. The stage and when it got there, the target, the stage dates, every
-- step with its day, the segments, the runs of the sale method, "Not yet", offer_fell_at and any batch kept before it are as they were. Only
-- while nothing on the timeline has changed since (and no new offer has been accepted): otherwise refused, all or nothing, and "Put them
-- back" still gives the steps. The move is written as an event like any other. The file's own stage is not touched: the page says to check it
create function public.agent_timeline_offer_fell_undo(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; o public.property_timelines; f jsonb; b jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  f := t.removed_batch->'fell'; b := f->'before';
  if b is null then raise exception 'There is no "Offer fell over" to undo here'; end if;
  if not public.timeline_fell_clean(t) then raise exception 'The timeline has changed since, so it can''t all be put back as it was. Nothing was changed. You can still put the steps back, and move the stage yourself'; end if;
  delete from public.timeline_steps where timeline_id = t.id;
  delete from public.timeline_methods where timeline_id = t.id;
  delete from public.timeline_stages where timeline_id = t.id;
  insert into public.timeline_stages select (jsonb_populate_record(null::public.timeline_stages, e || jsonb_build_object('updated_at', now()))).* from jsonb_array_elements(b->'stages') e;
  insert into public.timeline_methods select (jsonb_populate_record(null::public.timeline_methods, e)).* from jsonb_array_elements(b->'methods') e;
  insert into public.timeline_steps select (jsonb_populate_record(null::public.timeline_steps, e || jsonb_build_object('updated_at', now()))).* from jsonb_array_elements(b->'steps') e;
  o := jsonb_populate_record(null::public.property_timelines, b->'timeline');
  update public.property_timelines set stage = o.stage, stage_at = o.stage_at, target_kind = o.target_kind, target_date = o.target_date, open_ended = o.open_ended, template_key = o.template_key,
      segments = o.segments, snoozed = o.snoozed, offer_fell_at = o.offer_fell_at, removed_batch = nullif(f->'batch', 'null'::jsonb) where id = t.id;
  if public.timeline_state(t.id) is distinct from b then raise exception 'It couldn''t all be put back as it was, so nothing was changed'; end if;
  insert into public.property_events (property_id, actor, kind, detail)
    values (t.property_id, public.timeline_me(), 'timeline_stage', jsonb_build_object('timeline', t.id, 'cycle', t.cycle, 'from', t.stage, 'to', o.stage, 'direction', 'forward',
      'reason', 'The offer didn''t fall over: put back as it was', 'sign', null));
  return jsonb_build_object('ok', true, 'stage', o.stage, 'file', f->'file');
end $$;

-- ── 6. Homes 073 put at stage 4 that are still being appraised ─────────────────
-- 073 read a drafted agreement or a started questionnaire as List. With no countersigned agreement in this round, and no move by Tim (a
-- timeline_stage event), the home goes back to Appraise: Appraise open again, Preparation not started. Only a date the start itself wrote
-- (the day of that first sign) is taken off; any date Tim has set or planned stays. No event is written
do $fix$
declare t public.property_timelines; ca timestamptz; s3 public.timeline_stages; s4 public.timeline_stages; w date; st3 date; en3 date; st4 date; td date := public.timeline_today();
begin
  for t in select x.* from public.property_timelines x where x.closed_at is null and x.stage = 4
      and not exists (select 1 from public.property_events e where e.property_id = x.property_id and e.kind = 'timeline_stage' and e.detail->>'timeline' = x.id::text)
      and not exists (select 1 from public.agreements a where a.property_id = x.property_id and a.countersigned_at is not null and a.status not in ('ended', 'cancelled')
        and public.timeline_in_cycle(x.property_id, a.created_at))
    order by x.created_at, x.id for update of x loop
    select coalesce(cycle_at, '-infinity'::timestamptz) into ca from public.properties where id = t.property_id;
    select * into s3 from public.timeline_stages where timeline_id = t.id and stage = 3;
    select * into s4 from public.timeline_stages where timeline_id = t.id and stage = 4;
    -- the day the start wrote: the stage row as it was made (never touched since), or worked out again as 073 did
    if s4.updated_at = t.created_at and s4.starts_on is not null then w := s4.starts_on;
    else
      select public.timeline_nzday(min(z.at)) into w from (
        select a.created_at as at from public.agreements a where a.property_id = t.property_id and a.status not in ('ended', 'cancelled') and a.created_at >= ca
        union all select l.created_at from public.prelistings l where l.property_id = t.property_id and l.status <> 'closed' and l.created_at >= ca) z;
      w := greatest(w, (select max(starts_on) from public.timeline_stages where timeline_id = t.id and stage < 4));
    end if;
    st4 := case when s4.start_confirmed and s4.starts_on = w then null else s4.starts_on end;
    en3 := case when s3.end_confirmed and s3.ends_on = w then null else s3.ends_on end;
    st3 := coalesce(s3.starts_on, least(coalesce(w, td), en3));
    update public.timeline_stages set starts_on = st3, start_confirmed = start_confirmed or s3.starts_on is null, ends_on = en3, end_confirmed = end_confirmed and en3 is not null
      where timeline_id = t.id and stage = 3;
    -- a start Tim set that has gone by is his plan, not something that has happened
    update public.timeline_stages set starts_on = st4, start_confirmed = coalesce(start_confirmed and st4 > td, false) where timeline_id = t.id and stage = 4;
    update public.property_timelines set stage = 3, stage_at = now() where id = t.id;
    perform public.timeline_date_steps(t.id, 3, st3 is distinct from s3.starts_on, en3 is distinct from s3.ends_on);
    perform public.timeline_date_steps(t.id, 4, st4 is distinct from s4.starts_on, false);
  end loop;
end $fix$;

-- ── 7. Tim's starting templates ────────────────────────────────────────────────
-- Photos and the listing words are Preparation steps now, counted back from its end (the day the campaign starts: the same days as
-- before). Only a template still exactly as 073 wrote it changes; one Tim has edited is left alone, and so are the steps on every home
update public.timeline_templates set stages = '{4,5,6}', blurb = 'Preparation to Negotiate: a deadline 20 days after going live', updated_at = now(), updated_by = 'migration 075', steps =
 '[{"stage":4,"title":"Photos and media","day":-5,"from":"end"},
   {"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"},
   {"stage":5,"title":"Goes live online","day":0},
   {"stage":5,"title":"First open home","day":3,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":5},
   {"stage":5,"title":"Second open home","day":10,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":12},
   {"stage":5,"title":"Every buyer who came through followed up for an offer","day":-3,"from":"end"},
   {"stage":5,"title":"Deadline closes","day":0,"from":"end","time":"4pm"},
   {"stage":6,"title":"All offers presented: you decide to accept, decline or counter"}]'
  where key = 'sale_deadline' and kind = 'segment' and name = 'Sale by deadline' and blurb = 'Campaign and Negotiate: a deadline 20 days after going live' and stages = '{5,6}' and parts = '{}' and lengths = '{"5":20}'
    and method = '{"method":"deadline","from":"end","day":0,"time":"16:00"}' and steps =
 '[{"stage":5,"title":"Photos and media","day":-5},
   {"stage":5,"title":"Your listing words and proofs, approved by you","day":-2},
   {"stage":5,"title":"Goes live online","day":0},
   {"stage":5,"title":"First open home","day":3,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":5},
   {"stage":5,"title":"Second open home","day":10,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":12},
   {"stage":5,"title":"Every buyer who came through followed up for an offer","day":-3,"from":"end"},
   {"stage":5,"title":"Deadline closes","day":0,"from":"end","time":"4pm"},
   {"stage":6,"title":"All offers presented: you decide to accept, decline or counter"}]';
update public.timeline_templates set stages = '{4,5,6}', blurb = 'Preparation to Negotiate: auction at the end of the campaign', updated_at = now(), updated_by = 'migration 075', steps =
 '[{"stage":4,"title":"Photos and media","day":-5,"from":"end"},
   {"stage":4,"title":"Your listing words and proofs, approved by you","day":-2,"from":"end"},
   {"stage":5,"title":"Goes live online","day":0},
   {"stage":5,"title":"First open home","day":3,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":5},
   {"stage":5,"title":"Second open home","day":10,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":12},
   {"stage":5,"title":"Pre-auction offers explained to you","day":-14,"from":"end"},
   {"stage":5,"title":"Final open home","day":-4,"from":"end","time":"11am"},
   {"stage":5,"title":"Auction day","day":0,"from":"end","time":"11am"},
   {"stage":6,"title":"Bids and offers presented: you decide"}]'
  where key = 'auction' and kind = 'segment' and name = 'Auction campaign' and blurb = 'Campaign and Negotiate: auction at the end of the campaign' and stages = '{5,6}' and parts = '{}' and lengths = '{"5":28}'
    and method = '{"method":"auction","from":"end","day":0,"time":"11:00"}' and steps =
 '[{"stage":5,"title":"Photos and media","day":-5},
   {"stage":5,"title":"Your listing words and proofs, approved by you","day":-2},
   {"stage":5,"title":"Goes live online","day":0},
   {"stage":5,"title":"First open home","day":3,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":5},
   {"stage":5,"title":"Second open home","day":10,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":12},
   {"stage":5,"title":"Pre-auction offers explained to you","day":-14,"from":"end"},
   {"stage":5,"title":"Final open home","day":-4,"from":"end","time":"11am"},
   {"stage":5,"title":"Auction day","day":0,"from":"end","time":"11am"},
   {"stage":6,"title":"Bids and offers presented: you decide"}]';

-- ── 8. Grants ──────────────────────────────────────────────────────────────────
-- the replaced functions keep theirs
do $$ declare f text; begin
  foreach f in array array['timeline_step_redated()', 'timeline_seller_view(public.property_timelines)', 'timeline_steps_off(uuid,uuid[],text,text[])', 'timeline_state(uuid)',
      'timeline_fell_clean(public.property_timelines)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['agent_timeline_show(uuid)', 'agent_timeline_steps_remove(uuid,uuid[])', 'agent_timeline_steps_restore(uuid)', 'agent_timeline_offer_fell(uuid,integer,uuid[],text,boolean)', 'agent_timeline_offer_fell_undo(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;$mig$ from '(update public\.timeline_templates set stages.*)-- ── 8\. Grants');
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
      if i < 6 then if coalesce((j = j2), false) then out := out || 'a template tim has edited is left alone; '; else bad := bad + 1; out := out || 'A TEMPLATE TIM HAS EDITED IS LEFT ALONE IS WRONG; '; end if; else if coalesce(((select count(*) from public.timeline_templates where 4 = any (stages) and updated_by = 'migration 075') = 2), false) then out := out || 'and an untouched one is changed; '; else bad := bad + 1; out := out || 'AND AN UNTOUCHED ONE IS CHANGED IS WRONG; '; end if; end if;
      raise exception 'rb undo' using errcode = 'RB001';
    exception when sqlstate 'RB001' then null; end;
  end loop;
  execute x;   -- as the migration leaves them, for what follows

  -- 5. a segment with Preparation steps: apply, dates, off, clear, whole-home
  p := pg_temp.rb_home('73'); t := pg_temp.rb_t(p); perform public.agent_timeline_move(t, 3, null, null);
  j := public.agent_timeline_segment(t, 'sale_deadline', true);
  if coalesce(((j->>'steps')::int = 10 and (select count(*) from public.timeline_steps where timeline_id = t and stage = 4 and segment = 'sale_deadline' and on_date is null) = 2), false) then out := out || 'applied with no dates: ten steps, two in preparation, undated; '; else bad := bad + 1; out := out || 'APPLIED WITH NO DATES: TEN STEPS, TWO IN PREPARATION, UNDATED IS WRONG; '; end if;
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 4, 'starts_on', today + 10, 'ends_on', today + 31), jsonb_build_object('stage', 5, 'starts_on', today + 31, 'ends_on', today + 51)));
  if coalesce(((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today + 26 and (select on_date from public.timeline_steps where timeline_id = t and title like 'Your listing words%') = today + 29), false) then out := out || 'the same days as before: five and two days before the campaign starts; '; else bad := bad + 1; out := out || 'THE SAME DAYS AS BEFORE: FIVE AND TWO DAYS BEFORE THE CAMPAIGN STARTS IS WRONG; '; end if;
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 4, 'ends_on', today + 34)));
  if coalesce(((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today + 29 and (select on_date from public.timeline_steps where timeline_id = t and title = 'Goes live online') = today + 31), false) then out := out || 'stretching preparation takes its steps, and leaves campaign''s; '; else bad := bad + 1; out := out || 'STRETCHING PREPARATION TAKES ITS STEPS, AND LEAVES CAMPAIGN''S IS WRONG; '; end if;
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 4, 'ends_on', today + 31)));
  j := public.agent_timeline_show(p); if coalesce(((select count(*) from jsonb_array_elements(pg_temp.rb_v(j, 4)->'steps')) = 2 and pg_temp.rb_v(j, 4)->'steps'->0->>'on_date' = (today + 26)::text), false) then out := out || 'the sellers see both under preparation, dated, from appraise on; '; else bad := bad + 1; out := out || 'THE SELLERS SEE BOTH UNDER PREPARATION, DATED, FROM APPRAISE ON IS WRONG; '; end if;
  select id into s1 from public.timeline_steps where timeline_id = t and title = 'Photos and media'; perform public.agent_timeline_step(t, jsonb_build_object('action', 'tick', 'id', s1, 'done', true));
  j := public.agent_timeline_segment(t, 'sale_deadline', false);
  if coalesce(((j->>'steps')::int = 9 and (select array_agg(id) from public.timeline_steps where timeline_id = t) = array[s1] and (select segments from public.property_timelines where id = t) = '{}' and not exists (select 1 from public.timeline_methods where timeline_id = t)), false) then out := out || 'the segment off takes its preparation steps too, but not the ticked one; '; else bad := bad + 1; out := out || 'THE SEGMENT OFF TAKES ITS PREPARATION STEPS TOO, BUT NOT THE TICKED ONE IS WRONG; '; end if;
  perform public.agent_timeline_step(t, jsonb_build_object('action', 'remove', 'id', s1));
  perform public.agent_timeline_segment(t, 'auction', true); if coalesce(((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today + 26), false) then out := out || 'applied with dates there: dated at once; '; else bad := bad + 1; out := out || 'APPLIED WITH DATES THERE: DATED AT ONCE IS WRONG; '; end if;
  j := public.agent_timeline_clear_steps(t); if coalesce(((j->>'steps')::int = 11 and not exists (select 1 from public.timeline_steps where timeline_id = t)), false) then out := out || 'clear all steps takes the preparation ones; '; else bad := bad + 1; out := out || 'CLEAR ALL STEPS TAKES THE PREPARATION ONES IS WRONG; '; end if;
  perform public.agent_timeline_whole(t, 'residential'); perform public.agent_timeline_whole(t, 'section');
  if coalesce((not exists (select 1 from public.timeline_steps where timeline_id = t and stage in (4, 5)) and (select not ('sale_deadline' = any (segments)) from public.property_timelines where id = t)), false) then out := out || 'another whole-home template takes the campaign''s preparation steps off with it; '; else bad := bad + 1; out := out || 'ANOTHER WHOLE-HOME TEMPLATE TAKES THE CAMPAIGN''S PREPARATION STEPS OFF WITH IT IS WRONG; '; end if;
  perform public.agent_timeline_whole(t, 'residential');
  -- into Preparation, and on to Campaign: the steps counted from its end stay where they were
  perform public.agent_timeline_move(t, 4, null, null); if coalesce(((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today + 26), false) then out := out || 'into preparation: its planned steps keep their days; '; else bad := bad + 1; out := out || 'INTO PREPARATION: ITS PLANNED STEPS KEEP THEIR DAYS IS WRONG; '; end if;
  perform public.agent_timeline_move(t, 5, null, null); if coalesce(((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today + 26 and (select ends_on = today and end_confirmed from public.timeline_stages where timeline_id = t and stage = 4)), false) then out := out || 'into campaign: preparation ends today, its steps stay as they were; '; else bad := bad + 1; out := out || 'INTO CAMPAIGN: PREPARATION ENDS TODAY, ITS STEPS STAY AS THEY WERE IS WRONG; '; end if;
  -- a template put in at Negotiate: no Preparation or Campaign step pretends to have happened; back to Campaign they take their days, each from its own stage
  p := pg_temp.rb_home('74'); t := pg_temp.rb_t(p);
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 4, 'starts_on', today - 30, 'ends_on', today - 20), jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 2)));
  perform public.agent_timeline_move(t, 6, null, null); perform public.agent_timeline_segment(t, 'sale_deadline', true);
  if coalesce(((select count(*) filter (where stage = 4 and on_date is null and after_campaign) = 2 and count(*) filter (where stage = 5 and on_date is not null) = 0 from public.timeline_steps where timeline_id = t)), false) then out := out || 'put in at negotiate: preparation and campaign steps have no day; '; else bad := bad + 1; out := out || 'PUT IN AT NEGOTIATE: PREPARATION AND CAMPAIGN STEPS HAVE NO DAY IS WRONG; '; end if;
  perform public.agent_timeline_move(t, 5, 'Rb back on the market', null);
  if coalesce(((select on_date from public.timeline_steps where timeline_id = t and title = 'Photos and media') = today - 25 and (select on_date from public.timeline_steps where timeline_id = t and title = 'Goes live online') = today - 20 and not exists (select 1 from public.timeline_steps where timeline_id = t and after_campaign)), false) then out := out || 'back to campaign: each takes its day from its own stage; '; else bad := bad + 1; out := out || 'BACK TO CAMPAIGN: EACH TAKES ITS DAY FROM ITS OWN STAGE IS WRONG; '; end if;

  -- 6. start from the signed schedule: before the campaign to Preparation, the rest to Campaign
  p := pg_temp.rb_home('75'); t := pg_temp.rb_t(p);
  insert into public.agreements (property_id, address, status, created_at, countersigned_at, config) values (p, 'RB 75 ' || addr, 'countersigned', now() - interval '2 days', now() - interval '1 day',
    '{"method":"Deadline sale","schedule":{"phases":[{"title":"Pre-listing period","start":"2027-01-11"},{"title":"Pre-marketing period","start":"2027-01-12"},{"title":"Marketing period","start":"2027-01-20"},{"title":"Offer phase","start":"2027-02-09"}],"events":[{"date":"2027-01-14","time":"10:00am","title":"Photography"},{"date":"2027-01-19","title":"Proofs approved"},{"date":"2027-01-20","title":"Listing goes live online"},{"date":"2027-01-23","time":"11:00am","title":"First open home"},{"date":"2027-02-09","time":"4:00pm","title":"Deadline closes"},{"title":"Weekly report"}]}}') returning id into ag;
  select md5(to_jsonb(a)::text) into x from public.agreements a where a.id = ag;
  insert into public.timeline_templates (key, kind, name, stages, steps) values ('rb_prep', 'segment', 'Rb prep list', '{4}', '[{"stage":4,"title":"Rb tidy the garden","day":1}]');
  perform public.agent_timeline_whole(t, 'residential'); perform public.agent_timeline_segment(t, 'rb_prep', true);
  j := public.agent_timeline_from_schedule(t);
  if coalesce(((select string_agg(title || ':' || stage, ',' order by position) from public.timeline_steps where timeline_id = t and segment = 'signed_schedule') = 'Photography:4,Proofs approved:4,Listing goes live online:5,First open home:5,Deadline closes:5,Weekly report:5' and (j->>'steps')::int = 6), false) then out := out || 'its entries before the campaign start are preparation''s; that day, later or undated are campaign''s; '; else bad := bad + 1; out := out || 'ITS ENTRIES BEFORE THE CAMPAIGN START ARE PREPARATION''S; THAT DAY, LATER OR UNDATED ARE CAMPAIGN''S IS WRONG; '; end if;
  if coalesce(((select starts_on = '2027-01-11' and ends_on = '2027-01-20' from public.timeline_stages where timeline_id = t and stage = 4) and (select starts_on = '2027-01-20' and ends_on = '2027-02-09' from public.timeline_stages where timeline_id = t and stage = 5)), false) then out := out || 'the two stages meet where the campaign starts; '; else bad := bad + 1; out := out || 'THE TWO STAGES MEET WHERE THE CAMPAIGN STARTS IS WRONG; '; end if;
  if coalesce(((select string_agg(title, ',') from public.timeline_steps where timeline_id = t and stage in (4, 5) and segment <> 'signed_schedule') = 'Rb tidy the garden'), false) then out := out || 'the template''s campaign and preparation steps made way; a preparation list of its own stays; '; else bad := bad + 1; out := out || 'THE TEMPLATE''S CAMPAIGN AND PREPARATION STEPS MADE WAY; A PREPARATION LIST OF ITS OWN STAYS IS WRONG; '; end if;
  if coalesce(((select not ('sale_deadline' = any (segments)) or exists (select 1 from public.timeline_steps where timeline_id = t and segment = 'sale_deadline') from public.property_timelines where id = t)), false) then out := out || 'a segment with no steps left comes off the list; '; else bad := bad + 1; out := out || 'A SEGMENT WITH NO STEPS LEFT COMES OFF THE LIST IS WRONG; '; end if;
  perform public.agent_timeline_from_schedule(t); if coalesce(((select count(*) from public.timeline_steps where timeline_id = t and segment = 'signed_schedule') = 6), false) then out := out || 'starting again doesn''t copy twice; '; else bad := bad + 1; out := out || 'STARTING AGAIN DOESN''T COPY TWICE IS WRONG; '; end if;
  if coalesce(((select md5(to_jsonb(a)::text) from public.agreements a where a.id = ag) = x), false) then out := out || 'the signed agreement is unchanged; '; else bad := bad + 1; out := out || 'THE SIGNED AGREEMENT IS UNCHANGED IS WRONG; '; end if;
  j := public.agent_timeline_segment(t, 'signed_schedule', false); if coalesce(((j->>'steps')::int = 6 and not exists (select 1 from public.timeline_steps where timeline_id = t and segment = 'signed_schedule')), false) then out := out || 'the schedule off takes both parts; '; else bad := bad + 1; out := out || 'THE SCHEDULE OFF TAKES BOTH PARTS IS WRONG; '; end if;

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
  begin perform public.agent_timeline_steps_restore(t); bad := bad + 1; out := out || 'PUTTING BACK WHEN NOTHING WAS REMOVED WAS ALLOWED; '; exception when others then if position('no removed steps to put back' in sqlerrm) > 0 then out := out || 'putting back when nothing was removed: refused; '; else bad := bad + 1; out := out || 'PUTTING BACK WHEN NOTHING WAS REMOVED FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_steps_remove(t, array[s1, s5]); bad := bad + 1; out := out || 'A STEP OF ANOTHER HOME AMONG THEM WAS ALLOWED; '; exception when others then if position('nothing was removed' in sqlerrm) > 0 then out := out || 'a step of another home among them: refused; '; else bad := bad + 1; out := out || 'A STEP OF ANOTHER HOME AMONG THEM FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_steps_remove(t, array[s1, gen_random_uuid()]); bad := bad + 1; out := out || 'A STEP THAT ISN''T THERE AMONG THEM WAS ALLOWED; '; exception when others then if position('nothing was removed' in sqlerrm) > 0 then out := out || 'a step that isn''t there among them: refused; '; else bad := bad + 1; out := out || 'A STEP THAT ISN''T THERE AMONG THEM FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_steps_remove(t, array[s1, null]); bad := bad + 1; out := out || 'AN EMPTY ID AMONG THEM WAS ALLOWED; '; exception when others then if position('nothing was removed' in sqlerrm) > 0 then out := out || 'an empty id among them: refused; '; else bad := bad + 1; out := out || 'AN EMPTY ID AMONG THEM FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_steps_remove(t, '{}'); bad := bad + 1; out := out || 'NONE CHOSEN WAS ALLOWED; '; exception when others then if position('Choose the steps' in sqlerrm) > 0 then out := out || 'none chosen: refused; '; else bad := bad + 1; out := out || 'NONE CHOSEN FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_steps_remove(t, null); bad := bad + 1; out := out || 'NONE SENT WAS ALLOWED; '; exception when others then if position('Choose the steps' in sqlerrm) > 0 then out := out || 'none sent: refused; '; else bad := bad + 1; out := out || 'NONE SENT FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_steps_remove(gen_random_uuid(), array[s1]); bad := bad + 1; out := out || 'A TIMELINE THAT ISN''T THERE WAS ALLOWED; '; exception when others then if position('isn''t here' in sqlerrm) > 0 then out := out || 'a timeline that isn''t there: refused; '; else bad := bad + 1; out := out || 'A TIMELINE THAT ISN''T THERE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  if coalesce((pg_temp.rb_steps(t) = snap and (select removed_batch is null from public.property_timelines where id = t)), false) then out := out || 'every refusal left every step; '; else bad := bad + 1; out := out || 'EVERY REFUSAL LEFT EVERY STEP IS WRONG; '; end if;
  j := public.agent_timeline_steps_remove(t, array[s1, s2, s3, s4, s4]);
  if coalesce(((j->>'removed')::int = 4 and (select count(*) from public.timeline_steps where timeline_id = t) = n - 4 and exists (select 1 from public.timeline_steps where id = s5)), false) then out := out || 'four at once: tim''s own, a ticked, a changed and a template''s; '; else bad := bad + 1; out := out || 'FOUR AT ONCE: TIM''S OWN, A TICKED, A CHANGED AND A TEMPLATE''S IS WRONG; '; end if;
  j := public.agent_timeline_get(p); if coalesce(((j->'removed'->>'steps')::int = 4 and j->'removed'->>'why' = 'removed' and not (j->'timeline' ? 'removed_batch') and position('Rb own' in j::text) = 0), false) then out := out || 'tim''s page is told how many can go back, not what they held; '; else bad := bad + 1; out := out || 'TIM''S PAGE IS TOLD HOW MANY CAN GO BACK, NOT WHAT THEY HELD IS WRONG; '; end if;
  perform set_config('request.jwt.claims', owner_c, true); if coalesce((position('Rb own' in public.vendor_timeline_read(p)::text) = 0 and position('removed' in public.vendor_timeline_read(p)::text) = 0), false) then out := out || 'the seller is told nothing of it; '; else bad := bad + 1; out := out || 'THE SELLER IS TOLD NOTHING OF IT IS WRONG; '; end if; perform set_config('request.jwt.claims', agent, true);
  begin perform public.agent_timeline_steps_restore(t2); bad := bad + 1; out := out || 'ANOTHER HOME PUTTING THEM BACK WAS ALLOWED; '; exception when others then if position('no removed steps' in sqlerrm) > 0 then out := out || 'another home putting them back: refused; '; else bad := bad + 1; out := out || 'ANOTHER HOME PUTTING THEM BACK FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  j := public.agent_timeline_steps_restore(t); if coalesce(((j->>'restored')::int = 4 and pg_temp.rb_steps(t) = snap), false) then out := out || 'put back: every step exactly as it was, ids, ticks, days and all; '; else bad := bad + 1; out := out || 'PUT BACK: EVERY STEP EXACTLY AS IT WAS, IDS, TICKS, DAYS AND ALL IS WRONG; '; end if;
  begin perform public.agent_timeline_steps_restore(t); bad := bad + 1; out := out || 'PUTTING THEM BACK TWICE WAS ALLOWED; '; exception when others then if position('no removed steps' in sqlerrm) > 0 then out := out || 'putting them back twice: refused; '; else bad := bad + 1; out := out || 'PUTTING THEM BACK TWICE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform public.agent_timeline_steps_remove(t, array[s1]); perform public.agent_timeline_steps_remove(t, array[s2]); perform public.agent_timeline_steps_restore(t);
  if coalesce((exists (select 1 from public.timeline_steps where id = s2) and not exists (select 1 from public.timeline_steps where id = s1)), false) then out := out || 'only the last batch goes back; '; else bad := bad + 1; out := out || 'ONLY THE LAST BATCH GOES BACK IS WRONG; '; end if;
  if coalesce(((select count(*) from public.property_events where property_id = p and kind <> 'timeline_stage') = 0), false) then out := out || 'removing steps writes no event; '; else bad := bad + 1; out := out || 'REMOVING STEPS WRITES NO EVENT IS WRONG; '; end if;
  -- a template taken off and put on again meanwhile: its untouched steps aren't put back twice, a ticked one still goes back
  perform public.agent_timeline_steps_remove(t, array[s2, s4]); perform public.agent_timeline_segment(t, 'sale_deadline', false); perform public.agent_timeline_segment(t, 'sale_deadline', true);
  j := public.agent_timeline_steps_restore(t);
  if coalesce(((j->>'restored')::int = 1 and (select count(*) from public.timeline_steps where timeline_id = t and title = 'Photos and media') = 1 and exists (select 1 from public.timeline_steps where id = s2 and done_at is not null)), false) then out := out || 'no step put back twice after its template came back; '; else bad := bad + 1; out := out || 'NO STEP PUT BACK TWICE AFTER ITS TEMPLATE CAME BACK IS WRONG; '; end if;
  -- an old round of owners is kept as it was
  perform public.agent_timeline_steps_remove(t, array[s2]);
  update public.properties set stage = 'settled' where id = p; perform public.agent_reopen_property(p, true);
  begin perform public.agent_timeline_steps_remove(t, array[s3]); bad := bad + 1; out := out || 'REMOVING FROM AN OLD ROUND WAS ALLOWED; '; exception when others then if position('earlier round of owners' in sqlerrm) > 0 then out := out || 'removing from an old round: refused; '; else bad := bad + 1; out := out || 'REMOVING FROM AN OLD ROUND FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_steps_restore(t); bad := bad + 1; out := out || 'PUTTING BACK ON AN OLD ROUND WAS ALLOWED; '; exception when others then if position('earlier round of owners' in sqlerrm) > 0 then out := out || 'putting back on an old round: refused; '; else bad := bad + 1; out := out || 'PUTTING BACK ON AN OLD ROUND FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_offer_fell(t, 5); bad := bad + 1; out := out || 'AN OFFER FALLING OVER ON AN OLD ROUND WAS ALLOWED; '; exception when others then if position('earlier round of owners' in sqlerrm) > 0 then out := out || 'an offer falling over on an old round: refused; '; else bad := bad + 1; out := out || 'AN OFFER FALLING OVER ON AN OLD ROUND FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;

  -- 8. "Offer fell over": at Conditions, back to Campaign, the file put back on the market
  p := pg_temp.rb_home('78'); t := pg_temp.rb_t(p);
  insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (p, 'RB 78 ' || addr, 'countersigned', now() - interval '40 days', now() - interval '38 days') returning id into ag;
  perform public.agent_timeline_whole(t, 'residential');
  begin perform public.agent_timeline_offer_fell(t, 5); bad := bad + 1; out := out || 'AN OFFER FALLING OVER BEFORE CONDITIONS WAS ALLOWED; '; exception when others then if position('once the home is at Conditions or Settle' in sqlerrm) > 0 then out := out || 'an offer falling over before conditions: refused; '; else bad := bad + 1; out := out || 'AN OFFER FALLING OVER BEFORE CONDITIONS FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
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
  if coalesce(((j->>'offer_accepted')::boolean and pg_temp.rb_v(j, 8)->>'ends_on' = (today + 40)::text and position((today + 39)::text in j::text) > 0), false) then out := out || 'before: the seller reads the accepted offer''s dates; '; else bad := bad + 1; out := out || 'BEFORE: THE SELLER READS THE ACCEPTED OFFER''S DATES IS WRONG; '; end if; perform set_config('request.jwt.claims', agent, true);
  if coalesce((public.agent_timeline_get(p)->'accepted'->>'settlement' = (today + 40)::text), false) then out := out || 'before: tim''s page has the accepted offer; '; else bad := bad + 1; out := out || 'BEFORE: TIM''S PAGE HAS THE ACCEPTED OFFER IS WRONG; '; end if;
  -- keeps his own step, the ticked one and the building inspection; the rest of Conditions and Settle go
  select array_agg(id) into ids from public.timeline_steps where timeline_id = t and stage in (7, 8) and id not in (s2, s3, s4); snap := pg_temp.rb_steps(t); n := cardinality(ids);
  select jsonb_agg(to_jsonb(q) order by q.stage) into j2 from public.timeline_stages q where q.timeline_id = t and q.stage in (7, 8);
  select id into s5 from public.timeline_steps where timeline_id = t and stage = 5 limit 1;
  begin perform public.agent_timeline_offer_fell(t, 4, ids); bad := bad + 1; out := out || 'FALLING BACK TO PREPARATION WAS ALLOWED; '; exception when others then if position('Choose Campaign or Negotiate' in sqlerrm) > 0 then out := out || 'falling back to preparation: refused; '; else bad := bad + 1; out := out || 'FALLING BACK TO PREPARATION FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_offer_fell(t, null, ids); bad := bad + 1; out := out || 'FALLING BACK TO NOWHERE WAS ALLOWED; '; exception when others then if position('Choose Campaign or Negotiate' in sqlerrm) > 0 then out := out || 'falling back to nowhere: refused; '; else bad := bad + 1; out := out || 'FALLING BACK TO NOWHERE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_offer_fell(t, 7, ids); bad := bad + 1; out := out || 'STAYING AT CONDITIONS WAS ALLOWED; '; exception when others then if position('Choose Campaign or Negotiate' in sqlerrm) > 0 then out := out || 'staying at conditions: refused; '; else bad := bad + 1; out := out || 'STAYING AT CONDITIONS FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_offer_fell(t, 5, ids || s5); bad := bad + 1; out := out || 'A CAMPAIGN STEP AMONG THEM WAS ALLOWED; '; exception when others then if position('nothing was changed' in sqlerrm) > 0 then out := out || 'a campaign step among them: refused; '; else bad := bad + 1; out := out || 'A CAMPAIGN STEP AMONG THEM FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_offer_fell(t, 5, ids || gen_random_uuid()); bad := bad + 1; out := out || 'A STEP THAT ISN''T THERE AMONG THEM WAS ALLOWED; '; exception when others then if position('nothing was changed' in sqlerrm) > 0 then out := out || 'a step that isn''t there among them: refused; '; else bad := bad + 1; out := out || 'A STEP THAT ISN''T THERE AMONG THEM FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_timeline_offer_fell(t, 5, ids, repeat('x', 201)); bad := bad + 1; out := out || 'TOO MANY WORDS WAS ALLOWED; '; exception when others then if position('up to 200 letters' in sqlerrm) > 0 then out := out || 'too many words: refused; '; else bad := bad + 1; out := out || 'TOO MANY WORDS FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  -- the file can't go back (no countersigned agreement in force): all refused, in words that say so
  begin
    update public.agreements set status = 'ended' where id = ag; update public.properties set stage = 'under_offer' where id = p;
    begin perform public.agent_timeline_offer_fell(t, 5, ids, null, true); bad := bad + 1; out := out || 'A FILE THAT CAN''T GO BACK TO ON THE MARKET WAS ALLOWED; '; exception when others then if position('so nothing was changed. There is no agreement in force' in sqlerrm) > 0 then out := out || 'a file that can''t go back to on the market: refused; '; else bad := bad + 1; out := out || 'A FILE THAT CAN''T GO BACK TO ON THE MARKET FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  if coalesce((pg_temp.rb_steps(t) = snap and (select stage = 7 and offer_fell_at is null and removed_batch is null from public.property_timelines where id = t) and (select stage from public.properties where id = p) = 'under_offer'), false) then out := out || 'every refusal left the home, its steps and its file as they were; '; else bad := bad + 1; out := out || 'EVERY REFUSAL LEFT THE HOME, ITS STEPS AND ITS FILE AS THEY WERE IS WRONG; '; end if;
  n2 := (select count(*) from public.agreement_events where agreement_id = ag); k := (select count(*) from public.email_log); pev_before := (select count(*) from public.property_events where property_id = p);
  select md5(to_jsonb(q)::text) into x from public.offer_agreements q where q.offer_id = o1; select md5(to_jsonb(q)::text) into y from public.agreements q where q.id = ag; select md5(to_jsonb(q)::text) into g1 from public.property_offers q where q.id = o1;
  j := public.agent_timeline_offer_fell(t, 5, ids, '  finance declined  ', true);
  if coalesce(((j->>'stage')::int = 5 and (j->>'removed')::int = n and (j->>'kept')::int = 3 and j->'file' = '{"from":"under_offer","to":"live"}'::jsonb), false) then out := out || 'fell over: the answer says what was done; '; else bad := bad + 1; out := out || 'FELL OVER: THE ANSWER SAYS WHAT WAS DONE IS WRONG; '; end if;
  if coalesce(((select stage = 5 and offer_fell_at = now() and target_kind = 'settled' from public.property_timelines where id = t) and (select starts_on = today - 25 and ends_on is null and start_confirmed is not null from public.timeline_stages where timeline_id = t and stage = 5)), false) then out := out || 'the home is at campaign, which runs on; their target date stays; '; else bad := bad + 1; out := out || 'THE HOME IS AT CAMPAIGN, WHICH RUNS ON; THEIR TARGET DATE STAYS IS WRONG; '; end if;
  if coalesce(((select count(*) from public.property_events where property_id = p and kind = 'timeline_stage' and detail->>'direction' = 'back' and detail->>'reason' = 'Offer fell over: finance declined' and (detail->>'from')::int = 7 and (detail->>'to')::int = 5) = 1), false) then out := out || 'the move back is written with its reason and his words; '; else bad := bad + 1; out := out || 'THE MOVE BACK IS WRITTEN WITH ITS REASON AND HIS WORDS IS WRONG; '; end if;
  if coalesce(((select count(*) from public.property_events where property_id = p) = pev_before + 2 and (select detail->>'reason' = 'Offer fell over' and kind = 'stage_back' from public.property_events where property_id = p and kind <> 'timeline_stage' order by id desc limit 1)), false) then out := out || 'the file''s move is written once, without his words; '; else bad := bad + 1; out := out || 'THE FILE''S MOVE IS WRITTEN ONCE, WITHOUT HIS WORDS IS WRONG; '; end if;
  if coalesce(((select stage from public.properties where id = p) = 'live' and (select count(*) from public.agreement_events where agreement_id = ag) = n2 + 1 and (select count(*) from public.email_log) = k), false) then out := out || 'the file is on the market, one line in the agreement''s history, and no email; '; else bad := bad + 1; out := out || 'THE FILE IS ON THE MARKET, ONE LINE IN THE AGREEMENT''S HISTORY, AND NO EMAIL IS WRONG; '; end if;
  if coalesce(((select md5(to_jsonb(q)::text) from public.offer_agreements q where q.offer_id = o1) = x and (select md5(to_jsonb(q)::text) from public.agreements q where q.id = ag) = y and (select md5(to_jsonb(q)::text) from public.property_offers q where q.id = o1) = g1), false) then out := out || 'the accepted offer and the agency agreement are not touched; '; else bad := bad + 1; out := out || 'THE ACCEPTED OFFER AND THE AGENCY AGREEMENT ARE NOT TOUCHED IS WRONG; '; end if;
  if coalesce(((select bool_and(starts_on is null and ends_on is null and not start_confirmed and not end_confirmed) and count(*) = 2 from public.timeline_stages where timeline_id = t and stage in (7, 8))), false) then out := out || 'the conditions and settle dates are cleared; '; else bad := bad + 1; out := out || 'THE CONDITIONS AND SETTLE DATES ARE CLEARED IS WRONG; '; end if;
  if coalesce(((select segments from public.property_timelines where id = t) = '{nurture,sale_deadline}'), false) then out := out || 'the two segments are off; '; else bad := bad + 1; out := out || 'THE TWO SEGMENTS ARE OFF IS WRONG; '; end if;
  if coalesce(((select array_agg(id order by id) from public.timeline_steps where timeline_id = t and stage in (7, 8)) = (select array_agg(q order by q) from unnest(array[s2, s3, s4]) q)), false) then out := out || 'only the steps he kept are left there; '; else bad := bad + 1; out := out || 'ONLY THE STEPS HE KEPT ARE LEFT THERE IS WRONG; '; end if;
  if coalesce(((select bool_and(on_date is null and not old_offer) from public.timeline_steps where id in (s2, s4)) and (select on_date = today - 5 and old_offer and done_at is not null from public.timeline_steps where id = s3)), false) then out := out || 'the kept ones lose that offer''s day; the ticked one keeps its own on his list; '; else bad := bad + 1; out := out || 'THE KEPT ONES LOSE THAT OFFER''S DAY; THE TICKED ONE KEEPS ITS OWN ON HIS LIST IS WRONG; '; end if;
  j := public.agent_timeline_get(p);
  if coalesce((j->'accepted' = 'null'::jsonb and j->'suggestion' = 'null'::jsonb and (j->'removed'->>'steps')::int = n and j->'removed'->>'why' = 'offer_fell' and not (j::text like '%' || (today + 40)::text || '%')), false) then out := out || 'tim''s page: no accepted offer, nothing suggested, the steps kept for putting back; '; else bad := bad + 1; out := out || 'TIM''S PAGE: NO ACCEPTED OFFER, NOTHING SUGGESTED, THE STEPS KEPT FOR PUTTING BACK IS WRONG; '; end if;
  perform set_config('request.jwt.claims', owner_c, true); j := public.vendor_timeline_read(p); perform set_config('request.jwt.claims', agent, true);
  if coalesce((not (j->>'offer_accepted')::boolean and (j->>'at_stage')::int = 5 and pg_temp.rb_v(j, 7)->>'by_offer' = 'true' and pg_temp.rb_v(j, 7)->>'starts_on' is null and pg_temp.rb_v(j, 8)->>'ends_on' is null
    and not exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') st where s->>'stage' in ('7', '8') and st->>'on_date' is not null)), false) then out := out || 'the seller, at campaign: both to be set by the offer, no day; '; else bad := bad + 1; out := out || 'THE SELLER, AT CAMPAIGN: BOTH TO BE SET BY THE OFFER, NO DAY IS WRONG; '; end if;
  if coalesce((j = public.agent_timeline_show(p) and position('fell' in j::text) = 0 and position('finance' in j::text) = 0), false) then out := out || 'and is not told that it fell over; '; else bad := bad + 1; out := out || 'AND IS NOT TOLD THAT IT FELL OVER IS WRONG; '; end if;
  -- back to Conditions with no second offer: the first one still doesn't count
  perform public.agent_timeline_move(t, 7, null, null); perform public.agent_timeline_stage_set(t, 8, jsonb_build_object('ends_on', today + 60)); j := public.agent_timeline_show(p);
  if coalesce((not (j->>'offer_accepted')::boolean and pg_temp.rb_v(j, 8)->>'ends_on' is null and pg_temp.rb_v(j, 7)->'steps'->0->>'on_date' is null), false) then out := out || 'at conditions again with no second offer: still to be set by the offer; '; else bad := bad + 1; out := out || 'AT CONDITIONS AGAIN WITH NO SECOND OFFER: STILL TO BE SET BY THE OFFER IS WRONG; '; end if;
  -- a second offer: its own dates, for Tim and the seller; a new offer is news again
  perform public.agent_timeline_stage_set(t, 8, '{"ends_on":null}'); perform public.agent_timeline_move(t, 5, 'Rb mis-tap', null);
  o2 := pg_temp.rb_offer(p, now() + interval '1 minute', (today + 70)::text);
  j := public.agent_timeline_get(p); if coalesce(((j->'suggestion'->>'to')::int = 6 and j->'suggestion'->>'sign' = 'offer:' || o2), false) then out := out || 'the second offer is news; the first one never is again; '; else bad := bad + 1; out := out || 'THE SECOND OFFER IS NEWS; THE FIRST ONE NEVER IS AGAIN IS WRONG; '; end if;
  if coalesce((j->'accepted'->>'settlement' = (today + 70)::text), false) then out := out || 'tim''s page has the second offer''s settlement date; '; else bad := bad + 1; out := out || 'TIM''S PAGE HAS THE SECOND OFFER''S SETTLEMENT DATE IS WRONG; '; end if;
  j := public.agent_timeline_segment(t, 'conditions', true); if coalesce(((j->>'steps')::int = 4), false) then out := out || 'a template goes on afresh; '; else bad := bad + 1; out := out || 'A TEMPLATE GOES ON AFRESH IS WRONG; '; end if; perform public.agent_timeline_segment(t, 'settlement', true);
  perform public.agent_timeline_move(t, 7, null, null); j := public.agent_timeline_show(p);
  if coalesce(((j->>'offer_accepted')::boolean and pg_temp.rb_v(j, 8)->>'ends_on' is null and not exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') st where s->>'stage' in ('7', '8') and st->>'on_date' in ((today - 5)::text, (today + 3)::text, (today + 9)::text, (today + 39)::text, (today + 40)::text))), false) then out := out || 'at conditions with the second offer: none of the first one''s dates; '; else bad := bad + 1; out := out || 'AT CONDITIONS WITH THE SECOND OFFER: NONE OF THE FIRST ONE''S DATES IS WRONG; '; end if;
  perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 7, 'starts_on', today, 'ends_on', today + 14), jsonb_build_object('stage', 8, 'starts_on', today + 14, 'ends_on', today + 70)));
  perform set_config('request.jwt.claims', owner_c, true); j := public.vendor_timeline_read(p); perform set_config('request.jwt.claims', agent, true);
  if coalesce((pg_temp.rb_v(j, 7)->>'ends_on' = (today + 14)::text and pg_temp.rb_v(j, 8)->>'ends_on' = (today + 70)::text and exists (select 1 from jsonb_array_elements(pg_temp.rb_v(j, 8)->'steps') st where st->>'on_date' = (today + 70)::text)), false) then out := out || 'the seller reads the second offer''s dates; '; else bad := bad + 1; out := out || 'THE SELLER READS THE SECOND OFFER''S DATES IS WRONG; '; end if;
  if coalesce(((select on_date from public.timeline_steps where id = s4) = today + 5), false) then out := out || 'a kept template step takes its day from the new dates; '; else bad := bad + 1; out := out || 'A KEPT TEMPLATE STEP TAKES ITS DAY FROM THE NEW DATES IS WRONG; '; end if;
  if coalesce((not exists (select 1 from jsonb_array_elements(pg_temp.rb_v(j, 7)->'steps') st where st->>'title' = 'Agreement sent to both lawyers' and (st->>'done')::boolean and st->>'on_date' is not null)), false) then out := out || 'the ticked one from the first offer shows the seller no day; '; else bad := bad + 1; out := out || 'THE TICKED ONE FROM THE FIRST OFFER SHOWS THE SELLER NO DAY IS WRONG; '; end if;
  perform public.agent_timeline_step(t, jsonb_build_object('action', 'edit', 'id', s3, 'on_date', today + 1)); if coalesce(((select not old_offer from public.timeline_steps where id = s3) and position((today + 1)::text in public.agent_timeline_show(p)::text) > 0), false) then out := out || 'given another day, it shows again; '; else bad := bad + 1; out := out || 'GIVEN ANOTHER DAY, IT SHOWS AGAIN IS WRONG; '; end if;
  -- put them back even now: as they were for Tim, their old days never read by the seller
  j := public.agent_timeline_steps_restore(t);
  if coalesce(((j->>'restored')::int = n and (select jsonb_agg(z order by z->>'id') from (select e - 'old_offer' z from jsonb_array_elements(pg_temp.rb_steps(t)) e where (e->>'id')::uuid = any (ids)) q) = (select jsonb_agg(z order by z->>'id') from (select e - 'old_offer' z from jsonb_array_elements(snap) e where (e->>'id')::uuid = any (ids)) q)), false) then out := out || 'the fallen offer''s steps go back exactly as they were; '; else bad := bad + 1; out := out || 'THE FALLEN OFFER''S STEPS GO BACK EXACTLY AS THEY WERE IS WRONG; '; end if;
  j := public.agent_timeline_show(p);
  if coalesce(((select on_date from public.timeline_steps where id = s1) = today + 39 and position((today + 39)::text in j::text) = 0 and position((today + 40)::text in j::text) = 0 and position('Rb own settle' in j::text) > 0), false) then out := out || 'and the second offer still never shows the first one''s dates; '; else bad := bad + 1; out := out || 'AND THE SECOND OFFER STILL NEVER SHOWS THE FIRST ONE''S DATES IS WRONG; '; end if;

  -- 9. at Settle, back to Negotiate, nothing removed, the file left as it is; put back gives the segments back too
  p := pg_temp.rb_home('79'); t := pg_temp.rb_t(p); perform public.agent_timeline_whole(t, 'residential');
  perform pg_temp.rb_offer(p, now() - interval '9 days', (today + 20)::text);
  insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (p, 'RB 79 ' || addr, 'countersigned', now() - interval '40 days', now() - interval '38 days') returning id into ag;
  update public.properties set stage = 'under_offer', stage_at = now() - interval '9 days' where id = p;
  perform public.agent_timeline_move(t, 8, null, null); perform public.agent_timeline_dates(t, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today, 'ends_on', today + 20)), '{"kind":"none","open_ended":true}');
  begin
    select array_agg(id) into ids from public.timeline_steps where timeline_id = t and stage in (7, 8); snap := pg_temp.rb_steps(t);
    perform public.agent_timeline_offer_fell(t, 5, ids); perform public.agent_timeline_steps_restore(t);
    if coalesce(((select segments @> '{conditions,settlement}' from public.property_timelines where id = t) and (select jsonb_agg(e - 'old_offer' order by e->>'id') from jsonb_array_elements(pg_temp.rb_steps(t)) e where e->>'stage' in ('7', '8')) = (select jsonb_agg(e - 'old_offer' order by e->>'id') from jsonb_array_elements(snap) e where e->>'stage' in ('7', '8'))), false) then out := out || 'all of them put back, with their segments on the list; '; else bad := bad + 1; out := out || 'ALL OF THEM PUT BACK, WITH THEIR SEGMENTS ON THE LIST IS WRONG; '; end if;
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  -- a mistaken tap, undone exactly: with steps taken off, with none, and with an earlier batch of Tim's own kept through it
  begin perform public.agent_timeline_offer_fell_undo(t); bad := bad + 1; out := out || 'UNDOING ONE THAT NEVER WAS WAS ALLOWED; '; exception when others then if position('no "Offer fell over" to undo' in sqlerrm) > 0 then out := out || 'undoing one that never was: refused; '; else bad := bad + 1; out := out || 'UNDOING ONE THAT NEVER WAS FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  s2 := (public.agent_timeline_step(t, jsonb_build_object('action', 'add', 'stage', 5, 'title', 'Rb own earlier', 'on_date', today - 2))->>'id')::uuid; perform public.agent_timeline_steps_remove(t, array[s2]);
  update public.property_timelines set removed_batch = removed_batch || jsonb_build_object('at', now() - interval '1 minute'), stage_at = now() - interval '3 days', snoozed = 'rb-sign' where id = t;
  select removed_batch into j2 from public.property_timelines where id = t;
  select array_agg(id) into ids from public.timeline_steps where timeline_id = t and stage in (7, 8);
  for i in 1..6 loop
    -- to Campaign or Negotiate; all of the steps, some, none; the third pair with a home that has moved its file too
    snap := public.timeline_state(t); perform set_config('request.jwt.claims', owner_c, true); x := public.vendor_timeline_read(p)::text; perform set_config('request.jwt.claims', agent, true); n := (select count(*) from public.property_events where property_id = p and kind = 'timeline_stage');
    j := public.agent_timeline_offer_fell(t, case when i % 2 = 0 then 5 else 6 end, case when i <= 2 then ids when i <= 4 then ids[1:3] else null end, 'rb mis-tap');
    j := public.agent_timeline_get(p);
    if coalesce(((j->'fell'->>'clean')::boolean and (j->'fell'->>'from')::int = 8 and public.timeline_state(t) <> snap and (i <= 4 or (j->'removed'->>'why' = 'removed' and (j->'removed'->>'steps')::int = 1))
      and (i <= 4 or (select removed_batch - 'fell' = j2 from public.property_timelines where id = t))), false) then out := out || 'fell over, and can be undone; with no steps chosen the earlier batch is not touched; '; else bad := bad + 1; out := out || 'FELL OVER, AND CAN BE UNDONE; WITH NO STEPS CHOSEN THE EARLIER BATCH IS NOT TOUCHED IS WRONG; '; end if;
    j := public.agent_timeline_offer_fell_undo(t);
    perform set_config('request.jwt.claims', owner_c, true); y := public.vendor_timeline_read(p)::text; perform set_config('request.jwt.claims', agent, true);
    if coalesce(((j->>'stage')::int = 8 and public.timeline_state(t) = snap and x = y and (select removed_batch = j2 and offer_fell_at is null from public.property_timelines where id = t)), false) then out := out || 'undone: stage, dates, steps, segments, methods and the earlier batch exactly as they were, and the seller reads the same; '; else bad := bad + 1; out := out || 'UNDONE: STAGE, DATES, STEPS, SEGMENTS, METHODS AND THE EARLIER BATCH EXACTLY AS THEY WERE, AND THE SELLER READS THE SAME IS WRONG; '; end if;
    if coalesce(((select count(*) from public.property_events where property_id = p and kind = 'timeline_stage') = n + 2 and (select (detail->>'to')::int = 8 and detail->>'direction' = 'forward' and detail->>'reason' like 'The offer didn''t fall over%' from public.property_events where property_id = p and kind = 'timeline_stage' order by id desc limit 1)), false) then out := out || 'and written as a move of its own; '; else bad := bad + 1; out := out || 'AND WRITTEN AS A MOVE OF ITS OWN IS WRONG; '; end if;
    begin perform public.agent_timeline_offer_fell_undo(t); bad := bad + 1; out := out || 'UNDOING IT TWICE WAS ALLOWED; '; exception when others then if position('no "Offer fell over" to undo' in sqlerrm) > 0 then out := out || 'undoing it twice: refused; '; else bad := bad + 1; out := out || 'UNDOING IT TWICE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  end loop;
  begin
    perform public.agent_timeline_offer_fell(t, 5, ids); perform set_config('timezone', 'Pacific/Auckland', true); if coalesce((public.timeline_fell_clean((select q from public.property_timelines q where q.id = t))), false) then out := out || 'the check reads the same in any time zone; '; else bad := bad + 1; out := out || 'THE CHECK READS THE SAME IN ANY TIME ZONE IS WRONG; '; end if;
    perform public.agent_timeline_step(t, jsonb_build_object('action', 'tick', 'id', (select id from public.timeline_steps where timeline_id = t and stage = 5 limit 1), 'done', true)); snap := public.timeline_state(t);
    begin perform public.agent_timeline_offer_fell_undo(t); bad := bad + 1; out := out || 'UNDOING IT AFTER A STEP WAS TICKED WAS ALLOWED; '; exception when others then if position('has changed since' in sqlerrm) > 0 then out := out || 'undoing it after a step was ticked: refused; '; else bad := bad + 1; out := out || 'UNDOING IT AFTER A STEP WAS TICKED FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
    if coalesce((public.timeline_state(t) = snap and not (public.agent_timeline_get(p)->'fell'->>'clean')::boolean and (public.agent_timeline_steps_restore(t)->>'restored')::int = cardinality(ids)), false) then out := out || 'a refusal changes nothing, and the steps can still be put back; '; else bad := bad + 1; out := out || 'A REFUSAL CHANGES NOTHING, AND THE STEPS CAN STILL BE PUT BACK IS WRONG; '; end if;
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  begin
    perform public.agent_timeline_offer_fell(t, 5, ids); perform pg_temp.rb_offer(p, now() + interval '1 minute', (today + 90)::text);
    begin perform public.agent_timeline_offer_fell_undo(t); bad := bad + 1; out := out || 'UNDOING IT ONCE A NEW OFFER IS ACCEPTED WAS ALLOWED; '; exception when others then if position('has changed since' in sqlerrm) > 0 then out := out || 'undoing it once a new offer is accepted: refused; '; else bad := bad + 1; out := out || 'UNDOING IT ONCE A NEW OFFER IS ACCEPTED FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  update public.property_timelines set removed_batch = null, snoozed = null where id = t; perform public.agent_timeline_offer_fell(t, 6, null); if coalesce((public.agent_timeline_get(p)->'removed' = 'null'::jsonb), false) then out := out || 'with nothing removed there is nothing to put back; '; else bad := bad + 1; out := out || 'WITH NOTHING REMOVED THERE IS NOTHING TO PUT BACK IS WRONG; '; end if;
  begin perform public.agent_timeline_steps_restore(t); bad := bad + 1; out := out || 'PUTTING BACK STEPS WHEN NONE CAME OFF WAS ALLOWED; '; exception when others then if position('no removed steps' in sqlerrm) > 0 then out := out || 'putting back steps when none came off: refused; '; else bad := bad + 1; out := out || 'PUTTING BACK STEPS WHEN NONE CAME OFF FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end; perform public.agent_timeline_offer_fell_undo(t);
  if coalesce(((select removed_batch is null from public.property_timelines where id = t)), false) then out := out || 'and none kept once it is undone; '; else bad := bad + 1; out := out || 'AND NONE KEPT ONCE IT IS UNDONE IS WRONG; '; end if;

  s1 := (select id from public.timeline_steps where timeline_id = t and stage = 8 and on_date is not null order by position limit 1); perform public.agent_timeline_steps_remove(t, array[s1]);
  update public.property_timelines set removed_batch = removed_batch || jsonb_build_object('at', now() - interval '1 minute') where id = t;
  j := public.agent_timeline_offer_fell(t, 6, null);
  if coalesce(((j->>'removed')::int = 0 and (j->>'kept')::int = 9 and j->'file' = 'null'::jsonb and (select stage from public.properties where id = p) = 'under_offer'), false) then out := out || 'nothing removed, and the file left under offer; '; else bad := bad + 1; out := out || 'NOTHING REMOVED, AND THE FILE LEFT UNDER OFFER IS WRONG; '; end if;
  if coalesce(((select detail->>'reason' from public.property_events where property_id = p and kind = 'timeline_stage' order by id desc limit 1) = 'Offer fell over'), false) then out := out || 'with no words of his, the reason is just that; '; else bad := bad + 1; out := out || 'WITH NO WORDS OF HIS, THE REASON IS JUST THAT IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where id = t) = 6 and (select segments from public.property_timelines where id = t) = '{nurture,sale_deadline}' and not exists (select 1 from public.timeline_steps where timeline_id = t and stage in (7, 8) and on_date is not null) and (select bool_and(starts_on is null and ends_on is null) from public.timeline_stages where timeline_id = t and stage in (7, 8))), false) then out := out || 'from settle to negotiate, no date yet on: segments off, no dates left; '; else bad := bad + 1; out := out || 'FROM SETTLE TO NEGOTIATE, NO DATE YET ON: SEGMENTS OFF, NO DATES LEFT IS WRONG; '; end if;
  if coalesce((public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb), false) then out := out || 'a file still marked under offer doesn''t suggest conditions again; '; else bad := bad + 1; out := out || 'A FILE STILL MARKED UNDER OFFER DOESN''T SUGGEST CONDITIONS AGAIN IS WRONG; '; end if;
  begin
    update public.property_timelines set snoozed = null where id = t;   -- going back also says "Not yet" to that sign; the rule must hold without it
    if coalesce((public.agent_timeline_get(p)->'suggestion' = 'null'::jsonb), false) then out := out || 'nor once that "not yet" has moved on to another sign; '; else bad := bad + 1; out := out || 'NOR ONCE THAT "NOT YET" HAS MOVED ON TO ANOTHER SIGN IS WRONG; '; end if;
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  begin
    perform public.agent_timeline_steps_restore(t); if coalesce(((select old_offer = (on_date is not null) and on_date is not null from public.timeline_steps where id = s1)), false) then out := out || 'steps taken off before it fell over carry that offer''s days too: back for tim, never read by the seller; '; else bad := bad + 1; out := out || 'STEPS TAKEN OFF BEFORE IT FELL OVER CARRY THAT OFFER''S DAYS TOO: BACK FOR TIM, NEVER READ BY THE SELLER IS WRONG; '; end if;
    raise exception 'rb undo' using errcode = 'RB001';
  exception when sqlstate 'RB001' then null; end;
  begin perform public.agent_timeline_offer_fell(t, 5); bad := bad + 1; out := out || 'THE SAME OFFER FALLING OVER TWICE WAS ALLOWED; '; exception when others then if position('once the home is at Conditions or Settle' in sqlerrm) > 0 then out := out || 'the same offer falling over twice: refused; '; else bad := bad + 1; out := out || 'THE SAME OFFER FALLING OVER TWICE FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  perform public.agent_timeline_move(t, 7, null, null); update public.properties set stage = 'sold' where id = p;
  begin perform public.agent_timeline_offer_fell(t, 5, null, null, true); bad := bad + 1; out := out || 'PUTTING BACK A FILE MARKED SOLD WAS ALLOWED; '; exception when others then if position('isn''t marked Under offer' in sqlerrm) > 0 then out := out || 'putting back a file marked sold: refused; '; else bad := bad + 1; out := out || 'PUTTING BACK A FILE MARKED SOLD FAILED IN OTHER WORDS: ' || sqlerrm || '; '; end if; end;
  update public.properties set stage = 'live' where id = p; j := public.agent_timeline_offer_fell(t, 5, null, null, true); if coalesce((j->'file' = 'null'::jsonb and (j->>'stage')::int = 5), false) then out := out || 'a file already back on the market is left as it is; '; else bad := bad + 1; out := out || 'A FILE ALREADY BACK ON THE MARKET IS LEFT AS IT IS IS WRONG; '; end if;

  -- 10. nothing else changed
  if coalesce((fns_before = (select string_agg(q.proname || ':' || md5(pg_get_functiondef(q.oid)), ',' order by q.oid) from pg_proc q where q.pronamespace = 'public'::regnamespace and q.prokind = 'f' and not (q.proname = any (changed)) and not (q.proname = any (made)))), false) then out := out || 'every other function unchanged; '; else bad := bad + 1; out := out || 'EVERY OTHER FUNCTION UNCHANGED IS WRONG; '; end if;
  if coalesce((acl_before = (select string_agg(q.proname || ':' || coalesce(q.proacl::text, '') || ':' || q.prosecdef || ':' || coalesce(q.proconfig::text, '') || ':' || q.provolatile::text, ',' order by q.proname) from pg_proc q where q.pronamespace = 'public'::regnamespace and q.proname = any (changed))), false) then out := out || 'the seven replaced ones keep their grants and settings; '; else bad := bad + 1; out := out || 'THE SEVEN REPLACED ONES KEEP THEIR GRANTS AND SETTINGS IS WRONG; '; end if;
  if coalesce((trg_before = (select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || tgenabled::text || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) from pg_trigger where not tgisinternal and tgname <> 'timeline_steps_redated')), false) then out := out || 'every other trigger unchanged; '; else bad := bad + 1; out := out || 'EVERY OTHER TRIGGER UNCHANGED IS WRONG; '; end if;
  if coalesce((pol_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q)), false) then out := out || 'every policy unchanged; '; else bad := bad + 1; out := out || 'EVERY POLICY UNCHANGED IS WRONG; '; end if;
  if coalesce((sig_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q)), false) then out := out || 'signatures unchanged; '; else bad := bad + 1; out := out || 'SIGNATURES UNCHANGED IS WRONG; '; end if;
  if coalesce((ags_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q where q.address not similar to 'RB (7[0-9]) Rbprep Street, Rbvale')), false) then out := out || 'agreements unchanged; '; else bad := bad + 1; out := out || 'AGREEMENTS UNCHANGED IS WRONG; '; end if;
  if coalesce((offers_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.offer_agreements q where q.property_id not in (select id from public.properties where address similar to 'RB (7[0-9]) Rbprep Street, Rbvale'))), false) then out := out || 'accepted offers unchanged; '; else bad := bad + 1; out := out || 'ACCEPTED OFFERS UNCHANGED IS WRONG; '; end if;
  if coalesce((props_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.properties q where q.address not similar to 'RB (7[0-9]) Rbprep Street, Rbvale')), false) then out := out || 'no property file changed; '; else bad := bad + 1; out := out || 'NO PROPERTY FILE CHANGED IS WRONG; '; end if;

  raise exception 'ROLLBACK %', (case when bad = 0 then 'all as expected' else bad || ' WRONG' end) || E'\n' || replace(out, '; ', E'\n');
end $t$;
