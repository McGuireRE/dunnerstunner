-- 075: the timeline, second pass, the database half (onboarding/TIMELINE-2-PLAN.md; Tim tapped "Build it as drawn" on 23 December 2026,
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
end $$;
