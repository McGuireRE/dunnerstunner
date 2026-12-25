-- A local PostgreSQL 16 stand-in for migration 082's rollback test. NEVER run on the live project.
-- On an empty database, each with psql -v ON_ERROR_STOP=1 -f: 1. tests/pg-standin.sql  2. this file  3. tests/photos-practice.sql
-- The tables 082 touches, cut down to the columns it reads (appraisal_media whole), and word for word from live (read with SELECTs only,
-- 24 December 2026): appraisal_media's columns, checks, indexes, policy, grants and triggers, guard_appraisal_media, guard_media_page_url,
-- appraisal_media_for_sale and for_sale_photos; and for section 3 what is named there. The checks stop when a function differs from live.
create table public.appraisal_views (id uuid primary key default gen_random_uuid(), property_id uuid references public.properties(id) on delete cascade, title text not null default '', address text not null default '', prepared_for text not null default '',
  prepared_on date, status text not null default 'draft', setup jsonb not null default '{}', fields jsonb not null default '{}', sections jsonb not null default '[]', created_at timestamptz default now(), updated_at timestamptz default now());
-- live's own wording check, guard and save (033 to 053), word for word
alter table public.appraisal_views add column created_by text not null default coalesce((auth.jwt()->>'email'), ''), add column kind text not null default 'standard', add column private_notes text not null default '';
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
create or replace function public.guard_appraisal_view() returns trigger
language plpgsql security definer set search_path = public as $$
declare prob text;
begin
  if tg_op in ('UPDATE', 'DELETE') and old.status = 'sent' then
    raise exception 'This appraisal has been sent, and a sent copy never changes';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  if new.status = 'sent' and coalesce(current_setting('app.appraisal_send', true), '') <> 'on' then
    raise exception 'An appraisal is marked sent only by sending it';
  end if;
  if tg_op = 'INSERT' or new.title is distinct from old.title or new.sections is distinct from old.sections
     or new.fields is distinct from old.fields or new.setup is distinct from old.setup
     or new.prepared_for is distinct from old.prepared_for or new.address is distinct from old.address then
    prob := public.appraisal_wording_problem(jsonb_build_array(new.title, new.sections, new.fields, new.setup, new.prepared_for, new.address));
    if prob <> '' then raise exception '%', prob; end if;
  end if;
  return new;
end $$;
create or replace function public.agent_appraisal_save(p_id uuid, p_setup jsonb, p_fields jsonb, p_sections jsonb, p_title text,
  p_prepared_for text, p_private_notes text, p_status text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.appraisal_views; prob text; x jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.appraisal_views where id = p_id for update;
  if not found then raise exception 'Appraisal not found'; end if;
  if r.status = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  if p_setup is not null and jsonb_typeof(p_setup) <> 'object' then raise exception 'The set-up must be a set of choices'; end if;
  if p_fields is not null and jsonb_typeof(p_fields) <> 'object' then raise exception 'The figures must be a set of fields'; end if;
  if p_sections is not null and jsonb_typeof(p_sections) <> 'array' then raise exception 'The sections must be a list'; end if;
  if length(coalesce(p_setup::text, '')) + length(coalesce(p_fields::text, '')) + length(coalesce(p_sections::text, '')) + length(coalesce(p_private_notes, '')) > 500000 then
    raise exception 'Too much to save at once';
  end if;
  if p_status is not null and p_status not in ('draft', 'ready', 'presented', 'archived') then raise exception 'That status can''t be set here'; end if;
  prob := public.appraisal_wording_problem(jsonb_build_array(p_sections, p_fields, p_setup, p_title, p_prepared_for));
  if prob <> '' then raise exception '%', prob; end if;
  if p_fields is not null and p_fields ? 'ranges' then
    if jsonb_typeof(p_fields->'ranges') <> 'array' then raise exception 'Each range needs a low and a high figure'; end if;
    for x in select value from jsonb_array_elements(p_fields->'ranges') loop
      if jsonb_typeof(x) <> 'object' or jsonb_typeof(x->'low') is distinct from 'number' or jsonb_typeof(x->'high') is distinct from 'number'
         or (x->>'low')::numeric <= 0 or (x->>'high')::numeric <= 0 then
        raise exception 'Each range needs a low and a high figure';
      end if;
      if (x->>'low')::numeric >= (x->>'high')::numeric then
        raise exception 'The low figure must be below the high figure (%)', coalesce(nullif(x->>'option', ''), x->>'key', 'a range');
      end if;
    end loop;
  end if;
  update public.appraisal_views set
      setup = coalesce(p_setup, setup), fields = coalesce(p_fields, fields), sections = coalesce(p_sections, sections),
      title = coalesce(p_title, title), prepared_for = coalesce(p_prepared_for, prepared_for),
      private_notes = coalesce(p_private_notes, private_notes), status = coalesce(p_status, status),
      prepared_on = coalesce(prepared_on, (now() at time zone 'Pacific/Auckland')::date)
    where id = p_id returning * into r;
  return to_jsonb(r);
end $$;
create trigger appraisal_views_touch before update on public.appraisal_views for each row execute function public.touch_updated();
revoke all on public.appraisal_views from anon, authenticated; grant select, insert, update on public.appraisal_views to authenticated;
revoke all on function public.appraisal_wording_problem(jsonb), public.guard_appraisal_view(), public.agent_appraisal_save(uuid, jsonb, jsonb, jsonb, text, text, text, text) from public, anon, authenticated;
grant execute on function public.agent_appraisal_save(uuid, jsonb, jsonb, jsonb, text, text, text, text) to authenticated;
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
-- Section 3: the property file's store (property_documents whole, its checks, indexes, triggers and events) and the functions 082 replaces or
-- calls, word for word from live (25 December 2026). Left out: profile_from_document, which only acts on a rates notice, title or LIM, never a photo.
create table public.crm_contacts (id uuid primary key default gen_random_uuid(), display_name text not null);
create table public.repo_kinds (kind text primary key, folder text not null, position integer not null, shareable boolean not null, exportable boolean not null);
insert into public.repo_kinds values ('Record of title', 'title', 1, true, true), ('Sale and purchase agreement', 'title', 2, false, true), ('Easement or covenant', 'title', 3, true, true), ('Cross lease or unit title document', 'title', 4, true, true), ('LIM report', 'council', 5, true, true), ('Building consent', 'council', 6, true, true), ('Code compliance certificate', 'council', 7, true, true), ('Resource consent', 'council', 8, true, true), ('Property file from council', 'council', 9, true, true), ('Floor plan', 'plans', 10, true, true), ('Building plans', 'plans', 11, true, true), ('Survey plan', 'plans', 12, true, true), ('Builder''s report', 'reports', 13, true, true), ('Meth test', 'reports', 14, true, true), ('Healthy homes assessment', 'reports', 15, true, true), ('Electrical certificate', 'reports', 16, true, true), ('Gas certificate', 'reports', 17, true, true), ('Engineer''s report', 'reports', 18, true, true), ('Invoice', 'work', 19, true, true), ('Quote', 'work', 20, true, true), ('Producer statement', 'work', 21, true, true), ('Warranty', 'systems', 22, true, true), ('Manual', 'systems', 23, true, true), ('Service record', 'systems', 24, true, true), ('Insurance policy', 'insurance', 25, true, true), ('Insurance renewal', 'insurance', 26, true, true), ('Insurance claim', 'insurance', 27, true, true), ('Photo', 'photos', 28, true, true), ('Tenancy agreement', 'rental', 29, true, true), ('Bond lodgement', 'rental', 30, true, true), ('Property management agreement', 'rental', 31, true, true), ('Rates notice', 'valuation', 32, true, true), ('Registered valuation', 'valuation', 33, true, true), ('Listing ad', 'other', 34, true, true), ('Other', 'other', 35, true, true), ('Agency agreement', 'agency', 36, true, false), ('Variation', 'agency', 37, true, false), ('Notice', 'agency', 38, true, false), ('Vendor Declaration', 'agency', 39, true, false), ('Healthy Homes checklist and statement', 'agency', 40, true, false), ('Marketing proof', 'agency', 41, true, false), ('Appraisal', 'agency', 42, false, false), ('Offer', 'agency', 43, false, false), ('Identity document', 'agency', 44, false, false), ('AML record', 'agency', 45, false, false), ('CRM export', 'agency', 46, false, false), ('REINZ agreement blank', 'agency', 47, false, false), ('Comparables or market report', 'agency', 48, false, false), ('Post or listing screenshot', 'agency', 49, false, false);
alter table public.property_documents alter column property_id drop not null, add column folder text, add column title text, add column issued_on date, add column mime_type text, add column size_bytes bigint, add column sha256 text,
  add column thumb_path text, add column bucket text not null default 'private' check (bucket in ('private', 'property-files')), add column client_key uuid, add column inspection_id uuid references public.property_inspections(id), add column room text,
  add column caption text, add column taken_at timestamptz, add column width integer, add column height integer, add column shared_at timestamptz, add column shared_by text, add column archived_at timestamptz, add column archived_by text,
  add column updated_at timestamptz not null default now(), add column contact_id uuid references public.crm_contacts(id), add constraint property_documents_owner_check check ((property_id is null) <> (contact_id is null)),
  add constraint property_documents_text_check check (coalesce(length(title), 0) <= 200 and coalesce(length(caption), 0) <= 1000 and coalesce(length(room), 0) <= 60);
create index property_documents_property_id_idx on public.property_documents (property_id);
create unique index property_documents_client_key on public.property_documents (client_key) where client_key is not null;
create table public.property_document_events (id bigint generated always as identity primary key, property_id uuid references public.properties(id), document_id uuid references public.property_documents(id), at timestamptz not null default now(), actor text not null,
  kind text not null check (kind in ('added', 'changed', 'shared', 'unshared', 'archived', 'restored', 'exported')), detail jsonb not null default '{}', contact_id uuid references public.crm_contacts(id));
alter table public.property_document_events enable row level security;
create policy pde_agent_read on public.property_document_events for select using (public.is_agent());
revoke all on public.property_document_events from anon, authenticated; grant select on public.property_document_events to anon, authenticated;
create trigger property_document_events_immutable before delete or update on public.property_document_events for each row execute function public.no_change();
create or replace function public.repo_person_kinds() returns text[] language sql immutable set search_path = public as $$
  select array['Photo', 'Post or listing screenshot', 'Other'];
$$;
create or replace function public.repo_party(pid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and exists (select 1 from public.properties p where p.id = pid and (
    exists (select 1 from public.property_people pp where pp.property_id = pid and pp.role = 'owner'
            and (pp.user_id = auth.uid() or (pp.email <> '' and lower(pp.email) = lower(coalesce(auth.jwt()->>'email', '')))))
    or exists (select 1 from public.agreements a join public.agreement_people ap on ap.agreement_id = a.id
            where a.property_id = pid and a.status not in ('ended', 'cancelled') and a.created_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
              and ap.user_id = auth.uid())));
$$;
create or replace function public.repo_shareable(p_kind text, p_source text) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(p_source, '') <> 'generated' and exists (select 1 from public.repo_kinds k where k.kind = p_kind and k.shareable);
$$;
-- 097 (the check for doubles) goes before 082: its home_joined_to and its two functions on property_documents, word for word, and the columns of
-- record_shelf the first one reads
create table public.record_shelf (id uuid primary key default gen_random_uuid(), kind text not null, record_id uuid not null, state text not null, kept jsonb not null default '{}');
alter table public.record_shelf enable row level security;
create or replace function public.home_joined_to(p_id uuid) returns uuid language plpgsql volatile security definer set search_path = public as $$
begin
  if not public.is_agent() then return null; end if;   -- only Tim files things on a file that could be joined; the system files signed papers, and those stop a join
  perform 1 from public.properties where id = p_id for key share;   -- a join of this file finishes first, and is then seen (the same lock the row itself is about to take)
  return (select (s.kept->>'joined_to')::uuid from public.record_shelf s where s.kind = 'property' and s.record_id = p_id and s.state = 'removed' and s.kept ? 'joined_to');
end $$;
revoke all on function public.home_joined_to(uuid) from public, anon; grant execute on function public.home_joined_to(uuid) to authenticated, service_role;
create or replace function public.guard_property_document() returns trigger language plpgsql set search_path = public as $$
declare who text := coalesce(auth.jwt()->>'email', 'system');
begin
  if tg_op = 'DELETE' and old.contact_id is not null then raise exception 'A person''s photos and documents are kept. Remove one with Remove, which archives it'; end if;   -- 063
  if tg_op = 'DELETE' then
    raise exception 'Items on a property file are kept. Remove one with Remove, which archives it';
  end if;
  if tg_op = 'INSERT' and new.property_id is not null and public.home_joined_to(new.property_id) is not null then   -- 097: a photo still on its way to a file that was joined
    raise exception 'This property file was joined to %. Add it there', coalesce((select nullif(btrim(p.address), '') from public.properties p where p.id = public.home_joined_to(new.property_id)), 'another one');   -- 097
  end if;   -- 097
  new.folder := (select k.folder from public.repo_kinds k where k.kind = new.kind);
  if (new.property_id is null) = (new.contact_id is null) then raise exception 'A file sits on one property or with one person'; end if;   -- 063
  if new.contact_id is not null then   -- 063: a person's file (a buyer's photos, screenshots and documents)
    if new.bucket <> 'property-files' or new.source <> 'uploaded' then raise exception 'A person''s file is one added from their page or their goal'; end if;   -- 063
    if new.kind is null or not (new.kind = any (public.repo_person_kinds())) then raise exception 'A person''s file is a photo, a screenshot or a document'; end if;   -- 063
    if new.shared_at is not null then raise exception 'A person''s file is never shared'; end if;   -- 063
    if new.inspection_id is not null then raise exception 'A person''s file is not part of an inspection'; end if;   -- 063
    if new.read_result is not null then raise exception 'A person''s file is kept, not read'; end if;   -- 063
    if tg_op = 'INSERT' and (new.path !~ ('^people/' || new.contact_id::text || '/(photos|docs)/[A-Za-z0-9._-]+$') or new.path ~ '/\.\.?$') then raise exception 'A file must sit in its own person''s folder'; end if;   -- 063
    if new.thumb_path is not null and (new.thumb_path !~ ('^people/' || split_part(new.path, '/', 2) || '/(photos|docs)/[A-Za-z0-9._-]+$') or new.thumb_path ~ '/\.\.?$') then raise exception 'A preview must sit beside its file'; end if;   -- 063
  else   -- 063
  if tg_op = 'INSERT' and new.bucket = 'property-files' and new.path not like 'properties/' || new.property_id::text || '/%' then   -- 097: as it is filed; the path itself never changes (below), and a joined file's stays in the folder it was filed in
    raise exception 'A file must sit in its own property''s folder';
  end if;
  if new.thumb_path is not null and new.thumb_path not like 'properties/' || (case when tg_op = 'UPDATE' and old.bucket = 'property-files' and old.path like 'properties/%/%' then split_part(old.path, '/', 2) else new.property_id::text end) || '/%' then   -- 097: beside its file
    raise exception 'A preview must sit in its own property''s folder';
  end if;
  end if;   -- 063
  if tg_op = 'INSERT' then
    if new.shared_at is not null or new.archived_at is not null then raise exception 'Share or remove an item after it is filed'; end if;
    new.shared_by := null; new.archived_by := null; new.updated_at := now();
    return new;
  end if;
  -- a signed document the system filed is kept exactly as it is
  if old.source = 'generated' and (to_jsonb(new) - 'updated_at' - 'folder') is distinct from (to_jsonb(old) - 'updated_at' - 'folder') then
    raise exception 'A signed document is kept exactly as it was filed';
  end if;
  if new.id <> old.id or new.path <> old.path or new.bucket <> old.bucket or new.source <> old.source
     or (new.property_id is distinct from old.property_id   -- 063 (a file never moves between a property and a person either)
         and not (old.property_id is not null and new.property_id is not null and coalesce(current_setting('app.home_join', true), '') = 'on'))   -- 097: only a join of two files for one home moves it; a signed one never (above)
     or (new.contact_id is distinct from old.contact_id and not (old.contact_id is not null and new.contact_id is not null and coalesce(current_setting('app.person_join', true), '') = 'on'))   -- 063: only "Same person" moves a person's files
     or new.created_at <> old.created_at or new.created_by is distinct from old.created_by
     or new.client_key is distinct from old.client_key or new.inspection_id is distinct from old.inspection_id
     or (old.thumb_path is not null and new.thumb_path is distinct from old.thumb_path)
     or (old.sha256 is not null and new.sha256 is distinct from old.sha256)
     or (old.size_bytes is not null and new.size_bytes is distinct from old.size_bytes)
     or (old.mime_type is not null and new.mime_type is distinct from old.mime_type)
     or (old.taken_at is not null and new.taken_at is distinct from old.taken_at) then
    raise exception 'Where a file is kept, what it is and its fingerprint can''t change';
  end if;
  if new.bucket = 'property-files' and not exists (select 1 from public.repo_kinds k where k.kind = new.kind) then
    raise exception 'Choose a kind from the list';
  end if;
  -- removing unshares it; restoring does not share it again
  if new.archived_at is not null and old.archived_at is null then new.shared_at := null; new.shared_by := null; new.archived_by := who; end if;
  if new.archived_at is null then new.archived_by := null; end if;
  if new.shared_at is not null then
    if new.archived_at is not null then raise exception 'A removed item can''t be shared'; end if;
    if new.bucket <> 'property-files' then raise exception 'Only a file added under Photos and documents can be shared'; end if;
    if not public.repo_shareable(new.kind, new.source) then raise exception 'This kind of item is never shared with the vendors'; end if;
    if old.shared_at is null then new.shared_by := who; else new.shared_at := old.shared_at; new.shared_by := old.shared_by; end if;
  else new.shared_by := null; end if;
  new.updated_at := now();
  return new;
end $$;
create or replace function public.log_property_document() returns trigger language plpgsql security definer set search_path = public as $$
declare who text := coalesce(auth.jwt()->>'email', 'system'); ch jsonb := '{}'::jsonb; k text;
begin
  if tg_op = 'INSERT' then
    insert into public.property_document_events (property_id, contact_id, document_id, actor, kind, detail)   -- 063
    values (new.property_id, new.contact_id, new.id, who, 'added', jsonb_strip_nulls(jsonb_build_object('kind', new.kind, 'name', new.name, 'source', new.source, 'sha256', new.sha256, 'size_bytes', new.size_bytes, 'inspection_id', new.inspection_id)));   -- 063
    return new;
  end if;
  foreach k in array array['kind','title','issued_on','room','caption'] loop
    if (to_jsonb(new)->k) is distinct from (to_jsonb(old)->k) then ch := ch || jsonb_build_object(k, jsonb_build_object('from', to_jsonb(old)->k, 'to', to_jsonb(new)->k)); end if;
  end loop;
  if new.contact_id is distinct from old.contact_id then ch := ch || jsonb_build_object('person', jsonb_build_object('from', old.contact_id, 'to', new.contact_id)); end if;   -- 063: "Same person" moved it
  if new.property_id is distinct from old.property_id then ch := ch || jsonb_build_object('home', jsonb_build_object('from', old.property_id, 'to', new.property_id)); end if;   -- 097: a join moved it
  if ch <> '{}'::jsonb then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind, detail) values (new.property_id, new.contact_id, new.id, who, 'changed', ch); end if;   -- 063
  if old.archived_at is null and new.archived_at is not null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind, detail) values (new.property_id, new.contact_id, new.id, who, 'archived', jsonb_build_object('was_shared', old.shared_at is not null)); end if;   -- 063
  if old.archived_at is not null and new.archived_at is null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind) values (new.property_id, new.contact_id, new.id, who, 'restored'); end if;   -- 063
  if old.shared_at is null and new.shared_at is not null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind) values (new.property_id, new.contact_id, new.id, who, 'shared'); end if;   -- 063
  if old.shared_at is not null and new.shared_at is null and new.archived_at is null then insert into public.property_document_events (property_id, contact_id, document_id, actor, kind) values (new.property_id, new.contact_id, new.id, who, 'unshared'); end if;   -- 063
  return new;
end $$;
create or replace function public.guard_report_document() returns trigger language plpgsql set search_path = public as $$
begin
  if old.kind = 'Comparables or market report' and (new.kind is distinct from old.kind or new.shared_at is not null) then
    raise exception 'A comparables or market report stays one, and is never shared';
  end if;
  if new.kind = 'Comparables or market report' and old.kind is distinct from new.kind then
    raise exception 'Add a comparables or market report from an appraisal''s Comparables screen';
  end if;
  return new;
end $$;
create or replace function public.guard_blank_document() returns trigger language plpgsql set search_path = public as $$
begin
  if old.kind = 'REINZ agreement blank' and (new.kind is distinct from old.kind or new.shared_at is not null) then raise exception 'An agreement blank stays an agreement blank, and is never shared'; end if;
  if new.kind = 'REINZ agreement blank' and old.kind is distinct from new.kind then raise exception 'Load an agreement blank from the property''s Offers tile'; end if;
  return new;
end $$;
create or replace function public.agent_repo_set(p_id uuid, p_patch jsonb) returns void language plpgsql security definer set search_path = public as $$
declare d record;
begin
  if not public.is_agent() then raise exception 'Only Tim can change a property file'; end if;
  select * into d from public.property_documents where id = p_id;
  if d.id is null then raise exception 'Not found'; end if;
  if p_patch ? 'kind' and not exists (select 1 from public.repo_kinds where kind = p_patch->>'kind') then raise exception 'Choose a kind from the list'; end if;
  if p_patch ? 'issued_on' and coalesce(p_patch->>'issued_on', '') <> '' and (p_patch->>'issued_on') !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Check the date'; end if;
  update public.property_documents set
    kind = case when p_patch ? 'kind' then p_patch->>'kind' else kind end,
    title = case when p_patch ? 'title' then left(nullif(trim(coalesce(p_patch->>'title', '')), ''), 200) else title end,
    issued_on = case when p_patch ? 'issued_on' then nullif(p_patch->>'issued_on', '')::date else issued_on end,
    room = case when p_patch ? 'room' then left(nullif(trim(coalesce(p_patch->>'room', '')), ''), 60) else room end,
    caption = case when p_patch ? 'caption' then left(nullif(trim(coalesce(p_patch->>'caption', '')), ''), 1000) else caption end
  where id = p_id;
end $$;
create or replace function public.agent_repo_share(p_id uuid, p_on boolean) returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Only Tim can share from a property file'; end if;
  if not exists (select 1 from public.property_documents where id = p_id) then raise exception 'Not found'; end if;
  if p_on and exists (select 1 from public.property_documents where id = p_id and bucket <> 'property-files') then raise exception 'Only a file added under Photos and documents can be shared'; end if;
  update public.property_documents set shared_at = case when p_on then coalesce(shared_at, now()) else null end where id = p_id;
end $$;
create or replace function public.agent_repo_archive(p_id uuid, p_on boolean) returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Only Tim can remove from a property file'; end if;
  if not exists (select 1 from public.property_documents where id = p_id) then raise exception 'Not found'; end if;
  update public.property_documents set archived_at = case when p_on then coalesce(archived_at, now()) else null end where id = p_id;
end $$;
create or replace function public.vendor_repo_list(p_property uuid) returns table (id uuid, kind text, folder text, title text, name text, issued_on date,
  mime_type text, size_bytes bigint, path text, thumb_path text, room text, caption text, taken_at timestamptz, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select d.id, d.kind, d.folder, d.title, d.name, d.issued_on, d.mime_type, d.size_bytes, d.path, d.thumb_path, d.room, d.caption, d.taken_at, d.created_at
  from public.property_documents d join public.properties p on p.id = d.property_id
  where d.property_id = p_property and public.repo_party(p_property) and d.bucket = 'property-files'
    and d.shared_at is not null and d.shared_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
    and d.archived_at is null and public.repo_shareable(d.kind, d.source)
  order by d.folder, d.created_at desc;
$$;
revoke all on function public.guard_property_document(), public.log_property_document(), public.guard_report_document(), public.guard_blank_document() from public, anon, authenticated;
revoke all on function public.repo_party(uuid), public.repo_shareable(text, text), public.repo_person_kinds(), public.agent_repo_set(uuid, jsonb), public.agent_repo_share(uuid, boolean), public.agent_repo_archive(uuid, boolean), public.vendor_repo_list(uuid) from public, anon;
grant execute on function public.repo_party(uuid), public.repo_shareable(text, text), public.repo_person_kinds(), public.agent_repo_set(uuid, jsonb), public.agent_repo_share(uuid, boolean), public.agent_repo_archive(uuid, boolean), public.vendor_repo_list(uuid) to authenticated;
create trigger guard_blank_document before update on public.property_documents for each row execute function public.guard_blank_document();
create trigger guard_property_document before insert or delete or update on public.property_documents for each row execute function public.guard_property_document();
create trigger guard_report_document before update on public.property_documents for each row execute function public.guard_report_document();
create trigger log_property_document after insert or update on public.property_documents for each row execute function public.log_property_document();
do $c$
declare x text;
begin
  select string_agg(proname || '=' || md5(prosrc), ',' order by proname) into x from pg_proc where pronamespace = 'public'::regnamespace and proname in ('agent_appraisal_save', 'agent_repo_archive', 'agent_repo_set', 'agent_repo_share', 'appraisal_wording_problem', 'guard_appraisal_view', 'guard_blank_document', 'guard_property_document', 'guard_report_document', 'log_property_document', 'repo_party', 'repo_person_kinds', 'repo_shareable', 'vendor_repo_list');
  if x is distinct from 'agent_appraisal_save=bbaa0522878b3d8d56f7ad24ff8a08dc,agent_repo_archive=77c4b68f4aaf7c8164b256fe7793be19,agent_repo_set=9134f8a1d0edd01f8fd3c23012c1c7c7,agent_repo_share=c3ea1110daaa7e356eb11c19cce4afa8,appraisal_wording_problem=24beaa952f939d11980fde218a436ff6,guard_appraisal_view=9849d0871a22a76367f8133915dfbba0,guard_blank_document=3055e87f77c0002f79bbd5f332bcc1b6,guard_property_document=452e050ac25cb7941a10eae164cf1562,guard_report_document=7eea55ce1fe384bd87cc4fef684553a8,log_property_document=d6cf3a318c314fb74b9daae4f1382e6b,repo_party=00dfa6f2d3f8719b9c0e2a88629bcb7c,repo_person_kinds=f15f21f27dac75cbb1fdab6373d6b4b7,repo_shareable=999173f4aba51ec4516c778c3d9fef5a,vendor_repo_list=f73da76afe3d7781ca14953581c7d65b' then raise exception 'stand-in differs from live (section 3): %', x; end if;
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

-- 095 (data care) goes before 082 too: a Sales library photo once on a comparable, word for word
create unique index appraisal_media_library_once on public.appraisal_media (comp_id, file_name)
  where comp_id is not null and file_name ~ '^reinz_[0-9]+_[0-9a-f]+\.jpg$';
