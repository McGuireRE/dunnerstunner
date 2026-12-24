-- Rollback test for migration 080 (photos on the appraisal). tests/photos-rollback.js puts the whole migration inside the block and writes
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
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.guard_appraisal_media'::regproc) <> '1c297e9392025659553eb2f5e3f4d280' then
    raise exception 'STOPPED: guard_appraisal_media is not the body 080 was written from, so nothing was run'; end if;

  -- ── before 080: photos filed the old way, on drafts and on a sent appraisal ──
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

  select md5(coalesce(string_agg((to_jsonb(m) - 'thumb_path')::text, '|' order by m.id), '')) into sent_before from public.appraisal_media m join public.appraisal_views v on v.id = m.appraisal_id where v.status = 'sent';
  select md5(coalesce(string_agg(p.oid::regprocedure::text || md5(pg_get_functiondef(p.oid)), ',' order by p.oid), '')) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'guard_appraisal_media';
  select md5(coalesce(string_agg(q.grantee || ':' || q.table_name || ':' || q.privilege_type, ',' order by q.grantee, q.table_name, q.privilege_type), '')) into grants_before from information_schema.role_table_grants q where q.table_schema in ('public', 'storage');
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid) || tgenabled::text, ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select coalesce(proacl::text, '') || prosecdef::text || coalesce(proconfig::text, '') || proowner::text into acl_before from pg_proc where oid = 'public.guard_appraisal_media'::regproc;

  $mig$__MIGRATION__$mig$;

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

  -- ── section 4: the sales report's link picture (one name in a public bucket, and Tim's list of photos on the site-wide row) ──
  declare g1 uuid := gen_random_uuid(); g2 uuid := gen_random_uuid(); sp text := 'share/sales-report.jpg'; nm text; rest text; pub text; l jsonb; m int := 0; ok int := 0;
  begin
    select md5((to_jsonb(s) - 'site_photos')::text) into rest from public.site_profile s where s.id; pub := md5(public.site_profile_public()::text);
    perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated';
    begin perform public.agent_site_photo('used', '{}'); out := out || E'\n40 (a picture was already saved)'; exception when others then out := out || E'\n40 marked saved with nothing saved: refused (' || sqlerrm || ')'; end;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'site-public' and o.name = sp) then insert into storage.objects (bucket_id, name, metadata) values ('site-public', sp, '{"mimetype":"image/jpeg","size":"200000"}'); end if;
    update storage.objects set metadata = '{"mimetype":"image/jpeg","size":"200001"}' where bucket_id = 'site-public' and name = sp; get diagnostics n = row_count;
    out := out || E'\n41 Tim saves the picture at its address, then replaces it: ' || case when n = 1 then 'yes' else 'NO' end;
    foreach nm in array array['share/other.jpg', 'share/sales-report.jpg.png', 'share/x/sales-report.jpg', 'sales-report.jpg'] loop
      begin insert into storage.objects (bucket_id, name, metadata) values ('site-public', nm, '{"mimetype":"image/jpeg","size":"1"}'); out := out || ' TAKEN: ' || nm; exception when others then m := m + 1; end;
    end loop;
    begin update storage.objects set name = 'share/other.jpg' where bucket_id = 'site-public' and name = sp; out := out || ' MOVED'; exception when others then m := m + 1; end;
    foreach nm in array array['photos/x.jpg', 'photos/' || g1 || '.png', 'photos/' || g1 || '/a.jpg', 'other/' || g1 || '.jpg'] loop
      begin insert into storage.objects (bucket_id, name, metadata) values ('header-library', nm, '{"mimetype":"image/jpeg","size":"1"}'); out := out || ' TAKEN: ' || nm; exception when others then m := m + 1; end;
    end loop;
    out := out || '; any other name: refused ' || m || ' of 9 ways';
    begin perform public.agent_site_photo('add', jsonb_build_object('key', g1, 'credit', 'RB Photos')); out := out || E'\n42 FILED WITH NO FILE'; exception when others then out := out || E'\n42 a photo not in storage yet: refused'; end;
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
    out := out || E'\n43 saved from one, then the other, a credit changed, the original put back, one removed twice: ' || case when ok = 5 then 'right each time' else 'NO, ' || ok || ' of 5' end; m := 0;
    begin perform public.agent_site_photo('credit', jsonb_build_object('key', g1, 'credit', 'Rb')); exception when others then m := m + 1; end;
    begin perform public.agent_site_photo('used', jsonb_build_object('key', g1)); exception when others then m := m + 1; end;
    begin perform public.agent_site_photo('remove', '{}'); exception when others then m := m + 1; end;
    begin perform public.agent_site_photo('remove', '{"key":"x"}'); exception when others then m := m + 1; end;
    begin perform public.agent_site_photo('wipe', jsonb_build_object('key', g2)); exception when others then m := m + 1; end;
    begin update public.site_profile set site_photos = '[]' where id; exception when others then m := m + 1; end;
    out := out || '; refused ' || case when m = 6 then 'six wrong ones' else 'ONLY ' || m end;
    execute 'reset role';
    out := out || E'\n44 what the public reads, and the rest of the settings row, are as they were: ' || case when pub = md5(public.site_profile_public()::text) and public.site_profile_public()::text not like '%' || g2 || '%' and rest = (select md5((to_jsonb(s) - 'site_photos')::text) from public.site_profile s where s.id) then 'yes' else 'NO' end;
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
  out := out || E'\n90 every other function as it was: ' || case when others_before = (select md5(coalesce(string_agg(p.oid::regprocedure::text || md5(pg_get_functiondef(p.oid)), ',' order by p.oid), '')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('guard_appraisal_media', 'agent_appraisal_photo_add', 'agent_site_photo')) then 'yes' else 'NO' end
    || ', table grants ' || case when grants_before = (select md5(coalesce(string_agg(q.grantee || ':' || q.table_name || ':' || q.privilege_type, ',' order by q.grantee, q.table_name, q.privilege_type), '')) from information_schema.role_table_grants q where q.table_schema in ('public', 'storage')) then 'yes' else 'NO' end
    || ', policies ' || case when pol_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q where q.policyname not in ('header_library_agent_add_photo', 'site_public_share_add', 'site_public_share_update', 'site_public_share_read')) then 'yes' else 'NO' end
    || ', triggers ' || case when trg_before = (select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid) || tgenabled::text, ',' order by tgrelid::regclass::text, tgname)) from pg_trigger where not tgisinternal) then 'yes' else 'NO' end
    || ', the guard''s owner, access and search path ' || case when acl_before = (select coalesce(proacl::text, '') || prosecdef::text || coalesce(proconfig::text, '') || proowner::text from pg_proc where oid = 'public.guard_appraisal_media'::regproc) then 'yes' else 'NO' end;
  bad := (select count(*) from regexp_matches(regexp_replace(out, '(JPEG|PNG|WebP|OTHER: |Rb)', '', 'g'), '\m[A-Z]{2,}\M', 'g'));
  raise exception 'ROLLBACK 080: % wrong, % seconds%', bad, round(extract(epoch from clock_timestamp() - t0)::numeric, 2), out;
end $t$;
