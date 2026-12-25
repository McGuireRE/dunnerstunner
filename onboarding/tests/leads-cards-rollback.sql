-- Rollback test for migration 099 (Leads and People as picture tiles: sources, signs, tags, interest, a person's picture).
-- Run with onboarding/tests/leads-cards-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs
-- the checks and then raises, which undoes it all. Nothing is kept: no column, check, index, function or row.
-- Each check ends "true" when it is right; "false", or words in CAPITALS, mean something was wrong; the first line counts them.
-- Needs 078, and 083 and 097 applied first (099 stops without them). Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the
-- builder) as well as on the local stand-in. It only reads what is already there (to show nothing stored changes) and writes invented
-- rows of its own inside the block (names Rbsomething, emails at example.com, addresses "900n Rbtile Street, Rbvale", numbers 021 000
-- 00xx), all undone by the final raise. Nothing is emailed or texted. It prints true or false only: never a name, number, address or
-- email from a real row. Applying 099 inside it takes the locks of leads, crm_contacts and crm_property_links (columns and checks), so on
-- live it is run at a quiet time.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; x text; y text; n int; fnn text; b0 text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-lc-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  was jsonb := '{"contact_how_word":"9c57ca1b157e19de94d93156d25e34ac","agent_contact_save":"f53ede07cdf1be3649aadfabf574bc63","agent_lead_create":"c801a33c2398f894aaf899cf268d1eae","agent_lead_save":"e21127acedcc5f5e1b93acfd60c37bdd","agent_lead_person":"5f8e7d706550b3d9b28186c055897be1","agent_leads":"6539dcf97328d2d7981ea055b412f557","agent_lead_get":"4a5577a249e10b888a048b9368b8843c","agent_lead_use_record":"6d5f14841e167080de2ed29b35a55461","agent_person_link_resolve":"501e2fee05ad478c982b1d7bc99fd665","agent_person_archive":"c7cef193fa13420bbb3bdc8367c47fe6","agent_person_get":"41c7ebec3fb6504f598d6644a0163beb","contact_change_group":"8e19d17d90a4370ad06d0fe490dab13c","contact_change_state":"01f60f0e8eff318185c15e8e92f04cd3","contact_change_fits":"0025f2c285a6e5e7bdb1148bebb84c1d","contact_change_can_undo":"84a429e7f505be894678413be94dd137","agent_person_change_undo":"d56a82bd5781ec1a5f284c0ee1b85bd9","agent_person_double_join":"06f44a8468555540368ac159210fdee7","agent_home_double_join":"dc94219d4841d5512f27982ec17e6874","agent_goal_double_join":"7b5664891f554a8f5b9885aadea9adb4"}';
  replaced text[] := array['contact_how_word', 'agent_contact_save', 'agent_lead_create', 'agent_lead_save', 'agent_lead_person', 'agent_leads', 'agent_lead_get', 'agent_lead_use_record', 'agent_person_link_resolve', 'agent_person_archive', 'agent_person_get', 'contact_change_group', 'contact_change_state', 'contact_change_fits', 'contact_change_can_undo', 'agent_person_change_undo', 'agent_person_double_join', 'agent_home_double_join', 'agent_goal_double_join'];
  tims text[] := array['agent_lead_sources', 'agent_tags', 'agent_person_tag', 'agent_person_interest', 'agent_person_card', 'agent_people_cards'];
  lists text[] := array['crm_sources', 'lead_sign_keys', 'lead_signs_ok', 'crm_tag_clean', 'crm_tag_fold'];
  inner_ text[] := array['lead_source_in', 'lead_signs_in', 'lead_source_read', 'person_card_fits', 'person_card_doc', 'person_tags_json', 'person_interests_json', 'person_find_text', 'lead_tile_json', 'person_join_carry', 'person_join_take'];
  acl_before jsonb := '{}'; dbl_before text; fns_before text; trg_before text; pol_before text; leads_before text; people_before text; links_before text; sig_before text; guard_before text; props_n int;
  l1 uuid; l2 uuid; l3 uuid; l4 uuid; l5 uuid; l6 uuid; l7 uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid; c6 uuid; c7 uuid; pf uuid; pr1 uuid; pr2 uuid; hs uuid; doc uuid; doc2 uuid; doc3 uuid; doc4 uuid; doc5 uuid; src text; pp uuid; ll uuid; ag uuid; lk uuid; lk2 uuid; ch uuid; tg uuid; pl uuid; old_ uuid;
  today date := (now() at time zone 'Pacific/Auckland')::date; tl_before int;
begin
  perform set_config('lock_timeout', '3s', true);   -- on live it gives way rather than make anyone queue behind it
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.crm_contact_changes') is null or to_regclass('public.for_sale_homes') is null then raise exception 'STOPPED: 067 or 072 is not here, so 099 was not run'; end if;
  if to_regprocedure('public.person_carry_no(uuid,uuid)') is null then raise exception 'STOPPED: 083 ("Same person" never loses a no) is not here. It goes on first, so 099 was not run'; end if;
  if to_regprocedure('public.person_join_rest(uuid,uuid,uuid)') is null then raise exception 'STOPPED: 097 (the check for doubles) is not here. It goes on first, so 099 was not run'; end if;
  if to_regprocedure('public.crm_sources()') is not null then raise exception 'STOPPED: 099 is already applied here'; end if;

  -- ── before 099 ──
  for fnn in select jsonb_object_keys(was) loop
    select p.prosrc, coalesce(p.proacl::text, '') into b0, x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fnn;
    acl_before := acl_before || jsonb_build_object(fnn, x);
    if md5(b0) is distinct from was->>fnn then out := out || upper(fnn) || ' HERE IS NOT THE LIVE BODY 099 WAS WRITTEN FROM; '; end if;
  end loop;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (replaced);
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || ':' || md5(pg_get_functiondef(tgfoid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into leads_before from public.leads q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into people_before from public.crm_contacts q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into links_before from public.crm_property_links q;
  select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));

  -- (whole-line comments left out, as the block that applies 099 leaves them out)
  select string_agg(p.proname || ':' || md5((select string_agg(q.v, E'\n' order by q.i) from regexp_split_to_table(p.prosrc, E'\n') with ordinality q(v, i) where q.v !~ '^\s*--')), ',' order by p.proname) into dbl_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'agent\_%\_double\_join';

  execute $mig$__MIGRATION__$mig$;

  -- ── applying 099 changes nothing stored, and no other function, trigger or policy ──
  select md5(coalesce(string_agg((to_jsonb(q) - 'source' - 'signs')::text, '|' order by q.id), '')) into x from public.leads q;
  out := out || 'no lead changed: ' || (x = leads_before) || '; ';
  out := out || 'every lead has no source and no signs yet: ' || (not exists (select 1 from public.leads where source is not null or signs <> '{}')) || '; ';
  select md5(coalesce(string_agg((to_jsonb(q) - 'card_doc_id')::text, '|' order by q.id), '')) into x from public.crm_contacts q;
  out := out || 'no person changed: ' || (x = people_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.crm_property_links q;
  out := out || 'no link to a home changed: ' || (x = links_before) || '; ';
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (replaced || tims || lists || inner_);
  out := out || 'no other function changed: ' || (x = fns_before) || '; ';
  out := out || 'the functions 099 makes are the ones named, none here before: ' || ((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || lists || inner_)) = cardinality(tims || lists || inner_)
    and not exists (select 1 from unnest(string_to_array(fns_before, ',')) f where split_part(f, ':', 1) = any (tims || lists || inner_))) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || ':' || md5(pg_get_functiondef(tgfoid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal;
  out := out || 'no trigger changed, the signed-record guards among them: ' || (x = trg_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q;
  out := out || 'no policy changed: ' || (x = pol_before) || '; ';
  for fnn in select jsonb_object_keys(was) loop
    select coalesce(p.proacl::text, '') into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fnn;
    if x is distinct from acl_before->>fnn then out := out || upper(fnn) || ' GRANTS CHANGED; '; end if;
  end loop;
  -- "Same person" is 083's, line for line, but for the lines marked 099
  select string_agg(q.v, E'\n' order by q.i) into x from pg_proc p, regexp_split_to_table(p.prosrc, E'\n') with ordinality q(v, i) where p.oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure and q.v !~ '-- 099';
  out := out || 'the join is as 083 left it, but for two lines marked 099: ' || (md5(x) = was->>'agent_person_link_resolve' and (select count(*) = 2 from pg_proc p, regexp_split_to_table(p.prosrc, E'\n') v where p.oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure and v ~ '-- 099')) || '; ';
  -- the three joins of the check for doubles are 097's, line for line, but for the lines marked 099
  select string_agg(p.proname || ':' || md5((select string_agg(q.v, E'\n' order by q.i) from regexp_split_to_table(p.prosrc, E'\n') with ordinality q(v, i) where q.v !~ '^\s*--' and q.v !~ '-- 099')), ',' order by p.proname) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'agent\_%\_double\_join';
  select string_agg(p.proname || ' ' || (select count(*) from regexp_split_to_table(p.prosrc, E'\n') v where v ~ '-- 099'), ', ' order by p.proname) into y from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'agent\_%\_double\_join';
  out := out || 'the three joins of doubles are as 097 left them, but for the two or three lines each marked 099: ' || (x = dbl_before and y = 'agent_goal_double_join 3, agent_home_double_join 2, agent_person_double_join 2') || '; ';
  -- a second run, or a join changed since 083, stops in words
  ok := true; begin execute $m2$__GUARD__$m2$; ok := false; exception when others then ok := sqlerrm like 'STOPPED: agent_person_link_resolve is not the one 083 left%Nothing was changed%'; end;
  out := out || 'over a changed join it stops by itself: ' || coalesce(ok, false) || '; ';
  out := out || 'the replaced functions keep search path public: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (replaced) and not coalesce('search_path=public' = any (p.proconfig), false))) || '; ';
  out := out || 'Tim''s new functions: definer, search path public, signed-in only: ' || ((select bool_and(p.prosecdef and 'search_path=public' = any (p.proconfig) and has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims))
    and not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || lists || inner_) and a.grantee = 0)) || '; ';
  out := out || 'each checks it is Tim first: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims) and p.prosrc !~ 'begin\s+if not public\.is_agent\(\)')) || '; ';
  out := out || 'the helpers open to nobody signed in: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (inner_) and (has_function_privilege('authenticated', p.oid, 'EXECUTE') or has_function_privilege('anon', p.oid, 'EXECUTE')))) || '; ';
  out := out || 'the fixed lists: signed in and the service, not anon: ' || ((select bool_and(has_function_privilege('authenticated', p.oid, 'EXECUTE') and has_function_privilege('service_role', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (lists))) || '; ';
  -- live's API connection refuses an UPDATE or DELETE with no WHERE
  out := out || 'every update and delete in the new functions has a where: ' || (not exists (select 1 from pg_proc p, regexp_split_to_table(regexp_replace(p.prosrc, '--[^\n]*', '', 'g'), ';') s where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_)
      and s ~* '(^|\s)(update\s+public\.|delete\s+from)' and s !~* '\swhere\s')) || '; ';
  out := out || 'every source has its words: ' || (not exists (select 1 from unnest(public.crm_sources()) s where public.contact_how_word(s) = 'Not noted') and cardinality(public.crm_sources()) = 12 and public.contact_how_word('letter') = 'Golden Letters') || '; ';

  perform set_config('request.jwt.claims', agent, true);
  select count(*) into props_n from public.properties where not profile_only;

  -- ── sources and signs on a lead ──
  j := public.agent_lead_create('{"kind":"seller","place":"RB over the road from the hall","source":"letter","signs":["scaffolding","vacant","vacant"],"came_from":"RB round one","client_key":"rb-lc-key-0001"}');
  l1 := (j->>'id')::uuid;
  out := out || 'a description lead keeps its source and signs, in the list''s order, once each: ' || ((select source = 'letter' and signs = array['vacant', 'scaffolding'] and came_from = 'RB round one' and contact_id is null from public.leads where id = l1)) || '; ';
  j := public.agent_lead_create('{"kind":"seller","place":"RB again","source":"event","client_key":"rb-lc-key-0001"}');
  out := out || 'sent again with its key it is the same lead, unchanged: ' || ((j->>'id')::uuid = l1 and (j->>'already_saved')::boolean and (select source from public.leads where id = l1) = 'letter') || '; ';
  ok := true; begin perform public.agent_lead_create('{"kind":"seller","place":"RB bad","source":"gossip"}'); ok := false; exception when others then ok := sqlerrm = 'Choose where it came from'; end;
  begin perform public.agent_lead_create('{"kind":"seller","place":"RB bad","signs":["moat"]}'); ok := false; exception when others then ok := ok and sqlerrm = 'Choose what tipped you off from the list'; end;
  begin perform public.agent_lead_create('{"kind":"seller","place":"RB bad","signs":"vacant"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Choose what tipped you off from the list'; end;
  out := out || 'a source or a sign off the lists is refused: ' || coalesce(ok, false) || '; ';
  ok := true; begin update public.leads set signs = array['skip', 'skip'] where id = l1; ok := false; exception when check_violation then null; end;
  begin update public.leads set signs = array[null]::text[] where id = l1; ok := false; exception when check_violation then null; end;
  begin update public.leads set source = 'gossip' where id = l1; ok := false; exception when check_violation then null; end;
  out := out || 'the table refuses them too, and repeats: ' || coalesce(ok, false) || '; ';
  -- Add the owner: someone new takes the lead's source as How you met
  j := public.agent_lead_person(l1, '{"as":"main","name":"Tilly Rbtile","phone":"+64 21 000 0041","email":"Tilly.Rbtile@example.com"}'); c1 := (j->>'contact_id')::uuid;
  out := out || 'the owner added is met the way the lead came in: ' || ((select how_met = 'letter' from public.crm_contacts where id = c1)) || '; ';
  j := public.agent_lead_person(l1, '{"as":"neighbour","name":"Ned Rbnextdoor"}');
  out := out || 'someone around them is not: ' || ((select how_met is null from public.crm_contacts where id = (j->>'contact_id')::uuid)) || '; ';
  j := public.agent_lead_create('{"kind":"seller","address":"9001 Rbtile Street, Rbvale","source":"event","name":"Tilly Rbtile","email":"tilly.rbtile@example.com"}'); l2 := (j->>'id')::uuid; pr1 := (j->>'property_id')::uuid;
  out := out || 'someone already on record keeps theirs: ' || ((select contact_id = c1 from public.leads where id = l2) and (select how_met = 'letter' from public.crm_contacts where id = c1)) || '; ';
  j := public.agent_lead_create('{"kind":"buyer","place":"RB Rbvale, 3 bedrooms","source":"open_home","name":"Bo Rbbuyer","phone":"021 000 0042"}'); l3 := (j->>'id')::uuid; c2 := (j->'person'->>'contact_id')::uuid;
  out := out || 'a new buyer takes it too: ' || ((select how_met = 'open_home' from public.crm_contacts where id = c2)) || '; ';
  -- a person made with no source stays empty; setting the lead's source later never reaches them
  j := public.agent_lead_create('{"kind":"seller","place":"RB by the creek","came_from":"RB facebook post","name":"Cass Rbcreek"}'); l4 := (j->>'id')::uuid; c3 := (j->'person'->>'contact_id')::uuid;
  j := public.agent_lead_save(l4, '{"source":"online","signs":["tidy","other"]}');
  out := out || 'saved later on the lead page, the person is left alone: ' || (j->>'source' = 'online' and j->'signs' = '["tidy","other"]' and j->>'came_from' = 'RB facebook post' and (select how_met is null from public.crm_contacts where id = c3)) || '; ';
  j := public.agent_lead_save(l4, '{"notes":"RB a note"}');
  out := out || 'a save that names neither keeps both: ' || (j->>'source' = 'online' and j->'signs' = '["tidy","other"]') || '; ';
  j := public.agent_lead_save(l4, '{"source":"","signs":[]}');
  out := out || 'and both can be cleared: ' || (j->>'source' is null and j->'signs' = '[]') || '; ';

  -- ── the sales report's leads, and the suggested sources ──
  insert into public.leads (kind, place, came_from) values ('buyer', 'RB report reader', 'Dunedin sales report, online') returning id into l5;
  out := out || 'a sales report lead reads as one, stored empty: ' || ((select e->>'source' from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l5::text) = 'sales_report' and public.agent_lead_get(l5)->>'source' = 'sales_report' and (select source is null from public.leads where id = l5)) || '; ';
  j := public.agent_lead_create('{"kind":"seller","place":"RB corner","came_from":"RB word of mouth"}'); l6 := (j->>'id')::uuid;
  ok := true; begin perform public.agent_lead_sources(jsonb_build_array(jsonb_build_object('id', l6, 'source', 'referral'), jsonb_build_object('id', gen_random_uuid(), 'source', 'online'))); ok := false; exception when others then ok := sqlerrm = 'Lead not found'; end;
  begin perform public.agent_lead_sources(jsonb_build_array(jsonb_build_object('id', l6, 'source', 'referral'), jsonb_build_object('id', l4, 'source', 'gossip'))); ok := false; exception when others then ok := ok and sqlerrm = 'Choose where it came from'; end;
  begin perform public.agent_lead_sources(jsonb_build_array(jsonb_build_object('id', l6, 'source', 'referral'), jsonb_build_object('id', l6, 'source', 'online'))); ok := false; exception when others then ok := ok and sqlerrm = 'The same lead is there twice'; end;
  begin perform public.agent_lead_sources('[]'); ok := false; exception when others then ok := ok and sqlerrm = 'Nothing to save'; end;
  out := out || 'one wrong tick saves none of them: ' || (ok and (select source is null from public.leads where id = l6)) || '; ';
  j := public.agent_lead_sources(jsonb_build_array(jsonb_build_object('id', l6, 'source', 'referral'), jsonb_build_object('id', l4, 'source', 'online'), jsonb_build_object('id', l1, 'source', 'event')));
  out := out || 'the ticks save, a source already there stays: ' || (j = '{"saved":2,"kept":1}' and (select source from public.leads where id = l6) = 'referral' and (select source from public.leads where id = l4) = 'online' and (select source from public.leads where id = l1) = 'letter') || '; ';

  -- ── tags ──
  j := public.agent_person_tag(c1, '  Choir   friend ');
  tg := (j->'tag'->>'id')::uuid;
  out := out || 'a tag is made with single spaces: ' || (j->'tag'->>'name' = 'Choir friend' and (j->>'changed')::boolean) || '; ';
  j := public.agent_person_tag(c2, 'choir FRIEND', true);
  out := out || 'typed another way it is the same tag: ' || ((j->'tag'->>'id')::uuid = tg and j->'tag'->>'name' = 'Choir friend') || '; ';
  ok := true; begin insert into public.crm_tags (name) values (' CHOIR friend'); ok := false; exception when unique_violation then null; end;
  begin insert into public.crm_tags (name) values (repeat('a', 41)); ok := false; exception when check_violation then null; end;
  begin insert into public.crm_tags (name) values ('  '); ok := false; exception when check_violation then null; end;
  begin perform public.agent_person_tag(c1, repeat('a', 41)); ok := false; exception when others then ok := ok and sqlerrm = 'That is too long (40 characters at most)'; end;
  begin perform public.agent_person_tag(c1, '   '); ok := false; exception when others then ok := ok and sqlerrm = 'Type the tag'; end;
  begin insert into public.crm_tags (name) values (E'Choir\u00a0friend'); ok := false; exception when unique_violation then null; end;
  out := out || 'no near-duplicate, no empty and no long tag: ' || coalesce(ok, false) || '; ';
  -- any kind of space is a space, whatever this database's locale says of them: non-breaking, narrow, ideographic, a tab, a line break
  ok := true; foreach x in array array[E'Choir\u00a0friend', E'\u00a0choir\u202ffriend\u00a0', E'\u3000Choir\u2009\u00a0friend', E'Choir\tfriend', E'choir\nfriend\u2028', E'Choir\u0085FRIEND'] loop
    j := public.agent_person_tag(c2, x); ok := ok and (j->'tag'->>'id')::uuid = tg and not (j->>'changed')::boolean; end loop;
  begin perform public.agent_person_tag(c1, E'\u00a0\u2003'); ok := false; exception when others then ok := ok and sqlerrm = 'Type the tag'; end;
  j := public.agent_person_tag(c2, E'Rb\u00a0Brass \u2003band', true); ok := ok and j->'tag'->>'name' = 'Rb Brass band'; perform public.agent_person_tag(c2, E'RB brass\u00a0band', false);
  out := out || 'any kind of space is one space, so the tag is the same one: ' || (ok and not exists (select 1 from public.crm_contact_tags y where y.contact_id = c2 and y.tag_id = (j->'tag'->>'id')::uuid)) || '; ';
  -- what nobody can see: a character with no width, an accent typed as its own character, or both
  ok := true; foreach x in array array[E'Choir\u200b friend', E'\u200bCho\u200cir\u200d fri\u2060end', E'\ufeffchoir friend\ufeff', E'Cho\u00adir fri\u00adend', E'\u200eChoir\u200f friend', E'\u202aChoir\u202b fr\u202ciend\u202d\u202e', E'\u2066Choir \u2067fri\u2068end\u2069'] loop
    j := public.agent_person_tag(c2, x); ok := ok and (j->'tag'->>'id')::uuid = tg and not (j->>'changed')::boolean; end loop;
  j := public.agent_person_tag(c2, E'Rb Cafe\u0301 crowd'); ok := ok and (j->>'changed')::boolean and j->'tag'->>'name' = E'Rb Caf\u00e9 crowd';
  j2 := public.agent_person_tag(c2, E'RB CAF\u00c9 crowd'); ok := ok and j2->'tag'->>'id' = j->'tag'->>'id' and not (j2->>'changed')::boolean;
  j2 := public.agent_person_tag(c2, E'rb cafe\u200b\u0301 Crowd'); ok := ok and j2->'tag'->>'id' = j->'tag'->>'id';
  j2 := public.agent_person_tag(c2, 'Rb Cafe crowd'); ok := ok and j2->'tag'->>'id' <> j->'tag'->>'id';   -- without its accent it is another word
  begin insert into public.crm_tags (name) values (E'Rb Cafe\u0301 crowd'); ok := false; exception when unique_violation then null; end;
  begin insert into public.crm_tags (name) values (E'Choir\u200bfriend'); exception when unique_violation then ok := false; end;   -- no space there, so not that tag
  begin perform public.agent_person_tag(c1, E'\u200b\u2060\u00ad\u200f\u2069'); ok := false; exception when others then ok := ok and sqlerrm = 'Type the tag'; end;
  out := out || 'two tags that look the same are one: ' || coalesce(ok, false) || '; ';
  out := out || 'the fold can stand in an index: ' || ((select bool_and(p.provolatile = 'i') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('crm_tag_clean', 'crm_tag_fold')) and exists (select 1 from pg_index i where i.indexrelid = 'public.crm_tags_fold'::regclass and i.indisunique and i.indisvalid)) || '; ';
  perform public.agent_person_tag(c2, E'Rb Caf\u00e9 crowd', false); perform public.agent_person_tag(c2, 'Rb Cafe crowd', false);
  out := out || 'the list says how many people: ' || ((select e->>'people' from jsonb_array_elements(public.agent_tags()) e where e->>'id' = tg::text) = '2') || '; ';
  select count(*) into n from public.crm_contact_changes where contact_id = c1;
  j := public.agent_person_tag(c1, 'Choir friend'); j2 := public.agent_person_tag(c1, 'RB never had');
  perform public.agent_person_tag(c1, 'RB never had', false); perform public.agent_person_tag(c1, 'RB never had', false); perform public.agent_person_tag(c1, 'RB no such tag', false);
  out := out || 'each real change kept once, repeats not: ' || (not (j->>'changed')::boolean and (select count(*) from public.crm_contact_changes where contact_id = c1) = n + 2) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = c1 and what = 'tag_add' and target = tg;
  out := out || 'adding a tag can be undone: ' || (public.contact_change_can_undo(ch)) || '; ';
  perform public.agent_person_change_undo(ch);
  out := out || 'undone, it is off them and still on the other: ' || (not exists (select 1 from public.crm_contact_tags where contact_id = c1 and tag_id = tg) and exists (select 1 from public.crm_contact_tags where contact_id = c2 and tag_id = tg)) || '; ';
  perform public.agent_person_tag(c1, 'Choir friend'); perform public.agent_person_tag(c1, 'choir friend', false);
  select id into ch from public.crm_contact_changes where contact_id = c1 and what = 'tag_remove' and target = tg order by at desc limit 1;
  perform public.agent_person_change_undo(ch);
  out := out || 'taking one off can be undone: ' || (exists (select 1 from public.crm_contact_tags where contact_id = c1 and tag_id = tg)) || '; ';
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then null; end;
  out := out || 'and only once: ' || coalesce(ok, false) || '; ';

  -- ── interested in ──
  insert into public.properties (address) values ('9002 Rbtile Street, Rbvale') returning id into pf;
  j := public.agent_person_interest(c2, jsonb_build_object('how', 'enquired', 'on', '2026-12-09', 'property_id', pf)); lk := (j->>'id')::uuid;
  out := out || 'an enquiry on a property file: ' || ((select role = 'enquirer' and started_on = '2026-12-09' and is_current and source = 'tim' from public.crm_property_links where id = lk)) || '; ';
  j := public.agent_person_interest(c2, jsonb_build_object('how', 'open_home', 'on', '2026-12-14', 'property_id', pf)); lk2 := (j->>'id')::uuid;
  out := out || 'the open home beside it, newest first: ' || (jsonb_array_length(j->'interests') = 2 and j->'interests'->0->>'how' = 'open_home' and j->'interests'->0->>'on' = '2026-12-14') || '; ';
  perform public.agent_person_interest(c2, jsonb_build_object('how', 'open_home', 'on', '2026-12-01', 'property_id', pf));
  out := out || 'an earlier date again changes nothing: ' || ((select started_on = '2026-12-14' from public.crm_property_links where id = lk2) and (select count(*) from public.crm_contact_changes where contact_id = c2 and target = lk2) = 1) || '; ';
  perform public.agent_person_interest(c2, jsonb_build_object('how', 'open_home', 'on', '2026-12-20', 'property_id', pf));
  out := out || 'the later date wins, one row: ' || ((select started_on = '2026-12-20' from public.crm_property_links where id = lk2) and (select count(*) from public.crm_property_links where contact_id = c2 and property_id = pf) = 2) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = c2 and what = 'interest_add' and target = lk2 order by at desc limit 1;
  perform public.agent_person_change_undo(ch);
  out := out || 'undone, the earlier date is back: ' || ((select started_on = '2026-12-14' from public.crm_property_links where id = lk2)) || '; ';
  -- a typed address: the same one is that record; another way of writing it is refused; a new one is a profile only
  j := public.agent_person_interest(c1, '{"how":"viewing","on":"2026-12-10","address":"9002  rbtile Street, Rbvale"}');
  out := out || 'the same address typed is the same record: ' || ((j->>'property_id')::uuid = pf) || '; ';
  ok := true; begin perform public.agent_person_interest(c1, '{"how":"enquired","address":"9002 Rbtile St, Rbvale"}'); ok := false; exception when others then get stacked diagnostics x = pg_exception_detail; ok := sqlerrm like 'That address looks like one on record as "%Choose it, or say it is a different property' and x = 'property:' || pf; end;
  out := out || 'written another way, asked about first, with which one: ' || coalesce(ok, false) || '; ';
  j := public.agent_person_interest(c1, '{"how":"enquired","address":"9003 Rbtile Street, Rbvale"}'); pr2 := (j->>'property_id')::uuid;
  out := out || 'a new place is a profile only, today by default: ' || ((select profile_only from public.properties where id = pr2) and (j->>'on')::date = today) || '; ';
  insert into public.for_sale_homes (address, suburb) values ('9004 Rbtile Street, Rbvale', 'Rbvale') returning id into hs;
  j := public.agent_person_interest(c1, jsonb_build_object('how', 'viewing', 'for_sale_id', hs));
  out := out || 'a home for sale finds or makes its place, the suburb once: ' || ((select address = '9004 Rbtile Street, Rbvale' and profile_only from public.properties where id = (j->>'property_id')::uuid)) || '; ';
  j2 := public.agent_person_interest(c2, jsonb_build_object('how', 'viewing', 'for_sale_id', hs));
  out := out || 'and the next person has the same place: ' || (j2->>'property_id' = j->>'property_id') || '; ';
  ok := true; begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'viewing', 'on', (today + 1)::text, 'property_id', pf)); ok := false; exception when others then ok := sqlerrm = 'That date has not come yet'; end;
  begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'bought', 'property_id', pf)); ok := false; exception when others then ok := ok and sqlerrm = 'Choose how they were interested'; end;
  begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'viewing', 'on', '2026-02-31', 'property_id', pf)); ok := false; exception when others then ok := ok and sqlerrm = 'Check the date'; end;
  begin perform public.agent_person_interest(c1, '{"how":"viewing","address":"  "}'); ok := false; exception when others then ok := ok and sqlerrm = 'Add the address'; end;
  begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'viewing', 'property_id', gen_random_uuid())); ok := false; exception when others then ok := ok and sqlerrm = 'Property not found'; end;
  begin   -- a place "Use that record" has just emptied; the inner raise puts its address back
    update public.properties set address = '' where id = (j->>'property_id')::uuid;
    begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'enquired', 'property_id', j->>'property_id')); ok := false; exception when others then ok := ok and sqlerrm = 'That home has no address on record now. Choose it again'; end;
    raise exception 'put back';
  exception when others then ok := ok and sqlerrm = 'put back'; end;
  out := out || 'a day to come, a made up how, a bad date, no address, no home: refused: ' || coalesce(ok, false) || '; ';
  -- interest never reads as owning, never puts them on a file, never makes a lead or a timeline
  j := public.agent_person_get(c2);
  out := out || 'interest never reads as owning: ' || (jsonb_array_length(j->'owns') = 0 and jsonb_array_length(j->'interests') = 3) || '; ';
  out := out || 'the page says nothing of the home''s file: ' || (jsonb_array_length(j->'on_files') = 0 and not exists (select 1 from public.property_people where property_id = pf)) || '; ';
  out := out || 'no lead and no file is made from it: ' || (not exists (select 1 from public.leads where property_id in (pf, pr2)) and (select count(*) from public.properties where not profile_only) = props_n + 1) || '; ';
  select count(*) into tl_before from public.property_timelines where property_id = pr2;
  out := out || 'no timeline starts for the new place: ' || (tl_before = 0) || '; ';
  out := out || 'and the lead at another place lists no new owner: ' || (jsonb_array_length(public.agent_lead_get(l2)->'owners') = 0) || '; ';
  -- remove, and its undo
  j := public.agent_person_interest(c2, jsonb_build_object('remove', true, 'id', lk));
  out := out || 'removed: ' || (not exists (select 1 from public.crm_property_links where id = lk) and jsonb_array_length(j->'interests') = 2) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = c2 and what = 'interest_remove' and target = lk;
  perform public.agent_person_change_undo(ch);
  out := out || 'and undone, back as it was: ' || ((select role = 'enquirer' and started_on = '2026-12-09' and property_id = pf from public.crm_property_links where id = lk)) || '; ';
  select id into lk2 from public.crm_property_links where contact_id = c1 and property_id = pr1 and role = 'owner';
  ok := lk2 is not null; begin perform public.agent_person_interest(c1, jsonb_build_object('remove', true, 'id', lk2)); ok := false; exception when others then ok := ok and sqlerrm = 'Not found'; end;
  out := out || 'an owning can''t be removed as an interest: ' || (ok and exists (select 1 from public.crm_property_links where id = lk2)) || '; ';
  -- a file in Removed: not chosen, not listed, back when it is
  insert into public.record_shelf (kind, record_id, state, label) values ('property', pf, 'removed', '9002 Rbtile Street');
  ok := true; begin perform public.agent_person_interest(c1, jsonb_build_object('how', 'enquired', 'property_id', pf)); ok := false; exception when others then ok := sqlerrm = 'That address is a property file in Removed'; end;
  begin perform public.agent_person_interest(c1, '{"how":"enquired","address":"9002 Rbtile St, Rbvale"}'); ok := false; exception when others then ok := ok and sqlerrm = 'That address is a property file in Removed'; end;
  out := out || 'a file in Removed is refused and not listed: ' || (ok and not exists (select 1 from jsonb_array_elements(public.agent_person_get(c2)->'interests') i where i->>'property_id' = pf::text)) || '; ';
  delete from public.record_shelf where kind = 'property' and record_id = pf;
  out := out || 'brought back, it is listed again: ' || (exists (select 1 from jsonb_array_elements(public.agent_person_get(c2)->'interests') i where i->>'property_id' = pf::text)) || '; ';

  -- ── archive: an interest on a property file doesn't hold them ──
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Ida Rbinterest', 'lead', 'unknown', 'contact') returning id into c4;
  perform public.agent_person_interest(c4, jsonb_build_object('how', 'enquired', 'property_id', pf));
  j := public.agent_person_archive(c4);
  out := out || 'someone only interested in a file''s home can be archived: ' || (j->>'archived_at' is not null) || '; ';
  update public.crm_contacts set archived_at = null, archived_by = null, status = 'active' where id = c4;
  insert into public.crm_property_links (contact_id, property_id, role, source) values (c4, pf, 'owner', 'tim');
  ok := true; begin perform public.agent_person_archive(c4); ok := false; exception when others then ok := sqlerrm = 'They are on a property file, so they stay'; end;
  out := out || 'an owner still can''t: ' || coalesce(ok, false) || '; ';

  -- ── their picture ──
  insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source, title) values (c2, 'Photo', 'rb-face.jpg', 'people/' || c2 || '/photos/rb-face.jpg', 'people/' || c2 || '/photos/rb-face-t.jpg', 'property-files', 'image/jpeg', 'uploaded', 'RB at the open home') returning id into doc;
  insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c1, 'Photo', 'rb-other.jpg', 'people/' || c1 || '/photos/rb-other.jpg', 'people/' || c1 || '/photos/rb-other-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc2;
  j := public.agent_person_card(c2, doc);
  out := out || 'a photo filed with them is their picture: ' || ((select card_doc_id = doc from public.crm_contacts where id = c2) and public.agent_person_get(c2)->>'card_doc_id' = doc::text and (select e->>'person_card_doc_id' from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l3::text) = doc::text) || '; ';
  ok := true; begin perform public.agent_person_card(c2, doc2); ok := false; exception when others then ok := sqlerrm = 'That picture is not filed with them'; end;
  out := out || 'someone else''s photo is refused: ' || coalesce(ok, false) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = c2 and what = 'picture';
  perform public.agent_person_change_undo(ch);
  out := out || 'undone, no picture: ' || ((select card_doc_id is null from public.crm_contacts where id = c2)) || '; ';
  perform public.agent_person_card(c2, doc); perform public.agent_person_card(c2, doc);
  out := out || 'picked again, kept once: ' || ((select count(*) from public.crm_contact_changes where contact_id = c2 and what = 'picture' and undo_of is null) = 2) || '; ';
  update public.property_documents set archived_at = now(), archived_by = 'rb' where id = doc;
  out := out || 'archived, it stops showing: ' || (public.agent_person_get(c2)->>'card_doc_id' is null) || '; ';
  update public.property_documents set archived_at = null, archived_by = null where id = doc;

  -- ── what the tiles read ──
  insert into public.crm_tasks (title, due_at, contact_id) values ('RB ring them', now() - interval '3 days', c2);
  perform public.agent_lead_step(l3, jsonb_build_object('title', 'RB call back', 'due_on', (today + 3)::text));
  perform public.agent_lead_touch(l3, '{"channel":"call","summary":"RB rang"}');
  select e into j from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l3::text;
  out := out || 'a tile''s tasks and overdue: ' || (j->>'tasks_open' = '2' and j->>'tasks_overdue' = '1' and jsonb_array_length(j->'task_ids') = 2) || '; ';
  out := out || 'its last touch: ' || ((j->>'last_touch')::timestamptz > now() - interval '1 day') || '; ';
  out := out || 'its tags and interests: ' || (j->'tags'->0->>'name' = 'Choir friend' and jsonb_array_length(j->'interests') = 3 and j->'interests'->0->>'contact_id' = c2::text) || '; ';
  select e into j from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l1::text;
  out := out || 'search finds the name, the place, the note, the email and the number however it was typed: ' || (j->>'find' like '%tilly rbtile%' and j->>'find' like '%over the road from the hall%' and j->>'find' like '%rb round one%'
    and j->>'find' like '%tilly.rbtile@example.com%' and j->>'find' like '%64210000041%' and j->>'find' like '%0210000041%' and j->>'find' = lower(j->>'find')) || '; ';
  out := out || 'a goal with nobody on it still reads: ' || ((select e->>'find' like '%rb corner%' and e->'tags' = '[]' and e->>'last_touch' is null from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l6::text)) || '; ';
  out := out || 'agent_leads keeps what it had: ' || ((select e ? 'step' and e ? 'people' and e ? 'doubts' and e ? 'card_doc_id' and e ? 'came_from' and e ? 'relationship' from jsonb_array_elements(public.agent_leads()) e where e->>'id' = l1::text)) || '; ';
  j := public.agent_people_cards();
  select e into j2 from jsonb_array_elements(j) e where e->>'id' = c1::text;
  out := out || 'people as tiles, leads included, once each: ' || ((select count(*) from jsonb_array_elements(j) e where e->>'id' in (c1::text, c2::text, c3::text)) = 3 and j2->>'relationship' = 'lead' and j2->>'how_met' = 'letter') || '; ';
  out := out || 'their homes are what they own, never what interested them: ' || (jsonb_array_length(j2->'homes') = (select count(*) from public.crm_property_links z where z.contact_id = c1 and z.role = 'owner' and z.property_id = pr1) and not exists (select 1 from jsonb_array_elements(j2->'homes') h where h->>'property_id' = pf::text)) || '; ';
  out := out || 'with their goals: ' || (jsonb_array_length(j2->'leads') = 2) || '; ';
  out := out || 'nobody archived: ' || (not exists (select 1 from jsonb_array_elements(j) e join public.crm_contacts c on c.id::text = e->>'id' where c.archived_at is not null)) || '; ';

  -- ── "Use that record": the interest goes with the place ──
  j := public.agent_lead_create('{"kind":"seller","place":"RB brick place","address":"9008 Rbtile Street, Rbvale","name":"Una Rbuse"}'); l7 := (j->>'id')::uuid; old_ := (j->>'property_id')::uuid;
  perform public.agent_person_interest(c2, jsonb_build_object('how', 'enquired', 'on', '2026-12-02', 'property_id', old_));
  perform public.agent_person_interest(c2, jsonb_build_object('how', 'enquired', 'on', '2026-11-02', 'address', '9009 Rbtile Street, Rbvale')); select property_id into pl from public.crm_property_links where contact_id = c2 and role = 'enquirer' and started_on = '2026-11-02';
  j := public.agent_person_interest(c2, jsonb_build_object('how', 'viewing', 'on', '2026-12-03', 'property_id', old_)); lk := (j->>'id')::uuid; perform public.agent_person_interest(c2, jsonb_build_object('remove', true, 'id', lk));
  select id into ch from public.crm_contact_changes where contact_id = c2 and what = 'interest_remove' and target = lk; ok := public.contact_change_can_undo(ch);
  perform public.agent_lead_use_record(l7, pl, '9009 Rbtile Street, Rbvale');
  out := out || 'the interest moves to the record used, the later date kept: ' || ((select started_on = '2026-12-02' and is_current from public.crm_property_links where contact_id = c2 and property_id = pl and role = 'enquirer') and not exists (select 1 from jsonb_array_elements(public.person_interests_json(c2)) i where i->>'property_id' = old_::text)) || '; ';
  out := out || 'and the old place lets go of its address: ' || ((select address = '' from public.properties where id = old_)) || '; ';
  ok := ok and not public.contact_change_can_undo(ch); begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := ok and sqlerrm = 'That home has no address on record now. Add it again under Interested in'; end;
  out := out || 'an interest removed there before is not offered back, or put back, on a place with no address: ' || (coalesce(ok, false) and not exists (select 1 from public.crm_property_links where id = lk)) || '; ';

  -- ── "Same person": tags, interest and picture come across ──
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Kit Rbkept', 'lead', 'unknown', 'contact') returning id into c5;
  perform public.lead_method(c5, 'phone', '021 000 0077', null, 'given', null, null);
  perform public.agent_person_interest(c5, jsonb_build_object('how', 'enquired', 'on', '2026-12-01', 'property_id', pf));
  j := public.agent_lead_create('{"kind":"seller","place":"RB kit again","source":"phone","name":"Kit Rbkept","phone":"021 000 0077"}'); c6 := (j->'person'->>'contact_id')::uuid;
  if c6 = c5 or j->'person'->>'doubt' is null then out := out || 'THE DOUBT WAS NOT MADE; '; else
    perform public.agent_person_tag(c6, 'RB club'); perform public.agent_person_interest(c6, jsonb_build_object('how', 'enquired', 'on', '2026-12-18', 'property_id', pf)); perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-19', 'property_id', pf));
    insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c6, 'Photo', 'rb-kit.jpg', 'people/' || c6 || '/photos/rb-kit.jpg', 'people/' || c6 || '/photos/rb-kit-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc3;
    perform public.agent_person_card(c6, doc3);
    select id into lk from public.person_links where contact_id = c6 and doubt is not null limit 1;
    perform public.agent_person_link_resolve(lk, true);
    out := out || 'joined: tag, interests with the later date, and picture on the one kept: ' || ((select archived_at is not null from public.crm_contacts where id = c6) and exists (select 1 from jsonb_array_elements(public.person_tags_json(c5)) t where t->>'name' = 'RB club')
      and (select started_on = '2026-12-18' and is_current from public.crm_property_links where contact_id = c5 and property_id = pf and role = 'enquirer') and (select is_current from public.crm_property_links where contact_id = c5 and property_id = pf and role = 'viewing')
      and public.person_card_doc(c5) = doc3 and (select how_met is null from public.crm_contacts where id = c5)) || '; ';
  end if;

  -- the same, whatever raised the question: here a name on a property file. Both have a tag of their own and one the same; the later date is
  -- once the duplicate's, once the kept person's; one interest only the duplicate has; the kept person's own had been ended. Neither photo
  -- moves on this path, so the kept person, with no picture picked, still has none, and the duplicate's stays with the archived record
  insert into public.crm_contacts (kind, display_name, legal_name, lead_source, marketing_consent, relationship) values ('person', 'Moa Rbkeep', 'Moa Rbkeep', 'lead', 'unknown', 'contact') returning id into c5;
  perform public.lead_method(c5, 'email', 'rb-lc-moa@example.com', null, 'given', null, null);
  insert into public.property_people (property_id, legal_name, email) values (pf, 'Nia Rbdouble', 'rb-lc-moa@example.com') returning id, contact_id into pp, c6;
  select id into lk from public.person_links where source = 'property_people' and source_id = pp and contact_id = c6 and doubt is not null and doubt_contact_id = c5;
  if lk is null or c6 = c5 then out := out || 'THE FILE DOUBT WAS NOT MADE; '; else
    perform public.agent_person_tag(c5, 'RB club'); perform public.agent_person_tag(c5, 'RB keeper'); perform public.agent_person_tag(c6, 'RB club'); perform public.agent_person_tag(c6, 'RB double');
    perform public.agent_person_interest(c5, jsonb_build_object('how', 'enquired', 'on', '2026-12-01', 'property_id', pr2)); perform public.agent_person_interest(c6, jsonb_build_object('how', 'enquired', 'on', '2026-12-18', 'property_id', pr2));
    perform public.agent_person_interest(c5, jsonb_build_object('how', 'open_home', 'on', '2026-12-20', 'property_id', pr2)); perform public.agent_person_interest(c6, jsonb_build_object('how', 'open_home', 'on', '2026-12-05', 'property_id', pr2));
    perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-19', 'property_id', pr2));
    perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-08', 'property_id', pl)); insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, source) values (c5, pl, 'viewing', false, '2026-12-22', '2026-12-23', 'tim');
    insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c6, 'Photo', 'rb-nia.jpg', 'people/' || c6 || '/photos/rb-nia.jpg', 'people/' || c6 || '/photos/rb-nia-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc4;
    perform public.agent_person_card(c6, doc4);
    perform public.agent_person_link_resolve(lk, true);
    out := out || 'joined from a property file: both people''s tags, each once: ' || ((select archived_at is not null from public.crm_contacts where id = c6) and (select string_agg(t->>'name', ', ' order by t->>'name') = 'RB club, RB double, RB keeper' from jsonb_array_elements(public.person_tags_json(c5)) t)) || '; ';
    out := out || 'both people''s interests, the later date whichever had it, none ended: ' || ((select string_agg(x0.role || ' ' || x0.started_on || ' ' || x0.is_current || ' ' || coalesce(x0.ended_on::text, '-'), ', ' order by x0.role)
        = 'enquirer 2026-12-18 true -, open_home_attendee 2026-12-20 true -, viewing 2026-12-19 true -' from public.crm_property_links x0 where x0.contact_id = c5 and x0.property_id = pr2)
      and (select is_current and ended_on is null and started_on = '2026-12-08' from public.crm_property_links where contact_id = c5 and property_id = pl and role = 'viewing')
      and not exists (select 1 from public.crm_property_links d where d.contact_id = c6 and d.role in ('enquirer', 'open_home_attendee', 'viewing') and not exists (select 1 from public.crm_property_links k where k.contact_id = c5 and k.property_id = d.property_id and k.role = d.role and k.is_current and k.started_on >= d.started_on))) || '; ';
    out := out || 'they are the owner on the file now, and the list on the page reads one of each: ' || ((select contact_id = c5 from public.property_people where id = pp) and exists (select 1 from public.crm_property_links where contact_id = c5 and property_id = pf and role = 'owner' and is_current)
      and jsonb_array_length(public.agent_person_get(c5)->'interests') = 4) || '; ';
    out := out || 'their photos stay where they were, so no picture comes across: ' || ((select contact_id = c6 from public.property_documents where id = doc4) and (select card_doc_id is null from public.crm_contacts where id = c5) and public.person_card_doc(c5) is null) || '; ';
  end if;
  -- and a lawyer's link, on two files: the first answer leaves the duplicate on the other file, so nothing moves yet; the second carries. The kept
  -- person has a picture of their own picked, which stays theirs
  insert into public.crm_contacts (kind, display_name, legal_name, lead_source, marketing_consent, relationship) values ('person', 'Lana Rblaw', 'Lana Rblaw', 'lead', 'unknown', 'contact') returning id into c5;
  perform public.lead_method(c5, 'email', 'rb-lc-law@example.com', null, 'given', null, null);
  insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c5, 'Photo', 'rb-lana.jpg', 'people/' || c5 || '/photos/rb-lana.jpg', 'people/' || c5 || '/photos/rb-lana-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc5;
  perform public.agent_person_card(c5, doc5);
  insert into public.agreements (property_id) values (pf) returning id into ag;
  insert into public.lawyer_links (agreement_id, lawyer_name, firm, email) values (ag, 'Otto Rbpartner', 'Rbfirm Law', 'rb-lc-law@example.com') returning id into ll;
  select id, contact_id into lk, c6 from public.person_links where source = 'lawyer_link' and source_id = ll and doubt is not null and doubt_contact_id = c5;
  insert into public.lawyer_links (agreement_id, lawyer_name, firm, email) values (ag, 'Otto Rbpartner', 'Rbfirm Law', 'rb-lc-law@example.com') returning id into ll;
  select id into lk2 from public.person_links where source = 'lawyer_link' and source_id = ll and contact_id = c6;
  if lk is null or lk2 is null or c6 = c5 then out := out || 'THE LAWYER DOUBT WAS NOT MADE; '; else
    update public.person_links set doubt = 'RB check', doubt_contact_id = c5 where id = lk2 and doubt is null;
    perform public.agent_person_tag(c6, 'RB lawyers'); perform public.agent_person_interest(c6, jsonb_build_object('how', 'enquired', 'on', '2026-12-11', 'property_id', pr2));
    insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c6, 'Photo', 'rb-otto.jpg', 'people/' || c6 || '/photos/rb-otto.jpg', 'people/' || c6 || '/photos/rb-otto-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc4;
    perform public.agent_person_card(c6, doc4);
    perform public.agent_person_link_resolve(lk, true);
    out := out || 'a lawyer still on another link keeps their own record as it is: ' || ((select archived_at is null from public.crm_contacts where id = c6) and jsonb_array_length(public.person_tags_json(c6)) = 1 and jsonb_array_length(public.person_interests_json(c6)) = 1 and public.person_card_doc(c6) = doc4) || '; ';
    perform public.agent_person_link_resolve(lk2, true);
    out := out || 'joined from a lawyer''s link: the tag and the interest come across: ' || ((select archived_at is not null from public.crm_contacts where id = c6) and exists (select 1 from jsonb_array_elements(public.person_tags_json(c5)) t where t->>'name' = 'RB lawyers')
      and (select is_current and started_on = '2026-12-11' from public.crm_property_links where contact_id = c5 and property_id = pr2 and role = 'enquirer') and exists (select 1 from public.crm_property_links where contact_id = c5 and property_id = pf and role = 'solicitor' and is_current)) || '; ';
    out := out || 'and the kept person''s own picture stays: ' || ((select card_doc_id = doc5 from public.crm_contacts where id = c5) and public.person_card_doc(c5) = doc5) || '; ';
  end if;

  -- ── with 083: a no and everything else come across in one join, whatever raised the question ──
  -- (the rows the questions are about are made up; a photo moves only with a goal, and lead_person_join finds no goal behind a made up lead_person)
  ok := true; y := '';
  foreach src in array array['property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person'] loop
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, consent_source) values ('person', 'Rbkept ' || src, 'other', 'opted_in', 'RB asked for them') returning id into c5;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, consent_source) values ('person', 'Rbnew ' || src, 'other', 'opted_out', 'RB told you no') returning id into c6;
    insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c6, 'Photo', 'rb-new.jpg', 'people/' || c6 || '/photos/rb-new.jpg', 'people/' || c6 || '/photos/rb-new-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc4;
    perform public.agent_person_tag(c6, 'RB both'); perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-18', 'property_id', pr2)); perform public.agent_person_card(c6, doc4);
    insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c6, src, gen_random_uuid(), 'new', 'RB check', c5) returning id into lk;
    j := public.agent_person_link_resolve(lk, true);
    if not coalesce(j->'said' = '{"emails_no":true}'::jsonb and (select marketing_consent = 'opted_out' and consent_source = 'RB told you no' from public.crm_contacts where id = c5) and (select archived_at is not null from public.crm_contacts where id = c6)
      and (select count(*) = 1 from public.crm_contact_tags where contact_id = c5) and (select is_current and started_on = '2026-12-18' from public.crm_property_links where contact_id = c5 and property_id = pr2 and role = 'viewing')
      and (public.person_card_doc(c5) is not distinct from case when src = 'lead' then doc4 end) and jsonb_array_length(public.person_interests_json(c6)) = 0, false) then ok := false; y := y || src || ' '; end if;
  end loop;
  out := out || 'nine kinds of question, one join each: the no, the tag, the interest, and from a goal the picture: ' || ok || coalesce(nullif(' (' || y || ')', ' ()'), '') || '; ';
  -- a chain: the third record's question names the second, the second's the first. Joined one after the other, both people's tags and the no land on the first
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbchain one', 'other', 'opted_in') returning id into c5; insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbchain two', 'other', 'unknown') returning id into c6;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbchain three', 'other', 'opted_out') returning id into c7;
  perform public.agent_person_tag(c6, 'RB second'); perform public.agent_person_tag(c7, 'RB third'); perform public.agent_person_interest(c6, jsonb_build_object('how', 'enquired', 'on', '2026-12-03', 'property_id', pr2)); perform public.agent_person_interest(c7, jsonb_build_object('how', 'enquired', 'on', '2026-12-13', 'property_id', pr2));
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c6, 'offer_signer', gen_random_uuid(), 'new', 'RB check', c5) returning id into lk; insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c7, 'offer_signer', gen_random_uuid(), 'new', 'RB check', c6) returning id into lk2;
  perform public.agent_person_link_resolve(lk, true); j := public.agent_person_link_resolve(lk2, true);
  out := out || 'a chain: everything lands on the one kept: ' || (coalesce((j->>'contact_id')::uuid = c5 and (j->'said'->>'emails_no')::boolean, false) and (select string_agg(t->>'name', ', ' order by t->>'name') = 'RB second, RB third' from jsonb_array_elements(public.person_tags_json(c5)) t)
    and (select started_on = '2026-12-13' from public.crm_property_links where contact_id = c5 and property_id = pr2 and role = 'enquirer') and (select count(*) = 2 from public.crm_contacts where id in (c6, c7) and archived_at is not null)) || '; ';
  -- the newer record stays, as something else still names it: the no comes across now, the rest when the last question is answered
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbstay one', 'other', 'opted_in') returning id into c5; insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbstay two', 'other', 'opted_out') returning id into c6;
  perform public.agent_person_tag(c6, 'RB stays'); insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c6, 'offer_signer', gen_random_uuid(), 'new', 'RB check', c5) returning id into lk; insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c6, 'offer_signer', gen_random_uuid(), 'new', 'RB check', c5) returning id into lk2;
  j := public.agent_person_link_resolve(lk, true); ok := (j->'said'->>'emails_no')::boolean and (select marketing_consent = 'opted_out' from public.crm_contacts where id = c5) and (select archived_at is null from public.crm_contacts where id = c6) and jsonb_array_length(public.person_tags_json(c5)) = 0 and jsonb_array_length(public.person_tags_json(c6)) = 1;
  j := public.agent_person_link_resolve(lk2, true);
  out := out || 'the newer one stays for now: the no at once, the tag with the last answer: ' || coalesce(ok and not (j ? 'said') and jsonb_array_length(public.person_tags_json(c5)) = 1 and (select archived_at is not null from public.crm_contacts where id = c6), false) || '; ';

  -- ── the check for doubles (097): the second road to a join carries the same things ──
  -- two people with one number. First nobody has asked about them, so no question is answered on the way; then one of them is on a property file, so one is
  foreach src in array array['nobody asked', 'on a file'] loop
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Dee Rbtwice', 'other', 'unknown') returning id into c5; insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Dee Rbtwice again', 'other', 'unknown') returning id into c6;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c5, 'mobile', case src when 'on a file' then '021 000 0092' else '021 000 0091' end, 'tim'), (c6, 'mobile', case src when 'on a file' then '021 000 0092' else '021 000 0091' end, 'tim');
    if src = 'on a file' then insert into public.property_people (property_id, legal_name, contact_id) values (pf, 'Dee Rbtwice again', c6) returning id into pp; insert into public.person_links (contact_id, source, source_id, matched_by, property_id) values (c6, 'property_people', pp, 'tim', pf) on conflict (source, source_id) do update set contact_id = excluded.contact_id, doubt = null, doubt_contact_id = null; end if;
    perform public.agent_person_tag(c5, 'RB club'); perform public.agent_person_tag(c6, 'RB club'); perform public.agent_person_tag(c6, 'RB twice');
    perform public.agent_person_interest(c5, jsonb_build_object('how', 'enquired', 'on', '2026-12-01', 'property_id', pr2)); perform public.agent_person_interest(c6, jsonb_build_object('how', 'enquired', 'on', '2026-12-18', 'property_id', pr2));
    perform public.agent_person_interest(c5, jsonb_build_object('how', 'open_home', 'on', '2026-12-20', 'property_id', pr2)); perform public.agent_person_interest(c6, jsonb_build_object('how', 'open_home', 'on', '2026-12-05', 'property_id', pr2));
    perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-19', 'property_id', pr2));
    perform public.agent_person_interest(c6, jsonb_build_object('how', 'viewing', 'on', '2026-12-08', 'property_id', pl)); insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, source) values (c5, pl, 'viewing', false, '2026-12-22', '2026-12-23', 'tim');
    insert into public.crm_property_links (contact_id, property_id, role, started_on, source) values (c5, pl, 'owner', '2026-06-02', 'tim'), (c6, pl, 'owner', '2026-06-01', 'tim');
    insert into public.property_documents (contact_id, kind, name, path, thumb_path, bucket, mime_type, source) values (c6, 'Photo', 'rb-dee.jpg', 'people/' || c6 || '/photos/rb-dee.jpg', 'people/' || c6 || '/photos/rb-dee-t.jpg', 'property-files', 'image/jpeg', 'uploaded') returning id into doc4; perform public.agent_person_card(c6, doc4);
    j2 := public.agent_double_get('person', c5, c6);
    perform public.agent_person_tag(c6, 'RB just now'); j := public.agent_person_double_join(c5, c6, j2->>'seen');
    out := out || 'doubles, ' || src || ': a tag added since he looked is seen, and nothing is joined: ' || coalesce(j->>'state' = 'changed' and (select archived_at is null from public.crm_contacts where id = c6), false) || '; ';
    j := public.agent_person_double_join(c5, c6, public.agent_double_get('person', c5, c6)->>'seen');
    out := out || 'doubles, ' || src || ': joined with every tag: ' || coalesce(j->>'state' = 'joined' and (select archived_at is not null from public.crm_contacts where id = c6) and (select string_agg(t->>'name', ', ' order by t->>'name') = 'RB club, RB just now, RB twice' from jsonb_array_elements(public.person_tags_json(c5)) t), false) || '; ';
    out := out || 'doubles, ' || src || ': the later date whichever had it, none ended, none left behind, and owning as 097 has it: ' || coalesce((select string_agg(x0.role || ' ' || x0.started_on || ' ' || x0.is_current || ' ' || coalesce(x0.ended_on::text, '-'), ', ' order by x0.role)
        = 'enquirer 2026-12-18 true -, open_home_attendee 2026-12-20 true -, viewing 2026-12-19 true -' from public.crm_property_links x0 where x0.contact_id = c5 and x0.property_id = pr2)
      and (select string_agg(x0.role || ' ' || x0.started_on || ' ' || x0.is_current || ' ' || coalesce(x0.ended_on::text, '-'), ', ' order by x0.role) = 'owner 2026-06-01 true -, viewing 2026-12-08 true -' from public.crm_property_links x0 where x0.contact_id = c5 and x0.property_id = pl)
      and jsonb_array_length(public.person_interests_json(c5)) = 4 and jsonb_array_length(public.person_interests_json(c6)) = 0, false) || '; ';
    out := out || 'doubles, ' || src || ': the picture picked for the other one comes with its photo: ' || coalesce(public.person_card_doc(c5) = doc4, false) || '; ';
  end loop;
  -- two files for one home: someone interested in both, the same how
  insert into public.properties (address) values ('9021 Rbtile Street, Rbvale') returning id into pr1; insert into public.properties (address) values ('9021 Rbtile St, Rbvale') returning id into old_;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, source) values (c5, pr1, 'enquirer', true, '2026-12-01', null, 'tim'), (c5, old_, 'enquirer', true, '2026-12-15', null, 'tim'), (c5, pr1, 'viewing', true, '2026-12-20', null, 'tim'), (c5, old_, 'viewing', true, '2026-12-02', null, 'tim'),
    (c5, pr1, 'open_home_attendee', false, '2026-11-01', '2026-11-02', 'tim'), (c5, old_, 'open_home_attendee', true, '2026-10-01', null, 'tim'), (c1, old_, 'enquirer', true, '2026-12-05', null, 'tim'), (c1, pr1, 'owner', false, '2020-01-01', '2024-01-01', 'tim'), (c1, old_, 'owner', true, '2021-01-01', null, 'tim');
  j := public.agent_home_double_join(pr1, old_, public.agent_double_get('home', pr1, old_)->>'seen');
  out := out || 'doubles, two files for one home: each interest once, the later date, someone only on the other one too, and an owner that had ended stays ended: ' || coalesce(j->>'state' = 'joined' and (select string_agg(x0.role || ' ' || x0.started_on || ' ' || x0.is_current || ' ' || coalesce(x0.ended_on::text, '-'), ', ' order by x0.role)
      = 'enquirer 2026-12-15 true -, open_home_attendee 2026-10-01 true -, viewing 2026-12-20 true -' from public.crm_property_links x0 where x0.contact_id = c5 and x0.property_id = pr1)
    and (select string_agg(x0.role || ' ' || x0.is_current, ', ' order by x0.role) = 'enquirer true, owner false' from public.crm_property_links x0 where x0.contact_id = c1 and x0.property_id = pr1) and not exists (select 1 from public.crm_property_links where property_id = old_ and is_current), false) || '; ';
  -- two goals: the source it had none of, what tipped him off on either, once each; where both say how, the kept one's stays and the other is in the notes
  insert into public.leads (kind, place, contact_id, property_id, signs) values ('seller', '9021 Rbtile Street, Rbvale', c5, pr1, array['garden', 'vacant']) returning id into l1; insert into public.leads (kind, place, contact_id, property_id, source, signs) values ('seller', '9021 Rbtile Street, Rbvale', c5, pr1, 'letter', array['skip', 'vacant']) returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: the source and the signs come across, in the list''s order: ' || coalesce(j->>'state' = 'joined' and (select source = 'letter' and signs = array['vacant', 'skip', 'garden'] and notes = '' from public.leads where id = l1) and (select source = 'letter' and signs = array['skip', 'vacant'] and closed_reason = 'joined' from public.leads where id = l2), false) || '; ';
  insert into public.leads (kind, place, contact_id, property_id, source) values ('seller', '9021 Rbtile Street, Rbvale', c5, pr1, 'referral') returning id into l2; j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: two sources, the kept one''s stays and the other goes in the notes: ' || coalesce(j->>'state' = 'joined' and (select source = 'letter' and notes like 'From the goal joined on %, source: Referral.' from public.leads where id = l1), false) || '; ';
  insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB reader', c5, 'Dunedin sales report, online') returning id into l1; insert into public.leads (kind, place, contact_id, source) values ('buyer', 'RB reader', c5, 'open_home') returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: a sales report lead goes on reading as one: ' || coalesce(j->>'state' = 'joined' and public.agent_lead_get(l1)->>'source' = 'sales_report' and (select source is null and notes like '%source: Open home.' from public.leads where id = l1), false) || '; ';
  -- a goal that is the sales report's by its words alone, no source set. The kept one has no words: they come across and say so by themselves, so nothing is
  -- set. It has words of its own: the source is set, or it would stop reading as one. It has a source: that stays, and the other is in the notes
  insert into public.leads (kind, place, contact_id) values ('buyer', 'RB words one', c5) returning id into l1; insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB words one', c5, 'Dunedin sales report, Rbvale') returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: the sales report''s words come across and nothing is set for him: ' || coalesce(j->>'state' = 'joined' and public.agent_lead_get(l1)->>'source' = 'sales_report' and (select source is null and came_from = 'Dunedin sales report, Rbvale' and notes = '' from public.leads where id = l1), false) || '; ';
  insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB words two', c5, 'Rang from a flyer') returning id into l1; insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB words two', c5, 'Dunedin sales report, Rbvale') returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: where the kept one has its own words it still reads as the sales report: ' || coalesce(j->>'state' = 'joined' and (select source = 'sales_report' and came_from = 'Rang from a flyer' and notes like 'From the goal joined on %, came from Dunedin sales report, Rbvale.' from public.leads where id = l1), false) || '; ';
  insert into public.leads (kind, place, contact_id, source) values ('buyer', 'RB words three', c5, 'referral') returning id into l1; insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB words three', c5, 'Dunedin sales report, Rbvale') returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: a source known by its words is in the notes too, and the kept one stays: ' || coalesce(j->>'state' = 'joined' and (select source = 'referral' and notes like 'From the goal joined on %, source: Sales report.' from public.leads where id = l1), false) || '; ';
  insert into public.leads (kind, place, contact_id, came_from) values ('buyer', 'RB words four', c5, 'Dunedin sales report, Rbvale') returning id into l1; insert into public.leads (kind, place, contact_id, source) values ('buyer', 'RB words four', c5, 'sales_report') returning id into l2;
  j := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
  out := out || 'doubles, two goals: the sales report by words and by source is one source, nothing noted: ' || coalesce(j->>'state' = 'joined' and (select source is null and notes = '' from public.leads where id = l1), false) || '; ';
  -- an interest and an owner taken off a home that is then joined into another: neither is put back on the one that went (caught in the act: leads-cards-race.js)
  insert into public.properties (address) values ('9022 Rbtile Street, Rbvale') returning id into pr1; insert into public.properties (address) values ('9022 Rbtile St, Rbvale') returning id into old_;
  j2 := public.agent_person_interest(c5, jsonb_build_object('how', 'enquired', 'property_id', old_)); perform public.agent_person_interest(c5, jsonb_build_object('remove', true, 'id', j2->>'id'));
  perform public.agent_contact_owns(c5, '{"address":"9022 Rbtile St, Rbvale"}');
  select x0.id into lk from public.crm_property_links x0 where x0.contact_id = c5 and x0.property_id = old_ and x0.role = 'owner'; perform public.agent_contact_owns(c5, jsonb_build_object('remove', true, 'id', lk));
  j := public.agent_home_double_join(pr1, old_, public.agent_double_get('home', pr1, old_)->>'seen'); ok := j->>'state' = 'joined';
  foreach x in array array['interest_remove', 'owns_remove'] loop select id into ch from public.crm_contact_changes where contact_id = c5 and what = x and before->>'property_id' = old_::text;
    begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := ok and sqlerrm = 'That address is a property file in Removed'; end; end loop;
  out := out || 'an interest and an owner are not put back on a home joined into another: ' || coalesce(ok and not exists (select 1 from public.crm_property_links where contact_id = c5 and property_id = old_), false) || '; ';
  -- every pointer at a person, a home or a goal that is here now (098's and the directory's tables too, where they are on) is on 097's list, so no join
  -- is refused for one of ours; and nothing of ours points at one without a key
  out := out || 'the check for doubles knows every pointer there is: ' || coalesce((select string_agg(v.k || ' ' || r.relname || '.' || a.attname, ', ') from (values ('person', 'public.crm_contacts'::regclass), ('home', 'public.properties'), ('goal', 'public.leads')) v(k, t)
      join pg_constraint fk on fk.contype = 'f' and fk.confrelid = v.t join pg_class r on r.oid = fk.conrelid join pg_attribute a on a.attrelid = r.oid and a.attnum = any (fk.conkey)
     where r.relnamespace = 'public'::regnamespace and not exists (select 1 from public.double_known(v.k) n where n.col = r.relname || '.' || a.attname)) || ' ARE NOT ON IT', 'true') || '; ';

  -- ── How you met: the wider list on the person page ──
  perform public.agent_contact_save(c3, '{"how_met":{"how":"community_group","note":"RB hall"}}');
  out := out || 'How you met takes the new ones, in words: ' || ((select how_met = 'community_group' from public.crm_contacts where id = c3) and (select label like 'How you met: Not noted to Community group%' from public.crm_contact_changes where contact_id = c3 and what = 'how_met')) || '; ';

  -- ── only Tim ──
  perform set_config('request.jwt.claims', stranger, true);
  ok := true;
  foreach x in array array['select public.agent_leads()', 'select public.agent_people_cards()', 'select public.agent_tags()', format('select public.agent_person_tag(%L, ''x'')', c1), format('select public.agent_person_interest(%L, ''{}'')', c1),
      format('select public.agent_person_card(%L, null)', c1), 'select public.agent_lead_sources(''[]'')', format('select public.agent_person_get(%L)', c1), format('select public.agent_lead_get(%L)', l1)] loop
    begin execute x; ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  end loop;
  out := out || 'nobody else may read or change any of it: ' || coalesce(ok, false) || '; ';
  perform set_config('request.jwt.claims', '', true);

  -- ── signed records ──
  out := out || 'no signature changed: ' || ((select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q) = sig_before) || '; ';
  out := out || 'the signing guard still unchanged: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before) || ';';

  if out is null then raise exception 'ROLLBACK PROBLEMS: a check came back empty'; end if;
  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
