-- Rollback test for migration 121 (Leads, Timeline, one row a person). tests/people-time-rollback.js puts the whole migration inside the block, so one statement
-- applies it, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. It only counts what is already there, prints no
-- name, address or number from a real row, and writes invented rows of its own ("Rb...", example.com). No email, no text.
set local statement_timeout = '20s';
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; r jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; agent text; stranger text; funcs text; tab text; trg text; pol text; rows_ text; x text; k text; t0 timestamptz; ms int;
  h1 uuid; h2 uuid; h3 uuid; ca uuid; cb uuid; cl uuid; la uuid; lb uuid; lc uuid; ld uuid; le uuid; lf uuid; w uuid; m1 uuid; i int;
  function_sig regprocedure;
begin
  perform set_config('lock_timeout', '3s', true);
  if to_regprocedure('public.agent_lead_tracks()') is not null then raise exception 'STOPPED: 121 is already applied here'; end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  stranger := '{"email":"rb-stranger@example.com","sub":"33333333-3333-4333-8333-333333333333","role":"authenticated","aal":"aal1"}';
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into tab from information_schema.columns c where c.table_schema = 'public';
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into trg from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into pol from pg_policies q where schemaname = 'public';

set local lock_timeout = '5s';
do $$ begin
  if to_regprocedure('public.property_touch_people()') is null then raise exception 'STOPPED: 121 goes on after 108 (every home''s timeline at once), and 108 is not here. Nothing was changed'; end if;
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'crm_communications' and column_name = 'removed_at') then raise exception 'STOPPED: 121 goes on after 116 (deleting diary entries), and 116 is not here. Nothing was changed'; end if;
end $$;

create function public.agent_lead_tracks() returns jsonb language plpgsql stable security definer set search_path = public set jit = off as $$
declare td date := public.timeline_today(); js jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  with g as materialized (select l.id, l.property_id, l.contact_id, l.connected_at, public.timeline_nzday(l.created_at) noted, p.cycle_at
      from public.leads l left join public.properties p on p.id = l.property_id where l.kind = 'seller' and l.status = 'open'),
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
  w as materialized (select distinct on (g.id) g.id, x.id want, btrim(x.timeframe) words, x.created_at from g left join first_ f on f.lead_id = g.id
      join public.crm_profiles x on x.profile_type = 'seller' and btrim(coalesce(x.timeframe, '')) <> ''
        and (x.lead_id = g.id or (x.lead_id is null and (x.property_id = g.property_id or (x.property_id is null and x.contact_id = f.id))))
     order by g.id, (x.lead_id is not null) desc, (x.property_id is not null) desc, x.updated_at desc, x.id),
  said as (select w.id, coalesce((select max(q.at) from (
        select h.at from public.crm_contact_changes h where h.what = 'want' and h.target = w.want and btrim(coalesce(h.after->>'timeframe', '')) = w.words and btrim(coalesce(h.before->>'timeframe', '')) <> w.words
        union all select v.last_at from public.crm_keep_visits v where v.target = w.want and btrim(coalesce(v.last->>'timeframe', '')) = w.words and btrim(coalesce(v.was->>'timeframe', '')) <> w.words) q), w.created_at) at from w),
  warm as (select f.lead_id id, coalesce((select max(h.at) from public.crm_contact_changes h where h.contact_id = f.id and h.what = 'temperature' and h.after->>'temperature' = 'timeframe'
        and h.before->>'temperature' is distinct from 'timeframe'), f.created_at) at from first_ f where f.temperature = 'timeframe')
  select coalesce(jsonb_object_agg(g.id, jsonb_strip_nulls(jsonb_build_object('stage', tl.stage, 'stage_at', tl.stage_at, 'touches', t.j,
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

  function_sig := 'public.agent_lead_tracks()'::regprocedure;
  if coalesce(( funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.oid <> function_sig)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(( tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no table and no column added'); end if;
  if coalesce(( trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no trigger changed'); end if;
  if coalesce(( pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no policy changed'); end if;
  if coalesce(( (select p.provolatile = 's' and p.prosecdef and p.proconfig @> array['search_path=public'] from pg_proc p where p.oid = function_sig)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it only reads, as its owner, on the public schema'); end if;
  if coalesce(( not has_function_privilege('anon', function_sig, 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed out can call it'); end if;
  if coalesce(( not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where p.oid = function_sig and a.grantee = 0)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and not by the public grant'); end if;
  if coalesce(( has_function_privilege('authenticated', function_sig, 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('signed in can ask'); end if;
  perform set_config('request.jwt.claims', stranger, true);
  begin execute  'select public.agent_lead_tracks()'; bad := bad || E'\n' || upper('someone else signed in') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone else signed in') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', '', true);
  begin execute  'select public.agent_lead_tracks()'; bad := bad || E'\n' || upper('nobody signed in') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed in') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', agent, true);

  -- what is on record already: how long it takes, that it changes nothing, and one entry for each open selling goal
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into rows_ from public.leads q; select rows_ || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into rows_ from public.property_timelines q;
  t0 := clock_timestamp(); j := public.agent_lead_tracks(); ms := extract(milliseconds from clock_timestamp() - t0);
  if coalesce(( j->>'today' = td::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('today is New Zealand''s'); end if;
  if coalesce(( (select count(*) from jsonb_object_keys(j->'leads')) = (select count(*) from public.leads where kind = 'seller' and status = 'open')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one for each open selling goal'); end if;
  if coalesce(( not exists (select 1 from jsonb_each(j->'leads') a, jsonb_object_keys(a.value) f where f not in ('stage', 'stage_at', 'touches', 'connected', 'target', 'target_on', 'words', 'words_on', 'warm_on'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no person''s name, number or email in it'); end if;
  if coalesce(( not exists (select 1 from jsonb_each(j->'leads') a, jsonb_array_elements(coalesce(a.value->'touches', '[]')) z where (z->>0)::date > td)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a day of being in touch is never still to come'); end if;

  -- ── an invented world ──
  perform set_config('app.lead_make', 'on', true);
  insert into public.crm_contacts (display_name, relationship, created_at) values ('Ana Rbsample', 'lead', now() - interval '50 days') returning id into ca;
  insert into public.crm_contacts (display_name, relationship, created_at) values ('Ben Rbinvented', 'contact', now() - interval '80 days') returning id into cb;
  insert into public.crm_contacts (display_name, relationship) values ('Lee Rblawyer', 'contact') returning id into cl;
  insert into public.properties (address, profile_only) values ('9001 Rbway Street, Rbvale', true) returning id into h1;
  insert into public.properties (address, profile_only) values ('9002 Rbway Street, Rbvale', true) returning id into h2;
  insert into public.properties (address, profile_only) values ('9003 Rbway Street, Rbvale', true) returning id into h3;
  insert into public.leads (kind, property_id, contact_id, place, created_at) values ('seller', h1, ca, '9001 Rbway Street', now() - interval '40 days') returning id into la;
  insert into public.leads (kind, property_id, contact_id, place, created_at) values ('seller', h2, cb, '9002 Rbway Street', now() - interval '30 days') returning id into lb;
  insert into public.leads (kind, property_id, place, created_at) values ('seller', h3, '9003 Rbway Street', now() - interval '6 days') returning id into lc;
  insert into public.leads (kind, contact_id, place) values ('buyer', ca, 'Three bedrooms') returning id into ld;
  insert into public.leads (kind, property_id, place, status, closed_at, closed_reason) values ('seller', h3, 'x', 'closed', now(), 'no_reply') returning id into le;
  insert into public.lead_people (lead_id, contact_id, part, connect_first) values (la, ca, 'owner', true), (la, cl, 'adviser', false), (lb, cb, 'owner', true) on conflict do nothing;
  -- entries: [what is it about, channel, days ago]
  create temp table rb_put (n int, channel text, direction text, days numeric, c uuid, p uuid, l uuid) on commit drop;
  insert into rb_put values (1, 'call', 'out', 20, ca, null, null), (2, 'letter', 'out', 18, ca, null, la), (3, 'door_knock', 'out', 16, null, h1, null), (4, 'call', 'out', 5, ca, h2, null), (5, 'note', 'internal', 4, ca, null, la),
    (6, 'sighting', 'out', 4, null, h1, la), (7, 'other', 'out', 4, ca, null, la), (8, 'call', 'internal', 4, ca, null, la), (9, 'meeting', 'out', -3, ca, null, la), (10, 'email', 'out', 3, cl, null, null), (11, 'sms', 'out', 2, ca, null, la), (12, 'call', 'out', 20, ca, null, la), (13, 'event', 'out', 12, ca, null, ld),
    (14, 'direct_message', 'in', 9, ca, null, null), (15, 'open_home', 'in', 8, ca, null, null), (16, 'event', 'out', 7, ca, null, la), (17, 'call', 'out', 1, null, null, lc);
  for r in select to_jsonb(q) from rb_put q order by n loop
    insert into public.crm_communications (channel, direction, occurred_at, summary) values (r->>'channel', r->>'direction', now() - (r->>'days')::numeric * interval '1 day', 'Rb ' || (r->>'n')) returning id into m1;
    insert into public.crm_communication_links (communication_id, contact_id, property_id, lead_id) values (m1, (r->>'c')::uuid, (r->>'p')::uuid, (r->>'l')::uuid);
    if (r->>'n')::int = 2 then insert into public.crm_communications (channel, direction, occurred_at, summary, corrects) values ('letter', 'out', now() - interval '1 day', 'Rb correction', m1) returning id into w; insert into public.crm_communication_links (communication_id, lead_id) values (w, la); end if;
  end loop;
  j := public.agent_lead_tracks()->'leads';
  if coalesce(( (select string_agg((td - (z->>0)::date) || ' ' || (z->>1), ', ' order by o) from jsonb_array_elements(j->la::text->'touches') with ordinality q(z, o)) = '20 call, 18 letter, 16 door_knock, 9 direct_message, 8 open_home, 7 event, 2 sms'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his days in touch: with her, with the goal, at the home, each once'); end if;
  if coalesce(( (select string_agg((td - (z->>0)::date) || ' ' || (z->>1), ', ') from jsonb_array_elements(j->lb::text->'touches') z) = '5 call'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the call about another home is that home''s'); end if;
  if coalesce(( (select max((z->>0)::date) from jsonb_array_elements(j->lc::text->'touches') z) = public.timeline_nzday((public.lead_tile_json(lc)->>'last_touch')::timestamptz)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the page''s own last in touch says the same day'); end if;
  if coalesce(( not j ? ld::text and not j ? le::text and j ? lc::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('buyers and closed goals are left out'); end if;
  if coalesce(( not (j->lc::text ?| array['connected', 'words', 'target', 'warm_on'])), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody on the goal: not connected, no time'); end if;
  if coalesce(( (j->la::text->>'stage')::int = (select stage from public.property_timelines where property_id = h1 and closed_at is null) and (j->la::text->>'stage_at')::timestamptz = (select stage_at from public.property_timelines where property_id = h1 and closed_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its timeline stage and when it got there'); end if;
  -- deleted
  select id into m1 from public.crm_communications where summary = 'Rb 11'; perform public.agent_diary_delete(m1, public.diary_seen(m1));
  if coalesce(( not exists (select 1 from jsonb_array_elements(public.agent_lead_tracks()->'leads'->la::text->'touches') z where z->>1 = 'sms')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a deleted entry is gone'); end if;

  -- ── connected ──
  if coalesce(( not j->la::text ? 'connected'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a lead he has not connected with is not connected'); end if;
  if coalesce(( j->lb::text->>'connected' = public.timeline_nzday(now() - interval '30 days')::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a contact already, no day on record: the day the lead was noted'); end if;
  update public.crm_contacts set contact_since = now() - interval '12 days' where id = cb; update public.leads set connected_at = now() - interval '10 days' where id = lb;
  if coalesce(( public.agent_lead_tracks()->'leads'->lb::text->>'connected' = public.timeline_nzday(now() - interval '12 days')::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the earlier of the two days'); end if;

  -- ── a time to sell ──
  update public.property_timelines set target_kind = 'sold', target_date = td + 63 where property_id = h2 and closed_at is null;
  r := public.agent_lead_tracks()->'leads'->lb::text;
  if coalesce(( r->>'target' = (td + 63)::text and r->>'target_on' = (select public.timeline_nzday(created_at)::text from public.property_timelines where property_id = h2 and closed_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a target date, and the day its timeline was made'); end if;
  insert into public.crm_profiles (contact_id, profile_type, timeframe, created_at) values (ca, 'seller', 'Maybe autumn', now() - interval '25 days') returning id into w;
  r := public.agent_lead_tracks()->'leads'->la::text;
  if coalesce(( r->>'words' = 'Maybe autumn' and r->>'words_on' = public.timeline_nzday(now() - interval '25 days')::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what they told him themselves, and the day it was written'); end if;
  insert into public.crm_contact_changes (contact_id, at, what, target, label, before, after) values (ca, now() - interval '15 days', 'want', w, 'rb', '{"timeframe":"Not sure"}', '{"timeframe":"Maybe autumn"}'), (ca, now() - interval '14 days', 'want', w, 'rb', '{"timeframe":"Maybe autumn","motivation":""}', '{"timeframe":"Maybe autumn","motivation":"x"}');
  if coalesce(( public.agent_lead_tracks()->'leads'->la::text->>'words_on' = public.timeline_nzday(now() - interval '15 days')::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the change that put those words there'); end if;
  insert into public.crm_keep_visits (contact_id, visit, what, target, was, last, last_at) values (ca, 'rb-visit', 'seller', w, '{"timeframe":"Later"}', '{"timeframe":"Maybe autumn"}', now() - interval '3 days');
  if coalesce(( public.agent_lead_tracks()->'leads'->la::text->>'words_on' = public.timeline_nzday(now() - interval '3 days')::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and one still being typed'); end if;
  insert into public.crm_profiles (contact_id, profile_type, timeframe, lead_id, created_at) values (ca, 'seller', 'In March', la, now() - interval '9 days');
  r := public.agent_lead_tracks()->'leads'->la::text;
  if coalesce(( r->>'words' = 'In March' and r->>'words_on' = public.timeline_nzday(now() - interval '9 days')::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the goal''s own words come first'); end if;
  if coalesce(( not r ? 'warm_on'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('not marked as having a timeframe'); end if;
  update public.crm_contacts set temperature = 'timeframe' where id = ca;
  if coalesce(( public.agent_lead_tracks()->'leads'->la::text->>'warm_on' = public.timeline_nzday(now() - interval '50 days')::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('marked, no change kept: the day the record was made'); end if;
  insert into public.crm_contact_changes (contact_id, at, what, label, before, after) values (ca, now() - interval '8 days', 'temperature', 'rb', '{"temperature":"warming"}', '{"temperature":"timeframe"}');
  if coalesce(( public.agent_lead_tracks()->'leads'->la::text->>'warm_on' = public.timeline_nzday(now() - interval '8 days')::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('marked, and the change that did it'); end if;

  -- ── a goal whose home became a file is still told of: the page decides ──
  update public.properties set profile_only = false, stage = 'appraisal' where id = h1; update public.leads set became_file_at = now() where id = la;
  if coalesce(( public.agent_lead_tracks()->'leads' ? la::text and (select became_file_at is not null from public.leads where id = la)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it is still told of'); end if;

  -- ── many at once: 400 more goals, 2,000 entries ──
  for i in 1..400 loop
    insert into public.properties (address, profile_only) values ((10000 + i) || ' Rbmany Street, Rbvale', true) returning id into h3; insert into public.leads (kind, property_id, contact_id, place) values ('seller', h3, cb, 'Rb') returning id into lf;
    insert into rb_put select 1000 + i * 10 + z, 'call', 'out', z, null, null, lf from generate_series(1, 5) z;
  end loop;
  with a as (select gen_random_uuid() id, q.l from rb_put q where q.n >= 1000), b as (insert into public.crm_communications (id, channel, direction, occurred_at) select a.id, 'call', 'out', now() - interval '1 day' from a) insert into public.crm_communication_links (communication_id, lead_id) select a.id, a.l from a;
  t0 := clock_timestamp(); j := public.agent_lead_tracks()->'leads'; i := extract(milliseconds from clock_timestamp() - t0);
  if coalesce(( i < 2000 and (select count(*) from jsonb_object_keys(j)) >= 403), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('400 more goals in under two seconds'); end if;

  execute 'drop function if exists public.agent_lead_tracks()';
  if coalesce(( funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the undo leaves nothing'); end if;
  raise exception 'ROLLBACK % right, % wrong. As it stands % ms, with 400 more goals % ms.%', n_ok, (length(bad) - length(replace(bad, E'\n', ''))), ms, i, bad;
end $t$;
