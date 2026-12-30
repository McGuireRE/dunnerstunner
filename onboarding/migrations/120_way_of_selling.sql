-- 120 (taken after 119): the sellers pick how they'd like to sell, on page two of their appraisal. Tim, 29 December 2026, 9:35am NZDT: "make pricing the
-- property (including "enquiry over" or "negotiable from") a separate category. To make it more collaborative, remove the recommended highlight, make the
-- marketing method selectable, and allow me to default select/prefill one in the setup." 10:46am: "Yes to one and two", to building it as drawn.
-- NOT applied. Tests: tests/way-of-selling-rollback.js. Undo: 120_way_of_selling_undo.sql.
--
-- No new table, and no stored row is changed by this file. Two more kinds of appraisal_events row (kept, never changed, as the rest are):
--   method_chosen   a seller picked a way of selling: { method }. Only a preference: nothing else changes. Tim sees it; no email goes
--   method_used     Tim tapped "Use this": { method, undated: the date the agreement had for the old way, if it had one }. A draft agreement takes it, and the campaign's calendar and a new agreement read it
-- New: ap_way_words, vendor_method_state, vendor_method_choose, agent_method_use.
-- Replaced, checked first: appraisal_snapshot_build (the sealed copy's look, 17 to 18, and nothing else). Copies already sent never change.
-- vendor_appraisal_proceed (one line: the sale method on Questions before we meet is the way Tim last used, or the sealed one, in the agreement's words).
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

-- the ways to sell, by key, in the agency agreement's own words for each (the three with a figure are a price by negotiation there). Null: not one of them
create function public.ap_way_words(p_key text) returns text language sql immutable set search_path = public as $$
  select case p_key when 'deadline' then 'Deadline sale' when 'auction' then 'Auction' when 'tender' then 'Tender' when 'eoi' then 'Expressions of interest'
    when 'over' then 'Price by negotiation' when 'from' then 'Price by negotiation' when 'ask' then 'Price by negotiation' when 'negotiation' then 'Price by negotiation' end $$;

-- what a seller's page shows as picked: their own latest, or the one Tim has used since, whichever is newer (null: as the copy was sealed). Sellers only,
-- and never what another owner picked
create function public.vendor_method_state(p_snapshot uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', ''));
begin
  if auth.uid() is null or em = '' or not coalesce(public.appraisal_vendor_ok(p_snapshot), false) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  return jsonb_build_object('method', (select case when e.kind = 'method_chosen' or e.snapshot_id = s.id then e.detail->>'method' end from public.appraisal_events e
      where e.chain_id = s.chain_id and ((e.kind = 'method_chosen' and e.actor = em) or e.kind = 'method_used') order by e.id desc limit 1),   -- used on an older version: this copy says it
    'closed', public.appraisal_plan_closed(s.property_id));
end $$;

-- a seller picks one. On the newest copy they may open, until an agreement has gone to be signed. The same one again keeps nothing new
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

-- "Use this": Tim takes a way of selling for a sent appraisal. The copy itself never changes. This round's draft agreement takes the words, unless someone has
-- agreed to it (held) or it has already gone to be signed (out): then it is left alone and he is told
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
    -- the home's calendar has a sale method of its own running: it goes by that one
    'campaign', exists (select 1 from public.timeline_methods m join public.property_timelines t on t.id = m.timeline_id where t.property_id = s.property_id and t.closed_at is null and m.ended_on is null));
end $$;

-- "I'd like to proceed": the agreement's words for the way Tim last used, or the one sealed. A copy sealed before look 18 reads as it always has
do $x$ declare d text; a text := '''method'', s.content->''fields''->''method''->>''name'','; begin
  d := pg_get_functiondef('public.vendor_appraisal_proceed(uuid)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception '120: vendor_appraisal_proceed isn''t as expected'; end if;
  execute replace(d, a, '''method'', case when coalesce((s.content->>''look'')::int, 1) < 18 then s.content->''fields''->''method''->>''name'' else coalesce(public.ap_way_words(coalesce(
            (select e.detail->>''method'' from public.appraisal_events e where e.snapshot_id = s.id and e.kind = ''method_used'' order by e.id desc limit 1), s.content->''fields''->''method''->>''key'')), (select x from unnest(array[''Auction'', ''Tender'', ''Deadline sale'', ''Price by negotiation'', ''Fixed price'', ''Expressions of interest'', ''Timed sale'', ''Ballot'']) x where x = s.content->''fields''->''method''->>''name'')) end,');
end $x$;

-- the sealed copy: look 18
do $x$ declare d text; begin
  d := replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), '''look'', 17,', '''look'', 18,');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '32f447e76cb50fd0c7611b51993b128b' then raise exception '120: appraisal_snapshot_build did not come out as written'; end if;
end $x$;

revoke all on function public.ap_way_words(text), public.vendor_method_state(uuid), public.vendor_method_choose(uuid, text), public.agent_method_use(uuid, text) from public, anon, authenticated;
grant execute on function public.vendor_method_state(uuid), public.vendor_method_choose(uuid, text), public.agent_method_use(uuid, text) to authenticated;
