-- 041: a header library for the appraisals (Tim, 30 November 2026). Builds on 036 and 037 to 040 (all applied). Additive only: one new
-- private bucket with its policies, one new table with its guard, new functions, and two 037 functions replaced with only what must
-- change. No existing row, policy, trigger or signed-record protection is changed. A copy already sealed never changes.
--
-- Tim's words (30 November 2026, 10:20am): "i'd like them selectable for the header of my appraisals. default to the signal hill aerial
-- one." "Them": the Dunedin NZ Visual Library clips in his own files, royalty free, "Please Credit: DunedinNZ".
--
-- The library's terms restrict passing the files on and changing them, so: the clips live only in a PRIVATE bucket (header-library),
-- never in the public repository and never at a public address; Tim and a vendor only ever get short-lived signed links; the files are
-- never re-encoded or edited (looping, slow playback and framing are playback settings); the credit "DunedinNZ" always shows.
--
--   header-library     private bucket: clips/ (MP4 only) and stills/ (the first frame as a photo, taken in Tim's browser), 50 MB cap.
--                      Tim (is_agent) reads and adds; a file is removed only once no clip names it. Vendors and anon: nothing.
--   header_clips       Tim's clips: title, the library's asset number, credit, the file and its still (type and size read from
--                      storage, never changed), sort order, is_default (at most one, never an archived clip; the first clip loaded
--                      becomes the default), archived_at. Row Level Security: Tim only. A clip used by an appraisal (a saved draft or a
--                      sent copy) can be archived but never deleted.
--   agent_header_clip_default(id), agent_header_clip_archive(id, archived)  Tim only: one default at a time; the default is never
--                      archived (choose another first).
--   ap_clip_copy(appraisal, clip)  internal: the byte-for-byte copy of a clip (appraisal-video) and its still (appraisal-media) that the
--                      page makes in the appraisal's own header folder at Send (appraisals/<id>/header/library-<clip>.mp4 and .jpg),
--                      or null when it isn't there. The sealed copy lists these, so the vendor's links come through repo-link as for
--                      any header, and a later change to the library never reaches a sent copy.
--   appraisal_section_clean  (037) replaced with only 'clip' added to the keys a header keeps.
--   appraisal_snapshot_build  (039's text) replaced with only: an appraisal with no header of its own (and not "Use my own") gets the
--                      library default, exactly as the live page draws it; 'clip' left out of the contact check (an id, not wording);
--                      and the clip's copy frozen with the other header files. Same security definer, search_path and grants.

-- ═══════════════ the private bucket ═══════════════
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('header-library', 'header-library', false, 52428800, array['video/mp4', 'image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;
create policy header_library_agent_read on storage.objects for select to authenticated using (bucket_id = 'header-library' and public.is_agent());
create policy header_library_agent_add on storage.objects for insert to authenticated with check (bucket_id = 'header-library' and public.is_agent()
  and (storage.foldername(name))[1] = any (array['clips', 'stills']) and array_length(storage.foldername(name), 1) = 1);

-- ═══════════════ the clips ═══════════════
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
-- a library file is removed only once no clip names it
create policy header_library_agent_remove on storage.objects for delete to authenticated using (bucket_id = 'header-library' and public.is_agent()
  and not exists (select 1 from public.header_clips c where c.path = objects.name or c.still_path = objects.name));

-- a clip's file and still are in storage already (type and size read from there), an MP4 and a photo; once filed the files never
-- change; the first clip becomes the default; a clip an appraisal uses (a saved draft or a sent copy) is never deleted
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
  -- the first clip loaded (no default yet) becomes the default; otherwise a new clip is never the default until Tim says
  new.is_default := new.archived_at is null and not exists (select 1 from public.header_clips c where c.is_default);
  return new;
end $$;
revoke all on function public.guard_header_clip() from public, anon, authenticated;
create trigger guard_header_clip before insert or update or delete on public.header_clips for each row execute function public.guard_header_clip();

-- Tim's choice of default: one at a time, never an archived clip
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

-- archive a clip (it stays on any appraisal that uses it, but isn't offered) or bring it back; the default is never archived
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
  -- a clip brought back when the library has no default becomes it
  if not p_archived and not exists (select 1 from public.header_clips where is_default) then update public.header_clips set is_default = true where id = p_id returning * into c; end if;
  return jsonb_build_object('id', c.id, 'archived_at', c.archived_at, 'is_default', c.is_default);
end $$;
revoke all on function public.agent_header_clip_archive(uuid, boolean) from public, anon;
grant execute on function public.agent_header_clip_archive(uuid, boolean) to authenticated;

-- the copy of a library clip the page made at Send in the appraisal's own header folder: { path, still_path } or null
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

-- ═══════════════ the sections: a header may name a library clip (037's cleaner, with only 'clip' added) ═══════════════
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

-- ═══════════════ the sealed copy: the library default, and the clip's copy frozen by path ═══════════════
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
