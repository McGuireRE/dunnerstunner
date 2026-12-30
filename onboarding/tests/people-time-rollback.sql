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

__MIGRATION__

  function_sig := 'public.agent_lead_tracks()'::regprocedure;
  CHECK('no other function changed', funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.oid <> function_sig));
  CHECK('no table and no column added', tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public'));
  CHECK('no trigger changed', trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal));
  CHECK('no policy changed', pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public'));
  CHECK('it only reads, as its owner, on the public schema', (select p.provolatile = 's' and p.prosecdef and p.proconfig @> array['search_path=public'] from pg_proc p where p.oid = function_sig));
  CHECK('nobody signed out can call it', not has_function_privilege('anon', function_sig, 'execute'));
  CHECK('and not by the public grant', not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where p.oid = function_sig and a.grantee = 0));
  CHECK('signed in can ask', has_function_privilege('authenticated', function_sig, 'execute'));
  perform set_config('request.jwt.claims', stranger, true);
  REFUSED('someone else signed in', 'select public.agent_lead_tracks()', 'Agent only');
  perform set_config('request.jwt.claims', '', true);
  REFUSED('nobody signed in', 'select public.agent_lead_tracks()', 'Agent only');
  perform set_config('request.jwt.claims', agent, true);

  -- what is on record already: how long it takes, that it changes nothing, and one entry for each open selling goal
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into rows_ from public.leads q; select rows_ || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into rows_ from public.property_timelines q;
  t0 := clock_timestamp(); j := public.agent_lead_tracks(); ms := extract(milliseconds from clock_timestamp() - t0);
  CHECK('today is New Zealand''s', j->>'today' = td::text);
  CHECK('one for each open selling goal', (select count(*) from jsonb_object_keys(j->'leads')) = (select count(*) from public.leads where kind = 'seller' and status = 'open'));
  CHECK('no person''s name, number or email in it', not exists (select 1 from jsonb_each(j->'leads') a, jsonb_object_keys(a.value) f where f not in ('stage', 'stage_at', 'touches', 'connected', 'target', 'target_on', 'words', 'words_on', 'warm_on')));
  CHECK('a day of being in touch is never still to come', not exists (select 1 from jsonb_each(j->'leads') a, jsonb_array_elements(coalesce(a.value->'touches', '[]')) z where (z->>0)::date > td));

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
  CHECK('his days in touch: with her, with the goal, at the home, each once', (select string_agg((td - (z->>0)::date) || ' ' || (z->>1), ', ' order by o) from jsonb_array_elements(j->la::text->'touches') with ordinality q(z, o)) = '20 call, 18 letter, 16 door_knock, 9 direct_message, 8 open_home, 7 event, 2 sms');
  CHECK('the call about another home is that home''s', (select string_agg((td - (z->>0)::date) || ' ' || (z->>1), ', ') from jsonb_array_elements(j->lb::text->'touches') z) = '5 call');
  CHECK('the page''s own last in touch says the same day', (select max((z->>0)::date) from jsonb_array_elements(j->lc::text->'touches') z) = public.timeline_nzday((public.lead_tile_json(lc)->>'last_touch')::timestamptz));
  CHECK('buyers and closed goals are left out', not j ? ld::text and not j ? le::text and j ? lc::text);
  CHECK('nobody on the goal: not connected, no time', not (j->lc::text ?| array['connected', 'words', 'target', 'warm_on']));
  CHECK('its timeline stage and when it got there', (j->la::text->>'stage')::int = (select stage from public.property_timelines where property_id = h1 and closed_at is null) and (j->la::text->>'stage_at')::timestamptz = (select stage_at from public.property_timelines where property_id = h1 and closed_at is null));
  -- deleted
  select id into m1 from public.crm_communications where summary = 'Rb 11'; perform public.agent_diary_delete(m1, public.diary_seen(m1));
  CHECK('a deleted entry is gone', not exists (select 1 from jsonb_array_elements(public.agent_lead_tracks()->'leads'->la::text->'touches') z where z->>1 = 'sms'));

  -- ── connected ──
  CHECK('a lead he has not connected with is not connected', not j->la::text ? 'connected');
  CHECK('a contact already, no day on record: the day the lead was noted', j->lb::text->>'connected' = public.timeline_nzday(now() - interval '30 days')::text);
  update public.crm_contacts set contact_since = now() - interval '12 days' where id = cb; update public.leads set connected_at = now() - interval '10 days' where id = lb;
  CHECK('the earlier of the two days', public.agent_lead_tracks()->'leads'->lb::text->>'connected' = public.timeline_nzday(now() - interval '12 days')::text);

  -- ── a time to sell ──
  update public.property_timelines set target_kind = 'sold', target_date = td + 63 where property_id = h2 and closed_at is null;
  r := public.agent_lead_tracks()->'leads'->lb::text;
  CHECK('a target date, and the day its timeline was made', r->>'target' = (td + 63)::text and r->>'target_on' = (select public.timeline_nzday(created_at)::text from public.property_timelines where property_id = h2 and closed_at is null));
  insert into public.crm_profiles (contact_id, profile_type, timeframe, created_at) values (ca, 'seller', 'Maybe autumn', now() - interval '25 days') returning id into w;
  r := public.agent_lead_tracks()->'leads'->la::text;
  CHECK('what they told him themselves, and the day it was written', r->>'words' = 'Maybe autumn' and r->>'words_on' = public.timeline_nzday(now() - interval '25 days')::text);
  insert into public.crm_contact_changes (contact_id, at, what, target, label, before, after) values (ca, now() - interval '15 days', 'want', w, 'rb', '{"timeframe":"Not sure"}', '{"timeframe":"Maybe autumn"}'), (ca, now() - interval '14 days', 'want', w, 'rb', '{"timeframe":"Maybe autumn","motivation":""}', '{"timeframe":"Maybe autumn","motivation":"x"}');
  CHECK('the change that put those words there', public.agent_lead_tracks()->'leads'->la::text->>'words_on' = public.timeline_nzday(now() - interval '15 days')::text);
  insert into public.crm_keep_visits (contact_id, visit, what, target, was, last, last_at) values (ca, 'rb-visit', 'seller', w, '{"timeframe":"Later"}', '{"timeframe":"Maybe autumn"}', now() - interval '3 days');
  CHECK('and one still being typed', public.agent_lead_tracks()->'leads'->la::text->>'words_on' = public.timeline_nzday(now() - interval '3 days')::text);
  insert into public.crm_profiles (contact_id, profile_type, timeframe, lead_id, created_at) values (ca, 'seller', 'In March', la, now() - interval '9 days');
  r := public.agent_lead_tracks()->'leads'->la::text;
  CHECK('the goal''s own words come first', r->>'words' = 'In March' and r->>'words_on' = public.timeline_nzday(now() - interval '9 days')::text);
  CHECK('not marked as having a timeframe', not r ? 'warm_on');
  update public.crm_contacts set temperature = 'timeframe' where id = ca;
  CHECK('marked, no change kept: the day the record was made', public.agent_lead_tracks()->'leads'->la::text->>'warm_on' = public.timeline_nzday(now() - interval '50 days')::text);
  insert into public.crm_contact_changes (contact_id, at, what, label, before, after) values (ca, now() - interval '8 days', 'temperature', 'rb', '{"temperature":"warming"}', '{"temperature":"timeframe"}');
  CHECK('marked, and the change that did it', public.agent_lead_tracks()->'leads'->la::text->>'warm_on' = public.timeline_nzday(now() - interval '8 days')::text);

  -- ── a goal whose home became a file is still told of: the page decides ──
  update public.properties set profile_only = false, stage = 'appraisal' where id = h1; update public.leads set became_file_at = now() where id = la;
  CHECK('it is still told of', public.agent_lead_tracks()->'leads' ? la::text and (select became_file_at is not null from public.leads where id = la));

  -- ── many at once: 400 more goals, 2,000 entries ──
  for i in 1..400 loop
    insert into public.properties (address, profile_only) values ((10000 + i) || ' Rbmany Street, Rbvale', true) returning id into h3; insert into public.leads (kind, property_id, contact_id, place) values ('seller', h3, cb, 'Rb') returning id into lf;
    insert into rb_put select 1000 + i * 10 + z, 'call', 'out', z, null, null, lf from generate_series(1, 5) z;
  end loop;
  with a as (select gen_random_uuid() id, q.l from rb_put q where q.n >= 1000), b as (insert into public.crm_communications (id, channel, direction, occurred_at) select a.id, 'call', 'out', now() - interval '1 day' from a) insert into public.crm_communication_links (communication_id, lead_id) select a.id, a.l from a;
  t0 := clock_timestamp(); j := public.agent_lead_tracks()->'leads'; i := extract(milliseconds from clock_timestamp() - t0);
  CHECK('400 more goals in under two seconds', i < 2000 and (select count(*) from jsonb_object_keys(j)) >= 403);

  execute 'drop function if exists public.agent_lead_tracks()';
  CHECK('the undo leaves nothing', funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'));
  raise exception 'ROLLBACK % right, % wrong. As it stands % ms, with 400 more goals % ms.%', n_ok, (length(bad) - length(replace(bad, E'\n', ''))), ms, i, bad;
end $t$;
