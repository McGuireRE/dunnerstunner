-- 121: Leads' Timeline, one row a person (onboarding/LEADS-CHART-PLAN.md). Goes on last, after 120. Tim's go-ahead to build: his tap, 30 December 2026,
-- 5:54pm, "Build it". Written and tested on the local stand-in only (tests/people-time-rollback.js); NOT applied.
--
-- Additive: one new read, agent_lead_tracks(). No table, no column, no trigger, no policy and no other function is made or changed. Nothing here writes, and
-- it gives facts only: the steps (New, Reaching out, In touch, Timing given), the groups and the order are worked out on the page (src/people-time-core.js).
-- Undo: 121_people_timelines_undo.sql.

set local lock_timeout = '5s';
do $$ begin
  if to_regprocedure('public.property_touch_people()') is null then raise exception 'STOPPED: 121 goes on after 108 (every home''s timeline at once), and 108 is not here. Nothing was changed'; end if;
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'crm_communications' and column_name = 'removed_at') then raise exception 'STOPPED: 121 goes on after 116 (deleting diary entries), and 116 is not here. Nothing was changed'; end if;
end $$;

-- every open selling goal with what the Leads page does not already have: {today, leads: {<lead id>: {stage, stage_at, touches: [[day, channel]], connected,
-- target, target_on, words, words_on, warm_on}}}. What is not known is left out. Days are New Zealand's.
--
-- WHICH ENTRIES ARE A GOAL'S is agent_home_ties' rule (108): one that names the goal or its home; or one noted with its people only, that names no home and no
-- lead at all. Its people are the home's owners and those on the goal as an owner or selling together, and the goal's own first person.
-- WHAT COUNTS is what "last in touch" on a tile counts (lead_tile_json: never a note or a sighting, never internal, never a correction, never an area report
-- not sent after all), and not one that was deleted, is still to come, or whose channel is "other".
-- So these days can differ from a tile's last_touch, on purpose: a tile counts any entry with one of the lead's people on it, even one that names
-- another home or lead, or one with only an adviser or family, and it doesn't count one that names only the home. On the chart the dots, "last in touch" and the
-- quietest first all read these days, never last_touch, so the chart always agrees with itself.
create function public.agent_lead_tracks() returns jsonb language plpgsql stable security definer set search_path = public set jit = off as $$
declare td date := public.timeline_today(); js jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  with g as materialized (select l.id, l.property_id, l.contact_id, l.connected_at, public.timeline_nzday(l.created_at) noted, p.cycle_at
      from public.leads l left join public.properties p on p.id = l.property_id where l.kind = 'seller' and l.status = 'open'),
  -- the person the row is about: the one to connect with first, as the page picks (LTAG.peopleOf)
  first_ as materialized (select distinct on (q.lead_id) q.lead_id, c.id, c.relationship, c.contact_since, c.temperature, c.created_at
      from (select lp.lead_id, lp.contact_id, lp.connect_first, lp.created_at from public.lead_people lp join g on g.id = lp.lead_id
        union all select g.id, g.contact_id, false, null from g where g.contact_id is not null and not exists (select 1 from public.lead_people lp where lp.lead_id = g.id)) q
      join public.crm_contacts c on c.id = q.contact_id and c.archived_at is null order by q.lead_id, q.connect_first desc, q.created_at),
  who as materialized (select g.id, g.cycle_at, o.contact_id from g join public.property_touch_people() o on o.property_id = g.property_id
      union select lp.lead_id, g.cycle_at, lp.contact_id from public.lead_people lp join g on g.id = lp.lead_id where lp.part in ('owner', 'co_owner')
      union select f.lead_id, g.cycle_at, f.id from first_ f join g on g.id = f.lead_id),
  m as materialized (select x.id, x.channel, x.occurred_at from public.crm_communications x
     where x.channel in ('call', 'sms', 'email', 'letter', 'meeting', 'door_knock', 'direct_message', 'open_home', 'event') and x.direction is distinct from 'internal'
       and x.occurred_at <= now() and x.removed_at is null and x.corrects is null
       and not exists (select 1 from public.crm_communications z where z.corrects = x.id and z.source = 'area_report')),
  k as materialized (select x.communication_id, x.lead_id, x.property_id, x.contact_id, bool_or(x.lead_id is not null or x.property_id is not null) over (partition by x.communication_id) as named
      from public.crm_communication_links x join m on m.id = x.communication_id),
  mine as (select g.id, g.cycle_at, k.communication_id from g join k on k.lead_id = g.id
      union select g.id, g.cycle_at, k.communication_id from g join k on k.property_id = g.property_id
      union select who.id, who.cycle_at, k.communication_id from who join k on k.contact_id = who.contact_id and not k.named),
  t as (select d.id, jsonb_agg(jsonb_build_array(d.day, d.channel) order by d.day, d.channel) j
      from (select distinct mine.id, public.timeline_nzday(m.occurred_at) as day, m.channel from mine join m on m.id = mine.communication_id
         where mine.cycle_at is null or m.occurred_at >= mine.cycle_at) d group by d.id),
  -- the time to sell he typed: on the goal, else on the home, else on the person themselves
  w as materialized (select distinct on (g.id) g.id, x.id want, btrim(x.timeframe) words, x.created_at from g left join first_ f on f.lead_id = g.id
      join public.crm_profiles x on x.profile_type = 'seller' and btrim(coalesce(x.timeframe, '')) <> ''
        and (x.lead_id = g.id or (x.lead_id is null and (x.property_id = g.property_id or (x.property_id is null and x.contact_id = f.id))))
     order by g.id, (x.lead_id is not null) desc, (x.property_id is not null) desc, x.updated_at desc, x.id),
  -- the day a fact was given is only ever a day something was written down: the change that put it there as it reads now, when one was kept; else the day the
  -- record it is on was made. The page never puts it before the day the lead was noted. (No change to a target date is kept, so it has only its timeline's day.)
  said as (select w.id, coalesce((select max(q.at) from (
        select h.at from public.crm_contact_changes h where h.what = 'want' and h.target = w.want and btrim(coalesce(h.after->>'timeframe', '')) = w.words and btrim(coalesce(h.before->>'timeframe', '')) <> w.words
        union all select v.last_at from public.crm_keep_visits v where v.target = w.want and btrim(coalesce(v.last->>'timeframe', '')) = w.words and btrim(coalesce(v.was->>'timeframe', '')) <> w.words) q), w.created_at) at from w),
  warm as (select f.lead_id id, coalesce((select max(h.at) from public.crm_contact_changes h where h.contact_id = f.id and h.what = 'temperature' and h.after->>'temperature' = 'timeframe'
        and h.before->>'temperature' is distinct from 'timeframe'), f.created_at) at from first_ f where f.temperature = 'timeframe')
  select coalesce(jsonb_object_agg(g.id, jsonb_strip_nulls(jsonb_build_object('stage', tl.stage, 'stage_at', tl.stage_at, 'touches', t.j,
      -- a contact already, with no day of connecting on record, was one when the lead was noted
      'connected', case when f.relationship <> 'lead' then coalesce(public.timeline_nzday(least(g.connected_at, f.contact_since)), g.noted) end,
      'target', tl.target_date, 'target_on', case when tl.target_date is not null then public.timeline_nzday(tl.created_at) end,
      'words', w.words, 'words_on', public.timeline_nzday(said.at), 'warm_on', public.timeline_nzday(warm.at)))), '{}'::jsonb) into js
    from g left join first_ f on f.lead_id = g.id left join public.property_timelines tl on tl.property_id = g.property_id and tl.closed_at is null
    left join t on t.id = g.id left join w on w.id = g.id left join said on said.id = g.id left join warm on warm.id = g.id;
  return jsonb_build_object('today', td, 'leads', js);
end $$;
comment on function public.agent_lead_tracks() is '121: Tim''s read for Leads, Timeline, People: each open selling goal''s timeline stage, the days he was in touch, the day connected, and their time to sell with the day it was given.';
revoke all on function public.agent_lead_tracks() from public, anon;
grant execute on function public.agent_lead_tracks() to authenticated;
