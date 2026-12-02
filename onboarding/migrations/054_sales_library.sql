-- 054: SL1, the Sales library (Tim, 2 December 2026): one record per Dunedin sale, the single source of truth for every sale an
-- appraisal, a comparable or a report draws. Builds on 034, 039, 040 and 042 (all applied). Additive only: new columns with defaults,
-- new tables, new functions, one new storage bucket, one new trigger on appraisal_comps, two new triggers on market_sales (touch, and
-- deletes), one daily cron job; appraisal_suburb_sales (040), agent_market_sales_review (040) and agent_market_import (034) are replaced
-- with the same arguments, results and grants. Nothing is dropped and no row is deleted. Signed records, signatures, fingerprints and
-- every sealed appraisal copy are untouched (appraisal_snapshot_build is not changed).
--
-- Applying it changes nothing anyone sees: no existing comparable is written or linked; the past year's sales and the Market figures
-- list of every appraisal read exactly as before (sales filed from comparables never count there unless Tim includes one); no stored
-- sale changes. The rollback test checks each of these.
--
--   market_sales (extended, still one row per sale): method, living_areas, listing_id (REINZ's listing reference, unique), photos
--                      (up to 10 { path, position } in the private bucket sales-library), photos_earlier ("Photos from an earlier
--                      listing"), field_sources ({ field: { source, at } }), created_at, updated_at, from_comps (filed from an
--                      appraisal's comparable, not from REINZ) and past_year_in (Tim counts such a sale in the past year's sales), and
--                      addr_key (generated: the property key). source may now also be relab, listing or tim.
--   the property key   sales_addr_key(address, suburb) and sales_prop_key(address): "Flat 2, 14" and "Unit B, 14" folded to "2/14" and
--                      "b/14" (as 013 folds them), then 034's appraisal_addr_parts (Rd/Road, the city and postcode left out), as
--                      "number street|suburb". A sale's key always takes the sale's own suburb, and a suburb written at the end of the
--                      street without a comma is taken off. A property file's key comes from its address when it names a suburb; the
--                      Property record is the one whose key is the sale's (the oldest, if two). A sale with no address keys to itself
--                      ("sale:<id>") until an import fills its address, when its notes and corrections move to the new key.
--   sale_corrections   Tim's corrections. Facts about the home (address, suburb, bedrooms, bathrooms, living areas, floor and land area,
--                      type) live on the PROPERTY (its key) and apply to the sale Tim corrected and every LATER sale of it, never an
--                      earlier one (Tim, 2 December 2026: homes get renovated or subdivided); a later correction takes over from its
--                      own sale's date. Facts about one sale (date, price, method,
--                      days to sell, listing id) live on that sale (its id; kept if the sale is removed, and taken up again by the same
--                      sale filed again). Each keeps what the library said (was, was_source, was_at). Clearing one keeps it, marked
--                      cleared. Imports never touch this table, so Tim's correction always wins.
--   property_notes     notes on the property (its key): "Private (only you)" or "Visible to prospects". Removing keeps it, marked
--                      removed. Tim only, plus a restrictive policy so a private note can never be read by anyone but Tim.
--   sales_library_read(audience, ids)  THE reader: every sale with Tim's corrections applied, the Property record, home (040's
--                      ap_is_home on the corrected type), left out, from comparables, photos, and notes for the audience ('tim': every
--                      note, the corrections and the raw values; anything else: visible notes only). Internal.
--   appraisal_suburb_sales and agent_market_sales_review (040, replaced): the same values through the reader; a sale filed from a
--                      comparable counts only when Tim includes it.
--   filing (sales_file): an import ('import': a field from a gathering at least as new as the one it came from; never the date once
--                      set, the suburb, or an address already there), a comparable's lookup ('comp': fills blanks only, never a figure
--                      already there), a figure Tim typed on a comparable ('tim': his correction, which wins, the library's value kept
--                      beside it), and the migration's filing of existing comparables ('backfill': a new sale only, nothing existing
--                      touched).
--   appraisal_comps.sale_id  set only when Tim picks a comparable from the library (agent_comp_from_sale). appraisal_comps_a_library
--                      (before insert or update, before 034's guard): a sold comparable that isn't linked is filed into the library
--                      when its figures are new or changed, and never changes itself; a linked one takes its figures from the reader.
--                      A sale Tim removes stays removed: its comparables keep their own figures. A sale that is a comparable on a sent
--                      appraisal is kept.
--   agent_sales_import(batch)  the import entry point for SL2 (format mre.sales/1). agent_market_import (034, replaced) files its
--                      sales the same way, with the same result.
--   Tim's screen       agent_sales_library, agent_sale_get, agent_sale_correct, agent_sale_past_year, agent_property_note_add/_set/
--                      _remove, agent_comp_from_sale.
--   every type         the library keeps every sale REINZ records (homes, units, sections, lifestyle blocks, commercial and the rest;
--                      Tim, 2 December 2026); sales_kind(type) sorts each into home, section, lifestyle or other. Appraisals still count
--                      homes only (040's rule). sales_medians / agent_sales_medians: medians by kind for reports (SL3, the buyer area
--                      report): homes always; sections and lifestyle blocks only with more than two sales (two or fewer are listed with
--                      no median); a sale Tim left out ("Leave out of appraisals": not a true market sale) is listed, flagged, and in
--                      no median. sales_export(since): each sale with Tim's corrections applied and no notes, changed since a time
--                      (corrections carry updated_at), ready for the later DwellHub agent data feed (not built).
--   retention          no automatic deletion anywhere; only Tim removes a sale (market_sales_keep); the bucket has no delete policy. A sale
--                      Tim removed is recorded (sale_removals) and never filed again, by a comparable or an import, until he lets it
--                      back in (agent_sales_removed, agent_sale_restore).
--   storage watch      storage_watch_settings (default: the Supabase Pro plan's included 8 GB database disk and 100 GB file storage,
--                      alert at 80%), storage_alerts, a daily pg_cron job "storage-watch" (database only, no secret).
--
-- Tim's words (2 December 2026): the Sales library is "meant to become the single source of truth for every Dunedin sale".

-- ═══════════════ the property key ═══════════════
-- "Flat 2, 14 ...", "Unit B, 14 ..." and "Flat 2/14 ..." written as "2/14 ..." and "b/14 ..." (013's council_addr_key folds them the same
-- way), and a rural delivery number ("RD 2"), with or without a comma before it, left out
create function public.sales_addr_fold(t text) returns text language sql immutable set search_path = public as $$
  select regexp_replace(regexp_replace(regexp_replace(lower(coalesce(t, '')),
    '^\s*(flat|unit|apartment|apt)\.?\s*(?=([0-9]+[a-z]?|[a-z])\s*/)', ''),
    '^\s*(flat|unit|apartment|apt)\.?\s*([0-9]+[a-z]?|[a-z])\s*,?\s+', '\2/'),
    '(,|\s)\s*r\.?\s?d\.?\s*[0-9]{1,2}\s*(?=,|$)', '', 'g')
$$;
-- a suburb written the way appraisal_addr_parts writes one ("Saint Clair" and "St Clair" alike)
create function public.sales_suburb_norm(t text) returns text language sql immutable set search_path = public as $$
  select coalesce(public.appraisal_addr_parts('1 x, ' || coalesce(t, ''))->>'suburb', '')
$$;
-- "number street|suburb"; a suburb at the end of the street (no comma before it) is taken off
create function public.sales_key_of(p_num text, p_street text, p_suburb text) returns text language plpgsql immutable set search_path = public as $$
declare st text := btrim(coalesce(p_street, '')); sb text := btrim(coalesce(p_suburb, ''));
begin
  if sb <> '' and right(st, length(sb) + 1) = ' ' || sb then st := btrim(left(st, length(st) - length(sb) - 1)); end if;
  if st = '' or sb = '' then return null; end if;
  return btrim(coalesce(p_num, '') || ' ' || st) || '|' || sb;
end $$;
-- a sale: its address, always with the sale's own suburb
-- security definer: the generated addr_key calls it when Tim writes a sale directly (market_sales_agent, 034), and the helpers it calls
-- (034's appraisal_addr_parts, 039's ap_suburb_name) are not granted to him
create function public.sales_addr_key(p_address text, p_suburb text) returns text language plpgsql immutable security definer set search_path = public as $$
declare p jsonb; sb text; a text := btrim(regexp_replace(public.sales_addr_fold(p_address), '\s+', ' ', 'g')); raw text := lower(public.ap_suburb_name(p_suburb));
begin
  if a = '' then return null; end if;
  -- the sale's suburb written at the end without a comma ("14 Rbex Street Rbvale") is taken off before the address is read
  if position(',' in a) = 0 and raw <> '' and right(a, length(raw) + 1) = ' ' || raw then a := btrim(left(a, length(a) - length(raw) - 1)); end if;
  p := public.appraisal_addr_parts(a);
  sb := public.sales_suburb_norm(p_suburb);
  if sb = '' then sb := coalesce(p->>'suburb', ''); end if;
  return public.sales_key_of(p->>'num', p->>'street', sb);
end $$;
-- a property file: its address, when it names a suburb
create function public.sales_prop_key(p_address text) returns text language plpgsql immutable set search_path = public as $$
declare p jsonb := public.appraisal_addr_parts(public.sales_addr_fold(p_address));
begin
  if not coalesce((p->>'known')::boolean, false) then return null; end if;
  return public.sales_key_of(p->>'num', p->>'street', p->>'suburb');
end $$;
revoke all on function public.sales_addr_fold(text), public.sales_suburb_norm(text), public.sales_key_of(text, text, text), public.sales_addr_key(text, text), public.sales_prop_key(text)
  from public, anon, authenticated;
-- pure and immutable: Tim (authenticated) may call them, so a direct write to market_sales works
grant execute on function public.sales_addr_fold(text), public.sales_suburb_norm(text), public.sales_key_of(text, text, text), public.sales_addr_key(text, text) to authenticated;

-- what kind of sale (Tim, 2 December 2026: every type is collected; reports filter or label by kind): a home by 040's ap_is_home, else a
-- lifestyle block, a section (bare land), or other (commercial, farm and the rest)
create function public.sales_kind(t text) returns text language sql immutable set search_path = public as $$
  select case when public.ap_is_home(t) then 'home'
    when lower(public.ap_suburb_name(t)) ~ '\mlifestyle\M' then 'lifestyle'
    when lower(public.ap_suburb_name(t)) ~ '\m(sections?|bare land|land|vacant)\M' and lower(public.ap_suburb_name(t)) !~ '\m(farm|farmland|rural|commercial|industrial|retail|grazing|dairy)\M' then 'section'
    else 'other' end
$$;
revoke all on function public.sales_kind(text) from public, anon, authenticated;

-- ═══════════════ one record per sale: market_sales extended ═══════════════
alter table public.market_sales drop constraint market_sales_source_check;
alter table public.market_sales add constraint market_sales_source_check check (source in ('reinz', 'relab', 'listing', 'tim', 'other'));
alter table public.market_sales add column method text not null default '' check (length(method) <= 100);
alter table public.market_sales add column living_areas smallint check (living_areas between 0 and 9);
alter table public.market_sales add column listing_id text check (length(btrim(listing_id)) between 1 and 200);
alter table public.market_sales add column photos jsonb not null default '[]'::jsonb check (jsonb_typeof(photos) = 'array' and jsonb_array_length(photos) <= 10);
alter table public.market_sales add column photos_earlier boolean not null default false;
alter table public.market_sales add column field_sources jsonb not null default '{}'::jsonb check (jsonb_typeof(field_sources) = 'object');
alter table public.market_sales add column from_comps boolean not null default false;
alter table public.market_sales add column past_year_in boolean not null default false;
alter table public.market_sales add column created_at timestamptz not null default now();
alter table public.market_sales add column updated_at timestamptz not null default now();
alter table public.market_sales add column addr_key text generated always as (public.sales_addr_key(address, suburb)) stored;
create unique index market_sales_listing_idx on public.market_sales (listing_id) where listing_id is not null;
create index market_sales_key_idx on public.market_sales (addr_key, sold_on);
create index market_sales_sold_idx on public.market_sales (sold_on);
create trigger market_sales_touch before update on public.market_sales for each row execute function public.touch_updated();

-- the comparables' link (set only when Tim picks one from the library); a removed sale leaves the comparable its own figures
alter table public.appraisal_comps add column sale_id uuid references public.market_sales(id) on delete set null;
create index appraisal_comps_sale_idx on public.appraisal_comps (sale_id) where sale_id is not null;

-- a sale Tim removed: kept on record so nothing files it back (a comparable's lookup, or an import) until he lets it back in
create table public.sale_removals (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null,
  listing_id text,
  addr_key text,
  suburb text not null,
  sold_on date not null,
  price integer not null,
  address text not null default '',
  removed_by text not null check (length(removed_by) <= 254),
  removed_at timestamptz not null default now(),
  restored_at timestamptz,
  restored_by text check (length(restored_by) <= 254)
);
create index sale_removals_listing_idx on public.sale_removals (listing_id) where restored_at is null and listing_id is not null;
create index sale_removals_key_idx on public.sale_removals (addr_key, sold_on) where restored_at is null;
alter table public.sale_removals enable row level security;
create policy sale_removals_agent_read on public.sale_removals for select to authenticated using (public.is_agent());
revoke all on public.sale_removals from anon;
revoke insert, update, delete, truncate, trigger, references on public.sale_removals from authenticated;

-- retention: nothing removes a sale but Tim himself (no job, no import, no other function), and never one that is a comparable on a
-- sent appraisal (a sent copy never changes, so its comparable keeps its link). His removal is recorded, so it sticks.
create function public.market_sales_keep() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Sales are kept: only you can remove one'; end if;
  if exists (select 1 from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where c.sale_id = old.id and v.status = 'sent') then
    raise exception 'That sale is a comparable on an appraisal you have sent, so it is kept';
  end if;
  insert into public.sale_removals (sale_id, listing_id, addr_key, suburb, sold_on, price, address, removed_by)
    values (old.id, old.listing_id, old.addr_key, old.suburb, old.sold_on, old.price, old.address, left(coalesce(auth.jwt()->>'email', 'agent'), 254));
  return old;
end $$;
revoke all on function public.market_sales_keep() from public, anon, authenticated;
create trigger market_sales_keep before delete on public.market_sales for each row execute function public.market_sales_keep();

-- ═══════════════ Tim's corrections and notes ═══════════════
create table public.sale_corrections (
  id uuid primary key default gen_random_uuid(),
  prop_key text not null check (length(prop_key) between 1 and 400),
  sale_id uuid,                 -- a fact about one sale: that sale (no foreign key: the correction is kept if the sale is removed)
  sold_on date not null,        -- the date of the sale Tim corrected: a fact about the home applies to sales on or after it; a fact
                                -- about the sale keeps it to take the correction up again if that sale is filed again
  field text not null check (field in ('address', 'suburb', 'sold_on', 'price', 'method', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2',
                                       'land_m2', 'days_to_sell', 'listing_id', 'property_type')),
  value jsonb not null,         -- Tim's value (JSON null: left blank)
  was jsonb,                    -- what the library said when he corrected it
  was_source text,
  was_at timestamptz,
  note text not null default '' check (length(note) <= 1000),
  set_by text not null check (length(set_by) <= 254),
  set_at timestamptz not null default now(),
  cleared_at timestamptz,
  cleared_by text check (length(cleared_by) <= 254),
  updated_at timestamptz not null default now(),   -- when it was made or cleared, so changes can be found (the later DwellHub feed)
  check ((field in ('sold_on', 'price', 'method', 'days_to_sell', 'listing_id')) = (sale_id is not null))
);
create trigger sale_corrections_touch before update on public.sale_corrections for each row execute function public.touch_updated();
create unique index sale_corrections_one_idx on public.sale_corrections (prop_key, coalesce(sale_id, '00000000-0000-0000-0000-000000000000'::uuid), field, sold_on) where cleared_at is null;
create index sale_corrections_key_idx on public.sale_corrections (prop_key) where cleared_at is null;
create index sale_corrections_sale_idx on public.sale_corrections (sale_id) where cleared_at is null and sale_id is not null;
create table public.property_notes (
  id uuid primary key default gen_random_uuid(),
  prop_key text not null check (length(prop_key) between 1 and 400),
  body text not null check (length(btrim(body)) between 1 and 4000),
  audience text not null default 'private' check (audience in ('private', 'prospects')),
  created_by text not null check (length(created_by) <= 254),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  removed_at timestamptz,
  removed_by text check (length(removed_by) <= 254)
);
create index property_notes_key_idx on public.property_notes (prop_key, created_at);
create trigger property_notes_touch before update on public.property_notes for each row execute function public.touch_updated();
alter table public.sale_corrections enable row level security;
alter table public.property_notes enable row level security;
create policy sale_corrections_agent_read on public.sale_corrections for select to authenticated using (public.is_agent());
create policy property_notes_agent_read on public.property_notes for select to authenticated using (public.is_agent());
-- a private note is Tim's alone, whatever permissive policy is ever added for anyone else
create policy property_notes_private_tim_only on public.property_notes as restrictive for select using (audience = 'prospects' or public.is_agent());
revoke all on public.sale_corrections, public.property_notes from anon;
revoke insert, update, delete, truncate, trigger, references on public.sale_corrections, public.property_notes from authenticated;

-- ═══════════════ the one reader ═══════════════
create function public.sales_library_read(p_audience text, p_ids uuid[] default null) returns table (
  id uuid, prop_key text, property_id uuid, property_address text,
  address text, suburb text, sold_on date, price integer, method text, bedrooms integer, bathrooms numeric, living_areas smallint,
  floor_m2 numeric, land_m2 numeric, days_to_sell integer, listing_id text, property_type text,
  source text, source_ref text, gathered_at timestamptz, field_sources jsonb, photos jsonb, photos_earlier boolean,
  left_out boolean, left_out_by text, left_out_at timestamptz, from_comps boolean, past_year_in boolean, counts boolean, home boolean,
  kind text, changed_at timestamptz, raw jsonb, corrections jsonb, notes jsonb)
language sql stable security definer set search_path = public as $$
  with s as (select ms.*, coalesce(ms.addr_key, 'sale:' || ms.id::text) pk from public.market_sales ms where p_ids is null or ms.id = any (p_ids)),
  -- a fact about the sale: its own correction; a fact about the home: the newest correction made on this sale or an earlier one
  c as (select s.id sid, jsonb_object_agg(x.field, jsonb_build_object('value', x.value, 'scope', case when x.sale_id is null then 'property' else 'sale' end,
          'from', x.sold_on, 'own', x.sale_id is not null or x.sold_on = s.sold_on, 'by', x.set_by, 'at', x.set_at, 'note', x.note)) ov
          from s cross join lateral (select distinct on (sc.field) sc.* from public.sale_corrections sc
            where sc.cleared_at is null and (sc.sale_id = s.id or (sc.sale_id is null and sc.prop_key = s.pk and sc.sold_on <= s.sold_on))
            order by sc.field, (sc.sale_id is null), sc.sold_on desc, sc.set_at desc, sc.id) x
         group by s.id),
  v as (select s.*, coalesce(c.ov, '{}'::jsonb) ov from s left join c on c.sid = s.id),
  -- each property file's key, worked out once per read (the oldest file when two share a key)
  pk as materialized (select distinct on (q.k) q.k, q.id, q.address from (select public.sales_prop_key(pr.address) k, pr.id, pr.address, pr.created_at from public.properties pr) q
          where q.k is not null order by q.k, q.created_at, q.id),
  w as (select v.*,
      case when v.ov ? 'address' then coalesce(v.ov->'address'->>'value', '') else v.address end a_address,
      case when v.ov ? 'suburb' then coalesce(v.ov->'suburb'->>'value', v.suburb) else v.suburb end a_suburb,
      case when v.ov ? 'sold_on' then coalesce((v.ov->'sold_on'->>'value')::date, v.sold_on) else v.sold_on end a_sold_on,
      case when v.ov ? 'price' then coalesce((v.ov->'price'->>'value')::integer, v.price) else v.price end a_price,
      case when v.ov ? 'method' then coalesce(v.ov->'method'->>'value', '') else v.method end a_method,
      case when v.ov ? 'bedrooms' then (v.ov->'bedrooms'->>'value')::integer else v.bedrooms end a_bedrooms,
      case when v.ov ? 'bathrooms' then (v.ov->'bathrooms'->>'value')::numeric else v.bathrooms end a_bathrooms,
      case when v.ov ? 'living_areas' then (v.ov->'living_areas'->>'value')::smallint else v.living_areas end a_living,
      case when v.ov ? 'floor_m2' then (v.ov->'floor_m2'->>'value')::numeric else v.floor_m2 end a_floor,
      case when v.ov ? 'land_m2' then (v.ov->'land_m2'->>'value')::numeric else v.land_m2 end a_land,
      case when v.ov ? 'days_to_sell' then (v.ov->'days_to_sell'->>'value')::integer else v.days_to_sell end a_days,
      case when v.ov ? 'listing_id' then v.ov->'listing_id'->>'value' else v.listing_id end a_listing,
      case when v.ov ? 'property_type' then coalesce(v.ov->'property_type'->>'value', '') else v.property_type end a_type
    from v)
  select w.id, w.pk, p.id, p.address,
    w.a_address, w.a_suburb, w.a_sold_on, w.a_price, w.a_method, w.a_bedrooms, w.a_bathrooms, w.a_living, w.a_floor, w.a_land, w.a_days, w.a_listing, w.a_type,
    w.source, w.source_ref, w.gathered_at, w.field_sources, w.photos, w.photos_earlier, w.left_out, w.left_out_by, w.left_out_at,
    w.from_comps, w.past_year_in, (not w.from_comps or w.past_year_in), public.ap_is_home(w.a_type), public.sales_kind(w.a_type),
    -- the latest change to the sale or to any correction that applies to it (made or cleared)
    greatest(w.updated_at, (select max(sc.updated_at) from public.sale_corrections sc where sc.sale_id = w.id or (sc.sale_id is null and sc.prop_key = w.pk and sc.sold_on <= w.sold_on))),
    case when p_audience = 'tim' then jsonb_build_object('address', w.address, 'suburb', w.suburb, 'sold_on', w.sold_on, 'price', w.price, 'method', w.method,
      'bedrooms', w.bedrooms, 'bathrooms', w.bathrooms, 'living_areas', w.living_areas, 'floor_m2', w.floor_m2, 'land_m2', w.land_m2, 'days_to_sell', w.days_to_sell,
      'listing_id', w.listing_id, 'property_type', w.property_type) else '{}'::jsonb end,
    case when p_audience = 'tim' then w.ov else '{}'::jsonb end,
    (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'body', n.body, 'audience', n.audience, 'created_at', n.created_at, 'updated_at', n.updated_at)
        order by n.created_at, n.id), '[]'::jsonb)
       from public.property_notes n where n.prop_key = w.pk and n.removed_at is null and p_audience <> 'export' and (p_audience = 'tim' or n.audience = 'prospects'))
  from w left join pk p on p.k = w.addr_key
$$;
revoke all on function public.sales_library_read(text, uuid[]) from public, anon, authenticated;

-- ═══════════════ the past year's sales, through the reader ═══════════════
-- 040's value, word for word in shape: homes only (on the corrected type), none Tim left out, none filed from a comparable unless he
-- counts it, Tim's corrected figures
create or replace function public.appraisal_suburb_sales(p_suburb text) returns jsonb
language plpgsql stable set search_path = public as $$
declare sub text := public.ap_suburb_name(p_suburb); td date := (now() at time zone 'Pacific/Auckland')::date; fd date; subs text[]; ssales jsonb;
begin
  if sub = '' then return null; end if;
  fd := (td - interval '12 months')::date;
  subs := public.appraisal_joined_suburbs(sub);
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('suburb', s.suburb, 'sold_on', s.sold_on, 'price', s.price, 'address', s.address, 'bedrooms', s.bedrooms,
      'bathrooms', s.bathrooms, 'floor_m2', s.floor_m2, 'land_m2', s.land_m2, 'days_to_sell', s.days_to_sell, 'source', s.source))
      order by s.sold_on desc, s.address collate "C", s.price, s.id), '[]'::jsonb)
    into ssales from public.sales_library_read('prospects') s
   where s.sold_on >= fd and s.sold_on <= td and lower(public.ap_suburb_name(s.suburb)) = any (select lower(z.sb) from unnest(subs) as z(sb))
     and not s.left_out and s.home and s.counts;
  return jsonb_build_object('suburb', sub, 'suburbs', to_jsonb(subs),
    'area', case when cardinality(subs) < 2 then sub else array_to_string(subs[1:cardinality(subs) - 1], ', ') || ' and ' || subs[cardinality(subs)] end,
    'from', to_char(fd, 'YYYY-MM-DD'), 'to', to_char(td, 'YYYY-MM-DD'), 'rows', ssales);
end $$;
revoke all on function public.appraisal_suburb_sales(text) from public, anon, authenticated;

-- 040's Market figures list, word for word in shape, through the reader (corrected values; sales filed from a comparable only when
-- Tim counts them, and "stored" counts the same sales)
create or replace function public.agent_market_sales_review() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare td date := (now() at time zone 'Pacific/Auckland')::date; fd date; res jsonb; n bigint;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  fd := (td - interval '12 months')::date;
  select count(*) into n from public.market_sales where not from_comps or past_year_in;
  with s as (select r.*, lower(public.ap_suburb_name(r.suburb)) k from public.sales_library_read('tim') r where r.sold_on >= fd and r.sold_on <= td and r.counts),
  keys as (select s.k, min(public.ap_suburb_name(s.suburb)) nm from s group by s.k),
  ar as (select keys.k, j.subs, array(select lower(z.sb) from unnest(j.subs) as z(sb)) lk
           from keys cross join lateral (select public.appraisal_joined_suburbs(keys.nm) subs) j),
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

-- ═══════════════ medians by kind, for reports (SL3 and the buyer area report) ═══════════════
-- the sales of these suburbs (lower case, as ap_suburb_name gives them) sold from p_from to p_to, through the reader: for each kind, how
-- many and the median price. Homes always get a median; sections and lifestyle blocks only with more than two sales (two or fewer are
-- listed instead, with no median); other kinds are counted and listed. A sale Tim left out (not a true market sale) is listed under
-- non_market, flagged, and is in no median; a sale filed from a comparable counts only when Tim counts it.
create function public.sales_medians(p_suburbs text[], p_from date, p_to date) returns jsonb
language sql stable security definer set search_path = public as $$
  with s as (select r.* from public.sales_library_read('prospects') r
     where r.counts and r.sold_on >= p_from and r.sold_on <= p_to and (p_suburbs is null or lower(public.ap_suburb_name(r.suburb)) = any (p_suburbs))),
  line as (select s.id, jsonb_strip_nulls(jsonb_build_object('id', s.id, 'address', s.address, 'suburb', s.suburb, 'sold_on', s.sold_on, 'price', s.price,
      'property_type', s.property_type, 'kind', s.kind, 'non_market', s.left_out)) j, s.kind, s.left_out, s.price, s.sold_on, s.address from s),
  k as (select kk.kind, count(l.id) filter (where not l.left_out) n,
      percentile_cont(0.5) within group (order by l.price) filter (where not l.left_out) med,
      coalesce(jsonb_agg(l.j order by l.sold_on desc, l.address collate "C", l.id) filter (where not l.left_out), '[]'::jsonb) sales
    from (values ('home'), ('section'), ('lifestyle'), ('other')) kk(kind) left join line l on l.kind = kk.kind group by kk.kind)
  select jsonb_build_object('from', p_from, 'to', p_to,
    'kinds', (select jsonb_object_agg(k.kind, jsonb_strip_nulls(jsonb_build_object('n', k.n,
        'median', case when k.n > 0 and (k.kind = 'home' or (k.kind in ('section', 'lifestyle') and k.n > 2)) then round(k.med) end,
        'sales', case when k.kind <> 'home' and not (k.kind in ('section', 'lifestyle') and k.n > 2) then k.sales end))) from k),
    'non_market', (select coalesce(jsonb_agg(l.j order by l.sold_on desc, l.address collate "C", l.id), '[]'::jsonb) from line l where l.left_out))
$$;
revoke all on function public.sales_medians(text[], date, date) from public, anon, authenticated;
-- Tim's screen and reports: by suburb (and the suburbs joined with it as one), or a suburb group, over a date range (the past 12 months
-- unless given)
create function public.agent_sales_medians(p_filter jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare f jsonb := case when jsonb_typeof(p_filter) = 'object' then p_filter else '{}'::jsonb end; td date := (now() at time zone 'Pacific/Auckland')::date; fd date; t2 date; subs text[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  fd := coalesce(public.appraisal_pack_date(f->'from', 'from'), (td - interval '12 months')::date); t2 := coalesce(public.appraisal_pack_date(f->'to', 'to'), td);
  if coalesce(f->>'group', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    select array(select lower(public.ap_suburb_name(u)) from unnest(g.suburbs) u) into subs from public.suburb_groups g where g.id = (f->>'group')::uuid;
    subs := coalesce(subs, '{}');
  elsif public.ap_suburb_name(f->>'suburb') <> '' then
    subs := array(select lower(z) from unnest(public.appraisal_joined_suburbs(f->>'suburb')) z);
  end if;
  return public.sales_medians(subs, fd, t2) || jsonb_build_object('suburbs', to_jsonb(subs));
end $$;
revoke all on function public.agent_sales_medians(jsonb) from public, anon;
grant execute on function public.agent_sales_medians(jsonb) to authenticated;

-- ═══════════════ what the later DwellHub agent data feed will send (not built: Tim, 2 December 2026) ═══════════════
-- each sale changed since p_since (the sale, or a correction that applies to it, made or cleared), with Tim's corrections applied and no
-- notes, private or visible. Internal: nothing calls it yet.
create function public.sales_export(p_since timestamptz default null) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', r.id, 'address', r.address, 'suburb', r.suburb, 'sold_on', r.sold_on, 'price', r.price,
      'method', nullif(r.method, ''), 'bedrooms', r.bedrooms, 'bathrooms', r.bathrooms, 'living_areas', r.living_areas, 'floor_m2', r.floor_m2, 'land_m2', r.land_m2,
      'days_to_sell', r.days_to_sell, 'listing_id', r.listing_id, 'property_type', r.property_type, 'kind', r.kind, 'non_market', r.left_out,
      'photos', r.photos, 'photos_earlier', r.photos_earlier, 'source', r.source, 'changed_at', r.changed_at)) order by r.changed_at, r.id), '[]'::jsonb)
    from public.sales_library_read('export') r where r.counts and (p_since is null or r.changed_at > p_since)
$$;
revoke all on function public.sales_export(timestamptz) from public, anon, authenticated;

-- ═══════════════ the photos: a private bucket, Tim only, nothing ever deleted ═══════════════
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('sales-library', 'sales-library', false, 15728640, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;
create policy sales_library_agent_read on storage.objects for select to authenticated using (bucket_id = 'sales-library' and public.is_agent());
create policy sales_library_agent_add on storage.objects for insert to authenticated with check (bucket_id = 'sales-library' and public.is_agent()
  and (storage.foldername(name))[1] = 'sales');


-- ═══════════════ a correction (internal): on the property for a fact about the home, on the sale for a fact about the sale ═══════════════
-- A fact about the home applies from this sale's date onward (earlier sales keep their own figures). p_value: the value (JSON null:
-- blank); a SQL null clears Tim's correction made on this sale (one made on an earlier sale still applies). Cleared ones are kept.
create function public.sales_correct_set(p_sale uuid, p_field text, p_value jsonb, p_note text, p_who text) returns void
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; k text; ps boolean := p_field in ('sold_on', 'price', 'method', 'days_to_sell', 'listing_id');
begin
  select * into r from public.market_sales where id = p_sale;
  if not found then raise exception 'That sale isn''t stored'; end if;
  k := coalesce(r.addr_key, 'sale:' || r.id::text);
  update public.sale_corrections set cleared_at = now(), cleared_by = p_who
   where cleared_at is null and field = p_field and ((ps and sale_id = r.id) or (not ps and sale_id is null and prop_key = k and sold_on = r.sold_on));
  if p_value is not null then
    insert into public.sale_corrections (prop_key, sale_id, sold_on, field, value, was, was_source, was_at, note, set_by)
      values (k, case when ps then r.id end, r.sold_on, p_field, p_value, to_jsonb(r)->p_field,
        coalesce(r.field_sources->p_field->>'source', r.source), coalesce((r.field_sources->p_field->>'at')::timestamptz, r.gathered_at), left(coalesce(p_note, ''), 1000), p_who);
  end if;
end $$;
revoke all on function public.sales_correct_set(uuid, text, jsonb, text, text) from public, anon, authenticated;

-- ═══════════════ filing one sale (internal) ═══════════════
-- p: { address, suburb, sold_on, price, method, bedrooms, bathrooms, living_areas, floor_m2, land_m2, days_to_sell, property_type,
-- listing_id, ref, source, gathered_at, photos: [{ path, position }], photos_earlier }. p_id: the sale to file into (a linked
-- comparable). p_mode: 'import' (REINZ and other imports), 'comp' (a comparable's lookup: fills blanks only), 'tim' (figures Tim typed on
-- a comparable: his corrections), 'backfill' (the migration: a new sale only). Returns { id, added, changed, corrected, notes }. Raises,
-- naming the field, when a value is wrong.
create function public.sales_file(p jsonb, p_source text, p_at timestamptz, p_id uuid default null, p_mode text default 'import') returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; n public.market_sales; hit boolean := false; sub text; dt date; pr integer; addr text; lid text; ref text; src text; at_ timestamptz;
  inc jsonb; fs jsonb; rj jsonb; k text; prev timestamptz; ch boolean := false; key text; ph jsonb := '[]'::jsonb; e jsonb; pth text; m jsonb; notes jsonb := '[]'::jsonb;
  earlier boolean; la numeric; added boolean := false; cur jsonb; newkey text; fixed boolean := false; who text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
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
  if not hit and lid is not null then select * into r from public.market_sales where listing_id = lid; hit := found; end if;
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
    if exists (select 1 from public.sale_removals x where x.restored_at is null and ((lid is not null and x.listing_id = lid)
         or (key is not null and x.addr_key = key and x.sold_on = dt)
         or (key is null and addr = '' and x.address = '' and x.sold_on = dt and x.price = pr and lower(public.ap_suburb_name(x.suburb)) = lower(public.ap_suburb_name(sub))))) then
      raise exception 'You removed this sale, so it isn''t filed again';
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

-- ═══════════════ the comparables ═══════════════
create function public.appraisal_comp_library() returns trigger
language plpgsql security definer set search_path = public as $$
declare x record; syncing boolean := coalesce(current_setting('app.sales_sync', true), '') = 'on'; res jsonb; p jsonb; md text; figs boolean;
begin
  -- a sent appraisal's comparables never change: left to 034's guard, which refuses it
  if exists (select 1 from public.appraisal_views v where v.id = new.appraisal_id and v.status = 'sent') then return new; end if;
  -- the sale was removed (the database clears the link): the comparable keeps its own figures, and nothing is filed again
  if tg_op = 'UPDATE' and old.sale_id is not null and new.sale_id is null then return new; end if;
  md := case when new.source = 'tim' then 'tim' else 'comp' end;
  figs := tg_op = 'INSERT' or new.suburb is distinct from old.suburb or new.sold_on is distinct from old.sold_on or new.price is distinct from old.price
    or new.method is distinct from old.method or new.bedrooms is distinct from old.bedrooms or new.bathrooms is distinct from old.bathrooms
    or new.living_areas is distinct from old.living_areas or new.floor_m2 is distinct from old.floor_m2 or new.land_m2 is distinct from old.land_m2
    or new.days_to_sell is distinct from old.days_to_sell or new.address is distinct from old.address or new.status is distinct from old.status;
  if new.sale_id is null then
    -- a sold comparable's lookup goes into the library (never linked: only picking from the library links). Its own figures never change.
    if figs and new.status = 'sold' and btrim(new.suburb) <> '' and new.sold_on is not null and new.price is not null then
      begin
        res := public.sales_file(jsonb_build_object('address', new.address, 'suburb', new.suburb, 'sold_on', new.sold_on, 'price', new.price, 'method', nullif(new.method, ''),
          'bedrooms', new.bedrooms, 'bathrooms', new.bathrooms, 'living_areas', new.living_areas, 'floor_m2', new.floor_m2, 'land_m2', new.land_m2,
          'days_to_sell', new.days_to_sell, 'ref', new.source_ref)
          || case when tg_op = 'UPDATE' then jsonb_build_object('correct', to_jsonb(array_remove(array[
               case when new.price is distinct from old.price then 'price' end, case when new.method is distinct from old.method then 'method' end,
               case when new.bedrooms is distinct from old.bedrooms then 'bedrooms' end, case when new.bathrooms is distinct from old.bathrooms then 'bathrooms' end,
               case when new.living_areas is distinct from old.living_areas then 'living_areas' end, case when new.floor_m2 is distinct from old.floor_m2 then 'floor_m2' end,
               case when new.land_m2 is distinct from old.land_m2 then 'land_m2' end, case when new.days_to_sell is distinct from old.days_to_sell then 'days_to_sell' end], null)))
             else '{}'::jsonb end,
          new.source, coalesce(new.gathered_at, now()), null, md);
        if (res->>'corrected')::boolean then perform public.sales_sync_comps(array[(res->>'id')::uuid], new.id); end if;
      exception when others then null;   -- a lookup the library can't take stays the comparable's own
      end;
    end if;
    return new;
  end if;
  if tg_op = 'UPDATE' and not syncing and old.sale_id is not distinct from new.sale_id and figs then
    -- newer figures for a linked comparable: a lookup fills the library's blanks; figures Tim typed are his corrections
    select jsonb_strip_nulls(jsonb_build_object(
      'price', case when new.price is distinct from old.price then new.price end, 'method', case when new.method is distinct from old.method then nullif(new.method, '') end,
      'bedrooms', case when new.bedrooms is distinct from old.bedrooms then new.bedrooms end, 'bathrooms', case when new.bathrooms is distinct from old.bathrooms then new.bathrooms end,
      'living_areas', case when new.living_areas is distinct from old.living_areas then new.living_areas end,
      'floor_m2', case when new.floor_m2 is distinct from old.floor_m2 then new.floor_m2 end, 'land_m2', case when new.land_m2 is distinct from old.land_m2 then new.land_m2 end,
      'days_to_sell', case when new.days_to_sell is distinct from old.days_to_sell then new.days_to_sell end)) into p;
    if p <> '{}'::jsonb then
      begin
        res := public.sales_file(p, new.source, coalesce(new.gathered_at, now()), new.sale_id, md);
        if (res->>'corrected')::boolean then perform public.sales_sync_comps(array[new.sale_id], new.id); end if;
      exception when others then null;
      end;
    end if;
  end if;
  -- a linked comparable's figures are the library's (Tim's corrections applied)
  select * into x from public.sales_library_read('tim', array[new.sale_id]);
  if found then
    new.suburb := left(x.suburb, 100); new.price := x.price; new.sold_on := x.sold_on; new.days_to_sell := x.days_to_sell;
    new.bedrooms := x.bedrooms; new.bathrooms := x.bathrooms; new.living_areas := x.living_areas; new.floor_m2 := x.floor_m2; new.land_m2 := x.land_m2;
    if public.appraisal_wording_problem(to_jsonb(coalesce(x.method, ''))) = '' then new.method := coalesce(x.method, ''); end if;
  end if;
  return new;
end $$;
revoke all on function public.appraisal_comp_library() from public, anon, authenticated;

-- after a correction or an import: the linked comparables of appraisals not yet sent take the library's figures again (p_except: the
-- comparable being written, which takes them itself)
create function public.sales_sync_comps(p_ids uuid[], p_except uuid default null) returns integer
language plpgsql security definer set search_path = public as $$
declare n int; was text := coalesce(current_setting('app.sales_sync', true), '');
begin
  perform set_config('app.sales_sync', 'on', true);
  update public.appraisal_comps c set updated_at = now() where c.sale_id = any (p_ids) and c.id is distinct from p_except
     and not exists (select 1 from public.appraisal_views v where v.id = c.appraisal_id and v.status = 'sent');
  get diagnostics n = row_count;
  perform set_config('app.sales_sync', was, true);
  return n;
end $$;
revoke all on function public.sales_sync_comps(uuid[], uuid) from public, anon, authenticated;
-- named to run before appraisal_comps_guard (034), which then checks the comparable as it will be stored
create trigger appraisal_comps_a_library before insert or update on public.appraisal_comps for each row execute function public.appraisal_comp_library();

-- Tim picks a comparable from the library: its figures come from there (and stay in step until the appraisal is sent)
create function public.agent_comp_from_sale(p_appraisal uuid, p_sale uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.appraisal_views; x record; cid uuid; pos int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into a from public.appraisal_views where id = p_appraisal;
  if not found then raise exception 'Appraisal not found'; end if;
  if a.status = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  select * into x from public.sales_library_read('tim', array[p_sale]);
  if not found then raise exception 'That sale isn''t stored'; end if;
  if length(btrim(coalesce(x.address, ''))) < 3 then raise exception 'That sale has no address, so it can''t be a comparable'; end if;
  select c.id into cid from public.appraisal_comps c where c.appraisal_id = p_appraisal and c.sale_id = p_sale;
  if found then raise exception 'That sale is already a comparable on this appraisal'; end if;
  select coalesce(max(position), 0) + 1 into pos from public.appraisal_comps where appraisal_id = p_appraisal;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, sale_id, source, gathered_at)
    values (p_appraisal, pos, 'sold', left(x.address, 300), left(x.suburb, 100), p_sale, x.source, x.gathered_at) returning id into cid;
  return jsonb_build_object('id', cid, 'appraisal_id', p_appraisal, 'sale_id', p_sale, 'position', pos);
end $$;
revoke all on function public.agent_comp_from_sale(uuid, uuid) from public, anon;
grant execute on function public.agent_comp_from_sale(uuid, uuid) to authenticated;

-- ═══════════════ the import entry point (SL2's weekend REINZ run calls this) ═══════════════
create function public.agent_sales_import(p_batch jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s jsonb; i int := 0; d_src text; d_at timestamptz; res jsonb; added int := 0; updated int := 0; same_ int := 0; skipped jsonb := '[]'::jsonb; notes jsonb := '[]'::jsonb;
  ids uuid[] := '{}'; ch uuid[] := '{}'; synced int;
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
    exception when others then skipped := skipped || jsonb_build_object('n', i, 'why', sqlerrm);
    end;
  end loop;
  synced := case when cardinality(ch) > 0 then public.sales_sync_comps(ch) else 0 end;
  return jsonb_build_object('added', added, 'updated', updated, 'unchanged', same_, 'skipped', skipped, 'notes', notes, 'ids', to_jsonb(ids), 'comps_updated', synced);
end $$;
revoke all on function public.agent_sales_import(jsonb) from public, anon;
grant execute on function public.agent_sales_import(jsonb) to authenticated;

-- ═══════════════ Tim's screen ═══════════════
-- the list: search (address or suburb), suburb group, dates, price and type; 50 at a time, newest first
create function public.agent_sales_library(p_filter jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare f jsonb := case when jsonb_typeof(p_filter) = 'object' then p_filter else '{}'::jsonb end; q text; grp uuid; subs text[]; fd date; td date; lo int; hi int; ty text;
  pg int; sz int := 50; tot bigint; rows_ jsonb; groups_ jsonb; types_ jsonb; stored bigint;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  q := lower(btrim(coalesce(f->>'q', '')));
  if coalesce(f->>'group', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    grp := (f->>'group')::uuid;
    select array(select lower(public.ap_suburb_name(u)) from unnest(g.suburbs) u) into subs from public.suburb_groups g where g.id = grp;
  end if;
  fd := public.appraisal_pack_date(f->'from', 'from'); td := public.appraisal_pack_date(f->'to', 'to');
  lo := public.appraisal_pack_num(f->'min', 0, 999999999, 'min')::integer; hi := public.appraisal_pack_num(f->'max', 0, 999999999, 'max')::integer;
  ty := lower(btrim(coalesce(f->>'type', '')));
  pg := greatest(0, coalesce(case when (f->>'page') ~ '^[0-9]{1,5}$' then (f->>'page')::int end, 0));
  select count(*) into stored from public.market_sales;
  with s as (select r.* from public.sales_library_read('tim') r
     where (q = '' or position(q in lower(r.address || ' ' || r.suburb)) > 0)
       and (grp is null or lower(public.ap_suburb_name(r.suburb)) = any (coalesce(subs, '{}')))
       and (fd is null or r.sold_on >= fd) and (td is null or r.sold_on <= td)
       and (lo is null or r.price >= lo) and (hi is null or r.price <= hi)
       and (ty = '' or (ty = 'homes' and r.home) or (ty = 'not_homes' and not r.home) or (ty = 'sections' and r.kind = 'section') or (ty = 'lifestyle' and r.kind = 'lifestyle')
            or (ty = 'other' and r.kind = 'other') or (ty not in ('homes', 'not_homes', 'sections', 'lifestyle', 'other') and lower(btrim(r.property_type)) = ty)))
  select (select count(*) from s),
    (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'address', t.address, 'suburb', t.suburb, 'sold_on', t.sold_on, 'price', t.price, 'method', t.method,
        'bedrooms', t.bedrooms, 'bathrooms', t.bathrooms, 'living_areas', t.living_areas, 'floor_m2', t.floor_m2, 'land_m2', t.land_m2, 'property_type', t.property_type,
        'home', t.home, 'kind', t.kind, 'left_out', t.left_out, 'source', t.source, 'property_id', t.property_id, 'photo', t.photos->0->>'path', 'photos_n', jsonb_array_length(t.photos),
        'photos_earlier', t.photos_earlier, 'from_comps', t.from_comps, 'past_year_in', t.past_year_in, 'corrected', (select coalesce(jsonb_agg(k order by k), '[]'::jsonb) from jsonb_object_keys(t.corrections) k),
        'notes_n', jsonb_array_length(t.notes)) order by t.sold_on desc, t.address collate "C", t.id), '[]'::jsonb)
       from (select * from s order by s.sold_on desc, s.address collate "C", s.id offset pg * sz limit sz) t)
    into tot, rows_;
  select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name) order by g.name collate "C", g.id), '[]'::jsonb) into groups_ from public.suburb_groups g;
  select coalesce(jsonb_agg(t order by t collate "C"), '[]'::jsonb) into types_ from (select distinct lower(btrim(property_type)) t from public.market_sales where btrim(property_type) <> '') q2;
  return jsonb_build_object('stored', stored, 'total', tot, 'page', pg, 'size', sz, 'rows', rows_, 'groups', groups_, 'types', types_);
end $$;
revoke all on function public.agent_sales_library(jsonb) from public, anon;
grant execute on function public.agent_sales_library(jsonb) to authenticated;

-- one sale in full: Tim's values, what REINZ said beside each correction, each field's source and date, the photos, every note, the
-- Property record, and the appraisals it is a comparable on
create function public.agent_sale_get(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare x record; j jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into x from public.sales_library_read('tim', array[p_id]);
  if not found then raise exception 'That sale isn''t stored'; end if;
  j := to_jsonb(x);
  j := j || jsonb_build_object('comps', (select coalesce(jsonb_agg(jsonb_build_object('appraisal_id', c.appraisal_id, 'comp_id', c.id, 'address', v.address, 'status', v.status) order by v.created_at, c.id), '[]'::jsonb)
    from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where c.sale_id = p_id));
  return j;
end $$;
revoke all on function public.agent_sale_get(uuid) from public, anon;
grant execute on function public.agent_sale_get(uuid) to authenticated;

-- a correction: any field. p_value is Tim's value ("" or JSON null: blank, where a field may be blank); a SQL null clears his
-- correction made on this sale. Facts about the home apply to this sale and later sales of the property; facts about the sale, to
-- this sale.
create function public.agent_sale_correct(p_id uuid, p_field text, p_value jsonb, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales; v jsonb; who text := left(coalesce(auth.jwt()->>'email', 'agent'), 254); ids uuid[]; nv numeric;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_field is null or p_field not in ('address', 'suburb', 'sold_on', 'price', 'method', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'days_to_sell', 'listing_id', 'property_type') then
    raise exception 'That field can''t be corrected';
  end if;
  if length(coalesce(p_note, '')) > 1000 then raise exception 'That note is too long'; end if;
  select * into r from public.market_sales where id = p_id;
  if not found then raise exception 'That sale isn''t stored'; end if;
  if p_value is not null then
    if p_field in ('price', 'bedrooms', 'living_areas', 'days_to_sell') then
      nv := public.appraisal_pack_num(p_value, 0, 999999999, 'That');
      if nv is not null and nv <> round(nv) then raise exception 'That must be a whole number'; end if;
    end if;
    v := case
      when p_field = 'address' then to_jsonb(nullif(btrim(regexp_replace(coalesce(public.appraisal_pack_text(p_value, 300), ''), '\s+', ' ', 'g')), ''))
      when p_field = 'suburb' then to_jsonb(public.appraisal_pack_text(p_value, 100))
      when p_field = 'method' then to_jsonb(coalesce(public.appraisal_pack_text(p_value, 100), ''))
      when p_field = 'property_type' then to_jsonb(coalesce(public.appraisal_pack_text(p_value, 60), ''))
      when p_field = 'listing_id' then to_jsonb(public.appraisal_pack_text(p_value, 200))
      when p_field = 'sold_on' then to_jsonb(public.appraisal_pack_date(p_value, 'The date sold'))
      when p_field = 'price' then to_jsonb(public.appraisal_pack_num(p_value, 1, 999999999, 'The price')::integer)
      when p_field = 'bedrooms' then to_jsonb(public.appraisal_pack_num(p_value, 0, 50, 'Bedrooms')::integer)
      when p_field = 'bathrooms' then to_jsonb(round(public.appraisal_pack_num(p_value, 0, 50, 'Bathrooms'), 1))
      when p_field = 'living_areas' then to_jsonb(public.appraisal_pack_num(p_value, 0, 9, 'Living areas')::integer)
      when p_field = 'floor_m2' then to_jsonb(round(public.appraisal_pack_num(p_value, 0.1, 99999, 'The floor area'), 1))
      when p_field = 'land_m2' then to_jsonb(round(public.appraisal_pack_num(p_value, 0.1, 99999999, 'The land area'), 1))
      when p_field = 'days_to_sell' then to_jsonb(public.appraisal_pack_num(p_value, 0, 3650, 'Days to sell')::integer)
    end;
    v := coalesce(v, 'null'::jsonb);
    if p_field in ('suburb', 'sold_on', 'price') and v = 'null'::jsonb then raise exception 'A sale always has its suburb, date and price'; end if;
    if p_field = 'address' and v <> 'null'::jsonb and length(v #>> '{}') < 3 then raise exception 'That address is too short'; end if;
  end if;
  perform public.sales_correct_set(r.id, p_field, v, p_note, who);
  -- every sale of this property shows it, and its comparables on appraisals not yet sent follow
  select array_agg(ms.id) into ids from public.market_sales ms where coalesce(ms.addr_key, 'sale:' || ms.id::text) = coalesce(r.addr_key, 'sale:' || r.id::text);
  perform public.sales_sync_comps(coalesce(ids, '{}'));
  return public.agent_sale_get(p_id);
end $$;
revoke all on function public.agent_sale_correct(uuid, text, jsonb, text) from public, anon;
grant execute on function public.agent_sale_correct(uuid, text, jsonb, text) to authenticated;

-- a sale filed from a comparable counts in the past year's sales only when Tim says so
create function public.agent_sale_past_year(p_id uuid, p_in boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.market_sales;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_in is null then raise exception 'Say whether to count it'; end if;
  update public.market_sales set past_year_in = p_in where id = p_id and from_comps returning * into r;
  if not found then raise exception 'Only a sale filed from a comparable needs this'; end if;
  return jsonb_build_object('id', r.id, 'past_year_in', r.past_year_in);
end $$;
revoke all on function public.agent_sale_past_year(uuid, boolean) from public, anon;
grant execute on function public.agent_sale_past_year(uuid, boolean) to authenticated;

-- the sales Tim removed, and letting one back in (the next import or lookup may then file it again)
create function public.agent_sales_removed() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'address', x.address, 'suburb', x.suburb, 'sold_on', x.sold_on, 'price', x.price, 'listing_id', x.listing_id,
      'removed_at', x.removed_at) order by x.removed_at desc, x.id), '[]'::jsonb) from public.sale_removals x where x.restored_at is null);
end $$;
create function public.agent_sale_restore(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare x public.sale_removals;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.sale_removals set restored_at = now(), restored_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id = p_id and restored_at is null returning * into x;
  if not found then raise exception 'That sale isn''t on the removed list'; end if;
  return jsonb_build_object('id', x.id, 'restored_at', x.restored_at);
end $$;
revoke all on function public.agent_sales_removed(), public.agent_sale_restore(uuid) from public, anon;
grant execute on function public.agent_sales_removed(), public.agent_sale_restore(uuid) to authenticated;

create function public.agent_property_note_add(p_sale uuid, p_body text, p_audience text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k text; n public.property_notes;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_audience, '') not in ('private', 'prospects') then raise exception 'Choose who can see this note'; end if;
  if length(btrim(coalesce(p_body, ''))) = 0 then raise exception 'Write the note first'; end if;
  if length(p_body) > 4000 then raise exception 'That note is too long'; end if;
  select coalesce(addr_key, 'sale:' || id::text) into k from public.market_sales where id = p_sale;
  if not found then raise exception 'That sale isn''t stored'; end if;
  insert into public.property_notes (prop_key, body, audience, created_by) values (k, btrim(p_body), p_audience, left(coalesce(auth.jwt()->>'email', 'agent'), 254)) returning * into n;
  return jsonb_build_object('id', n.id, 'body', n.body, 'audience', n.audience, 'created_at', n.created_at);
end $$;
create function public.agent_property_note_set(p_id uuid, p_body text, p_audience text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n public.property_notes;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_audience is not null and p_audience not in ('private', 'prospects') then raise exception 'Choose who can see this note'; end if;
  if p_body is not null and length(btrim(p_body)) = 0 then raise exception 'Write the note first'; end if;
  if length(coalesce(p_body, '')) > 4000 then raise exception 'That note is too long'; end if;
  update public.property_notes set body = coalesce(btrim(p_body), body), audience = coalesce(p_audience, audience) where id = p_id and removed_at is null returning * into n;
  if not found then raise exception 'That note isn''t there'; end if;
  return jsonb_build_object('id', n.id, 'body', n.body, 'audience', n.audience, 'updated_at', n.updated_at);
end $$;
create function public.agent_property_note_remove(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n public.property_notes;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.property_notes set removed_at = now(), removed_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id = p_id and removed_at is null returning * into n;
  if not found then raise exception 'That note isn''t there'; end if;
  return jsonb_build_object('id', n.id, 'removed_at', n.removed_at);
end $$;
revoke all on function public.agent_property_note_add(uuid, text, text), public.agent_property_note_set(uuid, text, text), public.agent_property_note_remove(uuid) from public, anon;
grant execute on function public.agent_property_note_add(uuid, text, text), public.agent_property_note_set(uuid, text, text), public.agent_property_note_remove(uuid) to authenticated;


-- ═══════════════ 034's market import, replaced: its sales go through sales_file ═══════════════
-- The same arguments and result ({ months_added, months_updated, sales_added, sales_updated, skipped }); the months are 034's word for
-- word.
create or replace function public.agent_market_import(p_pack jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m jsonb; s jsonb; i int := 0; d_at timestamptz; d_url text; ma int := 0; mu int := 0; sa int := 0; su int := 0; skipped jsonb := '[]'::jsonb;
  v_area text; mon date; v_bands jsonb; b jsonb; at_ timestamptz; x record; ref text; sub text; dt date; pr integer; addr text; ex_id uuid; ex_at timestamptz;
  res jsonb; ch uuid[] := '{}';
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_pack is null or jsonb_typeof(p_pack) <> 'object' or p_pack->>'format' is distinct from 'mre.market/1' then
    raise exception 'That isn''t a market pack (format mre.market/1)';
  end if;
  if length(p_pack::text) > 3000000 then raise exception 'That pack is too big to import at once'; end if;
  if jsonb_typeof(coalesce(p_pack->'months', '[]')) <> 'array' or jsonb_typeof(coalesce(p_pack->'sales', '[]')) <> 'array' then raise exception 'months and sales must be lists'; end if;
  if jsonb_array_length(coalesce(p_pack->'months', '[]')) > 400 or jsonb_array_length(coalesce(p_pack->'sales', '[]')) > 5000 then raise exception 'At most 400 months and 5,000 sales in one pack'; end if;
  d_at := coalesce(public.appraisal_pack_ts(p_pack->'gathered_at'), now());
  d_url := public.appraisal_pack_url(p_pack->'url');
  for m in select value from jsonb_array_elements(coalesce(p_pack->'months', '[]')) loop
    i := i + 1;
    begin
      if jsonb_typeof(m) <> 'object' then raise exception 'not a month'; end if;
      v_area := regexp_replace(coalesce(public.appraisal_pack_text(m->'area', 100), ''), '\s+', ' ', 'g');
      if v_area = '' then raise exception 'no area'; end if;
      mon := date_trunc('month', public.appraisal_pack_date(m->'month', 'month'))::date;
      if mon is null then raise exception 'no month'; end if;
      select public.appraisal_pack_num(m->'median', 1, 999999999, 'median')::integer as median, public.appraisal_pack_num(m->'lower_quartile', 1, 999999999, 'lower_quartile')::integer as lq,
        public.appraisal_pack_num(m->'upper_quartile', 1, 999999999, 'upper_quartile')::integer as uq, public.appraisal_pack_num(m->'sales', 0, 1000000, 'sales')::integer as sales,
        public.appraisal_pack_num(m->'days_to_sell', 0, 3650, 'days_to_sell')::integer as days into x;
      if x.lq is not null and x.median is not null and x.lq > x.median then raise exception 'the lower quartile is above the median'; end if;
      if x.uq is not null and x.median is not null and x.uq < x.median then raise exception 'the upper quartile is below the median'; end if;
      v_bands := '[]'::jsonb;
      if jsonb_typeof(m->'bands') = 'array' then
        for b in select value from jsonb_array_elements(m->'bands') limit 40 loop
          if jsonb_typeof(b) <> 'object' then raise exception 'a price band must have from, to and count'; end if;
          v_bands := v_bands || jsonb_strip_nulls(jsonb_build_object('from', public.appraisal_pack_num(b->'from', 0, 999999999, 'a band''s from')::integer,
            'to', public.appraisal_pack_num(b->'to', 0, 999999999, 'a band''s to')::integer, 'count', coalesce(public.appraisal_pack_num(b->'count', 0, 1000000, 'a band''s count')::integer, 0)));
        end loop;
      end if;
      at_ := coalesce(public.appraisal_pack_ts(m->'gathered_at'), d_at);
      select id, gathered_at into ex_id, ex_at from public.market_months where market_months.area = v_area and market_months.month = mon;
      if found then
        if at_ >= ex_at then
          update public.market_months set median = coalesce(x.median, median), lower_quartile = coalesce(x.lq, lower_quartile), upper_quartile = coalesce(x.uq, upper_quartile),
            sales = coalesce(x.sales, sales), days_to_sell = coalesce(x.days, days_to_sell), bands = case when jsonb_array_length(v_bands) > 0 then v_bands else market_months.bands end,
            source_url = coalesce(public.appraisal_pack_url(m->'url'), d_url, source_url), gathered_at = at_ where id = ex_id;
          mu := mu + 1;
        end if;
      else
        insert into public.market_months (area, month, median, lower_quartile, upper_quartile, sales, days_to_sell, bands, source_url, gathered_at)
          values (v_area, mon, x.median, x.lq, x.uq, x.sales, x.days, v_bands, coalesce(public.appraisal_pack_url(m->'url'), d_url), at_);
        ma := ma + 1;
      end if;
    exception when others then skipped := skipped || jsonb_build_object('n', i, 'what', 'month', 'why', sqlerrm);
    end;
  end loop;
  i := 0;
  -- 054: each sale filed by sales_file (as agent_sales_import files one): a stored sale's suburb, address (once it has one) and date never
  -- change, each field keeps its source and date, and Tim's corrections, notes and switches are never touched
  for s in select value from jsonb_array_elements(coalesce(p_pack->'sales', '[]')) loop
    i := i + 1;
    begin
      if jsonb_typeof(s) <> 'object' then raise exception 'not a sale'; end if;
      sub := regexp_replace(coalesce(public.appraisal_pack_text(s->'suburb', 100), ''), '\s+', ' ', 'g');
      dt := public.appraisal_pack_date(s->'sold_on', 'sold_on');
      pr := public.appraisal_pack_num(s->'price', 1, 999999999, 'price')::integer;
      if sub = '' or dt is null or pr is null then raise exception 'a sale needs its suburb, sold_on and price'; end if;
      res := public.sales_file(s - 'source', 'reinz', coalesce(public.appraisal_pack_ts(s->'gathered_at'), d_at), null, 'import');
      if (res->>'added')::boolean then sa := sa + 1; else su := su + 1; if (res->>'changed')::boolean then ch := ch || (res->>'id')::uuid; end if; end if;
    exception when others then skipped := skipped || jsonb_build_object('n', i, 'what', 'sale', 'why', sqlerrm);
    end;
  end loop;
  if cardinality(ch) > 0 then perform public.sales_sync_comps(ch); end if;
  return jsonb_build_object('months_added', ma, 'months_updated', mu, 'sales_added', sa, 'sales_updated', su, 'skipped', skipped);
end $$;
revoke all on function public.agent_market_import(jsonb) from public, anon;
grant execute on function public.agent_market_import(jsonb) to authenticated;

-- ═══════════════ the lookups already on appraisals go into the library ═══════════════
-- every sold comparable with a suburb, date and price, on any appraisal: a sale not in the library yet is added, marked as filed from a
-- comparable (so the past year's sales don't count it unless Tim says). Nothing else changes: no comparable is written or linked, and a
-- sale already stored is left exactly as it is.
do $fill$
declare c public.appraisal_comps;
begin
  for c in select cc.* from public.appraisal_comps cc where cc.status = 'sold' and btrim(cc.suburb) <> '' and cc.sold_on is not null and cc.price is not null
            order by cc.created_at, cc.id loop
    begin
      perform public.sales_file(jsonb_build_object('address', c.address, 'suburb', c.suburb, 'sold_on', c.sold_on, 'price', c.price, 'method', nullif(c.method, ''),
        'bedrooms', c.bedrooms, 'bathrooms', c.bathrooms, 'living_areas', c.living_areas, 'floor_m2', c.floor_m2, 'land_m2', c.land_m2, 'days_to_sell', c.days_to_sell,
        'ref', c.source_ref), c.source, coalesce(c.gathered_at, c.updated_at), null, 'backfill');
    exception when others then null;
    end;
  end loop;
end $fill$;

-- ═══════════════ storage watch ═══════════════
create table public.storage_watch_settings (
  id boolean primary key default true check (id),
  plan text not null default 'Supabase Pro' check (length(plan) between 1 and 60),
  db_limit_bytes bigint not null default 8589934592 check (db_limit_bytes > 0),            -- 8 GB database disk included in Pro
  storage_limit_bytes bigint not null default 107374182400 check (storage_limit_bytes > 0), -- 100 GB file storage included in Pro
  alert_pct integer not null default 80 check (alert_pct between 1 and 100),
  note text not null default 'Assumed: the Supabase Pro plan''s included 8 GB database disk and 100 GB file storage (read 2 December 2026). Change them if the plan changes.' check (length(note) <= 500),
  updated_at timestamptz not null default now(),
  updated_by text check (length(updated_by) <= 254)
);
insert into public.storage_watch_settings (id) values (true) on conflict (id) do nothing;
create table public.storage_alerts (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('database', 'storage')),
  used_bytes bigint not null,
  limit_bytes bigint not null,
  pct numeric(6,1) not null,
  raised_at timestamptz not null default now(),
  seen_at timestamptz,
  seen_by text check (length(seen_by) <= 254)
);
create unique index storage_alerts_open_idx on public.storage_alerts (kind) where seen_at is null;
alter table public.storage_watch_settings enable row level security;
alter table public.storage_alerts enable row level security;
create policy storage_watch_settings_agent_read on public.storage_watch_settings for select to authenticated using (public.is_agent());
create policy storage_alerts_agent_read on public.storage_alerts for select to authenticated using (public.is_agent());
revoke all on public.storage_watch_settings, public.storage_alerts from anon;
revoke insert, update, delete, truncate, trigger, references on public.storage_watch_settings, public.storage_alerts from authenticated;

-- what is used now, against the limits Tim keeps (internal)
create function public.storage_usage() returns jsonb
language plpgsql stable security definer set search_path = public, storage as $$
declare st public.storage_watch_settings; db bigint; fb bigint; bk jsonb;
begin
  select * into st from public.storage_watch_settings where id;
  db := pg_database_size(current_database());
  select coalesce(sum(coalesce((o.metadata->>'size')::bigint, 0)), 0) into fb from storage.objects o;
  select coalesce(jsonb_agg(jsonb_build_object('bucket', q.b, 'bytes', q.n, 'files', q.f) order by q.n desc, q.b), '[]'::jsonb) into bk
    from (select o.bucket_id b, sum(coalesce((o.metadata->>'size')::bigint, 0)) n, count(*) f from storage.objects o group by o.bucket_id) q;
  return jsonb_build_object('plan', st.plan, 'alert_pct', st.alert_pct, 'note', st.note,
    'database', jsonb_build_object('used', db, 'limit', st.db_limit_bytes, 'pct', round(100.0 * db / st.db_limit_bytes, 1)),
    'storage', jsonb_build_object('used', fb, 'limit', st.storage_limit_bytes, 'pct', round(100.0 * fb / st.storage_limit_bytes, 1), 'buckets', bk));
end $$;
revoke all on function public.storage_usage() from public, anon, authenticated;

-- the daily check: an alert for Needs you when either passes Tim's level, one open alert per kind; once Tim ticks one Done, that kind is
-- raised again at most once a week while it stays over
create function public.storage_watch_check() returns jsonb
language plpgsql security definer set search_path = public as $$
declare u jsonb := public.storage_usage(); k text; raised jsonb := '[]'::jsonb;
begin
  foreach k in array array['database', 'storage'] loop
    if (u->k->>'pct')::numeric >= (u->>'alert_pct')::numeric
       and not exists (select 1 from public.storage_alerts a where a.kind = k and (a.seen_at is null or a.raised_at > now() - interval '7 days')) then
      insert into public.storage_alerts (kind, used_bytes, limit_bytes, pct) values (k, (u->k->>'used')::bigint, (u->k->>'limit')::bigint, least((u->k->>'pct')::numeric, 99999)) on conflict do nothing;
      raised := raised || to_jsonb(k);
    end if;
  end loop;
  return u || jsonb_build_object('raised', raised);
end $$;
revoke all on function public.storage_watch_check() from public, anon, authenticated;

create function public.agent_storage_watch() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return public.storage_usage() || jsonb_build_object('alerts', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'used', a.used_bytes, 'limit', a.limit_bytes,
    'pct', a.pct, 'raised_at', a.raised_at) order by a.raised_at), '[]'::jsonb) from public.storage_alerts a where a.seen_at is null));
end $$;
create function public.agent_storage_alert_seen(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.storage_alerts;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.storage_alerts set seen_at = now(), seen_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id = p_id and seen_at is null returning * into a;
  if not found then raise exception 'That alert is already done'; end if;
  return jsonb_build_object('id', a.id, 'seen_at', a.seen_at);
end $$;
create function public.agent_storage_settings_save(p_plan text, p_db_gb numeric, p_storage_gb numeric, p_alert_pct integer) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_db_gb is not null and (p_db_gb <= 0 or p_db_gb > 100000) then raise exception 'The database limit must be more than 0 GB'; end if;
  if p_storage_gb is not null and (p_storage_gb <= 0 or p_storage_gb > 1000000) then raise exception 'The file storage limit must be more than 0 GB'; end if;
  if p_alert_pct is not null and (p_alert_pct < 1 or p_alert_pct > 100) then raise exception 'The alert level must be 1 to 100 per cent'; end if;
  update public.storage_watch_settings set plan = coalesce(nullif(btrim(p_plan), ''), plan), db_limit_bytes = coalesce(round(p_db_gb * 1073741824)::bigint, db_limit_bytes),
      storage_limit_bytes = coalesce(round(p_storage_gb * 1073741824)::bigint, storage_limit_bytes), alert_pct = coalesce(p_alert_pct, alert_pct),
      note = case when p_plan is null and p_db_gb is null and p_storage_gb is null then note else 'Set by you.' end,
      updated_at = now(), updated_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254) where id;
  return public.agent_storage_watch();
end $$;
revoke all on function public.agent_storage_watch(), public.agent_storage_alert_seen(uuid), public.agent_storage_settings_save(text, numeric, numeric, integer) from public, anon;
grant execute on function public.agent_storage_watch(), public.agent_storage_alert_seen(uuid), public.agent_storage_settings_save(text, numeric, numeric, integer) to authenticated;

-- daily at 19:41 UTC (8:41am in New Zealand in summer): database only, no secret, nothing sent anywhere
select cron.unschedule(jobid) from cron.job where jobname = 'storage-watch';
select cron.schedule('storage-watch', '41 19 * * *', $cron$select public.storage_watch_check()$cron$);
