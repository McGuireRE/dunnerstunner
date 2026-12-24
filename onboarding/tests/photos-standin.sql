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

-- ── section 4: the site-wide settings row, its functions, and the policies on the two buckets it uses, word for word from live (24 December 2026) ──
create function storage.foldername(name text) returns text[] language sql immutable as $$ select (string_to_array(name, '/'))[1:array_length(string_to_array(name, '/'), 1) - 1] $$;
grant usage on schema storage to anon, authenticated; grant execute on function storage.foldername(text) to anon, authenticated; grant select, insert, update, delete on storage.objects to anon, authenticated;
alter table storage.objects enable row level security;
create table public.site_profile (id boolean primary key default true check (id), name text not null default '' check (length(name) <= 80), licence text not null default '' check (length(licence) <= 160), phone text not null default '' check (length(phone) <= 30),
  email text not null default '' check (length(email) <= 254), photo_path text check (photo_path is null or (photo_path ~ '^profile/[A-Za-z0-9._-]{1,80}$')), about jsonb not null default '{}'::jsonb check (jsonb_typeof(about) = 'object' and length(about::text) <= 20000),
  channels jsonb not null default '[]'::jsonb check (jsonb_typeof(channels) = 'array' and jsonb_array_length(channels) <= 12), updated_by text, updated_at timestamptz not null default now());
insert into public.site_profile (id, name, phone, channels) values (true, 'RB Agent', '000 000 0000', '[{"key":"call","on":true},{"key":"form","on":true}]');
alter table public.site_profile enable row level security;
create policy site_profile_agent_read on public.site_profile for select to authenticated using (public.is_agent());
revoke all on public.site_profile from anon; revoke insert, update, delete, truncate, trigger, references on public.site_profile from authenticated;
create table public.header_clips (id uuid primary key default gen_random_uuid(), path text not null, still_path text);   -- only what the policy below reads
CREATE OR REPLACE FUNCTION public.site_channel_value_ok(p_key text, p_value text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_key
    when 'whatsapp' then p_value ~ '^\+?[0-9 ]{8,20}$'
    when 'signal' then p_value ~ '^\+?[0-9 ]{8,20}$'
    when 'messenger' then p_value ~ '^[A-Za-z0-9.]{3,50}$'
    when 'telegram' then p_value ~ '^[A-Za-z][A-Za-z0-9_]{4,31}$'
    when 'discord' then p_value ~ '^[A-Za-z0-9-]{2,32}$'
    else coalesce(p_value, '') = '' end
$function$;
CREATE OR REPLACE FUNCTION public.agent_site_profile_save(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare ch jsonb; seen text[] := '{}'; k text; v text; pic text := nullif(p->>'photo_path', ''); tab text; out_about jsonb := '{}'::jsonb; t jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if coalesce(p->>'email', '') <> '' and (p->>'email') !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'That email address does not look right'; end if;
  if coalesce(p->>'phone', '') <> '' and (p->>'phone') !~ '^\+?[0-9 ()-]{6,30}$' then raise exception 'That phone number does not look right'; end if;
  if jsonb_typeof(coalesce(p->'channels', '[]'::jsonb)) <> 'array' then raise exception 'Not a list of ways to reach you'; end if;
  for ch in select value from jsonb_array_elements(coalesce(p->'channels', '[]'::jsonb)) loop
    k := ch->>'key'; v := btrim(coalesce(ch->>'value', ''));
    if k is null or k not in ('call', 'text', 'email', 'form', 'whatsapp', 'messenger', 'discord', 'telegram', 'signal') then raise exception 'Not a way to reach you: %', coalesce(k, ''); end if;
    if k = any (seen) then raise exception 'Each way to reach you once'; end if;
    seen := seen || k;
    if k in ('whatsapp', 'messenger', 'discord', 'telegram', 'signal') and v <> '' and not public.site_channel_value_ok(k, v) then raise exception 'That % detail does not look right', k; end if;
  end loop;
  foreach tab in array array['tim', 'agency'] loop
    t := coalesce(p->'about'->tab, '{}'::jsonb);
    if jsonb_typeof(t) <> 'object' then raise exception 'Not an About section'; end if;
    if coalesce(t->>'image_path', '') <> '' and (t->>'image_path') !~ '^about/[A-Za-z0-9._-]{1,80}$' then raise exception 'That About image is not in its folder'; end if;
    out_about := out_about || jsonb_build_object(tab, jsonb_build_object('heading', left(btrim(coalesce(t->>'heading', '')), 120), 'body', left(btrim(coalesce(t->>'body', '')), 6000), 'image_path', nullif(t->>'image_path', '')));
  end loop;
  update public.site_profile set name = left(btrim(coalesce(p->>'name', '')), 80), licence = left(btrim(coalesce(p->>'licence', '')), 160), phone = left(btrim(coalesce(p->>'phone', '')), 30),
    email = left(btrim(coalesce(p->>'email', '')), 254), photo_path = pic, about = out_about,
    channels = (select coalesce(jsonb_agg(jsonb_build_object('key', e->>'key', 'on', coalesce((e->>'on')::boolean, false), 'value', btrim(coalesce(e->>'value', ''))) order by o), '[]'::jsonb)
                from jsonb_array_elements(coalesce(p->'channels', '[]'::jsonb)) with ordinality as x(e, o)),
    updated_by = coalesce(auth.jwt()->>'email', 'agent'), updated_at = now()
  where id;
  return (select to_jsonb(s) - 'updated_by' from public.site_profile s where id);
end $function$;
CREATE OR REPLACE FUNCTION public.site_profile_public()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$;
revoke all on function public.site_channel_value_ok(text, text), public.agent_site_profile_save(jsonb), public.site_profile_public() from public, anon, authenticated;
grant execute on function public.agent_site_profile_save(jsonb) to authenticated; grant execute on function public.site_profile_public() to anon, authenticated;
create policy site_public_agent_add on storage.objects for insert to authenticated with check ((bucket_id = 'site-public'::text) and is_agent() and ((storage.foldername(name))[1] = any (array['profile'::text, 'about'::text])));
create policy site_public_agent_update on storage.objects for update to authenticated using ((bucket_id = 'site-public'::text) and is_agent()) with check ((bucket_id = 'site-public'::text) and is_agent() and ((storage.foldername(name))[1] = any (array['profile'::text, 'about'::text])));
create policy site_public_agent_remove on storage.objects for delete to authenticated using ((bucket_id = 'site-public'::text) and is_agent());
create policy site_public_agent_read on storage.objects for select to authenticated using ((bucket_id = 'site-public'::text) and is_agent() and ((storage.foldername(name))[1] = any (array['profile'::text, 'about'::text])));
create policy header_library_agent_read on storage.objects for select to authenticated using ((bucket_id = 'header-library'::text) and is_agent());
create policy header_library_agent_add on storage.objects for insert to authenticated with check ((bucket_id = 'header-library'::text) and is_agent() and ((storage.foldername(name))[1] = any (array['clips'::text, 'stills'::text])) and (array_length(storage.foldername(name), 1) = 1));
create policy header_library_agent_remove on storage.objects for delete to authenticated using ((bucket_id = 'header-library'::text) and is_agent() and (not (exists (select 1 from header_clips c where ((c.path = objects.name) or (c.still_path = objects.name))))));
do $c$
declare x text;
begin
  select string_agg(proname || '=' || md5(prosrc), ',' order by proname) into x from pg_proc where pronamespace = 'public'::regnamespace and proname in ('agent_site_profile_save', 'site_channel_value_ok', 'site_profile_public');
  if x is distinct from 'agent_site_profile_save=541564306a7fadb0bf24b09f11c9ade7,site_channel_value_ok=888425be3e148059a9e6ade3fe77ab02,site_profile_public=f9fc89b473d1b9cfc92ae62f73109e1e' then raise exception 'stand-in differs from live: %', x; end if;
end $c$;
