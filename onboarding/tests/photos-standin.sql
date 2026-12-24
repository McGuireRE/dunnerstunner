-- A local PostgreSQL 16 stand-in for migration 080's rollback test. NEVER run on the live project.
-- On an empty database, each with psql -v ON_ERROR_STOP=1 -f: 1. tests/pg-standin.sql  2. this file  3. tests/photos-practice.sql
-- The tables 080 touches, cut down to the columns it reads (appraisal_media whole), and word for word from live (read with SELECTs only,
-- 24 December 2026): appraisal_media's columns, checks, indexes, policy, grants and triggers, guard_appraisal_media, guard_media_page_url,
-- appraisal_media_for_sale and for_sale_photos. The checks at the end stop when one of the four functions differs from live.
create table public.appraisal_views (id uuid primary key default gen_random_uuid(), property_id uuid references public.properties(id) on delete cascade, title text not null default '', address text not null default '', prepared_for text not null default '',
  prepared_on date, status text not null default 'draft', setup jsonb not null default '{}', fields jsonb not null default '{}', sections jsonb not null default '[]', created_at timestamptz default now(), updated_at timestamptz default now());
-- as live's guard_appraisal_view does for 'sent': only the send may set it, and a sent row never changes
create function public.guard_appraisal_view() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op in ('UPDATE', 'DELETE') and old.status = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  if tg_op = 'DELETE' then return old; end if;
  if new.status = 'sent' and coalesce(current_setting('app.appraisal_send', true), '') <> 'on' then raise exception 'An appraisal is marked sent only by sending it'; end if;
  return new;
end $$;
create trigger appraisal_views_guard before insert or update or delete on public.appraisal_views for each row execute function public.guard_appraisal_view();
create table public.appraisal_versions (appraisal_id uuid primary key references public.appraisal_views(id), previous_id uuid not null, chain_id uuid not null, made_by text not null default '', made_at timestamptz not null default now());
create table public.market_sales (id uuid primary key default gen_random_uuid(), suburb text not null, sold_on date not null, price integer not null, address text not null default '', photos jsonb not null default '[]');
create table public.for_sale_homes (id uuid primary key default gen_random_uuid(), address text not null default '', suburb text not null default '', status text not null default 'for_sale', listed_on date, photos jsonb not null default '[]', created_at timestamptz not null default now());
create table public.appraisal_comps (id uuid primary key default gen_random_uuid(), appraisal_id uuid not null references public.appraisal_views(id) on delete cascade, position integer not null default 0, status text not null default 'sold',
  address text not null, suburb text not null default '', price integer, sold_on date, listed_on date, sale_id uuid references public.market_sales(id) on delete set null, for_sale_id uuid references public.for_sale_homes(id) on delete set null, created_at timestamptz default now());

create table public.appraisal_media (id uuid primary key default gen_random_uuid(), appraisal_id uuid not null references public.appraisal_views(id) on delete cascade, comp_id uuid references public.appraisal_comps(id) on delete cascade,
  path text not null unique check (length(path) <= 500), file_name text not null default '' check (length(file_name) <= 200), mime_type text, size_bytes bigint, width integer check (width > 0), height integer check (height > 0),
  position integer not null default 0, cover boolean not null default false, source text not null default 'upload' constraint appraisal_media_source_check check (source in ('upload', 'folder', 'url')),
  source_url text check (source_url ~ '^https://' and length(source_url) <= 1000), created_by text not null default coalesce(auth.jwt()->>'email', ''), created_at timestamptz not null default now(),
  page_url text check (page_url is null or (page_url ~ '^https?://[^[:space:]]+$' and length(page_url) <= 1000)));
create index appraisal_media_appraisal_idx on public.appraisal_media (appraisal_id);
create index appraisal_media_comp_idx on public.appraisal_media (comp_id, position);
alter table public.appraisal_media enable row level security;
create policy appraisal_media_agent on public.appraisal_media for all to authenticated using (public.is_agent()) with check (public.is_agent());
revoke all on public.appraisal_media from anon, authenticated; grant select, insert, update, delete on public.appraisal_media to authenticated;

CREATE OR REPLACE FUNCTION public.appraisal_media_for_sale()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare fid uuid;
begin
  if new.comp_id is null then return null; end if;
  select c.for_sale_id into fid from public.appraisal_comps c where c.id = new.comp_id and c.status = 'listed';
  if fid is null then return null; end if;
  -- one path per file name: a copy made for another appraisal keeps its file name, so it is never recorded twice
  update public.for_sale_homes h set photos = h.photos || jsonb_build_array(new.path)
   where h.id = fid and jsonb_array_length(h.photos) < 30
     and not exists (select 1 from jsonb_array_elements_text(h.photos) y where regexp_replace(y, '^.*/', '') = regexp_replace(new.path, '^.*/', ''));
  return null;
end $function$;
CREATE OR REPLACE FUNCTION public.for_sale_photos(p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with h as (select * from public.for_sale_homes where id = p_id),
  p as (select e.v #>> '{}' path, e.o from h, jsonb_array_elements(h.photos) with ordinality as e(v, o) where jsonb_typeof(e.v) = 'string'),
  r as (select p.o, coalesce((select m.path from public.appraisal_media m where m.path = p.path),
      (select m.path from public.appraisal_media m join public.appraisal_comps c on c.id = m.comp_id
        where c.for_sale_id = p_id and m.path like '%/' || replace(replace(regexp_replace(p.path, '^.*/', ''), '%', '\%'), '_', '\_') order by m.created_at, m.id limit 1)) path from p),
  ok as (select r.path, r.o, row_number() over (order by coalesce((select bool_or(m.cover) from public.appraisal_media m where m.path = r.path), false) desc, r.o) n
           from r where r.path is not null)
  select coalesce(jsonb_agg(ok.path order by ok.o), '[]'::jsonb) from ok, h
   where ok.n = 1 or coalesce(h.listed_on, (h.created_at at time zone 'Pacific/Auckland')::date) >= ((now() at time zone 'Pacific/Auckland')::date - interval '12 months')::date
$function$;
CREATE OR REPLACE FUNCTION public.guard_appraisal_media()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare m jsonb;
begin
  if tg_op in ('UPDATE', 'DELETE') and exists (select 1 from public.appraisal_views v where v.id = old.appraisal_id and v.status = 'sent') then
    raise exception 'This appraisal has been sent, and a sent copy never changes';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  if exists (select 1 from public.appraisal_views v where v.id = new.appraisal_id and v.status = 'sent') then
    raise exception 'This appraisal has been sent, and a sent copy never changes';
  end if;
  if new.comp_id is not null and not exists (select 1 from public.appraisal_comps c where c.id = new.comp_id and c.appraisal_id = new.appraisal_id) then
    raise exception 'That comparable isn''t on this appraisal';
  end if;
  if tg_op = 'UPDATE' then
    if new.appraisal_id is distinct from old.appraisal_id or new.path is distinct from old.path or new.mime_type is distinct from old.mime_type
       or new.size_bytes is distinct from old.size_bytes or new.source is distinct from old.source or new.created_at is distinct from old.created_at then
      raise exception 'Where a photo is kept, and what it is, can''t change';
    end if;
    return new;
  end if;
  if new.path not like 'appraisals/' || new.appraisal_id::text || '/comps/%' or new.path like '%..%' then
    raise exception 'A photo must sit in its own appraisal''s folder';
  end if;
  select o.metadata into m from storage.objects o where o.bucket_id = 'appraisal-media' and o.name = new.path limit 1;
  if not found then raise exception 'The photo isn''t in storage yet. Try again'; end if;
  new.mime_type := m->>'mimetype';
  new.size_bytes := nullif(m->>'size', '')::bigint;
  if new.mime_type is null or new.mime_type not in ('image/jpeg', 'image/png', 'image/webp') then raise exception 'Photos must be JPEG, PNG or WebP'; end if;
  return new;
end $function$;
CREATE OR REPLACE FUNCTION public.guard_media_page_url()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.page_url is distinct from old.page_url then raise exception 'Where a photo is kept, and what it is, can''t change'; end if;
  return new;
end $function$;
revoke all on function public.guard_appraisal_media(), public.appraisal_media_for_sale(), public.for_sale_photos(uuid), public.guard_media_page_url() from public, anon, authenticated;
CREATE TRIGGER appraisal_media_for_sale AFTER INSERT ON public.appraisal_media FOR EACH ROW EXECUTE FUNCTION public.appraisal_media_for_sale();
CREATE TRIGGER appraisal_media_guard BEFORE INSERT OR DELETE OR UPDATE ON public.appraisal_media FOR EACH ROW EXECUTE FUNCTION public.guard_appraisal_media();
CREATE TRIGGER appraisal_media_page_url BEFORE UPDATE ON public.appraisal_media FOR EACH ROW EXECUTE FUNCTION public.guard_media_page_url();

do $c$
declare x text;
begin
  select string_agg(proname || '=' || md5(prosrc), ',' order by proname) into x from pg_proc where pronamespace = 'public'::regnamespace and proname in ('guard_appraisal_media', 'appraisal_media_for_sale', 'for_sale_photos');
  if x is distinct from 'appraisal_media_for_sale=ad46f0e05309b0a4a9bf6823e34b9f7f,for_sale_photos=e6a57dd30b27a5e2fa1fdb41b0b27362,guard_appraisal_media=1c297e9392025659553eb2f5e3f4d280' then raise exception 'stand-in differs from live: %', x; end if;
end $c$;
-- an appraisal already sent, with a photo, as live has
do $s$
declare pid uuid; a uuid; c uuid; p text;
begin
  insert into public.properties (address) values ('RB 1 Standin Street, Rbvale') returning id into pid;
  insert into public.appraisal_views (property_id, title, address, status) values (pid, 'RB already sent', 'RB 1 Standin Street, Rbvale', 'draft') returning id into a;
  insert into public.appraisal_comps (appraisal_id, address, suburb) values (a, 'RB 2 Standin Street', 'Rbvale') returning id into c;
  p := 'appraisals/' || a || '/comps/' || c || '/' || gen_random_uuid() || '.jpg';
  insert into storage.objects (bucket_id, name, metadata) values ('appraisal-media', p, '{"mimetype":"image/jpeg","size":"1000"}');
  insert into public.appraisal_media (appraisal_id, comp_id, path, file_name) values (a, c, p, 'one.jpg');
  perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a;
end $s$;
