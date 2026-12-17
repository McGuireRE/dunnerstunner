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
