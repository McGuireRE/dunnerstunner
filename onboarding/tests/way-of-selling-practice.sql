-- Rollback test for migration 120 (the way of selling). tests/way-of-selling-rollback.js puts the whole migration inside the block, so one statement applies
-- it, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; aid uuid; chain uuid; sid uuid; sid0 uuid; ag uuid; p1 uuid; p2 uuid; k text; n int; at0 timestamptz; u uuid[]; tl uuid;
  agent text; owner1 text; owner2 text; stranger text; b_agr text; b_sig text; b_ev text; b_snaps text; b_views text; b_funcs text; b_trg text; b_pol text; b_tab text; copy0 text;
begin
  select array_agg(id) into u from (select id from auth.users order by id limit 2) q;
  if coalesce(cardinality(u), 0) < 2 then u := array['00000000-0000-4000-8000-0000000000e4', '00000000-0000-4000-8000-0000000000e5']::uuid[]; insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u[1], 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text; owner2 := jsonb_build_object('sub', u[2], 'email', 'rb-other@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  stranger := replace(owner1, 'rb-owner', 'rb-stranger');
  insert into public.properties (address) values ('9 Rbway Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbway Street, Rbvale', 'Robin', 'draft', td, jsonb_build_object('v', 1, 'method', 'deadline', 'priorities', public.ap_pri_set(null)),
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}],"method":{"key":"deadline","name":"Deadline sale","text":""}}', '[]') returning id into aid;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid0 := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_agr from public.agreements q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sig from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_ev from public.appraisal_events q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_snaps from public.appraisal_snapshots q;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_views from public.appraisal_views q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'vendor_appraisal_proceed');
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into b_tab from information_schema.columns c where c.table_schema = 'public';

set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '2595d33b193e104d7ca52486103f9c41' then
    raise exception 'appraisal_snapshot_build has changed since 120 was written. Bring its new lines in first'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.vendor_appraisal_proceed(uuid)'::regprocedure)) <> 'fc8db9d250c8778259f2ddf9b9b6d86d' then
    raise exception 'vendor_appraisal_proceed has changed since 120 was written. Bring its new lines in first'; end if;
end $x$;

alter table public.appraisal_events drop constraint appraisal_events_kind_check;
alter table public.appraisal_events add constraint appraisal_events_kind_check check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done', 'shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed',
  'fee_asked', 'fee_offered', 'method_chosen', 'method_used'));

create function public.ap_way_words(p_key text) returns text language sql immutable set search_path = public as $$
  select case p_key when 'deadline' then 'Deadline sale' when 'auction' then 'Auction' when 'tender' then 'Tender' when 'eoi' then 'Expressions of interest'
    when 'over' then 'Price by negotiation' when 'from' then 'Price by negotiation' when 'ask' then 'Price by negotiation' when 'negotiation' then 'Price by negotiation' end $$;

create function public.vendor_method_state(p_snapshot uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', ''));
begin
  if auth.uid() is null or em = '' or not coalesce(public.appraisal_vendor_ok(p_snapshot), false) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  return jsonb_build_object('method', (select case when e.kind = 'method_chosen' or e.snapshot_id = s.id then e.detail->>'method' end from public.appraisal_events e
      where e.chain_id = s.chain_id and ((e.kind = 'method_chosen' and e.actor = em) or e.kind = 'method_used') order by e.id desc limit 1),   -- used on an older version: this copy says it
    'closed', public.appraisal_plan_closed(s.property_id));
end $$;

create function public.vendor_method_choose(p_snapshot uuid, p_method text) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', ''));
begin
  if auth.uid() is null or em = '' or not coalesce(public.appraisal_vendor_ok(p_snapshot), false) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if s.id is distinct from public.appraisal_vendor_newest(s.chain_id) or coalesce((s.content->>'look')::int, 1) < 18 then raise exception 'Not found'; end if;
  if public.ap_way_words(p_method) is null then raise exception 'That couldn''t be read. Please open the page again'; end if;
  perform pg_advisory_xact_lock(hashtext('appraisal way ' || s.chain_id::text));
  if public.appraisal_plan_closed(s.property_id) then return jsonb_build_object('ok', false, 'closed', true); end if;
  if p_method is distinct from (public.vendor_method_state(p_snapshot)->>'method') then
    if (select count(*) from public.appraisal_events e where e.snapshot_id = s.id and e.kind = 'method_chosen' and e.actor = em and e.at > now() - interval '24 hours') >= 30 then
      raise exception 'You''ve changed this a lot today. Try again tomorrow, or tell Tim'; end if;
    insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'method_chosen', em, jsonb_build_object('method', p_method));
  end if;
  return jsonb_build_object('ok', true, 'method', p_method);
end $$;

create function public.agent_method_use(p_snapshot uuid, p_method text) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; ag public.agreements; w text := public.ap_way_words(p_method); me text := lower(coalesce(auth.jwt()->>'email', 'agent')); said text := 'none'; dated text := ''; ev bigint;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if w is null then raise exception 'That isn''t one of the ways of selling'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if not found or exists (select 1 from public.appraisal_snapshots x where x.chain_id = s.chain_id and x.version > s.version) then raise exception 'A newer version of this appraisal has been sent. Open it again first'; end if;
  if public.appraisal_withdrawn(s.id) then raise exception 'You have withdrawn this appraisal'; end if;
  if not public.timeline_in_cycle(s.property_id, s.sent_at) then raise exception 'This appraisal was for an earlier sale of this home'; end if;
  perform pg_advisory_xact_lock(hashtext('appraisal way ' || s.chain_id::text));
  if public.appraisal_plan_closed(s.property_id) then said := 'out';
  else
    select * into ag from public.agreements a where a.property_id = s.property_id and a.status = 'draft' and public.timeline_in_cycle(s.property_id, a.created_at) order by a.created_at desc limit 1 for no key update;
    if public.appraisal_plan_closed(s.property_id) then said := 'out';   -- one went to be signed while this waited: every draft is left alone
    elsif ag.id is not null then
      if ag.signed_at is not null or exists (select 1 from public.agreement_people p where p.agreement_id = ag.id and p.signed_at is not null) then said := 'held';
      else said := 'used'; if ag.config->>'method' is distinct from w then dated := btrim(coalesce(ag.config->>'methodDate', ''));   -- a date set for the old way isn't the new one's: it goes, and he is told
        update public.agreements set config = (coalesce(config, '{}'::jsonb) - 'methodDate') || jsonb_build_object('method', w) where id = ag.id; end if; end if;
    end if;
  end if;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail, notified_at, seen_at, seen_by) values (s.id, s.chain_id, s.property_id, 'method_used', me, jsonb_strip_nulls(jsonb_build_object('method', p_method, 'undated', nullif(dated, ''))), now(), now(), me) returning id into ev;
  update public.appraisal_events set seen_at = now(), seen_by = me where chain_id = s.chain_id and kind = 'method_chosen' and seen_at is null;
  return jsonb_build_object('ok', true, 'method', p_method, 'agreement', said, 'words', w, 'undated', dated, 'event_id', ev,
    'campaign', exists (select 1 from public.timeline_methods m join public.property_timelines t on t.id = m.timeline_id where t.property_id = s.property_id and t.closed_at is null and m.ended_on is null));
end $$;

do $x$ declare d text; a text := '''method'', s.content->''fields''->''method''->>''name'','; begin
  d := pg_get_functiondef('public.vendor_appraisal_proceed(uuid)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception '120: vendor_appraisal_proceed isn''t as expected'; end if;
  execute replace(d, a, '''method'', case when coalesce((s.content->>''look'')::int, 1) < 18 then s.content->''fields''->''method''->>''name'' else coalesce(public.ap_way_words(coalesce(
            (select e.detail->>''method'' from public.appraisal_events e where e.snapshot_id = s.id and e.kind = ''method_used'' order by e.id desc limit 1), s.content->''fields''->''method''->>''key'')), (select x from unnest(array[''Auction'', ''Tender'', ''Deadline sale'', ''Price by negotiation'', ''Fixed price'', ''Expressions of interest'', ''Timed sale'', ''Ballot'']) x where x = s.content->''fields''->''method''->>''name'')) end,');
end $x$;

do $x$ declare d text; begin
  d := replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), '''look'', 17,', '''look'', 18,');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '32f447e76cb50fd0c7611b51993b128b' then raise exception '120: appraisal_snapshot_build did not come out as written'; end if;
end $x$;

revoke all on function public.ap_way_words(text), public.vendor_method_state(uuid), public.vendor_method_choose(uuid, text), public.agent_method_use(uuid, text) from public, anon, authenticated;
grant execute on function public.vendor_method_state(uuid), public.vendor_method_choose(uuid, text), public.agent_method_use(uuid, text) to authenticated;

  -- ── what it leaves alone ──
  if coalesce(( b_agr is not distinct from (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.agreements q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no agreement changed'); end if;
  if coalesce(( b_sig = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no signature changed'); end if;
  if coalesce(( b_ev = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no event changed'); end if;
  if coalesce(( b_snaps = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_snapshots q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no sent copy changed'); end if;
  if coalesce(( b_views = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_views q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no appraisal changed'); end if;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('appraisal_snapshot_build', 'vendor_appraisal_proceed', 'ap_way_words', 'vendor_method_state', 'vendor_method_choose', 'agent_method_use'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(( b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no trigger changed'); end if;
  if coalesce(( b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no policy changed'); end if;
  if coalesce(( b_tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no table and no column added'); end if;
  if coalesce(( not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('ap_way_words', 'vendor_method_state', 'vendor_method_choose', 'agent_method_use') and has_function_privilege('anon', p.oid, 'execute'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed out can call any of it'); end if;
  if coalesce(( not has_function_privilege('authenticated', 'public.ap_way_words(text)', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the words are for the database only'); end if;
  foreach k in array array['sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done', 'shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed', 'fee_asked', 'fee_offered', 'method_chosen', 'method_used'] loop
    if coalesce(( (select pg_get_constraintdef(oid) like '%''' || k || '''%' from pg_constraint where conname = 'appraisal_events_kind_check')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the kind is still allowed: ' || k); end if; end loop;

  -- ── the words ──
  if coalesce(( (select string_agg(public.ap_way_words(x), '|' order by o) from unnest(array['deadline', 'auction', 'tender', 'eoi', 'over', 'from', 'ask', 'negotiation']) with ordinality q(x, o)) =
    'Deadline sale|Auction|Tender|Expressions of interest|Price by negotiation|Price by negotiation|Price by negotiation|Price by negotiation'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the agreement''s own words for each'); end if;
  if coalesce(( public.ap_way_words('open') is null and public.ap_way_words('') is null and public.ap_way_words(null) is null and public.ap_way_words('Deadline') is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('anything else is not one'); end if;

  -- ── a copy sent before this one stays as it was ──
  perform set_config('request.jwt.claims', owner1, true);
  begin execute  format('select public.vendor_method_choose(%L, %L)', sid0, 'tender'); bad := bad || E'\n' || upper('picked on a copy sealed before look 18') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('picked on a copy sealed before look 18') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── sent now ──
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('10 Rbway Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select pid, title, '10 Rbway Street, Rbvale', prepared_for, 'draft', prepared_on, setup, fields, sections from public.appraisal_views where id = aid returning id into aid;
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid := (j->>'snapshot_id')::uuid; select chain_id, md5(content::text) into chain, copy0 from public.appraisal_snapshots where id = sid; if coalesce(( (select (content->>'look')::int = 18 from public.appraisal_snapshots where id = sid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a copy sent now is look 18'); end if;
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-120-1', pid, '10 Rbway Street, Rbvale', '{"method":"Deadline sale","agent_notes":"RB private"}', 'draft') returning id into ag;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into p1; insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag, 'Casey Rbother', 'rb-other@example.com', 2) returning id into p2;

  -- ── who may ──
  perform set_config('request.jwt.claims', stranger, true); begin execute  format('select public.vendor_method_state(%L)', sid); bad := bad || E'\n' || upper('a stranger reads') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger reads') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.vendor_method_choose(%L, %L)', sid, 'tender'); bad := bad || E'\n' || upper('a stranger picks') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger picks') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', '', true); begin execute  format('select public.vendor_method_state(%L)', sid); bad := bad || E'\n' || upper('nobody signed in reads') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed in reads') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.vendor_method_choose(%L, %L)', sid, 'tender'); bad := bad || E'\n' || upper('nobody signed in picks') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed in picks') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); begin execute  format('select public.agent_method_use(%L, %L)', sid, 'tender'); bad := bad || E'\n' || upper('a seller uses Tim''s button') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller uses Tim''s button') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_method_choose(%L, %L)', sid, 'open'); bad := bad || E'\n' || upper('one that isn''t there') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.vendor_method_choose(%L, null)', sid); bad := bad || E'\n' || upper('nothing at all') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing at all') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  format('select public.vendor_method_choose(%L, %L)', gen_random_uuid(), 'tender'); bad := bad || E'\n' || upper('a copy that isn''t there') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a copy that isn''t there') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── picking ──
  begin j := public.vendor_appraisal_proceed(sid); if coalesce(( (select appraisal->>'method' = 'Deadline sale' from public.prelistings where id = (j->>'prelisting_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('proceeding with none used carries the sealed one'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nPROCEED SEALED: ' || sqlerrm; end if; end;
  j := public.vendor_method_state(sid); if coalesce(( j->'method' = 'null'::jsonb and j->'closed' = 'false'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing picked yet: as the copy says'); end if;
  j := public.vendor_method_choose(sid, 'tender'); if coalesce(( j = '{"ok":true,"method":"tender"}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('picked'); end if; if coalesce(( public.vendor_method_state(sid)->>'method' = 'tender'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and there next time'); end if;
  if coalesce(( (select count(*) = 1 and bool_and(actor = 'rb-owner@example.com' and detail = '{"method":"tender"}' and seen_at is null and chain_id = chain and property_id = pid) from public.appraisal_events where snapshot_id = sid and kind = 'method_chosen')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('kept as theirs, for Tim to see'); end if;
  perform public.vendor_method_choose(sid, 'tender'); if coalesce(( (select count(*) = 1 from public.appraisal_events where snapshot_id = sid and kind = 'method_chosen')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same one again keeps nothing new'); end if;
  if coalesce(( (select config->>'method' = 'Deadline sale' from public.agreements where id = ag) and (select setup->>'method' = 'deadline' from public.appraisal_views where id = aid) and (select md5(content::text) = copy0 from public.appraisal_snapshots where id = sid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('only a preference: the agreement, the appraisal and the copy stay'); end if;
  perform set_config('request.jwt.claims', owner2, true); if coalesce(( public.vendor_method_state(sid)->'method' = 'null'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the other owner is not told what the first picked'); end if; perform public.vendor_method_choose(sid, 'auction');
  perform set_config('request.jwt.claims', owner1, true); if coalesce(( public.vendor_method_state(sid)->>'method' = 'tender'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and each keeps their own'); end if;

  -- ── "Use this" ──
  perform set_config('request.jwt.claims', agent, true); begin execute  format('select public.agent_method_use(%L, %L)', sid, 'open'); bad := bad || E'\n' || upper('used: not one of them') || ' WAS ALLOWED'; exception when others then if position('isn''t one of the ways' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('used: not one of them') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.agent_method_use(sid, 'over'); if coalesce(( j->>'agreement' = 'used' and j->>'words' = 'Price by negotiation' and j->'campaign' = 'false'::jsonb and (select config = '{"method":"Price by negotiation","agent_notes":"RB private"}' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('used: the draft takes the agreement''s own words'); end if;
  if coalesce(( not exists (select 1 from public.appraisal_events where chain_id = chain and kind = 'method_chosen' and seen_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and what they picked is marked as seen'); end if; if coalesce(( (select seen_at is not null and notified_at is not null and actor = 'rb-agent@example.com' from public.appraisal_events where id = (j->>'event_id')::bigint)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his own is never new to him'); end if;
  if coalesce(( (select md5(content::text) = copy0 from public.appraisal_snapshots where id = sid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the sent copy never changes'); end if;
  perform set_config('request.jwt.claims', owner1, true); if coalesce(( public.vendor_method_state(sid)->>'method' = 'over'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('both sellers now see the one he used'); end if; perform set_config('request.jwt.claims', owner2, true); if coalesce(( public.vendor_method_state(sid)->>'method' = 'over'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the other too'); end if;
  perform public.vendor_method_choose(sid, 'auction'); if coalesce(( public.vendor_method_state(sid)->>'method' = 'auction' and (select count(*) = 1 from public.appraisal_events where chain_id = chain and kind = 'method_chosen' and seen_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and may pick another after'); end if;
  perform set_config('request.jwt.claims', agent, true); select updated_at into at0 from public.agreements where id = ag; j := public.agent_method_use(sid, 'from'); if coalesce(( j->>'agreement' = 'used' and (select updated_at = at0 from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same words again leave the draft untouched'); end if;
  -- a date set for the old way goes with it, and only then
  begin update public.agreements set config = config || '{"method":"Auction","methodDate":"RB Thursday, 4pm"}' where id = ag; j := public.agent_method_use(sid, 'auction'); if coalesce(( j->>'undated' = '' and (select config->>'methodDate' = 'RB Thursday, 4pm' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same way keeps its date'); end if;
    j := public.agent_method_use(sid, 'tender'); if coalesce(( (select detail = '{"method":"tender","undated":"RB Thursday, 4pm"}' from public.appraisal_events where id = (j->>'event_id')::bigint) and j->>'undated' = 'RB Thursday, 4pm' and (select config = '{"method":"Tender","agent_notes":"RB private"}' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('another way: the old date goes, and he is told'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nTHE DATE: ' || sqlerrm; end if; end;
  -- "I'd like to proceed"
  begin perform public.agent_method_use(sid, 'tender'); perform set_config('request.jwt.claims', owner1, true); j := public.vendor_appraisal_proceed(sid); if coalesce(( (select appraisal->>'method' = 'Tender' and appraisal->>'price' = '$520,000 to $575,000' from public.prelistings where id = (j->>'prelisting_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('proceeding carries the way Tim used'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nPROCEED: ' || sqlerrm; end if; end;
  -- the fees offered on it (119) aren't disturbed
  begin insert into public.signup_offers (agreement_id, offers, set_by) values (ag, '[{"aboveType":"whole","pct":"1"},{"aboveType":"none","flat":"1,000"}]', 'rb'); perform public.agent_method_use(sid, 'auction');
    if coalesce(( (select jsonb_array_length(offers) = 2 from public.signup_offers where agreement_id = ag) and (select config->>'method' = 'Auction' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the fees they are choosing between stay'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then raise; end if; end;
  -- the home's calendar with a sale method of its own
  begin select id into tl from public.property_timelines where property_id = pid and closed_at is null; insert into public.timeline_methods (timeline_id, position, method, starts_on) values (tl, 1, 'deadline', td); j := public.agent_method_use(sid, 'tender'); if coalesce(( j->'campaign' = 'true'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('told when the campaign has its own'); end if;
    update public.timeline_methods set ended_on = td, ended_how = 'changed' where timeline_id = tl; if coalesce(( public.agent_method_use(sid, 'tender')->'campaign' = 'false'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and not once that has ended'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nTHE CALENDAR: ' || sqlerrm; end if; end;

  -- ── someone has agreed, or it has gone to be signed ──
  begin update public.agreement_people set signed_at = now() where id = p1; j := public.agent_method_use(sid, 'auction'); if coalesce(( j->>'agreement' = 'held' and (select config->>'method' = 'Price by negotiation' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one has agreed: the agreement is held as it was'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nHELD: ' || sqlerrm; end if; end;
  begin update public.agreements set status = 'sent' where id = ag; select count(*) into n from public.appraisal_events where chain_id = chain;
    perform set_config('request.jwt.claims', owner1, true); if coalesce(( public.vendor_method_choose(sid, 'tender') = '{"ok":false,"closed":true}' and public.vendor_method_state(sid)->'closed' = 'true'::jsonb and (select count(*) = n from public.appraisal_events where chain_id = chain)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('gone to be signed: a seller''s tap is refused kindly'); end if;
    perform set_config('request.jwt.claims', agent, true); if coalesce(( public.agent_method_use(sid, 'tender')->>'agreement' = 'out' and (select config->>'method' = 'Price by negotiation' from public.agreements where id = ag)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and his leaves the agreement alone'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nOUT: ' || sqlerrm; end if; end;
  begin delete from public.agreement_people where agreement_id = ag; delete from public.agreements where id = ag; if coalesce(( public.agent_method_use(sid, 'tender')->>'agreement' = 'none'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no agreement yet'); end if; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nNONE: ' || sqlerrm; end if; end;

  -- ── too many in a day ──
  begin perform set_config('request.jwt.claims', owner1, true); for n in 1..40 loop perform public.vendor_method_choose(sid, case when n % 2 = 0 then 'tender' else 'auction' end); end loop; bad := bad || E'\nFORTY CHANGES IN A DAY WERE ALLOWED'; exception when others then if position('a lot today' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\nTOO MANY: ' || sqlerrm; end if; end;

  -- ── withdrawn, an earlier sale, a newer version ──
  begin perform set_config('request.jwt.claims', agent, true); update public.properties set cycle_at = now() + interval '1 minute' where id = pid; begin execute  format('select public.agent_method_use(%L, %L)', sid, 'tender'); bad := bad || E'\n' || upper('used for an earlier sale of the home') || ' WAS ALLOWED'; exception when others then if position('earlier sale' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('used for an earlier sale of the home') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nEARLIER: ' || sqlerrm; end if; end;
  begin perform set_config('request.jwt.claims', agent, true); perform public.agent_appraisal_withdraw(chain, 1, 'market', 'RB something has changed.'); begin execute  format('select public.agent_method_use(%L, %L)', sid, 'tender'); bad := bad || E'\n' || upper('used after it was withdrawn') || ' WAS ALLOWED'; exception when others then if position('withdrawn' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('used after it was withdrawn') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
    perform set_config('request.jwt.claims', owner1, true); begin execute  format('select public.vendor_method_choose(%L, %L)', sid, 'tender'); bad := bad || E'\n' || upper('picked after it was withdrawn') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('picked after it was withdrawn') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  format('select public.vendor_method_state(%L)', sid); bad := bad || E'\n' || upper('read after it was withdrawn') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('read after it was withdrawn') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nWITHDRAWN: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); perform public.vendor_method_choose(sid, 'eoi'); perform set_config('request.jwt.claims', agent, true); j := public.agent_appraisal_new_version(aid); aid := (j->>'appraisal_id')::uuid;
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal has been updated.\n\n[the appraisal link]\n\nTim'); sid0 := sid; sid := (j->>'snapshot_id')::uuid;
  begin execute  format('select public.agent_method_use(%L, %L)', sid0, 'tender'); bad := bad || E'\n' || upper('used on the older version') || ' WAS ALLOWED'; exception when others then if position('newer version' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('used on the older version') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); begin execute  format('select public.vendor_method_choose(%L, %L)', sid0, 'tender'); bad := bad || E'\n' || upper('picked on the older version') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('picked on the older version') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; if coalesce(( public.vendor_method_state(sid)->>'method' = 'eoi'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller''s pick comes with them to the new version'); end if;
  perform set_config('request.jwt.claims', owner2, true); if coalesce(( public.vendor_method_state(sid)->'method' = 'null'::jsonb), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('picked before Tim used one: the new version speaks for itself'); end if;

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
