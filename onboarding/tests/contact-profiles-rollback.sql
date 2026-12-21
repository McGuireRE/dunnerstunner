-- Rollback test for migration 072 (Contact profiles: every contact fully editable, every change kept with Undo).
-- Run with onboarding/tests/contact-profiles-rollback.js, which puts the whole migration inside the block, so one statement applies it,
-- runs the checks and then raises, which undoes it all. Nothing is kept: no table, column, check, function, policy or row.
-- Lower case reads as expected; CAPITALS or "false" mean something was wrong; the first line counts them.
-- Needs 071 applied first (on live it is; on the local stand-in: tests/sales-texts-standin.sql's chain to 071, then
-- tests/contact-profiles-standin.sql).
-- Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as on the local stand-in.
-- It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the block (names
-- Rbsomething, emails at example.com, addresses "RB n Rbtest Street, Rbvale", numbers 021 000 00xx), all undone by the final raise.
-- Nothing is emailed or texted (no function here sends anything). It prints counts and true/false only: never a name, number, address
-- or email from a real row. Applying 072 inside it takes crm_contacts' lock (columns added), so on live it is run at a quiet time.
-- Lock behaviour between sessions is proved by tests/contact-profiles-race.js (two real sessions); here, only that the statements are
-- written that way.
do $t$
declare out text := ''; j jsonb; j2 jsonb; ok boolean; n int; n2 int; x text; d text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-cp-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  guard_before text; trg_before text; pol_before text; contacts_before text; methods_before text; pp_before text; pl_before text; ap_before text; sig_before text;
  fns_before text; acl_before jsonb := '{}'::jsonb; was jsonb := '{"agent_contact_save":"65f2ffd74ad9e62ee612e122ae641ebb","agent_contact_method":"789ccfbccd161cc9c139d1b3ffb289f1","agent_contact_owns":"a75ad39e6541a47baae20fda58a5a86b","agent_person_get":"35e24fb9f6020a7c9a853a6c05cf1361","lead_person_json":"36f6b239e57d385d9592434f0671ea2c"}';
  fnn text; b0 text;
  -- every function 072 makes, by name (review: named exactly, so live's own contact_send and contact_mark_emailed stay in the checks)
  newfns text[] := array['contact_who', 'contact_lbl', 'contact_day', 'contact_temp_word', 'contact_how_word', 'contact_kind_word', 'contact_names_json', 'contact_want_state',
    'contact_change_put', 'contact_bool', 'contact_pin', 'contact_unpin', 'contact_has_answers', 'contact_email_other', 'contact_take', 'contact_signin', 'contact_ap_open', 'contact_pp_rows',
    'contact_keep_names', 'contact_names_apply', 'contact_names_label', 'contact_method_edit', 'contact_method_remove', 'contact_copies_back', 'contact_change_group',
    'contact_own_state', 'contact_change_state', 'contact_change_fits', 'contact_change_can_undo', 'contact_method_main', 'contact_method_optout',
    'contact_email_holder', 'contact_legal_on_file', 'contact_change_open'];
  tims text[] := array['agent_person_around', 'agent_person_change_undo', 'agent_person_pick'];
  p1 uuid; p2 uuid; pp1 uuid; pl1 uuid; av uuid; a1 uuid; a2 uuid; ap1 uuid; ap2 uuid; s_ uuid; ann uuid; olive uuid; lee uuid; mid uuid; mob uuid; em2 uuid; web uuid;
  ch uuid; ch2 uuid; ch3 uuid; rid uuid; nid uuid; lk uuid; c_n int; ap1_row text; sig_n int;
  tia uuid; jay uuid; vic uuid; wes uuid; xan uuid; pp6 uuid; pp7 uuid; pp8 uuid; pl6 uuid; em_t uuid; k0 text; addr6 text := 'RB 6 Rbtest Street, Rbvale'; addr7 text := 'RB 7 Rbtest Street, Rbvale'; addr8 text := 'RB 8 Rbtest Street, Rbvale';
  bea uuid; dee uuid; eli uuid; fay uuid; yan uuid; pp9 uuid; pp10 uuid; pp11 uuid; pp12 uuid; pp13 uuid; mb10 text;
  ll1 uuid; lana uuid; a3 uuid; ap3 uuid; hal uuid; gus uuid; pp14 uuid; zed uuid;   -- review 4
  a4 uuid; ap4 uuid; ike uuid; p4 uuid;   -- review 5
  pp1_mb text; pl1_mb text; tom uuid; pp3 uuid; una uuid; pp4 uuid; tom_link text; e1 uuid; e2 uuid; e3 uuid; soc uuid; zara uuid;
  addr1 text := 'RB 1 Rbtest Street, Rbvale'; addr2 text := 'RB 2 Rbtest Street, Rbvale';
begin
  -- the signing guard must be exactly the one expected before anything else runs: stop at once if not
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.report_signups') is null or to_regclass('public.appraisal_snapshots') is null or to_regclass('public.lead_people') is null then
    raise exception 'STOPPED: 061, 068 or the sent appraisals (037) are not here, so 072 was not run';
  end if;
  if to_regclass('public.crm_contact_changes') is not null then raise exception 'STOPPED: 072 is already applied here'; end if;
  -- ── before 072 ──
  for fnn in select jsonb_object_keys(was) loop
    select p.prosrc, coalesce(p.proacl::text, '') into b0, x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fnn;
    acl_before := acl_before || jsonb_build_object(fnn, x);
    if md5(b0) <> was->>fnn then out := out || upper(fnn) || ' HERE IS NOT THE LIVE BODY 072 WAS WRITTEN FROM; '; end if;
  end loop;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('agent_contact_save', 'agent_contact_method', 'agent_contact_owns', 'agent_person_get', 'lead_person_json');
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || ':' || md5(pg_get_functiondef(tgfoid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into contacts_before from public.crm_contacts q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into methods_before from public.crm_contact_methods q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into pp_before from public.property_people q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into pl_before from public.prelistings q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ap_before from public.agreement_people q;
  select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;

  execute $mig$__MIGRATION__$mig$;

  -- ── applying 072 changes nothing stored, and no other function, trigger or policy ──
  -- the three new columns are null on every row, so a row's json only gains them
  select md5(coalesce(string_agg((to_jsonb(q) - 'how_met' - 'met_on' - 'how_met_note')::text, '|' order by q.id), '')) into x from public.crm_contacts q;
  out := out || case when x = contacts_before then 'no person changed; ' else 'A PERSON CHANGED; ' end;
  out := out || 'every person''s how they met is empty: ' || (not exists (select 1 from public.crm_contacts where how_met is not null or met_on is not null or how_met_note is not null)) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.crm_contact_methods q;
  out := out || case when x = methods_before then 'no way to reach anyone changed; ' else 'A METHOD CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.property_people q;
  out := out || case when x = pp_before then 'no property file person changed; ' else 'A PROPERTY_PEOPLE ROW CHANGED; ' end;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('agent_contact_save', 'agent_contact_method', 'agent_contact_owns', 'agent_person_get', 'lead_person_json')
     and not (p.proname = any (newfns || tims));
  out := out || case when x = fns_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  out := out || 'the functions 072 makes are exactly the ones named, none was here before: ' || ((select array_agg(distinct p.proname::text order by p.proname::text) from pg_proc p
      where p.pronamespace = 'public'::regnamespace and p.proname = any (newfns || tims)) = (select array_agg(fx order by fx) from unnest(newfns || tims) fx)
    and not exists (select 1 from unnest(string_to_array(fns_before, ',')) f where split_part(f, ':', 1) = any (newfns || tims))) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || ':' || md5(pg_get_functiondef(tgfoid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger
   where not tgisinternal and tgrelid <> 'public.crm_contact_changes'::regclass;
  out := out || case when x = trg_before then 'no other trigger changed (the signed-record guards among them); ' else 'A TRIGGER CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q where q.tablename <> 'crm_contact_changes';
  out := out || case when x = pol_before then 'no other policy changed; ' else 'A POLICY CHANGED; ' end;
  for fnn in select jsonb_object_keys(was) loop
    select coalesce(p.proacl::text, '') into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fnn;
    if x is distinct from acl_before->>fnn then out := out || upper(fnn) || ' GRANTS CHANGED; '; end if;
    if not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = fnn and p.prosecdef and 'search_path=public' = any (p.proconfig)) then out := out || upper(fnn) || ' NOT DEFINER WITH SEARCH PATH; '; end if;
  end loop;
  out := out || 'the replaced functions keep their grants, security and search path; ';

  -- ── the log: Tim reads it, nobody writes it directly, rows never change ──
  out := out || 'the change log: row security on: ' || (select relrowsecurity from pg_class where oid = 'public.crm_contact_changes'::regclass)
    || ', agent read policy: ' || exists (select 1 from pg_policies where tablename = 'crm_contact_changes' and cmd = 'SELECT' and qual like '%is_agent()%')
    || ', no other policy: ' || ((select count(*) from pg_policies where tablename = 'crm_contact_changes') = 1)
    || ', signed-in may read: ' || has_table_privilege('authenticated', 'public.crm_contact_changes', 'SELECT')
    || ', may not write: ' || (not (has_table_privilege('authenticated', 'public.crm_contact_changes', 'INSERT') or has_table_privilege('authenticated', 'public.crm_contact_changes', 'UPDATE')
         or has_table_privilege('authenticated', 'public.crm_contact_changes', 'DELETE') or has_table_privilege('authenticated', 'public.crm_contact_changes', 'TRUNCATE')))
    || ', anon nothing: ' || (not (has_table_privilege('anon', 'public.crm_contact_changes', 'SELECT') or has_table_privilege('anon', 'public.crm_contact_changes', 'INSERT')
         or has_table_privilege('anon', 'public.crm_contact_changes', 'UPDATE') or has_table_privilege('anon', 'public.crm_contact_changes', 'DELETE') or has_table_privilege('anon', 'public.crm_contact_changes', 'TRUNCATE'))) || '; ';
  out := out || 'Tim''s new functions open to signed-in users only: ' || ((select bool_and(has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims))
    and not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where p.pronamespace = 'public'::regnamespace and p.proname = any (tims) and a.grantee = 0)) || '; ';
  out := out || 'the helpers open to no one: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (newfns)
    and (has_function_privilege('authenticated', p.oid, 'EXECUTE') or has_function_privilege('anon', p.oid, 'EXECUTE')))) || '; ';
  out := out || 'every new function a definer with search path public: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
    and p.proname = any (newfns || tims) and p.prolang <> (select oid from pg_language where lanname = 'sql') and not (p.prosecdef and 'search_path=public' = any (p.proconfig)))) || '; ';
  out := out || 'locks taken without waiting, retried, then busy (as 068): ' || ((select prosrc ~ 'nowait' and prosrc ~ 'lock_not_available' and prosrc ~ '1 \.\. 8' and prosrc ~ 'pg_sleep' and prosrc ~ 'Busy, try again'
      and prosrc ~ 'ids2 is distinct from ids' from pg_proc where proname = 'contact_take')
    and (select prosrc ~ 'contact_take' from pg_proc where proname = 'agent_contact_save') and (select prosrc ~ 'contact_take' from pg_proc where proname = 'agent_contact_method')
    and (select prosrc ~ 'contact_take' and prosrc ~ 'pg_try_advisory_xact_lock' and prosrc ~ 'nowait' from pg_proc where proname = 'agent_person_around')
    and (select prosrc ~ 'contact_take' from pg_proc where proname = 'agent_person_change_undo')) || '; ';

  -- ── invented people and files ──
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values (addr1) returning id into p1;
  insert into public.properties (address) values (addr2) returning id into p2;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role) values (p1, 1, 'Samuel Rbritchie', 'Sam', 'rb-cp-sam@example.com', '021 000 0001', 'owner') returning id into pp1;
  select contact_id into s_ from public.person_links where source = 'property_people' and source_id = pp1;
  insert into public.prelistings (address, contact_name, contact_email, property_id) values (addr1, 'Sam Rbritchie', 'rb-cp-sam@example.com', p1) returning id into pl1;
  perform set_config('app.appraisal_send', 'on', true);   -- live's guard marks an appraisal sent only by sending it (as the other rollback tests do)
  insert into public.appraisal_views (property_id, title, address, status) values (p1, 'Market appraisal', addr1, 'sent') returning id into av;
  perform set_config('app.appraisal_send', '', true);
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, recipients, sent_by, seal_sha256)
  values (av, av, p1, 1, '{}', '[{"email":"rb-cp-sam@example.com","name":"Sam"}]', 'rb-cp', repeat('a', 64));
  insert into public.agreements (property_id, address, status) values (p1, addr1, 'countersigned') returning id into a1;
  insert into public.agreement_people (agreement_id, position, legal_name, email, phone, signed_at) values (a1, 1, 'Samuel Rbritchie', 'rb-cp-sam@example.com', '021 000 0001', now()) returning id into ap1;
  insert into public.agreements (property_id, address, status) values (p2, addr2, 'sent') returning id into a2;
  insert into public.agreement_people (agreement_id, position, legal_name, email, phone) values (a2, 1, 'Ann Rbagree', 'rb-cp-ann@example.com', '021 000 0009') returning id into ap2;
  select contact_id into ann from public.person_links where source = 'agreement_people' and source_id = ap2;
  insert into public.crm_contacts (kind, display_name, legal_name, lead_source, marketing_consent) values ('person', 'Olive Rbother', 'Olive Rbother', 'lead', 'unknown') returning id into olive;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (olive, 'email', 'rb-cp-olive@example.com', true, 'lead', 'given');
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Lee Rblead', 'lead', 'unknown', 'lead') returning id into lee;
  insert into public.report_signups (token_hash, first_name, last_name, email, via, net_hash, contact_id) values (repeat('d', 64), 'Sammy', 'Rbritchie', 'rb-cp-sammy@example.com', 'online', repeat('e', 64), s_);
  select to_jsonb(q)::text into ap1_row from public.agreement_people q where q.id = ap1;
  select count(*) into sig_n from public.signatures;
  out := out || 'set-up: the file''s owner is one person, on the prelisting too, Ann on an agreement in progress: ' || ((s_ is not null and ann is not null and ann <> s_
    and (select contact_id from public.person_links where source = 'prelisting' and source_id = pl1) = s_)) || '; ';
  select matched_by into pp1_mb from public.person_links where source = 'property_people' and source_id = pp1;
  select matched_by into pl1_mb from public.person_links where source = 'prelisting' and source_id = pl1;
  out := out || 'set-up: neither link is Tim''s own say: ' || (pp1_mb <> 'tim' and pl1_mb <> 'tim') || '; ';
  select id into mob from public.crm_contact_methods where contact_id = s_ and kind = 'mobile';
  select id into mid from public.crm_contact_methods where contact_id = s_ and kind = 'email';

  -- ── reads: the full profile ──
  j := public.agent_person_get(s_);
  out := out || 'agent_person_get: the new facts: ' || ((j ? 'first_name' and j ? 'last_name' and j ? 'organisation_name' and j ? 'how_met' and j ? 'met_on' and j ? 'how_met_note'
    and j ? 'consent_source' and j ? 'consent_at' and j->>'lead_source' = 'property_people' and j->>'typed_name' = 'Sammy Rbritchie' and jsonb_typeof(j->'changes') = 'array'
    and (j->>'changes_total')::int = 0 and j->'on_files' = jsonb_build_array(addr1))) || '; ';
  out := out || 'a sign-in email is marked with its places; the mobile is not: ' || ((select bool_and(case when m->>'kind' = 'email' then (m->>'signin')::boolean and m->'places' = jsonb_build_array(addr1) and (m->>'is_primary')::boolean
      else not (m->>'signin')::boolean end) from jsonb_array_elements(j->'methods') m)) || '; ';
  j := public.lead_person_json(ann);
  out := out || 'lead_person_json carries the same: ' || ((j ? 'first_name' and j ? 'consent_at' and j ? 'on_files' and (j->'methods'->0) ? 'is_primary' and (j->'methods'->0) ? 'signin')) || '; ';

  -- ── names (with copies onto the property file only) ──
  j := public.agent_contact_save(s_, '{"names":{"first":"Samuel","last":"Rbritchie","preferred":"Sammy","legal":"Samuel James Rbritchie","firm":""}}');
  out := out || 'names saved, the name shown is first and last: ' || ((select display_name = 'Samuel Rbritchie' and first_name = 'Samuel' and last_name = 'Rbritchie' and preferred_name = 'Sammy'
      and legal_name = 'Samuel James Rbritchie' and organisation_name is null from public.crm_contacts where id = s_)) || '; ';
  out := out || 'copied to the property file (legal name from tim, name to call them), the row still theirs and its link''s match as it was: ' || ((select legal_name = 'Samuel James Rbritchie' and name_from = 'tim' and pref_name = 'Sammy'
      and contact_id = s_ from public.property_people where id = pp1)
    and (select matched_by = pp1_mb and contact_id = s_ from public.person_links where source = 'property_people' and source_id = pp1)
    and j->'copied_to' = jsonb_build_array(addr1)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'names' order by at desc limit 1;
  out := out || 'one names change with its copies and words: ' || ((select count(*) = 1 and bool_and(label like 'Name: Sam to Samuel Rbritchie;%Likes to be called: Sam to Sammy;%Legal name: Samuel Rbritchie to Samuel James Rbritchie%'
      and jsonb_array_length(copies) = 3 and copies @> jsonb_build_array(jsonb_build_object('field', 'legal_name', 'old', 'Samuel Rbritchie', 'new', 'Samuel James Rbritchie', 'address', addr1))
      and before->>'display_name' = 'Sam' and after->>'display_name' = 'Samuel Rbritchie' and by <> '') from public.crm_contact_changes where contact_id = s_)) || '; ';
  out := out || 'never written: the signed agreement person, the prelisting''s name, what they typed on the report: ' || (((select to_jsonb(q)::text from public.agreement_people q where q.id = ap1) = ap1_row
    and (select contact_name from public.prelistings where id = pl1) = 'Sam Rbritchie' and exists (select 1 from public.report_signups where contact_id = s_ and first_name = 'Sammy'))) || '; ';
  ok := true; begin perform public.agent_contact_save(s_, '{"names":{"first":"Sam","last":"Rbritchie","legal":"Sam and Ann Rbritchie"}}'); ok := false; exception when others then ok := sqlerrm = 'One person''s name only'; end;
  out := out || 'a legal name of two people refused: ' || (ok) || '; ';
  ok := true; begin perform public.agent_contact_save(s_, '{"names":{"first":" ","last":"","legal":"Samuel James Rbritchie"}}'); ok := false; exception when others then ok := sqlerrm = 'Add their name'; end;
  out := out || 'no first or last name refused: ' || (ok) || '; ';
  -- (review 3) emptying the legal name of someone on a property file is refused (the file's next save would fill it again)
  c_n := (select count(*) from public.crm_contact_changes);
  ok := true; begin perform public.agent_contact_save(s_, '{"names":{"first":"Samuel","last":"Rbritchie","preferred":"Sammy","legal":"","firm":"Rbfirm Law"}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the property file for ' || addr1 || '. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 3: an emptied legal name refused while they are on a property file, nothing changed: ' || (ok and (select legal_name = 'Samuel James Rbritchie' and organisation_name is null from public.crm_contacts where id = s_)
    and (select legal_name = 'Samuel James Rbritchie' from public.property_people where id = pp1) and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  j := public.agent_contact_save(s_, '{"names":{"first":"Samuel","last":"Rbritchie","preferred":"Sammy","legal":"Samuel James Rbritchie","firm":"Rbfirm Law"}}');
  out := out || 'a firm alone: no copies: ' || ((select organisation_name = 'Rbfirm Law' from public.crm_contacts where id = s_) and j->'copied_to' = '[]'::jsonb) || '; ';
  j := public.agent_contact_save(s_, '{"names":{"first":"Samuel","last":"Rbritchie","preferred":"Sammy","legal":"Samuel James Rbritchie","firm":"Rbfirm Law"}}');
  out := out || 'the same names again keep no change: ' || (((select count(*) from public.crm_contact_changes where contact_id = s_ and what = 'names') = 2)) || '; ';
  j := public.agent_contact_save(lee, '{"name":"Lee Rblead-Smith"}');
  out := out || 'the single name still works, kept as a names change: ' || ((select display_name = 'Lee Rblead-Smith' from public.crm_contacts where id = lee)
    and exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'names' and label = 'Name: Lee Rblead to Lee Rblead-Smith')) || '; ';

  -- ── temperature, how they met, emails from you, notes, wants ──
  ok := true; begin perform public.agent_contact_save(lee, '{"temperature":"hot"}'); ok := false; exception when others then ok := sqlerrm = 'Choose how warm they are'; end;
  out := out || 'temperature only the four: ' || (ok) || '; ';
  perform public.agent_contact_save(lee, '{"temperature":"warming"}');
  out := out || 'temperature kept: ' || ((select temperature = 'warming' from public.crm_contacts where id = lee)
    and exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'temperature' and label = 'Temperature: Dormant to Warming')) || '; ';
  perform public.agent_contact_save(lee, '{"temperature":"warming"}');
  out := out || 'unchanged temperature keeps no change: ' || (((select count(*) from public.crm_contact_changes where contact_id = lee and what = 'temperature') = 1)) || '; ';
  perform public.agent_contact_save(lee, '{"how_met":{"how":"open_home","on":"2026-12-03","note":"Sunday open home"}}');
  out := out || 'how they met: ' || ((select how_met = 'open_home' and met_on = '2026-12-03' and how_met_note = 'Sunday open home' from public.crm_contacts where id = lee)
    and exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'how_met' and label = 'How you met: Not noted to Open home, 3 Dec 2026')) || '; ';
  ok := true; begin perform public.agent_contact_save(lee, '{"how_met":{"how":"pigeon"}}'); ok := false; exception when others then ok := sqlerrm = 'Choose how you met'; end;
  out := out || 'how they met only from the list: ' || (ok) || '; ';
  ok := true; begin perform public.agent_contact_save(lee, jsonb_build_object('how_met', jsonb_build_object('how', 'event', 'note', repeat('x', 201)))); ok := false; exception when others then ok := sqlerrm like 'That is too long%'; end;
  out := out || 'a long note refused: ' || (ok) || '; ';
  ok := true; begin update public.crm_contacts set how_met = 'pigeon' where id = lee; ok := false; exception when check_violation then ok := true; end;
  out := out || 'the column check holds: ' || (ok) || '; ';
  perform public.agent_contact_save(lee, '{"how_met":{"how":null}}');
  out := out || 'cleared: all three empty: ' || ((select how_met is null and met_on is null and how_met_note is null from public.crm_contacts where id = lee)) || '; ';
  perform public.agent_contact_save(lee, '{"consent":{"state":"opted_in","how":"said yes on the phone","on":"2026-12-20"}}');
  out := out || 'emails from you yes, at noon NZ that day: ' || ((select marketing_consent = 'opted_in' and consent_source = 'said yes on the phone' and consent_at = '2026-12-20 12:00:00+13' from public.crm_contacts where id = lee)
    and exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'consent' and label = 'Emails from you: Not asked to Yes, said yes on the phone, 20 Dec 2026')) || '; ';
  perform public.agent_contact_save(lee, '{"consent":{"state":"opted_out","how":""}}');
  out := out || 'no, today by default: ' || ((select marketing_consent = 'opted_out' and consent_source = '' and (consent_at at time zone 'Pacific/Auckland')::date = (now() at time zone 'Pacific/Auckland')::date from public.crm_contacts where id = lee)) || '; ';
  perform public.agent_contact_save(lee, '{"consent":{"state":"unknown","how":"x","on":"2026-12-01"}}');
  out := out || 'not asked clears how and when: ' || ((select marketing_consent = 'unknown' and consent_source is null and consent_at is null from public.crm_contacts where id = lee)) || '; ';
  perform public.agent_contact_save(lee, '{"notes":"Met at the gate"}');
  perform public.agent_contact_save(lee, '{"notes":"Met at the gate"}');
  out := out || 'notes kept once: ' || (((select count(*) from public.crm_contact_changes where contact_id = lee and what = 'notes' and label = 'Notes added' and after->>'notes' = 'Met at the gate') = 1)) || '; ';
  perform public.agent_contact_save(lee, '{"want":{"type":"buyer","price_max":"650000","suburbs":["Rbvale"]}}');
  perform public.agent_contact_save(lee, '{"want":{"type":"buyer","price_max":"650000","suburbs":["Rbvale"]}}');
  perform public.agent_contact_save(lee, '{"want":{"type":"buyer","price_max":"700000","suburbs":["Rbvale"]}}');
  out := out || 'wants kept, each change once: ' || (((select count(*) from public.crm_contact_changes where contact_id = lee and what = 'want') = 2)
    and exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'want' and label = 'What they want (buying) changed' and before->>'price_max' = '650000' and after->>'price_max' = '700000')) || '; ';
  out := out || 'nothing here changes lead or contact: ' || ((select relationship = 'lead' from public.crm_contacts where id = lee)) || '; ';

  -- ── ways to reach them ──
  j := public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mob, 'value', '021 000 0002')));
  out := out || 'a mobile from the property file fixed on the person, and on the file: ' || ((select value = '021 000 0002' and source = 'property_people' and kind = 'mobile' from public.crm_contact_methods where id = mob)
    and (select phone = '021 000 0002' and contact_id = s_ from public.property_people where id = pp1) and j->'copied_to' = jsonb_build_array(addr1)
    and exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'method_edit' and target = mob and label = 'Mobile: 021 000 0001 to 021 000 0002'
      and copies @> jsonb_build_array(jsonb_build_object('table', 'property_people', 'field', 'phone', 'old', '021 000 0001', 'new', '021 000 0002')))) || '; ';
  out := out || 'still one mobile on them (the file''s trigger added no other): ' || (((select count(*) from public.crm_contact_methods where contact_id = s_ and kind in ('mobile', 'phone')) = 1)) || '; ';
  j := public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mob, 'value', '03 000 0003')));
  out := out || 'a mobile changed to a landline becomes a phone: ' || ((select kind = 'phone' from public.crm_contact_methods where id = mob)) || '; ';
  ok := true; begin perform public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'not-an-email'))); ok := false; exception when others then ok := sqlerrm = 'Check the email address'; end;
  out := out || 'an email checked: ' || (ok) || '; ';
  c_n := (select count(*) from public.crm_contact_changes);
  j := public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'RB-CP-Sam.New@Example.com')));
  out := out || 'a sign-in email asks first, with the place and the sent appraisal, and nothing changes: ' || ((j->>'needs_confirm' = 'signin' and j->'places' = jsonb_build_array(addr1) and (j->>'sent_appraisal')::boolean
    and (select value = 'rb-cp-sam@example.com' from public.crm_contact_methods where id = mid) and (select email = 'rb-cp-sam@example.com' from public.property_people where id = pp1)
    and (select count(*) from public.crm_contact_changes) = c_n)) || '; ';
  ok := true; begin perform public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'rb-cp-olive@example.com', 'confirm', true))); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := sqlerrm = 'That email is on Olive Rbother''s record' and d = 'person:' || olive::text; end;
  out := out || 'an email on another person''s record refused, with their id: ' || (ok) || '; ';
  -- qa_mine before: the old email reads their answers
  perform set_config('request.jwt.claims', '{"email":"rb-cp-sam@example.com","sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
  ok := public.qa_mine('first_visit', null, s_);
  perform set_config('request.jwt.claims', agent, true);
  update public.crm_contacts set legal_name = null where id = s_;   -- (review 3) as someone whose legal name isn't known yet; put back below
  j := public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'RB-CP-Sam.New@Example.com', 'confirm', true)));
  out := out || 'confirmed: the email changes (lower case), on the file and the open prelisting; after the copy each link''s match is what it was: ' || ((select value = 'rb-cp-sam.new@example.com' and source = 'property_people' from public.crm_contact_methods where id = mid)
    and (select email = 'rb-cp-sam.new@example.com' and contact_id = s_ from public.property_people where id = pp1)
    and (select contact_email = 'rb-cp-sam.new@example.com' and contact_name = 'Sam Rbritchie' from public.prelistings where id = pl1)
    and (select matched_by = pl1_mb and contact_id = s_ from public.person_links where source = 'prelisting' and source_id = pl1)
    and (select matched_by = pp1_mb and contact_id = s_ from public.person_links where source = 'property_people' and source_id = pp1)
    and ((select count(*) from public.crm_contact_methods where contact_id = s_ and kind = 'email') = 1)
    and exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'method_edit' and target = mid and jsonb_array_length(copies) = 2)) || '; ';
  out := out || 'the copies onto the file never filled an empty legal name (the file''s trigger fills an empty one): ' || (select legal_name is null and display_name = 'Samuel Rbritchie' and preferred_name = 'Sammy' from public.crm_contacts where id = s_) || '; ';
  update public.crm_contacts set legal_name = 'Samuel James Rbritchie' where id = s_;
  out := out || 'the signed agreement person and the sealed appraisal unchanged: ' || (((select to_jsonb(q)::text from public.agreement_people q where q.id = ap1) = ap1_row
    and exists (select 1 from public.appraisal_snapshots where appraisal_id = av and recipients->0->>'email' = 'rb-cp-sam@example.com'))) || '; ';
  perform set_config('request.jwt.claims', '{"email":"rb-cp-sam.new@example.com","sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
  ok := ok and public.qa_mine('first_visit', null, s_);
  perform set_config('request.jwt.claims', '{"email":"rb-cp-sam@example.com","sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
  ok := ok and not public.qa_mine('first_visit', null, s_);
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'qa_mine follows the email: the new one reads their answers, the old one no longer: ' || (ok) || '; ';
  ok := true; begin perform public.agent_contact_method(s_, jsonb_build_object('remove', true, 'id', mid)); ok := false; exception when others then ok := sqlerrm = 'Samuel Rbritchie uses this email for their property pages. Change it to their new email instead, or take them off the property file.'; end;
  out := out || 'a sign-in email can''t be removed: ' || (ok) || '; ';
  select id into x from public.crm_contact_methods where contact_id = ann and kind = 'email';
  ok := true; begin perform public.agent_contact_method(ann, jsonb_build_object('edit', jsonb_build_object('id', x::uuid, 'value', 'rb-cp-ann2@example.com', 'confirm', true))); ok := false; exception when others then ok := sqlerrm = 'Ann Rbagree has an agreement in progress for ' || addr2 || '. Change their email on the agreement first.'; end;
  ok := ok and true; begin perform public.agent_contact_method(ann, jsonb_build_object('remove', true, 'id', x::uuid)); ok := false; exception when others then ok := ok and sqlerrm like 'Ann Rbagree has an agreement in progress for %'; end;
  out := out || 'an email on an agreement in progress: change and removal refused: ' || (ok) || '; ';
  j := public.agent_contact_method(s_, '{"kind":"email","value":"rb-cp-sam.work@example.com","got":"given"}');
  em2 := (j->>'id')::uuid;
  out := out || 'a new way kept as a change: ' || (exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'method_add' and target = em2 and label = 'Added email rb-cp-sam.work@example.com')) || '; ';
  j := public.agent_contact_method(s_, '{"kind":"email","value":"rb-cp-sam.work@example.com","got":"given"}');
  out := out || 'the same again keeps no change: ' || (((select count(*) from public.crm_contact_changes where contact_id = s_ and what = 'method_add') = 1)) || '; ';
  ok := true; begin perform public.agent_contact_method(s_, jsonb_build_object('edit', jsonb_build_object('id', em2, 'value', 'rb-cp-sam.new@example.com'))); ok := false; exception when others then ok := sqlerrm = 'They already have this'; end;
  out := out || 'one they already have refused: ' || (ok) || '; ';
  perform public.agent_contact_method(s_, jsonb_build_object('main', jsonb_build_object('id', em2)));
  out := out || 'main moves within its group: ' || ((select is_primary from public.crm_contact_methods where id = em2) and not (select is_primary from public.crm_contact_methods where id = mid)
    and exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'method_main' and target = em2 and before->>'was_main' = mid::text)) || '; ';
  perform public.agent_contact_method(s_, jsonb_build_object('opt_out', jsonb_build_object('id', em2, 'on', true)));
  out := out || 'opted out: ' || ((select opted_out_at is not null from public.crm_contact_methods where id = em2)) || '; ';
  perform public.agent_contact_method(s_, jsonb_build_object('opt_out', jsonb_build_object('id', em2, 'on', false)));
  out := out || 'back in, each kept: ' || ((select opted_out_at is null from public.crm_contact_methods where id = em2) and ((select count(*) from public.crm_contact_changes where contact_id = s_ and what = 'method_opt_out') = 2)) || '; ';
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (s_, 'website', 'rbtest.example.com', true, 'lawyer_link') returning id into web;
  perform public.agent_contact_method(s_, jsonb_build_object('remove', true, 'id', web));
  out := out || 'one from a lawyer link can be removed now: ' || (not exists (select 1 from public.crm_contact_methods where id = web)
    and exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'method_remove' and target = web and before->>'source' = 'lawyer_link')) || '; ';
  j := public.agent_contact_method(s_, jsonb_build_object('remove', true, 'id', mob));
  out := out || 'a removed phone comes off the file too: ' || ((select phone = '' and contact_id = s_ from public.property_people where id = pp1) and j->'copied_to' = jsonb_build_array(addr1)) || '; ';
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got, found_where, found_on) values (lee, 'mobile', '021 000 0011', true, 'lead', 'found', 'Rbtest page', '2026-12-01') returning id into x;
  perform public.agent_contact_method(lee, jsonb_build_object('given_now', true, 'id', x::uuid));
  out := out || 'given now kept: ' || (exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'method_given' and before->>'got' = 'found' and after->>'got' = 'given')) || '; ';

  -- ── what they own ──
  j := public.agent_contact_owns(lee, '{"address":"RB 3 Rbtest Street, Rbvale"}');
  lk := (j->>'id')::uuid;
  out := out || 'an owner link added and kept: ' || (exists (select 1 from public.crm_contact_changes where contact_id = lee and what = 'owns_add' and target = lk and before = '{}'::jsonb and label = 'Owns: RB 3 Rbtest Street, Rbvale')) || '; ';

  -- ── people around them ──
  j := public.agent_person_around(s_, jsonb_build_object('as', 'partner', 'contact_id', lee));
  rid := (j->>'id')::uuid;
  out := out || 'someone in People added around them: ' || (exists (select 1 from public.crm_relationships where id = rid and from_contact_id = s_ and to_contact_id = lee and relationship = 'partner')
    and exists (select 1 from public.crm_contact_changes where contact_id = s_ and what = 'around_add' and target = rid and label = 'Added to people around them: Lee Rblead-Smith (partner)')) || '; ';
  ok := true; begin perform public.agent_person_around(lee, jsonb_build_object('as', 'partner', 'contact_id', s_)); ok := false; exception when others then ok := sqlerrm = 'Already there'; end;
  out := out || 'the same pair again (either way) is already there: ' || (ok) || '; ';
  ok := true; begin perform public.agent_person_around(s_, jsonb_build_object('as', 'partner', 'contact_id', s_)); ok := false; exception when others then ok := sqlerrm = 'That is the same person'; end;
  out := out || 'not themselves: ' || (ok) || '; ';
  n := (select count(*) from public.crm_contacts);
  j := public.agent_person_around(s_, '{"as":"family","name":"Rita Rbritchie","mobile":"021 000 0012"}');
  out := out || 'someone new: a lead of Tim''s, details given: ' || ((select relationship = 'lead' and lead_source = 'tim' and marketing_consent = 'unknown' and display_name = 'Rita Rbritchie' from public.crm_contacts where id = (j->>'contact_id')::uuid)
    and exists (select 1 from public.crm_contact_methods where contact_id = (j->>'contact_id')::uuid and kind = 'mobile' and got = 'given') and j->>'matched_by' = 'new') || '; ';
  j := public.agent_person_around(lee, '{"as":"friend","name":"Olive Rbother","email":"rb-cp-olive@example.com"}');
  out := out || 'the same email with a name that fits is that person: ' || ((j->>'contact_id' = olive::text and j->>'matched_by' = 'email')) || '; ';
  n := (select count(*) from public.crm_contacts);
  ok := true; begin perform public.agent_person_around(lee, '{"as":"friend","name":"Zed Rbstranger","email":"rb-cp-olive@example.com"}'); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := sqlerrm = 'There''s already someone like this: Olive Rbother. Choose them from People instead.' and d = 'person:' || olive::text; end;
  out := out || 'a name that doesn''t fit is refused, with their id, and no one is made: ' || (ok and (select count(*) from public.crm_contacts) = n) || '; ';
  ok := true; begin perform public.agent_person_around(lee, '{"as":"friend","name":"Ann and Bob Rbtwo"}'); ok := false; exception when others then ok := sqlerrm = 'One person''s name only'; end;
  out := out || 'two people in one name refused: ' || (ok) || '; ';
  j := public.agent_person_get(s_);
  out := out || 'around rows carry their relationship id: ' || (exists (select 1 from jsonb_array_elements(j->'around') r where r->>'id' = rid::text and r->>'other_id' = lee::text)) || '; ';

  -- ── Undo ──
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'temperature';
  out := out || 'the newest temperature change can be undone: ' || (public.contact_change_can_undo(ch)) || '; ';
  j := public.agent_person_change_undo(ch);
  out := out || 'undone: back to dormant, an undo row with its words: ' || ((select temperature = 'dormant' from public.crm_contacts where id = lee)
    and exists (select 1 from public.crm_contact_changes where id = (j->>'id')::uuid and undo_of = ch and label = 'Undid: Temperature: Dormant to Warming' and what = 'temperature')) || '; ';
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'This was changed again since. Undo the newer change first.'; end;
  ok := ok and not public.contact_change_can_undo((j->>'id')::uuid);
  out := out || 'not twice, and an undo is not undone: ' || (ok) || '; ';
  perform public.agent_contact_save(lee, '{"temperature":"timeframe"}');
  perform public.agent_contact_save(lee, '{"temperature":"in_transaction"}');
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'temperature' and after->>'temperature' = 'timeframe';
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'This was changed again since. Undo the newer change first.'; end;
  out := out || 'an older change of the same thing refused: ' || (ok and not public.contact_change_can_undo(ch)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'temperature' and after->>'temperature' = 'in_transaction';
  update public.crm_contacts set temperature = 'warming' where id = lee;
  out := out || 'changed since by anything else: not offered: ' || (not public.contact_change_can_undo(ch)) || '; ';
  -- names with copies
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'names' and jsonb_array_length(copies) = 3;
  select id into ch2 from public.crm_contact_changes where contact_id = s_ and what = 'names' and jsonb_array_length(copies) = 0 and undo_of is null order by at desc limit 1;
  out := out || 'only the newest names change is offered: ' || ((not public.contact_change_can_undo(ch) and public.contact_change_can_undo(ch2))) || '; ';
  perform public.agent_person_change_undo(ch2);
  out := out || 'the names put back: ' || ((select legal_name = 'Samuel James Rbritchie' and organisation_name is null from public.crm_contacts where id = s_)) || '; ';
  -- an undo row is a later change of names: the first names change stays not offered (the newest of its thing only)
  out := out || 'the first names change still not offered: ' || (not public.contact_change_can_undo(ch)) || '; ';
  -- the email change: Undo asks again, then puts the file and the prelisting back
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_edit' and target = mid;
  -- the main and opt-out changes on another email don't touch this one's thing; its after still holds
  out := out || 'the email change can be undone: ' || (public.contact_change_can_undo(ch)) || '; ';
  c_n := (select count(*) from public.crm_contact_changes);
  j := public.agent_person_change_undo(ch);
  out := out || 'its Undo asks first and changes nothing: ' || ((j->>'needs_confirm' = 'signin' and j->'places' = jsonb_build_array(addr1)
    and (select count(*) from public.crm_contact_changes) = c_n and (select email = 'rb-cp-sam.new@example.com' from public.property_people where id = pp1))) || '; ';
  j := public.agent_person_change_undo(ch, true);
  out := out || 'confirmed: the email, the file and the prelisting back as they were: ' || ((select value = 'rb-cp-sam@example.com' from public.crm_contact_methods where id = mid)
    and (select email = 'rb-cp-sam@example.com' from public.property_people where id = pp1) and (select contact_email = 'rb-cp-sam@example.com' from public.prelistings where id = pl1)
    and exists (select 1 from public.crm_contact_changes where undo_of = ch and jsonb_array_length(copies) = 2) and j->'copied_back' = jsonb_build_array(addr1)) || '; ';
  -- removing the phone: Undo puts the row back as it was (id, kind, source), and the file's phone
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_remove' and target = mob;
  perform public.agent_person_change_undo(ch);
  out := out || 'a removal undone: the row back with its source, the file''s phone back: ' || ((select kind = 'phone' and value = '03 000 0003' and source = 'property_people' from public.crm_contact_methods where id = mob)
    and (select phone = '03 000 0003' from public.property_people where id = pp1)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_edit' and target = mob and after->>'value' = '03 000 0003';
  out := out || 'the edit before that removal is not offered (the removal and its undo came after): ' || (not public.contact_change_can_undo(ch)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_add' and target = em2;
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'This was changed again since. Undo the newer change first.'; end;
  out := out || 'adding an email whose main and opt-out came after: refused: ' || (ok) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_main' and target = em2;
  ok := not public.contact_change_can_undo(ch);
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_opt_out' and target = em2 order by at desc limit 1;
  perform public.agent_person_change_undo(ch);
  out := out || 'the newest opt-out change undone: ' || (ok and (select opted_out_at is not null from public.crm_contact_methods where id = em2)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'method_remove' and target = web;
  perform public.agent_person_change_undo(ch);
  out := out || 'the lawyer link''s website back with its source: ' || (exists (select 1 from public.crm_contact_methods where id = web and source = 'lawyer_link' and value = 'rbtest.example.com')) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'method_given';
  perform public.agent_person_change_undo(ch);
  out := out || 'given now undone: found again, with where and when: ' || (exists (select 1 from public.crm_contact_methods where contact_id = lee and kind = 'mobile' and got = 'found' and found_where = 'Rbtest page' and found_on = '2026-12-01')) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'around_add' and target = rid;
  perform public.agent_person_change_undo(ch);
  out := out || 'someone added around them, undone: ' || (not exists (select 1 from public.crm_relationships where id = rid)) || '; ';
  j := public.agent_person_around(s_, jsonb_build_object('as', 'partner', 'contact_id', lee));
  rid := (j->>'id')::uuid;
  perform public.agent_person_around(s_, jsonb_build_object('remove', true, 'id', rid));
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'around_remove' and target = rid;
  out := out || 'taken off, kept: ' || ((ch is not null and not exists (select 1 from public.crm_relationships where id = rid))) || '; ';
  perform public.agent_person_change_undo(ch);
  out := out || 'taken off, undone: back: ' || (exists (select 1 from public.crm_relationships where id = rid and from_contact_id = s_ and to_contact_id = lee)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'owns_add' and target = lk;
  perform public.agent_person_change_undo(ch);
  out := out || 'an owner link added, undone: ' || (not exists (select 1 from public.crm_property_links where id = lk)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'want' order by at desc limit 1;
  perform public.agent_person_change_undo(ch);
  out := out || 'a want undone: ' || (exists (select 1 from public.crm_profiles where contact_id = lee and lead_id is null and profile_type = 'buyer' and price_max = 650000)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'notes';
  perform public.agent_person_change_undo(ch);
  out := out || 'notes undone: ' || ((select notes is null from public.crm_contacts where id = lee)) || '; ';
  -- the first names change, with copies: its copies go back only where they still hold what it wrote
  perform public.agent_contact_save(s_, '{"names":{"first":"Samuel","last":"Rbritchie","preferred":"Sammy","legal":"Samuel Rbritchie Senior","firm":""}}');
  select id into ch from public.crm_contact_changes where contact_id = s_ and what = 'names' order by at desc limit 1;
  update public.property_people set pref_name = 'Sambo' where id = pp1;   -- the file changed by hand since
  j := public.agent_person_change_undo(ch);
  out := out || 'names undone: the person back; on the file the legal name back, the name changed since stays: ' || ((select legal_name = 'Samuel James Rbritchie' from public.crm_contacts where id = s_)
    and (select legal_name = 'Samuel James Rbritchie' and pref_name = 'Sambo' and contact_id = s_ from public.property_people where id = pp1)) || '; ';
  j := public.agent_person_get(s_);
  out := out || 'agent_person_get lists the changes, newest first, undone and undo rows marked: ' || ((jsonb_array_length(j->'changes') = (j->>'changes_total')::int
    and (j->'changes'->0->>'undo_of') is not null and exists (select 1 from jsonb_array_elements(j->'changes') c where (c->>'undone')::boolean and not (c->>'can_undo')::boolean)
    and (select bool_and((c->>'at')::timestamptz >= (j->'changes'->(i::int)->>'at')::timestamptz) from jsonb_array_elements(j->'changes') with ordinality q(c, i) where i < jsonb_array_length(j->'changes')))) || '; ';

  -- ── review fixes (21 December 2026) ──
  -- 1. Tim's say is for the copy only: a file row reused for someone else later moves to them
  insert into public.properties (address) values ('RB 4 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role) values (x::uuid, 1, 'Tom Rbtwo', '', 'rb-cp-tom@example.com', '021 000 0021', 'owner') returning id into pp3;
  select contact_id, matched_by || '|' || coalesce(doubt, '') into tom, tom_link from public.person_links where source = 'property_people' and source_id = pp3;
  j := public.agent_contact_save(tom, '{"names":{"first":"Tom","last":"Rbtwo","legal":"Thomas Rbtwo","preferred":"Tommy"}}');
  out := out || 'a name fix copied to the file, the link''s match and doubt as they were: ' || ((select legal_name = 'Thomas Rbtwo' and pref_name = 'Tommy' from public.property_people where id = pp3)
    and (select contact_id = tom and matched_by || '|' || coalesce(doubt, '') = tom_link and matched_by <> 'tim' from public.person_links where source = 'property_people' and source_id = pp3)) || '; ';
  update public.property_people set legal_name = 'Zara Rbstranger', pref_name = '', email = 'rb-cp-zara@example.com', phone = '021 000 0022' where id = pp3;   -- the file page reuses the row
  select contact_id into zara from public.person_links where source = 'property_people' and source_id = pp3;
  perform set_config('request.jwt.claims', '{"email":"rb-cp-zara@example.com","sub":"55555555-5555-5555-5555-555555555555","role":"authenticated"}', true);
  ok := not public.qa_mine('first_visit', null, tom);
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'a file row reused for another person after a name fix moves to that person (the stranger''s email not on Tom, and reads nothing of his): ' || (zara is not null and zara <> tom and ok
    and not exists (select 1 from public.crm_contact_methods where contact_id = tom and value_norm = 'rb-cp-zara@example.com')
    and (select legal_name = 'Thomas Rbtwo' from public.crm_contacts where id = tom)) || '; ';
  -- 5. a link waiting on "Same person?" gets no copy, and is not offered as a place a name goes to
  insert into public.properties (address) values ('RB 5 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Una Rbfour', 'rb-cp-una@example.com', '021 000 0031', 'owner') returning id into pp4;
  select contact_id into una from public.person_links where source = 'property_people' and source_id = pp4;
  update public.person_links set doubt = 'Rbtest doubt' where source = 'property_people' and source_id = pp4;
  j := public.agent_contact_save(una, '{"names":{"first":"Una","last":"Rbfour","legal":"Una May Rbfour"}}');
  out := out || 'a doubted link: no copy, not in on_files: ' || ((select legal_name = 'Una Rbfour' from public.property_people where id = pp4) and j->'copied_to' = '[]'::jsonb
    and public.lead_person_json(una)->'on_files' = '[]'::jsonb and (select legal_name = 'Una May Rbfour' from public.crm_contacts where id = una)) || '; ';
  update public.person_links set resolved_at = now(), resolved_by = 'rbtest' where source = 'property_people' and source_id = pp4;
  j := public.agent_contact_save(una, '{"names":{"first":"Una","last":"Rbfour","legal":"Una Maree Rbfour"}}');
  out := out || 'once answered, the copy goes: ' || ((select legal_name = 'Una Maree Rbfour' from public.property_people where id = pp4) and j->'copied_to' = '["RB 5 Rbtest Street, Rbvale"]'::jsonb
    and (select matched_by <> 'tim' and resolved_by = 'rbtest' and doubt = 'Rbtest doubt' from public.person_links where source = 'property_people' and source_id = pp4)) || '; ';
  -- 2. Undo of an email change that the file has since taken up (no copy recorded) is refused
  j := public.agent_contact_method(una, '{"kind":"email","value":"rb-cp-una.old@example.com","got":"given"}');
  e1 := (j->>'id')::uuid;
  j := public.agent_contact_method(una, jsonb_build_object('edit', jsonb_build_object('id', e1, 'value', 'rb-cp-una.new@example.com')));
  select id into ch from public.crm_contact_changes where contact_id = una and what = 'method_edit' and target = e1;
  out := out || 'an email no file uses changes without asking, no copies: ' || ((j->>'value' = 'rb-cp-una.new@example.com') and (select copies = '[]'::jsonb from public.crm_contact_changes where id = ch)) || '; ';
  update public.property_people set email = 'rb-cp-una.new@example.com' where id = pp4;   -- the property file page takes the new email up
  c_n := (select count(*) from public.crm_contact_changes);
  ok := true; begin perform public.agent_person_change_undo(ch, true); ok := false; exception when others then ok := sqlerrm = 'This email is now used for their property pages. Change it there, or edit it here instead of undoing.'; end;
  out := out || 'its Undo refused, even confirmed, nothing changed: ' || (ok and (select value = 'rb-cp-una.new@example.com' from public.crm_contact_methods where id = e1)
    and (select email = 'rb-cp-una.new@example.com' and contact_id = una from public.property_people where id = pp4) and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  -- 4. answers to Tim's questions: any email of theirs not marked found reads them, so changing one asks first
  j := public.agent_contact_method(lee, '{"kind":"email","value":"rb-cp-lee@example.com","got":"given"}');
  e2 := (j->>'id')::uuid;
  insert into public.qa_answers (question_key, contact_id, value, source, by_vendor) values ((select key from public.qa_questions order by key limit 1), lee, '"Rbtest answer"', 'tim', false);
  out := out || 'an email reading their answers is marked: ' || ((select (m->>'signin')::boolean and (m->>'answers')::boolean and m->'places' = '[]'::jsonb from jsonb_array_elements(public.lead_person_json(lee)->'methods') m where m->>'id' = e2::text)) || '; ';
  c_n := (select count(*) from public.crm_contact_changes);
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e2, 'value', 'rb-cp-lee.new@example.com')));
  out := out || 'changing it asks first (answers, no places), nothing changed: ' || (j->>'needs_confirm' = 'signin' and (j->>'answers')::boolean and j->'places' = '[]'::jsonb
    and (select value = 'rb-cp-lee@example.com' from public.crm_contact_methods where id = e2) and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e2, 'value', 'rb-cp-lee.new@example.com', 'confirm', true)));
  out := out || 'confirmed: changed: ' || ((select value = 'rb-cp-lee.new@example.com' from public.crm_contact_methods where id = e2)) || '; ';
  -- one Save, one call: the value, main and opted out together, one change row each; with a question pending nothing changes
  j := public.agent_contact_method(lee, '{"kind":"email","value":"rb-cp-lee.two@example.com","got":"given"}');
  e3 := (j->>'id')::uuid;
  c_n := (select count(*) from public.crm_contact_changes);
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e3, 'value', 'rb-cp-lee.three@example.com', 'main', true, 'opt_out', true)));
  out := out || 'one call: the question first (their answers), nothing changed: ' || (j->>'needs_confirm' = 'signin' and (select count(*) from public.crm_contact_changes) = c_n
    and (select not is_primary and opted_out_at is null and value = 'rb-cp-lee.two@example.com' from public.crm_contact_methods where id = e3)) || '; ';
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e3, 'value', 'rb-cp-lee.three@example.com', 'main', true, 'opt_out', true, 'confirm', true)));
  out := out || 'confirmed: value, main and opted out in one call, three change rows, the answer the row as it is now: ' || ((select count(*) from public.crm_contact_changes) = c_n + 3
    and (select is_primary and opted_out_at is not null and value = 'rb-cp-lee.three@example.com' from public.crm_contact_methods where id = e3)
    and not (select is_primary from public.crm_contact_methods where id = e2) and (j->>'is_primary')::boolean and j->>'opted_out_at' is not null
    and (select array_agg(what order by at) from public.crm_contact_changes where contact_id = lee and target = e3 and what <> 'method_add') = array['method_edit', 'method_main', 'method_opt_out']) || '; ';
  c_n := (select count(*) from public.crm_contact_changes);
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e3, 'value', 'rb-cp-lee.three@example.com', 'main', true, 'opt_out', true)));
  out := out || 'the same again: no change rows: ' || ((select count(*) from public.crm_contact_changes) = c_n) || '; ';
  -- control characters in an edited value and platform become spaces
  j := public.agent_contact_method(lee, '{"kind":"social","label":"Rbgram","value":"rb.lee","got":"given"}');
  soc := (j->>'id')::uuid;
  j := public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', soc, 'value', E'rb.lee\u0007two', 'label', E'Rb\tgram')));
  out := out || 'control characters stripped from the value and platform: ' || ((select value = 'rb.lee two' and label = 'Rb gram' from public.crm_contact_methods where id = soc)) || '; ';
  -- Main: removing the main one makes the oldest left the main one; its Undo gives main back without a second main
  update public.crm_contact_methods set opted_out_at = null where id = e3;
  perform public.agent_contact_method(lee, jsonb_build_object('main', jsonb_build_object('id', e2)));
  perform public.agent_contact_method(lee, jsonb_build_object('remove', true, 'id', e2));
  out := out || 'the main one removed: the oldest left is the main one: ' || ((select count(*) = 1 and bool_and(id = e3) from public.crm_contact_methods where contact_id = lee and kind = 'email' and is_primary)) || '; ';
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'method_remove' and target = e2;
  perform public.agent_person_change_undo(ch);
  out := out || 'its Undo: main back on it, one main only: ' || ((select count(*) = 1 and bool_and(id = e2) from public.crm_contact_methods where contact_id = lee and kind = 'email' and is_primary)) || '; ';
  perform public.agent_contact_method(lee, jsonb_build_object('remove', true, 'id', e2));
  j := public.agent_contact_method(lee, '{"kind":"email","value":"rb-cp-lee.four@example.com","got":"given"}');
  perform public.agent_contact_method(lee, jsonb_build_object('main', jsonb_build_object('id', (j->>'id')::uuid)));
  select id into ch from public.crm_contact_changes where contact_id = lee and what = 'method_remove' and target = e2 and undo_of is null order by at desc limit 1;
  perform public.agent_person_change_undo(ch);
  out := out || 'another made main since: the Undo brings it back not main, one main only: ' || ((select count(*) = 1 and bool_and(id = (j->>'id')::uuid) from public.crm_contact_methods where contact_id = lee and kind = 'email' and is_primary)
    and exists (select 1 from public.crm_contact_methods where id = e2 and not is_primary)) || '; ';
  -- an undo can't be undone
  select id into ch from public.crm_contact_changes where contact_id = lee and undo_of is not null order by at desc limit 1;
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'An undo can''t be undone. Change it again instead.'; end;
  out := out || 'undoing an undo: plain words: ' || (ok) || '; ';
  -- a yes or no that isn't one: plain words
  ok := true;
  begin perform public.agent_contact_method(lee, jsonb_build_object('remove', 'maybe', 'id', e2)); ok := false; exception when others then ok := ok and sqlerrm = 'Something in that request wasn''t right'; end;
  begin perform public.agent_contact_method(lee, jsonb_build_object('edit', jsonb_build_object('id', e2, 'value', 'rb-cp-lee.x@example.com', 'confirm', 'perhaps'))); ok := false; exception when others then ok := ok and sqlerrm = 'Something in that request wasn''t right'; end;
  begin perform public.agent_contact_method(lee, jsonb_build_object('opt_out', jsonb_build_object('id', e2, 'on', 'sometimes'))); ok := false; exception when others then ok := ok and sqlerrm = 'Something in that request wasn''t right'; end;
  begin perform public.agent_contact_owns(lee, '{"address":"RB 6 Rbtest Street, Rbvale","current":"zz"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Something in that request wasn''t right'; end;
  begin perform public.agent_person_around(lee, '{"remove":[1],"id":"x"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Something in that request wasn''t right'; end;
  out := out || 'a yes or no that isn''t one, in each function: plain words: ' || (ok) || '; ';
  -- 6. "Someone in People": every kind, by any of their names; someone new by the very name of someone there is asked about
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, archived_at) values ('person', 'Rbarchived Person', 'lead', 'unknown', now());
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) select 'person', 'Rbmany ' || g, 'lawyer_link', 'unknown' from generate_series(1, 25) g;
  j := public.agent_person_pick('RBRITCHIE');
  out := out || 'pick: by part of a name, any case, a vendor and a lead alike: ' || (exists (select 1 from jsonb_array_elements(j) q where q->>'id' = s_::text)
    and exists (select 1 from jsonb_array_elements(j) q where q->>'name' = 'Rita Rbritchie')) || '; ';
  out := out || 'pick: by the legal name and the name they like to be called too: ' || (exists (select 1 from jsonb_array_elements(public.agent_person_pick('thomas rbtwo')) q where q->>'id' = tom::text)
    and exists (select 1 from jsonb_array_elements(public.agent_person_pick('tommy')) q where q->>'id' = tom::text)) || '; ';
  out := out || 'pick: an archived person left out, nothing for nothing typed, 20 at most, names starting with it first: ' || (public.agent_person_pick('rbarch') = '[]'::jsonb and public.agent_person_pick('  ') = '[]'::jsonb
    and jsonb_array_length(public.agent_person_pick('rbmany')) = 20 and public.agent_person_pick('rbmany')->0->>'name' = 'Rbmany 1'
    and public.agent_person_pick('Olive')->0->>'id' = olive::text) || '; ';
  n := (select count(*) from public.crm_contacts);
  ok := true; begin perform public.agent_person_around(lee, '{"as":"friend","name":"olive  rbother"}'); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := sqlerrm = 'There''s already someone called Olive Rbother. Choose them, or add a new person anyway.' and d = 'people:' || olive::text; end;
  out := out || 'someone new by the very name of someone in People: asked, with their id, nobody made: ' || (ok and (select count(*) from public.crm_contacts) = n) || '; ';
  j := public.agent_person_around(lee, '{"as":"friend","name":"Olive Rbother","new_anyway":true}');
  out := out || 'a new person anyway: ' || (j->>'matched_by' = 'new' and (j->>'contact_id')::uuid <> olive and (select count(*) from public.crm_contacts) = n + 1) || '; ';
  perform set_config('request.jwt.claims', stranger, true);
  ok := true; begin perform public.agent_person_pick('rb'); ok := false; exception when others then ok := sqlerrm = 'Agent only'; end;
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'pick is Tim''s only: ' || (ok) || '; ';

  -- ── review round 2 (21 December 2026) ──
  -- 1. an email on someone else's record: the add refused as the edit is; the Undo of a removal refused the same way, with their id
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Tia Rbtwelve', 'lead', 'unknown', 'lead') returning id into tia;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Jay Rbthirteen', 'lead', 'unknown', 'lead') returning id into jay;
  j := public.agent_contact_method(tia, '{"kind":"email","value":"rb-cp-tia@example.com","got":"given"}');
  em_t := (j->>'id')::uuid;
  insert into public.qa_answers (question_key, contact_id, value, source, by_vendor) values ((select key from public.qa_questions order by key limit 1), tia, '"Rbtest answer two"', 'tim', false);
  perform public.agent_contact_method(tia, jsonb_build_object('remove', true, 'id', em_t));
  select id into ch from public.crm_contact_changes where contact_id = tia and what = 'method_remove' and target = em_t;
  -- (the add while Tia holds it is checked below, once the Undo has put it back)
  ok := true; begin perform public.agent_contact_method(jay, '{"kind":"email","value":"rb-cp-tia@example.com","got":"given"}'); ok := true; exception when others then ok := false; end;
  out := out || 'review 2: once nobody has it, Jay may be given it: ' || (ok and exists (select 1 from public.crm_contact_methods where contact_id = jay and value_norm = 'rb-cp-tia@example.com')) || '; ';
  c_n := (select count(*) from public.crm_contact_changes); n := (select count(*) from public.crm_contact_methods);
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := sqlerrm = 'That email is on Jay Rbthirteen''s record' and d = 'person:' || jay::text; end;
  perform set_config('request.jwt.claims', '{"email":"rb-cp-tia@example.com","sub":"66666666-6666-6666-6666-666666666666","role":"authenticated"}', true);
  ok := ok and not public.qa_mine('first_visit', null, tia);
  perform set_config('request.jwt.claims', agent, true);
  out := out || 'review 3: so its Undo is not offered: ' || (not public.contact_change_can_undo(ch) and public.contact_change_open(ch)
    and not (select (cg->>'can_undo')::boolean from jsonb_array_elements(public.agent_person_get(tia)->'changes') cg where cg->>'id' = ch::text)) || '; ';
  out := out || 'review 2: the Undo of Tia''s removal is refused with Jay''s id, nothing changed, and Jay reads none of Tia''s answers: ' || (ok and (select count(*) from public.crm_contact_methods) = n
    and (select count(*) from public.crm_contact_changes) = c_n and not exists (select 1 from public.crm_contact_methods where contact_id = tia and kind = 'email')) || '; ';
  -- Jay archived: his record no longer counts, so the Undo goes through; then the add to someone else is refused while Tia has it
  update public.crm_contacts set archived_at = now() where id = jay;
  out := out || 'review 3: with Jay archived the Undo is offered again: ' || (public.contact_change_can_undo(ch)) || '; ';
  ok := true; begin perform public.agent_person_change_undo(ch); exception when others then ok := false; end;
  out := out || 'review 2: with Jay archived, the Undo puts Tia''s email back: ' || (ok and exists (select 1 from public.crm_contact_methods where id = em_t and contact_id = tia)) || '; ';
  update public.crm_contacts set archived_at = null where id = jay;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Wes Rbfourteen', 'lead', 'unknown', 'lead') returning id into wes;
  n := (select count(*) from public.crm_contact_methods); c_n := (select count(*) from public.crm_contact_changes);
  -- (Tia and Jay both hold it now, made in the same moment here: the refusal names the first of them, either way with that one's id)
  ok := true; begin perform public.agent_contact_method(wes, '{"kind":"email","value":" RB-CP-Tia@Example.com ","got":"given"}'); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := (sqlerrm = 'That email is on Tia Rbtwelve''s record' and d = 'person:' || tia::text)
      or (sqlerrm = 'That email is on Jay Rbthirteen''s record' and d = 'person:' || jay::text); end;
  out := out || 'review 2: adding an email someone else has (any case, spaces) is refused with their id, nothing kept: ' || (ok and (select count(*) from public.crm_contact_methods) = n
    and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  out := out || 'review 2: an email they already have, sent again, is not refused (Jay and Tia both hold it from before): ' || ((public.agent_contact_method(jay, '{"kind":"email","value":"rb-cp-tia@example.com","got":"given"}')->>'contact_id')::uuid = jay) || '; ';
  out := out || 'review 2: a mobile is not checked this way: ' || ((public.agent_contact_method(wes, '{"kind":"mobile","value":"021 000 0041","got":"given"}')->>'kind') = 'mobile') || '; ';
  -- 2. an email copy leaves a row whose link waits on "The same email belongs to more than one person"; other doubts copy as before
  insert into public.properties (address) values (addr6) returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Vic Rbsix', 'rb-cp-vic@example.com', '', 'owner') returning id into pp6;
  insert into public.prelistings (address, contact_name, contact_email, property_id) values (addr6, 'Vic Rbsix', 'rb-cp-vic@example.com', x::uuid) returning id into pl6;
  insert into public.properties (address) values (addr7) returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Vic Rbsix', 'rb-cp-vic@example.com', '', 'owner') returning id into pp7;
  insert into public.properties (address) values (addr8) returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Vic Rbsix', 'rb-cp-vic@example.com', '', 'owner') returning id into pp8;
  select contact_id into vic from public.person_links where source = 'property_people' and source_id = pp6;
  update public.person_links set doubt = 'The same email belongs to more than one person. Check this is the right one.', resolved_at = null where (source = 'property_people' and source_id = pp6) or (source = 'prelisting' and source_id = pl6);
  update public.person_links set doubt = 'Same email as another person with a different name, so kept as a separate person. Check whether they are the same.', resolved_at = null where source = 'property_people' and source_id = pp8;
  select string_agg(coalesce(doubt, '') || '|' || matched_by, ',' order by source, source_id) into k0 from public.person_links where source_id in (pp6, pl6, pp8);
  out := out || 'review 2 set-up: one person on the three rows and the prelisting: ' || ((select count(distinct contact_id) = 1 and bool_and(contact_id = vic) from public.person_links where source_id in (pp6, pp7, pp8, pl6))) || '; ';
  select id into mid from public.crm_contact_methods where contact_id = vic and kind = 'email';
  j := public.agent_contact_method(vic, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'rb-cp-vic.new@example.com')));
  out := out || 'review 2: the question lists the place a copy leaves as it is (only the same-email doubt): ' || coalesce(j->>'needs_confirm' = 'signin' and j->'skipped' = jsonb_build_array(addr6)
    and j->'places' = jsonb_build_array(addr6, addr7, addr8), false) || '; ';
  j := public.agent_contact_method(vic, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'rb-cp-vic.new@example.com', 'confirm', true)));
  out := out || 'review 2: confirmed: the doubted row and prelisting keep the old email, the others take the new (another doubt kind as before): ' || ((select email = 'rb-cp-vic@example.com' from public.property_people where id = pp6)
    and (select contact_email = 'rb-cp-vic@example.com' from public.prelistings where id = pl6) and (select email = 'rb-cp-vic.new@example.com' from public.property_people where id = pp7)
    and (select email = 'rb-cp-vic.new@example.com' from public.property_people where id = pp8) and j->'copied_to' = jsonb_build_array(addr7, addr8)
    and (select jsonb_array_length(copies) = 2 from public.crm_contact_changes where contact_id = vic and what = 'method_edit' and target = mid)) || '; ';
  out := out || 'review 2: the doubts wait as they were, on Vic: ' || ((select string_agg(coalesce(doubt, '') || '|' || matched_by, ',' order by source, source_id) from public.person_links where source_id in (pp6, pl6, pp8)) = k0
    and (select bool_and(contact_id = vic) from public.person_links where source_id in (pp6, pp7, pp8, pl6))) || '; ';
  update public.person_links set doubt = 'The same email belongs to more than one person. Check this is the right one.', resolved_at = now(), resolved_by = 'rbtest' where source = 'property_people' and source_id = pp7;
  j := public.agent_contact_method(vic, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'rb-cp-vic.third@example.com', 'confirm', true)));
  out := out || 'review 2: a same-email doubt already answered is no longer skipped: ' || (j->'copied_to' = jsonb_build_array(addr7, addr8) and (select email = 'rb-cp-vic.third@example.com' from public.property_people where id = pp7)) || '; ';
  -- 4. the Undo of "taken off people around them" when the other person is archived now
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Xan Rbfifteen', 'lead', 'unknown', 'lead') returning id into xan;
  j := public.agent_person_around(wes, jsonb_build_object('as', 'friend', 'contact_id', xan));
  rid := (j->>'id')::uuid;
  perform public.agent_person_around(wes, jsonb_build_object('remove', true, 'id', rid));
  select id into ch from public.crm_contact_changes where contact_id = wes and what = 'around_remove' and target = rid;
  update public.crm_contacts set archived_at = now() where id = xan;
  c_n := (select count(*) from public.crm_contact_changes);
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'They''re archived now. Bring them back from People''s Archived fold first.'; end;
  out := out || 'review 2: the Undo of taking off someone archived since is refused, nothing changed: ' || (ok and not exists (select 1 from public.crm_relationships where id = rid) and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  update public.crm_contacts set archived_at = null where id = xan;
  ok := true; begin perform public.agent_person_change_undo(ch); exception when others then ok := false; end;
  out := out || 'review 2: brought back, the Undo puts them back around them: ' || (ok and exists (select 1 from public.crm_relationships where id = rid)) || '; ';

  -- ── review round 3 (21 December 2026) ──
  -- 1. an emptied legal name: refused on a doubted file row too; allowed with no file; a changed one stays through the file's next save
  insert into public.properties (address) values ('RB 9 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Yan Rbnine', 'rb-cp-yan@example.com', '021 000 0051', 'owner') returning id into pp9;
  select contact_id into yan from public.person_links where source = 'property_people' and source_id = pp9;
  update public.person_links set doubt = 'Rbtest doubt', resolved_at = null where source = 'property_people' and source_id = pp9;
  ok := true; begin perform public.agent_contact_save(yan, '{"names":{"first":"Yan","last":"Rbnine","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the property file for RB 9 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 3: refused on a row waiting on a doubt too (the file''s trigger fills from it all the same): ' || (ok and (select legal_name = 'Yan Rbnine' from public.crm_contacts where id = yan)) || '; ';
  perform public.agent_contact_save(lee, '{"names":{"first":"Lee","last":"Rblead-Smith","legal":"Lee Rblead-Smith"}}');
  perform public.agent_contact_save(lee, '{"names":{"first":"Lee","last":"Rblead-Smith","legal":""}}');
  out := out || 'review 3: with no property file it can be emptied: ' || ((select legal_name is null from public.crm_contacts where id = lee)) || '; ';
  insert into public.properties (address) values ('RB 10 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role) values (x::uuid, 1, 'Bea Rbten', '', 'rb-cp-bea@example.com', '021 000 0061', 'owner') returning id into pp10;
  select contact_id into bea from public.person_links where source = 'property_people' and source_id = pp10;
  insert into public.properties (address) values ('RB 11 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role) values (x::uuid, 1, 'Bea Rbten', '', 'rb-cp-bea@example.com', '021 000 0061', 'owner') returning id into pp11;
  update public.person_links set doubt = 'Rbtest doubt', resolved_at = null where source = 'property_people' and source_id = pp11;
  select matched_by || '|' || coalesce(doubt, '') into mb10 from public.person_links where source = 'property_people' and source_id = pp10;
  out := out || 'review 3 set-up: Bea on two files, the second waiting on a doubt: ' || ((select count(*) = 2 and bool_and(contact_id = bea) from public.person_links where source_id in (pp10, pp11))) || '; ';
  j := public.agent_contact_save(bea, '{"names":{"first":"Beatrice","last":"Rbtenley","legal":"Beatrice Rbtenley"}}');
  n := (select count(*) from public.crm_contacts);
  update public.property_people set phone = '021 000 0062' where id = pp10;   -- the property file page saves the row's phone
  out := out || 'review 3: a new first, last and legal name, then the file row''s phone saved: she keeps Tim''s legal name and the row is still hers: ' || ((select legal_name = 'Beatrice Rbtenley' and display_name = 'Beatrice Rbtenley' from public.crm_contacts where id = bea)
    and (select legal_name = 'Beatrice Rbtenley' from public.property_people where id = pp10) and (select contact_id = bea and matched_by || '|' || coalesce(doubt, '') = mb10 from public.person_links where source = 'property_people' and source_id = pp10)
    and (select count(*) from public.crm_contacts) = n and j->'copied_to' = '["RB 10 Rbtest Street, Rbvale"]'::jsonb) || '; ';
  update public.property_people set phone = '021 000 0063' where id = pp11;   -- the doubted row the copy skipped, saved with its own (old) name
  out := out || 'review 3, a known edge (reported): the doubted row the copy skipped, saved again with the old name, moves to a new person with a doubt for Tim (her names stay): '
    || ((select contact_id <> bea and doubt is not null from public.person_links where source = 'property_people' and source_id = pp11) and (select count(*) from public.crm_contacts) = n + 1
    and (select legal_name = 'Beatrice Rbtenley' from public.crm_contacts where id = bea)) || '; ';
  -- 2. the reviewer's case: another person shares the old email; Tim changes it (confirmed): no Undo offered, and the Undo itself says why
  insert into public.properties (address) values ('RB 12 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role) values (x::uuid, 1, 'Dee Rbtwelve', 'rb-cp-dee@example.com', '', 'owner') returning id into pp12;
  select contact_id into dee from public.person_links where source = 'property_people' and source_id = pp12;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Eli Rbthirteen', 'lead', 'unknown', 'lead') returning id into eli;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (eli, 'email', 'rb-cp-dee@example.com', true, 'lead', 'given');   -- as the lead screens can
  select id into mid from public.crm_contact_methods where contact_id = dee and kind = 'email';
  j := public.agent_contact_method(dee, jsonb_build_object('edit', jsonb_build_object('id', mid, 'value', 'rb-cp-dee.new@example.com', 'confirm', true)));
  select id into ch from public.crm_contact_changes where contact_id = dee and what = 'method_edit' and target = mid;
  out := out || 'review 3: the email changed (confirmed, with its copy), its Undo not offered (Eli has the old email): ' || ((select value = 'rb-cp-dee.new@example.com' from public.crm_contact_methods where id = mid)
    and (select email = 'rb-cp-dee.new@example.com' from public.property_people where id = pp12) and public.contact_change_open(ch) and not public.contact_change_can_undo(ch)
    and not (select (cg->>'can_undo')::boolean from jsonb_array_elements(public.agent_person_get(dee)->'changes') cg where cg->>'id' = ch::text)) || '; ';
  ok := true; begin perform public.agent_person_change_undo(ch, true); ok := false;
    exception when others then get stacked diagnostics d = pg_exception_detail; ok := sqlerrm = 'That email is on Eli Rbthirteen''s record' and d = 'person:' || eli::text; end;
  out := out || 'review 3: an Undo sent anyway says why (not "changed again since"), nothing changed: ' || (ok and (select value = 'rb-cp-dee.new@example.com' from public.crm_contact_methods where id = mid)
    and (select email = 'rb-cp-dee.new@example.com' from public.property_people where id = pp12)) || '; ';
  update public.crm_contacts set archived_at = now() where id = eli;
  out := out || 'review 3: Eli archived: offered: ' || (public.contact_change_can_undo(ch)) || '; ';
  update public.crm_contacts set archived_at = null where id = eli;
  -- a legal name added to someone known only from an appraisal: its Undo is offered and lands (the file's own name back, from the
  -- appraisal, which never fills a legal name); once the file row is Tim's own, the Undo would leave it to fill the name again: not offered
  insert into public.properties (address) values ('RB 13 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, email, phone, role, name_from) values (x::uuid, 1, 'Fay Rbeleven', 'rb-cp-fay@example.com', '', 'owner', 'appraisal') returning id into pp13;
  select contact_id into fay from public.person_links where source = 'property_people' and source_id = pp13;
  out := out || 'review 3 set-up: Fay from an appraisal, no legal name: ' || ((select legal_name is null from public.crm_contacts where id = fay)) || '; ';
  perform public.agent_contact_save(fay, '{"names":{"first":"Fay","last":"Rbeleven","legal":"Fay Mary Rbeleven"}}');
  select id into ch from public.crm_contact_changes where contact_id = fay and what = 'names' order by at desc limit 1;
  ok := public.contact_change_can_undo(ch);
  j := public.agent_person_change_undo(ch);
  out := out || 'review 3: offered, and the Undo lands: no legal name, the file''s name and its appraisal mark back: ' || (ok and (select legal_name is null from public.crm_contacts where id = fay)
    and (select legal_name = 'Fay Rbeleven' and name_from = 'appraisal' from public.property_people where id = pp13)) || '; ';
  perform public.agent_contact_save(fay, '{"names":{"first":"Fay","last":"Rbeleven","legal":"Fay Mary Rbeleven"}}');
  select id into ch from public.crm_contact_changes where contact_id = fay and what = 'names' order by at desc limit 1;
  update public.property_people set name_from = 'agent' where id = pp13;   -- the property file page saves the row as Tim's own
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the property file for RB 13 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 3: then not offered, an Undo sent anyway refused in those words, nothing changed: ' || (ok and public.contact_change_open(ch) and not public.contact_change_can_undo(ch)
    and (select legal_name = 'Fay Mary Rbeleven' from public.crm_contacts where id = fay) and (select legal_name = 'Fay Mary Rbeleven' and name_from = 'agent' from public.property_people where id = pp13)) || '; ';
  -- 3. an email given to someone holds person_find's own lock for it (two sessions: tests/contact-profiles-race.js)
  out := out || 'review 3: the add, the edit and the Undo of an email hold its lock: ' || ((select prosrc ~ '''lw0-person:'' \|\| ky' from pg_proc where proname = 'agent_contact_method')
    and (select prosrc ~ 'ky := ''lw0-person:''' from pg_proc where proname = 'agent_person_change_undo')) || '; ';

  -- ── review round 4 (21 December 2026) ──
  d := null;
  -- 1. the reviewer's case: someone known from a lawyer link (its trigger, never informal, filled their legal name). Emptying it is
  -- refused, as the link's next save (the lawyer's name, email, firm or phone) would fill it again. Shown first in a block undone at once.
  insert into public.lawyer_links (agreement_id, lawyer_name, firm, email, phone) values (a1, 'Lana Rblawyer', 'Rbfirm Law', 'rb-cp-lana@example.com', '021 000 0071') returning id into ll1;
  select contact_id into lana from public.person_links where source = 'lawyer_link' and source_id = ll1;
  out := out || 'review 4 set-up: Lana from a lawyer link, her legal name from it, on no property file: ' || coalesce((select legal_name = 'Lana Rblawyer' from public.crm_contacts where id = lana)
    and not exists (select 1 from public.person_links where contact_id = lana and source = 'property_people'), false) || '; ';
  ok := false;
  begin
    update public.crm_contacts set legal_name = null where id = lana;
    update public.lawyer_links set phone = '021 000 0072' where id = ll1;   -- the lawyer's phone saved
    ok := (select legal_name = 'Lana Rblawyer' from public.crm_contacts where id = lana);
    raise exception 'rb-undo';
  exception when others then if sqlerrm <> 'rb-undo' then ok := false; end if; end;
  out := out || 'review 4: (the danger, undone at once) emptied, the lawyer link''s next save fills it again: ' || (ok) || '; ';
  c_n := (select count(*) from public.crm_contact_changes);
  ok := true; begin perform public.agent_contact_save(lana, '{"names":{"first":"Lana","last":"Rblawyer","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the lawyer details on the agreement for ' || addr1 || '. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 4: so emptying it is refused, naming their lawyer details, nothing changed: ' || (ok and (select legal_name = 'Lana Rblawyer' from public.crm_contacts where id = lana)
    and (select count(*) from public.crm_contact_changes) = c_n) || '; ';
  -- an agreement in progress: Ann, unsigned on a sent agreement (its trigger filled her legal name)
  ok := false;
  begin
    update public.crm_contacts set legal_name = null where id = ann;
    update public.agreement_people set phone = '021 000 0008' where id = ap2;   -- the agreement's phone saved
    ok := (select legal_name = 'Ann Rbagree' from public.crm_contacts where id = ann);
    raise exception 'rb-undo';
  exception when others then if sqlerrm <> 'rb-undo' then ok := false; end if; end;
  out := out || 'review 4: (the danger, undone at once) an agreement in progress fills an emptied legal name again: ' || (ok) || '; ';
  -- (the agreement also put her on the property file, which would be named first: that row taken off the file, role former, so only the
  -- agreement is left)
  update public.property_people set role = 'former' where id in (select source_id from public.person_links where source = 'property_people' and contact_id = ann);
  out := out || 'review 4 set-up: Ann on no current property file row: ' || (not exists (select 1 from public.person_links x join public.property_people r on r.id = x.source_id
    where x.source = 'property_people' and x.contact_id = ann and r.role <> 'former')) || '; ';
  ok := true; begin perform public.agent_contact_save(ann, '{"names":{"first":"Ann","last":"Rbagree","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the agreement for ' || addr2 || '. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 4: so emptying it is refused, naming the agreement: ' || (ok and (select legal_name = 'Ann Rbagree' from public.crm_contacts where id = ann)) || '; ';
  -- (review 5) an agreement that has ended still fills it: "Save adjustments" writes the name to call them and phone on every row of an
  -- agreement, and person_link_ap runs on that whatever the agreement's status (and whether signed or not)
  insert into public.properties (address) values ('RB 15 Rbtest Street, Rbvale') returning id into x;
  insert into public.agreements (property_id, address, status) values (x::uuid, 'RB 15 Rbtest Street, Rbvale', 'ended') returning id into a3;
  insert into public.agreement_people (agreement_id, position, legal_name, email, phone) values (a3, 1, 'Hal Rbended', 'rb-cp-hal@example.com', '') returning id into ap3;
  select contact_id into hal from public.person_links where source = 'agreement_people' and source_id = ap3;
  out := out || 'review 4 set-up: Hal unsigned on an ended agreement, his legal name from it, on no property file: ' || coalesce((select legal_name = 'Hal Rbended' from public.crm_contacts where id = hal)
    and not exists (select 1 from public.person_links where contact_id = hal and source = 'property_people'), false) || '; ';
  ok := false;
  begin
    update public.crm_contacts set legal_name = null where id = hal;
    update public.agreement_people set pref_name = 'Hal', phone = '021 000 0015' where agreement_id = a3;   -- as "Save adjustments" writes it
    ok := (select legal_name = 'Hal Rbended' from public.crm_contacts where id = hal);
    raise exception 'rb-undo';
  exception when others then if sqlerrm <> 'rb-undo' then ok := false; end if; end;
  out := out || 'review 5: (the danger, undone at once) emptied, a Save adjustments on the ended agreement fills it again: ' || (ok) || '; ';
  ok := true; begin perform public.agent_contact_save(hal, '{"names":{"first":"Hal","last":"Rbended","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the agreement for RB 15 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 5: so emptying Hal''s is refused, naming the ended agreement, nothing changed: ' || (ok and (select legal_name = 'Hal Rbended' from public.crm_contacts where id = hal)) || '; ';
  -- (review 5) a SIGNED row on a countersigned agreement, their property file row former: setting id_verified_at (aml_on_lock) runs
  -- agreement_person_after, whose merge_property_person makes a new property file row, and that row's trigger fills it
  insert into public.properties (address) values ('RB 17 Rbtest Street, Rbvale') returning id into p4;
  insert into public.agreements (property_id, address, status) values (p4, 'RB 17 Rbtest Street, Rbvale', 'countersigned') returning id into a4;
  insert into public.agreement_people (agreement_id, position, legal_name, email, phone, signed_at) values (a4, 1, 'Ike Rbsigned', 'rb-cp-ike@example.com', '', now()) returning id into ap4;
  select contact_id into ike from public.person_links where source = 'agreement_people' and source_id = ap4;
  update public.property_people set role = 'former' where property_id = p4;
  out := out || 'review 5 set-up: Ike signed on a countersigned agreement, his legal name from it, his property file row former: ' || coalesce((select legal_name = 'Ike Rbsigned' from public.crm_contacts where id = ike)
    and exists (select 1 from public.property_people where property_id = p4) and not exists (select 1 from public.property_people where property_id = p4 and role <> 'former')
    and public.contact_legal_on_file(ike) = 'the agreement for RB 17 Rbtest Street, Rbvale', false) || '; ';
  ok := false;
  begin
    update public.crm_contacts set legal_name = null where id = ike;
    update public.agreement_people set id_verified_at = now() where id = ap4;   -- as aml_on_lock writes it
    ok := (select legal_name = 'Ike Rbsigned' from public.crm_contacts where id = ike);
    raise exception 'rb-undo';
  exception when others then if sqlerrm <> 'rb-undo' then ok := false; end if; end;
  out := out || 'review 5: (the danger, undone at once) emptied, id_verified_at set on the signed row fills it again: ' || (ok) || '; ';
  ok := true; begin perform public.agent_contact_save(ike, '{"names":{"first":"Ike","last":"Rbsigned","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the agreement for RB 17 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 5: so emptying Ike''s is refused, naming the countersigned agreement, nothing changed: ' || (ok and (select legal_name = 'Ike Rbsigned' from public.crm_contacts where id = ike)
    and (select signed_at is not null and id_verified_at is null from public.agreement_people where id = ap4)) || '; ';
  -- (review 5) the count follows person_links only: the row moved to someone else (its contact_id left as it was) no longer counts for Ike
  -- (Ann's unsigned row on the sent agreement: its contact_id is Ann's; its link moved to Ike for the check, then back)
  update public.person_links set contact_id = ike where source = 'agreement_people' and source_id = ap2;
  out := out || 'review 5: a row whose link is on someone else doesn''t count, though its contact_id is theirs: ' || ((select contact_id = ann from public.agreement_people where id = ap2)
    and public.contact_legal_on_file(ann) is null) || '; ';
  update public.person_links set contact_id = ann where source = 'agreement_people' and source_id = ap2;
  out := out || 'review 5: moved back, it counts again: ' || (public.contact_legal_on_file(ann) = 'the agreement for ' || addr2) || '; ';
  d := null;
  -- 2. a current file row with an EMPTY legal name (from an appraisal) doesn't count: Tim can clear a legal name he typed
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Gus Rbfourteen', 'lead', 'unknown', 'lead') returning id into gus;
  perform public.agent_contact_method(gus, '{"kind":"email","value":"rb-cp-gus@example.com","got":"given"}');
  perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":"Augustus Rbfourteen"}}');
  insert into public.properties (address) values ('RB 14 Rbtest Street, Rbvale') returning id into x;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, phone, role, name_from, source) values (x::uuid, 1, '', 'Gus', 'rb-cp-gus@example.com', '', 'owner', 'appraisal', 'appraisal') returning id into pp14;
  out := out || 'review 4 set-up: Gus on a file row from an appraisal with no legal name: ' || coalesce((select contact_id = gus from public.person_links where source = 'property_people' and source_id = pp14)
    and (select legal_name = '' from public.property_people where id = pp14), false) || '; ';
  ok := true; begin perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":""}}'); exception when others then ok := false; d := sqlerrm; end;
  out := out || 'review 4: the legal name Tim typed can be cleared: ' || (ok and (select legal_name is null from public.crm_contacts where id = gus)) || coalesce(' (' || d || ')', '') || '; ';
  d := null;
  update public.property_people set phone = '021 000 0081' where id = pp14;   -- the file row saved again
  out := out || 'review 4: and stays clear through the file row''s next save: ' || ((select legal_name is null from public.crm_contacts where id = gus)
    and (select contact_id = gus from public.person_links where source = 'property_people' and source_id = pp14)) || '; ';
  -- the same with spaces only, and a name of two people: neither would fill it (person_link trims spaces, and never stores two people)
  -- (the row held on Gus while it is set up, as a name of two people would otherwise be matched afresh; his legal name set directly, so no copy)
  update public.person_links set matched_by = 'tim' where source = 'property_people' and source_id = pp14;
  update public.property_people set legal_name = '   ', name_from = 'agent' where id = pp14;
  update public.crm_contacts set legal_name = 'Augustus Rbfourteen' where id = gus;
  ok := true; begin perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":""}}'); exception when others then ok := false; d := sqlerrm; end;
  out := out || 'review 4: a file row whose legal name is only spaces doesn''t count: ' || (ok and (select legal_name is null from public.crm_contacts where id = gus)) || coalesce(' (' || d || ')', '') || '; ';
  d := null;
  update public.property_people set legal_name = 'Gus and Rbella Rbfourteen' where id = pp14;
  update public.crm_contacts set legal_name = 'Augustus Rbfourteen' where id = gus;
  ok := true; begin perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":""}}'); exception when others then ok := false; d := sqlerrm; end;
  out := out || 'review 4: nor one naming two people: ' || (ok and (select legal_name is null from public.crm_contacts where id = gus)) || coalesce(' (' || d || ')', '') || '; ';
  d := null;
  update public.property_people set legal_name = 'Augustus Rbfourteen' where id = pp14;   -- a name of one person, not from an appraisal: counts
  ok := true; begin perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":"Augustus Rbfourteen"}}');
    perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the property file for RB 14 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 4: with a name of one person there, refused again: ' || (ok) || '; ';
  update public.property_people set name_from = '' where id = pp14;   -- source still 'appraisal': coalesce passes over null only, so not informal
  ok := true; begin perform public.agent_contact_save(gus, '{"names":{"first":"Gus","last":"Rbfourteen","preferred":"Gus","legal":""}}'); ok := false;
    exception when others then ok := sqlerrm = 'Their legal name is on the property file for RB 14 Rbtest Street, Rbvale. Change it to the right name instead of clearing it.'; end;
  out := out || 'review 4: name_from empty (not null) with source appraisal still counts, as the file''s trigger takes it: ' || (ok) || '; ';
  -- 3. taking someone off people around them, then they are archived: no Undo offered (its Undo would refuse); brought back, offered
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Zed Rbsixteen', 'lead', 'unknown', 'lead') returning id into zed;
  j := public.agent_person_around(wes, jsonb_build_object('as', 'neighbour', 'contact_id', zed));
  rid := (j->>'id')::uuid;
  perform public.agent_person_around(wes, jsonb_build_object('remove', true, 'id', rid));
  select id into ch from public.crm_contact_changes where contact_id = wes and what = 'around_remove' and target = rid;
  ok := public.contact_change_can_undo(ch);
  update public.crm_contacts set archived_at = now() where id = zed;
  out := out || 'review 4: taken off people around them, then archived: Undo no longer offered (it was before): ' || (ok and public.contact_change_open(ch) and not public.contact_change_can_undo(ch)
    and not (select (cg->>'can_undo')::boolean from jsonb_array_elements(public.agent_person_get(wes)->'changes') cg where cg->>'id' = ch::text)) || '; ';
  ok := true; begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := sqlerrm = 'They''re archived now. Bring them back from People''s Archived fold first.'; end;
  out := out || 'review 4: an Undo sent anyway still says why: ' || (ok and not exists (select 1 from public.crm_relationships where id = rid)) || '; ';
  update public.crm_contacts set archived_at = null where id = zed;
  out := out || 'review 4: brought back, offered again: ' || (public.contact_change_can_undo(ch)) || '; ';

  -- ── the log never changes ──
  ok := true; begin update public.crm_contact_changes set label = 'x' where contact_id = s_; ok := false; exception when others then ok := sqlerrm = 'Records in crm_contact_changes cannot be changed or deleted'; end;
  out := out || 'a change row can''t be changed: ' || (ok) || '; ';
  ok := true; begin delete from public.crm_contact_changes where contact_id = s_; ok := false; exception when others then ok := sqlerrm = 'Records in crm_contact_changes cannot be changed or deleted'; end;
  out := out || 'or deleted: ' || (ok) || '; ';

  -- ── only Tim ──
  perform set_config('request.jwt.claims', stranger, true);
  ok := true;
  begin perform public.agent_contact_save(s_, '{"temperature":"warming"}'); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  begin perform public.agent_contact_method(s_, jsonb_build_object('main', jsonb_build_object('id', mid))); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  begin perform public.agent_person_around(s_, jsonb_build_object('as', 'friend', 'contact_id', lee)); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  begin perform public.agent_person_change_undo(ch); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  begin perform public.agent_person_get(s_); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  out := out || 'nobody else may change or read a person: ' || (ok) || '; ';
  perform set_config('request.jwt.claims', agent, true);

  -- ── signed records ──
  out := out || 'the signed agreement person never written: ' || (((select to_jsonb(q)::text from public.agreement_people q where q.id = ap1) = ap1_row)) || '; ';
  out := out || 'no signature changed: ' || ((select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q) = sig_before) || '; ';
  perform set_config('request.jwt.claims', '', true);
  out := out || 'the signing guard still unchanged: ' || ((md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before)) || ';';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
