-- A local PostgreSQL stand-in for migration 068's rollback test (tests/sales-report-rollback.js). LOCAL PostgreSQL ONLY, NEVER the live
-- project (live has all of this already). Run on the leads stand-in chain to 063 (tests/person-files-rollback.sql says how it is built:
-- tests/leads-standin.sql's chain, then 058, 059, 060, tests/several-leads-standin.sql, 061 and 063), then this file, then the block.
-- That chain has the people and leads side; this adds what 068 reads from the appraisal and Sales library side, at its LIVE definition,
-- read with SELECTs on pg_catalog on 17 December 2026 (nothing was written to the live project):
--   tables market_sales, sale_corrections, suburb_groups, site_profile, header_clips, tim_reviews with every live column, default,
--   check and index 068 relies on (no Row Level Security: the block runs as the table owner, as the service role does);
--   functions word for word (md5 of pg_get_functiondef equal to live): sales_addr_key, sales_suburb_norm, ap_suburb_name, ap_is_home,
--   sales_kind, sales_library_read, site_channel_value_ok, site_profile_public.
-- And one invented site_profile row (live has Tim's own). Invented data only: the block adds its own sales, clips and reviews.
-- (fifth review) And, at the end, live's triggers on those tables with their functions word for word (market_sales_keep refuses a
-- delete unless an agent is signed in, guard_header_clip takes a clip only once its file is in storage, and the rest), so a refusal on
-- live shows here first. Build: createdb from the chain to 063, then psql -v ON_ERROR_STOP=1 -f this file.

create or replace function public.ap_suburb_name(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(coalesce(t, ''), '[ \t\n\r\f\v ]+', ' ', 'g'), ' ')
$$;

create or replace function public.sales_addr_key(p_address text, p_suburb text) returns text language plpgsql immutable security definer set search_path = public as $$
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

create or replace function public.sales_suburb_norm(t text) returns text language sql immutable set search_path = public as $$
  select coalesce(public.appraisal_addr_parts('1 x, ' || coalesce(t, ''))->>'suburb', '')
$$;

create or replace function public.ap_is_home(t text) returns boolean
language sql immutable set search_path = public as $function$
  -- an office counts as not a home only when the type is an office ("office", "offices", "office building"), never "dwelling with home
  -- office"; "commercial office" is out as commercial. Mixed use and retirement village units count as homes for now.
  -- 064: livestock ("Livestock - Finishing", "Livestock") is a farm, not a home (Tim, 16 December 2026: "Yes, farms are not homes").
  select lower(public.ap_suburb_name(t)) !~ '\m(lifestyle|sections?|land|farmland|farms?|farmlet|livestock|grazing|dairy|horticultur[a-z]*|forestry|orchards?|vineyards?|rural|commercial|industrial|retail|business|hospitality|carparks?|car ?parks?|vacant)\M'
     and lower(public.ap_suburb_name(t)) !~ '^offices?( (building|block|space|suite|premises))?$'
$function$;

create or replace function public.sales_kind(t text) returns text language sql immutable set search_path = public as $$
  select case when public.ap_is_home(t) then 'home'
    when lower(public.ap_suburb_name(t)) ~ '\mlifestyle\M' then 'lifestyle'
    when lower(public.ap_suburb_name(t)) ~ '\m(sections?|bare land|land|vacant)\M' and lower(public.ap_suburb_name(t)) !~ '\m(farm|farmland|rural|commercial|industrial|retail|grazing|dairy)\M' then 'section'
    else 'other' end
$$;


create table public.market_sales (
  id uuid primary key default gen_random_uuid(),
  suburb text not null check (length(btrim(suburb)) between 1 and 100),
  sold_on date not null,
  price integer not null check (price > 0 and price < 1000000000),
  address text not null default '' check (length(address) <= 300),
  bedrooms integer check (bedrooms between 0 and 50),
  bathrooms numeric(4,1) check (bathrooms between 0 and 50),
  floor_m2 numeric(10,1) check (floor_m2 > 0 and floor_m2 < 100000),
  land_m2 numeric(12,1) check (land_m2 > 0 and land_m2 < 100000000),
  property_type text not null default '' check (length(property_type) <= 60),
  days_to_sell integer check (days_to_sell between 0 and 3650),
  source text not null default 'reinz' check (source in ('reinz', 'relab', 'listing', 'tim', 'other')),
  source_ref text check (length(source_ref) between 1 and 200),
  gathered_at timestamptz not null default now(),
  left_out boolean not null default false,
  left_out_by text check (length(left_out_by) <= 254),
  left_out_at timestamptz,
  method text not null default '' check (length(method) <= 100),
  living_areas smallint check (living_areas between 0 and 9),
  listing_id text check (length(btrim(listing_id)) between 1 and 200),
  photos jsonb not null default '[]'::jsonb check (jsonb_typeof(photos) = 'array' and jsonb_array_length(photos) <= 10),
  photos_earlier boolean not null default false,
  field_sources jsonb not null default '{}'::jsonb check (jsonb_typeof(field_sources) = 'object'),
  from_comps boolean not null default false,
  past_year_in boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  addr_key text generated always as (public.sales_addr_key(address, suburb)) stored,
  unique (source, source_ref)
);
create index market_sales_key_idx on public.market_sales (addr_key, sold_on);
create unique index market_sales_listing_idx on public.market_sales (listing_id) where listing_id is not null;
create index market_sales_sold_idx on public.market_sales (sold_on);
create index market_sales_suburb_idx on public.market_sales (suburb, sold_on);

create table public.sale_corrections (
  id uuid primary key default gen_random_uuid(),
  prop_key text not null check (length(prop_key) between 1 and 400),
  sale_id uuid,
  sold_on date not null,
  field text not null check (field in ('address', 'suburb', 'sold_on', 'price', 'method', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'days_to_sell', 'listing_id', 'property_type')),
  value jsonb not null, was jsonb, was_source text, was_at timestamptz,
  note text not null default '' check (length(note) <= 1000),
  set_by text not null check (length(set_by) <= 254),
  set_at timestamptz not null default now(),
  cleared_at timestamptz, cleared_by text check (length(cleared_by) <= 254),
  updated_at timestamptz not null default now(),
  check ((field in ('sold_on', 'price', 'method', 'days_to_sell', 'listing_id')) = (sale_id is not null))
);
create unique index sale_corrections_one_idx on public.sale_corrections (prop_key, coalesce(sale_id, '00000000-0000-0000-0000-000000000000'::uuid), field, sold_on) where cleared_at is null;

create table public.suburb_groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 120),
  kind text not null default 'never_mix' check (kind = 'never_mix'),
  suburbs text[] not null check (cardinality(suburbs) between 1 and 40),
  note text not null default '' check (length(note) <= 1000),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  mode text not null default 'never_mix' check (mode in ('never_mix', 'case_by_case', 'one_suburb'))
);

create table public.site_profile (
  id boolean primary key default true check (id),
  name text not null default '' check (length(name) <= 80),
  licence text not null default '' check (length(licence) <= 160),
  phone text not null default '' check (length(phone) <= 30),
  email text not null default '' check (length(email) <= 254),
  photo_path text check (photo_path is null or photo_path ~ '^profile/[A-Za-z0-9._-]{1,80}$'),
  about jsonb not null default '{}'::jsonb check (jsonb_typeof(about) = 'object' and length(about::text) <= 20000),
  channels jsonb not null default '[]'::jsonb check (jsonb_typeof(channels) = 'array' and jsonb_array_length(channels) <= 12),
  updated_by text, updated_at timestamptz not null default now()
);

create table public.header_clips (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 1 and 120),
  asset_ref text check (asset_ref ~ '^[0-9]{1,20}$'),
  credit text not null default 'DunedinNZ' check (length(btrim(credit)) between 1 and 120),
  bucket text not null default 'header-library' check (bucket = 'header-library'),
  path text not null unique check (path ~ '^clips/[A-Za-z0-9._-]{1,200}$'),
  still_path text unique check (still_path ~ '^stills/[A-Za-z0-9._-]{1,200}$'),
  file_name text not null default '' check (length(file_name) <= 200),
  mime_type text, size_bytes bigint, still_mime text,
  sort_order integer not null default 0,
  is_default boolean not null default false,
  archived_at timestamptz,
  created_by text not null default coalesce(auth.jwt()->>'email', ''),
  created_at timestamptz not null default now(),
  check (not (is_default and archived_at is not null))
);
create unique index header_clips_one_default on public.header_clips ((true)) where is_default;

create table public.tim_reviews (
  id uuid primary key default gen_random_uuid(),
  source text not null default 'google' check (source = 'google'),
  profile text not null check (profile = 'Tim McGuire'),
  ref text not null check (length(ref) between 1 and 400),
  reviewer text not null check (reviewer ~ '^[[:alpha:]][[:alpha:]''-]{0,29}\.?( [[:alpha:]]\.?)?$'),
  rating smallint not null check (rating between 1 and 5),
  reviewed_on date not null,
  body text not null default '' check (length(body) <= 4000),
  url text check (url ~ '^https://[^[:space:]]+$' and length(url) <= 1000),
  ticked boolean not null default false, ticked_at timestamptz, ticked_by text,
  removed_at timestamptz,
  gathered_at timestamptz not null,
  imported_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique (source, ref)
);


create or replace function public.sales_library_read(p_audience text, p_ids uuid[] default null) returns table (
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

create or replace function public.site_channel_value_ok(p_key text, p_value text) returns boolean language sql immutable set search_path = public as $$
  select case p_key
    when 'whatsapp' then p_value ~ '^\+?[0-9 ]{8,20}$'
    when 'signal' then p_value ~ '^\+?[0-9 ]{8,20}$'
    when 'messenger' then p_value ~ '^[A-Za-z0-9.]{3,50}$'
    when 'telegram' then p_value ~ '^[A-Za-z][A-Za-z0-9_]{4,31}$'
    when 'discord' then p_value ~ '^[A-Za-z0-9-]{2,32}$'
    else coalesce(p_value, '') = '' end
$$;

create or replace function public.site_profile_public() returns jsonb
language sql stable security definer set search_path = public as $$
  -- off means off (Tim, 28 November 2026): the phone only while Call or Text is on, the email only while Email is on
  select jsonb_build_object('name', s.name, 'licence', s.licence,
    'phone', case when exists (select 1 from jsonb_array_elements(s.channels) c where c->>'key' in ('call', 'text') and coalesce((c->>'on')::boolean, false)) then s.phone else '' end,
    'email', case when exists (select 1 from jsonb_array_elements(s.channels) c where c->>'key' = 'email' and coalesce((c->>'on')::boolean, false)) then s.email else '' end,
    'photo_path', s.photo_path, 'about', s.about,
    'channels', coalesce((select jsonb_agg(jsonb_build_object('key', e->>'key', 'value', coalesce(e->>'value', '')) order by o) from jsonb_array_elements(s.channels) with ordinality as x(e, o)
      where coalesce((e->>'on')::boolean, false)
        and case e->>'key' when 'call' then s.phone <> '' when 'text' then s.phone <> '' when 'email' then s.email <> '' when 'form' then true
          else coalesce(e->>'value', '') <> '' and public.site_channel_value_ok(e->>'key', e->>'value') end), '[]'::jsonb))
  from public.site_profile s where s.id
$$;


-- the invented profile (live has Tim's own): call and email on, an about for Tim
insert into public.site_profile (id, name, licence, phone, email, about, channels) values (true, 'Rb Agent', 'Licensed under the REAA 2008 (RB)', '021 000 0000',
  'rb-agent@example.com', '{"tim":{"heading":"About Rb","body":"Rb has sold homes in Rbvale for years."}}',
  '[{"key":"call","on":true},{"key":"text","on":true},{"key":"email","on":true}]');


-- ═══ (fifth review) live's triggers on the tables 068 and its block write, so a trigger that refuses on live refuses here too ═══
-- Read on live with SELECTs only (pg_get_triggerdef, pg_get_functiondef) on 17 December 2026. Every trigger on a table the block writes
-- (market_sales, sale_corrections, suburb_groups, header_clips, tim_reviews, offer_hits and the people and leads tables) is now as live:
-- the people and leads side already were (the chain to 063); these were missing. The functions are word for word (md5 of
-- pg_get_functiondef equal to live: market_sales_keep e544375729ade794b096a2c66ea2ab1d, market_sales_for_sale
-- d416a85f555ef7fdcdb032f5d78866da, sale_corrections_for_sale dee29d0d4f13e6abecec359d400826e2, guard_header_clip
-- 31c18f0250992cdf207965c5376e9379, for_sale_sales_recheck f2f461a65313d4c9203651e1ffcfbb67, for_sale_sales f7424cc61cd53f8a50b66f587c154715,
-- for_sale_sale_fits 8a8f5daff5f31933ffbdf34d205e074b, for_sale_sold_match 8c9d718c6f008015944be449aba93445; touch_updated and is_agent are
-- the chain's, equal to live). What they read is here at its live columns and checks: for_sale_homes (without its own triggers and
-- policies: nothing here writes it) and sale_removals. appraisal_comps and appraisal_snapshots are not: they are read only when a sale or
-- a clip is deleted, which the block never does (market_sales_keep refuses first unless an agent is signed in).
create table public.for_sale_homes (
  id uuid primary key default gen_random_uuid(),
  address text not null check (length(btrim(address)) >= 3 and length(btrim(address)) <= 300),
  suburb text not null default '' check (length(suburb) <= 100),
  addr_key text generated always as (public.sales_addr_key(address, suburb)) stored,
  listing_id text check (length(btrim(listing_id)) >= 1 and length(btrim(listing_id)) <= 200),
  status text not null default 'for_sale' check (status = any (array['offered', 'for_sale', 'sold', 'withdrawn'])),
  offered_for uuid references public.appraisal_views(id) on delete set null,
  offered_for_more uuid[] not null default '{}'::uuid[] check (cardinality(offered_for_more) <= 50),
  method text not null default '' check (length(method) <= 100),
  price integer check (price > 0 and price < 1000000000),
  listed_on date,
  bedrooms integer check (bedrooms >= 0 and bedrooms <= 50),
  bathrooms numeric(4,1) check (bathrooms >= 0 and bathrooms <= 50),
  living_areas smallint check (living_areas >= 0 and living_areas <= 9),
  floor_m2 numeric(10,1) check (floor_m2 > 0 and floor_m2 < 100000),
  land_m2 numeric(12,1) check (land_m2 > 0 and land_m2 < 100000000),
  cv integer check (cv > 0 and cv < 1000000000),
  agency text not null default '' check (length(agency) <= 150),
  ad_text text not null default '' check (length(ad_text) <= 8000),
  source text not null default 'comp' check (source = any (array['relab', 'reinz', 'report', 'tim', 'comp'])),
  source_ref text check (length(source_ref) >= 1 and length(source_ref) <= 200),
  source_url text check (source_url ~ '^https://' and length(source_url) <= 1000),
  gathered_at timestamptz,
  photos jsonb not null default '[]'::jsonb check (jsonb_typeof(photos) = 'array' and jsonb_array_length(photos) <= 30),
  field_sources jsonb not null default '{}'::jsonb check (jsonb_typeof(field_sources) = 'object'),
  note text not null default '' check (length(note) <= 4000),
  sale_id uuid references public.market_sales(id) on delete set null,
  sold_marked_at timestamptz,
  not_sale_ids uuid[] not null default '{}'::uuid[] check (cardinality(not_sale_ids) <= 50),
  checked_on date,
  fill_asked_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint for_sale_homes_offered_check check ((offered_for is null and cardinality(offered_for_more) = 0) or status = 'offered')
);
create unique index for_sale_homes_listing_key on public.for_sale_homes (listing_id) where listing_id is not null;
create index for_sale_homes_offered_idx on public.for_sale_homes (offered_for) where offered_for is not null;
create unique index for_sale_homes_open_key on public.for_sale_homes (addr_key) where status = any (array['offered', 'for_sale']) and addr_key is not null;
create index for_sale_homes_sale_idx on public.for_sale_homes (sale_id) where sale_id is not null;
create index for_sale_homes_status_idx on public.for_sale_homes (status);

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
create index sale_removals_key_idx on public.sale_removals (addr_key, sold_on) where restored_at is null;
create index sale_removals_listing_idx on public.sale_removals (listing_id) where restored_at is null and listing_id is not null;

CREATE OR REPLACE FUNCTION public.for_sale_sales(p_ids uuid[])
 RETURNS TABLE(id uuid, address text, suburb text, addr_key text, sold_on date, listing_id text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- plpgsql (not sql) so its plan is kept between calls: the Saturday run calls it once for each sale filed. Tim's corrections read once
  -- per sale (one lateral); the address key worked out again only when he corrected the address or suburb (else the stored one, the
  -- same by definition)
  return query
  select w.id, w.a_address, w.a_suburb, case when w.moved then public.sales_addr_key(w.a_address, w.a_suburb) else w.addr_key end, w.a_sold_on, w.a_listing
    from (select ms.id, ms.addr_key, c.ov ? 'address' or c.ov ? 'suburb' moved,
        case when c.ov ? 'address' then coalesce(c.ov->>'address', '') else ms.address end a_address,
        case when c.ov ? 'suburb' then coalesce(c.ov->>'suburb', ms.suburb) else ms.suburb end a_suburb,
        case when c.ov ? 'sold_on' then coalesce((c.ov->>'sold_on')::date, ms.sold_on) else ms.sold_on end a_sold_on,
        case when c.ov ? 'listing_id' then c.ov->>'listing_id' else ms.listing_id end a_listing
      from public.market_sales ms
      cross join lateral (select coalesce(jsonb_object_agg(x.field, x.value), '{}'::jsonb) ov from (select distinct on (sc.field) sc.field, sc.value from public.sale_corrections sc
          where sc.cleared_at is null and sc.field in ('address', 'suburb', 'sold_on', 'listing_id')
            and (sc.sale_id = ms.id or (sc.sale_id is null and sc.prop_key = coalesce(ms.addr_key, 'sale:' || ms.id::text) and sc.sold_on <= ms.sold_on))
          order by sc.field, (sc.sale_id is null), sc.sold_on desc, sc.set_at desc, sc.id) x) c
     where ms.id = any (p_ids)) w;
end $function$
;

CREATE OR REPLACE FUNCTION public.for_sale_sale_fits(h for_sale_homes, p_sale uuid, p_key text, p_listing text, p_sold date)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- plpgsql (not sql) so its plan is kept between calls
  return coalesce((p_listing is not null and p_listing = h.listing_id) or (p_key is not null and p_key = public.sales_addr_key(h.address, h.suburb)), false)
     and coalesce(p_sold >= coalesce(h.listed_on, (h.created_at at time zone 'Pacific/Auckland')::date), false)
     and not coalesce(p_sale = any (h.not_sale_ids), false)
     and not exists (select 1 from public.for_sale_homes o where o.sale_id = p_sale and o.id <> h.id);
end $function$
;

CREATE OR REPLACE FUNCTION public.for_sale_sold_match(h for_sale_homes, p_sale uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare k text := public.sales_addr_key(h.address, h.suburb); ids uuid[]; sid uuid;
begin
  if k is null and h.listing_id is null then return null; end if;
  select array_agg(distinct q.id) into ids from (
      select s.id from public.market_sales s where k is not null and s.addr_key = k
      union all select s.id from public.market_sales s where h.listing_id is not null and s.listing_id = h.listing_id
      union all select p_sale where p_sale is not null
      union all select c.sale_id from public.sale_corrections c
        where p_sale is null and h.listing_id is not null and c.cleared_at is null and c.field = 'listing_id' and c.sale_id is not null and c.value #>> '{}' = h.listing_id
      union all select s.id from public.sale_corrections c join public.market_sales s on s.addr_key = c.prop_key and s.sold_on >= c.sold_on
        where p_sale is null and k is not null and c.cleared_at is null and c.sale_id is null and c.field in ('address', 'suburb')
      union all select s.id from public.sale_corrections c join public.market_sales s on s.id = case when c.prop_key ~ '^sale:[0-9a-f-]{36}$' then substr(c.prop_key, 6)::uuid end
        where p_sale is null and k is not null and c.cleared_at is null and c.sale_id is null and c.field in ('address', 'suburb')) q
   where q.id is not null;
  if ids is null then return null; end if;
  select x.id into sid
    from (select y.* from public.for_sale_sales(ids) y where (k is not null and y.addr_key = k) or (h.listing_id is not null and y.listing_id = h.listing_id) offset 0) x
    join public.market_sales s on s.id = x.id
   where public.for_sale_sale_fits(h, x.id, x.addr_key, x.listing_id, x.sold_on)
   order by x.sold_on desc, s.created_at desc, x.id desc limit 1;
  return sid;
end $function$
;

CREATE OR REPLACE FUNCTION public.for_sale_sales_recheck(p_ids uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare x record; h public.for_sale_homes; hid uuid; sid uuid;
begin
  if p_ids is null or cardinality(p_ids) = 0 then return; end if;
  for x in select * from public.for_sale_sales(p_ids) loop
    for hid in select f.id from public.for_sale_homes f
        where (f.status = 'for_sale' and ((x.listing_id is not null and f.listing_id = x.listing_id) or (x.addr_key is not null and f.addr_key = x.addr_key)))
           or (f.status = 'sold' and f.sale_id = x.id)
        order by (f.status = 'sold') desc, f.id for update loop
      select * into h from public.for_sale_homes where id = hid;   -- as it is now: an earlier step of this loop may have changed it
      begin
        if h.status = 'sold' and h.sale_id = x.id then
          if not public.for_sale_sale_fits(h, x.id, x.addr_key, x.listing_id, x.sold_on) then update public.for_sale_homes set sale_id = null where id = h.id; end if;
        elsif h.status = 'for_sale' then
          sid := public.for_sale_sold_match(h, x.id);
          if sid is not null then update public.for_sale_homes set status = 'sold', sale_id = sid, sold_marked_at = now() where id = h.id; end if;
        end if;
      exception when unique_violation then null;   -- two saves at the same moment: this home is left as it was (see above for how long)
      end;
    end loop;
  end loop;
end $function$
;

CREATE OR REPLACE FUNCTION public.market_sales_keep()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Sales are kept: only you can remove one'; end if;
  if exists (select 1 from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where c.sale_id = old.id and v.status = 'sent') then
    raise exception 'That sale is a comparable on an appraisal you have sent, so it is kept';
  end if;
  insert into public.sale_removals (sale_id, listing_id, addr_key, suburb, sold_on, price, address, removed_by)
    values (old.id, old.listing_id, old.addr_key, old.suburb, old.sold_on, old.price, old.address, left(coalesce(auth.jwt()->>'email', 'agent'), 254));
  return old;
end $function$
;

CREATE OR REPLACE FUNCTION public.market_sales_for_sale()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- most sales of a Saturday run are of no home on the list: with no correction of Tim's applying to the sale (so it reads as filed)
  -- and no home for sale with its address or listing number, nor one marked sold with it, there is nothing to do
  if not exists (select 1 from public.sale_corrections sc where sc.cleared_at is null and sc.field in ('address', 'suburb', 'sold_on', 'listing_id')
       and (sc.sale_id = new.id or (sc.sale_id is null and sc.prop_key = coalesce(new.addr_key, 'sale:' || new.id::text))))
     and not exists (select 1 from public.for_sale_homes f where f.status = 'for_sale' and new.addr_key is not null and f.addr_key = new.addr_key)
     and not exists (select 1 from public.for_sale_homes f where f.status = 'for_sale' and new.listing_id is not null and f.listing_id = new.listing_id)
     and not exists (select 1 from public.for_sale_homes f where f.sale_id = new.id) then
    return null;
  end if;
  perform public.for_sale_sales_recheck(array[new.id]);
  return null;
end $function$
;

CREATE OR REPLACE FUNCTION public.sale_corrections_for_sale()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare ids uuid[] := '{}'; r record;
begin
  for r in select * from (values (case when tg_op <> 'INSERT' then old.prop_key end, case when tg_op <> 'INSERT' then old.sale_id end,
        case when tg_op <> 'INSERT' then old.sold_on end, case when tg_op <> 'INSERT' then old.field end),
      (case when tg_op <> 'DELETE' then new.prop_key end, case when tg_op <> 'DELETE' then new.sale_id end,
        case when tg_op <> 'DELETE' then new.sold_on end, case when tg_op <> 'DELETE' then new.field end)) c(prop_key, sale_id, sold_on, field)
      where c.field in ('address', 'suburb', 'sold_on', 'listing_id') loop
    if r.sale_id is not null then ids := ids || r.sale_id;
    else
      ids := ids || coalesce((select array_agg(s.id) from public.market_sales s where s.addr_key = r.prop_key and s.sold_on >= r.sold_on), '{}')
        || coalesce((select array_agg(s.id) from public.market_sales s
             where s.id = case when r.prop_key ~ '^sale:[0-9a-f-]{36}$' then substr(r.prop_key, 6)::uuid end and s.sold_on >= r.sold_on), '{}');
    end if;
  end loop;
  select array_agg(distinct u) into ids from unnest(ids) u;
  perform public.for_sale_sales_recheck(ids);
  return null;
end $function$
;

CREATE OR REPLACE FUNCTION public.guard_header_clip()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare m jsonb;
begin
  if tg_op = 'DELETE' then
    if exists (select 1 from public.appraisal_snapshots s where s.content->'assets' ? old.id::text)
       or exists (select 1 from public.appraisal_views v where v.setup->'headerOpt'->>'clip' = old.id::text
                    or exists (select 1 from jsonb_array_elements(case when jsonb_typeof(v.sections) = 'array' then v.sections else '[]'::jsonb end) e where e->>'clip' = old.id::text)) then
      raise exception 'This clip is used on an appraisal, so it can be archived but never deleted';
    end if;
    if old.is_default and exists (select 1 from public.header_clips c where c.id <> old.id and c.archived_at is null) then
      raise exception 'This is your default header. Choose another default first';
    end if;
    return old;
  end if;
  if tg_op = 'UPDATE' then
    if new.bucket is distinct from old.bucket or new.path is distinct from old.path or new.still_path is distinct from old.still_path
       or new.mime_type is distinct from old.mime_type or new.size_bytes is distinct from old.size_bytes or new.still_mime is distinct from old.still_mime
       or new.created_by is distinct from old.created_by or new.created_at is distinct from old.created_at then
      raise exception 'A clip''s file never changes. Load it again as a new clip instead';
    end if;
    return new;
  end if;
  select o.metadata into m from storage.objects o where o.bucket_id = 'header-library' and o.name = new.path limit 1;
  if not found then raise exception 'The clip isn''t in storage yet. Try again'; end if;
  new.bucket := 'header-library';
  new.mime_type := m->>'mimetype';
  new.size_bytes := nullif(m->>'size', '')::bigint;
  if new.mime_type is distinct from 'video/mp4' then raise exception 'Header clips must be MP4 videos'; end if;
  if coalesce(new.size_bytes, 0) > 52428800 then raise exception 'Clips over 50 MB are refused'; end if;
  new.still_mime := null;
  if new.still_path is not null then
    select o.metadata into m from storage.objects o where o.bucket_id = 'header-library' and o.name = new.still_path limit 1;
    if not found then raise exception 'The still frame isn''t in storage yet. Try again'; end if;
    new.still_mime := m->>'mimetype';
    if new.still_mime is null or new.still_mime not in ('image/jpeg', 'image/png', 'image/webp') then raise exception 'A still frame must be a JPEG, PNG or WebP photo'; end if;
  end if;
  new.created_by := coalesce(auth.jwt()->>'email', '');
  new.created_at := now();
  -- the first clip loaded (no default yet) becomes the default; otherwise a new clip is never the default until Tim says
  new.is_default := new.archived_at is null and not exists (select 1 from public.header_clips c where c.is_default);
  return new;
end $function$
;

CREATE TRIGGER market_sales_for_sale AFTER INSERT OR UPDATE OF listing_id, addr_key, sold_on, address, suburb ON public.market_sales FOR EACH ROW EXECUTE FUNCTION market_sales_for_sale();
CREATE TRIGGER market_sales_keep BEFORE DELETE ON public.market_sales FOR EACH ROW EXECUTE FUNCTION market_sales_keep();
CREATE TRIGGER market_sales_touch BEFORE UPDATE ON public.market_sales FOR EACH ROW EXECUTE FUNCTION touch_updated();
CREATE CONSTRAINT TRIGGER sale_corrections_for_sale AFTER INSERT OR DELETE OR UPDATE ON public.sale_corrections DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION sale_corrections_for_sale();
CREATE TRIGGER sale_corrections_touch BEFORE UPDATE ON public.sale_corrections FOR EACH ROW EXECUTE FUNCTION touch_updated();
CREATE TRIGGER suburb_groups_touch BEFORE UPDATE ON public.suburb_groups FOR EACH ROW EXECUTE FUNCTION touch_updated();
CREATE TRIGGER guard_header_clip BEFORE INSERT OR DELETE OR UPDATE ON public.header_clips FOR EACH ROW EXECUTE FUNCTION guard_header_clip();
