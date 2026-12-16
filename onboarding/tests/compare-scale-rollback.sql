-- Rollback test for migration 066 (the comparison scale, look 12). Run with onboarding/tests/compare-scale-rollback.js, which puts the
-- whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept:
-- no column, no function, no row. Lower case reads as expected; CAPITALS mean something was wrong.
-- Written to run as the practice run on LIVE (whoever runs it there once Tim says so, not the builder) as well as on the local stand-in
-- chain to 065 (tests/for-sale-homes-rollback.sql says how the chain to 064 is built; then 065; local PostgreSQL only). It only reads
-- what is already there (to show nothing stored changes) and writes invented rows of its own inside the block (every address and name
-- marked RB), all undone by the final raise. Its test sends only write rows: no email is sent (as 065's block).
-- It prints counts and true/false only: never an address, a name, a price or a figure from a real row.
do $t$
declare out text := ''; x text; j jsonb; e jsonb; n int; ok boolean; td date := (now() at time zone 'Pacific/Auckland')::date;
  pid uuid; aid uuid; aid3 uuid; sid uuid; sid2 uuid; nid uuid; nid2 uuid; cs uuid; c9 uuid;
  k1 uuid; k2 uuid; k3 uuid; k4 uuid; k5 uuid; k6 uuid; k7 uuid;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-agent@example.com","role":"authenticated"}';
  body text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  lifted text[] := array['RB Zebrachip Lifted', 'Superior presentation']; held text[] := array['RB Zebrachip Held', 'Drainage issues'];
  others_before text; views_before text; comps_before text; snaps_before text; trg_before text; pol_before text; guard_before text;
  build_grants text; nv_grants text; sent_before jsonb; nv_before text; build_before text;
begin
  -- ── before 066: an appraisal sent with 065's sealing (look 11), holding a sale with ticked wording and a home for sale ──
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  insert into public.properties (address) values ('RB 9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB sent', 'RB 9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, compare_text, compare_ticked)
    values (aid, 1, 'sold', 'RB 12 Sample Street', 'Rbvale', 600000, td - 10, 'This home is much like yours. RB words.', true) returning id into cs;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (aid, 2, 'listed', 'RB 8 Placeholder Place', 'Rbvale', 695000, td - 26, 'Enquiries over');
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', body);
  sid := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select content into sent_before from public.appraisal_snapshots where id = sid;

  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_snapshot_build', 'agent_appraisal_new_version');
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into views_before from public.appraisal_views q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into comps_before from public.appraisal_comps q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into snaps_before from public.appraisal_snapshots q;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select string_agg(r.grantee || ':' || r.privilege_type, ',' order by r.grantee) into build_grants from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'appraisal_snapshot_build';
  select string_agg(r.grantee || ':' || r.privilege_type, ',' order by r.grantee) into nv_grants from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'agent_appraisal_new_version';
  select md5(regexp_replace(prosrc, '\n[ \t]*--[^\n]*', '', 'g')) into nv_before from pg_proc where oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure;
  select md5(regexp_replace(prosrc, '\n[ \t]*--[^\n]*', '', 'g')) into build_before from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;

  $mig$__MIGRATION__$mig$;

  -- ── applying 066 changes nothing stored, no other function, trigger, policy or grant ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_views q;
  out := out || case when x = views_before then 'no appraisal changed; ' else 'AN APPRAISAL CHANGED; ' end;
  select md5(coalesce(string_agg((to_jsonb(q) - 'compare_step' - 'compare_lifted' - 'compare_held')::text, '|' order by q.id), '')) into x from public.appraisal_comps q;
  out := out || case when x = comps_before and not exists (select 1 from public.appraisal_comps where compare_step is not null or compare_lifted <> '{}' or compare_held <> '{}')
    then 'no comparable changed, every new column empty; ' else 'A COMPARABLE CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_snapshots q;
  out := out || case when x = snaps_before then 'no sealed copy changed; ' else 'A SEALED COPY CHANGED; ' end;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_snapshot_build', 'agent_appraisal_new_version');
  out := out || case when x = others_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal;
  out := out || case when x = trg_before then 'triggers unchanged (the comparables'' guard, library and touch among them); ' else 'A TRIGGER CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q;
  out := out || case when x = pol_before then 'policies unchanged; ' else 'A POLICY CHANGED; ' end;
  select string_agg(r.grantee || ':' || r.privilege_type, ',' order by r.grantee) into x from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'appraisal_snapshot_build';
  out := out || case when x is not distinct from build_grants then 'sealing grants unchanged; ' else 'SEALING GRANTS CHANGED; ' end;
  select string_agg(r.grantee || ':' || r.privilege_type, ',' order by r.grantee) into x from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'agent_appraisal_new_version';
  out := out || case when x is not distinct from nv_grants then 'updated-version grants unchanged; ' else 'UPDATED-VERSION GRANTS CHANGED; ' end;
  out := out || 'sealing still not callable by a signed-in user: ' || (not has_function_privilege('authenticated', 'public.appraisal_snapshot_build(uuid,jsonb)', 'execute')) || '; ';
  -- the only changes to the two functions (whole-line comments set aside on both sides, as the .js leaves them out of the block): with
  -- the additions taken out, each text is the text that was there before the block
  select md5(regexp_replace(replace(replace(p.prosrc, 'compare_ticked, compare_step, compare_lifted, compare_held, private_note', 'compare_ticked, private_note'),
      'c.compare_ticked, c.compare_step, c.compare_lifted, c.compare_held, c.private_note', 'c.compare_ticked, c.private_note'), '\n[ \t]*--[^\n]*', '', 'g')) into x
    from pg_proc p where p.oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure;
  out := out || 'updated version otherwise as before: ' || (x = nv_before) || '; ';
  select md5(replace(replace(regexp_replace(p.prosrc, '\n[ \t]*--[^\n]*', '', 'g'), E'''compare_ticked'', cmp is not null,\n      ''compare_step'', case when cmp is not null then c.compare_step end, ''ring''',
      '''compare_ticked'', cmp is not null, ''ring'''), '''look'', 12,', '''look'', 11,')) into x
    from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  out := out || 'sealing otherwise as before: ' || (x = build_before) || '; ';

  -- ── the columns: a step from -3 to 3 or empty; two chip lists, never empty values, at most 24 items ──
  select count(*) into n from information_schema.columns where table_schema = 'public' and table_name = 'appraisal_comps' and column_name = 'compare_step' and data_type = 'smallint' and is_nullable = 'YES';
  out := out || 'step column added: ' || (n = 1) || '; ';
  select count(*) into n from information_schema.columns where table_schema = 'public' and table_name = 'appraisal_comps' and column_name in ('compare_lifted', 'compare_held') and data_type = 'ARRAY' and is_nullable = 'NO' and column_default like '''{}''%';
  out := out || 'chip columns added: ' || (n = 2) || '; ';
  out := out || 'comments on all three: ' || ((select count(*) from pg_attribute a where a.attrelid = 'public.appraisal_comps'::regclass and a.attname in ('compare_step', 'compare_lifted', 'compare_held') and col_description(a.attrelid, a.attnum) is not null) = 3) || '; ';

  -- ── the copy sent before 066: look 11, byte for byte as sealed, and its comparables stay locked, the new columns too ──
  select content into j from public.appraisal_snapshots where id = sid;
  out := out || 'old copy as sealed: ' || (j::text = sent_before::text and (j->>'look')::int = 11 and not (j->'comps'->0 ? 'compare_step')) || '; ';
  ok := true;
  begin update public.appraisal_comps set compare_step = 1 where id = cs; ok := false; exception when others then null; end;
  begin update public.appraisal_comps set compare_lifted = array['Views'] where id = cs; ok := false; exception when others then null; end;
  out := out || 'a sent comparable stays locked: ' || ok || '; ';

  -- ── an updated version: Tim sets the scale and taps chips, sends it, and makes another; they all go with it ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_new_version(aid); nid := (j->>'appraisal_id')::uuid;
  select id into c9 from public.appraisal_comps where appraisal_id = nid and status = 'sold';
  out := out || 'a version made from a copy sent before starts with no step and no chips: '
    || exists (select 1 from public.appraisal_comps where id = c9 and compare_step is null and compare_lifted = '{}' and compare_held = '{}') || '; ';
  update public.appraisal_comps set compare_step = -2, compare_lifted = lifted, compare_held = held where id = c9;
  update public.appraisal_comps set compare_step = 1, compare_held = array['RB Zebrachip Held'] where appraisal_id = nid and status = 'listed';
  j := public.agent_appraisal_send(nid, array['rb-owner@example.com'], 'Your appraisal: RB', body); sid2 := (j->>'snapshot_id')::uuid;
  select content into j from public.appraisal_snapshots where id = sid2;
  out := out || 'sent from now: look 12: ' || ((j->>'look')::int = 12) || ', sold first: ' || (j->'comps'->0->>'status' = 'sold' and j->'comps'->1->>'status' = 'listed')
    || ', ticked wording sealed with its step: ' || ((j->'comps'->0->>'compare_step')::int = -2 and j->'comps'->0->>'compare_text' = 'This home is much like yours. RB words.')
    || ', a step with no wording is not sealed: ' || (not (j->'comps'->1 ? 'compare_step') and not (j->'comps'->1 ? 'compare_text'))
    || ', days fixed: ' || ((j->'comps'->1->>'days_on_market')::int = 26 and j->'comps'->1->>'days_at' = td::text) || '; ';
  out := out || 'no chip in the sent copy: ' || (position('Zebrachip' in j::text) = 0 and position('Drainage' in j::text) = 0 and position('Superior presentation' in j::text) = 0
    and position('compare_lifted' in j::text) = 0 and position('compare_held' in j::text) = 0) || '; ';
  j := public.agent_appraisal_new_version(nid); nid2 := (j->>'appraisal_id')::uuid;
  out := out || 'an updated version keeps the step and both chip lists: '
    || (exists (select 1 from public.appraisal_comps where appraisal_id = nid2 and status = 'sold' and compare_step = -2 and compare_lifted = lifted and compare_held = held)
    and exists (select 1 from public.appraisal_comps where appraisal_id = nid2 and status = 'listed' and compare_step = 1 and compare_lifted = '{}' and compare_held = array['RB Zebrachip Held'])) || '; ';
  perform set_config('request.jwt.claims', '', true);
  select id into c9 from public.appraisal_comps where appraisal_id = nid2 and status = 'sold';
  ok := true;
  begin update public.appraisal_comps set compare_step = 4 where id = c9; ok := false; exception when check_violation then null; end;
  begin update public.appraisal_comps set compare_step = -4 where id = c9; ok := false; exception when check_violation then null; end;
  begin update public.appraisal_comps set compare_step = -3 where id = c9; update public.appraisal_comps set compare_step = 3 where id = c9; update public.appraisal_comps set compare_step = 0 where id = c9;
    update public.appraisal_comps set compare_step = null where id = c9;
  exception when others then ok := false; end;
  out := out || 'a step from -3 to 3 or empty, nothing else: ' || ok || '; ';
  ok := true;
  begin update public.appraisal_comps set compare_lifted = (select array_agg('Chip ' || g) from generate_series(1, 25) g) where id = c9; ok := false; exception when check_violation then null; end;
  begin update public.appraisal_comps set compare_held = (select array_agg('Chip ' || g) from generate_series(1, 25) g) where id = c9; ok := false; exception when check_violation then null; end;
  begin update public.appraisal_comps set compare_held = array[repeat('x', 2001)] where id = c9; ok := false; exception when check_violation then null; end;
  begin update public.appraisal_comps set compare_held = null where id = c9; ok := false; exception when not_null_violation then null; end;
  begin update public.appraisal_comps set compare_lifted = (select array_agg(left('Chip ' || g || repeat('y', 80), 80)) from generate_series(1, 24) g),
      compare_held = (select array_agg('Chip ' || g) from generate_series(1, 24) g) where id = c9;
  exception when others then ok := false; end;
  out := out || '24 chips of 80 characters kept, 25 or too long refused, never empty: ' || ok || '; ';

  -- ── sealing on a draft of the test's own: only ticked, non-empty wording with a set step carries it; chips never ──
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB scale', 'RB 9 Rbhome Street, Rbvale', 'Robin', 'draft', td - 2, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid3;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method, compare_text, compare_ticked, compare_step, compare_lifted, compare_held)
    values (aid3, 1, 'listed', 'RB 1 Listed Lane', 'Rbvale', 700000, td - 30, 'Asking price', 'Buyers will weigh this home against yours. RB words.', true, -1, lifted, held) returning id into k1;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, compare_text, compare_ticked, compare_step, compare_lifted, compare_held)
    values (aid3, 2, 'sold', 'RB 2 Sold Street', 'Rbvale', 610000, td - 40, 'This home is a good guide for yours. RB words.', true, 3, lifted, held) returning id into k2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, compare_text, compare_ticked, compare_lifted)
    values (aid3, 3, 'sold', 'RB 3 Unset Road', 'Rbvale', 620000, td - 50, 'This home is much like yours. RB words.', true, lifted) returning id into k3;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, compare_text, compare_ticked, compare_step, compare_held)
    values (aid3, 4, 'context', 'RB 4 Unticked Way', 'Rbvale', 500000, td - 90, 'Unticked words. RB.', false, 2, held) returning id into k4;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, compare_text, compare_ticked, compare_step)
    values (aid3, 5, 'sold', 'RB 5 Empty Place', 'Rbvale', 630000, td - 20, '   ', true, 0) returning id into k5;
  insert into public.appraisal_comps (appraisal_id, position, shown, status, address, suburb, price, sold_on, compare_text, compare_ticked, compare_step, compare_lifted)
    values (aid3, 6, false, 'sold', 'RB 6 Hidden Lane', 'Rbvale', 640000, td - 25, 'Hidden words. RB.', true, 1, lifted) returning id into k6;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, compare_text, compare_ticked, compare_step)
    values (aid3, 7, 'sold', 'RB 7 Alike Avenue', 'Rbvale', 650000, td - 15, 'The two homes are much alike. RB words.', true, 0) returning id into k7;
  j := public.appraisal_snapshot_build(aid3, null)->'content';
  out := out || 'a draft seals look 12: ' || ((j->>'look')::int = 12) || '; ';
  select string_agg(q->>'id', ',' order by i) into x from jsonb_array_elements(j->'comps') with ordinality as e(q, i);
  out := out || 'sold first, then listed, the hidden one left out: ' || (x = concat_ws(',', k2, k3, k4, k5, k7, k1)) || '; ';
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = k2::text;
  out := out || 'ticked wording and a set step: sealed with the step: ' || ((e->>'compare_step')::int = 3 and e->>'compare_ticked' = 'true') || '; ';
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = k7::text;
  out := out || 'a step of 0 (much alike) is sealed too: ' || (e->'compare_step' = '0'::jsonb) || '; ';
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = k1::text;
  out := out || 'a home for sale with ticked wording and a step: sealed with it, days fixed: ' || ((e->>'compare_step')::int = -1 and (e->>'days_on_market')::int = 28 and e->>'days_at' = (td - 2)::text) || '; ';
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = k3::text;
  out := out || 'ticked wording with no step set: no step: ' || (not (e ? 'compare_step') and e ? 'compare_text') || '; ';
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = k4::text;
  out := out || 'a step with unticked wording: no step, no wording: ' || (not (e ? 'compare_step') and not (e ? 'compare_text') and e->>'compare_ticked' = 'false') || '; ';
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = k5::text;
  out := out || 'a step with empty wording: no step, no wording: ' || (not (e ? 'compare_step') and not (e ? 'compare_text')) || '; ';
  out := out || 'no chip anywhere in the sealed content: ' || (position('Zebrachip' in j::text) = 0 and position('Drainage' in j::text) = 0 and position('Superior presentation' in j::text) = 0
    and position('compare_lifted' in j::text) = 0 and position('compare_held' in j::text) = 0) || '; ';
  out := out || 'the sealed key set is as before plus the step: ' || (not exists (select 1 from jsonb_array_elements(j->'comps') q, jsonb_object_keys(q) k where k not in ('id', 'position', 'status', 'address', 'suburb', 'price', 'sold_on', 'listed_on', 'method', 'days_to_sell',
    'days_on_market', 'days_at', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv', 'agency', 'sold_by_tim', 'ad_text', 'compare_text', 'compare_ticked', 'ring', 'distance_m', 'shown', 'compare_step'))) || '; ';
  out := out || 'sales and context carry no days: ' || (not exists (select 1 from jsonb_array_elements(j->'comps') q where q->>'status' <> 'listed' and (q ? 'days_on_market' or q ? 'days_at'))) || '; ';
  raise exception 'ROLLBACK %', out;
end $t$;
