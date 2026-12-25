-- Rollback test for migration 082 (photos on the appraisal). tests/photos-rollback.js puts the whole migration inside the block and writes
-- tests/photos-practice.sql: one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept: no column,
-- function or row. Lower case reads as expected; CAPITALS mean something was wrong; the first line counts them.
-- Written to run as the practice run on LIVE (whoever runs it there once Tim says so, never the builder) as well as on the local stand-in
-- (tests/photos-standin.sql says how). It reads what is stored only to show that nothing stored changes, and writes invented rows of its
-- own (every street and suburb marked Rb), all undone by the final raise. It prints counts and true or false only. Nothing is emailed, no
-- file is touched: the storage rows it writes are records with no file behind them, and go with the raise.
-- A later part of the bundle adds its checks above the last section ("what must not have changed").
do $t$
declare out text := ''; r text; n int; bad int; t0 timestamptz := clock_timestamp(); td date := (now() at time zone 'Pacific/Auckland')::date;
  agent text; j jsonb; e jsonb; item jsonb; k1 uuid := gen_random_uuid(); k2 uuid := gen_random_uuid(); k3 uuid := gen_random_uuid(); k4 uuid := gen_random_uuid(); k5 uuid := gen_random_uuid();
  p1 uuid; p2 uuid; ad uuid; ab uuid; asn uuid; av uuid; c1 uuid; c2 uuid; cb uuid; cs uuid; cv uuid; sale uuid; home uuid; base text; pb text; ps text; m1 uuid; m2 uuid; mlib uuid; mown uuid; mfs uuid; mver uuid; msn uuid; mfirst uuid;
  sent_before text; draft_n int; lib_n int; others_before text; grants_before text; pol_before text; trg_before text; acl_before text;
  hexname text := 'reinz_10000001_' || md5('rb-photo') || '.jpg';
  hq uuid; h2 uuid; h3 uuid; h4 uuid; qq uuid[] := '{}'; w uuid[] := '{}'; z uuid[] := '{}'; oq uuid; np uuid; gp uuid; prv uuid; pp uuid; d1 uuid; d2 uuid; d3 uuid; dsn uuid; cm uuid; cc uuid; mm uuid[] := '{}'; i int; t timestamptz; ev_n int; ids uuid[]; stamps text; sent3 text; owner text;   -- section 3
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.guard_appraisal_media'::regproc) <> '1c297e9392025659553eb2f5e3f4d280' then
    raise exception 'STOPPED: guard_appraisal_media is not the body 082 was written from, so nothing was run'; end if;
  if (select string_agg(md5(prosrc), ',' order by proname) from pg_proc where oid in ('public.guard_property_document'::regproc, 'public.vendor_repo_list'::regproc)) <> '452e050ac25cb7941a10eae164cf1562,f73da76afe3d7781ca14953581c7d65b' then
    raise exception 'STOPPED: guard_property_document or vendor_repo_list is not the body 082 was written from, so nothing was run'; end if;

  -- ── before 082: photos filed the old way, on drafts and on a sent appraisal ──
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into p1;
  insert into public.properties (address) values ('11 Rbhome Street, Rbvale') returning id into p2;
  insert into public.appraisal_views (property_id, title, address, status) values (p1, 'RB draft', '9 Rbhome Street, Rbvale', 'draft') returning id into ad;
  insert into public.appraisal_views (property_id, title, address, status) values (p2, 'RB other draft', '11 Rbhome Street, Rbvale', 'draft') returning id into ab;
  insert into public.appraisal_views (property_id, title, address, status) values (p1, 'RB sent', '9 Rbhome Street, Rbvale', 'draft') returning id into asn;
  insert into public.appraisal_views (property_id, title, address, status) values (p1, 'RB updated', '9 Rbhome Street, Rbvale', 'draft') returning id into av;
  insert into public.market_sales (suburb, sold_on, price, address, photos) values ('Rbvale', td - 40, 510000, '12 Rbsample Street', jsonb_build_array(jsonb_build_object('path', 'sales/reinz/10000001/' || md5('rb-photo') || '.jpg', 'position', 1))) returning id into sale;
  insert into public.for_sale_homes (address, suburb, listed_on) values ('8 Rbplace Place', 'Rbvale', td - 20) returning id into home;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, sale_id) values (ad, 1, 'sold', '12 Rbsample Street', 'Rbvale', 510000, td - 40, sale) returning id into c1;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, listed_on, for_sale_id) values (ad, 2, 'listed', '8 Rbplace Place', 'Rbvale', td - 20, home) returning id into c2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, listed_on, for_sale_id) values (ab, 1, 'listed', '8 Rbplace Place', 'Rbvale', td - 20, home) returning id into cb;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, listed_on, for_sale_id) values (av, 1, 'listed', '8 Rbplace Place', 'Rbvale', td - 20, home) returning id into cv;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, sale_id) values (asn, 1, 'sold', '12 Rbsample Street', 'Rbvale', 510000, td - 40, sale) returning id into cs;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id, made_by) values (av, asn, asn, 'rb-agent@example.com');
  -- a library photo and one of Tim's own on the draft; the listed home's photo, first on ad, copied to ab through the list, and to av as an updated version
  base := 'appraisals/' || ad || '/comps/' || c1 || '/' || k1; pb := '/' || k3 || '.jpg';
  insert into storage.objects (bucket_id, name, metadata) select 'appraisal-media', x, '{"mimetype":"image/jpeg","size":"400000"}'::jsonb from unnest(array[base || '.jpg', 'appraisals/' || ad || '/comps/' || c1 || '/' || k2 || '.png',
    'appraisals/' || ad || '/comps/' || c2 || pb, 'appraisals/' || ab || '/comps/' || cb || pb, 'appraisals/' || av || '/comps/' || cv || pb, 'appraisals/' || asn || '/comps/' || cs || '/' || k4 || '.jpg']) x;
  insert into public.appraisal_media (appraisal_id, comp_id, path, file_name, position) values (ad, c1, base || '.jpg', hexname, 1) returning id into mlib;
  insert into public.appraisal_media (appraisal_id, comp_id, path, file_name, position) values (ad, c1, 'appraisals/' || ad || '/comps/' || c1 || '/' || k2 || '.png', 'kitchen.png', 2) returning id into mown;
  insert into public.appraisal_media (appraisal_id, comp_id, path, file_name, position, created_at) values (ad, c2, 'appraisals/' || ad || '/comps/' || c2 || pb, 'front.jpg', 1, now() - interval '3 days') returning id into mfirst;
  insert into public.appraisal_media (appraisal_id, comp_id, path, file_name, position, created_at) values (ab, cb, 'appraisals/' || ab || '/comps/' || cb || pb, 'front.jpg', 1, now() - interval '2 days') returning id into mfs;
  insert into public.appraisal_media (appraisal_id, comp_id, path, file_name, position, created_at) values (av, cv, 'appraisals/' || av || '/comps/' || cv || pb, 'front.jpg', 1, now() - interval '1 day') returning id into mver;
  ps := 'appraisals/' || asn || '/comps/' || cs || '/' || k4;
  insert into public.appraisal_media (appraisal_id, comp_id, path, file_name, position) values (asn, cs, ps || '.jpg', hexname, 1) returning id into msn;
  perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = asn; perform set_config('app.appraisal_send', '', true);

  -- section 3: homes with their photos as before 082. hq: five photos, two drafts with orders of their own (d2 saved last); h2: photos chosen on a
  -- sent appraisal only; h3: three photos, never ordered; h4: another home
  insert into public.properties (address) values ('21 Rbhome Street, Rbvale') returning id into hq; insert into public.properties (address) values ('23 Rbhome Street, Rbvale') returning id into h2;
  insert into public.properties (address) values ('25 Rbhome Street, Rbvale') returning id into h3; insert into public.properties (address) values ('27 Rbhome Street, Rbvale') returning id into h4;
  for i in 1..5 loop
    insert into public.property_documents (property_id, kind, name, path, bucket, source, mime_type, taken_at, room) values (hq, 'Photo', 'rb' || i || '.jpg', 'properties/' || hq || '/photos/rb' || i || '.jpg', 'property-files', 'uploaded', 'image/jpeg', now() - (10 - i) * interval '1 day', 'Kitchen') returning id into pp; qq := qq || pp;
    if i < 4 then insert into public.property_documents (property_id, kind, name, path, bucket, source, mime_type, taken_at) values (h2, 'Photo', 'rb' || i || '.jpg', 'properties/' || h2 || '/photos/rb' || i || '.jpg', 'property-files', 'uploaded', 'image/jpeg', now() - (10 - i) * interval '1 day') returning id into pp; w := w || pp;
      insert into public.property_documents (property_id, kind, name, path, bucket, source, mime_type, taken_at) values (h3, 'Photo', 'rb' || i || '.jpg', 'properties/' || h3 || '/photos/rb' || i || '.jpg', 'property-files', 'uploaded', 'image/jpeg', now() - (10 - i) * interval '1 day') returning id into pp; z := z || pp; end if;
  end loop;
  insert into public.property_documents (property_id, kind, name, path, bucket, source, mime_type) values (h4, 'Photo', 'rb.jpg', 'properties/' || h4 || '/photos/rb.jpg', 'property-files', 'uploaded', 'image/jpeg') returning id into oq;
  insert into public.appraisal_views (property_id, title, address, status, setup, sections, updated_at) values (hq, 'RB older draft', '21 Rbhome Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'home', jsonb_build_object('on', true, 'photos', jsonb_build_array(qq[3], qq[1]))), '[]', now() - interval '3 days') returning id into d1;
  insert into public.appraisal_views (property_id, title, address, status, setup, sections, updated_at) values (hq, 'RB newer draft', '21 Rbhome Street, Rbvale', 'ready', jsonb_build_object('v', 1, 'home', jsonb_build_object('on', true, 'photos', jsonb_build_array(qq[4], qq[2], qq[1]))),
    jsonb_build_array(jsonb_build_object('type', 'heading', 'text', 'Rb'), jsonb_build_object('type', 'home', 'label', 'x', 'photos', jsonb_build_array(qq[4], qq[2], qq[1]))), now() - interval '1 day') returning id into d2;
  insert into public.appraisal_views (property_id, title, address, status, setup, sections) values (h2, 'RB sent with photos', '23 Rbhome Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'home', jsonb_build_object('photos', jsonb_build_array(w[2], w[1]))),
    jsonb_build_array(jsonb_build_object('type', 'home', 'photos', jsonb_build_array(w[2], w[1])))) returning id into dsn;
  insert into public.appraisal_views (property_id, title, address, status, setup) values (h3, 'RB draft, no order', '25 Rbhome Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'home', jsonb_build_object('photos', '[]'::jsonb))) returning id into d3;
  perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = dsn; perform set_config('app.appraisal_send', '', true);
  select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) into sent3 from public.appraisal_views v where v.status = 'sent';
  select md5(string_agg(d.updated_at::text, '|' order by d.id)) into stamps from public.property_documents d; select count(*) into ev_n from public.property_document_events;

  select md5(coalesce(string_agg((to_jsonb(m) - 'thumb_path')::text, '|' order by m.id), '')) into sent_before from public.appraisal_media m join public.appraisal_views v on v.id = m.appraisal_id where v.status = 'sent';
  select md5(coalesce(string_agg(p.oid::regprocedure::text || md5(pg_get_functiondef(p.oid)), ',' order by p.oid), '')) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('guard_appraisal_media', 'guard_property_document', 'vendor_repo_list');
  select md5(coalesce(string_agg(q.grantee || ':' || q.table_name || ':' || q.privilege_type, ',' order by q.grantee, q.table_name, q.privilege_type), '')) into grants_before from information_schema.role_table_grants q where q.table_schema in ('public', 'storage');
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid) || tgenabled::text, ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select string_agg(coalesce(proacl::text, '') || prosecdef::text || provolatile::text || coalesce(proconfig::text, '') || proowner::text, '|' order by proname) into acl_before from pg_proc where oid in ('public.guard_appraisal_media'::regproc, 'public.guard_property_document'::regproc, 'public.vendor_repo_list'::regproc);

  set local lock_timeout = '5s';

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
  if new.thumb_path is not null and (tg_op = 'INSERT' or old.thumb_path is null) then
    if new.thumb_path is distinct from regexp_replace(new.path, '\.[^./]*$', '') || '.thumb.jpg' then raise exception 'A preview is stored beside its photo'; end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'appraisal-media' and o.name = new.thumb_path and o.metadata->>'mimetype' = 'image/jpeg') then
      raise exception 'The preview isn''t in storage yet. Try again';
    end if;
  end if;
  return new;
end $$;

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

create or replace function public.home_photo_list(p_property uuid) returns uuid[] language sql stable security definer set search_path = public as $$
  with home as materialized (select h.* from public.home_photo_order(p_property) h),
    lists as (select v.id, v.status, v.updated_at, e.i, h.id doc
        from public.appraisal_views v cross join lateral jsonb_array_elements_text(case when jsonb_typeof(v.setup->'home'->'photos') = 'array' then v.setup->'home'->'photos' else '[]'::jsonb end) with ordinality as e(x, i)
          join home h on h.id::text = e.x
       where v.property_id = p_property and not exists (select 1 from home x where x.live and x.placed) and not exists (select 1 from public.record_shelf r where r.kind = 'appraisal' and r.record_id = v.id and r.state = 'removed')),
    chosen as (select l.doc, min(l.i) i from lists l where l.id = (select q.id from lists q order by (q.status = 'sent'), q.updated_at desc, q.id limit 1) group by l.doc)
  select array_agg(h.id order by c.i nulls last, h.n) from home h left join chosen c on c.doc = h.id;
$$;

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
  perform set_config('app.photo_order', 'on', true);
  with was as (select h.id, h.live, h.n, max(case when h.live then h.n end) over (order by h.n) after_n from public.home_photo_order(p_property) h),
    sent as (select u.id, min(u.i) i from unnest(p_ids) with ordinality as u(id, i) group by u.id),
    live as (select w.id, w.n, row_number() over (order by s.i nulls last, w.n) r from was w left join sent s on s.id = w.id where w.live),
    final as (select w.id, row_number() over (order by case when w.live then l.r else coalesce(b.r, 0) end, w.live desc, w.n) p from was w left join live l on l.id = w.id left join live b on b.n = w.after_n)
  update public.property_documents d set position = f.p from final f where d.id = f.id and d.position is distinct from f.p;
  perform set_config('app.photo_order', '', true);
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
  select v.status into st from public.appraisal_views v where v.id = p_appraisal for share;
  if st is null then raise exception 'Appraisal not found'; end if;
  if st = 'sent' then raise exception 'This appraisal has been sent, and a sent copy never changes'; end if;
  perform 1 from public.appraisal_comps c where c.id = p_comp and c.appraisal_id = p_appraisal for update;
  if not found then raise exception 'That comparable isn''t on this appraisal'; end if;
  if not exists (select 1 from public.appraisal_media m where m.comp_id = p_comp and m.id = any (p_ids)) then raise exception 'None of those photos is on this comparable now. Open the page again'; end if;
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
  update public.appraisal_views v set setup = v.setup, sections = v.sections
   where v.status <> 'sent' and v.property_id is not null
     and public.appraisal_photos_sorted(v.property_id, v.setup, v.sections) is distinct from jsonb_build_object('setup', v.setup, 'sections', v.sections);
end $carry$;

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

  out := out || E'\n0 it gives up after 5 seconds rather than hold up other work: ' || case when current_setting('lock_timeout') = '5s' then 'yes' else 'NO' end;

  -- ── section 1: previews, and where a photo came from ──
  out := out || E'\n1 the sent rows are as they were: ' || case when sent_before = (select md5(coalesce(string_agg((to_jsonb(m) - 'thumb_path')::text, '|' order by m.id), '')) from public.appraisal_media m join public.appraisal_views v on v.id = m.appraisal_id where v.status = 'sent') then 'yes' else 'NO' end
    || ', with no preview on any: ' || case when not exists (select 1 from public.appraisal_media m join public.appraisal_views v on v.id = m.appraisal_id where v.status = 'sent' and m.thumb_path is not null) then 'yes' else 'NO' end;
  out := out || E'\n2 marked: the library photo by its name ' || case when (select source from public.appraisal_media where id = mlib) = 'library' then 'yes' else 'NO' end
    || ', the copy through the For-sale list ' || case when (select source from public.appraisal_media where id = mfs) = 'library' then 'yes' else 'NO' end
    || '; not marked: his own ' || case when (select source from public.appraisal_media where id = mown) = 'upload' then 'yes' else 'NO' end
    || ', the first of the home for sale ' || case when (select source from public.appraisal_media where id = mfirst) = 'upload' then 'yes' else 'NO' end
    || ', an updated version''s copy ' || case when (select source from public.appraisal_media where id = mver) = 'upload' then 'yes' else 'NO' end
    || ', the same name on a sent one ' || case when (select source from public.appraisal_media where id = msn) = 'upload' then 'yes' else 'NO' end;

  -- as Tim, signed in, through the table's own grants and policy
  agent := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '00000000-0000-4000-8000-0000000000e4', 'role', 'authenticated')::text;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  out := out || E'\n3 a preview not in storage yet:';
  begin update public.appraisal_media set thumb_path = base || '.thumb.jpg' where id = mlib; out := out || ' FILED'; exception when others then out := out || ' refused (' || sqlerrm || ')'; end;
  execute 'reset role';
  insert into storage.objects (bucket_id, name, metadata) values ('appraisal-media', base || '.thumb.jpg', '{"mimetype":"image/jpeg","size":"9000"}'), ('appraisal-media', 'appraisals/' || ad || '/comps/' || c2 || '/' || k1 || '.thumb.jpg', '{"mimetype":"image/jpeg","size":"9000"}'),
    ('appraisal-media', ps || '.thumb.jpg', '{"mimetype":"image/jpeg","size":"9000"}'), ('appraisal-media', 'appraisals/' || ad || '/comps/' || c1 || '/' || k2 || '.thumb.jpg', '{"mimetype":"image/png","size":"9000"}'),
    ('appraisal-media', 'appraisals/' || ad || '/comps/' || c1 || '/' || k5 || '.jpg', '{"mimetype":"image/jpeg","size":"400000"}'), ('appraisal-media', 'appraisals/' || ad || '/comps/' || c1 || '/' || k5 || '.thumb.jpg', '{"mimetype":"image/jpeg","size":"9000"}');
  execute 'set local role authenticated';
  foreach r in array array['appraisals/' || ad || '/comps/' || c2 || '/' || k1 || '.thumb.jpg', base || '.jpg', base || '.thumb.png', '../' || base || '.thumb.jpg', ps || '.thumb.jpg'] loop
    begin update public.appraisal_media set thumb_path = r where id = mlib; out := out || E'\n4 ANOTHER PLACE WAS TAKEN'; exception when others then if sqlerrm <> 'A preview is stored beside its photo' then out := out || E'\n4 OTHER: ' || sqlerrm; end if; end;
  end loop;
  out := out || E'\n4 a preview anywhere but beside its photo: refused five ways';
  begin update public.appraisal_media set thumb_path = 'appraisals/' || ad || '/comps/' || c1 || '/' || k2 || '.thumb.jpg' where id = mown; out := out || E'\n5 A PNG PREVIEW WAS TAKEN'; exception when others then out := out || E'\n5 a preview that isn''t a JPEG: refused'; end;
  update public.appraisal_media set thumb_path = base || '.thumb.jpg' where id = mlib and thumb_path is null; get diagnostics n = row_count;
  out := out || E'\n6 the preview beside its photo: filed ' || case when n = 1 then 'yes' else 'NO' end;
  begin update public.appraisal_media set thumb_path = null where id = mlib; out := out || ', THEN CLEARED'; exception when others then out := out || ', then kept (' || sqlerrm || ')'; end;
  update public.appraisal_media set position = 7 where id = mlib; out := out || ', and the photo still moves ' || case when (select position = 7 and thumb_path is not null from public.appraisal_media where id = mlib) then 'yes' else 'NO' end;
  begin update public.appraisal_media set thumb_path = ps || '.thumb.jpg' where id = msn; get diagnostics n = row_count; out := out || E'\n7 A SENT PHOTO TOOK A PREVIEW (' || n || ')'; exception when others then out := out || E'\n7 a preview on a sent photo: refused (' || sqlerrm || ')'; end;
  begin insert into public.appraisal_media (appraisal_id, comp_id, path, file_name) values (ad, c1, 'appraisals/' || ad || '/comps/' || c1 || '/' || k5 || '.thumb.jpg', 'x.jpg'); out := out || E'\n8 A PREVIEW WAS FILED AS A PHOTO'; exception when others then out := out || E'\n8 a preview filed as a photo: refused'; end;
  begin insert into public.appraisal_media (appraisal_id, comp_id, path, thumb_path, file_name) values (ad, c1, 'appraisals/' || ad || '/comps/' || c1 || '/' || k5 || '.jpg', base || '.thumb.jpg', 'x.jpg'); out := out || E'\n9 A NEW PHOTO TOOK ANOTHER''S PREVIEW'; exception when others then out := out || E'\n9 a new photo with another photo''s preview: refused'; end;
  insert into public.appraisal_media (appraisal_id, comp_id, path, thumb_path, file_name, source) values (ad, c1, 'appraisals/' || ad || '/comps/' || c1 || '/' || k5 || '.jpg', 'appraisals/' || ad || '/comps/' || c1 || '/' || k5 || '.thumb.jpg', 'new.jpg', 'library') returning id into m1;
  out := out || ', with its own: filed ' || case when (select source = 'library' and size_bytes = 400000 and thumb_path like '%.thumb.jpg' from public.appraisal_media where id = m1) then 'yes' else 'NO' end;
  begin update public.appraisal_media set source = 'upload' where id = m1; out := out || E'\n10 A LIBRARY PHOTO WAS UNMARKED'; exception when others then out := out || E'\n10 a library photo unmarked: refused'; end;
  begin update public.appraisal_media set source = 'folder' where id = mown; out := out || ', UPLOAD BECAME FOLDER'; exception when others then out := out || ', any other change of where it came from: refused'; end;
  begin update public.appraisal_media set source = 'library' where id = msn; out := out || ', A SENT ONE WAS MARKED'; exception when others then out := out || ', marking a sent one: refused'; end;
  begin update public.appraisal_media set path = base || '2.jpg' where id = mlib; out := out || ', A PATH CHANGED'; exception when others then out := out || ', a path change: still refused'; end;
  begin insert into public.appraisal_media (appraisal_id, comp_id, path, file_name, source) values (ad, c1, 'appraisals/' || ad || '/comps/' || c1 || '/' || k5 || '.jpg', 'x.jpg', 'somewhere'); out := out || ', ANY SOURCE TAKEN'; exception when others then out := out || ', an unknown source: refused'; end;
  -- someone who isn't Tim
  perform set_config('request.jwt.claims', '{"email":"rb-someone@example.com","sub":"00000000-0000-4000-8000-0000000000e5","role":"authenticated"}', true);
  select count(*) into n from public.appraisal_media; out := out || E'\n11 someone else sees ' || case when n = 0 then 'no photos' else n || ' PHOTOS' end;
  update public.appraisal_media set thumb_path = 'x' where id = mown; get diagnostics n = row_count; out := out || case when n = 0 then ', changes none' else ', CHANGES SOME' end;
  execute 'reset role'; perform set_config('request.jwt.claims', '', true);

  -- ── section 2: one photo filed from the phone's queue, once ──
  perform set_config('request.jwt.claims', agent, true); execute 'reset role';
  insert into storage.objects (bucket_id, name, metadata) select 'appraisal-media', 'appraisals/' || ad || '/comps/' || c2 || '/' || x || y, '{"mimetype":"image/jpeg","size":"300000"}'::jsonb from unnest(array[k1, k2, k4, k5]) x, unnest(array['.jpg', '.thumb.jpg']) y
    where not exists (select 1 from storage.objects o where o.bucket_id = 'appraisal-media' and o.name = 'appraisals/' || ad || '/comps/' || c2 || '/' || x || y);
  execute 'set local role authenticated'; base := 'appraisals/' || ad || '/comps/' || c2 || '/';
  item := jsonb_build_object('key', k1, 'path', base || k1 || '.jpg', 'thumb_path', base || k1 || '.thumb.jpg', 'name', 'queued.jpg', 'mime_type', 'image/jpeg', 'size_bytes', 300000, 'width', 1920, 'height', 1280, 'source', 'upload');
  j := public.agent_appraisal_photo_add(ad, c2, item);
  out := out || E'\n20 filed from the queue: ' || case when not (j->>'existing')::boolean and (select position = 2 and width = 1920 and source = 'upload' and thumb_path is not null and created_by <> '' from public.appraisal_media where id = (j->>'id')::uuid) then 'yes, after the others' else 'NO ' || j::text end;
  e := public.agent_appraisal_photo_add(ad, c2, item);
  out := out || '; sent again: ' || case when (e->>'existing')::boolean and e->>'id' = j->>'id' and (select count(*) from public.appraisal_media where comp_id = c2) = 2 then 'the same row, nothing added' else 'A SECOND ROW' end;
  j := public.agent_appraisal_photo_add(ad, c2, item || jsonb_build_object('key', k2, 'path', base || k2 || '.jpg', 'thumb_path', '', 'name', hexname, 'source', 'library'));
  e := public.agent_appraisal_photo_add(ad, c2, item || jsonb_build_object('key', k4, 'path', base || k4 || '.jpg', 'thumb_path', base || k4 || '.thumb.jpg', 'name', hexname, 'source', 'library'));
  out := out || E'\n21 a library photo brought twice: ' || case when e->>'id' = j->>'id' and (e->>'existing')::boolean and e->>'path' = base || k2 || '.jpg' then 'the one there, named' else 'TWICE' end;
  e := public.agent_appraisal_photo_add(ad, c2, item || jsonb_build_object('key', k4, 'path', base || k4 || '.jpg', 'thumb_path', base || k4 || '.thumb.jpg', 'name', hexname, 'source', 'upload'));
  out := out || ', and added by hand ' || case when e->>'id' = j->>'id' and (e->>'existing')::boolean then 'the same' else 'TWICE' end;
  out := out || E'\n22 refused:'; n := 0;
  foreach e in array array[item || jsonb_build_object('key', k5), item || jsonb_build_object('key', k5, 'path', 'appraisals/' || ad || '/comps/' || c1 || '/' || k5 || '.jpg'), item || jsonb_build_object('key', 'x'), item || jsonb_build_object('key', k5, 'path', base || k5 || '.jpg', 'size_bytes', 5),
      item || jsonb_build_object('key', k5, 'path', base || k5 || '.jpg', 'source', 'url'), item || jsonb_build_object('key', k5, 'path', base || k5 || '.jpg'), item || jsonb_build_object('key', k3, 'path', base || k3 || '.png', 'thumb_path', '', 'mime_type', 'image/png'), '[]'::jsonb] loop
    begin perform public.agent_appraisal_photo_add(ad, c2, e); out := out || ' TAKEN(' || n || ')'; exception when others then n := n + 1; end;
  end loop;
  out := out || ' ' || n || ' of 8 wrong ones (another key''s file, another comparable''s, no key, another size, a listing''s, another''s preview, not in storage, not an item)';
  begin perform public.agent_appraisal_photo_add(ad, cb, item || jsonb_build_object('key', k5, 'path', 'appraisals/' || ad || '/comps/' || cb || '/' || k5 || '.jpg')); out := out || ', ANOTHER APPRAISAL''S COMPARABLE TAKEN'; exception when others then out := out || ', another appraisal''s comparable (' || sqlerrm || ')'; end;
  begin perform public.agent_appraisal_photo_add(asn, cs, item || jsonb_build_object('key', k5, 'path', 'appraisals/' || asn || '/comps/' || cs || '/' || k5 || '.jpg')); out := out || ', A SENT ONE TOOK A PHOTO'; exception when others then out := out || ', a sent one (' || sqlerrm || ')'; end;
  e := public.agent_appraisal_photo_add(asn, cs, jsonb_build_object('key', k4, 'path', ps || '.jpg'));
  out := out || E'\n23 one filed before the appraisal was sent, its answer lost: ' || case when (e->>'existing')::boolean then 'answered as filed' else 'NO' end;
  perform set_config('request.jwt.claims', '{"email":"rb-someone@example.com","sub":"00000000-0000-4000-8000-0000000000e5","role":"authenticated"}', true);
  begin perform public.agent_appraisal_photo_add(ad, c2, item); out := out || E'\n24 SOMEONE ELSE FILED ONE'; exception when others then out := out || E'\n24 someone else: refused (' || sqlerrm || ')'; end;
  execute 'reset role'; perform set_config('request.jwt.claims', '', true);
  out := out || ', and anon can''t call it: ' || case when not has_function_privilege('anon', 'public.agent_appraisal_photo_add(uuid,uuid,jsonb)', 'execute') and has_function_privilege('authenticated', 'public.agent_appraisal_photo_add(uuid,uuid,jsonb)', 'execute') then 'yes' else 'NO' end;

  -- ── section 3: one order per home, a comparable's order, several at once ──
  select array_agg(h.id order by h.n) into ids from public.home_photo_order(hq) h;
  out := out || E'\n30 carried across once: the draft saved last wins ' || case when ids = array[qq[4], qq[2], qq[1], qq[3], qq[5]] and (select count(position) = 3 from public.property_documents where property_id = hq) then 'yes, the rest in the order taken' else 'NO' end
    || '; the older draft follows ' || case when (select setup->'home'->'photos' = jsonb_build_array(qq[1], qq[3]) from public.appraisal_views where id = d1) then 'yes' else 'NO' end
    || '; a home with only a sent one takes its order ' || case when (select array_agg(h.id order by h.n) from public.home_photo_order(h2) h) = array[w[2], w[1], w[3]] then 'yes' else 'NO' end
    || '; a home never ordered is left so ' || case when not exists (select 1 from public.property_documents where property_id = h3 and position is not null) then 'yes' else 'NO' end;
  out := out || E'\n31 no event written ' || case when ev_n = (select count(*) from public.property_document_events) then 'yes' else 'NO' end || ', no file''s last change moved ' || case when stamps = (select md5(string_agg(d.updated_at::text, '|' order by d.id)) from public.property_documents d) then 'yes' else 'NO' end;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  -- a page out of date: a photo named twice, one of another home, one that isn't there, and two it doesn't know of
  j := public.agent_photo_order_save(hq, array[qq[5], oq, qq[1], qq[5], gen_random_uuid(), qq[4]]);
  out := out || E'\n32 an order from a page out of date: ' || case when j->'ids' = to_jsonb(array[qq[5], qq[1], qq[4], qq[2], qq[3]]) then 'as sent, then the rest as they were' else 'WRONG ' || (j->'ids')::text end
    || '; drafts re-ordered ' || case when (j->>'appraisals')::int = 1 and (select setup->'home'->'photos' = jsonb_build_array(qq[1], qq[4], qq[2]) and sections->1->'photos' = jsonb_build_array(qq[1], qq[4], qq[2]) and sections->0->>'text' = 'Rb' and sections->1->>'label' = 'x' and setup->'home'->'on' = 'true' from public.appraisal_views where id = d2)
      and (select setup->'home'->'photos' = jsonb_build_array(qq[1], qq[3]) from public.appraisal_views where id = d1) then 'yes, the same photos on each' else 'NO' end
    || '; the other home left alone ' || case when (select position is null from public.property_documents where id = oq) then 'yes' else 'NO' end;
  -- a Sections screen open elsewhere saves the order it knew, with a removed photo, one that never was, a mark that isn't an id, and a photo twice
  np := gen_random_uuid();
  perform public.agent_repo_archive(qq[4], true);
  perform public.agent_appraisal_save(d2, jsonb_build_object('v', 1, 'home', jsonb_build_object('on', true, 'photos', jsonb_build_array(np, qq[2], qq[4], 7, qq[1], qq[2]))), null, jsonb_build_array(jsonb_build_object('type', 'home', 'photos', jsonb_build_array(qq[2], qq[4], qq[1]))), null, null, null, null);
  out := out || E'\n33 an older order saved after it: ' || case when (select setup->'home'->'photos' = jsonb_build_array(qq[1], qq[4], qq[2], qq[2], np, 7) and sections->0->'photos' = jsonb_build_array(qq[1], qq[4], qq[2]) from public.appraisal_views where id = d2) then 'put back in the home''s order, nothing lost or added' else 'NOT PUT RIGHT ' || (select (setup->'home'->'photos')::text from public.appraisal_views where id = d2) end;
  perform public.agent_appraisal_save(d3, jsonb_build_object('v', 1, 'home', jsonb_build_object('photos', jsonb_build_array(z[3], z[1]))), null, null, null, null, null, null);
  out := out || '; on a home with no order set a list stays as saved ' || case when (select setup->'home'->'photos' = jsonb_build_array(z[3], z[1]) from public.appraisal_views where id = d3) then 'yes' else 'NO' end;
  -- the place number can't be set any other way
  n := 0;
  begin update public.property_documents set position = 1 where id = qq[2]; out := out || E'\n34 A PLACE WAS SET BY HAND'; exception when others then n := n + 1; end;
  begin update public.property_documents set position = null where id = qq[2]; out := out || E'\n34 A PLACE WAS CLEARED BY HAND'; exception when others then n := n + 1; end;
  begin insert into public.property_documents (property_id, kind, name, path, bucket, source, position) values (hq, 'Photo', 'x', 'properties/' || hq || '/photos/x.jpg', 'property-files', 'uploaded', 1); out := out || E'\n34 A PHOTO CAME WITH A PLACE'; exception when others then n := n + 1; end;
  out := out || E'\n34 a place set, cleared, or brought in by hand, though signed in as Tim: refused ' || n || ' of 3';
  execute 'reset role'; perform set_config('app.photo_order', 'on', true);
  insert into public.property_documents (property_id, kind, name, path, bucket, source) values (hq, 'Agency agreement', 'rb signed', 'agreements/rb.pdf', 'private', 'generated') returning id into gp;
  insert into public.crm_contacts (display_name) values ('Rb Person') returning id into cc;
  insert into public.property_documents (contact_id, kind, name, path, bucket, source) values (cc, 'Photo', 'rb', 'people/' || cc || '/photos/rb.jpg', 'property-files', 'uploaded') returning id into pp;
  n := 0; begin update public.property_documents set position = 1 where id = gp; out := out || ', A SIGNED RECORD TOOK A PLACE'; exception when others then n := n + 1; end;
  begin update public.property_documents set position = 1 where id = pp; out := out || ', A PERSON''S FILE TOOK A PLACE'; exception when others then n := n + 1; end;
  perform set_config('app.photo_order', '', true); out := out || '; a signed record and a person''s file never: refused ' || n || ' of 2';
  execute 'set local role authenticated';
  -- order now: 5, 1, (4 removed), 2, 3. Remove 1 and 2, order the rest, bring them back
  j := public.agent_photos_do(hq, array[qq[1], qq[2]], 'remove'); j := public.agent_photo_order_save(hq, array[qq[3], qq[5]]);
  e := public.agent_photos_do(hq, array[qq[2], qq[1]], 'restore');
  execute 'reset role'; select array_agg(h.id order by h.n) filter (where h.live) into ids from public.home_photo_order(hq) h; execute 'set local role authenticated';
  out := out || E'\n35 removed, the rest moved, then back: ' || case when ids = array[qq[3], qq[5], qq[1], qq[2]] and (e->>'n')::int = 2 then 'each after the photo it followed' else 'WRONG ' || ids::text end;
  j := public.agent_photos_do(hq, array[qq[1], qq[3]], 'remove'); j := public.agent_photos_do(hq, array[qq[1], qq[3]], 'restore');
  execute 'reset role'; 
  out := out || '; removed and undone straight away: ' || case when ids = (select array_agg(h.id order by h.n) filter (where h.live) from public.home_photo_order(hq) h) then 'the places they had' else 'MOVED' end; execute 'set local role authenticated';
  -- several at once: one that can't be, and nothing is done to any
  execute 'reset role'; insert into public.property_documents (property_id, kind, name, path, bucket, source) values (hq, 'Photo', 'rb dropped.jpg', 'dropped/rb.jpg', 'private', 'dropped') returning id into prv; select count(*) into ev_n from public.property_document_events; execute 'set local role authenticated';
  out := out || E'\n36 sharing three with one that can''t be: ';
  begin j := public.agent_photos_do(hq, array[qq[1], prv, qq[2]], 'share'); out := out || 'SHARED'; exception when others then out := out || 'refused (' || replace(sqlerrm, 'rb dropped.jpg', 'its name') || ')'; end;
  out := out || ', none shared ' || case when not exists (select 1 from public.property_documents where property_id = hq and shared_at is not null) and ev_n = (select count(*) from public.property_document_events) then 'yes' else 'NO' end;
  n := 0;
  begin j := public.agent_photos_do(hq, array[qq[1], oq], 'room', 'Garage'); out := out || ' ANOTHER HOME''S TAKEN'; exception when others then n := n + 1; end;
  begin j := public.agent_photos_do(hq, array[qq[1], gp], 'remove'); out := out || ' A SIGNED RECORD TAKEN'; exception when others then n := n + 1; end;
  begin j := public.agent_photos_do(hq, array[qq[1], qq[4]], 'share'); out := out || ' A REMOVED ONE TAKEN'; exception when others then n := n + 1; end;
  begin j := public.agent_photos_do(hq, '{}', 'remove'); out := out || ' NONE TAKEN'; exception when others then n := n + 1; end;
  begin j := public.agent_photos_do(hq, array[qq[1]], 'delete'); out := out || ' ANY WORD TAKEN'; exception when others then n := n + 1; end;
  out := out || '; another home''s, a signed record, a removed one, none, an unknown word: refused ' || n || ' of 5, room kept ' || case when (select room = 'Kitchen' and archived_at is null from public.property_documents where id = qq[1]) then 'yes' else 'NO' end;
  j := public.agent_photos_do(hq, array[qq[1], qq[2]], 'room', 'Garage'); e := public.agent_photos_do(hq, array[qq[1], qq[2]], 'share');
  execute 'reset role'; 
  out := out || E'\n37 moved to a room and shared, two at once: ' || case when (select count(*) from public.property_documents where property_id = hq and room = 'Garage' and shared_at is not null) = 2 and (select array_agg(h.id order by h.n) filter (where h.live and h.id <> prv) from public.home_photo_order(hq) h) = ids then 'yes, their places kept' else 'NO' end
    || ', one event each ' || case when (select count(*) from public.property_document_events) - ev_n = 4 then 'yes' else 'NO' end; execute 'set local role authenticated';
  j := public.agent_photos_do(hq, array[qq[1]], 'remove'); out := out || ', a shared one removed is counted ' || case when (j->>'were_shared')::int = 1 then 'yes' else 'NO' end;
  j := public.agent_photos_do(hq, array[qq[1]], 'restore'); out := out || ', and comes back unshared ' || case when (select shared_at is null from public.property_documents where id = qq[1]) then 'yes' else 'NO' end;
  -- a new photo lands last, though taken before them all
  j := public.agent_photo_order_save(hq, ids); execute 'reset role';
  insert into public.property_documents (property_id, kind, name, path, bucket, source, mime_type, taken_at) values (hq, 'Photo', 'rbnew.jpg', 'properties/' || hq || '/photos/rbnew.jpg', 'property-files', 'uploaded', 'image/jpeg', now() - interval '90 days') returning id into np;
  out := out || E'\n38 a new photo lands last: ' || case when (select h.id = np from public.home_photo_order(hq) h where h.live order by h.n desc limit 1) then 'yes' else 'NO' end;
  -- what the vendor sees, in that order
  owner := json_build_object('email', 'rb-owner@example.com', 'sub', '00000000-0000-4000-8000-0000000000e7', 'role', 'authenticated')::text;
  insert into public.property_people (property_id, legal_name, email, role) values (hq, 'Rb Owner', 'rb-owner@example.com', 'owner');
  insert into public.property_documents (property_id, kind, name, path, bucket, source, mime_type) values (hq, 'LIM report', 'rb1.pdf', 'properties/' || hq || '/docs/rb1.pdf', 'property-files', 'uploaded', 'application/pdf'), (hq, 'Floor plan', 'rb2.pdf', 'properties/' || hq || '/docs/rb2.pdf', 'property-files', 'uploaded', 'application/pdf');
  update public.property_documents set shared_at = now() where property_id = hq and name in ('rb1.pdf', 'rb2.pdf');
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated'; j := public.agent_photos_do(hq, array[qq[5], qq[1], np, qq[3], qq[2]], 'share');
  perform set_config('request.jwt.claims', owner, true);
  out := out || E'\n39 the vendor''s list: ' || case when (select string_agg(v.name, ',' order by v.o) from public.vendor_repo_list(hq) with ordinality as v(id, kind, folder, title, name, issued_on, mime_type, size_bytes, path, thumb_path, room, caption, taken_at, created_at, o)) = 'rb1.pdf,rb3.jpg,rb5.jpg,rb1.jpg,rb2.jpg,rbnew.jpg,rb2.pdf' then 'the documents where they were, the photos in the home''s order' else 'WRONG' end;
  n := 0;
  begin j := public.agent_photo_order_save(hq, qq); out := out || ' A VENDOR ORDERED THEM'; exception when others then n := n + 1; end;
  begin j := public.agent_photos_do(hq, qq, 'remove'); out := out || ' A VENDOR REMOVED SOME'; exception when others then n := n + 1; end;
  begin j := public.agent_appraisal_photo_order(ad, c2, array[m1]); out := out || ' A VENDOR ORDERED A COMPARABLE'; exception when others then n := n + 1; end;
  begin j := public.agent_appraisal_photos_remove(ad, c2, array[m1]); out := out || ' A VENDOR CLEARED A COMPARABLE'; exception when others then n := n + 1; end;
  begin perform public.home_photo_order(hq); out := out || ' A VENDOR READ THE ORDER'; exception when others then n := n + 1; end;
  begin update public.property_documents set position = 1 where id = qq[2]; if found then out := out || ' A VENDOR SET A PLACE'; else n := n + 1; end if; exception when others then n := n + 1; end;
  out := out || ', and nothing else is theirs: refused ' || n || ' of 6';
  -- a comparable: its order and the print mark in one step, from a page that doesn't know of one of its photos
  execute 'reset role'; perform set_config('request.jwt.claims', '', true);
  insert into public.appraisal_comps (appraisal_id, position, address, suburb) values (ad, 9, '30 Rbsample Street', 'Rbvale') returning id into cm;
  for i in 1..4 loop insert into storage.objects (bucket_id, name, metadata) values ('appraisal-media', 'appraisals/' || ad || '/comps/' || cm || '/rb' || i || '.jpg', '{"mimetype":"image/jpeg","size":"1000"}');
    insert into public.appraisal_media (appraisal_id, comp_id, path, file_name, position, cover) values (ad, cm, 'appraisals/' || ad || '/comps/' || cm || '/rb' || i || '.jpg', 'rb' || i || '.jpg', i, i = 3) returning id into pp; mm := mm || pp; end loop;
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
  j := public.agent_appraisal_photo_order(ad, cm, array[mm[4], mfirst, mm[1], mm[4]]);
  out := out || E'\n40 a comparable''s order: ' || case when j->'ids' = to_jsonb(array[mm[4], mm[1], mm[3], mm[2]]) and (select array_agg(id order by position) = array[mm[4], mm[1], mm[3], mm[2]] and not bool_or(cover) from public.appraisal_media where comp_id = cm) then 'as sent, then the rest, the old print mark gone' else 'WRONG ' || j::text end;
  j := public.agent_appraisal_photos_remove(ad, cm, array[mm[1], mm[2], mfirst, gen_random_uuid()]);
  out := out || '; two removed ' || case when (j->>'n')::int = 2 and jsonb_array_length(j->'paths') = 2 and exists (select 1 from public.appraisal_media where id = mfirst) and (select count(*) from public.appraisal_media where comp_id = cm) = 2 then 'and their files named, another comparable''s left' else 'WRONG ' || j::text end;
  n := 0;
  begin j := public.agent_appraisal_photo_order(asn, cs, array[msn]); out := out || ' A SENT ONE ORDERED'; exception when others then n := n + 1; end;
  begin j := public.agent_appraisal_photos_remove(asn, cs, array[msn]); out := out || ' A SENT ONE TAKEN'; exception when others then n := n + 1; end;
  begin j := public.agent_appraisal_photo_order(ab, cm, array[mm[3]]); out := out || ' ANOTHER APPRAISAL''S TAKEN'; exception when others then n := n + 1; end;
  begin j := public.agent_appraisal_photo_order(ad, cm, array[mm[1]]); out := out || ' ONLY GONE ONES TAKEN'; exception when others then n := n + 1; end;
  out := out || '; a sent one twice, another appraisal''s, only photos gone: refused ' || n || ' of 4';
  j := public.agent_photo_order_save(h2, array[w[3], w[1], w[2]]); execute 'reset role'; perform set_config('request.jwt.claims', '', true);
  out := out || E'\n41 the sent appraisals after all that, the home re-ordered under one: ' || case when sent3 = (select md5(string_agg(to_jsonb(v)::text, '|' order by v.id)) from public.appraisal_views v where v.status = 'sent') and (j->>'appraisals')::int = 0 then 'as they were' else 'CHANGED' end;
  out := out || E'\n42 who may call them: ' || case when (select bool_and(has_function_privilege('authenticated', p.oid, 'execute') = (p.proname like 'agent%') and not has_function_privilege('anon', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('home_photo_order', 'home_photo_list', 'home_photo_join_place', 'home_photos_sorted', 'appraisal_photos_sorted', 'appraisal_photo_order', 'agent_photo_order_save', 'agent_photos_do', 'agent_appraisal_photo_order', 'agent_appraisal_photos_remove'))
    then 'a signed-in page the four of Tim''s, nobody the rest' else 'WRONG' end;

  -- 097's join of two files for one home, both with photos in an order: h4 is kept, hj goes. Its photos' rows move while app.home_join is on
  declare hj uuid; a uuid[] := '{}'; b uuid[] := '{}'; dj uuid; doc uuid; sg uuid; st timestamptz; l uuid[]; m int := 0; begin
    insert into public.properties (address) values ('29 Rbhome Street, Rbvale') returning id into hj;
    for i in 1..3 loop
      insert into public.property_documents (property_id, kind, name, path, bucket, source, mime_type, thumb_path, taken_at) values (h4, 'Photo', 'rbk' || i || '.jpg', 'properties/' || h4 || '/photos/rbk' || i || '.jpg', 'property-files', 'uploaded', 'image/jpeg', 'properties/' || h4 || '/photos/rbk' || i || '.thumb.jpg', now() - (10 - i) * interval '1 day') returning id into pp; a := a || pp;
      insert into public.property_documents (property_id, kind, name, path, bucket, source, mime_type, thumb_path, taken_at) values (hj, 'Photo', 'rbg' || i || '.jpg', 'properties/' || hj || '/photos/rbg' || i || '.jpg', 'property-files', 'uploaded', 'image/jpeg', 'properties/' || hj || '/photos/rbg' || i || '.thumb.jpg', now() - (30 - i) * interval '1 day') returning id into pp; b := b || pp;
    end loop;
    insert into public.property_documents (property_id, kind, name, path, bucket, source, mime_type) values (hj, 'LIM report', 'rbj.pdf', 'properties/' || hj || '/docs/rbj.pdf', 'property-files', 'uploaded', 'application/pdf') returning id into doc;
    perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
    j := public.agent_photo_order_save(h4, array[a[3], a[1], a[2], oq]); j := public.agent_photo_order_save(hj, array[b[3], b[2], b[1]]);
    begin update public.property_documents set property_id = h4 where id = b[1]; if found then out := out || E'\n43 A PHOTO MOVED WITHOUT A JOIN'; else m := m + 1; end if; exception when others then m := m + 1; end;
    execute 'reset role'; perform set_config('app.home_join', 'on', true);
    begin update public.property_documents set position = 9 where id = a[1]; out := out || E'\n43 A JOIN SET A PLACE'; exception when others then m := m + 1; end;
    begin update public.property_documents set path = 'properties/' || h4 || '/photos/x.jpg' where id = b[1]; out := out || E'\n43 A JOIN MOVED A FILE'; exception when others then m := m + 1; end;
    update public.property_documents set property_id = h4 where property_id = hj; perform set_config('app.home_join', 'off', true);
    select array_agg(h.id order by h.n) into l from public.home_photo_order(h4) h;
    out := out || E'\n43 two files for one home joined, both ordered: ' || case when l = array[a[3], a[1], a[2], oq, b[3], b[2], b[1]] then 'the kept home''s order first, then the ones that came, in theirs' else 'WRONG ' || l::text end
      || ', their files where they were ' || case when (select bool_and(d.path like 'properties/' || hj || '/%' and d.position is null = (d.kind <> 'Photo')) from public.property_documents d where d.id = any (b || doc)) then 'yes' else 'NO' end || '; no other way: refused ' || m || ' of 3';
    -- afterwards the whole home is ordered together, and a moved one can still be captioned, shared, removed and brought back
    execute 'set local role authenticated'; j := public.agent_photo_order_save(h4, array[b[2], a[3], b[1]]);
    j := public.agent_photos_do(h4, array[b[2], a[1]], 'share'); j := public.agent_photos_do(h4, array[b[2]], 'remove'); j := public.agent_photos_do(h4, array[b[2]], 'restore'); update public.property_documents set caption = 'Rb' where id = b[2]; execute 'reset role';
    select array_agg(h.id order by h.n) into l from public.home_photo_order(h4) h;
    out := out || '; ordered again together ' || case when l = array[b[2], a[3], b[1], a[1], a[2], oq, b[3]] and (select max(position) = 7 from public.property_documents where property_id = h4) and (select caption = 'Rb' from public.property_documents where id = b[2]) then 'yes' else 'NO ' || l::text end;
    -- one file ordered and one never: h5 is kept, its draft chose 3 then 1, and two files join it one after the other
    declare h5 uuid; g1 uuid; g2 uuid; g3 uuid; x uuid[] := '{}'; y uuid[] := '{}'; z uuid[] := '{}'; v uuid[] := '{}'; dx uuid; dv uuid; q text := ''; begin
      insert into public.properties (address) values ('31 Rbhome Street, Rbvale') returning id into h5; insert into public.properties (address) values ('33 Rbhome Street, Rbvale') returning id into g1;
      insert into public.properties (address) values ('35 Rbhome Street, Rbvale') returning id into g2; insert into public.properties (address) values ('37 Rbhome Street, Rbvale') returning id into g3;
      for i in 1..3 loop
        insert into public.property_documents (property_id, kind, name, path, bucket, source, taken_at) values (h5, 'Photo', 'rb', 'properties/' || h5 || '/photos/' || i || '.jpg', 'property-files', 'uploaded', now() - (10 - i) * interval '1 day') returning id into pp; x := x || pp;
        insert into public.property_documents (property_id, kind, name, path, bucket, source, taken_at) values (g1, 'Photo', 'rb', 'properties/' || g1 || '/photos/' || i || '.jpg', 'property-files', 'uploaded', now() - (30 - i) * interval '1 day') returning id into pp; y := y || pp;
        insert into public.property_documents (property_id, kind, name, path, bucket, source, taken_at) values (g2, 'Photo', 'rb', 'properties/' || g2 || '/photos/' || i || '.jpg', 'property-files', 'uploaded', now() - (50 - i) * interval '1 day') returning id into pp; z := z || pp;
        insert into public.property_documents (property_id, kind, name, path, bucket, source, taken_at) values (g3, 'Photo', 'rb', 'properties/' || g3 || '/photos/' || i || '.jpg', 'property-files', 'uploaded', now() - (70 - i) * interval '1 day') returning id into pp; v := v || pp;
      end loop;
      insert into public.appraisal_views (property_id, title, address, status, setup) values (h5, 'RB', '31 Rbhome Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'home', jsonb_build_object('photos', jsonb_build_array(x[3], x[1])))) returning id into dx;
      insert into public.appraisal_views (property_id, title, address, status, setup) values (g3, 'RB', '37 Rbhome Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'home', jsonb_build_object('photos', jsonb_build_array(v[2], v[1])))) returning id into dv;
      -- passed over: a newer draft he has removed, and one whose list isn't a list; g2's choice is on a sent one only
      insert into public.appraisal_views (property_id, title, address, status, setup, updated_at) values (h5, 'RB', '31 Rbhome Street, Rbvale', 'draft', '{"v":1,"home":{"photos":null}}', now() + interval '1 hour'), (h5, 'RB', '31 Rbhome Street, Rbvale', 'draft', '{"v":1,"home":{"photos":"x"}}', now() + interval '1 hour');
      insert into public.appraisal_views (property_id, title, address, status, setup, updated_at) values (h5, 'RB', '31 Rbhome Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'home', jsonb_build_object('photos', jsonb_build_array(x[1], x[3]))), now() + interval '2 hours') returning id into pp;
      insert into public.record_shelf (kind, record_id, state) values ('appraisal', pp, 'removed');
      insert into public.appraisal_views (property_id, title, address, status, setup) values (g2, 'RB', '35 Rbhome Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'home', jsonb_build_object('photos', jsonb_build_array(z[2], z[1])))) returning id into pp;
      perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = pp; perform set_config('app.appraisal_send', '', true);
      -- neither has an order: none is made, and each draft keeps its list
      perform set_config('app.home_join', 'on', true);
      begin update public.property_documents set property_id = h5 where property_id = g3; q := case when exists (select 1 from public.property_documents where property_id = h5 and position is not null) then 'AN ORDER WAS MADE' else 'none made' end; raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
      perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated'; j := public.agent_photo_order_save(g1, array[y[3], y[1], y[2]]); execute 'reset role';
      perform set_config('app.home_join', 'on', true); update public.property_documents set property_id = h5 where property_id = g1; update public.property_documents set property_id = h5 where property_id = g2;
      update public.property_documents set property_id = h5 where property_id = g3; update public.appraisal_views set property_id = h5 where id = dv; perform set_config('app.home_join', 'off', true);
      update public.appraisal_views set setup = setup || '{"rb":1}' where id in (dx, dv); select array_agg(h.id order by h.n) into l from public.home_photo_order(h5) h;
      out := out || E'\n44 neither home ordered: ' || q || '; the kept one never ordered, three joined to it in turn: ' || case when l = array[x[3], x[1], x[2], y[3], y[1], y[2]] || array[z[2], z[1], z[3], v[2], v[1], v[3]] then 'its draft''s choice first, then each home''s in its own order' else 'WRONG ' || l::text end
        || ', both drafts keep their lists ' || case when (select setup->'home'->'photos' = jsonb_build_array(x[3], x[1]) from public.appraisal_views where id = dx) and (select setup->'home'->'photos' = jsonb_build_array(v[2], v[1]) from public.appraisal_views where id = dv) then 'yes' else 'NO' end;
    end;
    perform set_config('request.jwt.claims', '', true);
  end;

  -- ── section 4: the sales report's link picture (one name in a public bucket, and Tim's list of photos on the site-wide row) ──
  declare g1 uuid := gen_random_uuid(); g2 uuid := gen_random_uuid(); sp text := 'share/sales-report.jpg'; nm text; rest text; pub text; l jsonb; m int := 0; ok int := 0;
  begin
    select md5((to_jsonb(s) - 'site_photos')::text) into rest from public.site_profile s where s.id; pub := md5(public.site_profile_public()::text);
    perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
    begin perform public.agent_site_photo('used', '{}'); out := out || E'\n50 (a picture was already saved)'; exception when others then out := out || E'\n50 marked saved with nothing saved: refused (' || sqlerrm || ')'; end;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'site-public' and o.name = sp) then insert into storage.objects (bucket_id, name, metadata) values ('site-public', sp, '{"mimetype":"image/jpeg","size":"200000"}'); end if;
    update storage.objects set metadata = '{"mimetype":"image/jpeg","size":"200001"}' where bucket_id = 'site-public' and name = sp; get diagnostics n = row_count;
    out := out || E'\n51 Tim saves the picture at its address, then replaces it: ' || case when n = 1 then 'yes' else 'NO' end;
    foreach nm in array array['share/other.jpg', 'share/sales-report.jpg.png', 'share/x/sales-report.jpg', 'sales-report.jpg'] loop
      begin insert into storage.objects (bucket_id, name, metadata) values ('site-public', nm, '{"mimetype":"image/jpeg","size":"1"}'); out := out || ' TAKEN: ' || nm; exception when others then m := m + 1; end;
    end loop;
    begin update storage.objects set name = 'share/other.jpg' where bucket_id = 'site-public' and name = sp; out := out || ' MOVED'; exception when others then m := m + 1; end;
    foreach nm in array array['photos/x.jpg', 'photos/' || g1 || '.png', 'photos/' || g1 || '/a.jpg', 'other/' || g1 || '.jpg'] loop
      begin insert into storage.objects (bucket_id, name, metadata) values ('header-library', nm, '{"mimetype":"image/jpeg","size":"1"}'); out := out || ' TAKEN: ' || nm; exception when others then m := m + 1; end;
    end loop;
    out := out || '; any other name: refused ' || m || ' of 9 ways';
    begin perform public.agent_site_photo('add', jsonb_build_object('key', g1, 'credit', 'RB Photos')); out := out || E'\n52 FILED WITH NO FILE'; exception when others then out := out || E'\n52 a photo not in storage yet: refused'; end;
    insert into storage.objects (bucket_id, name, metadata) select 'header-library', 'photos/' || x || y, '{"mimetype":"image/jpeg","size":"300000"}'::jsonb from unnest(array[g1, g2]) x, unnest(array['.jpg', '.thumb.jpg']) y;
    foreach nm in array array['', '   ', 'Photo: ', repeat('a', 61)] loop begin perform public.agent_site_photo('add', jsonb_build_object('key', g1, 'credit', nm)); out := out || ' CREDIT TAKEN'; exception when others then ok := ok + 1; end; end loop;
    l := public.agent_site_photo('add', jsonb_build_object('key', g1, 'credit', '  photo:  Rb   Photos ', 'name', 'harbour.jpg', 'width', 1920, 'height', 1280));
    l := public.agent_site_photo('add', jsonb_build_object('key', g2, 'credit', 'Rb Two')); l := public.agent_site_photo('add', jsonb_build_object('key', g1, 'credit', 'Rb again'));
    out := out || ', a credit empty or too long: refused ' || ok || ' of 4; two added, one of them twice: ' || case when l->0->>'key' = g2::text and l->1->>'key' = g1::text and l->1->>'credit' = 'Rb Photos' and l->1->>'width' = '1920'
      and (select count(*) from jsonb_array_elements(l) y where y->>'key' in (g1::text, g2::text)) = 2 then 'once each, the newest first' else 'NO ' || l::text end;
    l := public.agent_site_photo('used', jsonb_build_object('key', g1)); ok := case when l->1->>'used_at' is not null and l->0->>'used_at' is null then 1 else 0 end;
    l := public.agent_site_photo('used', jsonb_build_object('key', g2)); ok := ok + case when l->0->>'used_at' is not null and l->1->>'used_at' is null then 1 else 0 end;
    l := public.agent_site_photo('credit', jsonb_build_object('key', g1, 'credit', 'Rb New')); ok := ok + case when l->1->>'credit' = 'Rb New' and l->1->>'name' = 'harbour.jpg' and l->0->>'credit' = 'Rb Two' then 1 else 0 end;
    l := public.agent_site_photo('used', '{}'); ok := ok + case when not exists (select 1 from jsonb_array_elements(l) y where y->>'used_at' is not null) then 1 else 0 end;
    l := public.agent_site_photo('remove', jsonb_build_object('key', g1)); l := public.agent_site_photo('remove', jsonb_build_object('key', g1)); ok := ok + case when l->0->>'key' = g2::text and not l @> jsonb_build_array(jsonb_build_object('key', g1)) then 1 else 0 end;
    out := out || E'\n53 saved from one, then the other, a credit changed, the original put back, one removed twice: ' || case when ok = 5 then 'right each time' else 'NO, ' || ok || ' of 5' end; m := 0;
    begin perform public.agent_site_photo('credit', jsonb_build_object('key', g1, 'credit', 'Rb')); exception when others then m := m + 1; end;
    begin perform public.agent_site_photo('used', jsonb_build_object('key', g1)); exception when others then m := m + 1; end;
    begin perform public.agent_site_photo('remove', '{}'); exception when others then m := m + 1; end;
    begin perform public.agent_site_photo('remove', '{"key":"x"}'); exception when others then m := m + 1; end;
    begin perform public.agent_site_photo('wipe', jsonb_build_object('key', g2)); exception when others then m := m + 1; end;
    begin update public.site_profile set site_photos = '[]' where id; exception when others then m := m + 1; end;
    out := out || '; refused ' || case when m = 6 then 'six wrong ones' else 'ONLY ' || m end;
    execute 'reset role';
    out := out || E'\n54 what the public reads, and the rest of the settings row, are as they were: ' || case when pub = md5(public.site_profile_public()::text) and public.site_profile_public()::text not like '%' || g2 || '%' and rest = (select md5((to_jsonb(s) - 'site_photos')::text) from public.site_profile s where s.id) then 'yes' else 'NO' end;
    l := public.agent_site_profile_save((select to_jsonb(s) from public.site_profile s where s.id)); out := out || '; About and contact saved, the photos stay: ' || case when l->'site_photos'->0->>'key' = g2::text then 'yes' else 'NO' end;
    foreach nm in array array['authenticated', 'anon'] loop
      perform set_config('request.jwt.claims', '{"email":"rb-someone@example.com","sub":"00000000-0000-4000-8000-0000000000e5","role":"' || nm || '"}', true); execute 'set local role ' || nm; m := 0;
      begin perform public.agent_site_photo('used', '{}'); exception when others then m := m + 1; end;
      begin update storage.objects set metadata = '{"size":"1"}' where bucket_id = 'site-public' and name = sp; get diagnostics n = row_count; if n = 0 then m := m + 1; end if; exception when others then m := m + 1; end;
      begin insert into storage.objects (bucket_id, name, metadata) values ('site-public', sp, '{"mimetype":"image/jpeg","size":"1"}'); exception when others then m := m + 1; end;
      begin insert into storage.objects (bucket_id, name, metadata) values ('header-library', 'photos/' || gen_random_uuid() || '.jpg', '{"mimetype":"image/jpeg","size":"1"}'); exception when others then m := m + 1; end;
      begin select count(*) into n from storage.objects where bucket_id = 'header-library' and name like 'photos/' || g2 || '%'; if n = 0 then m := m + 1; end if; exception when others then m := m + 1; end;
      begin select count(*) into n from public.site_profile; if n = 0 then m := m + 1; end if; exception when others then m := m + 1; end;
      out := out || case when m = 6 then ', ' || case nm when 'anon' then 'not signed in' else 'someone else signed in' end || ': nothing written, nothing seen' else ' LET IN ' || nm || ' ' || m end; execute 'reset role';
    end loop;
    perform set_config('request.jwt.claims', '', true);
  end;

  -- ── what must not have changed ──
  out := out || E'\n90 every other function as it was: ' || case when others_before = (select md5(coalesce(string_agg(p.oid::regprocedure::text || md5(pg_get_functiondef(p.oid)), ',' order by p.oid), '')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('guard_appraisal_media', 'agent_appraisal_photo_add', 'agent_site_photo', 'guard_property_document', 'vendor_repo_list', 'home_photo_order', 'home_photo_list', 'home_photo_join_place', 'home_photos_sorted', 'appraisal_photos_sorted', 'appraisal_photo_order', 'agent_photo_order_save', 'agent_photos_do', 'agent_appraisal_photo_order', 'agent_appraisal_photos_remove')) then 'yes' else 'NO' end
    || ', table grants ' || case when grants_before = (select md5(coalesce(string_agg(q.grantee || ':' || q.table_name || ':' || q.privilege_type, ',' order by q.grantee, q.table_name, q.privilege_type), '')) from information_schema.role_table_grants q where q.table_schema in ('public', 'storage')) then 'yes' else 'NO' end
    || ', policies ' || case when pol_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q where q.policyname not in ('header_library_agent_add_photo', 'site_public_share_add', 'site_public_share_update', 'site_public_share_read')) then 'yes' else 'NO' end
    || ', triggers (but the one new one) ' || case when trg_before = (select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid) || tgenabled::text, ',' order by tgrelid::regclass::text, tgname)) from pg_trigger where not tgisinternal and tgname <> 'appraisal_views_photo_order') then 'yes' else 'NO' end
    || ', the replaced functions'' owner, access and search path ' || case when acl_before = (select string_agg(coalesce(proacl::text, '') || prosecdef::text || provolatile::text || coalesce(proconfig::text, '') || proowner::text, '|' order by proname) from pg_proc where oid in ('public.guard_appraisal_media'::regproc, 'public.guard_property_document'::regproc, 'public.vendor_repo_list'::regproc)) then 'yes' else 'NO' end;
  bad := (select count(*) from regexp_matches(regexp_replace(out, '(JPEG|PNG|WebP|OTHER: |Rb)', '', 'g'), '\m[A-Z]{2,}\M', 'g'));
  raise exception 'ROLLBACK 082: % wrong, % seconds%', bad, round(extract(epoch from clock_timestamp() - t0)::numeric, 2), out;
end $t$;
