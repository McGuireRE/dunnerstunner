-- Rollback test for migration 041 (the header library). Run with onboarding/tests/header-library-rollback.js, which puts the whole
-- migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept. The
-- output is the exception message: lower case reads as expected; a line in CAPITALS means something was wrong. Needs 033 to 040 and
-- their stand-ins (tests/appraisal-send-standin.sql says how the stand-in is built; then 037, 039 and 040). Self-contained: it makes
-- every row it needs (invented data only, every name and address marked RB; the "clips" are a few invented bytes' worth of storage
-- rows, never a library file). The agent is the first row of public.agents, as in 032's to 040's tests.
do $t$
declare out text := ''; x text; x2 text; j jsonb; ss jsonb; r record; n int; pid uuid; aid uuid; aid2 uuid; aid3 uuid; ca uuid; cb uuid; cc uuid; sid uuid;
  build_before text; clean_before text; others_before text; acl_before text; views_before text; pols_before text; buckets_before text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  vendor text := json_build_object('email', 'rb-owner@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text;
  body text := E'Hello Robin,\n\n[the appraisal link]\n\nTim';
begin
  insert into public.properties (address) values ('RB 9 Header Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB header', 'RB 9 Header Street, Rbvale', 'Robin', 'draft', '{"v":1,"header":"claude"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB own', 'RB 9 Header Street, Rbvale', 'Robin', 'draft', '{"v":1,"header":"own"}', '{}', '[]') returning id into aid2;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB hand', 'RB 9 Header Street, Rbvale', 'Robin', 'draft', '{}', '{}', '[]') returning id into aid3;
  select pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure) into build_before;
  select pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure) into clean_before;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_snapshot_build', 'appraisal_section_clean');
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text, ' ' order by p.proname) into acl_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('appraisal_snapshot_build', 'appraisal_section_clean');
  select string_agg(to_jsonb(v)::text, '|' order by id) into views_before from public.appraisal_views v;
  select string_agg(policyname || cmd || coalesce(qual, '') || coalesce(with_check, ''), '|' order by policyname) into pols_before from pg_policies where schemaname = 'storage' and tablename = 'objects';
  select string_agg(to_jsonb(b)::text, '|' order by id) into buckets_before from storage.buckets b;

  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('header-library', 'header-library', false, 52428800, array['video/mp4', 'image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;
create policy header_library_agent_read on storage.objects for select to authenticated using (bucket_id = 'header-library' and public.is_agent());
create policy header_library_agent_add on storage.objects for insert to authenticated with check (bucket_id = 'header-library' and public.is_agent()
  and (storage.foldername(name))[1] = any (array['clips', 'stills']) and array_length(storage.foldername(name), 1) = 1);

create table public.header_clips (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 1 and 120),
  asset_ref text check (asset_ref ~ '^[0-9]{1,20}$'),
  credit text not null default 'DunedinNZ' check (length(btrim(credit)) between 1 and 120),
  bucket text not null default 'header-library' check (bucket = 'header-library'),
  path text not null unique check (path ~ '^clips/[A-Za-z0-9._-]{1,200}$'),
  still_path text unique check (still_path ~ '^stills/[A-Za-z0-9._-]{1,200}$'),
  file_name text not null default '' check (length(file_name) <= 200),
  mime_type text,
  size_bytes bigint,
  still_mime text,
  sort_order integer not null default 0,
  is_default boolean not null default false,
  archived_at timestamptz,
  created_by text not null default coalesce(auth.jwt()->>'email', ''),
  created_at timestamptz not null default now(),
  check (not (is_default and archived_at is not null))
);
create unique index header_clips_one_default on public.header_clips ((true)) where is_default;
alter table public.header_clips enable row level security;
create policy header_clips_agent on public.header_clips for all to authenticated using (public.is_agent()) with check (public.is_agent());
revoke all on public.header_clips from anon;
revoke truncate, trigger, references on public.header_clips from authenticated;
create policy header_library_agent_remove on storage.objects for delete to authenticated using (bucket_id = 'header-library' and public.is_agent()
  and not exists (select 1 from public.header_clips c where c.path = objects.name or c.still_path = objects.name));

create function public.guard_header_clip() returns trigger
language plpgsql security definer set search_path = public as $$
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
  new.is_default := new.archived_at is null and not exists (select 1 from public.header_clips c where c.is_default);
  return new;
end $$;
revoke all on function public.guard_header_clip() from public, anon, authenticated;
create trigger guard_header_clip before insert or update or delete on public.header_clips for each row execute function public.guard_header_clip();

create function public.agent_header_clip_default(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.header_clips where id = p_id) then raise exception 'That clip isn''t in your library'; end if;
  if exists (select 1 from public.header_clips where id = p_id and archived_at is not null) then raise exception 'An archived clip can''t be the default. Bring it back first'; end if;
  update public.header_clips set is_default = false where is_default and id <> p_id;
  update public.header_clips set is_default = true where id = p_id;
  return (select jsonb_build_object('id', id, 'is_default', is_default) from public.header_clips where id = p_id);
end $$;
revoke all on function public.agent_header_clip_default(uuid) from public, anon;
grant execute on function public.agent_header_clip_default(uuid) to authenticated;

create function public.agent_header_clip_archive(p_id uuid, p_archived boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.header_clips;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_archived is null then raise exception 'Say whether to archive it'; end if;
  select * into c from public.header_clips where id = p_id;
  if not found then raise exception 'That clip isn''t in your library'; end if;
  if p_archived and c.is_default then raise exception 'This is your default header. Choose another default first'; end if;
  update public.header_clips set archived_at = case when p_archived then coalesce(archived_at, now()) end where id = p_id returning * into c;
  if not p_archived and not exists (select 1 from public.header_clips where is_default) then update public.header_clips set is_default = true where id = p_id returning * into c; end if;
  return jsonb_build_object('id', c.id, 'archived_at', c.archived_at, 'is_default', c.is_default);
end $$;
revoke all on function public.agent_header_clip_archive(uuid, boolean) from public, anon;
grant execute on function public.agent_header_clip_archive(uuid, boolean) to authenticated;

create function public.ap_clip_copy(p_aid uuid, p_clip uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object('path', v.n,
      'still_path', (select s.n from (select 'appraisals/' || p_aid || '/header/library-' || p_clip || '.jpg' as n) s
                      where exists (select 1 from storage.objects o where o.bucket_id = 'appraisal-media' and o.name = s.n))))
    from (select 'appraisals/' || p_aid || '/header/library-' || p_clip || '.mp4' as n) v
   where exists (select 1 from public.header_clips c where c.id = p_clip)
     and exists (select 1 from storage.objects o where o.bucket_id = 'appraisal-video' and o.name = v.n)
$$;
revoke all on function public.ap_clip_copy(uuid, uuid) from public, anon, authenticated;


create or replace function public.appraisal_section_clean(s jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare t text; o jsonb; x jsonb;
begin
  if jsonb_typeof(s) is distinct from 'object' then return null; end if;
  t := s->>'type';
  o := case
    when t in ('heading', 'note', 'byline') then jsonb_build_object('text', public.ap_s(s->'text'))
    when t = 'para' then jsonb_build_object('text', public.ap_s(s->'text'), 'cls', public.ap_s(s->'cls'))
    when t = 'list' then jsonb_build_object('items', public.ap_lines(s->'items'), 'ordered', public.ap_b(s->'ordered'))
    when t in ('table', 'methods') then jsonb_build_object('head', public.ap_lines_opt(s->'head'), 'rows', public.ap_rows(s->'rows'))
    when t = 'ranges' then jsonb_build_object('head', public.ap_lines_opt(s->'head'))
    when t = 'method' then '{}'::jsonb
    when t = 'opinion' then jsonb_build_object('head', public.ap_lines_opt(s->'head'), 'table', public.ap_b(s->'table'), 'wording', public.ap_s(s->'wording'))
    -- the personal video (038's look): YouTube or Vimeo only, the id (and Vimeo's hash) in the forms the page builds links from
    when t = 'pvideo' then case
        when s->>'provider' = 'youtube' and coalesce(s->>'id', '') ~ '^[A-Za-z0-9_-]{11}$' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'provider', 'youtube', 'id', s->>'id')
        when s->>'provider' = 'vimeo' and coalesce(s->>'id', '') ~ '^[0-9]{6,12}$' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'provider', 'vimeo', 'id', s->>'id',
          'hash', case when coalesce(s->>'hash', '') ~ '^[0-9a-f]{6,20}$' then s->>'hash' end) end
    when t in ('wave', 'campaign') then jsonb_build_object('title', public.ap_s(s->'title'), 'subtitle', public.ap_s(s->'subtitle'), 'marker', public.ap_n(s->'marker'),
        'markerLabel', public.ap_s(s->'markerLabel'), 'trickle', public.ap_s(s->'trickle'), 'tail', public.ap_s(s->'tail'), 'caption', public.ap_s(s->'caption'),
        'bars', (select coalesce(jsonb_agg(jsonb_build_object('label', public.ap_s(b->'label'), 'pct', public.ap_n(b->'pct')) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'bars') = 'array' then s->'bars' else '[]'::jsonb end) with ordinality as e(b, i) where jsonb_typeof(b) = 'object'))
    when t = 'methodcards' then jsonb_build_object('rec', public.ap_s(s->'rec'),
        'items', (select coalesce(jsonb_agg(jsonb_build_object('key', public.ap_s(m->'key'), 'name', public.ap_s(m->'name'), 'how', public.ap_s(m->'how'), 'suits', public.ap_s(m->'suits'), 'know', public.ap_s(m->'know')) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'items') = 'array' then s->'items' else '[]'::jsonb end) with ordinality as e(m, i) where jsonb_typeof(m) = 'object'))
    when t = 'plans' then jsonb_build_object('included', public.ap_s(s->'included'),
        'items', (select coalesce(jsonb_agg(jsonb_build_object('key', public.ap_s(p->'key'), 'name', public.ap_s(p->'name'), 'price', public.ap_n(p->'price'), 'tagline', public.ap_s(p->'tagline'),
                    'items', public.ap_lines(p->'items'), 'rec', public.ap_b(p->'rec')) order by i), '[]'::jsonb)
                   from jsonb_array_elements(case when jsonb_typeof(s->'items') = 'array' then s->'items' else '[]'::jsonb end) with ordinality as e(p, i) where jsonb_typeof(p) = 'object'))
    when t = 'panel' then jsonb_build_object('title', public.ap_s(s->'title'), 'items', public.ap_lines(s->'items'))
    when t = 'header' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'src', public.ap_s(s->'src'), 'asset', public.ap_s(s->'asset'), 'clip', public.ap_s(s->'clip'),
        'url', case when s->>'url' ~ '^https://[^[:space:]"''<>]+$' then s->'url' end, 'kind', public.ap_s(s->'kind'), 'credit', public.ap_s(s->'credit'),
        'focus', case when jsonb_typeof(s->'focus') = 'object' then jsonb_build_object('x', public.ap_n(s->'focus'->'x'), 'y', public.ap_n(s->'focus'->'y')) end,
        'zoom', public.ap_n(s->'zoom'), 'bright', public.ap_n(s->'bright'), 'speed', public.ap_n(s->'speed'))
    when t = 'intro' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'asset', public.ap_s(s->'asset'))
    when t = 'heard' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'items', public.ap_lines(s->'items'))
    when t = 'home' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'label', public.ap_s(s->'label'), 'photos', public.ap_lines(s->'photos'),
        'details', (select coalesce(jsonb_agg(jsonb_build_array(d->0, d->1) order by i), '[]'::jsonb)
                      from jsonb_array_elements(case when jsonb_typeof(s->'details') = 'array' then s->'details' else '[]'::jsonb end) with ordinality as e(d, i)
                     where jsonb_typeof(d) = 'array' and jsonb_typeof(d->0) = 'string' and jsonb_typeof(d->1) = 'string'),
        'ad', case when jsonb_typeof(s->'ad') = 'object' and coalesce(s->'ad'->'ticked', 'true'::jsonb) = 'true'::jsonb
                   then jsonb_build_object('title', public.ap_s(s->'ad'->'title'), 'paras', public.ap_lines(s->'ad'->'paras')) end)
    when t = 'buyers' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'text', public.ap_s(s->'text'), 'tags', public.ap_lines(s->'tags'))
    when t = 'reviews' then jsonb_build_object('stage', public.ap_n(s->'stage'), 'max', public.ap_n(s->'max'))
    else null end;
  if o is null then return null; end if;
  return jsonb_strip_nulls(jsonb_build_object('type', t) || o);
end $$;

create or replace function public.appraisal_snapshot_build(p_id uuid, p_extras jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.appraisal_views; secs jsonb; flds jsonb; comps jsonb := '[]'::jsonb; photos jsonb := '{}'::jsonb; months jsonb := '[]'::jsonb;
  assets jsonb := '{}'::jsonb; home jsonb := '{}'::jsonb; reviews jsonb := '[]'::jsonb; paths jsonb := '[]'::jsonb; left_out jsonb := '[]'::jsonb;
  c record; m record; a record; d record; rv record; x text; prob text; ad text; cmp text; nmax int; ids uuid[]; marea text;
  extras jsonb; sub text; lm date; ssales jsonb; sp jsonb; site jsonb; k text; v jsonb; img text; about jsonb := '{}'::jsonb;
  dclip uuid; cp jsonb;
begin
  select * into r from public.appraisal_views where id = p_id;
  if not found then raise exception 'Appraisal not found'; end if;
  -- the sections: each rebuilt from the keys its type draws (appraisal_section_clean); unknown types and keys never reach a vendor
  select coalesce(jsonb_agg(public.appraisal_section_clean(s) order by i) filter (where public.appraisal_section_clean(s) is not null), '[]'::jsonb) into secs
    from jsonb_array_elements(r.sections) with ordinality as e(s, i);
  -- 041: an appraisal written from its set-up with no header of its own (and not "Use my own") draws the header library's default clip
  -- (Tim, 30 November 2026: "default to the signal hill aerial one"), as the live page does (appraisal-core.js DEFAULT_HEADER)
  if coalesce(r.setup->>'v', '') <> '' and coalesce(r.setup->>'header', '') <> 'own' and not exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'header') then
    select hc.id into dclip from public.header_clips hc where hc.is_default and hc.archived_at is null limit 1;
    if dclip is not null then
      secs := jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', dclip::text, 'kind', 'video', 'credit', 'DunedinNZ',
        'focus', jsonb_build_object('x', 50, 'y', 50), 'zoom', 1, 'bright', 1, 'speed', 0.6)) || secs;
    end if;
  end if;
  -- the figures: each range, the bedrooms wording and the method, nothing else
  flds := jsonb_strip_nulls(jsonb_build_object(
    'ranges', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', public.ap_s(q->'key'), 'option', public.ap_s(q->'option'), 'involves', public.ap_s(q->'involves'), 'low', public.ap_n(q->'low'), 'high', public.ap_n(q->'high'))) order by i), '[]'::jsonb)
                 from jsonb_array_elements(case when jsonb_typeof(r.fields->'ranges') = 'array' then r.fields->'ranges' else '[]'::jsonb end) with ordinality as e(q, i) where jsonb_typeof(q) = 'object'),
    'bedrooms', public.ap_s(r.fields->'bedrooms'),
    'method', case when jsonb_typeof(r.fields->'method') = 'object' then jsonb_strip_nulls(jsonb_build_object('name', public.ap_s(r.fields->'method'->'name'), 'key', public.ap_s(r.fields->'method'->'key'), 'text', public.ap_s(r.fields->'method'->'text'))) end));
  prob := public.appraisal_wording_problem(jsonb_build_array(secs, flds, r.title, r.prepared_for, r.address));
  if prob <> '' then raise exception '%', prob; end if;
  -- no link, phone number or email in the wording (the library header's own link is the photo itself, and the file and photo ids are
  -- references, not wording: an id such as "...-0123-4567-..." would read as a phone number)
  x := public.appraisal_contact_find(jsonb_build_array((select coalesce(jsonb_agg(s - 'url' - 'asset' - 'photos' - 'clip'), '[]'::jsonb) from jsonb_array_elements(secs) s), flds - 'ranges',
    (select coalesce(jsonb_agg(q - 'key' - 'low' - 'high'), '[]'::jsonb) from jsonb_array_elements(coalesce(flds->'ranges', '[]'::jsonb)) q), r.title, r.prepared_for));
  if x is not null then
    raise exception 'This wording holds a link, a phone number or an email, which don''t belong on an appraisal: "%". Change it on the set-up or sections screen, then send.', left(x, 80);
  end if;

  -- the shown comparables, the vendor's fields only (never Tim's private note, the source, its link or reference)
  for c in select * from public.appraisal_comps where appraisal_id = r.id and shown order by position, created_at, id loop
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
    comps := comps || jsonb_strip_nulls(jsonb_build_object('id', c.id, 'position', c.position, 'status', c.status, 'address', c.address,
      'suburb', nullif(c.suburb, ''), 'price', c.price, 'sold_on', c.sold_on, 'listed_on', c.listed_on, 'method', nullif(c.method, ''), 'days_to_sell', c.days_to_sell,
      'bedrooms', c.bedrooms, 'bathrooms', c.bathrooms, 'floor_m2', c.floor_m2, 'land_m2', c.land_m2, 'cv', c.cv, 'agency', nullif(c.agency, ''),
      'sold_by_tim', c.sold_by_tim, 'ad_text', ad, 'compare_text', cmp, 'compare_ticked', cmp is not null, 'ring', c.ring, 'distance_m', c.distance_m, 'shown', true));
    -- its photos, the print photo first
    for m in select * from public.appraisal_media where appraisal_id = r.id and comp_id = c.id order by cover desc, position, created_at, id loop
      photos := jsonb_set(photos, array[c.id::text], coalesce(photos->(c.id::text), '[]'::jsonb) || jsonb_build_object('path', m.path, 'cover', m.cover));
      paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', m.path);
    end loop;
  end loop;

  -- the market report, when Tim switched it on: only the area the report draws and only the months it draws (market-core.js pickArea
  -- and lastYear: Tim's area, else Dunedin, else Dunedin City, else the area with the most months; its latest twelve calendar months).
  -- Public monthly figures only, never market_sales.
  if coalesce(r.setup->>'market', '') = 'true' then
    select q.area into marea from (select mm.area, count(*) n from public.market_months mm group by mm.area) q
     order by (lower(btrim(q.area)) = lower(btrim(coalesce(r.setup->>'marketArea', ''))) and btrim(coalesce(r.setup->>'marketArea', '')) <> '') desc,
              (lower(btrim(q.area)) = 'dunedin') desc, (lower(btrim(q.area)) = 'dunedin city') desc, q.n desc, q.area collate "C" asc limit 1;
    if marea is not null then
      select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('area', mm.area, 'month', mm.month, 'median', mm.median, 'lower_quartile', mm.lower_quartile,
          'upper_quartile', mm.upper_quartile, 'sales', mm.sales, 'days_to_sell', mm.days_to_sell, 'bands', mm.bands, 'source', mm.source, 'gathered_at', mm.gathered_at)) order by mm.month), '[]'::jsonb)
        into months from public.market_months mm
       where mm.area = marea and mm.month >= ((select max(x.month) from public.market_months x where x.area = marea) - interval '11 months')::date;
    end if;
  end if;

  -- the header and the video introduction: the files the sections name, frozen by path
  select coalesce(array_agg((s->>'asset')::uuid), '{}') into ids from jsonb_array_elements(secs) s
   where ((s->>'type' = 'header' and s->>'src' = 'asset') or s->>'type' = 'intro') and (s->>'asset') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  for a in select * from public.appraisal_assets where appraisal_id = r.id and id = any(ids) loop
    assets := assets || jsonb_build_object(a.id::text, jsonb_strip_nulls(jsonb_build_object('bucket', a.bucket, 'path', a.path, 'still_path', a.still_path, 'mime', a.mime_type, 'kind', a.kind, 'role', a.role)));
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
      assets := assets || jsonb_build_object(x, jsonb_strip_nulls(jsonb_build_object('bucket', 'appraisal-video', 'path', cp->>'path', 'still_path', cp->>'still_path', 'mime', 'video/mp4', 'kind', 'video', 'role', 'header')));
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

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'title', r.title, 'address', r.address, 'prepared_for', r.prepared_for, 'prepared_on', r.prepared_on,
      'kind', r.kind, 'sections', secs, 'fields', flds,
      'setup', jsonb_build_object('v', 1, 'market', coalesce(r.setup->>'market', '') = 'true', 'marketArea', coalesce(r.setup->>'marketArea', '')),
      'comps', comps, 'photos', photos, 'months', months, 'assets', assets, 'homePhotos', home, 'reviews', reviews) || extras,
    'paths', paths, 'left_out', left_out);
end $$;
revoke all on function public.appraisal_snapshot_build(uuid, jsonb) from public, anon, authenticated;

  -- ── nothing already there changed ──
  select string_agg(to_jsonb(v)::text, '|' order by id) into x from public.appraisal_views v;
  if x is distinct from views_before then out := out || 'AN APPRAISAL CHANGED; '; else out := out || 'appraisals unchanged (none is written a header); '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_snapshot_build', 'appraisal_section_clean', 'guard_header_clip', 'agent_header_clip_default', 'agent_header_clip_archive', 'ap_clip_copy');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged (agent_appraisal_send included); '; end if;
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text, ' ' order by p.proname) into x
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('appraisal_snapshot_build', 'appraisal_section_clean');
  if x is distinct from acl_before then out := out || 'REPLACED FUNCTIONS'' GRANTS OR SETTINGS CHANGED: ' || x || '; '; else out := out || 'the two replaced functions keep their grants and settings; '; end if;
  select string_agg(policyname || cmd || coalesce(qual, '') || coalesce(with_check, ''), '|' order by policyname) into x from pg_policies where schemaname = 'storage' and tablename = 'objects'
     and policyname not in ('header_library_agent_read', 'header_library_agent_add', 'header_library_agent_remove');
  if x is distinct from pols_before then out := out || 'AN EXISTING STORAGE POLICY CHANGED; '; else out := out || 'storage policies: only added; '; end if;
  select string_agg(to_jsonb(b)::text, '|' order by id) into x from storage.buckets b where id <> 'header-library';
  if x is distinct from buckets_before then out := out || 'AN EXISTING BUCKET CHANGED; '; end if;
  select public::text || '|' || file_size_limit || '|' || array_to_string(allowed_mime_types, ',') into x from storage.buckets where id = 'header-library';
  if x = 'false|52428800|video/mp4,image/jpeg,image/png,image/webp' then out := out || 'header-library: private, 50 MB, MP4 and photos; '; else out := out || 'BUCKET WRONG: ' || coalesce(x, 'none') || '; '; end if;
  -- the replaced functions: word for word as before, outside what 041 adds
  x := replace(pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure), ', ''clip'', public.ap_s(s->''clip'')', '');
  if x = clean_before then out := out || 'the cleaner: only ''clip'' added; '; else out := out || 'THE CLEANER CHANGED BEYOND CLIP; '; end if;
  x := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  x := replace(x, E'  dclip uuid; cp jsonb;\n', '');
  x := left(x, position('  -- 041: an appraisal written from its set-up with no header' in x) - 1) || substr(x, position('  -- the figures' in x));
  x := replace(x, ' - ''photos'' - ''clip'')', ' - ''photos'')');
  x := left(x, position('  -- 041: a header from the library' in x) - 1) || substr(x, position(E'\n  -- the mockup''s photos' in x));
  if x = build_before then out := out || 'the snapshot build: only the default, the contact check''s clip and the clip''s files added; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 041''S BLOCKS; '; end if;
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text, ' ' order by p.proname) into x from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_header_clip_default', 'agent_header_clip_archive', 'ap_clip_copy', 'guard_header_clip');
  if x = 'agent_header_clip_archive={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true agent_header_clip_default={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true'
       || ' ap_clip_copy={postgres=X/postgres,service_role=X/postgres}/true guard_header_clip={postgres=X/postgres,service_role=X/postgres}/true'
  then out := out || 'grants: Tim''s two functions for authenticated, the others for nobody; '; else out := out || 'GRANTS WRONG: ' || coalesce(x, 'none') || '; '; end if;

  -- ── the library: files in storage first, the first clip the default, one default at a time ──
  begin insert into public.header_clips (title, path) values ('RB missing', 'clips/rb-missing.mp4'); out := out || 'A CLIP WITH NO FILE WAS FILED; ';
  exception when others then out := out || 'a clip with no file: refused; '; end;
  insert into storage.objects (bucket_id, name, metadata) values
    ('header-library', 'clips/rb-a.mp4', '{"mimetype":"video/mp4","size":3000}'), ('header-library', 'stills/rb-a.jpg', '{"mimetype":"image/jpeg","size":300}'),
    ('header-library', 'clips/rb-b.mp4', '{"mimetype":"video/mp4","size":4200}'), ('header-library', 'clips/rb-c.mp4', '{"mimetype":"video/mp4","size":5100}'),
    ('header-library', 'clips/rb-mov.mp4', '{"mimetype":"video/quicktime","size":10}');
  begin insert into public.header_clips (title, path) values ('RB mov', 'clips/rb-mov.mp4'); out := out || 'A NON-MP4 WAS FILED; ';
  exception when others then out := out || 'not an MP4: refused (' || sqlerrm || '); '; end;
  -- the first clip's id holds digits that read like a phone number: an id, never checked as wording
  insert into public.header_clips (id, title, asset_ref, path, still_path, file_name) values ('00000000-0000-4000-8021-555019912345', 'RB Hill aerial', '100001', 'clips/rb-a.mp4', 'stills/rb-a.jpg', '100001-rb-hill-aerial-preview.mp4') returning id into ca;
  insert into public.header_clips (title, asset_ref, path) values ('RB Harbour', '100002', 'clips/rb-b.mp4') returning id into cb;
  insert into public.header_clips (title, path) values ('RB Spare', 'clips/rb-c.mp4') returning id into cc;
  select string_agg(title || '=' || is_default::text || '/' || coalesce(mime_type, '') || '/' || coalesce(size_bytes::text, '') || '/' || credit, ',' order by created_at, title) into x from public.header_clips;
  if (select count(*) from public.header_clips where is_default) = 1 and (select is_default from public.header_clips where id = ca) and x like '%RB Hill aerial=true/video/mp4/3000/DunedinNZ%'
  then out := out || 'the first clip the default, type and size read from storage, credited DunedinNZ; '; else out := out || 'LIBRARY WRONG: ' || coalesce(x, 'none') || '; '; end if;
  begin update public.header_clips set path = 'clips/rb-b.mp4' where id = ca; out := out || 'A CLIP''S FILE CHANGED; ';
  exception when others then out := out || 'a clip''s file never changes; '; end;
  begin update public.header_clips set is_default = true where id = cb; out := out || 'TWO DEFAULTS; ';
  exception when unique_violation then out := out || 'never two defaults; '; end;
  update public.header_clips set title = 'RB Hill aerial view' where id = ca;
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_header_clip_default(cb);
  begin perform public.agent_header_clip_archive(cb, true); out := out || 'THE DEFAULT WAS ARCHIVED; ';
  exception when others then out := out || 'the default can''t be archived; '; end;
  perform public.agent_header_clip_archive(cc, true);
  begin perform public.agent_header_clip_default(cc); out := out || 'AN ARCHIVED CLIP BECAME THE DEFAULT; ';
  exception when others then out := out || 'an archived clip can''t be the default; '; end;
  perform public.agent_header_clip_archive(cc, false);
  j := public.agent_header_clip_default(ca);
  execute 'reset role';
  if (select string_agg(title || '=' || is_default::text || '/' || (archived_at is not null)::text, ',' order by title) from public.header_clips) = 'RB Harbour=false/false,RB Hill aerial view=true/false,RB Spare=false/false'
  then out := out || 'Tim moves the default, archives and brings back; '; else out := out || 'DEFAULT OR ARCHIVE WRONG; '; end if;

  -- ── the sealed copy: the default drawn for an appraisal with no header, frozen from the copy made at Send ──
  ss := public.appraisal_snapshot_build(aid, null);
  if ss->'content'->'sections'->0 = jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', ca::text, 'kind', 'video', 'credit', 'DunedinNZ', 'focus', '{"x":50,"y":50}'::jsonb, 'zoom', 1, 'bright', 1, 'speed', 0.6)
  then out := out || 'no header of its own: the default first, exactly as the live page draws it (appraisal-core.js defaultHeader); '; else out := out || 'DEFAULT SECTION WRONG: ' || left((ss->'content'->'sections'->0)::text, 200) || '; '; end if;
  if not (ss->'content'->'assets' ? ca::text) and exists (select 1 from jsonb_array_elements(ss->'left_out') e where e->>'what' = 'header')
  then out := out || 'no copy made yet: left out and listed for Tim; '; else out := out || 'A CLIP WITH NO COPY WAS SEALED; '; end if;
  if (select count(*) from jsonb_array_elements(public.appraisal_snapshot_build(aid2, null)->'content'->'sections') e where e->>'type' = 'header') = 0
     and (select count(*) from jsonb_array_elements(public.appraisal_snapshot_build(aid3, null)->'content'->'sections') e where e->>'type' = 'header') = 0
  then out := out || '"Use my own" with nothing uploaded, and a hand-loaded appraisal: no default; '; else out := out || 'DEFAULT WHERE IT DOESN''T BELONG; '; end if;
  insert into storage.objects (bucket_id, name, metadata) values
    ('appraisal-video', 'appraisals/' || aid || '/header/library-' || ca || '.mp4', '{"mimetype":"video/mp4","size":3000,"eTag":"rb-etag-a"}'),
    ('appraisal-media', 'appraisals/' || aid || '/header/library-' || ca || '.jpg', '{"mimetype":"image/jpeg","size":300,"eTag":"rb-etag-s"}');
  ss := public.appraisal_snapshot_build(aid, null);
  if ss->'content'->'assets'->(ca::text) = jsonb_build_object('bucket', 'appraisal-video', 'path', 'appraisals/' || aid || '/header/library-' || ca || '.mp4', 'still_path', 'appraisals/' || aid || '/header/library-' || ca || '.jpg', 'mime', 'video/mp4', 'kind', 'video', 'role', 'header')
     and ss->'paths' @> jsonb_build_array(jsonb_build_object('bucket', 'appraisal-video', 'path', 'appraisals/' || aid || '/header/library-' || ca || '.mp4'), jsonb_build_object('bucket', 'appraisal-media', 'path', 'appraisals/' || aid || '/header/library-' || ca || '.jpg'))
     and position('header-library' in ss::text) = 0 and position('clips/' in ss::text) = 0
  then out := out || 'the copy frozen by path (the clip and its still), never a library address; '; else out := out || 'COPY NOT SEALED RIGHT: ' || left(coalesce((ss->'content'->'assets')::text, 'none'), 300) || '; '; end if;
  -- a clip picked on the Sections screen wins over the default
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', cb::text, 'kind', 'video', 'credit', 'DunedinNZ', 'speed', 0.8)) || sections where id = aid2;
  update public.appraisal_views set setup = '{"v":1,"header":"claude"}' where id = aid2;
  ss := public.appraisal_snapshot_build(aid2, null);
  if (select count(*) from jsonb_array_elements(ss->'content'->'sections') e where e->>'type' = 'header') = 1 and ss->'content'->'sections'->0->>'clip' = cb::text and (ss->'content'->'sections'->0->>'speed')::numeric = 0.8
  then out := out || 'a clip Tim picked: that one, with his speed, no default added; '; else out := out || 'PICKED CLIP WRONG; '; end if;

  -- ── archive versus delete ──
  begin delete from public.header_clips where id = cb; out := out || 'A CLIP ON A DRAFT WAS DELETED; ';
  exception when others then out := out || 'a clip on a draft: delete refused; '; end;
  begin delete from public.header_clips where id = ca; out := out || 'THE DEFAULT WAS DELETED; ';
  exception when others then out := out || 'the default: delete refused; '; end;
  delete from public.header_clips where id = cc;
  if not exists (select 1 from public.header_clips where id = cc) then out := out || 'an unused clip deleted; '; end if;

  -- ── through Send, as Tim: the sealed copy holds the clip ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'RB header', body);
  execute 'reset role';
  select * into r from public.appraisal_snapshots where id = (j->>'snapshot_id')::uuid;
  if r.content->'assets' ? ca::text and r.content->'sections'->0->>'clip' = ca::text
     and exists (select 1 from jsonb_array_elements(r.files) f where f->>'path' = 'appraisals/' || aid || '/header/library-' || ca || '.mp4' and f->>'size' = '3000')
     and exists (select 1 from jsonb_array_elements(r.files) f where f->>'path' = 'appraisals/' || aid || '/header/library-' || ca || '.jpg')
  then out := out || 'sent: the sealed copy holds the clip and its still, sealed by size and eTag; '; else out := out || 'SENT COPY WITHOUT THE CLIP: ' || left(coalesce(r.files::text, 'none'), 300) || '; '; end if;
  -- the library changes later: the sent copy doesn't, and its clip is never deleted
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  perform public.agent_header_clip_default(cb);
  execute 'reset role';
  begin delete from public.header_clips where id = ca; out := out || 'A CLIP IN A SENT COPY WAS DELETED; ';
  exception when others then out := out || 'a clip in a sent copy: delete refused (' || sqlerrm || '); '; end;
  if (select content->'sections'->0->>'clip' from public.appraisal_snapshots where id = r.id) = ca::text then out := out || 'the sent copy unchanged by a new default; '; end if;

  -- ── vendors and anon: nothing ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  select count(*) into n from public.header_clips;
  if n = 0 then out := out || 'vendor: reads no clips; '; else out := out || 'A VENDOR READ ' || n || ' CLIPS; '; end if;
  begin perform public.agent_header_clip_default(ca); out := out || 'A VENDOR SET THE DEFAULT; '; exception when others then out := out || 'vendor: default refused (' || sqlerrm || '); '; end;
  begin insert into storage.objects (bucket_id, name, metadata) values ('header-library', 'clips/rb-vendor.mp4', '{}'); out := out || 'A VENDOR ADDED A FILE; ';
  exception when others then out := out || 'vendor: no upload; '; end;
  select count(*) into n from storage.objects where bucket_id = 'header-library';
  if n = 0 then out := out || 'vendor: sees no library files; '; else out := out || 'A VENDOR SEES ' || n || ' LIBRARY FILES; '; end if;
  execute 'reset role';
  execute 'set local role anon'; perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  begin select count(*) into n from public.header_clips; out := out || 'ANON READ CLIPS; '; exception when insufficient_privilege then out := out || 'anon: no clips; '; end;
  begin perform public.agent_header_clip_archive(ca, true); out := out || 'ANON ARCHIVED; '; exception when insufficient_privilege then out := out || 'anon: no switch; '; end;
  execute 'reset role';

  raise exception 'ROLLBACK %', out;
end $t$;
