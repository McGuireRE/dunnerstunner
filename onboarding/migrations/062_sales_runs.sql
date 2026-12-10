-- 062: SL2, the Sales library update run (Tim, storyboard of 10 December 2026). Every Saturday at 7pm, and whenever Tim asks, the newest
-- Dunedin sales are read from REINZ into the Sales library, re-reading this month and all of last month. The run itself is done by Claude
-- working through REINZ in Tim's own Chrome on his computer (the portal cannot reach REINZ); its steps live in a skill outside this code.
-- This migration gives the portal a record of each run, the request button's database side, closed-off months, and an importer fix.
--
-- Additive only: one new table (sales_runs, filed in the plan's Records map), new functions, and sales_file and agent_sales_import
-- (054) replaced with the same arguments and grants. Nothing is dropped and no row is written. Applying it changes no stored sale,
-- correction, note or removal, and no signed record (guard_signed_agreement is not touched).
--
--   sales_runs                one row per run: how it started (saturday, request, hand), where it stands (requested, running, finished,
--                             failed, cancelled), the months re-read, the counts, each month's check against REINZ, and the month it
--                             closed off. Tim reads it; nobody writes it except through the functions below.
--   agent_sales_run_request   the button: an open request (or a running run) is returned as it is; otherwise a new request.
--   agent_sales_run_cancel    a request not yet taken up is cancelled. Nothing else can be.
--   agent_sales_run_start     the run begins: a run left running for over 3 hours is first marked failed ("did not finish"); another
--                             running run stops it; an open request is taken up, else a new run starts. Months: last month and this one
--                             (New Zealand time).
--   agent_sales_run_finish    the counts, and each month's REINZ total. The DATABASE counts the library's own REINZ sales (a sale first
--                             filed from a comparable counts once a REINZ import has confirmed its price) and the sales Tim removed, and
--                             says whether they agree. After the 7th, last month closes off (once only), agree or not. A run the 3-hour
--                             sweep failed may still finish while no newer run has started and Tim hasn't ticked it.
--   agent_sales_run_fail      a running or requested run failed, with its reason.
--   agent_sales_runs          what the page and Needs you show: the last finished run, an open one, a newer failure, the closed-off months.
--   agent_sales_run_seen      Tim ticks a failure or a disagreeing month Done.
--
-- The importer fix (found on the 10 December hand top-up): a home resold under the same REINZ listing number matched the earlier sale by
-- that number and would have overwritten it. Now a listing number matches only within 7 days of the stored sale's date, or within 90 days
-- at the same price (REINZ moved the date; two named values);
-- a new sale whose listing number another sale already holds is filed without it, with a note (the unique index would otherwise skip it);
-- and an earlier removed sale no longer blocks a later resale through the listing number. Everything else in sales_file is as live (054,
-- confirmed by md5 of pg_get_functiondef on 10 December 2026). agent_sales_import also returns each sale's outcome in batch order.

-- ═══════════════ the run log ═══════════════
create table public.sales_runs (
  id uuid primary key default gen_random_uuid(),
  trigger text not null check (trigger in ('saturday', 'request', 'hand')),
  status text not null check (status in ('requested', 'running', 'finished', 'failed', 'cancelled')),
  requested_at timestamptz,
  requested_by text check (length(requested_by) <= 254),
  started_at timestamptz,
  finished_at timestamptz,                -- when it ended: finished, failed or cancelled
  from_month date check (from_month = date_trunc('month', from_month)::date),
  to_month date check (to_month = date_trunc('month', to_month)::date and to_month >= from_month),
  added integer check (added >= 0), updated integer check (updated >= 0), unchanged integer check (unchanged >= 0),
  skipped integer check (skipped >= 0), photos integer check (photos >= 0),
  months jsonb not null default '[]'::jsonb check (jsonb_typeof(months) = 'array'),
  closed_month date check (closed_month = date_trunc('month', closed_month)::date),
  closed_at timestamptz,
  error text not null default '' check (length(error) <= 500),
  swept boolean not null default false,    -- failed by the 3-hour sweep (its own finish may still be taken)
  seen_at timestamptz,
  seen_by text check (length(seen_by) <= 254),
  created_at timestamptz not null default now(),
  check ((closed_month is null) = (closed_at is null))
);
-- one open at a time (a request, or a running run), and a month closes off once
create unique index sales_runs_one_open_idx on public.sales_runs ((true)) where status in ('requested', 'running');
create unique index sales_runs_closed_idx on public.sales_runs (closed_month) where closed_month is not null;
create index sales_runs_created_idx on public.sales_runs (created_at desc);
alter table public.sales_runs enable row level security;
create policy sales_runs_agent_read on public.sales_runs for select to authenticated using (public.is_agent());
revoke all on public.sales_runs from anon;
revoke insert, update, delete, truncate, trigger, references on public.sales_runs from authenticated;

-- (internal) a run left running for more than 3 hours did not finish: marked failed (swept), so the button works again; its own finish
-- is still taken while no newer run has started and Tim hasn't ticked it. A request not taken up in 24 hours is cancelled.
create function public.sales_runs_sweep() returns void
language plpgsql security definer set search_path to 'public' as $$
begin
  update public.sales_runs set status = 'failed', finished_at = now(), swept = true, error = 'Did not finish: it was still running 3 hours after it started.'
   where status = 'running' and started_at < now() - interval '3 hours';
  -- a request never taken up is cancelled after 24 hours, so the button is not held for good
  update public.sales_runs set status = 'cancelled', finished_at = now(), error = 'Not taken up within 24 hours.'
   where status = 'requested' and requested_at < now() - interval '24 hours';
end $$;
-- (internal) a count from the run's result: a whole number from 0 to p_hi; p_need: it must be given
create function public.sales_run_int(p jsonb, p_what text, p_hi integer, p_need boolean) returns integer
language plpgsql immutable set search_path to 'public' as $$
begin
  if p is null or p = 'null'::jsonb then
    if p_need then raise exception '% is missing', p_what; end if;
    return null;
  end if;
  if jsonb_typeof(p) <> 'number' or (p #>> '{}')::numeric <> round((p #>> '{}')::numeric) or (p #>> '{}')::numeric < 0 or (p #>> '{}')::numeric > p_hi then
    raise exception '% must be a whole number from 0 to %', p_what, p_hi;
  end if;
  return (p #>> '{}')::integer;
end $$;
revoke all on function public.sales_runs_sweep(), public.sales_run_int(jsonb, text, integer, boolean) from public, anon, authenticated;

-- the button: an open request, or a running run, is returned as it is; otherwise a new request
create function public.agent_sales_run_request() returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  perform public.sales_runs_sweep();
  select * into r from public.sales_runs where status in ('requested', 'running') order by created_at desc limit 1;
  if found then return to_jsonb(r); end if;
  insert into public.sales_runs (trigger, status, requested_at, requested_by) values ('request', 'requested', now(), left(coalesce(auth.jwt()->>'email', 'agent'), 254))
    returning * into r;
  return to_jsonb(r);
end $$;

-- a request not yet taken up is cancelled; nothing else can be
create function public.agent_sales_run_cancel(p_id uuid) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  update public.sales_runs set status = 'cancelled', finished_at = now() where id = p_id and status = 'requested' returning * into r;
  if not found then raise exception 'Only a request that hasn''t started can be cancelled'; end if;
  return to_jsonb(r);
end $$;

-- the run begins (the skill calls this first): an open request is taken up, whatever p_trigger says; otherwise a new run
create function public.agent_sales_run_start(p_trigger text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_trigger, '') not in ('saturday', 'request', 'hand') then raise exception 'Say how the update started: saturday, request or hand'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  perform public.sales_runs_sweep();
  if exists (select 1 from public.sales_runs where status = 'running') then
    raise exception 'An update is already running. Let it finish first (one left running for 3 hours is stopped by itself).';
  end if;
  tm := date_trunc('month', td)::date; lm := (tm - interval '1 month')::date;
  update public.sales_runs set status = 'running', started_at = now(), from_month = lm, to_month = tm
   where id = (select id from public.sales_runs where status = 'requested' order by created_at limit 1) returning * into r;
  if not found then
    insert into public.sales_runs (trigger, status, started_at, from_month, to_month) values (p_trigger, 'running', now(), lm, tm) returning * into r;
  end if;
  return to_jsonb(r);
end $$;

-- the run ends: its counts, and REINZ's total for each month it re-read. The database counts the library's side.
-- p_result: { added, updated, unchanged, skipped, photos, months: [{ month: 'YYYY-MM', reinz_total, left_out, left_out_why }] }
create function public.agent_sales_run_finish(p_id uuid, p_result jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; m jsonb; mo date; got date[] := '{}'; mj jsonb := '[]'::jsonb; tot integer; lo integer; why text; lib integer; rem integer;
  td date := (now() at time zone 'Pacific/Auckland')::date; lm date; closes boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  select * into r from public.sales_runs where id = p_id for update;
  if not found then raise exception 'That update isn''t on record'; end if;
  -- a run the 3-hour sweep failed may still finish (an honest slow run), while no newer run has started and Tim hasn't ticked it
  if not (r.status = 'running' or (r.status = 'failed' and r.swept and r.seen_at is null
            and not exists (select 1 from public.sales_runs o where o.id <> r.id and o.started_at > r.started_at))) then
    raise exception 'That update isn''t running, so it can''t be finished';
  end if;
  if p_result is null or jsonb_typeof(p_result) <> 'object' then raise exception 'The result must be an object'; end if;
  if jsonb_typeof(p_result->'months') is distinct from 'array' then raise exception 'The result needs its list of months'; end if;
  for m in select x from jsonb_array_elements(p_result->'months') q(x) loop
    if jsonb_typeof(m) <> 'object' or coalesce(m->>'month', '') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'Each month needs its month, written YYYY-MM'; end if;
    mo := to_date(m->>'month' || '-01', 'YYYY-MM-DD');
    if mo < r.from_month or mo > r.to_month then raise exception 'The month % isn''t one this update re-read', m->>'month'; end if;
    if mo = any (got) then raise exception 'The month % is given twice', m->>'month'; end if;
    got := got || mo;
    tot := public.sales_run_int(m->'reinz_total', 'reinz_total', 100000, true);
    lo := coalesce(public.sales_run_int(m->'left_out', 'left_out', 100000, false), 0);
    if lo > tot then raise exception 'left_out can''t be more than reinz_total'; end if;
    why := left(btrim(regexp_replace(coalesce(case when jsonb_typeof(m->'left_out_why') = 'string' then m->>'left_out_why' end, ''), '\s+', ' ', 'g')), 300);
    select count(*) into lib from public.market_sales s where not s.from_comps and (s.source = 'reinz' or s.field_sources->'price'->>'source' = 'reinz') and s.sold_on >= mo and s.sold_on < (mo + interval '1 month')::date;
    select count(*) into rem from public.sale_removals x where x.restored_at is null and x.sold_on >= mo and x.sold_on < (mo + interval '1 month')::date;
    mj := mj || jsonb_build_object('month', m->>'month', 'reinz_total', tot, 'left_out', lo, 'left_out_why', why, 'removed', rem, 'library_count', lib, 'agrees', lib = tot - lo - rem);
  end loop;
  -- after the 7th, last month closes off once (agree or not): the next re-read is the last one REINZ's late entries get
  lm := (date_trunc('month', td) - interval '1 month')::date;
  closes := extract(day from td) > 7 and lm = any (got) and not exists (select 1 from public.sales_runs o where o.status = 'finished' and o.closed_month = lm);
  update public.sales_runs set status = 'finished', finished_at = now(), months = mj, error = '',
      added = coalesce(public.sales_run_int(p_result->'added', 'added', 100000, false), 0),
      updated = coalesce(public.sales_run_int(p_result->'updated', 'updated', 100000, false), 0),
      unchanged = coalesce(public.sales_run_int(p_result->'unchanged', 'unchanged', 100000, false), 0),
      skipped = coalesce(public.sales_run_int(p_result->'skipped', 'skipped', 100000, false), 0),
      photos = coalesce(public.sales_run_int(p_result->'photos', 'photos', 1000000, false), 0),
      closed_month = case when closes then lm end, closed_at = case when closes then now() end
    where id = p_id returning * into r;
  return to_jsonb(r);
end $$;

-- a running or requested run failed
create function public.agent_sales_run_fail(p_id uuid, p_why text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; w text := left(btrim(regexp_replace(coalesce(p_why, ''), '\s+', ' ', 'g')), 500);
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  update public.sales_runs set status = 'failed', finished_at = now(), error = case when w = '' then 'No reason was given.' else w end
   where id = p_id and status in ('running', 'requested') returning * into r;
  if not found then raise exception 'Only a running or requested update can be marked as failed'; end if;
  return to_jsonb(r);
end $$;

-- what the Sales library page and Needs you show
create function public.agent_sales_runs() returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare lst jsonb; opn jsonb; fl jsonb; cl jsonb; ff timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform public.sales_runs_sweep();
  select to_jsonb(s) into lst from public.sales_runs s where s.status = 'finished' order by s.finished_at desc, s.created_at desc limit 1;
  select to_jsonb(s) into opn from public.sales_runs s where s.status in ('requested', 'running') order by s.created_at desc limit 1;
  select to_jsonb(s) into fl from public.sales_runs s where s.status = 'failed' order by s.finished_at desc nulls last, s.created_at desc limit 1;
  if fl is not null and lst is not null and coalesce((fl->>'finished_at')::timestamptz, (fl->>'created_at')::timestamptz) <= (lst->>'finished_at')::timestamptz then fl := null; end if;
  select coalesce(jsonb_agg(jsonb_build_object('month', to_char(q.closed_month, 'YYYY-MM'), 'closed_at', q.closed_at, 'run', q.id, 'seen', q.seen_at is not null,
      'library_count', (q.e->>'library_count')::integer, 'reinz_total', (q.e->>'reinz_total')::integer, 'left_out', (q.e->>'left_out')::integer,
      'left_out_why', coalesce(q.e->>'left_out_why', ''), 'removed', (q.e->>'removed')::integer, 'agrees', (q.e->>'agrees')::boolean) order by q.closed_month desc), '[]'::jsonb)
    into cl
    from (select s.id, s.closed_month, s.closed_at, s.seen_at,
            (select x from jsonb_array_elements(s.months) y(x) where x->>'month' = to_char(s.closed_month, 'YYYY-MM') limit 1) e
            from public.sales_runs s where s.status = 'finished' and s.closed_month is not null order by s.closed_month desc limit 12) q;
  select min(finished_at) into ff from public.sales_runs where status = 'finished';
  return jsonb_build_object('last', lst, 'open', opn, 'failed', fl, 'closed', cl, 'first_finished_at', ff);
end $$;

-- Tim ticks a failure or a disagreeing month Done (Needs you)
create function public.agent_sales_run_seen(p_id uuid) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.sales_runs set seen_at = coalesce(seen_at, now()), seen_by = coalesce(seen_by, left(coalesce(auth.jwt()->>'email', 'agent'), 254)) where id = p_id returning * into r;
  if not found then raise exception 'That update isn''t on record'; end if;
  return to_jsonb(r);
end $$;
revoke all on function public.agent_sales_run_request(), public.agent_sales_run_cancel(uuid), public.agent_sales_run_start(text), public.agent_sales_run_finish(uuid, jsonb),
  public.agent_sales_run_fail(uuid, text), public.agent_sales_runs(), public.agent_sales_run_seen(uuid) from public, anon;
grant execute on function public.agent_sales_run_request(), public.agent_sales_run_cancel(uuid), public.agent_sales_run_start(text), public.agent_sales_run_finish(uuid, jsonb),
  public.agent_sales_run_fail(uuid, text), public.agent_sales_runs(), public.agent_sales_run_seen(uuid) to authenticated;

-- ═══════════════ the importer fix: sales_file (054), as live, with the three changes marked SL2 ═══════════════
create or replace function public.sales_file(p jsonb, p_source text, p_at timestamptz, p_id uuid default null, p_mode text default 'import') returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; n public.market_sales; hit boolean := false; sub text; dt date; pr integer; addr text; lid text; ref text; src text; at_ timestamptz;
  inc jsonb; fs jsonb; rj jsonb; k text; prev timestamptz; ch boolean := false; key text; ph jsonb := '[]'::jsonb; e jsonb; pth text; m jsonb; notes jsonb := '[]'::jsonb;
  earlier boolean; la numeric; added boolean := false; cur jsonb; newkey text; fixed boolean := false; who text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
  same_sale_days constant integer := 7;   -- SL2 (062): a listing number names the same sale only within this many days of its date,
  same_price_days constant integer := 90; -- or, at the same price, within this many (REINZ moved the date)
begin
  if coalesce(p_mode, '') not in ('import', 'comp', 'tim', 'backfill') then raise exception 'unknown way of filing'; end if;
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'not a sale'; end if;
  sub := btrim(regexp_replace(coalesce(public.appraisal_pack_text(p->'suburb', 100), ''), '\s+', ' ', 'g'));
  dt := public.appraisal_pack_date(p->'sold_on', 'sold_on');
  pr := public.appraisal_pack_num(p->'price', 1, 999999999, 'price')::integer;
  addr := btrim(regexp_replace(coalesce(public.appraisal_pack_text(p->'address', 300), ''), '\s+', ' ', 'g'));
  lid := public.appraisal_pack_text(p->'listing_id', 200);
  ref := public.appraisal_pack_text(p->'ref', 200);
  src := coalesce(lower(public.appraisal_pack_text(p->'source', 20)), p_source, 'reinz');
  if src not in ('reinz', 'relab', 'listing', 'tim', 'other') then raise exception 'unknown source %', src; end if;
  at_ := coalesce(public.appraisal_pack_ts(p->'gathered_at'), p_at, now());
  la := public.appraisal_pack_num(p->'living_areas', 0, 9, 'living_areas');
  if la is not null and la <> round(la) then raise exception 'living_areas must be a whole number'; end if;
  inc := jsonb_strip_nulls(jsonb_build_object('sold_on', dt, 'price', pr, 'method', public.appraisal_pack_text(p->'method', 100),
    'bedrooms', public.appraisal_pack_num(p->'bedrooms', 0, 50, 'bedrooms')::integer, 'bathrooms', round(public.appraisal_pack_num(p->'bathrooms', 0, 50, 'bathrooms'), 1),
    'living_areas', la::smallint, 'floor_m2', round(public.appraisal_pack_num(p->'floor_m2', 0.1, 99999, 'floor_m2'), 1),
    'land_m2', round(public.appraisal_pack_num(p->'land_m2', 0.1, 99999999, 'land_m2'), 1),
    'days_to_sell', public.appraisal_pack_num(p->'days_to_sell', 0, 3650, 'days_to_sell')::integer, 'property_type', public.appraisal_pack_text(p->'property_type', 60)));
  -- photos already uploaded to sales-library under sales/: each checked in storage, in order, at most 10
  if jsonb_typeof(p->'photos') = 'array' then
    for e in select x from jsonb_array_elements(p->'photos') with ordinality as q(x, o) order by case when jsonb_typeof(x) = 'object' and (x->>'position') ~ '^[0-9]{1,3}$' then (x->>'position')::int else 1000 end, o loop
      pth := case when jsonb_typeof(e) = 'object' then public.appraisal_pack_text(e->'path', 400) when jsonb_typeof(e) = 'string' then public.appraisal_pack_text(e, 400) end;
      if pth is null or pth !~ '^sales/[A-Za-z0-9][A-Za-z0-9._/-]{0,250}$' or pth like '%..%' then notes := notes || to_jsonb('a photo path must sit under sales/'::text); continue; end if;
      select o.metadata into m from storage.objects o where o.bucket_id = 'sales-library' and o.name = pth limit 1;
      if not found then notes := notes || to_jsonb(('a photo isn''t in storage: ' || pth)::text); continue; end if;
      if coalesce(m->>'mimetype', '') not in ('image/jpeg', 'image/png', 'image/webp') then notes := notes || to_jsonb(('a photo isn''t JPEG, PNG or WebP: ' || pth)::text); continue; end if;
      if exists (select 1 from jsonb_array_elements(ph) y where y->>'path' = pth) then continue; end if;
      if jsonb_array_length(ph) >= 10 then notes := notes || to_jsonb('at most 10 photos: the rest were left out'::text); exit; end if;
      ph := ph || jsonb_build_object('path', pth, 'position', jsonb_array_length(ph) + 1);
    end loop;
  end if;
  earlier := lower(coalesce(p->>'photos_earlier', '')) = 'true';
  -- the match: the sale named, else by listing id, else by source reference, else by property key and date, else (no address) suburb, date and price
  if p_id is not null then select * into r from public.market_sales where id = p_id; hit := found; if not hit then raise exception 'That sale isn''t stored'; end if; end if;
  -- SL2 (062): a listing number matches only when no date is given, the dates are within same_sale_days, or the price is the same and
  -- the dates are within same_price_days (a resale under the same listing number is a new sale, never an update of the earlier one):
  -- otherwise the source reference, then the address and date
  if not hit and lid is not null then select * into r from public.market_sales where listing_id = lid;
    hit := found and (dt is null or abs(r.sold_on - dt) <= same_sale_days or (pr is not null and r.price = pr and abs(r.sold_on - dt) <= same_price_days)); end if;
  if not hit and ref is not null then select * into r from public.market_sales where source = src and source_ref = ref; hit := found; end if;
  key := case when sub <> '' then public.sales_addr_key(addr, sub) end;
  if not hit and sub <> '' and dt is not null then
    if key is not null then select * into r from public.market_sales where addr_key = key and sold_on = dt order by created_at, id limit 1; hit := found;
    elsif addr = '' and pr is not null then
      select * into r from public.market_sales where address = '' and sold_on = dt and price = pr and lower(public.ap_suburb_name(suburb)) = lower(public.ap_suburb_name(sub))
       order by created_at, id limit 1; hit := found;
    end if;
  end if;
  if not hit then
    if sub = '' or dt is null or pr is null then raise exception 'a sale needs its suburb, sold_on and price'; end if;
    -- a sale Tim removed stays removed, whoever files it (a comparable's lookup or an import), until he lets it back in
    if exists (select 1 from public.sale_removals x where x.restored_at is null and ((lid is not null and x.listing_id = lid and (abs(x.sold_on - dt) <= same_sale_days or (x.price = pr and abs(x.sold_on - dt) <= same_price_days)))   -- SL2 (062): an earlier removed sale never blocks a resale
         or (key is not null and x.addr_key = key and x.sold_on = dt)
         or (key is null and addr = '' and x.address = '' and x.sold_on = dt and x.price = pr and lower(public.ap_suburb_name(x.suburb)) = lower(public.ap_suburb_name(sub))))) then
      raise exception 'You removed this sale, so it isn''t filed again';
    end if;
    -- SL2 (062): another sale (an earlier sale of the same home) already holds this listing number: filed without it, and said so
    if lid is not null and exists (select 1 from public.market_sales x where x.listing_id = lid) then
      notes := notes || to_jsonb('that listing number is already on another sale, so it was left off this one'::text); lid := null;
    end if;
    select coalesce(jsonb_object_agg(q.key, jsonb_build_object('source', src, 'at', at_)), '{}'::jsonb) into fs from jsonb_each(inc) q;
    if jsonb_array_length(ph) > 0 then fs := fs || jsonb_build_object('photos', jsonb_build_object('source', src, 'at', at_)); end if;
    if addr <> '' then fs := fs || jsonb_build_object('address', jsonb_build_object('source', src, 'at', at_)); end if;
    fs := fs || jsonb_build_object('suburb', jsonb_build_object('source', src, 'at', at_));
    if lid is not null then fs := fs || jsonb_build_object('listing_id', jsonb_build_object('source', src, 'at', at_)); end if;
    insert into public.market_sales (suburb, sold_on, price, address, bedrooms, bathrooms, living_areas, floor_m2, land_m2, property_type, days_to_sell, method,
        source, source_ref, listing_id, gathered_at, photos, photos_earlier, field_sources, from_comps)
      values (sub, dt, pr, addr, (inc->>'bedrooms')::integer, (inc->>'bathrooms')::numeric, (inc->>'living_areas')::smallint, (inc->>'floor_m2')::numeric, (inc->>'land_m2')::numeric,
        coalesce(inc->>'property_type', ''), (inc->>'days_to_sell')::integer, coalesce(inc->>'method', ''), src, ref, lid, at_, ph, earlier and jsonb_array_length(ph) > 0, fs, p_mode <> 'import')
      returning * into r;
    -- the same sale filed again after Tim removed it takes up his corrections of that sale again
    update public.sale_corrections sc set sale_id = r.id where sc.cleared_at is null and sc.sale_id is not null and sc.prop_key = coalesce(r.addr_key, '-')
       and sc.sold_on = r.sold_on and not exists (select 1 from public.market_sales x where x.id = sc.sale_id);
    added := true; ch := true;
  elsif p_mode = 'backfill' then
    return jsonb_build_object('id', r.id, 'added', false, 'changed', false, 'corrected', false, 'notes', notes);   -- nothing on a stored sale changes
  else
    fs := r.field_sources; rj := to_jsonb(r);
    for k in select q.key from jsonb_each(inc) q where q.key <> 'sold_on' loop   -- the date never changes once set (Tim corrects it)
      if p_mode = 'import' then
        prev := coalesce((fs->k->>'at')::timestamptz, r.gathered_at);
        if at_ >= prev then
          if rj->k is distinct from inc->k then rj := jsonb_set(rj, array[k], inc->k); ch := true; end if;
          fs := fs || jsonb_build_object(k, jsonb_build_object('source', src, 'at', at_));
        end if;
      elsif rj->k is null or rj->k = 'null'::jsonb or (k in ('method', 'property_type') and rj->>k = '') then
        -- a comparable's lookup never replaces a figure already there: it only fills a blank
        rj := jsonb_set(rj, array[k], inc->k); fs := fs || jsonb_build_object(k, jsonb_build_object('source', src, 'at', at_)); ch := true;
      end if;
    end loop;
    -- the address is the property's identity: filled in only while blank (its notes and corrections then move to the property's key);
    -- the suburb never changes (Tim corrects either)
    if r.address = '' and addr <> '' then
      rj := jsonb_set(rj, '{address}', to_jsonb(addr)); fs := fs || jsonb_build_object('address', jsonb_build_object('source', src, 'at', at_)); ch := true;
      newkey := public.sales_addr_key(addr, r.suburb);
    end if;
    if p_mode = 'import' then
      if r.listing_id is null and lid is not null and not exists (select 1 from public.market_sales x where x.listing_id = lid) then
        rj := jsonb_set(rj, '{listing_id}', to_jsonb(lid)); fs := fs || jsonb_build_object('listing_id', jsonb_build_object('source', src, 'at', at_)); ch := true;
      end if;
      if r.source_ref is null and ref is not null and r.source = src and not exists (select 1 from public.market_sales x where x.source = src and x.source_ref = ref) then
        rj := jsonb_set(rj, '{source_ref}', to_jsonb(ref)); ch := true;
      end if;
      if jsonb_array_length(ph) > 0 and at_ >= coalesce((fs->'photos'->>'at')::timestamptz, r.gathered_at) then
        if r.photos is distinct from ph or r.photos_earlier is distinct from earlier then rj := jsonb_set(jsonb_set(rj, '{photos}', ph), '{photos_earlier}', to_jsonb(earlier)); ch := true; end if;
        fs := fs || jsonb_build_object('photos', jsonb_build_object('source', src, 'at', at_));
      end if;
      -- REINZ's own record of a sale first filed from a comparable: it is a market sale now
      if r.from_comps and src = 'reinz' then rj := jsonb_set(rj, '{from_comps}', 'false'::jsonb); ch := true; end if;
    end if;
    n := jsonb_populate_record(null::public.market_sales, rj);
    if ch or fs is distinct from r.field_sources then
      update public.market_sales set address = n.address, price = n.price, method = n.method, bedrooms = n.bedrooms, bathrooms = n.bathrooms,
          living_areas = n.living_areas, floor_m2 = n.floor_m2, land_m2 = n.land_m2, days_to_sell = n.days_to_sell, property_type = n.property_type, listing_id = n.listing_id,
          source_ref = n.source_ref, photos = n.photos, photos_earlier = n.photos_earlier, from_comps = n.from_comps, field_sources = fs,
          gathered_at = case when p_mode = 'import' then greatest(r.gathered_at, at_) else r.gathered_at end
        where id = r.id;
    end if;
    if newkey is not null then
      update public.property_notes set prop_key = newkey where prop_key = 'sale:' || r.id::text;
      update public.sale_corrections set prop_key = newkey where prop_key = 'sale:' || r.id::text;
    end if;
  end if;
  -- figures Tim typed on a comparable are his corrections: they win, with the library's own value kept beside them
  if p_mode = 'tim' then
    select to_jsonb(x) into cur from public.sales_library_read('tim', array[r.id]) x;
    for k in select q.key from jsonb_each(inc) q where q.key <> 'sold_on'
               and (added or jsonb_typeof(p->'correct') is distinct from 'array' or p->'correct' ? q.key) loop   -- an edit: only the figures it changed
      if added or cur->k is distinct from inc->k then perform public.sales_correct_set(r.id, k, inc->k, 'Typed on a comparable', who); fixed := true; end if;
    end loop;
  end if;
  return jsonb_build_object('id', r.id, 'added', added, 'changed', ch, 'corrected', fixed, 'notes', notes);
end $$;
revoke all on function public.sales_file(jsonb, text, timestamptz, uuid, text) from public, anon, authenticated;

-- ═══════════════ agent_sales_import (054), as live, with each sale's outcome added ═══════════════
create or replace function public.agent_sales_import(p_batch jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s jsonb; i int := 0; d_src text; d_at timestamptz; res jsonb; added int := 0; updated int := 0; same_ int := 0; skipped jsonb := '[]'::jsonb; notes jsonb := '[]'::jsonb;
  ids uuid[] := '{}'; ch uuid[] := '{}'; synced int; outcomes jsonb := '[]'::jsonb;   -- SL2 (062): each sale's outcome, in batch order
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_batch is null or jsonb_typeof(p_batch) <> 'object' or p_batch->>'format' is distinct from 'mre.sales/1' then raise exception 'That isn''t a sales batch (format mre.sales/1)'; end if;
  if jsonb_typeof(p_batch->'sales') is distinct from 'array' then raise exception 'The batch has no list of sales'; end if;
  if jsonb_array_length(p_batch->'sales') > 5000 then raise exception 'At most 5,000 sales in one batch'; end if;
  d_src := coalesce(lower(public.appraisal_pack_text(p_batch->'source', 20)), 'reinz');
  if d_src not in ('reinz', 'relab', 'listing', 'tim', 'other') then raise exception 'Unknown source %', d_src; end if;
  d_at := coalesce(public.appraisal_pack_ts(p_batch->'gathered_at'), now());
  for s in select value from jsonb_array_elements(p_batch->'sales') loop
    i := i + 1;
    begin
      res := public.sales_file(s, d_src, d_at, null, 'import');
      if (res->>'added')::boolean then added := added + 1; elsif (res->>'changed')::boolean then updated := updated + 1; ch := ch || (res->>'id')::uuid; else same_ := same_ + 1; end if;
      ids := ids || (res->>'id')::uuid;
      if jsonb_array_length(res->'notes') > 0 then notes := notes || jsonb_build_object('n', i, 'notes', res->'notes'); end if;
      outcomes := outcomes || jsonb_build_object('n', i, 'id', res->'id', 'added', (res->>'added')::boolean, 'changed', (res->>'changed')::boolean);
    exception when others then skipped := skipped || jsonb_build_object('n', i, 'why', sqlerrm); outcomes := outcomes || jsonb_build_object('n', i, 'skipped', true);
    end;
  end loop;
  synced := case when cardinality(ch) > 0 then public.sales_sync_comps(ch) else 0 end;
  return jsonb_build_object('added', added, 'updated', updated, 'unchanged', same_, 'skipped', skipped, 'notes', notes, 'ids', to_jsonb(ids), 'comps_updated', synced, 'outcomes', outcomes);
end $$;
revoke all on function public.agent_sales_import(jsonb) from public, anon;
grant execute on function public.agent_sales_import(jsonb) to authenticated;
