-- Rollback test for migration 049 (Key documents: new sends carry look 7 and a "docs" section frozen with its files). Run with
-- onboarding/tests/key-documents-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the
-- checks and then raises, which undoes it all. Nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong. Needs
-- the stand-in chain to 048 (local PostgreSQL only, never live): tests/appraisal-send-standin.sql says how it is built, then 037 and 039
-- to 048. Self-contained, invented data only (every name and address marked RB).
do $t$
declare out text := ''; x text; j jsonb; j0 jsonb; pid uuid; pid2 uuid; aid uuid; hid uuid; d_ok uuid; d_other uuid; d_arch uuid; d_kind uuid; d_jpg uuid; sid uuid; p jsonb; n int;
  others_before text; acl_build text; acl_clean text; acl_tcl text; sb_before text; clean_before text; tcl_before text; snaps_before text; trg_before text;
  vendor text := '{"sub":"00000000-0000-4000-8000-0000000000b1","email":"rb-owner@example.com","role":"authenticated"}';
  stranger text := '{"sub":"00000000-0000-4000-8000-0000000000b2","email":"rb-stranger@example.com","role":"authenticated"}';
  agentj text := '{"sub":"00000000-0000-4000-8000-0000000000b3","email":"rb-agent@example.com","role":"authenticated"}';
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  insert into public.properties (address) values ('RB 9 Docs Street, Rbvale') returning id into pid;
  insert into public.properties (address) values ('RB 11 Other Street, Rbvale') returning id into pid2;
  insert into public.property_people (property_id, position, legal_name, email, role) values (pid, 1, 'Robin Rbowner', 'rb-owner@example.com', 'owner');
  insert into public.property_documents (property_id, kind, name, path, source, bucket, mime_type, size_bytes, title) values
    (pid, 'LIM report', 'lim.pdf', 'properties/' || pid || '/docs/lim.pdf', 'uploaded', 'property-files', 'application/pdf', 1000, 'RB LIM') returning id into d_ok;
  insert into public.property_documents (property_id, kind, name, path, source, bucket, mime_type, size_bytes, title) values
    (pid2, 'LIM report', 'lim2.pdf', 'properties/' || pid2 || '/docs/lim2.pdf', 'uploaded', 'property-files', 'application/pdf', 1000, 'RB OTHER') returning id into d_other;
  insert into public.property_documents (property_id, kind, name, path, source, bucket, mime_type, size_bytes, title) values
    (pid, 'LIM report', 'old.pdf', 'properties/' || pid || '/docs/old.pdf', 'uploaded', 'property-files', 'application/pdf', 1000, 'RB OLD') returning id into d_arch;
  update public.property_documents set archived_at = now() where id = d_arch;
  insert into public.property_documents (property_id, kind, name, path, source, bucket, mime_type, size_bytes, title) values
    (pid, 'Appraisal', 'appr.pdf', 'properties/' || pid || '/docs/appr.pdf', 'uploaded', 'property-files', 'application/pdf', 1000, 'RB PRIVATE') returning id into d_kind;
  insert into public.property_documents (property_id, kind, name, path, source, bucket, mime_type, size_bytes, title) values
    (pid, 'Floor plan', 'plan.jpg', 'properties/' || pid || '/docs/plan.jpg', 'uploaded', 'property-files', 'image/jpeg', 1000, 'RB JPG') returning id into d_jpg;
  -- one appraisal written from its set-up with no list (the standard four), one hand-loaded (none)
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB docs', 'RB 9 Docs Street, Rbvale', 'draft', '2026-11-20', '{"v":1,"header":"own"}',
     '{"ranges":[{"key":"A","option":"Your home","low":500000,"high":540000}]}', '[{"type":"heading","text":"The price opinion"},{"type":"opinion"}]') returning id into aid;
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB hand', 'RB 9 Docs Street, Rbvale', 'draft', '2026-11-20', '{}', '{"ranges":[]}', '[{"type":"para","text":"RB hand words"}]') returning id into hid;
  j0 := public.appraisal_snapshot_build(aid, null);

  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'appraisal_section_clean', 'appraisal_template_clean');
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_build from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_clean from pg_proc p where p.oid = 'public.appraisal_section_clean(jsonb)'::regprocedure;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_tcl from pg_proc p where p.oid = 'public.appraisal_template_clean(jsonb)'::regprocedure;
  sb_before := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  clean_before := pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure);
  tcl_before := pg_get_functiondef('public.appraisal_template_clean(jsonb)'::regprocedure);
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into snaps_before from public.appraisal_snapshots s;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;

  $mig$__MIGRATION__$mig$;

  -- ── what changed, and only that ──
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'sealed copies unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'appraisal_section_clean', 'appraisal_template_clean', 'ap_docs_items', 'ap_docs_seal', 'vendor_appraisal_doc_open');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged; '; end if;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal and tgname <> 'appraisal_doc_opens_kept';
  if x is distinct from trg_before then out := out || 'A TRIGGER CHANGED; '; else out := out || 'every trigger unchanged; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  if x is distinct from acl_build then out := out || 'GRANTS CHANGED (BUILD); '; else out := out || 'build grants kept; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_section_clean(jsonb)'::regprocedure;
  if x is distinct from acl_clean then out := out || 'GRANTS CHANGED (CLEAN); '; else out := out || 'clean grants kept; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_template_clean(jsonb)'::regprocedure;
  if x is distinct from acl_tcl then out := out || 'GRANTS CHANGED (TEMPLATE CLEAN); '; else out := out || 'template clean grants kept; '; end if;
  -- each replaced function is the one before plus only 049's blocks
  x := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  x := replace(replace(replace(replace(replace(x, $b2$__B2__$b2$, ''), $b3$__B3__$b3$, ''), $cn$__CNEW__$cn$, $co$__COLD__$co$), 'dclip uuid; cp jsonb; dz jsonb; di int;', 'dclip uuid; cp jsonb;'), '''v'', 1, ''look'', 7, ''title''', '''v'', 1, ''look'', 6, ''title''');
  if x = sb_before then out := out || 'the snapshot build: 047 plus only the docs blocks and look 7; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 049; '; end if;
  x := replace(pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure), $b1$__B1__$b1$, '');
  if x = clean_before then out := out || 'the section clean: 047 plus only the docs block; '; else out := out || 'THE SECTION CLEAN CHANGED BEYOND 049; '; end if;
  x := replace(replace(pg_get_functiondef('public.appraisal_template_clean(jsonb)'::regprocedure), $b4$__B4__$b4$, ''), '''panel'', ''reviews'', ''closing'', ''docs'');', '''panel'', ''reviews'', ''closing'');');
  if x = tcl_before then out := out || 'the template clean: 048 plus only the docs key and block; '; else out := out || 'THE TEMPLATE CLEAN CHANGED BEYOND 049; '; end if;

  -- ── the standard list, sealed at look 7 ──
  j := public.appraisal_snapshot_build(aid, null);
  if (j0->'content'->>'look') = '6' and (j->'content'->>'look') = '7' then out := out || 'look 6 before, look 7 now; '; else out := out || 'LOOK WRONG; '; end if;
  select s into p from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'docs';
  if p = '{"type":"docs","items":[{"id":"rea_agency","kind":"std","std":"rea_agency","title":"REA Agency Agreement Guide","file":"guides/rea-agency-agreement-guide-2022-en.pdf","version":"August 2022"},{"id":"rea_sale","kind":"std","std":"rea_sale","title":"REA Sale and Purchase Agreement Guide","file":"guides/rea-sale-purchase-guide-2022-en.pdf","version":"August 2022"},{"id":"sample_agreement","kind":"std","std":"sample_agreement","title":"Sample agency agreement","file":"agreement-v3.15-26102026.pdf"},{"id":"packages","kind":"std","std":"packages","title":"Marketing packages","url":"https://packages.dunnerstunner.co.nz"}]}'::jsonb
    then out := out || 'no list: the standard four, each with its file or address; '; else out := out || 'DEFAULT LIST WRONG: ' || coalesce(p::text, 'none') || '; '; end if;
  if (j->'content'->'sections'->-1->>'type') = 'docs' and ((j->'content') - 'look' - 'sections') = ((j0->'content') - 'look' - 'sections') and (j->'content'->'sections') - (-1) = (j0->'content'->'sections')
     and j->'paths' = j0->'paths' and j->'left_out' = j0->'left_out' then out := out || 'at the end, everything else sealed as 048 sealed it; '; else out := out || 'THE CONTENT CHANGED BEYOND DOCS AND LOOK; '; end if;
  j := public.appraisal_snapshot_build(hid, null);
  if not exists (select 1 from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'docs') then out := out || 'a hand-loaded appraisal: no list added; '; else out := out || 'HAND-LOADED GOT A LIST; '; end if;
  -- the files the page served are sealed when they fit the pattern; anything else falls back to today's files
  j := public.appraisal_snapshot_build(aid, '{"stdDocs":{"rea_agency":{"file":"guides/rea-agency-agreement-guide-2027-en.pdf","version":"May 2027"},"rea_sale":{"file":"guides/../x.pdf"},"sample_agreement":{"file":"guides/agreement.pdf"}}}');
  select s into p from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'docs';
  if p->'items'->0->>'file' = 'guides/rea-agency-agreement-guide-2027-en.pdf' and p->'items'->0->>'version' = 'May 2027' and p->'items'->1->>'file' = 'guides/rea-sale-purchase-guide-2022-en.pdf'
     and p->'items'->2->>'file' = 'agreement-v3.15-26102026.pdf' then out := out || 'served files sealed, odd ones refused; '; else out := out || 'STD FILES WRONG: ' || p::text || '; '; end if;

  -- ── Tim's own list: renamed, reordered, a PDF from the file, links; the guides put back; the rest left out ──
  update public.appraisal_views set sections = sections || jsonb_build_array(jsonb_build_object('type', 'docs', 'items', jsonb_build_array(
      jsonb_build_object('kind', 'std', 'std', 'packages', 'title', '  RB   our packages  ', 'secret', 'RB-TIM-ONLY'),
      jsonb_build_object('kind', 'file', 'doc', d_ok, 'title', 'RB the LIM'),
      jsonb_build_object('kind', 'file', 'doc', d_other, 'title', 'RB other property'),
      jsonb_build_object('kind', 'file', 'doc', d_arch, 'title', 'RB removed'),
      jsonb_build_object('kind', 'file', 'doc', d_kind, 'title', 'RB not shareable'),
      jsonb_build_object('kind', 'file', 'doc', d_jpg, 'title', 'RB a photo'),
      jsonb_build_object('kind', 'file', 'doc', d_ok, 'title', 'RB the LIM again'),
      jsonb_build_object('kind', 'link', 'id', 'l-ab12cd', 'url', 'https://example.com/rb-guide', 'title', 'RB a link'),
      jsonb_build_object('kind', 'link', 'id', 'l-ef34gh', 'url', 'http://example.com/rb-plain', 'title', 'RB not https'),
      jsonb_build_object('kind', 'link', 'url', 'https://example.com/no-id', 'title', 'RB no id'),
      jsonb_build_object('kind', 'std', 'std', 'rea_sale', 'title', ''),
      jsonb_build_object('kind', 'std', 'std', 'secret_thing', 'title', 'RB unknown'),
      'RB not an item'))) where id = aid;
  j := public.appraisal_snapshot_build(aid, null);
  select s into p from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'docs';
  select string_agg(i->>'id' || '=' || (i->>'title'), '|' order by q.o) into x from jsonb_array_elements(p->'items') with ordinality as q(i, o);
  if x = 'rea_agency=REA Agency Agreement Guide|packages=RB our packages|d-' || d_ok || '=RB the LIM|l-ab12cd=RB a link|rea_sale=REA Sale and Purchase Agreement Guide'
    then out := out || 'kept in order, tidied; repeats, unknown kinds, plain http and links without an id dropped; the agency guide put back first; '; else out := out || 'LIST WRONG: ' || x || '; '; end if;
  -- the file items that point at the wrong property, a removed file, a kind never shared or a picture are left out and listed
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'docs', 'items', jsonb_build_array(
      jsonb_build_object('kind', 'file', 'doc', d_other, 'title', 'RB other property'), jsonb_build_object('kind', 'file', 'doc', d_arch, 'title', 'RB removed'),
      jsonb_build_object('kind', 'file', 'doc', d_kind, 'title', 'RB not shareable'), jsonb_build_object('kind', 'file', 'doc', d_jpg, 'title', 'RB a photo'),
      jsonb_build_object('kind', 'file', 'doc', d_ok, 'title', 'RB the LIM')))) where id = aid;
  j := public.appraisal_snapshot_build(aid, null);
  select s into p from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'docs';
  select count(*) into n from jsonb_array_elements(j->'left_out') l where l->>'what' = 'document';
  if n = 4 and jsonb_array_length(p->'items') = 3 and p->'items'->2->>'path' = 'properties/' || pid || '/docs/lim.pdf' and (p->'items'->2->>'bytes') = '1000'
     and j->'paths' @> jsonb_build_array(jsonb_build_object('bucket', 'property-files', 'path', 'properties/' || pid || '/docs/lim.pdf'))
     and position('RB OTHER' in j::text) = 0 and position('appr.pdf' in j::text) = 0 and position('RB-TIM-ONLY' in j::text) = 0
    then out := out || 'a shareable PDF of this property sealed by path and listed in the files; the other four left out and listed; nothing private sealed; '; else out := out || 'FILES WRONG: ' || j->'left_out'::text || ' ' || p::text || '; '; end if;
  -- a shareable PDF of this property at a path repo-link doesn't serve (an older dropped-in place) is left out and listed, never sealed
  insert into public.property_documents (property_id, kind, name, path, source, bucket, mime_type, size_bytes, title) values
    (pid, 'LIM report', 'lim3.pdf', 'properties/' || pid || '/council/lim3.pdf', 'uploaded', 'property-files', 'application/pdf', 1000, 'RB ODD PLACE') returning id into d_jpg;
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'docs', 'items', jsonb_build_array(jsonb_build_object('kind', 'file', 'doc', d_jpg, 'title', 'RB odd place')))) where id = aid;
  j := public.appraisal_snapshot_build(aid, null);
  if (select count(*) from jsonb_array_elements(j->'left_out') l where l->>'what' = 'document' and l->>'title' = 'RB odd place') = 1 and position('/council/' in (j->'content')::text) = 0 and position('/council/' in (j->'paths')::text) = 0
    then out := out || 'a PDF outside the folders repo-link serves left out and listed; '; else out := out || 'AN UNSERVABLE PATH WAS SEALED: ' || j::text || '; '; end if;
  -- the contact check reads titles only (a link is a reference), but a phone number in a title is refused
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'docs', 'items', jsonb_build_array(jsonb_build_object('kind', 'link', 'id', 'l-ab12cd', 'url', 'https://example.com/a', 'title', 'RB call 021 555 1234')))) where id = aid;
  begin perform public.appraisal_snapshot_build(aid, null); out := out || 'A PHONE NUMBER IN A TITLE WAS SEALED; ';
  exception when others then if sqlerrm like '%phone number%' then out := out || 'a phone number in a title refused; '; else out := out || 'TITLE ERROR: ' || sqlerrm || '; '; end if; end;
  begin update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'docs', 'items', jsonb_build_array(jsonb_build_object('kind', 'link', 'id', 'l-ab12cd', 'url', 'https://example.com/a', 'title', 'RB the fee schedule')))) where id = aid;
    perform public.appraisal_snapshot_build(aid, null); out := out || 'A FEE TITLE WAS SEALED; ';
  exception when others then if sqlerrm like '%Fees and commission%' then out := out || 'fee wording in a title refused; '; else out := out || 'FEE ERROR: ' || sqlerrm || '; '; end if; end;

  -- ── templates: standard documents and links only, and docs is a block ──
  j := public.appraisal_template_clean(jsonb_build_object('docs', jsonb_build_array(jsonb_build_object('kind', 'file', 'doc', d_ok, 'title', 'RB file'), jsonb_build_object('kind', 'link', 'id', 'l-ab12cd', 'url', 'https://example.com/a', 'title', 'RB link', 'x', 1)),
    'order', '["docs","price","nonsense"]'::jsonb));
  if j->'docs' = '[{"id":"rea_agency","kind":"std","std":"rea_agency","title":"REA Agency Agreement Guide"},{"id":"rea_sale","kind":"std","std":"rea_sale","title":"REA Sale and Purchase Agreement Guide"},{"id":"l-ab12cd","kind":"link","url":"https://example.com/a","title":"RB link"}]'::jsonb
     and j->'order' = '["docs","price"]'::jsonb then out := out || 'a template keeps links and the guides, never a file; docs can be ordered; '; else out := out || 'TEMPLATE WRONG: ' || j::text || '; '; end if;
  if not (public.appraisal_template_clean('{"note":"x"}') ? 'docs') then out := out || 'a template without a list keeps none (the standard one applies); '; else out := out || 'TEMPLATE LIST INVENTED; '; end if;

  -- ── what a vendor opened ──
  update public.appraisal_views set sections = '[]' where id = aid;
  j := public.appraisal_snapshot_build(aid, null); j0 := j;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, sent_by, seal_sha256)
    values (aid, aid, pid, 1, j->'content', j->'paths', '[{"email":"rb-owner@example.com"}]', 'rb-agent@example.com', repeat('a', 64)) returning id into sid;
  perform set_config('request.jwt.claims', vendor, true);
  execute 'set local role authenticated';
  j := public.vendor_appraisal_doc_open(sid, 'rea_agency');
  begin perform public.vendor_appraisal_doc_open(sid, 'no-such'); out := out || 'AN UNKNOWN ITEM WAS LOGGED; '; exception when others then out := out || 'an unknown item refused; '; end;
  select count(*) into n from public.appraisal_doc_opens;
  if n = 0 then out := out || 'a vendor reads nothing of the log; '; else out := out || 'A VENDOR SAW ' || n || ' ROWS; '; end if;
  begin insert into public.appraisal_doc_opens (snapshot_id, chain_id, property_id, item, title, actor) values (sid, aid, pid, 'packages', 'x', 'rb-owner@example.com'); out := out || 'A DIRECT INSERT WORKED; ';
  exception when others then out := out || 'no direct insert; '; end;
  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.vendor_appraisal_doc_open(sid, 'rea_agency'); out := out || 'A STRANGER WAS LOGGED; '; exception when others then out := out || 'a stranger refused; '; end;
  perform set_config('request.jwt.claims', agentj, true);
  execute 'reset role';
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, sent_by, seal_sha256)
    values (hid, aid, pid, 2, j0->'content', j0->'paths', '[{"email":"rb-agent@example.com"}]', 'rb-agent@example.com', repeat('b', 64)) returning id into sid;
  insert into public.property_people (property_id, position, legal_name, email, role) values (pid, 2, 'RB agent as owner', 'rb-agent@example.com', 'owner');
  j := public.vendor_appraisal_doc_open(sid, 'rea_agency');
  if (j->>'logged') = 'false' then out := out || 'Tim''s own open never logged; '; else out := out || 'TIM WAS LOGGED; '; end if;
  select string_agg(item || '/' || title || '/' || actor, ',') into x from public.appraisal_doc_opens;
  if x = 'rea_agency/REA Agency Agreement Guide/rb-owner@example.com' then out := out || 'one open logged: who, which, its title; '; else out := out || 'LOG WRONG: ' || coalesce(x, 'none') || '; '; end if;
  begin update public.appraisal_doc_opens set title = 'x'; out := out || 'A LOG ROW CHANGED; '; exception when others then out := out || 'log rows never change; '; end;
  begin delete from public.appraisal_doc_opens; out := out || 'A LOG ROW WENT; '; exception when others then out := out || 'log rows are kept; '; end;
  raise exception 'ROLLBACK %', out;
end $t$;
