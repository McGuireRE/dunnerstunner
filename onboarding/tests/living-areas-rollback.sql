-- Rollback test for migration 042 (living areas on the comparables). Run with onboarding/tests/living-areas-rollback.js, which puts the
-- whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept.
-- The output is the exception message: lower case reads as expected; a line in CAPITALS means something was wrong. Needs 033 to 041 and
-- their stand-ins (tests/appraisal-send-standin.sql says how the stand-in is built; then 037, 039, 040 and 041). Self-contained: it makes
-- every row it needs (invented data only, every name and address marked RB). The agent is the first row of public.agents.
do $t$
declare out text := ''; x text; j jsonb; c jsonb; n int; pid uuid; aid uuid; nid uuid; ca uuid;
  others_before text; acl_before text; comps_before text; snaps_before text; imp_before text; nv_before text; sb_before text; subj_before text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  body text := E'Hello Robin,\n\n[the appraisal link]\n\nTim';
begin
  insert into public.properties (address) values ('RB 9 Living Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB living', 'RB 9 Living Street, Rbvale', 'Robin', 'draft', '{"v":1,"header":"own"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_comps (appraisal_id, position, address, suburb, price, sold_on, bedrooms, bathrooms) values (aid, 1, 'RB 1 Before Road, Rbvale', 'Rbvale', 540000, current_date - 20, 3, 1) returning id into ca;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('agent_comps_import', 'agent_appraisal_new_version', 'appraisal_snapshot_build', 'ap_subject');
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text, ' ' order by p.proname) into acl_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_comps_import', 'agent_appraisal_new_version', 'appraisal_snapshot_build', 'ap_subject');
  select string_agg(to_jsonb(c0)::text, '|' order by id) into comps_before from public.appraisal_comps c0;
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into snaps_before from public.appraisal_snapshots s;
  imp_before := pg_get_functiondef('public.agent_comps_import(uuid,jsonb)'::regprocedure);
  nv_before := pg_get_functiondef('public.agent_appraisal_new_version(uuid)'::regprocedure);
  sb_before := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  subj_before := pg_get_functiondef('public.ap_subject(jsonb,boolean)'::regprocedure);

  $mig$__MIGRATION__$mig$;

  -- ── nothing already there changed ──
  select string_agg((to_jsonb(c0) - 'living_areas')::text, '|' order by id) into x from public.appraisal_comps c0;
  if x is distinct from comps_before then out := out || 'A COMPARABLE CHANGED; '; else out := out || 'comparables unchanged (living areas null); '; end if;
  select count(*) into n from public.appraisal_comps where living_areas is not null;
  if n <> 0 then out := out || 'LIVING AREAS FILLED IN: ' || n || '; '; end if;
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'sealed copies unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('agent_comps_import', 'agent_appraisal_new_version', 'appraisal_snapshot_build', 'ap_subject', 'appraisal_pack_int');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged (the triggers that guard sent copies included); '; end if;
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text, ' ' order by p.proname) into x
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_comps_import', 'agent_appraisal_new_version', 'appraisal_snapshot_build', 'ap_subject');
  if x is distinct from acl_before then out := out || 'REPLACED FUNCTIONS'' GRANTS OR SETTINGS CHANGED: ' || x || '; '; else out := out || 'the four replaced functions keep their grants and settings; '; end if;
  if has_function_privilege('authenticated', 'public.appraisal_pack_int(jsonb,numeric,numeric,text)', 'execute') or has_function_privilege('anon', 'public.appraisal_pack_int(jsonb,numeric,numeric,text)', 'execute')
    then out := out || 'THE PACK HELPER IS CALLABLE BY A PERSON; '; else out := out || 'the pack helper is internal; '; end if;
  -- the replaced functions: word for word as before, outside what 042 adds
  x := pg_get_functiondef('public.ap_subject(jsonb,boolean)'::regprocedure);
  if replace(x, ', ''living_areas''', '') = subj_before then out := out || 'ap_subject: only living_areas added; '; else out := out || 'AP_SUBJECT CHANGED BEYOND LIVING AREAS; '; end if;
  x := pg_get_functiondef('public.agent_comps_import(uuid,jsonb)'::regprocedure);
  x := replace(x, E'\n        public.appraisal_pack_int(c->''living_areas'', 0, 9, ''living_areas'')::smallint as living_areas,', '');
  x := replace(x, ' living_areas = coalesce(x.living_areas, living_areas),', '');
  x := replace(x, 'bathrooms, living_areas,', 'bathrooms,'); x := replace(x, 'x.bathrooms, x.living_areas,', 'x.bathrooms,');
  if x = imp_before then out := out || 'the importer: only living areas added; '; else out := out || 'THE IMPORTER CHANGED BEYOND LIVING AREAS; '; end if;
  x := pg_get_functiondef('public.agent_appraisal_new_version(uuid)'::regprocedure);
  x := replace(replace(x, 'bathrooms, living_areas,', 'bathrooms,'), 'c.bathrooms, c.living_areas,', 'c.bathrooms,');
  if x = nv_before then out := out || 'the updated version: only living areas added; '; else out := out || 'THE UPDATED VERSION CHANGED BEYOND LIVING AREAS; '; end if;
  x := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  if replace(x, ' ''living_areas'', c.living_areas,', '') = sb_before then out := out || 'the snapshot build: only living areas added; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND LIVING AREAS; '; end if;

  -- ── the column: 0 to 9, or not known ──
  update public.appraisal_comps set living_areas = 0 where id = ca; update public.appraisal_comps set living_areas = 9 where id = ca;
  begin update public.appraisal_comps set living_areas = 10 where id = ca; out := out || 'TEN LIVING AREAS ACCEPTED; ';
  exception when check_violation then out := out || '10 refused; '; end;
  begin update public.appraisal_comps set living_areas = -1 where id = ca; out := out || 'MINUS ONE ACCEPTED; ';
  exception when check_violation then out := out || '-1 refused; '; end;
  update public.appraisal_comps set living_areas = 2 where id = ca;

  -- ── a pack: read, kept when blank, refused when wrong ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_comps_import(aid, jsonb_build_object('format', 'mre.comps/1', 'source', 'reinz', 'comps', jsonb_build_array(
    jsonb_build_object('address', 'RB 2 Pack Road, Rbvale', 'price', 560000, 'living_areas', 3, 'ref', 'RB-L1'),
    jsonb_build_object('address', 'RB 3 Pack Road, Rbvale', 'price', 570000, 'living_areas', '2', 'ref', 'RB-L2'),
    jsonb_build_object('address', 'RB 1 Before Road, Rbvale', 'price', 541000),
    jsonb_build_object('address', 'RB 4 Pack Road, Rbvale', 'price', 580000, 'living_areas', 2.5, 'ref', 'RB-L4'),
    jsonb_build_object('address', 'RB 5 Pack Road, Rbvale', 'price', 590000, 'living_areas', 12, 'ref', 'RB-L5'))));
  execute 'reset role';
  select string_agg(address || '=' || coalesce(living_areas::text, 'null'), ', ' order by address) into x from public.appraisal_comps where appraisal_id = aid;
  if x = 'RB 1 Before Road, Rbvale=2, RB 2 Pack Road, Rbvale=3, RB 3 Pack Road, Rbvale=2' and (j->>'added')::int = 2 and (j->>'updated')::int = 1 and jsonb_array_length(j->'skipped') = 2
    then out := out || 'a pack: read (number or text), a blank keeps Tim''s figure, 2.5 and 12 skipped with the reason; ';
    else out := out || 'THE PACK WENT WRONG: ' || coalesce(x, '') || ' ' || j::text || '; '; end if;
  if (j->'skipped')::text like '%living_areas must be a whole number%' and (j->'skipped')::text like '%living_areas%' then out := out || 'skips say why; '; else out := out || 'SKIP REASONS WRONG: ' || (j->'skipped')::text || '; '; end if;

  -- ── the sealed copy carries it, and the vendor's own figure ──
  j := public.appraisal_snapshot_build(aid, '{"subject":{"bedrooms":3,"bathrooms":2,"living_areas":2,"cv":610000,"junk":"x"}}'::jsonb);
  select string_agg(e->>'address' || '=' || coalesce(e->>'living_areas', 'none'), ', ' order by e->>'address') into x from jsonb_array_elements(j->'content'->'comps') e;
  if x = 'RB 1 Before Road, Rbvale=2, RB 2 Pack Road, Rbvale=3, RB 3 Pack Road, Rbvale=2' then out := out || 'sealed comparables carry living areas; '; else out := out || 'SEALED COMPS WRONG: ' || coalesce(x, '') || '; '; end if;
  if j->'content'->'subject' = '{"bedrooms":3,"bathrooms":2,"living_areas":2}'::jsonb then out := out || 'sealed Yours: living areas kept, the rating valuation and anything else left out; ';
    else out := out || 'SEALED SUBJECT WRONG: ' || (j->'content'->'subject')::text || '; '; end if;
  update public.appraisal_comps set living_areas = null where address = 'RB 3 Pack Road, Rbvale' and appraisal_id = aid;
  j := public.appraisal_snapshot_build(aid, null);
  select e into c from jsonb_array_elements(j->'content'->'comps') e where e->>'address' = 'RB 3 Pack Road, Rbvale';
  if not (c ? 'living_areas') then out := out || 'not known: left out of the copy (never 0); '; else out := out || 'A NULL WAS SEALED: ' || c::text || '; '; end if;

  -- ── sent, then an updated version: its comparables keep their living areas ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'RB living', body);
  select count(*) into n from public.appraisal_snapshots where appraisal_id = aid and content->'comps' @> '[{"living_areas":3}]'::jsonb;
  if n = 1 then out := out || 'sent: sealed with living areas; '; else out := out || 'NOT SEALED WITH LIVING AREAS; '; end if;
  begin update public.appraisal_comps set living_areas = 4 where appraisal_id = aid; out := out || 'A SENT COMPARABLE CHANGED; ';
  exception when others then out := out || 'a sent comparable''s living areas never change; '; end;
  j := public.agent_appraisal_new_version(aid); nid := (j->>'appraisal_id')::uuid;
  execute 'reset role';
  select string_agg(address || '=' || coalesce(living_areas::text, 'null'), ', ' order by address) into x from public.appraisal_comps where appraisal_id = nid;
  if x = 'RB 1 Before Road, Rbvale=2, RB 2 Pack Road, Rbvale=3, RB 3 Pack Road, Rbvale=null' then out := out || 'the updated version copies living areas; '; else out := out || 'UPDATED VERSION WRONG: ' || coalesce(x, '') || '; '; end if;

  raise exception 'ROLLBACK %', out;
end $t$;
