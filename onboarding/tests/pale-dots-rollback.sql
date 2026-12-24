-- Rollback test for migration 090 (pale dots for every suburb sale, look 13; the number is provisional). Run with
-- onboarding/tests/pale-dots-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the checks
-- and then raises, which undoes it all. Nothing is kept: no function, no row.
-- The output is ONE line, the exception message: "all checks passed | ..." or "PROBLEMS: n | ...". Lower case reads as expected; CAPITALS
-- or "false" mean something was wrong.
-- Needs 074 applied (on live it is; on the local stand-in, the chain to 074). Written to run as the practice run on LIVE (once Tim says
-- "ready", never by the builder) as well as on the local stand-in. It only reads what is already there (to show nothing stored changes)
-- and writes invented rows of its own (addresses "RB ...", emails at example.com, the suburbs Rbpale and Rbother), all undone by the
-- final raise. Nothing is emailed: this block never calls the notify function. It prints counts and true/false only, never a real row's.
do $t$
declare out text := ''; x text; j jsonb; j0 jsonb; pid uuid; a_old uuid; a1 uuid; a2 uuid; a3 uuid; s_old uuid; s1 uuid; old_row text;
  fn regprocedure := 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure; src_before text; others_before text; acl_before text; trg_before text; pol_before text; snaps_before text; views_before text; guard_before text;
  td date := (now() at time zone 'Pacific/Auckland')::date;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000f9","email":"rb-pale-agent@example.com","role":"authenticated"}';
  mail text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  flds jsonb := '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}'; secs jsonb := '[{"type":"para","text":"RB words."}]';
begin
  -- the function here must be exactly the one 090 was written from (066's), or nothing is run
  select prosrc into src_before from pg_proc where oid = fn;
  if md5(src_before) is distinct from '43372a2ceff559e1019a6612ae256cd0' then raise exception 'STOPPED: appraisal_snapshot_build here is not the one 090 was written from (md5 %), so nothing was run', md5(src_before); end if;

  -- ── before 090: a draft as 066 builds it, and a copy really sent and sealed (look 12) ──
  insert into public.agents (email, name) values ('rb-pale-agent@example.com', 'RB Agent');
  insert into public.properties (address) values ('RB 5 Pale Street, Rbpale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbpale', 'Robin', 'rb-pale-owner@example.com', 'owner', 'agreement');
  insert into public.market_sales (suburb, sold_on, price, address, property_type, source, source_ref) values
    ('Rbpale', td - 40, 560000, 'RB 1 Dot Road, Rbpale', 'House', 'reinz', 'RB-PALE-1'), ('Rbpale', td - 90, 610000, 'RB 2 Dot Road, Rbpale', 'House', 'reinz', 'RB-PALE-2'),
    ('Rbother', td - 50, 700000, 'RB-OTHER 3 Far Road, Rbother', 'House', 'reinz', 'RB-PALE-3'), ('Rbpale', td - 800, 400000, 'RB-LONGAGO 4 Dot Road, Rbpale', 'House', 'reinz', 'RB-PALE-4');
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values (pid, 'RB sent', 'RB 5 Pale Street, Rbpale', 'draft', td, '{"v":1,"header":"own","suburb":"Rbpale"}', flds, secs) returning id into a_old;
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values (pid, 'RB draft', 'RB 5 Pale Street, Rbpale', 'draft', td, '{"v":1,"header":"own","suburb":"Rbpale"}', flds, secs) returning id into a1;
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values (pid, 'RB no suburb', 'RB 5 Pale Street, Rbpale', 'draft', td, '{"v":1,"header":"own","suburb":""}', flds, secs) returning id into a2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (a_old, 1, 'sold', 'RB 1 Dot Road, Rbpale', 'Rbpale', 560000, td - 40), (a1, 1, 'sold', 'RB 1 Dot Road, Rbpale', 'Rbpale', 560000, td - 40);
  perform set_config('request.jwt.claims', agent, true);
  s_old := (public.agent_appraisal_send(a_old, array['rb-pale-owner@example.com'], 'Your appraisal: RB', mail)->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select to_jsonb(s)::text into old_row from public.appraisal_snapshots s where id = s_old;
  j0 := public.appraisal_snapshot_build(a1, null);
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.oid <> fn;
  select coalesce(p.proacl::text, '') || '/' || p.proowner || '/' || p.prosecdef || '/' || p.provolatile::text || '/' || coalesce(p.proconfig::text, '') into acl_before from pg_proc p where p.oid = fn;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || tgenabled::text || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into snaps_before from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into views_before from public.appraisal_views q;

  $mig$__MIGRATION__$mig$

  -- ── applying 090 changes one function by one number, and nothing else ──
  select replace(prosrc, '''v'', 1, ''look'', 13, ''title''', '''v'', 1, ''look'', 12, ''title''') into x from pg_proc where oid = fn;
  out := out || 'the snapshot build is 066''s with only look 13: ' || (x = src_before) || '; ';
  select coalesce(p.proacl::text, '') || '/' || p.proowner || '/' || p.prosecdef || '/' || p.provolatile::text || '/' || coalesce(p.proconfig::text, '') into x from pg_proc p where p.oid = fn;
  out := out || 'its grants, owner, security definer and search_path kept: ' || (x = acl_before) || ', and callable by nobody signed in: ' || (not has_function_privilege('anon', fn, 'execute') and not has_function_privilege('authenticated', fn, 'execute')) || '; ';
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.oid <> fn;
  out := out || 'no other function changed: ' || (x = others_before) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || tgenabled::text || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal;
  out := out || 'no trigger changed: ' || (x = trg_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q;
  out := out || 'no policy changed: ' || (x = pol_before) || '; ';
  out := out || 'no sealed copy changed: ' || ((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q) = snaps_before)
    || ', no appraisal changed: ' || ((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q) = views_before) || '; ';

  -- ── what is sealed ──
  j := public.appraisal_snapshot_build(a1, null);
  out := out || 'look 12 before, look 13 now: ' || (j0->'content'->>'look' = '12' and j->'content'->>'look' = '13') || '; ';
  out := out || 'everything else sealed exactly as before: ' || ((j->'content') - 'look' = (j0->'content') - 'look' and j->'paths' = j0->'paths' and j->'left_out' = j0->'left_out') || '; ';
  x := (j->'content'->'suburbSales')::text;
  out := out || 'the suburb''s two sales of the past year sealed for the dots, no other suburb''s and none older: ' || (jsonb_array_length(j->'content'->'suburbSales'->'rows') = 2 and position('RB-OTHER' in x) = 0 and position('RB-LONGAGO' in x) = 0
    and not exists (select 1 from jsonb_array_elements(j->'content'->'suburbSales'->'rows') q where not (q ? 'address' and q ? 'price' and q ? 'sold_on'))) || '; ';
  out := out || 'the same rows Tim''s draft reads: ' || (j->'content'->'suburbSales' = public.appraisal_suburb_sales('Rbpale')) || '; ';
  out := out || 'no suburb set: no sales sealed, so no pale dots: ' || (not (public.appraisal_snapshot_build(a2, null)->'content' ? 'suburbSales')) || '; ';

  -- ── the copy sent before stays look 12 and still checks; a new version seals look 13 and checks ──
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'the copy sent before is untouched, look 12: ' || ((select to_jsonb(s)::text from public.appraisal_snapshots s where id = s_old) = old_row and (old_row::jsonb->'content'->>'look') = '12')
    || ', and its seal still matches: ' || ((public.agent_appraisal_seal_check(s_old)->>'ok')::boolean) || '; ';
  a3 := (public.agent_appraisal_new_version(a_old)->>'appraisal_id')::uuid;
  s1 := (public.agent_appraisal_send(a3, array['rb-pale-owner@example.com'], 'Your appraisal: RB', mail)->>'snapshot_id')::uuid;
  out := out || 'an updated version seals look 13: ' || ((select content->>'look' from public.appraisal_snapshots where id = s1) = '13') || ', and its seal matches: ' || ((public.agent_appraisal_seal_check(s1)->>'ok')::boolean) || '; ';
  perform set_config('request.jwt.claims', '', true);
  out := out || 'signing guard unchanged: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before) || '.';

  out := case when out ~ '(false|: ; |: , )' or out is null then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, 'false', 'g')) else 'all checks passed' end || ' | ' || coalesce(out, 'A CHECK GAVE NO ANSWER');
  raise exception 'ROLLBACK %', out;
end $t$;
