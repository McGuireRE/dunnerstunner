-- 080: photos on the appraisal: small previews, and where a photo came from (Tim, December 2026). The brief: onboarding/PHOTOS-PLAN.md.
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
-- policy, grant or trigger changes. Undo: the guard's old body, the old source check (once no row says 'library'), then drop the column.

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
       or (new.source is distinct from old.source and not (new.source = 'library' and old.source in ('upload', 'folder'))) then   -- 080: one way only
      raise exception 'Where a photo is kept, and what it is, can''t change';
    end if;
    if old.thumb_path is not null and new.thumb_path is distinct from old.thumb_path then raise exception 'Where a photo''s preview is kept can''t change'; end if;   -- 080
  else
    if new.path not like 'appraisals/' || new.appraisal_id::text || '/comps/%' or new.path like '%..%' then
      raise exception 'A photo must sit in its own appraisal''s folder';
    end if;
    if new.path like '%.thumb.jpg' then raise exception 'A preview isn''t a photo of its own'; end if;   -- 080
    select o.metadata into m from storage.objects o where o.bucket_id = 'appraisal-media' and o.name = new.path limit 1;
    if not found then raise exception 'The photo isn''t in storage yet. Try again'; end if;
    new.mime_type := m->>'mimetype';
    new.size_bytes := nullif(m->>'size', '')::bigint;
    if new.mime_type is null or new.mime_type not in ('image/jpeg', 'image/png', 'image/webp') then raise exception 'Photos must be JPEG, PNG or WebP'; end if;
  end if;
  -- 080: the preview, when one is filed (with the photo, or later on a draft): beside its photo, under the photo's own name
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
-- Additive: one new function. Undo: drop it.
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
  select m.id, m.path into ex from public.appraisal_media m where m.path = pth or (src = 'library' and nm <> '' and m.comp_id = p_comp and m.file_name = nm) order by (m.path = pth) desc limit 1;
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

-- SECTION 3 (one order per home, and select several) is added separately, by its own builder.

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
