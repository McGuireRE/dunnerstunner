-- 040: the past year's sales count homes only, and Tim can leave a single sale out (Tim, 30 November 2026).
-- Builds on 034 and 039 (both applied). Additive only: three new columns with defaults, new functions, and 039's appraisal_suburb_sales
-- replaced. No existing row, policy, trigger or signed-record protection is changed, and a copy already sealed never changes (its
-- sales are frozen inside it).
--
--   market_sales.left_out, left_out_by, left_out_at  Tim's "Leave out of appraisals" switch on one sale (a token sale, a part share,
--                      anything not a market sale), with who set or cleared it and when. Default false. Importing a pack never
--                      touches these (agent_market_import, 034, names the columns it writes), so a newer pack keeps Tim's choice.
--   ap_is_home(type)   the one rule for what counts as a home: a blank type is a home (a pack may leave it out); a type naming
--                      lifestyle, a section or bare land, rural or farm land, commercial, industrial, retail or office property and
--                      the like is not. Case and spacing ignored.
--   appraisal_joined_suburbs(suburb)  039's joined suburbs, unchanged, now in its own function so the screen below uses the same list.
--   appraisal_suburb_sales  (039) replaced with only its sales filter changed: homes only, and no sale Tim has left out. The live page
--                      (agent_appraisal_suburb_sales) and Send (appraisal_snapshot_build) both call it, so they still draw alike.
--   agent_market_sale_leave_out(id, on)  Tim only (is_agent): sets or clears the switch.
--   agent_market_sales_review()  Tim only, for the Market figures screen: { stored: how many sales are stored in all, sales: the
--                      sales of the past 12 months (the same window the appraisals use; older sales stay stored but aren't listed),
--                      newest first }, each with whether it counts as a home, Tim's switch, a flag (never a hiding) when a home sold
--                      for under half the past-year median of homes in its suburb or suburb group, and a flag when a sale with no
--                      REINZ reference sold in the same suburb on the same day as one Tim left out ("possibly the same sale": a pack
--                      that corrected a left-out sale's price or address adds it again as a new row). Each area's joined suburbs and
--                      median are worked out once, not once per sale.
--
-- Tim's words (30 November 2026): "Agreed, res homes only".

-- ═══════════════ Tim's switch on one sale ═══════════════
alter table public.market_sales add column left_out boolean not null default false;
alter table public.market_sales add column left_out_by text check (length(left_out_by) <= 254);
alter table public.market_sales add column left_out_at timestamptz;

-- ═══════════════ what counts as a home ═══════════════
create function public.ap_is_home(t text) returns boolean language sql immutable set search_path = public as $$
  -- an office counts as not a home only when the type is an office ("office", "offices", "office building"), never "dwelling with home
  -- office"; "commercial office" is out as commercial. Mixed use and retirement village units count as homes for now.
  select lower(public.ap_suburb_name(t)) !~ '\m(lifestyle|sections?|land|farmland|farms?|farmlet|grazing|dairy|horticultur[a-z]*|forestry|orchards?|vineyards?|rural|commercial|industrial|retail|business|hospitality|carparks?|car ?parks?|vacant)\M'
     and lower(public.ap_suburb_name(t)) !~ '^offices?( (building|block|space|suite|premises))?$'
$$;
revoke all on function public.ap_is_home(text) from public, anon, authenticated;

-- 039's joined suburbs, word for word: the suburb, then every suburb in a one-suburb group with it (each once, the first group by
-- name then id giving the spelling), alphabetical
create function public.appraisal_joined_suburbs(p_suburb text) returns text[]
language plpgsql stable set search_path = public as $$
declare sub text := public.ap_suburb_name(p_suburb); others text[];
begin
  if sub = '' then return '{}'; end if;
  select coalesce(array_agg(q.nm order by lower(q.nm) collate "C"), '{}') into others from (
    select distinct on (lower(public.ap_suburb_name(u.sb))) public.ap_suburb_name(u.sb) nm
      from public.suburb_groups g, unnest(g.suburbs) with ordinality as u(sb, ord)
     where g.mode = 'one_suburb' and exists (select 1 from unnest(g.suburbs) as w(sb) where lower(public.ap_suburb_name(w.sb)) = lower(sub))
       and public.ap_suburb_name(u.sb) <> '' and lower(public.ap_suburb_name(u.sb)) <> lower(sub)
     order by lower(public.ap_suburb_name(u.sb)), g.name collate "C", g.id, u.ord) q;
  return array[sub] || others;
end $$;
revoke all on function public.appraisal_joined_suburbs(text) from public, anon, authenticated;

-- ═══════════════ the past year's sales: homes only, none Tim has left out ═══════════════
create or replace function public.appraisal_suburb_sales(p_suburb text) returns jsonb
language plpgsql stable set search_path = public as $$
declare sub text := public.ap_suburb_name(p_suburb); td date := (now() at time zone 'Pacific/Auckland')::date; fd date; subs text[]; ssales jsonb;
begin
  if sub = '' then return null; end if;
  fd := (td - interval '12 months')::date;
  subs := public.appraisal_joined_suburbs(sub);
  -- homes only (ap_is_home: Tim, 30 November 2026, "Agreed, res homes only"), and never a sale Tim has left out
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('suburb', ms.suburb, 'sold_on', ms.sold_on, 'price', ms.price, 'address', ms.address, 'bedrooms', ms.bedrooms,
      'bathrooms', ms.bathrooms, 'floor_m2', ms.floor_m2, 'land_m2', ms.land_m2, 'days_to_sell', ms.days_to_sell, 'source', ms.source))
      order by ms.sold_on desc, ms.address collate "C", ms.price, ms.id), '[]'::jsonb)
    into ssales from public.market_sales ms
   where ms.sold_on >= fd and ms.sold_on <= td and lower(public.ap_suburb_name(ms.suburb)) = any (select lower(z.sb) from unnest(subs) as z(sb))
     and not ms.left_out and public.ap_is_home(ms.property_type);
  return jsonb_build_object('suburb', sub, 'suburbs', to_jsonb(subs),
    'area', case when cardinality(subs) < 2 then sub else array_to_string(subs[1:cardinality(subs) - 1], ', ') || ' and ' || subs[cardinality(subs)] end,
    'from', to_char(fd, 'YYYY-MM-DD'), 'to', to_char(td, 'YYYY-MM-DD'), 'rows', ssales);
end $$;
revoke all on function public.appraisal_suburb_sales(text) from public, anon, authenticated;

-- ═══════════════ Tim's switch, and the list he sets it from ═══════════════
create function public.agent_market_sale_leave_out(p_id uuid, p_left_out boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_left_out is null then raise exception 'Say whether to leave it out'; end if;
  update public.market_sales set left_out = p_left_out, left_out_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254), left_out_at = now()
   where id = p_id returning * into r;
  if not found then raise exception 'That sale isn''t stored'; end if;
  return jsonb_build_object('id', r.id, 'left_out', r.left_out, 'left_out_by', r.left_out_by, 'left_out_at', r.left_out_at);
end $$;
revoke all on function public.agent_market_sale_leave_out(uuid, boolean) from public, anon;
grant execute on function public.agent_market_sale_leave_out(uuid, boolean) to authenticated;

-- the Market figures screen's list: the past 12 months' sales (older ones are counted in "stored" but not listed), newest first, with:
-- home (ap_is_home), Tim's switch, the area each counts in (its suburb and any joined with it), that area's past-year median of homes
-- not left out, low (a home under half that median: a flag for Tim, never a hiding), and same_as_left_out (no REINZ reference, not left
-- out, and a sale Tim left out sold in the same suburb on the same day). Each distinct suburb's area and median is worked out once.
create function public.agent_market_sales_review() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare td date := (now() at time zone 'Pacific/Auckland')::date; fd date; res jsonb; n bigint;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  fd := (td - interval '12 months')::date;
  select count(*) into n from public.market_sales;
  with s as (select ms.*, lower(public.ap_suburb_name(ms.suburb)) k, public.ap_is_home(ms.property_type) home
               from public.market_sales ms where ms.sold_on >= fd and ms.sold_on <= td),
  keys as (select s.k, min(public.ap_suburb_name(s.suburb)) nm from s group by s.k),
  ar as (select keys.k, j.subs, array(select lower(z.sb) from unnest(j.subs) as z(sb)) lk
           from keys cross join lateral (select public.appraisal_joined_suburbs(keys.nm) subs) j),
  -- materialized: worked out once per area (left to the planner, the median was worked out again for every sale)
  med as materialized (select ar.k, (select percentile_cont(0.5) within group (order by h.price) from s h where h.home and not h.left_out and h.k = any (ar.lk)) med from ar),
  lo as (select distinct s.k, s.sold_on from s where s.left_out)
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'suburb', s.suburb, 'sold_on', s.sold_on, 'price', s.price, 'address', s.address,
      'property_type', s.property_type, 'source', s.source, 'home', s.home, 'left_out', s.left_out,
      'left_out_by', s.left_out_by, 'left_out_at', s.left_out_at,
      'area', case when cardinality(ar.subs) < 2 then ar.subs[1] else array_to_string(ar.subs[1:cardinality(ar.subs) - 1], ', ') || ' and ' || ar.subs[cardinality(ar.subs)] end,
      'median', round(med.med), 'low', coalesce(s.home and s.price < med.med / 2, false),
      'same_as_left_out', (s.source_ref is null and not s.left_out and exists (select 1 from lo where lo.k = s.k and lo.sold_on = s.sold_on)))
      order by s.sold_on desc, s.address collate "C", s.price, s.id), '[]'::jsonb) into res
    from s join ar on ar.k = s.k join med on med.k = s.k;
  return jsonb_build_object('stored', n, 'from', to_char(fd, 'YYYY-MM-DD'), 'to', to_char(td, 'YYYY-MM-DD'), 'sales', res);
end $$;
revoke all on function public.agent_market_sales_review() from public, anon;
grant execute on function public.agent_market_sales_review() to authenticated;
