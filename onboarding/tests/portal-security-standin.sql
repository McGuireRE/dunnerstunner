-- The local stand-in for migration 100 (never the live project). On an empty database: tests/pg-standin.sql, then this file, then the
-- output of node tests/portal-security-rollback.js. It adds auth.mfa_factors as the live project has it (the columns 100 reads, the
-- status type, the owner's right to read it and nobody else's), is_agent() with live's grants, and the Quiet List helpers of 100 word for
-- word as live has them on the few columns they read, with short callers standing in for the real ones.
create type auth.factor_status as enum ('unverified', 'verified');
create type auth.factor_type as enum ('totp', 'webauthn', 'phone');
create table auth.mfa_factors (id uuid primary key default gen_random_uuid(), user_id uuid not null, friendly_name text, factor_type auth.factor_type not null default 'totp',
  status auth.factor_status not null, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), secret text);
create index factor_id_created_at_idx on auth.mfa_factors (user_id, created_at);
create index mfa_factors_user_id_idx on auth.mfa_factors (user_id);
alter table auth.mfa_factors enable row level security;
revoke all on auth.mfa_factors from public, anon, authenticated;

create or replace function public.is_agent()
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from public.agents a where lower(a.email) = lower(coalesce(auth.jwt()->>'email','')));
$function$;
revoke all on function public.is_agent() from public, anon, authenticated, service_role;
grant execute on function public.is_agent() to authenticated, service_role;

create sequence public.ql_listing_seq;
create table public.ql_members (id uuid primary key default gen_random_uuid(), user_id uuid, email text, status text default 'pending', qualified_to numeric, cash_verified boolean default false, sale_free boolean default false);
create table public.ql_listings (id uuid primary key default gen_random_uuid(), ref text, status text default 'draft', published_at timestamptz, to_market_at timestamptz, updated_at timestamptz, vendor_email text,
  share_enabled boolean default false, share_slug text, headline text, share_summary text, share_image_url text, suburb text, city text, share_show_street boolean, street text, property_type text,
  beds int, baths int, parking text, land_m2 numeric, floor_m2 numeric, qualify_price numeric, req_cash boolean default false, req_no_sale boolean default false);
create table public.ql_interests (user_id uuid, listing_id uuid);
alter table public.ql_listings enable row level security;
create policy ql_listings_agent on public.ql_listings for all using (public.is_agent()) with check (public.is_agent());

create function public.ql_is_owner(p_email text) returns boolean language sql stable security definer set search_path to 'public' as $function$
  select coalesce(p_email,'') <> '' and exists (select 1 from public.ql_listings l where l.status in ('draft','live','under_offer')
    and lower(p_email) = any (string_to_array(regexp_replace(lower(coalesce(l.vendor_email,'')), '\s', '', 'g'), ',')))
$function$;
create function public.ql_early_ok(m ql_members, l ql_listings) returns boolean language sql stable security definer set search_path to 'public' as $function$
  select l.published_at is null or l.published_at <= now() - interval '48 hours' or public.ql_is_owner(m.email)
$function$;
create function public.ql_member_sees(m ql_members, l ql_listings) returns boolean language sql stable security definer set search_path to 'public' as $function$
  select l.status in ('live','under_offer') and (
    (m.status = 'approved' and public.ql_early_ok(m, l))
    or (l.share_enabled and exists (select 1 from public.ql_interests i where i.user_id = m.user_id and i.listing_id = l.id)))
$function$;
create function public.ql_qualifies(m ql_members, l ql_listings) returns boolean language sql immutable set search_path to 'public' as $function$
  select m.status = 'approved'
    and coalesce(m.qualified_to, 0) >= coalesce(l.qualify_price, 0)
    and (not l.req_cash or m.cash_verified)
    and (not l.req_no_sale or m.sale_free or m.cash_verified)
$function$;
create function public.ql_share_json(l ql_listings) returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select jsonb_strip_nulls(jsonb_build_object('slug', l.share_slug, 'ref', l.ref, 'status', l.status, 'headline', l.headline, 'summary', l.share_summary, 'image', l.share_image_url,
    'suburb', l.suburb, 'city', l.city, 'street', case when l.share_show_street then l.street end,
    'type', l.property_type, 'beds', l.beds, 'baths', l.baths, 'parking', l.parking, 'land', l.land_m2, 'floor', l.floor_m2))
$function$;
create function public.ql_listing_ref() returns trigger language plpgsql set search_path to 'public' as $function$
begin
  if new.ref is null then new.ref := 'QL-' || lpad(nextval('public.ql_listing_seq')::text, 4, '0'); end if;
  if new.status in ('live','under_offer') and new.published_at is null then new.published_at := now(); end if;
  if new.status = 'to_market' and new.to_market_at is null then new.to_market_at := now(); end if;
  new.updated_at := now();
  return new;
end $function$;
create trigger ql_listing_ref before insert or update on public.ql_listings for each row execute function public.ql_listing_ref();
create function public.ql_can_see(lid uuid) returns boolean language sql stable security definer set search_path to 'public' as $function$
  select public.is_agent() or exists (select 1 from public.ql_members m join public.ql_listings l on l.id = lid where m.user_id = auth.uid() and public.ql_member_sees(m, l))
$function$;
-- short stand-ins for the callers of the other two (live: ql_share_page and ql_qualified_members, both security definer and owned by postgres)
create function public.ql_share_page(p_slug text) returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select public.ql_share_json(l) from public.ql_listings l where l.share_slug = p_slug and l.share_enabled
$function$;
create function public.ql_qualified_members(lid uuid) returns setof uuid language sql stable security definer set search_path to 'public' as $function$
  select m.id from public.ql_members m join public.ql_listings l on l.id = lid where public.is_agent() and public.ql_qualifies(m, l)
$function$;
-- live's grants: ql_can_see and the member functions are signed-in only
revoke execute on function public.ql_can_see(uuid), public.ql_qualified_members(uuid) from public, anon;
grant select, insert, update, delete on public.ql_members, public.ql_listings, public.ql_interests to authenticated, service_role;
-- (functions are made with execute for everyone; live has taken PUBLIC off the first four)
revoke execute on function public.ql_early_ok(public.ql_members, public.ql_listings), public.ql_is_owner(text), public.ql_member_sees(public.ql_members, public.ql_listings), public.ql_share_json(public.ql_listings) from public;

-- a large table read through the same kind of rule as live's, for the timing
create table public.market_sales (id uuid primary key default gen_random_uuid(), address text, suburb text, price numeric, sold_on date, body jsonb);
insert into public.market_sales (address, suburb, price, sold_on, body) select g || ' Sample Street', 'Sample', 400000 + g, date '2024-01-01' + (g % 700), jsonb_build_object('beds', g % 5, 'note', repeat('x', 200)) from generate_series(1, 20000) g;
alter table public.market_sales enable row level security;
create policy market_sales_agent on public.market_sales for all using (public.is_agent()) with check (public.is_agent());
grant select, insert, update, delete on public.market_sales to authenticated, service_role;
