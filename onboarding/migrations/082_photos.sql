-- 082: photos on the appraisal: small previews, and where a photo came from (Tim, December 2026). The brief: onboarding/PHOTOS-PLAN.md.
-- NOT applied. Written and tested on the local stand-in only (tests/photos-rollback.js; the practice run is tests/photos-practice.sql).
-- One migration for the whole photos bundle, in sections: a later part adds its own section at the end, and its own checks to the tests.
--
-- SECTION 1. Previews.
--   appraisal_media.thumb_path   the small copy (400 px, JPEG) a photo's tile shows. Empty: the tile shows the full photo, as before. The
--                                appraisal itself, print and a sealed copy read `path` only (appraisal_snapshot_build is not touched).
--   source 'library'             a photo brought from the Sales library or from another appraisal through the For-sale list, told apart from
--                                one Tim added himself ('upload', 'folder') and one fetched from a listing page ('url').
--   guard_appraisal_media        started from live's own body (md5 of prosrc 1c297e9392025659553eb2f5e3f4d280). Every refusal it had stays,
--                                in the same order: a sent appraisal is refused first, so its rows, and their previews, can never change. Added:
--                                a preview sits beside its photo under the photo's own name (<photo>.thumb.jpg), is in storage and is a JPEG;
--                                once filed it can't change; a preview is never filed as a photo of its own; and where a photo came from may
--                                change in one direction only, on an unsent appraisal: from 'upload' or 'folder' to 'library'.
-- Additive: one new column (empty on every row), one more allowed value, one function replaced. No row on a sent appraisal is written to, no
-- policy, grant or trigger changes. Undo: the old page goes back first (the new one reads and writes thumb_path), then the guard's old body, then
-- drop the column. The wider source check stays for good: photos already say 'library', and one on a sent appraisal can never be changed.

-- The changes to tables and triggers need a moment's lock on photos, appraisals and property files: give up after 5 seconds rather than let
-- other work queue behind it.
set local lock_timeout = '5s';

-- 097 (the check for doubles) goes first: guard_property_document below is its body with this job's lines added
do $first$ begin
  if to_regprocedure('public.home_joined_to(uuid)') is null then raise exception 'STOPPED: 097 is not on yet, and it goes before 082. Nothing was changed'; end if;
end $first$;

alter table public.appraisal_media add column if not exists thumb_path text;
alter table public.appraisal_media drop constraint if exists appraisal_media_thumb_path_check;
alter table public.appraisal_media add constraint appraisal_media_thumb_path_check check (thumb_path is null or length(thumb_path) <= 500);
alter table public.appraisal_media drop constraint if exists appraisal_media_source_check;
alter table public.appraisal_media add constraint appraisal_media_source_check check (source in ('upload', 'folder', 'url', 'library'));

create or replace function public.guard_appraisal_media() returns trigger language plpgsql security definer set search_path = public as $$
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
       or new.size_bytes is distinct from old.size_bytes or new.created_at is distinct from old.created_at
       or (new.source is distinct from old.source and not (new.source = 'library' and old.source in ('upload', 'folder'))) then   -- 082: one way only
      raise exception 'Where a photo is kept, and what it is, can''t change';
    end if;
    if old.thumb_path is not null and new.thumb_path is distinct from old.thumb_path then raise exception 'Where a photo''s preview is kept can''t change'; end if;   -- 082
  else
    if new.path not like 'appraisals/' || new.appraisal_id::text || '/comps/%' or new.path like '%..%' then
      raise exception 'A photo must sit in its own appraisal''s folder';
    end if;
    if new.path like '%.thumb.jpg' then raise exception 'A preview isn''t a photo of its own'; end if;   -- 082
    select o.metadata into m from storage.objects o where o.bucket_id = 'appraisal-media' and o.name = new.path limit 1;
    if not found then raise exception 'The photo isn''t in storage yet. Try again'; end if;
    new.mime_type := m->>'mimetype';
    new.size_bytes := nullif(m->>'size', '')::bigint;
    if new.mime_type is null or new.mime_type not in ('image/jpeg', 'image/png', 'image/webp') then raise exception 'Photos must be JPEG, PNG or WebP'; end if;
  end if;
  -- 082: the preview, when one is filed (with the photo, or later on a draft): beside its photo, under the photo's own name
  if new.thumb_path is not null and (tg_op = 'INSERT' or old.thumb_path is null) then
    if new.thumb_path is distinct from regexp_replace(new.path, '\.[^./]*$', '') || '.thumb.jpg' then raise exception 'A preview is stored beside its photo'; end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'appraisal-media' and o.name = new.thumb_path and o.metadata->>'mimetype' = 'image/jpeg') then
      raise exception 'The preview isn''t in storage yet. Try again';
    end if;
  end if;
  return new;
end $$;

-- Photos already on a draft that certainly came from the Sales library or through the For-sale list. Certain means:
--   the photo's own name is the library's name for one of that comparable's own sale's photos (reinz_<sale>_<32 characters>, which only
--   "Bring the photos from the Sales library" writes), or
--   the comparable is a home on the For-sale list, the same file (a copy keeps its random name) was filed first on another appraisal for
--   that home, and this appraisal isn't an updated version of one sent (whose photos are copied with their own source kept).
-- Any other older photo says 'upload', 'folder' or 'url' as before. Sent appraisals are never touched.
update public.appraisal_media m set source = 'library'
  from public.appraisal_comps c
 where c.id = m.comp_id and m.source in ('upload', 'folder')
   and exists (select 1 from public.appraisal_views v where v.id = m.appraisal_id and v.status <> 'sent')
   and ((m.file_name ~ '^reinz_[0-9]+_[0-9a-f]{32}\.[a-z]+$'
         and exists (select 1 from public.market_sales s, jsonb_array_elements(s.photos) e where s.id = c.sale_id
                      and right(replace(regexp_replace(e.value->>'path', '^sales/', ''), '/', '_'), 200) = m.file_name))
     or (c.for_sale_id is not null and not exists (select 1 from public.appraisal_versions av where av.appraisal_id = m.appraisal_id)
         and exists (select 1 from public.appraisal_media o join public.appraisal_comps oc on oc.id = o.comp_id
                      where oc.for_sale_id = c.for_sale_id and o.appraisal_id <> m.appraisal_id and o.created_at < m.created_at
                        and regexp_replace(o.path, '^.*/', '') = regexp_replace(m.path, '^.*/', ''))));

-- SECTION 2. One uploader.
--   agent_appraisal_photo_add   files one comparable's photo sent from the phone's queue, once. The photo's own key names its file
--                               (appraisals/<appraisal>/comps/<comparable>/<key>.jpg), so sending it again after a lost answer finds the row and
--                               adds nothing (as agent_repo_add does for the property file). It goes after the comparable's other photos. A
--                               Sales library photo already on the comparable under its library name (brought in another tab) is answered with
--                               the one there. guard_appraisal_media still checks every row it files. Tim only.
-- Additive: one new function. Undo: the old page first (the new one calls it), then drop it.
create or replace function public.agent_appraisal_photo_add(p_appraisal uuid, p_comp uuid, p_item jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare k uuid; ex record; pth text; tp text; nm text; src text; st text; obj jsonb; rid uuid;
begin
  if not public.is_agent() then raise exception 'Only Tim can add to an appraisal'; end if;
  if p_item is null or jsonb_typeof(p_item) <> 'object' then raise exception 'Nothing to file'; end if;
  begin k := (p_item->>'key')::uuid; exception when others then k := null; end;
  if k is null then raise exception 'Each photo needs its own key'; end if;
  pth := p_item->>'path'; tp := nullif(p_item->>'thumb_path', ''); src := coalesce(nullif(p_item->>'source', ''), 'upload');
  if pth is null or pth !~ ('^appraisals/' || p_appraisal || '/comps/' || p_comp || '/' || k || '\.(jpg|png|webp)$') then raise exception 'A photo is stored at its own key'; end if;
  if src not in ('upload', 'folder', 'library') then raise exception 'Say where the photo came from'; end if;
  select m.id into ex from public.appraisal_media m where m.path = pth;
  if ex.id is not null then return jsonb_build_object('id', ex.id, 'path', pth, 'existing', true); end if;
  -- one at a time for a comparable, and never while its appraisal is being sent
  select v.status into st from public.appraisal_views v where v.id = p_appraisal for share;
  if st is null then raise exception 'Appraisal not found'; end if;
  if st = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  perform 1 from public.appraisal_comps c where c.id = p_comp and c.appraisal_id = p_appraisal for update;
  if not found then raise exception 'That comparable isn''t on this appraisal'; end if;
  nm := left(regexp_replace(coalesce(p_item->>'name', ''), '[[:cntrl:]]', '', 'g'), 200);
  select m.id, m.path into ex from public.appraisal_media m where m.path = pth or ((src = 'library' and nm <> '' or nm ~ '^reinz_[0-9]+_[0-9a-f]+\.jpg$') and m.comp_id = p_comp and m.file_name = nm) order by (m.path = pth) desc limit 1;
  if ex.id is not null then return jsonb_build_object('id', ex.id, 'path', ex.path, 'existing', true); end if;
  select o.metadata into obj from storage.objects o where o.bucket_id = 'appraisal-media' and o.name = pth limit 1;
  if obj is null then raise exception 'The photo isn''t in storage yet. Try again'; end if;
  if obj->>'size' is distinct from p_item->>'size_bytes' or obj->>'mimetype' is distinct from p_item->>'mime_type' then raise exception 'The stored photo doesn''t match what the phone sent'; end if;
  insert into public.appraisal_media (appraisal_id, comp_id, path, thumb_path, file_name, width, height, position, source)
  values (p_appraisal, p_comp, pth, tp, nm,
    case when coalesce(p_item->>'width', '') ~ '^[1-9]\d{0,4}$' then (p_item->>'width')::int end, case when coalesce(p_item->>'height', '') ~ '^[1-9]\d{0,4}$' then (p_item->>'height')::int end,
    (select coalesce(max(m.position), 0) + 1 from public.appraisal_media m where m.comp_id = p_comp), src)
  returning id into rid;
  return jsonb_build_object('id', rid, 'path', pth, 'existing', false);
end $$;
revoke all on function public.agent_appraisal_photo_add(uuid, uuid, jsonb) from public, anon;
grant execute on function public.agent_appraisal_photo_add(uuid, uuid, jsonb) to authenticated;

-- SECTION 3. One order per home, a comparable's order in one step, and several photos at once.
--   property_documents.position   a home's photo's place, 1 first. Empty: never moved, and it follows the moved ones in the order taken (taken_at,
--                                 else when it was filed). Set only by agent_photo_order_save (guard_property_document refuses anything else), never on
--                                 a person's file or a signed record. Moving photos writes no property_document_events row and leaves updated_at.
--   home_photo_order              (internal) a home's photos in their one order, the removed ones among them so a restored one goes back to its place.
--   home_photo_list               (internal) the same as one list; a home with no order set yet starts with what its latest unsent appraisal chose.
--   home_photo_join_place         (internal) where a photo goes when 097 joins two files for one home: after the kept home's, in its own home's order.
--   home_photos_sorted            (internal) a list of photo ids put in the home's one order: exactly the same members, a photo named twice stays twice,
--                                 one that is no longer a photo of the home last. A home with no order set yet leaves the list as it is.
--   appraisal_photos_sorted       (internal) an appraisal's two copies of that list (the set-up's and the mockup section's) sorted the same way.
--   appraisal_photo_order         trigger on appraisal_views: whatever saves an unsent appraisal's set-up or sections (a Sections screen left open in
--                                 another tab, the set-up page) can't put an older photo order back. Never a sent one: the send only sets status.
--   agent_photo_order_save        saves a home's order in one step, and re-orders the list on its unsent appraisals in the same step.
--   agent_photos_do               several of a home's photos at once: room, share, remove, restore, each through agent_repo_set, agent_repo_share or
--                                 agent_repo_archive, all or nothing.
--   agent_appraisal_photo_order   saves a comparable's photo order and clears the old print mark, in one step. Drafts only.
--   agent_appraisal_photos_remove takes several photos off a comparable in one step and answers with their files, for the page to remove. Drafts only.
--   guard_property_document       started from 097's body (md5 of prosrc 452e050ac25cb7941a10eae164cf1562), so 097 must be on first: every refusal
--                                 kept, three lines added. Photos moved by a join of two files for one home (097) keep their own order, after
--                                 the photos the kept home has in order. Undo puts 097's body back, not the older one.
--   vendor_repo_list              started from live's own body (md5 of prosrc f73da76afe3d7781ca14953581c7d65b): only the order of the photos changes.
-- Locks, always in this order: the home's row (for no key update, so nothing that only points at it waits), its unsent appraisals, its photos, each by
-- id. agent_appraisal_send holds its appraisal first and never waits for a home or a photo, so an order saved while one is being sent either goes in
-- before it is sealed or waits, finds it sent and leaves it alone.
-- Additive: one new column (filled once, below), nine new functions, one new trigger, two functions replaced. Undo: the old page goes back
-- first (the new one reads the column and calls the functions), then drop the trigger and the new functions, put the two old bodies back, and drop the
-- column last.

alter table public.property_documents add column if not exists position integer;
alter table public.property_documents drop constraint if exists property_documents_position_check;
alter table public.property_documents add constraint property_documents_position_check check (position is null or position > 0);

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
  if tg_op = 'UPDATE' and new.property_id is distinct from old.property_id and coalesce(current_setting('app.home_join', true), '') = 'on' then new.position := public.home_photo_join_place(old.property_id, new.property_id, old.id);   -- 082 with 097: photos a join moves keep their own order, after the kept home's
  elsif new.position is distinct from (case when tg_op = 'UPDATE' then old.position end) and (new.contact_id is not null or new.kind is distinct from 'Photo' or coalesce(current_setting('app.photo_order', true), '') <> 'on') then raise exception 'A home''s photos are put in order together'; end if;   -- 082: only agent_photo_order_save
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
  if new.position is distinct from old.position and (to_jsonb(new) - 'position') = (to_jsonb(old) - 'position') then return new; end if;   -- 082: only its place moved, so when it was last changed stays
  new.updated_at := now();
  return new;
end $$;

create or replace function public.home_photo_order(p_property uuid) returns table (id uuid, live boolean, placed boolean, n integer) language sql stable security definer set search_path = public as $$
  select d.id, d.archived_at is null, d.position is not null,
    (row_number() over (order by d.position nulls last, coalesce(d.taken_at, d.created_at), d.created_at, d.id))::int
  from public.property_documents d where d.property_id = p_property and d.kind = 'Photo' and d.source <> 'generated';
$$;

-- a home's photos in their one order. Where it has none set, the ones chosen on its unsent appraisal saved last come first, or on its newest sent
-- one where there is none (the same rule as the carry below; one Tim has removed is passed over)
create or replace function public.home_photo_list(p_property uuid) returns uuid[] language sql stable security definer set search_path = public as $$
  with home as materialized (select h.* from public.home_photo_order(p_property) h),
    lists as (select v.id, v.status, v.updated_at, e.i, h.id doc
        from public.appraisal_views v cross join lateral jsonb_array_elements_text(case when jsonb_typeof(v.setup->'home'->'photos') = 'array' then v.setup->'home'->'photos' else '[]'::jsonb end) with ordinality as e(x, i)
          join home h on h.id::text = e.x
       where v.property_id = p_property and not exists (select 1 from home x where x.live and x.placed) and not exists (select 1 from public.record_shelf r where r.kind = 'appraisal' and r.record_id = v.id and r.state = 'removed')),
    chosen as (select l.doc, min(l.i) i from lists l where l.id = (select q.id from lists q order by (q.status = 'sent'), q.updated_at desc, q.id limit 1) group by l.doc)
  select array_agg(h.id order by c.i nulls last, h.n) from home h left join chosen c on c.doc = h.id;
$$;

-- 097's join of two files for one home, asked by guard_property_document for each photo it moves: the photo's new place. At the first one, before
-- any has moved, the kept home's own photos are numbered from 1 and the order of the ones coming is noted, so they follow in it. Where neither
-- home has an order set nothing is given one, and each appraisal keeps the list it has.
create or replace function public.home_photo_join_place(p_go uuid, p_keep uuid, p_id uuid) returns integer language plpgsql volatile security definer set search_path = public as $$
declare k text := p_go || '>' || p_keep || ':'; s text := coalesce(current_setting('app.photo_join', true), ''); l uuid[];
begin
  if not starts_with(s, k) then
    s := k;
    if exists (select 1 from public.home_photo_order(p_go) h where h.live and h.placed) or exists (select 1 from public.home_photo_order(p_keep) h where h.live and h.placed) then
      l := public.home_photo_list(p_keep); s := s || coalesce(array_to_string(public.home_photo_list(p_go), ','), '');
      perform set_config('app.photo_order', 'on', true);
      update public.property_documents d set position = x.i from unnest(l) with ordinality as x(id, i) where d.id = x.id and d.position is distinct from x.i;
      perform set_config('app.photo_order', '', true);
    end if;
    perform set_config('app.photo_join', s, true);
  end if;
  return 1000000 + array_position(string_to_array(substr(s, length(k) + 1), ','), p_id::text);
end $$;

create or replace function public.home_photos_sorted(p_property uuid, p_list jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare out jsonb;
begin
  if p_property is null or jsonb_typeof(p_list) is distinct from 'array' or jsonb_array_length(p_list) < 2 then return p_list; end if;
  if not exists (select 1 from public.home_photo_order(p_property) h where h.live and h.placed) then return p_list; end if;   -- no order set on this home yet
  select jsonb_agg(e.v order by h.n nulls last, e.i) into out from jsonb_array_elements(p_list) with ordinality as e(v, i)
    left join public.home_photo_order(p_property) h on jsonb_typeof(e.v) = 'string' and h.id::text = e.v #>> '{}';
  return out;
end $$;

create or replace function public.appraisal_photos_sorted(p_property uuid, p_setup jsonb, p_sections jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare st jsonb := p_setup; se jsonb := p_sections;
begin
  if jsonb_typeof(st->'home'->'photos') = 'array' then st := jsonb_set(st, '{home,photos}', public.home_photos_sorted(p_property, st->'home'->'photos')); end if;
  if jsonb_typeof(se) = 'array' and exists (select 1 from jsonb_array_elements(se) s where s->>'type' = 'home' and jsonb_typeof(s->'photos') = 'array') then
    select jsonb_agg(case when s->>'type' = 'home' and jsonb_typeof(s->'photos') = 'array' then jsonb_set(s, '{photos}', public.home_photos_sorted(p_property, s->'photos')) else s end order by i)
      into se from jsonb_array_elements(se) with ordinality as e(s, i);
  end if;
  return jsonb_build_object('setup', st, 'sections', se);
end $$;

create or replace function public.appraisal_photo_order() returns trigger language plpgsql security definer set search_path = public as $$
declare x jsonb;
begin
  if new.status = 'sent' or new.property_id is null then return new; end if;
  x := public.appraisal_photos_sorted(new.property_id, new.setup, new.sections);
  new.setup := x->'setup'; new.sections := x->'sections';
  return new;
end $$;
drop trigger if exists appraisal_views_photo_order on public.appraisal_views;
create trigger appraisal_views_photo_order before insert or update of setup, sections on public.appraisal_views for each row execute function public.appraisal_photo_order();

create or replace function public.agent_photo_order_save(p_property uuid, p_ids uuid[]) returns jsonb language plpgsql security definer set search_path = public as $$
declare v record; x jsonb; ans jsonb; moved int := 0; kept int := 0;
begin
  if not public.is_agent() then raise exception 'Only Tim can put a home''s photos in order'; end if;
  if coalesce(array_length(p_ids, 1), 0) = 0 then raise exception 'No photos to put in order'; end if;
  if array_length(p_ids, 1) > 2000 then raise exception 'Too many photos at once'; end if;
  perform 1 from public.properties p where p.id = p_property for no key update;   -- one order at a time for a home
  if not found then raise exception 'Property not found'; end if;
  perform 1 from public.appraisal_views a where a.property_id = p_property and a.status <> 'sent' order by a.id for update;
  perform 1 from public.property_documents d where d.property_id = p_property and d.kind = 'Photo' and d.source <> 'generated' order by d.id for update;
  if not exists (select 1 from public.home_photo_order(p_property) h where h.live and h.id = any (p_ids)) then raise exception 'None of those photos is on this home now. Open the page again'; end if;
  -- the photos sent, in the order sent (an id that isn't a live photo of this home is passed over, one named twice counts once), then any the page
  -- didn't know of, in the order they are in now. A removed photo stays just after the one it followed, so Undo or Restore puts it back there.
  perform set_config('app.photo_order', 'on', true);
  with was as (select h.id, h.live, h.n, max(case when h.live then h.n end) over (order by h.n) after_n from public.home_photo_order(p_property) h),
    sent as (select u.id, min(u.i) i from unnest(p_ids) with ordinality as u(id, i) group by u.id),
    live as (select w.id, w.n, row_number() over (order by s.i nulls last, w.n) r from was w left join sent s on s.id = w.id where w.live),
    final as (select w.id, row_number() over (order by case when w.live then l.r else coalesce(b.r, 0) end, w.live desc, w.n) p from was w left join live l on l.id = w.id left join live b on b.n = w.after_n)
  update public.property_documents d set position = f.p from final f where d.id = f.id and d.position is distinct from f.p;
  perform set_config('app.photo_order', '', true);
  -- the chosen photo list on this home's unsent appraisals follows, with exactly the same members. One whose wording no longer passes the
  -- wording check can't be written to here: it keeps its list, and follows when it is next saved (it can't be saved until that is put
  -- right; sending changes only its status, so it isn't stopped by this, and it goes with the list it has)
  for v in select a.id, a.setup, a.sections from public.appraisal_views a where a.property_id = p_property and a.status <> 'sent' order by a.id loop
    x := public.appraisal_photos_sorted(p_property, v.setup, v.sections);
    if x->'setup' = v.setup and x->'sections' = v.sections then continue; end if;
    begin
      update public.appraisal_views set setup = x->'setup', sections = x->'sections' where id = v.id; moved := moved + 1;
    exception when raise_exception then kept := kept + 1; end;
  end loop;
  select jsonb_agg(h.id order by h.n) into ans from public.home_photo_order(p_property) h where h.live;
  return jsonb_build_object('ids', ans, 'appraisals', moved, 'not_followed', kept);
end $$;

create or replace function public.agent_photos_do(p_property uuid, p_ids uuid[], p_do text, p_room text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare d record; n int := 0; shared int := 0; want int;
begin
  if not public.is_agent() then raise exception 'Only Tim can change a home''s photos'; end if;
  if p_do is null or p_do not in ('room', 'share', 'remove', 'restore') then raise exception 'Choose what to do with the photos'; end if;
  select count(distinct u) into want from unnest(p_ids) u;
  if want = 0 then raise exception 'Choose a photo first'; end if;
  if want > 500 then raise exception 'Too many photos at once'; end if;
  perform 1 from public.properties p where p.id = p_property for no key update;
  if not found then raise exception 'Property not found'; end if;
  for d in select x.id, x.archived_at, x.shared_at, coalesce(nullif(x.title, ''), x.name) nm from public.property_documents x
            where x.id = any (p_ids) and x.property_id = p_property and x.kind = 'Photo' order by x.id for update loop
    n := n + 1;
    if d.archived_at is not null and p_do in ('room', 'share') then raise exception '"%" has been removed, so nothing was changed. Open the page again', d.nm; end if;
    if p_do = 'remove' and d.shared_at is not null then shared := shared + 1; end if;
    begin
      if p_do = 'room' then perform public.agent_repo_set(d.id, jsonb_build_object('room', coalesce(p_room, '')));
      elsif p_do = 'share' then perform public.agent_repo_share(d.id, true);
      else perform public.agent_repo_archive(d.id, p_do = 'remove'); end if;
    exception when raise_exception then raise exception '"%": %. Nothing was changed on any of the photos', d.nm, sqlerrm; end;
  end loop;
  if n <> want then raise exception 'One of those is no longer a photo on this home, so nothing was changed. Open the page again'; end if;
  return jsonb_build_object('n', n, 'were_shared', shared);
end $$;

create or replace function public.agent_appraisal_photo_order(p_appraisal uuid, p_comp uuid, p_ids uuid[]) returns jsonb language plpgsql security definer set search_path = public as $$
declare st text; ans jsonb;
begin
  if not public.is_agent() then raise exception 'Only Tim can change an appraisal'; end if;
  if coalesce(array_length(p_ids, 1), 0) = 0 then raise exception 'No photos to put in order'; end if;
  -- as agent_appraisal_photo_add: never while its appraisal is being sent, and one at a time for a comparable
  select v.status into st from public.appraisal_views v where v.id = p_appraisal for share;
  if st is null then raise exception 'Appraisal not found'; end if;
  if st = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  perform 1 from public.appraisal_comps c where c.id = p_comp and c.appraisal_id = p_appraisal for update;
  if not found then raise exception 'That comparable isn''t on this appraisal'; end if;
  if not exists (select 1 from public.appraisal_media m where m.comp_id = p_comp and m.id = any (p_ids)) then raise exception 'None of those photos is on this comparable now. Open the page again'; end if;
  -- the photos sent, then any the page didn't know of in the order they are in now (the print mark first, as they are shown). The first is then the one in print
  with sent as (select u.id, min(u.i) i from unnest(p_ids) with ordinality as u(id, i) group by u.id),
    final as (select m.id, row_number() over (order by s.i nulls last, m.cover desc, m.position, m.created_at, m.id) p from public.appraisal_media m left join sent s on s.id = m.id where m.comp_id = p_comp)
  update public.appraisal_media m set position = f.p, cover = false from final f where m.id = f.id and (m.position <> f.p or m.cover);
  select jsonb_agg(m.id order by m.position, m.created_at, m.id) into ans from public.appraisal_media m where m.comp_id = p_comp;
  return jsonb_build_object('ids', ans);
end $$;

create or replace function public.agent_appraisal_photos_remove(p_appraisal uuid, p_comp uuid, p_ids uuid[]) returns jsonb language plpgsql security definer set search_path = public as $$
declare st text; gone jsonb;
begin
  if not public.is_agent() then raise exception 'Only Tim can change an appraisal'; end if;
  if coalesce(array_length(p_ids, 1), 0) = 0 then raise exception 'Choose a photo first'; end if;
  select v.status into st from public.appraisal_views v where v.id = p_appraisal for share;
  if st is null then raise exception 'Appraisal not found'; end if;
  if st = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  perform 1 from public.appraisal_comps c where c.id = p_comp and c.appraisal_id = p_appraisal for update;
  if not found then raise exception 'That comparable isn''t on this appraisal'; end if;
  with g as (delete from public.appraisal_media m where m.comp_id = p_comp and m.id = any (p_ids) returning m.path) select coalesce(jsonb_agg(g.path), '[]'::jsonb) into gone from g;   -- one gone already is passed over
  return jsonb_build_object('n', jsonb_array_length(gone), 'paths', gone);
end $$;

create or replace function public.vendor_repo_list(p_property uuid) returns table (id uuid, kind text, folder text, title text, name text, issued_on date, mime_type text, size_bytes bigint, path text, thumb_path text, room text, caption text, taken_at timestamptz, created_at timestamptz) language sql stable security definer set search_path = public as $$
  select d.id, d.kind, d.folder, d.title, d.name, d.issued_on, d.mime_type, d.size_bytes, d.path, d.thumb_path, d.room, d.caption, d.taken_at, d.created_at
  from public.property_documents d join public.properties p on p.id = d.property_id
  where d.property_id = p_property and public.repo_party(p_property) and d.bucket = 'property-files'
    and d.shared_at is not null and d.shared_at >= coalesce(p.cycle_at, '-infinity'::timestamptz)
    and d.archived_at is null and public.repo_shareable(d.kind, d.source)
  order by d.folder, case when d.kind = 'Photo' then d.position end nulls last, case when d.kind = 'Photo' then coalesce(d.taken_at, d.created_at) end, case when d.kind = 'Photo' then d.created_at end, d.created_at desc, d.id;   -- 082: photos in the home's one order, the rest newest first as before
$$;

revoke all on function public.home_photo_order(uuid), public.home_photo_list(uuid), public.home_photo_join_place(uuid, uuid, uuid), public.home_photos_sorted(uuid, jsonb), public.appraisal_photos_sorted(uuid, jsonb, jsonb), public.appraisal_photo_order() from public, anon, authenticated;
revoke all on function public.agent_photo_order_save(uuid, uuid[]), public.agent_photos_do(uuid, uuid[], text, text), public.agent_appraisal_photo_order(uuid, uuid, uuid[]), public.agent_appraisal_photos_remove(uuid, uuid, uuid[]) from public, anon;
grant execute on function public.agent_photo_order_save(uuid, uuid[]), public.agent_photos_do(uuid, uuid[], text, text), public.agent_appraisal_photo_order(uuid, uuid, uuid[]), public.agent_appraisal_photos_remove(uuid, uuid, uuid[]) to authenticated;

-- The orders already chosen on appraisals, carried across once. For each home: its unsent appraisal saved last that has photos chosen; where
-- there is none, its newest sent one, which is only read (an updated version of it starts with that list, and must not lose its order). The
-- photos not on it stay "never moved" and follow in the order taken.
do $carry$
begin
  perform set_config('app.photo_order', 'on', true);
  with lists as (
      select v.id, v.property_id, v.status, v.updated_at, e.i, d.id doc
        from public.appraisal_views v, jsonb_array_elements_text(case when jsonb_typeof(v.setup->'home'->'photos') = 'array' then v.setup->'home'->'photos' else '[]'::jsonb end) with ordinality as e(x, i),
          public.property_documents d
       where d.id::text = e.x and d.property_id = v.property_id and d.kind = 'Photo' and d.source <> 'generated'
         and not exists (select 1 from public.record_shelf r where r.kind = 'appraisal' and r.record_id = v.id and r.state = 'removed')),   -- never one Tim has removed
    pick as (select distinct on (l.property_id) l.property_id, l.id from lists l order by l.property_id, (l.status = 'sent'), l.updated_at desc, l.id),
    places as (select l.doc, row_number() over (partition by l.property_id order by min(l.i)) p from lists l join pick k on k.id = l.id group by l.property_id, l.doc)
  update public.property_documents d set position = p.p from places p where d.id = p.doc and d.position is null;
  perform set_config('app.photo_order', '', true);
  -- any other unsent appraisal on those homes takes the same order (the trigger above sorts it)
  update public.appraisal_views v set setup = v.setup, sections = v.sections
   where v.status <> 'sent' and v.property_id is not null
     and public.appraisal_photos_sorted(v.property_id, v.setup, v.sections) is distinct from jsonb_build_object('setup', v.setup, 'sections', v.sections);
end $carry$;

-- SECTION 4. The sales report's link picture.
--   site_profile.site_photos   Tim's small library of Dunedin photos: a list on the one site-wide settings row (no new table). Each entry: key, credit,
--                              name, width, height, added_at, and used_at on the one the saved picture was made from. Newest first, 60 at
--                              most. Tim reads it through the row's own policy (site_profile_agent_read); site_profile_public names each thing it
--                              gives out, so this list is not among them. property_documents was not used: every row there must belong to a
--                              property or a person, and that check, its guard and its history would all have had to be loosened.
--   agent_site_photo           the only way the list is written, Tim only: add (once per key), credit, remove, used.
--   header-library, photos/    the photos themselves, in Tim's private library of Dunedin stock: only he can open them. One more folder he
--                              may add to; reading and removing there are his already (041).
--   site-public, share/sales-report.jpg   the finished picture, at one fixed public address. Three policies for that ONE name, because a
--                              replace in storage needs to add, find and change the file. No other new name can be written there.
-- Additive: one new column (an empty list), one new function, four new policies; no function, policy or grant that exists is changed. Undo:
-- point the report's page back at its own share.jpg first (build.py, SHARE_PICTURE = 0), then drop the function, the policies and the column.
alter table public.site_profile add column if not exists site_photos jsonb not null default '[]'::jsonb;
alter table public.site_profile drop constraint if exists site_profile_site_photos_check;
alter table public.site_profile add constraint site_profile_site_photos_check check (jsonb_typeof(site_photos) = 'array' and jsonb_array_length(site_photos) <= 60 and length(site_photos::text) <= 60000);

create or replace function public.agent_site_photo(p_op text, p_item jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare l jsonb; k uuid; cr text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_op is null or p_op not in ('add', 'credit', 'remove', 'used') then raise exception 'Not something a photo can do'; end if;
  begin k := nullif(p_item->>'key', '')::uuid; exception when others then raise exception 'Which photo?'; end;
  if k is null and p_op <> 'used' then raise exception 'Which photo?'; end if;   -- used with no key: the original picture was put back
  if p_op in ('add', 'credit') then
    cr := btrim(regexp_replace(regexp_replace(coalesce(p_item->>'credit', ''), '[[:cntrl:][:space:]]+', ' ', 'g'), '^ *photo *: *', '', 'i'));
    if cr = '' or length(cr) > 60 then raise exception 'Say who took the photo, in up to 60 letters'; end if;
  end if;
  select s.site_photos into l from public.site_profile s where s.id for update;
  if not found then raise exception 'The site settings aren''t there yet'; end if;
  if p_op = 'add' then
    if l @> jsonb_build_array(jsonb_build_object('key', k)) then return l; end if;   -- sent again after a lost answer: already there
    if jsonb_array_length(l) >= 60 then raise exception 'Your library holds 60 photos. Remove one first'; end if;
    if (select count(*) from storage.objects o where o.bucket_id = 'header-library' and o.name in ('photos/' || k || '.jpg', 'photos/' || k || '.thumb.jpg') and o.metadata->>'mimetype' = 'image/jpeg') <> 2 then
      raise exception 'The photo isn''t in storage yet. Try again';
    end if;
    l := jsonb_build_array(jsonb_build_object('key', k, 'credit', cr, 'name', left(regexp_replace(coalesce(p_item->>'name', ''), '[[:cntrl:]]', '', 'g'), 200),
      'width', case when coalesce(p_item->>'width', '') ~ '^[1-9]\d{0,4}$' then (p_item->>'width')::int end, 'height', case when coalesce(p_item->>'height', '') ~ '^[1-9]\d{0,4}$' then (p_item->>'height')::int end,
      'added_at', now(), 'used_at', null)) || l;
  else
    if p_op <> 'remove' and k is not null and not l @> jsonb_build_array(jsonb_build_object('key', k)) then raise exception 'That photo isn''t in your library'; end if;
    if p_op = 'used' and not exists (select 1 from storage.objects o where o.bucket_id = 'site-public' and o.name = 'share/sales-report.jpg' and o.metadata->>'mimetype' = 'image/jpeg') then
      raise exception 'The picture isn''t saved yet. Try again';
    end if;
    select coalesce(jsonb_agg(case when p_op = 'credit' and e->>'key' = k::text then e || jsonb_build_object('credit', cr)
        when p_op = 'used' then e || jsonb_build_object('used_at', case when e->>'key' = k::text then now() end) else e end order by n), '[]'::jsonb)
      into l from jsonb_array_elements(l) with ordinality as x(e, n) where not (p_op = 'remove' and e->>'key' = k::text);
  end if;
  update public.site_profile set site_photos = l where id;
  return l;
end $$;
revoke all on function public.agent_site_photo(text, jsonb) from public, anon;
grant execute on function public.agent_site_photo(text, jsonb) to authenticated;

drop policy if exists header_library_agent_add_photo on storage.objects;
create policy header_library_agent_add_photo on storage.objects for insert to authenticated with check (bucket_id = 'header-library' and public.is_agent() and name ~ '^photos/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}(\.thumb)?\.jpg$');
drop policy if exists site_public_share_add on storage.objects;
create policy site_public_share_add on storage.objects for insert to authenticated with check (bucket_id = 'site-public' and name = 'share/sales-report.jpg' and public.is_agent());
drop policy if exists site_public_share_update on storage.objects;
create policy site_public_share_update on storage.objects for update to authenticated using (bucket_id = 'site-public' and name = 'share/sales-report.jpg' and public.is_agent())
  with check (bucket_id = 'site-public' and name = 'share/sales-report.jpg' and public.is_agent());
drop policy if exists site_public_share_read on storage.objects;
create policy site_public_share_read on storage.objects for select to authenticated using (bucket_id = 'site-public' and name = 'share/sales-report.jpg' and public.is_agent());
