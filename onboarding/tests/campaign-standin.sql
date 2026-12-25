-- A local PostgreSQL stand-in addition for migration 098's rollback test (tests/campaign-rollback.js). LOCAL PostgreSQL ONLY, NEVER the live
-- project (live has all of this already). tests/campaign-build.sh puts it in its place in the chain and builds the copy the test runs on.
-- The people side of the chain leaves out the appraisal side that 098 reads or replaces. Every statement here is copied word for word from
-- its migration (the file is named above each), but for "if not exists" and "or replace", because tests/data-care-2-standin.sql has some of
-- it already: the appraisal's events, comparables, media and assets, Your priorities (050 and 053), the document-open emails (051) and
-- appraisal_snapshot_build (066, which 089 and 091 then replace). 098 checks each function it replaces against its fingerprint (md5 of
-- pg_get_functiondef: the live one's, read with a SELECT on 24 December 2026, or its newest migration's), and this chain gives the same ones.

-- from 037_appraisal_send.sql
create table if not exists public.appraisal_versions (
  appraisal_id uuid primary key references public.appraisal_views(id) on delete cascade,
  previous_id uuid not null references public.appraisal_views(id),
  chain_id uuid not null references public.appraisal_views(id),
  made_by text not null default coalesce(auth.jwt()->>'email', ''),
  made_at timestamptz not null default now()
);
create table if not exists public.appraisal_events (
  id bigint generated always as identity primary key,
  snapshot_id uuid not null references public.appraisal_snapshots(id),
  chain_id uuid not null references public.appraisal_views(id),
  property_id uuid not null references public.properties(id),
  kind text not null check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done')),   
  actor text not null check (length(actor) between 1 and 254),
  at timestamptz not null default now(),
  detail jsonb not null default '{}'::jsonb check (jsonb_typeof(detail) = 'object' and length(detail::text) <= 4000),
  notified_at timestamptz,
  seen_at timestamptz,
  seen_by text
);

-- from 037_appraisal_send.sql
create index if not exists appraisal_events_chain_idx on public.appraisal_events (chain_id, at);
create index if not exists appraisal_events_open_idx on public.appraisal_events (at) where seen_at is null;
create unique index if not exists appraisal_events_opened_once on public.appraisal_events (snapshot_id, actor) where kind = 'opened';
create unique index if not exists appraisal_events_plan_once on public.appraisal_events (snapshot_id, actor) where kind = 'plan_built';
create unique index if not exists appraisal_events_proceeded_once on public.appraisal_events (chain_id, actor) where kind = 'proceeded';
create unique index if not exists appraisal_events_update_once on public.appraisal_events (snapshot_id, actor) where kind = 'update_asked';
create unique index if not exists appraisal_events_expiry_once on public.appraisal_events (snapshot_id) where kind = 'expiry_done';

-- from 037_appraisal_send.sql
create or replace function public.guard_appraisal_event() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then raise exception 'Records in appraisal_events are kept'; end if;
  if (to_jsonb(new) - 'notified_at' - 'seen_at' - 'seen_by') is distinct from (to_jsonb(old) - 'notified_at' - 'seen_at' - 'seen_by')
     or (old.notified_at is not null and new.notified_at is distinct from old.notified_at)
     or (old.seen_at is not null and (new.seen_at is distinct from old.seen_at or new.seen_by is distinct from old.seen_by)) then
    raise exception 'Records in appraisal_events never change';
  end if;
  return new;
end $$;

-- from 037_appraisal_send.sql
create or replace trigger appraisal_events_guard before update or delete on public.appraisal_events for each row execute function public.guard_appraisal_event();

-- from 037_appraisal_send.sql
alter table public.appraisal_events enable row level security;

-- from 037_appraisal_send.sql
drop policy if exists appraisal_events_agent_read on public.appraisal_events;
create policy appraisal_events_agent_read on public.appraisal_events for select to authenticated using (public.is_agent());

-- from 037_appraisal_send.sql
revoke all on public.appraisal_versions, public.appraisal_events from anon;
revoke insert, update, delete, truncate, trigger, references on public.appraisal_versions, public.appraisal_events from authenticated;

-- from 037_appraisal_send.sql
create or replace function public.appraisal_contact_problem(p text) returns boolean
language sql immutable set search_path = public as $$
  select x.t ~* '(https?://|www\.)[^[:space:]]+' or x.t ~ '\]\([^)]*\)'
      or x.t ~ '(\+[[:space:]]?64|\m0)[[:space:]().-]*[0-9]([[:space:]().-]*[0-9]){5,10}\M'
      or x.t ~ '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]'
  from (select regexp_replace(regexp_replace(coalesce(p, ''), '(\+[[:space:]]?64[[:space:]().-]*|\m0)27[[:space:]().-]*562[[:space:]().-]*7207', ' ', 'g'),
          '(tim@mcguire\.co\.nz|hello@timmcguire\.co\.nz)', ' ', 'gi') as t) as x
$$;

-- from 037_appraisal_send.sql
create or replace function public.appraisal_contact_find(p jsonb) returns text
language sql immutable set search_path = public as $$
  select v #>> '{}' from jsonb_path_query(coalesce(p, 'null'::jsonb), 'strict $.**') as v
   where jsonb_typeof(v) = 'string' and public.appraisal_contact_problem(v #>> '{}') limit 1
$$;

-- from 037_appraisal_send.sql
create or replace function public.appraisal_chain_of(p_id uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select coalesce((select s.chain_id from public.appraisal_snapshots s where s.id = p_id),
                  (select v.chain_id from public.appraisal_versions v where v.appraisal_id = p_id), p_id)
$$;

-- from 037_appraisal_send.sql
create or replace function public.appraisal_vendor_ok(p_snapshot uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and coalesce(auth.jwt()->>'email', '') <> '' and exists (
    select 1 from public.appraisal_snapshots s
     where s.id = p_snapshot
       and exists (select 1 from jsonb_array_elements(s.recipients) r where lower(r->>'email') = lower(auth.jwt()->>'email'))
       and (exists (select 1 from public.property_people pp where pp.property_id = s.property_id and pp.role in ('owner', 'contact')
                     and pp.email <> '' and lower(pp.email) = lower(auth.jwt()->>'email'))
         or (exists (select 1 from public.prelistings pl join public.properties p on p.id = pl.property_id where pl.property_id = s.property_id and pl.status <> 'closed' and pl.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz) and lower(pl.contact_email) = lower(auth.jwt()->>'email'))
             and not exists (select 1 from public.property_people f where f.property_id = s.property_id and f.role = 'former' and f.email <> '' and lower(f.email) = lower(auth.jwt()->>'email'))))
       )
$$;

-- from 037_appraisal_send.sql
create or replace function public.ap_subject(p jsonb, p_cv boolean) returns jsonb
language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from jsonb_each(case when jsonb_typeof(p) = 'object' then p else '{}'::jsonb end) as e(k, v)
   where k in ('bedrooms', 'bathrooms', 'floor_m2', 'land_m2', 'year_built', 'garaging', 'parking', 'cv') and (k <> 'cv' or coalesce(p_cv, false))
     and ((jsonb_typeof(v) = 'number' and (v #>> '{}')::numeric >= 0 and (v #>> '{}')::numeric < 10000000000)
       or (jsonb_typeof(v) = 'string' and length(v #>> '{}') between 1 and 120 and not public.appraisal_contact_problem(v #>> '{}')))
$$;

-- from 037_appraisal_send.sql
create or replace function public.ap_site_copy(p_aid uuid, p_path text) returns text
language sql stable security definer set search_path = public as $$
  select q.n from (select 'appraisals/' || p_aid || '/site/' || replace(p_path, '/', '-') as n) q
   where coalesce(p_path, '') ~ '^(profile|about)/[A-Za-z0-9._-]{1,80}$'
     and exists (select 1 from storage.objects o where o.bucket_id = 'appraisal-media' and o.name = q.n)
$$;

-- from 034_appraisal_comps.sql
create table if not exists public.appraisal_comps (
  id uuid primary key default gen_random_uuid(),
  appraisal_id uuid not null references public.appraisal_views(id) on delete cascade,
  position integer not null default 0,
  shown boolean not null default true,
  status text not null default 'sold' check (status in ('sold', 'listed', 'context')),
  address text not null check (length(btrim(address)) between 3 and 300),
  suburb text not null default '' check (length(suburb) <= 100),
  price integer check (price > 0 and price < 1000000000),
  sold_on date,
  listed_on date,
  method text not null default '' check (length(method) <= 100),
  days_to_sell integer check (days_to_sell between 0 and 3650),
  bedrooms integer check (bedrooms between 0 and 50),
  bathrooms numeric(4,1) check (bathrooms between 0 and 50),
  floor_m2 numeric(10,1) check (floor_m2 > 0 and floor_m2 < 100000),
  land_m2 numeric(12,1) check (land_m2 > 0 and land_m2 < 100000000),
  cv integer check (cv > 0 and cv < 1000000000),
  agency text not null default '' check (length(agency) <= 150),
  sold_by_tim boolean not null default false,
  ad_text text not null default '' check (length(ad_text) <= 8000),
  compare_text text not null default '' check (length(compare_text) <= 4000),
  compare_ticked boolean not null default false,
  private_note text not null default '' check (length(private_note) <= 4000),
  ring text check (ring in ('suburb', '750m', '1500m', 'further')),
  distance_m integer check (distance_m between 0 and 1000000),
  source text not null default 'tim' check (source in ('reinz', 'relab', 'listing', 'tim', 'other')),
  source_ref text check (length(source_ref) between 1 and 200),
  source_url text check (source_url ~ '^https://' and length(source_url) <= 1000),
  gathered_at timestamptz,
  photo_hints jsonb not null default '[]'::jsonb check (jsonb_typeof(photo_hints) = 'array'),
  created_by text not null default coalesce(auth.jwt()->>'email', ''),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.appraisal_media (
  id uuid primary key default gen_random_uuid(),
  appraisal_id uuid not null references public.appraisal_views(id) on delete cascade,
  comp_id uuid references public.appraisal_comps(id) on delete cascade,
  path text not null unique check (length(path) <= 500),
  file_name text not null default '' check (length(file_name) <= 200),
  mime_type text,
  size_bytes bigint,
  width integer check (width > 0),
  height integer check (height > 0),
  position integer not null default 0,
  cover boolean not null default false,
  source text not null default 'upload' check (source in ('upload', 'folder', 'url')),
  source_url text check (source_url ~ '^https://' and length(source_url) <= 1000),
  created_by text not null default coalesce(auth.jwt()->>'email', ''),
  created_at timestamptz not null default now()
);
create table if not exists public.market_months (
  id uuid primary key default gen_random_uuid(),
  area text not null check (length(btrim(area)) between 1 and 100),
  month date not null check (extract(day from month) = 1),
  median integer check (median > 0),
  lower_quartile integer check (lower_quartile > 0),
  upper_quartile integer check (upper_quartile > 0),
  sales integer check (sales >= 0),
  days_to_sell integer check (days_to_sell between 0 and 3650),
  bands jsonb not null default '[]'::jsonb check (jsonb_typeof(bands) = 'array'),
  source text not null default 'reinz' check (source in ('reinz', 'other')),
  source_url text check (source_url ~ '^https://' and length(source_url) <= 1000),
  gathered_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (area, month),
  check (lower_quartile is null or median is null or lower_quartile <= median),
  check (upper_quartile is null or median is null or median <= upper_quartile)
);

-- from 036_appraisal_home.sql
create table if not exists public.appraisal_assets (
  id uuid primary key default gen_random_uuid(),
  appraisal_id uuid not null references public.appraisal_views(id) on delete cascade,
  role text not null check (role in ('header', 'intro')),
  kind text not null check (kind in ('image', 'video')),
  bucket text not null check (bucket in ('appraisal-media', 'appraisal-video')),
  path text not null unique check (length(path) <= 500),
  still_path text unique check (length(still_path) <= 500),
  file_name text not null default '' check (length(file_name) <= 200),
  mime_type text,
  size_bytes bigint,
  still_mime text,
  width integer check (width > 0),
  height integer check (height > 0),
  duration_s numeric(8,1) check (duration_s >= 0 and duration_s < 86400),
  created_by text not null default coalesce(auth.jwt()->>'email', ''),
  created_at timestamptz not null default now(),
  check (role <> 'intro' or kind = 'video')
);

-- from 035_appraisal_reports_photos.sql
alter table public.appraisal_media add column if not exists page_url text check (page_url is null or (page_url ~ '^https?://[^[:space:]]+$' and length(page_url) <= 1000));

-- from 042_living_areas.sql
alter table public.appraisal_comps add column if not exists living_areas smallint constraint appraisal_comps_living_areas_check check (living_areas between 0 and 9);

-- from 054_sales_library.sql
alter table public.appraisal_comps add column if not exists sale_id uuid references public.market_sales(id) on delete set null;

-- from 065_for_sale_homes.sql
alter table public.appraisal_comps add column if not exists days_on_market integer check (days_on_market between 0 and 3650);

-- from 066_compare_scale.sql
alter table public.appraisal_comps add column if not exists compare_step smallint constraint appraisal_comps_compare_step_check check (compare_step between -3 and 3);
alter table public.appraisal_comps add column if not exists compare_lifted text[] not null default '{}'
  constraint appraisal_comps_compare_lifted_check check (cardinality(compare_lifted) <= 24 and length(array_to_string(compare_lifted, '')) <= 2000);
alter table public.appraisal_comps add column if not exists compare_held text[] not null default '{}'
  constraint appraisal_comps_compare_held_check check (cardinality(compare_held) <= 24 and length(array_to_string(compare_held, '')) <= 2000);

-- from 067_for_sale_library.sql
alter table public.appraisal_comps add column if not exists for_sale_id uuid references public.for_sale_homes(id) on delete set null;
alter table public.appraisal_comps add column if not exists sold_seen_at timestamptz;

-- from 048_appraisal_templates.sql
create table if not exists public.appraisal_templates (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 80),
  suburbs text[] not null default '{}'::text[] check (cardinality(suburbs) <= 40),
  setup jsonb not null default '{"v": 1}'::jsonb check (jsonb_typeof(setup) = 'object'),
  is_default boolean not null default false,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint appraisal_templates_default_live check (not (is_default and archived_at is not null))
);

-- from 064_market_spread.sql
create or replace function public.market_report_months(p_area text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare sp jsonb := public.market_spread(p_area); res jsonb;
begin
  select coalesce(jsonb_agg(
      jsonb_strip_nulls(jsonb_build_object('area', mm.area, 'month', mm.month, 'median', mm.median,
        'lower_quartile', case when mm.lower_quartile is not null and mm.upper_quartile is not null then mm.lower_quartile
                               when x.e is not null then (x.e->>'lower_quartile')::integer else mm.lower_quartile end,
        'upper_quartile', case when mm.lower_quartile is not null and mm.upper_quartile is not null then mm.upper_quartile
                               when x.e is not null then (x.e->>'upper_quartile')::integer else mm.upper_quartile end,
        'sales', mm.sales, 'days_to_sell', mm.days_to_sell,
        'bands', case when jsonb_array_length(coalesce(mm.bands, '[]'::jsonb)) = 0 and x.e is not null then x.e->'bands' else mm.bands end,
        'source', mm.source, 'gathered_at', mm.gathered_at))
      || case when (mm.lower_quartile is null or mm.upper_quartile is null) and x.e is not null then jsonb_build_object('spread_from', 'library') else '{}'::jsonb end
      || case when jsonb_array_length(coalesce(mm.bands, '[]'::jsonb)) = 0 and x.e is not null then jsonb_build_object('bands_from', 'library') else '{}'::jsonb end
      order by mm.month), '[]'::jsonb)
    into res
    from public.market_months mm
    left join lateral (select q.e from jsonb_array_elements(sp) q(e) where (q.e->>'month')::date = mm.month limit 1) x on true
   where mm.area = p_area;
  return res;
end $$;

-- from 041_header_library.sql
create or replace function public.ap_clip_copy(p_aid uuid, p_clip uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object('path', v.n,
      'still_path', (select s.n from (select 'appraisals/' || p_aid || '/header/library-' || p_clip || '.jpg' as n) s
                      where exists (select 1 from storage.objects o where o.bucket_id = 'appraisal-media' and o.name = s.n))))
    from (select 'appraisals/' || p_aid || '/header/library-' || p_clip || '.mp4' as n) v
   where exists (select 1 from public.header_clips c where c.id = p_clip)
     and exists (select 1 from storage.objects o where o.bucket_id = 'appraisal-video' and o.name = v.n)
$$;

-- from 054_sales_library.sql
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

-- from 038_site_profile_contact.sql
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

-- from 050_your_priorities.sql
create or replace function public.ap_one(v jsonb) returns text language sql immutable set search_path = public as $$
  select case when jsonb_typeof(v) = 'string' then btrim(regexp_replace(v #>> '{}', '\s+', ' ', 'g')) else '' end
$$;

-- from 050_your_priorities.sql
create or replace function public.ap_pri_set(p jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare std constant jsonb := '[{"choices":[],"tick":"","help":"","off":false,"key":"pri_prompt","text":"What''s prompting the move?","type":"text","counts":"motivation"},{"choices":[],"tick":"","help":"","off":false,"key":"pri_date","text":"Is there a date you''re working toward, and what happens if it passes?","type":"date","counts":"time"},{"choices":[],"tick":"Happy to be guided by the market","help":"","off":false,"key":"pri_price","text":"Where do you see the price landing?","type":"tick","counts":"price"},{"choices":["The most in my hand","Sold and off my hands sooner","A bit of both"],"tick":"","help":"","off":false,"key":"pri_most_or_sooner","text":"Which matters more to you: walking away with the most in your hand, or having the property sold and off your hands sooner?","type":"choice","counts":"none"},{"choices":["Yes","No","Maybe"],"tick":"","help":"","off":false,"key":"pri_other_props","text":"Do you have any other properties you''re planning to sell now or soon?","type":"choice","counts":"none"},{"choices":["Yes","Within a few weeks","Not sure yet"],"tick":"","help":"","off":false,"key":"pri_ready","text":"Once you''ve chosen your agent, are you ready to get started straight away?","type":"choice","counts":"time"},{"choices":["Yes","Still one or two to see"],"tick":"","help":"","off":false,"key":"pri_met_all","text":"Have you met with everyone you planned to?","type":"choice","counts":"none"},{"choices":["Yes","No"],"tick":"","help":"","off":false,"key":"pri_deciders","text":"Is anyone else part of deciding who to list with?","type":"choice","counts":"none"},{"choices":[],"tick":"","help":"","off":false,"key":"pri_preferred","text":"If every agent charged the same, who would you most like to work with?","type":"text","counts":"none"}]'::jsonb;
  q jsonb; x jsonb; qs jsonb := '[]'::jsonb; seen text[] := '{}'; chs text[]; k text; tx text; ty text; c text; hp text; tk text; n int := 0; ti text; pre text; th text;
begin
  if jsonb_typeof(p) is distinct from 'object' then p := '{}'::jsonb; end if;
  ti := public.ap_one(p->'title'); if ti = '' or length(ti) > 80 then ti := 'Your priorities'; end if;
  pre := public.ap_one(p->'feePreamble'); if pre = '' or length(pre) > 600 then pre := 'You''ll be well looked after. We''ll talk about fees when you''re ready to list, and these few questions help Tim understand where you''re at. There are no wrong answers, and nothing here commits you to anything.'; end if;
  th := public.ap_one(p->'thanks'); if th = '' or length(th) > 300 then th := 'Thank you. Tim will be in touch shortly to talk through the next step.'; end if;
  if jsonb_typeof(p->'qs') is distinct from 'array' then return jsonb_build_object('title', ti, 'feePreamble', pre, 'thanks', th, 'qs', std); end if;
  for q in select e from jsonb_array_elements(p->'qs') e loop
    exit when n >= 20;
    continue when jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(q->'key') is distinct from 'string';
    k := q->>'key';
    continue when not (exists (select 1 from jsonb_array_elements(std) s where s->>'key' = k) or k ~ '^pri_c_[a-z0-9]{6,12}$') or k = any(seen);
    tx := public.ap_one(q->'text'); continue when tx = '' or length(tx) > 300;
    ty := case when jsonb_typeof(q->'type') = 'string' and q->>'type' in ('text', 'choice', 'date', 'tick') then q->>'type' else 'text' end;
    chs := '{}';
    if jsonb_typeof(q->'choices') = 'array' then
      for x in select e from jsonb_array_elements(q->'choices') e loop
        c := public.ap_one(x);
        if c <> '' and length(c) <= 60 and not (c = any(chs)) and cardinality(chs) < 6 then chs := chs || c; end if;
      end loop;
    end if;
    if k = 'pri_preferred' then ty := 'text'; end if;   -- Tim, 4 November 2026: anything about other agents is open text
    if ty = 'choice' and cardinality(chs) < 2 then ty := 'text'; end if;
    hp := public.ap_one(q->'help'); if length(hp) > 200 then hp := ''; end if;
    tk := public.ap_one(q->'tick'); if ty <> 'tick' then tk := ''; elsif tk = '' or length(tk) > 80 then tk := 'Happy to be guided by the market'; end if;
    seen := seen || k; n := n + 1;
    qs := qs || jsonb_build_array(jsonb_build_object('key', k, 'text', tx, 'type', ty, 'choices', case when ty = 'choice' then to_jsonb(chs) else '[]'::jsonb end, 'tick', tk, 'help', hp,
      'off', coalesce(q->'off' = 'true'::jsonb, false), 'counts', case when jsonb_typeof(q->'counts') = 'string' and q->>'counts' in ('time', 'motivation', 'price', 'none') then q->>'counts' else 'none' end));
  end loop;
  return jsonb_build_object('title', ti, 'feePreamble', pre, 'thanks', th, 'qs', qs);
end $$;

-- from 050_your_priorities.sql
create or replace function public.appraisal_wording_problem(p jsonb) returns text
language sql immutable set search_path = public as $$
  with recursive w(v, fee) as (
    select coalesce(p, 'null'::jsonb), false
    union all
    select e.value, w.fee or coalesce(e.key in ('feeBlurb', 'feePreamble'), false)
      from w cross join lateral (select o.key, o.value from jsonb_each(case when jsonb_typeof(w.v) = 'object' then w.v else '{}'::jsonb end) o
                                 union all select null::text, a.value from jsonb_array_elements(case when jsonb_typeof(w.v) = 'array' then w.v else '[]'::jsonb end) a) e
  ), s as (
    select coalesce(string_agg(v #>> '{}', ' ') filter (where not fee), '') as t, coalesce(string_agg(v #>> '{}', ' ') filter (where fee), '') as f
      from w where jsonb_typeof(v) = 'string'
  )
  select case
    when s.t ~* '\mas[[:space:]-]+is\M' or s.f ~* '\mas[[:space:]-]+is\M' then 'Please write "current condition" rather than "as is".'
    when s.t ~* '\m(fees?|commissions?)\M' then 'Fees and commission are never shown on an appraisal.'
    when s.f ~ '[0-9$%]' or s.f ~* '\mper ?cent\M' or s.f ~* '\mpercent\M' then 'The closing words and the opening line of Your priorities can mention fees, but never a figure. Take out any numbers, dollar signs or percentages.'
    else '' end
  from s
$$;

-- from 050_your_priorities.sql
alter table public.qa_answers drop constraint qa_answers_source_check;
alter table public.qa_answers drop constraint if exists qa_answers_source_check;
alter table public.qa_answers add constraint qa_answers_source_check check (source in ('appointment_confirmation', 'first_visit', 'questionnaire', 'quiet_list_seller_form', 'quiet_list_listing', 'seller_profile', 'tim', 'appraisal_priorities'));

-- from 050_your_priorities.sql
create table if not exists public.appraisal_priorities (
  id uuid primary key default gen_random_uuid(),
  chain_id uuid not null references public.appraisal_views(id),
  property_id uuid not null references public.properties(id),
  snapshot_id uuid references public.appraisal_snapshots(id),        
  email text not null check (length(email) between 3 and 254),
  contact_id uuid references public.crm_contacts(id) on delete set null,
  qset jsonb not null default '{}'::jsonb check (jsonb_typeof(qset) = 'object' and length(qset::text) <= 60000),   
  started_at timestamptz,
  updated_at timestamptz not null default now(),
  finished_at timestamptz,
  seen_at timestamptz,                                                 
  seen_by text,
  corners jsonb not null default '{}'::jsonb check (jsonb_typeof(corners) = 'object' and length(corners::text) <= 2000),           
  suggestions jsonb not null default '{}'::jsonb check (jsonb_typeof(suggestions) = 'object' and length(suggestions::text) <= 60000),  
  suggested_at timestamptz,
  suggest_model text,
  unique (chain_id, email)
);

-- from 050_your_priorities.sql
create index if not exists appraisal_priorities_property_idx on public.appraisal_priorities (property_id);
create index if not exists appraisal_priorities_needs_idx on public.appraisal_priorities (finished_at) where seen_at is null;

-- from 050_your_priorities.sql
alter table public.appraisal_priorities enable row level security;

-- from 050_your_priorities.sql
drop policy if exists appraisal_priorities_agent_read on public.appraisal_priorities;
create policy appraisal_priorities_agent_read on public.appraisal_priorities for select to authenticated using (public.is_agent());

-- from 053_softer_blurb_in_person.sql
alter table public.appraisal_priorities add column if not exists together boolean not null default false;
alter table public.appraisal_priorities add column if not exists members text[] not null default '{}'::text[];
alter table public.appraisal_priorities add column if not exists with_tim_at timestamptz;
alter table public.appraisal_priorities add column if not exists with_tim_by text;
alter table public.appraisal_priorities drop constraint if exists appraisal_priorities_together_ck;
alter table public.appraisal_priorities add constraint appraisal_priorities_together_ck
  check (together = (email like 'together:%') and (together or cardinality(members) = 0) and (not together or cardinality(members) between 1 and 20) and cardinality(members) <= 20);

-- from 053_softer_blurb_in_person.sql
create or replace function public.guard_pri_members() returns trigger language plpgsql set search_path = public as $$
begin
  if new.members is distinct from old.members or new.together is distinct from old.together or new.email is distinct from old.email then
    raise exception 'A shared set''s owners never change';
  end if;
  return new;
end $$;

-- from 053_softer_blurb_in_person.sql
create or replace trigger appraisal_priorities_members_kept before update on public.appraisal_priorities for each row execute function public.guard_pri_members();

-- from 050_your_priorities.sql
create or replace function public.ap_pri_for(p_appraisal uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare st jsonb; o jsonb;
begin
  select public.ap_pri_set(v.setup->'priorities') into st from public.appraisal_views v where v.id = p_appraisal;
  if st is null then st := public.ap_pri_set(null); end if;
  o := public.ap_pri_set(jsonb_build_object(
    'title', case when public.appraisal_contact_problem(st->>'title') then '' else st->>'title' end,
    'feePreamble', case when public.appraisal_contact_problem(st->>'feePreamble') then '' else st->>'feePreamble' end,
    'thanks', case when public.appraisal_contact_problem(st->>'thanks') then '' else st->>'thanks' end,
    'qs', (select coalesce(jsonb_agg(q order by i), '[]'::jsonb) from jsonb_array_elements(st->'qs') with ordinality as e(q, i)
            where public.appraisal_contact_find(jsonb_build_array(q->'text', q->'help', q->'tick', q->'choices')) is null)));
  return o;
end $$;

-- from 050_your_priorities.sql
create or replace function public.ap_pri_answer(q jsonb, v jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare o jsonb; t text;
begin
  if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(v) is distinct from 'object' then return null; end if;
  o := jsonb_build_object('q', q->>'text', 'type', q->>'type');
  t := case when jsonb_typeof(v->'text') = 'string' then btrim(v->>'text') else '' end;
  if length(t) > 2000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  if t <> '' then o := o || jsonb_build_object('text', t); end if;
  if q->>'type' = 'choice' and jsonb_typeof(v->'choice') = 'string' and (q->'choices') ? (v->>'choice') then o := o || jsonb_build_object('choice', v->>'choice'); end if;
  if q->>'type' = 'date' and jsonb_typeof(v->'date') = 'string' and (v->>'date') ~ '^\d{4}-\d{2}-\d{2}$' then
    begin perform (v->>'date')::date; o := o || jsonb_build_object('date', v->>'date'); exception when others then null; end;
  end if;
  if q->>'type' = 'tick' and v->'ticked' = 'true'::jsonb then o := o || jsonb_build_object('ticked', true); end if;
  if not (o ? 'text' or o ? 'choice' or o ? 'date' or o ? 'ticked') then return null; end if;
  if v->'confirmed' = 'true'::jsonb then o := o || jsonb_build_object('confirmed', true);
  elsif v->'from_suggestion' = 'true'::jsonb then o := o || jsonb_build_object('from_suggestion', true); end if;
  return o;
end $$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.ap_blurb_old() returns text language sql immutable set search_path = public as $$
  select 'Until you''ve decided who you want representing you, the fee can wait. The right agent is the one you feel confident will get you the best result, and that matters far more than who quotes the lowest number. The way an agent negotiates their own fee says a lot about how they''ll negotiate your price. When you''ve made your choice, we''ll sit down together and agree on a fee that suits your situation. Because this is an important decision, it''s made with all owners present and confirmed in writing.'::text
$$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.ap_blurb_new() returns text language sql immutable set search_path = public as $$
  select 'Until you''ve decided who you''d like to represent you, the fee can wait. The right agent is the one you trust to get you the best result, and that matters far more than who quotes the lowest number. When you''re ready to list, we''ll sit down together and talk it through properly. It''s an important decision, so it''s made with all owners present and confirmed in writing.'::text
$$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.qa_priorities_mine(p_ref uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_ref is not null and coalesce(auth.jwt()->>'email', '') <> ''
     and exists (select 1 from public.appraisal_priorities r where r.id = p_ref
       and (r.email = lower(auth.jwt()->>'email')
         or (r.together and lower(auth.jwt()->>'email') = any(r.members)
             and exists (select 1 from public.property_people pp where pp.property_id = r.property_id and pp.role = 'owner' and lower(btrim(pp.email)) = lower(auth.jwt()->>'email')))))
$$;

-- from 050_your_priorities.sql
drop policy if exists qa_answers_priorities_own on public.qa_answers;
create policy qa_answers_priorities_own on public.qa_answers as restrictive for select to authenticated
  using (public.is_agent() or source <> 'appraisal_priorities' or public.qa_priorities_mine(source_ref));

-- from 053_softer_blurb_in_person.sql
drop policy if exists qa_answers_priorities_shared on public.qa_answers;
create policy qa_answers_priorities_shared on public.qa_answers for select to authenticated
  using (source = 'appraisal_priorities' and by_vendor and public.qa_priorities_mine(source_ref));

-- from 050_your_priorities.sql
create or replace function public.vendor_priorities_read(p_snapshot uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); r public.appraisal_priorities; ans jsonb := '{}'::jsonb; sug jsonb := '{}'::jsonb;
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  select * into r from public.appraisal_priorities where chain_id = s.chain_id and email = em;
  if r.id is not null then
    select coalesce(jsonb_object_agg(a.question_key, a.value), '{}'::jsonb) into ans from public.qa_answers a where a.source = 'appraisal_priorities' and a.source_ref = r.id;
    select coalesce(jsonb_object_agg(e.key, e.value->'answer'), '{}'::jsonb) into sug from jsonb_each(r.suggestions) e
     where e.value->'shown' = 'true'::jsonb and jsonb_typeof(e.value->'answer') = 'object' and not (ans ? e.key);
  end if;
  -- the set without "counts toward" (Tim's triangle is his own: nothing of it reaches the vendor)
  return jsonb_build_object('set', (select jsonb_set(st, '{qs}', (select coalesce(jsonb_agg(q - 'counts' order by i), '[]'::jsonb) from jsonb_array_elements(st->'qs') with ordinality as e(q, i)))
      from (select public.ap_pri_for(s.appraisal_id) as st) z), 'answers', ans, 'suggestions', sug, 'finished', r.finished_at is not null);
end $$;

-- from 050_your_priorities.sql
create or replace function public.ap_pri_row(s public.appraisal_snapshots, em text, st jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare rid uuid; cid uuid;
begin
  select pl.contact_id into cid from public.person_links pl join public.property_people pp on pl.source = 'property_people' and pl.source_id = pp.id
   where pp.property_id = s.property_id and pp.email <> '' and lower(pp.email) = em order by pp.position limit 1;
  insert into public.appraisal_priorities as a (chain_id, property_id, snapshot_id, email, contact_id, qset, started_at, updated_at)
    values (s.chain_id, s.property_id, s.id, em, cid, st, now(), now())
  on conflict (chain_id, email) do update set snapshot_id = excluded.snapshot_id, qset = excluded.qset, contact_id = coalesce(a.contact_id, excluded.contact_id),
    started_at = coalesce(a.started_at, now()), updated_at = now()
  returning id into rid;
  return rid;
end $$;

-- from 050_your_priorities.sql
create or replace function public.vendor_priorities_save(p_snapshot uuid, p_key text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); st jsonb; q jsonb; v jsonb; rid uuid; cid uuid; pos int;
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  if length(coalesce(p_value::text, '')) > 6000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  st := public.ap_pri_for(s.appraisal_id);
  select e, i into q, pos from jsonb_array_elements(st->'qs') with ordinality as x(e, i) where e->>'key' = p_key and e->'off' is distinct from 'true'::jsonb;
  if q is null then raise exception 'That question isn''t on this appraisal'; end if;
  v := public.ap_pri_answer(q, p_value);
  if v is null then raise exception 'Add an answer first'; end if;
  -- "confirmed" or "changed from a suggestion" only where Tim ticked a suggestion for this question for this person
  if (v ? 'confirmed' or v ? 'from_suggestion') and not exists (select 1 from public.appraisal_priorities r where r.chain_id = s.chain_id and r.email = em
       and r.suggestions->p_key->'shown' = 'true'::jsonb) then
    raise exception 'There''s no suggestion to confirm for this question';
  end if;
  rid := public.ap_pri_row(s, em, st);
  select contact_id into cid from public.appraisal_priorities where id = rid;
  -- a question of Tim's own joins the bank the first time it is answered (its wording then; each answer keeps the wording its person saw)
  insert into public.qa_questions (key, text, kind, grp, position, vendor_visible)
    values (p_key, left(q->>'text', 300), case when q->>'type' = 'choice' then 'choice' else 'text' end, 'priorities', 700 + pos, true) on conflict (key) do nothing;
  insert into public.qa_answers as a (question_key, property_id, contact_id, value, source, source_ref, by_vendor, recorded_by)
    values (p_key, s.property_id, cid, v, 'appraisal_priorities', rid, true, em)
  on conflict (question_key, source, source_ref) do update set value = excluded.value, answered_at = now(), contact_id = coalesce(a.contact_id, excluded.contact_id), recorded_by = excluded.recorded_by;
  return jsonb_build_object('saved', true, 'at', now());
end $$;

-- from 050_your_priorities.sql
create or replace function public.vendor_priorities_finish(p_snapshot uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); rid uuid;
begin
  if auth.uid() is null or em = '' or p_snapshot is null or not public.appraisal_vendor_ok(p_snapshot) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  rid := public.ap_pri_row(s, em, public.ap_pri_for(s.appraisal_id));
  update public.appraisal_priorities set finished_at = coalesce(finished_at, now()) where id = rid;
  return jsonb_build_object('finished', true);
end $$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.ap_pri_words(v jsonb) returns text language sql immutable set search_path = public as $$
  select concat_ws('. ', nullif(v->>'choice', ''), nullif(v->>'date', ''), case when v->'ticked' = 'true'::jsonb then 'Ticked' end, nullif(v->>'text', ''))
$$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.ap_pri_owners(p_property uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('email', o.em, 'name', o.nm, 'contact_id', o.cid) order by o.pos), '[]'::jsonb) from (
    select distinct on (lower(btrim(pp.email))) lower(btrim(pp.email)) as em, coalesce(nullif(btrim(pp.pref_name), ''), nullif(btrim(pp.legal_name), ''), lower(btrim(pp.email))) as nm,
      coalesce(pp.contact_id, (select pl.contact_id from public.person_links pl where pl.source = 'property_people' and pl.source_id = pp.id limit 1)) as cid, pp.position as pos
      from public.property_people pp where pp.property_id = p_property and pp.role = 'owner' and btrim(pp.email) like '%_@_%'
     order by lower(btrim(pp.email)), pp.position) o
$$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.ap_pri_view(p_appraisal uuid) returns public.appraisal_views
language plpgsql stable security definer set search_path = public as $$
declare v public.appraisal_views;
begin
  select * into v from public.appraisal_views where id = p_appraisal;
  if v.id is null or v.property_id is null then raise exception 'Not found'; end if;
  return v;
end $$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.ap_pri_chain(p_appraisal uuid) returns uuid language sql stable security definer set search_path = public as $$
  select coalesce((select chain_id from public.appraisal_versions where appraisal_id = p_appraisal), p_appraisal)
$$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.ap_pri_group(p_property uuid) returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(o->>'email' order by o->>'email'), '{}') from jsonb_array_elements(public.ap_pri_owners(p_property)) o
$$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.ap_pri_group_key(p_property uuid) returns text language sql stable security definer set search_path = public as $$
  select 'together:' || md5(array_to_string(public.ap_pri_group(p_property), ','))
$$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.ap_pri_who(p_property uuid, p_who text) returns text
language plpgsql stable security definer set search_path = public as $$
declare w text := lower(btrim(coalesce(p_who, '')));
begin
  if w = 'together' then
    if cardinality(public.ap_pri_group(p_property)) = 0 then raise exception 'No owner on the property file has an email yet'; end if;
    return public.ap_pri_group_key(p_property);
  end if;
  if w <> '' and exists (select 1 from jsonb_array_elements(public.ap_pri_owners(p_property)) o where o->>'email' = w) then return w; end if;
  raise exception 'Choose who is answering';
end $$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.ap_pri_row_tim(v public.appraisal_views, w text, st jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare rid uuid; cid uuid; mem text[] := '{}'; ch uuid := public.ap_pri_chain(v.id); sn uuid; tim text := lower(coalesce(auth.jwt()->>'email', ''));
begin
  if w like 'together:%' then
    mem := public.ap_pri_group(v.property_id);
    if w <> public.ap_pri_group_key(v.property_id) then raise exception 'Choose who is answering'; end if;
  else
    select nullif(o->>'contact_id', '')::uuid into cid from jsonb_array_elements(public.ap_pri_owners(v.property_id)) o where o->>'email' = w;
  end if;
  select id into sn from public.appraisal_snapshots where appraisal_id = v.id;
  insert into public.appraisal_priorities as a (chain_id, property_id, snapshot_id, email, contact_id, qset, started_at, updated_at, together, members, with_tim_at, with_tim_by)
    values (ch, v.property_id, sn, w, cid, st, now(), now(), w like 'together:%', mem, now(), tim)
  on conflict (chain_id, email) do update set qset = excluded.qset, contact_id = coalesce(a.contact_id, excluded.contact_id), snapshot_id = coalesce(excluded.snapshot_id, a.snapshot_id),
    started_at = coalesce(a.started_at, now()), updated_at = now(), with_tim_at = now(), with_tim_by = excluded.with_tim_by
  returning id into rid;
  return rid;
end $$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.agent_priorities_people(p_appraisal uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v public.appraisal_views;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  v := public.ap_pri_view(p_appraisal);
  return jsonb_build_object('people', (select coalesce(jsonb_agg(jsonb_build_object('email', o->>'email', 'name', o->>'name',
      'started', exists (select 1 from public.appraisal_priorities r where r.chain_id = public.ap_pri_chain(v.id) and r.email = o->>'email' and r.started_at is not null))), '[]'::jsonb)
      from jsonb_array_elements(public.ap_pri_owners(v.property_id)) o),
    'together_started', exists (select 1 from public.appraisal_priorities r where r.chain_id = public.ap_pri_chain(v.id) and r.email = public.ap_pri_group_key(v.property_id) and r.started_at is not null));
end $$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.agent_priorities_together_read(p_appraisal uuid, p_who text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v public.appraisal_views; w text; r public.appraisal_priorities; ans jsonb := '{}'::jsonb; st jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  v := public.ap_pri_view(p_appraisal); w := public.ap_pri_who(v.property_id, p_who);
  select * into r from public.appraisal_priorities where chain_id = public.ap_pri_chain(v.id) and email = w;
  if r.id is not null then
    select coalesce(jsonb_object_agg(a.question_key, a.value), '{}'::jsonb) into ans from public.qa_answers a where a.source = 'appraisal_priorities' and a.source_ref = r.id;
  end if;
  st := public.ap_pri_for(v.id);
  return jsonb_build_object('set', jsonb_set(st, '{qs}', (select coalesce(jsonb_agg(q - 'counts' order by i), '[]'::jsonb) from jsonb_array_elements(st->'qs') with ordinality as e(q, i))),
    'answers', ans, 'finished', r.finished_at is not null);
end $$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.agent_priorities_in_person_save(p_appraisal uuid, p_who text, p_key text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v public.appraisal_views; w text; st jsonb; q jsonb; a jsonb; rid uuid; cid uuid; pos int; tim text := lower(coalesce(auth.jwt()->>'email', ''));
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if length(coalesce(p_value::text, '')) > 6000 then raise exception 'Keep each answer under 2,000 characters'; end if;
  v := public.ap_pri_view(p_appraisal); w := public.ap_pri_who(v.property_id, p_who);
  st := public.ap_pri_for(v.id);
  select e, i into q, pos from jsonb_array_elements(st->'qs') with ordinality as x(e, i) where e->>'key' = p_key and e->'off' is distinct from 'true'::jsonb;
  if q is null then raise exception 'That question isn''t on this appraisal'; end if;
  a := public.ap_pri_answer(q, p_value - 'confirmed' - 'from_suggestion');
  if a is null then raise exception 'Add an answer first'; end if;
  a := a || jsonb_build_object('with_tim', true);
  rid := public.ap_pri_row_tim(v, w, st);
  select contact_id into cid from public.appraisal_priorities where id = rid;
  insert into public.qa_questions (key, text, kind, grp, position, vendor_visible)
    values (p_key, left(q->>'text', 300), case when q->>'type' = 'choice' then 'choice' else 'text' end, 'priorities', 700 + pos, true) on conflict (key) do nothing;
  insert into public.qa_answers as x (question_key, property_id, contact_id, value, source, source_ref, by_vendor, recorded_by)
    values (p_key, v.property_id, cid, a, 'appraisal_priorities', rid, true, tim)
  on conflict (question_key, source, source_ref) do update set value = excluded.value, answered_at = now(), contact_id = coalesce(x.contact_id, excluded.contact_id), recorded_by = excluded.recorded_by;
  return jsonb_build_object('saved', true, 'at', now());
end $$;

-- from 053_softer_blurb_in_person.sql
create or replace function public.agent_priorities_in_person_finish(p_appraisal uuid, p_who text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v public.appraisal_views; w text; rid uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  v := public.ap_pri_view(p_appraisal); w := public.ap_pri_who(v.property_id, p_who);
  rid := public.ap_pri_row_tim(v, w, public.ap_pri_for(v.id));
  update public.appraisal_priorities set finished_at = coalesce(finished_at, now()), seen_at = coalesce(seen_at, now()), seen_by = coalesce(seen_by, auth.jwt()->>'email') where id = rid;
  return jsonb_build_object('finished', true);
end $$;

-- from 049_key_documents.sql
create table if not exists public.appraisal_doc_opens (
  id bigint generated always as identity primary key,
  snapshot_id uuid not null references public.appraisal_snapshots(id),
  chain_id uuid not null references public.appraisal_views(id),
  property_id uuid not null references public.properties(id),
  item text not null check (item ~ '^[a-z0-9_-]{1,40}$'),
  title text not null check (length(title) between 1 and 200),
  actor text not null check (length(actor) between 3 and 254),
  at timestamptz not null default now()
);

-- from 051_standard_documents.sql
create table if not exists public.appraisal_doc_mail (
  id bigint generated always as identity primary key,
  snapshot_id uuid not null references public.appraisal_snapshots(id),
  actor text not null check (length(actor) between 3 and 254),
  open_ids bigint[] not null check (cardinality(open_ids) between 1 and 200),
  claimed_at timestamptz not null default now()
);

-- from 051_standard_documents.sql
create or replace function public.ap_docs_seal(p_items jsonb, p_property uuid, p_extras jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare it jsonb; items jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb; d record; sd jsonb; f text; v text; lv int; lb bigint; lp text;
begin
  for it in select x from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) x loop
    if it->>'kind' = 'std' and it->>'std' = 'packages' then
      items := items || jsonb_build_array(it || jsonb_build_object('url', 'https://packages.dunnerstunner.co.nz'));
    elsif it->>'kind' = 'std' then
      sd := case when jsonb_typeof(p_extras) = 'object' and jsonb_typeof(p_extras->'stdDocs') = 'object' and jsonb_typeof(p_extras->'stdDocs'->(it->>'std')) = 'object' then p_extras->'stdDocs'->(it->>'std') end;
      f := case when jsonb_typeof(sd->'file') = 'string' and (sd->>'file') ~ '^(guides/)?[A-Za-z0-9_-][A-Za-z0-9._-]{0,119}\.pdf$' and position('..' in sd->>'file') = 0
                 and ((it->>'std') in ('rea_agency', 'rea_sale')) = ((sd->>'file') like 'guides/%') then sd->>'file' end;
      v := case when f is not null and jsonb_typeof(sd->'version') = 'string' and length(btrim(sd->>'version')) between 1 and 40 then btrim(sd->>'version') end;
      if f is null then
        f := case it->>'std' when 'rea_agency' then 'guides/rea-agency-agreement-guide-2022-en.pdf' when 'rea_sale' then 'guides/rea-sale-purchase-guide-2022-en.pdf' else 'agreement-v3.15-26102026.pdf' end;
        v := case when (it->>'std') in ('rea_agency', 'rea_sale') then 'August 2022' end;
      end if;
      items := items || jsonb_build_array(jsonb_strip_nulls(it || jsonb_build_object('file', f, 'version', v)));
    -- 051: a library document: its newest version, as the copy the page made at Send in this property's own docs folder
    -- (properties/<property>/docs/lib-<document>-v<version>.pdf, a path repo-link serves); never the library file itself, so replacing
    -- it later never changes a sent copy. Archived, or not copied: left out and listed.
    elsif it->>'kind' = 'lib' then
      select dv.version, dv.size_bytes into lv, lb from public.std_documents sd join public.std_document_versions dv on dv.doc_id = sd.id
       where sd.id = (it->>'lib')::uuid and sd.archived_at is null order by dv.version desc limit 1;
      lp := 'properties/' || p_property || '/docs/lib-' || (it->>'lib') || '-v' || lv || '.pdf';
      if lv is not null and exists (select 1 from storage.objects o where o.bucket_id = 'property-files' and o.name = lp) then
        items := items || jsonb_build_array(jsonb_strip_nulls(it || jsonb_build_object('version', lv, 'path', lp, 'bytes', lb)));
        paths := paths || jsonb_build_array(jsonb_build_object('bucket', 'property-files', 'path', lp));
      else
        left_out := left_out || jsonb_build_array(jsonb_build_object('what', 'document', 'title', it->>'title', 'why', case when lv is null then 'It is archived in your standard documents.' else 'It couldn''t be copied into the appraisal.' end));
      end if;
    elsif it->>'kind' = 'link' then
      items := items || jsonb_build_array(it);
    elsif it->>'kind' = 'file' then
      select pd.* into d from public.property_documents pd where pd.id = (it->>'doc')::uuid and pd.property_id = p_property and pd.archived_at is null
         and pd.bucket = 'property-files' and pd.mime_type = 'application/pdf' and public.repo_shareable(pd.kind, pd.source)
         -- only where repo-link serves a vendor's file from (fn/repo_link_handler.ts PATH_RE), so their Download always works
         and pd.path ~ '^properties/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/(docs|photos)/[A-Za-z0-9._-]{1,200}$';
      if found then
        items := items || jsonb_build_array(jsonb_strip_nulls(it || jsonb_build_object('path', d.path, 'bytes', d.size_bytes)));
        paths := paths || jsonb_build_array(jsonb_build_object('bucket', 'property-files', 'path', d.path));
      else
        left_out := left_out || jsonb_build_array(jsonb_build_object('what', 'document', 'title', it->>'title', 'why', 'It isn''t a PDF on the property file that can be shared any more.'));
      end if;
    end if;
  end loop;
  return jsonb_build_object('items', items, 'paths', paths, 'left_out', left_out);
end $$;

-- from 051_standard_documents.sql
create or replace function public.appraisal_doc_opens_claim(p_snapshot uuid, p_actor text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; ids bigint[]; first_at timestamptz; ops jsonb; em text := lower(btrim(coalesce(p_actor, '')));
begin
  perform pg_advisory_xact_lock(hashtextextended('appraisal_doc_mail:' || coalesce(p_snapshot::text, '') || ':' || em, 0));
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if s.id is null then return null; end if;
  select array_agg(o.id order by o.at), min(o.at) into ids, first_at from public.appraisal_doc_opens o
   where o.snapshot_id = s.id and o.actor = em and not exists (select 1 from public.appraisal_doc_mail m where m.snapshot_id = s.id and m.actor = em and o.id = any(m.open_ids));
  if ids is null or first_at > now() - interval '10 minutes' then return null; end if;
  ids := ids[1:200];
  insert into public.appraisal_doc_mail (snapshot_id, actor, open_ids) values (s.id, em, ids);
  select jsonb_agg(jsonb_build_object('item', o.item, 'title', o.title, 'at', o.at) order by o.at) into ops from public.appraisal_doc_opens o where o.id = any(ids);
  return jsonb_build_object('opens', ops, 'address', s.content->>'address', 'appraisal_id', s.appraisal_id, 'version', s.version,
    'who', (select r->>'name' from jsonb_array_elements(s.recipients) r where lower(r->>'email') = em limit 1), 'email', em);
end $$;

-- from 051_standard_documents.sql
create or replace function public.appraisal_doc_opens_due() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('snapshot_id', q.snapshot_id, 'actor', q.actor)), '[]'::jsonb) from (
    select o.snapshot_id, o.actor from public.appraisal_doc_opens o
     where not exists (select 1 from public.appraisal_doc_mail m where m.snapshot_id = o.snapshot_id and m.actor = o.actor and o.id = any(m.open_ids))
     group by o.snapshot_id, o.actor having min(o.at) <= now() - interval '10 minutes' limit 50) q
$$;

-- from 066_compare_scale.sql
create or replace function public.appraisal_snapshot_build(p_id uuid, p_extras jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views; secs jsonb; flds jsonb; comps jsonb := '[]'::jsonb; photos jsonb := '{}'::jsonb; months jsonb := '[]'::jsonb;
  assets jsonb := '{}'::jsonb; home jsonb := '{}'::jsonb; reviews jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb;
  c record; m record; a record; d record; rv record; x text; prob text; ad text; cmp text; nmax int; ids uuid[]; marea text;
  extras jsonb; sub text; lm date; ssales jsonb; sp jsonb; site jsonb; k text; v jsonb; img text; about jsonb := '{}'::jsonb;
  dclip uuid; cp jsonb; dz jsonb; di int; dom int; dat date;
begin
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  -- the sections: each rebuilt from the keys its type draws (appraisal_section_clean); unknown types and keys never reach a vendor
  select coalesce(jsonb_agg(public.appraisal_section_clean(s) order by i) filter (where public.appraisal_section_clean(s) is not null), '[]'::jsonb) into secs
    from jsonb_array_elements(r.sections) with ordinality as e(s, i);
  -- 043: the headings about the seller (Tim, 30 November 2026): an appraisal written from its set-up before then says "How I would
  -- sell it"; it is sealed with "Recommended marketing method", as its live page draws it (appraisal-core.js RENAMED)
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'how i would sell it'
        then jsonb_set(s, '{text}', to_jsonb('Recommended marketing method'::text)) else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  -- 046: the wording about the seller (Tim, 1 December 2026): the words the set-up wrote before then are sealed with the new words, as
  -- the live page draws them (appraisal-core.js REWORDED)
  if coalesce(r.setup->>'v', '') <> '' then
    select coalesce(jsonb_agg(case
        when s->>'type' = 'heading' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'my opinion of price'
          then jsonb_set(s, '{text}', to_jsonb('The price opinion'::text))
        when s->>'type' = 'para' and lower(regexp_replace(coalesce(s->>'text', ''), '^\s+|\s+$', '', 'g')) = 'whichever way you choose, you should know how each one works. my recommendation is marked.'
          then jsonb_set(s, '{text}', to_jsonb('Whichever way you choose, you should know how each one works. The recommended method is marked.'::text))
        when s->>'type' = 'list' and jsonb_typeof(s->'items') = 'array' and jsonb_array_length(s->'items') > 0
          then jsonb_set(s, '{items}', (select jsonb_agg(case when jsonb_typeof(it) = 'string' and lower(regexp_replace(it #>> '{}', '^\s+|\s+$', '', 'g')) = 'offers any time: i bring every one to you'
              then to_jsonb('Offers any time: every one is brought to you'::text) else it end order by j) from jsonb_array_elements(s->'items') with ordinality as q(it, j)))
        when s->>'type' = 'home' and lower(regexp_replace(coalesce(s->>'label', ''), '^\s+|\s+$', '', 'g')) = 'a mockup of how your listing could look, to show you how i would present your home. it is not live, and nothing has been advertised.'
          then jsonb_set(s, '{label}', to_jsonb('A mockup of how your listing could look, to show how your home could be presented. It is not live, and nothing has been advertised.'::text))
        else s end order by i), '[]'::jsonb) into secs
      from jsonb_array_elements(secs) with ordinality as e(s, i);
  end if;
  -- 041: an appraisal written from its set-up with no header of its own (and not "Use my own") draws the header library's default clip
  -- (Tim, 30 November 2026: "default to the signal hill aerial one"), as the live page does (appraisal-core.js DEFAULT_HEADER)
  if coalesce(r.setup->>'v', '') <> '' and coalesce(r.setup->>'header', '') <> 'own' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'header') then
    select hc.id into dclip from public.header_clips hc where hc.is_default and hc.archived_at is null limit 1;
    if dclip is not null then
      secs := jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', dclip::text, 'kind', 'video', 'credit', 'DunedinNZ',
        'focus', jsonb_build_object('x', 50, 'y', 50), 'zoom', 1, 'bright', 1, 'speed', 0.6)) || secs;
    end if;
  end if;
  -- 049: Key documents (Tim, 1 December 2026: "highly important from a compliance standpoint"): an appraisal written from its set-up with
  -- no list of its own gets the standard list (the two Real Estate Authority guides, the sample agency agreement and the marketing
  -- packages), at the end, as the live page draws it (appraisal-core.js docsDefault)
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'docs') then
    secs := secs || jsonb_build_array(public.appraisal_section_clean(jsonb_build_object('type', 'docs')));
  end if;
  -- 050: the closing panel (Tim, 1 December 2026): an appraisal written from its set-up with none gets the panel with the standard words,
  -- last, as the live page draws it (appraisal-core.js CLOSER)
  if coalesce(r.setup->>'v', '') <> '' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'closer') then
    secs := secs || jsonb_build_array(jsonb_build_object('type', 'closer'));
  end if;
  -- 053: the softer standard blurb (Tim, 2 December 2026): a closing panel still holding the earlier standard blurb word for word takes the
  -- new one; Tim's own words are kept. A copy sealed before (look 8 or 9) is never touched.
  select coalesce(jsonb_agg(case when s->>'type' = 'closer' and btrim(regexp_replace(coalesce(s->>'feeBlurb', ''), '\s+', ' ', 'g')) = public.ap_blurb_old()
      then jsonb_set(s, '{feeBlurb}', to_jsonb(public.ap_blurb_new())) else s end order by i), '[]'::jsonb) into secs
    from jsonb_array_elements(secs) with ordinality as e(s, i);
  -- the figures: each range, the bedrooms wording and the method, nothing else
  flds := jsonb_strip_nulls(jsonb_build_object(
    'ranges', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', public.ap_s(q->'key'), 'option', public.ap_s(q->'option'), 'involves', public.ap_s(q->'involves'), 'low', public.ap_n(q->'low'), 'high', public.ap_n(q->'high'))) order by i), '[]'::jsonb)
                 from jsonb_array_elements(case when jsonb_typeof(r.fields->'ranges') = 'array' then r.fields->'ranges' else '[]'::jsonb end) with ordinality as e(q, i) where jsonb_typeof(q) = 'object'),
    'bedrooms', public.ap_s(r.fields->'bedrooms'),
    'method', case when jsonb_typeof(r.fields->'method') = 'object' then jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(r.fields->'method'->'name'), 'key', public.ap_s(r.fields->'method'->'key'), 'text', public.ap_s(r.fields->'method'->'text'))) end));
  -- 046: the recommended method's sentence exactly as the set-up wrote it, with the new words and the rest kept (appraisal-core.js REMETHOD)
  if coalesce(r.setup->>'v', '') <> '' and jsonb_typeof(flds->'method'->'text') = 'string' then
    x := btrim(flds->'method'->>'text');
    if x ~ '^I''d recommend a deadline sale, with offers due (after the [a-z]+ open home|in (week|month) [0-9]+), once the first wave of buyers has been through\.$' then
      x := 'A deadline sale is recommended, ' || substr(x, length('I''d recommend a deadline sale, ') + 1);
    elsif x ~ '^I''d recommend a tender, closing (after the [a-z]+ open home|in (week|month) [0-9]+), once the first wave of buyers has been through\.$' then
      x := 'A tender is recommended, ' || substr(x, length('I''d recommend a tender, ') + 1);
    elsif x ~ '^I''d recommend an auction (after the [a-z]+ open home|in (week|month) [0-9]+), while the first wave of buyers is at its strongest\.$' then
      x := 'An auction is recommended ' || substr(x, length('I''d recommend an auction ') + 1);
    elsif x ~ '^I''d recommend expressions of interest, closing (after the [a-z]+ open home|in (week|month) [0-9]+), so we can work with the best of the buyers on the terms\.$' then
      x := 'Expressions of interest are recommended, ' || substr(x, length('I''d recommend expressions of interest, ') + 1);
    elsif x = 'I''d recommend selling by negotiation, so buyers can make offers as soon as they are ready.' then
      x := 'Selling by negotiation is recommended, so buyers can make offers as soon as they are ready.';
    else x := null; end if;
    if x is not null then flds := jsonb_set(flds, '{method,text}', to_jsonb(x)); end if;
    x := null;
  end if;
  prob := public.appraisal_wording_problem(jsonb_build_array(secs, flds, r.title, r.prepared_for, r.address));
  if prob <> '' then raise exception '%', prob; end if;
  -- no link, phone number or email in the wording (the library header's own link is the photo itself, and the file and photo ids are
  -- references, not wording: an id such as "...-0123-4567-..." would read as a phone number)
  x := public.appraisal_contact_find(jsonb_build_array((select coalesce(jsonb_agg(case when s->>'type' = 'docs' then jsonb_build_object('type', 'docs', 'titles', (select coalesce(jsonb_agg(q->'title'), '[]'::jsonb) from jsonb_array_elements(s->'items') q)) else s - 'url' - 'asset' - 'photos' - 'clip' end), '[]'::jsonb) from jsonb_array_elements(secs) s), flds - 'ranges',
    (select coalesce(jsonb_agg(q - 'key' - 'low' - 'high'), '[]'::jsonb) from jsonb_array_elements(coalesce(flds->'ranges', '[]'::jsonb)) q), r.title, r.prepared_for));
  if x is not null then
    raise exception 'This wording holds a link, a phone number or an email, which don''t belong on an appraisal: "%". Change it on the set-up or sections screen, then send.', left(x, 80);
  end if;

  -- 049: Key documents, frozen as they are now: a standard document by its versioned file on the site, a PDF on the property file by its
  -- path (sealed with the other files), a link as typed. A PDF that is no longer on the file, or can't be shared, is left out and listed.
  for di in 0 .. jsonb_array_length(secs) - 1 loop
    if secs->di->>'type' = 'docs' then
      dz := public.ap_docs_seal(secs->di->'items', r.property_id, p_extras);
      secs := jsonb_set(secs, array[di::text, 'items'], dz->'items');
      paths := paths || (dz->'paths'); left_out := left_out || (dz->'left_out');
    end if;
  end loop;

  -- the shown comparables, the vendor's fields only (never Tim's private note, the source, its link or reference)
  -- 065: sold and for-context homes first, then the homes for sale now (listed), each group in Tim's order (position, created_at, id),
  -- as the page draws them from look 11 ("Recent sales", then "For sale now", numbered straight through)
  for c in select * from public.appraisal_comps where appraisal_id = r.id and shown order by (status = 'listed'), position, created_at, id loop
    prob := public.appraisal_wording_problem(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if prob <> '' then raise exception 'The comparable at %: %', c.address, prob; end if;
    x := public.appraisal_contact_find(jsonb_build_array(c.address, c.suburb, c.method, c.agency));
    if x is not null then raise exception 'The comparable at % holds a link, a phone number or an email: "%". Change it on the Comparables screen, then send.', c.address, left(x, 80); end if;
    -- how it compares: Tim's ticked wording only, and it must pass both checks
    cmp := null;
    if c.compare_ticked and btrim(c.compare_text) <> '' then
      prob := public.appraisal_wording_problem(to_jsonb(c.compare_text));
      if prob <> '' then raise exception 'How % compares: %', c.address, prob; end if;
      if public.appraisal_contact_problem(c.compare_text) then
        raise exception 'How % compares holds a link, a phone number or an email. Change it on the Comparables screen, then send.', c.address;
      end if;
      cmp := c.compare_text;
    end if;
    -- another agency's advertisement is a quote: shown only when it passes both checks, otherwise left out and listed for Tim
    ad := null;
    if btrim(c.ad_text) <> '' then
      if public.appraisal_wording_problem(to_jsonb(c.ad_text)) <> '' then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', public.appraisal_wording_problem(to_jsonb(c.ad_text)));
      elsif public.appraisal_contact_problem(c.ad_text) then
        left_out := left_out || jsonb_build_object('what', 'advertisement', 'comp', c.address, 'why', 'It holds a link, a phone number or an email.');
      else ad := c.ad_text; end if;
    end if;
    -- 065: a home for sale carries its days on the market FIXED at sealing, so the copy never changes as days pass: Tim's typed figure,
    -- else from the listing date to the appraisal's date (prepared_on, or today in New Zealand when it has none), never negative; with
    -- the date it was counted to (days_at). Neither known: neither is sealed.
    dom := null; dat := null;
    if c.status = 'listed' then
      dat := coalesce(r.prepared_on, (now() at time zone 'Pacific/Auckland')::date);
      dom := coalesce(c.days_on_market, case when c.listed_on is not null then greatest(0, dat - c.listed_on) end);
      if dom is null then dat := null; end if;
    end if;
    -- 066: where Tim set their home against this one (compare_step, -3 to 3) goes with the wording only: sealed only when the wording
    -- itself is (ticked, not empty, passed both checks) and the step is set, so the tag and the words a vendor reads always go together.
    -- The reason chips Tim tapped (compare_lifted, compare_held) are his alone: never sealed. The key list below is explicit on
    -- purpose, so a column added to appraisal_comps never reaches a vendor by itself; keep it explicit.
    comps := comps || jsonb_strip_nulls(jsonb_build_object('id', c.id, 'position', c.position, 'status', c.status, 'address', c.address,
      'suburb', nullif(c.suburb, ''), 'price', c.price, 'sold_on', c.sold_on, 'listed_on', c.listed_on, 'method', nullif(c.method, ''), 'days_to_sell', c.days_to_sell,
      'days_on_market', dom, 'days_at', dat,
      'bedrooms', c.bedrooms, 'bathrooms', c.bathrooms, 'living_areas', c.living_areas, 'floor_m2', c.floor_m2, 'land_m2', c.land_m2, 'cv', c.cv, 'agency', nullif(c.agency, ''),
      'sold_by_tim', c.sold_by_tim, 'ad_text', ad, 'compare_text', cmp, 'compare_ticked', cmp is not null,
      'compare_step', case when cmp is not null then c.compare_step end, 'ring', c.ring, 'distance_m', c.distance_m, 'shown', true));
    -- its photos, the print photo first
    for m in select * from public.appraisal_media where appraisal_id = r.id and comp_id = c.id order by cover desc, position, created_at, id loop
      photos := jsonb_set(photos, array[c.id::text], coalesce(photos->(c.id::text), '[]'::jsonb) || jsonb_build_object('path', m.path, 'cover', m.cover));
      paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', m.path);
    end loop;
  end loop;

  -- the market report, when Tim switched it on: only the area the report draws and only the months it draws (market-core.js pickArea
  -- and lastYear: Tim's area, else Dunedin, else Dunedin City, else the area with the most months; its latest twelve calendar months).
  -- 064: the months come through market_report_months, the same reader Tim's draft page uses. The stored monthly figures, plus, where a
  -- month has none of its own, the middle half of sales and the price bands worked out from the Sales library's home sales: monthly
  -- totals only, never an individual sale or address.
  if coalesce(r.setup->>'market', '') = 'true' then
    select q.area into marea from (select mm.area, count(*) n from public.market_months mm group by mm.area) q
     order by (lower(btrim(q.area)) = lower(btrim(coalesce(r.setup->>'marketArea', ''))) and btrim(coalesce(r.setup->>'marketArea', '')) <> '') desc,
              (lower(btrim(q.area)) = 'dunedin') desc, (lower(btrim(q.area)) = 'dunedin city') desc, q.n desc, q.area collate "C" asc limit 1;
    if marea is not null then
      select coalesce(jsonb_agg(e order by e->>'month'), '[]'::jsonb) into months
        from jsonb_array_elements(public.market_report_months(marea)) e
       where (e->>'month')::date >= ((select max(x.month) from public.market_months x where x.area = marea) - interval '11 months')::date;
    end if;
  end if;

  -- the header and the video introduction: the files the sections name, frozen by path
  select coalesce(array_agg((s->>'asset')::uuid), '{}') into ids from jsonb_array_elements(secs) s
   where ((s->>'type' = 'header' and s->>'src' = 'asset') or s->>'type' = 'intro') and (s->>'asset') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for a in select * from public.appraisal_assets where appraisal_id = r.id and id = any(ids) loop
    assets := assets || jsonb_build_object(a.id::text, jsonb_strip_nulls(jsonb_build_object('bucket', a.bucket, 'path', a.path, 'still_path', a.still_path, 'mime', a.mime_type, 'kind', a.kind, 'role', a.role, 'bytes', a.size_bytes)));
    paths := paths || jsonb_build_object('bucket', a.bucket, 'path', a.path);
    if a.still_path is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', a.still_path); end if;
  end loop;
  -- 041: a header from the library: the byte-for-byte copy made at Send in the appraisal's own folder (ap_clip_copy), frozen by path, so
  -- a later change to the library never changes a sent copy. Not copied: left out, and listed for Tim.
  for x in select distinct s->>'clip' from jsonb_array_elements(secs) s
            where s->>'type' = 'header' and s->>'src' = 'clip' and (s->>'clip') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' loop
    cp := public.ap_clip_copy(r.id, x::uuid);
    if cp is null then
      left_out := left_out || jsonb_build_object('what', 'header', 'why', 'The header clip from your library couldn''t be copied into the appraisal.');
    else
      assets := assets || jsonb_build_object(x, jsonb_strip_nulls(jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path', 'still_path', cp->>'still_path', 'mime', 'video/mp4', 'kind', 'video', 'role', 'header',
        'bytes', (select hc.size_bytes from public.header_clips hc where hc.id = x::uuid))));
      paths := paths || jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path');
      if cp->>'still_path' is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', cp->>'still_path'); end if;
    end if;
  end loop;

  -- the mockup's photos: photos on this property's file, not removed, as chosen in the sections
  select coalesce(array_agg((p #>> '{}')::uuid), '{}') into ids from (select jsonb_array_elements(case when jsonb_typeof(s->'photos') = 'array' then s->'photos' else '[]'::jsonb end) p
      from jsonb_array_elements(secs) s where s->>'type' = 'home') q
   where jsonb_typeof(p) = 'string' and (p #>> '{}') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for d in select * from public.property_documents where property_id = r.property_id and id = any(ids) and kind = 'Photo' and archived_at is null
             and bucket = 'property-files' and coalesce(mime_type, '') like 'image/%' loop
    home := home || jsonb_build_object(d.id::text, jsonb_strip_nulls(jsonb_build_object('path', d.path, 'room', nullif(d.room, ''))));
    paths := paths || jsonb_build_object('bucket', 'property-files', 'path', d.path);
  end loop;

  -- Tim's ticked Google reviews, newest first, as they are now: a review that fails either check is left out and listed
  if exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'reviews') then
    select greatest(1, least(12, coalesce((select (s->>'max')::int from jsonb_array_elements(secs) s where s->>'type' = 'reviews' and (s->>'max') ~ '^[0-9]{1,2}$' limit 1), 6))) into nmax;
    for rv in select * from public.tim_reviews where ticked and removed_at is null and rating between 1 and 5 order by reviewed_on desc, id loop
      exit when jsonb_array_length(reviews) >= nmax;
      if public.appraisal_wording_problem(jsonb_build_array(rv.body, rv.reviewer)) <> '' or public.appraisal_contact_problem(rv.body) then
        left_out := left_out || jsonb_build_object('what', 'review', 'reviewer', rv.reviewer, 'why', 'It mentions a fee or "as is", or holds a link, a phone number or an email.');
        continue;
      end if;
      reviews := reviews || jsonb_strip_nulls(jsonb_build_object('id', rv.id, 'reviewer', rv.reviewer, 'rating', rv.rating, 'reviewed_on', rv.reviewed_on, 'body', nullif(rv.body, ''),
        'url', case when rv.url ~ '^https://[^[:space:]"''<>]+$' then rv.url end, 'ticked', true));
    end loop;
  end if;

  -- ── what the look (038) also draws, frozen as it was at sending ──
  -- the vendor's own figures for the "Yours" column, only beside shown comparables (the live page works them out only then)
  extras := jsonb_strip_nulls(jsonb_build_object('subject', case when jsonb_array_length(comps) > 0 and jsonb_typeof(p_extras) = 'object' and p_extras ? 'subject'
    then public.ap_subject(p_extras->'subject', coalesce(r.setup->>'showCv', '') = 'true') end));
  -- everything that sold in their suburb in the past year, and in suburbs Tim has joined with it as one (039: appraisal_suburb_sales,
  -- the same function Tim's live page reads through agent_appraisal_suburb_sales, so the sealed copy draws what the live page drew)
  sub := btrim(coalesce(r.setup->>'suburb', ''));
  if public.ap_suburb_name(sub) <> '' then
    extras := extras || jsonb_build_object('suburbSales', public.appraisal_suburb_sales(sub));
  end if;
  -- Tim's About and contact as the public saw it at that moment (038 site_profile_public: off stays off), its drawn fields only, and his
  -- picture and About images from the copies made at Send (a picture not copied is left out, and listed for Tim)
  sp := public.site_profile_public();
  if jsonb_typeof(sp) = 'object' then
    for k, v in select e.key, e.value from jsonb_each(case when jsonb_typeof(sp->'about') = 'object' then sp->'about' else '{}'::jsonb end) as e where e.key in ('tim', 'agency') and jsonb_typeof(e.value) = 'object' loop
      img := public.ap_site_copy(r.id, v->>'image_path');
      if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
      elsif coalesce(v->>'image_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your About image', 'why', 'It couldn''t be copied into the appraisal.'); end if;
      about := about || jsonb_build_object(k, jsonb_strip_nulls(jsonb_build_object('heading', public.ap_s(v->'heading'), 'body', public.ap_s(v->'body'), 'image', img)));
    end loop;
    img := public.ap_site_copy(r.id, sp->>'photo_path');
    if img is not null then paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', img);
    elsif coalesce(sp->>'photo_path', '') <> '' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'your profile picture', 'why', 'It couldn''t be copied into the appraisal.'); end if;
    site := jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(sp->'name'), 'licence', public.ap_s(sp->'licence'), 'phone', public.ap_s(sp->'phone'), 'email', public.ap_s(sp->'email'),
      'photo', img, 'about', about,
      'channels', (select coalesce(jsonb_agg(jsonb_build_object('key', ch->>'key', 'value', coalesce(ch->>'value', '')) order by i), '[]'::jsonb)
                     from jsonb_array_elements(case when jsonb_typeof(sp->'channels') = 'array' then sp->'channels' else '[]'::jsonb end) with ordinality as e(ch, i)
                    where jsonb_typeof(ch) = 'object' and ch->>'key' in ('call', 'text', 'email', 'form', 'whatsapp', 'messenger', 'discord', 'telegram', 'signal'))));
    extras := extras || jsonb_build_object('site', site);
  end if;

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 12, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;

-- who may call them, from the same files
revoke all on function public.guard_appraisal_event() from public, anon, authenticated;
revoke all on function public.appraisal_contact_problem(text) from public, anon, authenticated;
revoke all on function public.appraisal_contact_find(jsonb) from public, anon, authenticated;
revoke all on function public.appraisal_chain_of(uuid) from public, anon, authenticated;
revoke all on function public.appraisal_vendor_ok(uuid) from public, anon, authenticated;
revoke all on function public.ap_subject(jsonb, boolean), public.ap_site_copy(uuid, text) from public, anon, authenticated;
revoke all on function public.market_report_months(text) from public, anon, authenticated;
revoke all on function public.ap_clip_copy(uuid, uuid) from public, anon, authenticated;
revoke all on function public.appraisal_suburb_sales(text) from public, anon, authenticated;
revoke all on function public.site_profile_public() from public;
grant execute on function public.site_profile_public() to anon, authenticated;
revoke all on function public.ap_one(jsonb) from public, anon, authenticated;
revoke all on function public.ap_pri_set(jsonb) from public, anon, authenticated;
revoke all on function public.appraisal_wording_problem(jsonb) from public, anon, authenticated;
revoke all on function public.guard_pri_members() from public, anon, authenticated;
revoke all on function public.ap_pri_for(uuid) from public, anon, authenticated;
revoke all on function public.ap_pri_answer(jsonb, jsonb) from public, anon, authenticated;
revoke all on function public.ap_blurb_old() from public, anon, authenticated;
revoke all on function public.ap_blurb_new() from public, anon, authenticated;
revoke all on function public.qa_priorities_mine(uuid) from public, anon;
grant execute on function public.qa_priorities_mine(uuid) to authenticated;
revoke all on function public.vendor_priorities_read(uuid) from public, anon;
grant execute on function public.vendor_priorities_read(uuid) to authenticated;
revoke all on function public.ap_pri_row(public.appraisal_snapshots, text, jsonb) from public, anon, authenticated;
revoke all on function public.vendor_priorities_save(uuid, text, jsonb) from public, anon;
grant execute on function public.vendor_priorities_save(uuid, text, jsonb) to authenticated;
revoke all on function public.vendor_priorities_finish(uuid) from public, anon;
grant execute on function public.vendor_priorities_finish(uuid) to authenticated;
revoke all on function public.ap_pri_words(jsonb) from public, anon, authenticated;
revoke all on function public.ap_pri_owners(uuid) from public, anon, authenticated;
revoke all on function public.ap_pri_view(uuid) from public, anon, authenticated;
revoke all on function public.ap_pri_chain(uuid) from public, anon, authenticated;
revoke all on function public.ap_pri_group(uuid) from public, anon, authenticated;
revoke all on function public.ap_pri_group_key(uuid) from public, anon, authenticated;
revoke all on function public.ap_pri_who(uuid, text) from public, anon, authenticated;
revoke all on function public.ap_pri_row_tim(public.appraisal_views, text, jsonb) from public, anon, authenticated;
revoke all on function public.agent_priorities_people(uuid) from public, anon;
grant execute on function public.agent_priorities_people(uuid) to authenticated;
revoke all on function public.agent_priorities_together_read(uuid, text) from public, anon;
grant execute on function public.agent_priorities_together_read(uuid, text) to authenticated;
revoke all on function public.agent_priorities_in_person_save(uuid, text, text, jsonb) from public, anon;
grant execute on function public.agent_priorities_in_person_save(uuid, text, text, jsonb) to authenticated;
revoke all on function public.agent_priorities_in_person_finish(uuid, text) from public, anon;
grant execute on function public.agent_priorities_in_person_finish(uuid, text) to authenticated;
revoke all on function public.ap_docs_seal(jsonb, uuid, jsonb) from public, anon, authenticated;
revoke all on function public.appraisal_doc_opens_claim(uuid, text) from public, anon, authenticated;
grant execute on function public.appraisal_doc_opens_claim(uuid, text) to service_role;
revoke all on function public.appraisal_doc_opens_due() from public, anon, authenticated;
grant execute on function public.appraisal_doc_opens_due() to service_role;

-- 037's, copied word for word
-- the notify function asks, with the caller's own token, whether this event is theirs to report (a vendor's own event, not yet told)
create or replace function public.appraisal_event_mine(p_event bigint) returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and exists (select 1 from public.appraisal_events e where e.id = p_event and e.kind <> 'sent' and e.notified_at is null
    and e.actor = lower(coalesce(auth.jwt()->>'email', '')))
$$;
revoke all on function public.appraisal_event_mine(bigint) from public, anon;
grant execute on function public.appraisal_event_mine(bigint) to authenticated;

-- live's own (032, 048): every change moves updated_at
create or replace trigger appraisal_views_touch before update on public.appraisal_views for each row execute function public.touch_updated();
create or replace trigger appraisal_templates_touch before update on public.appraisal_templates for each row execute function public.touch_updated();

-- from 037_appraisal_send.sql
create or replace trigger appraisal_versions_kept before update or delete on public.appraisal_versions for each row execute function public.guard_appraisal_kept();
